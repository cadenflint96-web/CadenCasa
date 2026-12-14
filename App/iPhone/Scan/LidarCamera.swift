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
/// The room scanner starts ARKit with settings of its own, without ARKit's net and without the depth (seen on Caden's iPhone,
/// iOS 27.3). So the depth is asked for again once it runs, and until it comes the net is woven from what the scanner found.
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
    /// Rooms started so far, so a room that is worked out too late is not taken for the one after it. And the wait for the
    /// room that is being worked out, which must not last forever.
    private var round = 0, limit: Task<Void, Never>?, isWorking = false, wasHot = false
    private var away: (any NSObjectProtocol)?
    private var eyes: Task<Void, Never>?
    /// What the scanner has found in this room so far.
    private var found: FoundRoom?
    /// Pictures in a row that came without depth, and whether asking for it makes sense at all.
    private var dark = 0, mayAsk = ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth), asked = 0.0
    /// For the note in the scan's folder: looks the net got from the LiDAR and from what was found, and what happened when.
    private var fromLidar = 0, fromFound = 0, log: [String] = []
    private let born = ProcessInfo.processInfo.systemUptime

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
        limitWork()
    }

    /// Stopping the scanner and working out the room take a second or two. After half a minute they won't come any more:
    /// the room is given up, so the page doesn't wait forever. The rooms before it are saved already.
    private func limitWork() {
        limit?.cancel()
        let mine = round
        limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard let self, !Task.isCancelled, self.doing == .finishing, self.round == mine else { return }
            self.watch?.cancel()
            // when the scanner never said it stopped, its word may still come: it must not be taken for the next room's
            self.doing = self.isWorking ? .nothing : .dropping
            self.jot("gave up on this room after 30 s, " + (self.isWorking ? "it was being worked out" : "the scanner did not stop"))
            self.onEvent?(.stopped("Working out this room took too long. Scan it again. The rooms before it are saved."))
        }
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
        limit?.cancel()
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
                // a hot phone gets fewer looks: the net is only for the eye, the measuring is the scanner's
                let hot = ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical
                try? await Task.sleep(for: .seconds(hot ? 0.3 : 0.09))
                guard let self, !Task.isCancelled else { return }
                guard self.doing == .scanning, let f = self.ar.currentFrame, f.timestamp != last else { continue }
                if hot != self.wasHot {
                    self.wasHot = hot
                    self.jot(hot ? "the phone is hot: the net gets a look three times a second" : "the phone cooled down: ten looks a second again")
                }
                self.point(f.camera)
                // where the phone isn't sure of its place, the net would end up beside the walls
                guard case .normal = f.camera.trackingState else { continue }
                last = f.timestamp
                self.look(at: f)
            }
        }
    }

    /// For the small map. A dark or fast moment makes the place less sure, but it is still about right.
    private func point(_ c: ARCamera) {
        switch c.trackingState {
        case .notAvailable, .limited(.initializing), .limited(.relocalizing): onEvent?(.at(nil))
        default:
            // the camera's own x runs from the top of the phone to its bottom, and it looks against its z
            let t = c.transform, x = t.columns.0, z = t.columns.2, p = t.columns.3
            onEvent?(.at(ScanPose(place: [p.x, p.y, p.z], looking: -[z.x, z.y, z.z], top: -[x.x, x.y, x.z])))
        }
    }

    private func look(at f: ARFrame) {
        if let look = DepthLook(f) {
            if dark > 0 || fromLidar == 0 { jot("depth is there, after \(dark) pictures without") }
            dark = 0
            fromLidar += 1
            return net.add { look }
        }
        dark += 1
        askForDepth()
        guard let found else { return }
        fromFound += 1
        // a small picture is enough: its dots are closer together than the mesh of the net
        let k = f.camera.intrinsics, w = 160, s = Float(w) / Float(f.camera.imageResolution.width), h = Int(Float(f.camera.imageResolution.height) * s), place = f.camera.transform
        net.add { found.look(width: w, height: h, focal: [k.columns.0.x * s, k.columns.1.y * s], middle: [(k.columns.2.x + 0.5) * s - 0.5, (k.columns.2.y + 0.5) * s - 0.5], place: place) }
    }

    /// Apple's own scan view gets the depth while the room scanner runs, so the two go together. Everything else stays the way
    /// the scanner set it. Asked twice, because the scanner may still have been starting the first time.
    private func askForDepth() {
        if dark == 80, mayAsk { mayAsk = false; jot("no depth, gave up: \(now)") }
        guard mayAsk, dark == 8 || dark == 40, let c = ar.configuration?.copy() as? ARWorldTrackingConfiguration else { return }
        jot("no depth: \(now)")
        c.frameSemantics.insert(.sceneDepth)
        // it already found its place and must not look for it again
        c.initialWorldMap = nil
        asked = ProcessInfo.processInfo.systemUptime
        ar.run(c)
        jot("asked for depth: \(now)")
    }

    /// ARKit's settings at this moment, for the note.
    private var now: String {
        guard let c = ar.configuration else { return "no settings" }
        return "\(type(of: c)), semantics \(c.frameSemantics.rawValue), mesh \((c as? ARWorldTrackingConfiguration)?.sceneReconstruction.rawValue ?? 0), \(c.videoFormat.imageResolution), \(c.videoFormat.framesPerSecond) a second"
    }

    /// Writes down whether the net works, for when it can't be seen: next to the measurements, on this iPhone only.
    private func jot(_ t: String) {
        log.append(String(format: "%.1f ", ProcessInfo.processInfo.systemUptime - born) + t)
        try? memory.write(Data((log.joined(separator: "\n") + "\n").utf8), to: "net.txt")
    }

    private func noteNet() {
        jot("room done. Looks from the LiDAR: \(fromLidar), from what was found: \(fromFound), woven: \(net.looks), pieces: \(net.count), slowest: \(net.slowest), walls found: \(found?.walls.count ?? 0)")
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
            var check = PlaceCheck(start: start)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.2))
                guard let self, self.doing == .finding, !Task.isCancelled else { return }
                var sure: Double?
                if let f = self.ar.currentFrame, case .normal = f.camera.trackingState { sure = f.timestamp }
                switch check.ask(now: ProcessInfo.processInfo.systemUptime, sure: sure) {
                case .waiting: continue
                case .found: self.run(); return
                case .gaveUp:
                    // looking on forever would only heat the phone: the page says where to stand and offers to try again
                    self.doing = .nothing
                    self.ar.pause()
                    self.jot("did not find its place in \(Int(PlaceCheck.patience)) s")
                    self.onEvent?(.stopped("The iPhone didn’t find its place again."))
                    return
                }
            }
        }
    }

    private func run() {
        var c = RoomCaptureSession.Configuration()
        c.isCoachingEnabled = false
        knowsPlace = true
        doing = .scanning
        round += 1
        isWorking = false
        limit?.cancel()
        found = nil
        dark = 0
        capture.run(configuration: c)
        jot("room started: \(now)")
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
        if doing == .finding {
            // it was still looking for its place: that starts over, and the time away doesn't count against it
            watch?.cancel()
            doing = .nothing
            ar.pause()
            onEvent?(.stopped("The camera was interrupted."))
            return
        }
        guard knowsPlace else { return }
        knowsPlace = false
        if doing == .scanning {
            // it stays "dropping" until the scanner says it stopped. Its word comes a moment later, and would otherwise be
            // taken for the end of the next room.
            doing = .dropping
            watch?.cancel()
            capture.stop(pauseARSession: true)
            onEvent?(.stopped("The camera was interrupted."))
        }
    }

    // MARK: What the scanner says

    private func hear(_ e: Ears.Word) {
        switch e {
        case let .sees(pieces, faces, room):
            guard doing == .scanning else { break }
            found = room
            net.outline(faces)
            onEvent?(.sees(pieces))
        case let .tip(t): if doing == .scanning { onEvent?(.tip(t)) }
        case let .ended(data, error):
            switch doing {
            case .finishing: build(data, note: "")
            case .scanning where error != nil && mayAsk && ProcessInfo.processInfo.systemUptime - asked < 5:
                // it did not take the new settings: the room matters more than the net
                mayAsk = false
                jot("the scanner stopped after asking for depth: \(error.map(String.init(describing:)) ?? "")")
                run()
            case .scanning:
                // it stopped by itself: what it has may still be a whole room
                doing = .finishing
                limitWork()
                build(data, note: error.map(Self.words) ?? "The scanner stopped by itself.")
            case .dropping: doing = .nothing
            case .nothing, .starting, .finding: break
            }
        }
    }

    private func build(_ data: CapturedRoomData, note: String) {
        watch?.cancel()
        noteNet()
        isWorking = true
        let mine = round
        Task {
            let built = await Task.detached { try? await RoomBuilder(options: []).capturedRoom(from: data) }.value
            // given up in the meantime, or the page is gone: this room is nobody's any more
            guard mine == round, doing == .finishing else { return jot("a room was worked out too late and left out") }
            limit?.cancel()
            let room = built.flatMap { RoomPieces($0).room }
            if let built {
                let pieces = RoomPieces(built)
                jot("walls: \(pieces.walls.count), tops seen: \(pieces.walls.filter(\.topSeen).count), heights in ft: " + pieces.walls.map { String(format: "%.1f", $0.height) }.joined(separator: " "))
            }
            if let built, let room {
                hasRooms = true
                let memory = memory
                Task.detached { if let d = try? JSONEncoder().encode(built) { try? memory.write(d, to: room.id.uuidString + ".json") } }
                remember()
            }
            doing = .nothing
            onEvent?(.finished(room, note: note))
        }
    }

    /// Saves what the place looks like, so the scan can go on after a break or when the app was closed.
    private func remember() {
        let memory = memory
        ar.getCurrentWorldMap { map, error in
            do {
                guard let map else { throw error ?? CocoaError(.fileWriteUnknown) }
                try memory.write(NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true), to: memory.place.lastPathComponent)
            } catch {
                // the place as it was after an earlier room is still there, if there was one
                let why = String(describing: error)
                Task { @MainActor [weak self] in self?.jot("the place could not be saved: \(why)") }
            }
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
    enum Word: Sendable { case sees(RoomPieces, [[SIMD3<Float>]], FoundRoom), tip(String), ended(CapturedRoomData, (any Error)?) }

    @MainActor var heard: ((Word) -> Void)?

    @MainActor init() {}

    private func say(_ w: Word) { DispatchQueue.main.async { MainActor.assumeIsolated { self.heard?(w) } } }

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        say(.sees(RoomPieces(room), (room.walls + room.doors + room.windows + room.openings).map(\.corners), FoundRoom(room)))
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
        guard let d = f.sceneDepth ?? f.smoothedSceneDepth, CVPixelBufferGetPixelFormatType(d.depthMap) == kCVPixelFormatType_DepthFloat32 else { return nil }
        func rows<T>(_ b: CVPixelBuffer, _: T.Type) -> [T] {
            CVPixelBufferLockBaseAddress(b, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(b) else { return [] }
            let w = CVPixelBufferGetWidth(b), row = CVPixelBufferGetBytesPerRow(b)
            return (0..<CVPixelBufferGetHeight(b)).flatMap { UnsafeBufferPointer(start: (base + $0 * row).assumingMemoryBound(to: T.self), count: w) }
        }
        let w = CVPixelBufferGetWidth(d.depthMap), k = f.camera.intrinsics, s = Float(w) / Float(f.camera.imageResolution.width), meters = rows(d.depthMap, Float.self)
        // without word on how sure it is, every dot is taken as fair
        let trust = d.confidenceMap.map { rows($0, UInt8.self) } ?? Array(repeating: 1, count: meters.count)
        self.init(width: w, height: CVPixelBufferGetHeight(d.depthMap), meters: meters, trust: trust,
                  focal: [k.columns.0.x * s, k.columns.1.y * s], middle: [(k.columns.2.x + 0.5) * s - 0.5, (k.columns.2.y + 0.5) * s - 0.5], place: f.camera.transform)
    }
}

private extension FoundRoom {
    init(_ r: CapturedRoom) {
        func box(_ s: CapturedRoom.Surface) -> Box { Box(place: s.transform, size: [s.dimensions.x, s.dimensions.y, 0]) }
        let open = r.doors.filter { if case .door(isOpen: true) = $0.category { true } else { false } }
        self.init(walls: r.walls.map(box), holes: (r.openings + open).map(box), things: r.objects.map { Box(place: $0.transform, size: $0.dimensions) })
        if r.floors.isEmpty { things += [Box(floorUnder: r.walls.flatMap(\.corners))].compactMap { $0 } } else { things += r.floors.map(box) }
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
            return Wall(a: Self.plan(s.at([-w, 0, 0])), b: Self.plan(s.at([w, 0, 0])), height: high, lowest: tops.filter { $0 > 4 }.min(), isCurved: s.curve != nil,
                        topSeen: s.completedEdges.contains(.top))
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
