import AppKit

let arguments = CommandLine.arguments
// `flock …` is a shell wrapper that runs `Flock cli …`.
if arguments.count > 1, arguments[1] == "cli" {
    exit(Control.cli(Array(arguments.dropFirst(2))))
}
if let i = arguments.firstIndex(of: "--demo-json") {
    let path = i + 1 < arguments.count ? arguments[i + 1] : "demo.json"
    MainActor.assumeIsolated { DemoExport.write(to: path) }
    exit(0)
}
let delegate = MainActor.assumeIsolated { AppDelegate(demo: arguments.contains("--demo")) }
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
