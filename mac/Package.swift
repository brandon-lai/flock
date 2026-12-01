// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Flock",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Flock", targets: ["Flock"]),
    ],
    targets: [
        .target(name: "FlockCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        // Fonts are copied into Flock.app/Contents/Resources by scripts/bundle.sh, and read
        // from the source tree under `swift run`; SwiftPM resource bundles break codesigning.
        .executableTarget(name: "Flock", dependencies: ["FlockCore"], exclude: ["Resources"]),
        .testTarget(name: "FlockCoreTests", dependencies: ["FlockCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v5]
)
