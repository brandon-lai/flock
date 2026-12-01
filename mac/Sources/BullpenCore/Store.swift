import Foundation

/// An agent started from Bullpen. Remembered so a follow-up uses the same folder and autonomy.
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
    }
}

public enum Store {
    public static var directory: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Bullpen").path(percentEncoded: false)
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
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try encoder().encode(s).write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
