import Foundation

/// One side of a hand-entered perimeter walk.
public struct WalkSide: Codable, Hashable, Sendable {
    public var vector: Vector2D
    /// The text as typed, kept for the audit trail.
    public var text: String

    public init(vector: Vector2D, text: String) {
        self.vector = vector
        self.text = text
    }

    public var length: Double { vector.length }
}

public struct WalkParseError: Error, Hashable, Sendable, CustomStringConvertible {
    public var lineNumber: Int
    public var line: String
    public var reason: String
    public var description: String { "Line \(lineNumber) \"\(line)\": \(reason)" }
}

/// Walk-the-perimeter entry, like a traditional appraisal sketch program.
///
/// Start at a corner and enter each side on its own line (or separated by commas):
/// - `R 42.5`, `L 12`, `U 28`, `D 28'6"` — right/left/up/down. `E W N S` work too.
/// - `U 3 R 4` — an angled side given by its rise and run (here 5 ft long).
/// - `A 45 10` — an angled side at 45° (counter-clockwise from right), 10 ft long.
///
/// Up is toward the top of the sketch. Taped dimensions are exterior dimensions,
/// so no wall thickness is ever added to a hand-entered level.
public struct PerimeterWalk: Codable, Hashable, Sendable {
    public var start: Point2D
    public var sides: [WalkSide]

    public init(start: Point2D = .zero, sides: [WalkSide] = []) {
        self.start = start
        self.sides = sides
    }

    /// Parses typed entry. Blank lines and `#` comments are ignored.
    public static func parse(_ text: String, start: Point2D = .zero) -> Result<PerimeterWalk, WalkParseError> {
        var sides: [WalkSide] = []
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "," || $0 == ";" })
        for (i, rawLine) in lines.enumerated() {
            let line = String(rawLine.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
                .trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            switch parseSide(line) {
            case .success(let v): sides.append(WalkSide(vector: v, text: line))
            case .failure(let reason): return .failure(WalkParseError(lineNumber: i + 1, line: line, reason: reason.message))
            }
        }
        return .success(PerimeterWalk(start: start, sides: sides))
    }

    struct Reason: Error { var message: String }

    static func parseSide(_ line: String) -> Result<Vector2D, Reason> {
        let tokens = tokenize(line)
        guard let first = tokens.first else { return .failure(Reason(message: "empty side")) }

        if first == "A" || first == "@" {
            guard tokens.count == 3,
                  let angle = Double(tokens[1]),
                  let length = LengthParser.feet(from: tokens[2]) else {
                return .failure(Reason(message: "angled side is A <degrees> <length>, e.g. A 45 10"))
            }
            let r = angle * .pi / 180
            return .success(Vector2D(cos(r) * length, sin(r) * length))
        }

        guard tokens.count == 2 || tokens.count == 4 else {
            return .failure(Reason(message: "expected a direction and a length, e.g. R 42.5"))
        }
        var total = Vector2D(0, 0)
        var axes = Set<Character>()
        for k in stride(from: 0, to: tokens.count, by: 2) {
            guard let dir = direction(tokens[k]) else {
                return .failure(Reason(message: "unknown direction \"\(tokens[k])\" (use R, L, U, D or A)"))
            }
            guard let length = LengthParser.feet(from: tokens[k + 1]) else {
                return .failure(Reason(message: "can't read length \"\(tokens[k + 1])\""))
            }
            let axis: Character = dir.dx != 0 ? "x" : "y"
            guard axes.insert(axis).inserted else {
                return .failure(Reason(message: "an angled side needs one up/down and one left/right part"))
            }
            total = total + dir * length
        }
        guard total.length > 0 else { return .failure(Reason(message: "side has zero length")) }
        return .success(total)
    }

    static func direction(_ token: String) -> Vector2D? {
        switch token {
        case "R", "E": Vector2D(1, 0)
        case "L", "W": Vector2D(-1, 0)
        case "U", "N": Vector2D(0, 1)
        case "D", "S": Vector2D(0, -1)
        default: nil
        }
    }

    /// Splits "R42.5", "U 3 R 4", "L12'6\"" into direction letters and lengths.
    static func tokenize(_ line: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        func flush() {
            let t = current.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { tokens.append(t) }
            current = ""
        }
        for ch in line.uppercased() {
            if ch.isLetter || ch == "@" {
                flush()
                tokens.append(String(ch))
            } else if ch == " " || ch == "\t" {
                // A space ends a number unless it sits between feet and inches (42' 6").
                if current.hasSuffix("'") { continue }
                flush()
            } else {
                current.append(ch)
            }
        }
        flush()
        return tokens
    }

    // MARK: Geometry

    /// Every corner visited, starting with `start`. Includes the end point.
    public var points: [Point2D] {
        var pts = [start]
        var p = start
        for s in sides {
            p = p + s.vector
            pts.append(p)
        }
        return pts
    }

    public var end: Point2D { points.last ?? start }

    public func closure(tolerance: Double = ClosureCheck.defaultTolerance) -> ClosureCheck {
        ClosureCheck(gap: start - end, tolerance: tolerance, sideCount: sides.count)
    }

    /// The closed polygon. If the walk doesn't close within tolerance, returns nil unless
    /// `autoClose` is set, in which case a closing side is implied back to the start.
    public func polygon(tolerance: Double = ClosureCheck.defaultTolerance, autoClose: Bool = false) -> Polygon2D? {
        guard sides.count >= 2 else { return nil }
        let check = closure(tolerance: tolerance)
        var pts = points
        if check.isClosed {
            pts.removeLast()   // last point is (within tolerance) the start
        } else if !autoClose {
            return nil
        }
        let poly = Polygon2D(pts).removingCollinearVertices()
        return poly.count >= 3 ? poly : nil
    }

    /// Text lines for this walk, e.g. to store with an `Area`.
    public var lines: [String] { sides.map(\.text) }
}

/// The result of checking whether a perimeter walk returns to its start.
public struct ClosureCheck: Hashable, Sendable {
    /// Typed dimensions are to the tenth of a foot, so allow just over half of that.
    public static let defaultTolerance = 0.06

    /// What it would take to close: the vector from the last point back to the start.
    public var gap: Vector2D
    public var tolerance: Double
    public var sideCount: Int

    public var distance: Double { gap.length }
    public var isClosed: Bool { sideCount >= 2 && distance <= tolerance }

    /// Plain-language status, e.g. "Doesn't close: 1.5' short. Needs R 1.5 to close."
    public var message: String {
        if sideCount < 2 { return "Enter at least three sides." }
        if isClosed { return "Closes." }
        let dx = gap.dx, dy = gap.dy
        var parts: [String] = []
        if abs(dx) > tolerance { parts.append("\(dx > 0 ? "R" : "L") \(String(format: "%.2f", abs(dx)))") }
        if abs(dy) > tolerance { parts.append("\(dy > 0 ? "U" : "D") \(String(format: "%.2f", abs(dy)))") }
        return "Doesn't close: off by \(String(format: "%.2f", distance))'. Needs \(parts.joined(separator: " ")) to close."
    }
}

extension PerimeterWalk {
    /// Turns any polygon back into walk lines (e.g. after a quick shape or bump-out) so
    /// every hand-entered area can be edited the same way. Starts at the bottom-left corner
    /// and runs counter-clockwise (R along the bottom first, then up).
    /// Uses `R/L/U/D`, or `U x R y` for angled sides.
    public init(polygon: Polygon2D) {
        var pts = polygon.counterClockwise.vertices
        guard !pts.isEmpty else { self.init(); return }
        // Start at the bottom-left corner.
        let startIndex = pts.indices.min { a, b in
            (pts[a].y, pts[a].x) < (pts[b].y, pts[b].x)
        }!
        pts = Array(pts[startIndex...] + pts[..<startIndex])
        var sides: [WalkSide] = []
        for i in pts.indices {
            let v = pts[(i + 1) % pts.count] - pts[i]
            sides.append(WalkSide(vector: v, text: PerimeterWalk.text(for: v)))
        }
        self.init(start: pts[0], sides: sides)
    }

    public static func text(for v: Vector2D) -> String {
        func num(_ x: Double) -> String {
            let r = (abs(x) * 1000).rounded() / 1000
            return r == r.rounded() ? String(format: "%.0f", r) : String(format: "%g", r)
        }
        let h = abs(v.dx) > Geometry.epsilon ? "\(v.dx > 0 ? "R" : "L") \(num(v.dx))" : nil
        let vert = abs(v.dy) > Geometry.epsilon ? "\(v.dy > 0 ? "U" : "D") \(num(v.dy))" : nil
        return [vert, h].compactMap { $0 }.joined(separator: " ")
    }
}
