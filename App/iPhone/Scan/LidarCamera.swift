#if os(iOS) && canImport(RoomPlan)
import ARKit
import AVFoundation
import CadenCasaCore
import RoomPlan
import UIKit

/// Apple's room scanner (RoomPlan) finds and measures the walls. The net on the picture comes from ARKit underneath, which
/// both of them share. All rooms of a scan share one AR session, so they come out in their right places.
final class LidarCamera: RoomCamera {
    static var isSupported: Bool { RoomCaptureSession.isSupported }

    let view = UIView(frame: CGRect(x: 0, y: 0, width: 430, height: 932))
    var onEvent: ((CameraEvent) -> Void)?

    private let ar = ARSession(), capture: RoomCaptureView, ears = Ears(), memory: ScanMemory
    private var hasRooms: Bool
    /// The camera ran without a break since it last knew its place.
    private var knowsPlace = false
    private enum Doing { case nothing, starting, finding, scanning, finishing, dropping }
    private var doing = Doing.nothing
    private var watch: Task<Void, Never>?
    private var away: (any NSObjectProtocol)?
    private var net: ScanNet?
    /// What each piece of the net was made of, and when.
    private var woven: [UUID: (from: any MTLBuffer, at: TimeInterval)] = [:]
    private var seenFrame = 0.0, wovenFrame = 0.0

    init(scan: UUID, hasRooms: Bool) {
        memory = ScanMemory(scan)
        self.hasRooms = hasRooms
        capture = RoomCaptureView(frame: view.bounds, arSession: ar)
        // the small model is ours: it shows the saved rooms, too
        capture.isModelEnabled = false
        capture.delegate = ears
        capture.captureSession.delegate = ears
        ears.heard = { [weak self] in self?.hear($0) }
        let net = ScanNet { [weak self] in self?.follow() }
        for v in [capture, net.view] {
            v.frame = view.bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(v)
        }
        self.net = net
        away = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lostSight() }
        }
    }

    // MARK: What the screens ask for

    func scan() {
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
            if !knowsPlace, hasRooms { return await find() }
            if !knowsPlace { ar.run(settings(), options: [.resetTracking, .removeExistingAnchors]) }
            run()
        }
    }

    func finish() {
        guard doing == .scanning else { return }
        doing = .finishing
        capture.captureSession.stop(pauseARSession: false)
    }

    func drop() {
        switch doing {
        case .scanning:
            doing = .dropping
            capture.captureSession.stop(pauseARSession: false)
        case .starting, .finding: doing = .nothing
        case .nothing, .finishing, .dropping: break
        }
        watch?.cancel()
    }

    func end() {
        watch?.cancel()
        ears.heard = nil
        onEvent = nil
        net?.end()
        if let away { NotificationCenter.default.removeObserver(away) }
        capture.captureSession.stop(pauseARSession: true)
        doing = .nothing
    }

    /// The room scanner keeps to the settings the app starts ARKit with, so the net can be asked for here.
    private func settings() -> ARWorldTrackingConfiguration {
        let c = ARWorldTrackingConfiguration()
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) { c.sceneReconstruction = .mesh }
        return c
    }

    // MARK: The net

    /// Keeps the net on the picture: with every picture the eye moves, and ten times a second the net grows.
    private func follow() {
        guard let net, let f = ar.currentFrame, f.timestamp != seenFrame, view.window != nil, view.bounds.width > 0 else { return }
        seenFrame = f.timestamp
        net.look(from: f.camera.viewMatrix(for: .portrait).inverse, through: f.camera.projectionMatrix(for: .portrait, viewportSize: view.bounds.size, zNear: 0.05, zFar: 60))
        guard abs(f.timestamp - wovenFrame) > 0.1 else { return }
        wovenFrame = f.timestamp
        let all = f.anchors.compactMap { $0 as? ARMeshAnchor }
        for id in net.ids.subtracting(all.map(\.identifier)) { net.drop(id); woven[id] = nil }
        for a in all { net.move(a.identifier, to: a.transform) }
        // the ones that waited longest first, and only a few at a time, so the picture never stutters
        let due = all.filter { woven[$0.identifier]?.from !== $0.geometry.vertices.buffer }.sorted { (woven[$0.identifier]?.at ?? 0) < (woven[$1.identifier]?.at ?? 0) }
        for a in due.prefix(6) {
            woven[a.identifier] = (a.geometry.vertices.buffer, f.timestamp)
            net.put(ScanNet.Patch(a))
        }
    }

    /// Whether the net worked, for when it can't be seen: next to the measurements, on this iPhone only.
    private func noteNet() {
        let asked = (ar.configuration as? ARWorldTrackingConfiguration)?.sceneReconstruction.contains(.mesh) ?? false
        let meshes = ar.currentFrame?.anchors.compactMap { $0 as? ARMeshAnchor } ?? []
        let t = "net on: \(asked), pieces: \(meshes.count), triangles: \(meshes.map(\.geometry.faces.count).reduce(0, +)), drawn: \(net?.ids.count ?? 0), depth: \(ar.currentFrame?.sceneDepth != nil)\n"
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
        capture.captureSession.run(configuration: c)
        onEvent?(.scanning)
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
            capture.captureSession.stop(pauseARSession: true)
            doing = .nothing
            onEvent?(.stopped("The camera was interrupted."))
        }
    }

    // MARK: What the scanner says

    private func hear(_ e: Ears.Word) {
        switch e {
        case let .sees(pieces): if doing == .scanning { onEvent?(.sees(pieces)) }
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
            // the net is made anew each time, and it is big
            map?.anchors.removeAll { $0 is ARMeshAnchor }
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
@objc(CadenCasaEars) private final class Ears: NSObject, RoomCaptureSessionDelegate, RoomCaptureViewDelegate, @unchecked Sendable {
    enum Word: Sendable { case sees(RoomPieces), tip(String), ended(CapturedRoomData, (any Error)?) }

    @MainActor var heard: ((Word) -> Void)?

    override init() { super.init() }
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) {}

    private func say(_ w: Word) { DispatchQueue.main.async { MainActor.assumeIsolated { self.heard?(w) } } }

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) { say(.sees(RoomPieces(room))) }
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

    // the finished room is shown on a page of ours
    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool { false }
    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {}
}

private extension ScanNet.Patch {
    init(_ a: ARMeshAnchor) {
        let v = a.geometry.vertices, f = a.geometry.faces
        // each point is three floats in a row, and each triangle three whole numbers
        let ok = v.stride == 12 && f.bytesPerIndex == 4 && f.indexCountPerPrimitive == 3
        self.init(id: a.identifier, place: a.transform,
                  points: ok ? Data(bytes: v.buffer.contents() + v.offset, count: v.count * 12) : Data(),
                  corners: ok ? Data(bytes: f.buffer.contents(), count: f.count * 12) : Data())
    }
}

// MARK: From Apple's room to loose walls on a plan

extension RoomPieces {
    init(_ r: CapturedRoom) {
        func at(_ s: CapturedRoom.Surface, _ x: Float, _ y: Float, _ z: Float = 0) -> SIMD3<Float> { let p = s.transform * SIMD4(x, y, z, 1); return SIMD3(p.x, p.y, p.z) }
        func corners(_ s: CapturedRoom.Surface) -> [SIMD3<Float>] {
            let w = s.dimensions.x / 2, h = s.dimensions.y / 2
            return s.polygonCorners.count >= 3 ? s.polygonCorners.map { at(s, $0.x, $0.y, $0.z) } : [at(s, -w, -h), at(s, w, -h), at(s, w, h), at(s, -w, h)]
        }
        // a wall can start above the floor, on a ledge: its top is counted from the floor all the same
        let ground = r.walls.flatMap(corners).map(\.y).min() ?? 0
        self.init(walls: r.walls.map { s in
            let w = s.dimensions.x / 2, tops = corners(s).map { Double($0.y - ground) * Self.feet }, high = tops.max() ?? 0
            return Wall(a: Self.plan(at(s, -w, 0)), b: Self.plan(at(s, w, 0)), height: high, lowest: tops.filter { $0 > 4 }.min(), isCurved: s.curve != nil)
        })
        floor = (r.floors.max { $0.dimensions.x * $0.dimensions.y < $1.dimensions.x * $1.dimensions.y }).map { corners($0).map(Self.plan) } ?? []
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
