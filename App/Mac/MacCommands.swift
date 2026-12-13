#if os(macOS)
import CadenCasaCore
import SwiftUI
import UniformTypeIdentifiers

/// The menu bar.
struct MacCommands: Commands {
    var library: JobLibrary, ui: MacUI

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Job") { ui.newJob(library) }.keyboardShortcut("n")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Export PDF…") { ui.export(library) }.keyboardShortcut("e").disabled(library.sketch?.s.doc.areas.isEmpty ?? true)
            Divider()
            Button("Show Jobs in Finder") { library.save(); NSWorkspace.shared.open(library.folderURL) }
            Button("Keep Jobs In…") { pickFolder() }
        }
        CommandGroup(replacing: .undoRedo) {
            // in a text field it is the typing that is undone
            Button("Undo") { if !sent("undo:") { library.sketch?.run { $0.undo() } } }.keyboardShortcut("z")
            Button("Redo") { if !sent("redo:") { library.sketch?.run { $0.redo() } } }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Find a Job") { ui.findJob() }.keyboardShortcut("k")
        }
        CommandGroup(before: .toolbar) {
            Button(ui.listOpen ? "Close the Job List" : "Open the Job List") { ui.listOpen.toggle() }.keyboardShortcut("\\")
            Button("See the Whole Sketch") { library.sketch?.run { $0.zoom = nil } }.keyboardShortcut("0")
            Button("Zoom In") { library.sketch?.run { $0.zoom(by: 1.25) } }.keyboardShortcut("+")
            Button("Zoom Out") { library.sketch?.run { $0.zoom(by: 0.8) } }.keyboardShortcut("-")
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") { ui.showsKeys = true }
        }
    }

    private func sent(_ action: String) -> Bool { ui.isTyping && NSApp.sendAction(Selector((action)), to: nil, from: nil) }

    private func pickFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        p.prompt = "Keep Jobs Here"
        p.message = "Pick a folder for your jobs, for example one in iCloud Drive. The jobs you have are copied into it."
        if p.runModal() == .OK, let url = p.url { Task { await library.move(to: url) } }
    }
}

/// Saves when the app is left or quit, and looks at the folder again when it comes back.
final class MacDelegate: NSObject, NSApplicationDelegate {
    var library: JobLibrary?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        library?.save()
        if library?.isSafe != false { return .terminateNow }
        let a = NSAlert()
        a.alertStyle = .critical
        a.messageText = "Your last changes couldn’t be saved"
        a.informativeText = "They are lost if you quit now. Check if the disk is full, then try again."
        a.addButton(withTitle: "Don’t Quit")
        a.addButton(withTitle: "Quit Anyway")
        return a.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) { library?.close() }
}
#endif
