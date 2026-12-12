import Foundation

/// A point on the floor plane, in feet. +x is right (east on the sketch), +y is up (north).
public struct Point2D: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Point2D(0, 0)

    public static func + (a: Point2D, b: Vector2D) -> Point2D { Point2D(a.x + b.dx, a.y + b.dy) }
    public static func - (a: Point2D, b: Point2D) -> Vector2D { Vector2D(a.x - b.x, a.y - b.y) }

    public func distance(to other: Point2D) -> Double { (other - self).length }

    public func isClose(to other: Point2D, tolerance: Double = Geometry.epsilon) -> Bool {
        distance(to: other) <= tolerance
    }
}

/// A displacement on the floor plane, in feet.
public struct Vector2D: Codable, Hashable, Sendable {
    public var dx: Double
    public var dy: Double

    public init(_ dx: Double, _ dy: Double) {
        self.dx = dx
        self.dy = dy
    }

    public var length: Double { (dx * dx + dy * dy).squareRoot() }

    public var normalized: Vector2D {
        let l = length
        return l > 0 ? Vector2D(dx / l, dy / l) : self
    }

    /// Rotated 90 degrees clockwise. For a counter-clockwise polygon this points outward.
    public var rightNormal: Vector2D { Vector2D(dy, -dx) }

    public static func * (v: Vector2D, s: Double) -> Vector2D { Vector2D(v.dx * s, v.dy * s) }
    public static func + (a: Vector2D, b: Vector2D) -> Vector2D { Vector2D(a.dx + b.dx, a.dy + b.dy) }

    public func dot(_ o: Vector2D) -> Double { dx * o.dx + dy * o.dy }
    public func cross(_ o: Vector2D) -> Double { dx * o.dy - dy * o.dx }

    /// Angle in degrees, counter-clockwise from +x.
    public var angleDegrees: Double { atan2(dy, dx) * 180 / .pi }
}

public enum Geometry {
    /// Tolerance used for "same point" checks, in feet (about 1/100 inch).
    public static let epsilon = 0.001
}
