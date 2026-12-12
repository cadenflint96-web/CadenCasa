import Foundation

/// A simple closed polygon on the floor plane, in feet. The closing edge
/// (last vertex back to the first) is implied; do not repeat the first vertex.
public struct Polygon2D: Codable, Hashable, Sendable {
    public var vertices: [Point2D]

    public init(_ vertices: [Point2D]) {
        self.vertices = vertices
    }

    public var count: Int { vertices.count }
    public var isEmpty: Bool { vertices.count < 3 }

    public struct Edge: Hashable, Sendable {
        public var start: Point2D
        public var end: Point2D
        public var vector: Vector2D { end - start }
        public var length: Double { vector.length }
        public var midpoint: Point2D { Point2D((start.x + end.x) / 2, (start.y + end.y) / 2) }
    }

    public var edges: [Edge] {
        guard vertices.count >= 2 else { return [] }
        return vertices.indices.map { i in
            Edge(start: vertices[i], end: vertices[(i + 1) % vertices.count])
        }
    }

    // MARK: Measures

    /// Shoelace formula. Positive when the vertices run counter-clockwise.
    public var signedArea: Double {
        guard vertices.count >= 3 else { return 0 }
        var sum = 0.0
        for i in vertices.indices {
            let a = vertices[i]
            let b = vertices[(i + 1) % vertices.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2
    }

    /// Area in square feet, independent of winding.
    public var area: Double { abs(signedArea) }

    public var perimeter: Double { edges.reduce(0) { $0 + $1.length } }

    public var isCounterClockwise: Bool { signedArea > 0 }

    /// The same shape with counter-clockwise winding (outward normals point right of each edge).
    public var counterClockwise: Polygon2D {
        isCounterClockwise ? self : Polygon2D(vertices.reversed())
    }

    public var boundingBox: (min: Point2D, max: Point2D) {
        guard let first = vertices.first else { return (.zero, .zero) }
        var lo = first, hi = first
        for p in vertices {
            lo.x = min(lo.x, p.x); lo.y = min(lo.y, p.y)
            hi.x = max(hi.x, p.x); hi.y = max(hi.y, p.y)
        }
        return (lo, hi)
    }

    /// Area-weighted centroid, used to place labels.
    public var centroid: Point2D {
        let a = signedArea
        guard abs(a) > Geometry.epsilon else {
            let n = Double(max(vertices.count, 1))
            return Point2D(vertices.reduce(0) { $0 + $1.x } / n, vertices.reduce(0) { $0 + $1.y } / n)
        }
        var cx = 0.0, cy = 0.0
        for i in vertices.indices {
            let p = vertices[i], q = vertices[(i + 1) % vertices.count]
            let f = p.x * q.y - q.x * p.y
            cx += (p.x + q.x) * f
            cy += (p.y + q.y) * f
        }
        return Point2D(cx / (6 * a), cy / (6 * a))
    }

    public func translated(by v: Vector2D) -> Polygon2D {
        Polygon2D(vertices.map { $0 + v })
    }

    // MARK: Shape tests

    /// True when every edge is horizontal or vertical (within `tolerance` feet).
    public func isRectilinear(tolerance: Double = Geometry.epsilon) -> Bool {
        edges.allSatisfy { abs($0.vector.dx) <= tolerance || abs($0.vector.dy) <= tolerance }
    }

    /// Even-odd point-in-polygon test. Points exactly on an edge may go either way.
    public func contains(_ p: Point2D) -> Bool {
        var inside = false
        var j = vertices.count - 1
        for i in vertices.indices {
            let a = vertices[i], b = vertices[j]
            if (a.y > p.y) != (b.y > p.y) {
                let xCross = (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x
                if p.x < xCross { inside.toggle() }
            }
            j = i
        }
        return inside
    }

    /// True when no two non-adjacent edges cross or touch.
    public var isSimple: Bool {
        let e = edges
        let n = e.count
        guard n >= 3 else { return false }
        for i in 0..<n {
            for j in (i + 1)..<n {
                let adjacent = j == i + 1 || (i == 0 && j == n - 1)
                if adjacent { continue }
                if Polygon2D.segmentsIntersect(e[i].start, e[i].end, e[j].start, e[j].end) { return false }
            }
        }
        return true
    }

    static func segmentsIntersect(_ p1: Point2D, _ p2: Point2D, _ q1: Point2D, _ q2: Point2D) -> Bool {
        func orient(_ a: Point2D, _ b: Point2D, _ c: Point2D) -> Double { (b - a).cross(c - a) }
        func onSegment(_ a: Point2D, _ b: Point2D, _ c: Point2D) -> Bool {
            min(a.x, b.x) - Geometry.epsilon <= c.x && c.x <= max(a.x, b.x) + Geometry.epsilon &&
            min(a.y, b.y) - Geometry.epsilon <= c.y && c.y <= max(a.y, b.y) + Geometry.epsilon
        }
        let d1 = orient(q1, q2, p1), d2 = orient(q1, q2, p2)
        let d3 = orient(p1, p2, q1), d4 = orient(p1, p2, q2)
        if ((d1 > Geometry.epsilon && d2 < -Geometry.epsilon) || (d1 < -Geometry.epsilon && d2 > Geometry.epsilon)) &&
            ((d3 > Geometry.epsilon && d4 < -Geometry.epsilon) || (d3 < -Geometry.epsilon && d4 > Geometry.epsilon)) {
            return true
        }
        if abs(d1) <= Geometry.epsilon && onSegment(q1, q2, p1) { return true }
        if abs(d2) <= Geometry.epsilon && onSegment(q1, q2, p2) { return true }
        if abs(d3) <= Geometry.epsilon && onSegment(p1, p2, q1) { return true }
        if abs(d4) <= Geometry.epsilon && onSegment(p1, p2, q2) { return true }
        return false
    }

    // MARK: Cleanup

    /// Removes repeated vertices and vertices that sit on a straight run between their neighbours.
    public func removingCollinearVertices(tolerance: Double = Geometry.epsilon) -> Polygon2D {
        var pts = vertices
        var changed = true
        while changed && pts.count > 3 {
            changed = false
            for i in pts.indices {
                let prev = pts[(i + pts.count - 1) % pts.count]
                let cur = pts[i]
                let next = pts[(i + 1) % pts.count]
                let a = cur - prev, b = next - cur
                let duplicate = a.length <= tolerance
                // Distance from `cur` to the line prev->next.
                let base = next - prev
                let offLine = base.length > 0 ? abs(base.cross(cur - prev)) / base.length : 0
                let straight = offLine <= tolerance && a.dot(b) >= 0
                if duplicate || straight {
                    pts.remove(at: i)
                    changed = true
                    break
                }
            }
        }
        return Polygon2D(pts)
    }
}
