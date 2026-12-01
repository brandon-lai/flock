import Foundation
import SQLite3

/// Read-only SQLite access, enough to list Codex threads.
final class SQLiteReader {
    private var db: OpaquePointer?

    init?(path: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else { return nil }
        // A WAL database with no -wal file beside it (no writer since its last clean close) can't be opened
        // read-only the normal way; `immutable` reads it without creating anything next to it.
        let uri = URL(fileURLWithPath: path).absoluteString + (fm.fileExists(atPath: path + "-wal") ? "?mode=ro" : "?immutable=1")
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db)
            db = nil
            return nil
        }
        sqlite3_busy_timeout(db, 200)
    }

    deinit { sqlite3_close(db) }

    func rows(_ sql: String, _ bind: [Any] = []) -> [[String: Any]]? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(stmt) }
        for (i, v) in bind.enumerated() {
            if let n = v as? Int { sqlite3_bind_int64(stmt, Int32(i + 1), Int64(n)) }
            else if let s = v as? String { sqlite3_bind_text(stmt, Int32(i + 1), s, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
        }
        var out: [[String: Any]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String: Any] = [:]
            for c in 0..<sqlite3_column_count(stmt) {
                let name = String(cString: sqlite3_column_name(stmt, c))
                switch sqlite3_column_type(stmt, c) {
                case SQLITE_INTEGER: row[name] = Int(sqlite3_column_int64(stmt, c))
                case SQLITE_FLOAT: row[name] = sqlite3_column_double(stmt, c)
                case SQLITE_TEXT: row[name] = String(cString: sqlite3_column_text(stmt, c))
                default: break
                }
            }
            out.append(row)
        }
        return out
    }
}

/// A session found on disk, before its transcript is read.
public struct Found: Sendable {
    public var provider: Provider
    public var sessionId: String
    public var transcript: String
    public var cwd: String?
    public var title: String?
    public var created: Date
    public var updated: Date
    public var live = false
    public var pid: Int32?
    public var host: Host = .none
    public var registry: AgentState?
    public var waitingFor: String?
    public var model: String?
    public var tokens: Int?

    public var id: String { AgentThread.key(provider, sessionId) }
}

/// Finds sessions for all three agents. `home` is injectable so tests can point it at fixtures.
public struct Discovery {
    public var home: String
    public var since: Date

    public init(home: String = NSHomeDirectory(), since: Date) {
        self.home = home
        self.since = since
    }

    private var fm: FileManager { .default }

    private func mtime(_ path: String) -> Date? {
        (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    private func created(_ path: String) -> Date? {
        (try? fm.attributesOfItem(atPath: path))?[.creationDate] as? Date
    }

    public func all(_ procs: Processes) -> [Found] {
        claude(procs) + codex(procs) + copilot(procs)
    }

    // MARK: Claude Code

    public func claude(_ procs: Processes) -> [Found] {
        struct Live { var pid: Int32; var cwd: String; var status: String; var waiting: String?; var kind: String; var name: String? }
        var live: [String: Live] = [:]
        let reg = home + "/.claude/sessions"
        for f in (try? fm.contentsOfDirectory(atPath: reg)) ?? [] where f.hasSuffix(".json") {
            guard let d = fm.contents(atPath: reg + "/" + f),
                  let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                  let pid = o["pid"] as? Int, let sid = o["sessionId"] as? String,
                  Processes.alive(pid_t(pid)) else { continue }
            live[sid] = Live(pid: Int32(pid), cwd: o["cwd"] as? String ?? "", status: o["status"] as? String ?? "idle",
                             waiting: o["waitingFor"] as? String, kind: o["kind"] as? String ?? "interactive", name: o["name"] as? String)
        }
        var out: [Found] = []
        let projects = home + "/.claude/projects"
        for dir in (try? fm.contentsOfDirectory(atPath: projects)) ?? [] {
            let path = projects + "/" + dir
            for f in (try? fm.contentsOfDirectory(atPath: path)) ?? [] where f.hasSuffix(".jsonl") {
                let file = path + "/" + f
                let sid = String(f.dropLast(6))
                guard let m = mtime(file) else { continue }
                let l = live[sid]
                guard m >= since || l != nil else { continue }
                var found = Found(provider: .claude, sessionId: sid, transcript: file, cwd: l?.cwd, title: nil,
                                  created: created(file) ?? m, updated: m)
                if let l {
                    found.live = true
                    found.pid = l.pid
                    found.host = l.kind == "interactive" ? .terminal : .none
                    switch l.status {
                    case "busy": found.registry = .working
                    case "waiting":
                        let w = (l.waiting ?? "").lowercased()
                        if w.contains("dialog") {
                            found.registry = .idle
                        } else {
                            found.registry = .needsYou
                            found.waitingFor = w.contains("permission") || w.contains("sandbox") || w.contains("worker")
                                ? "Needs your permission" : "Asked you a question"
                        }
                    default: found.registry = .idle
                    }
                }
                out.append(found)
            }
        }
        return out
    }

    // MARK: Codex

    public func codex(_ procs: Processes) -> [Found] {
        let root = home + "/.codex"
        var out: [Found] = []
        var seen: Set<String> = []
        // Terminal sessions: a `codex` process (not the editor's app-server) whose cwd matches.
        var terminalCwds: [String: Int32] = [:]
        var appServer = false
        for p in procs.named("codex") {
            let args = Processes.args(p.pid)
            if args.contains("app-server") || args.contains("mcp-server") { appServer = true; continue }
            if args.contains("exec") { continue }
            if let cwd = Processes.cwd(p.pid) { terminalCwds[cwd] = p.pid }
        }
        let cutoff = Int(since.timeIntervalSince1970)
        if let db = SQLiteReader(path: root + "/state_5.sqlite"),
           let rows = db.rows("SELECT id, rollout_path, created_at, updated_at, cwd, title, source, model, tokens_used FROM threads WHERE archived = 0 AND updated_at >= ? ORDER BY updated_at DESC LIMIT 300", [cutoff])
            ?? db.rows("SELECT id, rollout_path, created_at, updated_at, cwd, title, source FROM threads WHERE archived = 0 AND updated_at >= ?", [cutoff]) {
            for r in rows {
                guard let id = r["id"] as? String, let raw = r["rollout_path"] as? String else { continue }
                // Older rollouts get compressed in place; those are read from Codex's history database.
                let path = fm.fileExists(atPath: raw) ? raw : raw + ".zst"
                guard fm.fileExists(atPath: path) else { continue }
                let source = r["source"] as? String ?? ""
                if source.hasPrefix("{") { continue } // subagent threads belong to their parent
                let m = mtime(path) ?? Date(timeIntervalSince1970: Double(r["updated_at"] as? Int ?? 0))
                var f = Found(provider: .codex, sessionId: id, transcript: path, cwd: r["cwd"] as? String,
                              title: (r["title"] as? String).map { Self.firstLine($0) },
                              created: Date(timeIntervalSince1970: Double(r["created_at"] as? Int ?? 0)), updated: m)
                f.model = r["model"] as? String
                f.tokens = r["tokens_used"] as? Int
                attach(&f, source: source, terminalCwds: terminalCwds, appServer: appServer)
                seen.insert(id)
                out.append(f)
            }
        }
        // Files the database doesn't know about (older Codex builds have no database).
        for path in recentRollouts(root + "/sessions") {
            let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            guard name.count > 36 else { continue }
            let id = String(name.suffix(36))
            guard !seen.contains(id), let m = mtime(path) else { continue }
            let meta = JSONLTail.firstObject(path)?["payload"] as? [String: Any]
            if meta?["thread_source"] as? String == "subagent" || meta?["parent_thread_id"] != nil { continue }
            var f = Found(provider: .codex, sessionId: id, transcript: path, cwd: meta?["cwd"] as? String, title: nil,
                          created: created(path) ?? m, updated: m)
            attach(&f, source: meta?["source"] as? String ?? meta?["originator"] as? String ?? "", terminalCwds: terminalCwds, appServer: appServer)
            out.append(f)
        }
        return out
    }

    private func attach(_ f: inout Found, source: String, terminalCwds: [String: Int32], appServer: Bool) {
        let recent = Date().timeIntervalSince(f.updated) < 180
        if let cwd = f.cwd, let pid = terminalCwds[cwd], recent || source == "cli" {
            f.live = true
            f.pid = pid
            f.host = .terminal
        } else if appServer, source.lowercased().contains("vscode"), recent {
            f.live = true
            f.host = .editor
        }
    }

    private func recentRollouts(_ dir: String) -> [String] {
        var out: [String] = []
        let cal = Calendar.current
        var day = cal.startOfDay(for: Date())
        let first = cal.startOfDay(for: since)
        var guardCount = 0
        while day >= first, guardCount < 60 {
            let c = cal.dateComponents([.year, .month, .day], from: day)
            let path = String(format: "%@/%04d/%02d/%02d", dir, c.year ?? 0, c.month ?? 0, c.day ?? 0)
            for f in (try? fm.contentsOfDirectory(atPath: path)) ?? [] where f.hasPrefix("rollout-") && f.hasSuffix(".jsonl") {
                out.append(path + "/" + f)
            }
            day = cal.date(byAdding: .day, value: -1, to: day) ?? first.addingTimeInterval(-1)
            guardCount += 1
        }
        return out
    }

    // MARK: Copilot CLI

    public func copilot(_ procs: Processes) -> [Found] {
        let root = home + "/.copilot"
        var working: [String: Bool] = [:]
        if let d = fm.contents(atPath: root + "/open-sessions-state.json"),
           let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
            for (k, v) in o { working[k] = (v as? [String: Any])?["working"] as? Bool ?? false }
        }
        var out: [Found] = []
        let states = root + "/session-state"
        for sid in (try? fm.contentsOfDirectory(atPath: states)) ?? [] {
            let dir = states + "/" + sid
            let events = dir + "/events.jsonl"
            guard let m = mtime(events) else { continue }
            let files = (try? fm.contentsOfDirectory(atPath: dir)) ?? []
            var pid: Int32?
            for f in files where f.hasPrefix("inuse.") && f.hasSuffix(".lock") {
                let n = f.dropFirst("inuse.".count).dropLast(".lock".count)
                if let p = Int32(n), Processes.alive(p) { pid = p }
            }
            guard m >= since || pid != nil else { continue }
            let ws = Self.yaml(dir + "/workspace.yaml")
            let made = ws["created_at"].flatMap { Time.parse($0) } ?? created(events) ?? m
            var f = Found(provider: .copilot, sessionId: sid, transcript: events, cwd: ws["cwd"], title: ws["name"],
                          created: made, updated: m)
            if let pid {
                f.live = true
                f.pid = pid
                f.host = (ws["client_name"] ?? "").contains("vscode") ? .editor : .terminal
                // The flag can be left set by a session that crashed; trust it only while the log moves.
                f.registry = (working[sid] ?? false) && Date().timeIntervalSince(m) < 180 ? .working : .idle
            }
            out.append(f)
        }
        return out
    }

    /// The top-level `key: value` pairs of a small YAML file, including `|` and `>` block scalars
    /// (Copilot writes a long session name as `name: |-` followed by indented lines).
    static func yaml(_ path: String) -> [String: String] {
        guard let s = try? String(contentsOfFile: path, encoding: .utf8) else { return [:] }
        return yaml(text: s)
    }

    static func yaml(text s: String) -> [String: String] {
        let lines = s.components(separatedBy: "\n")
        var out: [String: String] = [:]
        var i = 0
        while i < lines.count {
            let line = lines[i]
            i += 1
            guard !line.hasPrefix(" "), !line.hasPrefix("-"), let c = line.firstIndex(of: ":") else { continue }
            let k = String(line[..<c])
            var v = line[line.index(after: c)...].trimmingCharacters(in: .whitespaces)
            if let style = v.first, style == "|" || style == ">", v.count <= 3 {
                var block: [String] = []
                while i < lines.count, lines[i].hasPrefix(" ") || lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    block.append(lines[i])
                    i += 1
                }
                while let last = block.last, last.trimmingCharacters(in: .whitespaces).isEmpty { block.removeLast() }
                let indent = block.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { $0.prefix { $0 == " " }.count } ?? 0
                let body = block.map { String($0.dropFirst(min(indent, $0.prefix { $0 == " " }.count))) }
                v = body.joined(separator: style == "|" ? "\n" : " ")
            } else if v.count >= 2, (v.hasPrefix("\"") && v.hasSuffix("\"")) || (v.hasPrefix("'") && v.hasSuffix("'")) {
                v = String(v.dropFirst().dropLast())
            }
            out[k] = v
        }
        return out
    }

    static func firstLine(_ s: String) -> String {
        let line = s.split(whereSeparator: \.isNewline).first.map(String.init) ?? s
        return line.trimmingCharacters(in: .whitespaces)
    }
}
