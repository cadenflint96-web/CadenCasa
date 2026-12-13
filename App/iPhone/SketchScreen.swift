#if os(iOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// The sketcher on the iPhone: bar, sheet, keypad. The rules are in `Sketcher`; this only shows them and passes taps on.
struct SketchScreen: View {
    var job: JobFolder.Entry, store: SketchStore
    var back: () -> Void, scan: () -> Void, walls: (Sketcher.ScanSetup) -> Void
    @State private var menuOpen = false
    @FocusState private var spot: Spot?

    private var s: Sketcher { store.s }

    var body: some View {
        VStack(spacing: 0) {
            bar
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    SketchSheet(store.scene)
                    Fingers(store: store).allowsHitTesting(!menuOpen && s.sheet == nil).accessibilityLabel("Sketch").accessibilityAddTraits(.allowsDirectInteraction)
                    SheetOverlay(store: store, menuOpen: $menuOpen, scan: scan, walls: walls)
                }
                .onChange(of: geo.size, initial: true) { _, size in store.resize(size) }
            }
            .background(.white)
            .clipped()
            if s.mode == .labels { LabelsPanel(store: store, focus: $spot) } else { Keypad(store: store) }
        }
        .background(.white)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden()
        .sheet(isPresented: showing(.question)) { QuestionSheet(store: store) }
        .sheet(isPresented: showing(.totals)) { TotalsSheet(store: store, street: job.job.street, scan: scan) }
        .onDisappear { store.run { $0.sheet = nil; $0.question = nil } }
    }

    private func showing(_ sheet: Sketcher.Sheet) -> Binding<Bool> {
        Binding(get: { s.sheet == sheet && (sheet != .question || s.question != nil) },
                set: { if !$0, s.sheet == sheet { store.run { if sheet == .question { $0.leaveQuestion() } else { $0.sheet = nil } } } })
    }

    private var bar: some View {
        HStack(spacing: 6) {
            Button(action: back) { Image(systemName: "chevron.left").type(18, .medium, Look.ink2).frame(width: 40, height: 44) }
                .buttonStyle(Press()).accessibilityLabel("Back to the job").padding(.trailing, -4)
            VStack(alignment: .leading, spacing: 0) {
                Text(job.job.street).type(14, .semibold).lineLimit(1)
                Text(s.doc.labels.isEmpty ? "No rooms labeled yet" : s.doc.shortRoomCounts).type(12, .regular, Look.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { menuOpen = false; store.run { $0.sheet = $0.sheet == .layers ? nil : .layers } } label: {
                HStack(spacing: 4) { Text(s.doc.layer.name).type(13, .medium).lineLimit(1); Image(systemName: "chevron.down").type(10, .semibold, Look.g500) }
                    .padding(.leading, 11).padding(.trailing, 10).frame(height: 36).plate(18).frame(height: 44).contentShape(.rect)
            }
            .buttonStyle(Press())
            .accessibilityLabel("Floor: \(s.doc.layer.name)")
            Button { menuOpen = false; store.run { $0.sheet = .totals } } label: {
                HStack(spacing: 5) {
                    Text("GLA").type(13, .medium, Look.muted)
                    Text(SketchFormat.area(store.report.gla)).type(13, .semibold).monospacedDigit()
                    if !store.warnings.isEmpty { Image(systemName: "exclamationmark.triangle").type(13, .medium, Look.warn).accessibilityLabel("\(store.warnings.count) to check") }
                }
                .padding(.horizontal, 11).frame(height: 36).plate(18).frame(height: 44).contentShape(.rect)
            }
            .buttonStyle(Press())
            .fixedSize()
            .accessibilityHint("Shows the area totals")
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .frame(height: 56)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

/// Everything that floats on the sheet.
private struct SheetOverlay: View {
    var store: SketchStore
    @Binding var menuOpen: Bool
    var scan: () -> Void, walls: (Sketcher.ScanSetup) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    private var s: Sketcher { store.s }

    var body: some View {
        let card = s.sheet == nil && !s.angleOpen
        ZStack {
            top
            if s.angleOpen, s.mode == .draw, s.sheet == nil {
                AngleCard(store: store).padding(8).frame(maxHeight: .infinity, alignment: .bottom)
            }
            if card {
                if s.placing == nil, s.mode == .draw || s.mode == .cursor || (s.mode == .modify && (s.side != nil || s.pickedArea != nil)) {
                    ArrowPad(slanted: s.mode != .modify || s.side?.isSlanted != false) { a in store.run { $0.arrow(a) } }
                        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                sideCard.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            if menuOpen { outside { menuOpen = false }; modes.padding(.leading, 12).padding(.top, 58).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).transition(pop(.topLeading)) }
            if s.sheet == .layers {
                outside { store.run { $0.sheet = nil } }
                FloorMenu(store: store, scan: scan).padding(.trailing, 12).padding(.top, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).transition(pop(.topTrailing))
            }
            if !s.toast.isEmpty {
                ToastView(text: s.toast, tone: s.toastTone).padding(.top, 118).frame(maxHeight: .infinity, alignment: .top).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.16), value: menuOpen)
        .animation(.easeOut(duration: 0.16), value: s.sheet)
        .animation(.easeOut(duration: 0.2), value: s.toast)
    }

    private func pop(_ from: UnitPoint) -> AnyTransition { still ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: from)) }

    private func outside(_ close: @escaping () -> Void) -> some View {
        Color.clear.contentShape(.rect).onTapGesture(perform: close).accessibilityLabel("Close").accessibilityAddTraits(.isButton).transition(.identity)
    }

    private var top: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button { store.run { $0.sheet = nil }; menuOpen.toggle() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: s.mode.icon).type(15, .medium, Look.g500)
                            Text(s.mode.title).type(14, .semibold)
                            Image(systemName: "chevron.down").type(11, .semibold, Look.g500)
                        }
                        .padding(.horizontal, 14).frame(height: 40).plate(20, .pop).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel("Tool: \(s.mode.title)")
                    if s.zoom != nil { Pill("Fit", "arrow.up.left.and.arrow.down.right", height: 40, lift: .pop) { store.run { $0.zoom = nil } } }
                }
                if !s.hint.isEmpty {
                    Text(s.hint).type(12.5, .regular, Look.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 7).padding(.horizontal, 12)
                        .plate(12, .none, fill: .white.opacity(0.95), ring: Look.line)
                        .allowsHitTesting(false)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 8) {
                if s.mode == .cursor { Pill("Draw here", "pencil", height: 40, lift: .pop) { store.run { $0.commitCursor() } } }
                if !s.wayBack.isEmpty {
                    Text(s.wayBack).type(14, .semibold, Look.ok).monospacedDigit().padding(.horizontal, 14).frame(height: 40).plate(20, .pop).allowsHitTesting(false)
                        .accessibilityLabel("Back to the start: \(s.wayBack)")
                }
                if let l = s.straightClose { Pill("Close \(SketchFormat.length(l))", "checkmark", .primary, height: 40) { store.run { $0.closeStraight() } } }
            }
            .fixedSize()
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var modes: some View {
        VStack(spacing: 0) {
            ForEach(Sketcher.Mode.allCases, id: \.self) { m in
                Button { menuOpen = false; store.run { $0.pick(m) } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: m.icon).type(15, .medium, Look.muted).frame(width: 20)
                        Text(m.title).type(14, m == s.mode ? .semibold : .medium)
                        Spacer()
                        if m == s.mode { Image(systemName: "checkmark").type(13, .semibold, Look.accent) }
                    }
                    .padding(.horizontal, 10).frame(height: 44)
                }
                .buttonStyle(Press())
                .accessibilityAddTraits(m == s.mode ? .isSelected : [])
            }
        }
        .padding(4).frame(width: 200).plate(14, .pop)
    }

    // MARK: The card at the bottom right

    @ViewBuilder private var sideCard: some View {
        if let p = s.placing {
            side {
                if p.layer != s.doc.layer.id { Pill("Same spot as below", nil, .primary, fills: true) { store.run { $0.placeCopy(at: nil, $0.scale()) } } }
                Pill("Cancel the copy", fills: true) { store.run { $0.placing = nil } }
            }
        } else if let a = s.pickedArea {
            side { area(a) }
        } else if s.mode == .modify, let wall = s.side, let key = s.selectedSide {
            side {
                if let t = s.tapeWords { tape(t) }
                if let w = s.scannedWall { added(w.wall.added) }
                if !s.scanSaid.isEmpty { Text(s.scanSaid).type(12, .regular, Look.muted).padding(.horizontal, 2) }
                if s.shownTape == nil {
                    HStack(spacing: 0) {
                        step("chevron.left", "Shorten by 0.1 foot") { store.run { $0.nudge(-0.1) } }
                        Rectangle().fill(Look.line).frame(width: 1)
                        Text(SketchFormat.length(wall.length)).type(18, .semibold, Look.accent).monospacedDigit().frame(maxWidth: .infinity)
                        Rectangle().fill(Look.line).frame(width: 1)
                        step("chevron.right", "Lengthen by 0.1 foot") { store.run { $0.nudge(0.1) } }
                    }
                    .frame(height: 44).plate(22)
                    HStack(spacing: 8) {
                        Pill(wall.hidden ? "Show number" : "Hide number", size: 13, fills: true) { store.run { $0.setHidden(key, !wall.hidden) } }
                        Pill("Done", "checkmark", .primary) { store.run { $0.selectedSide = nil; $0.input = "" } }
                    }
                }
            }
        } else if let d = s.selectedDimension, let wall = Sketcher.info(s.doc, d) {
            side {
                HStack { Text("Measurement").type(14, .semibold); Spacer(); Text(SketchFormat.length(wall.length)).type(14, .semibold, Look.accent).monospacedDigit() }.padding(.horizontal, 2)
                HStack(spacing: 8) {
                    Pill("Cancel", nil, .ghost, fills: true) { store.run { $0.selectedDimension = nil } }
                    Pill("Hide", fills: true) { store.run { $0.setHidden(d, true) } }
                }
            }
        } else if s.mode == .modify, store.scene.hiddenCount > 0 {
            Pill("Show \(store.scene.hiddenCount) hidden", "eye", lift: .pop) { store.run { $0.showAllMeasurements() } }.padding(4)
        }
    }

    private func side(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6, content: content).padding(8).frame(width: 232).plate(14, .pop)
    }

    private func step(_ icon: String, _ what: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).type(17, .medium, Look.ink2).frame(width: 56, height: 44) }
            .buttonStyle(Press()).buttonRepeatBehavior(.enabled).accessibilityLabel(what)
    }

    /// The tape next to the scan. Nothing changes until one is picked.
    @ViewBuilder private func tape(_ t: (title: String, detail: String, keep: String)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t.title).type(14, .semibold).monospacedDigit()
            Text(t.detail).type(12, .regular, Look.ink2)
        }
        .padding(.horizontal, 2).padding(.top, 2).padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        HStack(spacing: 8) {
            Pill(t.keep, size: 13, fills: true) { store.run { $0.keepScan() } }
            Pill("Use tape", nil, .primary, size: 13, fills: true) { store.run { $0.useTape() } }
        }
    }

    private func added(_ w: WallAdded) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Wall added").type(12, .regular, Look.muted)
                Text(s.addedText).type(12, .semibold).monospacedDigit()
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
            Segments(choices: WallAdded.allCases.map { ($0, $0.title) }, on: w, height: 34, size: 12.5, fills: true) { v in store.run { $0.setAdded(v) } }
        }
        .padding(.leading, 4)
    }

    @ViewBuilder private func area(_ a: SketchArea) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(a.name).type(14, .semibold).lineLimit(1)
            Spacer(minLength: 0)
            Text(SketchFormat.area(store.report.relations.net[a.id] ?? 0) + " sq ft").type(12, .regular, Look.muted).monospacedDigit().fixedSize()
        }
        .padding(.horizontal, 2)
        if let u = s.wallSetup(area: a.id), let mark = a.scan, !s.askingCopy {
            HStack(spacing: 8) {
                Text(mark.title).type(12, .regular, Look.muted).monospacedDigit().lineLimit(1)
                Spacer(minLength: 0)
                Button { walls(u) } label: { Text("Change").type(12.5, .medium, Look.accent).padding(.horizontal, 8).frame(height: 44).contentShape(.rect) }
                    .buttonStyle(Press()).accessibilityLabel("Change the walls").padding(.vertical, -12).padding(.trailing, -8)
            }
            .padding(.horizontal, 2)
        }
        let along = s.touchingCount
        if along > 0, !s.askingCopy {
            Segments(choices: [(true, "Moves alone"), (false, "With \(along) touching")], on: s.alone, height: 34, size: 12.5, fills: true) { v in store.run { $0.alone = v } }
        }
        if s.askingCopy {
            HStack(spacing: 8) {
                Choice(title: "Whole area", on: false) { store.run { $0.startCopy(outlineOnly: false) } }
                Choice(title: "Outline only", on: false) { store.run { $0.startCopy(outlineOnly: true) } }
            }
            Pill("Cancel", nil, .ghost, fills: true) { store.run { $0.askingCopy = false } }
        } else {
            let row = HStack(spacing: 6) {
                Tool("Type", "square.on.circle") { store.run { $0.askType(of: a.id) } }
                if s.mode == .draw { Tool("Modify", "cursorarrow") { store.run { $0.setMode(.modify); $0.selectedArea = a.id } } }
                else { Tool("Copy", "square.on.square") { store.run { $0.askingCopy = true; $0.input = "" } } }
                Tool("Delete", "trash", danger: true) { store.run { $0.deleteArea() } }
            }
            row
            if s.mode == .modify {
                HStack(spacing: 6) {
                    Tool("Turn 45°", "rotate.right") { store.run { $0.spin(.turn45) } }
                    Tool("Flip ↔\u{FE0E}", "arrow.left.and.right.righttriangle.left.righttriangle.right", says: "Flip left to right") { store.run { $0.spin(.leftRight) } }
                    Tool("Flip ↕\u{FE0E}", "arrow.up.and.down.righttriangle.up.righttriangle.down", says: "Flip top to bottom") { store.run { $0.spin(.upDown) } }
                }
            }
        }
    }
}

/// An icon over its word.
private struct Tool: View {
    var title: String, icon: String, danger = false, says: String?, action: () -> Void

    init(_ title: String, _ icon: String, danger: Bool = false, says: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.danger = danger
        self.says = says
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).type(14, .medium, danger ? Look.danger : Look.g500).frame(height: 18)
                Text(title).type(12, .medium, danger ? Look.danger : Look.ink).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).frame(height: 46).plate(10)
        }
        .buttonStyle(Press())
        .accessibilityLabel(says ?? title)
    }
}

private struct ArrowPad: View {
    var slanted: Bool, press: (Double) -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) { key(135, "arrow.up.left", "Draw up and left at 45 degrees"); key(90, "arrow.up", "Draw up"); key(45, "arrow.up.right", "Draw up and right at 45 degrees") }
            HStack(spacing: 4) { key(180, "arrow.left", "Draw left"); Color.clear; key(0, "arrow.right", "Draw right") }
            HStack(spacing: 4) { key(225, "arrow.down.left", "Draw down and left at 45 degrees"); key(270, "arrow.down", "Draw down"); key(315, "arrow.down.right", "Draw down and right at 45 degrees") }
        }
        .frame(width: 134, height: 134)
    }

    @ViewBuilder private func key(_ a: Double, _ icon: String, _ what: String) -> some View {
        let slant = a.truncatingRemainder(dividingBy: 90) != 0
        if slant, !slanted { Color.clear } else {
            Button { press(a) } label: {
                Image(systemName: icon).type(slant ? 16 : 18, .semibold, slant ? Look.ink2 : Look.ink).frame(maxWidth: .infinity, maxHeight: .infinity).plate(10, .key, fill: .white.opacity(0.94))
            }
            .buttonStyle(Press())
            .accessibilityLabel(what)
        }
    }
}

/// The angle key: the last wall and the two ways to turn off it.
private struct AngleCard: View {
    var store: SketchStore

    var body: some View {
        let s = store.s
        HStack(spacing: 12) {
            Canvas { c, _ in
                let mid = CGPoint(x: 75, y: 68)
                func at(_ degrees: Double, _ r: Double) -> CGPoint { let u = SketchGeometry.unit(degrees); return CGPoint(x: mid.x + u.x * r, y: mid.y - u.y * r) }
                func line(_ a: CGPoint, _ b: CGPoint) -> Path { Path { $0.addLines([a, b]) } }
                let h = s.heading, round = StrokeStyle(lineWidth: 3, lineCap: .round)
                c.stroke(line(mid, at(h, 56)), with: .color(Look.subtle), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 5]))
                c.stroke(line(at(h + 180, 56), mid), with: .color(Look.ink), style: round)
                for a in [h + s.turn, h - s.turn] {
                    c.stroke(line(mid, at(a, 46)), with: .color(Look.action), style: round)
                    let head = Path { $0.addLines([at(a, 60), at(a + 10, 46), at(a - 10, 46)]); $0.closeSubpath() }
                    c.fill(head, with: .color(Look.action))
                    c.stroke(head, with: .color(Look.action), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
                c.fill(Path(ellipseIn: CGRect(x: 71, y: 64, width: 8, height: 8)), with: .color(Look.ink))
            }
            .frame(width: 150, height: 136)
            .background(Look.canvas, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
            .onTapGesture { p in
                let u = SketchGeometry.unit(s.heading)
                store.run { $0.pickTurn(left: u.x * (68 - p.y) - u.y * (p.x - 75) >= 0) }
            }
            .accessibilityElement()
            .accessibilityLabel("Which way the wall turns")
            .accessibilityAction(named: "Left") { store.run { $0.pickTurn(left: true) } }
            .accessibilityAction(named: "Right") { store.run { $0.pickTurn(left: false) } }
            VStack(alignment: .leading, spacing: 0) {
                Text(s.doc.layer.chain.isOpen ? "Turn from the last wall" : "No wall yet: turn from straight right").type(12.5, .regular, Look.muted)
                Text(SketchFormat.plain(s.turn) + "°").type(24, .semibold).monospacedDigit()
                Text("Type another angle, then touch a blue arrow.").type(12, .regular, Look.ink2)
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    Pill("Flip to \(SketchFormat.plain(s.flippedTurn))°", size: 13, fills: true) { store.run { $0.flipTurn() } }
                    Pill("Cancel", nil, .ghost, size: 13) { store.run { $0.closeAngle() } }.padding(.horizontal, -8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 136)
        }
        .padding(12)
        .plate(14, .pop)
    }
}

/// Floors, and whether the others show through.
private struct FloorMenu: View {
    var store: SketchStore, scan: () -> Void

    var body: some View {
        let s = store.s
        VStack(alignment: .leading, spacing: 0) {
            Text("Layers").type(12, .medium, Look.muted).padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
            ForEach(s.doc.layers.indices, id: \.self) { i in
                let l = s.doc.layers[i], on = i == s.doc.layerIndex, n = s.doc.onLayer(l.id).count
                Button { store.run { $0.pickLayer(i) } } label: {
                    HStack(spacing: 10) {
                        Text(l.name).type(14, on ? .semibold : .medium).lineLimit(1)
                        Spacer()
                        Text(n == 1 ? "1 area" : "\(n) areas").type(12, .regular, Look.muted)
                        Image(systemName: "checkmark").type(13, .semibold, Look.accent).opacity(on ? 1 : 0)
                    }
                    .padding(.horizontal, 10).frame(height: 44)
                }
                .buttonStyle(Press())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Button { store.run { $0.addLayer() } } label: {
                HStack(spacing: 10) { Image(systemName: "plus").type(14, .medium, Look.accent).frame(width: 16); Text("Add Level \(s.doc.layers.count + 1)").type(14, .medium, Look.accent); Spacer() }
                    .padding(.horizontal, 10).frame(height: 44)
            }
            .buttonStyle(Press())
            Button { store.run { $0.sheet = nil }; scan() } label: {
                HStack(spacing: 10) { Image(systemName: "viewfinder").type(14, .medium, Look.accent).frame(width: 16); Text(s.scanButton).type(14, .medium, Look.accent); Spacer() }
                    .padding(.horizontal, 10).frame(height: 44)
            }
            .buttonStyle(Press())
            Hairline().padding(.horizontal, 10).padding(.vertical, 4)
            Toggle(isOn: Binding(get: { s.showOthers }, set: { v in store.run { $0.showOthers = v } })) { Text("Show the other layers faintly").type(14) }
                .tint(Look.action).padding(.horizontal, 10).frame(minHeight: 44)
        }
        .padding(4).frame(width: 272).plate(14, .pop)
    }
}

private struct Keypad: View {
    var store: SketchStore

    var body: some View {
        GeometryReader { geo in
            let unit = (geo.size.width - 12 - 45) / 10
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    ForEach(1...5, id: \.self) { n in digit("\(n)", unit) }
                    enter.frame(width: unit * 2 + 5)
                    field.frame(width: unit * 3 + 10)
                }
                HStack(spacing: 5) {
                    ForEach(["6", "7", "8", "9", "0"], id: \.self) { digit($0, unit) }
                    key(".", "Point", unit) { $0.press(.point) }
                    key("del", "Delete", unit) { $0.press(.delete) }
                    key("ang", "Angle", unit, on: store.s.angleOpen, dim: store.s.mode != .draw) { $0.press(.angle) }
                    key("undo", "Undo", unit) { $0.press(.undo) }
                    key("redo", "Redo", unit) { $0.press(.redo) }
                }
            }
            .padding(.horizontal, 6)
            .padding(.top, 8)
        }
        .frame(height: 126)
        .background(Look.g100.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Hairline(color: Look.line2) }
    }

    private func digit(_ d: String, _ w: CGFloat) -> some View { key(d, d, w) { $0.press(.digit(d)) } }

    private func key(_ t: String, _ what: String, _ w: CGFloat, on: Bool = false, dim: Bool = false, _ press: @escaping (inout Sketcher) -> Void) -> some View {
        Button { store.run(press) } label: {
            Text(t).font(.system(size: t.count > 1 ? 12.5 : 22, weight: .medium)).foregroundStyle(on ? .white : dim ? Look.subtle : Look.ink)
                .frame(width: w, height: 52).plate(10, .key, fill: on ? Look.accent : .white)
        }
        .buttonStyle(Press())
        .accessibilityLabel(what)
    }

    private var enter: some View {
        let ready = store.s.enterIsReady
        return Button { store.run { $0.enter() } } label: {
            Text("enter").font(.system(size: 15, weight: .semibold)).foregroundStyle(ready ? .white : Look.ink2).frame(maxWidth: .infinity).frame(height: 52)
                .background(ready ? Look.action : Look.line2, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(Press())
    }

    private var field: some View {
        let s = store.s, t = s.fieldText, shape = RoundedRectangle(cornerRadius: 10)
        return Text(t.isEmpty ? s.fieldPlaceholder : t)
            .font(.system(size: 16, weight: t.isEmpty ? .regular : .semibold)).monospacedDigit()
            .foregroundStyle(t.isEmpty ? Look.muted : s.input.isEmpty ? Look.accent : Look.ink)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: 52)
            .background {
                shape.fill(t.isEmpty ? Look.hex(0xe9eaec) : .white).overlay(shape.strokeBorder(t.isEmpty ? .black.opacity(0.04) : Look.action, lineWidth: 1))
                    .background(shape.inset(by: -3).fill(Look.action.opacity(t.isEmpty ? 0 : 0.15)))
            }
            .accessibilityLabel(t.isEmpty ? "Nothing typed" : t)
    }
}

/// Fingers on the sheet. Every finger is passed on as it is; the rules decide what it means.
private struct Fingers: UIViewRepresentable {
    var store: SketchStore

    func makeUIView(context: Context) -> Pad { let v = Pad(); v.isMultipleTouchEnabled = true; v.backgroundColor = .clear; v.store = store; return v }
    func updateUIView(_ v: Pad, context: Context) { v.store = store }

    final class Pad: UIView {
        weak var store: SketchStore?

        private func each(_ touches: Set<UITouch>, _ body: @escaping (inout Sketcher, Int, CGPoint, Double) -> Void) {
            for t in touches { let p = t.location(in: self), id = t.hash, time = t.timestamp; store?.run { body(&$0, id, p, time) } }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { each(touches) { s, id, p, _ in s.touchDown(id, at: p) } }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { each(touches) { s, id, p, _ in s.touchMoved(id, to: p) } }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { each(touches) { s, id, p, time in s.touchUp(id, at: p, time: time) } }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { each(touches) { s, id, _, _ in s.touchCancelled(id) } }
    }
}
#endif
