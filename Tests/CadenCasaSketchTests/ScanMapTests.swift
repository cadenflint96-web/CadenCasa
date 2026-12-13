import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

final class ScanMapTests: XCTestCase {
    private let level: SIMD3<Float> = [0, 1, 0]

    /// The scanner's x is right on the plan, its z is down; 0.3048 m are a foot.
    func testWhereThePhoneIsAndPoints() {
        let ahead = ScanPose(place: [3.048, 1.5, -6.096], looking: [0, 0, -1], top: level)
        XCTAssertEqual(ahead.at.x, 10, accuracy: 1e-4); XCTAssertEqual(ahead.at.y, 20, accuracy: 1e-4)
        XCTAssertEqual(ahead.heading, 0, accuracy: 1e-4, "where the scan began is up")
        func heading(_ looking: SIMD3<Float>, _ top: SIMD3<Float>) -> Double { ScanPose(place: .zero, looking: looking, top: top).heading }
        XCTAssertEqual(heading([1, 0, 0], level), 90, accuracy: 1e-4)
        XCTAssertEqual(heading([-1, 0, 0], level), -90, accuracy: 1e-4)
        XCTAssertEqual(abs(heading([0, 0, 1], level)), 180, accuracy: 1e-4)
        // to the right and 60° down at the floor, then straight down with the top of the phone to the right, then up at the ceiling
        let h = Float(3).squareRoot() / 2
        XCTAssertEqual(heading([0.5, -h, 0], [h, 0.5, 0]), 90, accuracy: 1e-4)
        XCTAssertEqual(heading([0, -1, 0], [1, 0, 0]), 90, accuracy: 1e-4)
        XCTAssertEqual(heading([0.5, h, 0], [-h, 0.5, 0]), 90, accuracy: 1e-4)
        // tilted sideways while held level: still the way it looks
        XCTAssertEqual(heading([1, 0, 0], [0, h, 0.5]), 90, accuracy: 1e-4)
    }

    func testItNeverSpinsTheLongWayRound() {
        func on(_ last: Double, _ now: Double) -> Double { ScanPose(at: SketchPoint(0, 0), heading: now).following(ScanPose(at: SketchPoint(0, 0), heading: last)).heading }
        XCTAssertEqual(on(179, -179), 181)
        XCTAssertEqual(on(-179, 179), -181)
        XCTAssertEqual(on(721, 350), 710)
        XCTAssertEqual(on(10, 100), 100)
    }

    /// Steps of 4 ft: at least 8 ft around the phone, and everything that was found.
    func testWhatTheMapShows() {
        func window(_ p: [SketchPoint], _ here: SketchPoint?) -> [Double] { ScanMap.window(p, around: here).flatMap { [$0.x, $0.y] } }
        XCTAssertEqual(window([], nil), [-8, -8, 8, 8])
        XCTAssertEqual(window([], SketchPoint(1, 0)), [-8, -8, 12, 8]) // −7…9 and −8…8
        let room = [SketchPoint(0, 0), SketchPoint(30, 0), SketchPoint(30, 21), SketchPoint(0, 21)]
        XCTAssertEqual(window(room, nil), [0, 0, 32, 24])
        XCTAssertEqual(window(room, SketchPoint(15, 10)), [0, 0, 32, 24], "walking in the room doesn’t move the map")
        XCTAssertEqual(window(room, SketchPoint(17, 12)), [0, 0, 32, 24])
        XCTAssertEqual(window(room, SketchPoint(36, 10)), [0, 0, 44, 24])
    }
}
