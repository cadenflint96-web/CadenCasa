import SwiftUI

@main
struct CadenCasaApp: App {
    #if os(macOS)
    @State private var library = JobLibrary(device: .mac)
    @State private var ui = MacUI()
    @NSApplicationDelegateAdaptor private var delegate: MacDelegate

    var body: some Scene {
        Window("CadenCasa", id: "main") {
            MacWindow()
                .environment(ui)
                .modifier(AppRoot(library: library))
                .onAppear { delegate.library = library }
        }
        .defaultSize(width: 1440, height: 900)
        .windowStyle(.hiddenTitleBar)
        .commands { MacCommands(library: library, ui: ui) }
    }
    #else
    @State private var library = JobLibrary(device: .phone)

    var body: some Scene {
        WindowGroup { PhoneRoot().modifier(AppRoot(library: library)) }
    }
    #endif
}

/// What both devices need around their screens: the jobs, saving when the app is left, files from outside, and problems said out loud.
private struct AppRoot: ViewModifier {
    @Bindable var library: JobLibrary
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .environment(library)
            .preferredColorScheme(.light)
            .tint(Color.accentColor)
            .task { await library.refresh() }
            .onChange(of: phase) { old, new in
                if new != .active { library.save() } else if old != .active, library.isLoaded { Task { await library.refresh() } }
            }
            .onOpenURL { library.add($0) }
            .alert("CadenCasa", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } })) {
                Button("OK") { library.problem = nil }
            } message: { Text(library.problem ?? "") }
    }
}
