import Foundation

/// "Check the level": everything the app can't know by itself about a scan, and what the floor comes to so far.
public struct ScanCheck: Sendable {
    public enum Action: Hashable, Sendable {
        /// Scan the space that was missed.
        case scan(gap: Int)
        case answer(gap: Int, GapAnswer.Answer)
        case ceiling(room: Int, ScannedRoom.Low)
        /// Ask again.
        case takeBack(answer: Int)
        case takeBackCeiling(room: Int)
    }

    public struct Card: Identifiable, Sendable {
        public var title: String, detail: String
        public var picks: [(title: String, action: Action)]
        public var id: String { title + detail }
    }

    public struct Said: Identifiable, Sendable {
        public var title: String, undo: Action
        public var id: String { "\(undo)" }
    }

    public var scan: LevelScan
    public var shape: ScanShape
    /// What each room will be called.
    public var names: [String]
    public var cards: [Card] = []
    public var said: [Said] = []
    /// Rooms that don't touch the rest. They are never left out: each group becomes an area of its own.
    public var apart: [String] = []
    /// Rooms that lie on top of each other, one line for each two.
    public var overlaps: [String] = []
    /// Rooms with a stretch of outline that was not measured, one line for each.
    public var unseen: [String] = []
    /// Rooms whose ceiling was not scanned, in one sentence. Empty when every ceiling was.
    public var noCeiling = ""
    /// What is still missing before it can go in the sketch.
    public var needs: [String] = []
    public var squareFeet: Double
    public var squareFeetNote: String
    public var sharedWalls: Int

    /// Nil while no room has been scanned.
    public init?(_ doc: SketchDoc, own: [String]) {
        guard let scan = doc.scan, let shape = ScanShape(scan) else { return nil }
        self.scan = scan
        self.shape = shape
        names = doc.scanNames(own: own)
        let names = names
        func name(_ i: Int) -> String { names[i] == ScannedRoom.noLabel ? "A room" : names[i] }
        func beside(_ i: Int) -> String { names[i] == ScannedRoom.noLabel ? "a room" : names[i] }
        typealias F = SketchFormat

        for (i, g) in shape.open.enumerated() {
            let near = g.beside.prefix(2).map(beside).joined(separator: " and ")
            if g.isWide {
                // what is open to below can only be upstairs
                cards.append(Card(title: "Nothing scanned here",
                                  detail: "About \(F.length(g.width)) × \(F.length(g.height))" + (near.isEmpty ? "" : ", next to " + near) + ". Outside, or a room you missed?",
                                  picks: [("Scan it now", .scan(gap: i)), ("Outside", .answer(gap: i, .outside))] + (scan.level > 1 ? [("Open to below", .answer(gap: i, .open))] : [])))
                continue
            }
            let answers = GapAnswer.Answer.allCases.filter { $0 != .outside || g.isAtEdge }
            cards.append(Card(title: "A space nobody scanned",
                              detail: "About \(F.length(g.width)) × \(F.length(g.height))" + (near.isEmpty ? "" : ", next to " + near) + ". What is it?",
                              picks: [("Scan it now", .scan(gap: i))] + answers.map { ($0.title, .answer(gap: i, $0)) }))
        }
        for (i, r) in scan.rooms.enumerated() where r.asksAboutCeiling && r.low == nil {
            let flat = r.lowest == nil || ScanMath.tenth(r.lowest!) == ScanMath.tenth(r.ceiling)
            cards.append(Card(title: flat ? "\(name(i)) has a \(ScanMath.height(r.lowest ?? r.ceiling)) ceiling" : "\(name(i)) has a ceiling from \(ScanMath.height(r.lowest!)) to \(ScanMath.height(r.ceiling))",
                              detail: flat ? "Finished area needs 7′. A beam, a duct or a half wall can also read low."
                                  : "Finished area needs 7′, and a sloped ceiling has its own rule. A beam, a duct or a half wall can also read low.",
                              picks: [("Nonstandard", .ceiling(room: i, .nonstandard)), ("Count it as finished", .ceiling(room: i, .finished))]))
        }
        let open = cards.count
        if open > 0 { needs.append(open == 1 ? "1 answer" : "\(open) answers") }

        sharedWalls = shape.parts.flatMap(\.walls).filter { $0.added == .half }.count
        if scan.home == .townhome, sharedWalls == 0 { needs.append("the shared walls") }

        said = shape.answered.map { Said(title: $0.answer.said, undo: .takeBack(answer: $0.number)) }
        for (i, r) in scan.rooms.enumerated() where r.asksAboutCeiling {
            if let low = r.low { said.append(Said(title: "\(name(i)), \(ScanMath.height(r.lowest ?? r.ceiling)) ceiling: \(low.rawValue)", undo: .takeBackCeiling(room: i))) }
        }
        apart = shape.parts.dropFirst().map { p in
            let who = p.rooms.map(name)
            return who.isEmpty ? "A part" : who.count == 1 ? who[0] : who.dropLast().joined(separator: ", ") + " and " + who.last!
        }
        overlaps = shape.overlaps.map { o in
            let who = [o.a, o.b].map { names[$0] }
            return (who.contains(ScannedRoom.noLabel) ? "Two rooms overlap" : "\(who[0]) and \(who[1]) overlap") + " by \(F.area(o.squareFeet)) sq ft"
        }
        unseen = scan.rooms.enumerated().compactMap { i, r in r.unseen.map { "\(name(i)): \(F.length($0)) without a wall" } }
        let unchecked = scan.rooms.indices.filter { scan.rooms[$0].ceilingSeen == false && !scan.rooms[$0].isGarage }.map(beside)
        if !unchecked.isEmpty {
            let who = unchecked.count == scan.rooms.count && unchecked.count > 1 ? "any room" : unchecked.count == 1 ? unchecked[0] : unchecked.dropLast().joined(separator: ", ") + " and " + unchecked.last!
            noCeiling = "Ceiling not scanned in \(who): the height was not checked there."
        }
        squareFeet = shape.squareFeet(scan)
        squareFeetNote = (needs.isEmpty ? "" : "so far, ")
            + (scan.rooms.contains(where: \.isGarage) ? "without the garage" : scan.home == .condo ? "measured inside" : "walls included")
    }

    public var title: String { "Level \(scan.level)" }
    public var subtitle: String { "\(scan.roomCount) scanned" }
    public var stillNeeded: String { needs.isEmpty ? "" : "Still needed: " + needs.joined(separator: " and ") }
    public var walls: String { scan.home == .condo ? "Measured inside, no wall added" : "\(WallPreset.text(scan.wall)) outside walls" }

    public var sharedTitle: String {
        sharedWalls == 0 ? "Tap the walls you share with a neighbor."
            : "\(sharedWalls) shared \(sharedWalls == 1 ? "wall" : "walls"). Each gets half: \(WallPreset.text(scan.wall / 2))."
    }
    public var sharedDetail: String { sharedWalls == 0 ? "On the plan above. They get half the thickness." : "Tap a wall on the plan to change it." }
}
