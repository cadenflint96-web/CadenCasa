import Foundation

extension Polygon2D {
    /// Offsets every edge outward by the same distance (feet). See `offsetOutward(edgeDistances:)`.
    public func offsetOutward(by distance: Double) -> Polygon2D {
        offsetOutward(edgeDistances: Array(repeating: distance, count: count))
    }

    /// Moves each edge outward by its own distance (feet) and rebuilds the corners by
    /// intersecting neighbouring edges (mitre joins). This is how a scanned interior
    /// footprint becomes an exterior outline: each wall gets the exterior wall thickness,
    /// or its per-wall override. `edgeDistances[i]` belongs to the edge from vertex i to i+1
    /// of the polygon as given. The result is counter-clockwise.
    public func offsetOutward(edgeDistances: [Double]) -> Polygon2D {
        precondition(edgeDistances.count == count, "one distance per edge")
        guard count >= 3 else { return self }
        // Work counter-clockwise so the right-hand normal points outward.
        let ccw = isCounterClockwise
        let pts = ccw ? vertices : vertices.reversed()
        // Reversing the vertices turns edge i (v[i]->v[i+1]) into edge n-2-i (mod n).
        let n = count
        let dists: [Double] = ccw ? edgeDistances : (0..<n).map { edgeDistances[(2 * n - 2 - $0) % n] }

        struct Line { var point: Point2D; var dir: Vector2D }
        var lines: [Line] = []
        var normals: [Vector2D] = []
        for i in 0..<n {
            let a = pts[i], b = pts[(i + 1) % n]
            let dir = (b - a).normalized
            let normal = dir.rightNormal
            normals.append(normal)
            lines.append(Line(point: a + normal * dists[i], dir: dir))
        }

        var out: [Point2D] = []
        for i in 0..<n {
            let prev = (i + n - 1) % n
            let l1 = lines[prev], l2 = lines[i]
            let denom = l1.dir.cross(l2.dir)
            if abs(denom) < 1e-9 {
                // Collinear edges: if their offsets differ, the outline steps here.
                let p1 = pts[i] + normals[prev] * dists[prev]
                let p2 = pts[i] + normals[i] * dists[i]
                out.append(p1)
                if !p1.isClose(to: p2) { out.append(p2) }
            } else {
                let t = (l2.point - l1.point).cross(l2.dir) / denom
                out.append(l1.point + l1.dir * t)
            }
        }
        return Polygon2D(out)
    }

    /// An axis-aligned rectangle used to show the area calculation.
    public struct Rect: Hashable, Sendable {
        public var minX: Double, minY: Double, width: Double, height: Double
        public var area: Double { width * height }
    }

    /// Splits a rectilinear polygon into non-overlapping rectangles (vertical slabs,
    /// with neighbouring slabs merged when they cover the same span). Returns nil
    /// for polygons that are not rectilinear. The rectangles' areas sum to `area`.
    public func rectangleDecomposition(tolerance: Double = Geometry.epsilon) -> [Rect]? {
        guard count >= 4, isRectilinear(tolerance: tolerance) else { return nil }
        let xs = Array(Set(vertices.map { ($0.x / tolerance).rounded() * tolerance })).sorted()
        var slabs: [(x0: Double, x1: Double, spans: [ClosedRange<Double>])] = []
        for k in 0..<(xs.count - 1) {
            let x0 = xs[k], x1 = xs[k + 1]
            guard x1 - x0 > tolerance else { continue }
            let mid = (x0 + x1) / 2
            // Horizontal edges crossing the vertical line x = mid.
            var ys: [Double] = []
            for e in edges where abs(e.vector.dy) <= tolerance {
                let lo = min(e.start.x, e.end.x), hi = max(e.start.x, e.end.x)
                if lo < mid && mid < hi { ys.append(e.start.y) }
            }
            ys.sort()
            var spans: [ClosedRange<Double>] = []
            var i = 0
            while i + 1 < ys.count {
                spans.append(ys[i]...ys[i + 1])
                i += 2
            }
            if let last = slabs.last, abs(last.x1 - x0) <= tolerance, last.spans == spans {
                slabs[slabs.count - 1].x1 = x1
            } else {
                slabs.append((x0, x1, spans))
            }
        }
        return slabs.flatMap { slab in
            slab.spans.map { Rect(minX: slab.x0, minY: $0.lowerBound, width: slab.x1 - slab.x0, height: $0.upperBound - $0.lowerBound) }
        }
    }
}
