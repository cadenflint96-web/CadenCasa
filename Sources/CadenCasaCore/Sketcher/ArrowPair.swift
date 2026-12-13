import Foundation

/// Two arrow keys pressed together make the 45° arrow between them.
/// The first one waits a moment (the window has the clock); what comes back is the direction to use, in degrees.
public struct ArrowPair: Sendable {
    public private(set) var waiting: Double?

    public init() {}

    /// An arrow went down. Returns what to do right away.
    public mutating func press(_ degrees: Double) -> Double? {
        let first = waiting
        if let first, (first - degrees + 360).truncatingRemainder(dividingBy: 180) == 90 {
            waiting = nil
            let low = min(first, degrees), high = max(first, degrees)
            return high - low == 270 ? 315 : low + 45
        }
        waiting = degrees
        return first
    }

    /// The moment is over, the key came up, or another key was pressed.
    public mutating func release() -> Double? {
        defer { waiting = nil }
        return waiting
    }
}
