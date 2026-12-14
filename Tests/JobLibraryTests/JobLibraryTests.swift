import XCTest
@testable import CadenCasaCore
@testable import CadenCasaSketch
@testable import JobLibraryForTests

/// The app's own job list, on real files: closing, coming back, changing folders, and everything that can go wrong with them.
@MainActor
final class JobLibraryTests: XCTestCase {
    private let fm = FileManager.default
    private var root: URL!, defaults: UserDefaults!, suite = ""
    private var own: URL { root.appending(path: "own", directoryHint: .isDirectory) }
    private var shared: URL { root.appending(path: "Shared", directoryHint: .isDirectory) }

    override func setUp() async throws {
        root = fm.temporaryDirectory.resolvingSymlinksInPath().appending(path: "CadenCasaTests-" + UUID().uuidString, directoryHint: .isDirectory)
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)
        suite = "CadenCasaTests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        try? fm.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    /// The app is started.
    private func launch(_ device: Sketcher.Device = .phone) async -> JobLibrary {
        let l = JobLibrary(device: device, own: own, rescue: root.appending(path: "rescue", directoryHint: .isDirectory), defaults: defaults)
        await l.refresh()
        return l
    }
    private func names(_ u: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: u.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted() }
    private func job(_ l: JobLibrary, _ address: String, _ notes: String = "") { l.newJob(); l.edit(l.openID!) { $0.address = address; $0.notes = notes } }
    private func box(_ l: JobLibrary, _ w: Int, _ h: Int) {
        l.sketch!.run { s in
            for (n, way) in [(w, 0.0), (h, 90.0), (w, 180.0), (h, 270.0)] { "\(n)".forEach { s.press(.digit(String($0))) }; s.arrow(way); s.enter() }
            s.saveAnswer()
        }
    }
    private func lock(_ u: URL, _ on: Bool) throws { try fm.setAttributes([.posixPermissions: on ? 0o555 : 0o755], ofItemAtPath: u.path) }

    func testAJobIsThereAgainAfterARestart() async throws {
        let l = await launch()
        job(l, "12 Test Ln, Mesa", "gate code")
        box(l, 40, 30)
        l.close()
        XCTAssertEqual(names(own), ["12 Test Ln.cadencasa"])
        let again = await launch()
        XCTAssertEqual(again.jobs.map(\.job.notes), ["gate code"])
        XCTAssertEqual(again.summary(again.jobs[0].id), .init(isDrawn: true, gla: 1200, toCheck: 0)) // 40 x 30
        XCTAssertNil(again.problem)
    }

    /// Back in the app, one file is slow to come from iCloud, and the drawing goes on in the meantime.
    func testDrawingWhileTheFolderIsBeingRead() async throws {
        let l = await launch()
        job(l, "12 Test Ln")
        box(l, 40, 30)
        l.save()
        // a pipe can only be read once someone writes to it. It has to come after the job in the folder
        var pipe: URL?
        for n in 0..<300 where pipe == nil {
            let p = own.appending(path: "slow\(n).cadencasa")
            mkfifo(p.path, 0o600)
            if try fm.contentsOfDirectory(atPath: own.path).last == p.lastPathComponent { pipe = p } else { unlink(p.path) }
        }
        let slow = try XCTUnwrap(pipe)
        let reading = Task { await l.refresh() }
        try await Task.sleep(for: .seconds(0.4))
        l.sketch!.run { s in s.setMode(.cursor); s.cursor = SketchPoint(60, 0); s.enter() }
        box(l, 20, 20)
        l.edit(l.openID!) { $0.notes = "gate code" }
        l.save()
        let path = slow.path
        DispatchQueue.global().async { let h = Darwin.open(path, O_WRONLY); Darwin.write(h, "{", 1); Darwin.close(h) }
        await reading.value
        XCTAssertEqual(l.sketch!.s.doc.areas.count, 2)
        XCTAssertEqual(l.open?.job.notes, "gate code")
        XCTAssertTrue(l.sketch!.s.canUndo)
        XCTAssertEqual(try JobFolder(own).read(own.appending(path: "12 Test Ln.cadencasa")).job.sketch?.areas.count, 2)
    }

    /// Looking at another floor must not write the file, or the other device's work would count as a conflict.
    func testLookingAtAnotherFloorWritesNothing() async throws {
        let l = await launch()
        job(l, "12 Test Ln")
        box(l, 40, 30)
        l.sketch!.run { $0.addLayer() }
        box(l, 40, 30)
        l.save()
        let file = own.appending(path: "12 Test Ln.cadencasa"), was = try Data(contentsOf: file)
        l.sketch!.run { $0.pickLayer(0) }
        l.save()
        XCTAssertEqual(try Data(contentsOf: file), was)
        await l.refresh()
        XCTAssertEqual(l.sketch!.s.doc.layerIndex, 0) // and reading the folder doesn't jump back to the other floor
        XCTAssertTrue(l.sketch!.s.canUndo)
        l.edit(l.openID!) { $0.notes = "x" }
        l.save()
        XCTAssertEqual(try JobFolder(own).read(file).job.notes, "x")
    }

    func testBothVersionsAreInTheList() async throws {
        let l = await launch()
        job(l, "1 A St")
        l.save()
        var there = try JobFolder(own).read(l.open!.url!)
        there.job.notes = "from the Mac"
        try JobFolder(own).save(&there)
        l.edit(l.openID!) { $0.notes = "from the phone" }
        l.save()
        for _ in 0..<100 where l.jobs.count < 2 { try await Task.sleep(for: .seconds(0.02)) }
        XCTAssertEqual(Set(l.jobs.map(\.job.notes)), ["from the Mac", "from the phone"])
        XCTAssertEqual(l.open?.job.notes, "from the phone")
        XCTAssertEqual(l.problem, "“1 A St” was also changed on another device. Both versions are in the list, so nothing is lost.")
    }

    // MARK: Another folder

    func testMovingToAnotherFolder() async throws {
        let l = await launch()
        job(l, "1 A St")
        job(l, "2 B St", "latest")
        await l.move(to: shared)
        XCTAssertNil(l.problem)
        XCTAssertFalse(l.isOwnFolder)
        XCTAssertEqual(names(shared), ["1 A St.cadencasa", "2 B St.cadencasa"])
        XCTAssertEqual(names(own), ["Moved"]) // so they can't be taken for the real ones
        XCTAssertEqual(names(own.appending(path: "Moved")).count, 2)
        let again = await launch()
        XCTAssertEqual(Set(again.jobs.map(\.job.address)), ["1 A St", "2 B St"])
        XCTAssertFalse(again.isOwnFolder)
    }

    /// Picked before the list was there: the jobs still come along.
    func testMovingRightAfterTheStart() async throws {
        var e = JobFolder.Entry(Job(address: "1 A St"))
        try JobFolder(own).save(&e)
        let l = JobLibrary(device: .mac, own: own, rescue: root.appending(path: "rescue"), defaults: defaults)
        await l.move(to: shared)
        XCTAssertEqual(names(shared), ["1 A St.cadencasa"])
        XCTAssertEqual(l.jobs.count, 1)
    }

    /// The old folder can't be written any more. What is only in the app goes along to the new one.
    func testMovingTakesWhatCouldNotBeSaved() async throws {
        let l = await launch()
        job(l, "1 A St")
        l.save()
        try lock(own, true)
        l.edit(l.openID!) { $0.notes = "not saved yet" }
        job(l, "2 B St")
        l.save()
        XCTAssertNotNil(l.problem)
        await l.move(to: shared)
        try lock(own, false)
        XCTAssertEqual(Set(l.jobs.map { $0.job.address + "|" + $0.job.notes }), ["1 A St|not saved yet", "2 B St|"])
        XCTAssertEqual(Set(try JobFolder(shared).load().jobs.map { $0.job.address + "|" + $0.job.notes }), ["1 A St|not saved yet", "2 B St|"])
        XCTAssertEqual(names(root.appending(path: "rescue")), [])
    }

    /// The jobs can't all get there: nothing changes, also not at the next start.
    func testAMoveThatFailsChangesNothing() async throws {
        let l = await launch()
        job(l, "1 A St")
        let full = root.appending(path: "Full", directoryHint: .isDirectory)
        try fm.createDirectory(at: full, withIntermediateDirectories: true)
        // the folder is there, but the job can't be written into it
        try lock(full, true)
        await l.move(to: full)
        XCTAssertNotNil(l.problem)
        XCTAssertTrue(l.isOwnFolder)
        XCTAssertEqual(l.jobs.map(\.job.address), ["1 A St"])
        XCTAssertEqual(names(own), ["1 A St.cadencasa"])
        let again = await launch()
        XCTAssertTrue(again.isOwnFolder)
        XCTAssertEqual(again.jobs.count, 1)
        try lock(full, false)
    }

    func testMovingSaysWhatStayedBehind() async throws {
        try fm.createDirectory(at: own, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: own.appending(path: "broken.cadencasa"))
        let l = await launch()
        job(l, "1 A St")
        await l.move(to: shared)
        XCTAssertEqual(l.problem, "Can’t read broken.cadencasa, so that stayed in the old folder.")
        XCTAssertEqual(names(own), ["Moved", "broken.cadencasa"])
    }

    /// The shared folder is not there at one start. The jobs made that day join the others when it is back.
    func testTheFolderIsAwayForADay() async throws {
        var l = await launch()
        job(l, "1 A St", "in the shared folder")
        await l.move(to: shared)
        l.close()
        let elsewhere = root.appending(path: "elsewhere.zip")
        try fm.copyItem(at: shared, to: elsewhere)
        try fm.removeItem(at: shared)

        l = await launch()
        XCTAssertTrue(l.isOwnFolder)
        XCTAssertEqual(l.jobs.count, 0) // not the old copy
        XCTAssertTrue(l.problem?.hasPrefix("The folder your jobs are kept in can’t be found right now") == true)
        job(l, "2 B St", "made that day")
        l.close()

        try fm.moveItem(at: elsewhere, to: shared)
        l = await launch()
        XCTAssertFalse(l.isOwnFolder)
        XCTAssertNil(l.problem)
        XCTAssertEqual(Set(l.jobs.map(\.job.notes)), ["in the shared folder", "made that day"])
        XCTAssertEqual(names(shared), ["1 A St.cadencasa", "2 B St.cadencasa"])
        XCTAssertEqual(names(own), ["Moved"])
        l = await launch()
        XCTAssertEqual(l.jobs.count, 2) // and only once
    }

    /// It is back while the app is running, with a job open.
    func testTheFolderComesBackWhileTheAppRuns() async throws {
        var l = await launch()
        job(l, "1 A St")
        await l.move(to: shared)
        l.close()
        let elsewhere = root.appending(path: "elsewhere.zip")
        try fm.copyItem(at: shared, to: elsewhere)
        try fm.removeItem(at: shared)
        l = await launch()
        job(l, "2 B St")
        box(l, 20, 20)
        try fm.moveItem(at: elsewhere, to: shared)
        await l.refresh()
        XCTAssertFalse(l.isOwnFolder)
        XCTAssertEqual(l.jobs.count, 2)
        XCTAssertEqual(l.open?.job.address, "2 B St")
        XCTAssertEqual(l.sketch?.s.doc.areas.count, 1)
        XCTAssertEqual(names(shared), ["1 A St.cadencasa", "2 B St.cadencasa"])
    }

    func testTheFolderIsRenamedWhileTheAppRuns() async throws {
        let l = await launch()
        job(l, "1 A St")
        await l.move(to: shared)
        l.open(l.jobs[0].id)
        let new = root.appending(path: "Appraisals", directoryHint: .isDirectory)
        try fm.moveItem(at: shared, to: new)
        l.edit(l.openID!) { $0.notes = "after" }
        await l.refresh()
        XCTAssertFalse(fm.fileExists(atPath: shared.path)) // no empty one in its place
        XCTAssertEqual(l.folderName, "Appraisals")
        XCTAssertEqual(try JobFolder(new).load().jobs.map(\.job.notes), ["after"])
        XCTAssertEqual(l.jobs.count, 1)
    }

    // MARK: When it can't be saved

    /// The disk is full and the app is closed. The work is there at the next start.
    func testWorkThatCouldNotBeSavedIsThereAtTheNextStart() async throws {
        var l = await launch()
        job(l, "1 A St", "before")
        l.save()
        try lock(own, true)
        l.edit(l.openID!) { $0.notes = "after" }
        l.close()
        XCTAssertTrue(l.isSafe)
        XCTAssertTrue(l.problem?.hasSuffix("A copy is kept on this iPhone, and it will be tried again.") == true, l.problem ?? "")
        l = await launch() // still full
        XCTAssertEqual(l.jobs.map(\.job.notes), ["after"])
        try lock(own, false)
        l = await launch()
        XCTAssertEqual(l.jobs.map(\.job.notes), ["after"])
        XCTAssertEqual(try JobFolder(own).load().jobs.map(\.job.notes), ["after"])
        XCTAssertEqual(names(root.appending(path: "rescue")), [])
        XCTAssertNil(l.problem)
    }

    /// The other device changed the job in the meantime: both stay.
    func testKeptWorkIsNotWrittenOverNewerWork() async throws {
        var l = await launch()
        job(l, "1 A St", "before")
        l.save()
        try lock(own, true)
        l.edit(l.openID!) { $0.notes = "kept here" }
        l.close()
        try lock(own, false)
        var there = try JobFolder(own).read(own.appending(path: "1 A St.cadencasa"))
        there.job.notes = "from the Mac"
        try JobFolder(own).save(&there)
        l = await launch()
        for _ in 0..<100 where l.jobs.count < 2 { try await Task.sleep(for: .seconds(0.02)) }
        XCTAssertEqual(Set(try JobFolder(own).load().jobs.map(\.job.notes)), ["kept here", "from the Mac"])
    }

    func testDeleting() async throws {
        let l = await launch()
        job(l, "Delete me \(UUID().uuidString)")
        l.close()
        let file = try XCTUnwrap(l.jobs[0].url)
        // not through the Trash of whoever runs this
        try fm.removeItem(at: file)
        l.delete(l.jobs[0].id)
        XCTAssertEqual(l.jobs.count, 0)
        await l.refresh()
        XCTAssertEqual(l.jobs.count, 0)
    }

    /// The file can't be moved to the Trash: the job stays in the list, and what was typed last is kept and saved later, not taken for saved.
    func testADeleteThatFailsLosesNothing() async throws {
        var l = await launch()
        job(l, "1 A St", "before")
        l.save()
        l.edit(l.openID!) { $0.notes = "after" }
        try lock(own, true)
        l.delete(l.jobs[0].id)
        XCTAssertEqual(l.jobs.map(\.job.notes), ["after"])
        XCTAssertTrue(l.problem?.hasPrefix("“1 A St” couldn’t be deleted: ") == true, l.problem ?? "")
        XCTAssertTrue(l.problem?.hasSuffix("A copy is kept on this iPhone, and it will be tried again.") == true, l.problem ?? "")
        XCTAssertTrue(l.isSafe)
        XCTAssertEqual(names(root.appending(path: "rescue")).count, 1)
        l = await launch() // still can't be written
        XCTAssertEqual(l.jobs.map(\.job.notes), ["after"])
        try lock(own, false)
        l.save()
        XCTAssertEqual(try JobFolder(own).load().jobs.map(\.job.notes), ["after"])
        XCTAssertEqual(names(root.appending(path: "rescue")), [])
    }
}
