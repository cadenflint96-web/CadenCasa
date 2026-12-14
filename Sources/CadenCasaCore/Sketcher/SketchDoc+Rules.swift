import Foundation

private typealias G = SketchGeometry

/// Net square feet, hosts and overlaps for every area of a sketch.
public struct SketchRelations: Sendable {
    public struct Part: Hashable, Sendable {
        /// Area `id` lies partly over area `over`: `squareFeet` of its `of`.
        public var id: Int, over: Int, squareFeet: Double, of: Double
    }
    /// What each area counts for, with everything that lies inside it taken out.
    public var net: [Int: Double] = [:]
    /// The smallest area each one sits completely inside.
    public var host: [Int: Int] = [:]
    public var parts: [Part] = []
    /// Outlines that cross or lie over themselves: their square feet can't be trusted.
    public var crossed: [Int] = []
    /// Areas that lose all of their floor to what lies over them.
    public var covered: [Int] = []
}

public struct SketchGap: Hashable, Sendable {
    public var stay: Int, from: Int
    /// The smaller of the two: the gap is written under its name.
    public var id: Int
    public var distance: Double, along: Double
    var notes: [SketchGapNote]
}

extension SketchArea {
    /// Where two areas lie over each other, does this one lose the floor? The bigger one does. Of two the same size (a copy)
    /// it is the older one, whatever turning it did to the last decimals. Nil for the area itself.
    func givesWay(to other: SketchArea) -> Bool? {
        if id == other.id { return nil }
        let d = size - other.size
        return abs(d) <= 0.01 ? id < other.id : d > 0
    }
}

extension SketchDoc {
    static func shared(_ a: [SketchPoint], _ b: [SketchPoint]) -> Double { abs(G.signedArea(a)) - G.uncovered(a, by: [b]) }

    // MARK: Areas inside and over each other

    func host(of a: SketchArea) -> SketchArea? {
        let mine = a.size
        var best: SketchArea?
        for q in onLayer(a.layer) where q.id != a.id {
            let s = q.size
            if s <= mine + 0.01 || s >= best?.size ?? .infinity { continue }
            if Self.shared(a.points, q.points) >= mine - 0.05 { best = q }
        }
        return best
    }

    /// Where two areas lie over each other the smaller one keeps the floor and the bigger one loses it, so nothing is ever
    /// counted twice.
    public func relations() -> SketchRelations {
        var out = SketchRelations()
        for a in areas {
            let mine = a.size
            let cuts = onLayer(a.layer).filter { $0.givesWay(to: a) == false }
            out.net[a.id] = cuts.isEmpty ? mine : G.uncovered(a.points, by: cuts.map(\.points))
            out.host[a.id] = host(of: a)?.id
            for c in cuts {
                let sh = Self.shared(c.points, a.points)
                if sh > 0.1, sh < c.size - 0.1 { out.parts.append(.init(id: c.id, over: a.id, squareFeet: sh, of: c.size)) }
            }
            // an outline that meets itself in a corner or runs along its own wall crosses nothing, but then the floor it
            // goes around is not what its corners add up to
            if G.selfCrosses(a.points, closed: true) || abs(mine - G.uncovered(a.points, by: [])) > 0.1 { out.crossed.append(a.id) }
            else if mine > 0.1, out.net[a.id]! < 0.1 { out.covered.append(a.id) }
        }
        return out
    }

    /// The outlines that lie over this area and are taken out of it.
    public func cuts(in a: SketchArea) -> [[SketchPoint]] {
        onLayer(a.layer).filter { $0.givesWay(to: a) == false && Self.shared($0.points, a.points) > 0.1 }.map(\.points)
    }

    /// TOTAL's way: the bigger area gives the space up for good. If that leaves it in two parts, both stay.
    mutating func carve(_ big: Int, _ small: [SketchPoint]) {
        guard let i = index(of: big), let left = G.minus(areas[i].points, small), let first = left.first else { return }
        refindWalls(of: big, before: areas[i].points, after: first)
        areas[i].points = first
        for pts in left.dropFirst() {
            var part = areas[i]
            part.id = newID()
            part.points = pts
            if part.scope == nil { part.twin = big }
            areas.append(part)
        }
    }

    /// Which areas move together. `alone`: the area itself and whatever lies inside it. Otherwise everything that touches it
    /// comes along too.
    public func group(of id: Int, alone: Bool) -> [Int] {
        guard let me = area(id) else { return [] }
        let all = onLayer(me.layer)
        var ids = [id]
        if alone || host(of: me) != nil {
            ids += all.filter { $0.id != me.id && $0.size < me.size - 0.01 && Self.shared($0.points, me.points) >= $0.size - 0.05 }.map(\.id)
            return ids
        }
        var i = 0
        while i < ids.count {
            let cur = all.first { $0.id == ids[i] }!
            for a in all where !ids.contains(a.id) && (G.touch(a.points, cur.points) || Self.shared(a.points, cur.points) > 0.1) { ids.append(a.id) }
            i += 1
        }
        return ids
    }

    // MARK: Gaps

    public func gaps() -> [SketchGap] {
        var out: [SketchGap] = []
        for e in gapNotes {
            guard let stay = area(e.stay), let from = area(e.from) else { continue }
            let mine = G.faces(stay.points)
            guard mine.indices.contains(e.wall) else { continue }
            let w = mine[e.wall]
            guard let f = G.facing(w, G.faces(from.points)), f.d >= G.snap else { continue }
            func at(_ t: Double, _ d: Double) -> SketchPoint { SketchPoint(w.a.x + w.u.x * t + w.out.x * d, w.a.y + w.u.y * t + w.out.y * d) }
            // something drawn in the gap fills it
            if G.uncovered([at(f.from, 0), at(f.to, 0), at(f.to, f.d), at(f.from, f.d)], by: onLayer(stay.layer).map(\.points)) < 0.1 { continue }
            // one gap can run past several stretches of the same wall
            if let k = out.firstIndex(where: { abs($0.distance - f.d) < 0.05 && Set([$0.stay, $0.from]) == Set([stay.id, from.id]) }) {
                out[k].notes.append(e)
                if out[k].stay == stay.id { out[k].along += f.to - f.from }
                continue
            }
            out.append(SketchGap(stay: stay.id, from: from.id, id: stay.size <= from.size ? stay.id : from.id,
                                 distance: f.d, along: f.to - f.from, notes: [e]))
        }
        return out
    }

    /// Forget the notes that no longer stand for a gap. Notes about an area that is open right now are kept: the gap is still
    /// there when its outline closes again.
    mutating func sweepGaps() {
        let open = Set(layers.flatMap { [$0.chain] + $0.parked }.compactMap { $0.reopened?.id })
        let real = Set(gaps().flatMap(\.notes))
        let there = open.union(areas.map(\.id))
        gapNotes = gapNotes.filter { real.contains($0) || (open.contains($0.stay) || open.contains($0.from)) && there.isSuperset(of: [$0.stay, $0.from]) }
    }

    /// An area's outline changed: find the same wall again in the new one.
    mutating func refindWalls(of id: Int, before: [SketchPoint], after: [SketchPoint]) {
        guard gapNotes.contains(where: { $0.stay == id }) else { return }
        let old = G.faces(before), new = G.faces(after)
        for i in gapNotes.indices where gapNotes[i].stay == id && old.indices.contains(gapNotes[i].wall) {
            let w = old[gapNotes[i].wall]
            var best = Double.infinity
            for (k, f) in new.enumerated() where f.out.x * w.out.x + f.out.y * w.out.y >= 0.9999 {
                let d = hypot((f.a.x + f.b.x - w.a.x - w.b.x) / 2, (f.a.y + f.b.y - w.a.y - w.b.y) / 2)
                if d < best { best = d; gapNotes[i].wall = k }
            }
        }
    }

    /// The walls of other areas that lie against these walls of area `id`.
    func leaning(on walls: [SketchGeometry.Face], of me: SketchArea) -> [SketchGapNote] {
        onLayer(me.layer).filter { $0.id != me.id }.flatMap { q -> [SketchGapNote] in
            let over = Self.shared(q.points, me.points) > 0.1
            return G.faces(q.points).enumerated().compactMap { i, w in
                guard let f = G.facing(w, walls), over ? f.d < G.snap : abs(f.d) < G.snap else { return nil }
                return SketchGapNote(stay: q.id, wall: i, from: me.id)
            }
        }
    }

    mutating func note(_ new: [SketchGapNote]) { gapNotes = gapNotes.filter { !new.contains($0) } + new }

    // MARK: Corners and the dot jump

    /// Every corner on this floor (and, with `ghosts`, on the others).
    func corners(ghosts: Bool) -> [SketchPoint] {
        areas.filter { ghosts || $0.layer == layer.id }.flatMap(\.points) + layer.chain.points + layer.parked.flatMap(\.points)
    }

    /// The red dots an arrow can reach from a spot, nearest first.
    /// A straight arrow (across, or up and down): every place on the way that is in line with a corner, and every slanted
    /// wall it meets. A slanted arrow: only real things on its line, a corner it runs exactly into or a drawn wall it
    /// meets. A place that is merely level with a corner is not one, or lone dots show up far from the drawing.
    func jumps(from: SketchPoint, _ degrees: Double, ghosts: Bool) -> [SketchPoint] {
        let u = G.unit(degrees), cs = corners(ghosts: ghosts), slanted = abs(u.x) > 1e-9 && abs(u.y) > 1e-9
        var ts: [Double] = []
        func add(_ t: Double) { if t > G.snap { ts.append(t) } }
        for p in cs {
            let dx = p.x - from.x, dy = p.y - from.y
            if slanted {
                if abs(dx * u.y - dy * u.x) < G.snap { add(dx * u.x + dy * u.y) }
            } else if abs(u.x) > 1e-9 { add(dx / u.x) } else { add(dy / u.y) }
        }
        let far = SketchPoint(from.x + u.x, from.y + u.y)
        for a in onLayer() {
            for (p, q) in G.walls(a.points) where slanted || abs(p.x - q.x) >= G.snap && abs(p.y - q.y) >= G.snap {
                if let m = G.cross(from, far, p, q), m.u > -1e-6, m.u < 1 + 1e-6 { add(m.t) }
            }
        }
        var out: [SketchPoint] = []
        for t in ts.sorted() {
            let spot = SketchPoint(G.r6(from.x + u.x * t), G.r6(from.y + u.y * t))
            let corner = cs.first { G.near($0, spot) }
            let p = corner.map { SketchPoint($0.x, $0.y) } ?? spot
            if let was = out.last, G.near(was, p) {
                if corner != nil { out[out.count - 1] = p }
            } else { out.append(p) }
        }
        return out
    }

    /// Direction of the last wall. With no wall yet, straight right.
    static func heading(_ pts: [SketchPoint]) -> Double {
        guard pts.count >= 2 else { return 0 }
        let a = pts[pts.count - 2], b = pts[pts.count - 1]
        return (atan2(b.y - a.y, b.x - a.x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The blue dot: where the last angled wall would end if it were repeated (same turn, same length). Only after a
    /// turn gentler than a square corner, the kind a bay window or an octagon is made of. After a sharp turn the repeat
    /// doubles back across the drawing and lands somewhere that means nothing.
    public var repeatDot: SketchPoint? {
        let pts = layer.chain.points, n = pts.count
        guard n >= 3 else { return nil }
        let h1 = Self.heading(Array(pts.dropLast())), h2 = Self.heading(pts)
        var turn = (h2 - h1).truncatingRemainder(dividingBy: 360)
        if turn > 180 { turn -= 360 } else if turn <= -180 { turn += 360 }
        if abs(turn) < 0.5 || abs(turn) > 89.5 { return nil }
        let l = G.dist(pts[n - 1], pts[n - 2]), u = G.unit(G.r6(h2 + turn))
        let end = SketchPoint(G.r6(pts[n - 1].x + u.x * l), G.r6(pts[n - 1].y + u.y * l))
        return G.near(end, pts[0]) ? SketchPoint(pts[0].x, pts[0].y) : end
    }

    // MARK: Closing

    public enum Landing: Equatable, Sendable {
        case start([SketchPoint])
        case wall([SketchPoint], of: String)

        public var points: [SketchPoint] {
            switch self { case let .start(p), let .wall(p, _): p }
        }
    }

    /// What drawing a wall to this spot would close, if anything.
    public func landing(at end: SketchPoint) -> Landing? {
        let ch = layer.chain
        if ch.points.count >= 3, G.near(end, ch.points[0]) { return .start(ch.points) }
        if ch.reopened != nil { return nil }
        return wallClose(ch.points + [end])
    }

    /// An outline that starts on a wall and comes back to a wall is closed by the walls already there. Of the ways round, the
    /// smallest shape is the one that was drawn.
    private func wallClose(_ pts: [SketchPoint]) -> Landing? {
        guard pts.count >= 2 else { return nil }
        let here = onLayer(), st = pts[0], en = pts[pts.count - 1]
        let a = here.filter { G.onEdge(st, $0.points) }, b = here.filter { G.onEdge(en, $0.points) }
        if a.isEmpty || b.isEmpty { return nil }
        // a pen that only traces existing walls has not drawn anything new yet
        let drewSomething = G.walls(pts, closed: false).contains { w in
            let mid = SketchPoint((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2)
            return !here.contains { G.onEdge(mid, $0.points) }
        }
        if !drewSomething { return nil }
        var ways: [(way: [SketchPoint], name: String)] = []
        for k in a where b.contains(where: { $0.id == k.id }) {
            var ring: [SketchPoint] = []
            func add(_ p: SketchPoint) { if !ring.contains(where: { G.near(p, $0) }) { ring.append(SketchPoint(p.x, p.y)) } }
            for w in G.walls(k.points) {
                add(w.a)
                [st, en].filter { G.distSeg($0, w.a, w.b) < G.snap }.sorted { G.dist($0, w.a) < G.dist($1, w.a) }.forEach(add)
            }
            guard let i0 = ring.firstIndex(where: { G.near($0, en) }), let i1 = ring.firstIndex(where: { G.near($0, st) }) else { continue }
            let m = ring.count
            for step in [1, m - 1] {
                var way: [SketchPoint] = [], i = (i0 + step) % m
                while i != i1, way.count < m { way.append(ring[i]); i = (i + step) % m }
                ways.append((way, k.name))
            }
        }
        if ways.isEmpty, let way = Self.alongWalls(here, from: en, to: st) { ways.append((way, b[0].name)) }
        var best: Landing?, smallest = Double.infinity
        for k in ways {
            let poly = G.tidy(pts + k.way)
            if poly.count < 3 { continue }
            let s = abs(G.signedArea(poly))
            if s > 0.5, s < smallest, !G.selfCrosses(poly, closed: true) { smallest = s; best = .wall(poly, of: k.name) }
        }
        return best
    }

    /// Shortest way along existing walls between two spots that sit on different areas.
    private static func alongWalls(_ areas: [SketchArea], from: SketchPoint, to: SketchPoint) -> [SketchPoint]? {
        var nodes = G.Nodes()
        let a0 = nodes.index(from), b0 = nodes.index(to)
        for a in areas { for p in a.points { _ = nodes.index(p) } }
        var link = Array(repeating: [(to: Int, length: Double)](), count: nodes.at.count)
        for a in areas {
            for w in G.walls(a.points) {
                let on = nodes.at.indices.filter { G.distSeg(nodes.at[$0], w.a, w.b) < G.snap }
                    .sorted { G.dist(nodes.at[$0], w.a) < G.dist(nodes.at[$1], w.a) }
                for (c, d) in zip(on, on.dropFirst()) {
                    let l = G.dist(nodes.at[c], nodes.at[d])
                    link[c].append((d, l))
                    link[d].append((c, l))
                }
            }
        }
        var dist = Array(repeating: Double.infinity, count: nodes.at.count), prev = Array(repeating: -1, count: nodes.at.count)
        var done = Set<Int>()
        dist[a0] = 0
        while true {
            guard let u = dist.indices.filter({ !done.contains($0) && dist[$0] < .infinity }).min(by: { dist[$0] < dist[$1] }) else { return nil }
            if u == b0 { break }
            done.insert(u)
            for e in link[u] where dist[u] + e.length < dist[e.to] { dist[e.to] = dist[u] + e.length; prev[e.to] = u }
        }
        var way: [SketchPoint] = [], k = prev[b0]
        while k >= 0, k != a0 { way.insert(nodes.at[k], at: 0); k = prev[k] }
        return way
    }

    // MARK: Open outlines

    /// Outlines that were started and never closed. They are in no total, so they get said out loud.
    public var openOutlines: [(layerIndex: Int, name: String)] {
        layers.enumerated().flatMap { i, l in ([l.chain] + l.parked).filter(\.isOpen).map { _ in (i, l.name) } }
    }

    // MARK: Room labels

    /// Every label with the words it shows: bedrooms and baths are always numbered, other rooms only when there are more.
    public func rooms() -> [(label: SketchLabel, text: String)] {
        let totals = Dictionary(grouping: labels, by: \.kind).mapValues(\.count)
        var seen: [String: Int] = [:]
        return labels.map { l in
            seen[l.kind, default: 0] += 1
            return (l, Self.roomName(l.kind, number: seen[l.kind]!, of: totals[l.kind]!, own: l.own))
        }
    }

    static func roomName(_ kind: String, number: Int, of total: Int, own: Bool) -> String {
        if own { return kind }
        if kind == "Bedroom" { return "Bedroom \(number)" }
        if kind == "Full Bath" { return "Bath \(number)" }
        return total > 1 ? "\(kind) \(number)" : kind
    }
}
