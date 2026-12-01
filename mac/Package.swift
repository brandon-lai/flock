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
        // The interface (ui/dist) is copied into Flock.app/Contents/Resources/ui by scripts/bundle.sh, and read
        // from the source tree under `swift run`; SwiftPM resource bundles break codesigning.
        .executableTarget(name: "Flock", dependencies: ["FlockCore"]),
        .testTarget(name: "FlockCoreTests", dependencies: ["FlockCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v5]
)
