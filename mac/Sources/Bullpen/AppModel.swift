import AppKit
import BullpenCore
import Foundation
import Observation
import SwiftUI

enum Destination: Hashable, Codable {
    case review
    case standup
    case activity
    case project(String)
    case dm(String)

    var readKey: String {
        switch self {
        case .review: "#review"
        case .standup: "#standup"
        case .activity: "activity"
        case .project(let p): "#" + p
        case .dm(let id): id
        }
    }
}

/// Everything the window shows. Discovery and parsing run on `queue`; the model applies snapshots on the main actor.
@MainActor
@Observable
final class AppModel {
    // What the agents are doing
    var threads: [AgentThread] = []
    var views: [String: TranscriptView] = [:]
    /// Threads Bullpen started that discovery hasn't found on disk yet.
    var pending: [String: AgentThread] = [:]
    /// Messages sent from Bullpen that the agent's log doesn't show yet, and run errors.
    var echo: [String: [ChatItem]] = [:]
    var loaded = false

    // Persisted
    var data: StoreData
    var settings: BullpenCore.Settings {
        get { data.settings }
        set { data.settings = newValue; save(); applySettings() }
    }

    // Navigation
    var selection: Destination = .review {
        didSet {
            if selection != oldValue { closedThisVisit = [] }
            markRead(selection)
        }
    }
    /// Posts closed since you opened this channel. They stay in place, dimmed, until you go somewhere else.
    var closedThisVisit: Set<String> = []
    var threadPost: String?
    var profile: String?
    var showNew = false
    var newPrefill: NewAgentRequest?
    var showSwitcher = false
    var changes: ChangesSheet?
    var toast: String?

    // Machinery
    @ObservationIgnored let demo: Bool
    @ObservationIgnored private let queue = DispatchQueue(label: "bullpen.monitor", qos: .utility)
    @ObservationIgnored private var monitor: Monitor
    @ObservationIgnored let runs: Runs
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var polling = false
    @ObservationIgnored private var saveWork: DispatchWorkItem?
    @ObservationIgnored private let storePath: String
    @ObservationIgnored let summarizer = Summarizer()
    @ObservationIgnored var notifier: Notifier?
    @ObservationIgnored var clock: () -> Date = Date.init
    /// Bullpen runs by thread id, for the stop button and the typing line.
    var active: [String: Runs.Run] = [:]
    /// Which CLIs are on this Mac. Checked at launch and when the new-message sheet opens.
    var installed: Set<Provider> = []

    init(demo: Bool = false, storeDirectory: String = Store.directory) {
        self.demo = demo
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
            return
        }
        if loaded == nil { save() }
        monitor.keep = Set(data.starred).union(data.managed.values.compactMap(\.threadId))
        summarizer.onRefined = { [weak self] id, headline, summary in self?.refined(id, headline, summary) }
    }

    func start() {
        guard !demo, timer == nil else { return }
        notifier = Notifier.make { [weak self] dest in self?.selection = dest }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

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
        // A Bullpen run counts as working until its process exits, whatever the log says yet.
        for i in list.indices where active[list[i].id] != nil {
            list[i].state = list[i].state == .needsYou ? .needsYou : .working
            list[i].live = true
            list[i].host = .bullpen
        }
        list.sort { $0.updated > $1.updated }
        let before = Dictionary(uniqueKeysWithValues: threads.map { ($0.id, $0.state) })
        threads = list
        dropEchoes()
        if loaded { notifyStateChanges(before) }
        review(now: now)
        standupIfDue(now: now)
        markRead(selection, quietly: true)
        loaded = true
        updateBadge()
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
                notifier?.post(title: "\(t.provider.name) needs you", body: "\(t.title): \(t.waitingFor ?? "waiting for an answer")",
                               dest: .dm(t.id))
            }
        }
    }

    // MARK: #review

    func watermark(for t: AgentThread) -> Date {
        if let w = data.reviewedThrough[t.id] { return w }
        let w = t.created > data.installedAt ? Date.distantPast : data.installedAt.addingTimeInterval(-Double(settings.backfillHours) * 3600)
        data.reviewedThrough[t.id] = w
        return w
    }

    private func review(now: Date) {
        var changed = false
        for t in threads where pending[t.id] == nil && !data.archived.contains(t.id) {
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
                notifier?.post(title: "\(t.provider.name) replied in a thread", body: post.headline, dest: .review)
            }
            return
        }
        guard !data.posts.contains(where: { $0.id == post.id }) else { return }
        data.posts.append(post)
        if !data.muted.contains(t.id), settings.notifyFinished, loaded {
            let verb = post.kind == .question ? "has a question" : post.kind == .failed ? "stopped on an error" : "finished"
            notifier?.post(title: "\(t.provider.name) \(verb) · \(t.project)", body: post.headline, dest: .review)
        }
        if settings.refineSummaries { summarizer.refine(post) }
    }

    private func refined(_ id: String, _ headline: String, _ summary: String) {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return }
        data.posts[i].headline = headline
        data.posts[i].summary = summary
        data.posts[i].refined = true
        save()
    }

    func approve(_ postId: String) {
        guard let i = data.posts.firstIndex(where: { $0.id == postId }) else { return }
        data.posts[i].status = data.posts[i].status == .approved ? .open : .approved
        if data.posts[i].status == .approved { closedThisVisit.insert(postId) }
        save()
        updateBadge()
    }

    func posts(in dest: Destination) -> [ReviewPost] {
        switch dest {
        case .review: data.posts.filter { !data.archived.contains($0.threadId) }
        case .project(let p): data.posts.filter { $0.projectPath == p }
        default: []
        }
    }

    var openPosts: [ReviewPost] { data.posts.filter { $0.status == .open && !data.archived.contains($0.threadId) } }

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

    func postStandupNow() {
        let now = clock()
        postStandup(now: now, since: data.lastStandupAt ?? now.addingTimeInterval(-86400), manual: true)
        selection = .standup
    }

    private func postStandup(now: Date, since: Date, manual: Bool) {
        let live = threads.filter { !data.archived.contains($0.id) && pending[$0.id] == nil }
        var turns: [String: [Turn]] = [:]
        for t in live { turns[t.id] = views[t.id]?.turns ?? [] }
        let post = Standup.compile(threads: live, turns: turns, since: since, now: now, manual: manual)
        data.standups.append(post)
        data.lastStandupAt = now
        save()
        if !manual, loaded {
            notifier?.post(title: "Standup", body: post.headline, dest: .standup)
        }
    }

    // MARK: Sidebar data

    var visibleThreads: [AgentThread] { threads.filter { !data.archived.contains($0.id) } }

    struct ProjectChannel: Identifiable, Hashable {
        var id: String { path }
        var name: String
        var path: String
        var working: Int
    }

    var projects: [ProjectChannel] {
        var seen: [String: ProjectChannel] = [:]
        var order: [String] = []
        for t in visibleThreads where !t.projectPath.isEmpty {
            if seen[t.projectPath] == nil {
                seen[t.projectPath] = ProjectChannel(name: t.project, path: t.projectPath, working: 0)
                order.append(t.projectPath)
            }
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

    func lastAgentMessage(_ id: String) -> Date? {
        views[id]?.items.last(where: { $0.kind == .agent })?.at
    }

    func unread(_ d: Destination) -> Bool {
        let seen = data.read[d.readKey] ?? data.installedAt
        switch d {
        case .dm(let id):
            if data.muted.contains(id) { return false }
            return (lastAgentMessage(id) ?? .distantPast) > seen
        case .review: return data.posts.contains { $0.postedAt > seen || ($0.replies.last.map { $0.fromAgent && $0.at > seen } ?? false) }
        case .standup: return data.standups.contains { $0.at > seen }
        case .project(let p): return data.posts.contains { $0.projectPath == p && $0.postedAt > seen }
        case .activity: return false
        }
    }

    func badge(_ d: Destination) -> Int {
        switch d {
        case .dm(let id):
            guard !data.muted.contains(id), let t = thread(id) else { return 0 }
            return t.state == .needsYou ? 1 : 0
        case .review: return openPosts.count
        case .activity: return attention.count
        default: return 0
        }
    }

    /// Threads that need you, newest first.
    var attention: [AgentThread] { visibleThreads.filter { $0.state == .needsYou && !data.muted.contains($0.id) } }

    func markRead(_ d: Destination, quietly: Bool = false) {
        let now = clock()
        if let old = data.read[d.readKey], now.timeIntervalSince(old) < 1 { return }
        data.read[d.readKey] = now
        if !quietly { save() } else { scheduleSave() }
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

    func typing(_ t: AgentThread) -> String? {
        guard t.state == .working else { return nil }
        if let a = t.activity, !a.isEmpty { return a }
        return nil
    }

    enum SendBlock: Equatable {
        case liveElsewhere(BullpenCore.Host)
        case working
        case notInstalled
    }

    func sendBlock(_ t: AgentThread) -> SendBlock? {
        if active[t.id] != nil || (t.state == .working && t.host == .bullpen) { return .working }
        if t.live && (t.host == .terminal || t.host == .editor) { return .liveElsewhere(t.host) }
        if t.state == .working { return .working }
        if !installed.contains(t.provider) { return .notInstalled }
        return nil
    }

    /// Sends a follow-up to an existing thread by resuming it headlessly.
    @discardableResult
    func send(_ text: String, to id: String, replyTo postId: String? = nil) -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, let t = thread(id), sendBlock(t) == nil, !t.sessionId.isEmpty else { return false }
        let m = data.managed[id]
        let spec = LaunchSpec(provider: t.provider, cwd: t.cwd.isEmpty ? t.projectPath : t.cwd, prompt: body,
                              model: m?.model ?? settings.models[t.provider.rawValue],
                              autonomy: m?.autonomy ?? settings.defaultAutonomy, resume: t.sessionId)
        let now = clock()
        echo[id, default: []].append(ChatItem(id: "echo-\(UUID().uuidString)", kind: .user, at: now, text: body))
        if let postId, let i = data.posts.firstIndex(where: { $0.id == postId }) {
            data.posts[i].replies.append(Reply(at: now, text: body, fromAgent: false))
            data.posts[i].status = .changesRequested
            data.replyTargets[id] = postId
        }
        data.drafts[postId.map { "reply:" + $0 } ?? id] = nil
        launch(spec, key: id)
        save()
        return true
    }

    struct NewAgentRequest: Hashable {
        var provider: Provider
        var folder: String
        var autonomy: Autonomy
        var model: String
        var prompt: String
    }

    /// "New message" to an agent: starts a new session and opens its DM.
    func create(_ r: NewAgentRequest) {
        let body = r.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        let now = clock()
        let sid: String? = r.provider == .codex ? nil : UUID().uuidString.lowercased()
        let key = sid.map { AgentThread.key(r.provider, $0) } ?? "new:\(UUID().uuidString.lowercased())"
        var t = AgentThread(provider: r.provider, sessionId: sid ?? "", title: Monitor.cleanTitle(body), cwd: r.folder, created: now, updated: now)
        t.state = .working
        t.live = true
        t.host = .bullpen
        t.model = r.model.isEmpty ? nil : r.model
        t.preview = "You: " + Monitor.cleanTitle(body)
        pending[key] = t
        data.managed[key] = ManagedAgent(threadId: sid == nil ? nil : key, provider: r.provider, cwd: r.folder, autonomy: r.autonomy,
                                         model: r.model.isEmpty ? nil : r.model, created: now, placeholder: key, firstPrompt: body)
        echo[key] = [ChatItem(id: "echo-\(UUID().uuidString)", kind: .user, at: now, text: body)]
        threads.insert(t, at: 0)
        selection = .dm(key)
        settings.defaultProvider = r.provider
        let spec = LaunchSpec(provider: r.provider, cwd: r.folder, prompt: body, model: r.model.isEmpty ? nil : r.model,
                              autonomy: r.autonomy, newSessionId: sid)
        launch(spec, key: key)
        save()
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
        if selection == .dm(key) { selection = .dm(real) }
        save()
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
    }

    func stop(_ id: String) {
        guard !demo else { flash("The demo can't stop agents"); return }
        runs.stop(threadId: id)
    }

    func loadEarlier(_ id: String) {
        let m = monitor
        queue.async { [weak self] in
            let v = m.expand(id)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { if let v { self?.views[id] = v } }
            }
        }
    }

    // MARK: Thread flags

    func refreshInstalled() {
        guard !demo else { return }
        installed = Set(Provider.allCases.filter { Launcher.resolve($0.executable) != nil })
    }

    func toggle(_ set: WritableKeyPath<StoreData, Set<String>>, _ id: String) {
        if data[keyPath: set].contains(id) { data[keyPath: set].remove(id) } else { data[keyPath: set].insert(id) }
        if set == \StoreData.starred {
            let ids = data.starred
            let m = monitor
            queue.async { m.keep.formUnion(ids) }
        }
        if set == \StoreData.archived, data.archived.contains(id), selection == .dm(id) { selection = .review }
        save()
        updateBadge()
    }

    private func applySettings() {
        let days = settings.days
        let m = monitor
        queue.async { m.days = days }
        poll()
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

    private func scheduleSave() {
        guard !demo else { return }
        if let w = saveWork, !w.isCancelled { return }
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.saveWork = nil; self?.save() } }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: w)
    }

    @ObservationIgnored private var toastGeneration = 0

    /// Shows the toast and reads it out. Errors carry a next step, so they stay long enough to read and act on.
    func flash(_ s: String, error: Bool = false) {
        toast = s
        toastGeneration += 1
        let generation = toastGeneration
        AccessibilityNotification.Announcement(s).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + (error ? 6 : 2.2)) { [weak self] in
            MainActor.assumeIsolated { if self?.toastGeneration == generation { self?.toast = nil } }
        }
    }

    func flash(_ o: Actions.Outcome) { flash(o.text, error: o.error) }
}
