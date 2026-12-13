import Foundation
import simd

/// Where the phone is on the plan of a scan, and which way it points.
public struct ScanPose: Sendable, Equatable {
    /// Feet, in the same place as the rooms of the scan.
    public var at: SketchPoint
    /// Degrees, clockwise from the top of the plan. It can go past 360, so that a picture of it never spins the long way round.
    public var heading: Double

    public init(at: SketchPoint, heading: Double) {
        self.at = at
        self.heading = heading
    }

    /// From the camera in the scanner's meters: where it is, which way it looks, and where the top of the phone points.
    /// Looking straight down or up there is no "ahead" on a plan. Then it is where the top of the phone points, as on a map
    /// you hold in your hand.
    public init(place: SIMD3<Float>, looking: SIMD3<Float>, top: SIMD3<Float>) {
        at = RoomPieces.plan(place)
        let way = looking - top * looking.y
        heading = Double(atan2(way.x, -way.z)) * 180 / .pi
    }

    /// The same way, counted on from `last`: 359° and then 1° is 2° further, not 358° back.
    public func following(_ last: ScanPose?) -> ScanPose {
        guard let last else { return self }
        let turn = (heading - last.heading).truncatingRemainder(dividingBy: 360)
        return ScanPose(at: at, heading: last.heading + (turn > 180 ? turn - 360 : turn < -180 ? turn + 360 : turn))
    }
}
