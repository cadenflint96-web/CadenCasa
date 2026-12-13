import simd

/// What the room scanner has found so far, as plain boxes, and how far away all of it is from where the camera is. The net is
/// woven from this while the LiDAR's own readings can't be had: it then covers the walls, floor and furniture that were
/// found, but only where the camera has looked at them from close enough. For the eye only, like the net.
public struct FoundRoom: Sendable {
    public struct Box: Sendable {
        /// From the room to the box, whose middle is at 0.
        fileprivate var back: simd_float4x4
        fileprivate var half: SIMD3<Float>

        /// `place` puts the middle of the box in the room. Meters. One side may be 0, as for a wall.
        public init(place: simd_float4x4, size: SIMD3<Float>) {
            back = place.inverse
            // something flat could not be hit
            half = simd_max(size / 2, SIMD3(repeating: 0.001))
        }

        /// A flat one over the corners of the room, at this height.
        public init?(floorUnder corners: [SIMD3<Float>]) {
            guard let first = corners.first else { return nil }
            let low = corners.reduce(first, simd_min), high = corners.reduce(first, simd_max)
            guard high.x - low.x > 0.5, high.z - low.z > 0.5 else { return nil }
            var place = matrix_identity_float4x4
            place.columns.3 = [(low.x + high.x) / 2, low.y, (low.z + high.z) / 2, 1]
            self.init(place: place, size: [high.x - low.x, 0, high.z - low.z])
        }

        /// How many times `along` it is to the box. Nil when the line misses it, or starts inside it.
        fileprivate func hit(_ from: SIMD3<Float>, _ along: SIMD4<Float>) -> Float? {
            let q = back * along, d = SIMD3(q.x, q.y, q.z), a = (-half - from) / d, b = (half - from) / d
            let near = simd_min(a, b).max(), far = simd_max(a, b).min()
            return near > 0 && near < far ? near : nil
        }
    }

    public var walls: [Box]
    /// Openings and open doors: there the camera looks through the wall.
    public var holes: [Box]
    /// The floor and the furniture.
    public var things: [Box]

    public init(walls: [Box] = [], holes: [Box] = [], things: [Box] = []) {
        self.walls = walls
        self.holes = holes
        self.things = things
    }

    /// What a LiDAR with this lens would say from here. See `DepthLook` for what the values mean.
    public func look(width: Int, height: Int, focal: SIMD2<Float>, middle: SIMD2<Float>, place: simd_float4x4) -> DepthLook {
        func start(_ b: Box) -> SIMD3<Float> { let p = b.back * place.columns.3; return SIMD3(p.x, p.y, p.z) }
        let walls = walls.map { ($0, start($0)) }, holes = holes.map { ($0, start($0)) }, things = things.map { ($0, start($0)) }
        var l = DepthLook(width: width, height: height, meters: Array(repeating: 0, count: width * height), trust: Array(repeating: 0, count: width * height), focal: focal, middle: middle, place: place)
        for y in 0..<height {
            for x in 0..<width {
                // one meter straight ahead for each time along it
                let along = place * SIMD4((Float(x) - middle.x) / focal.x, (middle.y - Float(y)) / focal.y, -1, 0)
                var d = Float.infinity
                for (b, from) in walls {
                    guard let t = b.hit(from, along), t < d else { continue }
                    // the hole lies in the wall, give or take what the scanner is off
                    if holes.contains(where: { h in h.0.hit(h.1, along).map { abs($0 - t) < 0.2 } ?? false }) { continue }
                    d = t
                }
                for (b, from) in things { if let t = b.hit(from, along), t < d { d = t } }
                guard d < .infinity else { continue }
                l.meters[y * width + x] = d
                l.trust[y * width + x] = 2
            }
        }
        return l
    }
}
