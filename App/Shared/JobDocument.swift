import SwiftUI
import UniformTypeIdentifiers
import CadenCasaCore

extension UTType {
    /// A CadenCasa job file (JSON). Declared in Info.plist as an exported type.
    static let cadenCasaJob = UTType(exportedAs: "com.cadenflint.cadencasa.job", conformingTo: .json)
}

/// One job = one document. Saved as JSON so it syncs through iCloud Drive as a plain file.
/// (Room photos will move this to a file package in build step 3.)
struct JobDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.cadenCasaJob, .json] }
    static var writableContentTypes: [UTType] { [.cadenCasaJob] }

    var job: Job

    init(job: Job = JobDocument.newJob()) {
        self.job = job
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        job = try JobDocument.decoder.decode(Job.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try JobDocument.encoder.encode(job))
    }

    static func newJob() -> Job {
        Job(inspectionDate: Date(), structures: [
            Structure(name: "Main house", kind: .mainDwelling, levels: [Level(name: "First floor")]),
        ])
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

/// Wraps PDF bytes for `.fileExporter`.
struct PDFFile: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
