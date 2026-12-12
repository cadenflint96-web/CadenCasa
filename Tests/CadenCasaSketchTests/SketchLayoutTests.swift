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
