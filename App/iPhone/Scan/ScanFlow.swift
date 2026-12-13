#if os(iOS)
import CadenCasaCore
import Observation
import UIKit

/// The scan of one floor from camera to check page: which page is up, and what its buttons do. Rooms go straight into the
/// job, one by one, so nothing is lost when the app is closed.
@MainActor @Observable
final class ScanFlow {
    enum Step: Equatable { case live, room, paused, check }
    enum Camera: Equatable { case starting, finding, scanning, working }

    private(set) var step: Step { didSet { stayAwake(); if step == .room || step == .paused { sheet = step } } }
    /// The sheet that is up, or was: it keeps its looks while it slides away.
    private(set) var sheet = Step.paused
    private(set) var camera = Camera.starting
    private(set) var live = RoomPieces()
    private(set) var isClosed = false
    /// Where the phone is and points. It stays from one room to the next.
    private(set) var pose: ScanPose?
    /// The small map stays big from room to room.
    var mapIsBig = false
    private var advice = ""
    /// Why the scan stopped, when it stopped by itself.
    private(set) var note = ""
    /// The phone can't find its place again.
    private(set) var isLost = false

    /// The room on the room page, and the saved room it is or will replace.
    private(set) var room: ScannedRoom?
    private(set) var saved: UUID?
    private(set) var isNew = true
    private(set) var roomTitle = ""
    /// Next room and Done with level, or just Done.
    private(set) var asksWhatNext = true
    var picked = ""
    var showsAll = false
    /// The space that was missed and is being scanned now.
    private var gap: [SketchPoint]?

    let store: SketchStore
    @ObservationIgnored private let save: () -> Void
    @ObservationIgnored private let leave: (_ toSketch: Bool) -> Void
    @ObservationIgnored private var eye: (any RoomCamera)?

    init(_ store: SketchStore, save: @escaping () -> Void, leave: @escaping (_ toSketch: Bool) -> Void) {
        self.store = store
        self.save = save
        self.leave = leave
        step = store.s.doc.scan?.rooms.isEmpty == false ? .paused : .live
    }

    static var isPossible: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        LidarCamera.isSupported
        #endif
    }

    var scan: LevelScan? { store.s.doc.scan }
    var rooms: [ScannedRoom] { scan?.rooms ?? [] }
    var names: [String] { store.s.doc.scanNames(own: store.s.ownLabels) }
    var cameraView: UIView? { eye?.view }

    /// Called when the page appears.
    func begin() {
        guard let scan, eye == nil, Self.isPossible else { return }
        stayAwake()
        ScanMemory.tidy()
        #if targetEnvironment(simulator)
        let camera = PretendCamera(hasRooms: !scan.rooms.isEmpty || scan.unnamed != nil) { [weak self] in self?.pretend() ?? SampleHouse.rooms(level: 1)[0] }
        #else
        let camera = LidarCamera(scan: scan.id, hasRooms: !scan.rooms.isEmpty || scan.unnamed != nil)
        #endif
        camera.onEvent = { [weak self] in self?.hear($0) }
        eye = camera
        if let u = scan.unnamed {
            // the app was closed before this room had its label
            saved = u.replaces
            show(u.room)
        } else if step == .live { start() }
    }

    /// The screen may only turn off where nothing is being scanned.
    private func stayAwake() { UIApplication.shared.isIdleTimerDisabled = step == .live || step == .room && isNew }

    /// Called when the page is gone.
    func end() {
        UIApplication.shared.isIdleTimerDisabled = false
        eye?.end()
        eye = nil
    }

    #if targetEnvironment(simulator)
    private func pretend() -> ScannedRoom {
        let all = SampleHouse.rooms(level: scan?.level ?? 1)
        if let gap { return ScannedRoom(outline: gap, ceiling: all[0].ceiling) }
        var r = all[(saved.flatMap { id in rooms.firstIndex { $0.id == id } } ?? rooms.count) % all.count]
        // the phone is never held quite straight
        r.id = UUID()
        r.outline = r.outline.map { ScannedRoom.turned($0, 8) }
        return r
    }
    #endif

    // MARK: The camera

    private func start(afresh: Bool = false) {
        step = .live
        camera = .starting
        live = RoomPieces()
        isClosed = false
        advice = ""
        note = ""
        isLost = false
        if let eye { eye.scan(afresh: afresh) } else {
            note = "This iPhone can’t scan rooms. It needs a LiDAR scanner."
            step = .paused
        }
    }

    private func hear(_ e: CameraEvent) {
        switch e {
        case .scanning: camera = .scanning
        case .finding:
            camera = .finding
            pose = nil
        case let .at(p): pose = p?.following(pose)
        case let .tip(t): advice = t
        case let .sees(p):
            live = p
            isClosed = p.isClosed
        case let .finished(r, why):
            note = why
            guard let r else {
                note = why.isEmpty ? "That room couldn’t be worked out. Walk around it once more." : why
                step = .paused
                return
            }
            store.run { $0.holdRoom(r, replacing: saved) }
            save()
            show(r)
        case let .stopped(why):
            note = why
            step = .paused
        case .lost:
            isLost = true
            step = .paused
        }
    }

    var title: String { scan.map { "Level \($0.level) · Room \((saved.flatMap { id in rooms.firstIndex { $0.id == id } } ?? rooms.count) + 1)" } ?? "" }
    var savedText: String { rooms.isEmpty ? "" : scan!.roomCount + " saved" }

    var tip: String {
        switch camera {
        case .starting: return "Starting the camera"
        case .finding: return "Point at the walls of \(lastRoom)."
        case .working: return "Working out the room"
        case .scanning: break
        }
        if !advice.isEmpty { return advice }
        if isClosed { return "Every wall is closed." }
        switch live.walls.count {
        case 0: return rooms.isEmpty || gap != nil || saved != nil ? "Point at a wall, then walk slowly around the room." : "Walk into the next room. Keep the phone up on the way."
        case 1, 2: return "Keep the floor and the corners in view."
        default: return live.saw.contains(.toilet) ? "Mirror: point at its frame, not into it." : "Now the walls you haven’t seen yet."
        }
    }

    /// The saved rooms on the small map: not the one that is being scanned again.
    var mapRooms: [[SketchPoint]] { rooms.filter { $0.id != saved }.map(\.outline) }

    var canFinish: Bool { camera == .scanning && !live.walls.isEmpty }
    func finishRoom() { if canFinish { camera = .working; eye?.finish() } }

    func pause() {
        eye?.drop()
        note = ""
        step = .paused
    }

    // MARK: One room

    private func show(_ r: ScannedRoom) {
        room = r
        isNew = true
        roomTitle = "What is this room?"
        asksWhatNext = saved == nil && gap == nil
        showsAll = false
        picked = rooms.first { $0.id == saved }?.kind ?? r.guess.kind
        step = .room
    }

    /// A room that was tapped on the plan.
    func open(_ i: Int) {
        guard rooms.indices.contains(i) else { return }
        room = rooms[i]
        saved = rooms[i].id
        isNew = false
        roomTitle = names[i]
        asksWhatNext = false
        showsAll = false
        picked = rooms[i].kind
        step = .room
    }

    var roomWhy: String { picked == ScannedRoom.garage ? "Its own area, not living area." : isNew ? room?.guess.why ?? "" : "" }
    var labels: [String] { room?.labelChoices(all: showsAll, own: store.s.ownLabels, picked: picked) ?? [] }

    private func keepRoom() -> Bool {
        guard step == .room, var r = room, !picked.isEmpty else { return false }
        r.kind = picked
        if !isNew { store.run { $0.nameRoom(r.id, picked) } }
        else if let saved { store.run { $0.replaceRoom(saved, with: r) } }
        else { store.run { $0.addRoom(r) } }
        save()
        saved = nil
        gap = nil
        return true
    }

    func nextRoom() { if keepRoom() { start() } }
    func doneWithLevel() { if keepRoom() { step = .check } }

    /// A room that was just scanned is measured once more. A saved one stays until the new one is done.
    func scanAgain() {
        store.run { $0.forgetHeldRoom() }
        start(afresh: true)
    }

    func removeRoom() {
        guard let saved else { return }
        store.run { $0.dropRoom(saved) }
        save()
        self.saved = nil
        step = rooms.isEmpty ? .paused : .check
    }

    // MARK: Paused

    var lastRoom: String { names.last.map { $0 == ScannedRoom.noLabel ? "the last room" : $0 } ?? "the last room" }
    var pausedSub: String { scan.map { rooms.isEmpty ? "Nothing saved yet" : $0.roomCount + " saved on Level \($0.level)" } ?? "" }
    var pausedText: String {
        isLost ? "This iPhone doesn’t remember the place, so new rooms can’t be lined up with these. Put them in the sketch, then scan the rest. It goes next to them."
            : "Go back to \(lastRoom), shown in blue, and point the phone at its walls. The scan picks up from there."
    }

    func keepScanning() { start() }
    func checkLevel() {
        saved = nil
        gap = nil
        step = .check
    }

    func finishLater() { leave(false) }

    func dropScan() {
        store.run { $0.dropScan() }
        save()
        leave(false)
    }

    // MARK: The check page

    func press(_ a: ScanCheck.Action, _ check: ScanCheck) {
        if case let .scan(i) = a {
            gap = check.shape.open[i].outline.map(check.shape.raw)
            return start()
        }
        store.run { $0.answer(a, check) }
        save()
    }

    func share(_ w: ScanShape.Wall, _ check: ScanCheck) {
        store.run { $0.toggleShared(w, check.shape) }
        save()
    }

    func scanMore() { start() }

    func place() {
        store.run { $0.placeScan() }
        guard scan == nil else { return }
        save()
        leave(true)
    }
}
#endif
