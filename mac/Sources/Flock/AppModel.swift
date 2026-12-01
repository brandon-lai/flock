import AppKit
import FlockCore
import Foundation

/// Where the interface is looking. Sent to the web app to navigate, and carried by notifications.
struct Route: Codable, Hashable {
    var kind: String
    var id: String?
    var key: String?
    var tab: String?

    static func dm(_ id: String) -> Route { Route(kind: "dm", id: id) }
    static func channel(_ key: String) -> Route { Route(kind: "channel", key: key) }
    static let inbox = Route(kind: "inbox")
    static let boss = Route(kind: "boss")
    static func settings(_ tab: String? = nil) -> Route { Route(kind: "settings", tab: tab) }

    var readKey: String? { kind == "dm" ? id : kind == "channel" ? key : kind == "boss" ? Keys.boss : nil }
}

/// Channel and conversation keys. A DM's key is its thread id.
enum Keys {
    static let standup = "#standup"
    static let review = "#review"
    static let boss = "boss"
    static func project(_ path: String) -> String { "#" + path }
}

/// What an action did, for the toast and for the `flock` command.
struct Outcome: Codable {
    var ok = true
    var text: String?
    var error: String?
    var id: String?

    static func done(_ text: String? = nil, id: String? = nil) -> Outcome { Outcome(ok: true, text: text, id: id) }
    static func fail(_ error: String) -> Outcome { Outcome(ok: false, error: error) }
}

/// Everything Flock knows. Discovery and parsing run on `queue`; the model applies snapshots on the main actor and
/// tells the interface through its hooks.
@MainActor
final class AppModel {
    // What the agents are doing
    var threads: [AgentThread] = []
    var views: [String: TranscriptView] = [:]
    /// Threads Flock started that discovery hasn't found on disk yet.
    var pending: [String: AgentThread] = [:]
    /// Messages sent from Flock that the agent's log doesn't show yet, and run errors.
    var echo: [String: [ChatItem]] = [:]
    var loaded = false

    // Persisted
    var data: StoreData
    var settings: FlockCore.Settings {
        get { data.settings }
        set { data.settings = newValue; save(); applySettings(); changed() }
    }

    // Hooks for the interface
    var onChange: (() -> Void)?
    var onTranscripts: (([String]) -> Void)?
    var onNavigate: ((Route) -> Void)?
    var onToast: ((String, Bool) -> Void)?
    /// The conversation or channel on screen, kept read while new messages arrive.
    var focus: String?

    // Machinery
    let demo: Bool
    let queue = DispatchQueue(label: "flock.monitor", qos: .utility)
    private var monitor: Monitor
    let runs: Runs
    private var timer: Timer?
    private var polling = false
    private var saveWork: DispatchWorkItem?
    let storeDirectory: String
    private let storePath: String
    let summarizer = Summarizer()
    var notifier: Notifier?
    var clock: () -> Date = Date.init
    /// Flock runs by thread id, for the stop button and the typing line.
    var active: [String: Runs.Run] = [:]
    /// Which CLIs are on this Mac.
    var installed: Set<Provider> = []
    /// Search runs on its own queue; the index is only touched there.
    let searchQueue = DispatchQueue(label: "flock.search", qos: .userInitiated)
    let index = SearchIndex()
    /// The terminal each live session runs in, by thread id, found off the main thread.
    var terminals: [String: TerminalSlot] = [:]
    var locating: Set<String> = []
    /// The boss's last turn we've already announced, so a check-in is announced once.
    var bossAnnounced: String?

    struct TerminalSlot {
        var pid: Int32
        var target: TerminalTarget?
    }

    init(demo: Bool = false, storeDirectory: String = Store.directory) {
        self.demo = demo
        self.storeDirectory = storeDirectory
        storePath = storeDirectory + "/state.json"
        let loaded = demo ? nil : Store.load(from: storePath)
        let initial = loaded ?? StoreData()
        data = initial
        monitor = Monitor(days: initial.settings.days)
        runs = Runs(logDir: storeDirectory + "/runs")
        refreshInstalled()
        if demo {
            installed = Set(Provider.allCases)
            Demo.install(into: self)
            reindex(Array(views.keys))
            return
        }
        if loaded == nil { save() }
        monitor.keep = Set(data.starred).union(data.managed.values.compactMap(\.threadId))
        if let b = data.boss.threadId { monitor.keep.insert(b) }
        summarizer.onRefined = { [weak self] id, headline, summary in self?.refined(id, headline, summary) }
    }

    func start() {
        guard !demo, timer == nil else { return }
        notifier = Notifier.make { [weak self] route in self?.onNavigate?(route) }
        Shepherd.prepare(self)
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    func changed() { onChange?() }

    func toast(_ text: String, error: Bool = false) { onToast?(text, error) }

    // MARK: Polling

    func poll() {
        guard !polling, !demo else { return }
        polling = true
        let m = monitor
        queue.async { [weak self] in
            let snap = m.poll()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.polling = false
                    self.apply(snap)
                }
            }
        }
    }

    func apply(_ snap: Monitor.Snapshot) {
        let now = clock()
        for (id, v) in snap.changed { views[id] = v }
        var list = snap.threads
        let found = Set(list.map(\.id))
        for id in pending.keys where found.contains(id) { pending[id] = nil }
        for (id, t) in pending where !found.contains(id) { list.append(t) }
        // A Flock run counts as working until its process exits, whatever the log says yet.
        for i in list.indices where active[list[i].id] != nil {
            list[i].state = list[i].state == .needsYou ? .needsYou : .working
            list[i].live = true
            list[i].host = .flock
        }
        list.sort { $0.updated > $1.updated }
        let before = Dictionary(uniqueKeysWithValues: threads.map { ($0.id, $0.state) })
        threads = list
        dropEchoes()
        if loaded { notifyStateChanges(before) }
        unhideActive()
        flushQueues()
        review(now: now)
        standupIfDue(now: now)
        Shepherd.tick(self, now: now)
        locateTerminals()
        reindex(Array(snap.changed.keys))
        if let f = focus, NSApp.isActive { markRead(f, quietly: true) }
        loaded = true
        updateBadge()
        if !snap.changed.isEmpty { onTranscripts?(Array(snap.changed.keys)) }
        changed()
    }

    private func dropEchoes() {
        for (id, items) in echo {
            guard let v = views[id] else { continue }
            let said = Set(v.items.filter { $0.kind == .user }.map { Self.norm($0.text) })
            let kept = items.filter { $0.kind != .user || !said.contains(Self.norm($0.text)) }
            echo[id] = kept.isEmpty ? nil : kept
        }
    }

    static func norm(_ s: String) -> String {
        String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
    }

    private func notifyStateChanges(_ before: [String: AgentState]) {
        for t in threads where !data.muted.contains(t.id) {
            guard let was = before[t.id], was != t.state else { continue }
            if t.state == .needsYou, settings.notifyNeedsYou {
                notifier?.post(title: "\(name(t)) needs you", body: t.waitingFor ?? "Waiting for an answer", route: route(for: t))
            }
        }
    }

    func route(for t: AgentThread) -> Route { t.id == data.boss.threadId ? .boss : .dm(t.id) }

    // MARK: Results (#review and project channels)

    func watermark(for t: AgentThread) -> Date {
        if let w = data.reviewedThrough[t.id] { return w }
        let w = t.created > data.installedAt ? Date.distantPast : data.installedAt.addingTimeInterval(-Double(settings.backfillHours) * 3600)
        data.reviewedThrough[t.id] = w
        return w
    }

    /// Finished work becomes a post in its project's channel, and in #review when that's on.
    private func review(now: Date) {
        var changed = false
        for t in threads where pending[t.id] == nil && t.id != data.boss.threadId {
            guard let v = views[t.id], active[t.id] == nil else { continue }
            let through = watermark(for: t)
            let r = Review.pending(thread: t, turns: v.turns, through: through, now: now, includeChats: settings.reviewChats)
            if let nt = r.through, nt > through {
                data.reviewedThrough[t.id] = nt
                changed = true
            }
            if let post = r.post {
                publish(post, thread: t)
                changed = true
            }
        }
        if changed { save() }
    }

    func publish(_ post: ReviewPost, thread t: AgentThread) {
        if let target = data.replyTargets[t.id], let i = data.posts.firstIndex(where: { $0.id == target }) {
            data.posts[i].replies.append(Reply(id: post.id, at: post.ended, text: post.final.isEmpty ? post.summary : post.final,
                                               fromAgent: true, turnKey: post.turnKeys.last, files: post.files))
            for f in post.files where !data.posts[i].files.contains(f) { data.posts[i].files.append(f) }
            data.posts[i].status = .open
            data.replyTargets[t.id] = nil
            if !data.muted.contains(t.id), settings.notifyFinished {
                notifier?.post(title: "\(name(t)) replied in a thread", body: post.headline, route: .channel(Keys.review))
            }
            return
        }
        guard !data.posts.contains(where: { $0.id == post.id }) else { return }
        data.posts.append(post)
        if !data.muted.contains(t.id), settings.notifyFinished, loaded {
            let verb = post.kind == .question ? "has a question" : post.kind == .failed ? "stopped on an error" : "finished"
            notifier?.post(title: "\(name(t)) \(verb) · \(t.project)", body: post.headline, route: route(for: t))
        }
        if settings.refineSummaries {
            summarizer.refine(id: post.id, request: post.prompt, final: post.final, files: post.files, kind: post.kind)
        }
    }

    private func refined(_ id: String, _ headline: String, _ summary: String) {
        if id.contains("|") {
            data.digests[id] = Digest(headline: headline, summary: summary, refined: true, at: clock())
            scheduleSave()
            if let thread = id.split(separator: "|").first { onTranscripts?([String(thread)]) }
            return
        }
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return }
        data.posts[i].headline = headline
        data.posts[i].summary = summary
        data.posts[i].refined = true
        save()
        changed()
    }

    func approve(_ postId: String) {
        guard let i = data.posts.firstIndex(where: { $0.id == postId }) else { return }
        data.posts[i].status = data.posts[i].status == .approved ? .open : .approved
        save()
        updateBadge()
        changed()
    }

    var openPosts: [ReviewPost] {
        guard settings.reviewChannel else { return [] }
        return data.posts.filter { $0.status == .open && !isHidden($0.threadId) }
    }

    // MARK: Digests

    /// A long final reply gets a short summary above it: extracted at once, rewritten on-device when it can be.
    func digests(for id: String) -> [String: Digest] {
        // Shepherd's replies are already written for you, so they're never folded behind a summary.
        guard let v = views[id], id != data.boss.threadId else { return [:] }
        var out: [String: Digest] = [:]
        for turn in v.turns {
            guard let final = turn.final, Self.wordCount(final) > Self.digestWords else { continue }
            let key = id + "|" + turn.key
            if let d = data.digests[key] { out[turn.key] = d; continue }
            let b = Extract.brief(final)
            out[turn.key] = Digest(headline: b.headline, summary: b.summary, refined: false, at: clock())
            if settings.refineSummaries {
                summarizer.refine(id: key, request: turn.prompt, final: final, files: turn.files, kind: .finished)
            }
        }
        return out
    }

    /// Replies longer than this many words lead with a digest; shorter ones are quicker to read whole.
    static let digestWords = 200

    static func wordCount(_ s: String) -> Int {
        s.split(whereSeparator: { $0.isWhitespace }).count
    }

    // MARK: #standup

    private func standupIfDue(now: Date) {
        guard loaded || !threads.isEmpty else { return }
        if data.standups.isEmpty {
            // The first launch gets a catch-up so #standup isn't empty on day one.
            postStandup(now: now, since: now.addingTimeInterval(-86400), manual: false)
            return
        }
        if settings.standup.due(last: data.lastStandupAt, now: now) {
            postStandup(now: now, since: data.lastStandupAt ?? now.addingTimeInterval(-86400), manual: false)
        }
    }

    @discardableResult
    func postStandupNow() -> StandupPost {
        let now = clock()
        return postStandup(now: now, since: data.lastStandupAt ?? now.addingTimeInterval(-86400), manual: true)
    }

    @discardableResult
    private func postStandup(now: Date, since: Date, manual: Bool) -> StandupPost {
        let live = threads.filter { !isHidden($0.id) && pending[$0.id] == nil && $0.id != data.boss.threadId }
        var turns: [String: [Turn]] = [:]
        for t in live { turns[t.id] = views[t.id]?.turns ?? [] }
        let post = Standup.compile(threads: live, turns: turns, since: since, now: now, manual: manual)
        data.standups.append(post)
        data.lastStandupAt = now
        save()
        if !manual, loaded {
            notifier?.post(title: "Standup", body: post.headline, route: .channel(Keys.standup))
        }
        changed()
        return post
    }

    // MARK: Names, visibility, photos

    func name(_ t: AgentThread) -> String {
        if t.id == data.boss.threadId { return data.boss.name }
        return data.names[t.id] ?? t.title
    }

    /// Hidden until its agent says something newer, or needs you.
    func isHidden(_ key: String) -> Bool { data.hidden[key] != nil }

    private func unhideActive() {
        var changed = false
        for (key, at) in data.hidden where !key.hasPrefix("#") {
            guard let t = thread(key) else { continue }
            if t.state == .needsYou || (lastAgentMessage(key) ?? .distantPast) > at {
                data.hidden[key] = nil
                changed = true
            }
        }
        if changed { scheduleSave() }
    }

    func setHidden(_ key: String, _ hidden: Bool) {
        data.hidden[key] = hidden ? clock() : nil
        save()
        updateBadge()
        changed()
    }

    func rename(_ key: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if key == Keys.boss || key == data.boss.threadId {
            data.boss.name = n.isEmpty ? BossConfig().name : String(n.prefix(40))
            Shepherd.prepare(self)
        } else {
            data.names[key] = n.isEmpty ? nil : String(n.prefix(80))
        }
        save()
        if !key.hasPrefix("#") { reindex([key]) }
        changed()
    }

    var avatarDirectory: String { storeDirectory + "/avatars" }

    /// Saves a profile photo (PNG or JPEG bytes, already cropped by the interface), or removes it.
    func setAvatar(_ key: String, _ bytes: Data?) -> Outcome {
        let fm = FileManager.default
        if let old = data.avatars[key] { try? fm.removeItem(atPath: avatarDirectory + "/" + old) }
        data.avatars[key] = nil
        if let bytes {
            guard bytes.count < 4_000_000, NSImage(data: bytes) != nil else { return .fail("That file isn't an image Flock can read.") }
            let safe = key.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "-" }.joined().suffix(40)
            let file = "\(safe)-\(Int(clock().timeIntervalSince1970)).img"
            do {
                try fm.createDirectory(atPath: avatarDirectory, withIntermediateDirectories: true)
                try bytes.write(to: URL(fileURLWithPath: avatarDirectory + "/" + file))
            } catch {
                return .fail("Couldn't save the photo: \(error.localizedDescription)")
            }
            data.avatars[key] = file
        }
        save()
        changed()
        return .done()
    }

    func avatarURL(_ key: String) -> String? { data.avatars[key].map { "flock://local/avatars/" + $0 } }

    // MARK: Sidebar data

    struct ProjectChannel: Hashable {
        var name: String
        var path: String
        var working: Int
        var agents: Int
    }

    var projects: [ProjectChannel] {
        var seen: [String: ProjectChannel] = [:]
        var order: [String] = []
        for t in threads where !t.projectPath.isEmpty && t.id != data.boss.threadId && !isHidden(t.id) {
            if seen[t.projectPath] == nil {
                seen[t.projectPath] = ProjectChannel(name: t.project, path: t.projectPath, working: 0, agents: 0)
                order.append(t.projectPath)
            }
            seen[t.projectPath]?.agents += 1
            if t.state == .working { seen[t.projectPath]?.working += 1 }
        }
        // Two folders called "web" become #web and #web-2 rather than one channel.
        var names: [String: Int] = [:]
        return order.sorted { (seen[$0]?.name ?? "") < (seen[$1]?.name ?? "") }.map { p in
            var c = seen[p]!
            let n = (names[c.name] ?? 0) + 1
            names[c.name] = n
            if n > 1 { c.name += "-\(n)" }
            return c
        }
    }

    func thread(_ id: String) -> AgentThread? {
        threads.first { $0.id == id } ?? pending[id]
    }

    /// The agent's latest message, not counting a check-in it had nothing to say about.
    func lastAgentMessage(_ id: String) -> Date? {
        guard let v = views[id] else { return nil }
        return v.items.last(where: { $0.kind == .agent && !Shepherd.isQuiet($0.text) })?.at
    }

    func unread(_ key: String) -> Bool {
        let seen = data.read[key] ?? data.installedAt
        switch key {
        case Keys.review: return data.posts.contains { $0.postedAt > seen || ($0.replies.last.map { $0.fromAgent && $0.at > seen } ?? false) }
        case Keys.standup: return data.standups.contains { $0.at > seen }
        case _ where key.hasPrefix("#"):
            let path = String(key.dropFirst())
            return data.posts.contains { $0.projectPath == path && $0.postedAt > seen }
        default:
            if data.muted.contains(key) { return false }
            return (lastAgentMessage(key) ?? .distantPast) > seen
        }
    }

    /// Threads that need you.
    var attention: [AgentThread] { threads.filter { $0.state == .needsYou && !data.muted.contains($0.id) && !isHidden($0.id) } }

    func markRead(_ key: String, quietly: Bool = false) {
        let now = clock()
        if let old = data.read[key], now.timeIntervalSince(old) < 1 { return }
        data.read[key] = now
        if !quietly { save(); changed() } else { scheduleSave() }
        updateBadge()
    }

    func updateBadge() {
        guard !demo else { return }
        let n = openPosts.count + attention.count
        NSApp.dockTile.badgeLabel = n > 0 ? "\(n)" : nil
    }

    // MARK: Messages

    func items(for id: String) -> [ChatItem] {
        let base = views[id]?.items ?? []
        guard let extra = echo[id], !extra.isEmpty else { return base }
        return (base + extra).sorted { $0.at < $1.at }
    }

    enum SendBlock: Equatable {
        /// Flock's own run is busy: a message waits for it.
        case working
        /// Open in a terminal or editor. Flock types into it when it can, or takes it over.
        case elsewhere(FlockCore.Host, label: String, canType: Bool)
        case notInstalled
    }

    func sendBlock(_ t: AgentThread) -> SendBlock? {
        if active[t.id] != nil || (t.state == .working && t.host == .flock) { return .working }
        if t.live && (t.host == .terminal || t.host == .editor) {
            let target = terminals[t.id]?.target
            let label = target?.label ?? (t.host == .editor ? "your editor" : "a terminal")
            return .elsewhere(t.host, label: label, canType: target?.canType ?? false)
        }
        if t.state == .working { return .working }
        if !installed.contains(t.provider) { return .notInstalled }
        return nil
    }

    private func echoUser(_ id: String, _ body: String) {
        echo[id, default: []].append(ChatItem(id: "echo-\(UUID().uuidString)", kind: .user, at: clock(), text: body))
        onTranscripts?([id])
    }

    /// Sends a follow-up: types it into the terminal the session is open in, waits for a busy agent, or resumes the
    /// session headlessly.
    func send(_ raw: String, to id: String, replyTo postId: String? = nil) async -> Outcome {
        let body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return .fail("Write something first.") }
        if id == Keys.boss { return await Shepherd.ask(self, body) }
        guard let t = thread(id) else { return .fail("That conversation isn't here anymore.") }
        if demo {
            echoUser(id, body)
            return .done("This is the demo, so nothing was sent.")
        }
        if let postId, let i = data.posts.firstIndex(where: { $0.id == postId }) {
            data.posts[i].replies.append(Reply(at: clock(), text: body, fromAgent: false))
            data.posts[i].status = .changesRequested
            data.replyTargets[id] = postId
        }
        data.drafts[postId.map { "reply:" + $0 } ?? id] = nil
        switch sendBlock(t) {
        case .working:
            data.queued[id, default: []].append(body)
            save()
            changed()
            return .done("Queued. \(name(t)) gets it when it finishes.")
        case .elsewhere(_, let label, _):
            guard let target = terminals[id]?.target, target.canType else {
                return .fail("Flock can't type into \(label). Take it over to continue here, or open it there.")
            }
            let r = await Task.detached(priority: .userInitiated) { TerminalInput.send(body, to: target) }.value
            switch r {
            case .success:
                echoUser(id, body)
                return .done("Typed into \(target.label)")
            case .failure(let e):
                return .fail(e.errorDescription ?? "Flock couldn't type into \(target.label).")
            }
        case .notInstalled:
            return .fail("\(t.provider.name) isn't installed on this Mac, so Flock can't resume it.")
        case nil:
            guard !t.sessionId.isEmpty else { return .fail("This session hasn't started yet. Try again in a moment.") }
            resume(t, body)
            return .done()
        }
    }

    /// Resumes a session headlessly with a message.
    func resume(_ t: AgentThread, _ body: String, quiet: Bool = false) {
        let m = data.managed[t.id]
        var spec = LaunchSpec(provider: t.provider, cwd: t.cwd.isEmpty ? t.projectPath : t.cwd, prompt: body,
                              model: m?.model ?? settings.models[t.provider.rawValue],
                              autonomy: m?.autonomy ?? settings.defaultAutonomy, resume: t.sessionId)
        if t.id == data.boss.threadId || m?.by == "boss" { Shepherd.equip(&spec, self) }
        if !quiet { echoUser(t.id, body) }
        launch(spec, key: t.id)
        save()
    }

    /// Sends what waited for a busy agent, once it's free.
    private func flushQueues() {
        for (id, list) in data.queued where !list.isEmpty {
            guard let t = thread(id) else { data.queued[id] = nil; continue }
            guard active[id] == nil, sendBlock(t) == nil, !t.sessionId.isEmpty else { continue }
            data.queued[id] = nil
            resume(t, list.joined(separator: "\n\n"))
        }
    }

    func unqueue(_ id: String) {
        data.queued[id] = nil
        save()
        changed()
    }

    struct NewAgentRequest: Codable {
        var provider: Provider
        var folder: String
        var autonomy: Autonomy
        var model: String?
        var prompt: String
        var name: String?
        var by: String?
    }

    /// "New message" to an agent: starts a new session. Returns its id.
    func create(_ r: NewAgentRequest) -> Outcome {
        let body = r.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return .fail("Tell the agent what to do first.") }
        var isDir: ObjCBool = false
        let folder = (r.folder as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDir), isDir.boolValue else {
            return .fail("There's no folder at \(r.folder).")
        }
        guard demo || installed.contains(r.provider) else {
            return .fail("\(r.provider.name) isn't installed. Install the \(r.provider.executable) command, then try again.")
        }
        let now = clock()
        let model = r.model?.isEmpty == false ? r.model : nil
        let sid: String? = r.provider == .codex ? nil : UUID().uuidString.lowercased()
        let key = sid.map { AgentThread.key(r.provider, $0) } ?? "new:\(UUID().uuidString.lowercased())"
        var t = AgentThread(provider: r.provider, sessionId: sid ?? "", title: Monitor.cleanTitle(body), cwd: folder, created: now, updated: now)
        t.state = .working
        t.live = true
        t.host = .flock
        t.model = model
        t.preview = "You: " + Monitor.cleanTitle(body)
        pending[key] = t
        var managed = ManagedAgent(threadId: sid == nil ? nil : key, provider: r.provider, cwd: folder, autonomy: r.autonomy,
                                   model: model, created: now, placeholder: key, firstPrompt: body)
        managed.by = r.by
        data.managed[key] = managed
        if let n = r.name?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { data.names[key] = n }
        echo[key] = [ChatItem(id: "echo-\(UUID().uuidString)", kind: .user, at: now, text: body)]
        threads.insert(t, at: 0)
        if r.by == nil { data.settings.defaultProvider = r.provider }
        var spec = LaunchSpec(provider: r.provider, cwd: folder, prompt: body, model: model, autonomy: r.autonomy, newSessionId: sid)
        if r.by == "boss" || folder == Shepherd.workspace { Shepherd.equip(&spec, self) }
        if !demo { launch(spec, key: key) }
        save()
        changed()
        return .done(id: key)
    }

    private func launch(_ spec: LaunchSpec, key: String) {
        let m = monitor
        do {
            let run = try runs.start(spec, threadId: key.hasPrefix("new:") ? nil : key, onSession: { [weak self] sid in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.sessionStarted(placeholder: key, provider: spec.provider, sessionId: sid) }
                }
            }, onExit: { [weak self] exit in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.runEnded(exit) }
                }
            })
            active[run.threadId ?? key] = run
            let id = run.threadId ?? key
            queue.async {
                m.spawned[id] = run.pid
                m.keep.insert(id)
            }
            poll()
        } catch {
            fail(key, error.localizedDescription)
        }
    }

    private func sessionStarted(placeholder key: String, provider: Provider, sessionId: String) {
        let real = AgentThread.key(provider, sessionId)
        guard real != key else { return }
        // A new Codex thread learns its id from its first line: move everything from the placeholder over.
        if var t = pending.removeValue(forKey: key) {
            t.sessionId = sessionId
            t.id = real
            pending[real] = t
        }
        if let e = echo.removeValue(forKey: key) { echo[real] = e }
        if var m = data.managed.removeValue(forKey: key) {
            m.threadId = real
            data.managed[real] = m
        }
        for move in [\StoreData.names, \StoreData.avatars] {
            if let v = data[keyPath: move].removeValue(forKey: key) { data[keyPath: move][real] = v }
        }
        if let v = data.queued.removeValue(forKey: key) { data.queued[real] = v }
        if let v = data.hidden.removeValue(forKey: key) { data.hidden[real] = v }
        if let v = data.read.removeValue(forKey: key) { data.read[real] = v }
        for set in [\StoreData.starred, \StoreData.muted] where data[keyPath: set].remove(key) != nil { data[keyPath: set].insert(real) }
        if data.boss.threadId == key { data.boss.threadId = real }
        if let run = active.removeValue(forKey: key) {
            active[real] = run
            runs.attach(runId: run.id, threadId: real)
            let m = monitor
            queue.async {
                m.spawned[key] = nil
                m.spawned[real] = run.pid
                m.keep.insert(real)
            }
        }
        if let i = threads.firstIndex(where: { $0.id == key }) { threads[i].id = real; threads[i].sessionId = sessionId }
        if focus == key {
            focus = real
            if data.boss.threadId != real { onNavigate?(.dm(real)) }
        }
        save()
        changed()
    }

    private func runEnded(_ exit: Runs.Exit) {
        let id = exit.run.threadId ?? active.first { $0.value.id == exit.run.id }?.key
        guard let id else { return }
        active[id] = nil
        let m = monitor
        queue.async { m.spawned[id] = nil }
        // Interrupt (2) and terminate (15) are a stop you asked for, not a failure.
        if exit.status != 0, exit.status != 2, exit.status != 15, exit.status != 130 {
            fail(id, exit.tail.isEmpty ? "Exited with status \(exit.status)." : exit.tail)
        }
        poll()
    }

    private func fail(_ id: String, _ message: String) {
        echo[id, default: []].append(ChatItem(id: "err-\(UUID().uuidString)", kind: .note, at: clock(), text: message, error: true))
        data.managed[id]?.error = message
        active[id] = nil
        if var t = pending[id] { t.state = .failed; pending[id] = t }
        if let i = threads.firstIndex(where: { $0.id == id }), pending[id] != nil { threads[i].state = .failed }
        save()
        onTranscripts?([id])
        changed()
    }

    func stop(_ id: String) -> Outcome {
        guard !demo else { return .fail("The demo can't stop agents.") }
        guard active[id] != nil else { return .fail("Flock didn't start this run, so it can't stop it. Stop it where it's running.") }
        runs.stop(threadId: id)
        data.queued[id] = nil
        return .done("Stopping")
    }

    func loadEarlier(_ id: String) async {
        let m = monitor
        let v = await withCheckedContinuation { (c: CheckedContinuation<TranscriptView?, Never>) in
            queue.async { c.resume(returning: m.expand(id)) }
        }
        if let v {
            views[id] = v
            reindex([id])
        }
    }

    // MARK: Search

    func reindex(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        var docs: [SearchDoc] = []
        for id in ids {
            guard let t = thread(id) else { continue }
            let v = views[id]
            docs.append(SearchDoc(thread: t, name: name(t),
                                  items: v?.items ?? [], turns: v?.turns ?? []))
        }
        let gone = ids.filter { thread($0) == nil }
        var projectNames: [String: String] = [:]
        for p in projects { projectNames[p.path] = p.name }
        let ix = index
        searchQueue.async {
            ix.setProjectNames(projectNames)
            for d in docs { ix.update(d) }
            for g in gone { ix.remove(threadId: g) }
        }
    }

    func search(_ q: String, limit: Int = 40) async -> [SearchHit] {
        let ix = index
        let now = clock()
        let hidden = Set(data.hidden.keys)
        let hits = await withCheckedContinuation { (c: CheckedContinuation<[SearchHit], Never>) in
            searchQueue.async { c.resume(returning: ix.search(q, now: now, limit: limit)) }
        }
        // Hidden conversations still turn up, after the rest.
        return hits.filter { !hidden.contains($0.threadId ?? "") } + hits.filter { hidden.contains($0.threadId ?? "") }
    }

    // MARK: Flags

    func refreshInstalled() {
        guard !demo else { return }
        installed = Set(Provider.allCases.filter { Launcher.resolve($0.executable) != nil })
    }

    func toggle(_ set: WritableKeyPath<StoreData, Set<String>>, _ id: String, on: Bool? = nil) {
        let now = on ?? !data[keyPath: set].contains(id)
        if now { data[keyPath: set].insert(id) } else { data[keyPath: set].remove(id) }
        if set == \StoreData.starred {
            let ids = data.starred
            let m = monitor
            queue.async { m.keep.formUnion(ids) }
        }
        save()
        updateBadge()
        changed()
    }

    func applySettings() {
        let days = settings.days
        let m = monitor
        queue.async { m.days = days }
        poll()
    }

    func keep(_ id: String) {
        let m = monitor
        queue.async { m.keep.insert(id) }
    }

    // MARK: Persistence

    func save() {
        guard !demo else { return }
        saveWork?.cancel()
        saveWork = nil
        let snapshot = data
        let path = storePath
        DispatchQueue.global(qos: .utility).async { try? Store.save(snapshot, to: path) }
    }

    /// Writes synchronously, for quitting.
    func saveNow() {
        guard !demo else { return }
        saveWork?.cancel()
        saveWork = nil
        try? Store.save(data, to: storePath)
    }

    func scheduleSave() {
        guard !demo else { return }
        if let w = saveWork, !w.isCancelled { return }
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.saveWork = nil; self?.save() } }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }
}
