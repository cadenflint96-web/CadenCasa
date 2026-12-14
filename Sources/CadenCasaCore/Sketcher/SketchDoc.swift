import Foundation

// What the sketcher saves. Feet, x to the right, y up. Taped lengths are exterior, so nothing is ever added to them.

/// A corner. `hidden` and `scanned` belong to the wall that starts here: its measurement is not printed; it came from a scan.
public struct SketchPoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var hidden: Bool
    public var scanned: ScannedWall?

    public init(_ x: Double, _ y: Double, hidden: Bool = false) {
        self.x = x
        self.y = y
        self.hidden = hidden
    }

    /// The same corner, with everything its wall remembers, in another spot.
    func at(_ x: Double, _ y: Double) -> SketchPoint {
        var p = self
        p.x = x
        p.y = y
        return p
    }

    private enum CodingKeys: String, CodingKey { case x, y, hidden, scanned }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        x = try c.decode(Double.self, forKey: .x)
        y = try c.decode(Double.self, forKey: .y)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        scanned = try c.decodeIfPresent(ScannedWall.self, forKey: .scanned)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(x, forKey: .x)
        try c.encode(y, forKey: .y)
        if hidden { try c.encode(true, forKey: .hidden) }
        try c.encodeIfPresent(scanned, forKey: .scanned)
    }
}

/// "Where it is" in the question "What is this area?" (the UAD 3.6 scopes).
public enum SketchScope: String, Codable, Hashable, Sendable, CaseIterable {
    case above, below, porch, garage, outbuilding, misc

    public var title: String {
        switch self {
        case .above: "Above Grade"
        case .below: "Below Grade"
        case .porch: "Porch / Patio"
        case .garage: "Garage / Carport"
        case .outbuilding: "Outbuilding"
        case .misc: "Misc"
        }
    }

    /// Above and below grade are asked for a level and a finish; the others for a kind.
    public var isGraded: Bool { self == .above || self == .below }

    /// The full UAD 3.6 lists, as Aivre shows them.
    public var kinds: [String] {
        switch self {
        case .above, .below: []
        case .garage: ["Garage", "Carport"]
        case .porch: ["Balcony", "Deck", "Gazebo", "Stoop", "Open Porch", "Open Patio", "Covered Porch", "Covered Patio",
                      "Screened Porch", "Screened Patio", "Enclosed Porch", "Enclosed Patio", "3 Season Room", "Patio", "Porch", "Portico"]
        case .outbuilding: ["ADU/Garage", "Barn", "Boathouse", "Bunkhouse", "Enclosed Kennel", "Greenhouse", "Guest House",
                            "Indoor Riding Arena", "Manufactured Home", "Office", "Pool House", "Shed", "Silo", "Stable",
                            "Standalone ADU", "Studio", "Workshop", SketchKind.other]
        case .misc: ["Storage", SketchKind.openToBelow, SketchKind.nonCalculated, "Undefined Area", "Inground Pool"]
        }
    }
}

public enum SketchKind {
    public static let other = "Other (Describe)"
    public static let openToBelow = "Open to Below"
    public static let nonCalculated = "Non Calculated Area"
}

public enum SketchFinish: String, Codable, Hashable, Sendable, CaseIterable {
    case finished, unfinished, nonstandard

    public var title: String {
        switch self {
        case .finished: "Finished"
        case .unfinished: "Unfinished"
        case .nonstandard: "Finished (Nonstandard)"
        }
    }
}

/// One closed area. Until Caden answers "What is this area?" it has no scope and is in no total.
public struct SketchArea: Codable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var layer: String
    public var points: [SketchPoint]
    public var scope: SketchScope?
    public var finish: SketchFinish?
    public var level: Int?
    public var kind: String
    public var name: String
    /// A cut left this area in two parts before it had a type: answering for `twin` answers for this one too.
    public var twin: Int?
    /// Set when the outline came from a scan. Nil when it was drawn.
    public var scan: AreaScan?

    public init(id: Int, layer: String, points: [SketchPoint], scope: SketchScope? = nil, finish: SketchFinish? = nil,
                level: Int? = nil, kind: String = "", name: String = SketchArea.untyped, twin: Int? = nil, scan: AreaScan? = nil) {
        self.id = id
        self.layer = layer
        self.points = points
        self.scope = scope
        self.finish = finish
        self.level = level
        self.kind = kind
        self.name = name
        self.twin = twin
        self.scan = scan
    }

    public static let untyped = "No type yet"

    /// Above grade and finished. Everything else has its own line.
    public var isGLA: Bool { scope == .above && finish == .finished }

    /// Square feet inside the outline, before anything that lies inside it is taken out.
    public var size: Double { abs(SketchGeometry.signedArea(points)) }
}

/// An outline that is being drawn. `points.last` is the pen. One point means: nothing drawn yet, the pen rests here.
public struct SketchChain: Codable, Hashable, Sendable {
    public var points: [SketchPoint]
    /// The area this outline was opened from (a wall got a new length). Closing it makes it that area again.
    public var reopened: SketchArea?

    public init(_ points: [SketchPoint], reopened: SketchArea? = nil) {
        self.points = points
        self.reopened = reopened
    }

    public var isOpen: Bool { points.count >= 2 }
}

/// One floor. Every floor is a sheet of its own, over the same spot.
public struct SketchLayer: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var level: Int
    public var chain: SketchChain
    /// Outlines left open when the pen went somewhere else. Never thrown away.
    public var parked: [SketchChain]

    public init(id: String, name: String, level: Int, chain: SketchChain = SketchChain([SketchPoint(0, 0)]), parked: [SketchChain] = []) {
        self.id = id
        self.name = name
        self.level = level
        self.chain = chain
        self.parked = parked
    }
}

public struct SketchLabel: Codable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var layer: String
    public var kind: String
    public var x: Double
    public var y: Double
    /// Caden's own words: never numbered.
    public var own: Bool

    public init(id: Int, layer: String, kind: String, x: Double, y: Double, own: Bool = false) {
        self.id = id
        self.layer = layer
        self.kind = kind
        self.x = x
        self.y = y
        self.own = own
    }

    public var point: SketchPoint { SketchPoint(x, y) }
}

/// A wall was moved away from a neighbour. Remembers which neighbour (`stay`), which of its walls (`wall`), and the area
/// that changed (`from`). How wide the gap is gets worked out fresh every time, so closing it takes the warning away.
public struct SketchGapNote: Codable, Hashable, Sendable {
    public var stay: Int
    public var wall: Int
    public var from: Int

    public init(stay: Int, wall: Int, from: Int) {
        self.stay = stay
        self.wall = wall
        self.from = from
    }
}

public struct SketchDoc: Codable, Hashable, Sendable {
    public var nextID: Int
    public var layerIndex: Int
    public var layers: [SketchLayer]
    public var areas: [SketchArea]
    public var labels: [SketchLabel]
    public var gapNotes: [SketchGapNote]
    /// A scan that is not in the sketch yet. It is in no total.
    public var scan: LevelScan?
    /// What was answered for the last scan of this job: the next one starts from it.
    public var home: HomeKind?
    public var wall: Double?

    public init(nextID: Int = 100, layerIndex: Int = 0, layers: [SketchLayer] = [SketchLayer(id: "L1", name: "Level 1", level: 1)],
                areas: [SketchArea] = [], labels: [SketchLabel] = [], gapNotes: [SketchGapNote] = []) {
        self.nextID = nextID
        self.layerIndex = layerIndex
        self.layers = layers
        self.areas = areas
        self.labels = labels
        self.gapNotes = gapNotes
    }

    private enum CodingKeys: String, CodingKey { case nextID, layerIndex, layers, areas, labels, gapNotes, scan, home, wall }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layers = try c.decode([SketchLayer].self, forKey: .layers)
        areas = try c.decode([SketchArea].self, forKey: .areas)
        labels = try c.decodeIfPresent([SketchLabel].self, forKey: .labels) ?? []
        gapNotes = try c.decodeIfPresent([SketchGapNote].self, forKey: .gapNotes) ?? []
        // A file edited by hand must not be able to crash the app.
        guard !layers.isEmpty, layers.allSatisfy({ !$0.chain.points.isEmpty && $0.parked.allSatisfy { !$0.points.isEmpty } }),
              areas.allSatisfy({ a in a.points.count >= 3 && a.points.allSatisfy { $0.x.isFinite && $0.y.isFinite } }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "The sketch has no level or an empty outline."))
        }
        scan = try c.decodeIfPresent(LevelScan.self, forKey: .scan)
        home = try c.decodeIfPresent(HomeKind.self, forKey: .home)
        wall = try c.decodeIfPresent(Double.self, forKey: .wall)
        // Two areas with one number, or an area on a floor that isn't there, would let the totals and the page disagree without
        // a word. And a number near the largest there is would stop the app the moment the next one is counted up.
        let floors = Set(layers.map(\.id)), ids = areas.map(\.id) + labels.map(\.id), top = ids.max() ?? 0
        let next = try c.decodeIfPresent(Int.self, forKey: .nextID) ?? 100
        guard floors.count == layers.count, Set(ids).count == ids.count, top < Int.max / 2, next < Int.max / 2,
              areas.allSatisfy({ floors.contains($0.layer) }), labels.allSatisfy({ floors.contains($0.layer) }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "The sketch has a number twice, a number too large or an area on a level that isn't there."))
        }
        nextID = max(next, top + 1)
        layerIndex = min(max(try c.decodeIfPresent(Int.self, forKey: .layerIndex) ?? 0, 0), layers.count - 1)
    }

    // MARK: Looking things up

    public var layer: SketchLayer {
        get { layers[layerIndex] }
        set { layers[layerIndex] = newValue }
    }

    public var pen: SketchPoint { layer.chain.points[layer.chain.points.count - 1] }

    public func area(_ id: Int?) -> SketchArea? { id.flatMap { k in areas.first { $0.id == k } } }

    public func index(of id: Int) -> Int? { areas.firstIndex { $0.id == id } }

    /// The areas on one floor (the one being worked on, unless another is named).
    public func onLayer(_ id: String? = nil) -> [SketchArea] {
        let k = id ?? layer.id
        return areas.filter { $0.layer == k }
    }

    /// True once anything was drawn, closed or not.
    public var isStarted: Bool { !areas.isEmpty || layers.contains { $0.chain.isOpen || !$0.parked.isEmpty } }

    mutating func newID() -> Int {
        defer { nextID += 1 }
        return nextID
    }
}
