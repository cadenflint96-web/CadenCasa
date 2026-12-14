import XCTest
@testable import CadenCasaCore

final class JobFolderTests: XCTestCase {
    private var folder: JobFolder!

    override func setUpWithError() throws {
        folder = JobFolder(FileManager.default.temporaryDirectory.appendingPathComponent("CadenCasaTests-" + UUID().uuidString, isDirectory: true))
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder.url) }

    private func names(_ f: JobFolder? = nil) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: (f ?? folder).url.path).filter { !$0.hasPrefix(".") }.sorted() }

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

    // MARK: Two devices, one folder

    /// The iPhone gives the file the name of the street while the Mac has the job open. It stays one job.
    func testAFileRenamedElsewhereIsStillTheSameJob() throws {
        var phone = JobFolder.Entry(Job())
        try folder.save(&phone)
        var mac = try folder.read(phone.url!)
        phone.job.address = "12 Test Ln, Mesa"
        try folder.save(&phone)
        try folder.tidyName(&phone)
        mac.job.notes = "from the Mac"
        XCTAssertEqual(try folder.save(&mac), .keptBoth) // the iPhone changed the address, too
        XCTAssertEqual(Set(try folder.load().jobs.map { $0.job.address + "|" + $0.job.notes }), ["12 Test Ln, Mesa|", "|from the Mac"])

        // only renamed: there is nothing to keep apart
        var a = try folder.read(phone.url!)
        try FileManager.default.moveItem(at: phone.url!, to: folder.url.appendingPathComponent("Test house.cadencasa"))
        a.job.notes = "more"
        XCTAssertEqual(try folder.save(&a), .saved)
        XCTAssertEqual(a.url?.lastPathComponent, "Test house.cadencasa")
        XCTAssertEqual(try names().count, 2)
    }

    /// What can't be read may be newer than what is here.
    func testAFileThatCantBeReadIsNotWrittenOver() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        let file = e.url!
        var there = try folder.read(file)
        there.job.notes = "from the Mac"
        try folder.save(&there)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        e.job.notes = "from the phone"
        XCTAssertEqual(try folder.save(&e), .keptApart)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        XCTAssertEqual(Set(try folder.load().jobs.map(\.job.notes)), ["from the Mac", "from the phone"])
    }

    /// Nothing about a job changes when it could not be written.
    func testASaveThatFailsChangesNothing() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        var there = try folder.read(e.url!)
        there.job.notes = "there"
        try folder.save(&there)
        e.job.notes = "here"
        let was = e
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.url.path)
        XCTAssertThrowsError(try folder.save(&e))
        XCTAssertEqual(e, was)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.url.path)
        XCTAssertEqual(try folder.save(&e), .keptBoth)
    }

    /// Both devices worked without internet: iCloud keeps one version as the file and puts the other one aside.
    func testWhatICloudPutAsideBecomesAJob() throws {
        var e = JobFolder.Entry(Job(address: "1 A St", notes: "from the Mac"))
        try folder.save(&e)
        var other = e.job
        other.notes = "from the phone"
        let data = try JobFolder.data(of: other), same = try JobFolder.data(of: e.job), done = Counter()
        folder.asides = { f in
            guard f.lastPathComponent == "1 A St.cadencasa", done.n == 0 else { return [] }
            return [.init(read: { data }, done: { done.n += 1 }), .init(read: { same }, done: { done.n += 1 }), .init(read: { Data("{".utf8) }, done: { done.n += 100 })]
        }
        let r = try folder.load()
        XCTAssertEqual(Set(r.jobs.map(\.job.notes)), ["from the Mac", "from the phone"])
        XCTAssertEqual(r.split, ["1 A St"])
        XCTAssertEqual(done.n, 2) // one is in a file of its own now, one was the same, and the broken one is not let go of
        XCTAssertEqual(try names(), ["1 A St 2.cadencasa", "1 A St.cadencasa"])
        XCTAssertEqual(try folder.load().jobs.count, 2)
    }

    private final class Counter: @unchecked Sendable { var n = 0 }

    /// A newer app may have saved things this one would throw away.
    func testAFileFromANewerAppIsLeftAlone() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        let text = try String(contentsOf: e.url!, encoding: .utf8)
        XCTAssertTrue(text.contains("\"format\" : 1"))
        let newer = text.replacingOccurrences(of: "\"format\" : 1", with: "\"format\" : 4, \"photos\" : [1]")
        try Data(newer.utf8).write(to: e.url!)
        let r = try folder.load()
        XCTAssertEqual(r.newer, ["1 A St.cadencasa"])
        XCTAssertEqual(r.unreadable, [])
        e.job.notes = "here"
        XCTAssertEqual(try folder.save(&e), .keptBoth)
        XCTAssertEqual(try String(contentsOf: folder.url.appendingPathComponent("1 A St.cadencasa"), encoding: .utf8), newer)
    }

    /// A folder that was picked and is gone was moved. An empty new one would look as if every job was lost.
    func testAPickedFolderIsNeverMadeAgain() throws {
        let gone = JobFolder(folder.url.appendingPathComponent("Jobs"), isOwn: false)
        var e = JobFolder.Entry(Job(address: "1 A St"))
        XCTAssertThrowsError(try gone.load())
        XCTAssertThrowsError(try gone.save(&e)) { XCTAssertEqual($0.localizedDescription, "The folder “Jobs” can’t be found.") }
        XCTAssertFalse(gone.isThere)
    }

    /// iCloud can show a file that isn't on this device yet as a hidden stand-in.
    func testAFileStillInICloudIsNotForgotten() throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try Data().write(to: folder.url.appendingPathComponent(".1 A St.cadencasa.icloud"))
        XCTAssertEqual(try folder.load().unreadable, ["1 A St.cadencasa"])
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        XCTAssertEqual(e.url?.lastPathComponent, "1 A St 2.cadencasa") // the name is taken
    }

    // MARK: Saving at the same moment

    /// Whether two saves get in each other's way is a matter of luck, so each case is tried ten times, in a folder of its own.
    private func tries() -> [JobFolder] { (1...10).map { JobFolder(folder.url.appendingPathComponent("Try \($0)", isDirectory: true)) } }

    private final class Outcomes: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [JobFolder.Outcome] = []
        func add(_ o: JobFolder.Outcome) { lock.withLock { all.append(o) } }
        func count(_ o: JobFolder.Outcome) -> Int { lock.withLock { all.filter { $0 == o }.count } }
    }

    /// Eight changes to one job saved at the same moment: only the first finds the file as it was last seen, so the other seven get files of their own.
    func testEightSavesOfOneJobAtOnceKeepEveryVersion() throws {
        for f in tries() {
            var e = JobFolder.Entry(Job(address: "1 A St"))
            try f.save(&e)
            let seen = e, outcomes = Outcomes()
            DispatchQueue.concurrentPerform(iterations: 8) { n in
                var mine = seen
                mine.job.notes = "version \(n)"
                do { outcomes.add(try f.save(&mine)) } catch { XCTFail("\(error)") }
            }
            let jobs = try f.load().jobs, name = f.url.lastPathComponent
            XCTAssertEqual(jobs.map(\.job.notes).sorted(), (0..<8).map { "version \($0)" }, name)
            XCTAssertEqual(Set(jobs.map(\.id)).count, 8, name)
            XCTAssertEqual(try names(f).count, 8, name)
            XCTAssertEqual([outcomes.count(.saved), outcomes.count(.keptBoth)], [1, 7], name)
        }
    }

    /// Eight new jobs on one street saved at the same moment: no two get the same file name, so there are 8 files, "1 A St" to "1 A St 8".
    func testEightNewJobsOnOneStreetAtOnceEachGetAFile() throws {
        for f in tries() {
            let outcomes = Outcomes()
            DispatchQueue.concurrentPerform(iterations: 8) { n in
                var e = JobFolder.Entry(Job(address: "1 A St", notes: "job \(n)"))
                do { outcomes.add(try f.save(&e)) } catch { XCTFail("\(error)") }
            }
            let name = f.url.lastPathComponent
            XCTAssertEqual(try names(f), (["1 A St"] + (2...8).map { "1 A St \($0)" }).map { $0 + ".cadencasa" }.sorted(), name)
            XCTAssertEqual(try f.load().jobs.map(\.job.notes).sorted(), (0..<8).map { "job \($0)" }, name)
            XCTAssertEqual(outcomes.count(.saved), 8, name)
        }
    }

    // MARK: Reading the folder while the work goes on

    private func read(_ jobs: [JobFolder.Entry]) -> JobFolder.Loaded { var l = JobFolder.Loaded(); l.jobs = jobs; return l }

    func testWhatWasSavedWhileTheFolderWasReadCounts() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        let before = [e], found = try folder.load()
        e.job.notes = "typed while it was being read"
        try folder.save(&e)
        var new = JobFolder.Entry(Job(address: "2 B St"))
        try folder.save(&new)
        let r = JobFolder.merge(found, into: [new, e], before: before, unsaved: [], open: e.id)
        XCTAssertEqual(Set(r.jobs.map(\.job.address)), ["1 A St", "2 B St"])
        XCTAssertEqual(r.jobs.first { $0.id == e.id }?.job.notes, "typed while it was being read")
        // and renamed, and deleted
        var renamed = e
        renamed.job.address = "9 Z St"
        try folder.save(&renamed); try folder.tidyName(&renamed)
        XCTAssertEqual(JobFolder.merge(found, into: [renamed], before: before, unsaved: [], open: nil).jobs, [renamed])
        XCTAssertEqual(JobFolder.merge(found, into: [], before: before, unsaved: [], open: nil, gone: [before[0].url!]).jobs, [])
    }

    func testWhatAnotherDeviceChangedIsShown() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        var there = try folder.read(e.url!)
        there.job.notes = "from the Mac"
        try folder.save(&there)
        var r = JobFolder.merge(try folder.load(), into: [e], before: [e], unsaved: [], open: e.id)
        XCTAssertEqual(r.jobs.map(\.job.notes), ["from the Mac"])
        XCTAssertEqual(r.mine, [])
        // but not over something that still has to be saved here
        var typed = e
        typed.job.notes = "typed"
        r = JobFolder.merge(try folder.load(), into: [typed], before: [typed], unsaved: [e.id], open: nil)
        XCTAssertEqual(r.jobs.map(\.job.notes), ["typed"])
        XCTAssertEqual(r.mine, [e.id])
    }

    /// The old version of a job comes back under its old name, and is newer on the disk. The open job stays what it is.
    func testAnotherFileWithTheSameJobDoesNotTakeItsPlace() throws {
        var e = JobFolder.Entry(Job(address: "12 Test Ln", notes: "the real one"))
        try folder.save(&e)
        var old = e
        old.job.notes = "an old one"
        try JobFolder.data(of: old.job).write(to: folder.url.appendingPathComponent("New job.cadencasa"))
        let r = JobFolder.merge(try folder.load(), into: [e], before: [e], unsaved: [], open: e.id)
        XCTAssertEqual(r.jobs.first { $0.id == e.id }?.job.notes, "the real one")
        XCTAssertEqual(Set(r.jobs.map(\.id)).count, 2)
    }

    func testDeletedElsewhereAndUnreadableAreNotTheSame() throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try folder.save(&e)
        var l = JobFolder.Loaded()
        XCTAssertEqual(JobFolder.merge(l, into: [e], before: [e], unsaved: [], open: nil).jobs, [])
        XCTAssertEqual(JobFolder.merge(l, into: [e], before: [e], unsaved: [], open: e.id).jobs, [e])
        l.unreadable = ["1 A St.cadencasa"]
        XCTAssertEqual(JobFolder.merge(l, into: [e], before: [e], unsaved: [], open: nil).jobs, [e])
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
