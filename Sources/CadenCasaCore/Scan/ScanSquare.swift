import Foundation

private typealias G = SketchGeometry

/// Squares up what the scanner saw. Its walls are right to within an inch or two and never quite at a right angle.
enum ScanSquare {
    typealias P = SketchPoint

    /// A step in a wall smaller than this (3″) is the scanner's, not the house's.
    static let jog = 0.25

    /// How far the rooms are turned: between -45° and 45°, so the sketch keeps the way the scan was started (straight ahead
    /// is up). The walls of every room count, long ones more than short ones.
    static func turn(of rooms: [[P]]) -> Double {
        func angles(_ list: [[P]]) -> [(deg: Double, length: Double)] {
            list.flatMap { G.walls($0) }.compactMap { w in
                let l = G.dist(w.a, w.b)
                return l < 0.5 ? nil : (atan2(w.b.y - w.a.y, w.b.x - w.a.x) * 180 / .pi, l)
            }
        }
        /// The direction most of the wall length agrees on.
        func main(_ a: [(deg: Double, length: Double)], near: Double?) -> Double? {
            var best: Double?, most = 0.0
            for k in a {
                let pull = a.reduce(0) { let d = off($1.deg, k.deg); return abs(d) < 5 ? $0 + $1.length * (1 - abs(d) / 5) : $0 }
                if pull > most * 1.0001 { most = pull; best = k.deg }
            }
            guard let best else { return nil }
            let close = a.filter { abs(off($0.deg, best)) < 5 }, all = close.reduce(0) { $0 + $1.length }
            let deg = best + close.reduce(0) { $0 + off($1.deg, best) * $1.length } / all
            let from = near ?? 0
            return from + off(deg, from)
        }
        let first = rooms.first.flatMap { main(angles([$0]), near: nil) }
        return main(angles(rooms), near: first) ?? 0
    }

    /// From b to a in degrees, counting every quarter turn as the same direction: -45 up to 45.
    static func off(_ a: Double, _ b: Double, per: Double = 90) -> Double {
        let d = (a - b).truncatingRemainder(dividingBy: per)
        return d > per / 2 ? d - per : d <= -per / 2 ? d + per : d
    }

    static func turned(_ p: P, _ degrees: Double) -> P {
        let c = cos(degrees * .pi / 180), s = sin(degrees * .pi / 180)
        return P(p.x * c - p.y * s, p.x * s + p.y * c)
    }

    private struct Line {
        var u: (x: Double, y: Double)
        /// A spot on it.
        var p: P
        var length: Double
        var square: Bool
        func follows(_ o: Line) -> Bool { u.x * o.u.x + u.y * o.u.y > 0.9995 }
        func height(_ q: P) -> Double { -(q.x - p.x) * u.y + (q.y - p.y) * u.x }
    }

    /// Walls almost straight up, down or across become exactly that (and walls close to 45° exactly 45°), steps under 3″ go
    /// to the average of the two sides, and small cut-off corners become corners. `squaring` is off for an outline that is
    /// square already and only needs its steps taken out.
    static func straight(_ pts: [P], squaring: Bool) -> [P] {
        let start = ScanMath.tidy(G.signedArea(pts) < 0 ? pts.reversed() : pts)
        if start.count < 3 { return start }
        var lines = G.walls(start).map { w -> Line in
            let l = G.dist(w.a, w.b), deg = atan2(w.b.y - w.a.y, w.b.x - w.a.x) * 180 / .pi
            var line = Line(u: ((w.b.x - w.a.x) / l, (w.b.y - w.a.y) / l), p: P((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2), length: l, square: abs(off(deg, 0)) < 1e-4)
            let d = off(deg, 0), slant = off(deg, 45)
            if line.square || (squaring && (abs(d) <= 7 || (abs(d) <= 20 && l * sin(abs(d) * .pi / 180) <= 0.15))) {
                line.u = G.unit(G.round0(deg / 90) * 90)
                line.square = true
            } else if squaring, abs(slant) <= 4 { line.u = G.unit(G.round0((deg - 45) / 90) * 90 + 45) }
            return line
        }
        /// Two walls that run on in the same direction are one wall. Each counts for its length.
        func merged(_ a: Line, _ b: Line) -> Line {
            var m = a.length >= b.length ? a : b
            let o = a.length >= b.length ? b : a, all = a.length + b.length, h = m.height(o.p) * o.length / all
            m.p = P(m.p.x - m.u.y * h, m.p.y + m.u.x * h)
            m.length = all
            return m
        }
        var guardrail = 0
        while lines.count > 3, guardrail < 500 {
            guardrail += 1
            let n = lines.count
            if let i = lines.indices.first(where: { lines[$0].follows(lines[($0 + 1) % n]) }) {
                let m = merged(lines[i], lines[(i + 1) % n])
                lines[i] = m
                lines.remove(at: (i + 1) % n)
                continue
            }
            // the smallest step or cut-off corner that is left
            let at = corners(lines)
            // as it is now, or as it was seen: taking out one step can stretch the one next to it
            let size = lines.indices.map { min(lines[$0].length, G.dist(at[$0], at[($0 + 1) % n])) }
            let small = lines.indices.filter { i in
                let a = lines[(i - 1 + n) % n], b = lines[(i + 1) % n]
                return size[i] < jog && a.u.x * b.u.x + a.u.y * b.u.y > -0.9
            }
            guard let i = small.min(by: { size[$0] < size[$1] }) else { break }
            lines.remove(at: i)
        }
        for i in lines.indices where lines[i].square { lines[i].p = P(ScanMath.fine(lines[i].p.x), ScanMath.fine(lines[i].p.y)) }
        let out = corners(lines).map { P(ScanMath.fine($0.x), ScanMath.fine($0.y)) }
        // when squaring up goes wrong, crooked but true is better
        let was = G.signedArea(start), now = G.signedArea(out)
        if G.selfCrosses(out, closed: true) || abs(now - was) > max(6, was * 0.08) { return start.map { P(ScanMath.fine($0.x), ScanMath.fine($0.y)) } }
        return out
    }

    /// Where each wall starts: the spot where it meets the one before it.
    private static func corners(_ lines: [Line]) -> [P] {
        lines.indices.map { i in
            let b = lines[i], a = lines[(i - 1 + lines.count) % lines.count]
            return meet(a.p, a.u, b.p, b.u) ?? P((a.p.x + b.p.x) / 2, (a.p.y + b.p.y) / 2)
        }
    }

    /// Where two lines meet. Straight ones give their own number back exactly, so a wall stays perfectly straight.
    static func meet(_ p: P, _ u: (x: Double, y: Double), _ q: P, _ v: (x: Double, y: Double)) -> P? {
        let den = u.x * v.y - u.y * v.x
        if abs(den) < 1e-6 { return nil }
        let t = ((q.x - p.x) * v.y - (q.y - p.y) * v.x) / den
        return P(u.x == 0 ? p.x : v.x == 0 ? q.x : p.x + t * u.x, u.y == 0 ? p.y : v.y == 0 ? q.y : p.y + t * u.y)
    }
}
