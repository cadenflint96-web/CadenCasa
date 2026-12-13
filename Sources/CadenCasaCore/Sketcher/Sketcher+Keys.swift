import Foundation

private typealias G = SketchGeometry

// The Mac's keyboard. The window turns key presses into these; the 45° arrows (two together) are put together there.

extension Sketcher {
    public enum Press: Hashable, Sendable {
        case character(Character), delete, enter, escape, tab(back: Bool)
    }

    /// The open question, by keyboard: a number answers the first one, a letter finds a type by its name.
    public enum Asking: Sendable { case scope, finish, level, kind }
    public var asking: Asking {
        guard let q = question, let scope = q.scope else { return .scope }
        if scope.isGraded { return q.finish == nil ? .finish : q.level == nil ? .level : .scope }
        return q.kind.isEmpty ? .kind : .scope
    }

    /// True when the key did something here (so nobody else should get it).
    public mutating func key(_ k: Press) -> Bool {
        if question != nil { return answerKey(k) }
        switch k {
        case let .character(c): return characterKey(c)
        case .delete:
            if mode == .labels { deleteLabel() }
            else if angleOpen || !input.isEmpty || waiting != nil { press(.delete) }
            else if let a = doc.area(selectedArea) {
                deleteArea()
                flash("\(a.name.isEmpty ? "The area" : a.name) is deleted. Undo brings it back.")
            }
        case .enter: if mode != .labels { enter() }
        case .escape: letGo()
        case let .tab(back): return step(back ? -1 : 1)
        }
        return true
    }

    private mutating func characterKey(_ c: Character) -> Bool {
        if c.isASCII, c.isNumber || c == "." {
            if mode == .labels { return false }
            press(c == "." ? .point : .digit(String(c)))
            return true
        }
        if mode != .labels, !angleOpen, !input.isEmpty, "'\"’”′″-, ".contains(c) {
            // kept in the number, so 12'6 is no number at all and can't turn into 126'
            if input.count < 6 { input.append(c) }
            flash("Type feet with a decimal: 12.5 for 12' 6″")
            return true
        }
        switch c.lowercased() {
        case " ": if straightClose != nil { closeStraight() }
        case "d": pick(.draw)
        case "m": pick(.modify)
        case "c": pick(.cursor)
        case "l": pick(.labels)
        case "a": press(.angle)
        case "f" where angleOpen: flipTurn()
        case "t" where selectedArea != nil: askType(of: selectedArea)
        case "r" where selectedArea != nil && mode == .modify: spin(.turn45)
        case "h":
            if let s = selectedSide, let side { setHidden(s, !side.hidden) }
            else if let d = selectedDimension { setHidden(d, true) }
            else { return false }
        default: return false
        }
        return true
    }

    private mutating func answerKey(_ k: Press) -> Bool {
        guard let q = question else { return false }
        switch k {
        case .escape: leaveQuestion()
        case .enter: saveAnswer()
        case .tab: return false
        case .delete:
            answer { if !$0.kind.isEmpty { $0.kind = "" } else if $0.finish != nil { $0.finish = nil } else { $0.scope = nil } }
        case let .character(c):
            let ask = asking
            if let d = c.wholeNumberValue, ask != .kind {
                let n = d == 0 ? 10 : d
                switch ask {
                case .scope where n <= SketchScope.allCases.count: answer(scope: SketchScope.allCases[n - 1])
                case .finish where n <= SketchFinish.allCases.count: answer { $0.finish = SketchFinish.allCases[n - 1] }
                case .level where q.levels.contains(n): answer { $0.level = n }
                default: break
                }
            } else if let scope = q.scope, !scope.isGraded {
                let all = scope.kinds.filter { $0.prefix(1).lowercased() == c.lowercased() }
                if !all.isEmpty { answer { $0.kind = all[((all.firstIndex(of: q.kind) ?? -1) + 1) % all.count] } }
            }
        }
        return true
    }

    /// An arrow key. With the angle open it picks the turn that leans its way.
    public mutating func arrowKey(_ degrees: Double) {
        if question != nil || mode == .labels { return }
        guard angleOpen, mode == .draw else { return arrow(degrees) }
        let u = G.unit(degrees)
        func lean(_ a: Double) -> Double { let w = G.unit(G.r6(a)); return w.x * u.x + w.y * u.y }
        let l = lean(heading + turn), r = lean(heading - turn)
        if abs(l - r) < 0.02 { return flash("Both turns lean that way. Use another arrow, or click one.") }
        pickTurn(left: l > r)
    }

    /// Esc: let go of one thing at a time.
    public mutating func letGo() {
        if placing != nil || askingCopy { placing = nil; askingCopy = false }
        else if angleOpen { closeAngle() }
        else if !input.isEmpty { input = "" }
        else if waiting != nil { dropWaiting() }
        else { selectedSide = nil; selectedArea = nil; selectedDimension = nil; selectedLabel = nil; alone = true }
    }

    /// Tab: the next wall of the same area, or the next area.
    public mutating func step(_ d: Int) -> Bool {
        guard mode == .modify, placing == nil else { return false }
        if let s = selectedSide, let pts = Self.points(doc, s) {
            let n = pts.count - (s.area == nil ? 1 : 0)
            guard n > 0 else { selectedSide = nil; return false }
            selectedSide = Side(area: s.area, wall: (s.wall + d + n) % n)
            input = ""
            return true
        }
        let all = doc.onLayer()
        if all.isEmpty || selectedDimension != nil { return false }
        let i = all.firstIndex { $0.id == selectedArea }
        selectedArea = all[i.map { ($0 + d + all.count) % all.count } ?? (d > 0 ? 0 : all.count - 1)].id
        askingCopy = false
        input = ""
        alone = true
        return true
    }
}
