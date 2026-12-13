import Foundation

/// The areas, the totals and everything that needs a look. One set of numbers for the sketch, the job page and the PDF.
public struct SketchReport: Sendable {
    /// The first seven are the lines UAD 3.6 asks for: above and below grade, each finished, nonstandard and unfinished, and
    /// what is finished but stands apart from the house.
    public enum Group: String, CaseIterable, Sendable {
        case living, apart, aboveNonstandard, aboveUnfinished, below, belowNonstandard, belowUnfinished, other, cutOut

        public var title: String {
            switch self {
            case .living: "Living area (GLA)"
            case .apart: "Apart from the house"
            case .aboveNonstandard: "Above grade, nonstandard"
            case .aboveUnfinished: "Above grade, unfinished"
            case .below: "Below grade, finished"
            case .belowNonstandard: "Below grade, nonstandard"
            case .belowUnfinished: "Below grade, unfinished"
            case .other: "Not living area"
            case .cutOut: "Cut out, not floor area"
            }
        }

        public var note: String {
            switch self {
            case .living: "Above grade and finished"
            case .apart, .aboveNonstandard, .aboveUnfinished: "Not in the GLA"
            case .below, .belowNonstandard, .belowUnfinished: "Never part of GLA"
            default: ""
            }
        }
    }

    public struct Row: Identifiable, Sendable {
        public var area: SketchArea
        /// The floor it is on, and what it is when the name does not say so.
        public var detail: String
        public var squareFeet: Double
        public var id: Int { area.id }
    }

    public struct Part: Identifiable, Sendable {
        public var group: Group
        public var rows: [Row]
        public var total: Double { rows.reduce(0) { $0 + $1.squareFeet } }
        public var id: Group { group }
    }

    /// Where a warning takes you.
    public enum Target: Hashable, Sendable { case askType(Int), area(Int), openOutline(layer: Int), scan }

    public struct Warning: Identifiable, Hashable, Sendable {
        public var title: String, detail: String, target: Target
        public var button: String {
            switch target {
            case .askType: "Pick type"
            case .scan: "Carry on"
            case .area, .openOutline: "Show"
            }
        }
        public var id: String { title + detail + "\(target)" }
    }

    public var relations: SketchRelations
    public var gaps: [SketchGap]
    public var gla: Double
    /// Living area always, the other groups only when something is in them.
    public var parts: [Part]
    /// The areas that make up the GLA.
    public var livingIDs: Set<Int>
    /// Bedrooms and baths in the GLA, and every other place that has some.
    public var rooms: Rooms
    public var otherRooms: [Rooms]
    private var hasLabels: Bool
    public var warnings: [Warning]

    public init(_ doc: SketchDoc) {
        let rel = doc.relations(), gaps = doc.gaps(), strays = doc.strays()
        relations = rel
        self.gaps = gaps
        let floors = Dictionary(doc.layers.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func row(_ a: SketchArea) -> Row {
            let what = a.scope?.isGraded == true ? a.finish?.title ?? "" : a.kind
            return Row(area: a, detail: (floors[a.layer] ?? "") + (what.isEmpty || what == a.name ? "" : " · " + what) + (a.scan == nil ? "" : " · scanned"), squareFeet: rel.net[a.id] ?? 0)
        }
        parts = Group.allCases.map { g in Part(group: g, rows: doc.areas.filter { Self.group(of: $0, strays) == g }.map(row)) }
            .filter { !$0.rows.isEmpty || $0.group == .living }
        gla = parts.first { $0.group == .living }?.total ?? 0
        livingIDs = Set(parts.first { $0.group == .living }?.rows.map(\.id) ?? [])
        (rooms, otherRooms) = Self.countRooms(doc, strays)
        hasLabels = !doc.labels.isEmpty

        let names = Dictionary(doc.areas.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func name(_ id: Int) -> String { names[id] ?? "" }
        func sq(_ v: Double) -> String { SketchFormat.area(v) + " sq ft" }
        var list = doc.areas.filter { $0.scope == nil }.map {
            Warning(title: "One area has no type yet: " + sq(rel.net[$0.id] ?? 0), detail: "It is not in any total below.", target: .askType($0.id))
        }
        list += doc.areas.filter { strays.apart.contains($0.id) }.map {
            Warning(title: "A building stands apart from the house: " + sq(rel.net[$0.id] ?? 0),
                    detail: "\($0.name) is marked as living area, but it is not in the GLA. A building of its own is an outbuilding: pick that type. If it is part of the house, move it to where it belongs.",
                    target: .askType($0.id))
        }
        list += doc.areas.filter { strays.behind.contains($0.id) }.map {
            Warning(title: "\($0.name) touches no other finished area",
                    detail: "It counts as GLA now. Finished area that is only reached through a garage or an unfinished part is nonstandard, and not GLA.",
                    target: .askType($0.id))
        }
        list += doc.layers.compactMap { l in
            let here = doc.onLayer(l.id)
            guard here.contains(where: { $0.scope == .above }), let low = here.first(where: { $0.scope == .below }) else { return nil }
            return Warning(title: "\(l.name) has areas above and below grade",
                           detail: "A floor that is partly below grade counts as below grade, all of it. If these are two floors, put each on its own level.", target: .area(low.id))
        }
        list += rel.parts.map {
            Warning(title: "\(name($0.id)) is partly inside \(name($0.over))",
                    detail: "\(SketchFormat.area($0.squareFeet)) of its \(sq($0.of)) lie over it. That part is taken out of \(name($0.over)). Check the walls.",
                    target: .area($0.id))
        }
        list += gaps.map {
            Warning(title: "\(SketchFormat.length($0.distance)) gap between \(name($0.from)) and \(name($0.stay))",
                    detail: "A wall of \(name($0.from)) moved and \(name($0.stay)) stayed where it was. The gap runs along \(SketchFormat.length($0.along)). Check the walls.",
                    target: .area($0.id))
        }
        list += rel.crossed.map {
            Warning(title: "\(name($0)) crosses over itself", detail: "Its square feet can’t be trusted until the walls are fixed.", target: .area($0))
        }
        list += doc.areas.filter { $0.scope != nil && rel.covered.contains($0.id) }.map {
            Warning(title: "Nothing is left of \($0.name)", detail: "Other areas lie over all of its \(sq($0.size)), so it counts for nothing. Check the walls.", target: .area($0.id))
        }
        list += doc.openOutlines.map {
            Warning(title: "An outline on \($0.name) isn’t closed", detail: "It is not in any total until it closes.", target: .openOutline(layer: $0.layerIndex))
        }
        if let s = doc.scan {
            list.append(Warning(title: "The scan of Level \(s.level) isn’t finished", detail: "\(s.roomCount) saved\(s.unnamed == nil ? "" : ", one more needs a label"). It is in no total yet.", target: .scan))
        }
        warnings = list
    }

    static func group(of a: SketchArea, _ strays: SketchDoc.Strays) -> Group? {
        switch (a.scope, a.finish) {
        case (nil, _): nil
        case (.above, .finished): strays.apart.contains(a.id) ? .apart : .living
        case (.above, .nonstandard): .aboveNonstandard
        case (.above, _): .aboveUnfinished
        case (.below, .finished): .below
        case (.below, .nonstandard): .belowNonstandard
        case (.below, _): .belowUnfinished
        case (.misc, _): a.kind == SketchKind.openToBelow || a.kind == SketchKind.nonCalculated ? .cutOut : .other
        default: .other
        }
    }

    // MARK: Rooms

    /// Bedrooms and baths in one place.
    public struct Rooms: Hashable, Sendable {
        public var place: String
        public var bedrooms = 0, full = 0, half = 0

        mutating func add(_ kind: String) {
            switch kind {
            case "Bedroom": bedrooms += 1
            case "Full Bath": full += 1
            case "Half Bath": half += 1
            default: break
            }
        }

        var isEmpty: Bool { bedrooms + full + half == 0 }
        /// "4 bedrooms · 2.1 baths"
        public var text: String { "\(bedrooms) \(bedrooms == 1 ? "bedroom" : "bedrooms") · \(full).\(half) baths" }
        public var short: String { "\(bedrooms) bed · \(full).\(half) bath" }
    }

    /// Only rooms in the GLA are counted. The others are listed by where they are, so none goes missing (ANSI-VERIFY #15).
    private static func countRooms(_ doc: SketchDoc, _ strays: SketchDoc.Strays) -> (Rooms, [Rooms]) {
        var living = Rooms(place: "Living area"), others: [Rooms] = []
        func count(_ kind: String, in a: SketchArea?) {
            let g = a.flatMap { group(of: $0, strays) }
            if g == .living { return living.add(kind) }
            let place = switch g {
            case .below, .belowNonstandard, .belowUnfinished: "Below grade"
            case .aboveNonstandard: "Nonstandard area"
            case .aboveUnfinished: "Unfinished area"
            default: a == nil ? "Not inside any area" : a!.scope == nil ? "Area without a type" : a!.name
            }
            let i = others.firstIndex { $0.place == place } ?? { others.append(Rooms(place: place)); return others.count - 1 }()
            others[i].add(kind)
        }
        for l in doc.labels { count(l.kind, in: doc.area(under: l.point, on: l.layer)) }
        // a low room from a scan is an area with the room's name, and has no label of its own
        for a in doc.areas where a.finish == .nonstandard && !doc.labels.contains(where: { $0.kind == a.name && doc.area(under: $0.point, on: $0.layer)?.id == a.id }) { count(a.name, in: a) }
        return (living, others.filter { !$0.isEmpty })
    }

    public var roomCounts: String { hasLabels ? rooms.text : "No rooms labeled yet" }
    public var shortRoomCounts: String { hasLabels ? rooms.short : "No rooms labeled yet" }
    /// "Not counted: Below grade 1 bedroom · 1.0 baths." Empty when every room is in the GLA.
    public var otherRoomCounts: String { otherRooms.isEmpty ? "" : "Not counted: " + otherRooms.map { $0.place + " " + $0.text }.joined(separator: "; ") + "." }
}

extension SketchDoc {
    /// The area a spot belongs to: of areas over each other, the one that keeps the floor.
    func area(under p: SketchPoint, on layer: String) -> SketchArea? {
        onLayer(layer).filter { SketchGeometry.inside(p, $0.points) }.min { $1.givesWay(to: $0) == true }
    }
}
