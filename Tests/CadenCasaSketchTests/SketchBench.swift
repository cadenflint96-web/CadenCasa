import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch

let right = 0.0, up = 90.0, left = 180.0, down = 270.0

/// Draws with typed numbers, arrows and enter, the way it is done on site.
final class SketchBench {
    var s: Sketcher
    private var clock = 0.0

    init(_ doc: SketchDoc = SketchDoc(), _ device: Sketcher.Device = .phone) {
        s = Sketcher(doc: doc, device: device, canvas: device == .mac ? CGSize(width: 856, height: 848) : CGSize(width: 390, height: 652))
        s.setMode(.draw)
    }

    var doc: SketchDoc { s.doc }
    var chain: [SketchPoint] { doc.layer.chain.points }
    var last: SketchArea { doc.areas.last! }
    var report: SketchReport { SketchReport(s.shown) }
    var scene: SketchScene { SketchScene(s, report: report) }
    var gla: String { SketchFormat.area(report.gla) }
    var warnings: [String] { report.warnings.map(\.title) }
    var waiting: String? { s.waiting.map { SketchFormat.length($0.length) } }
    var tags: [String] { scene.tags.map(\.text) }
    var dims: [String] { scene.dimensions.map(\.text).sorted() }
    var notes: [String] { scene.names.map(\.note).filter { !$0.isEmpty } }
    func net(_ id: Int) -> Double { report.relations.net[id] ?? .nan }
    func area(_ id: Int) -> SketchArea { doc.area(id)! }
    func corners(_ id: Int) -> [[Double]] { area(id).points.map { [$0.x, $0.y] } }
    /// End of the waiting wall, to 0.01 ft.
    var end: [Double] { s.waitingEnd.map { [cent($0.x), cent($0.y)] } ?? [] }

    func type(_ n: Any) { for c in "\(n)" { s.press(c == "." ? .point : .digit(String(c))) } }
    func wall(_ n: Any, _ way: Double) { type(n); s.arrow(way); s.enter() }
    func leg(_ n: Any, _ way: Double) { type(n); s.arrow(way) }
    func house(_ w: Double, _ h: Double) {
        for (n, way) in [(w, right), (h, up), (w, left), (h, down)] { wall(SketchFormat.plain(n), way) }
        s.saveAnswer()
    }
    /// Put the cursor somewhere and draw from there.
    func start(_ x: Double, _ y: Double) { s.setMode(.cursor); s.cursor = SketchPoint(x, y); s.enter() }
    func answer(_ scope: SketchScope, _ kind: String) { s.answer(scope: scope); s.answer { $0.kind = kind }; s.saveAnswer() }
    func answer(_ scope: SketchScope, _ finish: SketchFinish) { s.answer(scope: scope); s.answer { $0.finish = finish; $0.level = 1 }; s.saveAnswer() }
    func pick(area id: Int, alone: Bool = true) { s.setMode(.modify); s.selectedArea = id; s.alone = alone }
    /// Pick the wall of area `id` that fits.
    func pick(wallOf id: Int, _ fits: (SketchPoint, SketchPoint) -> Bool) {
        let p = area(id).points
        s.setMode(.modify)
        s.selectedSide = .init(area: id, wall: p.indices.first { fits(p[$0], p[($0 + 1) % p.count]) }!)
    }
    func push(_ id: Int, _ n: Any, _ way: Double, _ fits: (SketchPoint, SketchPoint) -> Bool) { pick(wallOf: id, fits); leg(n, way) }

    func tap(_ p: CGPoint) { clock += 1; s.touchDown(1, at: p); s.touchUp(1, at: p, time: clock) }
    func tap(feet x: Double, _ y: Double, off: Double = 0) { let q = s.scale().screen(SketchPoint(x, y)); tap(CGPoint(x: q.x + off, y: q.y)) }
    func swipe(_ dx: Double, _ dy: Double) {
        clock += 1
        s.touchDown(1, at: CGPoint(x: 200, y: 300))
        s.touchMoved(1, to: CGPoint(x: 200 + dx, y: 300 + dy))
        s.touchUp(1, at: CGPoint(x: 200 + dx, y: 300 + dy), time: clock)
    }
    func drag(from a: SketchPoint, by dx: Double, _ dy: Double) {
        clock += 1
        let g = s.scale(), p = g.screen(a), q = CGPoint(x: p.x + dx * g.perFoot, y: p.y - dy * g.perFoot)
        s.touchDown(1, at: p)
        for t in [0.3, 0.7, 1.0] { s.touchMoved(1, to: CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)) }
        s.touchUp(1, at: q, time: clock)
    }
}

func cent(_ v: Double) -> Double { (v * 100).rounded() / 100 }
func flat(_ y: Double) -> (SketchPoint, SketchPoint) -> Bool { { $0.y == y && $1.y == y } }
func upright(_ x: Double) -> (SketchPoint, SketchPoint) -> Bool { { $0.x == x && $1.x == x } }

/// Equal to 0.05, which is as fine as anything is printed.
func near(_ a: Double, _ b: Double, _ what: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a, b, accuracy: 0.051, what, file: file, line: line)
}

extension SketchDoc {
    static func points(_ p: [[Double]]) -> [SketchPoint] { p.map { SketchPoint($0[0], $0[1]) } }

    /// A made-up house: 1,456 sq ft with a bay, a 20 x 20 garage and a 12 x 10 covered patio.
    static var sample: SketchDoc {
        func room(_ id: Int, _ kind: String, _ x: Double, _ y: Double) -> SketchLabel { SketchLabel(id: id, layer: "L1", kind: kind, x: x, y: y) }
        return SketchDoc(areas: [
            SketchArea(id: 1, layer: "L1", points: points([[0, 50], [10, 50], [12, 52], [18, 52], [20, 50], [32, 50], [32, 40], [40, 40], [40, 0], [30, 0], [30, 8], [20, 8], [20, 20], [0, 20]]),
                       scope: .above, finish: .finished, level: 1, name: "First Floor"),
            SketchArea(id: 2, layer: "L1", points: points([[0, 0], [20, 0], [20, 20], [0, 20]]), scope: .garage, level: 1, kind: "Garage", name: "Garage"),
            SketchArea(id: 3, layer: "L1", points: points([[20, 50], [20, 60], [32, 60], [32, 50]]), scope: .porch, level: 1, kind: "Covered Patio", name: "Covered Patio"),
        ], labels: [room(10, "Bedroom", 7, 41), room(11, "Full Bath", 18, 41), room(12, "Kitchen", 27, 43), room(13, "Living Room", 10, 27),
                    room(14, "Bedroom", 33, 29), room(15, "Bedroom", 27, 18), room(16, "Full Bath", 35, 11)])
    }
}
