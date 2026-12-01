import Foundation

/// What a conversation view needs from a transcript.
public struct TranscriptView: Sendable, Hashable {
    public var items: [ChatItem]
    public var turns: [Turn]
    public var startsMidway: Bool
    public var recap: String?

    public init(items: [ChatItem], turns: [Turn], startsMidway: Bool, recap: String?) {
        self.items = items
        self.turns = turns
        self.startsMidway = startsMidway
        self.recap = recap
    }
}

final class Tracker {
    let provider: Provider
    let path: String
    let sessionId: String
    let home: String
    private(set) var builder = TranscriptBuilder()
    private var tail: JSONLTail
    private var parser: AnyParser
    private var lastSize: UInt64 = 0
    private var lastMtime: Date = .distantPast
    private var firstRead = true

    init(provider: Provider, sessionId: String, path: String, home: String, window: UInt64) {
        self.provider = provider
        self.sessionId = sessionId
        self.home = home
        self.path = path
        self.tail = JSONLTail(path: path, window: window)
        self.parser = AnyParser(provider)
    }

    var window: UInt64 { tail.window }

    private var history: Bool { path.hasSuffix(".zst") }

    /// Reads anything new; true when the transcript changed.
    func update(force: Bool = false) -> Bool {
        if history {
            let db = CodexHistory.dbPath(home: home)
            let fm = FileManager.default
            let m = [db, db + "-wal"].compactMap { (try? fm.attributesOfItem(atPath: $0))?[.modificationDate] as? Date }.max() ?? .distantPast
            guard force || m != lastMtime else { return false }
            lastMtime = m
            builder = TranscriptBuilder()
            CodexHistory.load(thread: sessionId, db: db, into: builder)
            return true
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let size = (attrs?[.size] as? NSNumber)?.uint64Value ?? 0
        let m = attrs?[.modificationDate] as? Date ?? .distantPast
        guard force || size != lastSize || m != lastMtime else { return false }
        lastSize = size
        lastMtime = m
        let r = tail.read()
        if r.reset {
            builder = TranscriptBuilder()
            parser = AnyParser(provider)
        }
        for o in r.objects { parser.feed(o, into: builder) }
        builder.startsMidway = builder.startsMidway || tail.startedMidway
        // Tool output (screenshots especially) can fill the whole window with a turn or two. Reach back once.
        if firstRead {
            firstRead = false
            let messages = builder.items.filter { $0.kind == .user || $0.kind == .agent }.count
            if tail.startedMidway, messages < 6 { expand(); return true }
        }
        return r.reset || !r.objects.isEmpty
    }

    func expand(by factor: UInt64 = 4) {
        if history { return }
        tail = JSONLTail(path: path, window: tail.window * factor)
        builder = TranscriptBuilder()
        parser = AnyParser(provider)
        lastSize = 0
        _ = update(force: true)
    }

    var view: TranscriptView {
        TranscriptView(items: builder.items, turns: builder.turns, startsMidway: builder.startsMidway, recap: builder.meta.recap)
    }
}

/// Polls the three agents' stores and keeps a parsed transcript per session. Not thread-safe:
/// call it from one serial queue (that confinement is what the unchecked conformance promises).
public final class Monitor: @unchecked Sendable {
    public struct Snapshot: Sendable {
        public var threads: [AgentThread]
        /// Transcripts that changed since the last poll, by thread id.
        public var changed: [String: TranscriptView]
    }

    public var home: String
    public var days: Int
    public var window: UInt64 = 1_500_000
    /// Threads with a headless run Bullpen started, and its pid.
    public var spawned: [String: Int32] = [:]
    /// Sessions to show even when they're older than `days` (pinned or just created).
    public var keep: Set<String> = []
    private var trackers: [String: Tracker] = [:]
    private var branches: [String: (String?, Date)] = [:]

    public init(home: String = NSHomeDirectory(), days: Int = 7) {
        self.home = home
        self.days = days
    }

    public func poll(now: Date = Date()) -> Snapshot {
        let procs = Processes.snapshot()
        let since = now.addingTimeInterval(-Double(days) * 86400)
        var found = Discovery(home: home, since: min(since, now.addingTimeInterval(-3600))).all(procs)
        if !keep.isEmpty {
            let have = Set(found.map(\.id))
            let missing = keep.subtracting(have)
            if !missing.isEmpty {
                let old = Discovery(home: home, since: .distantPast).all(procs).filter { missing.contains($0.id) }
                found += old
            }
        }
        found.sort { $0.updated > $1.updated }
        var threads: [AgentThread] = []
        var changed: [String: TranscriptView] = [:]
        for f in found.prefix(200) {
            if let old = trackers[f.id], old.path != f.transcript { trackers[f.id] = nil }
            let t = trackers[f.id] ?? Tracker(provider: f.provider, sessionId: f.sessionId, path: f.transcript, home: home, window: window)
            trackers[f.id] = t
            if t.update() { changed[f.id] = t.view }
            guard let thread = Self.thread(f, t.builder, spawnedPid: spawned[f.id], now: now, branch: branch(for:)) else { continue }
            threads.append(thread)
        }
        return Snapshot(threads: threads, changed: changed)
    }

    /// Re-reads a thread from further back in its file.
    public func expand(_ id: String) -> TranscriptView? {
        guard let t = trackers[id] else { return nil }
        t.expand()
        return t.view
    }

    public func transcript(_ id: String) -> TranscriptView? { trackers[id]?.view }

    private func branch(for root: String) -> String? {
        if let (b, at) = branches[root], Date().timeIntervalSince(at) < 30 { return b }
        let b = Project.branch(root)
        branches[root] = (b, Date())
        return b
    }

    static func thread(_ f: Found, _ b: TranscriptBuilder, spawnedPid: Int32?, now: Date, branch: (String) -> String?) -> AgentThread? {
        // A session that never got past a slash command (a bare /clear) isn't a conversation.
        guard b.items.contains(where: { $0.kind == .agent || ($0.kind == .user && !$0.text.hasPrefix("/")) }) else { return nil }
        let firstPrompt = b.turns.first(where: { !$0.prompt.isEmpty && !$0.prompt.hasPrefix("/") })?.prompt
        let title = [b.meta.title, f.title, firstPrompt]
            .compactMap { $0.map(Self.cleanTitle) }
            .first { !$0.isEmpty && !$0.hasPrefix("/") } ?? "Untitled"
        let cwd = f.cwd ?? b.meta.cwd ?? ""
        var t = AgentThread(provider: f.provider, sessionId: f.sessionId, title: Self.clip(title, 80), cwd: cwd,
                            created: f.created, updated: max(f.updated, b.lastEventAt ?? .distantPast))
        t.transcript = f.transcript
        t.model = b.meta.model ?? f.model
        t.tokens = b.meta.tokens ?? f.tokens
        t.branch = branch(t.projectPath) ?? b.meta.branch
        t.live = f.live
        t.pid = f.pid
        t.host = f.host
        let running = spawnedPid.map { Processes.alive($0) } ?? false
        if running {
            t.live = true
            t.host = .bullpen
            t.pid = spawnedPid
        }
        let s = state(found: f, builder: b, running: running, now: now)
        t.state = s.0
        t.waitingFor = s.1
        t.activity = t.state == .working ? b.activity : nil
        let lastSaid = b.items.last(where: { $0.kind == .agent || $0.kind == .user })
        t.preview = lastSaid.map { ($0.kind == .user ? "You: " : "") + Self.clip(Discovery.firstLine(Markdown.plain($0.text)), 140) } ?? ""
        return t
    }

    public static func state(found f: Found, builder b: TranscriptBuilder, running: Bool, now: Date) -> (AgentState, String?) {
        let quiet = now.timeIntervalSince(b.lastEventAt ?? .distantPast)
        if let w = f.waitingFor { return (.needsYou, w) }
        if let w = b.waiting, f.live || running || quiet < 600 { return (.needsYou, w) }
        if running { return (.working, nil) }
        if let r = f.registry { return (r, nil) }
        if b.openTurn != nil, quiet < (f.provider == .codex ? 180 : 90) { return (.working, nil) }
        if let last = b.items.last, last.kind == .note, last.error { return (.failed, nil) }
        return (.idle, nil)
    }

    /// A prompt's first line as a title: no heading marks, links reduced to their text, tags dropped.
    public static func cleanTitle(_ raw: String) -> String {
        var line = Discovery.firstLine(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        while line.hasPrefix("#") || line.hasPrefix(">") { line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces) }
        line = Markdown.inline(line).replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
        return line.trimmingCharacters(in: CharacterSet(charactersIn: " :—-").union(.whitespaces))
    }

    static func clip(_ s: String, _ n: Int) -> String {
        s.count <= n ? s : String(s.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
