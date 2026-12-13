import CoreGraphics
import Foundation

private typealias G = SketchGeometry

// Cursor, walls, areas and copies.

extension Sketcher {
    // MARK: Cursor

    /// Number and arrow moves exactly that far. An arrow alone jumps to the nearest corner that way.
    mutating func moveCursor(_ degrees: Double) {
        guard let c = cursor else { return }
        let u = G.unit(degrees)
        if let n = typedNumber, n > 0 {
            cursor = SketchPoint(G.r6(c.x + u.x * n), G.r6(c.y + u.y * n))
            input = ""
            return
        }
        if !input.isEmpty { return flash("Type how far first") }
        var best: SketchPoint?, least = Double.infinity
        for p in doc.corners(ghosts: showOthers) {
            let d = G.dist(p, c)
            if d < G.snap { continue }
            let along = ((p.x - c.x) * u.x + (p.y - c.y) * u.y) / d
            if along < 0.7071 { continue }
            let cost = d * (2 - along)
            if cost < least - 1e-9 { least = cost; best = p }
        }
        guard let best else { return flash("No corner that way. Type a number to move that far.") }
        cursor = SketchPoint(best.x, best.y)
    }

    /// A tap in Cursor: onto a corner, else onto a wall at a half foot along it, else the nearest half foot.
    package mutating func placeCursor(_ p: CGPoint, _ g: SketchScale) {
        let f = g.feet(p), here = SketchPoint(p.x, p.y)
        func flat(_ q: SketchPoint) -> SketchPoint { let s = g.screen(q); return SketchPoint(s.x, s.y) }
        var best: SketchPoint?, least = 24.0
        for c in doc.corners(ghosts: showOthers) {
            let d = G.dist(flat(c), here)
            if d < least { least = d; best = c }
        }
        if best == nil {
            least = 14
            for a in doc.onLayer() {
                for w in G.walls(a.points) {
                    let d = G.distSeg(here, flat(w.a), flat(w.b))
                    if d >= least { continue }
                    let l = G.dist(w.a, w.b), dx = (w.b.x - w.a.x) / l, dy = (w.b.y - w.a.y) / l
                    let t = max(0, min(l, G.round0(((f.x - w.a.x) * dx + (f.y - w.a.y) * dy) * 2) / 2))
                    least = d
                    best = SketchPoint(G.r6(w.a.x + dx * t), G.r6(w.a.y + dy * t))
                }
            }
        }
        cursor = best.map { SketchPoint($0.x, $0.y) } ?? SketchPoint(G.round0(f.x * 2) / 2 + 0, G.round0(f.y * 2) / 2 + 0)
        input = ""
    }

    /// Start drawing from the cursor. An open outline is never thrown away: on one of its ends the pen carries on from there;
    /// anywhere else it stays open (parked) until the cursor goes back to an end.
    public mutating func commitCursor() {
        let spot = cursor, pen = doc.pen
        calm()
        mode = .draw
        cursor = nil
        guard let c = spot, !G.near(pen, c) else { return }
        var message = ""
        edit { d in
            var layer = d.layer
            let ch = layer.chain
            if ch.isOpen, G.near(ch.points[0], c) {
                layer.chain.points = G.reversed(ch.points)
                message = "Carrying on from the other end"
            } else if let k = layer.parked.firstIndex(where: { G.near($0.points[0], c) || G.near($0.points[$0.points.count - 1], c) }) {
                var back = layer.parked.remove(at: k)
                if G.near(back.points[0], c) { back.points = G.reversed(back.points) }
                if ch.isOpen { layer.parked.append(ch) }
                layer.chain = back
                message = "Picked up the open outline again"
            } else {
                if ch.isOpen {
                    layer.parked.append(ch)
                    message = "The open outline stays open. Put the cursor on one of its ends to finish it."
                }
                layer.chain = SketchChain([SketchPoint(c.x, c.y)])
            }
            d.layer = layer
        }
        if !message.isEmpty { flash(message) }
    }

    // MARK: One wall

    public struct SideInfo: Sendable {
        public var a: SketchPoint, b: SketchPoint
        public var length: Double { G.dist(a, b) }
        public var hidden: Bool { a.hidden }
        public var isSlanted: Bool { abs(a.x - b.x) > G.snap && abs(a.y - b.y) > G.snap }
    }

    public static func points(_ doc: SketchDoc, _ side: Side) -> [SketchPoint]? {
        side.area == nil ? doc.layer.chain.points : doc.area(side.area)?.points
    }

    public static func info(_ doc: SketchDoc, _ side: Side) -> SideInfo? {
        guard let pts = points(doc, side), pts.indices.contains(side.wall), side.area != nil || side.wall + 1 < pts.count else { return nil }
        return SideInfo(a: pts[side.wall], b: pts[(side.wall + 1) % pts.count])
    }

    /// The picked wall.
    public var side: SideInfo? { selectedSide.flatMap { Self.info(doc, $0) } }

    /// The wall under a finger or the mouse.
    package func side(at p: CGPoint, _ g: SketchScale) -> Side? {
        // a finger's width, but less inside a small area, so its middle still picks the area
        let id = area(at: g.feet(p)), most = reach(16)
        var least = most, best: Side?
        if let q = doc.area(id)?.points.map(g.screen) {
            let w = q.map(\.x).max()! - q.map(\.x).min()!, h = q.map(\.y).max()! - q.map(\.y).min()!
            least = max(5, min(most, w * 0.22, h * 0.22))
        }
        func test(_ pts: [SketchPoint], closed: Bool, _ area: Int?) {
            for (i, w) in G.walls(pts.map { let s = g.screen($0); return SketchPoint(s.x, s.y) }, closed: closed).enumerated() {
                let d = G.distSeg(SketchPoint(p.x, p.y), w.a, w.b)
                // two areas share this wall: the one under the finger
                if d < least - 0.01 || (d < least + 0.01 && area == id) { least = d; best = Side(area: area, wall: i) }
            }
        }
        if doc.layer.chain.isOpen { test(doc.layer.chain.points, closed: false, nil) }
        for a in doc.onLayer() { test(a.points, closed: true, a.id) }
        return best
    }

    /// The smallest area at a spot.
    package func area(at f: SketchPoint) -> Int? {
        doc.onLayer().filter { G.inside(f, $0.points) }.min { $0.size < $1.size }?.id
    }

    /// A new length for the picked wall. On a closed area this opens the outline again: the walls after it shift, and the
    /// dotted line shows what is left to fix. Nothing is closed by guessing.
    public mutating func setLength(_ n: Double) {
        guard let sel = selectedSide, n > 0, let s = side, s.length > 0 else { return }
        if doc.area(sel.area)?.scan != nil {
            // first the difference between the tape and the scan, then the choice
            guard scannedWall != nil else { return fitLength(n, taped: false) }
            tape = Tape(side: sel, length: n)
            input = ""
            return
        }
        if sel.area != nil, doc.layer.chain.isOpen { return flash("Close the open outline first") }
        if n < G.snap { return flash(Self.tooShort) }
        input = ""
        if sel.area != nil, abs(s.length - n) < 0.005 { return }
        var d = doc, pts = d.layer.chain.points, start = sel.wall
        if let id = sel.area, let i = d.index(of: id) {
            // what leans on this area now, so a gap can be told once it is closed again
            let leaning = d.leaning(on: G.faces(d.areas[i].points), of: d.areas[i])
            let area = d.areas.remove(at: i)
            pts = Array(area.points[sel.wall...] + area.points[..<sel.wall])
            start = 0
            d.note(leaning)
            d.layer.chain.reopened = area
        }
        let a = pts[start], b = pts[start + 1], k = n / G.dist(a, b)
        let dx = a.x + (b.x - a.x) * k - b.x, dy = a.y + (b.y - a.y) * k - b.y
        for i in (start + 1)..<pts.count {
            pts[i].x = G.r6(pts[i].x + dx)
            pts[i].y = G.r6(pts[i].y + dy)
        }
        d.layer.chain.points = pts
        changeWall(d, picked: Side(area: nil, wall: start))
        if sel.area != nil { flash("The outline is open again. The dotted line shows what is left to fix.") }
    }

    public mutating func nudge(_ d: Double) {
        guard let side, let sel = selectedSide else { return }
        let n = max(0.1, G.round0((side.length + d) * 10) / 10)
        if doc.area(sel.area)?.scan != nil { fitLength(n, taped: false) } else { setLength(n) }
    }

    /// A copy of the sketch with the wall moved, or nil when the outline would fold over itself.
    func moved(_ sel: Side, by off: Double) -> (doc: SketchDoc, side: Side, left: [Left])? {
        guard let pts = Self.points(doc, sel), let r = G.slide(pts, wall: sel.wall, by: off, closed: sel.area != nil) else { return nil }
        var d = doc
        guard let id = sel.area, let i = d.index(of: id) else {
            d.layer.chain.points = r.points
            return (d, Side(area: nil, wall: r.wall), [])
        }
        // whatever lay against this wall stays where it is
        let leaning = d.leaning(on: [G.faces(pts)[sel.wall]], of: d.areas[i])
        d.refindWalls(of: id, before: pts, after: r.points)
        d.areas[i].points = r.points
        d.note(leaning)
        d.sweepGaps()
        return (d, Side(area: id, wall: r.wall), d.left(by: id, since: doc.gaps()))
    }

    /// The message when a moved wall leaves a neighbour behind.
    mutating func tell(_ left: [Left]) {
        guard let first = left.first else { return }
        flash(left.count == 1 ? "\(doc.area(first.id)?.name ?? "") stayed put. There is now a \(SketchFormat.length(first.distance)) gap."
              : "\(left.count) areas stayed put. Check the gaps.")
    }

    // MARK: Whole areas

    /// The areas that move when the picked one does.
    public var movingAreas: [Int] { selectedArea.map { doc.group(of: $0, alone: alone) } ?? [] }

    /// How many more come along when it does not move alone.
    public var touchingCount: Int {
        guard mode == .modify, let id = selectedArea else { return 0 }
        return doc.group(of: id, alone: false).count - doc.group(of: id, alone: true).count
    }

    mutating func moveSelection(_ degrees: Double) {
        if selectedSide == nil, selectedArea == nil { return flash("Tap a wall or an area first") }
        guard let n = typedNumber, n > 0 else { return flash("Type how far first, then the arrow") }
        let u = G.unit(degrees)
        if let sel = selectedSide {
            guard let s = side else { return }
            let off = (-(s.b.y - s.a.y) * u.x + (s.b.x - s.a.x) * u.y) / s.length * n
            if degrees.truncatingRemainder(dividingBy: 90) != 0, !s.isSlanted { return flash("Use an arrow that goes straight across the wall") }
            if abs(off) < 1e-6 { return flash("That arrow runs along the wall. Use one that goes across it.") }
            guard let m = moved(sel, by: off) else { return flash(Self.tooFar) }
            input = ""
            changeWall(m.doc, picked: m.side)
            return tell(m.left)
        }
        let ids = movingAreas
        edit { $0.transform(ids) { SketchPoint($0.x + u.x * n, $0.y + u.y * n) } }
        input = ""
    }

    public enum Spin: Sendable { case turn45, leftRight, upDown }

    public mutating func spin(_ kind: Spin) {
        let ids = movingAreas, pts = doc.areas.filter { ids.contains($0.id) }.flatMap(\.points)
        guard let x0 = pts.map(\.x).min(), let x1 = pts.map(\.x).max(), let y0 = pts.map(\.y).min(), let y1 = pts.map(\.y).max() else { return }
        let cx = G.r6((x0 + x1) / 2), cy = G.r6((y0 + y1) / 2), h = 0.5.squareRoot()
        edit {
            $0.transform(ids) { p in
                switch kind {
                case .turn45: SketchPoint(cx + (p.x - cx + p.y - cy) * h, cy + (p.y - cy - p.x + cx) * h)
                case .leftRight: SketchPoint(2 * cx - p.x, p.y)
                case .upDown: SketchPoint(p.x, 2 * cy - p.y)
                }
            }
        }
        input = ""
    }

    public mutating func deleteArea() {
        guard let id = selectedArea, let me = doc.area(id) else { return }
        let touching = doc.onLayer(me.layer).contains { $0.id != id && G.touch($0.points, me.points) }
        edit {
            $0.areas.removeAll { $0.id == id }
            $0.sweepGaps()
        }
        selectedArea = nil
        askingCopy = false
        if touching { flash("Deleted. The areas next to it keep their shape.") }
    }

    // MARK: Measurements

    /// Hide or show a measurement, on every area that shares that wall.
    public mutating func setHidden(_ side: Side, _ on: Bool) {
        guard let s = Self.info(doc, side) else { return }
        edit { d in
            func run(_ pts: inout [SketchPoint], closed: Bool) {
                for i in 0..<(closed ? pts.count : pts.count - 1) where sameWall((pts[i], pts[(i + 1) % pts.count]), (s.a, s.b)) { pts[i].hidden = on }
            }
            let id = d.layer.id
            for i in d.areas.indices where d.areas[i].layer == id { run(&d.areas[i].points, closed: true) }
            run(&d.layer.chain.points, closed: false)
            for i in d.layer.parked.indices { run(&d.layer.parked[i].points, closed: false) }
        }
        selectedDimension = nil
    }

    public mutating func showAllMeasurements() {
        edit { d in
            func clear(_ pts: inout [SketchPoint]) { for i in pts.indices { pts[i].hidden = false } }
            let id = d.layer.id
            for i in d.areas.indices where d.areas[i].layer == id { clear(&d.areas[i].points) }
            clear(&d.layer.chain.points)
            for i in d.layer.parked.indices { clear(&d.layer.parked[i].points) }
        }
    }

    // MARK: Copies

    public mutating func startCopy(outlineOnly: Bool) {
        guard let me = doc.area(selectedArea) else { return }
        let ids = outlineOnly ? [me.id] : doc.group(of: me.id, alone: true)
        let areas = doc.areas.filter { ids.contains($0.id) }.map {
            outlineOnly ? SketchArea(id: $0.id, layer: $0.layer, points: $0.points.map { SketchPoint($0.x, $0.y, hidden: $0.hidden) }, level: $0.level) : $0
        }
        let labels = outlineOnly ? [] : doc.labels.filter { $0.layer == me.layer && G.inside($0.point, me.points) }
        placing = Placing(areas: areas, labels: labels, main: me.id, layer: me.layer)
        askingCopy = false
        input = ""
    }

    /// Put the waiting copy down: centred on a spot and lined up with nearby corners, or (no spot) straight over the original.
    public mutating func placeCopy(at f: SketchPoint?, _ g: SketchScale) {
        guard let pl = placing, let main = pl.areas.first(where: { $0.id == pl.main }) else { return }
        var dx = 0.0, dy = 0.0
        if let f {
            let xs = main.points.map(\.x), ys = main.points.map(\.y)
            (dx, dy) = Self.snapped(main.points, to: doc.corners(ghosts: showOthers), f.x - (xs.min()! + xs.max()!) / 2, f.y - (ys.min()! + ys.max()!) / 2,
                                    within: 14 / g.perFoot, grid: 0.5)
        }
        var selected: Int?
        edit { d in
            let layer = d.layer
            for a in pl.areas {
                var b = a
                b.id = d.newID()
                b.layer = layer.id
                b.twin = nil
                for i in b.points.indices { b.points[i].x = G.r6(b.points[i].x + dx); b.points[i].y = G.r6(b.points[i].y + dy) }
                if layer.id != pl.layer, b.scope != nil {
                    // on another floor: the level, and a name nobody typed, follow the floor
                    let plain = b.name == Question(b).autoName
                    if b.scope != .below { b.level = layer.level }
                    if plain { b.name = Question(b).autoName }
                }
                d.areas.append(b)
                if a.id == pl.main { selected = b.id }
            }
            for l in pl.labels {
                d.labels.append(SketchLabel(id: d.newID(), layer: layer.id, kind: l.kind, x: G.r6(l.x + dx), y: G.r6(l.y + dy), own: l.own))
            }
        }
        calm()
        mode = .modify
        cursor = nil
        selectedArea = selected
    }

    /// Nudge a move so that corners line up with other corners, left-right and up-down on their own.
    package static func snapped(_ pts: [SketchPoint], to others: [SketchPoint], _ dx: Double, _ dy: Double, within: Double, grid: Double) -> (Double, Double) {
        func one(_ k: KeyPath<SketchPoint, Double>, _ d: Double) -> Double {
            var best: Double?, least = within
            for p in pts { for o in others { let e = o[keyPath: k] - (p[keyPath: k] + d); if abs(e) < least { least = abs(e); best = d + e } } }
            return G.r6(best ?? G.round0(d / grid) * grid)
        }
        return (one(\.x, dx), one(\.y, dy))
    }

    // MARK: Dragging

    /// The picked wall or area under a finger that has moved this far (feet).
    package mutating func dragging(_ what: Pointer.Grab, _ g: SketchScale, dx: Double, dy: Double) {
        var next: Drag?
        switch what {
        case .side:
            guard let sel = selectedSide, let s = side else { return }
            let nx = -(s.b.y - s.a.y) / s.length, ny = (s.b.x - s.a.x) / s.length, want = dx * nx + dy * ny
            var off = G.round0(want), least = 8 / g.perFoot
            for c in doc.corners(ghosts: showOthers) {
                let o = (c.x - s.a.x) * nx + (c.y - s.a.y) * ny
                if abs(o) > G.snap, abs(o - want) < least { least = abs(o - want); off = o }
            }
            if abs(off) < 0.02 { next = Drag(scale: g, doc: doc, side: sel) }
            else if let m = moved(sel, by: off) { next = Drag(scale: g, doc: m.doc, side: m.side, left: m.left) }
            else { next = drag ?? Drag(scale: g, doc: doc, side: sel) }
        case let .area(ids):
            let mine = doc.areas.filter { ids.contains($0.id) }.flatMap(\.points)
            let rest = doc.areas.filter { !ids.contains($0.id) && (showOthers || $0.layer == doc.layer.id) }.flatMap(\.points)
            let m = Self.snapped(mine, to: rest, dx, dy, within: 8 / g.perFoot, grid: 0.1)
            var d = doc
            d.transform(ids) { SketchPoint($0.x + m.0, $0.y + m.1) }
            next = Drag(scale: g, doc: d, side: nil)
        }
        drag = next
    }

    package mutating func dropDrag() {
        guard let d = drag else { return }
        drag = nil
        input = ""
        if d.doc == doc { return }
        if let s = d.side { changeWall(d.doc, picked: s) } else { change(d.doc) }
        tell(d.left)
    }
}

/// Are these the same stretch of wall, whichever way round each was drawn?
package func sameWall(_ a: (SketchPoint, SketchPoint), _ b: (SketchPoint, SketchPoint)) -> Bool {
    (G.near(a.0, b.0) && G.near(a.1, b.1)) || (G.near(a.0, b.1) && G.near(a.1, b.0))
}

extension SketchDoc {
    /// Move or turn areas, the labels inside them, and the pen when it rests on one of their corners.
    mutating func transform(_ ids: [Int], _ f: (SketchPoint) -> SketchPoint) {
        let mine = areas.filter { ids.contains($0.id) }, id = layer.id
        func move(_ p: SketchPoint) -> SketchPoint { let q = f(p); return p.at(G.r6(q.x), G.r6(q.y)) }
        for i in labels.indices where labels[i].layer == id && mine.contains(where: { G.inside(labels[i].point, $0.points) }) {
            let q = move(labels[i].point)
            labels[i].x = q.x
            labels[i].y = q.y
        }
        if layer.chain.points.count == 1, mine.contains(where: { $0.points.contains { G.near($0, layer.chain.points[0]) } }) {
            layer.chain.points = layer.chain.points.map(move)
        }
        for i in areas.indices where ids.contains(areas[i].id) { areas[i].points = areas[i].points.map(move) }
        sweepGaps()
    }

    /// The gaps of area `id` that are new, or wider than they were.
    func left(by id: Int, since was: [SketchGap]) -> [Sketcher.Left] {
        gaps().filter { k in (k.stay == id || k.from == id) && !was.contains { $0.id == k.id && $0.stay == k.stay && $0.distance >= k.distance - 0.01 } }
            .map { Sketcher.Left(id: $0.stay == id ? $0.from : $0.stay, distance: $0.distance) }
    }
}
