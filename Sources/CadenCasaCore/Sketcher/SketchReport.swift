import Foundation

/// The areas, the totals and everything that needs a look. One set of numbers for the sketch, the job page and the PDF.
public struct SketchReport: Sendable {
    public enum Group: String, CaseIterable, Sendable {
        case living, below, other, cutOut

        public var title: String {
            switch self {
            case .living: "Living area (GLA)"
            case .below: "Below grade"
            case .other: "Not living area"
            case .cutOut: "Cut out, not floor area"
            }
        }

        public var note: String {
            switch self {
            case .living: "Above grade and finished"
            case .below: "Never part of GLA"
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
    public var warnings: [Warning]

    public init(_ doc: SketchDoc) {
        let rel = doc.relations(), gaps = doc.gaps()
        relations = rel
        self.gaps = gaps
        let floors = Dictionary(doc.layers.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func row(_ a: SketchArea) -> Row {
            let what = a.scope?.isGraded == true ? a.finish?.title ?? "" : a.kind
            return Row(area: a, detail: (floors[a.layer] ?? "") + (what.isEmpty || what == a.name ? "" : " · " + what) + (a.scan == nil ? "" : " · scanned"), squareFeet: rel.net[a.id] ?? 0)
        }
        parts = Group.allCases.map { g in Part(group: g, rows: doc.areas.filter { Self.group(of: $0) == g }.map(row)) }
            .filter { !$0.rows.isEmpty || $0.group == .living }
        gla = parts.first { $0.group == .living }?.total ?? 0

        let names = Dictionary(doc.areas.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func name(_ id: Int) -> String { names[id] ?? "" }
        func sq(_ v: Double) -> String { SketchFormat.area(v) + " sq ft" }
        var list = doc.areas.filter { $0.scope == nil }.map {
            Warning(title: "One area has no type yet: " + sq(rel.net[$0.id] ?? 0), detail: "It is not in any total below.", target: .askType($0.id))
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

    static func group(of a: SketchArea) -> Group? {
        guard let scope = a.scope else { return nil }
        if a.isGLA { return .living }
        if scope == .below { return .below }
        return scope == .misc && (a.kind == SketchKind.openToBelow || a.kind == SketchKind.nonCalculated) ? .cutOut : .other
    }
}

extension SketchDoc {
    private func count(_ kind: String) -> Int { labels.filter { $0.kind == kind }.count }

    /// "4 bedrooms · 2.1 baths"
    public var roomCounts: String { counts("bedroom", "bedrooms", "baths") }
    public var shortRoomCounts: String { counts("bed", "bed", "bath") }

    private func counts(_ one: String, _ many: String, _ baths: String) -> String {
        if labels.isEmpty { return "No rooms labeled yet" }
        let beds = count("Bedroom")
        return "\(beds) \(beds == 1 ? one : many) · \(count("Full Bath")).\(count("Half Bath")) \(baths)"
    }
}
