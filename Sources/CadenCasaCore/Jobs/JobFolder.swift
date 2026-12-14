import Foundation

/// The jobs on disk: one readable JSON file per job, all in one folder.
/// The folder may be shared with another device, so a file is never written over unless it is still what was last read.
public struct JobFolder: Sendable {
    public static let fileExtension = "cadencasa"
    /// Goes up whenever a job file gets something an older app would lose. An app never opens a file with a higher number,
    /// because saving it would throw away what it doesn't know. Files without a number are from before it existed.
    /// 2: declarations for the PDF. 3: a scanned room whose ceiling was not scanned.
    public static let format = 3
    /// The lowest number that fits, so a job without anything new still opens in the app before this one.
    static func format(of job: Job) -> Int {
        // an older app would take a ceiling that was not scanned for a low one
        if let s = job.sketch?.scan, (s.rooms + [s.unnamed?.room].compactMap { $0 }).contains(where: { $0.ceilingSeen == false }) { return 3 }
        return job.declarations == nil ? 1 : 2
    }

    public struct Entry: Identifiable, Hashable, Sendable {
        public var job: Job
        /// Nil until it was saved once.
        public var url: URL?
        public var changed: Date
        /// The exact file that was last read or written.
        var seen: Data?

        public var id: UUID { job.id }

        public init(_ job: Job) {
            self.job = job
            changed = Date()
        }
    }

    public struct Loaded: Sendable {
        /// Newest change first.
        public var jobs: [Entry] = []
        /// Names of files that could not be read.
        public var unreadable: [String] = []
        /// Names of files that a newer version of the app made.
        public var newer: [String] = []
        /// Streets of jobs that iCloud had in two versions. Both are in `jobs` now.
        public var split: [String] = []
    }

    /// A version of a file that iCloud put aside because two devices changed it at the same time.
    public struct Aside: Sendable {
        var read: @Sendable () throws -> Data
        var done: @Sendable () -> Void
    }

    public struct Missing: LocalizedError {
        public var name: String
        public var errorDescription: String? { "The folder “\(name)” can’t be found." }
    }

    private struct Newer: Error {}

    public var url: URL
    /// The app makes its own folder. One that was picked is never made again when it is gone: it was moved, or is not there
    /// right now, and an empty new one would look as if all jobs were lost.
    var isOwn: Bool
    var asides: @Sendable (URL) -> [Aside] = JobFolder.iCloudAsides

    public init(_ url: URL, isOwn: Bool = true) {
        self.url = url
        self.isOwn = isOwn
    }

    public var isThere: Bool { FileManager.default.fileExists(atPath: url.path) }

    private func ready() throws {
        if isOwn { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) } else if !isThere { throw Missing(name: url.lastPathComponent) }
    }

    // MARK: Reading

    /// Every job, and what could not be read.
    public func load() throws -> Loaded {
        try ready()
        var out = Loaded()
        for f in try files() {
            do {
                out.jobs.append(try read(f))
                let more = takeAsides(of: f)
                if let first = more.first { out.split.append(first.job.street) }
                out.jobs += more
            } catch is Newer { out.newer.append(f.lastPathComponent) } catch { out.unreadable.append(f.lastPathComponent) }
        }
        out.jobs.sort { ($0.changed, $0.url!.path) > ($1.changed, $1.url!.path) }
        // a file that was duplicated by hand is a job of its own
        var ids = Set<UUID>()
        for i in out.jobs.indices where !ids.insert(out.jobs[i].id).inserted { out.jobs[i].job.id = UUID(); ids.insert(out.jobs[i].id) }
        out.unreadable.sort()
        out.newer.sort()
        return out
    }

    private func files() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey]).compactMap { f in
            let name = f.lastPathComponent
            // a file that is still in iCloud can be a hidden stand-in, ".12 Test Ln.cadencasa.icloud": reading the real one fetches it
            if name.hasPrefix("."), name.lowercased().hasSuffix("." + Self.fileExtension + ".icloud") { return url.appendingPathComponent(String(name.dropFirst().dropLast(7))) }
            return !name.hasPrefix(".") && f.pathExtension.lowercased() == Self.fileExtension ? f : nil
        }
    }

    private static func exists(_ f: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: f.path) || fm.fileExists(atPath: f.deletingLastPathComponent().appendingPathComponent("." + f.lastPathComponent + ".icloud").path)
    }

    public func read(_ file: URL) throws -> Entry {
        let data = try Self.coordinated(reading: file) { try Data(contentsOf: $0) }
        var e = Entry(try Self.job(from: data))
        e.url = file
        e.seen = data
        e.changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return e
    }

    /// The versions iCloud put aside become jobs of their own. One is only let go of when it is safely in its own file.
    private func takeAsides(of file: URL) -> [Entry] {
        asides(file).compactMap { a in
            guard let data = try? a.read(), var job = try? Self.job(from: data) else { return nil }
            defer { a.done() }
            if let now = try? read(file), now.job == job { return nil }
            job.id = UUID()
            var e = Entry(job)
            guard (try? save(&e)) != nil else { return nil }
            return e
        }
    }

    private static let iCloudAsides: @Sendable (URL) -> [Aside] = { f in
        (NSFileVersion.unresolvedConflictVersionsOfItem(at: f) ?? []).map { v in
            let v = Kept(v)
            return Aside(read: { try coordinated(reading: v.thing.url) { try Data(contentsOf: $0) } }, done: { v.thing.isResolved = true })
        }
    }

    private struct Kept: @unchecked Sendable {
        var thing: NSFileVersion
        init(_ thing: NSFileVersion) { self.thing = thing }
    }

    // MARK: Writing

    public enum Outcome: Hashable, Sendable {
        case saved
        /// Someone else changed the file in the meantime. Theirs is still there; this one went into a file of its own.
        case keptBoth
        /// Its file is there but can't be read right now, so nobody knows what is in it. This one went into a file of its own.
        case keptApart
    }

    /// Saves to its own file, or to a new one named after the street.
    @discardableResult
    public func save(_ e: inout Entry) throws -> Outcome {
        try ready()
        // when it can't be written, nothing about the job has changed either
        var new = e, outcome = Outcome.saved
        var data = try Self.data(of: new.job)
        // another device gave it the name of the street: it is still the same job
        if let file = new.url, !Self.exists(file), let moved = find(new.id) { new.url = moved }
        if let file = new.url, Self.exists(file), data == new.seen { e.url = file; return .saved }
        while true {
            let own = new.url != nil, file = new.url ?? free(name: new.job.street)
            // Looking at the file and writing it is one turn, and nobody else gets theirs in between. With a look first and the
            // writing after it, two that save at the same moment both find the file as they last saw it, or both find the same
            // name free, and the second one's job takes the place of the first one's.
            let found: Outcome? = try Self.coordinated(writing: file) { f, read in
                if Self.exists(f) {
                    // a new job only gets a name nobody has: this one was taken in the meantime
                    guard own else { return nil }
                    guard let now = read() else { return .keptApart }
                    if now != new.seen, now != data { return .keptBoth }
                }
                try data.write(to: f, options: .atomic)
                return .saved
            }
            if found == .saved {
                new.url = file
                new.seen = data
                new.changed = Date()
                e = new
                return outcome
            }
            // The name was taken: the next one. Its file was changed elsewhere or can't be read: theirs stays, and this version
            // becomes a job of its own in a new file.
            guard let found else { continue }
            outcome = found
            new.url = nil
            new.job.id = UUID()
            data = try Self.data(of: new.job)
        }
    }

    /// The file this job is in, by what is written in it.
    private func find(_ id: UUID) -> URL? {
        struct Who: Decodable { var id: UUID }
        return ((try? files()) ?? []).first { f in
            guard let d = try? Self.coordinated(reading: f, { try Data(contentsOf: $0) }) else { return false }
            return (try? Self.decoder.decode(Who.self, from: d))?.id == id
        }
    }

    /// Names the file after the street. Called when a job is left, not while its address is being typed.
    public func tidyName(_ e: inout Entry) throws {
        guard let file = e.url, FileManager.default.fileExists(atPath: file.path) else { return }
        let base = Self.fileName(for: e.job.street), now = file.deletingPathExtension().lastPathComponent
        if now.range(of: "^" + NSRegularExpression.escapedPattern(for: base) + "( \\d+)?$", options: [.regularExpression, .caseInsensitive]) != nil { return }
        let to = free(name: e.job.street)
        try Self.moved(file, to)
        e.url = to
    }

    /// A copy of a job file from somewhere else. The same job is not added twice.
    public func add(copyOf file: URL) throws -> Entry { try add([read(file).job])[0] }

    /// Jobs from another folder, as they are right now. One that is already here is not added twice; when it is different, it
    /// goes next to the one that is here. If this stops halfway, doing it again adds nothing twice.
    public func add(_ jobs: [Job]) throws -> [Entry] {
        let here = Dictionary(try load().jobs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return try jobs.map { job in
            var e = Entry(job)
            if let same = here[job.id] {
                if try Self.data(of: same.job) == Self.data(of: job) { return same }
                e.job.id = UUID()
            }
            try save(&e)
            return e
        }
    }

    /// Puts files of this folder out of the way, in a folder inside it. Nothing is deleted.
    public func retire(_ jobs: [Entry]) {
        let to = JobFolder(url.appendingPathComponent("Moved", isDirectory: true))
        for e in jobs {
            guard let f = e.url, f.deletingLastPathComponent().lastPathComponent == url.lastPathComponent, (try? to.ready()) != nil else { continue }
            try? Self.moved(f, to.free(name: f.deletingPathExtension().lastPathComponent))
        }
    }

    /// To the Trash, so it can be put back.
    public func trash(_ e: Entry) throws {
        guard let file = e.url, FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.trashItem(at: file, resultingItemURL: nil)
    }

    // MARK: Names and files

    static func fileName(for street: String) -> String {
        let t = street.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|").union(.newlines).union(.controlCharacters)).joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
        let name = String(t.drop { $0 == "." }.prefix(80)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "New job" : name
    }

    private func free(name street: String) -> URL {
        let base = Self.fileName(for: street)
        var n = 1
        while true {
            let f = url.appendingPathComponent(n == 1 ? base : "\(base) \(n)").appendingPathExtension(Self.fileExtension)
            if !Self.exists(f) { return f }
            n += 1
        }
    }

    /// Asks iCloud Drive and other file services to wait their turn (and to fetch the file first).
    private static func coordinated<T>(reading f: URL, _ body: (URL) throws -> T) throws -> T {
        var failed: NSError?, result: Result<T, Error>?
        NSFileCoordinator().coordinate(readingItemAt: f, options: [], error: &failed) { u in result = Result { try body(u) } }
        if let failed { throw failed }
        return try result!.get()
    }

    /// One turn at a file, for looking at it and writing it. Whoever else wants to write it waits until this is done.
    /// - body: gets the file, and a way to read what is in it right now (nil when it can't be read).
    private static func coordinated<T>(writing f: URL, _ body: (URL, () -> Data?) throws -> T) throws -> T {
        var failed: NSError?, result: Result<T, Error>?
        let c = NSFileCoordinator()
        c.coordinate(writingItemAt: f, options: .forReplacing, error: &failed) { u in
            result = Result {
                try body(u) {
                    // asked through the same coordinator, so it doesn't wait for its own turn, and iCloud still fetches the file first
                    var now: Data?
                    c.coordinate(readingItemAt: u, options: [], error: nil) { now = try? Data(contentsOf: $0) }
                    // should that way of asking ever be refused: the turn is ours, so the file can be read as it is
                    return now ?? (try? Data(contentsOf: u))
                }
            }
        }
        if let failed { throw failed }
        return try result!.get()
    }

    private static func moved(_ f: URL, _ to: URL) throws {
        var failed: NSError?, result: Result<Void, Error>?
        let c = NSFileCoordinator()
        c.coordinate(writingItemAt: f, options: .forMoving, writingItemAt: to, options: .forReplacing, error: &failed) { a, b in
            result = Result { try FileManager.default.moveItem(at: a, to: b) }
            if case .success = result { c.item(at: a, didMoveTo: b) }
        }
        if let failed { throw failed }
        try result!.get()
    }

    // MARK: What is in a file

    private struct Number: Codable { var format: Int? }

    /// The job, with the number of the format next to its own lines.
    private struct File: Encodable {
        var job: Job
        func encode(to encoder: Encoder) throws {
            try job.encode(to: encoder)
            try Number(format: JobFolder.format(of: job)).encode(to: encoder)
        }
    }

    static func data(of job: Job) throws -> Data { try encoder.encode(File(job: job)) }

    static func job(from data: Data) throws -> Job {
        if let n = try decoder.decode(Number.self, from: data).format, n > format { throw Newer() }
        var job = try decoder.decode(Job.self, from: data)
        if job.sketch == nil { job.sketch = SketchDoc(structures: job.structures) }
        return job
    }

    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    public static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
