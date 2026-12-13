import CoreText
import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

/// What UAD 3.6 asks for, as Caden decided on 2026-12-13. Answers worked out by hand.
final class UADRulesTests: XCTestCase {
    private func box(_ id: Int, _ x: Double, _ y: Double, _ w: Double, _ h: Double, on layer: String = "L1", _ scope: SketchScope?, _ finish: SketchFinish? = nil,
                     kind: String = "", name: String = "") -> SketchArea {
        SketchArea(id: id, layer: layer, points: [SketchPoint(x, y), SketchPoint(x + w, y), SketchPoint(x + w, y + h), SketchPoint(x, y + h)],
                   scope: scope, finish: finish, level: 1, kind: kind, name: name.isEmpty ? (kind.isEmpty ? "Area \(id)" : kind) : name)
    }

    private func doc(_ areas: [SketchArea], labels: [SketchLabel] = [], floors: Int = 2) -> SketchDoc {
        SketchDoc(layers: (1...floors).map { SketchLayer(id: "L\($0)", name: "Level \($0)", level: $0) }, areas: areas, labels: labels)
    }

    private func label(_ id: Int, _ kind: String, _ x: Double, _ y: Double, on layer: String = "L1") -> SketchLabel { SketchLabel(id: id, layer: layer, kind: kind, x: x, y: y) }

    private func lines(_ r: SketchReport) -> [String] { r.parts.map { $0.group.title + " " + SketchFormat.area($0.total) } }

    // MARK: Outbuildings

    /// 30 x 20 = 600 and, 20 ft away, 20 x 15 = 300.
    func testABuildingOfItsOwnIsNeverGLA() {
        let b = SketchBench()
        b.house(30, 20); b.start(50, 0); b.wall(20, right); b.wall(15, up); b.wall(20, left); b.wall(15, down)
        XCTAssertTrue(b.s.question!.why.contains("stands apart")); XCTAssertNil(b.s.question?.scope, "nothing is filled in")
        b.answer(.above, .finished)
        XCTAssertEqual(b.gla, "600.0"); XCTAssertEqual(lines(b.report), ["Living area (GLA) 600.0", "Apart from the house 300.0"])
        XCTAssertEqual(b.warnings, ["A building stands apart from the house: 300.0 sq ft"])
        XCTAssertEqual(b.scene.living.count, 1); XCTAssertEqual(b.scene.notLiving.count, 1)
        b.s.follow(b.report.warnings[0].target); b.answer(.outbuilding, "Guest House")
        XCTAssertEqual(b.gla, "600.0"); XCTAssertEqual(b.warnings, []); XCTAssertEqual(lines(b.report), ["Living area (GLA) 600.0", "Not living area 300.0"])
    }

    /// A wing that was drawn 20 ft away counts as soon as it is moved against the house: 600 + 300.
    func testAWingCountsOnceItTouches() {
        let b = SketchBench()
        b.house(30, 20); b.start(50, 0); b.wall(20, right); b.wall(15, up); b.wall(20, left); b.wall(15, down); b.answer(.above, .finished)
        b.pick(area: b.last.id); b.leg(20, left)
        XCTAssertEqual(b.gla, "900.0"); XCTAssertEqual(b.warnings, [])
    }

    /// The bigger one is the house, whichever was drawn first.
    func testTheHouseIsTheBiggerOne() {
        let r = SketchReport(doc([box(1, 0, 0, 20, 15, .above, .finished), box(2, 40, 0, 40, 30, .above, .finished)]))
        XCTAssertEqual(r.gla, 1200); XCTAssertEqual(r.livingIDs, [2])
    }

    func testUpstairs() {
        let house = box(1, 0, 0, 30, 20, .above, .finished)
        // a flat over a detached garage: 400 that are no GLA
        var r = SketchReport(doc([house, box(2, 50, 0, 20, 20, .garage, kind: "Garage"), box(3, 50, 0, 20, 20, on: "L2", .above, .finished)]))
        XCTAssertEqual(r.gla, 600); XCTAssertEqual(r.warnings.map(\.title), ["A building stands apart from the house: 400.0 sq ft"])
        // a room over an attached garage, next to the house: 600 + 400
        r = SketchReport(doc([house, box(2, 30, 0, 20, 20, .garage, kind: "Garage"), box(3, 30, 0, 20, 20, on: "L2", .above, .finished)]))
        XCTAssertEqual(r.gla, 1000); XCTAssertEqual(r.warnings.map(\.title), [])
        // two wings with an open passage between them, and a floor that goes over both: 600 + 600 + 70 x 20
        r = SketchReport(doc([house, box(2, 40, 0, 30, 20, .above, .finished), box(3, 0, 0, 70, 20, on: "L2", .above, .finished)]))
        XCTAssertEqual(r.gla, 2600); XCTAssertEqual(r.warnings.map(\.title), [])
    }

    /// A porch or a carport between them doesn't make a guest house part of the house. A garage does, but then it can only be
    /// reached through the garage.
    func testWhatIsBetween() {
        let house = box(1, 0, 0, 30, 20, .above, .finished), far = box(3, 50, 0, 10, 20, .above, .finished)
        for (between, living, title) in [(box(2, 30, 0, 20, 20, .porch, kind: "Covered Patio"), 600.0, "A building stands apart from the house: 200.0 sq ft"),
                                         (box(2, 30, 0, 20, 20, .garage, kind: "Carport"), 600, "A building stands apart from the house: 200.0 sq ft"),
                                         (box(2, 30, 0, 20, 20, .garage, kind: "Garage"), 800, "Area 3 touches no other finished area"),
                                         (box(2, 30, 0, 20, 20, .above, .unfinished), 800, "Area 3 touches no other finished area")] {
            let r = SketchReport(doc([house, between, far]))
            XCTAssertEqual(r.gla, living, between.kind); XCTAssertEqual(r.warnings.map(\.title), [title], between.kind)
        }
        // finished area between them, or one that has no type yet: nothing to say about the far one
        XCTAssertEqual(SketchReport(doc([house, box(2, 30, 0, 20, 20, .above, .nonstandard), far])).warnings.map(\.title), [])
        XCTAssertEqual(SketchReport(doc([house, box(2, 30, 0, 20, 20, nil), far])).warnings.map(\.title), ["One area has no type yet: 400.0 sq ft"])
    }

    /// A wall of the house gets a new length and its outline is open for a moment: the wing next to it stays part of the house.
    func testAnOpenOutlineStillHoldsTheHouseTogether() {
        var d = doc([box(1, 0, 0, 30, 20, .above, .finished), box(3, 50, 0, 10, 20, .above, .finished)])
        XCTAssertEqual(d.strays().apart, [3])
        d.layers[0].chain = SketchChain([SketchPoint(30, 0), SketchPoint(49, 0)], reopened: box(2, 30, 0, 20, 20, .above, .finished))
        XCTAssertEqual(d.strays(), .init())
    }

    // MARK: Below grade

    /// 30 x 20 finished, 10 x 20 with a low ceiling and 12 x 10 bare: three lines, 600 + 200 + 120.
    func testBelowGradeHasThreeLines() {
        let d = doc([box(1, 0, 0, 40, 30, .above, .finished), box(2, 0, 0, 30, 20, on: "L2", .below, .finished), box(3, 30, 0, 10, 20, on: "L2", .below, .nonstandard),
                     box(4, 0, 20, 12, 10, on: "L2", .below, .unfinished), box(5, 40, 0, 10, 10, .above, .nonstandard), box(6, 40, 10, 10, 5, .above, .unfinished)])
        let r = SketchReport(d)
        XCTAssertEqual(lines(r), ["Living area (GLA) 1,200.0", "Above grade, nonstandard 100.0", "Above grade, unfinished 50.0",
                                  "Below grade, finished 600.0", "Below grade, nonstandard 200.0", "Below grade, unfinished 120.0"])
        XCTAssertEqual(r.warnings.map(\.title), [])
        let texts = SketchLayout().pages(for: Job(sketch: d)).flatMap(\.texts)
        XCTAssertTrue(texts.contains("GLA 1,200 sq ft (ANSI Z765-2021)"))
        for t in ["Below grade, finished", "600", "Below grade, nonstandard", "200", "Below grade, unfinished", "120"] { XCTAssertTrue(texts.contains(t), t) }
    }

    func testAboveAndBelowOnOneFloor() {
        let r = SketchReport(doc([box(1, 0, 0, 30, 20, .above, .finished), box(2, 30, 0, 20, 20, .below, .finished), box(3, 0, 0, 30, 20, on: "L2", .above, .finished)]))
        XCTAssertEqual(r.warnings.map(\.title), ["Level 1 has areas above and below grade"]); XCTAssertEqual(r.warnings[0].target, .area(2))
        XCTAssertEqual(r.gla, 1200, "it is said, and nothing is changed")
    }

    // MARK: Rooms

    func testOnlyRoomsInTheGLAAreCounted() {
        let areas = [box(1, 0, 0, 40, 30, .above, .finished), box(2, 0, 0, 40, 30, on: "L2", .below, .finished), box(3, 60, 0, 20, 20, .outbuilding, kind: "Guest House"),
                     box(4, 0, 0, 10, 10, .above, .nonstandard, name: "Bedroom")]
        let d = doc(areas, labels: [label(10, "Bedroom", 20, 5), label(11, "Bedroom", 30, 25), label(12, "Full Bath", 35, 5), label(13, "Half Bath", 20, 25), label(14, "Kitchen", 25, 15),
                                    label(15, "Bedroom", 20, 5, on: "L2"), label(16, "Full Bath", 30, 5, on: "L2"),
                                    label(17, "Bedroom", 70, 10), label(18, "Full Bath", 75, 10), label(19, "Bedroom", 200, 10)])
        let r = SketchReport(d)
        XCTAssertEqual(r.roomCounts, "2 bedrooms · 1.1 baths"); XCTAssertEqual(r.shortRoomCounts, "2 bed · 1.1 bath")
        // the low room from a scan is an area called Bedroom, without a label
        XCTAssertEqual(r.otherRoomCounts, "Not counted: Below grade 1 bedroom · 1.0 baths; Guest House 1 bedroom · 1.0 baths; Not inside any area 1 bedroom · 0.0 baths; Nonstandard area 1 bedroom · 0.0 baths.")
        let texts = SketchLayout().pages(for: Job(sketch: d)).flatMap(\.texts)
        XCTAssertTrue(texts.contains("Rooms in the GLA: 2 bedrooms · 1.1 baths.") && texts.contains { $0.hasPrefix("Not counted: Below grade 1 bedroom") })
        XCTAssertEqual(SketchReport(doc(areas)).roomCounts, "No rooms labeled yet")
    }

    /// A label in a garage that lies inside the house belongs to the garage.
    func testALabelBelongsToTheSmallerArea() {
        let r = SketchReport(doc([box(1, 0, 0, 40, 30, .above, .finished), box(2, 0, 0, 20, 20, .garage, kind: "Garage")], labels: [label(10, "Half Bath", 5, 5), label(11, "Half Bath", 30, 5)]))
        XCTAssertEqual(r.roomCounts, "0 bedrooms · 0.1 baths"); XCTAssertEqual(r.otherRoomCounts, "Not counted: Garage 0 bedrooms · 0.1 baths.")
    }

    // MARK: Declarations

    func testDeclarationsAreOnThePage() throws {
        var job = Job(address: "1234 E Sample Rd, Mesa AZ", sketch: .sample)
        func text() -> String { SketchLayout().pages(for: job).flatMap(\.texts).joined(separator: " ") }
        XCTAssertFalse(text().contains("declaration"), "none unless one applies")
        job.toggle(.estimated); job.toggle(.notInspected)
        XCTAssertEqual(job.declarations, [.notInspected, .estimated], "always in the same order")
        XCTAssertTrue(text().contains("ANSI Z765 declaration: " + Declaration.notInspected.text) && text().contains(Declaration.estimated.text) && !text().contains(Declaration.fromPlans.text))

        // an app that doesn't know them must not open the file, and one without them stays as it was
        XCTAssertTrue(String(decoding: try JobFolder.data(of: job), as: UTF8.self).contains("\"format\" : 2"))
        XCTAssertEqual(try JobFolder.job(from: JobFolder.data(of: job)), job)
        job.toggle(.estimated); job.toggle(.notInspected); XCTAssertNil(job.declarations)
        XCTAssertTrue(String(decoding: try JobFolder.data(of: job), as: UTF8.self).contains("\"format\" : 1"))
    }

    /// "Basement · Finished (Nonstandard)" used to run into the calculation. Now no text reaches the next column.
    func testNothingInTheTableRunsIntoTheNextColumn() {
        var low = box(1, 0, 0, 10, 10, .below, .nonstandard, name: "Storage room behind the old water heater")
        low.points.append(SketchPoint(-2, 5))  // not a rectangle: the calculation takes more than one line
        let d = SketchDoc(layers: [SketchLayer(id: "L1", name: "Basement", level: 1)], areas: [low]), style = SketchStyle.placeholder
        let rows = SketchLayout().tableRows(for: d, SketchReport(d)), starts = [style.margin, style.margin + 150, style.margin + 270]
        let font = CTFontCreateWithName("Helvetica" as CFString, style.tableTextSize, nil)
        func width(_ t: String) -> Double { CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [.init(kCTFontAttributeName as String): font])), nil, nil, nil) }
        let row = rows.first { $0.cells.count == 4 && $0.cells[3].text == "110.0" }!
        XCTAssertGreaterThan(row.extraLines.count, 0)
        for line in [row.cells.dropLast().map { (text: $0.text, x: $0.x) }] + row.extraLines {
            for c in line where c.x < starts[2] { XCTAssertLessThan(c.x + width(c.text), starts.first { $0 > c.x }!, c.text) }
        }
        // and nothing is lost
        let all = ([row.cells.dropLast().map { (text: $0.text, x: $0.x) }] + row.extraLines).flatMap { $0 }
        func column(_ x: Double) -> String { all.filter { $0.x == x }.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }
        XCTAssertEqual(column(starts[0]), "Storage room behind the old water heater")
        XCTAssertEqual(column(starts[1]), "Basement · Finished (Nonstandard)")
    }
}
