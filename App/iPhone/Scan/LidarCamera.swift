#if os(iOS) && canImport(RoomPlan)
import ARKit
import AVFoundation
import CadenCasaCore
import RoomPlan
import SceneKit
import UIKit

/// Apple's room scanner (RoomPlan) finds and measures the walls. The picture, and the LiDAR depth the net is woven from, come
/// from ARKit underneath, which both share. All rooms of a scan share one AR session, so they come out in their right places.
///
/// ARKit could make a net itself, but the room scanner turns that off when it starts (seen on Caden's iPhone, iOS 27.3).
final class LidarCamera: RoomCamera {
    static var isSupported: Bool { RoomCaptureSession.isSupported }

    var view: UIView { picture }
    var onEvent: ((CameraEvent) -> Void)?

    private let ar = ARSession(), capture: RoomCaptureSession, ears = Ears(), memory: ScanMemory
    private let picture = ARSCNView(frame: CGRect(x: 0, y: 0, width: 430, height: 932)), net = ScanNet()
    private var hasRooms: Bool
    /// The camera ran without a break since it last knew its place.
    private var knowsPlace = false
    private enum Doing { case nothing, starting, finding, scanning, finishing, dropping }
    private var doing = Doing.nothing
    private var watch: Task<Void, Never>?
    private var away: (any NSObjectProtocol)?
    private var eyes: Task<Void, Never>?
    /// For the note in the scan's folder: pictures looked at, and how many came without depth.
    private var seen = 0, blind = 0

    init(scan: UUID, hasRooms: Bool) {
        memory = ScanMemory(scan)
        self.hasRooms = hasRooms
        capture = RoomCaptureSession(arSession: ar)
        capture.delegate = ears
        ears.heard = { [weak self] in self?.hear($0) }
        picture.session = ar
        picture.scene = SCNScene()
        picture.automaticallyUpdatesLighting = false
        picture.rendersCameraGrain = false
        // smoothing would thin out the net's lines until they can't be seen
        picture.antialiasingMode = .none
        picture.scene.rootNode.addChildNode(net.node)
        away = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lostSight() }
        }
    }

    // MARK: What the screens ask for

    func scan(afresh: Bool) {
        guard doing == .nothing || doing == .dropping else { return }
        Task {
            // the room before has to be off the scanner's hands, or its end would be taken for the end of this one
            for _ in 0..<20 where doing == .dropping { try? await Task.sleep(for: .seconds(0.1)) }
            doing = .starting
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                doing = .nothing
                onEvent?(.stopped("CadenCasa may not use the camera. Turn it on in Settings, under Apps, CadenCasa."))
                return
            }
            guard doing == .starting else { return }
            // a call or the like can have cut the camera off between two rooms
            if case .limited(.relocalizing) = ar.currentFrame?.camera.trackingState { knowsPlace = false }
            if afresh || !knowsPlace { net.clear() }
            if !knowsPlace, hasRooms { return await find() }
            if !knowsPlace { ar.run(settings(), options: [.resetTracking, .removeExistingAnchors]) }
            run()
        }
    }

    func finish() {
        guard doing == .scanning else { return }
        doing = .finishing
        capture.stop(pauseARSession: false)
    }

    func drop() {
        switch doing {
        case .scanning:
            doing = .dropping
            capture.stop(pauseARSession: false)
        case .starting, .finding: doing = .nothing
        case .nothing, .finishing, .dropping: break
        }
        watch?.cancel()
    }

    func end() {
        watch?.cancel()
        ears.heard = nil
        onEvent = nil
        eyes?.cancel()
        if let away { NotificationCenter.default.removeObserver(away) }
        capture.stop(pauseARSession: true)
        doing = .nothing
    }

    private func settings() -> ARWorldTrackingConfiguration {
        let c = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) { c.frameSemantics = .sceneDepth }
        return c
    }

    // MARK: The net

    /// While a room is being scanned, a look of the LiDAR goes into the net about ten times a second.
    private func openEyes() {
        eyes?.cancel()
        eyes = Task { [weak self] in
            var last = 0.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.09))
                guard let self, !Task.isCancelled else { return }
                // where the phone isn't sure of its place, the net would end up beside the walls
                guard self.doing == .scanning, let f = self.ar.currentFrame, f.timestamp != last, case .normal = f.camera.trackingState else { continue }
                last = f.timestamp
                self.seen += 1
                if let look = DepthLook(f) { self.net.add(look) } else { self.blind += 1 }
            }
        }
    }

    /// Whether the net worked, for when it can't be seen: next to the measurements, on this iPhone only.
    private func noteNet() {
        let t = "pictures: \(seen), without depth: \(blind), woven: \(net.looks), pieces: \(net.count), slowest: \(net.slowest)\n"
        try? memory.write(Data(t.utf8), to: "net.txt")
    }

    // MARK: Going on after a break

    /// Loads the place as it was after the last room, and waits until the camera recognizes it.
    private func find() async {
        doing = .finding
        onEvent?(.finding)
        let file = memory.place
        let map = await Task.detached { Kept((try? Data(contentsOf: file)).flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: $0) }) }.value.thing
        guard doing == .finding else { return }
        guard let map else {
            doing = .nothing
            onEvent?(.lost)
            return
        }
        let c = settings()
        c.initialWorldMap = map
        let start = ProcessInfo.processInfo.systemUptime
        ar.run(c, options: [.resetTracking, .removeExistingAnchors])
        watch?.cancel()
        watch = Task { [weak self] in
            var good = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.2))
                guard let self, self.doing == .finding, !Task.isCancelled else { return }
                // a few good looks in a row
                if let f = self.ar.currentFrame, f.timestamp > start, case .normal = f.camera.trackingState { good += 1 } else { good = 0 }
                if good >= 4 { self.run(); return }
            }
        }
    }

    private func run() {
        var c = RoomCaptureSession.Configuration()
        c.isCoachingEnabled = false
        knowsPlace = true
        doing = .scanning
        capture.run(configuration: c)
        net.outline([])
        onEvent?(.scanning)
        openEyes()
        let start = ProcessInfo.processInfo.systemUptime
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.5))
                guard let self, !Task.isCancelled else { return }
                // the pictures stopped coming, as in a call: the phone may have moved since
                if let t = self.ar.currentFrame?.timestamp, ProcessInfo.processInfo.systemUptime - max(t, start) > 2, UIApplication.shared.applicationState == .active { self.lostSight(); return }
            }
        }
    }

    /// The camera was cut off. Where it is now has to be found again, so the room it was in is not kept.
    private func lostSight() {
        guard knowsPlace else { return }
        knowsPlace = false
        let was = doing
        if was == .scanning {
            doing = .dropping
            capture.stop(pauseARSession: true)
            doing = .nothing
            onEvent?(.stopped("The camera was interrupted."))
        }
    }

    // MARK: What the scanner says

    private func hear(_ e: Ears.Word) {
        switch e {
        case let .sees(pieces, faces):
            guard doing == .scanning else { break }
            net.outline(faces)
            onEvent?(.sees(pieces))
        case let .tip(t): if doing == .scanning { onEvent?(.tip(t)) }
        case let .ended(data, error):
            switch doing {
            case .finishing: build(data, note: "")
            case .scanning:
                // it stopped by itself: what it has may still be a whole room
                doing = .finishing
                build(data, note: error.map(Self.words) ?? "The scanner stopped by itself.")
            case .dropping: doing = .nothing
            case .nothing, .starting, .finding: break
            }
        }
    }

    private func build(_ data: CapturedRoomData, note: String) {
        watch?.cancel()
        noteNet()
        Task {
            let built = await Task.detached { try? await RoomBuilder(options: []).capturedRoom(from: data) }.value
            let room = built.flatMap { RoomPieces($0).room }
            if let built, let room {
                hasRooms = true
                let memory = memory
                Task.detached { if let d = try? JSONEncoder().encode(built) { try? memory.write(d, to: room.id.uuidString + ".json") } }
                remember()
            }
            guard doing == .finishing else { return }
            doing = .nothing
            onEvent?(.finished(room, note: note))
        }
    }

    /// Saves what the place looks like, so the scan can go on after a break or when the app was closed.
    private func remember() {
        let memory = memory
        ar.getCurrentWorldMap { map, _ in
            guard let map, let d = try? NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true) else { return }
            try? memory.write(d, to: memory.place.lastPathComponent)
        }
    }

    private static func words(_ e: any Error) -> String {
        switch e as? RoomCaptureSession.CaptureError {
        case .exceedSceneSizeLimit: "This room is too big for one scan. Check its size, or scan it in two parts."
        case .deviceTooHot: "The iPhone is too hot to scan. Let it cool down first."
        case .worldTrackingFailure: "The camera lost its place."
        case .deviceNotSupported: "This iPhone can’t scan rooms. It needs a LiDAR scanner."
        default: "The scanner stopped by itself."
        }
    }
}

/// Hands a thing from one thread to another when only one of them keeps it.
private struct Kept<T>: @unchecked Sendable {
    var thing: T
    init(_ thing: T) { self.thing = thing }
}

/// Listens to the scanner, which calls from any thread, and passes it on to the main one.
private final class Ears: RoomCaptureSessionDelegate, @unchecked Sendable {
    enum Word: Sendable { case sees(RoomPieces, [[SIMD3<Float>]]), tip(String), ended(CapturedRoomData, (any Error)?) }

    @MainActor var heard: ((Word) -> Void)?

    @MainActor init() {}

    private func say(_ w: Word) { DispatchQueue.main.async { MainActor.assumeIsolated { self.heard?(w) } } }

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        say(.sees(RoomPieces(room), (room.walls + room.doors + room.windows + room.openings).map(\.corners)))
    }
    func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?) { say(.ended(data, error)) }

    func captureSession(_ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction) {
        let t = switch instruction {
        case .moveCloseToWall: "Closer to the wall."
        case .moveAwayFromWall: "Step back from the wall a little."
        case .slowDown: "Slower."
        case .turnOnLight: "Too dark. Turn on a light."
        case .lowTexture: "Point at something with more detail, like a corner or a door."
        case .normal: ""
        @unknown default: ""
        }
        say(.tip(t))
    }
}

private extension DepthLook {
    init?(_ f: ARFrame) {
        guard let d = f.sceneDepth ?? f.smoothedSceneDepth, let sure = d.confidenceMap, CVPixelBufferGetPixelFormatType(d.depthMap) == kCVPixelFormatType_DepthFloat32 else { return nil }
        func rows<T>(_ b: CVPixelBuffer, _: T.Type) -> [T] {
            CVPixelBufferLockBaseAddress(b, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(b) else { return [] }
            let w = CVPixelBufferGetWidth(b), row = CVPixelBufferGetBytesPerRow(b)
            return (0..<CVPixelBufferGetHeight(b)).flatMap { UnsafeBufferPointer(start: (base + $0 * row).assumingMemoryBound(to: T.self), count: w) }
        }
        let w = CVPixelBufferGetWidth(d.depthMap), k = f.camera.intrinsics, s = Float(w) / Float(f.camera.imageResolution.width)
        self.init(width: w, height: CVPixelBufferGetHeight(d.depthMap), meters: rows(d.depthMap, Float.self), trust: rows(sure, UInt8.self),
                  focal: [k.columns.0.x * s, k.columns.1.y * s], middle: [(k.columns.2.x + 0.5) * s - 0.5, (k.columns.2.y + 0.5) * s - 0.5], place: f.camera.transform)
    }
}

private extension CapturedRoom.Surface {
    /// Its corners in the room, in order.
    var corners: [SIMD3<Float>] {
        let w = dimensions.x / 2, h = dimensions.y / 2
        return (polygonCorners.count >= 3 ? polygonCorners : [[-w, -h, 0], [w, -h, 0], [w, h, 0], [-w, h, 0]]).map(at)
    }

    func at(_ p: SIMD3<Float>) -> SIMD3<Float> { let q = transform * SIMD4(p, 1); return SIMD3(q.x, q.y, q.z) }
}

// MARK: From Apple's room to loose walls on a plan

extension RoomPieces {
    init(_ r: CapturedRoom) {
        // a wall can start above the floor, on a ledge: its top is counted from the floor all the same
        let ground = r.walls.flatMap(\.corners).map(\.y).min() ?? 0
        self.init(walls: r.walls.map { s in
            let w = s.dimensions.x / 2, tops = s.corners.map { Double($0.y - ground) * Self.feet }, high = tops.max() ?? 0
            return Wall(a: Self.plan(s.at([-w, 0, 0])), b: Self.plan(s.at([w, 0, 0])), height: high, lowest: tops.filter { $0 > 4 }.min(), isCurved: s.curve != nil)
        })
        floor = (r.floors.max { $0.dimensions.x * $0.dimensions.y < $1.dimensions.x * $1.dimensions.y }).map { $0.corners.map(Self.plan) } ?? []
        saw = Set(r.objects.compactMap { o in
            switch o.category {
            case .bed: .bed
            case .toilet: .toilet
            case .bathtub: .tub
            case .sink: .sink
            case .stove, .oven: .stove
            case .refrigerator: .refrigerator
            case .dishwasher: .dishwasher
            case .washerDryer: .washer
            case .sofa: .sofa
            case .television: .tv
            case .table: .table
            case .chair: .chair
            case .fireplace: .fireplace
            case .stairs: .stairs
            case .storage: .storage
            @unknown default: nil
            }
        })
        let names = Set(r.sections.compactMap { s -> String? in
            switch s.label {
            case .livingRoom: "Living Room"
            case .bedroom: "Bedroom"
            case .kitchen: "Kitchen"
            case .diningRoom: "Dining Room"
            // full or half is not said
            case .bathroom, .unidentified: nil
            @unknown default: nil
            }
        })
        called = names.count == 1 ? names.first : nil
    }
}
#endif
