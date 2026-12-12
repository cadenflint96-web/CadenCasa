import SwiftUI
import CadenCasaCore
import CadenCasaSketch

/// One level: live sketch preview, its areas, and adding new ones.
struct LevelView: View {
    @Binding var level: Level
    var structureName: String

    var body: some View {
        Form {
            Section {
                SketchCanvasView(page: SketchLayout().drawingPage(for: previewJob, width: 400, height: 300))
                    .frame(minHeight: 220)
                    .listRowInsets(EdgeInsets())
            }

            Section("Level") {
                TextField("Name", text: $level.name)
                Picker("Grade", selection: $level.gradeStatus) {
                    Text("Above grade").tag(GradeStatus.aboveGrade)
                    Text("Below grade (wholly or partly)").tag(GradeStatus.belowGrade)
                }
            }

            Section("Areas") {
                ForEach($level.areas) { $area in
                    NavigationLink {
                        AreaEditorView(area: $area)
                    } label: {
                        LabeledContent(area.label, value: String(format: "%.1f sq ft", area.polygon.area))
                    }
                }
                .onDelete { level.areas.remove(atOffsets: $0) }

                Menu("Add area") {
                    Button("Walk the perimeter") { add(label: "Living", polygon: Polygon2D([])) }
                    Button("Rectangle 20 × 20") { add(label: "Living", polygon: QuickShapes.rectangle(width: 20, depth: 20)) }
                    Button("L-shape 40 × 30") {
                        add(label: "Living", polygon: QuickShapes.lShape(width: 40, depth: 30, notchWidth: 10, notchDepth: 10)!)
                    }
                    Button("Garage 22 × 22") { add(label: "Garage", type: .garage, polygon: QuickShapes.rectangle(width: 22, depth: 22)) }
                    Button("Patio 20 × 10") { add(label: "Patio", type: .patio, polygon: QuickShapes.rectangle(width: 20, depth: 10)) }
                }
            }

            let flags = AreaCalculator.lines(for: level).flags
            if !flags.isEmpty {
                Section("Flags") {
                    ForEach(flags) { Label($0.message, systemImage: "exclamationmark.triangle") }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("\(structureName): \(level.name)")
    }

    private var previewJob: Job {
        Job(structures: [Structure(name: structureName, kind: .mainDwelling, levels: [level])])
    }

    private func add(label: String, type: AreaType = .finished, polygon: Polygon2D) {
        let walk = polygon.isEmpty ? nil : PerimeterWalk(polygon: polygon)
        level.areas.append(Area(label: label, type: type, polygon: polygon, entryLines: walk?.lines, entryStart: walk?.start))
    }
}

/// Edit one area: name, type, ceiling, and its sides as a perimeter walk.
struct AreaEditorView: View {
    @Binding var area: Area
    @State private var entry = ""
    @State private var bump = BumpOut()

    struct BumpOut {
        var wall = 1
        var offset = 0.0
        var width = 10.0
        var depth = 4.0
    }

    private var parsed: Result<PerimeterWalk, WalkParseError> {
        PerimeterWalk.parse(entry, start: area.entryStart ?? (area.polygon.isEmpty ? .zero : PerimeterWalk(polygon: area.polygon).start))
    }

    var body: some View {
        Form {
            Section {
                SketchCanvasView(page: SketchLayout().drawingPage(for: previewJob, width: 400, height: 260))
                    .frame(minHeight: 200)
                    .listRowInsets(EdgeInsets())
            }

            Section("Area") {
                TextField("Label", text: $area.label)
                Picker("Type", selection: $area.type) {
                    ForEach(AreaType.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                if area.type == .finished {
                    Picker("Access", selection: $area.access) {
                        ForEach(FinishedAccess.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    LabeledContent("Ceiling height (ft)") {
                        TextField("not set", value: ceilingBinding, format: .number)
                            .multilineTextAlignment(.trailing)
                    }
                }
                LabeledContent("Area", value: String(format: "%.1f sq ft", area.polygon.area))
            }

            Section {
                TextEditor(text: $entry)
                    .font(.body.monospaced())
                    .frame(minHeight: 140)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.characters)
                    #endif
                switch parsed {
                case .failure(let error):
                    Label(error.description, systemImage: "xmark.octagon").foregroundStyle(.red)
                case .success(let walk):
                    let check = walk.closure()
                    Label(check.message, systemImage: check.isClosed ? "checkmark.circle" : "exclamationmark.triangle")
                        .foregroundStyle(check.isClosed ? .green : .orange)
                    if !check.isClosed && walk.sides.count >= 2 {
                        Button("Add closing side") { entry += (entry.hasSuffix("\n") ? "" : "\n") + PerimeterWalk.text(for: check.gap) }
                    }
                }
            } header: {
                Text("Sides")
            } footer: {
                Text("One side per line: R 42.5, U 28'6\", L 12, D 28. Angled: U 3 R 4, or A 45 10. Taped outside, so no wall thickness is added.")
            }

            Section("Add a bump-out") {
                Stepper("Wall \(bump.wall) of \(max(area.polygon.count, 1))", value: $bump.wall, in: 1...max(area.polygon.count, 1))
                numberField("From wall start (ft)", value: $bump.offset)
                numberField("Width (ft)", value: $bump.width)
                numberField("Depth (ft, negative = recess)", value: $bump.depth)
                Button("Add bump-out") {
                    if let p = QuickShapes.addBumpOut(to: area.polygon, edgeIndex: bump.wall - 1, offset: bump.offset, width: bump.width, depth: bump.depth) {
                        let walk = PerimeterWalk(polygon: p)
                        area.entryStart = walk.start
                        entry = walk.lines.joined(separator: "\n")
                    }
                }
                .disabled(area.polygon.isEmpty)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(area.label)
        .onAppear {
            if area.entryStart == nil && !area.polygon.isEmpty { area.entryStart = PerimeterWalk(polygon: area.polygon).start }
            entry = (area.entryLines ?? (area.polygon.isEmpty ? [] : PerimeterWalk(polygon: area.polygon).lines)).joined(separator: "\n")
        }
        .onChange(of: entry) { _, _ in apply() }
    }

    /// Updates the area whenever the typed sides form a closed shape.
    private func apply() {
        guard case .success(let walk) = parsed, let poly = walk.polygon() else { return }
        area.polygon = poly
        area.entryLines = walk.lines
        area.entryStart = walk.start
    }

    private var ceilingBinding: Binding<Double?> {
        Binding(
            get: { area.ceiling?.heightFeet },
            set: { area.ceiling = $0.map { CeilingInfo(heightFeet: $0, sloped: area.ceiling?.sloped) } }
        )
    }

    private var previewJob: Job {
        Job(structures: [Structure(name: "", kind: .mainDwelling, levels: [Level(name: area.label, areas: [area])])])
    }

    private func numberField(_ title: String, value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number).multilineTextAlignment(.trailing)
        }
    }
}
