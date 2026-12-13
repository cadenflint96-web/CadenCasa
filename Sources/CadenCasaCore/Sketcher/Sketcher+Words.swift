import Foundation

private typealias G = SketchGeometry

// What the sketcher says: the hint, the way back to the start, the number field.

extension Sketcher {
    /// The sketch as it looks right now, also while something is being dragged.
    public var shown: SketchDoc { drag?.doc ?? doc }
    public var shownSide: Side? { mode == .modify ? (drag?.side ?? selectedSide) : nil }

    /// The picked area, where picking one means something.
    public var pickedArea: SketchArea? {
        guard mode == .draw || mode == .modify, let id = selectedArea else { return nil }
        return shown.onLayer().first { $0.id == id }
    }

    /// The wall that waits for enter, and what it would close.
    public var shownWaiting: (wall: Waiting, end: SketchPoint, landing: SketchDoc.Landing?)? {
        guard mode == .draw, let waiting, let end = waitingEnd else { return nil }
        return (waiting, end, doc.landing(at: end))
    }

    /// The blue dot, when it can be used.
    public var offeredRepeat: SketchPoint? { mode == .draw && waiting == nil && !angleOpen ? doc.repeatDot : nil }

    /// What is left to get back to the start, counted from the end of the waiting wall.
    public var wayBack: String {
        guard mode == .draw, pickedArea == nil, doc.layer.chain.isOpen else { return "" }
        let w = shownWaiting
        if w?.landing != nil { return say("Enter closes it") }
        let st = doc.layer.chain.points[0], last = w?.end ?? doc.pen, dx = st.x - last.x, dy = st.y - last.y
        var out: [String] = []
        if abs(dy) >= G.snap { out.append(SketchFormat.length(abs(dy)) + (dy > 0 ? " ↑" : " ↓")) }
        if abs(dx) >= G.snap { out.append(SketchFormat.length(abs(dx)) + (dx > 0 ? " →" : " ←")) }
        return out.joined(separator: "   ")
    }

    /// The length of the one straight wall that would close the outline, when there is one.
    public var straightClose: Double? {
        let pts = doc.layer.chain.points
        guard mode == .draw, pickedArea == nil, waiting == nil, !angleOpen, pts.count >= 3 else { return nil }
        let dx = abs(pts[0].x - doc.pen.x), dy = abs(pts[0].y - doc.pen.y), l = G.dist(pts[0], doc.pen)
        return l >= G.snap && (dx < G.snap || dy < G.snap || abs(dx - dy) < G.snap) ? l : nil
    }

    public var fieldText: String {
        if angleOpen { return input + "' ∠ " + SketchFormat.plain(turn) + "°" }
        if !input.isEmpty { return input + "'" }
        return mode == .draw && waiting != nil ? SketchFormat.length(waiting!.length) : ""
    }

    public var fieldPlaceholder: String {
        switch mode {
        case .cursor: "how far"
        case .modify: selectedSide != nil ? "length" : "how far"
        default: "length"
        }
    }

    /// Enter would change something now.
    public var enterIsReady: Bool {
        (mode == .draw && waiting != nil) || mode == .cursor || (mode == .modify && selectedSide != nil && !input.isEmpty)
    }

    /// How a message should look.
    public enum Tone: Sendable { case info, good, look }
    public var toastTone: Tone {
        if toast.hasPrefix("Deleted") { return .good }
        return ["Too far", "That arrow runs", "Use an arrow"].contains { toast.hasPrefix($0) } || toast.contains("stayed put") || toast.contains("gap") ? .look : .info
    }

    // MARK: The hint

    public var hint: String { device == .mac ? macHint : phoneHint }

    private static let arrows: [Double: String] = [0: "→", 45: "↗", 90: "↑", 135: "↖", 180: "←", 225: "↙", 270: "↓", 315: "↘"]

    private var phoneHint: String {
        let layer = doc.layer, chain = layer.chain
        if let placing {
            return "Tap where the copy should go" + (placing.layer != layer.id ? ", or use the same spot as the floor it came from."
                                                     : ". Change the level first to put it on another floor.")
        }
        switch mode {
        case .draw:
            if pickedArea != nil || selectedDimension != nil || angleOpen { return "" }
            if let w = shownWaiting {
                switch w.landing {
                case .start: return "Meets the start: enter closes it."
                case let .wall(_, of): return "Meets the \(of) wall: enter closes it."
                case nil:
                    let near = (w.wall.degrees / 45).rounded() * 45
                    let way = abs(w.wall.degrees - near) < 0.01 ? "\u{A0}" + (Self.arrows[near.truncatingRemainder(dividingBy: 360)].map { $0 + "\u{FE0E}" } ?? "") : ""
                    return SketchFormat.length(w.wall.length) + way + ": enter draws it."
                        + (w.wall.typed ? " A number and another arrow adds a leg." : " An arrow jumps on to the next red dot.")
                }
            }
            if !input.isEmpty { return "Now a direction for the \(input)', then enter" }
            if doc.repeatDot != nil { return "The blue dot repeats the last angled wall." }
            return chain.isOpen ? "" : "Type a length and swipe. Or no number: an arrow jumps to the next red dot. Enter draws it."
        case .modify:
            if selectedSide != nil { return "Number, enter: new length. Number, arrow: moves it." }
            if pickedArea != nil { return "Number and arrow moves it. Or drag it." }
            return selectedDimension == nil ? "Tap a wall, a measurement or an area." : ""
        case .cursor:
            guard let c = cursor else { return "" }
            let start: String
            if chain.isOpen, G.near(doc.pen, c) || G.near(chain.points[0], c) { start = "Enter carries on the open outline." }
            else if layer.parked.contains(where: { G.near($0.points[0], c) || G.near($0.points[$0.points.count - 1], c) }) { start = "Enter picks that open outline back up." }
            else { start = chain.isOpen ? "Enter starts a new outline; the open one stays open." : "Enter starts drawing here." }
            return "Arrow: next corner. Number and arrow: exactly that far. " + start
        case .labels:
            return selectedLabel != nil ? "Tap where it should go, or tap it again to let go" : "Tap the sketch to place " + nextLabelName
        }
    }

    private var macHint: String {
        if let q = question {
            if !q.missing.isEmpty { return asking == .kind ? "Pick its type on the right, or type its first letter." : "Pick one on the right, or press its number." }
            return "Return saves it as \(q.shownName)."
        }
        if mode == .labels, !search.trimmingCharacters(in: .whitespaces).isEmpty {
            return labelChoices.first.map { "Return picks \($0)." } ?? "Return uses your own words."
        }
        if placing != nil { return say(phoneHint) }
        if angleOpen { return "Press the arrow nearest the way it turns, or click one. F flips it to \(SketchFormat.plain(flippedTurn))°." }
        let base = phoneHint
        switch mode {
        case .draw where doc.layer.chain.isOpen && waiting == nil && input.isEmpty && base.isEmpty:
            return straightClose != nil ? "Space closes it with one straight wall." : "Next wall: a length, an arrow, Return."
        case .modify:
            if selectedSide != nil { return "Number and Return: new length. Number and arrow: moves it. Tab: next wall." }
            if selectedDimension != nil { return "H hides this number." }
            return pickedArea != nil ? "Number and arrow moves it, or drag it. Tab: next area." : "Click a wall, a measurement or an area. Or press Tab."
        default: return say(base)
        }
    }

    /// Warnings for the totals page. The outline that is being drawn right now is not one of them.
    public func warnings(_ report: SketchReport, whileDrawing: Bool) -> [SketchReport.Warning] {
        guard whileDrawing, sheet == nil, mode == .draw || mode == .cursor else { return report.warnings }
        // others that were left open on this floor stay in the list
        var list = report.warnings
        if doc.layer.chain.isOpen, let i = list.firstIndex(where: { $0.target == .openOutline(layer: doc.layerIndex) }) { list.remove(at: i) }
        return list
    }

    public mutating func follow(_ t: SketchReport.Target) {
        switch t {
        case let .askType(id): askType(of: id)
        case let .area(id): show(area: id)
        case let .openOutline(i): showOpenOutline(layer: i)
        // the camera belongs to the iPhone's own screens
        case .scan: break
        }
    }
}
