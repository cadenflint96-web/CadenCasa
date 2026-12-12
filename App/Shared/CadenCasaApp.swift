import SwiftUI

@main
struct CadenCasaApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: JobDocument()) { file in
            JobView(document: file.$document)
        }
    }
}
