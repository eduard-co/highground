// swift-tools-version: 6.4
// HighgroundCore: pure Swift logic for Highground.
// Rule: no SwiftUI, SwiftData, FoundationModels or other Apple-only frameworks here.
// Foundation is fine. This package is what gets ported to Kotlin later.

import PackageDescription

let package = Package(
    name: "HighgroundCore",
    platforms: [
        .iOS(.v27),
        .macOS(.v27),
    ],
    products: [
        .library(name: "HighgroundCore", targets: ["HighgroundCore"]),
    ],
    targets: [
        .target(
            name: "HighgroundCore",
            // Game data bundled with the app; refresh with scripts/update-game-data.sh.
            resources: [.copy("Resources/GameData")]
        ),
        .testTarget(
            name: "HighgroundCoreTests",
            dependencies: ["HighgroundCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
