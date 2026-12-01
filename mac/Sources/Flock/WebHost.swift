import AppKit
import FlockCore
import Foundation
import WebKit

/// Keeps the last mouse-down so a drag that starts in the page can move the window.
final class FlockWebView: WKWebView {
    var lastMouseDown: NSEvent?

    override func mouseDown(with event: NSEvent) {
        lastMouseDown = event
        super.mouseDown(with: event)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Serves the interface at flock://app/ and profile photos at flock://local/avatars/.
final class AppScheme: NSObject, WKURLSchemeHandler {
    var root: () -> URL?
    var avatars: String

    init(root: @escaping () -> URL?, avatars: String) {
        self.root = root
        self.avatars = avatars
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        var file: URL?
        switch url.host {
        case "app":
            guard let base = root()?.standardizedFileURL else { break }
            var path = url.path
            if path.isEmpty || path == "/" { path = "/index.html" }
            var f = base.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
            // Routes without a file are the single-page app's.
            if !FileManager.default.fileExists(atPath: f.path), f.pathExtension.isEmpty { f = base.appendingPathComponent("index.html") }
            if f.path.hasPrefix(base.path) { file = f }
        case "local":
            if url.path.hasPrefix("/avatars/") { file = URL(fileURLWithPath: avatars).appendingPathComponent(url.lastPathComponent) }
        default: break
        }
        guard let file, let data = try? Data(contentsOf: file) else {
            let r = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/plain"])!
            task.didReceive(r)
            task.didReceive(Data("Not found".utf8))
            task.didFinish()
            return
        }
        let headers = ["Content-Type": Self.mime(file, data), "Cache-Control": "no-cache", "Access-Control-Allow-Origin": "*"]
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

    static func mime(_ url: URL, _ data: Data) -> String {
        switch url.pathExtension.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ico": return "image/x-icon"
        default: break
        }
        let b = [UInt8](data.prefix(12))
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if b.starts(with: [0xFF, 0xD8]) { return "image/jpeg" }
        if b.starts(with: [0x47, 0x49, 0x46]) { return "image/gif" }
        if b.count >= 12, b[8] == 0x57, b[9] == 0x45, b[10] == 0x42, b[11] == 0x50 { return "image/webp" }
        return "application/octet-stream"
    }
}

/// Answers the page's `window.webkit.messageHandlers.flock.postMessage({method, params})` with JSON text.
final class MessageProxy: NSObject, WKScriptMessageHandlerWithReply {
    weak var bridge: Bridge?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let method = body["method"] as? String else {
            replyHandler(nil, "Bad message")
            return
        }
        let params = Params(body["params"] as? [String: Any] ?? [:])
        MainActor.assumeIsolated {
            guard let bridge else { return replyHandler(nil, "Not ready") }
            Task { @MainActor in
                let data = await bridge.handle(method, params)
                replyHandler(String(decoding: data, as: UTF8.self), nil)
            }
        }
    }
}

/// The window: one web view running the interface in `ui/`, and the native bits it can't do itself.
@MainActor
final class WebHost: NSObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    let window: NSWindow
    let web: FlockWebView
    let bridge: Bridge
    var ready = false
    private let scheme: AppScheme
    private let proxy = MessageProxy()
    private var watch: Timer?
    private var stamps: [String: Date] = [:]
    static let headerHeight: CGFloat = 48

    init(bridge: Bridge) {
        self.bridge = bridge
        let model = bridge.model
        scheme = AppScheme(root: { [weak model] in model.flatMap { Self.uiRoot($0) } }, avatars: model.avatarDirectory)
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(scheme, forURLScheme: "flock")
        config.userContentController.addScriptMessageHandler(proxy, contentWorld: .page, name: "flock")
        let boot = "window.__flockNative = true; document.documentElement.dataset.native = 'mac';"
        config.userContentController.addUserScript(WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.preferences.isElementFullscreenEnabled = false
        config.applicationNameForUserAgent = "Flock"
        web = FlockWebView(frame: .zero, configuration: config)
        web.setValue(false, forKey: "drawsBackground")
        web.allowsMagnification = false
        #if DEBUG
        web.isInspectable = true
        #endif
        if bridge.model.data.boss.devUI || ProcessInfo.processInfo.environment["FLOCK_INSPECT"] != nil { web.isInspectable = true }

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        super.init()
        proxy.bridge = bridge
        window.title = "Flock"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = false
        window.minSize = NSSize(width: 720, height: 480)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.contentView = web
        window.delegate = self
        let d = UserDefaults.standard
        setChrome(background: d.string(forKey: "chrome.background") ?? "#211b24", dark: d.object(forKey: "chrome.dark") as? Bool ?? true)
        if !window.setFrameUsingName("Flock") { window.center() }
        window.setFrameAutosaveName("Flock")
        web.navigationDelegate = self
        web.uiDelegate = self
        web.pageZoom = d.object(forKey: "zoom") as? CGFloat ?? 1
        load()
        placeTrafficLights()
        watch = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkFiles() }
        }
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
    }

    func load() {
        ready = false
        if let dev = ProcessInfo.processInfo.environment["FLOCK_UI_URL"], let url = URL(string: dev) {
            web.load(URLRequest(url: url))
        } else {
            web.load(URLRequest(url: URL(string: "flock://app/index.html")!))
        }
    }

    func reloadInterface() { load() }

    /// The folder the interface is served from: a live build of the source when that's on, else the app's copy.
    static func uiRoot(_ m: AppModel) -> URL? {
        let fm = FileManager.default
        if m.data.boss.devUI, let src = m.data.boss.sourcePath, fm.fileExists(atPath: src + "/ui/dist/index.html") {
            return URL(fileURLWithPath: src + "/ui/dist")
        }
        if let r = Bundle.main.resourceURL?.appendingPathComponent("ui"), fm.fileExists(atPath: r.path + "/index.html") { return r }
        // `swift run`: the source tree's build.
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("ui/dist")
        return fm.fileExists(atPath: src.path + "/index.html") ? src : nil
    }

    // MARK: Talking to the page

    /// Sends `{type, …fields}` to `window.__flock.receive`.
    func emit(_ type: String, _ fields: [String: Any]) {
        var o = fields
        o["type"] = type
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        deliver(d)
    }

    /// Sends `{type, key: <json>}` without decoding the JSON first.
    func emit(raw type: String, key: String, json: Data) {
        var d = Data("{\"type\":\"\(type)\",\"\(key)\":".utf8)
        d.append(json)
        d.append(Data("}".utf8))
        deliver(d)
    }

    private func deliver(_ d: Data) {
        guard ready else { return }
        web.callAsyncJavaScript("window.__flock && window.__flock.receive(JSON.parse(payload))",
                                arguments: ["payload": String(decoding: d, as: UTF8.self)], in: nil, in: .page) { _ in }
    }

    // MARK: Window

    func setChrome(background: String?, dark: Bool) {
        if let bg = background, let c = NSColor(hexString: bg) {
            window.backgroundColor = c
            UserDefaults.standard.set(bg, forKey: "chrome.background")
        }
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        UserDefaults.standard.set(dark, forKey: "chrome.dark")
    }

    func drag() {
        guard let e = web.lastMouseDown, NSEvent.pressedMouseButtons & 1 == 1 else { return }
        window.performDrag(with: e)
    }

    /// What a double-click on a title bar does, as set in System Settings › Desktop & Dock.
    func titleBarDoubleClick() {
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": window.miniaturize(nil)
        case "None": break
        default: window.zoom(nil)
        }
    }

    /// Centers the traffic lights in the interface's 48pt header.
    func placeTrafficLights() {
        guard !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let mini = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let bar = close.superview?.superview else { return }
        let h = Self.headerHeight
        var f = bar.frame
        f.size.height = h
        f.origin.y = window.frame.height - h
        bar.frame = f
        let y = (h - close.frame.height) / 2
        for (i, b) in [close, mini, zoom].enumerated() {
            b.setFrameOrigin(NSPoint(x: 16 + CGFloat(i) * 20, y: y))
        }
    }

    func windowDidResize(_ notification: Notification) { placeTrafficLights() }
    func windowDidExitFullScreen(_ notification: Notification) { placeTrafficLights() }
    func windowDidEnterFullScreen(_ notification: Notification) { emit("fullscreen", ["on": true]) }
    func windowWillExitFullScreen(_ notification: Notification) { emit("fullscreen", ["on": false]) }

    func setZoom(_ z: CGFloat) {
        web.pageZoom = min(1.6, max(0.7, z))
        UserDefaults.standard.set(web.pageZoom, forKey: "zoom")
        emit("zoom", ["value": web.pageZoom])
    }

    func pickFolder(start: String?) async -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose the folder the agent works in"
        if let start { panel.directoryURL = URL(fileURLWithPath: start) }
        let r = await panel.beginSheetModal(for: window)
        return r == .OK ? panel.url?.path(percentEncoded: false) : nil
    }

    // MARK: Custom CSS and JS in ~/.config/flock

    static var customCSS: String? {
        try? String(contentsOfFile: Shepherd.configDirectory + "/custom.css", encoding: .utf8)
    }

    static func ensureCustomFiles() {
        let dir = Shepherd.configDirectory
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let css = dir + "/custom.css"
        if !FileManager.default.fileExists(atPath: css) {
            let seed = """
            /* Flock loads this file after its own styles and reloads it when you save.
               Every color is a CSS variable, so most changes are one line. A few to start from:

            :root {
              --radius: 0.5rem;
              --font-sans: "SF Pro Text", system-ui, sans-serif;
            }
            .flock-message { font-size: 15px; }
            [data-slot="sidebar"] { --sidebar-width: 280px; }
            */

            """
            try? seed.write(toFile: css, atomically: true, encoding: .utf8)
        }
        let js = dir + "/custom.js"
        if !FileManager.default.fileExists(atPath: js) {
            let seed = """
            // Flock runs this in its window after the interface loads. `window.flock` has the same calls the app uses,
            // for example: flock.on('state', s => console.log(s.threads.length))
            // Run `flock ui reload` after you change it.

            """
            try? seed.write(toFile: js, atomically: true, encoding: .utf8)
        }
    }

    func runCustomJS() {
        guard let js = try? String(contentsOfFile: Shepherd.configDirectory + "/custom.js", encoding: .utf8),
              !js.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        web.evaluateJavaScript("try {\n\(js)\n} catch (e) { console.error('custom.js', e) }") { _, _ in }
    }

    private func checkFiles() {
        func stamp(_ path: String) -> Date? {
            (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
        }
        func changed(_ path: String) -> Bool {
            let s = stamp(path)
            defer { stamps[path] = s }
            guard let old = stamps[path] else { return false }
            return old != s
        }
        let dir = Shepherd.configDirectory
        if stamps[dir + "/custom.css"] == nil, stamps.isEmpty {
            for f in ["/custom.css", "/custom.js"] { stamps[dir + f] = stamp(dir + f) ?? .distantPast }
        }
        if changed(dir + "/custom.css") { emit("css", ["css": Self.customCSS ?? ""]) }
        if changed(dir + "/custom.js") { reloadInterface() }
        if bridge.model.data.boss.devUI, let root = Self.uiRoot(bridge.model) {
            let index = root.path + "/index.html"
            if stamps[index] == nil { stamps[index] = stamp(index) ?? .distantPast } else if changed(index) { reloadInterface() }
        }
    }

    static func relaunch() {
        let path = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.bundlePath : (Bundle.main.executablePath ?? "")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        let open = Bundle.main.bundleURL.pathExtension == "app" ? "open \(Actions.shellQuote(path))" : Actions.shellQuote(path) + " &"
        p.arguments = ["-c", "sleep 1; \(open)"]
        try? p.run()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) }
    }

    // MARK: Navigation and panels

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        let own = url.scheme == "flock" || url.scheme == "about" ||
            (ProcessInfo.processInfo.environment["FLOCK_UI_URL"].map { url.absoluteString.hasPrefix($0) } ?? false)
        if own { return decisionHandler(.allow) }
        if ["http", "https", "mailto"].contains(url.scheme ?? "") { NSWorkspace.shared.open(url) }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, ["http", "https", "mailto"].contains(url.scheme ?? "") { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.allowedContentTypes = [.image]
        panel.beginSheetModal(for: window) { r in completionHandler(r == .OK ? panel.urls : nil) }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { load() }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        placeTrafficLights()
    }
}

extension NSColor {
    convenience init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
