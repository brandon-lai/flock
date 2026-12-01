import Darwin
import FlockCore
import Foundation

/// The `flock` command and the socket it talks to the running app over. Shepherd uses it to manage agents;
/// people can too.
enum Control {
    static var socketPath: String {
        ProcessInfo.processInfo.environment["FLOCK_SOCKET"] ?? Store.directory + "/flock.sock"
    }

    // MARK: Server

    final class Server: @unchecked Sendable {
        let path: String
        private var fd: Int32 = -1
        private let handle: @Sendable (String, [String: Any]) -> Data

        /// `handle` runs on a background thread and may block until the app answers.
        init(path: String, handle: @escaping @Sendable (String, [String: Any]) -> Data) {
            self.path = path
            self.handle = handle
        }

        @discardableResult func start() -> Bool {
            signal(SIGPIPE, SIG_IGN)
            try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            unlink(path)
            fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0, var addr = Control.address(path) else { return false }
            let ok = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            guard ok == 0 else { close(fd); return false }
            chmod(path, 0o600)
            guard listen(fd, 16) == 0 else { close(fd); return false }
            let t = Thread { [self] in acceptLoop() }
            t.name = "flock.control"
            t.start()
            return true
        }

        func stop() {
            if fd >= 0 { close(fd) }
            unlink(path)
        }

        private func acceptLoop() {
            while true {
                let c = accept(fd, nil, nil)
                if c < 0 {
                    if errno == EINTR { continue }
                    return
                }
                var on: Int32 = 1
                setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
                DispatchQueue.global(qos: .userInitiated).async { [self] in serve(c) }
            }
        }

        private func serve(_ c: Int32) {
            defer { close(c) }
            var input = Data()
            var buf = [UInt8](repeating: 0, count: 65536)
            while input.count < 8_000_000 {
                let n = read(c, &buf, buf.count)
                if n <= 0 { break }
                input.append(buf, count: n)
                if buf[n - 1] == 0x0A { break }
            }
            var reply: Data
            if let o = try? JSONSerialization.jsonObject(with: input) as? [String: Any], let method = o["method"] as? String {
                var params = o["params"] as? [String: Any] ?? [:]
                params["_from"] = "cli"
                reply = handle(method, params)
            } else {
                reply = Data(#"{"ok":false,"error":"Bad request"}"#.utf8)
            }
            reply.append(0x0A)
            reply.withUnsafeBytes { p in
                var off = 0
                while off < p.count {
                    let n = write(c, p.baseAddress! + off, p.count - off)
                    if n <= 0 { break }
                    off += n
                }
            }
        }
    }

    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { p in
            for (i, b) in bytes.enumerated() { p[i] = b }
            p[bytes.count] = 0
        }
        return addr
    }

    // MARK: Client

    enum CallError: Error { case notRunning, bad(String) }

    static func call(_ method: String, _ params: [String: Any] = [:], timeout: Int = 900) throws -> Any {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0, var addr = address(socketPath) else { throw CallError.notRunning }
        defer { close(fd) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: timeout, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard ok == 0 else { throw CallError.notRunning }
        var body = try JSONSerialization.data(withJSONObject: ["method": method, "params": params])
        body.append(0x0A)
        _ = body.withUnsafeBytes { write(fd, $0.baseAddress!, $0.count) }
        var out = Data()
        var buf = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = read(fd, &buf, buf.count)
            if n <= 0 { break }
            out.append(buf, count: n)
        }
        guard !out.isEmpty else { throw CallError.bad("Flock didn't answer.") }
        guard let v = try? JSONSerialization.jsonObject(with: out, options: .fragmentsAllowed) else {
            throw CallError.bad("Flock sent something unreadable.")
        }
        return v
    }

    // MARK: Command line

    static let help = """
    flock — talk to the running Flock app.

    Agents are named by id, the start of their session id, or their name.

      flock agents [--all]                     List conversations (--all includes hidden ones)
      flock read <agent> [--last N]            Show the last N turns (default 3)
      flock new --provider claude|codex|copilot --folder <path>
                [--name <name>] [--autonomy readOnly|edits|full] [--model <model>] <prompt | ->
                                               Start an agent. Prints its id.
      flock send <agent> <message | ->         Send a follow-up (queued if it's busy)
      flock wait <agent> [--timeout <seconds>] Wait until it finishes, then print its answer
      flock stop <agent>                       Stop a run Flock started
      flock rename <agent|#channel> <name>     Rename a conversation or channel
      flock hide <agent|#channel>              Hide from the sidebar (show brings it back)
      flock show <agent|#channel>
      flock open <agent|#channel|inbox|shepherd|settings>
                                               Bring Flock up on a conversation
      flock search <query>                     Search every conversation
      flock notify [--title <title>] <text>    Notify the person
      flock standup                            Post a standup now and print it
      flock ui reload                          Reload Flock's interface (after editing ui/ or custom.js)
      flock relaunch                           Restart Flock (after rebuilding it)
      flock state                              Everything, as JSON

    Add --json to any command for the raw answer.
    """

    static func cli(_ argv: [String]) -> Int32 {
        var args = argv
        let json = args.contains("--json")
        args.removeAll { $0 == "--json" }
        guard let cmd = args.first, !["help", "-h", "--help"].contains(cmd) else {
            print(help)
            return 0
        }
        args.removeFirst()

        func flag(_ name: String) -> String? {
            guard let i = args.firstIndex(of: "--" + name), i + 1 < args.count else { return nil }
            let v = args[i + 1]
            args.removeSubrange(i ... i + 1)
            return v
        }
        func has(_ name: String) -> Bool {
            guard let i = args.firstIndex(of: "--" + name) else { return false }
            args.remove(at: i)
            return true
        }
        func text() -> String {
            if args == ["-"] || args.isEmpty && isatty(0) == 0 {
                return String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
            }
            return args.joined(separator: " ")
        }
        func fail(_ s: String) -> Int32 {
            FileHandle.standardError.write(Data(("flock: " + s + "\n").utf8))
            return 1
        }
        func call(_ method: String, _ params: [String: Any] = [:]) -> Any? {
            do {
                return try callLaunching(method, params)
            } catch CallError.bad(let s) {
                _ = fail(s)
            } catch {
                _ = fail("Flock isn't running. Open Flock, then try again.")
            }
            return nil
        }
        /// Prints an outcome; true when it worked.
        func outcome(_ v: Any?) -> Int32 {
            guard let o = v as? [String: Any] else { return 1 }
            if json { printJSON(o); return o["ok"] as? Bool == true ? 0 : 1 }
            if o["ok"] as? Bool == true {
                if let t = (o["id"] as? String) ?? (o["text"] as? String), !t.isEmpty { print(t) }
                return 0
            }
            return fail(o["error"] as? String ?? "That didn't work.")
        }
        func needAgent() -> String? {
            guard let id = args.first else { return nil }
            args.removeFirst()
            return id
        }

        switch cmd {
        case "agents", "ls":
            guard let v = call("agents", ["all": has("all")]) else { return 1 }
            if json { printJSON(v); return 0 }
            guard let list = v as? [[String: Any]] else { return 1 }
            if list.isEmpty { print("No conversations yet."); return 0 }
            for t in list.sorted(by: { ($0["updated"] as? Double ?? 0) > ($1["updated"] as? Double ?? 0) }) {
                print(agentLine(t))
            }
            return 0

        case "agent", "status":
            guard let id = needAgent() else { return fail("Which agent? `flock agents` lists them.") }
            guard let v = call("agent", ["id": id]) else { return 1 }
            if json { printJSON(v); return 0 }
            guard let t = v as? [String: Any], t["id"] != nil else { return outcome(v) }
            print(agentLine(t))
            return 0

        case "read":
            let last = flag("last").flatMap(Int.init) ?? 3
            guard let id = needAgent() else { return fail("Which agent? `flock agents` lists them.") }
            guard let v = call("transcript", ["id": id]) else { return 1 }
            if json { printJSON(v); return 0 }
            guard let t = v as? [String: Any], let turns = t["turns"] as? [[String: Any]] else { return outcome(v) }
            if turns.isEmpty { print("Nothing yet."); return 0 }
            for turn in turns.suffix(max(1, last)) { print(turnText(turn)) }
            return 0

        case "new", "create":
            let provider = flag("provider") ?? "claude"
            let folder = flag("folder") ?? FileManager.default.currentDirectoryPath
            var p: [String: Any] = ["provider": provider, "folder": (folder as NSString).expandingTildeInPath]
            if let n = flag("name") { p["name"] = n }
            if let a = flag("autonomy") { p["autonomy"] = a }
            if let m = flag("model") { p["model"] = m }
            if let by = ProcessInfo.processInfo.environment["FLOCK_BY"] { p["by"] = by }
            let prompt = text()
            guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return fail("Give it a prompt.") }
            p["prompt"] = prompt
            return outcome(call("create", p))

        case "send", "tell":
            guard let id = needAgent() else { return fail("Which agent? `flock agents` lists them.") }
            return outcome(call("send", ["id": id, "text": text()]))

        case "wait":
            let timeout = flag("timeout").flatMap(Double.init) ?? 3600
            guard let id = needAgent() else { return fail("Which agent? `flock agents` lists them.") }
            let end = Date().addingTimeInterval(timeout)
            var seenWorking = false
            let started = Date()
            while true {
                guard let v = call("agent", ["id": id]), let t = v as? [String: Any], t["id"] != nil else { return outcome(nil) }
                let busy = t["running"] as? Bool == true || t["pending"] as? Bool == true || t["state"] as? String == "working"
                if busy { seenWorking = true }
                // A message sent just before this may not have started yet; give it a moment.
                if !busy, seenWorking || Date().timeIntervalSince(started) > 8 {
                    if json { printJSON(t); return 0 }
                    let state = t["state"] as? String ?? ""
                    if let tr = call("transcript", ["id": t["id"] as? String ?? id]) as? [String: Any],
                       let last = (tr["turns"] as? [[String: Any]])?.last {
                        print(turnText(last))
                    }
                    return state == "failed" ? 2 : 0
                }
                if Date() > end { return fail("Still working after \(Int(timeout))s.") }
                Thread.sleep(forTimeInterval: 3)
            }

        case "stop":
            guard let id = needAgent() else { return fail("Which agent?") }
            return outcome(call("stop", ["id": id]))

        case "rename":
            guard let id = needAgent() else { return fail("Rename what?") }
            return outcome(call("rename", ["key": id, "name": args.joined(separator: " ")]))

        case "hide", "show":
            guard let id = needAgent() else { return fail("\(cmd.capitalized) what?") }
            return outcome(call("hide", ["key": id, "hidden": cmd == "hide"]))

        case "open", "go":
            return outcome(call("navigate", ["id": args.joined(separator: " ")]))

        case "search", "find":
            let q = args.joined(separator: " ")
            guard !q.isEmpty else { return fail("Search for what?") }
            guard let v = call("search", ["q": q, "limit": 20]) else { return 1 }
            if json { printJSON(v); return 0 }
            guard let hits = v as? [[String: Any]] else { return 1 }
            if hits.isEmpty { print("Nothing matches \"\(q)\"."); return 0 }
            for h in hits {
                let title = (h["title"] as? String) ?? (h["name"] as? String) ?? ""
                let id = (h["threadId"] as? String).map { "  [\(shortId($0))]" } ?? ""
                print("• \(title)\(id)")
                if let s = h["snippet"] as? String, !s.isEmpty { print("  " + s.replacingOccurrences(of: "\n", with: " ")) }
            }
            return 0

        case "notify":
            let title = flag("title")
            var p: [String: Any] = ["text": text()]
            if let title { p["title"] = title }
            return outcome(call("notify", p))

        case "standup":
            guard let v = call("standup") else { return 1 }
            if json { printJSON(v); return 0 }
            guard let post = v as? [String: Any], let entries = post["entries"] as? [[String: Any]] else { return outcome(v) }
            if entries.isEmpty { print("Nothing to report."); return 0 }
            for e in entries {
                let name = e["name"] as? String ?? e["title"] as? String ?? ""
                let line = (e["summary"] as? String) ?? (e["done"] as? String) ?? ""
                print("• \(name): \(line)")
            }
            return 0

        case "ui":
            guard args.first == "reload" else { return fail("Try `flock ui reload`.") }
            return outcome(call("ui.reload"))

        case "relaunch":
            return outcome(call("relaunch"))

        case "state":
            guard let v = call("state") else { return 1 }
            printJSON(v)
            return 0

        default:
            return fail("Unknown command \(cmd). Try `flock help`.")
        }
    }

    /// Calls the app, opening it first if it isn't running.
    private static func callLaunching(_ method: String, _ params: [String: Any]) throws -> Any {
        do {
            return try call(method, params)
        } catch CallError.notRunning where ProcessInfo.processInfo.environment["FLOCK_SOCKET"] == nil {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-g", "-b", "dev.brandonlai.flock"]
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw CallError.notRunning }
            for _ in 0 ..< 40 {
                Thread.sleep(forTimeInterval: 0.5)
                if let v = try? call(method, params) { return v }
            }
            throw CallError.notRunning
        }
    }

    static func shortId(_ id: String) -> String {
        let s = id.split(separator: ":").last.map(String.init) ?? id
        return String(s.prefix(8))
    }

    private static func agentLine(_ t: [String: Any]) -> String {
        let name = t["name"] as? String ?? ""
        let provider = t["provider"] as? String ?? ""
        var state = t["state"] as? String ?? ""
        if state == "needsYou" { state = "needs you" }
        if t["running"] as? Bool == true || t["pending"] as? Bool == true { state = "working" }
        if let block = t["block"] as? [String: Any], let label = block["label"] as? String { state += " · in \(label)" }
        let project = t["project"] as? String ?? ""
        let ago = (t["updated"] as? Double).map { relative(Date(timeIntervalSince1970: $0 / 1000)) } ?? ""
        let id = shortId(t["sessionId"] as? String ?? t["id"] as? String ?? "")
        let flags = [t["boss"] as? Bool == true ? "boss" : nil, t["byBoss"] as? Bool == true ? "yours" : nil,
                     t["hidden"] as? Bool == true ? "hidden" : nil].compactMap { $0 }
        let extra = flags.isEmpty ? "" : " (" + flags.joined(separator: ", ") + ")"
        return "\(id)  \(name)\(extra)  ·  \(provider)  ·  \(state)  ·  \(project)  ·  \(ago)"
    }

    private static func turnText(_ turn: [String: Any]) -> String {
        var out = "> " + (turn["prompt"] as? String ?? "").replacingOccurrences(of: "\n", with: "\n> ") + "\n"
        let files = turn["files"] as? [String] ?? []
        let steps = turn["steps"] as? Int ?? 0
        if steps > 0 || !files.isEmpty {
            out += "[\(steps) steps" + (files.isEmpty ? "" : ", changed \(files.count) file\(files.count == 1 ? "" : "s")") + "]\n"
        }
        out += (turn["final"] as? String) ?? (turn["ended"] == nil ? "(still working)" : "(no answer)")
        return out + "\n"
    }

    private static func relative(_ d: Date) -> String {
        let s = Int(Date().timeIntervalSince(d))
        if s < 60 { return "just now" }
        if s < 3600 { return "\(s / 60)m ago" }
        if s < 86400 { return "\(s / 3600)h ago" }
        return "\(s / 86400)d ago"
    }

    private static func printJSON(_ v: Any) {
        if let d = try? JSONSerialization.data(withJSONObject: v, options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed]) {
            print(String(decoding: d, as: UTF8.self))
        }
    }
}
