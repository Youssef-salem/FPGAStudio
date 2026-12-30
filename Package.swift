// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FPGAStudio",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic (no UI): parsing waveforms, running the simulator. Easy to unit test.
        .target(name: "FPGACore"),
        // The SwiftUI Mac app.
        .executableTarget(
            name: "FPGAStudio",
            dependencies: ["FPGACore"],
            resources: [.copy("Examples")]
        ),
        .testTarget(name: "FPGACoreTests", dependencies: ["FPGACore"]),
    ],
    swiftLanguageModes: [.v5]
)
