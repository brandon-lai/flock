import Foundation

public enum PostKind: String, Codable, Sendable, Hashable {
    /// The agent finished and has a result.
    case finished
    /// The agent finished on a question for you.
    case question
    /// The run ended on an error.
    case failed
}

public enum PostStatus: String, Codable, Sendable, Hashable {
    case open, approved, changesRequested, followedUp
}

public struct Reply: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var at: Date
    public var text: String
    public var fromAgent: Bool
    public var turnKey: String?
    public var files: [String]

    public init(id: String = UUID().uuidString, at: Date, text: String, fromAgent: Bool, turnKey: String? = nil, files: [String] = []) {
        self.id = id
        self.at = at
        self.text = text
        self.fromAgent = fromAgent
        self.turnKey = turnKey
        self.files = files
    }
}

/// An agent's finished work, posted to #review.
public struct ReviewPost: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var threadId: String
    public var provider: Provider
    public var project: String
    public var projectPath: String
    public var branch: String?
    public var title: String
    public var turnKeys: [String]
    public var prompts: [String]
    public var headline: String
    public var summary: String
    /// The agent's closing message, in full.
    public var final: String
    public var files: [String]
    public var commands: Int
    public var steps: Int
    public var started: Date
    public var ended: Date
    public var kind: PostKind
    public var status: PostStatus
    public var replies: [Reply]
    public var postedAt: Date
    /// The summary was rewritten by the on-device model.
    public var refined: Bool

    public var prompt: String { prompts.last ?? "" }
}

public enum Review {
    /// The post for work an agent finished since `through`, if it has settled. Several turns finished since the
    /// last post (a conversation, an autopilot run) become one post: review is per stretch of work, not per message.
    public static func pending(thread t: AgentThread, turns: [Turn], through: Date, now: Date, settle: TimeInterval = 20,
                               includeChats: Bool = false) -> (post: ReviewPost?, through: Date?) {
        guard t.state != .working else { return (nil, nil) }
        let span = turns.filter { ($0.ended ?? .distantPast) > through && $0.outcome != .running }
        guard let lastEnd = span.compactMap(\.ended).max() else { return (nil, nil) }
        // Autopilot can pause briefly between turns; give it a moment before calling the work done.
        guard now.timeIntervalSince(lastEnd) >= settle else { return (nil, nil) }
        let kept = span.filter { $0.outcome != .interrupted || !$0.files.isEmpty }
        guard let last = kept.last else { return (nil, lastEnd) }
        let steps = kept.reduce(0) { $0 + $1.steps }
        var files: [String] = []
        for turn in kept { for f in turn.files where !files.contains(f) { files.append(f) } }
        guard includeChats || steps > 0 || !files.isEmpty else { return (nil, lastEnd) }
        let final = kept.reversed().compactMap(\.final).first ?? ""
        let kind: PostKind = last.outcome == .failed ? .failed : (Extract.question(final) != nil ? .question : .finished)
        let fallback = kind == .failed ? "The run stopped on an error." : "Finished without a closing message."
        let brief = final.isEmpty ? (headline: fallback, summary: "") : Extract.brief(final)
        let post = ReviewPost(
            id: t.id + "|" + last.key, threadId: t.id, provider: t.provider, project: t.project, projectPath: t.projectPath,
            branch: t.branch, title: t.title, turnKeys: kept.map(\.key), prompts: kept.map(\.prompt).filter { !$0.isEmpty },
            headline: brief.headline, summary: brief.summary,
            final: final, files: files, commands: kept.reduce(0) { $0 + $1.commands.count }, steps: steps,
            started: kept.first?.started ?? last.started, ended: last.ended ?? lastEnd, kind: kind, status: .open, replies: [],
            postedAt: now, refined: false)
        return (post, lastEnd)
    }
}

// MARK: Standup

public struct StandupEntry: Codable, Sendable, Hashable, Identifiable {
    public var threadId: String
    public var provider: Provider
    public var title: String
    public var project: String
    public var done: [String]
    public var moreDone: Int
    public var files: Int
    public var state: AgentState
    /// What it's doing now, when that's known ("running npm test").
    public var activity: String?
    public var blocker: String?
    public var lastActive: Date

    public var id: String { threadId }
    /// Nothing to report: no finished work, nothing running, nothing in the way.
    public var quiet: Bool { done.isEmpty && state == .idle && blocker == nil }
}

public struct StandupPost: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var at: Date
    public var since: Date
    public var entries: [StandupEntry]
    public var manual: Bool

    public var shipped: Int { entries.filter { !$0.done.isEmpty }.count }
    public var blocked: Int { entries.filter { $0.blocker != nil }.count }
    public var working: Int { entries.filter { $0.state == .working }.count }

    public var headline: String {
        var parts: [String] = []
        if shipped > 0 { parts.append("\(shipped) \(shipped == 1 ? "agent" : "agents") finished work") }
        if working > 0 { parts.append("\(working) still working") }
        if blocked > 0 { parts.append("\(blocked) \(blocked == 1 ? "needs" : "need") you") }
        if parts.isEmpty { return "A quiet one. Nothing finished since the last standup." }
        return parts.joined(separator: ", ").prefix(1).uppercased() + parts.joined(separator: ", ").dropFirst() + "."
    }
}

public struct StandupSchedule: Codable, Sendable, Hashable {
    public var enabled: Bool
    public var hour: Int
    public var minute: Int
    /// Calendar weekdays, 1 = Sunday.
    public var days: Set<Int>

    public init(enabled: Bool = true, hour: Int = 9, minute: Int = 30, days: Set<Int> = [2, 3, 4, 5, 6]) {
        self.enabled = enabled
        self.hour = hour
        self.minute = minute
        self.days = days
    }

    /// The latest scheduled time at or before `now`, looking back a week.
    public func previous(before now: Date, calendar: Calendar = .current) -> Date? {
        guard enabled, !days.isEmpty else { return nil }
        let today = calendar.startOfDay(for: now)
        for back in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  days.contains(calendar.component(.weekday, from: day)),
                  let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), at <= now else { continue }
            return at
        }
        return nil
    }

    public func next(after now: Date, calendar: Calendar = .current) -> Date? {
        guard enabled, !days.isEmpty else { return nil }
        let today = calendar.startOfDay(for: now)
        for ahead in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: ahead, to: today),
                  days.contains(calendar.component(.weekday, from: day)),
                  let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), at > now else { continue }
            return at
        }
        return nil
    }

    /// A standup was missed (the Mac was asleep or Bullpen closed) and should run now.
    public func due(last: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let prev = previous(before: now, calendar: calendar) else { return false }
        return (last ?? .distantPast) < prev
    }
}

public enum Standup {
    /// Compiled from the logs, so a standup costs no tokens and never interrupts an agent.
    public static func compile(threads: [AgentThread], turns: [String: [Turn]], since: Date, now: Date, manual: Bool = false) -> StandupPost {
        var entries: [StandupEntry] = []
        for t in threads {
            let all = turns[t.id] ?? []
            let finished = all.filter { ($0.ended ?? .distantPast) > since && $0.outcome == .completed }
            var done: [String] = []
            for turn in finished.reversed() {
                guard let f = turn.final, !f.isEmpty, turn.steps > 0 || !turn.files.isEmpty else { continue }
                let h = Extract.headline(f, limit: 120)
                // "Yes." and questions back to you aren't work done.
                guard h.split(separator: " ").count >= 3, !h.hasSuffix("?"), !done.contains(h) else { continue }
                done.append(h)
            }
            done.reverse()
            let files = Set(finished.flatMap(\.files)).count
            var blocker: String?
            switch t.state {
            case .needsYou: blocker = t.waitingFor ?? "Waiting on you"
            case .failed: blocker = "Stopped on an error"
            default:
                if let last = all.last, last.outcome == .completed, let f = last.final, let q = Extract.question(f) { blocker = "Asked: " + q }
            }
            let active = t.updated > since || t.state == .working || blocker != nil
            guard active else { continue }
            entries.append(StandupEntry(threadId: t.id, provider: t.provider, title: t.title, project: t.project,
                                        done: Array(done.suffix(4)), moreDone: max(0, done.count - 4), files: files, state: t.state,
                                        activity: t.state == .working ? t.activity : nil, blocker: blocker, lastActive: t.updated))
        }
        entries.sort { a, b in
            if a.quiet != b.quiet { return !a.quiet }
            if a.project != b.project { return a.project.localizedStandardCompare(b.project) == .orderedAscending }
            return a.lastActive > b.lastActive
        }
        return StandupPost(id: "standup-\(Int(now.timeIntervalSince1970))", at: now, since: since, entries: entries, manual: manual)
    }
}
