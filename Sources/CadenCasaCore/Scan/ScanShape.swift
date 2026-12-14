import Foundation

private typealias G = SketchGeometry

/// The outline around the scanned rooms, with the outside walls added. Worked out by rules, never guessed:
/// rooms squared up → walls between rooms filled → spaces nobody scanned pointed out → each outside wall moved out by its
/// full thickness, half of it or nothing → corners rounded to 0.1 ft, once.
public struct ScanShape: Sendable {
    public typealias P = SketchPoint

    /// Two rooms up to 1 ft apart have a wall between them, and it counts.
    static let wallGap = 0.5
    /// A pocket up to about 5 ft wide, or any space with rooms all around it, is a space nobody scanned.
    static let pocketGap = 2.6
    /// A wider space at the edge is asked about when rooms stand on three sides of it and it is at least 4 ft both ways, with
    /// the walls around it. Anything flatter is a step in the front of the house.
    static let bayGap = 2.0
    /// A wall inside the house, for telling how big an unscanned space is between its own walls.
    static let insideWall = 0.4

    /// One outside wall, from inside corner to inside corner.
    public struct Wall: Sendable {
        public var a: P, b: P
        public var out: (x: Double, y: Double)
        public var added: WallAdded
        public var feet: Double
        var key: Int
    }

    /// One closed outline. A floor has one, unless some rooms don't touch the others.
    public struct Part: Sendable {
        public var walls: [Wall]
        /// Outside corners before they are rounded.
        public var exact: [P]
        /// Outside corners in tenths of a foot, counted from the lower left of the whole floor.
        public var corners: [P]
        public var squareFeet: Double { abs(G.signedArea(corners)) }
        public var rooms: [Int]
    }

    /// A space nobody scanned.
    public struct Gap: Sendable {
        /// With and without the walls around it.
        var region: ScanRegion, inner: ScanRegion
        public var outline: [P] { inner.loops.max { G.signedArea($0) < G.signedArea($1) } ?? [] }
        public var width: Double, height: Double
        /// It can be reached from outside, so it could be outside.
        public var isAtEdge: Bool
        /// Too wide for a closet or a stair: a room that was missed, or a patio, a courtyard, the space over a great room.
        public var isWide: Bool
        /// The rooms it lies against, the longest wall first.
        public var beside: [Int]
        /// A spot inside it.
        public var middle: P

        /// Is this answer about this space?
        func isMeant(by a: GapAnswer, at spot: P) -> Bool {
            region.contains(spot) && (a.size.map { region.squareFeet <= $0 * 1.25 + 10 } ?? !isWide)
        }
    }

    /// A space Caden answered for: the number of the answer in the scan.
    public struct Answered: Sendable {
        public var number: Int
        public var answer: GapAnswer.Answer
        public var gap: Gap
    }

    /// Degrees the scan was turned to stand square on the sheet.
    public var turn: Double
    /// Every room, squared up.
    public var rooms: [[P]]
    public var parts: [Part]
    public var open: [Gap]
    public var answered: [Answered]
    /// What 0,0 on the sketch is here.
    public var x0: Double, y0: Double

    /// A mark is for the one wall its spot lies on. Another wall on the same line, further along, is not meant: of two homes
    /// in a row only one may have a neighbor there.
    static func marks(_ mark: SharedWall, a: P, b: P, out: (x: Double, y: Double), turn: Double) -> Bool {
        let p = ScanSquare.turned(mark.spot, -turn), way = ScanSquare.turned(P(mark.outX, mark.outY), -turn)
        let x = p.x - a.x, y = p.y - a.y, along = y * out.x - x * out.y
        return out.x * way.x + out.y * way.y > 0.99 && abs(x * out.x + y * out.y) < 0.5 && along >= 0 && along <= G.dist(a, b)
    }

    public init?(_ scan: LevelScan) {
        let raw = scan.rooms.map(\.outline).filter { $0.count >= 3 }
        guard raw.count == scan.rooms.count, !raw.isEmpty else { return nil }
        let turn = ScanSquare.turn(of: raw)
        self.turn = turn
        rooms = raw.map { ScanSquare.straight($0.map { ScanSquare.turned($0, -turn) }, squaring: true) }
        let solid = rooms.map { ScanRegion(outline: $0) }
        let spots = scan.answers.map { ScanSquare.turned($0.spot, -turn) }

        // an answered space is filled, and that can make a new pocket next to it: so look again until nothing changes
        var filled: [ScanRegion] = [], used: [Answered] = [], whole = ScanRegion(), gaps: [Gap] = []
        while true {
            (whole, gaps) = Self.look(solid, filled)
            let hit = gaps.compactMap { g -> Answered? in
                scan.answers.indices.first { i in !used.contains { $0.number == i } && scan.answers[i].answer != .outside && g.isMeant(by: scan.answers[i], at: spots[i]) }
                    .map { Answered(number: $0, answer: scan.answers[$0].answer, gap: g) }
            }
            if hit.isEmpty { break }
            used += hit
            filled += hit.map(\.gap.region)
        }
        var left: [Gap] = []
        for g in gaps {
            let i = scan.answers.indices.first { scan.answers[$0].answer == .outside && g.isAtEdge && g.isMeant(by: scan.answers[$0], at: spots[$0]) }
            if let i { used.append(Answered(number: i, answer: .outside, gap: g)) } else { left.append(g) }
        }
        answered = used.sorted { $0.number < $1.number }
        open = left

        // the walls around it all
        let around = whole.loops.filter { G.signedArea($0) > 0 }
        let outer = around.enumerated().filter { i, l in !around.enumerated().contains { $0 != i && ScanRegion([$1]).contains(ScanMath.middle(of: ScanRegion([l]))) && G.signedArea($1) > G.signedArea(l) } }
            .map { ScanSquare.straight($0.element, squaring: false) }.sorted { G.signedArea($0) > G.signedArea($1) }
        var key = 0
        parts = outer.map { pts in
            let walls = G.walls(pts).map { w -> Wall in
                let l = G.dist(w.a, w.b), out = (x: (w.b.y - w.a.y) / l, y: -(w.b.x - w.a.x) / l)
                let isShared = scan.shared.contains { Self.marks($0, a: w.a, b: w.b, out: out, turn: turn) }
                let added: WallAdded = scan.home == .condo ? .none : scan.home == .townhome && isShared ? .half : .full
                key += 1
                return Wall(a: w.a, b: w.b, out: out, added: added, feet: added.feet(scan.wall), key: key - 1)
            }
            let inside = ScanRegion([pts])
            return Part(walls: walls, exact: [], corners: [], rooms: solid.indices.filter { inside.contains(ScanMath.middle(of: solid[$0])) })
        }
        // the house comes first, also when the garage is bigger
        func isGarage(_ p: Part) -> Bool { !p.rooms.isEmpty && p.rooms.allSatisfy { scan.rooms[$0].isGarage } }
        parts = parts.filter { !isGarage($0) } + parts.filter(isGarage)
        let moved = parts.map { Self.movedOut($0.walls) }
        let all = moved.flatMap { $0 }
        x0 = all.map(\.p.x).min() ?? 0
        y0 = all.map(\.p.y).min() ?? 0
        for i in parts.indices {
            parts[i].exact = moved[i].map(\.p)
            parts[i].corners = rounded(moved[i], parts[i].walls)
        }
    }

    public var squareFeet: Double { parts.reduce(0) { $0 + $1.squareFeet } }

    /// The floor space with its inside walls, and the spaces in and around it that nobody scanned.
    /// Rooms that lie on top of each other, and by how many square feet: scanned twice, or the phone lost its place.
    /// Up to 3 sq ft is a crooked corner, not a mistake.
    public var overlaps: [(a: Int, b: Int, squareFeet: Double)] {
        rooms.indices.flatMap { i in
            rooms.indices.dropFirst(i + 1).compactMap { j in
                let both = abs(SketchGeometry.signedArea(rooms[i])) - SketchGeometry.uncovered(rooms[i], by: [rooms[j]])
                return both > 3 ? (i, j, both) : nil
            }
        }
    }

    private static func look(_ rooms: [ScanRegion], _ filled: [ScanRegion]) -> (whole: ScanRegion, gaps: [Gap]) {
        let all = rooms + filled, whole = ScanMath.closed(all, by: wallGap), wide = ScanMath.closed(all, by: pocketGap)
        let around = ScanRegion(whole.loops.filter { G.signedArea($0) > 0 })
        // counted one by one: an outline can lie in a hole of another
        func surrounded(_ p: P) -> Bool { around.loops.contains { ScanRegion([$0]).contains(p) } }
        let empty = ScanMath.traced(whole.edges + wide.edges) { p in !whole.contains(p) && (wide.contains(p) || surrounded(p)) }
        let walls = rooms.flatMap(\.edges)
        func gap(_ l: [P], of empty: ScanRegion, isWide: Bool) -> Gap? {
            let own = ScanRegion([l])
            let region = ScanRegion([l] + empty.loops.filter { G.signedArea($0) < 0 && own.contains(ScanMath.middle(of: ScanRegion([$0.reversed()]))) })
            // thinner than a wall, or smaller than anything worth asking about
            if region.squareFeet < 4 || ScanMath.shrunk(region, by: wallGap).isEmpty { return nil }
            let less = ScanMath.traced(region.edges + ScanMath.grown(rooms, by: insideWall).edges) { p in region.contains(p) && !ScanMath.isNear(p, walls, insideWall) && !rooms.contains { $0.contains(p) } }
            let inner = less.isEmpty ? region : less, box = inner.box, spot = ScanMath.middle(of: inner)
            let touching = rooms.enumerated().map { i, r in (i, Self.along(r, region)) }.filter { $0.1 > 0.3 }.sorted { $0.1 > $1.1 }
            return Gap(region: region, inner: inner, width: box.x1 - box.x0, height: box.y1 - box.y0, isAtEdge: !surrounded(spot), isWide: isWide,
                       beside: touching.map(\.0), middle: spot)
        }
        let bays = Self.bays(whole, wide, surrounded)
        let gaps = empty.loops.filter { G.signedArea($0) > 0 }.compactMap { gap($0, of: empty, isWide: false) }
            + bays.loops.filter { G.signedArea($0) > 0 }.compactMap { gap($0, of: bays, isWide: true) }
        return (whole, gaps.sorted { ($0.middle.y, $0.middle.x) < ($1.middle.y, $1.middle.x) })
    }

    /// The wider spaces at the edge with rooms on three sides: whoever stands there and looks along the walls of the house,
    /// left, right, up and down the sheet, sees it three times.
    private static func bays(_ whole: ScanRegion, _ wide: ScanRegion, _ surrounded: (P) -> Bool) -> ScanRegion {
        let edges = whole.edges, b = whole.box, corners = whole.loops.flatMap { $0 }
        func inBay(_ p: P) -> Bool {
            var l = false, r = false, u = false, d = false
            for w in edges {
                if (w.a.y > p.y) != (w.b.y > p.y) {
                    if (w.b.x - w.a.x) * (p.y - w.a.y) / (w.b.y - w.a.y) + w.a.x < p.x { l = true } else { r = true }
                }
                if (w.a.x > p.x) != (w.b.x > p.x) {
                    if (w.b.y - w.a.y) * (p.x - w.a.x) / (w.b.x - w.a.x) + w.a.y < p.y { d = true } else { u = true }
                }
            }
            let sides = [l, r, u, d].filter { $0 }.count
            // seen all four times it can still be a yard that is open on one side
            return sides >= 3 && !whole.contains(p) && !wide.contains(p) && !surrounded(p)
        }
        // it can only end at a wall, or straight across from a corner
        let across = Set(corners.map(\.y)).map { (a: P(b.x0, $0), b: P(b.x1, $0)) } + Set(corners.map(\.x)).map { (a: P($0, b.y0), b: P($0, b.y1)) }
        let all = ScanMath.traced(edges + wide.edges + across, inBay)
        if all.isEmpty { return all }
        let core = ScanMath.shrunk(all, by: bayGap)
        return core.isEmpty ? core : ScanMath.grown([core], by: bayGap)
    }

    /// How many feet of wall two spaces have in common.
    private static func along(_ a: ScanRegion, _ b: ScanRegion) -> Double {
        a.edges.reduce(0) { sum, w in
            let l = G.dist(w.a, w.b), u = (x: (w.b.x - w.a.x) / l, y: (w.b.y - w.a.y) / l)
            return sum + b.edges.reduce(0) { s, k in
                func h(_ p: P) -> Double { (p.x - w.a.x) * u.y - (p.y - w.a.y) * u.x }
                func t(_ p: P) -> Double { (p.x - w.a.x) * u.x + (p.y - w.a.y) * u.y }
                return abs(h(k.a)) < 0.05 && abs(h(k.b)) < 0.05 ? s + max(0, min(l, max(t(k.a), t(k.b))) - max(0, min(t(k.a), t(k.b)))) : s
            }
        }
    }

    /// Every wall moved out by what is added to it. `wall`: which one starts at that corner.
    private static func movedOut(_ walls: [Wall]) -> [(p: P, wall: Int)] {
        let n = walls.count
        func at(_ i: Int) -> (p: P, u: (x: Double, y: Double)) {
            let w = walls[i]
            return (P(w.a.x + w.out.x * w.feet, w.a.y + w.out.y * w.feet), (-w.out.y, w.out.x))
        }
        let pts = (0..<n).map { i -> P in
            let a = at((i - 1 + n) % n), b = at(i)
            return ScanSquare.meet(a.p, a.u, b.p, b.u) ?? b.p
        }
        let turned = (0..<n).contains { i in
            let p = pts[i], q = pts[(i + 1) % n], u = at(i).u
            return (q.x - p.x) * u.x + (q.y - p.y) * u.y < 1e-6
        }
        if !turned, !G.selfCrosses(pts, closed: true) { return pts.indices.map { (pts[$0], $0) } }
        // thick walls on both sides of a narrow notch meet: the notch is gone
        let lines = G.walls(pts)
        func winds(_ p: P) -> Int {
            lines.reduce(0) { c, w in
                let left = (w.b.x - w.a.x) * (p.y - w.a.y) - (p.x - w.a.x) * (w.b.y - w.a.y)
                return w.a.y <= p.y ? (w.b.y > p.y && left > 0 ? c + 1 : c) : (w.b.y <= p.y && left < 0 ? c - 1 : c)
            }
        }
        let loop = ScanMath.traced(lines.filter { G.dist($0.a, $0.b) > 1e-6 }) { winds($0) > 0 }.loops.max { G.signedArea($0) < G.signedArea($1) } ?? pts
        return G.walls(loop).map { w in
            let mid = P((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2)
            return (w.a, lines.indices.min { G.distSeg(mid, lines[$0].a, lines[$0].b) < G.distSeg(mid, lines[$1].a, lines[$1].b) }!)
        }
    }

    /// A corner on the sketch: counted from the lower left of the floor, to a tenth.
    func onSketch(_ p: P) -> P { P(ScanMath.tenth(p.x - x0), ScanMath.tenth(p.y - y0)) }

    /// The corners on the sketch, each with what its wall has to remember.
    private func rounded(_ moved: [(p: P, wall: Int)], _ walls: [Wall]) -> [P] {
        var all = moved.map { (p: onSketch($0.p), wall: $0.wall) }
        all = all.indices.filter { !G.near(all[$0].p, all[($0 + 1) % all.count].p) }.map { all[$0] }
        return all.indices.map { i in
            var p = all[i].p
            let q = all[(i + 1) % all.count].p, w = walls[all[i].wall]
            func off(_ s: P) -> Double { G.r6((s.x + x0 - w.a.x) * w.out.x + (s.y + y0 - w.a.y) * w.out.y) }
            p.scanned = ScannedWall(added: w.added, face: off(p), faceEnd: off(q), length: ScanMath.tenth(G.dist(p, q)))
            return p
        }
    }

    // MARK: One room

    /// A room that becomes an area of its own, on the sketch. It reaches the outside of an outside wall, and the middle of a
    /// wall it shares with another room: or, for a garage, stops at its own side of that wall (ANSI-VERIFY #12).
    func toWalls(_ i: Int, garage: Bool) -> [P] {
        typealias Way = (x: Double, y: Double)
        struct Stretch { var from: Double, to: Double, off: Double, inside: Bool }
        let others = rooms.indices.filter { $0 != i }.flatMap { G.walls(rooms[$0]) } + answered.filter { $0.answer != .outside }.flatMap { $0.gap.inner.edges }
        let outside = parts.flatMap(\.walls)
        let sides = G.walls(rooms[i]).map { w -> (a: P, u: Way, out: Way, stretches: [Stretch]) in
            let l = G.dist(w.a, w.b), u: Way = ((w.b.x - w.a.x) / l, (w.b.y - w.a.y) / l), out: Way = (u.y, -u.x)
            func height(_ p: P) -> Double { (p.x - w.a.x) * out.x + (p.y - w.a.y) * out.y }
            func along(_ p: P) -> Double { (p.x - w.a.x) * u.x + (p.y - w.a.y) * u.y }
            func span(_ a: P, _ b: P) -> (Double, Double) { (max(0, min(along(a), along(b))), min(l, max(along(a), along(b)))) }
            // where another room, or a space that counts, is right behind this wall
            var behind: [(Double, Double)] = [], off = Double.infinity
            for k in others {
                let m = G.dist(k.a, k.b), h = (height(k.a) + height(k.b)) / 2, s = span(k.a, k.b)
                guard (-(k.b.y - k.a.y) * out.x + (k.b.x - k.a.x) * out.y) / m > 0.999, s.1 - s.0 > 0.3, h > -ScanSquare.jog, h < 1.05 else { continue }
                behind.append(s)
                off = min(off, garage ? 0 : max(0, h / 2))
            }
            var list: [Stretch] = []
            for s in behind.sorted(by: { $0 < $1 }) {
                if let was = list.last, s.0 - was.to < 1.05 { list[list.count - 1].to = max(was.to, s.1) } else { list.append(Stretch(from: s.0, to: s.1, off: off, inside: true)) }
            }
            // the other room's own outside wall comes down on this one: that much of it still belongs to the other room
            for k in list.indices {
                func reach(_ t: Double, _ way: Double) -> Double {
                    outside.filter { ($0.out.x * u.x + $0.out.y * u.y) * way > 0.999 && abs(along($0.a) - t) < ScanSquare.jog + 0.05 }.map(\.feet).max() ?? 0
                }
                if list[k].from > 0.5 { list[k].from -= reach(list[k].from, -1) }
                if list[k].to < l - 0.5 { list[k].to += reach(list[k].to, 1) }
            }
            // the rest of it looks outside
            var all: [Stretch] = [], at = 0.0
            for s in list + [Stretch(from: l, to: l, off: 0, inside: true)] {
                if s.from - at > 0.3 || (list.isEmpty && s.from == l) {
                    let hit = outside.filter { k in
                        let t = span(k.a, k.b)
                        return k.out.x * out.x + k.out.y * out.y > 0.999 && min(t.1, s.from) - max(t.0, at) > 0.1 && abs(height(k.a)) < ScanSquare.jog + 0.05
                    }.map { height($0.a) + $0.feet }.min()
                    if hit != nil || list.isEmpty { all.append(Stretch(from: at, to: s.from, off: hit ?? Self.insideWall / 2, inside: false)) }
                }
                if s.to > s.from { all.append(s) }
                at = max(at, s.to)
            }
            return (w.a, u, out, all)
        }
        func on(_ k: Int, _ t: Double, _ off: Double) -> P {
            let s = sides[k]
            return P(s.a.x + s.u.x * t + s.out.x * off, s.a.y + s.u.y * t + s.out.y * off)
        }
        var out: [P] = []
        for k in sides.indices {
            let before = (k - 1 + sides.count) % sides.count, a = sides[before].stretches.last!, b = sides[k].stretches[0]
            let p = on(before, a.from, a.off), q = on(k, b.from, b.off)
            out.append(ScanSquare.meet(p, sides[before].u, q, sides[k].u) ?? q)
            for (s, t) in zip(sides[k].stretches, sides[k].stretches.dropFirst()) {
                let cut = s.inside ? s.to : t.from
                out += [on(k, cut, s.off), on(k, cut, t.off)]
            }
        }
        return G.tidy(out.map(onSketch))
    }

    /// Where a room's name goes.
    func middle(_ i: Int) -> P { onSketch(ScanMath.middle(of: ScanRegion(outline: rooms[i]))) }

    /// From this sheet back to where the scanner put it.
    public func raw(_ p: P) -> P { ScanSquare.turned(p, turn) }

    /// The wall as it is remembered when Caden says a neighbor is behind it.
    public func sharedWall(_ w: Wall) -> SharedWall {
        let p = raw(P((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2)), o = raw(P(w.out.x, w.out.y))
        return SharedWall(spot: P(G.r6(p.x), G.r6(p.y)), outX: G.r6(o.x), outY: G.r6(o.y))
    }
}
