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
    ]
)
