import AppKit
import FlockCore
import Foundation

/// Holds a reply across the hop from the control socket's thread to the main actor.
private final class ReplyBox: @unchecked Sendable { var data: Data? }

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    let bridge: Bridge
    var host: WebHost?
    private var server: Control.Server?

    init(demo: Bool) {
        model = AppModel(demo: demo)
        bridge = Bridge(model: model)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `swift run` starts a bare executable; give it a Dock icon and focus like the bundled app.
        if Bundle.main.bundleIdentifier == nil { NSApp.setActivationPolicy(.regular) }
        NSApp.mainMenu = makeMenu()
        let host = WebHost(bridge: bridge)
        self.host = host
        bridge.host = host
        host.show()
        NSApp.activate(ignoringOtherApps: true)
        model.start()
        // The demo answers the `flock` command only on a socket of its own, so it never stands in for the real app.
        guard !model.demo || ProcessInfo.processInfo.environment["FLOCK_SOCKET"] != nil else { return }
        let b = bridge
        server = Control.Server(path: Control.socketPath) { method, params in
            let box = ReplyBox()
            let done = DispatchSemaphore(value: 0)
            let p = Params(params)
            Task { @MainActor in
                box.data = await b.handle(method, p)
                done.signal()
            }
            _ = done.wait(timeout: .now() + 900)
            return box.data ?? Data(#"{"ok":false,"error":"Flock took too long to answer."}"#.utf8)
        }
        if server?.start() != true { model.toast("The flock command can't reach Flock: its socket didn't open.", error: true) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        host?.show()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        model.saveNow()
        server?.stop()
    }

    // MARK: Menus

    private func command(_ name: String) { host?.show(); host?.emit("command", ["name": name]) }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        func sub(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let m = NSMenu(title: title)
            items.forEach(m.addItem)
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            holder.submenu = m
            main.addItem(holder)
            return m
        }
        func item(_ title: String, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, _ run: @escaping @MainActor () -> Void) -> NSMenuItem {
            ActionItem(title, key: key, mods: mods, run: run)
        }
        func sel(_ title: String, _ action: Selector, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            return i
        }

        _ = sub("Flock", [
            sel("About Flock", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Settings…", ",") { [weak self] in self?.command("settings") },
            .separator(),
            sel("Hide Flock", #selector(NSApplication.hide(_:)), "h"),
            sel("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            sel("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            sel("Quit Flock", #selector(NSApplication.terminate(_:)), "q"),
        ])
        _ = sub("File", [
            item("New Agent…", "n") { [weak self] in self?.command("new") },
            .separator(),
            sel("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])
        _ = sub("Edit", [
            sel("Undo", Selector(("undo:")), "z"),
            sel("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            sel("Cut", #selector(NSText.cut(_:)), "x"),
            sel("Copy", #selector(NSText.copy(_:)), "c"),
            sel("Paste", #selector(NSText.paste(_:)), "v"),
            sel("Paste and Match Style", #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift]),
            sel("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        _ = sub("View", [
            item("Toggle Sidebar", "s", [.command, .control]) { [weak self] in self?.command("sidebar") },
            .separator(),
            item("Actual Size", "0") { [weak self] in self?.host?.setZoom(1) },
            item("Zoom In", "=") { [weak self] in self?.host.map { $0.setZoom($0.web.pageZoom + 0.1) } },
            item("Zoom Out", "-") { [weak self] in self?.host.map { $0.setZoom($0.web.pageZoom - 0.1) } },
            .separator(),
            item("Reload Interface", "r", [.command, .option]) { [weak self] in self?.host?.reloadInterface() },
            sel("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        _ = sub("Go", [
            item("Search…", "k") { [weak self] in self?.command("search") },
            .separator(),
            item("Inbox", "1") { [weak self] in self?.command("go:inbox") },
            item("Shepherd", "2") { [weak self] in self?.command("go:boss") },
            item("Standup", "3") { [weak self] in self?.command("go:standup") },
            .separator(),
            item("Previous Unread", "\u{F700}", [.command, .option, .shift]) { [weak self] in self?.command("unread:prev") },
            item("Next Unread", "\u{F701}", [.command, .option, .shift]) { [weak self] in self?.command("unread:next") },
        ])
        _ = sub("Agents", [
            item("Post Standup Now", "s", [.command, .shift]) { [weak self] in
                guard let self else { return }
                Task { _ = await self.bridge.handle("standup", Params([:])) }
            },
            item("Check for Changes", "r") { [weak self] in
                self?.model.refreshInstalled()
                self?.model.poll()
            },
            .separator(),
            item("Open Config Folder") { Actions.reveal(Shepherd.configDirectory) },
            item("Edit Custom CSS…") {
                WebHost.ensureCustomFiles()
                Actions.openInEditor(Shepherd.configDirectory + "/custom.css")
            },
        ])
        let window = sub("Window", [
            sel("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            sel("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("Flock", "0", [.command, .shift]) { [weak self] in self?.host?.show() },
        ])
        NSApp.windowsMenu = window
        let help = sub("Help", [
            item("Flock Help") { NSWorkspace.shared.open(URL(string: "https://flock-flame.vercel.app")!) },
        ])
        NSApp.helpMenu = help
        return main
    }
}

/// A menu item that runs a closure.
final class ActionItem: NSMenuItem {
    private var run: (@MainActor () -> Void)?

    convenience init(_ title: String, key: String, mods: NSEvent.ModifierFlags, run: @escaping @MainActor () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = mods
        target = self
        self.run = run
    }

    @objc private func fire() { MainActor.assumeIsolated { run?() } }
}

/// `Flock --demo-json <path>`: the demo's state and every transcript, for building the interface in a browser.
@MainActor
enum DemoExport {
    static func write(to path: String) {
        let model = AppModel(demo: true)
        let bridge = Bridge(model: model)
        var transcripts: [String: Any] = [:]
        for t in model.threads { transcripts[t.id] = Bridge.json(bridge.transcript(t.id)) }
        let out: [String: Any] = ["state": Bridge.json(bridge.statePayload()), "transcripts": transcripts]
        guard let d = try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]) else { exit(1) }
        do {
            try d.write(to: URL(fileURLWithPath: path))
            print("wrote \(model.threads.count) threads to \(path)")
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(1)
        }
    }
}
