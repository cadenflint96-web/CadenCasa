import Foundation

/// Common shapes for hand entry. All return counter-clockwise polygons in feet,
/// with the lower-left corner at `origin` unless noted.
public enum QuickShapes {
    public static func rectangle(width: Double, depth: Double, origin: Point2D = .zero) -> Polygon2D {
        Polygon2D([
            origin,
            Point2D(origin.x + width, origin.y),
            Point2D(origin.x + width, origin.y + depth),
            Point2D(origin.x, origin.y + depth),
        ])
    }

    public enum Corner: String, Codable, Sendable, CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    /// A `width` × `depth` rectangle with a `notchWidth` × `notchDepth` rectangle cut from one corner.
    public static func lShape(
        width: Double, depth: Double,
        notchWidth: Double, notchDepth: Double,
        notchAt corner: Corner = .topRight,
        origin: Point2D = .zero
    ) -> Polygon2D? {
        guard notchWidth > 0, notchDepth > 0, notchWidth < width, notchDepth < depth else { return nil }
        let w = width, d = depth, nw = notchWidth, nd = notchDepth
        let pts: [(Double, Double)]
        switch corner {
        case .topRight:
            pts = [(0, 0), (w, 0), (w, d - nd), (w - nw, d - nd), (w - nw, d), (0, d)]
        case .topLeft:
            pts = [(0, 0), (w, 0), (w, d), (nw, d), (nw, d - nd), (0, d - nd)]
        case .bottomRight:
            pts = [(0, 0), (w - nw, 0), (w - nw, nd), (w, nd), (w, d), (0, d)]
        case .bottomLeft:
            pts = [(nw, 0), (w, 0), (w, d), (0, d), (0, nd), (nw, nd)]
        }
        return Polygon2D(pts.map { Point2D(origin.x + $0.0, origin.y + $0.1) })
    }

    /// Adds a rectangular bump-out to one wall of `polygon`.
    ///
    /// - Parameters:
    ///   - edgeIndex: the wall, as the edge from vertex `edgeIndex` to the next vertex of the
    ///     polygon's counter-clockwise form.
    ///   - offset: distance along that wall, from its start, to where the bump-out begins.
    ///   - width: bump-out width along the wall.
    ///   - depth: how far it sticks out. Negative values make a recess instead.
    /// - Returns: nil if the bump-out doesn't fit on the wall.
    public static func addBumpOut(to polygon: Polygon2D, edgeIndex: Int, offset: Double, width: Double, depth: Double) -> Polygon2D? {
        let poly = polygon.counterClockwise
        guard poly.count >= 3, poly.vertices.indices.contains(edgeIndex),
              width > 0, depth != 0, offset >= 0 else { return nil }
        let edge = poly.edges[edgeIndex]
        guard offset + width <= edge.length + Geometry.epsilon else { return nil }
        let dir = edge.vector.normalized
        let out = dir.rightNormal
        let a = edge.start + dir * offset
        let b = edge.start + dir * (offset + width)
        let inserted = [a, a + out * depth, b + out * depth, b]
        var pts = poly.vertices
        pts.insert(contentsOf: inserted, at: edgeIndex + 1)
        let result = Polygon2D(pts).removingCollinearVertices()
        return result.isSimple ? result : nil
    }
}
