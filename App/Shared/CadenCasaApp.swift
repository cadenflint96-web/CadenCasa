import SwiftUI

@main
struct CadenCasaApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: JobDocument()) { file in
            JobView(document: Binding(
                get: { file.document },
                set: { new in
                    // SwiftUI marks a document edited on any write, even an unchanged one, and
                    // macOS text fields write their value back on first layout. Without this
                    // check a job shows "Edited" as soon as it is opened.
                    if new.job != file.document.job { file.document = new }
                }))
        }
    }
}
