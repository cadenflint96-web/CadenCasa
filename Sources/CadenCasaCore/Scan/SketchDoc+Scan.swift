import Foundation

private typealias G = SketchGeometry

// A finished scan becomes areas like any drawn one, and its walls can still be changed afterwards.

extension SketchArea {
    /// Some of its walls came from a scan and know how much was added to them.
    public var hasScannedWalls: Bool { scan != nil && points.contains { $0.scanned != nil } }
}

extension SketchDoc {
    /// What the rooms of the waiting scan will be called, counting the rooms that are on the sketch already.
    public func scanNames(own: [String]) -> [String] {
        guard let scan else { return [] }
        var seen = Dictionary(grouping: labels, by: \.kind).mapValues(\.count)
        let total = seen.merging(Dictionary(grouping: scan.rooms, by: \.kind).mapValues(\.count), uniquingKeysWith: +)
        return scan.rooms.map { r in
            if r.kind.isEmpty || r.kind == ScannedRoom.noLabel { return ScannedRoom.noLabel }
            seen[r.kind, default: 0] += 1
            return Self.roomName(r.kind, number: seen[r.kind]!, of: total[r.kind]!, own: own.contains(r.kind))
        }
    }

    struct Placed { var id: Int, over: String, turned: Bool, parts: Int }

    /// Puts the waiting scan on its floor: the outline, what is left out of it, and the room names.
    mutating func placeScan(own: [String]) -> Placed? {
        guard let scan, let shape = ScanShape(scan), !shape.parts.isEmpty else { return nil }
        if !layers.contains(where: { $0.level == scan.level }) {
            layers.append(SketchLayer(id: "L\(newID())", name: "Level \(scan.level)", level: scan.level))
        }
        layerIndex = layers.firstIndex { $0.level == scan.level }!
        let floor = layer, all = shape.parts.flatMap(\.corners)
        let mine = areas.filter { $0.layer == floor.id }.flatMap(\.points) + ([floor.chain] + floor.parked).filter(\.isOpen).flatMap(\.points)
        let below = areas.filter { $0.layer != floor.id && $0.scope != .outbuilding }

        // next to what this floor already has, or else on the corner of the floor under it
        var quarter = 0, dx = 0.0, dy = 0.0, over = ""
        if !mine.isEmpty {
            dx = mine.map(\.x).max()!.rounded(.up) + 4
            dy = mine.map(\.y).min()!
        } else if let near = below.min(by: { abs(level(of: $0) - scan.level) < abs(level(of: $1) - scan.level) }) {
            let under = below.filter { $0.layer == near.layer }
            dx = under.flatMap(\.points).map(\.x).min()!
            dy = under.flatMap(\.points).map(\.y).min()!
            over = layers.first { $0.id == near.layer }?.name ?? ""
            quarter = Self.bestTurn(shape.parts.map(\.corners), over: under.map(\.points), dx, dy)
        }
        // whole quarter turns, so every corner stays on its tenth
        func quarters(_ p: SketchPoint) -> SketchPoint { (0..<quarter).reduce(p) { q, _ in q.at(-q.y + 0, q.x) } }
        let turned = all.map(quarters), x0 = turned.map(\.x).min()!, y0 = turned.map(\.y).min()!
        func put(_ p: SketchPoint) -> SketchPoint { let q = quarters(p); return q.at(G.r6(q.x - x0 + dx), G.r6(q.y - y0 + dy)) }

        let mark = AreaScan(home: scan.home, wall: scan.wall, rooms: scan.rooms.count)
        func add(_ pts: [SketchPoint], _ scope: SketchScope? = nil, _ finish: SketchFinish? = nil, kind: String = "", name: String = SketchArea.untyped) -> Int {
            let id = newID()
            areas.append(SketchArea(id: id, layer: floor.id, points: pts.map(put), scope: scope, finish: finish, level: scan.level, kind: kind, name: name, scan: mark))
            return id
        }
        var main: Int?, alone = Set<Int>()
        for p in shape.parts {
            // a garage that stands by itself needs no question
            if !p.rooms.isEmpty, p.rooms.allSatisfy({ scan.rooms[$0].isGarage }) {
                alone.formUnion(p.rooms)
                let id = add(p.corners, .garage, kind: ScannedRoom.garage, name: ScannedRoom.garage)
                // garages come last, so this is only the first of a scan that is nothing but garages
                if main == nil { main = id }
            } else {
                let id = add(p.corners)
                if main == nil { main = id }
            }
        }
        for o in shape.openings { _ = add(o, .misc, kind: SketchKind.openToBelow, name: SketchKind.openToBelow) }
        for (i, r) in scan.rooms.enumerated() where r.isGarage && !alone.contains(i) {
            _ = add(shape.toWalls(i, garage: true), .garage, kind: ScannedRoom.garage, name: ScannedRoom.garage)
        }
        for (i, r) in scan.rooms.enumerated() where !r.isGarage && r.isLow && r.low == .nonstandard {
            let plain = r.kind.isEmpty || r.kind == ScannedRoom.noLabel
            _ = add(shape.toWalls(i, garage: false), .above, .nonstandard, name: plain ? "Nonstandard L\(scan.level)" : r.kind)
        }
        for (i, r) in scan.rooms.enumerated() where !r.isGarage && !(r.isLow && r.low == .nonstandard) && !r.kind.isEmpty && r.kind != ScannedRoom.noLabel {
            let p = put(shape.middle(i))
            labels.append(SketchLabel(id: newID(), layer: floor.id, kind: r.kind, x: p.x, y: p.y, own: own.contains(r.kind)))
        }
        self.scan = nil
        return main.map { Placed(id: $0, over: over, turned: quarter > 0, parts: shape.parts.count) }
    }

    private func level(of a: SketchArea) -> Int { layers.first { $0.id == a.layer }?.level ?? 1 }

    /// Upstairs the scan starts facing any way. Turned in quarters, it usually fits the floor below one way better than the
    /// others. Only for looks, and only when the difference is clear.
    static func bestTurn(_ parts: [[SketchPoint]], over under: [[SketchPoint]], _ dx: Double, _ dy: Double) -> Int {
        func fit(_ q: Int) -> Double {
            let pts = parts.map { $0.map { p in (0..<q).reduce(p) { k, _ in SketchPoint(-k.y, k.x) } } }, all = pts.flatMap { $0 }
            let x0 = all.map(\.x).min()!, y0 = all.map(\.y).min()!
            return pts.reduce(0) { sum, p in
                let here = p.map { SketchPoint($0.x - x0 + dx, $0.y - y0 + dy) }
                return sum + abs(G.signedArea(here)) - G.uncovered(here, by: under)
            }
        }
        let now = fit(0), best = (1...3).map { (turn: $0, fit: fit($0)) }.max { $0.fit < $1.fit }!
        return best.fit > now * 1.1 + 1 ? best.turn : 0
    }

    // MARK: Walls, later on

    /// A straight line that a wall lies on.
    private struct Line {
        var p: SketchPoint, u: (x: Double, y: Double)
        init(_ a: SketchPoint, _ b: SketchPoint) {
            let l = max(G.dist(a, b), 1e-9)
            p = a
            u = ((b.x - a.x) / l, (b.y - a.y) / l)
        }
        init(_ p: SketchPoint, _ u: (x: Double, y: Double)) { self.p = p; self.u = u }
        func off(_ q: SketchPoint) -> Double { abs((q.x - p.x) * u.y - (q.y - p.y) * u.x) }
    }

    /// The corners where these walls meet, or nil when the outline would fold over itself.
    private static func corners(_ lines: [Line], like pts: [SketchPoint]) -> [SketchPoint]? {
        let n = lines.count
        let out = (0..<n).map { i -> SketchPoint in
            let a = lines[(i - 1 + n) % n], b = lines[i]
            if let m = ScanSquare.meet(a.p, a.u, b.p, b.u) { return pts[i].at(m.x, m.y) }
            // two walls in one line: the corner goes straight across to it
            let t = (pts[i].x - b.p.x) * b.u.x + (pts[i].y - b.p.y) * b.u.y
            return pts[i].at(b.p.x + b.u.x * t, b.p.y + b.u.y * t)
        }
        return folds(out, like: pts) ? nil : out
    }

    private static func folds(_ pts: [SketchPoint], like old: [SketchPoint]) -> Bool {
        zip(G.walls(pts), G.walls(old)).contains { w, o in (w.b.x - w.a.x) * (o.b.x - o.a.x) + (w.b.y - w.a.y) * (o.b.y - o.a.y) < 1e-6 } || G.selfCrosses(pts, closed: true)
    }

    /// Gives an area new corners. Smaller areas of the same floor that lie against a wall of it from inside go with that wall;
    /// whatever lies outside against it stays where it is. `openingsStay`: an opening was measured to the inside of the wall,
    /// so a thicker wall does not make it bigger.
    private mutating func reshape(_ i: Int, _ pts: [SketchPoint], openingsStay: Bool) -> Bool {
        let me = areas[i], old = G.faces(me.points), new = G.faces(pts)
        let moved = old.indices.filter { k in
            let o = old[k], w = new[k]
            return abs((w.a.x - o.a.x) * o.out.x + (w.a.y - o.a.y) * o.out.y) > 1e-6 || abs((w.b.x - o.a.x) * o.out.x + (w.b.y - o.a.y) * o.out.y) > 1e-6
        }
        let inside = Set(areas.filter { $0.layer == me.layer && $0.id != me.id && $0.size < me.size && Self.shared($0.points, me.points) >= $0.size - 0.1 }.map(\.id))
        let onGrid = Self.onGrid(me.points)
        for k in areas.indices where inside.contains(areas[k].id) {
            if openingsStay, areas[k].scan != nil, areas[k].kind == SketchKind.openToBelow { continue }
            let q = areas[k].points
            var lines = G.walls(q).map { Line($0.a, $0.b) }, any = false
            for (j, w) in G.walls(q).enumerated() {
                let hit = moved.first { m in
                    let o = old[m]
                    func h(_ p: SketchPoint) -> Double { abs((p.x - o.a.x) * o.out.x + (p.y - o.a.y) * o.out.y) }
                    func t(_ p: SketchPoint) -> Double { (p.x - o.a.x) * o.u.x + (p.y - o.a.y) * o.u.y }
                    guard h(w.a) < G.snap, h(w.b) < G.snap else { return false }
                    let along = min(o.length, max(t(w.a), t(w.b))) - max(0, min(t(w.a), t(w.b)))
                    // a thicker wall only takes along what lies against it, not an inside wall that is in line with it by chance
                    return along > (openingsStay ? 0.1 : -G.snap)
                }
                guard let hit else { continue }
                let way: Double = lines[j].u.x * new[hit].u.x + lines[j].u.y * new[hit].u.y < 0 ? -1 : 1
                lines[j] = Line(new[hit].a, (new[hit].u.x * way, new[hit].u.y * way))
                any = true
            }
            if !any { continue }
            guard let next = Self.corners(lines, like: q) else { return false }
            areas[k].points = next.map { $0.at(onGrid ? ScanMath.tenth($0.x) : G.r6($0.x), onGrid ? ScanMath.tenth($0.y) : G.r6($0.y)) }
        }
        let leaning = leaning(on: moved.map { old[$0] }, of: me).filter { !inside.contains($0.stay) }
        refindWalls(of: me.id, before: me.points, after: pts)
        areas[i].points = pts
        note(leaning)
        sweepGaps()
        return true
    }

    /// Are all corners whole tenths apart, as they are right after a scan?
    private static func onGrid(_ pts: [SketchPoint]) -> Bool {
        pts.allSatisfy { p in [p.x - pts[0].x, p.y - pts[0].y].allSatisfy { abs($0 * 10 - ($0 * 10).rounded()) < 1e-3 } }
    }

    /// Every wall is put back from its exact inside face plus what is added to it, and the corners are rounded once: exactly
    /// what a fresh scan with these walls would give. (Rounding wall by wall would let a side drift by a tenth.)
    func reseated(_ id: Int, added: [WallAdded?], wall inches: Double) -> SketchDoc? {
        guard let i = index(of: id) else { return nil }
        let pts = areas[i].points, faces = G.faces(pts), n = pts.count
        // the inside face of each scanned wall, and the line it gets now
        struct Seat { var inside: SketchPoint, out: (x: Double, y: Double) }
        var seats: [Seat?] = [], lines: [Line] = []
        for (k, f) in faces.enumerated() {
            guard let s = pts[k].scanned, let add = added[k] else { seats.append(nil); lines.append(Line(f.a, f.b)); continue }
            // the corners were rounded, so on an angled wall the inside face runs at a slightly different angle
            let sine = max(-1, min(1, (s.faceEnd - s.face) / max(f.length, 1e-9))), cosine = (1 - sine * sine).squareRoot()
            let out = (x: f.out.x * cosine + f.u.x * sine, y: f.out.y * cosine + f.u.y * sine)
            let inside = SketchPoint(f.a.x - out.x * s.face, f.a.y - out.y * s.face), d = add.feet(inches)
            let way: Double = -out.y * f.u.x + out.x * f.u.y < 0 ? -1 : 1
            let square = abs(s.faceEnd - s.face) < 1e-9
            seats.append(Seat(inside: inside, out: out))
            lines.append(Line(SketchPoint(inside.x + out.x * d, inside.y + out.y * d), square ? f.u : (-out.y * way, out.x * way)))
        }
        guard let exact = Self.corners(lines, like: pts) else { return nil }
        var next: [SketchPoint]
        if Self.onGrid(pts) {
            func rounded(_ k: KeyPath<SketchPoint, Double>) -> [Double] {
                let m0 = pts.map { $0[keyPath: k] }.min()!, m = exact.map { $0[keyPath: k] }.min()!, base = m0 + ScanMath.tenth(m - m0)
                return exact.map { G.r6(base + ScanMath.tenth($0[keyPath: k] - m)) }
            }
            let x = rounded(\.x), y = rounded(\.y)
            next = exact.indices.map { exact[$0].at(x[$0], y[$0]) }
        } else {
            // turned or drawn on since: each wall goes a whole number of tenths
            let moves = faces.indices.map { k in ScanMath.tenth((lines[k].p.x - faces[k].a.x) * faces[k].out.x + (lines[k].p.y - faces[k].a.y) * faces[k].out.y) }
            let whole = faces.indices.map { k in Line(SketchPoint(faces[k].a.x + faces[k].out.x * moves[k], faces[k].a.y + faces[k].out.y * moves[k]), faces[k].u) }
            guard let c = Self.corners(whole, like: pts) else { return nil }
            next = c.map { $0.at(G.r6($0.x), G.r6($0.y)) }
        }
        if Self.folds(next, like: pts) { return nil }
        for k in 0..<n {
            guard let s = seats[k], let add = added[k] else { continue }
            let a = next[k], b = next[(k + 1) % n]
            func off(_ p: SketchPoint) -> Double { G.r6((p.x - s.inside.x) * s.out.x + (p.y - s.inside.y) * s.out.y) }
            next[k].scanned!.added = add
            next[k].scanned!.face = off(a)
            next[k].scanned!.faceEnd = off(b)
            // what the scan says about a wall includes the walls around its corners, so it moves along with them
            if let l = next[k].scanned!.length { next[k].scanned!.length = ScanMath.tenth(l + G.dist(a, b) - faces[k].length) }
        }
        var d = self
        return d.reshape(i, next, openingsStay: true) ? d : nil
    }

    /// A new length for one wall of a scanned area. The shape stays closed: the wall at its end moves, or the one at its
    /// start when that can't.
    func fitted(_ id: Int, wall: Int, to length: Double, taped: Bool) -> SketchDoc? {
        guard let i = index(of: id) else { return nil }
        let pts = areas[i].points, faces = G.faces(pts), n = pts.count, w = faces[wall], more = length - w.length
        func moving(_ j: Int, _ way: Double) -> SketchDoc? {
            let f = faces[j], off = more * way * (w.u.x * f.out.x + w.u.y * f.out.y)
            var lines = faces.map { Line($0.a, $0.b) }
            lines[j].p = SketchPoint(f.a.x + f.out.x * off, f.a.y + f.out.y * off)
            guard var next = Self.corners(lines, like: pts)?.map({ $0.at(G.r6($0.x), G.r6($0.y)) }) else { return nil }
            if abs(G.dist(next[wall], next[(wall + 1) % n]) - length) > 0.01 { return nil }
            next[wall].scanned?.taped = taped ? length : nil
            var d = self
            return d.reshape(i, next, openingsStay: false) ? d : nil
        }
        return moving((wall + 1) % n, 1) ?? moving((wall - 1 + n) % n, -1)
    }
}

extension ScanShape {
    /// The spaces that are open to below, on the sketch. They are cut out of the floor.
    var openings: [[SketchPoint]] {
        answered.filter { $0.answer == .open }.flatMap { a in
            a.gap.inner.loops.filter { SketchGeometry.signedArea($0) >= 4 || a.gap.inner.loops.count == 1 }.map { $0.map(onSketch) }
        }
    }

    /// What the floor comes to: without what is open to below and without a garage, which is an area of its own.
    public func squareFeet(_ scan: LevelScan) -> Double {
        let out = openings + scan.rooms.indices.filter { scan.rooms[$0].isGarage }.map { toWalls($0, garage: true) }
        return parts.filter { p in p.rooms.isEmpty || !p.rooms.allSatisfy { scan.rooms[$0].isGarage } }.reduce(0) { $0 + SketchGeometry.uncovered($1.corners, by: out) }
    }
}
