import Foundation

extension Polygon2D {
    /// Splits a simple polygon into triangles (ear clipping). Works for concave shapes.
    public func triangulated() -> [[Point2D]] {
        var pts = counterClockwise.removingCollinearVertices().vertices
        guard pts.count >= 3 else { return [] }
        var triangles: [[Point2D]] = []
        var guardCount = 0
        while pts.count > 3 && guardCount < 10_000 {
            guardCount += 1
            var clipped = false
            for i in pts.indices {
                let a = pts[(i + pts.count - 1) % pts.count], b = pts[i], c = pts[(i + 1) % pts.count]
                guard (b - a).cross(c - b) > 1e-12 else { continue }   // reflex or flat corner
                let ear = [a, b, c]
                let blocked = pts.contains { p in
                    p != a && p != b && p != c && Polygon2D.triangle(ear, containsOrTouches: p)
                }
                if blocked { continue }
                triangles.append(ear)
                pts.remove(at: i)
                clipped = true
                break
            }
            if !clipped { break }   // degenerate input; stop rather than loop
        }
        if pts.count == 3 { triangles.append(pts) }
        return triangles
    }

    static func triangle(_ t: [Point2D], containsOrTouches p: Point2D) -> Bool {
        let d1 = (t[1] - t[0]).cross(p - t[0])
        let d2 = (t[2] - t[1]).cross(p - t[1])
        let d3 = (t[0] - t[2]).cross(p - t[2])
        return d1 >= -1e-12 && d2 >= -1e-12 && d3 >= -1e-12
    }

    /// Clips a polygon by a convex counter-clockwise polygon (Sutherland–Hodgman).
    static func clip(_ subject: [Point2D], byConvex clipper: [Point2D]) -> [Point2D] {
        var output = subject
        for i in clipper.indices {
            guard !output.isEmpty else { break }
            let a = clipper[i], b = clipper[(i + 1) % clipper.count]
            let input = output
            output = []
            func inside(_ p: Point2D) -> Bool { (b - a).cross(p - a) >= 0 }
            func intersect(_ p: Point2D, _ q: Point2D) -> Point2D {
                let r = q - p, s = b - a
                let t = (a - p).cross(s) / r.cross(s)
                return p + r * t
            }
            for j in input.indices {
                let cur = input[j], prev = input[(j + input.count - 1) % input.count]
                if inside(cur) {
                    if !inside(prev) { output.append(intersect(prev, cur)) }
                    output.append(cur)
                } else if inside(prev) {
                    output.append(intersect(prev, cur))
                }
            }
        }
        return output
    }

    /// Area (sq ft) shared by two simple polygons. Shared edges contribute nothing.
    public func intersectionArea(with other: Polygon2D) -> Double {
        let (aMin, aMax) = boundingBox, (bMin, bMax) = other.boundingBox
        if aMax.x <= bMin.x || bMax.x <= aMin.x || aMax.y <= bMin.y || bMax.y <= aMin.y { return 0 }
        var total = 0.0
        let ta = triangulated(), tb = other.triangulated()
        for t1 in ta {
            for t2 in tb {
                total += Polygon2D(Polygon2D.clip(t1, byConvex: t2)).area
            }
        }
        return total
    }
}
