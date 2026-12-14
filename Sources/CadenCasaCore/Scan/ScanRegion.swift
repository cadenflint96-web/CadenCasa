import Foundation

private typealias G = SketchGeometry

/// Floor space with any number of outlines. Outlines around it run counterclockwise, holes in it clockwise.
struct ScanRegion: Sendable {
    typealias P = SketchPoint

    var loops: [[P]]

    init(_ loops: [[P]] = []) { self.loops = loops }
    /// One outline, whichever way round it was walked.
    init(outline: [P]) { loops = [G.signedArea(outline) < 0 ? Array(outline.reversed()) : outline] }

    var edges: [(a: P, b: P)] { loops.flatMap { G.walls($0) } }
    var squareFeet: Double { loops.reduce(0) { $0 + G.signedArea($1) } }
    var isEmpty: Bool { loops.isEmpty }

    var box: (x0: Double, y0: Double, x1: Double, y1: Double) {
        let p = loops.flatMap { $0 }, x = p.map(\.x), y = p.map(\.y)
        return (x.min() ?? 0, y.min() ?? 0, x.max() ?? 0, y.max() ?? 0)
    }

    func contains(_ p: P) -> Bool {
        var c = false
        for l in loops {
            var a = l[l.count - 1]
            for b in l {
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { c.toggle() }
                a = b
            }
        }
        return c
    }
}

/// Growing, shrinking and tracing floor space. A spot counts as "within k" when a square, k to each side of it, touches the
/// wall: rooms sit square to each other, so a wall between two of them fills up without rounding any corner off.
enum ScanMath {
    typealias P = SketchPoint

    /// To a tenth of a foot, halves up, as everywhere on the sketch.
    static func tenth(_ v: Double) -> Double { G.round0(v * 10 + 1e-7) / 10 + 0 }
    /// To a hundredth of a foot, an eighth of an inch.
    static func hundredth(_ v: Double) -> Double { G.round0(v * 100 + 1e-7) / 100 + 0 }
    /// 6.96 ft is under 7 ft, though it is 7.0 to a tenth. ANSI asks for 7 ft, not for about 7 ft.
    static func isUnderSeven(_ v: Double) -> Bool { hundredth(v) < 7 }
    /// A ceiling height in words: to a tenth, unless that would make a ceiling just under 7 ft read 7'.
    static func height(_ v: Double) -> String {
        isUnderSeven(v) && tenth(v) >= 7 ? SketchFormat.plain(hundredth(v)) + "'" : SketchFormat.length(tenth(v))
    }
    /// Scanned positions are kept to a thousandth of a foot, so no two lines are ever "almost" the same.
    static func fine(_ v: Double) -> Double { G.round0(v * 1000) / 1000 + 0 }

    /// Is the wall a–b less than k away from p (measured with the square)?
    static func isNear(_ p: P, _ a: P, _ b: P, _ k: Double) -> Bool {
        if p.x <= min(a.x, b.x) - k || p.x >= max(a.x, b.x) + k || p.y <= min(a.y, b.y) - k || p.y >= max(a.y, b.y) + k { return false }
        if a.x == b.x || a.y == b.y { return true }
        // the part of the wall inside the square's left and right side, then its top and bottom
        let ax = a.x - p.x, ay = a.y - p.y, dx = b.x - a.x, dy = b.y - a.y
        var lo = 0.0, hi = 1.0
        for (s, d) in [(ax, dx), (ay, dy)] {
            let t = (-k - s) / d, u = (k - s) / d
            lo = max(lo, min(t, u))
            hi = min(hi, max(t, u))
        }
        return lo < hi
    }

    static func isNear(_ p: P, _ edges: [(a: P, b: P)], _ k: Double) -> Bool { edges.contains { isNear(p, $0.a, $0.b, k) } }

    /// The outline of a wall with the square pushed along it.
    private static func swept(_ a: P, _ b: P, _ k: Double) -> [(a: P, b: P)] {
        let pts = [a, b].flatMap { p in [(-k, -k), (k, -k), (k, k), (-k, k)].map { P(p.x + $0.0, p.y + $0.1) } }
            .sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func half(_ list: [P]) -> [P] {
            var h: [P] = []
            for p in list {
                while h.count >= 2, (h[h.count - 1].x - h[h.count - 2].x) * (p.y - h[h.count - 2].y) - (h[h.count - 1].y - h[h.count - 2].y) * (p.x - h[h.count - 2].x) <= 1e-12 { h.removeLast() }
                h.append(p)
            }
            return Array(h.dropLast())
        }
        return G.walls(half(pts) + half(pts.reversed()))
    }

    static func grown(_ r: [ScanRegion], by k: Double) -> ScanRegion {
        let edges = r.flatMap(\.edges)
        return traced(edges.flatMap { swept($0.a, $0.b, k) }) { p in r.contains { $0.contains(p) } || isNear(p, edges, k) }
    }

    static func shrunk(_ r: ScanRegion, by k: Double) -> ScanRegion {
        let edges = r.edges
        return traced(edges.flatMap { swept($0.a, $0.b, k) }) { p in r.contains(p) && !isNear(p, edges, k) }
    }

    /// Everything narrower than 2k fills up; the rest stays exactly where it is.
    static func closed(_ r: [ScanRegion], by k: Double) -> ScanRegion {
        shrunk(grown(r, by: k), by: k)
    }

    /// The outline of all the spots for which `inside` is true, put together from stretches of the lines in `lines`.
    static func traced(_ lines: [(a: P, b: P)], _ inside: (P) -> Bool) -> ScanRegion {
        var nodes = ScanNodes()
        struct Pair: Hashable { var a: Int, b: Int }
        var seen = Set<Pair>(), from: [Int: [Int]] = [:]
        let box = lines.map { (min($0.a.x, $0.b.x), min($0.a.y, $0.b.y), max($0.a.x, $0.b.x), max($0.a.y, $0.b.y)) }
        for (i, l) in lines.enumerated() {
            let dx = l.b.x - l.a.x, dy = l.b.y - l.a.y, len = hypot(dx, dy)
            if len < 1e-6 { continue }
            // cut it wherever another line crosses it, ends on it or lies along it
            var cuts = [0.0, 1.0]
            for (j, m) in lines.enumerated() where j != i {
                if box[i].0 > box[j].2 + 1e-6 || box[j].0 > box[i].2 + 1e-6 || box[i].1 > box[j].3 + 1e-6 || box[j].1 > box[i].3 + 1e-6 { continue }
                let ex = m.b.x - m.a.x, ey = m.b.y - m.a.y, den = dx * ey - dy * ex
                if abs(den) < 1e-9 * len {
                    for q in [m.a, m.b] where abs((q.x - l.a.x) * dy - (q.y - l.a.y) * dx) < 1e-6 * len {
                        cuts.append(((q.x - l.a.x) * dx + (q.y - l.a.y) * dy) / (len * len))
                    }
                    continue
                }
                let t = ((m.a.x - l.a.x) * ey - (m.a.y - l.a.y) * ex) / den, u = ((m.a.x - l.a.x) * dy - (m.a.y - l.a.y) * dx) / den
                if u > -1e-6, u < 1 + 1e-6 { cuts.append(t) }
            }
            let ids = cuts.filter { $0 >= 0 && $0 <= 1 }.sorted().map { nodes.index(P(l.a.x + $0 * dx, l.a.y + $0 * dy)) }
            for (a, b) in zip(ids, ids.dropFirst()) where a != b {
                if !seen.insert(Pair(a: min(a, b), b: max(a, b))).inserted { continue }
                let p = nodes.at[a], q = nodes.at[b], d = hypot(q.x - p.x, q.y - p.y), nx = -(q.y - p.y) / d * 1e-4, ny = (q.x - p.x) / d * 1e-4
                let mx = (p.x + q.x) / 2, my = (p.y + q.y) / 2
                let left = inside(P(mx + nx, my + ny)), right = inside(P(mx - nx, my - ny))
                if left != right { from[left ? a : b, default: []].append(left ? b : a) }
            }
        }
        // walk the stretches with the space on the left, always turning as far left as possible
        var out: [[P]] = []
        for start in from.keys.sorted() {
            while let first = from[start]?.popLast() {
                var ring = [start], at = first, last = start
                while at != start {
                    ring.append(at)
                    guard let next = from[at], !next.isEmpty else { ring = []; break }
                    let p = nodes.at[last], c = nodes.at[at], h = atan2(c.y - p.y, c.x - p.x)
                    func turn(_ k: Int) -> Double {
                        var t = atan2(nodes.at[k].y - c.y, nodes.at[k].x - c.x) - h
                        while t > .pi - 1e-9 { t -= 2 * .pi }
                        while t <= -.pi - 1e-9 { t += 2 * .pi }
                        return t
                    }
                    let i = next.indices.max { turn(next[$0]) < turn(next[$1]) }!
                    last = at
                    at = from[at]!.remove(at: i)
                }
                let loop = tidy(ring.map { nodes.at[$0] })
                if loop.count >= 3, abs(G.signedArea(loop)) > 1e-3 { out.append(loop) }
            }
        }
        return ScanRegion(out)
    }

    /// Leave out the corners in the middle of a straight wall.
    static func tidy(_ pts: [P]) -> [P] {
        var out = pts, i = 0
        while i < out.count, out.count >= 3 {
            let a = out[(i - 1 + out.count) % out.count], p = out[i], b = out[(i + 1) % out.count], l = G.dist(a, b)
            if G.dist(a, p) < 1e-5 || abs((p.x - a.x) * (b.y - a.y) - (p.y - a.y) * (b.x - a.x)) < 1e-5 * max(l, 1e-5) { out.remove(at: i); i = max(0, i - 1) } else { i += 1 }
        }
        return out
    }

    /// A spot well inside an outline: its middle, or where there is the most room when the middle is too close to a wall.
    static func middle(of r: ScanRegion) -> P {
        func room(_ p: P) -> Double { r.contains(p) ? r.edges.map { G.distSeg(p, $0.a, $0.b) }.min() ?? 0 : -1 }
        guard let main = r.loops.max(by: { G.signedArea($0) < G.signedArea($1) }) else { return P(0, 0) }
        let c = G.centroid(main), b = r.box, n = 24
        var best = P(c.x, c.y), most = room(c)
        let steps = (0...n).map(Double.init)
        let spots = steps.flatMap { i in steps.map { P(b.x0 + (b.x1 - b.x0) * i / Double(n), b.y0 + (b.y1 - b.y0) * $0 / Double(n)) } }
        let roomiest = spots.map { (p: $0, r: room($0)) }.max { $0.r < $1.r }
        if let k = roomiest, most < 0.6 * k.r { best = P(fine(k.p.x), fine(k.p.y)); most = k.r }
        return best
    }
}

/// Corners, where two that are the same to a few millionths of a foot share a number.
private struct ScanNodes {
    private struct Cell: Hashable { var x: Int, y: Int }
    private var cells: [Cell: [Int]] = [:]
    var at: [SketchPoint] = []

    mutating func index(_ p: SketchPoint) -> Int {
        let size = 1e-3, cx = Int((p.x / size).rounded(.down)), cy = Int((p.y / size).rounded(.down))
        for x in (cx - 1)...(cx + 1) {
            for y in (cy - 1)...(cy + 1) {
                for i in cells[Cell(x: x, y: y)] ?? [] where abs(at[i].x - p.x) < 5e-6 && abs(at[i].y - p.y) < 5e-6 { return i }
            }
        }
        at.append(SketchPoint(p.x, p.y))
        cells[Cell(x: cx, y: cy), default: []].append(at.count - 1)
        return at.count - 1
    }
}
