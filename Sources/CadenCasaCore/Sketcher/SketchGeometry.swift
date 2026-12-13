import Foundation

/// The sketcher's geometry. Plain, deterministic and exact enough that a typed length reads back as typed.
public enum SketchGeometry {
    package typealias P = SketchPoint

    /// Two spots closer than this (feet) are the same spot.
    package static let snap = 0.05

    /// Halves go up, as people round.
    static func round0(_ v: Double) -> Double { (v + 0.5).rounded(.down) }
    /// Positions are kept to a millionth of a foot. (+ 0 turns -0 into 0.)
    static func r6(_ v: Double) -> Double { round0(v * 1e6) / 1e6 + 0 }

    package static func dist(_ a: P, _ b: P) -> Double { hypot(a.x - b.x, a.y - b.y) }
    static func near(_ a: P, _ b: P) -> Bool { dist(a, b) < snap }

    /// Direction of an angle (0 right, 90 up). Exact for the eight arrows, so a typed length never drifts.
    public static func unit(_ degrees: Double) -> (x: Double, y: Double) {
        let t = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let h = 0.5.squareRoot()
        switch t {
        case 0: return (1, 0)
        case 45: return (h, h)
        case 90: return (0, 1)
        case 135: return (-h, h)
        case 180: return (-1, 0)
        case 225: return (-h, -h)
        case 270: return (0, -1)
        case 315: return (h, -h)
        default: return (cos(t * .pi / 180), sin(t * .pi / 180))
        }
    }

    /// Each wall of an outline with its two ends.
    package static func walls(_ pts: [P], closed: Bool = true) -> [(a: P, b: P)] {
        let n = pts.count
        return (0..<max(0, closed ? n : n - 1)).map { (pts[$0], pts[($0 + 1) % n]) }
    }

    package static func signedArea(_ pts: [P]) -> Double {
        walls(pts).reduce(0) { $0 + $1.a.x * $1.b.y - $1.b.x * $1.a.y } / 2
    }

    public static func centroid(_ pts: [SketchPoint]) -> SketchPoint {
        var a = 0.0, cx = 0.0, cy = 0.0
        for w in walls(pts) {
            let f = w.a.x * w.b.y - w.b.x * w.a.y
            a += f
            cx += (w.a.x + w.b.x) * f
            cy += (w.a.y + w.b.y) * f
        }
        if abs(a) < 1e-9 {
            let n = Double(max(pts.count, 1))
            return P(pts.reduce(0) { $0 + $1.x } / n, pts.reduce(0) { $0 + $1.y } / n)
        }
        return P(cx / (3 * a), cy / (3 * a))
    }

    package static func distSeg(_ p: P, _ a: P, _ b: P) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy
        let t = l == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l))
        return hypot(a.x + t * dx - p.x, a.y + t * dy - p.y)
    }

    static func onEdge(_ p: P, _ pts: [P]) -> Bool { walls(pts).contains { distSeg(p, $0.a, $0.b) < snap } }

    public static func inside(_ pt: SketchPoint, _ pts: [SketchPoint]) -> Bool {
        if onEdge(pt, pts) { return true }
        var c = false
        for (a, b) in walls(pts) where (a.y > pt.y) != (b.y > pt.y) {
            if pt.x < (b.x - a.x) * (pt.y - a.y) / (b.y - a.y) + a.x { c.toggle() }
        }
        return c
    }

    /// Where two walls cross (as fractions along each), or nil when they are parallel.
    static func cross(_ a: P, _ b: P, _ c: P, _ d: P) -> (t: Double, u: Double)? {
        let rx = b.x - a.x, ry = b.y - a.y, sx = d.x - c.x, sy = d.y - c.y
        let den = rx * sy - ry * sx
        if abs(den) < 1e-9 { return nil }
        return (((c.x - a.x) * sy - (c.y - a.y) * sx) / den, ((c.x - a.x) * ry - (c.y - a.y) * rx) / den)
    }

    /// Square feet of `q` that no outline in `list` covers. Exact: between two neighbouring corner or crossing heights
    /// every strip is a trapezoid, so its middle width times its height is its area.
    static func uncovered(_ q: [P], by list: [[P]]) -> Double {
        let polys = [q] + list
        var ys: [Double] = []
        var edges: [(a: P, b: P, k: Int)] = []
        for (k, p) in polys.enumerated() {
            for w in walls(p) {
                ys.append(w.a.y)
                edges.append((w.a, w.b, k))
            }
        }
        for i in edges.indices {
            for j in (i + 1)..<max(edges.count, i + 1) where edges[i].k != edges[j].k {
                if let m = cross(edges[i].a, edges[i].b, edges[j].a, edges[j].b), m.t > 0, m.t < 1, m.u > 0, m.u < 1 {
                    ys.append(edges[i].a.y + m.t * (edges[i].b.y - edges[i].a.y))
                }
            }
        }
        ys.sort()
        func spans(_ p: [P], _ y: Double) -> [(Double, Double)] {
            let xs = walls(p).filter { ($0.a.y > y) != ($0.b.y > y) }
                .map { $0.a.x + ($0.b.x - $0.a.x) * (y - $0.a.y) / ($0.b.y - $0.a.y) }.sorted()
            return stride(from: 0, to: xs.count - 1, by: 2).map { (xs[$0], xs[$0 + 1]) }
        }
        var total = 0.0
        for i in 0..<max(0, ys.count - 1) {
            let h = ys[i + 1] - ys[i]
            if h < 1e-9 { continue }
            let y = (ys[i] + ys[i + 1]) / 2
            var left = spans(polys[0], y)
            for poly in polys.dropFirst() where !left.isEmpty {
                for c in spans(poly, y) {
                    var next: [(Double, Double)] = []
                    for s in left {
                        if c.1 <= s.0 || c.0 >= s.1 { next.append(s); continue }
                        if c.0 > s.0 { next.append((s.0, c.0)) }
                        if c.1 < s.1 { next.append((c.1, s.1)) }
                    }
                    left = next
                }
            }
            for s in left { total += (s.1 - s.0) * h }
        }
        return total
    }

    static func selfCrosses(_ pts: [P], closed: Bool) -> Bool {
        let n = pts.count, m = closed ? n : n - 1
        for i in 0..<max(m, 0) {
            for j in (i + 2)..<max(m, i + 2) {
                if closed, i == 0, j == n - 1 { continue }
                if let k = cross(pts[i], pts[(i + 1) % n], pts[j], pts[(j + 1) % n]),
                   k.t > 1e-6, k.t < 1 - 1e-6, k.u > 1e-6, k.u < 1 - 1e-6 { return true }
            }
        }
        return false
    }

    /// The same outline walked the other way. Each wall keeps its own hidden measurement.
    static func reversed(_ pts: [P]) -> [P] {
        let n = pts.count
        return (0..<n).map { j in
            let q = pts[n - 1 - j], wall = pts[(2 * n - 2 - j) % n]
            var p = P(q.x, q.y, hidden: n - 2 - j >= 0 && wall.hidden)
            if let s = wall.scanned { p.scanned = ScannedWall(added: s.added, face: s.faceEnd, faceEnd: s.face, length: s.length, taped: s.taped) }
            return p
        }
    }

    /// Drop doubled points and points in the middle of a straight wall.
    static func tidy(_ pts: [P]) -> [P] {
        var out = pts.indices.filter { !near(pts[$0], pts[($0 + 1) % pts.count]) }.map { pts[$0] }
        var i = 0
        while i < out.count, out.count > 3 {
            let a = out[(i - 1 + out.count) % out.count], b = out[(i + 1) % out.count]
            if distSeg(out[i], a, b) < 0.01 { out.remove(at: i); i = 0 } else { i += 1 }
        }
        return out
    }

    /// A closed outline without the corners where a wall only doubles back over the one before it: 32' and 2' back is one 30' wall.
    /// Fewer than three corners are left when it encloses nothing.
    static func withoutSpikes(_ pts: [P]) -> [P] {
        var out = pts, i = 0
        while i < out.count, out.count >= 3 {
            let a = out[(i - 1 + out.count) % out.count], p = out[i], b = out[(i + 1) % out.count]
            let ux = p.x - a.x, uy = p.y - a.y, vx = b.x - p.x, vy = b.y - p.y, long = max(hypot(ux, uy), hypot(vx, vy))
            // out and back leaves the same spot twice: the second one starts the wall that goes on from there
            if hypot(ux, uy) < 1e-4 { out.remove(at: (i - 1 + out.count) % out.count); i = 0; continue }
            // back the same way, with the shorter wall less than an eighth of an inch off the longer one
            if (ux * vx + uy * vy < 0 && abs(ux * vy - uy * vx) / long < 0.01) { out.remove(at: i); i = 0 } else { i += 1 }
        }
        return out
    }

    /// A list of spots where near ones share a number.
    struct Nodes {
        var at: [P] = []
        mutating func index(_ p: P) -> Int {
            if let i = at.firstIndex(where: { near(p, $0) }) { return i }
            at.append(P(p.x, p.y))
            return at.count - 1
        }
    }

    /// Outline `a` with outline `b`, which lies inside it against a wall, taken out. Gives the outline (or outlines) that
    /// are left, biggest first, or nil when `b` touches no wall of `a`: then there is a hole, and `a` keeps its outline. It
    /// keeps it too when the parts would not add up, as with a wall that lies a hair beside another.
    static func minus(_ a: [P], _ b: [P]) -> [[P]]? {
        func ccw(_ p: [P]) -> [P] { signedArea(p) < 0 ? reversed(p) : p }
        // every corner of the other outline that sits on one of these walls becomes a corner here too
        func marked(_ p: [P], with q: [P]) -> [P] {
            var out: [P] = []
            for w in walls(p) {
                out.append(w.a)
                out += q.filter { !near($0, w.a) && !near($0, w.b) && distSeg($0, w.a, w.b) < snap }
                    .sorted { dist($0, w.a) < dist($1, w.a) }.map { w.a.at($0.x, $0.y) }
            }
            return out
        }
        struct Wall {
            var f: Int, t: Int
            /// The corner that says what is known about this wall.
            var of: P
        }
        var nodes = Nodes()
        func numbered(_ p: [P]) -> [Wall] {
            let ids = p.map { nodes.index($0) }
            return ids.indices.map { Wall(f: ids[$0], t: ids[($0 + 1) % ids.count], of: p[$0]) }.filter { $0.f != $0.t }
        }
        let a0 = ccw(a), b0 = ccw(b)
        // b's corners first, so both areas end up with exactly the same corner where they meet
        let eb = numbered(marked(b0, with: a0)), ea = numbered(marked(a0, with: b0))
        func same(_ e: Wall, _ list: [Wall]) -> Bool { list.contains { $0.f == e.f && $0.t == e.t } }
        let inner = eb.filter { !same($0, ea) }
        if inner.count == eb.count { return nil }
        var left = ea.filter { !same($0, eb) } + inner.map { Wall(f: $0.t, t: $0.f, of: P(0, 0, hidden: $0.of.hidden)) }
        func dir(_ e: Wall) -> Double { atan2(nodes.at[e.t].y - nodes.at[e.f].y, nodes.at[e.t].x - nodes.at[e.f].x) }
        var out: [[P]] = [], sum = 0.0
        while !left.isEmpty {
            var ring = [left.removeFirst()]
            while ring[ring.count - 1].t != ring[0].f {
                let on = ring[ring.count - 1], h = dir(on)
                var pick: Int?, best = -Double.infinity
                for (i, e) in left.enumerated() where e.f == on.t {
                    var t = dir(e) - h
                    while t > .pi - 1e-9 { t -= 2 * .pi }
                    while t <= -.pi - 1e-9 { t += 2 * .pi }
                    if t > best { best = t; pick = i }
                }
                guard let pick else { return nil }
                ring.append(left.remove(at: pick))
            }
            let pts = ring.map { e -> P in
                var p = e.of.at(nodes.at[e.f].x, nodes.at[e.f].y)
                // a wall that was cut is not as long as it was in the scan any more
                if let s = p.scanned?.length, abs(s - dist(nodes.at[e.f], nodes.at[e.t])) > snap { p.scanned?.length = nil }
                return p
            }
            sum += signedArea(pts)
            if pts.count >= 3, signedArea(pts) > 0.5 { out.append(pts) }
        }
        if abs(sum - uncovered(a, by: [b])) > 0.1 { return nil }
        return out.sorted { signedArea($0) > signedArea($1) }
    }

    /// Do two outlines share a stretch of wall?
    static func touch(_ a: [P], _ b: [P]) -> Bool {
        for (p, q) in walls(a) {
            let l = dist(p, q)
            if l < snap { continue }
            let ux = (q.x - p.x) / l, uy = (q.y - p.y) / l
            for (c, d) in walls(b) {
                if abs((c.x - p.x) * uy - (c.y - p.y) * ux) > 0.03 || abs((d.x - p.x) * uy - (d.y - p.y) * ux) > 0.03 { continue }
                let s = (c.x - p.x) * ux + (c.y - p.y) * uy, t = (d.x - p.x) * ux + (d.y - p.y) * uy
                if min(l, max(s, t)) - max(0, min(s, t)) > 0.1 { return true }
            }
        }
        return false
    }

    /// A wall with its direction and the way it looks out of its area.
    struct Face {
        var a: P, b: P, length: Double
        var u: (x: Double, y: Double), out: (x: Double, y: Double)
    }

    static func faces(_ pts: [P]) -> [Face] {
        let s: Double = signedArea(pts) >= 0 ? 1 : -1
        return walls(pts).map { w in
            let d = dist(w.a, w.b), l = d == 0 ? 1 : d
            let u = (x: (w.b.x - w.a.x) / l, y: (w.b.y - w.a.y) / l)
            return Face(a: w.a, b: w.b, length: l, u: u, out: (s * u.y, -s * u.x))
        }
    }

    /// Of `walls`, the one that looks straight at wall `w`: how far off it is, and the stretch they share.
    static func facing(_ w: Face, _ walls: [Face]) -> (d: Double, from: Double, to: Double)? {
        var best: (d: Double, from: Double, to: Double)?
        for k in walls where k.out.x * w.out.x + k.out.y * w.out.y <= -0.9999 {
            func on(_ p: P) -> Double { (p.x - w.a.x) * w.u.x + (p.y - w.a.y) * w.u.y }
            let t0 = max(0, min(on(k.a), on(k.b))), t1 = min(w.length, max(on(k.a), on(k.b)))
            if t1 - t0 < 0.1 { continue }
            let d = (k.a.x - w.a.x) * w.out.x + (k.a.y - w.a.y) * w.out.y
            if best == nil || abs(d) < abs(best!.d) { best = (d, t0, t1) }
        }
        return best
    }

    /// How far the second wall turns off the first, or nil when the corner is square or there is none.
    public static func turn(_ a: SketchPoint, _ b: SketchPoint, _ c: SketchPoint) -> Double? {
        let u = atan2(b.y - a.y, b.x - a.x), v = atan2(c.y - b.y, c.x - b.x)
        var d = abs(u - v) * 180 / .pi
        if d > 180 { d = 360 - d }
        return abs(d - 90) < 0.5 || d > 179.5 || d < 0.5 ? nil : d
    }

    /// Slide a whole wall sideways. The walls next to it keep their direction and get longer or shorter, so the shape stays
    /// closed. Nil when that would fold the outline over itself.
    static func slide(_ pts: [P], wall ix: Int, by off: Double, closed: Bool) -> (points: [P], wall: Int)? {
        let n = pts.count, a = pts[ix], b = pts[(ix + 1) % n], l = dist(a, b)
        if l < 1e-9 { return nil }
        let ux = (b.x - a.x) / l, uy = (b.y - a.y) / l, nx = -uy, ny = ux
        let a1 = P(a.x + nx * off, a.y + ny * off), b1 = P(b.x + nx * off, b.y + ny * off)
        let prev = closed || ix > 0 ? pts[(ix - 1 + n) % n] : nil
        let next = closed || ix + 2 < n ? pts[(ix + 2) % n] : nil
        // where the neighbour's line meets the moved wall; `jog`: it runs along it, so a short new wall joins the two
        func meet(_ far: P?, _ p: P, _ moved: P) -> (p: P, jog: Bool)? {
            guard let far else { return (moved, false) }
            let len = dist(p, far)
            guard let m = cross(far, p, a1, b1), abs(((p.x - far.x) * uy - (p.y - far.y) * ux) / len) >= 0.02 else { return (moved, true) }
            return m.t * len < snap ? nil : (P(far.x + m.t * (p.x - far.x), far.y + m.t * (p.y - far.y)), false)
        }
        guard let s = meet(prev, a, a1), let e = meet(next, b, b1) else { return nil }
        let a2 = a.at(r6(s.p.x), r6(s.p.y)), b2 = e.jog ? P(r6(e.p.x), r6(e.p.y)) : b.at(r6(e.p.x), r6(e.p.y))
        if (b2.x - a2.x) * ux + (b2.y - a2.y) * uy < snap { return nil }
        var out: [P] = [], at = ix
        for (i, p) in pts.enumerated() {
            if i == ix {
                if s.jog { out.append(P(p.x, p.y)) }
                at = out.count
                out.append(a2)
                if e.jog, (ix + 1) % n == 0 { out.append(b2) }
            } else if i == (ix + 1) % n {
                if e.jog, i == 0 { out.append(p) } else {
                    out.append(b2)
                    if e.jog { out.append(p) }
                }
            } else { out.append(p) }
        }
        if (ix + 1) % n == 0, !e.jog { at = out.count - 1 }
        return selfCrosses(out, closed: closed) ? nil : (out, at)
    }
}
