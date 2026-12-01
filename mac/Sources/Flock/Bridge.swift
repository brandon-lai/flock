import AppKit
import FlockCore
import Foundation

/// Parameters from the interface or the `flock` command.
struct Params {
    var raw: [String: Any]
    init(_ raw: [String: Any]) { self.raw = raw }

    func str(_ k: String) -> String? { raw[k] as? String }
    func bool(_ k: String) -> Bool? { raw[k] as? Bool ?? (raw[k] as? NSNumber)?.boolValue }
    func int(_ k: String) -> Int? { (raw[k] as? NSNumber)?.intValue }
    func dict(_ k: String) -> [String: Any]? { raw[k] as? [String: Any] }
    var fromCLI: Bool { str("_from") == "cli" }
}

// MARK: What the interface reads

struct BlockPayload: Encodable {
    var kind: String
    var label: String?
    var canType: Bool?
}

struct ThreadPayload: Encodable {
    var id, provider, sessionId, title, name: String
    var customName: String?
    var cwd, project, projectPath: String
    var branch, model: String?
    var created, updated: Date
    var state: AgentState
    var live: Bool
    var host: FlockCore.Host
    var waitingFor, activity: String?
    var tokens: Int?
    var preview: String
    var hidden, muted, starred, unread: Bool
    var avatar: String?
    var boss, byBoss, running, pending: Bool
    var autonomy: Autonomy?
    var block: BlockPayload?
    var queued: [String]
    var lastAgentAt: Date?
    var resume: String
    var error: String?
}

struct ChannelPayload: Encodable {
    var key, kind, name: String
    var customName, path: String?
    var hidden: Bool
    var avatar: String?
    var unread: Bool
    var working, agents, badge: Int
}

struct BossPayload: Encodable {
    var enabled: Bool
    var name: String
    var provider: Provider
    var model, threadId: String?
    var heartbeatMinutes: Int
    var lastHeartbeat: Date?
    var acts, improveFlock: Bool
    var sourcePath: String?
    var devUI: Bool
    var workspace: String
    var avatar: String?
}

struct StatePayload: Encodable {
    struct Me: Encodable { var name, initials: String; var avatar: String? }
    struct Paths: Encodable { var config, home, workspace: String }
    var demo, loaded: Bool
    var version: String
    var me: Me
    var threads: [ThreadPayload]
    var channels: [ChannelPayload]
    var standups: [StandupPost]
    var posts: [ReviewPost]
    var settings: FlockCore.Settings
    var boss: BossPayload
    var installed: [Provider]
    var paths: Paths
    var summarizer: Bool
    var nextStandup: Date?
    var now: Date
}

struct TranscriptPayload: Encodable {
    var id: String
    var items: [ChatItem]
    var turns: [Turn]
    var startsMidway: Bool
    var recap: String?
    var digests: [String: Digest]
}

/// The one door into the app: the interface calls it over WebKit, the `flock` command over a socket.
@MainActor
final class Bridge {
    let model: AppModel
    weak var host: WebHost?
    private var lastState: Data?
    private var statePending = false

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        return e
    }()

    init(model: AppModel) {
        self.model = model
        model.onChange = { [weak self] in self?.scheduleState() }
        model.onTranscripts = { [weak self] ids in self?.host?.emit("transcripts", ["ids": ids]) }
        model.onToast = { [weak self] text, error in self?.host?.emit("toast", ["text": text, "error": error]) }
        model.onNavigate = { [weak self] route in
            NSApp.activate(ignoringOtherApps: true)
            self?.host?.show()
            self?.host?.emit("navigate", ["route": Self.json(route)])
        }
    }

    static func encode<T: Encodable>(_ v: T) -> Data { (try? encoder.encode(v)) ?? Data("null".utf8) }

    static func json<T: Encodable>(_ v: T) -> Any {
        (try? JSONSerialization.jsonObject(with: encode(v), options: .fragmentsAllowed)) ?? NSNull()
    }

    // MARK: State

    func scheduleState() {
        guard !statePending else { return }
        statePending = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.statePending = false
                self.pushState()
            }
        }
    }

    func pushState(force: Bool = false) {
        guard let host, host.ready else { return }
        let d = Self.encode(statePayload())
        guard force || d != lastState else { return }
        lastState = d
        host.emit(raw: "state", key: "state", json: d)
    }

    func statePayload() -> StatePayload {
        let m = model
        let bossId = m.data.boss.threadId
        let now = m.clock()
        let threads = m.threads.map { t in threadPayload(t, bossId: bossId) }
        var channels: [ChannelPayload] = []
        func channel(_ key: String, _ kind: String, _ name: String, path: String? = nil, working: Int = 0, agents: Int = 0, badge: Int = 0) {
            channels.append(ChannelPayload(key: key, kind: kind, name: m.data.names[key] ?? name, customName: m.data.names[key], path: path,
                                           hidden: m.isHidden(key), avatar: m.avatarURL(key), unread: m.unread(key),
                                           working: working, agents: agents, badge: badge))
        }
        channel(Keys.standup, "standup", "standup")
        if m.settings.reviewChannel { channel(Keys.review, "review", "review", badge: m.openPosts.count) }
        for p in m.projects {
            let needs = m.threads.filter { $0.projectPath == p.path && $0.state == .needsYou && !m.data.muted.contains($0.id) }.count
            channel(Keys.project(p.path), "project", p.name, path: p.path, working: p.working, agents: p.agents, badge: needs)
        }
        let b = m.data.boss
        let full = NSFullUserName()
        let initials = full.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        return StatePayload(
            demo: m.demo, loaded: m.loaded,
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
            me: .init(name: full.isEmpty ? "You" : full, initials: initials.isEmpty ? "Y" : initials, avatar: m.avatarURL("me")),
            threads: threads, channels: channels,
            standups: Array(m.data.standups.suffix(30)),
            posts: Array(m.data.posts.suffix(200)),
            settings: m.settings,
            boss: BossPayload(enabled: b.enabled, name: b.name, provider: b.provider, model: b.model, threadId: bossId,
                              heartbeatMinutes: b.heartbeatMinutes, lastHeartbeat: b.lastHeartbeat, acts: b.acts,
                              improveFlock: b.improveFlock, sourcePath: b.sourcePath, devUI: b.devUI,
                              workspace: Shepherd.workspace, avatar: m.avatarURL(Keys.boss)),
            installed: Provider.allCases.filter { m.installed.contains($0) },
            paths: .init(config: Shepherd.configDirectory, home: NSHomeDirectory(), workspace: Shepherd.workspace),
            summarizer: Summarizer.available,
            nextStandup: m.settings.standup.next(after: now), now: now)
    }

    func threadPayload(_ t: AgentThread, bossId: String?) -> ThreadPayload {
        let m = model
        var block: BlockPayload?
        switch m.sendBlock(t) {
        case .working: block = BlockPayload(kind: "working")
        case .elsewhere(let host, let label, let canType):
            block = BlockPayload(kind: host == .editor ? "editor" : "terminal", label: label, canType: canType)
        case .notInstalled: block = BlockPayload(kind: "notInstalled")
        case nil: block = nil
        }
        let managed = m.data.managed[t.id]
        let isBoss = t.id == bossId
        let cwd = t.cwd.isEmpty ? t.projectPath : t.cwd
        return ThreadPayload(
            id: t.id, provider: t.provider.rawValue, sessionId: t.sessionId, title: t.title, name: m.name(t),
            customName: isBoss ? nil : m.data.names[t.id], cwd: t.cwd, project: t.project, projectPath: t.projectPath,
            branch: t.branch, model: t.model, created: t.created, updated: t.updated, state: t.state, live: t.live, host: t.host,
            waitingFor: t.waitingFor, activity: t.activity, tokens: t.tokens, preview: t.preview,
            hidden: m.isHidden(t.id), muted: m.data.muted.contains(t.id), starred: m.data.starred.contains(t.id),
            unread: m.unread(t.id), avatar: m.avatarURL(isBoss ? Keys.boss : t.id), boss: isBoss,
            byBoss: managed?.by == "boss" && !isBoss, running: m.active[t.id] != nil, pending: m.pending[t.id] != nil,
            autonomy: managed?.autonomy, block: block, queued: m.data.queued[t.id] ?? [],
            lastAgentAt: m.lastAgentMessage(t.id),
            resume: "cd \(Actions.shellQuote(cwd)) && \(t.resumeCommand)", error: managed?.error)
    }

    func transcript(_ id: String) -> TranscriptPayload {
        let m = model
        let v = m.views[id]
        return TranscriptPayload(id: id, items: m.items(for: id), turns: v?.turns ?? [], startsMidway: v?.startsMidway ?? false,
                                 recap: v?.recap, digests: m.digests(for: id))
    }

    /// An agent by id, a unique start of its session id, or its name.
    func resolve(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        let m = model
        if s == Keys.boss { return m.data.boss.threadId ?? Keys.boss }
        if s.hasPrefix("#") { return channelKey(s) }
        if m.thread(s) != nil { return s }
        let all = m.threads
        let bySession = all.filter { $0.sessionId.hasPrefix(s) || $0.id.hasPrefix(s) }
        if bySession.count == 1 { return bySession[0].id }
        let low = s.lowercased()
        let byName = all.filter { m.name($0).lowercased() == low }
        if byName.count == 1 { return byName[0].id }
        let loose = all.filter { m.name($0).lowercased().contains(low) }
        return loose.count == 1 ? loose[0].id : nil
    }

    /// A channel's key from what the interface sends (`#/path/to/project`) or what a person types (`#flock`, its new name).
    func channelKey(_ s: String) -> String? {
        let m = model
        if s.hasPrefix("#/") || s == Keys.standup || s == Keys.review { return s }
        let want = s.dropFirst().lowercased()
        let match = m.projects.first { c in
            c.name.lowercased() == want || m.data.names[Keys.project(c.path)]?.lowercased() == want
        }
        return match.map { Keys.project($0.path) }
    }

    // MARK: Calls

    func handle(_ method: String, _ p: Params) async -> Data {
        let m = model
        func out(_ o: Outcome) -> Data { Self.encode(o) }
        func missing() -> Data {
            let what = p.str("id") ?? p.str("key") ?? ""
            return out(.fail(what.hasPrefix("#") ? "No channel is called \(what)." : "No agent matches \"\(what)\". Try `flock agents`."))
        }
        switch method {
        case "hello":
            host?.ready = true
            lastState = nil
            let ui = m.data.ui.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONSerialization.jsonObject(with: $0) }
            let hello: [String: Any] = [
                "state": Self.json(statePayload()), "ui": ui ?? NSNull(), "native": host != nil,
                "css": WebHost.customCSS ?? "", "zoom": host?.web.pageZoom ?? 1,
            ]
            DispatchQueue.main.async { MainActor.assumeIsolated { self.host?.runCustomJS() } }
            return (try? JSONSerialization.data(withJSONObject: hello)) ?? Data("{}".utf8)

        case "state":
            return Self.encode(statePayload())

        case "agents":
            let all = p.bool("all") ?? false
            let list = m.threads.filter { all || !m.isHidden($0.id) }.map { threadPayload($0, bossId: m.data.boss.threadId) }
            return Self.encode(list)

        case "agent":
            guard let id = resolve(p.str("id")), let t = m.thread(id) else { return missing() }
            return Self.encode(threadPayload(t, bossId: m.data.boss.threadId))

        case "transcript":
            guard let id = resolve(p.str("id")) else { return missing() }
            if p.bool("earlier") == true { await m.loadEarlier(id) }
            return Self.encode(transcript(id))

        case "focus":
            m.focus = p.str("key")
            if let k = m.focus { m.markRead(k == Keys.boss ? (m.data.boss.threadId ?? k) : k) }
            return out(.done())

        case "read":
            guard let k = p.str("key") else { return out(.fail("No key")) }
            m.markRead(k)
            return out(.done())

        case "send", "reply":
            guard let id = resolve(p.str("id")) else { return missing() }
            return out(await m.send(p.str("text") ?? "", to: id, replyTo: p.str("replyTo")))

        case "unqueue":
            guard let id = resolve(p.str("id")) else { return missing() }
            m.unqueue(id)
            return out(.done())

        case "create":
            guard let provider = p.str("provider").flatMap(Provider.init(rawValue:)) else {
                return out(.fail("Pick claude, codex or copilot."))
            }
            let autonomy = p.str("autonomy").flatMap(Autonomy.init(rawValue:)) ?? m.settings.defaultAutonomy
            let r = AppModel.NewAgentRequest(provider: provider, folder: p.str("folder") ?? "", autonomy: autonomy,
                                             model: p.str("model"), prompt: p.str("prompt") ?? "", name: p.str("name"),
                                             by: p.fromCLI ? p.str("by") : nil)
            return out(m.create(r))

        case "stop":
            guard let id = resolve(p.str("id")) else { return missing() }
            return out(m.stop(id))

        case "takeOver":
            guard let id = resolve(p.str("id")) else { return missing() }
            return out(await m.takeOver(id))

        case "rename":
            guard let key = resolve(p.str("key") ?? p.str("id")) else { return missing() }
            m.rename(key, p.str("name") ?? "")
            return out(.done())

        case "hide":
            guard let key = resolve(p.str("key") ?? p.str("id")) else { return missing() }
            m.setHidden(key, p.bool("hidden") ?? true)
            return out(.done())

        case "navigate":
            let to = (p.str("id") ?? "").trimmingCharacters(in: .whitespaces)
            let route: Route
            switch to.lowercased() {
            case "", "inbox": route = .inbox
            case "settings": route = .settings()
            case "shepherd", Keys.boss, m.data.boss.name.lowercased(): route = .boss
            default:
                guard let key = resolve(to) else { return missing() }
                if let t = m.thread(key) {
                    route = m.route(for: t)
                } else if key.hasPrefix("#") {
                    route = .channel(key)
                } else {
                    return missing()
                }
            }
            m.onNavigate?(route)
            return out(.done())

        case "toggle":
            guard let key = resolve(p.str("key") ?? p.str("id")) else { return missing() }
            switch p.str("flag") {
            case "muted": m.toggle(\.muted, key, on: p.bool("on"))
            case "starred": m.toggle(\.starred, key, on: p.bool("on"))
            default: return out(.fail("Unknown flag"))
            }
            return out(.done())

        case "avatar":
            guard let key = p.str("key") else { return out(.fail("No key")) }
            let bytes = p.str("data").flatMap { Data(base64Encoded: $0) }
            if p.str("data") != nil, bytes == nil { return out(.fail("That image didn't come through. Try another file.")) }
            return out(m.setAvatar(key, bytes))

        case "settings":
            guard let patch = p.dict("patch"), let s = Self.merged(m.settings, patch) else { return out(.fail("Couldn't read those settings.")) }
            m.settings = s
            m.updateBadge()
            return out(.done())

        case "boss":
            guard let patch = p.dict("patch"), let b = Self.merged(m.data.boss, patch) else { return out(.fail("Couldn't read those settings.")) }
            let reload = b.devUI != m.data.boss.devUI || b.sourcePath != m.data.boss.sourcePath
            m.data.boss = b
            Shepherd.prepare(m)
            m.save()
            m.changed()
            if reload { host?.reloadInterface() }
            return out(.done())

        case "boss.reset":
            Shepherd.reset(m)
            return out(.done())

        case "boss.orders":
            if let text = p.str("text") { Shepherd.orders = text }
            return out(.done(Shepherd.orders))

        case "ui":
            if let prefs = p.raw["prefs"], let d = try? JSONSerialization.data(withJSONObject: prefs) {
                m.data.ui = String(decoding: d, as: UTF8.self)
                m.scheduleSave()
            }
            return out(.done())

        case "search":
            let hits = await m.search(p.str("q") ?? "", limit: p.int("limit") ?? 40)
            return Self.encode(hits)

        case "standup":
            let post = m.postStandupNow()
            if !p.fromCLI { m.onNavigate?(.channel(Keys.standup)) }
            return p.fromCLI ? Self.encode(post) : out(.done())

        case "open":
            return out(open(p))

        case "pickFolder":
            let path = await host?.pickFolder(start: p.str("start"))
            return out(path.map { .done($0) } ?? .fail("cancelled"))

        case "copy":
            Actions.copy(p.str("text") ?? "")
            return out(.done("Copied"))

        case "changes":
            guard let id = resolve(p.str("id")), let t = m.thread(id) else { return missing() }
            var w = Changes.Work(title: m.name(t), project: t.project, projectPath: t.projectPath, files: [], started: t.created)
            let turns = m.views[id]?.turns ?? []
            if let key = p.str("turn"), let turn = turns.first(where: { $0.key == key }) {
                w.files = turn.files
                w.started = turn.started
                w.title = Extract.clip(turn.prompt, 80)
            } else {
                w.files = Array(Set(turns.flatMap(\.files))).sorted()
            }
            return Self.encode(await Changes.load(w))

        case "projects":
            var seen = Set<String>()
            var list: [[String: Any]] = []
            for t in m.threads.sorted(by: { $0.updated > $1.updated }) where !t.projectPath.isEmpty && t.id != m.data.boss.threadId {
                guard seen.insert(t.projectPath).inserted else { continue }
                list.append(["path": t.projectPath, "name": t.project, "at": t.updated.timeIntervalSince1970 * 1000])
            }
            return (try? JSONSerialization.data(withJSONObject: Array(list.prefix(30)))) ?? Data("[]".utf8)

        case "approve":
            guard let id = p.str("id") else { return out(.fail("No post")) }
            m.approve(id)
            return out(.done())

        case "notify":
            let title = p.str("title") ?? m.data.boss.name
            let text = p.str("text") ?? ""
            m.notifier?.post(title: title, body: text, route: .boss)
            m.toast("\(title): \(text)")
            return out(.done())

        case "chrome":
            host?.setChrome(background: p.str("background"), dark: p.bool("dark") ?? false)
            return out(.done())

        case "drag":
            host?.drag()
            return out(.done())

        case "zoom":
            host?.titleBarDoubleClick()
            return out(.done())

        case "config.open":
            Actions.reveal(Shepherd.configDirectory + "/" + (p.str("file") ?? ""))
            return out(.done())

        case "customize":
            let path = Shepherd.configDirectory + "/" + (p.str("file") ?? "custom.css")
            WebHost.ensureCustomFiles()
            Actions.openInEditor(path)
            return out(.done())

        case "ui.reload":
            host?.reloadInterface()
            return out(.done())

        case "relaunch":
            WebHost.relaunch()
            return out(.done("Relaunching"))

        case "refresh":
            m.refreshInstalled()
            m.poll()
            return out(.done())

        default:
            return out(.fail("Unknown call \(method)"))
        }
    }

    private func open(_ p: Params) -> Outcome {
        let m = model
        switch p.str("kind") {
        case "terminal":
            guard let id = resolve(p.str("id")), let t = m.thread(id) else { return .fail("No such agent") }
            return m.openTerminal(t)
        case "editor":
            guard let path = p.str("path") else { return .fail("No path") }
            Actions.openInEditor(path)
            return .done()
        case "finder":
            guard let path = p.str("path") else { return .fail("No path") }
            Actions.reveal(path)
            return .done()
        case "url":
            guard let s = p.str("url"), let url = URL(string: s), ["http", "https", "mailto"].contains(url.scheme ?? "") else {
                return .fail("Can't open that link")
            }
            NSWorkspace.shared.open(url)
            return .done()
        case "path":
            guard var path = p.str("path") else { return .fail("No path") }
            if path.hasPrefix("~") { path = (path as NSString).expandingTildeInPath }
            if !path.hasPrefix("/"), let id = resolve(p.str("id")), let t = m.thread(id) {
                path = (t.cwd.isEmpty ? t.projectPath : t.cwd) + "/" + path
            }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return .fail("\(path) isn't there anymore.") }
            if isDir.boolValue { Actions.reveal(path) } else { Actions.openInEditor(path) }
            return .done()
        default:
            return .fail("Can't open that")
        }
    }

    /// Applies a partial JSON object onto a settings struct.
    static func merged<T: Codable>(_ v: T, _ patch: [String: Any]) -> T? {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .millisecondsSince1970
        guard var o = (try? JSONSerialization.jsonObject(with: encode(v))) as? [String: Any] else { return nil }
        for (k, val) in patch { o[k] = val }
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
        return try? dec.decode(T.self, from: d)
    }
}
