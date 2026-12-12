import XCTest
@testable import CadenCasaCore

final class GeometryTests: XCTestCase {
    let rect = QuickShapes.rectangle(width: 40, depth: 30)
    /// 40 × 30 with a 10 × 12 notch out of the top-right corner: 1,200 − 120 = 1,080 sq ft.
    let lShape = QuickShapes.lShape(width: 40, depth: 30, notchWidth: 10, notchDepth: 12)!

    func testRectangleAreaAndPerimeter() {
        XCTAssertEqual(rect.area, 1200, accuracy: 1e-9)
        XCTAssertEqual(rect.perimeter, 140, accuracy: 1e-9)
        XCTAssertTrue(rect.isCounterClockwise)
    }

    func testWindingDoesNotChangeArea() {
        let cw = Polygon2D(rect.vertices.reversed())
        XCTAssertFalse(cw.isCounterClockwise)
        XCTAssertEqual(cw.signedArea, -1200, accuracy: 1e-9)
        XCTAssertEqual(cw.area, 1200, accuracy: 1e-9)
    }

    func testLShapeArea() {
        XCTAssertEqual(lShape.area, 1080, accuracy: 1e-9)
        XCTAssertEqual(lShape.perimeter, 140, accuracy: 1e-9)
        XCTAssertTrue(lShape.isRectilinear())
    }

    func testTriangleArea() {
        let t = Polygon2D([Point2D(0, 0), Point2D(10, 0), Point2D(0, 6)])
        XCTAssertEqual(t.area, 30, accuracy: 1e-9)
    }

    func testOffsetRectangleUniform() {
        // 6" walls: 41 × 31 = 1,271.
        let out = rect.offsetOutward(by: 0.5)
        XCTAssertEqual(out.area, 1271, accuracy: 1e-9)
        XCTAssertEqual(out.boundingBox.min, Point2D(-0.5, -0.5))
        XCTAssertEqual(out.boundingBox.max, Point2D(40.5, 30.5))
    }

    func testOffsetClockwiseInputStillGoesOutward() {
        let cw = Polygon2D(rect.vertices.reversed())
        XCTAssertEqual(cw.offsetOutward(by: 0.5).area, 1271, accuracy: 1e-9)
    }

    func testOffsetLShape() {
        // Rectilinear offset: A + P·d + d²·(convex − reflex) = 1,080 + 70 + 0.25·4 = 1,151.
        let out = lShape.offsetOutward(by: 0.5)
        XCTAssertEqual(out.area, 1151, accuracy: 1e-9)
        XCTAssertEqual(out.count, 6)
    }

    func testOffsetPerEdgeOverride() {
        // Only the bottom wall (edge 0) gets 1 ft: 40 × 31.
        let out = rect.offsetOutward(edgeDistances: [1, 0, 0, 0])
        XCTAssertEqual(out.area, 1240, accuracy: 1e-9)
    }

    func testOffsetPerEdgeOverrideOnClockwiseInput() {
        // Same rectangle given clockwise: edge 0 runs (0,0)->(0,30), the left wall.
        let cw = Polygon2D([Point2D(0, 0), Point2D(0, 30), Point2D(40, 30), Point2D(40, 0)])
        let out = cw.offsetOutward(edgeDistances: [1, 0, 0, 0])
        XCTAssertEqual(out.area, 1230, accuracy: 1e-9)
        XCTAssertEqual(out.boundingBox.min.x, -1, accuracy: 1e-9)
    }

    func testOffsetCollinearEdgesWithDifferentThicknessSteps() {
        // Bottom wall split in two: left half stucco 0.5, right half siding 0.25.
        let p = Polygon2D([Point2D(0, 0), Point2D(20, 0), Point2D(40, 0), Point2D(40, 30), Point2D(0, 30)])
        let out = p.offsetOutward(edgeDistances: [0.5, 0.25, 0.5, 0.5, 0.5])
        // 41 × 31 minus the strip the thinner wall doesn't cover: (20 + 0.5) × 0.25.
        XCTAssertEqual(out.area, 1271 - 20.5 * 0.25, accuracy: 1e-9)
        XCTAssertTrue(out.isSimple)
    }

    func testRectangleDecompositionSumsToArea() {
        let shapes = [rect, lShape,
                      QuickShapes.lShape(width: 50, depth: 36, notchWidth: 18, notchDepth: 10, notchAt: .bottomLeft)!,
                      QuickShapes.addBumpOut(to: rect, edgeIndex: 0, offset: 10, width: 12, depth: 4)!]
        for s in shapes {
            let rects = s.rectangleDecomposition()!
            XCTAssertEqual(rects.reduce(0) { $0 + $1.area }, s.area, accuracy: 1e-6)
        }
        XCTAssertEqual(rect.rectangleDecomposition()!.count, 1)
        XCTAssertEqual(lShape.rectangleDecomposition()!.count, 2)
    }

    func testDecompositionRejectsAngledShapes() {
        let t = Polygon2D([Point2D(0, 0), Point2D(10, 0), Point2D(0, 6)])
        XCTAssertNil(t.rectangleDecomposition())
    }

    func testSelfIntersectionDetected() {
        let bowtie = Polygon2D([Point2D(0, 0), Point2D(10, 10), Point2D(10, 0), Point2D(0, 10)])
        XCTAssertFalse(bowtie.isSimple)
        XCTAssertTrue(rect.isSimple)
        XCTAssertTrue(lShape.isSimple)
    }

    func testContains() {
        XCTAssertTrue(lShape.contains(Point2D(5, 5)))
        XCTAssertFalse(lShape.contains(Point2D(35, 25)))   // in the notch
    }

    func testRemovingCollinearVertices() {
        let p = Polygon2D([Point2D(0, 0), Point2D(10, 0), Point2D(20, 0), Point2D(20, 10), Point2D(20, 10), Point2D(0, 10)])
        XCTAssertEqual(p.removingCollinearVertices().count, 4)
    }

    func testIntersectionArea() {
        let a = QuickShapes.rectangle(width: 10, depth: 10)
        let b = QuickShapes.rectangle(width: 10, depth: 10, origin: Point2D(5, 5))
        XCTAssertEqual(a.intersectionArea(with: b), 25, accuracy: 1e-9)
        let adjacent = QuickShapes.rectangle(width: 10, depth: 10, origin: Point2D(10, 0))
        XCTAssertEqual(a.intersectionArea(with: adjacent), 0, accuracy: 1e-9)
        // Concave: a square in the L's notch doesn't overlap it.
        let inNotch = QuickShapes.rectangle(width: 10, depth: 12, origin: Point2D(30, 18))
        XCTAssertEqual(lShape.intersectionArea(with: inNotch), 0, accuracy: 1e-9)
        let straddling = QuickShapes.rectangle(width: 10, depth: 10, origin: Point2D(25, 15))
        // Covers x 25…35, y 15…25. Outside the notch: x 25…30 full (50) + x 30…35, y 15…18 (15) = 65.
        XCTAssertEqual(lShape.intersectionArea(with: straddling), 65, accuracy: 1e-9)
    }

    func testTriangulationCoversArea() {
        for s in [rect, lShape, QuickShapes.addBumpOut(to: lShape, edgeIndex: 5, offset: 5, width: 10, depth: 3)!] {
            let sum = s.triangulated().reduce(0) { $0 + Polygon2D($1).area }
            XCTAssertEqual(sum, s.area, accuracy: 1e-6)
        }
    }

    func testCentroid() {
        XCTAssertEqual(rect.centroid.x, 20, accuracy: 1e-9)
        XCTAssertEqual(rect.centroid.y, 15, accuracy: 1e-9)
    }
}
