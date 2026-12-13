import CoreGraphics
import Foundation

private typealias G = SketchGeometry

/// Feet to screen points. The screen's y runs down, the sketch's runs up.
public struct SketchScale: Hashable, Sendable {
    /// Points per foot, and where 0,0 sits on the screen.
    public var perFoot: Double, originX: Double, originY: Double

    public init(perFoot: Double, originX: Double, originY: Double) {
        self.perFoot = perFoot
        self.originX = originX
        self.originY = originY
    }

    public func screen(_ p: SketchPoint) -> CGPoint { CGPoint(x: originX + perFoot * p.x, y: originY - perFoot * p.y) }
    public func feet(_ p: CGPoint) -> SketchPoint { SketchPoint((p.x - originX) / perFoot, (originY - p.y) / perFoot) }
}

/// The sketcher: what is on the sheet, what is being drawn, what is picked. The same rules drive the iPhone and the Mac;
/// only sizes and wording differ (`device`). It never touches a screen, so every rule can be tested with typed keys.
public struct Sketcher: Sendable {
    public enum Device: Sendable { case phone, mac }

    public enum Mode: String, CaseIterable, Sendable {
        case draw, modify, cursor, labels
        public var title: String { rawValue.capitalized }
    }

    public enum Sheet: Sendable { case question, totals, layers }

    /// One wall: `wall` counts from the first corner. No area means the outline that is being drawn.
    public struct Side: Hashable, Sendable {
        public var area: Int?
        public var wall: Int
        public init(area: Int?, wall: Int) { self.area = area; self.wall = wall }
    }

    /// The wall that is aimed but not drawn yet. Enter draws it.
    public struct Waiting: Hashable, Sendable {
        /// The exact way from the pen to the end of the wall.
        public var dx: Double, dy: Double
        public var length: Double, degrees: Double
        /// For the two dotted legs of an angled wall: the up-and-down leg comes first.
        public var upFirst = false
        /// A number was typed (or a dot was tapped), as opposed to a dot jump.
        public var typed = false

        init(_ x: Double, _ y: Double, upFirst: Bool = false, typed: Bool = false) {
            dx = G.r6(x)
            dy = G.r6(y)
            length = hypot(dx, dy)
            degrees = dy == 0 ? (dx < 0 ? 180 : 0) : dx == 0 ? (dy < 0 ? 270 : 90)
                : (atan2(dy, dx) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
            self.upFirst = upFirst
            self.typed = typed
        }
    }

    /// A copy that waits for a spot.
    public struct Placing: Hashable, Sendable {
        public var areas: [SketchArea], labels: [SketchLabel], main: Int, layer: String
    }

    /// A wall or an area under the finger. The sketch itself changes when it is let go.
    public struct Drag: Hashable, Sendable {
        public var scale: SketchScale, doc: SketchDoc, side: Side?
        var left: [Left] = []
    }

    /// A neighbour that a moved wall left behind.
    struct Left: Hashable, Sendable { var id: Int, distance: Double }

    /// "What is this area?"
    public struct Question: Hashable, Sendable {
        public var id: Int
        public var scope: SketchScope?
        public var finish: SketchFinish?
        public var level: Int?
        public var kind = ""
        public var name = ""
        /// The name was typed, so it is not worked out from the answers.
        public var named = false
        /// Why an answer is already filled in.
        public var why = ""
    }

    public var device: Device
    public var canvas: CGSize
    public var doc: SketchDoc

    public var mode: Mode = .draw
    /// Set while zoomed by hand. Otherwise the sketch fits itself.
    public var zoom: SketchScale?
    /// The spot in Cursor.
    public var cursor: SketchPoint?
    /// Show the other floors faintly, and let walls snap to them.
    public var showOthers = true
    public var sheet: Sheet?
    public var question: Question?

    // Let go whenever the tool, the floor or the history changes.
    public var input = ""
    public var angleOpen = false
    public var angleInput = ""
    public private(set) var waiting: Waiting?
    /// The waiting wall before each arrow, so del can take one arrow back.
    private var waitingBefore: [Waiting] = []
    public var selectedArea: Int?
    public var selectedSide: Side?
    public var selectedDimension: Side?
    public var selectedLabel: Int?
    public var askingCopy = false
    public var placing: Placing?
    public var drag: Drag?
    /// A picked area moves alone, or with everything that touches it.
    public var alone = true
    /// A length that was typed for a scanned wall.
    var tape: Tape?

    // Labels
    public var armedLabel = "Bedroom"
    public var search = ""
    public var ownLabels: [String] = []
    public var favorites = ["Bedroom", "Full Bath", "Half Bath", "Kitchen"]

    /// A short message. `toastCount` goes up with each one, so a screen knows when to start the clock again.
    public var toast = ""
    public private(set) var toastCount = 0

    public private(set) var past: [SketchDoc] = []
    public private(set) var future: [SketchDoc] = []

    /// The finger or the mouse, between down and up.
    package var pointer = Pointer()

    public init(doc: SketchDoc = SketchDoc(), device: Device = .phone, canvas: CGSize = CGSize(width: 390, height: 652)) {
        self.doc = doc
        self.device = device
        self.canvas = canvas
        if device == .mac, !doc.areas.isEmpty { mode = .modify }
    }

    // MARK: Changing things

    /// Let go of everything that is picked, typed or waiting.
    mutating func calm() {
        input = ""
        angleOpen = false
        angleInput = ""
        dropWaiting()
        selectedArea = nil
        selectedSide = nil
        selectedDimension = nil
        selectedLabel = nil
        askingCopy = false
        placing = nil
        drag = nil
        alone = true
        tape = nil
    }

    /// Every change to the sketch goes through here, so every change can be undone.
    mutating func change(_ new: SketchDoc) {
        past = (past + [doc]).suffix(60)
        future = []
        doc = new
        tape = nil
        // whatever the mouse still holds was picked up from the old sketch
        drag = nil
        pointer.grab = nil
    }

    /// The scan that is being made is the same in every step of the history, so undo can't lose a room.
    mutating func setScan(_ scan: LevelScan?, home: HomeKind?, wall: Double?) {
        func put(_ d: inout SketchDoc) { d.scan = scan; d.home = home; d.wall = wall }
        put(&doc)
        for i in past.indices { put(&past[i]) }
        future = []
    }

    mutating func forgetHistory() { past = []; future = [] }

    mutating func edit(_ body: (inout SketchDoc) -> Void) {
        var d = doc
        body(&d)
        change(d)
    }

    public mutating func flash(_ message: String) {
        toast = say(message)
        toastCount += 1
    }

    mutating func wait(_ w: Waiting, keepingLast: Bool = false) {
        if keepingLast { if let waiting { waitingBefore.append(waiting) } } else { waitingBefore = [] }
        waiting = w
    }

    mutating func dropWaiting() {
        waiting = nil
        waitingBefore = []
    }

    mutating func takeBackArrow() { waiting = waitingBefore.popLast() }

    public var canUndo: Bool { !past.isEmpty || waiting != nil }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func undo() {
        if placing != nil || askingCopy { placing = nil; askingCopy = false; return }
        // a wall that is still waiting goes first; nothing that was drawn is touched
        if waiting != nil || angleOpen { dropWaiting(); angleOpen = false; angleInput = ""; input = ""; return }
        guard let last = past.popLast() else { return flash("Nothing to undo") }
        future.append(doc)
        restore(last)
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return flash("Nothing to redo") }
        past.append(doc)
        restore(next)
    }

    private mutating func restore(_ d: SketchDoc) {
        toast = ""
        calm()
        doc = d
        sheet = nil
        question = nil
    }

    // MARK: Tools

    /// `at`: where the cursor goes (the pen, unless told otherwise).
    public mutating func setMode(_ m: Mode) {
        calm()
        mode = m
        cursor = m == .cursor ? SketchPoint(doc.pen.x, doc.pen.y) : nil
    }

    public mutating func pick(_ m: Mode) {
        if m == .draw, mode == .cursor { return commitCursor() }
        if m != mode { setMode(m) }
    }

    /// Back to a fresh view of the sheet, as when a job opens.
    public mutating func open(_ new: SketchDoc) {
        calm()
        doc = new
        past = []
        future = []
        mode = device == .mac && !new.areas.isEmpty ? .modify : .draw
        zoom = nil
        sheet = nil
        question = nil
        cursor = nil
        toast = ""
    }

    // MARK: Keypad

    public enum Key: Hashable, Sendable { case digit(String), point, delete, angle, undo, redo }

    public mutating func press(_ k: Key) {
        switch k {
        case .undo: return undo()
        case .redo: return redo()
        default: if placing != nil { return flash("Tap where the copy should go") }
        }
        switch k {
        case .angle: pressAngle()
        case .delete:
            if angleOpen {
                if angleInput.isEmpty { angleOpen = false } else { angleInput.removeLast() }
            } else if !input.isEmpty { input.removeLast() }
            // no number left: take back the last leg, then the whole waiting wall
            else { takeBackArrow() }
        case .point: type(".")
        case let .digit(d): type(d)
        case .undo, .redo: break
        }
    }

    private mutating func type(_ c: String) {
        let now = angleOpen ? angleInput : input
        if c == ".", now.contains(".") { return }
        if now.count >= 6 { return }
        if angleOpen { angleInput = now + c } else { input = now + c }
    }

    /// The typed number, or nil when there is none (or only a dot).
    var typedNumber: Double? { Self.number(input) }
    static func number(_ s: String) -> Double? { Double(s.hasSuffix(".") ? String(s.dropLast()) : s) }

    public mutating func enter() {
        let n = typedNumber ?? 0, typed = !input.isEmpty
        if placing != nil { return flash("Tap where the copy should go") }
        switch mode {
        case .cursor:
            if typed { return flash("Tap an arrow to move the cursor \(input)', or del to drop the number") }
            commitCursor()
        case .modify:
            if selectedSide != nil { return n > 0 ? setLength(n) : flash("Type the new length, then enter") }
            if selectedArea != nil { return flash(typed ? "Tap an arrow to move it \(input)'" : "Type how far, then tap an arrow") }
            flash("Tap a wall or an area first")
        case .labels: break
        case .draw:
            if angleOpen { return flash("Touch one of the two directions") }
            if typed { return flash(n > 0 ? askDirection : "Type a length first") }
            if waiting != nil { return drawWaiting() }
            setMode(.cursor)
        }
    }

    // MARK: Arrows

    /// An arrow (0 right, 90 up …), from the pad, a swipe or the keyboard.
    public mutating func arrow(_ degrees: Double) {
        if placing != nil { return flash("Tap where the copy should go") }
        switch mode {
        case .cursor: moveCursor(degrees)
        case .modify: moveSelection(degrees)
        case .labels: break
        case .draw:
            if angleOpen { return flash("Touch one of the two directions") }
            if let n = typedNumber, n > 0 { return addLeg(degrees, n) }
            if !input.isEmpty { return flash("Type a length first") }
            dotJump(degrees)
        }
    }

    var askDirection: String { "Now a direction for the \(input)', then enter" }
    static let tooShort = "That is too short for a wall."

    private func upFirst(_ degrees: Double) -> Bool { waiting?.upFirst ?? (degrees.truncatingRemainder(dividingBy: 180) == 90) }

    /// Number and arrow: the first one aims the wall, each one after it adds a leg to the same wall.
    private mutating func addLeg(_ degrees: Double, _ n: Double) {
        let u = G.unit(degrees), x = (waiting?.dx ?? 0) + u.x * n, y = (waiting?.dy ?? 0) + u.y * n
        input = ""
        if hypot(x, y) < 0.005 { return backAtCorner() }
        wait(Waiting(x, y, upFirst: upFirst(degrees), typed: true), keepingLast: true)
        selectedArea = nil
        selectedDimension = nil
    }

    /// No number: the end of the line jumps to the next red dot that way, from wherever it is now.
    private mutating func dotJump(_ degrees: Double) {
        let pen = doc.pen
        guard let to = doc.jumps(from: waitingEnd ?? pen, degrees, ghosts: showOthers).first else {
            return flash("No red dot that way. Type a number to go further.")
        }
        if G.near(to, pen) { return backAtCorner() }
        wait(Waiting(to.x - pen.x, to.y - pen.y, upFirst: upFirst(degrees)), keepingLast: true)
        selectedArea = nil
        selectedDimension = nil
    }

    private mutating func backAtCorner() {
        dropWaiting()
        flash("Back at the corner. Nothing is waiting.")
    }

    /// Where the waiting wall ends.
    public var waitingEnd: SketchPoint? { waiting.map { SketchPoint(G.r6(doc.pen.x + $0.dx), G.r6(doc.pen.y + $0.dy)) } }

    // MARK: The angle page

    private mutating func pressAngle() {
        guard mode == .draw else { return }
        if angleOpen { angleOpen = false; angleInput = ""; return }
        if waiting != nil { return flash("Press enter to draw the waiting wall first") }
        guard let n = typedNumber, n > 0 else { return flash("Type the length first, then ang") }
        angleOpen = true
        angleInput = ""
        selectedArea = nil
        selectedDimension = nil
    }

    public mutating func closeAngle() { angleOpen = false; angleInput = "" }

    /// How far the wall turns off the last one. Starts at 30°.
    public var turn: Double { Self.number(angleInput) ?? 30 }
    public var flippedTurn: Double { G.r6(180 - min(180, turn)) }
    /// Direction of the last wall.
    public var heading: Double { SketchDoc.heading(doc.layer.chain.points) }

    public mutating func flipTurn() { angleInput = SketchFormat.plain(flippedTurn) }

    /// Aim the wall to the left or to the right of the last one.
    public mutating func pickTurn(left: Bool) {
        let n = typedNumber ?? 0, u = G.unit(G.r6(heading + (left ? turn : -turn)))
        wait(Waiting(u.x * n, u.y * n, typed: true))
        input = ""
        closeAngle()
    }

    /// Where the two ways of the angle page would end.
    public var turnEnds: [SketchPoint] {
        guard angleOpen, mode == .draw else { return [] }
        let n = typedNumber ?? 0
        return [heading + turn, heading - turn].map { let u = G.unit(G.r6($0)); return SketchPoint(doc.pen.x + u.x * n, doc.pen.y + u.y * n) }
    }

    // MARK: Drawing and closing

    private mutating func drawWaiting() {
        guard let end = waitingEnd else { return }
        if G.near(end, doc.pen) { calm(); return flash(Self.tooShort) }
        let q = scale().screen(end)
        let lost = zoom != nil && (q.x < 14 || q.x > canvas.width - 14 || q.y < 14 || q.y > canvas.height - 14)
        let hit = doc.landing(at: end)
        calm()
        if lost { zoom = nil }
        if let hit { return close(hit.points) }
        edit { $0.layer.chain.points.append(end) }
    }

    /// One straight wall back to the start.
    public mutating func closeStraight() {
        calm()
        close(doc.layer.chain.points)
    }

    /// A wall was changed. When that brings the open outline back to its own start, it is closed, the same as when it is drawn there.
    mutating func changeWall(_ new: SketchDoc, picked: Side?) {
        let p = new.layer.chain.points
        if p.count >= 4, G.near(p[0], p[p.count - 1]), G.withoutSpikes(Array(p.dropLast())).count >= 3 {
            selectedSide = nil
            return close(Array(p.dropLast()), in: new)
        }
        change(new)
        selectedSide = picked
    }

    private mutating func close(_ drawn: [SketchPoint], in new: SketchDoc? = nil) {
        let shape = G.withoutSpikes(drawn)
        guard shape.count >= 3 else { return flash("These walls don’t go around anything yet.") }
        var d = new ?? doc
        let ref = d.layer.chain.reopened
        d.layer.chain = SketchChain([SketchPoint(shape[0].x, shape[0].y)])
        if var back = ref {
            // an outline that was opened by a new length: it is the same area again
            let before = back.points
            back.points = shape
            d.areas.append(back)
            d.refindWalls(of: back.id, before: before, after: shape)
            let was = doc.gaps()
            d.sweepGaps()
            change(d)
            return tell(d.left(by: back.id, since: was))
        }
        let layer = d.layer, first = d.onLayer().isEmpty
        let a = SketchArea(id: d.newID(), layer: layer.id, points: shape, level: layer.level)
        d.areas.append(a)
        let host = d.host(of: a)
        // an area drawn against a wall of another becomes its own space, whichever of the two was drawn first
        let within = d.onLayer().filter { $0.id != a.id && $0.size < a.size - 0.01 && SketchDoc.shared($0.points, a.points) >= $0.size - 0.05 }
        if let host { d.carve(host.id, shape) }
        for q in within { d.carve(a.id, q.points) }
        change(d)
        var q = Question(id: a.id, level: layer.level)
        // only two guesses are made, and neither is an answer yet
        if first { q.scope = .above; q.finish = .finished }
        else if let host, layer.level >= 2, host.isGLA {
            q.scope = .misc
            q.why = "Inside an upper floor. Open to Below is only the part beyond the stairs: the stairs count on this floor, so leave them out of it."
        } else if host == nil, d.standsApart(a) {
            q.why = "It stands apart from the house, so it can’t be living area. A building of its own is an Outbuilding."
        }
        question = q
        sheet = .question
    }

    // MARK: Fitting the sheet

    /// Free space around the sketch, for the hint above and the arrows and cards below.
    private var room: (top: Double, bottom: Double, side: Double, largest: Double) {
        switch (device, mode) {
        case (.mac, _): (92, 108, 76, 16)
        case (.phone, .labels): (110, 20, 40, 12)
        case (.phone, .modify): (112, 212, 40, 12)
        case (.phone, _): (130, 172, 40, 12)
        }
    }

    /// Size of the writing on the sketch.
    public var writing: Double { device == .mac ? 1.14 : 1 }
    /// How close a touch has to be. A mouse is more exact than a finger.
    package func reach(_ n: Double) -> Double { device == .mac ? n * 0.6 : n }

    /// Fits everything on the sheet, unless it was zoomed by hand or something is being dragged (then the scale holds still).
    public func scale() -> SketchScale {
        if let drag { return drag.scale }
        if let zoom { return zoom }
        var pts = doc.areas.filter { showOthers || $0.layer == doc.layer.id }.flatMap(\.points)
        pts += doc.layer.chain.points + doc.layer.parked.flatMap(\.points)
        pts += doc.labels.filter { $0.layer == doc.layer.id }.map(\.point)
        if mode == .draw { if let e = waitingEnd ?? doc.repeatDot { pts.append(e) } }
        if mode == .cursor, let cursor { pts.append(cursor) }
        if device == .mac { pts += turnEnds }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!, r = room, w = canvas.width, h = canvas.height
        let tall = max(h - r.top - r.bottom, 60)
        let s = max(min((w - 2 * r.side) / max(x1 - x0, 24), tall / max(y1 - y0, 24), r.largest), 1e-6)
        return SketchScale(perFoot: s, originX: w / 2 - s * (x0 + x1) / 2, originY: r.top + tall / 2 + s * (y0 + y1) / 2)
    }

    /// Zoom so that a spot of the sketch stays under a spot of the screen.
    public mutating func zoom(to perFoot: Double, keeping p: SketchPoint, at s: CGPoint) {
        let k = max(1.5, min(60, perFoot))
        zoom = SketchScale(perFoot: k, originX: s.x - k * p.x, originY: s.y + k * p.y)
    }

    public mutating func zoom(by f: Double) {
        let g = scale(), middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        zoom(to: g.perFoot * f, keeping: g.feet(middle), at: middle)
    }

    public mutating func pan(from g: SketchScale, dx: Double, dy: Double) {
        zoom = SketchScale(perFoot: g.perFoot, originX: g.originX + dx, originY: g.originY + dy)
    }
}

/// What is under the finger between down and up. Used by the touch code in CadenCasaSketch.
package struct Pointer: Sendable {
    package enum Grab: Sendable { case side, area([Int]) }
    package struct Tap: Sendable { package var at: Double, spot: CGPoint, before: Snapshot
        package init(at: Double, spot: CGPoint, before: Snapshot) { self.at = at; self.spot = spot; self.before = before }
    }
    package var spots: [Int: CGPoint] = [:]
    package var pinch: (distance: Double, perFoot: Double, feet: SketchPoint)?
    package var down: CGPoint?
    package var grab: (what: Grab, scale: SketchScale)?
    package var pan: SketchScale?
    package var tap: Tap?
}

/// Everything a single tap can change, so that a double tap can take its first half back.
package struct Snapshot: Sendable {
    var doc: SketchDoc, past: [SketchDoc], future: [SketchDoc], waiting: Sketcher.Waiting?, before: [Sketcher.Waiting]
    var input: String, cursor: SketchPoint?, mode: Sketcher.Mode, area: Int?, side: Sketcher.Side?, dimension: Sketcher.Side?
    var label: Int?, placing: Sketcher.Placing?, alone: Bool
}

extension Sketcher {
    package var snapshot: Snapshot {
        get {
            Snapshot(doc: doc, past: past, future: future, waiting: waiting, before: waitingBefore, input: input, cursor: cursor, mode: mode,
                     area: selectedArea, side: selectedSide, dimension: selectedDimension, label: selectedLabel, placing: placing, alone: alone)
        }
        set {
            doc = newValue.doc
            past = newValue.past
            future = newValue.future
            waiting = newValue.waiting
            waitingBefore = newValue.before
            input = newValue.input
            cursor = newValue.cursor
            mode = newValue.mode
            selectedArea = newValue.area
            selectedSide = newValue.side
            selectedDimension = newValue.dimension
            selectedLabel = newValue.label
            placing = newValue.placing
            alone = newValue.alone
        }
    }
}
