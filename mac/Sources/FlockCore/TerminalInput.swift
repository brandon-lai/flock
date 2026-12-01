import CoreServices
import Darwin
import Foundation

/// The app (or multiplexer) an interactive agent session is running in.
public enum TerminalApp: String, Codable, Sendable, Hashable {
    /// Apple Terminal.app (com.apple.Terminal)
    case terminal
    /// iTerm2 (com.googlecode.iterm2)
    case iterm
    /// Inside a tmux pane, whatever app tmux's client runs in.
    case tmux
    case wezterm, ghostty, kitty, warp, alacritty
    /// Editor integrated terminals and extensions.
    case vscode, cursor, zed
    case unknown

    public var label: String {
        switch self {
        case .terminal: "Terminal"
        case .iterm: "iTerm2"
        case .tmux: "tmux"
        case .wezterm: "WezTerm"
        case .ghostty: "Ghostty"
        case .kitty: "kitty"
        case .warp: "Warp"
        case .alacritty: "Alacritty"
        case .vscode: "VS Code"
        case .cursor: "Cursor"
        case .zed: "Zed"
        case .unknown: "this terminal"
        }
    }

    /// For activating the app when `TerminalTarget.hostPid` isn't known.
    public var bundleIdentifier: String? {
        switch self {
        case .terminal: "com.apple.Terminal"
        case .iterm: "com.googlecode.iterm2"
        case .wezterm: "com.github.wez.wezterm"
        case .ghostty: "com.mitchellh.ghostty"
        case .kitty: "net.kovidgoyal.kitty"
        case .warp: "dev.warp.Warp-Stable"
        case .alacritty: "org.alacritty"
        case .vscode: "com.microsoft.VSCode"
        case .cursor: "com.todesktop.230313mzl4w4u92"
        case .zed: "dev.zed.Zed"
        case .tmux, .unknown: nil
        }
    }
}

/// Where an agent process lives, and whether Flock can type into it.
public struct TerminalTarget: Codable, Sendable, Hashable {
    public var app: TerminalApp
    /// The agent's controlling tty, e.g. "/dev/ttys003".
    public var tty: String?
    /// tmux pane id ("%3"), WezTerm pane id or kitty window id.
    public var pane: String?
    /// tmux server socket path (always filled in when known, so Flock's own environment doesn't matter),
    /// WezTerm's WEZTERM_UNIX_SOCKET, or kitty's listen_on address. nil means the default.
    public var socket: String?
    /// Whether `TerminalInput.send` is supported for this target.
    public var canType: Bool
    /// Human name for the UI: "Terminal", "iTerm2", "tmux", "Ghostty", "VS Code"…
    public var label: String
    /// The GUI app process that hosts it, for activation by the app layer.
    public var hostPid: Int32?
    /// The agent process. `send` checks it is still alive, on the same tty, and in the foreground.
    public var pid: Int32?
    /// Why `canType` is false, as a sentence for the UI.
    public var reason: String?
    /// The command-line tool Flock drives for this target (tmux, wezterm, kitten).
    public var cli: String?

    public init(app: TerminalApp, tty: String? = nil, pane: String? = nil, socket: String? = nil, canType: Bool = false,
                label: String? = nil, hostPid: Int32? = nil, pid: Int32? = nil, reason: String? = nil, cli: String? = nil) {
        self.app = app
        self.tty = tty
        self.pane = pane
        self.socket = socket
        self.canType = canType
        self.label = label ?? app.label
        self.hostPid = hostPid
        self.pid = pid
        self.reason = reason
        self.cli = cli
    }
}

public enum TerminalInputError: Error, LocalizedError, Equatable {
    /// The process is gone, or it has no terminal.
    case notFound
    /// An app label ("Ghostty"), or a full sentence saying why.
    case unsupported(String)
    /// macOS Automation (Apple Events) permission was denied for the named app.
    case permissionDenied(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .notFound:
            "Flock couldn't find this session's terminal. It may have closed."
        case .unsupported(let s):
            s.hasSuffix(".") ? s : "\(s) doesn't let other apps type into it."
        case .permissionDenied(let app):
            "Flock isn't allowed to control \(app). Allow it in System Settings › Privacy & Security › Automation, then try again."
        case .failed(let s):
            s
        }
    }
}

/// Whether macOS lets Flock send Apple Events to a terminal app.
public enum AutomationPermission: String, Sendable {
    case granted, denied, undetermined, notRunning
    /// The target is driven by a command-line tool, not Apple Events.
    case notNeeded
}

/// Finds the terminal an agent session runs in and types into it, as if the person had.
public enum TerminalInput {
    /// The pause between the text and Return. TUIs (Claude Code, Codex, Copilot) treat text and Return
    /// arriving in one burst as a paste and insert a newline instead of submitting.
    static let returnDelay: TimeInterval = 0.3
    /// Long enough for a busy app, short enough that an unanswered Automation prompt can't hang a send.
    static let osascriptTimeout: TimeInterval = 8

    // MARK: Locating

    /// Where the agent process `pid` is running: its controlling tty and the terminal that hosts it.
    /// Cheap enough to call on demand (a few syscalls, plus one or two CLI calls for tmux, WezTerm or kitty).
    /// nil when the process doesn't exist.
    public static func locate(pid: Int32) -> TerminalTarget? {
        guard let me = info(pid) else { return nil }
        let tty = ttyPath(me.tdev)
        let chain = ancestry(of: pid)
        var target = TerminalTarget(app: .unknown, tty: tty, pid: pid)

        var host: Int?
        for (i, a) in chain.enumerated() {
            if let app = classify(a) {
                target.app = app
                target.label = app.label
                host = i
                break
            }
        }
        if host == nil, let i = chain.firstIndex(where: { isAppMain($0.path) }) {
            target.label = appName(chain[i].path) ?? target.label
            host = i
        }
        if let host {
            target.hostPid = chain[host...].first(where: { isAppMain($0.path) })?.pid
        }

        switch target.app {
        case .terminal, .iterm:
            target.canType = tty != nil
        case .tmux:
            if let host { resolveTmux(&target, server: chain[host], env: environment(pid)) }
        case .wezterm:
            if let host { resolveWezterm(&target, gui: chain[host], env: environment(pid)) }
        case .kitty:
            if let host { resolveKitty(&target, gui: chain[host], env: environment(pid)) }
        case .ghostty, .warp, .alacritty:
            target.reason = "\(target.label) doesn't let other apps type into it."
        case .vscode, .cursor, .zed:
            target.reason = "\(target.label)'s terminal doesn't let other apps type into it."
        case .unknown:
            target.reason = "Flock doesn't know how to type into \(target.label)."
        }
        if tty == nil {
            target.canType = false
            target.reason = target.reason ?? "This session isn't attached to a terminal."
        }
        return target
    }

    // MARK: Typing

    /// Types `text` into the target and presses Return, so the CLI receives it as a new prompt.
    /// Synchronous and may take a few seconds (Apple Events); call it off the main thread.
    ///
    /// Multi-line text is sent as a bracketed paste (ESC[200~ … ESC[201~) so a TUI keeps the newlines
    /// instead of submitting at the first one; single-line text is typed as-is. Return goes separately,
    /// `returnDelay` later, wherever the terminal allows it.
    public static func send(_ text: String, to target: TerminalTarget) -> Result<Void, TerminalInputError> {
        guard target.canType else { return .failure(.unsupported(target.reason ?? target.label)) }
        guard let tty = target.tty else { return .failure(.notFound) }
        if let pid = target.pid {
            guard let p = info(pid), ttyPath(p.tdev) == tty else { return .failure(.notFound) }
            // Typing into a suspended agent would land in the shell behind it and run as a command.
            guard p.tpgid == p.pgid else {
                return .failure(.failed("The agent isn't in the foreground of its terminal (it may be suspended), so Flock didn't type into it."))
            }
        }
        let text = clean(text)
        guard !text.isEmpty else { return .failure(.failed("There's nothing to send.")) }

        switch target.app {
        case .terminal, .iterm:
            let args = osascriptArguments(for: target, action: "send", text: text)
            guard !args.isEmpty else { return .failure(.notFound) }
            guard args.reduce(0, { $0 + $1.utf8.count }) < 200_000 else {
                return .failure(.failed("That message is too long to type into \(target.label)."))
            }
            switch osascript(args, app: target.label) {
            case .success(let out): return out == "ok" ? .success(()) : .failure(.notFound)
            case .failure(let e): return .failure(e)
            }
        case .tmux:
            return sendTmux(text, to: target)
        case .wezterm:
            return sendWezterm(text, to: target)
        case .kitty:
            return sendKitty(text, to: target)
        default:
            return .failure(.unsupported(target.reason ?? target.label))
        }
    }

    /// Brings the exact tab or pane forward where possible. Returns false if it could do nothing;
    /// the app layer can still activate `hostPid` / `app.bundleIdentifier`.
    @discardableResult public static func focus(_ target: TerminalTarget) -> Bool {
        focus(target, depth: 0)
    }

    private static func focus(_ target: TerminalTarget, depth: Int) -> Bool {
        switch target.app {
        case .terminal, .iterm:
            let args = osascriptArguments(for: target, action: "focus")
            guard !args.isEmpty, case .success(let out) = osascript(args, app: target.label) else { return false }
            return out == "ok"
        case .tmux:
            guard let pane = target.pane, let cli = target.cli ?? which("tmux") else { return false }
            let base = tmuxBase(target.socket)
            guard run(cli, base + ["select-window", "-t", pane])?.status == 0 else { return false }
            _ = run(cli, base + ["select-pane", "-t", pane])
            // Then bring forward the terminal tab the tmux client is showing, if Flock can script it.
            guard depth < 3, let client = tmuxClient(cli, base: base, pane: pane, switchIfNeeded: true),
                  let outer = locate(pid: client) else { return true }
            _ = focus(outer, depth: depth + 1)
            return true
        case .wezterm:
            guard let pane = target.pane, let cli = target.cli else { return false }
            return run(cli, ["cli", "activate-pane", "--pane-id", pane], env: weztermEnv(target))?.status == 0
        case .kitty:
            guard let pane = target.pane, let cli = target.cli, let socket = target.socket else { return false }
            return run(cli, ["@", "--to", socket, "focus-window", "--match", "id:\(pane)"])?.status == 0
        default:
            return false
        }
    }

    /// Whether macOS lets Flock send Apple Events to the target's app (Terminal, iTerm2). With `ask`,
    /// shows the Automation prompt if the person hasn't decided yet; that blocks, so call it off the main thread.
    public static func automationPermission(for app: TerminalApp, ask: Bool) -> AutomationPermission {
        guard app == .terminal || app == .iterm, let id = app.bundleIdentifier else { return .notNeeded }
        var address = AEAddressDesc()
        let bytes = Array(id.utf8)
        let made = bytes.withUnsafeBytes { AECreateDesc(DescType(typeApplicationBundleID), $0.baseAddress, $0.count, &address) }
        guard made == noErr else { return .undetermined }
        defer { AEDisposeDesc(&address) }
        let status = AEDeterminePermissionToAutomateTarget(&address, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask)
        switch Int(status) {
        case Int(noErr): return .granted
        case Int(errAEEventNotPermitted): return .denied
        case Int(procNotFound): return .notRunning
        default: return .undetermined
        }
    }

    // MARK: Pure helpers

    /// What gets typed. Line endings are normalized, control characters (including ESC, so text can't
    /// end a paste early) are dropped, and blank leading/trailing lines are trimmed. With `bracketed`,
    /// text containing newlines or tabs is wrapped in bracketed-paste markers with CR line breaks, as a
    /// terminal would paste it; without it, it keeps LF breaks for tools that frame pastes themselves (tmux, WezTerm).
    public static func payload(_ text: String, bracketed: Bool) -> String {
        let s = clean(text)
        guard bracketed, s.contains(where: { $0 == "\n" || $0 == "\t" }) else { return s }
        return "\u{1B}[200~" + s.replacingOccurrences(of: "\n", with: "\r") + "\u{1B}[201~"
    }

    /// The full argument list for /usr/bin/osascript (without the executable itself) for `action`
    /// "send" or "focus". The script is fixed; the tty and the text travel as arguments (`on run argv`),
    /// never inside the script source. Empty when the target isn't Terminal or iTerm2, or has no tty.
    public static func osascriptArguments(for target: TerminalTarget, action: String, text: String = "") -> [String] {
        guard let tty = target.tty else { return [] }
        let script: [String]
        switch (target.app, action) {
        case (.terminal, "send"): script = terminalScript(["do script textArg in t"])
        case (.terminal, "focus"): script = terminalScript(["set selected of t to true", "set index of w to 1", "activate"])
        case (.iterm, "send"):
            script = itermScript([
                "tell s to write text textArg without newline",
                "delay \(String(format: "%.2f", returnDelay))",
                "tell s to write text (character id 13) without newline",
            ])
        case (.iterm, "focus"): script = itermScript(["select w", "tell t to select", "tell s to select", "activate"])
        default: return []
        }
        var argv = script.flatMap { ["-e", $0] }
        // The tty comes first: it starts with "/", so osascript's option parsing stops before the text.
        argv.append(tty)
        if action == "send" { argv.append(payload(text, bracketed: true)) }
        return argv
    }

    // Terminal.app's `do script … in tab` writes the text plus "\r" to the tab's pty in one go (checked
    // against Terminal's binary), so it can't pause before Return; multi-line text goes bracketed.
    private static func terminalScript(_ body: [String]) -> [String] {
        ["on run argv",
         "set ttyArg to item 1 of argv",
         "set textArg to \"\"",
         "if (count of argv) > 1 then set textArg to item 2 of argv",
         "if application id \"com.apple.Terminal\" is not running then return \"missing\"",
         "tell application id \"com.apple.Terminal\"",
         "repeat with w in windows",
         "repeat with t in tabs of w",
         "set hit to false",
         "try",
         "set hit to (tty of t is ttyArg)",
         "end try",
         "if hit then"]
            + body
            + ["return \"ok\"", "end if", "end repeat", "end repeat", "end tell", "return \"missing\"", "end run"]
    }

    private static func itermScript(_ body: [String]) -> [String] {
        ["on run argv",
         "set ttyArg to item 1 of argv",
         "set textArg to \"\"",
         "if (count of argv) > 1 then set textArg to item 2 of argv",
         "if application id \"com.googlecode.iterm2\" is not running then return \"missing\"",
         "tell application id \"com.googlecode.iterm2\"",
         "repeat with w in windows",
         "repeat with t in tabs of w",
         "repeat with s in sessions of t",
         "set hit to false",
         "try",
         "set hit to (tty of s is ttyArg)",
         "end try",
         "if hit then"]
            + body
            + ["return \"ok\"", "end if", "end repeat", "end repeat", "end repeat", "end tell", "return \"missing\"", "end run"]
    }

    static func clean(_ text: String) -> String {
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let kept = unified.unicodeScalars.filter { u in
            u == "\n" || u == "\t" || !(u.value < 0x20 || (0x7F...0x9F).contains(u.value))
        }
        var lines = String(String.UnicodeScalarView(kept)).components(separatedBy: "\n")
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        var s = lines.joined(separator: "\n")
        while let last = s.unicodeScalars.last, CharacterSet.whitespaces.contains(last) { s.unicodeScalars.removeLast() }
        return s
    }

    // MARK: tmux

    private static func tmuxBase(_ socket: String?) -> [String] {
        socket.map { ["-S", $0] } ?? []
    }

    private static func resolveTmux(_ t: inout TerminalTarget, server: Ancestor, env: [String: String]) {
        // macOS hides the environment of Apple's own binaries, so $TMUX is a fast path and the server's
        // arguments are the fallback.
        let socket = env["TMUX"].flatMap { tmuxSocket(fromEnv: $0, server: server.pid) }
            ?? tmuxSocket(args: Processes.args(server.pid), env: environment(server.pid), uid: info(server.pid)?.uid ?? getuid())
        t.socket = socket
        // The server's own binary speaks its protocol version; fall back to whatever is on PATH.
        let own = path(server.pid).flatMap { FileManager.default.isExecutableFile(atPath: $0) ? $0 : nil }
        guard let cli = own ?? which("tmux") else {
            t.reason = "Flock couldn't find the tmux command."
            return
        }
        t.cli = cli
        let base = tmuxBase(socket)
        guard let tty = t.tty,
              let r = run(cli, base + ["list-panes", "-a", "-F", "#{pane_tty} #{pane_id}"]), r.status == 0 else {
            t.reason = "Flock couldn't reach this tmux server."
            return
        }
        for line in r.out.split(separator: "\n") {
            let f = line.split(separator: " ", maxSplits: 1)
            if f.count == 2, f[0] == tty { t.pane = String(f[1]) }
        }
        guard let pane = t.pane else {
            t.reason = "Flock couldn't find this session's tmux pane."
            return
        }
        t.canType = true
        if let client = tmuxClient(cli, base: base, pane: pane, switchIfNeeded: false) {
            t.hostPid = ancestry(of: client).first(where: { isAppMain($0.path) })?.pid
        }
    }

    /// The pid of the tmux client most recently active on the pane's session. With `switchIfNeeded`,
    /// when no client shows that session, the most recent client is switched to it.
    private static func tmuxClient(_ cli: String, base: [String], pane: String, switchIfNeeded: Bool) -> pid_t? {
        guard let s = run(cli, base + ["display-message", "-p", "-t", pane, "#{session_id}"]), s.status == 0,
              let c = run(cli, base + ["list-clients", "-F", "#{client_activity} #{client_pid} #{session_id} #{client_tty}"]), c.status == 0
        else { return nil }
        let session = s.out.trimmingCharacters(in: .whitespacesAndNewlines)
        let clients = c.out.split(separator: "\n").compactMap { line -> (activity: Int, pid: pid_t, session: String, tty: String)? in
            let f = line.split(separator: " ", maxSplits: 3).map(String.init)
            guard f.count == 4, let pid = pid_t(f[1]) else { return nil }
            return (Int(f[0]) ?? 0, pid, f[2], f[3])
        }.sorted { $0.activity > $1.activity }
        if let mine = clients.first(where: { $0.session == session }) { return mine.pid }
        guard switchIfNeeded, let any = clients.first,
              run(cli, base + ["switch-client", "-c", any.tty, "-t", pane])?.status == 0 else { return nil }
        return any.pid
    }

    /// The socket from a pane's `TMUX=<socket>,<server pid>,<session>`, if it names this server.
    static func tmuxSocket(fromEnv value: String, server: pid_t) -> String? {
        let parts = value.components(separatedBy: ",")
        guard parts.count >= 3, pid_t(parts[parts.count - 2]) == server else { return nil }
        let socket = parts.dropLast(2).joined(separator: ",")
        return socket.isEmpty ? nil : socket
    }

    /// The socket a tmux server listens on, from its command line (`-S path` wins over `-L name`)
    /// and TMUX_TMPDIR in its environment, the way tmux itself resolves it.
    static func tmuxSocket(args: [String], env: [String: String], uid: uid_t) -> String {
        var label = "default"
        var explicit: String?
        var i = 1
        scan: while i < args.count {
            let a = args[i]
            guard a.hasPrefix("-"), a.count > 1, a != "--" else { break }
            let flags = Array(a.dropFirst())
            var next = i + 1
            for (j, f) in flags.enumerated() where "cfLST".contains(f) {
                let rest = String(flags[(j + 1)...])
                var value = rest
                if rest.isEmpty {
                    guard i + 1 < args.count else { break scan }
                    value = args[i + 1]
                    next = i + 2
                }
                if f == "S" { explicit = value }
                if f == "L" { label = value }
                break
            }
            i = next
        }
        if let explicit { return explicit }
        let base = env["TMUX_TMPDIR"].flatMap { $0.isEmpty ? nil : $0 } ?? "/tmp"
        var dir = base
        if let real = realpath(base, nil) {
            dir = String(cString: real)
            free(real)
        }
        return "\(dir)/tmux-\(uid)/\(label)"
    }

    private static func sendTmux(_ text: String, to t: TerminalTarget) -> Result<Void, TerminalInputError> {
        guard let pane = t.pane, let cli = t.cli ?? which("tmux") else { return .failure(.notFound) }
        let base = tmuxBase(t.socket)
        let buffer = "flock-\(UUID().uuidString.prefix(8))"
        // A named buffer leaves the person's paste buffer alone; -p brackets only if the app asked for it,
        // and -d deletes the buffer afterwards. tmux turns LF into CR as a terminal paste would.
        let steps: [([String], Data?)] = [
            (["load-buffer", "-b", buffer, "-"], Data(payload(text, bracketed: false).utf8)),
            (["paste-buffer", "-p", "-d", "-b", buffer, "-t", pane], nil),
        ]
        for (args, input) in steps {
            guard let r = run(cli, base + args, input: input) else { return .failure(.failed("Couldn't run tmux.")) }
            if r.status != 0 {
                _ = run(cli, base + ["delete-buffer", "-b", buffer])
                return .failure(tmuxError(r.err))
            }
        }
        Thread.sleep(forTimeInterval: returnDelay)
        guard let r = run(cli, base + ["send-keys", "-t", pane, "Enter"]) else { return .failure(.failed("Couldn't run tmux.")) }
        return r.status == 0 ? .success(()) : .failure(tmuxError(r.err))
    }

    private static func tmuxError(_ err: String) -> TerminalInputError {
        let e = err.trimmingCharacters(in: .whitespacesAndNewlines)
        if e.contains("can't find") || e.contains("no server running") || e.contains("error connecting") { return .notFound }
        return .failed(e.isEmpty ? "tmux couldn't type into the pane." : "tmux: \(e)")
    }

    // MARK: WezTerm

    private static func weztermEnv(_ t: TerminalTarget) -> [String: String] {
        t.socket.map { ["WEZTERM_UNIX_SOCKET": $0] } ?? [:]
    }

    private static func resolveWezterm(_ t: inout TerminalTarget, gui: Ancestor, env: [String: String]) {
        let sibling = (gui.path as NSString).deletingLastPathComponent + "/wezterm"
        let candidates = [sibling, which("wezterm"), "/Applications/WezTerm.app/Contents/MacOS/wezterm"].compactMap { $0 }
        guard let cli = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            t.reason = "Flock couldn't find the wezterm command, so it can't type into WezTerm."
            return
        }
        t.cli = cli
        t.socket = env["WEZTERM_UNIX_SOCKET"]
        if let tty = t.tty,
           let r = run(cli, ["cli", "list", "--format", "json"], env: weztermEnv(t)), r.status == 0,
           let panes = (try? JSONSerialization.jsonObject(with: Data(r.out.utf8))) as? [[String: Any]],
           let match = panes.first(where: { $0["tty_name"] as? String == tty }),
           let id = match["pane_id"] as? Int {
            t.pane = String(id)
        } else {
            t.pane = env["WEZTERM_PANE"]
        }
        if t.pane == nil {
            t.reason = "Flock couldn't find this session's WezTerm pane."
        } else {
            t.canType = true
        }
    }

    private static func sendWezterm(_ text: String, to t: TerminalTarget) -> Result<Void, TerminalInputError> {
        guard let pane = t.pane, let cli = t.cli else { return .failure(.notFound) }
        let env = weztermEnv(t)
        // The text goes from stdin (so a leading "-" can't read as a flag) in paste mode: WezTerm brackets it
        // if the app asked for that. Return goes raw.
        guard let r = run(cli, ["cli", "send-text", "--pane-id", pane], input: Data(payload(text, bracketed: false).utf8), env: env) else {
            return .failure(.failed("Couldn't run wezterm."))
        }
        guard r.status == 0 else { return .failure(.failed("WezTerm: \(r.err.trimmingCharacters(in: .whitespacesAndNewlines))")) }
        Thread.sleep(forTimeInterval: returnDelay)
        guard let e = run(cli, ["cli", "send-text", "--pane-id", pane, "--no-paste"], input: Data("\r".utf8), env: env), e.status == 0 else {
            return .failure(.failed("WezTerm didn't take the Return key."))
        }
        return .success(())
    }

    // MARK: kitty

    private static func resolveKitty(_ t: inout TerminalTarget, gui: Ancestor, env: [String: String]) {
        let dir = (gui.path as NSString).deletingLastPathComponent
        let candidates = [dir + "/kitten", which("kitten"), dir + "/kitty", which("kitty")].compactMap { $0 }
        let off = "kitty only lets other apps type into it with remote control on (allow_remote_control and listen_on in kitty.conf)."
        guard let cli = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }),
              let socket = env["KITTY_LISTEN_ON"], !socket.isEmpty,
              let window = env["KITTY_WINDOW_ID"], !window.isEmpty else {
            t.reason = off
            return
        }
        t.cli = cli
        t.socket = socket
        t.pane = window
        guard let r = run(cli, ["@", "--to", socket, "ls"], timeout: 3), r.status == 0 else {
            t.reason = off
            return
        }
        t.canType = true
    }

    private static func sendKitty(_ text: String, to t: TerminalTarget) -> Result<Void, TerminalInputError> {
        guard let pane = t.pane, let cli = t.cli, let socket = t.socket else { return .failure(.notFound) }
        let base = ["@", "--to", socket, "send-text", "--match", "id:\(pane)", "--stdin"]
        guard let r = run(cli, base, input: Data(payload(text, bracketed: true).utf8)), r.status == 0 else {
            return .failure(.failed("kitty didn't accept the text. Check that remote control is on."))
        }
        Thread.sleep(forTimeInterval: returnDelay)
        guard let e = run(cli, base, input: Data("\r".utf8)), e.status == 0 else {
            return .failure(.failed("kitty didn't take the Return key."))
        }
        return .success(())
    }

    // MARK: osascript

    private static func osascript(_ args: [String], app: String) -> Result<String, TerminalInputError> {
        guard let r = run("/usr/bin/osascript", args, timeout: osascriptTimeout) else {
            return .failure(.failed("Flock couldn't run osascript."))
        }
        if r.timedOut {
            return .failure(.failed("\(app) didn't answer. If macOS is asking whether Flock may control \(app), allow it and try again."))
        }
        guard r.status == 0 else {
            if r.err.contains("-1743") || r.err.contains("-1744") { return .failure(.permissionDenied(app)) }
            if r.err.contains("(-600)") || r.err.contains("(-1728)") { return .failure(.notFound) }
            let e = r.err.trimmingCharacters(in: .whitespacesAndNewlines)
            return .failure(.failed(e.isEmpty ? "\(app) didn't take the text." : e))
        }
        let out = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
        return out == "missing" ? .failure(.notFound) : .success(out)
    }

    // MARK: Processes

    struct Info {
        var ppid: pid_t
        var pgid: pid_t
        /// The foreground process group of the controlling tty.
        var tpgid: pid_t
        var tdev: dev_t
        var uid: uid_t
        var name: String
    }

    struct Ancestor {
        var pid: pid_t
        var name: String
        var path: String
    }

    static func info(_ pid: pid_t) -> Info? {
        guard pid > 0 else { return nil }
        var kp = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &kp, &size, nil, 0) == 0, size > 0 else { return nil }
        let name = withUnsafeBytes(of: kp.kp_proc.p_comm) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return Info(ppid: kp.kp_eproc.e_ppid, pgid: kp.kp_eproc.e_pgid, tpgid: kp.kp_eproc.e_tpgid,
                    tdev: kp.kp_eproc.e_tdev, uid: kp.kp_eproc.e_ucred.cr_uid, name: name)
    }

    static func ttyPath(_ dev: dev_t) -> String? {
        guard dev != -1, let name = devname(dev, S_IFCHR) else { return nil }
        let s = String(cString: name)
        return s.isEmpty || s == "??" ? nil : "/dev/" + s
    }

    static func path(_ pid: pid_t) -> String? {
        var buf = [UInt8](repeating: 0, count: 4096)
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(decoding: buf.prefix(Int(n)), as: UTF8.self) : nil
    }

    /// Parents of `pid`, nearest first. Walks one process at a time instead of snapshotting the whole
    /// table, and stops quietly if a process exits mid-walk.
    static func ancestry(of pid: pid_t) -> [Ancestor] {
        var out: [Ancestor] = []
        var cur = info(pid)?.ppid ?? 0
        while cur > 1, out.count < 32, let i = info(cur) {
            out.append(Ancestor(pid: cur, name: i.name, path: path(cur) ?? ""))
            cur = i.ppid
        }
        return out
    }

    static func classify(_ a: Ancestor) -> TerminalApp? {
        let p = a.path
        let n = a.name.lowercased()
        func inApp(_ names: String...) -> Bool { names.contains { p.contains("/\($0).app/") } }
        if n == "tmux" || (p as NSString).lastPathComponent == "tmux" { return .tmux }
        if inApp("Terminal") { return .terminal }
        if inApp("iTerm", "iTerm2") || n.hasPrefix("itermserver") { return .iterm }
        if inApp("WezTerm") || n.hasPrefix("wezterm") { return .wezterm }
        if inApp("Ghostty") || n == "ghostty" { return .ghostty }
        if inApp("kitty") || n == "kitty" { return .kitty }
        if inApp("Warp", "WarpPreview") { return .warp }
        if inApp("Alacritty") || n == "alacritty" { return .alacritty }
        if p.contains("/Visual Studio Code") && p.contains(".app/") || inApp("VSCodium") { return .vscode }
        if inApp("Cursor") { return .cursor }
        if inApp("Zed", "Zed Preview", "Zed Nightly") { return .zed }
        return nil
    }

    /// An app's main executable (X.app/Contents/MacOS/X), not a helper app nested inside it.
    static func isAppMain(_ path: String) -> Bool {
        guard let r = path.range(of: ".app/Contents/MacOS/") else { return false }
        return !path[r.upperBound...].contains("/") && path[..<r.lowerBound].range(of: ".app/") == nil
    }

    private static func appName(_ path: String) -> String? {
        guard let r = path.range(of: ".app/"), let name = path[..<r.lowerBound].split(separator: "/").last else { return nil }
        return String(name)
    }

    /// The environment a process started with, via KERN_PROCARGS2 (same-user processes only).
    static func environment(_ pid: pid_t) -> [String: String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return [:] }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > 4 else { return [:] }
        let argc = Int(buf.withUnsafeBytes { $0.load(as: Int32.self) })
        var i = 4
        while i < size, buf[i] != 0 { i += 1 } // executable path
        while i < size, buf[i] == 0 { i += 1 }
        var skipped = 0
        while skipped < argc, i < size {
            while i < size, buf[i] != 0 { i += 1 }
            i += 1
            skipped += 1
        }
        var env: [String: String] = [:]
        while i < size {
            let start = i
            while i < size, buf[i] != 0 { i += 1 }
            if i == start { break }
            let entry = String(decoding: buf[start..<i], as: UTF8.self)
            if let eq = entry.firstIndex(of: "="), eq != entry.startIndex {
                let key = String(entry[..<eq])
                if env[key] == nil { env[key] = String(entry[entry.index(after: eq)...]) }
            }
            i += 1
        }
        return env
    }

    // MARK: Subprocesses

    /// Finds a command on PATH, then where Homebrew, MacPorts and Nix put it (apps launched from Finder get a bare PATH).
    static func which(_ name: String) -> String? {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let dirs = path.split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", NSHomeDirectory() + "/.nix-profile/bin", "/run/current-system/sw/bin"]
        for dir in dirs where !dir.isEmpty {
            let candidate = dir + "/" + name
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    struct Output {
        var status: Int32
        var out: String
        var err: String
        var timedOut: Bool
    }

    private final class Collected: @unchecked Sendable {
        let lock = NSLock()
        var out = Data()
        var err = Data()
    }

    /// Runs a command to completion, killing it after `timeout`. nil if it couldn't start.
    static func run(_ exe: String, _ args: [String], input: Data? = nil, env: [String: String] = [:], timeout: TimeInterval = 5) -> Output? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        if !env.isEmpty { p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 } }
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        let inPipe = input == nil ? nil : Pipe()
        p.standardInput = inPipe ?? FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in exited.signal() }
        do { try p.run() } catch { return nil }

        let box = Collected()
        let readers = DispatchGroup()
        for (pipe, isOut) in [(outPipe, true), (errPipe, false)] {
            readers.enter()
            DispatchQueue.global().async {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                box.lock.lock()
                if isOut { box.out = data } else { box.err = data }
                box.lock.unlock()
                readers.leave()
            }
        }
        if let inPipe, let input {
            let fh = inPipe.fileHandleForWriting
            _ = fcntl(fh.fileDescriptor, F_SETNOSIGPIPE, 1) // a child that exits early mustn't kill us with SIGPIPE
            DispatchQueue.global().async {
                try? fh.write(contentsOf: input)
                try? fh.close()
            }
        }

        var timedOut = false
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            p.terminate()
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(p.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
        }
        _ = readers.wait(timeout: .now() + 1)
        box.lock.lock()
        defer { box.lock.unlock() }
        return Output(status: p.isRunning ? -1 : p.terminationStatus,
                      out: String(decoding: box.out, as: UTF8.self),
                      err: String(decoding: box.err, as: UTF8.self),
                      timedOut: timedOut)
    }
}
