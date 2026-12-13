import Foundation

/// Work that could not be saved in the jobs folder: the disk was full, or the folder wasn't there. It is kept on this device,
/// also when the app is closed, until it is saved where it belongs.
public struct JobRescue: Sendable {
    private struct Note: Codable {
        var job: Job
        var file: String?
        var seen: Data?
    }

    public var url: URL

    public init(_ url: URL) { self.url = url }

    private func file(_ id: UUID) -> URL { url.appendingPathComponent(id.uuidString).appendingPathExtension("json") }

    public func keep(_ e: JobFolder.Entry) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try JobFolder.encoder.encode(Note(job: e.job, file: e.url?.lastPathComponent, seen: e.seen)).write(to: file(e.id), options: .atomic)
    }

    /// It was saved where it belongs, or deleted.
    public func drop(_ id: UUID) {
        if FileManager.default.fileExists(atPath: file(id).path) { try? FileManager.default.removeItem(at: file(id)) }
    }

    /// What is waiting, as jobs of this folder that still have to be saved. They know which version of their file they came
    /// from, so nothing newer is written over.
    public func waiting(for folder: JobFolder) -> [JobFolder.Entry] {
        ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []).compactMap { f in
            guard UUID(uuidString: f.deletingPathExtension().lastPathComponent) != nil, let d = try? Data(contentsOf: f), let n = try? JobFolder.decoder.decode(Note.self, from: d) else { return nil }
            var e = JobFolder.Entry(n.job)
            e.url = n.file.map { folder.url.appendingPathComponent($0) }
            e.seen = n.seen
            return e
        }
    }
}
