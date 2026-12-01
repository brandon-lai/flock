// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Bullpen",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Bullpen", targets: ["Bullpen"]),
    ],
    targets: [
        .target(name: "BullpenCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        // Fonts are copied into Bullpen.app/Contents/Resources by scripts/bundle.sh, and read
        // from the source tree under `swift run`; SwiftPM resource bundles break codesigning.
        .executableTarget(name: "Bullpen", dependencies: ["BullpenCore"], exclude: ["Resources"]),
        .testTarget(name: "BullpenCoreTests", dependencies: ["BullpenCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v5]
)
