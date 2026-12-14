import XCTest
@testable import CadenCasaCore

/// Finding the place again after a break. Times are seconds; the camera is asked every 0.2 s.
final class PlaceCheckTests: XCTestCase {
    // sure pictures at 100.2, 100.4, 100.6 and 100.8: found on the fourth
    func testFourFreshPicturesInARowAreEnough() {
        var c = PlaceCheck(start: 100)
        XCTAssertEqual([100.2, 100.4, 100.6].map { c.ask(now: $0 + 0.01, sure: $0) }, [.waiting, .waiting, .waiting])
        XCTAssertEqual(c.ask(now: 100.81, sure: 100.8), .found)
    }

    // the pictures stopped coming: the last one, asked about again and again, is not four
    func testTheSamePictureTwiceSaysNothingNew() {
        var c = PlaceCheck(start: 100)
        XCTAssertEqual(c.ask(now: 100.21, sure: 100.2), .waiting)
        for t in [100.4, 100.6, 100.8, 101.0, 101.2] { XCTAssertEqual(c.ask(now: t, sure: 100.2), .waiting, "\(t)") }
        // and a picture from before the camera was started again does not count either
        var old = PlaceCheck(start: 100)
        for t in [100.2, 100.4, 100.6, 100.8, 101.0] { XCTAssertEqual(old.ask(now: t, sure: 99.9), .waiting, "\(t)") }
    }

    // three, then not sure once, then it takes four again: 3 + 1 + 4 asks, found on the eighth
    func testBeingUnsureOnceStartsTheCountOver() {
        var c = PlaceCheck(start: 100)
        for t in [100.2, 100.4, 100.6] { XCTAssertEqual(c.ask(now: t, sure: t), .waiting) }
        XCTAssertEqual(c.ask(now: 100.8, sure: nil), .waiting)
        XCTAssertEqual([101.0, 101.2, 101.4].map { c.ask(now: $0, sure: $0) }, [.waiting, .waiting, .waiting])
        XCTAssertEqual(c.ask(now: 101.6, sure: 101.6), .found)
        // sure pictures 0.7 s apart were not in a row
        var gaps = PlaceCheck(start: 100)
        for t in [100.7, 101.4, 102.1, 102.8, 103.5] { XCTAssertEqual(gaps.ask(now: t, sure: t), .waiting, "\(t)") }
    }

    // 25 s after the start it gives up, also when the pictures are good by then
    func testItGivesUpAfterTwentyFiveSeconds() {
        var c = PlaceCheck(start: 100)
        XCTAssertEqual(c.ask(now: 124.9, sure: nil), .waiting)
        XCTAssertEqual(c.ask(now: 125, sure: nil), .gaveUp)
        XCTAssertEqual(c.ask(now: 125.2, sure: 125.2), .gaveUp)
    }
}
