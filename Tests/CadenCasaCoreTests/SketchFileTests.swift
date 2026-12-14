import XCTest
@testable import CadenCasaCore

/// A sketch read back from a job file. A file that was damaged, or changed by hand, is refused: the job list then shows it
/// as a file it can't read and leaves it alone.
final class SketchFileTests: XCTestCase {
    private func house() -> SketchDoc {
        SketchDoc(layers: [SketchLayer(id: "L1", name: "Level 1", level: 1), SketchLayer(id: "L2", name: "Level 2", level: 2)],
                  areas: [SketchArea(id: 1, layer: "L1", points: [SketchPoint(0, 0), SketchPoint(40, 0), SketchPoint(40, 30), SketchPoint(0, 30)],
                                     scope: .above, finish: .finished, level: 1, name: "First Floor"),
                          SketchArea(id: 2, layer: "L2", points: [SketchPoint(0, 0), SketchPoint(20, 0), SketchPoint(20, 30), SketchPoint(0, 30)],
                                     scope: .above, finish: .finished, level: 2, name: "Second Floor")],
                  labels: [SketchLabel(id: 3, layer: "L1", kind: "Bedroom", x: 5, y: 6)])
    }

    /// The file's own words, with one thing changed.
    private func read(_ change: (inout [String: Any]) -> Void) throws -> SketchDoc {
        var file = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(house())) as? [String: Any])
        change(&file)
        return try JSONDecoder().decode(SketchDoc.self, from: JSONSerialization.data(withJSONObject: file))
    }

    private func set(_ list: String, _ i: Int, _ key: String, _ value: Any) -> (inout [String: Any]) -> Void {
        { file in
            var items = file[list] as! [[String: Any]]
            items[i][key] = value
            file[list] = items
        }
    }

    // 40 × 30 + 20 × 30 = 1,800; the next number is one past the highest in use
    func testAWholeFileIsRead() throws {
        let back = try read { _ in }
        XCTAssertEqual(back, house())
        XCTAssertEqual(back.areas.reduce(0) { $0 + abs(SketchGeometry.signedArea($1.points)) }, 1800)
        XCTAssertEqual(try read { $0["nextID"] = 2 }.nextID, 4)
    }

    func testTheSameNumberTwiceIsRefused() {
        XCTAssertThrowsError(try read(set("areas", 1, "id", 1)))  // two areas
        XCTAssertThrowsError(try read(set("labels", 0, "id", 2))) // a label and an area
        XCTAssertThrowsError(try read(set("layers", 1, "id", "L1")))
    }

    func testAnAreaOnALevelThatIsNotThereIsRefused() {
        XCTAssertThrowsError(try read(set("areas", 1, "layer", "L9")))
        XCTAssertThrowsError(try read(set("labels", 0, "layer", "L9")))
    }

    // Counting one up from the largest number there is used to stop the app at every start.
    func testANumberTooLargeToCountOnIsRefused() {
        XCTAssertThrowsError(try read(set("areas", 0, "id", Int.max)))
        XCTAssertThrowsError(try read(set("labels", 0, "id", Int.max)))
        XCTAssertThrowsError(try read { $0["nextID"] = Int.max })
        XCTAssertNoThrow(try read(set("areas", 0, "id", 1_000_000)))
    }
}
