import Foundation

/// The jobs on disk: one readable JSON file per job, all in one folder.
/// The folder may be shared with another device, so a file is never written over unless it is still what was last read.
public struct JobFolder: Sendable {
    public static let fileExtension = "cadencasa"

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

    public var url: URL

    public init(_ url: URL) { self.url = url }

    // MARK: Reading

    /// Every job, newest change first, and the names of the files that could not be read.
    public func load() throws -> (jobs: [Entry], unreadable: [String]) {
        let fm = FileManager.default
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        let files = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)
            .filter { $0.pathExtension.lowercased() == Self.fileExtension }
        var jobs: [Entry] = [], unreadable: [String] = []
        for f in files {
            if let e = try? read(f) { jobs.append(e) } else { unreadable.append(f.lastPathComponent) }
        }
        jobs.sort { ($0.changed, $0.url!.path) > ($1.changed, $1.url!.path) }
        // a file that was duplicated by hand is a job of its own
        var ids = Set<UUID>()
        for i in jobs.indices where !ids.insert(jobs[i].id).inserted { jobs[i].job.id = UUID(); ids.insert(jobs[i].id) }
        return (jobs, unreadable.sorted())
    }

    public func read(_ file: URL) throws -> Entry {
        let data = try Self.coordinated(reading: file) { try Data(contentsOf: $0) }
        var job = try Self.decoder.decode(Job.self, from: data)
        if job.sketch == nil { job.sketch = SketchDoc(structures: job.structures) }
        var e = Entry(job)
        e.url = file
        e.seen = data
        e.changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return e
    }

    // MARK: Writing

    public enum Outcome: Hashable, Sendable {
        case saved
        /// Someone else changed the file in the meantime. Theirs is still there; this one went into a file of its own.
        case keptBoth
    }

    /// Saves to its own file, or to a new one named after the street.
    @discardableResult
    public func save(_ e: inout Entry) throws -> Outcome {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var outcome = Outcome.saved
        var data = try Self.encoder.encode(e.job)
        if data == e.seen, let file = e.url, FileManager.default.fileExists(atPath: file.path) { return .saved }
        if let file = e.url, let now = try? Self.coordinated(reading: file, { try Data(contentsOf: $0) }), now != e.seen, now != data {
            outcome = .keptBoth
            e.url = nil
            e.job.id = UUID()
            data = try Self.encoder.encode(e.job)
        }
        let file = e.url ?? free(name: e.job.street)
        try Self.coordinated(writing: file) { try data.write(to: $0, options: .atomic) }
        e.url = file
        e.seen = data
        e.changed = Date()
        return outcome
    }

    /// Names the file after the street. Called when a job is left, not while its address is being typed.
    public func tidyName(_ e: inout Entry) throws {
        guard let file = e.url, FileManager.default.fileExists(atPath: file.path) else { return }
        let base = Self.fileName(for: e.job.street), now = file.deletingPathExtension().lastPathComponent
        if now == base || now.range(of: "^" + NSRegularExpression.escapedPattern(for: base) + " \\d+$", options: .regularExpression) != nil { return }
        let to = free(name: e.job.street)
        try FileManager.default.moveItem(at: file, to: to)
        e.url = to
    }

    /// A copy of a job file from somewhere else. The same job is not added twice.
    public func add(copyOf file: URL) throws -> Entry {
        var e = try read(file)
        let same = try load().jobs.first { $0.id == e.id }
        if let same, same.job == e.job { return same }
        if same != nil { e.job.id = UUID() }
        e.url = nil
        e.seen = nil
        try save(&e)
        return e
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
            if !FileManager.default.fileExists(atPath: f.path) { return f }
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

    private static func coordinated(writing f: URL, _ body: (URL) throws -> Void) throws {
        var failed: NSError?, result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: f, options: .forReplacing, error: &failed) { u in result = Result { try body(u) } }
        if let failed { throw failed }
        try result!.get()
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
