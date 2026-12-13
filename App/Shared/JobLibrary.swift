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
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let device: Sketcher.Device
    @ObservationIgnored private var toldUnreadable = Set<String>()

    init(device: Sketcher.Device, folder: URL? = nil) {
        self.device = device
        let chosen = Self.chosenFolder()
        self.folder = JobFolder(folder ?? chosen ?? Self.ownFolder)
        isOwnFolder = chosen == nil
        if chosen == nil, UserDefaults.standard.data(forKey: "jobsFolder") != nil {
            problem = "The folder your jobs are kept in can’t be found. Pick it again to see them."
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
        guard let id = openID else { return }
        edit(id) { $0.sketch = doc }
        // the outline being drawn is not something to check yet
        if let sketch { summaries[id] = Summary(isDrawn: !doc.areas.isEmpty, gla: sketch.report.gla, toCheck: sketch.warnings.count) }
    }

    /// Writes everything that has changed. Also called when the app is left.
    func save() {
        timer?.cancel()
        for id in unsaved {
            guard let i = jobs.firstIndex(where: { $0.id == id }) else { unsaved.remove(id); continue }
            do {
                let was = jobs[i].id
                if try folder.save(&jobs[i]) == .keptBoth {
                    // it has its own file and its own identity from now on
                    summaries[jobs[i].id] = summaries[was]
                    if openID == was { openID = jobs[i].id }
                    problem = "“\(jobs[i].job.street)” was also changed on another device. Both versions are in the list now, so nothing is lost."
                }
                unsaved.remove(id)
            } catch {
                problem = "“\(jobs[i].job.street)” couldn’t be saved: \(error.localizedDescription) It is still here and will be tried again."
            }
        }
    }

    /// To the Trash.
    func delete(_ id: UUID) {
        guard let i = jobs.firstIndex(where: { $0.id == id }) else { return }
        unsaved.remove(id)
        if openID == id { openID = nil; sketch = nil }
        do {
            try folder.trash(jobs[i])
            forget(i)
        } catch {
            problem = "“\(jobs[i].job.street)” couldn’t be deleted: \(error.localizedDescription)"
        }
    }

    private func forget(_ i: Int) {
        summaries[jobs[i].id] = nil
        jobs.remove(at: i)
    }

    // MARK: The folder

    /// Reads the folder again: at the start, and when the app comes back, because another device may have changed something.
    func refresh() async {
        save()
        let folder = folder
        let result = await Task.detached { Result { try folder.load() } .map { r in (r.jobs, r.unreadable, r.jobs.map { e in e.job.sketch.map { Self.summary($0, SketchReport($0)) } ?? Summary() }) } }.value
        guard folder.url == self.folder.url else { return }
        switch result {
        case let .failure(error): problem = "The jobs folder can’t be read: \(error.localizedDescription)"
        case let .success((found, unreadable, sums)):
            var changedDoc: SketchDoc?
            var list = found, sum = Dictionary(zip(found.map(\.id), sums), uniquingKeysWith: { a, _ in a })
            for e in jobs {
                let at = list.firstIndex { $0.url == e.url && e.url != nil || $0.id == e.id }
                if unsaved.contains(e.id) || at == nil && (e.url == nil || e.id == openID) {
                    // typed while the folder was being read, or not saved yet, or deleted elsewhere while it is open here: it stays
                    if let at { sum[list[at].id] = nil; list[at] = e } else { list.insert(e, at: 0) }
                    sum[e.id] = summaries[e.id]
                } else if let at, e.id == openID {
                    if list[at].id != e.id { sum[e.id] = sum[list[at].id]; list[at].job.id = e.id }
                    changedDoc = list[at].job.sketch ?? SketchDoc()
                }
            }
            jobs = list
            summaries = sum
            // changed on another device while it was open here: show the new one
            if let changedDoc, let sketch, sketch.s.doc != changedDoc { sketch.run { $0.open(changedDoc) } }
            let new = unreadable.filter { toldUnreadable.insert($0).inserted }
            if !new.isEmpty { problem = "Can’t read \(new.joined(separator: ", ")). The file was left as it is." }
        }
        isLoaded = true
    }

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
    /// The jobs come along as copies. The old files stay where they were.
    func move(to new: URL) async {
        close()
        guard new.startAccessingSecurityScopedResource() || FileManager.default.isWritableFile(atPath: new.path) else {
            problem = "That folder can’t be used."
            return
        }
        do {
            UserDefaults.standard.set(try new.bookmarkData(options: Self.saveOptions), forKey: "jobsFolder")
            let to = JobFolder(new)
            for e in jobs { if let f = e.url { _ = try to.add(copyOf: f) } }
            folder = to
            isOwnFolder = false
            jobs = []
            await refresh()
        } catch {
            problem = "That folder can’t be used: \(error.localizedDescription)"
        }
    }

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

    private static func chosenFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: "jobsFolder") else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: openOptions, bookmarkDataIsStale: &stale) else { return nil }
        _ = url.startAccessingSecurityScopedResource()
        if stale, let new = try? url.bookmarkData(options: saveOptions) { UserDefaults.standard.set(new, forKey: "jobsFolder") }
        return url
    }

    private nonisolated static func summary(_ doc: SketchDoc, _ r: SketchReport) -> Summary {
        Summary(isDrawn: !doc.areas.isEmpty, gla: r.gla, toCheck: r.warnings.count)
    }
}
