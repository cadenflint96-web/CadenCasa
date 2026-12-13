#if os(macOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// The right side: the living area on top; below it the areas, the labels, or the question.
struct MacPanel: View {
    var job: JobFolder.Entry, store: SketchStore
    var focus: FocusState<Spot?>.Binding
    /// The walls of a scanned area that are being changed.
    @State private var walls: Sketcher.ScanSetup?

    var body: some View {
        let s = store.s
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Living area (GLA)").type(12.5, .regular, Look.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(SketchFormat.area(store.report.gla)).type(24, .semibold).monospacedDigit()
                        Text("sq ft").type(14, .regular, Look.muted)
                    }
                }
                Spacer()
                Text(store.report.roomCounts).type(12, .regular, Look.muted).lineLimit(1).padding(.bottom, 5)
            }
            .padding(.horizontal, 20).padding(.bottom, 9)
            .frame(height: 72, alignment: .bottom)
            .overlay(alignment: .bottom) { Hairline() }
            if let q = s.question { question(q) } else if s.mode == .labels { LabelPicker(store: store, focus: focus) } else { areas }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func question(_ q: Sketcher.Question) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("What is this area?").type(15, .semibold).accessibilityAddTraits(.isHeader)
                    Text(SketchFormat.area(store.report.relations.net[q.id] ?? 0) + " sq ft").type(12, .regular, Look.muted).monospacedDigit()
                }
                Spacer()
                IconButton(icon: "xmark", says: "Close", size: 13, tint: Look.muted) { store.run { $0.leaveQuestion() } }.help("Esc")
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 12)
            .overlay(alignment: .bottom) { Hairline() }
            ScrollView { QuestionForm(store: store, q: q, focus: focus).padding(.horizontal, 20).padding(.vertical, 16) }
            QuestionFoot(store: store, q: q).padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 12).background(Look.canvas).overlay(alignment: .top) { Hairline() }
        }
        .background(.white)
    }

    private var areas: some View {
        let doc = store.s.doc
        return ScrollView {
            VStack(spacing: 12) {
                picked
                ForEach(store.warnings) { w in
                    // there is no scanner in a Mac
                    let scan = w.target == .scan
                    WarningRow(title: w.title, detail: scan ? w.detail + " Finish it on the iPhone." : w.detail, button: scan ? nil : w.button, small: true) { store.run { $0.follow(w.target) } }
                }
                if doc.areas.isEmpty { details; list } else { list; details }
            }
            .padding(12)
        }
    }

    private var details: some View { JobDetails(job: job, focus: focus).padding(16).card() }

    private var list: some View {
        let doc = store.s.doc
        return VStack(alignment: .leading, spacing: 0) {
            Text("Areas").type(13, .semibold).padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            if doc.areas.isEmpty { Text("Nothing drawn yet.").type(13, .regular, Look.muted).padding(.horizontal, 16).padding(.bottom, 16) }
            ForEach(store.report.parts.filter { !$0.rows.isEmpty }) { part in
                if part.group != .living {
                    HStack(spacing: 12) { Text(part.group.title); Spacer(); Text(SketchFormat.area(part.total)).monospacedDigit() }
                        .type(12, .regular, Look.muted)
                        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 6)
                        .background(Look.canvas)
                        .overlay(alignment: .top) { Hairline() }
                }
                ForEach(part.rows) { row in
                    let on = store.s.selectedArea == row.area.id
                    Button { store.run { $0.show(area: row.area.id) } } label: {
                        HStack(spacing: 10) {
                            AreaPicture(row.area, cuts: doc.cuts(in: row.area), isLiving: part.group == .living).frame(width: 36, height: 36)
                            VStack(alignment: .leading, spacing: 0) { Text(row.area.name).type(14).lineLimit(1); Text(row.detail).type(12, .regular, Look.muted).lineLimit(1) }
                            Spacer(minLength: 0)
                            Text(SketchFormat.area(row.squareFeet)).type(14).monospacedDigit()
                        }
                        .padding(.vertical, 6).padding(.leading, 12).padding(.trailing, 16)
                        .background(on ? Look.accentSoft : .white)
                        .overlay(alignment: .top) { Hairline() }
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if !store.report.otherRoomCounts.isEmpty {
                Text(store.report.otherRoomCounts).type(12, .regular, Look.muted).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16).padding(.vertical, 10).overlay(alignment: .top) { Hairline() }
            }
        }
        .clipShape(.rect(cornerRadius: 14))
        .card()
    }

    // MARK: What is picked

    private func block(_ spacing: CGFloat = 12, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: spacing, content: content).padding(16).card()
    }

    private func title(_ t: String) -> some View { Text(t).type(15, .semibold).lineLimit(1).accessibilityAddTraits(.isHeader) }

    @ViewBuilder private var picked: some View {
        let s = store.s
        if let a = s.pickedArea { area(a) }
        if let p = s.placing {
            block(8) {
                Text("Place the copy").type(13, .semibold)
                Text("Click the spot on the sketch. To put it on another level, pick the level first.").type(13, .regular, Look.ink2).fixedSize(horizontal: false, vertical: true)
                if p.layer != s.doc.layer.id { Pill("Same spot as below", nil, .primary, fills: true) { store.run { $0.placeCopy(at: nil, $0.scale()) } } }
                Pill("Cancel", fills: true) { store.run { $0.placing = nil } }
            }
        }
        if s.mode == .modify, let wall = s.side, let key = s.selectedSide {
            block {
                title(s.doc.areas.first { $0.id == key.area }.map { "Wall of \($0.name)" } ?? "Wall of the open outline")
                HStack(spacing: 8) {
                    HStack(spacing: 0) {
                        IconButton(icon: "chevron.left", says: "Shorten by 0.1 foot", side: 36) { store.run { $0.nudge(-0.1) } }.buttonRepeatBehavior(.enabled).help("0.1′ shorter")
                        Rectangle().fill(Look.line).frame(width: 1)
                        Text(SketchFormat.length(wall.length)).type(16, .semibold, Look.accent).monospacedDigit().lineLimit(1).frame(maxWidth: .infinity)
                        Rectangle().fill(Look.line).frame(width: 1)
                        IconButton(icon: "chevron.right", says: "Lengthen by 0.1 foot", side: 36) { store.run { $0.nudge(0.1) } }.buttonRepeatBehavior(.enabled).help("0.1′ longer")
                    }
                    .frame(height: 36).plate(18)
                    Pill(wall.hidden ? "Show number" : "Hide number", height: 36, size: 13) { store.run { $0.setHidden(key, !wall.hidden) } }.fixedSize().help("H")
                }
                if let t = s.tapeWords {
                    Hairline()
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.title).type(14, .semibold).monospacedDigit()
                            Text(t.detail).type(13, .regular, Look.ink2)
                        }
                        .accessibilityElement(children: .combine)
                        HStack(spacing: 8) {
                            Pill(t.keep, size: 13, fills: true) { store.run { $0.keepScan() } }
                            Pill("Use tape", nil, .primary, size: 13, fills: true) { store.run { $0.useTape() } }
                        }
                    }
                }
                if let w = s.scannedWall {
                    HStack(spacing: 12) {
                        (Text("Wall added ").foregroundStyle(Look.muted) + Text(s.addedText).fontWeight(.semibold)).type(13).monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
                        Segments(choices: WallAdded.allCases.map { ($0, $0.title) }, on: w.wall.added, height: 28, fills: true) { v in store.run { $0.setAdded(v) } }.frame(width: 168)
                    }
                }
                if !s.scanSaid.isEmpty { Text(s.scanSaid).type(12, .regular, Look.muted) }
            }
        }
        if let d = s.selectedDimension, let wall = Sketcher.info(s.doc, d) {
            HStack(spacing: 6) {
                title("Measurement")
                Text(SketchFormat.length(wall.length)).type(15, .semibold, Look.accent).monospacedDigit()
                Spacer()
                Pill("Hide", size: 13) { store.run { $0.setHidden(d, true) } }.help("H")
            }
            .padding(16).card()
        }
    }

    private func area(_ a: SketchArea) -> some View {
        let s = store.s, along = s.touchingCount, columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        return block {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title(a.name)
                Spacer(minLength: 0)
                Text(SketchFormat.area(store.report.relations.net[a.id] ?? 0) + " sq ft").type(13, .regular, Look.muted).monospacedDigit().fixedSize()
            }
            if along > 0, !s.askingCopy {
                Segments(choices: [(true, "Moves alone"), (false, "With \(along) touching")], on: s.alone, fills: true) { v in store.run { $0.alone = v } }
            }
            if s.askingCopy {
                HStack(spacing: 8) {
                    Choice(title: "Whole area", on: false, size: 13) { store.run { $0.startCopy(outlineOnly: false) } }
                    Choice(title: "Outline only", on: false, size: 13) { store.run { $0.startCopy(outlineOnly: true) } }
                }
                Pill("Cancel", nil, .ghost, size: 13, fills: true) { store.run { $0.askingCopy = false } }
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    MacTool("Type", "square.on.circle", tip: "T") { store.run { $0.askType(of: a.id) } }
                    if s.mode == .draw { MacTool("Modify", "cursorarrow", tip: "M") { store.run { $0.setMode(.modify); $0.selectedArea = a.id } } }
                    else { MacTool("Copy", "square.on.square", tip: "⌘C") { store.run { $0.askingCopy = true; $0.input = "" } } }
                    MacTool("Delete", "trash", tip: "Delete", tint: Look.danger) { store.run { $0.deleteArea() } }
                    if s.mode == .modify {
                        MacTool("45°", "rotate.right", tip: "Turn 45 degrees (R)") { store.run { $0.spin(.turn45) } }
                        MacTool("Flip ↔\u{FE0E}", "arrow.left.and.right.righttriangle.left.righttriangle.right", tip: "Flip left to right") { store.run { $0.spin(.leftRight) } }
                        MacTool("Flip ↕\u{FE0E}", "arrow.up.and.down.righttriangle.up.righttriangle.down", tip: "Flip top to bottom") { store.run { $0.spin(.upDown) } }
                    }
                }
                if let now = s.wallSetup(area: a.id), let mark = a.scan { scanned(now, mark) }
            }
        }
    }

    /// "Scanned, 5.5″ walls", and the same questions as before the scan to change them.
    @ViewBuilder private func scanned(_ now: Sketcher.ScanSetup, _ mark: AreaScan) -> some View {
        let open = walls?.purpose == now.purpose
        HStack(spacing: 8) {
            Text(mark.title).type(13, .regular, Look.muted).monospacedDigit()
            Spacer(minLength: 0)
            if !open { Button { walls = now } label: { Text("Change").type(13, .medium, Look.accent).padding(.horizontal, 8).frame(height: 28).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Change the walls").padding(.vertical, -5).padding(.trailing, -8) }
        }
        if open, let u = walls {
            Hairline()
            ScanSetupForm(sketch: store.s, u: Binding(get: { walls ?? u }, set: { walls = $0 }))
            HStack(spacing: 8) {
                Spacer()
                Pill("Cancel", size: 13) { walls = nil }
                Pill(u.button, nil, .primary, size: 13) { store.run { $0.use(u) }; walls = nil }.opacity(u.missing.isEmpty ? 1 : 0.5).disabled(!u.missing.isEmpty)
            }
        }
    }
}

/// An icon beside its word.
private struct MacTool: View {
    var title: String, icon: String, tip: String, tint: Color, action: () -> Void

    init(_ title: String, _ icon: String, tip: String, tint: Color = Look.ink, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tip = tip
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).type(13, .medium, tint == Look.ink ? Look.g500 : tint)
                Text(title).type(13, .medium, tint).lineLimit(1).fixedSize()
            }
            .frame(maxWidth: .infinity).frame(height: 36).plate(10)
        }
        .buttonStyle(Press())
        .help(tip)
        .accessibilityLabel(title.hasPrefix("Flip") ? tip : title)
    }
}
#endif
