// swift-tools-version: 6.0
import PackageDescription

// CadenCasaKit holds everything that is not UI: the job model, geometry,
// hand-entry parsing, ANSI area rules (CadenCasaCore) and the isolated
// sketch/PDF renderer (CadenCasaSketch). The SwiftUI app in App/ depends on it.
let package = Package(
    name: "CadenCasaKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CadenCasaCore", targets: ["CadenCasaCore"]),
        .library(name: "CadenCasaSketch", targets: ["CadenCasaSketch"]),
    ],
    targets: [
        .target(name: "CadenCasaCore"),
        .target(name: "CadenCasaSketch", dependencies: ["CadenCasaCore"]),
        .testTarget(name: "CadenCasaCoreTests", dependencies: ["CadenCasaCore"]),
        .testTarget(name: "CadenCasaSketchTests", dependencies: ["CadenCasaSketch", "CadenCasaCore"]),
        // The app's own job list, compiled a second time here so that saving and syncing can be tested. The app doesn't use it.
        .target(name: "JobLibraryForTests", dependencies: ["CadenCasaSketch", "CadenCasaCore"], path: "App/Shared",
                exclude: ["QuestionForm.swift", "ScanSetupForm.swift", "SketchPDF.swift"]),
        .testTarget(name: "JobLibraryTests", dependencies: ["JobLibraryForTests", "CadenCasaSketch", "CadenCasaCore"]),
    ]
)
