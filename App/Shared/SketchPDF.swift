import CadenCasaCore
import CadenCasaSketch
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// The page for the report. Made when it is asked for, so it is never an old one.
struct SketchPDF: Transferable {
    var job: Job

    static func name(_ job: Job) -> String {
        let t = [job.orderNumber, job.address.isEmpty ? "" : job.street].filter { !$0.isEmpty }.joined(separator: " ")
            .components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        return t.isEmpty ? "Sketch" : t
    }

    var data: Data { PDFRenderer.pdfData(for: job) }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }
            .suggestedFileName { name($0.job) + ".pdf" }
    }
}

/// For the Mac's save panel.
struct PDFFile: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    var data: Data

    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
