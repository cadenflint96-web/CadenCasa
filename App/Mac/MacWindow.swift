#if os(macOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

/// What the window shows besides the job: the list, the keys, which field the cursor is in.
@MainActor @Observable
final class MacUI {
    var listOpen = UserDefaults.standard.object(forKey: "listOpen") as? Bool ?? true { didSet { UserDefaults.standard.set(listOpen, forKey: "listOpen") } }
    var showsKeys = false
    var find = ""
    /// Set to put the cursor in a field; the window takes it from here.
    var wanted: Spot?
    /// The field the cursor is in now.
    @ObservationIgnored var spot: Spot?
    var exporting: PDFFile?
    @ObservationIgnored weak var window: NSWindow?

    func findJob() { listOpen = true; wanted = .find }
    /// Gives the keyboard back to the sketch.
    func letGoOfText() { window?.makeFirstResponder(nil) }
    var isTyping: Bool { window?.firstResponder is NSTextView }

    func export(_ library: JobLibrary) { if let e = library.open { exporting = PDFFile(SketchPDF(job: e.job).data) } }
    func newJob(_ library: JobLibrary) { find = ""; listOpen = true; library.newJob(); wanted = .address }
}

/// The Mac window: jobs, sheet, areas.
struct MacWindow: View {
    @Environment(JobLibrary.self) private var library
    @Environment(MacUI.self) private var ui
    @FocusState private var spot: Spot?
    @State private var keys = MacKeys()

    var body: some View {
        @Bindable var ui = ui
        VStack(spacing: 0) {
            MacBar()
            HStack(spacing: 0) {
                MacJobs(focus: $spot)
                Rectangle().fill(Look.line).frame(width: 1)
                if let job = library.open, let store = library.sketch {
                    MacSheet(store: store).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Rectangle().fill(Look.line).frame(width: 1)
                    MacPanel(job: job, store: store, focus: $spot).frame(width: 336).id(job.id)
                } else {
                    VStack(spacing: 12) {
                        if library.isLoaded {
                            Text(library.jobs.isEmpty ? "No jobs yet" : "No job open").type(15, .semibold)
                            Pill("New Job", "plus", .primary) { ui.newJob(library) }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white)
                }
            }
        }
        .frame(minWidth: 1120, minHeight: 640)
        .background(Look.canvas)
        .ignoresSafeArea()
        .background(WindowSetup(ui: ui))
        .onAppear { keys.start(ui, library) }
        .onDisappear { keys.stop() }
        .onChange(of: ui.wanted) { _, new in
            guard let new else { return }
            ui.wanted = nil
            // a moment later, as the field may only now be appearing
            Task { try? await Task.sleep(for: .milliseconds(40)); spot = new }
        }
        .onChange(of: spot) { _, new in ui.spot = new }
        // there is always a job on the sheet when there are any
        .onChange(of: library.isLoaded && library.openID == nil && !library.jobs.isEmpty, initial: true) { _, none in if none { library.open(library.jobs.first?.id) } }
        .fileExporter(isPresented: Binding(get: { ui.exporting != nil }, set: { if !$0 { ui.exporting = nil } }), document: ui.exporting, contentType: .pdf,
                      defaultFilename: library.open.map { SketchPDF.name($0.job) }) { r in
            if case let .failure(error) = r { library.problem = "The PDF couldn’t be saved: \(error.localizedDescription)" }
        }
    }
}

// MARK: The bar

private struct MacBar: View {
    @Environment(JobLibrary.self) private var library
    @Environment(MacUI.self) private var ui

    var body: some View {
        let job = library.open?.job, store = library.sketch
        HStack(spacing: 4) {
            IconButton(icon: "sidebar.left", says: ui.listOpen ? "Close the job list" : "Open the job list") { ui.listOpen.toggle() }
                .help((ui.listOpen ? "Close the job list" : "Open the job list") + " (⌘\\)")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let job {
                    Text(job.street).type(15, .semibold).lineLimit(1).layoutPriority(1).accessibilityAddTraits(.isHeader)
                    Text([job.city, job.orderNumber].filter { !$0.isEmpty }.joined(separator: " · ")).type(13, .regular, Look.muted).lineLimit(1)
                }
            }
            .padding(.leading, 8)
            Spacer(minLength: 12)
            if let store {
                IconButton(icon: "arrow.uturn.backward", says: "Undo", tint: store.s.canUndo ? Look.ink2 : Look.subtle) { store.run { $0.undo() } }.help("Undo (⌘Z)")
                IconButton(icon: "arrow.uturn.forward", says: "Redo", tint: store.s.canRedo ? Look.ink2 : Look.subtle) { store.run { $0.redo() } }.help("Redo (⇧⌘Z)")
                Pill("Export PDF", "doc", .primary) { ui.export(library) }.help("Export PDF (⌘E)").padding(.leading, 8)
                    .disabled(store.s.doc.areas.isEmpty).opacity(store.s.doc.areas.isEmpty ? 0.45 : 1)
            }
        }
        .padding(.leading, 88) // the window's own buttons
        .padding(.trailing, 12)
        .frame(height: 52)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

// MARK: The jobs

private struct MacJobs: View {
    @Environment(JobLibrary.self) private var library
    @Environment(MacUI.self) private var ui
    var focus: FocusState<Spot?>.Binding
    @State private var deleting: JobFolder.Entry?

    var body: some View {
        @Bindable var ui = ui
        let wide = ui.listOpen, jobs = library.found(ui.find)
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Button { ui.newJob(library) } label: {
                    HStack(spacing: 0) {
                        Image(systemName: "plus").type(14, .semibold, .white).frame(width: 40)
                        if wide { Text("New Job").type(14, .medium, .white).frame(maxWidth: .infinity, alignment: .leading) }
                    }
                    .frame(height: 40).frame(maxWidth: wide ? .infinity : 40)
                    .background(Look.action, in: .capsule)
                }
                .buttonStyle(Press()).help("New Job (⌘N)").accessibilityLabel("New Job")
                if wide {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").type(13, .medium, Look.g500)
                        TextField("", text: $ui.find, prompt: .hint("Find a job")).type(14).focused(focus, equals: .find).accessibilityLabel("Find a job by its address")
                            .onSubmit {
                                if let first = library.found(ui.find).first { library.open(first.id) }
                                ui.find = ""
                                focus.wrappedValue = nil
                            }
                        Text("⌘K").type(12, .regular, Look.muted).accessibilityHidden(true)
                    }
                    .fieldLook(focus.wrappedValue == .find) { focus.wrappedValue = .find }
                } else {
                    IconButton(icon: "magnifyingglass", says: "Find a job", size: 14, side: 40, tint: Look.muted) { ui.findJob() }
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Look.line2)).help("Find a job (⌘K)")
                }
            }
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(jobs) { j in
                        Button { library.open(j.id) } label: { MacJobRow(job: j.job, sum: library.summary(j.id), on: j.id == library.openID, wide: wide) }
                            .buttonStyle(Press())
                            .help(j.job.address.isEmpty ? "New job" : j.job.address)
                            .contextMenu { Button("Delete…") { deleting = j } }
                    }
                    if jobs.isEmpty, !library.jobs.isEmpty { Text("No job matches.").type(13, .regular, Look.muted).frame(maxWidth: .infinity, alignment: .leading).padding(8) }
                }
                .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 12)
            }
        }
        .frame(width: wide ? 248 : 64)
        .confirmationDialog("Delete “\(deleting?.job.street ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { j in
            Button("Move to Trash", role: .destructive) { library.delete(j.id) }
        } message: { _ in Text("Its sketch and details go to the Trash.") }
    }
}

private struct MacJobRow: View {
    var job: Job, sum: JobLibrary.Summary, on: Bool, wide: Bool

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if sum.isDrawn, let doc = job.sketch { SketchPicture(doc, layer: doc.layers[0].id, padding: 5) }
                else { Image(systemName: "ruler").type(13, .regular, Look.g500) }
            }
            .frame(width: 40, height: 40)
            .background(Look.g100, in: .rect(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if sum.toCheck > 0, !wide { Circle().fill(Look.warnDot).strokeBorder(Look.canvas, lineWidth: 2).frame(width: 10, height: 10).offset(x: 2, y: -2) }
            }
            if wide {
                VStack(alignment: .leading, spacing: 0) {
                    Text(job.street).type(14, .semibold).lineLimit(1)
                    Text(line).type(12, .regular, Look.muted).monospacedDigit().lineLimit(1)
                    if sum.toCheck > 0 { Label("\(sum.toCheck) to check", systemImage: "exclamationmark.triangle").labelStyle(CloseLabel()).type(12, .medium, Look.warn) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(4)
        .frame(minHeight: 48)
        .background { if on { Color.clear.plate(10, .key) } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var line: String {
        [job.inspectionDate?.formatted(.dateTime.month(.abbreviated).day()) ?? "", sum.isDrawn ? SketchFormat.area(sum.gla) + " sq ft" : "Not drawn yet"].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct CloseLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 4) { configuration.icon; configuration.title } }
}

// MARK: The sheet

private struct MacSheet: View {
    var store: SketchStore
    @Environment(MacUI.self) private var ui
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let s = store.s
        GeometryReader { geo in
            ZStack {
                SketchSheet(store.scene, hover: store.hoverLine)
                Mouse(store: store).accessibilityLabel("Sketch")
                HStack(alignment: .top, spacing: 12) {
                    tools(keys: geo.size.width > 680).layoutPriority(1)
                    Spacer(minLength: 0)
                    ViewThatFits(in: .horizontal) { levels; levelMenu }
                }
                .padding(12).frame(maxHeight: .infinity, alignment: .top)
                VStack(alignment: .leading, spacing: 22) {
                    if ui.showsKeys { KeyList { ui.showsKeys = false }.transition(still ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .bottomLeading))) }
                    else if s.mode == .modify, store.scene.hiddenCount > 0 {
                        Pill("Show \(store.scene.hiddenCount) hidden", "eye", size: 13, lift: .pop) { store.run { $0.showAllMeasurements() } }
                    }
                    IconButton(icon: "keyboard", says: "Keyboard shortcuts", side: 36) { ui.showsKeys.toggle() }.plate(18, .pop).help("Keyboard shortcuts (?)")
                }
                .padding(.leading, 12).padding(.bottom, 22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                zoom.padding(.trailing, 12).padding(.bottom, 22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                MacHintBar(store: store).frame(width: max(280, min(720, geo.size.width - 252))).padding(.bottom, 12).frame(maxHeight: .infinity, alignment: .bottom)
                if !s.toast.isEmpty { ToastView(text: s.toast, tone: s.toastTone, width: 520).padding(.top, 60).frame(maxHeight: .infinity, alignment: .top).transition(.opacity) }
            }
            .onChange(of: geo.size, initial: true) { _, size in store.resize(size) }
            .onChange(of: ObjectIdentifier(store)) { store.resize(geo.size) }
        }
        .background(.white)
        .clipped()
        .animation(.easeOut(duration: 0.16), value: ui.showsKeys)
        .animation(.easeOut(duration: 0.2), value: s.toast)
    }

    private func segment(_ title: String, icon: String? = nil, key: String? = nil, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).type(13, .medium, on ? Look.accent : Look.muted) }
                Text(title).type(13, .medium, on ? Look.ink : Look.muted).lineLimit(1).fixedSize()
                if let key { Text(key).type(11, .medium, Look.muted).fixedSize().accessibilityHidden(true) }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background { if on { Color.clear.plate(10, .key) } }
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func track(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 0, content: content).padding(2).background(Look.g100, in: .rect(cornerRadius: 12))
    }

    /// The letters go where the window is narrow; the keys still work.
    private func tools(keys: Bool) -> some View {
        track {
            ForEach(Sketcher.Mode.allCases, id: \.self) { m in
                segment(m.title, icon: m.icon, key: keys ? String(m.title.prefix(1)) : nil, on: m == store.s.mode) {
                    store.run { $0.leaveAndPick(m) }
                    if m == .labels { ui.wanted = .label }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Tools")
    }

    private var levels: some View {
        let s = store.s
        return track {
            ForEach(s.doc.layers.indices, id: \.self) { i in
                segment(s.doc.layers[i].name, on: i == s.doc.layerIndex) { store.run { $0.leaveQuestion(); $0.pickLayer(i) } }
            }
            IconButton(icon: "plus", says: "Add Level \(s.doc.layers.count + 1)", size: 13, tint: Look.muted) { store.run { $0.leaveQuestion(); $0.addLayer() } }.help("Add Level \(s.doc.layers.count + 1)")
            if s.doc.layers.count > 1 { ghost }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Levels")
    }

    private var ghost: some View {
        let on = store.s.showOthers
        return IconButton(icon: "square.3.layers.3d", says: on ? "Hide the other levels" : "Show the other levels faintly", size: 13, tint: on ? Look.accent : Look.muted) { store.run { $0.showOthers.toggle() } }
            .help(on ? "Hide the other levels" : "Show the other levels faintly")
    }

    /// The same, where there is no room for every level side by side.
    private var levelMenu: some View {
        let s = store.s
        return track {
            Menu {
                ForEach(s.doc.layers.indices, id: \.self) { i in Button(s.doc.layers[i].name) { store.run { $0.leaveQuestion(); $0.pickLayer(i) } } }
                Divider()
                Button("Add Level \(s.doc.layers.count + 1)") { store.run { $0.leaveQuestion(); $0.addLayer() } }
            } label: { Text(s.doc.layer.name).type(13, .medium) }
                .menuStyle(.button).buttonStyle(.plain).padding(.horizontal, 10).frame(height: 32).plate(10, .key).fixedSize()
            if s.doc.layers.count > 1 { ghost }
        }
    }

    private var zoom: some View {
        HStack(spacing: 0) {
            IconButton(icon: "minus", says: "Zoom out", size: 13, side: 36) { store.run { $0.zoom(by: 0.8) } }.help("Zoom out (⌘−)")
            Button { store.run { $0.zoom = nil } } label: { Text("Fit").type(13, .medium).padding(.horizontal, 4).frame(height: 36) }.buttonStyle(Press()).help("See the whole sketch (⌘0)")
            IconButton(icon: "plus", says: "Zoom in", size: 13, side: 36) { store.run { $0.zoom(by: 1.25) } }.help("Zoom in (⌘+)")
        }
        .plate(18, .pop)
    }
}

private struct MacHintBar: View {
    var store: SketchStore

    var body: some View {
        let s = store.s, field = s.mode != .labels && s.question == nil
        HStack(spacing: 12) {
            if field {
                let t = s.fieldText, shape = RoundedRectangle(cornerRadius: 10)
                Text(t.isEmpty ? s.fieldPlaceholder : t)
                    .type(16, t.isEmpty ? .regular : .semibold, t.isEmpty ? Look.muted : s.input.isEmpty ? Look.accent : Look.ink)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
                    .frame(width: 124, height: 36, alignment: .leading)
                    .background {
                        shape.fill(t.isEmpty ? Look.field : .white).overlay(shape.strokeBorder(t.isEmpty ? .black.opacity(0.04) : Look.action))
                            .background(shape.inset(by: -3).fill(Look.action.opacity(t.isEmpty ? 0 : 0.15)))
                    }
                    .accessibilityLabel(t.isEmpty ? "Nothing typed" : t)
            }
            Text(s.hint).type(13, .regular, Look.ink2).lineLimit(2).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
            if !s.wayBack.isEmpty { Text(s.wayBack).type(13, .semibold, Look.ok).monospacedDigit().fixedSize().help("Still to go, back to the start") }
            if let l = s.straightClose { Pill("Close \(SketchFormat.length(l))", "checkmark", .primary, height: 36) { store.run { $0.closeStraight() } }.fixedSize().help("Close with one straight wall (Space)") }
            if field {
                let ready = s.enterIsReady
                Button { store.run { $0.enter() } } label: {
                    HStack(spacing: 6) { Text("Return"); Image(systemName: "return").font(.system(size: 11, weight: .semibold)) }
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(ready ? .white : Look.ink2)
                        .padding(.leading, 14).padding(.trailing, 12).frame(height: 36)
                        .background(ready ? Look.action : Look.line2, in: .capsule)
                }
                .buttonStyle(Press()).fixedSize()
            }
        }
        .padding(.horizontal, 10).frame(height: 56).plate(14, .pop)
    }
}

/// The list behind the keyboard button.
private struct KeyList: View {
    var close: () -> Void
    private static let groups: [(String, [(String, String)])] = [
        ("Draw", [("A 30′ wall to the right", "30 → Return"), ("Jump to the next red dot", "→"), ("45°: two arrows together", "↑ →"), ("One angled wall from two legs", "10 ↓ 9 ←"),
                  ("Another angle", "10 A"), ("Close with one straight wall", "Space"), ("Start somewhere else", "Return")]),
        ("Change", [("New length", "28 Return"), ("Move a wall or an area", "2 ↑"), ("Next wall or area", "Tab"), ("Hide the number", "H"), ("Type of area", "T"), ("Turn 45°", "R"),
                    ("Copy an area", "⌘C"), ("Delete an area", "Delete"), ("Let go", "Esc")]),
        ("Window", [("Undo, redo", "⌘Z ⇧⌘Z"), ("See the whole sketch", "⌘0"), ("Find a job", "⌘K"), ("Job list", "⌘\\"), ("Export PDF", "⌘E")]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Keyboard").type(13, .semibold).accessibilityAddTraits(.isHeader); Spacer(); IconButton(icon: "xmark", says: "Close", size: 13, tint: Look.muted, action: close).padding(.trailing, -8) }.frame(height: 36)
            ForEach(Self.groups, id: \.0) { title, rows in
                Text(title).type(12, .regular, Look.muted).padding(.top, 8).padding(.bottom, 2)
                ForEach(rows, id: \.0) { what, caps in
                    HStack(spacing: 4) {
                        Text(what).type(13)
                        Spacer(minLength: 8)
                        ForEach(Array(caps.split(separator: " ").enumerated()), id: \.offset) { Cap(String($0.element)) }
                    }
                    .frame(height: 25)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 14).frame(width: 332).plate(14, .pop)
    }
}
#endif
