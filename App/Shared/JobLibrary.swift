import CadenCasaCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// A CadenCasa job file (JSON). Declared in Info.plist as an exported type.
    static let cadenCasaJob = UTType(exportedAs: "com.cadenflint.cadencasa.job", conformingTo: .json)
}

/// All jobs, and the one that is open. Saves by itself shortly after every change.
@MainActor @Observable
final class JobLibrary {
    /// What a row of the list shows.
    struct Summary: Equatable, Sendable { var isDrawn = false, gla = 0.0, toCheck = 0 }

    private(set) var jobs: [JobFolder.Entry] = []
    private(set) var isLoaded = false
    private(set) var openID: UUID?
    private(set) var sketch: SketchStore?
    /// Something Caden has to know, in plain words.
    var problem: String?

    private var summaries: [UUID: Summary] = [:]
    @ObservationIgnored private var folder: JobFolder
    @ObservationIgnored private var unsaved = Set<UUID>()
    /// Those of `unsaved` that have a copy on this device.
    @ObservationIgnored private var rescued = Set<UUID>()
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let device: Sketcher.Device
    @ObservationIgnored private let own: JobFolder
    @ObservationIgnored private let rescue: JobRescue
    @ObservationIgnored private let defaults: UserDefaults
    /// What was said already, so it isn't said again every time.
    @ObservationIgnored private var toldFiles = Set<String>()
    @ObservationIgnored private var toldUnsaved = Set<UUID>()
    /// Counts how often the folder was read, and what was deleted here since the last time.
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var gone = Set<URL>()

    init(device: Sketcher.Device, own: URL = ownFolder, rescue: URL = rescueFolder, defaults: UserDefaults = .standard) {
        self.device = device
        self.defaults = defaults
        self.own = JobFolder(own)
        self.rescue = JobRescue(rescue)
        let chosen = Self.chosenFolder(defaults)
        folder = chosen.map { JobFolder($0, isOwn: false) } ?? JobFolder(own)
        isOwnFolder = chosen == nil
        if isAway {
            if defaults.object(forKey: Self.awaySince) == nil { defaults.set(Date(), forKey: Self.awaySince) }
            problem = "The folder your jobs are kept in can’t be found right now, so they aren’t in the list. They will be when it is back. Until then new jobs are kept on this \(device == .mac ? "Mac" : "iPhone"). If you moved the folder, pick it again."
        }
    }

    var open: JobFolder.Entry? { jobs.first { $0.id == openID } }

    func found(_ words: String) -> [JobFolder.Entry] {
        let q = words.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? jobs : jobs.filter { $0.job.address.localizedCaseInsensitiveContains(q) }
    }

    func summary(_ id: UUID) -> Summary { summaries[id] ?? Summary() }

    // MARK: Working on a job

    func open(_ id: UUID?) {
        guard id != openID else { return }
        close()
        guard let id, let e = jobs.first(where: { $0.id == id }) else { return }
        openID = id
        sketch = SketchStore(e.job.sketch ?? SketchDoc(), device: device) { [weak self] doc in self?.drew(doc) }
    }

    /// Saves, names the file after the street, and drops a new job nobody put anything in.
    func close() {
        guard let id = openID, let i = jobs.firstIndex(where: { $0.id == id }) else { openID = nil; sketch = nil; return }
        save()
        if let sketch { summaries[id] = Self.summary(sketch.s.doc, sketch.report) }
        if jobs[i].url == nil, jobs[i].job.isBlank { forget(i) }
        else { try? folder.tidyName(&jobs[i]) }
        openID = nil
        sketch = nil
    }

    func newJob() {
        close()
        let e = JobFolder.Entry(Job(inspectionDate: .today))
        jobs.insert(e, at: 0)
        open(e.id)
    }

    func edit(_ id: UUID, _ change: (inout Job) -> Void) {
        guard let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        var job = jobs[i].job
        change(&job)
        guard job != jobs[i].job else { return }
        jobs[i].job = job
        unsaved.insert(id)
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { self?.save() }
        }
    }

    private func drew(_ doc: SketchDoc) {
        guard let id = openID, let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        // looking at another floor is no reason to write the file: another device may be working on it
        if var was = jobs[i].job.sketch, was.layerIndex != doc.layerIndex {
            was.layerIndex = doc.layerIndex
            if was == doc { jobs[i].job.sketch = doc; return }
        }
        edit(id) { $0.sketch = doc }
        // the outline being drawn is not something to check yet
        if let sketch { summaries[id] = Summary(isDrawn: !doc.areas.isEmpty, gla: sketch.report.gla, toCheck: sketch.warnings.count) }
    }

    /// Writes everything that has changed. Also called when the app is left.
    func save() {
        timer?.cancel()
        var again = false
        for id in unsaved {
            guard let i = jobs.firstIndex(where: { $0.id == id }) else { unsaved.remove(id); continue }
            do {
                let outcome = try folder.save(&jobs[i])
                unsaved.remove(id)
                toldUnsaved.remove(id)
                rescued.remove(id)
                rescue.drop(id)
                if outcome == .saved { continue }
                // it has its own file and its own identity from now on
                summaries[jobs[i].id] = summaries[id]
                if openID == id { openID = jobs[i].id }
                problem = outcome == .keptBoth ? "“\(jobs[i].job.street)” was also changed on another device. Both versions are in the list, so nothing is lost."
                    : "The file of “\(jobs[i].job.street)” can’t be read right now, so this version was saved in a new one. When both are in the list, check which one you need."
                Task { await refresh() }
            } catch {
                again = true
                if (try? rescue.keep(jobs[i])) != nil { rescued.insert(id) }
                if toldUnsaved.insert(id).inserted {
                    problem = "“\(jobs[i].job.street)” couldn’t be saved: \(error.localizedDescription) " + (rescued.contains(id) ? "A copy is kept on this \(device == .mac ? "Mac" : "iPhone")" : "It is still here") + ", and it will be tried again."
                }
            }
        }
        if again {
            timer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled { self?.save() }
            }
        }
    }

    /// False when closing the app now would lose something.
    var isSafe: Bool { unsaved.isSubset(of: rescued) }

    /// To the Trash.
    func delete(_ id: UUID) {
        guard let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        if openID == id { openID = nil; sketch = nil }
        do {
            try folder.trash(jobs[i])
            // only now is there nothing left of it that has to be saved
            unsaved.remove(id)
            rescued.remove(id)
            rescue.drop(id)
            if let f = jobs[i].url { gone.insert(f) }
            forget(i)
        } catch {
            // It is still in the list, so what was typed last still has to get into its file, or be kept on this device and
            // tried again. Without that it would look saved while the file has the older version.
            let said = "“\(jobs[i].job.street)” couldn’t be deleted: \(error.localizedDescription)"
            problem = nil
            save()
            problem = [said, problem].compactMap { $0 }.joined(separator: "\n\n")
        }
    }

    private func forget(_ i: Int) {
        summaries[jobs[i].id] = nil
        jobs.remove(at: i)
    }

    // MARK: The folder

    /// Reads the folder again: at the start, and when the app comes back, because another device may have changed something.
    func refresh() async {
        if isAway, isLoaded, let back = Self.chosenFolder(defaults) { return await carry(jobs.filter(wasMadeAway), to: back, reopen: true) }
        followFolder()
        if !isLoaded, round == 0 { pickUp() }
        save()
        round += 1
        gone = []
        let folder = folder, mine = round, before = jobs
        let result = await Task.detached {
            Result { try folder.load() }.map { l in (l, Dictionary(l.jobs.map { e in (e.url!.lastPathComponent, e.job.sketch.map { Self.summary($0, SketchReport($0)) } ?? Summary()) }, uniquingKeysWith: { a, _ in a })) }
        }.value
        // a newer look at the folder is on its way
        guard mine == round, folder.url == self.folder.url else { return }
        switch result {
        case let .failure(error): problem = "The jobs folder can’t be read: \(error.localizedDescription)"
        case let .success((found, sums)):
            let now = JobFolder.merge(found, into: jobs, before: before, unsaved: unsaved, open: openID, gone: gone)
            jobs = now.jobs
            summaries = Dictionary(now.jobs.map { e in
                let read = e.url.flatMap { sums[$0.lastPathComponent] }
                return (e.id, (now.mine.contains(e.id) ? summaries[e.id] ?? read : read) ?? Summary())
            }, uniquingKeysWith: { a, _ in a })
            // changed on another device while it was open here: show the new one
            if let e = open, !now.mine.contains(e.id), let sketch, sketch.s.doc != e.job.sketch ?? SketchDoc() { sketch.run { $0.open(e.job.sketch ?? SketchDoc()) } }
            tell(found)
        }
        isLoaded = true
    }

    private func tell(_ found: JobFolder.Loaded) {
        let bad = found.unreadable.filter { toldFiles.insert($0).inserted }, newer = found.newer.filter { toldFiles.insert($0).inserted }
        var say: [String] = []
        if !found.split.isEmpty { say.append("\(found.split.map { "“\($0)”" }.joined(separator: ", ")) was changed on two devices at the same time. Both versions are in the list, so nothing is lost.") }
        if !bad.isEmpty { say.append("Can’t read \(bad.joined(separator: ", ")). Nothing was changed in it.") }
        if !newer.isEmpty { say.append("\(newer.joined(separator: ", ")) was saved by a newer CadenCasa. Update the app on this \(device == .mac ? "Mac" : "iPhone") to open it.") }
        if !say.isEmpty { problem = say.joined(separator: "\n\n") }
    }

    /// The folder was renamed or moved while the app was running.
    private func followFolder() {
        guard !isOwnFolder, !folder.isThere, let now = Self.chosenFolder(defaults) else { return }
        folder = JobFolder(now, isOwn: false)
        for i in jobs.indices { jobs[i].url = jobs[i].url.map { now.appendingPathComponent($0.lastPathComponent) } }
    }

    /// What was left behind the last time: work that could not be saved, and jobs made while the folder could not be found.
    private func pickUp() {
        for e in rescue.waiting(for: folder) where !jobs.contains(where: { $0.id == e.id }) {
            jobs.append(e)
            unsaved.insert(e.id)
            rescued.insert(e.id)
        }
        guard !isOwnFolder, defaults.object(forKey: Self.awaySince) != nil else { return }
        let made = ((try? own.load())?.jobs ?? []).filter(wasMadeAway)
        guard (try? folder.add(made.map(\.job))) != nil else { return }
        own.retire(made)
        defaults.removeObject(forKey: Self.awaySince)
    }

    private func wasMadeAway(_ e: JobFolder.Entry) -> Bool { (defaults.object(forKey: Self.awaySince) as? Date).map { e.changed >= $0 } ?? false }

    /// A job file opened from the Finder, the Files app or a message: a copy joins the list.
    func add(_ file: URL) {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        do {
            save()
            let e = try folder.add(copyOf: file)
            if !jobs.contains(where: { $0.id == e.id }) {
                jobs.insert(e, at: 0)
                summaries[e.id] = e.job.sketch.map { Self.summary($0, SketchReport($0)) }
            }
            open(e.id)
        } catch {
            problem = "“\(file.lastPathComponent)” can’t be opened: \(error.localizedDescription)"
        }
    }

    /// True while the jobs are in the app's own folder, on this device only.
    private(set) var isOwnFolder: Bool
    var folderURL: URL { folder.url }
    var folderName: String { folder.url.lastPathComponent }

    /// Keeps the jobs in a folder the user picked, for example in iCloud Drive, so another device can see them.
    func move(to new: URL) async {
        if !isLoaded { await refresh() }
        guard new.startAccessingSecurityScopedResource() || FileManager.default.isWritableFile(atPath: new.path) else {
            problem = "That folder can’t be used."
            return
        }
        if new.standardizedFileURL.path == folder.url.standardizedFileURL.path { return }
        await carry(isAway ? jobs.filter(wasMadeAway) : jobs, to: new, reopen: false)
    }

    /// Takes jobs along to another folder, as they are right now. Nothing changes until every one of them has arrived. The old
    /// files stay where they were; in the app's own folder they go into "Moved", so they can't be taken for the real ones.
    private func carry(_ going: [JobFolder.Entry], to new: URL, reopen: Bool) async {
        let was = reopen ? openID : nil
        close()
        let going = going.compactMap { e in jobs.first { $0.id == e.id } }, to = JobFolder(new, isOwn: false)
        do {
            let mark = try new.bookmarkData(options: Self.saveOptions)
            var arrived = try await Task.detached { try to.add(going.map(\.job)) }.value
            // the list could be used in the meantime
            let open = openID ?? was
            close()
            var numbers: [UUID: UUID] = [:]
            for (i, e) in going.enumerated() {
                numbers[e.id] = arrived[i].id
                guard let now = jobs.first(where: { $0.id == e.id }) else { try to.trash(arrived[i]); continue }
                if now.job == e.job { continue }
                let id = arrived[i].id
                arrived[i].job = now.job
                arrived[i].job.id = id
                try to.save(&arrived[i])
            }
            for e in jobs where !going.contains(where: { $0.id == e.id }) && (!isAway || wasMadeAway(e)) { _ = try to.add([e.job]) }
            defaults.set(mark, forKey: Self.folderKey)
            defaults.removeObject(forKey: Self.awaySince)
            if isOwnFolder { folder.retire(jobs) }
            jobs.forEach { rescue.drop($0.id) }
            let stayed = toldFiles.sorted()
            folder = to
            isOwnFolder = false
            jobs = []
            summaries = [:]
            unsaved = []
            rescued = []
            toldUnsaved = []
            toldFiles = []
            await refresh()
            if !stayed.isEmpty { problem = "Can’t read \(stayed.joined(separator: ", ")), so that stayed in the old folder." }
            if let open { self.open(numbers[open] ?? open) }
        } catch {
            problem = "The jobs stay where they were, because that folder can’t be used: \(error.localizedDescription)"
        }
    }

    /// A folder was picked, but it can't be found right now.
    private var isAway: Bool { isOwnFolder && defaults.data(forKey: Self.folderKey) != nil }

    private static let folderKey = "jobsFolder", awaySince = "jobsFolderAwaySince"

    static let rescueFolder = URL.applicationSupportDirectory.appending(path: "Unsaved Jobs", directoryHint: .isDirectory)

    static let ownFolder: URL = {
        #if os(macOS)
        URL.documentsDirectory.appending(path: "CadenCasa Jobs", directoryHint: .isDirectory)
        #else
        URL.documentsDirectory
        #endif
    }()

    #if os(macOS)
    private static let saveOptions: URL.BookmarkCreationOptions = .withSecurityScope, openOptions: URL.BookmarkResolutionOptions = .withSecurityScope
    #else
    private static let saveOptions: URL.BookmarkCreationOptions = [], openOptions: URL.BookmarkResolutionOptions = []
    #endif

    private static func chosenFolder(_ defaults: UserDefaults) -> URL? {
        guard let data = defaults.data(forKey: folderKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: openOptions, bookmarkDataIsStale: &stale) else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        guard FileManager.default.fileExists(atPath: url.path) else {
            if scoped { url.stopAccessingSecurityScopedResource() }
            return nil
        }
        if stale, let new = try? url.bookmarkData(options: saveOptions) { defaults.set(new, forKey: folderKey) }
        return url
    }

    private nonisolated static func summary(_ doc: SketchDoc, _ r: SketchReport) -> Summary {
        Summary(isDrawn: !doc.areas.isEmpty, gla: r.gla, toCheck: r.warnings.count)
    }
}
