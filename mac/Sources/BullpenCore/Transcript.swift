import Foundation

/// Turns a provider's event stream into chat items and turns. The three parsers speak to it in the
/// same small vocabulary (a person said, the agent said, the agent did, the turn ended), so the chat,
/// #review and the standup all read one shape no matter which agent wrote the log.
public final class TranscriptBuilder {
    public struct Meta: Sendable, Hashable {
        public var title: String?
        public var model: String?
        public var cwd: String?
        public var branch: String?
        public var recap: String?
        public var tokens: Int?
        public var permissionMode: String?
    }

    public private(set) var items: [ChatItem] = []
    public private(set) var turns: [Turn] = []
    public var meta = Meta()
    /// Set while the agent is blocked on a person (a permission prompt, a question).
    public var waiting: String?
    /// A caption for the last step of an open turn, e.g. "running npm test".
    public private(set) var activity: String?
    public private(set) var lastEventAt: Date?
    /// True when this transcript was read from the middle of a long file.
    public var startsMidway = false

    private var open: Int?
    private var calls: [String: (item: String, step: Int)] = [:]
    private var lastFinalText: String?
    private let maxItems = 1500

    public init() {}

    public var openTurn: Turn? { open.map { turns[$0] } }
    public var lastTurn: Turn? { turns.last }

    // MARK: Vocabulary

    public func user(id: String, text: String, at: Date) {
        touch(at)
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        // A new prompt settles whatever was still open: done if the agent had answered, else cut short.
        if let i = open {
            turns[i].ended = turns[i].ended ?? at
            turns[i].outcome = turns[i].final == nil ? .interrupted : .completed
            open = nil
        }
        waiting = nil
        activity = nil
        lastFinalText = nil
        let turn = Turn(key: id, prompt: t, started: at)
        turns.append(turn)
        open = turns.count - 1
        append(ChatItem(id: id, kind: .user, at: at, text: t, turn: id))
    }

    public func agent(id: String, text: String, at: Date, final: Bool = false) {
        touch(at)
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let key = ensureTurn(id: id, at: at)
        lastFinalText = t
        if let i = open {
            turns[i].final = t
        }
        append(ChatItem(id: id, kind: .agent, at: at, text: t, final: final, turn: key))
        if final { activity = nil }
    }

    public func step(callId: String?, _ step: Step, at: Date) {
        touch(at)
        let key = ensureTurn(id: callId ?? "step-\(items.count)", at: at)
        if let i = open {
            turns[i].steps += 1
            if step.kind == .edit, let p = step.path, !turns[i].files.contains(p) { turns[i].files.append(p) }
            if step.kind == .run, let c = step.detail, turns[i].commands.count < 60 { turns[i].commands.append(c) }
        }
        activity = step.label
        if let last = items.last, last.kind == .work, last.turn == key {
            items[items.count - 1].steps.append(step)
            items[items.count - 1].at = at
            if let c = callId { calls[c] = (last.id, items[items.count - 1].steps.count - 1) }
        } else {
            let id = "work-" + (callId ?? UUID().uuidString)
            append(ChatItem(id: id, kind: .work, at: at, text: "", steps: [step], turn: key))
            if let c = callId { calls[c] = (id, 0) }
        }
    }

    public func result(callId: String, failed: Bool, at: Date? = nil) {
        if let at { touch(at) }
        guard failed, let ref = calls[callId],
              let idx = items.lastIndex(where: { $0.id == ref.item }),
              ref.step < items[idx].steps.count else { return }
        items[idx].steps[ref.step].failed = true
    }

    /// The agent finished answering. `final` is the provider's own copy of the closing message, when it keeps one.
    public func turnEnd(at: Date, final: String? = nil, outcome: Turn.Outcome = .completed) {
        touch(at)
        waiting = nil
        activity = nil
        if let f = final?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty {
            // Copilot's task summary and Codex's last message are the end result; show them if the chat lacks them.
            if lastFinalText.map({ normalized($0) != normalized(f) }) ?? true {
                agent(id: "final-\(open.map { turns[$0].key } ?? String(Int(at.timeIntervalSince1970 * 1000)))", text: f, at: at, final: true)
            }
        }
        guard let i = open else { return }
        turns[i].ended = at
        turns[i].outcome = outcome
        if let f = final, !f.isEmpty { turns[i].final = f.trimmingCharacters(in: .whitespacesAndNewlines) }
        if outcome == .completed, let idx = items.lastIndex(where: { $0.kind == .agent && $0.turn == turns[i].key }) {
            items[idx].final = true
        }
        open = nil
    }

    public func interrupted(at: Date, text: String = "Stopped") {
        touch(at)
        if let i = open {
            turns[i].ended = at
            turns[i].outcome = .interrupted
            open = nil
        }
        waiting = nil
        activity = nil
        append(ChatItem(id: "note-\(at.timeIntervalSince1970)-\(items.count)", kind: .note, at: at, text: text))
    }

    public func note(_ text: String, at: Date, error: Bool = false, id: String? = nil) {
        touch(at)
        if error, let i = open {
            turns[i].ended = at
            turns[i].outcome = .failed
            open = nil
            activity = nil
        }
        append(ChatItem(id: id ?? "note-\(at.timeIntervalSince1970)-\(items.count)", kind: .note, at: at, text: text, error: error))
    }

    // MARK: Internals

    private func ensureTurn(id: String, at: Date) -> String {
        if let i = open { return turns[i].key }
        // The window began mid-turn, or the agent kept going after its turn ended (autopilot):
        // reopen the last turn if it's recent, otherwise start an unnamed one.
        if let last = turns.indices.last, let end = turns[last].ended, at.timeIntervalSince(end) < 120,
           turns[last].outcome == .completed {
            turns[last].ended = nil
            turns[last].outcome = .running
            open = last
            return turns[last].key
        }
        let t = Turn(key: "cont-" + id, prompt: "", started: at)
        turns.append(t)
        open = turns.count - 1
        return t.key
    }

    private func append(_ item: ChatItem) {
        if let i = items.lastIndex(where: { $0.id == item.id }), i >= items.count - 4 {
            items[i] = item
            return
        }
        items.append(item)
        if items.count > maxItems {
            items.removeFirst(items.count - maxItems)
            startsMidway = true
        }
        if turns.count > 400 {
            let drop = turns.count - 400
            turns.removeFirst(drop)
            if let o = open { open = o - drop }
        }
    }

    private func touch(_ at: Date) {
        if lastEventAt.map({ at > $0 }) ?? true { lastEventAt = at }
    }

    private func normalized(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

enum Time {
    nonisolated(unsafe) static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    nonisolated(unsafe) static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ any: Any?) -> Date? {
        if let s = any as? String {
            return iso.date(from: s) ?? isoPlain.date(from: s)
        }
        if let n = any as? Double { return Date(timeIntervalSince1970: n > 1e11 ? n / 1000 : n) }
        if let n = any as? Int { return Date(timeIntervalSince1970: n > 100_000_000_000 ? Double(n) / 1000 : Double(n)) }
        return nil
    }
}
