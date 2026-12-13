import Foundation

private typealias G = SketchGeometry

// Scanning, from the first question to the walls of an area that is in the sketch. A scan that isn't finished belongs to the
// job, not to the history: undo takes back what was drawn, never a room that was scanned.

extension Sketcher {
    // MARK: What is scanned, and its walls

    public struct ScanSetup: Hashable, Sendable {
        public enum Purpose: Hashable, Sendable { case start, waiting, area(Int) }

        public var purpose: Purpose
        public var level: Int
        public var home: HomeKind?
        /// Inches. Nothing is filled in until Caden picks it.
        public var wall: Double?
        /// The thickness as it was typed, when it is none of the usual ones.
        public private(set) var typed = ""

        public init(purpose: Purpose, level: Int, home: HomeKind?, wall: Double?) {
            self.purpose = purpose
            self.level = level
            self.home = home
            self.wall = wall.flatMap { $0 > 0 ? $0 : nil }
            if let w = self.wall, !WallPreset.isPreset(w) { typed = SketchFormat.plain(w) }
        }

        public mutating func pick(_ inches: Double) { wall = inches; typed = "" }

        public mutating func type(_ s: String) {
            var dot = false
            typed = String(s.replacingOccurrences(of: ",", with: ".").filter { c in
                if c == "." { defer { dot = true }; return !dot }
                return ("0"..."9").contains(c)
            }.prefix(5))
            let n = Double(typed.hasSuffix(".") ? String(typed.dropLast()) : typed) ?? 0
            wall = n > 0 && n <= 30 ? n : nil
        }

        public var title: String { purpose == .start ? "Scan a level" : "Walls" }
        public var asksWall: Bool { home != .condo }
        public var missing: [String] { home == nil ? ["kind of home"] : asksWall && wall == nil ? ["wall thickness"] : [] }
        public var stillNeeded: String { missing.isEmpty ? "" : "Still needed: " + missing.joined(separator: " and ") }
        public var homeNote: String { home?.explains ?? "This decides how much wall is added to the scan, which only sees the inside." }
        public var button: String { purpose == .start ? "Start scanning" : "Done" }
    }

    /// The questions before a new scan, as far as the job can answer them: the first empty floor, or the next one up.
    public var newScan: ScanSetup {
        func bare(_ l: SketchLayer) -> Bool { !l.chain.isOpen && l.parked.isEmpty && !doc.areas.contains { $0.layer == l.id } }
        let level = bare(doc.layer) ? doc.layer.level : doc.layers.first(where: bare)?.level ?? nextLevel
        return ScanSetup(purpose: .start, level: level, home: doc.home, wall: doc.wall)
    }

    public var nextLevel: Int { (doc.layers.map(\.level).max() ?? 0) + 1 }
    public var scanLevels: [Int] { doc.layers.map(\.level).sorted() + [nextLevel] }

    /// Said when the scan will not be alone on its floor.
    public func scanNote(level: Int) -> String {
        guard let l = doc.layers.first(where: { $0.level == level }), doc.areas.contains(where: { $0.layer == l.id }) else { return "" }
        return "Level \(level) already has a sketch. The scan goes next to it, and nothing is replaced."
    }

    /// The button that scans a floor, or goes on with the one that waits.
    public var scanButton: String { doc.scan.map { "Carry on the Level \($0.level) scan" } ?? "Scan a level" }

    public var waitingSetup: ScanSetup? { doc.scan.map { ScanSetup(purpose: .waiting, level: $0.level, home: $0.home, wall: $0.wall > 0 ? $0.wall : doc.wall) } }

    public func wallSetup(area id: Int) -> ScanSetup? {
        guard let a = doc.area(id), a.hasScannedWalls, let s = a.scan else { return nil }
        return ScanSetup(purpose: .area(id), level: a.level ?? 1, home: s.home, wall: s.wall > 0 ? s.wall : doc.wall)
    }

    /// Start scanning, Done, or Done for an area that is in the sketch. Does nothing while something is missing.
    public mutating func use(_ u: ScanSetup) {
        guard u.missing.isEmpty, let home = u.home else { return }
        let wall = u.wall ?? 0
        switch u.purpose {
        case .start:
            if doc.scan != nil { return }
            calm()
            // undo must never put an older scan over this one
            forgetHistory()
            setScan(LevelScan(level: u.level, home: home, wall: wall), home: home, wall: wall)
        case .waiting:
            changeScan { $0.home = home; $0.wall = wall }
            if let s = doc.scan { setScan(s, home: home, wall: wall) }
        case let .area(id): rewall(id, home, wall)
        }
    }

    // MARK: The scan that is being made

    public mutating func changeScan(_ body: (inout LevelScan) -> Void) {
        guard var s = doc.scan else { return }
        body(&s)
        if s != doc.scan { setScan(s, home: doc.home, wall: doc.wall) }
    }

    public mutating func dropScan() { setScan(nil, home: doc.home, wall: doc.wall) }

    /// Just measured, and not named yet.
    public mutating func holdRoom(_ r: ScannedRoom, replacing: UUID? = nil) { changeScan { $0.unnamed = UnnamedRoom(room: r, replaces: replacing) } }
    public mutating func forgetHeldRoom() { changeScan { $0.unnamed = nil } }

    public mutating func addRoom(_ r: ScannedRoom) { changeScan { $0.rooms.append(r); $0.unnamed = nil } }
    /// Scanned again: the new measurements, in the same place of the list.
    public mutating func replaceRoom(_ id: UUID, with r: ScannedRoom) {
        changeScan { s in
            guard let i = s.rooms.firstIndex(where: { $0.id == id }) else { s.rooms.append(r); s.unnamed = nil; return }
            s.rooms[i] = r
            s.rooms[i].id = id
            s.unnamed = nil
        }
    }
    public mutating func nameRoom(_ id: UUID, _ kind: String) { changeScan { s in if let i = s.rooms.firstIndex(where: { $0.id == id }) { s.rooms[i].kind = kind } } }
    public mutating func dropRoom(_ id: UUID) { changeScan { $0.rooms.removeAll { $0.id == id } } }

    /// An answer on the check page. `.scan(gap:)` is the camera's, not for here.
    public mutating func answer(_ a: ScanCheck.Action, _ check: ScanCheck) {
        changeScan { s in
            switch a {
            case .scan: break
            case let .answer(gap, answer):
                guard check.shape.open.indices.contains(gap) else { return }
                let g = check.shape.open[gap], p = check.shape.raw(g.middle)
                s.answers.append(GapAnswer(spot: SketchPoint(G.r6(p.x), G.r6(p.y)), answer: answer, size: ScanMath.tenth(g.region.squareFeet)))
            case let .ceiling(room, low): if s.rooms.indices.contains(room) { s.rooms[room].low = low }
            case let .takeBack(i): if s.answers.indices.contains(i) { s.answers.remove(at: i) }
            case let .takeBackCeiling(room): if s.rooms.indices.contains(room) { s.rooms[room].low = nil }
            }
        }
    }

    /// Marks a wall as shared with a neighbor, or takes the mark off.
    public mutating func toggleShared(_ wall: ScanShape.Wall, _ shape: ScanShape) {
        changeScan { s in
            let now = shape.sharedWall(wall)
            let rest = s.shared.filter { k in
                let along = k.outX * now.outX + k.outY * now.outY > 0.99
                return !(along && abs((k.spot.x - now.spot.x) * now.outX + (k.spot.y - now.spot.y) * now.outY) < 0.5)
            }
            s.shared = rest.count < s.shared.count ? rest : rest + [now]
        }
    }

    /// Puts the scan in the sketch, and asks what it is with the likely answers filled in.
    public mutating func placeScan() {
        guard let scan = doc.scan, ScanCheck(doc, own: ownLabels)?.needs.isEmpty == true else { return }
        calm()
        var d = doc
        guard let put = d.placeScan(own: ownLabels) else { return }
        change(d)
        mode = .modify
        zoom = nil
        cursor = nil
        selectedArea = put.id
        if let a = doc.area(put.id), a.scope == nil {
            var q = Question(a)
            q.scope = .above
            q.finish = .finished
            q.level = scan.level
            q.why = "From the scan: \(scan.roomCount). Check these answers, then Done."
            question = q
            sheet = .question
        }
        if put.over.isEmpty { return }
        flash("Placed over \(put.over)\(put.turned ? " and turned to fit it" : ""). Drag it to line it up.")
    }

    // MARK: The walls of a scanned area

    /// A taped length next to what the scan says, waiting for a choice.
    public struct Tape: Hashable, Sendable {
        public var side: Side, length: Double
    }

    /// The picked wall, if it came from a scan.
    public var scannedWall: (wall: ScannedWall, area: AreaScan, length: Double)? {
        guard let sel = selectedSide, let a = doc.area(sel.area), let mark = a.scan, a.points.indices.contains(sel.wall),
              let w = a.points[sel.wall].scanned, let s = side else { return nil }
        return (w, mark, s.length)
    }

    public var shownTape: Tape? { mode == .modify && tape?.side == selectedSide ? tape : nil }

    /// "5.5″", "2.75″" or "None"
    public var addedText: String {
        guard let s = scannedWall else { return "" }
        return s.wall.added == .none ? "None" : WallPreset.text(s.wall.added.feet(s.area.wall) * 12)
    }

    /// "The scan said 36'." Empty while the wall is as long as the scan has it.
    public var scanSaid: String {
        guard let s = scannedWall, let was = s.wall.length, abs(was - s.length) > 0.04 else { return "" }
        return (s.wall.taped.map { abs($0 - s.length) < 0.04 } == true ? "Taped. " : "") + "The scan said \(SketchFormat.length(was))."
    }

    /// "Tape 35.8' · Scan 36'", "Your tape is 0.2' shorter than the scan.", "Keep scan"
    public var tapeWords: (title: String, detail: String, keep: String)? {
        guard let t = shownTape, let s = scannedWall else { return nil }
        let scan = s.wall.length ?? s.length, d = ScanMath.tenth(abs(t.length - scan))
        let says = d < 0.05 ? "the same." : SketchFormat.length(d) + (t.length > scan ? " longer" : " shorter") + " than the scan."
        return ("Tape \(SketchFormat.length(t.length)) · Scan \(SketchFormat.length(scan))", "Your tape is " + says,
                abs(scan - s.length) < 0.04 ? "Keep scan" : "Keep \(SketchFormat.length(s.length))")
    }

    public mutating func keepScan() { tape = nil }
    public mutating func useTape() { if let t = shownTape { fitLength(t.length, taped: true) } }

    /// A new length for a wall of a scanned area. Its shape stays closed.
    mutating func fitLength(_ n: Double, taped: Bool) {
        guard let sel = selectedSide, let id = sel.area, let s = side else { return }
        input = ""
        tape = nil
        if abs(s.length - n) < 1e-6 { return }
        guard let d = doc.fitted(id, wall: sel.wall, to: n, taped: taped) else { return flash(Self.tooFar) }
        let was = doc.gaps()
        change(d)
        tell(d.left(by: id, since: was))
    }

    /// The picked wall gets its full thickness, half of it, or nothing.
    public mutating func setAdded(_ w: WallAdded) {
        guard let sel = selectedSide, let id = sel.area, let s = scannedWall, s.wall.added != w, let a = doc.area(id) else { return }
        input = ""
        tape = nil
        guard let d = doc.reseated(id, added: a.points.indices.map { $0 == sel.wall ? w : a.points[$0].scanned?.added }, wall: s.area.wall) else { return flash(Self.tooFar) }
        let was = doc.gaps()
        change(d)
        tell(d.left(by: id, since: was))
    }

    private mutating func rewall(_ id: Int, _ home: HomeKind, _ wall: Double) {
        guard let a = doc.area(id), let mark = a.scan else { return }
        let added = a.points.map { p -> WallAdded? in
            guard let now = p.scanned?.added else { return nil }
            return home == .condo ? WallAdded.none : mark.home == .condo ? .full : home != .townhome && now == .half ? .full : now
        }
        guard var d = doc.reseated(id, added: added, wall: wall) else { return flash(Self.tooFar) }
        // the garage and the other areas cut out of the same scan have the same walls
        for i in d.areas.indices where d.areas[i].scan != nil && d.areas[i].layer == a.layer {
            if d.areas[i].id == id || (!d.areas[i].hasScannedWalls && SketchDoc.shared(d.areas[i].points, d.area(id)!.points) > 0.5) {
                d.areas[i].scan!.home = home
                d.areas[i].scan!.wall = wall
            }
        }
        d.home = home
        d.wall = wall
        if d == doc { return }
        let was = doc.gaps()
        change(d)
        tell(d.left(by: id, since: was))
    }

    static let tooFar = "Too far: the outline would fold over itself"
}
