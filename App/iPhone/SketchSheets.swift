#if os(iOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// A sheet with a title bar and a foot, as tall as what is in it. In the title bar: a close button, or a word to press.
struct Panel<Content: View, Foot: View>: View {
    var title: String, sub: String, close: (() -> Void)?, side: (title: String, action: () -> Void)?
    @ViewBuilder var content: Content
    @ViewBuilder var foot: Foot
    @State private var tall: CGFloat = 560
    @State private var footTall: CGFloat = 69

    init(title: String, sub: String, side: (title: String, action: () -> Void)? = nil, close: (() -> Void)? = nil, @ViewBuilder content: () -> Content, @ViewBuilder foot: () -> Foot) {
        self.title = title
        self.sub = sub
        self.side = side
        self.close = close
        self.content = content()
        self.foot = foot()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).type(15, .semibold).accessibilityAddTraits(.isHeader)
                    if !sub.isEmpty { Text(sub).type(12, .regular, Look.muted).monospacedDigit() }
                }
                Spacer()
                if let side { Button(action: side.action) { Text(side.title).type(13, .medium, Look.accent).padding(.horizontal, 10).frame(height: 44) }.buttonStyle(Press()) }
                if let close { Button(action: close) { Image(systemName: "xmark").type(15, .medium, Look.muted).frame(width: 44, height: 44) }.buttonStyle(Press()).accessibilityLabel("Close") }
            }
            .frame(minHeight: 44)
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 8)
            .overlay(alignment: .bottom) { Hairline() }
            ScrollView { content.padding(16).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 } }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            if Foot.self != EmptyView.self {
                foot.padding(.horizontal, 16).padding(.vertical, 12).background(Look.canvas.ignoresSafeArea(edges: .bottom)).overlay(alignment: .top) { Hairline() }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footTall = $0 }
            }
        }
        .background(.white)
        .presentationDetents([.height(tall + 61 + (Foot.self == EmptyView.self ? 0 : footTall))])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(20)
        .presentationBackground(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .preferredColorScheme(.light)
    }
}

struct QuestionSheet: View {
    var store: SketchStore
    /// Kept while the sheet slides away.
    @State private var last: Sketcher.Question?
    @FocusState private var spot: Spot?

    var body: some View {
        let q = store.s.question ?? last
        Group {
            if let q {
                Panel(title: "What is this area?", sub: SketchFormat.area(store.report.relations.net[q.id] ?? 0) + " sq ft", close: { store.run { $0.leaveQuestion() } }) {
                    QuestionForm(store: store, q: q, focus: $spot)
                } foot: { QuestionFoot(store: store, q: q) }
            }
        }
        .onChange(of: store.s.question, initial: true) { _, new in if let new { last = new } }
    }
}

/// Level, kind of home and walls: before a scan, or to change them later.
struct SetupSheet: View {
    @Environment(JobLibrary.self) private var library
    @State var u: Sketcher.ScanSetup
    var done: (Sketcher.ScanSetup?) -> Void

    var body: some View {
        Panel(title: u.title, sub: "", close: { done(nil) }) { if let s = library.sketch?.s { ScanSetupForm(sketch: s, u: $u) } } foot: {
            HStack(spacing: 8) {
                Text(u.stillNeeded).type(12, .medium, Look.warn).frame(maxWidth: .infinity, alignment: .leading)
                Pill(u.button, nil, .primary, size: 15) { done(u) }.opacity(u.missing.isEmpty ? 1 : 0.5).disabled(!u.missing.isEmpty)
            }
        }
    }
}

struct TotalsSheet: View {
    var store: SketchStore, street: String
    var scan: () -> Void

    var body: some View {
        let r = store.report, doc = store.s.doc
        Panel(title: "Area totals", sub: street, close: close) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(r.warnings) { w in WarningRow(title: w.title, detail: w.detail, button: w.button) { store.run { $0.sheet = nil; $0.follow(w.target) }; if w.target == .scan { scan() } } }
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Living area (GLA)").type(12.5, .regular, Look.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(SketchFormat.area(r.gla)).type(30, .semibold).monospacedDigit()
                            Text("sq ft").type(14, .regular, Look.muted)
                        }
                    }
                    Spacer()
                    Text(r.roomCounts).type(12, .regular, Look.muted).padding(.bottom, 6)
                }
                if !r.otherRoomCounts.isEmpty { Text(r.otherRoomCounts).type(12, .regular, Look.muted).fixedSize(horizontal: false, vertical: true) }
                ForEach(r.parts.filter { !$0.rows.isEmpty }) { part in
                    VStack(spacing: 0) {
                        if part.group != .living {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(part.group.title).type(13, .semibold)
                                    if !part.group.note.isEmpty { Text(part.group.note).type(12, .regular, Look.muted) }
                                }
                                Spacer()
                                Text(SketchFormat.area(part.total)).type(14, .semibold).monospacedDigit()
                            }
                            .padding(.vertical, 10).padding(.horizontal, 12).background(Look.canvas)
                        }
                        ForEach(part.rows) { row in
                            if part.group != .living || row.id != part.rows.first?.id { Hairline() }
                            HStack(spacing: 12) {
                                AreaPicture(row.area, cuts: doc.cuts(in: row.area), isLiving: part.group == .living).frame(width: 40, height: 40)
                                VStack(alignment: .leading, spacing: 0) { Text(row.area.name).type(14); Text(row.detail).type(12, .regular, Look.muted) }
                                Spacer()
                                Text(SketchFormat.area(row.squareFeet)).type(14).monospacedDigit()
                            }
                            .padding(.vertical, 8).padding(.leading, 8).padding(.trailing, 12)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Look.line))
                }
            }
        } foot: {
            HStack { Spacer(); Pill("Done", "checkmark", .primary, action: close) }
        }
    }

    private func close() { store.run { $0.sheet = nil } }
}

/// Takes the keypad's place while labels are being put down.
struct LabelsPanel: View {
    var store: SketchStore
    var focus: FocusState<Spot?>.Binding

    var body: some View {
        LabelPicker(store: store, focus: focus)
            // with the keyboard up there is less room: the sheet keeps its share
            .frame(height: focus.wrappedValue == .label ? 190 : 296)
            .background(Look.canvas.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Hairline(color: Look.line2) }
    }
}
#endif
