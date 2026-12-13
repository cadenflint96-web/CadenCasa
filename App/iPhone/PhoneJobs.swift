#if os(iOS)
import CadenCasaCore
import CadenCasaSketch
import SwiftUI

enum Screen: Hashable { case job, sketch, scan }

struct PhoneRoot: View {
    @Environment(JobLibrary.self) private var library
    @State private var path: [Screen] = []
    /// The questions before a scan, or about the walls of one.
    @State private var setup: Sketcher.ScanSetup?
    @State private var cantScan = false

    var body: some View {
        NavigationStack(path: $path) {
            JobsScreen { library.open($0); path = [.job] } new: { library.newJob(); path = [.job] }
                .navigationDestination(for: Screen.self) { screen in
                    if let job = library.open, let sketch = library.sketch {
                        switch screen {
                        case .job: JobScreen(job: job, sketch: sketch, draw: { path.append(.sketch) }, scan: { scan(sketch) })
                        case .sketch: SketchScreen(job: job, store: sketch, back: { path.removeLast() }, scan: { scan(sketch) }, walls: { setup = $0 })
                        case .scan: ScanScreen(store: sketch, setup: $setup, save: { library.save() }) { toSketch in path = toSketch ? [.job, .sketch] : [.job] }
                        }
                    }
                }
        }
        .sheet(item: $setup) { u in
            SetupSheet(u: u) { done in
                setup = nil
                guard let done, let sketch = library.sketch else { return }
                sketch.run { $0.use(done) }
                library.save()
                if done.purpose == .start, sketch.s.doc.scan != nil { path.append(.scan) }
            }
        }
        .alert("This iPhone can’t scan rooms", isPresented: $cantScan) {} message: { Text("Scanning needs an iPhone Pro with a LiDAR scanner. You can still type in the measurements.") }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onChange(of: path) { _, new in
            guard new.isEmpty else { return }
            library.save()
            // closed once its page has slid away, so it does not go blank on the way
            Task { try? await Task.sleep(for: .seconds(0.6)); if path.isEmpty { library.open(nil) } }
        }
        // a file opened from outside shows its job
        .onChange(of: library.openID) { _, id in if id != nil, path.isEmpty { path = [.job] } }
    }

    /// Asks what is scanned, or goes on with the scan that waits.
    private func scan(_ sketch: SketchStore) {
        if sketch.s.doc.scan != nil { path.append(.scan) } else if ScanFlow.isPossible { setup = sketch.s.newScan } else { cantScan = true }
    }
}

struct JobsScreen: View {
    @Environment(JobLibrary.self) private var library
    var open: (UUID) -> Void, new: () -> Void
    @State private var words = ""
    @State private var deleting: JobFolder.Entry?
    @State private var pickingFolder = false
    @FocusState private var spot: Spot?

    var body: some View {
        let jobs = library.found(words)
        VStack(spacing: 0) {
            HStack {
                Text("Jobs").type(20, .semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                Pill("New Job", "plus", .primary, height: 40, action: new)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").type(16, .medium, Look.subtle)
                TextField("", text: $words, prompt: .hint("Address"))
                    .type(16)
                    .focused($spot, equals: .find)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityLabel("Find a job by its address")
                if !words.isEmpty {
                    Button { words = "" } label: { Image(systemName: "xmark.circle.fill").type(16, .regular, Look.subtle).frame(width: 44, height: 44) }
                        .buttonStyle(Press()).accessibilityLabel("Clear").padding(.trailing, -12)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 4)
            .overlay(alignment: .bottom) { Hairline() }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(jobs) { j in
                        if j.id != jobs.first?.id { Hairline() }
                        Button { open(j.id) } label: { JobRow(job: j.job, sum: library.summary(j.id)) }
                            .buttonStyle(RowPress())
                            .contextMenu { Button("Delete…", systemImage: "trash", role: .destructive) { deleting = j } }
                    }
                }
                .clipShape(.rect(cornerRadius: 14))
                .plate(14, .row)
                .padding(.horizontal, 12)
                .padding(.top, 12)
                footer(jobs.count).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Look.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .alert("Delete “\(deleting?.job.street ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { j in
            Button("Delete Job", role: .destructive) { library.delete(j.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("You can put it back from Recently Deleted in the Files app.") }
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { r in
            if case let .success(url) = r { Task { await library.move(to: url) } }
        }
    }

    @ViewBuilder private func footer(_ shown: Int) -> some View {
        if library.isLoaded {
            VStack(alignment: .trailing, spacing: 8) {
                if library.jobs.isEmpty { Text("No jobs yet. New Job starts one.").frame(maxWidth: .infinity).padding(.vertical, 40) }
                else if shown == 0 { Text("No job matches “\(words.trimmingCharacters(in: .whitespaces).prefix(30))”") }
                else { Text("Showing \(shown) of \(library.jobs.count)") }
                Button { pickingFolder = true } label: {
                    Text(library.isOwnFolder ? "Kept on this iPhone. " : "Kept in “\(library.folderName)”. ") + Text("Change folder").foregroundStyle(Look.accent)
                }
                .buttonStyle(Press())
            }
            .type(12, .regular, Look.muted)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.background(configuration.isPressed ? Look.canvas : .white) }
}

struct JobRow: View {
    var job: Job, sum: JobLibrary.Summary

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if sum.isDrawn, let doc = job.sketch { SketchPicture(doc, layer: doc.layers[0].id, padding: 8) }
                else { Image(systemName: "ruler").type(18, .regular, Look.subtle) }
            }
            .frame(width: 56, height: 56)
            .background(Look.canvas, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text(job.street).type(15, .semibold).lineLimit(1)
                Text(line).type(12, .regular, Look.muted).lineLimit(1)
                if sum.toCheck > 0 {
                    Label("\(sum.toCheck) to check", systemImage: "exclamationmark.triangle").labelStyle(Tight()).type(12, .medium, Look.warn).padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(sum.isDrawn ? SketchFormat.area(sum.gla) : "—").type(15, .semibold, sum.isDrawn ? Look.ink : Look.muted).monospacedDigit()
                Text(sum.isDrawn ? "sq ft GLA" : "Not drawn yet").type(12, .regular, Look.muted)
            }
            .fixedSize()
        }
        .padding(.vertical, 12)
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var line: String {
        let parts = [job.city, job.inspectionDate?.formatted(.dateTime.month(.abbreviated).day()) ?? ""].filter { !$0.isEmpty }
        return parts.isEmpty ? "No address yet" : parts.joined(separator: " · ")
    }
}

/// An icon right next to its words.
struct Tight: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 4) { configuration.icon; configuration.title } }
}

struct JobScreen: View {
    var job: JobFolder.Entry, sketch: SketchStore
    var draw: () -> Void, scan: () -> Void
    @FocusState private var spot: Spot?

    var body: some View {
        let doc = sketch.s.doc, drawn = !doc.areas.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(job.job.street).type(20, .semibold).accessibilityAddTraits(.isHeader)
                    Text(line).type(14, .regular, Look.muted)
                }
                .padding(.horizontal, 4)
                ForEach(sketch.report.warnings.filter { $0.target == .scan }) { w in WarningRow(title: w.title, detail: w.detail, button: w.button, action: scan) }
                if drawn { plan(doc); areas; details } else { details; plan(doc) }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Look.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { if spot == nil { bar(doc) } }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { spot = nil } } }
    }

    private var line: String {
        let parts = [job.job.city, job.job.orderNumber].filter { !$0.isEmpty }
        return parts.isEmpty ? "No address yet" : parts.joined(separator: " · ")
    }

    private var details: some View { JobDetails(job: job, focus: $spot).padding(16).card() }

    private func plan(_ doc: SketchDoc) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Sketch").type(13, .semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                if doc.layers.count > 1 {
                    if doc.layers.count < 4 {
                        Segments(choices: doc.layers.indices.map { ($0, doc.layers[$0].name) }, on: doc.layerIndex) { i in sketch.run { $0.pickLayer(i) } }
                    } else {
                        Menu {
                            ForEach(doc.layers.indices, id: \.self) { i in Button(doc.layers[i].name) { sketch.run { $0.pickLayer(i) } } }
                        } label: { PillLabel(doc.layer.name, height: 36, size: 13) }
                    }
                }
            }
            Button(action: draw) {
                Group {
                    if doc.onLayer().isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "ruler").type(22, .regular, Look.subtle)
                            Text("Nothing drawn yet").type(14, .regular, Look.muted)
                        }
                    } else {
                        SketchPicture(doc, layer: doc.layer.id, padding: 16, names: true, lineWidth: 1.75)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 196)
                .background(Look.canvas, in: .rect(cornerRadius: 10))
            }
            .buttonStyle(Press())
            .accessibilityLabel("Open the sketch")
        }
        .padding(16)
        .card()
    }

    private var areas: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Areas").type(13, .semibold).accessibilityAddTraits(.isHeader)
            ForEach(sketch.report.warnings.filter { $0.target != .scan }) { w in
                WarningRow(title: w.title, detail: w.detail, button: w.button) { draw(); sketch.run { $0.follow(w.target) } }
            }
            HStack(alignment: .firstTextBaseline) {
                Text(SketchFormat.area(sketch.report.gla)).type(24, .semibold).monospacedDigit()
                Text("sq ft GLA").type(14, .regular, Look.muted)
                Spacer()
                Text(sketch.report.roomCounts).type(12, .regular, Look.muted)
            }
            if !sketch.report.otherRoomCounts.isEmpty { Text(sketch.report.otherRoomCounts).type(12, .regular, Look.muted).fixedSize(horizontal: false, vertical: true) }
            VStack(spacing: 0) {
                ForEach(sketch.report.parts.flatMap(\.rows)) { r in
                    Hairline()
                    HStack(spacing: 12) {
                        (Text(r.area.name) + Text("  " + r.detail).font(.system(size: 12)).foregroundStyle(Look.muted)).type(14).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(SketchFormat.area(r.squareFeet)).type(14).monospacedDigit()
                    }
                    .frame(minHeight: 36)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(16)
        .card()
    }

    private func bar(_ doc: SketchDoc) -> some View {
        let drawn = !doc.areas.isEmpty
        return Group {
            if drawn {
                // on a narrow iPhone "Export PDF" gets shorter, so the main button never loses letters
                ViewThatFits(in: .horizontal) { buttons(doc, pdf: "Export PDF"); buttons(doc, pdf: "PDF") }
            } else {
                HStack(spacing: 8) {
                    Pill("Scan", "viewfinder", size: 15, fills: true, action: scan).accessibilityLabel(sketch.s.scanButton)
                    Pill(doc.isStarted ? "Open sketch" : "Start sketch", "pencil", .primary, size: 15, fills: true, action: draw)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.white)
        .overlay(alignment: .top) { Hairline() }
    }

    private func buttons(_ doc: SketchDoc, pdf: String) -> some View {
        HStack(spacing: 0) {
            ShareLink(item: SketchPDF(job: job.job), preview: SharePreview(SketchPDF.name(job.job))) { PillLabel(pdf, "doc") }.buttonStyle(Press()).accessibilityLabel("Export PDF")
            Pill("Scan", "viewfinder", action: scan).accessibilityLabel(sketch.s.scanButton).padding(.leading, 8)
            Spacer(minLength: 8)
            Pill("Open sketch", "pencil", .primary, size: 15, action: draw)
        }
    }
}
#endif
