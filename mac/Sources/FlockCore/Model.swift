import Foundation

public enum Provider: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case claude, codex, copilot

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .copilot: "Copilot"
        }
    }

    /// The name in meta lines ("Claude · atlas-web"), where the full product name is noise.
    public var shortName: String { self == .claude ? "Claude" : name }

    public var executable: String {
        switch self {
        case .claude: "claude"
        case .codex: "codex"
        case .copilot: "copilot"
        }
    }
}

/// What an agent is doing right now, as far as its logs and registries say.
public enum AgentState: String, Codable, Sendable, Hashable {
    case working, needsYou, idle, failed
}

/// Where the session is attached, which decides whether Flock may write to it.
public enum Host: String, Codable, Sendable, Hashable {
    /// An interactive terminal session. Flock never writes into one; it brings the terminal forward.
    case terminal
    /// An editor extension (VS Code). Same rule as a terminal.
    case editor
    /// A headless run Flock started.
    case flock
    /// Not attached to anything: safe to resume headlessly.
    case none
}

public enum Autonomy: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    /// Reads and plans only.
    case readOnly
    /// Edits files in the project; asks (and so stops) for anything else.
    case edits
    /// No prompts at all.
    case full

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .readOnly: "Read only"
        case .edits: "Edit files"
        case .full: "Full auto"
        }
    }

    public var detail: String {
        switch self {
        case .readOnly: "Reads and plans. Changes nothing."
        case .edits: "Edits files in the project. Stops if it needs anything else."
        case .full: "Runs any command without asking. Use in projects you trust."
        }
    }
}

/// One agent session: a direct message in the sidebar.
public struct AgentThread: Identifiable, Codable, Sendable, Hashable {
    public var id: String
    public var provider: Provider
    public var sessionId: String
    public var title: String
    public var cwd: String
    public var project: String
    public var projectPath: String
    public var branch: String?
    public var model: String?
    public var transcript: String?
    public var created: Date
    public var updated: Date
    public var state: AgentState
    public var live: Bool
    public var host: Host
    public var pid: Int32?
    public var waitingFor: String?
    public var activity: String?
    public var tokens: Int?
    public var preview: String

    public init(provider: Provider, sessionId: String, title: String, cwd: String, created: Date, updated: Date) {
        self.id = Self.key(provider, sessionId)
        self.provider = provider
        self.sessionId = sessionId
        self.title = title
        self.cwd = cwd
        let p = Project.of(cwd)
        self.project = p.name
        self.projectPath = p.path
        self.branch = nil
        self.model = nil
        self.transcript = nil
        self.created = created
        self.updated = updated
        self.state = .idle
        self.live = false
        self.host = .none
        self.pid = nil
        self.waitingFor = nil
        self.activity = nil
        self.tokens = nil
        self.preview = ""
    }

    public static func key(_ provider: Provider, _ session: String) -> String { "\(provider.rawValue):\(session)" }

    /// Flock can send a message here without stepping on a person typing into the same session.
    public var acceptsMessages: Bool { !(live && (host == .terminal || host == .editor)) && state != .working }

    public var resumeCommand: String {
        switch provider {
        case .claude: "claude --resume \(sessionId)"
        case .codex: "codex resume \(sessionId)"
        case .copilot: "copilot --resume=\(sessionId)"
        }
    }
}

/// A unit of work an agent did between two messages: one tool call, captioned.
public struct Step: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable, Hashable {
        case edit, read, run, search, web, delegate, ask, plan, other
    }

    public var kind: Kind
    public var label: String
    public var detail: String?
    public var path: String?
    public var failed: Bool

    public init(_ kind: Kind, _ label: String, detail: String? = nil, path: String? = nil, failed: Bool = false) {
        self.kind = kind
        self.label = label
        self.detail = detail
        self.path = path
        self.failed = failed
    }
}

public struct ChatItem: Identifiable, Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable, Hashable {
        /// Something the person typed.
        case user
        /// Something the agent said.
        case agent
        /// A run of tool calls between messages.
        case work
        /// A system line: interrupted, compacted, an error.
        case note
    }

    public var id: String
    public var kind: Kind
    public var at: Date
    public var text: String
    public var steps: [Step]
    /// The agent message that ended a turn.
    public var final: Bool
    public var error: Bool
    public var turn: String?

    public init(id: String, kind: Kind, at: Date, text: String, steps: [Step] = [], final: Bool = false, error: Bool = false, turn: String? = nil) {
        self.id = id
        self.kind = kind
        self.at = at
        self.text = text
        self.steps = steps
        self.final = final
        self.error = error
        self.turn = turn
    }
}

/// A prompt and everything the agent did about it.
public struct Turn: Codable, Sendable, Hashable, Identifiable {
    public enum Outcome: String, Codable, Sendable, Hashable { case running, completed, interrupted, failed }

    public var key: String
    public var prompt: String
    public var started: Date
    public var ended: Date?
    public var final: String?
    public var files: [String]
    public var commands: [String]
    public var steps: Int
    public var outcome: Outcome

    public var id: String { key }

    public init(key: String, prompt: String, started: Date) {
        self.key = key
        self.prompt = prompt
        self.started = started
        self.ended = nil
        self.final = nil
        self.files = []
        self.commands = []
        self.steps = 0
        self.outcome = .running
    }
}

public enum Project {
    /// The git root above `cwd` names the project; without one, the folder does.
    public static func of(_ cwd: String) -> (name: String, path: String) {
        let home = NSHomeDirectory()
        if let root = gitRoot(cwd) {
            return (name(for: root, home: home), root)
        }
        return (name(for: cwd, home: home), cwd)
    }

    static func name(for path: String, home: String) -> String {
        if path == home || path.isEmpty { return "home" }
        let base = (path as NSString).lastPathComponent
        return base.isEmpty ? path : base
    }

    public static func gitRoot(_ cwd: String) -> String? {
        let fm = FileManager.default
        var dir = cwd
        let home = NSHomeDirectory()
        while !dir.isEmpty, dir != "/" {
            if fm.fileExists(atPath: dir + "/.git") { return dir == home ? nil : dir }
            let parent = (dir as NSString).deletingLastPathComponent
            if parent == dir { break }
            dir = parent
        }
        return nil
    }

    /// The checked-out branch, read straight from `.git/HEAD` (cheap enough to do every scan).
    public static func branch(_ root: String) -> String? {
        var gitDir = root + "/.git"
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: gitDir, isDirectory: &isDir) else { return nil }
        if !isDir.boolValue {
            // A worktree: ".git" is a file holding "gitdir: <path>".
            guard let s = try? String(contentsOfFile: gitDir, encoding: .utf8),
                  let r = s.range(of: "gitdir: ") else { return nil }
            gitDir = s[r.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let head = try? String(contentsOfFile: gitDir + "/HEAD", encoding: .utf8) else { return nil }
        let t = head.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("ref: refs/heads/") { return String(t.dropFirst("ref: refs/heads/".count)) }
        return t.isEmpty ? nil : String(t.prefix(7))
    }
}
