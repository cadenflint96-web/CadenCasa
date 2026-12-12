import XCTest
@testable import CadenCasaCore

final class ANSIRulesTests: XCTestCase {
    func area(_ label: String, _ type: AreaType, _ poly: Polygon2D, ceiling: CeilingInfo? = nil, access: FinishedAccess = .direct) -> Area {
        Area(label: label, type: type, polygon: poly, ceiling: ceiling, access: access)
    }

    /// One-story house: 40 × 30 living, 22 × 20 attached garage on the right, 20 × 10 rear patio.
    func ranchJob() -> Job {
        let living = area("Living", .finished, QuickShapes.rectangle(width: 40, depth: 30))
        let garage = area("Garage", .garage, QuickShapes.rectangle(width: 22, depth: 20, origin: Point2D(40, 0)))
        let patio = area("Patio", .patio, QuickShapes.rectangle(width: 20, depth: 10, origin: Point2D(10, 30)))
        let level = Level(name: "First floor", areas: [living, garage, patio])
        return Job(address: "123 Test St", structures: [Structure(name: "House", kind: .mainDwelling, levels: [level])])
    }

    func testRanchHouse() {
        let r = AreaCalculator.report(for: ranchJob())
        XCTAssertEqual(r.gla, 1200)
        XCTAssertEqual(r.mainDwellingTotal(.garage), 440)
        XCTAssertEqual(r.mainDwellingTotal(.patio), 200)
        XCTAssertTrue(r.flags.isEmpty, "\(r.flags.map(\.message))")   // adjacent areas share edges, no overlap
        XCTAssertEqual(r.structures[0].lines[0].calculation, ["40.0 × 30.0 = 1,200.0"])
    }

    func testLShapeShowsWork() {
        let l = QuickShapes.lShape(width: 40, depth: 30, notchWidth: 10, notchDepth: 12)!
        let lines = AreaCalculator.calculation(for: l)
        XCTAssertEqual(lines, ["30.0 × 30.0 = 900.0", "10.0 × 18.0 = 180.0"])
    }

    func testTwoStoryWithOpenToBelow() {
        let first = Level(name: "First floor", areas: [area("Living", .finished, QuickShapes.rectangle(width: 40, depth: 30))])
        let foyer = OpenToBelow(label: "Open to below", polygon: QuickShapes.rectangle(width: 12, depth: 10, origin: Point2D(5, 5)))
        let second = Level(name: "Second floor", areas: [area("Upper", .finished, QuickShapes.rectangle(width: 40, depth: 30))], openToBelow: [foyer])
        let job = Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [first, second])])
        let r = AreaCalculator.report(for: job)
        XCTAssertEqual(r.gla, 1200 + 1200 - 120)
        let deduction = r.structures[0].lines.first { $0.isDeduction }!
        XCTAssertEqual(deduction.squareFeet, -120, accuracy: 1e-9)
        XCTAssertEqual(deduction.category, .finishedAboveGrade)
    }

    func testOpenToBelowOutsideAnyAreaIsFlagged() {
        let hole = OpenToBelow(polygon: QuickShapes.rectangle(width: 5, depth: 5, origin: Point2D(100, 100)))
        let level = Level(name: "Second", areas: [area("Upper", .finished, QuickShapes.rectangle(width: 10, depth: 10))], openToBelow: [hole])
        let out = AreaCalculator.lines(for: level)
        XCTAssertTrue(out.flags.contains { $0.code == "openToBelow.unplaced" })
        XCTAssertFalse(out.lines.contains { $0.isDeduction })
    }

    func testBelowGradeIsReportedSeparately() {
        let basement = Level(name: "Basement", gradeStatus: .belowGrade, areas: [
            area("Rec room", .finished, QuickShapes.rectangle(width: 30, depth: 20)),
            area("Storage", .unfinished, QuickShapes.rectangle(width: 10, depth: 20, origin: Point2D(30, 0))),
        ])
        let job = Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [basement])])
        let r = AreaCalculator.report(for: job)
        XCTAssertEqual(r.gla, 0)
        XCTAssertEqual(r.mainDwellingTotal(.finishedBelowGrade), 600)
        XCTAssertEqual(r.mainDwellingTotal(.unfinishedBelowGrade), 200)
    }

    func testLowFlatCeilingIsNonstandardAndFlagged() {
        let level = Level(name: "First", areas: [
            area("Living", .finished, QuickShapes.rectangle(width: 40, depth: 30)),
            area("Bonus", .finished, QuickShapes.rectangle(width: 10, depth: 10, origin: Point2D(40, 0)), ceiling: CeilingInfo(heightFeet: 6.75)),
        ])
        let r = AreaCalculator.report(for: Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [level])]))
        XCTAssertEqual(r.gla, 1200)
        XCTAssertEqual(r.mainDwellingTotal(.finishedAboveGradeNonstandard), 100)
        XCTAssertTrue(r.flags.contains { $0.code == "ceiling" && $0.message.contains("under 7 ft") })
    }

    func testCeilingExactly7FeetPasses() {
        XCTAssertTrue(ANSIRules.ceiling(CeilingInfo(heightFeet: 7), grossArea: 100).meetsStandard)
        XCTAssertFalse(ANSIRules.ceiling(CeilingInfo(heightFeet: 6.99), grossArea: 100).meetsStandard)
    }

    func testSlopedCeilingRules() {
        // 300 sq ft room: 40 under 5 ft (excluded), 160 at 7 ft+. 160 / 260 = 62%: standard.
        let ok = ANSIRules.ceiling(CeilingInfo(heightFeet: 8, sloped: SlopedCeiling(areaUnder5FeetSqFt: 40, areaAtLeast7FeetSqFt: 160)), grossArea: 300)
        XCTAssertEqual(ok.countedArea, 260, accuracy: 1e-9)
        XCTAssertEqual(ok.excludedUnder5Feet, 40, accuracy: 1e-9)
        XCTAssertTrue(ok.meetsStandard)
        // Exactly half at 7 ft+ passes.
        let half = ANSIRules.ceiling(CeilingInfo(heightFeet: 8, sloped: SlopedCeiling(areaUnder5FeetSqFt: 0, areaAtLeast7FeetSqFt: 150)), grossArea: 300)
        XCTAssertTrue(half.meetsStandard)
        // 100 / 260 = 38%: nonstandard.
        let bad = ANSIRules.ceiling(CeilingInfo(heightFeet: 8, sloped: SlopedCeiling(areaUnder5FeetSqFt: 40, areaAtLeast7FeetSqFt: 100)), grossArea: 300)
        XCTAssertFalse(bad.meetsStandard)
    }

    func testSlopedCeilingDeductionLine() {
        let attic = area("Bonus room", .finished, QuickShapes.rectangle(width: 20, depth: 15),
                         ceiling: CeilingInfo(heightFeet: 8, sloped: SlopedCeiling(areaUnder5FeetSqFt: 40, areaAtLeast7FeetSqFt: 160)))
        let level = Level(name: "Second", areas: [attic])
        let r = AreaCalculator.report(for: Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [level])]))
        XCTAssertEqual(r.gla, 260)
        XCTAssertTrue(r.structures[0].lines.contains { $0.isDeduction && $0.squareFeet == -40 })
        XCTAssertTrue(r.flags.contains { $0.code == "ceiling" })
    }

    func testAccessRules() {
        let level = Level(name: "First", areas: [
            area("Living", .finished, QuickShapes.rectangle(width: 40, depth: 30)),
            area("Casita", .finished, QuickShapes.rectangle(width: 15, depth: 15, origin: Point2D(40, 0)), access: .noInteriorAccess),
            area("Hobby room", .finished, QuickShapes.rectangle(width: 10, depth: 10, origin: Point2D(0, 30)), access: .throughUnfinished),
        ])
        let r = AreaCalculator.report(for: Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [level])]))
        XCTAssertEqual(r.gla, 1200)
        XCTAssertEqual(r.mainDwellingTotal(.noncontinuousFinished), 225)
        XCTAssertEqual(r.mainDwellingTotal(.finishedAboveGradeNonstandard), 100)
    }

    func testDetachedADUIsNotInGLA() {
        var job = ranchJob()
        let gq = Level(name: "First floor", areas: [area("Casita", .finished, QuickShapes.rectangle(width: 20, depth: 20))])
        job.structures.append(Structure(name: "Casita", kind: .guestQuarters, levels: [gq]))
        let r = AreaCalculator.report(for: job)
        XCTAssertEqual(r.gla, 1200)
        XCTAssertEqual(r.structures[1].totals[.finishedAboveGrade], 400)
        // Its finished line must not be labeled GLA anywhere it is shown.
        XCTAssertEqual(ReportCategory.finishedAboveGrade.displayName(in: .guestQuarters), "Finished above grade (not in dwelling GLA)")
        XCTAssertEqual(ReportCategory.finishedAboveGrade.displayName(in: .mainDwelling), "GLA (finished above grade)")
        XCTAssertEqual(ReportCategory.garage.displayName(in: .detachedGarage), "Garage")
    }

    func testOverrideWins() {
        var bonus = area("Bonus", .finished, QuickShapes.rectangle(width: 10, depth: 10), ceiling: CeilingInfo(heightFeet: 6.5))
        bonus.reportCategoryOverride = .finishedAboveGrade
        bonus.overrideNote = "Low only under the beam."
        let out = AreaCalculator.lines(for: Level(name: "First", areas: [bonus]))
        XCTAssertEqual(out.lines[0].category, .finishedAboveGrade)
        XCTAssertTrue(out.flags.contains { $0.code == "area.override" })
        XCTAssertFalse(out.flags.contains { $0.code == "ceiling" })
    }

    func testOverlapIsFlagged() {
        let level = Level(name: "First", areas: [
            area("Living", .finished, QuickShapes.rectangle(width: 40, depth: 30)),
            area("Garage", .garage, QuickShapes.rectangle(width: 22, depth: 20, origin: Point2D(38, 0))),
        ])
        let out = AreaCalculator.lines(for: level)
        XCTAssertTrue(out.flags.contains { $0.code == "area.overlap" && $0.message.contains("40.0 sq ft") })
    }

    func testInteriorPolygonsAreNotCounted() {
        let level = Level(name: "First", source: .scanned, areas: [
            Area(label: "Bedroom", type: .finished, polygon: QuickShapes.rectangle(width: 12, depth: 12), basis: .interior, source: .scanned),
        ])
        XCTAssertTrue(AreaCalculator.lines(for: level).lines.isEmpty)
    }

    func testRounding() {
        XCTAssertEqual(ANSIRules.roundSquareFeet(1234.5), 1235)
        XCTAssertEqual(ANSIRules.roundSquareFeet(1234.49), 1234)
        XCTAssertEqual(ANSIRules.roundDimension(12.583), 12.6)
        XCTAssertEqual(ANSIRules.roundDimension(12.55), 12.6)
    }

    func testTotalsRoundTheUnroundedSum() {
        // Two 10.04 × 10 areas: 100.4 + 100.4 = 200.8 → 201 (rounding each line first would give 200).
        let level = Level(name: "First", areas: [
            area("A", .finished, QuickShapes.rectangle(width: 10.04, depth: 10)),
            area("B", .finished, QuickShapes.rectangle(width: 10.04, depth: 10, origin: Point2D(20, 0))),
        ])
        let r = AreaCalculator.report(for: Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [level])]))
        XCTAssertEqual(r.gla, 201)
    }

    func testMethodStatement() {
        var job = ranchJob()
        let scanned = Level(name: "Second floor", source: .scanned, areas: [
            Area(label: "Upper", type: .finished, polygon: QuickShapes.rectangle(width: 20, depth: 20), source: .scanned),
        ])
        job.structures[0].levels.append(scanned)
        let r = AreaCalculator.report(for: job)
        XCTAssertTrue(r.measurementMethodStatement.contains("Hand-measured (exterior tape): House First floor."))
        XCTAssertTrue(r.measurementMethodStatement.contains("LiDAR-scanned, exterior wall thickness added: House Second floor."))
    }

    func testJobRoundTripsThroughJSON() throws {
        let job = ranchJob()
        let data = try JSONEncoder().encode(job)
        XCTAssertEqual(try JSONDecoder().decode(Job.self, from: data), job)
    }
}
