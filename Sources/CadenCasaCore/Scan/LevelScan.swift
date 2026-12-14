import Foundation

// One floor, scanned room by room with the iPhone. Feet. The scanner only sees the inside faces of the walls; the outside
// walls are added afterwards. Nothing here knows Apple's scanner, so all of it can be tested with made-up rooms.

public enum HomeKind: String, Codable, Hashable, Sendable, CaseIterable {
    case detached, townhome, condo

    public var title: String {
        switch self {
        case .detached: "Detached"
        case .townhome: "Townhome"
        case .condo: "Condo unit"
        }
    }

    public var explains: String {
        switch self {
        case .detached: "Every outside wall gets its full thickness."
        case .townhome: "Outside walls get their full thickness. A wall shared with a neighbor gets half."
        case .condo: "Measured to the inside of the walls. No wall is added."
        }
    }
}

/// How much of an outside wall lies between the scan and the sketch (ANSI-VERIFY #13 and #14).
public enum WallAdded: String, Codable, Hashable, Sendable, CaseIterable {
    case full, half, none

    public var title: String { rawValue.capitalized }

    /// In feet, for a wall this many inches thick.
    public func feet(_ inches: Double) -> Double {
        switch self {
        case .full: inches / 12
        case .half: inches / 24
        case .none: 0
        }
    }
}

/// Outside walls as they are usually built. Placeholders until Caden gives the real ones; any taped number can be typed.
public enum WallPreset {
    public static let all: [(inches: Double, name: String)] = [(5.5, "2×4, stucco"), (7.5, "2×6, stucco"), (9.5, "Block, stucco")]
    public static func isPreset(_ inches: Double) -> Bool { all.contains { $0.inches == inches } }
    /// 5.5″
    public static func text(_ inches: Double) -> String { SketchFormat.plain(SketchGeometry.round0(inches * 100) / 100) + "″" }
}

/// What the scanner recognized in a room.
public enum Sighting: String, Codable, Hashable, Sendable, CaseIterable {
    case bed, toilet, tub, sink, stove, refrigerator, dishwasher, washer, sofa, tv, table, chair, fireplace, stairs, storage
}

public struct ScannedRoom: Codable, Hashable, Sendable, Identifiable {
    public enum Low: String, Codable, Hashable, Sendable { case nonstandard, finished }

    public var id: UUID
    /// The inside faces, corner by corner, as the scanner saw them: turned any way and a little crooked.
    public var outline: [SketchPoint]
    /// The highest wall, and the lowest one when it is clearly lower (a sloped ceiling, or a part that is dropped).
    public var ceiling: Double
    public var lowest: Double?
    public var saw: Set<Sighting>
    /// The scanner's own word for the room, when it had one ("Bedroom").
    public var called: String?
    /// The label it gets. Empty until Caden picks or confirms one.
    public var kind: String
    /// Caden's answer about a ceiling under 7 ft.
    public var low: Low?
    /// The longest stretch of the outline without a wall behind it, when it is more than a doorway.
    public var unseen: Double?
    /// False when the scanner saw the top of no wall here: the ceiling was not scanned, and `ceiling` is only how far up it
    /// looked. Nil when it was, and in scans from before this was kept.
    public var ceilingSeen: Bool?

    public static let garage = "Garage", noLabel = "No label"

    public init(id: UUID = UUID(), outline: [SketchPoint], ceiling: Double, lowest: Double? = nil, saw: Set<Sighting> = [], called: String? = nil,
                kind: String = "", low: Low? = nil) {
        self.id = id
        self.outline = outline
        self.ceiling = ceiling
        self.lowest = lowest
        self.saw = saw
        self.called = called
        self.kind = kind
        self.low = low
    }

    public var isGarage: Bool { kind == Self.garage }
    /// Square feet inside the walls.
    public var squareFeet: Double { abs(SketchGeometry.signedArea(outline)) }

    /// Some of the ceiling is under 7 ft, so someone has to say how the room counts. A garage is not living area anyway.
    public var asksAboutCeiling: Bool { isLow && !isGarage }
    /// A ceiling that was not scanned is not a low one: nothing was measured there.
    public var isLow: Bool { ceilingSeen != false && ScanMath.isUnderSeven(lowest ?? ceiling) }
}

/// A space nobody scanned, and what Caden said it is.
public struct GapAnswer: Codable, Hashable, Sendable {
    public enum Answer: String, Codable, Hashable, Sendable, CaseIterable {
        case stairs, closet, open, outside

        public var title: String {
            switch self {
            case .stairs: "Stairs down"
            case .closet: "Closet or wall"
            case .open: "Open to below"
            case .outside: "Outside"
            }
        }

        public var said: String {
            switch self {
            case .stairs: "Stairs down: counted on this level"
            case .closet: "Closet or wall: counted"
            case .open: "Open to below: left out"
            case .outside: "Outside: left out"
            }
        }
    }

    /// A spot inside that space, where the scanner put it.
    public var spot: SketchPoint
    public var answer: Answer
    /// How many square feet the space had. An answer is not about a space that got much bigger since, when a room next to it
    /// was taken away. Nil for answers from before this was kept: those were only about narrow spaces.
    public var size: Double?

    public init(spot: SketchPoint, answer: Answer, size: Double? = nil) {
        self.spot = spot
        self.answer = answer
        self.size = size
    }
}

/// An outside wall with a neighbor behind it: a spot on it, and the way it looks out.
public struct SharedWall: Codable, Hashable, Sendable {
    public var spot: SketchPoint
    public var outX: Double, outY: Double

    public init(spot: SketchPoint, outX: Double, outY: Double) {
        self.spot = spot
        self.outX = outX
        self.outY = outY
    }
}

/// A room that was just measured and has no label yet.
public struct UnnamedRoom: Codable, Hashable, Sendable {
    public var room: ScannedRoom
    /// The saved room it takes the place of, when that one was scanned again.
    public var replaces: UUID?

    public init(room: ScannedRoom, replaces: UUID? = nil) {
        self.room = room
        self.replaces = replaces
    }
}

/// The scan of one floor while it is being made. It is saved with the job after every room, and it is in no total until it
/// is put in the sketch.
public struct LevelScan: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var level: Int
    public var home: HomeKind
    /// Thickness of the outside walls in inches. Not used for a condo unit.
    public var wall: Double
    public var rooms: [ScannedRoom]
    public var answers: [GapAnswer]
    public var shared: [SharedWall]
    /// Waits for its label. It is kept here so it isn't lost when the app is closed on that page.
    public var unnamed: UnnamedRoom?

    public init(id: UUID = UUID(), level: Int, home: HomeKind, wall: Double, rooms: [ScannedRoom] = [], answers: [GapAnswer] = [],
                shared: [SharedWall] = []) {
        self.id = id
        self.level = level
        self.home = home
        self.wall = wall
        self.rooms = rooms
        self.answers = answers
        self.shared = shared
    }

    /// "3 rooms"
    public var roomCount: String { Self.count(rooms.count) }
    public static func count(_ n: Int) -> String { "\(n) " + (n == 1 ? "room" : "rooms") }
}

/// What a scanned area remembers about its scan.
public struct AreaScan: Codable, Hashable, Sendable {
    public var home: HomeKind
    public var wall: Double
    public var rooms: Int

    public init(home: HomeKind, wall: Double, rooms: Int) {
        self.home = home
        self.wall = wall
        self.rooms = rooms
    }

    /// "Scanned, 5.5″ walls"
    public var title: String { home == .condo ? "Scanned, no wall added" : "Scanned, \(WallPreset.text(wall)) walls" }
}

/// What a scanned wall remembers, so its thickness can be changed later exactly as if it had been scanned that way.
public struct ScannedWall: Codable, Hashable, Sendable {
    public var added: WallAdded
    /// From the inside face out to this wall, at its first and at its second corner. The two only differ on an angled wall,
    /// because its corners were rounded.
    public var face: Double, faceEnd: Double
    /// The length the scan gives, outside corner to outside corner.
    public var length: Double?
    /// The length that was taped, when it was used.
    public var taped: Double?

    public init(added: WallAdded, face: Double, faceEnd: Double, length: Double?, taped: Double? = nil) {
        self.added = added
        self.face = face
        self.faceEnd = faceEnd
        self.length = length
        self.taped = taped
    }
}

// MARK: A name to start from

extension ScannedRoom {
    public struct Guess: Hashable, Sendable {
        /// Empty when nothing in the room says what it is.
        public var kind: String
        public var why: String
        /// Other names worth offering first.
        public var also: [String]
    }

    /// Worked out from what the scanner saw. It is only a suggestion until Next or Done confirms it.
    public var guess: Guess {
        func saw(_ words: [(Sighting, String)]) -> String {
            let seen = words.filter { self.saw.contains($0.0) }.map(\.1)
            return "It saw " + (seen.count > 1 ? seen.dropLast().joined(separator: ", ") + " and " + seen.last! : seen.first ?? "") + "."
        }
        if self.saw.contains(.toilet) {
            return self.saw.contains(.tub) ? Guess(kind: "Full Bath", why: "It saw a toilet and a tub.", also: ["Half Bath", "Laundry"])
                : Guess(kind: "Half Bath", why: "It saw a toilet and no tub.", also: ["Full Bath", "Laundry"])
        }
        if self.saw.contains(.stove) || self.saw.contains(.refrigerator) {
            return Guess(kind: "Kitchen", why: saw([(.stove, "a stove"), (.refrigerator, "a refrigerator")]), also: ["Dining Room", "Laundry"])
        }
        if self.saw.contains(.bed) { return Guess(kind: "Bedroom", why: "It saw a bed.", also: ["Bonus Room", "Office"]) }
        if self.saw.contains(.washer) { return Guess(kind: "Laundry", why: "It saw a washer or a dryer.", also: ["Pantry", "Hall"]) }
        if self.saw.contains(.sofa) {
            return Guess(kind: "Living Room", why: saw([(.sofa, "a sofa"), (.tv, "a TV")]), also: ["Family Room", "Loft", "Den"])
        }
        if let called, Sketcher.labelKinds.contains(called) {
            return Guess(kind: called, why: "The scanner takes it for this.", also: ["Bedroom", "Living Room", "Office"].filter { $0 != called })
        }
        if squareFeet < 45 { return Guess(kind: "Closet", why: self.saw.isEmpty ? "It is small and empty." : "It is small.", also: ["Laundry", "Pantry", "Hall"]) }
        return Guess(kind: "", why: "Nothing in here says what it is.",
                     also: squareFeet > 150 ? ["Bedroom", "Bonus Room", "Family Room", Self.garage] : ["Bedroom", "Office", "Bonus Room", "Den"])
    }

    /// The names to pick from: a few, or all of them. "No label" is always the last one.
    public func labelChoices(all: Bool, own: [String], picked: String) -> [String] {
        let g = guess
        var few = ([g.kind] + g.also).filter { !$0.isEmpty }
        if !picked.isEmpty, picked != Self.noLabel, !few.contains(picked) { few.insert(picked, at: 0) }
        var seen = Set<String>()
        return ((all ? own + few + Sketcher.labelKinds + [Self.garage] : few) + [Self.noLabel]).filter { seen.insert($0).inserted }
    }
}
