import SwiftUI
import CadenCasaCore
import CadenCasaSketch

/// Job screen: job details, structures and levels, area summary, PDF export.
/// Plain system UI for build step 1; the real editor comes in step 3.
struct JobView: View {
    @Binding var document: JobDocument
    @State private var exportingPDF = false
    @State private var pdf = PDFFile(data: Data())

    private var report: AreaReport { AreaCalculator.report(for: document.job) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Job") {
                    TextField("Address", text: $document.job.address)
                    TextField("Order number", text: $document.job.orderNumber)
                    LabeledContent("Exterior wall (in)") {
                        TextField("inches", value: $document.job.defaultExteriorWallThicknessInches, format: .number)
                            .multilineTextAlignment(.trailing)
                    }
                    Text("Wall thickness is only added to scanned levels. Hand-entered sides are taped outside.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                ForEach($document.job.structures) { $structure in
                    Section {
                        ForEach($structure.levels) { $level in
                            NavigationLink {
                                LevelView(level: $level, structureName: structure.name)
                            } label: {
                                LabeledContent(level.name, value: levelSummary(level))
                            }
                        }
                        .onDelete { structure.levels.remove(atOffsets: $0) }
                        Button("Add level") {
                            structure.levels.append(Level(name: "Level \(structure.levels.count + 1)"))
                        }
                    } header: {
                        HStack {
                            TextField("Structure name", text: $structure.name)
                            Picker("", selection: $structure.kind) {
                                ForEach(StructureKind.allCases, id: \.self) { Text($0.displayName).tag($0) }
                            }
                            .labelsHidden()
                        }
                    }
                }

                Section {
                    Menu("Add structure") {
                        ForEach(StructureKind.allCases, id: \.self) { kind in
                            Button(kind.displayName) {
                                document.job.structures.append(
                                    Structure(name: kind.displayName, kind: kind, levels: [Level(name: "First floor")]))
                            }
                        }
                    }
                }

                Section("Areas (ANSI Z765)") {
                    LabeledContent("GLA", value: "\(report.gla.formatted()) sq ft")
                    ForEach(summaryCategories, id: \.self) { c in
                        LabeledContent(c.displayName, value: "\(report.mainDwellingTotal(c).formatted()) sq ft")
                    }
                    NavigationLink("Area table and flags") { AreaTableView(report: report) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(document.job.address.isEmpty ? "New job" : document.job.address)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Export PDF", systemImage: "square.and.arrow.up") {
                        pdf = PDFFile(data: PDFRenderer.pdfData(for: document.job))
                        exportingPDF = true
                    }
                }
            }
            .fileExporter(isPresented: $exportingPDF, document: pdf, contentType: .pdf,
                          defaultFilename: exportFileName) { _ in }
        }
    }

    private var summaryCategories: [ReportCategory] {
        ReportCategory.allCases.filter { !$0.isGLA && report.mainDwellingTotal($0) != 0 }
    }

    private var exportFileName: String {
        let base = [document.job.orderNumber, document.job.address].filter { !$0.isEmpty }.joined(separator: " ")
        return (base.isEmpty ? "Sketch" : base) + ".pdf"
    }

    private func levelSummary(_ level: Level) -> String {
        let n = level.areas.count
        return n == 1 ? "1 area" : "\(n) areas"
    }
}

/// The audit table: every line with its working, totals per structure, and flags.
struct AreaTableView: View {
    var report: AreaReport

    var body: some View {
        List {
            ForEach(report.structures) { s in
                Section("\(s.name) (\(s.kind.displayName))") {
                    // Rows are keyed by structure + category: keyed by category alone, every
                    // structure's "Total GLA" row shares one identity and the list shows the
                    // wrong structure's total.
                    ForEach(s.categories.map { CategoryRowID(structure: s.id, category: $0) }, id: \.self) { row in
                        let c = row.category
                        ForEach(s.lines.filter { $0.category == c }) { line in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(line.label).bold(!line.isDeduction)
                                    Text(line.levelName).foregroundStyle(.secondary)
                                    Spacer()
                                    Text(String(format: "%.1f", line.squareFeet)).monospacedDigit()
                                }
                                ForEach(line.calculation, id: \.self) { Text($0).font(.caption.monospaced()) }
                                if let note = line.note { Text(note).font(.caption).foregroundStyle(.orange) }
                            }
                        }
                        LabeledContent("Total \(c.displayName(in: s.kind))", value: "\((s.totals[c] ?? 0).formatted()) sq ft").bold()
                    }
                }
            }
            if !report.flags.isEmpty {
                Section("Flags") {
                    ForEach(report.flags) { f in
                        Label(f.message, systemImage: f.severity == .warning ? "exclamationmark.triangle" : "info.circle")
                    }
                }
            }
            Section {
                Text(report.roundingStatement).font(.footnote)
                Text(report.measurementMethodStatement).font(.footnote)
            }
        }
        .navigationTitle("Area table")
    }
}

/// Identity of one category block in the area table: unique across structures.
private struct CategoryRowID: Hashable {
    var structure: UUID
    var category: ReportCategory
}
