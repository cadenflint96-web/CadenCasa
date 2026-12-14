import Foundation

private typealias G = SketchGeometry

/// One room as the scanner reports it: loose walls, a floor, and things it recognized. This turns them into one closed
/// outline along the inside faces of the walls. Feet, seen from above.
public struct RoomPieces: Sendable, Equatable {
    public struct Wall: Sendable, Equatable {
        public var a: SketchPoint, b: SketchPoint
        /// The top of the wall above the floor, where it is highest and where it is lowest.
        public var height: Double, lowest: Double
        public var isCurved: Bool
        /// The scanner followed the wall up to its top edge. Where it didn't, the wall ends where the camera stopped looking,
        /// and its height says nothing about the ceiling.
        public var topSeen: Bool

        public init(a: SketchPoint, b: SketchPoint, height: Double, lowest: Double? = nil, isCurved: Bool = false, topSeen: Bool = true) {
            self.a = a
            self.b = b
            self.height = height
            self.lowest = lowest ?? height
            self.isCurved = isCurved
            self.topSeen = topSeen
        }

        var length: Double { G.dist(a, b) }
    }

    public var walls: [Wall]
    /// Corners of the floor in order. The scanner's floor is always closed: it lies on the walls it saw, and runs straight across
    /// where it saw none.
    public var floor: [SketchPoint]
    public var saw: Set<Sighting>
    public var called: String?

    public init(walls: [Wall] = [], floor: [SketchPoint] = [], saw: Set<Sighting> = [], called: String? = nil) {
        self.walls = walls
        self.floor = floor
        self.saw = saw
        self.called = called
    }

    /// The scanner's meters (x to the right, y up, z toward the one who started) on a plan: straight ahead is up.
    public static func plan(_ p: SIMD3<Float>) -> SketchPoint { SketchPoint(Double(p.x) * feet, -Double(p.z) * feet) }
    public static let feet = 1 / 0.3048

    /// How far apart two walls can end and still make a corner.
    static let reach = 1.0

    /// The walls as one closed line, corner by corner. Nil while one is still missing.
    public var loop: [SketchPoint]? {
        // a half wall or a counter is no outside of a room
        let all = walls.filter { $0.length > 0.3 && $0.height >= 4 }
        guard all.count >= 3, !all.contains(where: \.isCurved), let first = all.indices.max(by: { all[$0].length < all[$1].length }) else { return nil }
        var left = Set(all.indices), chain = [all[first]]
        left.remove(first)
        while chain.count <= all.count {
            let end = chain.last!.b, home = G.dist(end, chain[0].a)
            // the nearest wall that starts or ends here
            let next = left.map { i in (i: i, d: min(G.dist(end, all[i].a), G.dist(end, all[i].b))) }.min { ($0.d, $0.i) < ($1.d, $1.i) }
            if chain.count >= 3, home <= Self.reach, home <= (next?.d ?? .infinity) + 1e-9 { break }
            guard let next, next.d <= Self.reach else { return nil }
            var w = all[next.i]
            if G.dist(end, w.b) < G.dist(end, w.a) { swap(&w.a, &w.b) }
            chain.append(w)
            left.remove(next.i)
        }
        guard chain.count >= 3, G.dist(chain.last!.b, chain[0].a) <= Self.reach else { return nil }
        // a wall that stands in the room may be left over, but not much of it
        let used = chain.reduce(0) { $0 + $1.length }, total = all.reduce(0) { $0 + $1.length }
        if used < total * 0.8 { return nil }

        var out: [SketchPoint] = []
        for i in chain.indices {
            let v = chain[(i - 1 + chain.count) % chain.count], w = chain[i]
            func way(_ k: Wall) -> (x: Double, y: Double) { ((k.b.x - k.a.x) / k.length, (k.b.y - k.a.y) / k.length) }
            let mid = SketchPoint((v.b.x + w.a.x) / 2, (v.b.y + w.a.y) / 2)
            if let c = ScanSquare.meet(v.a, way(v), w.a, way(w)), G.dist(c, mid) <= Self.reach * 1.5 { out.append(c) }
            // two walls in one line, or with a small step between them: both ends stay
            else if G.dist(v.b, w.a) < 0.05 { out.append(mid) } else { out += [v.b, w.a] }
        }
        return Self.isUsable(out) ? out : nil
    }

    /// The outline the room gets: its walls, or the scanner's floor when the walls don't close.
    public var outline: [SketchPoint]? {
        if let loop { return Self.counterclockwise(loop) }
        let f = Self.simpler(floor)
        return Self.isUsable(f) ? Self.counterclockwise(f) : nil
    }

    /// The highest wall, and the lowest top when that is clearly lower, or when it is under 7 ft and the highest is not: a few
    /// inches are the scanner's, but not when they decide whether the room counts. Only a wall whose top was seen can say that
    /// the ceiling is low. `seen` is false when no wall's top was: then the height is only how far up the scanner looked.
    public var ceiling: (highest: Double, lowest: Double?, seen: Bool)? {
        let all = walls.filter { $0.height >= 4 && $0.length >= 1.5 }
        guard let high = all.map(\.height).max() else { return nil }
        let tops = all.filter(\.topSeen)
        let low = tops.map(\.lowest).filter { $0 >= 4 }.min() ?? high
        let apart = high - low > 0.5 || ScanMath.isUnderSeven(low) && !ScanMath.isUnderSeven(high)
        return (ScanMath.fine(high), apart ? ScanMath.fine(low) : nil, !tops.isEmpty)
    }

    /// Nil when there is not enough to make a room of.
    public var room: ScannedRoom? {
        guard let outline, let ceiling else { return nil }
        var r = ScannedRoom(outline: outline.map { SketchPoint(ScanMath.fine($0.x), ScanMath.fine($0.y)) }, ceiling: ceiling.highest, lowest: ceiling.lowest, saw: saw, called: called)
        r.unseen = Self.unseen(outline, walls)
        if !ceiling.seen { r.ceilingSeen = false }
        return r
    }

    /// Nothing is missing any more: the walls close, or only doorways are left open.
    public var isClosed: Bool { loop != nil || room.map { $0.unseen == nil } ?? false }

    /// The longest stretch of an outline that no wall was seen along, in feet: the scanner drew it straight across. Nil up to
    /// 4 ft, which is a doorway.
    static func unseen(_ outline: [SketchPoint], _ walls: [Wall]) -> Double? {
        var most = 0.0
        for s in G.walls(outline) {
            let l = G.dist(s.a, s.b)
            if l <= 4 { continue }
            func t(_ p: SketchPoint) -> Double { ((p.x - s.a.x) * (s.b.x - s.a.x) + (p.y - s.a.y) * (s.b.y - s.a.y)) / l }
            func off(_ p: SketchPoint) -> Double { abs((p.x - s.a.x) * (s.b.y - s.a.y) - (p.y - s.a.y) * (s.b.x - s.a.x)) / l }
            // a wall right behind this side, at most half a foot away from it
            let seen = walls.filter { off($0.a) < 0.5 && off($0.b) < 0.5 }.map { (from: min(t($0.a), t($0.b)), to: max(t($0.a), t($0.b))) }.sorted { $0.from < $1.from }
            var at = 0.0
            for k in seen {
                most = max(most, min(k.from, l) - at)
                at = max(at, k.to)
            }
            most = max(most, l - at)
        }
        return most > 4 ? ScanMath.tenth(most) : nil
    }

    private static func isUsable(_ p: [SketchPoint]) -> Bool { p.count >= 3 && abs(G.signedArea(p)) >= 4 && !G.selfCrosses(p, closed: true) }
    private static func counterclockwise(_ p: [SketchPoint]) -> [SketchPoint] { G.signedArea(p) < 0 ? p.reversed() : p }

    /// Leaves out corners that change the line by less than half an inch. A round wall becomes a few straight pieces.
    static func simpler(_ p: [SketchPoint], _ most: Double = 0.5 / 12) -> [SketchPoint] {
        var p = p.enumerated().filter { G.dist($0.element, p[($0.offset + 1) % p.count]) > 1e-3 }.map(\.element)
        guard p.count > 3, let far = p.indices.max(by: { G.dist(p[0], p[$0]) < G.dist(p[0], p[$1]) }) else { return p }
        func run(_ l: ArraySlice<SketchPoint>) -> [SketchPoint] {
            guard l.count > 2, let a = l.first, let b = l.last, let i = l.indices.dropFirst().dropLast().max(by: { G.distSeg(l[$0], a, b) < G.distSeg(l[$1], a, b) }) else { return Array(l.dropLast()) }
            return G.distSeg(l[i], a, b) <= most ? [a] : run(l[l.startIndex...i]) + run(l[i...])
        }
        p.append(p[0])
        return run(p[0...far]) + run(p[far...])
    }
}

extension ScannedRoom {
    /// Apple's scanner is made for rooms up to about 30 ft.
    public static let longest = 30.0

    /// "ceiling 8'", "ceiling 5.2' to 9'", "ceiling not scanned"
    public var ceilingText: String {
        ceilingSeen == false ? "not scanned" : (lowest.map { ScanMath.height($0) + " to " } ?? "") + ScanMath.height(ceiling)
    }

    /// Said on the room page when some of the ceiling is under 7 ft.
    public var lowNote: String {
        !isLow ? "" : (lowest.map { "The ceiling comes down to \(ScanMath.height($0))" } ?? "The ceiling is \(ScanMath.height(ceiling))") + ", under 7′. You decide how it counts at the end."
    }

    /// Said on the room page when a part of the outline is not measured.
    public var unseenNote: String {
        unseen.map { "\(SketchFormat.length($0)) of this outline has no wall behind it. That is fine where the room is open to the next one. If there is a wall, scan it again." } ?? ""
    }

    public static func turned(_ p: SketchPoint, _ degrees: Double) -> SketchPoint { ScanSquare.turned(p, degrees) }

    /// The room with its walls straight up and down.
    public var squared: [SketchPoint] {
        let turn = ScanSquare.turn(of: [outline])
        return ScanSquare.straight(outline.map { ScanSquare.turned($0, -turn) }, squaring: true)
    }

    /// Width × depth: "13.2' × 14'"
    public var sizeText: String {
        let b = ScanRegion(outline: squared).box
        return "\(SketchFormat.length(ScanMath.tenth(b.x1 - b.x0))) × \(SketchFormat.length(ScanMath.tenth(b.y1 - b.y0)))"
    }

    public var isTooLong: Bool {
        let b = ScanRegion(outline: squared).box
        return max(b.x1 - b.x0, b.y1 - b.y0) > Self.longest + 1
    }
}
