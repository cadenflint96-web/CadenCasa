import CoreGraphics
import Foundation

private typealias G = SketchGeometry

// Taps, "What is this area?", room labels, floors and wording.

extension Sketcher.Question {
    public init(_ a: SketchArea) {
        self.init(id: a.id, scope: a.scope, finish: a.finish, level: a.level, kind: a.kind, name: a.name)
        named = a.scope != nil && a.name != autoName
    }

    /// The name an area gets when nobody types one.
    public var autoName: String {
        let n = level ?? 1
        switch scope {
        case nil: return SketchArea.untyped
        case .above:
            let words = ["First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth", "Ninth", "Tenth"]
            switch finish {
            case .finished: return (words.indices.contains(n - 1) ? words[n - 1] : "Level \(n)") + " Floor"
            case .unfinished: return "Unfinished L\(n)"
            case .nonstandard: return "Nonstandard L\(n)"
            case nil: return ""
            }
        case .below:
            let base = "Basement" + (n > 1 ? " B\(n)" : "")
            switch finish {
            case .finished: return base
            case .unfinished: return base + " (unfinished)"
            case .nonstandard: return base + " (nonstandard)"
            case nil: return ""
            }
        default: return kind == SketchKind.other ? "" : kind
        }
    }

    public var shownName: String { named ? name : scope == nil ? "" : autoName }
    private var typedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var finalName: String { named && !typedName.isEmpty ? typedName : autoName }

    public enum Missing: String, Sendable { case scope = "where it is", level, finish, kind = "type", words = "a description" }

    /// The boxes still waiting for an answer.
    public var missing: [Missing] {
        guard let scope else { return [.scope] }
        if scope.isGraded { return (level == nil ? [.level] : []) + (finish == nil ? [.finish] : []) }
        if kind.isEmpty { return [.kind] }
        return kind == SketchKind.other && !(named && !typedName.isEmpty) ? [.words] : []
    }

    public var stillNeeded: String { missing.isEmpty ? "" : "Still needed: " + missing.map(\.rawValue).joined(separator: " and ") }

    public var levels: ClosedRange<Int> { scope == .below ? 1...5 : 1...10 }
}

extension Sketcher {
    // MARK: What is this area?

    public mutating func answer(_ change: (inout Question) -> Void) {
        guard question != nil else { return }
        question!.why = ""
        change(&question!)
    }

    public mutating func answer(scope: SketchScope) {
        guard question?.scope != scope else { return }
        let level = doc.layer.level
        answer {
            $0.scope = scope
            $0.finish = nil
            $0.kind = ""
            $0.named = false
            $0.name = ""
            // a basement can be B1 while it is drawn on any sheet, so that one is always asked
            $0.level = scope == .below ? nil : level
        }
    }

    public mutating func askType(of id: Int?) {
        guard let a = doc.area(id), let i = doc.layers.firstIndex(where: { $0.id == a.layer }) else { return }
        if i != doc.layerIndex {
            // nothing that waits on this floor may end up on that one
            doc.layerIndex = i
            setMode(mode)
        }
        question = Question(a)
        sheet = .question
    }

    /// Does nothing while something is missing.
    public mutating func saveAnswer() {
        guard let q = question, q.missing.isEmpty else { return }
        let name = q.finalName
        edit { d in
            for i in d.areas.indices where d.areas[i].id == q.id || d.areas[i].twin == q.id {
                d.areas[i].scope = q.scope
                d.areas[i].finish = q.finish
                d.areas[i].level = q.level
                d.areas[i].kind = q.kind
                d.areas[i].name = name
                d.areas[i].twin = nil
            }
        }
        question = nil
        sheet = nil
    }

    /// Later: the area keeps "No type yet" and the amber note.
    public mutating func leaveQuestion() {
        if question != nil { question = nil; sheet = nil }
    }

    // MARK: Taps

    /// The red dots: real corners, and where an arrow can jump to. Straight up, down, left and right show every dot; a
    /// slanted arrow shows only its next one, or the screen would fill up.
    package func dots(end: SketchPoint?) -> (corners: [SketchPoint], inLine: [SketchPoint]) {
        let pen = doc.pen, now = end ?? pen
        var real: [SketchPoint] = [], line: [SketchPoint] = []
        func isNew(_ p: SketchPoint) -> Bool {
            !G.near(p, pen) && !G.near(p, now) && !real.contains { G.near(p, $0) } && !line.contains { G.near(p, $0) }
        }
        for p in doc.corners(ghosts: false) where isNew(p) { real.append(SketchPoint(p.x, p.y)) }
        for from in [pen] + (end.map { [$0] } ?? []) {
            for th in [0.0, 90, 180, 270] { for p in doc.jumps(from: from, th, ghosts: showOthers) where isNew(p) { line.append(p) } }
        }
        for th in [45.0, 135, 225, 315] { if let p = doc.jumps(from: now, th, ghosts: showOthers).first, isNew(p) { line.append(p) } }
        return (real, line)
    }

    /// A tap in Draw. `dimension`: the measurement under it, if any.
    package mutating func tapInDraw(_ p: CGPoint, _ g: SketchScale, dimension: Side?) {
        if angleOpen { return }
        let pen = doc.pen
        func away(_ c: SketchPoint) -> Double { let q = g.screen(c); return hypot(p.x - q.x, p.y - q.y) }
        var to = waiting == nil ? doc.repeatDot.flatMap { away($0) < reach(20) ? $0 : nil } : nil
        if to == nil {
            let d = dots(end: waitingEnd)
            var least = reach(17)
            for c in d.corners + d.inLine where away(c) < least - 0.01 { least = away(c); to = c }
        }
        if let to {
            if !input.isEmpty { return flash(askDirection) }
            wait(Waiting(to.x - pen.x, to.y - pen.y, typed: true))
            input = ""
            selectedArea = nil
            selectedDimension = nil
            return
        }
        if let dimension { selectedDimension = dimension; selectedArea = nil; return }
        let id = area(at: g.feet(p))
        selectedArea = selectedArea == id ? nil : id
        selectedDimension = nil
        alone = true
    }

    /// Is a red dot close enough to be what was meant?
    package func isNearDot(_ p: CGPoint, _ g: SketchScale) -> Bool {
        let d = dots(end: nil)
        return (d.corners + d.inLine).contains { let q = g.screen($0); return hypot(p.x - q.x, p.y - q.y) < reach(17) }
    }

    /// A tap in Modify. On the number: the number. On the line: the wall. Only near both: the number.
    package mutating func tapInModify(_ p: CGPoint, _ g: SketchScale, on: Side?, around: Side?) {
        let wall = on == nil ? side(at: p, g) : nil, dimension = on ?? (wall == nil ? around : nil), was = selectedArea
        selectedSide = nil
        selectedArea = nil
        selectedDimension = nil
        askingCopy = false
        input = ""
        alone = true
        tape = nil
        if let dimension { selectedDimension = dimension; return }
        if let wall { selectedSide = wall; return }
        let id = area(at: g.feet(p))
        selectedArea = was == id ? nil : id
    }

    /// A tap in Labels: pick a label up, put it down, or place the armed one.
    package mutating func tapInLabels(_ p: CGPoint, _ g: SketchScale) {
        let f = g.feet(p), layer = doc.layer.id
        if let hit = doc.rooms().first(where: { r in
            let q = g.screen(r.label.point)
            return r.label.layer == layer && abs(p.x - q.x) < (Double(r.text.count) * 3.4 + 8) * writing && abs(p.y - q.y) < 12 * writing
        }) {
            selectedLabel = selectedLabel == hit.label.id ? nil : hit.label.id
            return
        }
        if let id = selectedLabel {
            edit { d in if let i = d.labels.firstIndex(where: { $0.id == id }) { d.labels[i].x = G.r6(f.x); d.labels[i].y = G.r6(f.y) } }
            selectedLabel = nil
            return
        }
        let kind = armedLabel, own = ownLabels.contains(kind)
        edit { $0.labels.append(SketchLabel(id: $0.newID(), layer: layer, kind: kind, x: G.r6(f.x), y: G.r6(f.y), own: own)) }
    }

    // MARK: Labels

    public static let labelKinds = ["Bedroom", "Full Bath", "Half Bath", "Kitchen", "Living Room", "Dining Room", "Family Room", "Laundry",
                                    "Office", "Den", "Closet", "Pantry", "Entry", "Hall", "Loft", "Bonus Room"]

    public var searchIsEmpty: Bool { searched.isEmpty }
    private var searched: String { search.trimmingCharacters(in: .whitespaces).lowercased() }

    /// The label buttons: your own first, then favourites, then the rest, narrowed by the search box.
    public var labelChoices: [String] {
        var seen = Set<String>()
        return (ownLabels + favorites + Self.labelKinds).filter { seen.insert($0).inserted && (searched.isEmpty || $0.lowercased().contains(searched)) }
    }

    /// The search box doubles as your own words.
    public var canUseOwnWords: Bool { !searched.isEmpty && !labelChoices.contains { $0.lowercased() == searched } }
    public var ownWords: String {
        String(search.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(24))
    }

    public mutating func useOwnWords() {
        let t = ownWords
        if t.isEmpty { return }
        ownLabels = [t] + ownLabels.filter { $0 != t }
        arm(t)
        search = ""
    }

    public mutating func arm(_ kind: String) { armedLabel = kind; selectedLabel = nil }

    public mutating func toggleFavorite(_ kind: String) {
        if favorites.contains(kind) { favorites.removeAll { $0 == kind } } else { favorites.append(kind) }
    }

    /// What the next label will say.
    public var nextLabelName: String {
        let n = doc.labels.filter { $0.kind == armedLabel }.count + 1
        return SketchDoc.roomName(armedLabel, number: n, of: n, own: ownLabels.contains(armedLabel))
    }

    public mutating func deleteLabel() {
        guard let id = selectedLabel else { return }
        edit { $0.labels.removeAll { $0.id == id } }
        selectedLabel = nil
    }

    // MARK: Floors

    private mutating func change(floor: (inout Sketcher) -> Void) {
        let copy = placing
        calm()
        floor(&self)
        sheet = nil
        zoom = nil
        cursor = nil
        if mode == .cursor { mode = .draw }
        placing = copy
    }

    public mutating func pickLayer(_ i: Int) {
        guard doc.layers.indices.contains(i) else { return }
        change { $0.doc.layerIndex = i }
    }

    public mutating func addLayer() {
        change {
            $0.edit { d in
                let n = d.layers.count + 1
                d.layers.append(SketchLayer(id: "L\(d.newID())", name: "Level \(n)", level: n))
                d.layerIndex = d.layers.count - 1
            }
        }
        // an empty floor has nothing to modify, unless a copy is waiting to be put down
        if mode == .modify, placing == nil { mode = .draw }
    }

    /// Open Modify with this area picked, on its own floor.
    public mutating func show(area id: Int) {
        guard let a = doc.area(id), let i = doc.layers.firstIndex(where: { $0.id == a.layer }) else { return }
        calm()
        doc.layerIndex = i
        sheet = nil
        question = nil
        zoom = nil
        mode = .modify
        cursor = nil
        selectedArea = id
    }

    public mutating func showOpenOutline(layer i: Int) {
        calm()
        doc.layerIndex = i
        sheet = nil
        question = nil
        zoom = nil
        mode = .draw
        cursor = nil
    }

    // MARK: Wording

    /// The phone's words, said for a mouse and a keyboard when this is the Mac.
    public func say(_ t: String) -> String {
        guard device == .mac else { return t }
        if t.hasPrefix("Type a length and swipe.") { return "Type a length, press an arrow, then Return. With no number, an arrow jumps to the next red dot." }
        var s = t
        for (from, to) in [("Type the length first, then ang", "Type the length first, then A"), ("Now a direction for the", "Now an arrow for the"),
                           ("Tap an arrow", "Press an arrow"), ("tap an arrow", "press an arrow")] { s = s.replacingOccurrences(of: from, with: to) }
        for (from, to) in [("\\bTouch\\b|\\bTap\\b", "Click"), ("\\btap\\b", "click"), ("\\b[Ee]nter\\b", "Return"), ("\\bor del\\b", "or Delete")] {
            s = s.replacingOccurrences(of: from, with: to, options: .regularExpression)
        }
        return s
    }
}
