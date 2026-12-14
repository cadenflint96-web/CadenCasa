import simd

/// One look of the LiDAR: how far away everything in the picture is.
public struct DepthLook: Sendable {
    public var width: Int
    public var height: Int
    /// Row by row from the top left, straight ahead from the camera and not along the ray. Meters.
    public var meters: [Float]
    /// 0 is a guess, 1 is fair, 2 is sure.
    public var trust: [UInt8]
    /// The lens, in dots of this picture.
    public var focal: SIMD2<Float>
    public var middle: SIMD2<Float>
    /// Where the camera is: x to the right of the picture, y up, looking along -z.
    public var place: simd_float4x4

    public init(width: Int, height: Int, meters: [Float], trust: [UInt8], focal: SIMD2<Float>, middle: SIMD2<Float>, place: simd_float4x4) {
        self.width = width
        self.height = height
        self.meters = meters
        self.trust = trust
        self.focal = focal
        self.middle = middle
        self.place = place
    }
}

/// Puts many looks of the LiDAR together into one net over every surface it has seen. For the eye only: the scan page shows
/// it so a bare spot stands out. No measurement is ever taken from it.
///
/// The room is a block of small cells that each remember how far in front of or behind a surface they are, averaged over the
/// looks. The net runs where that changes from front to back.
public struct SurfaceNet {
    /// A piece of the net, about a yard wide.
    public struct Piece: Sendable {
        public var id: SIMD3<Int32>
        /// x, y, z of one point after the other, in meters.
        public var points: [Float]
        /// Three points for each triangle. Empty when nothing is there any more.
        public var corners: [UInt32]
    }

    /// The width of the mesh, about 2⅜ inches.
    public static let cell: Float = 0.06
    /// How deep behind a surface a look still says anything. Less than an inside wall is thick, or its two sides would mix.
    static let reach: Float = 0.1
    /// The LiDAR is good up to about 16 ft.
    public static let far: Float = 5
    private static let near: Float = 0.2
    private static let side = 16
    /// Looks it takes before a cell counts, so that one bad look draws nothing.
    private static let enough: Float = 1.5
    /// Older looks fade after this many, so that what was moved away goes away.
    private static let most: Float = 20

    private final class Block {
        /// For each cell how far in front (+) or behind (-), from -1 to 1, and how many looks it comes from.
        var cells = [SIMD2<Float>](repeating: .zero, count: side * side * side)
        /// Cells that changed sides or count now and didn't when the net was last drawn here.
        var news = 0
        var isTouched = false
        var drawn = 0
        var hasNet = false
        /// The look that last reached it.
        var seen = 0
    }

    private var blocks: [SIMD3<Int32>: Block] = [:]
    private var looks = 0
    /// The most blocks it keeps, and those that had to go and still have their piece of net on the picture.
    private let room: Int
    private var gone: Set<SIMD3<Int32>> = []
    var blockCount: Int { blocks.count }

    /// 4,096 blocks are about 4,000 square yards of surface, more than a floor of any house has, and 128 MB of cells. Past
    /// that the blocks nobody looked at for the longest go, so a very long scan can't use up the phone's memory. Their net
    /// comes back when the camera looks there again.
    public init(blocks: Int = 4096) { room = max(1, blocks) }

    private static func key(_ p: SIMD3<Float>) -> SIMD3<Int32> { SIMD3<Int32>((p / (cell * Float(side))).rounded(.down)) }

    // MARK: Adding a look

    public mutating func add(_ l: DepthLook) {
        guard l.width > 1, l.height > 1, l.meters.count == l.width * l.height, l.trust.count == l.meters.count else { return }
        looks += 1
        let faces = Self.faces(l), back = l.place.inverse
        // the blocks with a surface in them
        var keys: Set<SIMD3<Int32>> = []
        for y in stride(from: 0, to: l.height, by: 4) {
            for x in stride(from: 0, to: l.width, by: 4) {
                let i = y * l.width + x, d = l.meters[i]
                guard l.trust[i] > 0, d > Self.near, d < Self.far else { continue }
                let spot = SIMD3((Float(x) - l.middle.x) / l.focal.x, (l.middle.y - Float(y)) / l.focal.y, -1) * d
                let out = SIMD3(faces[i].x, faces[i].y, faces[i].z) * Self.reach
                for q in [spot - out, spot, spot + out] {
                    let p = l.place * SIMD4(q, 1)
                    keys.insert(Self.key(SIMD3(p.x, p.y, p.z)))
                }
            }
        }
        // and the ones in view that had one, which may be gone
        let half = SIMD3<Float>(repeating: Float(Self.side) / 2)
        for (k, b) in blocks where b.hasNet && !keys.contains(k) {
            let c = back * SIMD4((SIMD3<Float>(k) * Float(Self.side) + half) * Self.cell, 1), ahead = -c.z
            guard ahead > Self.near, ahead < Self.far else { continue }
            let u = c.x / ahead * l.focal.x + l.middle.x, v = l.middle.y - c.y / ahead * l.focal.y
            if u > 0, v > 0, u < Float(l.width), v < Float(l.height) { keys.insert(k) }
        }
        for k in keys {
            let b = blocks[k] ?? Block()
            blocks[k] = b
            b.isTouched = true
            b.seen = looks
            Self.update(b, k, l, faces, back)
        }
        if blocks.count > room {
            for (k, b) in blocks.sorted(by: { $0.value.seen < $1.value.seen }).prefix(blocks.count - room) {
                if b.hasNet { gone.insert(k) }
                blocks[k] = nil
            }
        }
    }

    /// Which way the surface faces at each dot, as seen from the camera, and how much of a step straight ahead goes square
    /// into it: all of it for a wall seen from the front, little for a floor further away.
    private static func faces(_ l: DepthLook) -> [SIMD4<Float>] {
        let w = l.width, h = l.height, step = 4
        // on a flat surface 1 / depth changes evenly across the picture
        func change(_ i: Int, _ by: Int, _ before: Bool, _ after: Bool) -> Float {
            func side(_ j: Int) -> Float? { l.trust[j] > 0 && l.meters[j] > near ? 1 / l.meters[j] - 1 / l.meters[i] : nil }
            // at an edge, only the side that goes on evenly belongs to the same surface
            let a = before ? side(i - by * step).map { -$0 } : nil, b = after ? side(i + by * step) : nil
            guard let a, let b else { return (a ?? b ?? 0) / Float(step) }
            return (abs(a) < abs(b) ? a : b) / Float(step)
        }
        var out = [SIMD4<Float>](repeating: [0, 0, 1, 1], count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x, d = l.meters[i]
                guard l.trust[i] > 0, d > near, d < far else { continue }
                let gx = change(i, 1, x >= step, x + step < w) * l.focal.x, gy = -change(i, w, y >= step, y + step < h) * l.focal.y
                let g = SIMD3(gx, gy, 1 / d - gx * (Float(x) - l.middle.x) / l.focal.x - gy * (l.middle.y - Float(y)) / l.focal.y)
                let n = simd_length(g)
                out[i] = SIMD4(g.x / n, g.y / n, -g.z / n, max(0.2, min(1, 1 / d / n)))
            }
        }
        return out
    }

    private static func update(_ b: Block, _ k: SIMD3<Int32>, _ l: DepthLook, _ faces: [SIMD4<Float>], _ back: simd_float4x4) {
        let first = back * SIMD4(SIMD3<Float>(k) * Float(side) * cell, 1), w = Float(l.width) - 0.5, h = Float(l.height) - 0.5
        let dx = back.columns.0 * cell, dy = back.columns.1 * cell, dz = back.columns.2 * cell
        var news = 0
        b.cells.withUnsafeMutableBufferPointer { cells in
            l.meters.withUnsafeBufferPointer { meters in
                l.trust.withUnsafeBufferPointer { trust in
                    for z in 0..<side {
                        for y in 0..<side {
                            let row = first + dy * Float(y) + dz * Float(z)
                            for x in 0..<side {
                                let p = row + dx * Float(x), ahead = -p.z
                                guard ahead > near else { continue }
                                // where in the picture this cell is
                                let u = p.x / ahead * l.focal.x + l.middle.x, v = l.middle.y - p.y / ahead * l.focal.y
                                guard u > -0.5, v > -0.5, u < w, v < h else { continue }
                                let i = Int(v + 0.5) * l.width + Int(u + 0.5), d = meters[i]
                                guard trust[i] > 0, d > near, d < far else { continue }
                                let new = min(1, (d - ahead) * faces[i].w / reach)
                                guard new > -1 else { continue }
                                // the deeper behind the surface, the less it knows: that may be the other side of the wall
                                let weight = (trust[i] > 1 ? 1 : 0.4) * min(1, 1 + new)
                                let at = (z * side + y) * side + x, old = cells[at]
                                let now = SIMD2((old.x * old.y + new * weight) / (old.y + weight), min(most, old.y + weight))
                                cells[at] = now
                                if now.y >= enough, old.y < enough || (old.x < 0) != (now.x < 0) { news += 1 }
                            }
                        }
                    }
                }
            }
        }
        b.news += news
    }

    // MARK: Drawing the net

    /// The pieces that changed, the ones with the most news first. The rest waits for the next time.
    public mutating func changes(_ most: Int = 12) -> [Piece] {
        let due = blocks.filter { $0.value.isTouched && ($0.value.news >= 12 || looks - $0.value.drawn >= 20) }
            .sorted { $0.value.news > $1.value.news }.prefix(most)
        var out = gone.filter { blocks[$0] == nil }.map { Piece(id: $0, points: [], corners: []) }
        gone = []
        for (k, b) in due {
            b.news = 0
            b.isTouched = false
            b.drawn = looks
            let p = piece(k)
            if !p.corners.isEmpty || b.hasNet { out.append(p) }
            b.hasNet = !p.corners.isEmpty
        }
        return out
    }

    private static let edges: [(Int, Int)] = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]

    /// One point in each little cube the surface runs through, and two triangles around each edge it crosses.
    private func piece(_ k: SIMD3<Int32>) -> Piece {
        // the block's cells with one more on every side
        let n = Self.side, m = n + 2
        var v = [SIMD2<Float>](repeating: .zero, count: m * m * m)
        for bz in -1...1 { for by in -1...1 { for bx in -1...1 {
            guard let b = blocks[k &+ SIMD3(Int32(bx), Int32(by), Int32(bz))] else { continue }
            func part(_ o: Int) -> Range<Int> { o < 0 ? n - 1..<n : o == 0 ? 0..<n : 0..<1 }
            for z in part(bz) { for y in part(by) { for x in part(bx) {
                v[((z + bz * n + 1) * m + y + by * n + 1) * m + x + bx * n + 1] = b.cells[(z * n + y) * n + x]
            } } }
        } } }
        func crosses(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool { a.y >= Self.enough && b.y >= Self.enough && (a.x < 0) != (b.x < 0) }

        var out = Piece(id: k, points: [], corners: []), point = [Int32](repeating: -1, count: m * m * m)
        let start = SIMD3<Float>(k) * Float(n) - 1
        let steps = [1, m, m * m]
        for z in 0..<m - 1 { for y in 0..<m - 1 { for x in 0..<m - 1 {
            let i = (z * m + y) * m + x
            var sum = SIMD3<Float>(), count: Float = 0
            for (a, b) in Self.edges {
                func corner(_ c: Int) -> Int { i + (c & 1) + (c >> 1 & 1) * m + (c >> 2 & 1) * m * m }
                let p = v[corner(a)], q = v[corner(b)]
                guard crosses(p, q) else { continue }
                func at(_ c: Int) -> SIMD3<Float> { SIMD3(Float(c & 1), Float(c >> 1 & 1), Float(c >> 2 & 1)) }
                sum += at(a) + (at(b) - at(a)) * (p.x / (p.x - q.x))
                count += 1
            }
            guard count > 0 else { continue }
            let p = (start + SIMD3(Float(x), Float(y), Float(z)) + sum / count) * Self.cell
            point[i] = Int32(out.points.count / 3)
            out.points += [p.x, p.y, p.z]
        } } }
        func spot(_ i: Int32) -> SIMD3<Float> { SIMD3(out.points[Int(i) * 3], out.points[Int(i) * 3 + 1], out.points[Int(i) * 3 + 2]) }
        for z in 1...n { for y in 1...n { for x in 1...n {
            let i = (z * m + y) * m + x
            for d in 0..<3 where crosses(v[i], v[i + steps[d]]) {
                let s = steps[(d + 1) % 3], t = steps[(d + 2) % 3]
                // the four little cubes around this edge all have a point, since the surface crosses this edge of theirs
                let q = [point[i - s - t], point[i - t], point[i], point[i - s]]
                let short = simd_distance_squared(spot(q[0]), spot(q[2])) <= simd_distance_squared(spot(q[1]), spot(q[3]))
                out.corners += (short ? [q[0], q[1], q[2], q[0], q[2], q[3]] : [q[0], q[1], q[3], q[1], q[2], q[3]]).map(UInt32.init)
            }
        } } }
        return out
    }
}
