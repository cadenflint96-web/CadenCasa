import XCTest
@testable import CadenCasaCore

final class JobFolderTests: XCTestCase {
    private var folder: JobFolder!

    override func setUpWithError() throws {
        folder = JobFolder(FileManager.default.temporaryDirectory.appendingPathComponent("CadenCasaTests-" + UUID().uuidString, isDirectory: true))
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder.url) }

    private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.url.path).filter { !$0.hasPrefix(".") }.sorted() }

    private func house() -> SketchDoc {
        SketchDoc(areas: [SketchArea(id: 1, layer: "L1", points: [SketchPoint(0, 0), SketchPoint(40, 0, hidden: true), SketchPoint(40, 30), SketchPoint(0, 30)],
                                     scope: .above, finish: .finished, level: 1, name: "First Floor")],
                  labels: [SketchLabel(id: 2, layer: "L1", kind: "Bedroom", x: 5, y: 6)])
    }

    func testAJobComesBackAsItWas() throws {
        var e = JobFolder.Entry(Job(address: "12 Test Ln, Mesa, AZ", orderNumber: "A-1", inspectionDate: Date(timeIntervalSince1970: 1_700_000_000), sketch: house()))
        try folder.save(&e)
        XCTAssertEqual(try names(), ["12 Test Ln.cadencasa"])
        let back = try XCTUnwrap(folder.load().jobs.first)
        XCTAssertEqual(back.job, e.job)
        XCTAssertEqual(SketchReport(back.job.sketch!).gla, 1200, accuracy: 1e-9) // 40 x 30
    }

    func testTheFileIsNamedAfterTheStreetWhenTheJobIsLeft() throws {
        var a = JobFolder.Entry(Job()), b = JobFolder.Entry(Job(address: "5 Elm/Oak St, Mesa"))
        try folder.save(&a); try folder.save(&b)
        XCTAssertEqual(try names(), ["5 Elm Oak St.cadencasa", "New job.cadencasa"])
        a.job.address = "5 Elm/Oak St, Tempe"
        try folder.save(&a); try folder.tidyName(&a)
        XCTAssertEqual(try names(), ["5 Elm Oak St 2.cadencasa", "5 Elm Oak St.cadencasa"])
        try folder.tidyName(&a) // already fine: the number stays
        XCTAssertEqual(a.url?.lastPathComponent, "5 Elm Oak St 2.cadencasa")
        XCTAssertEqual(try folder.load().jobs.first { $0.id == a.id }?.job.address, "5 Elm/Oak St, Tempe")
    }

    func testAChangeFromAnotherDeviceIsNeverWrittenOver() throws {
        var here = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&here)
        var there = try folder.read(here.url!)
        there.job.notes = "from the phone"
        try folder.save(&there)
        here.job.notes = "from the Mac"
        XCTAssertEqual(try folder.save(&here), .keptBoth)
        XCTAssertEqual(Set(try folder.load().jobs.map(\.job.notes)), ["from the phone", "from the Mac"])
        XCTAssertNotEqual(here.id, there.id)
        here.job.notes = "more" // and from now on it has its own file
        XCTAssertEqual(try folder.save(&here), .saved)
        XCTAssertEqual(try names().count, 2)
    }

    func testAFileDeletedElsewhereIsWrittenAgain() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        try FileManager.default.removeItem(at: e.url!)
        e.job.notes = "still working"
        XCTAssertEqual(try folder.save(&e), .saved)
        XCTAssertEqual(try folder.load().jobs.map(\.job.notes), ["still working"])
    }

    func testABrokenFileIsReportedAndLeftAlone() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        let bad = folder.url.appendingPathComponent("broken.cadencasa")
        try Data("{".utf8).write(to: bad)
        let r = try folder.load()
        XCTAssertEqual(r.jobs.count, 1)
        XCTAssertEqual(r.unreadable, ["broken.cadencasa"])
        XCTAssertEqual(try Data(contentsOf: bad), Data("{".utf8))
    }

    func testADuplicatedFileIsAJobOfItsOwn() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        try FileManager.default.copyItem(at: e.url!, to: folder.url.appendingPathComponent("1 A St copy.cadencasa"))
        XCTAssertEqual(Set(try folder.load().jobs.map(\.id)).count, 2)
    }

    func testAddingACopyOfAFileFromElsewhere() throws {
        let other = JobFolder(folder.url.appendingPathComponent("elsewhere", isDirectory: true))
        var e = JobFolder.Entry(Job(address: "9 Pine Rd"))
        try other.save(&e)
        let first = try folder.add(copyOf: e.url!), again = try folder.add(copyOf: e.url!)
        XCTAssertEqual(first.id, again.id)
        XCTAssertEqual(try folder.load().jobs.count, 1)
        e.job.notes = "changed there"
        try other.save(&e)
        _ = try folder.add(copyOf: e.url!)
        XCTAssertEqual(try folder.load().jobs.count, 2) // both versions are kept
    }

    // MARK: Jobs from the first version

    private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Polygon2D {
        Polygon2D([Point2D(x, y), Point2D(x + w, y), Point2D(x + w, y + h), Point2D(x, y + h)])
    }

    func testAnOldJobTurnsIntoASketch() throws {
        let old = Job(address: "7 Old Rd", structures: [
            Structure(name: "Main house", kind: .mainDwelling, levels: [
                Level(name: "First floor", areas: [Area(label: "Living", type: .finished, polygon: box(0, 0, 40, 30)),
                                                   Area(label: "Garage", type: .garage, polygon: box(40, 0, 20, 20)),
                                                   Area(label: "Covered patio", type: .patio, polygon: box(0, 30, 10, 10)),
                                                   Area(label: "AZ room", type: .azRoom, polygon: box(10, 30, 10, 12))]),
                Level(name: "Second floor", areas: [Area(label: "Upper", type: .finished, polygon: box(0, 0, 40, 20)),
                                                    Area(label: "Low", type: .finished, polygon: box(0, 20, 10, 10), ceiling: CeilingInfo(heightFeet: 6.5))],
                      openToBelow: [OpenToBelow(polygon: box(5, 5, 10, 8))]),
                Level(name: "Basement", gradeStatus: .belowGrade, areas: [Area(label: "Den", type: .unfinished, polygon: box(0, 0, 10, 10))]),
            ]),
            Structure(name: "Casita", kind: .guestQuarters, levels: [Level(name: "First floor", areas: [Area(label: "Casita", type: .finished, polygon: box(0, 0, 20, 20))])]),
            Structure(name: "Nothing", kind: .shed, levels: [Level(name: "First floor")]),
        ])
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        let file = folder.url.appendingPathComponent("old.cadencasa")
        try JobFolder.encoder.encode(old).write(to: file)
        let job = try folder.read(file).job, doc = try XCTUnwrap(job.sketch), r = SketchReport(doc)
        XCTAssertEqual(job.structures, old.structures) // nothing is thrown away
        XCTAssertEqual(doc.layers.map(\.name), ["First floor", "Second floor", "Basement", "Casita"])
        XCTAssertEqual(doc.layers.map(\.level), [1, 2, 1, 1])
        XCTAssertEqual(r.gla, 1200 + 800 - 80, accuracy: 1e-9) // 40x30 + 40x20, less the 10x8 opening
        let types = Dictionary(uniqueKeysWithValues: doc.areas.map { ($0.name, $0) })
        XCTAssertEqual(types["Garage"]?.scope, .garage)
        XCTAssertEqual(types["Covered patio"]?.kind, "Patio")
        XCTAssertEqual(types["Low"]?.finish, .nonstandard) // 6.5 ft is under 7 ft
        XCTAssertEqual(types["Den"]?.scope, .below)
        XCTAssertEqual(types["Casita"]?.kind, "Guest House")
        XCTAssertNil(types[SketchArea.untyped]?.scope) // the AZ room has no match in the lists: asked again
        XCTAssertEqual(r.warnings.map(\.title), ["One area has no type yet: 120.0 sq ft"])
    }

    func testAnOldJobWithNothingInItStaysEmpty() {
        XCTAssertNil(SketchDoc(structures: [Structure(name: "Main house", kind: .mainDwelling, levels: [Level(name: "First floor")])]))
    }
}
