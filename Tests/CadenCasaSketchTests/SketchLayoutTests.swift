import XCTest
import CadenCasaCore
@testable import CadenCasaSketch

final class SketchLayoutTests: XCTestCase {
    func sampleJob(areaCount: Int = 2) -> Job {
        var areas = [Area(label: "Living", type: .finished, polygon: QuickShapes.lShape(width: 40, depth: 30, notchWidth: 10, notchDepth: 12)!),
                     Area(label: "Garage", type: .garage, polygon: QuickShapes.rectangle(width: 22, depth: 20, origin: Point2D(40, 0)))]
        for i in 0..<max(0, areaCount - 2) {
            areas.append(Area(label: "Patio \(i)", type: .patio, polygon: QuickShapes.rectangle(width: 5, depth: 5, origin: Point2D(Double(i) * 6, -10))))
        }
        return Job(address: "123 Test St", orderNumber: "A-1",
                   structures: [Structure(name: "House", kind: .mainDwelling, levels: [Level(name: "First floor", areas: areas)])])
    }

    func testPageContents() {
        let pages = SketchLayout().pages(for: sampleJob())
        XCTAssertEqual(pages.count, 1)
        let texts = pages[0].texts
        XCTAssertTrue(texts.contains("123 Test St"))
        XCTAssertTrue(texts.contains("Order A-1"))
        XCTAssertTrue(texts.contains { $0.hasPrefix("GLA 1,080 sq ft") }, "\(texts)")
        XCTAssertTrue(texts.contains("40.0'"))          // a dimension on the long side
        XCTAssertTrue(texts.contains("30.0 × 30.0 = 900.0"))
        XCTAssertTrue(texts.contains("440"))            // garage total
        XCTAssertTrue(texts.contains { $0.contains("Hand-measured") })
    }

    func testEverySideGetsADimension() {
        let pages = SketchLayout().pages(for: sampleJob())
        let dims = pages[0].texts.filter { $0.hasSuffix("'") && Double($0.dropLast()) != nil }
        XCTAssertEqual(dims.count, 6 + 4)   // L-shape + garage (their shared wall lengths differ)
    }

    func testDrawingStaysInsideMargins() {
        let style = SketchStyle.placeholder
        let page = SketchLayout().pages(for: sampleJob())[0]
        for case let .path(points, _, _, _, _) in page.elements {
            for p in points {
                XCTAssertGreaterThanOrEqual(p.x, style.margin - 0.001)
                XCTAssertLessThanOrEqual(p.x, style.pageWidth - style.margin + 0.001)
                XCTAssertGreaterThanOrEqual(p.y, style.margin - 0.001)
                XCTAssertLessThanOrEqual(p.y, style.pageHeight - style.margin + 0.001)
            }
        }
    }

    func testLongTablePaginates() {
        XCTAssertGreaterThan(SketchLayout().pages(for: sampleJob(areaCount: 60)).count, 1)
    }

    func testEmptyJob() {
        let pages = SketchLayout().pages(for: Job())
        XCTAssertTrue(pages[0].texts.contains("No areas entered yet."))
    }

    #if canImport(CoreGraphics) && canImport(CoreText)
    func testPDFOutput() {
        let data = PDFRenderer.pdfData(for: sampleJob())
        XCTAssertGreaterThan(data.count, 1000)
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "%PDF")
    }
    #endif
}

final class SampleOutputTests: XCTestCase {
    /// A realistic two-story job. Set SKETCH_SAMPLE_DIR to write its pages as SVG for a visual check.
    func testSampleJob() throws {
        let house = QuickShapes.addBumpOut(to: QuickShapes.lShape(width: 52, depth: 36, notchWidth: 14, notchDepth: 12)!,
                                           edgeIndex: 0, offset: 18, width: 12, depth: 3)!
        let first = Level(name: "First floor", areas: [
            Area(label: "Living", type: .finished, polygon: house),
            Area(label: "Garage", type: .garage, polygon: QuickShapes.rectangle(width: 22, depth: 24, origin: Point2D(52, 0))),
            Area(label: "Covered patio", type: .patio, polygon: QuickShapes.rectangle(width: 24, depth: 10, origin: Point2D(4, 36))),
        ])
        let second = Level(name: "Second floor", areas: [
            Area(label: "Upper", type: .finished, polygon: QuickShapes.rectangle(width: 38, depth: 24, origin: Point2D(0, 12))),
            Area(label: "Bonus", type: .finished, polygon: QuickShapes.rectangle(width: 14, depth: 12, origin: Point2D(38, 24)),
                 ceiling: CeilingInfo(heightFeet: 6.5)),
        ], openToBelow: [OpenToBelow(label: "Open to below", polygon: QuickShapes.rectangle(width: 10, depth: 8, origin: Point2D(4, 14)))])
        let casita = Level(name: "First floor", areas: [
            Area(label: "Casita", type: .finished, polygon: QuickShapes.rectangle(width: 20, depth: 16)),
        ])
        let job = Job(address: "1234 E Sample Rd, Mesa AZ", orderNumber: "TEST-001", structures: [
            Structure(name: "Main house", kind: .mainDwelling, levels: [first, second]),
            Structure(name: "Casita", kind: .guestQuarters, levels: [casita]),
        ])
        let report = AreaCalculator.report(for: job)
        // 52×36 − 14×12 + 12×3 = 1,740 first; 38×24 − 80 = 832 second → 2,572 GLA. Bonus (low ceiling) is nonstandard.
        XCTAssertEqual(report.gla, 2572)
        XCTAssertEqual(report.mainDwellingTotal(.finishedAboveGradeNonstandard), 168)
        let pages = SketchLayout().pages(for: job, report: report)
        if let dir = ProcessInfo.processInfo.environment["SKETCH_SAMPLE_DIR"] {
            for (i, page) in pages.enumerated() {
                try SVGRenderer.svg(for: page).write(toFile: "\(dir)/sample-page\(i + 1).svg", atomically: true, encoding: .utf8)
            }
        }
    }
}

/// The same plain page, for a job drawn in the sketcher.
final class SketchedPageTests: XCTestCase {
    func testPage() throws {
        let job = Job(address: "1234 E Sample Rd, Mesa AZ", sketch: .sample), pages = SketchLayout().pages(for: job), texts = pages.flatMap(\.texts)
        // The sample house: 40 x 50 = 2000, less 8 x 10 at the top right and 10 x 8 at the bottom, less the 20 x 20 garage, plus the bay 16 = 1456
        XCTAssertTrue(texts.contains("GLA 1,456 sq ft (ANSI Z765-2021)"), "\(texts)")
        XCTAssertTrue(texts.contains("Garage") && texts.contains("400.0") && texts.contains("20.0 × 20.0 = 400.0"))
        XCTAssertTrue(texts.contains("Bedroom 3") && texts.contains("Rooms in the GLA: 3 bedrooms · 2.0 baths."))
        XCTAssertFalse(texts.contains("Flags"))
        if let dir = ProcessInfo.processInfo.environment["SKETCH_SAMPLE_DIR"] {
            try PDFRenderer.pdfData(for: job).write(to: URL(fileURLWithPath: dir).appendingPathComponent("sketched.pdf"))
        }
    }

    func testWhatLiesInsideIsSubtractedInTheOpen() {
        let b = SketchBench()
        b.house(40, 30)
        var doc = b.doc
        doc.areas.append(SketchArea(id: 900, layer: "L1", points: [SketchPoint(5, 5), SketchPoint(15, 5), SketchPoint(15, 13), SketchPoint(5, 13)], scope: .misc, kind: SketchKind.openToBelow, name: "Open to Below"))
        let house = doc.areas[0].points.map { [$0.x, $0.y] }
        XCTAssertEqual(Set(house), [[0, 0], [40, 0], [40, 30], [0, 30]])
        let texts = SketchLayout().pages(for: Job(sketch: doc)).flatMap(\.texts)
        XCTAssertTrue(texts.contains("40.0 × 30.0 = 1,200.0") && texts.contains("less 80.0 drawn inside it") && texts.contains("1,120.0")) // 1200 - 10 x 8
    }

    func testWarningsArePrinted() {
        let doc = SketchDoc(areas: [SketchArea(id: 1, layer: "L1", points: [SketchPoint(0, 0), SketchPoint(10, 0), SketchPoint(10, 10), SketchPoint(0, 10)], name: SketchArea.untyped)])
        let texts = SketchLayout().pages(for: Job(sketch: doc)).flatMap(\.texts)
        XCTAssertTrue(texts.contains("Flags") && texts.contains { $0.hasPrefix("• One area has no type yet: 100.0 sq ft") }, "\(texts)")
        XCTAssertTrue(texts.contains { $0.hasPrefix("GLA 0 sq ft") })
    }

    func testAnEmptySketch() { XCTAssertTrue(SketchLayout().pages(for: Job(sketch: SketchDoc()))[0].texts.contains("No areas entered yet.")) }

    /// Every line of a long calculation is on a page, also when the page breaks in the middle of it.
    func testALongCalculationStaysOnThePage() {
        // 12 floors that go up in 10 steps of 2 ft: 10 rectangles each
        var doc = SketchDoc()
        for k in 0..<12 {
            let y0 = Double(k) * 30
            var pts = [SketchPoint(0, y0), SketchPoint(40, y0)]
            for i in 0..<10 { let x = 40 - Double(i) * 4, y = y0 + Double(i + 1) * 2; pts += [SketchPoint(x, y), SketchPoint(x - 4, y)] }
            doc.areas.append(SketchArea(id: k + 1, layer: doc.layers[0].id, points: pts, scope: .above, finish: .finished, level: 1, kind: "", name: "Part \(k + 1)"))
        }
        let layout = SketchLayout(), pages = layout.pages(for: Job(address: "1 Sample Rd", sketch: doc))
        for (i, page) in pages.enumerated() {
            for case let .text(t, at, _, _, _, _) in page.elements { XCTAssertLessThanOrEqual(at.y, page.height - layout.style.margin + 0.001, "page \(i + 1): \(t)") }
        }
        // 2 ft high strips of 40, 36 … 4 ft
        XCTAssertEqual(pages.flatMap(\.texts).filter { $0.contains(" × ") }.count, 120)
    }
}

final class SharedWallTests: XCTestCase {
    func testSharedWallIsDimensionedOnce() {
        let level = Level(name: "First", areas: [
            Area(label: "Living", type: .finished, polygon: QuickShapes.rectangle(width: 40, depth: 30)),
            Area(label: "Garage", type: .garage, polygon: QuickShapes.rectangle(width: 22, depth: 30, origin: Point2D(40, 0))),
        ])
        let job = Job(structures: [Structure(name: "House", kind: .mainDwelling, levels: [level])])
        let dims = SketchLayout().pages(for: job)[0].texts.filter { $0.hasSuffix("'") && Double($0.dropLast()) != nil }
        XCTAssertEqual(dims.count, 7)
    }
}
