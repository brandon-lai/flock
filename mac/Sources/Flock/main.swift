import AppKit
import SwiftUI

let arguments = CommandLine.arguments
if let i = arguments.firstIndex(of: "--snapshot") {
    let dir = i + 1 < arguments.count ? arguments[i + 1] : NSTemporaryDirectory() + "flock-snapshots"
    MainActor.assumeIsolated { Snapshot.run(dir: dir, live: arguments.contains("--live")) }
    exit(0)
}
FlockApp.main()
