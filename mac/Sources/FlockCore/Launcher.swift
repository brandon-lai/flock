import Foundation

/// What to start: a new agent, or a follow-up in an existing session.
public struct LaunchSpec: Sendable, Hashable {
    public var provider: Provider
    public var cwd: String
    public var prompt: String
    public var model: String?
    public var autonomy: Autonomy
    /// The session to continue; nil starts a new one.
    public var resume: String?
    /// For a new Claude or Copilot session, the id to give it (both accept one up front).
    public var newSessionId: String?
    /// Folders to put first on PATH (the boss agent gets `flock` this way), and extra environment.
    public var path: [String] = []
    public var env: [String: String] = [:]
    /// More folders the agent may work in besides `cwd`.
    public var addDirs: [String] = []

    public init(provider: Provider, cwd: String, prompt: String, model: String? = nil, autonomy: Autonomy,
                resume: String? = nil, newSessionId: String? = nil) {
        self.provider = provider
        self.cwd = cwd
        self.prompt = prompt
        self.model = model
        self.autonomy = autonomy
        self.resume = resume
        self.newSessionId = newSessionId
    }
}

public struct Command: Sendable, Hashable {
    public var executable: String
    public var arguments: [String]
    public var stdin: String?
    public var cwd: String
}

public enum Launcher {
    /// GUI apps start with a bare PATH; these are where the three CLIs install.
    public static var searchPath: [String] {
        let home = NSHomeDirectory()
        let env = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        return env + [home + "/.local/bin", home + "/.npm-global/bin", home + "/.bun/bin", home + "/.volta/bin",
                      "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
    }

    public static func resolve(_ name: String) -> String? {
        let fm = FileManager.default
        var seen: Set<String> = []
        for dir in searchPath where seen.insert(dir).inserted {
            let p = dir + "/" + name
            if fm.isExecutableFile(atPath: p) { return p }
        }
        // nvm keeps node globals under a versioned directory.
        let nvm = NSHomeDirectory() + "/.nvm/versions/node"
        for v in ((try? fm.contentsOfDirectory(atPath: nvm)) ?? []).sorted().reversed() {
            let p = "\(nvm)/\(v)/bin/\(name)"
            if fm.isExecutableFile(atPath: p) { return p }
        }
        return nil
    }

    public static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = Array(NSOrderedSet(array: searchPath)).compactMap { $0 as? String }.joined(separator: ":")
        env["NO_COLOR"] = "1"
        env["TERM"] = "dumb"
        return env
    }

    /// The command line for a spec. `executable` is the bare name; `resolve` finds it.
    public static func command(_ s: LaunchSpec) -> Command {
        var a: [String] = []
        var stdin: String? = s.prompt
        switch s.provider {
        case .claude:
            a = ["-p", "--output-format", "stream-json", "--verbose"]
            if let r = s.resume { a += ["--resume", r] } else if let id = s.newSessionId { a += ["--session-id", id] }
            if let m = s.model, !m.isEmpty { a += ["--model", m] }
            for d in s.addDirs { a += ["--add-dir", d] }
            switch s.autonomy {
            case .readOnly: a += ["--permission-mode", "plan"]
            case .edits: a += ["--permission-mode", "acceptEdits"]
            case .full: a += ["--dangerously-skip-permissions"]
            }
        case .codex:
            a = ["exec"]
            if let r = s.resume {
                // `resume` has no -s or -C: the sandbox goes in as config, the folder as the process cwd.
                a += ["resume", r, "--json", "--skip-git-repo-check"]
                switch s.autonomy {
                case .readOnly: a += ["-c", "sandbox_mode=\"read-only\""]
                case .edits: a += ["-c", "sandbox_mode=\"workspace-write\""]
                case .full: a += ["--dangerously-bypass-approvals-and-sandbox"]
                }
            } else {
                a += ["--json", "--skip-git-repo-check", "-C", s.cwd]
                for d in s.addDirs { a += ["--add-dir", d] }
                switch s.autonomy {
                case .readOnly: a += ["-s", "read-only"]
                case .edits: a += ["-s", "workspace-write"]
                case .full: a += ["--dangerously-bypass-approvals-and-sandbox"]
                }
            }
            if let m = s.model, !m.isEmpty { a += ["-m", m] }
            a.append("-")
        case .copilot:
            // Copilot has no stdin prompt; `--prompt=` keeps a prompt that starts with "-" from reading as a flag.
            stdin = nil
            a = ["--prompt=" + s.prompt, "--output-format", "json", "--no-ask-user", "--stream", "off"]
            if let r = s.resume { a += ["--resume=" + r] } else if let id = s.newSessionId { a += ["--session-id", id] }
            if let m = s.model, !m.isEmpty { a += ["--model", m] }
            for d in s.addDirs { a += ["--add-dir=" + d] }
            switch s.autonomy {
            // The tool flags are variadic, so the `=` form keeps the next flag from reading as a tool name.
            case .readOnly: a += ["--deny-tool=write", "--deny-tool=shell"]
            case .edits: a += ["--allow-tool=write"]
            case .full: a += ["--allow-all"]
            }
        }
        return Command(executable: s.provider.executable, arguments: a, stdin: stdin, cwd: s.cwd)
    }

    /// Codex prints `{"type":"thread.started","thread_id":…}` first; older builds put the id elsewhere.
    public static func codexSessionId(fromLine line: String) -> String? {
        guard let d = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        if let t = o["thread_id"] as? String { return t }
        if let msg = o["msg"] as? [String: Any], let s = msg["session_id"] as? String { return s }
        if let p = o["payload"] as? [String: Any], o["type"] as? String == "session_meta", let id = p["id"] as? String { return id }
        return nil
    }
}

/// Headless runs Flock started. Output goes to a log file so a failed run can be read later.
public final class Runs: @unchecked Sendable {
    public struct Run: Sendable, Hashable {
        public var id: String
        public var threadId: String?
        public var provider: Provider
        public var pid: Int32
        public var started: Date
        public var log: String

        public init(id: String, threadId: String?, provider: Provider, pid: Int32, started: Date, log: String) {
            self.id = id
            self.threadId = threadId
            self.provider = provider
            self.pid = pid
            self.started = started
            self.log = log
        }
    }

    public struct Exit: Sendable {
        public var run: Run
        public var status: Int32
        /// The last lines of output, for an error message when the status isn't zero.
        public var tail: String
    }

    private let lock = NSLock()
    private var processes: [String: Process] = [:]
    private var runs: [String: Run] = [:]
    public let logDir: String

    public init(logDir: String) {
        self.logDir = logDir
        try? FileManager.default.createDirectory(atPath: logDir, withIntermediateDirectories: true)
    }

    public var active: [Run] { lock.withLock { Array(runs.values) } }

    public func run(for threadId: String) -> Run? { lock.withLock { runs.values.first { $0.threadId == threadId } } }

    public enum Failure: Error, LocalizedError {
        case notInstalled(Provider)
        case folderMissing(String)

        public var errorDescription: String? {
            switch self {
            case .notInstalled(let p): "\(p.name) isn't installed, or isn't on your PATH. Install the `\(p.executable)` command and try again."
            case .folderMissing(let f): "The folder \(f) doesn't exist anymore."
            }
        }
    }

    /// Starts a run. `onSession` fires once the session id is known (immediately for Claude and Copilot,
    /// from the first output line for a new Codex thread). `onExit` fires on a background queue.
    @discardableResult
    public func start(_ spec: LaunchSpec, threadId: String?, onSession: @escaping @Sendable (String) -> Void,
                      onExit: @escaping @Sendable (Exit) -> Void) throws -> Run {
        guard let exe = Launcher.resolve(spec.provider.executable) else { throw Failure.notInstalled(spec.provider) }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: spec.cwd, isDirectory: &isDir), isDir.boolValue else { throw Failure.folderMissing(spec.cwd) }
        let cmd = Launcher.command(spec)
        let id = UUID().uuidString.lowercased()
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let log = "\(logDir)/\(stamp)-\(spec.provider.rawValue)-\(id.prefix(8)).log"
        FileManager.default.createFile(atPath: log, contents: Data("$ \(spec.provider.executable) \(cmd.arguments.map(Self.quote).joined(separator: " "))\n".utf8))
        let out = FileHandle(forWritingAtPath: log)
        out?.seekToEndOfFile()

        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = cmd.arguments
        p.currentDirectoryURL = URL(fileURLWithPath: spec.cwd)
        var env = Launcher.environment
        for (k, v) in spec.env { env[k] = v }
        if !spec.path.isEmpty { env["PATH"] = (spec.path + [env["PATH"] ?? ""]).joined(separator: ":") }
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        let input = Pipe()
        p.standardInput = cmd.stdin == nil ? FileHandle.nullDevice : input

        let knownSession = spec.resume ?? (spec.provider == .codex ? nil : spec.newSessionId)
        final class Box: @unchecked Sendable { var buffer = Data(); var reported = false; var tail: [String] = [] }
        let box = Box()
        let lock = self.lock
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            guard !d.isEmpty else { return }
            out?.write(d)
            lock.lock()
            box.buffer.append(d)
            var lines: [String] = []
            while let nl = box.buffer.firstIndex(of: 0x0A) {
                lines.append(String(decoding: box.buffer[box.buffer.startIndex..<nl], as: UTF8.self))
                box.buffer.removeSubrange(box.buffer.startIndex...nl)
            }
            box.tail = Array((box.tail + lines).suffix(12))
            let needId = !box.reported && knownSession == nil
            lock.unlock()
            if needId {
                for l in lines {
                    if let sid = Launcher.codexSessionId(fromLine: l) {
                        lock.withLock { box.reported = true }
                        onSession(sid)
                        break
                    }
                }
            }
        }
        let runId = id
        p.terminationHandler = { [weak self] proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            if let rest = try? pipe.fileHandleForReading.readToEnd(), !rest.isEmpty { out?.write(rest); box.tail.append(String(decoding: rest, as: UTF8.self)) }
            try? out?.close()
            guard let self else { return }
            let run = self.lock.withLock { () -> Run? in
                self.processes[runId] = nil
                return self.runs.removeValue(forKey: runId)
            }
            if let run {
                onExit(Exit(run: run, status: proc.terminationStatus, tail: Self.readable(box.tail)))
            }
        }
        try p.run()
        if let s = cmd.stdin {
            let h = input.fileHandleForWriting
            h.write(Data(s.utf8))
            try? h.close()
        }
        let run = Run(id: id, threadId: threadId ?? knownSession.map { AgentThread.key(spec.provider, $0) }, provider: spec.provider,
                      pid: p.processIdentifier, started: Date(), log: log)
        lock.withLock {
            processes[id] = p
            runs[id] = run
        }
        if let k = knownSession { onSession(k) }
        return run
    }

    /// Codex learns its id after starting; tie the run to the thread then.
    public func attach(runId: String, threadId: String) {
        lock.withLock { runs[runId]?.threadId = threadId }
    }

    public func stop(threadId: String) {
        let p = lock.withLock { () -> Process? in
            guard let r = runs.values.first(where: { $0.threadId == threadId }) else { return nil }
            return processes[r.id]
        }
        guard let p, p.isRunning else { return }
        p.interrupt()
        DispatchQueue.global().asyncAfter(deadline: .now() + 4) { if p.isRunning { p.terminate() } }
    }

    static func quote(_ s: String) -> String {
        if s.count > 80 { return "'" + s.prefix(77) + "…'" }
        return s.contains(where: { $0 == " " || $0 == "\"" || $0 == "'" }) ? "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" : s
    }

    /// Error lines worth showing a person: JSON events reduced to their message, blank lines dropped.
    static func readable(_ lines: [String]) -> String {
        var out: [String] = []
        for l in lines.joined(separator: "\n").split(separator: "\n") {
            let s = l.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty else { continue }
            if s.hasPrefix("{"), let d = s.data(using: .utf8), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                if let m = (o["error"] as? [String: Any])?["message"] as? String ?? o["error"] as? String ?? o["message"] as? String,
                   (o["type"] as? String ?? "").contains("error") || o["error"] != nil || o["is_error"] as? Bool == true {
                    out.append(m)
                } else if let r = o["result"] as? String, o["is_error"] as? Bool == true {
                    out.append(r)
                }
                continue
            }
            out.append(String(s))
        }
        return out.suffix(4).joined(separator: "\n")
    }
}
