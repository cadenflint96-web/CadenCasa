/// Has the camera found its place again after a break? Asked a few times a second, each time with the moment of the newest
/// picture in which the camera was sure where it is. Four such pictures in a row, each one new and fresh, and it has. The
/// same picture asked about twice says nothing new. After 25 seconds it is time to stop looking and say so.
public struct PlaceCheck: Sendable {
    public enum Answer: Sendable { case waiting, found, gaveUp }

    /// Seconds before it gives up.
    public static let patience = 25.0

    private let start: Double
    private var last: Double
    private var inARow = 0

    public init(start: Double) {
        self.start = start
        last = start
    }

    /// `sure` is nil when the camera is not sure of its place in the newest picture.
    public mutating func ask(now: Double, sure: Double?) -> Answer {
        if now - start >= Self.patience { return .gaveUp }
        guard let sure, sure > last, sure <= now, now - sure < 0.5 else {
            inARow = 0
            return .waiting
        }
        // a longer gap between two of them means it was lost in between
        if sure - last > 0.6 { inARow = 0 }
        last = sure
        inARow += 1
        return inARow >= 4 ? .found : .waiting
    }
}
