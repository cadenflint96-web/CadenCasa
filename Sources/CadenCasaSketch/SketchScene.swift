import CadenCasaCore
import CoreGraphics
import Foundation

private typealias G = SketchGeometry

/// Everything on the working sheet, in screen points: shapes, dots and writing, all placed so that no two pieces of writing
/// lie on each other. The painter only draws it, and the touch code only asks it which measurement is under a finger.
public struct SketchScene: Sendable {
    public typealias Outline = [CGPoint]

    public struct Box: Hashable, Sendable {
        public var x: Double, y: Double, w: Double, h: Double
        public var center: CGPoint { CGPoint(x: x, y: y) }

        func overlap(_ o: Box) -> Double { max(0, (w + o.w) / 2 - abs(x - o.x)) * max(0, (h + o.h) / 2 - abs(y - o.y)) }

        /// Does a wall run through this box?
        func isCrossed(by s: Stretch) -> Bool {
            let x0 = x - w / 2, x1 = x + w / 2, y0 = y - h / 2, y1 = y + h / 2, dx = s.b.x - s.a.x, dy = s.b.y - s.a.y
            var t0 = 0.0, t1 = 1.0
            func clip(_ p: Double, _ q: Double) -> Bool {
                if abs(p) < 1e-9 { return q >= 0 }
                let t = q / p
                if p < 0 { if t > t1 { return false }; t0 = max(t0, t) } else { if t < t0 { return false }; t1 = min(t1, t) }
                return true
            }
            return clip(-dx, s.a.x - x0) && clip(dx, x1 - s.a.x) && clip(-dy, s.a.y - y0) && clip(dy, y1 - s.a.y)
        }
    }

    struct Stretch { var a: CGPoint, b: CGPoint }

    public struct Dot: Hashable, Sendable {
        public enum Kind: Sendable { case corner, smallCorner, inLine }
        public var at: CGPoint, kind: Kind
    }

    public struct Dimension: Hashable, Sendable {
        public var text: String, box: Box, isPicked: Bool
        /// The wall it belongs to. Outlines that were left open have none: their measurements can't be picked.
        public var side: Sketcher.Side?
    }

    public struct Tag: Hashable, Sendable {
        public enum Kind: Sendable { case leg, angle, wayBack }
        public var text: String, box: Box, kind: Kind
    }

    public struct AreaName: Hashable, Sendable {
        public var lines: [String], squareFeet: String, note: String, box: Box, hasType: Bool
    }

    public struct Room: Hashable, Sendable { public var text: String, box: Box, isPicked: Bool }

    public struct Waiting: Hashable, Sendable {
        public var line: Outline, legs: Outline, corner: Outline, text: String, label: CGPoint
    }

    public var size: CGSize
    public var scale: SketchScale
    /// Size of the writing. 1 on the phone.
    public var writing: Double

    // Shapes, back to front
    public var otherFloors: [Outline] = []
    public var living: [Outline] = []
    public var notLiving: [Outline] = []
    public var untyped: [Outline] = []
    public var preview: Outline = []
    public var alongside: [Outline] = []
    public var picked: [Outline] = []
    public var asked: Outline = []
    public var waysBack: [Outline] = []
    public var repeatLine: Outline = []
    public var open: [Outline] = []
    public var side: Outline = []
    public var waiting: Waiting?
    /// The two ways of the angle key, at their real size (Mac).
    public var turns: [Outline] = []

    public var dots: [Dot] = []
    public var repeatDot: CGPoint?
    /// Both ends of every outline that was left open, and the start of the one being drawn.
    public var openEnds: [CGPoint] = []
    public var pen: CGPoint?
    public var cursor: CGPoint?

    public var dimensions: [Dimension] = []
    public var tags: [Tag] = []
    public var names: [AreaName] = []
    public var rooms: [Room] = []
    public var hiddenCount = 0

    /// `report` must be the one of `s.shown`.
    public init(_ s: Sketcher, report: SketchReport) {
        let doc = s.shown, layer = doc.layer, g = s.scale(), mode = s.mode, B = s.writing
        size = s.canvas
        scale = g
        writing = B
        func px(_ pts: [SketchPoint]) -> Outline { pts.map(g.screen) }
        let mine = doc.onLayer()

        // ----- shapes -----
        living = mine.filter { report.livingIDs.contains($0.id) }.map { px($0.points) }
        notLiving = mine.filter { $0.scope != nil && !report.livingIDs.contains($0.id) }.map { px($0.points) }
        untyped = mine.filter { $0.scope == nil }.map { px($0.points) }
        if s.showOthers { otherFloors = doc.areas.filter { $0.layer != layer.id }.map { px($0.points) } }
        if let a = s.pickedArea {
            picked = [px(a.points)] + doc.cuts(in: a).map(px)
            if mode == .modify { alongside = doc.group(of: a.id, alone: s.alone).filter { $0 != a.id }.compactMap { doc.area($0) }.map { px($0.points) } }
        }
        if let a = doc.area(s.question?.id), a.layer == layer.id { asked = px(a.points) }

        // ----- the outline being drawn -----
        let chain = layer.chain, pen = doc.pen, start = chain.points[0], wait = s.shownWaiting
        let walls = chain.points + (wait.map { [$0.end] } ?? [])
        preview = wait?.landing.map { px($0.points) } ?? (walls.count >= 3 ? px(walls) : [])
        open = ((chain.isOpen ? [chain] : []) + layer.parked).map { px($0.points) }
        let last = walls[walls.count - 1], wayBack = G.dist(last, start)
        let showsWayBack = walls.count >= 3 && wayBack >= G.snap && wait?.landing == nil
        if showsWayBack { waysBack.append(px([last, start])) }
        waysBack += layer.parked.map { px([$0.points[$0.points.count - 1], $0.points[0]]) }
        if mode != .labels {
            openEnds = layer.parked.flatMap { px([$0.points[0], $0.points[$0.points.count - 1]]) } + (chain.isOpen ? [g.screen(start)] : [])
            self.pen = g.screen(pen)
        }
        if mode == .cursor { cursor = s.cursor.map(g.screen) }
        if s.device == .mac { turns = s.turnEnds.map { px([pen, $0]) } }

        // ----- writing. `taken`: where something is written already -----
        var taken: [Box] = []
        let wide = s.canvas.width, high = s.canvas.height
        func width(_ t: String) -> Double { Double(t.count) * 6.3 * B + 4 }
        var found: [Tag] = []
        /// Small writing: the first of the given spots that is free, else the least crowded one.
        func tag(_ spots: [CGPoint], _ t: String, _ kind: Tag.Kind) {
            var best = Box(x: 0, y: 0, w: 0, h: 0), least = Double.infinity
            for (i, p) in spots.enumerated() {
                let r = Box(x: p.x, y: p.y, w: width(t) + 6, h: 15 * B)
                var k = Double(i) * 0.1 + taken.reduce(0) { $0 + r.overlap($1) }
                if r.x < 16 || r.x > wide - 16 || r.y < 8 { k += 500 }
                if k < least { least = k; best = r }
            }
            taken.append(best)
            found.append(Tag(text: t, box: best, kind: kind))
        }

        if let w = wait {
            let a = g.screen(pen), b = g.screen(w.end), l = max(hypot(b.x - a.x, b.y - a.y), 1e-6)
            let dx = (b.x - a.x) / l, dy = (b.y - a.y) / l, text = SketchFormat.length(w.wall.length)
            var nx = dy, ny = -dx, out = Waiting(line: [a, b], legs: [], corner: [], text: text, label: .zero)
            let away = abs(nx) * (width(text) / 2 + 4) + abs(ny) * 10
            if abs(w.wall.dx) > G.snap, abs(w.wall.dy) > G.snap {
                // an angled wall shows its two legs, as TOTAL does
                let k = g.screen(w.wall.upFirst ? SketchPoint(pen.x, w.end.y) : SketchPoint(w.end.x, pen.y))
                out.legs = [a, k, b]
                if (k.x - (a.x + b.x) / 2) * nx + (k.y - (a.y + b.y) / 2) * ny > 0 { nx = -nx; ny = -ny }
                let drawn = Self.stretches(px(chain.points), closed: false)
                for (p, q, v) in [(a, k, w.wall.upFirst ? w.wall.dy : w.wall.dx), (k, b, w.wall.upFirst ? w.wall.dx : w.wall.dy)] {
                    let l = hypot(q.x - p.x, q.y - p.y)
                    if l < 4 { continue }
                    let t = SketchFormat.length(abs(v))
                    var ax = (q.y - p.y) / l, ay = -(q.x - p.x) / l
                    if ax * nx + ay * ny > 0 { ax = -ax; ay = -ay }
                    let o = 5 + abs(ax) * width(t) / 2 + abs(ay) * 7
                    let at = [0, 8, 16, -2 * o].map { CGPoint(x: (p.x + q.x) / 2 + ax * (o + $0), y: (p.y + q.y) / 2 + ay * (o + $0)) }
                    let clear = at.filter { c in !drawn.contains { Box(x: c.x, y: c.y, w: width(t), h: 11).isCrossed(by: $0) } }
                    tag(clear.isEmpty ? at : clear, t, .leg)
                }
            }
            out.label = CGPoint(x: max(24, min(wide - 24, (a.x + b.x) / 2 + nx * (away + 6))), y: (a.y + b.y) / 2 + ny * (away + 6))
            taken.append(Box(x: out.label.x, y: out.label.y, w: width(text) + 14, h: 20))
            taken.append(Box(x: b.x, y: b.y, w: 16, h: 16))
            if chain.points.count >= 2 {
                // TOTAL's small mark where the waiting wall leaves the last one at a right angle
                let c = g.screen(chain.points[chain.points.count - 2]), m = max(hypot(c.x - a.x, c.y - a.y), 1e-6)
                let ux = (c.x - a.x) / m, uy = (c.y - a.y) / m
                if abs(ux * dx + uy * dy) < 0.009 {
                    out.corner = [CGPoint(x: a.x + ux * 11, y: a.y + uy * 11), CGPoint(x: a.x + (ux + dx) * 11, y: a.y + (uy + dy) * 11),
                                  CGPoint(x: a.x + dx * 11, y: a.y + dy * 11)]
                }
            }
            waiting = out
        }

        /// The angle of a corner, only where it is not square.
        func bend(_ a: SketchPoint, _ b: SketchPoint, _ c: SketchPoint) {
            guard let d = G.turn(a, b, c) else { return }
            let p = g.screen(b), u = g.screen(a), v = g.screen(c)
            let l1 = max(hypot(u.x - p.x, u.y - p.y), 1e-6), l2 = max(hypot(v.x - p.x, v.y - p.y), 1e-6)
            let x = (u.x - p.x) / l1 + (v.x - p.x) / l2, y = (u.y - p.y) / l1 + (v.y - p.y) / l2, l = max(hypot(x, y), 1e-6)
            tag([25, 34, -22, 44, -32, 56].map { CGPoint(x: p.x + x / l * $0, y: p.y + y / l * $0) }, "\(Int(d.rounded()))°", .angle)
        }
        if mode == .draw { for i in walls.indices.dropFirst().dropLast() { bend(walls[i - 1], walls[i], walls[i + 1]) } }
        if showsWayBack {
            let a = g.screen(last), b = g.screen(start)
            if hypot(a.x - b.x, a.y - b.y) > 46 {
                tag([0.5, 0.4, 0.6, 0.3, 0.7].map { CGPoint(x: a.x + (b.x - a.x) * $0, y: a.y + (b.y - a.y) * $0) }, SketchFormat.length(wayBack), .wayBack)
            }
        }

        // ----- the picked wall -----
        if let sel = s.shownSide, let pts = Sketcher.points(doc, sel), let info = Sketcher.info(doc, sel) {
            side = px([info.a, info.b])
            let n = pts.count, i = sel.wall, closed = sel.area != nil
            if closed || i > 0 { bend(pts[(i - 1 + n) % n], pts[i], pts[(i + 1) % n]) }
            if closed || i + 2 < n { bend(pts[i], pts[(i + 1) % n], pts[(i + 2) % n]) }
        }

        // ----- dots -----
        if mode == .draw, s.placing == nil {
            let d = s.dots(end: wait?.end)
            // not behind the phone's arrow pad
            func behindPad(_ q: CGPoint) -> Bool { s.device == .phone && q.x <= 145 && q.y >= high - 145 }
            dots = d.inLine.map(g.screen).filter { !behindPad($0) }.map { Dot(at: $0, kind: .inLine) } + d.corners.map { Dot(at: g.screen($0), kind: .corner) }
        } else { dots = mine.flatMap(\.points).map { Dot(at: g.screen($0), kind: .smallCorner) } }
        if let r = s.offeredRepeat { repeatDot = g.screen(r); repeatLine = px([pen, r]) }

        // ----- rooms first, then names, then the measurements around them -----
        var lines = mine.flatMap { Self.stretches(px($0.points), closed: true) } + Self.stretches(px(walls), closed: false)
        lines += layer.parked.flatMap { Self.stretches(px($0.points), closed: false) }
        rooms = doc.rooms().filter { $0.label.layer == layer.id }.map { r in
            let q = g.screen(r.label.point), box = Box(x: q.x, y: q.y, w: (Double(r.text.count) * 6.3 + 14) * B, h: 18 * B)
            taken.append(box)
            return Room(text: r.text, box: box, isPicked: s.selectedLabel == r.label.id)
        }
        let partly = Set(report.relations.parts.map(\.id))
        var gapAt: [Int: Double] = [:]
        for k in report.gaps { gapAt[k.id] = max(gapAt[k.id] ?? 0, k.distance) }
        names = mine.map { ($0, ($0.size * 10).rounded()) }.sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }.map(\.0).map { a in
            let cuts = doc.cuts(in: a), sq = SketchFormat.area(report.relations.net[a.id] ?? 0) + " sq ft"
            let note = partly.contains(a.id) ? "partly inside" : gapAt[a.id].map { SketchFormat.length($0) + " gap" } ?? ""
            func seat(_ text: [String]) -> (name: AreaName, cost: Double) {
                let w = (max(text.map { Double($0.count) * 6.6 }.max() ?? 0, Double(sq.count) * 5.5, Double(note.count) * 5.6) + 4) * B
                let h = 14 * B * Double(text.count + (note.isEmpty ? 1 : 2))
                let at = Self.seat(a.points, cuts: cuts, w, h, g, lines, taken)
                return (AreaName(lines: text, squareFeet: sq, note: note, box: at.box, hasType: a.scope != nil), at.cost)
            }
            var best = seat([a.name])
            if best.cost >= 600, let two = Self.twoLines(a.name) {
                let other = seat(two)
                if other.cost < best.cost { best = other }
            }
            taken.append(best.name.box)
            return best.name
        }

        struct Edge { var p: SketchPoint, q: SketchPoint, length: Double, way: Double, side: Sketcher.Side? }
        var edges: [Edge] = []
        func add(_ pts: [SketchPoint], closed: Bool, inward: Bool, _ side: (Int) -> Sketcher.Side?) {
            let way: Double = (G.signedArea(pts) >= 0 ? 1 : -1) * (inward ? -1 : 1)
            for (i, w) in G.walls(pts, closed: closed).enumerated() {
                let l = G.dist(w.a, w.b)
                if l >= 0.3 { edges.append(Edge(p: w.a, q: w.b, length: l, way: way, side: side(i))) }
            }
        }
        for a in mine { add(a.points, closed: true, inward: report.relations.host[a.id] != nil) { .init(area: a.id, wall: $0) } }
        if chain.isOpen { add(chain.points, closed: false, inward: false) { .init(area: nil, wall: $0) } }
        for p in layer.parked { add(p.points, closed: false, inward: false) { _ in nil } }
        /// The areas on neither side of a wall: its number in there would read as theirs.
        func others(_ p: SketchPoint, _ q: SketchPoint) -> [[CGPoint]] {
            let l = G.dist(p, q), m = SketchPoint((p.x + q.x) / 2, (p.y + q.y) / 2), nx = -(q.y - p.y) / l * 0.2, ny = (q.x - p.x) / l * 0.2
            let sides = [SketchPoint(m.x + nx, m.y + ny), SketchPoint(m.x - nx, m.y - ny)]
            return mine.filter { a in !sides.contains { G.inside($0, a.points) } }.map { $0.points.map(g.screen) }
        }
        var seen: [(SketchPoint, SketchPoint)] = []
        // the longest first (areas before lines of the same length, as they were added)
        for (_, e) in edges.enumerated().sorted(by: { $0.element.length != $1.element.length ? $0.element.length > $1.element.length : $0.offset < $1.offset }) {
            // a wall that two areas share prints once
            if seen.contains(where: { sameWall($0, (e.p, e.q)) }) { continue }
            seen.append((e.p, e.q))
            if e.p.hidden { hiddenCount += 1; continue }
            // zoomed in: only walls you can see
            guard let vis = Self.onScreen(Stretch(a: g.screen(e.p), b: g.screen(e.q)), s.canvas) else { continue }
            let text = SketchFormat.length(e.length)
            let box = Self.seat(vis, nx: e.way * (e.q.y - e.p.y) / e.length, ny: e.way * (e.q.x - e.p.x) / e.length, width(text), 13 * B, lines, taken, s.canvas, foreign: others(e.p, e.q))
            taken.append(box)
            dimensions.append(Dimension(text: text, box: box, isPicked: e.side != nil && s.selectedDimension == e.side, side: e.side))
        }
        tags = found
    }

    /// The measurement under a finger. `slop`: a little around the number counts too.
    public func dimension(at p: CGPoint, slop: Bool) -> Sketcher.Side? {
        dimensions.first { $0.side != nil && abs(p.x - $0.box.x) < $0.box.w / 2 + (slop ? 4 : 0) && abs(p.y - $0.box.y) < $0.box.h / 2 + (slop ? 5 : 0) }?.side
    }

    // MARK: Where the writing goes

    static func stretches(_ pts: Outline, closed: Bool) -> [Stretch] {
        (0..<max(0, closed ? pts.count : pts.count - 1)).map { Stretch(a: pts[$0], b: pts[($0 + 1) % pts.count]) }
    }

    /// The part of a wall that is on the screen, or nil.
    static func onScreen(_ s: Stretch, _ size: CGSize) -> Stretch? {
        var t0 = 0.0, t1 = 1.0
        let a = s.a, dx = s.b.x - a.x, dy = s.b.y - a.y, l = hypot(dx, dy)
        for (p, q) in [(-dx, a.x - 6), (dx, size.width - 6 - a.x), (-dy, a.y - 6), (dy, size.height - 6 - a.y)] {
            if abs(p) < 1e-9 { if q < 0 { return nil }; continue }
            if p < 0 { t0 = max(t0, q / p) } else { t1 = min(t1, q / p) }
        }
        if t1 - t0 < 1e-6 || (t1 - t0) * l < min(14, l * 0.9) { return nil }
        return Stretch(a: CGPoint(x: a.x + dx * t0, y: a.y + dy * t0), b: CGPoint(x: a.x + dx * t1, y: a.y + dy * t1))
    }

    /// A name that is too wide for its area, on two lines of about the same length.
    static func twoLines(_ name: String) -> [String]? {
        let w = name.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        if w.count < 2 { return nil }
        let ways = (1..<w.count).map { [w[..<$0].joined(separator: " "), w[$0...].joined(separator: " ")] }
        return ways.min { max($0[0].count, $0[1].count) < max($1[0].count, $1[1].count) }
    }

    /// The name and square feet of an area: inside it, clear of walls, rooms and the areas cut out of it.
    static func seat(_ pts: [SketchPoint], cuts: [[SketchPoint]], _ w: Double, _ h: Double, _ g: SketchScale, _ walls: [Stretch], _ taken: [Box]) -> (box: Box, cost: Double) {
        let px = pts.map(g.screen), c = g.screen(G.centroid(pts))
        let x0 = px.map(\.x).min()!, x1 = px.map(\.x).max()!, y0 = px.map(\.y).min()!, y1 = px.map(\.y).max()!
        let over = max(0, w - (x1 - x0)) + max(0, h - (y1 - y0))
        func cost(_ x: Double, _ y: Double) -> Double {
            let r = Box(x: x, y: y, w: w, h: h), near = Box(x: x, y: y, w: w + 30, h: h + 30), f = g.feet(CGPoint(x: x, y: y))
            var k = !G.inside(f, pts) || cuts.contains { G.inside(f, $0) } ? 4000.0 : 0, hit = 0.0
            for s in walls { if r.isCrossed(by: s) { hit += 1 } else if near.isCrossed(by: s) { k += 40 } }
            // too big to fit anywhere: then the middle is the best place, not hanging off one side,
            // and of two ways to write it the one that sticks out less
            if hit > 0 { k = (k >= 4000 ? 4000 : 0) + 600 + hit + over }
            for o in taken { k += r.overlap(o) * 2 }
            return k + hypot(x - c.x, y - c.y) * 0.5
        }
        var best = Box(x: c.x, y: c.y, w: w, h: h), least = cost(c.x, c.y)
        if least < 1 { return (best, least) }
        let step = max(5, min(12, (x1 - x0) / 14, (y1 - y0) / 14))
        // at most 80 tries each way, or a mistyped 6000' wall stops the screen for seconds
        let across = max(step, (x1 - x0) / 80), downward = max(step, (y1 - y0) / 80)
        for y in stride(from: y0 + downward, to: y1, by: downward) {
            for x in stride(from: x0 + across, to: x1, by: across) {
                let k = cost(x, y)
                if k < least { least = k; best = Box(x: x, y: y, w: w, h: h) }
            }
        }
        return (best, least)
    }

    /// One measurement: beside the middle of its wall if there is room, else a little along it or further out.
    static func seat(_ s: Stretch, nx: Double, ny: Double, _ w: Double, _ h: Double, _ walls: [Stretch], _ taken: [Box], _ size: CGSize, foreign: [[CGPoint]] = []) -> Box {
        func isForeign(_ x: Double, _ y: Double) -> Bool { let f = SketchPoint(x, y); return foreign.contains { G.inside(f, $0.map { SketchPoint($0.x, $0.y) }) } }
        let p = s.a, q = s.b, half = abs(nx) * w / 2 + abs(ny) * h / 2
        var best = Box(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2, w: w, h: h), least = Double.infinity
        func look(_ along: [Double], _ outs: [Double], _ extra: Double?) {
            for (o, out) in outs.enumerated() {
                for (i, side) in [1.0, -1].enumerated() {
                    for (t, at) in along.enumerated() {
                        let d = side * (half + 4 + out)
                        let r = Box(x: p.x + (q.x - p.x) * at + nx * d, y: p.y + (q.y - p.y) * at + ny * d, w: w, h: h)
                        var k = Double(o * 6 + i * 3 + t)
                        if let extra { k = extra + hypot(r.x - (p.x + q.x) / 2, r.y - (p.y + q.y) / 2) * 0.6 }
                        if r.x - w / 2 < 2 || r.x + w / 2 > size.width - 2 || r.y - h / 2 < 2 || r.y + h / 2 > size.height - 2 { k += 900 }
                        for z in taken { let v = r.overlap(z); if v > 0 { k += 500 + v * 10 } }
                        for z in walls where r.isCrossed(by: z) { k += 60 }
                        if k < least, isForeign(r.x, r.y) { k += 120 }
                        if k < least { least = k; best = r }
                    }
                }
            }
        }
        look([0.5, 0.36, 0.64, 0.22, 0.78], [0, 10, 20, 32, 46], nil)
        // a crowded corner: look further out and past the ends of the wall before ever printing on something
        if least >= 60 { look([0.5, 0.2, 0.8, 0, 1, -0.3, 1.3, -0.6, 1.6, -1, 2], [0, 6, 14, 28, 42, 56, 72], 10) }
        return best
    }
}
