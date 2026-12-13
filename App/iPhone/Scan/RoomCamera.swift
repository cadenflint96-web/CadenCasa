#if os(iOS)
import CadenCasaCore
import UIKit

/// What the camera has to say. The screens never know which camera it is.
enum CameraEvent {
    /// It knows where it is and scans a room.
    case scanning
    /// It looks for a place it has seen before.
    case finding
    case sees(RoomPieces)
    /// Where the phone is and points, about ten times a second. Nil while it doesn't know.
    case at(ScanPose?)
    /// Something to do better. Empty when all is well.
    case tip(String)
    /// The room after Finish room, or after the scanner stopped by itself (`note` says why). Nil: it could not be worked out.
    case finished(ScannedRoom?, note: String)
    /// It can't go on now. Rooms that are saved stay saved.
    case stopped(String)
    /// This phone has no memory of the place: new rooms can't be lined up with the saved ones.
    case lost
}

/// One floor's camera: room after room in one and the same coordinate system.
@MainActor protocol RoomCamera: AnyObject {
    var view: UIView { get }
    var onEvent: ((CameraEvent) -> Void)? { get set }
    /// Starts the next room. Finds its place first when it has to. `afresh` when it is a room that was scanned before: the
    /// net starts over, so it shows what was seen this time.
    func scan(afresh: Bool)
    func finish()
    /// Stops without keeping the room that is being scanned.
    func drop()
    /// Camera off.
    func end()
}

/// What the camera has to remember about a scan: the place, so it can go on after a break, and what it measured, word for
/// word, for when a number looks wrong. It stays on this iPhone and is never synced.
struct ScanMemory: Sendable {
    var folder: URL

    static let all = URL.applicationSupportDirectory.appending(path: "Scans", directoryHint: .isDirectory)

    init(_ scan: UUID) { folder = Self.all.appending(path: scan.uuidString, directoryHint: .isDirectory) }

    var place: URL { folder.appending(path: "place") }
    var hasPlace: Bool { FileManager.default.fileExists(atPath: place.path) }

    func write(_ data: Data, to name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var f = folder, v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? f.setResourceValues(v)
        try data.write(to: folder.appending(path: name), options: .atomic)
    }

    /// Anything nobody touched for two months.
    static func tidy(_ now: Date = .now) {
        let list = (try? FileManager.default.contentsOfDirectory(at: all, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for f in list where UUID(uuidString: f.lastPathComponent) != nil {
            guard let d = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(d) > 60 * 86_400 else { continue }
            try? FileManager.default.removeItem(at: f)
        }
    }
}
#endif
