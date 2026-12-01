import Foundation

/// An agent started from Flock. Remembered so a follow-up uses the same folder and autonomy.
public struct ManagedAgent: Codable, Sendable, Hashable {
    public var threadId: String?
    public var provider: Provider
    public var cwd: String
    public var autonomy: Autonomy
    public var model: String?
    public var created: Date
    /// Shown in the sidebar until the session's log appears.
    public var placeholder: String
    public var firstPrompt: String
    public var error: String?
    /// Who started it, when it wasn't you: "boss" for the boss agent.
    public var by: String?

    public init(threadId: String?, provider: Provider, cwd: String, autonomy: Autonomy, model: String?, created: Date, placeholder: String,
                firstPrompt: String) {
        self.threadId = threadId
        self.provider = provider
        self.cwd = cwd
        self.autonomy = autonomy
        self.model = model
        self.created = created
        self.placeholder = placeholder
        self.firstPrompt = firstPrompt
    }
}

public struct Settings: Codable, Sendable, Hashable {
    public var standup = StandupSchedule()
    /// How far back to look for sessions.
    public var days = 14
    public var defaultProvider: Provider = .claude
    public var defaultAutonomy: Autonomy = .edits
    public var models: [String: String] = [:]
    public var notifyFinished = true
    public var notifyNeedsYou = true
    /// Post conversations that used no tools to #review too.
    public var reviewChats = false
    /// Rewrite #review summaries with the on-device model when it's available.
    public var refineSummaries = true
    /// On first launch, how much past work to bring into #review.
    public var backfillHours = 36
    /// Show #review, where finished work waits for approval. Off by default: most people run agents on full auto
    /// and read results in the DM, so a second inbox of the same results is noise.
    public var reviewChannel = false

    public init() {}

    public init(from decoder: Decoder) throws {
        // Every field optional, so a settings file from an older build still loads.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        standup = (try? c.decode(StandupSchedule.self, forKey: .standup)) ?? d.standup
        days = (try? c.decode(Int.self, forKey: .days)) ?? d.days
        defaultProvider = (try? c.decode(Provider.self, forKey: .defaultProvider)) ?? d.defaultProvider
        defaultAutonomy = (try? c.decode(Autonomy.self, forKey: .defaultAutonomy)) ?? d.defaultAutonomy
        models = (try? c.decode([String: String].self, forKey: .models)) ?? d.models
        notifyFinished = (try? c.decode(Bool.self, forKey: .notifyFinished)) ?? d.notifyFinished
        notifyNeedsYou = (try? c.decode(Bool.self, forKey: .notifyNeedsYou)) ?? d.notifyNeedsYou
        reviewChats = (try? c.decode(Bool.self, forKey: .reviewChats)) ?? d.reviewChats
        refineSummaries = (try? c.decode(Bool.self, forKey: .refineSummaries)) ?? d.refineSummaries
        backfillHours = (try? c.decode(Int.self, forKey: .backfillHours)) ?? d.backfillHours
        reviewChannel = (try? c.decode(Bool.self, forKey: .reviewChannel)) ?? d.reviewChannel
    }
}

/// The boss agent you talk to about the other agents. It's an ordinary Claude Code, Codex or Copilot session run in
/// its own folder, with instructions and the `flock` command, so it can read, start and steer the rest.
public struct BossConfig: Codable, Sendable, Hashable {
    public var enabled = true
    public var name = "Shepherd"
    public var provider: Provider = .claude
    public var model: String?
    /// The session once you've talked to it. Starting fresh clears this.
    public var threadId: String?
    /// How often it checks in on its own. 0 turns check-ins off.
    public var heartbeatMinutes = 60
    public var lastHeartbeat: Date?
    /// It may start, message and stop agents without asking first.
    public var acts = true
    /// It may change Flock itself: its interface files, and with a source folder, its code.
    public var improveFlock = true
    /// A checkout of Flock's source, for building new features into the app.
    public var sourcePath: String?
    /// Load the interface from `sourcePath/ui/dist` and reload when it changes.
    public var devUI = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BossConfig()
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? d.enabled
        name = (try? c.decode(String.self, forKey: .name)) ?? d.name
        provider = (try? c.decode(Provider.self, forKey: .provider)) ?? d.provider
        model = try? c.decode(String.self, forKey: .model)
        threadId = try? c.decode(String.self, forKey: .threadId)
        heartbeatMinutes = (try? c.decode(Int.self, forKey: .heartbeatMinutes)) ?? d.heartbeatMinutes
        lastHeartbeat = try? c.decode(Date.self, forKey: .lastHeartbeat)
        acts = (try? c.decode(Bool.self, forKey: .acts)) ?? d.acts
        improveFlock = (try? c.decode(Bool.self, forKey: .improveFlock)) ?? d.improveFlock
        sourcePath = try? c.decode(String.self, forKey: .sourcePath)
        devUI = (try? c.decode(Bool.self, forKey: .devUI)) ?? d.devUI
    }
}

public struct StoreData: Codable, Sendable {
    public var version = 1
    public var installedAt = Date()
    public var posts: [ReviewPost] = []
    public var standups: [StandupPost] = []
    /// Last time each conversation or channel was read.
    public var read: [String: Date] = [:]
    /// Per thread: work that ended at or before this has been considered for #review.
    public var reviewedThrough: [String: Date] = [:]
    public var managed: [String: ManagedAgent] = [:]
    public var settings = Settings()
    public var archived: Set<String> = []
    public var muted: Set<String> = []
    public var starred: Set<String> = []
    /// A thread reply was sent to the agent; its next result threads under this post.
    public var replyTargets: [String: String] = [:]
    public var drafts: [String: String] = [:]
    public var lastStandupAt: Date?
    /// Names you gave agents and channels, by thread id or channel key.
    public var names: [String: String] = [:]
    /// Closed conversations and channels, and when. A conversation comes back when its agent says something newer.
    public var hidden: [String: Date] = [:]
    /// Profile photos, by thread id or channel key: a file name in `avatars/`.
    public var avatars: [String: String] = [:]
    /// The interface's own preferences (theme, layout), kept as the JSON it sends.
    public var ui: String?
    public var boss = BossConfig()
    /// Messages waiting for a busy agent to finish, by thread id.
    public var queued: [String: [String]] = [:]
    /// Short summaries of long replies, by turn id ("thread|turn").
    public var digests: [String: Digest] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        installedAt = (try? c.decode(Date.self, forKey: .installedAt)) ?? Date()
        posts = (try? c.decode([ReviewPost].self, forKey: .posts)) ?? []
        standups = (try? c.decode([StandupPost].self, forKey: .standups)) ?? []
        read = (try? c.decode([String: Date].self, forKey: .read)) ?? [:]
        reviewedThrough = (try? c.decode([String: Date].self, forKey: .reviewedThrough)) ?? [:]
        managed = (try? c.decode([String: ManagedAgent].self, forKey: .managed)) ?? [:]
        settings = (try? c.decode(Settings.self, forKey: .settings)) ?? Settings()
        archived = (try? c.decode(Set<String>.self, forKey: .archived)) ?? []
        muted = (try? c.decode(Set<String>.self, forKey: .muted)) ?? []
        starred = (try? c.decode(Set<String>.self, forKey: .starred)) ?? []
        replyTargets = (try? c.decode([String: String].self, forKey: .replyTargets)) ?? [:]
        drafts = (try? c.decode([String: String].self, forKey: .drafts)) ?? [:]
        lastStandupAt = try? c.decode(Date.self, forKey: .lastStandupAt)
        names = (try? c.decode([String: String].self, forKey: .names)) ?? [:]
        hidden = (try? c.decode([String: Date].self, forKey: .hidden)) ?? [:]
        avatars = (try? c.decode([String: String].self, forKey: .avatars)) ?? [:]
        ui = try? c.decode(String.self, forKey: .ui)
        boss = (try? c.decode(BossConfig.self, forKey: .boss)) ?? BossConfig()
        queued = (try? c.decode([String: [String]].self, forKey: .queued)) ?? [:]
        digests = (try? c.decode([String: Digest].self, forKey: .digests)) ?? [:]
        // Archive was v1's "hide": carry it over.
        for id in archived where hidden[id] == nil { hidden[id] = installedAt }
        archived = []
    }
}

/// A long reply boiled down: what Flock shows above the full text.
public struct Digest: Codable, Sendable, Hashable {
    public var headline: String
    public var summary: String
    /// Written by the on-device model rather than extracted.
    public var refined: Bool
    public var at: Date

    public init(headline: String, summary: String, refined: Bool, at: Date) {
        self.headline = headline
        self.summary = summary
        self.refined = refined
        self.at = at
    }
}

public enum Store {
    public static var directory: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Flock").path(percentEncoded: false)
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public static func load(from path: String) -> StoreData? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? decoder().decode(StoreData.self, from: data)
    }

    public static func save(_ s: StoreData, to path: String) throws {
        var s = s
        // Keep the file small: the last 600 posts and 60 standups are plenty to scroll back through.
        if s.posts.count > 600 { s.posts.removeFirst(s.posts.count - 600) }
        if s.standups.count > 60 { s.standups.removeFirst(s.standups.count - 60) }
        if s.digests.count > 800 {
            for (k, _) in s.digests.sorted(by: { $0.value.at < $1.value.at }).prefix(s.digests.count - 800) { s.digests[k] = nil }
        }
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try encoder().encode(s).write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
