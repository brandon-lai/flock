import Foundation

protocol LineParser {
    mutating func feed(_ o: [String: Any], into b: TranscriptBuilder)
}

enum AnyParser {
    case claude(ClaudeParser)
    case codex(CodexParser)
    case copilot(CopilotParser)

    init(_ p: Provider) {
        switch p {
        case .claude: self = .claude(ClaudeParser())
        case .codex: self = .codex(CodexParser())
        case .copilot: self = .copilot(CopilotParser())
        }
    }

    mutating func feed(_ o: [String: Any], into b: TranscriptBuilder) {
        switch self {
        case .claude(var p): p.feed(o, into: b); self = .claude(p)
        case .codex(var p): p.feed(o, into: b); self = .codex(p)
        case .copilot(var p): p.feed(o, into: b); self = .copilot(p)
        }
    }
}

// MARK: - Claude Code

/// `~/.claude/projects/<slug>/<session>.jsonl`: one line per content block, plus bookkeeping lines.
struct ClaudeParser: LineParser {
    private var askCall: String?

    mutating func feed(_ o: [String: Any], into b: TranscriptBuilder) {
        if o["isSidechain"] as? Bool == true { return }
        let at = Time.parse(o["timestamp"]) ?? b.lastEventAt ?? Date.distantPast
        switch o["type"] as? String ?? "" {
        case "ai-title":
            if b.meta.title == nil || o["aiTitle"] != nil { b.meta.title = (o["aiTitle"] as? String) ?? b.meta.title }
        case "custom-title":
            if let t = o["customTitle"] as? String, !t.isEmpty { b.meta.title = t }
        case "permission-mode":
            b.meta.permissionMode = o["permissionMode"] as? String
        case "user":
            user(o, at, b)
        case "assistant":
            assistant(o, at, b)
        case "system":
            switch o["subtype"] as? String ?? "" {
            case "turn_duration", "stop_hook_summary":  // headless `-p` runs only write the stop-hook summary
                b.turnEnd(at: at)
            case "away_summary":
                if var s = o["content"] as? String {
                    if let r = s.range(of: " (turn off recaps") { s = String(s[..<r.lowerBound]) }
                    b.meta.recap = s.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            case "compact_boundary":
                b.note("Compacted the conversation to free up context", at: at, id: o["uuid"] as? String)
            default: break
            }
        default:
            break
        }
    }

    private mutating func user(_ o: [String: Any], _ at: Date, _ b: TranscriptBuilder) {
        if o["isMeta"] as? Bool == true { return }
        if let origin = o["origin"] as? [String: Any], let kind = origin["kind"] as? String, kind != "human" { return }
        if let cwd = o["cwd"] as? String, !cwd.isEmpty { b.meta.cwd = cwd }
        if let br = o["gitBranch"] as? String, !br.isEmpty, br != "HEAD" { b.meta.branch = br }
        guard let msg = o["message"] as? [String: Any] else { return }
        var text = ""
        if let s = msg["content"] as? String {
            text = s
        } else if let items = msg["content"] as? [[String: Any]] {
            var parts: [String] = []
            for it in items {
                switch it["type"] as? String {
                case "tool_result":
                    if let id = it["tool_use_id"] as? String {
                        b.result(callId: id, failed: it["is_error"] as? Bool == true, at: at)
                        if id == askCall { askCall = nil; b.waiting = nil }
                    }
                case "text":
                    parts.append(it["text"] as? String ?? "")
                case "image":
                    parts.append("[image]")
                default: break
                }
            }
            text = parts.joined(separator: "\n")
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if text.hasPrefix("[Request interrupted") {
            b.interrupted(at: at, text: "You interrupted the agent")
            return
        }
        if text.hasPrefix("<local-command") || text.hasPrefix("<bash-stdout") || text.hasPrefix("<bash-stderr")
            || text.hasPrefix("<task-notification") || text.hasPrefix("<system-reminder") || text.hasPrefix("Caveat:") {
            return
        }
        if let cmd = Self.tag("command-name", in: text) {
            let args = Self.tag("command-args", in: text) ?? ""
            text = (cmd.hasPrefix("/") ? cmd : "/" + cmd) + (args.isEmpty ? "" : " " + args)
        } else if let bash = Self.tag("bash-input", in: text) {
            text = "!" + bash
        }
        text = Self.stripTags(text)
        b.user(id: o["uuid"] as? String ?? "u-\(at.timeIntervalSince1970)", text: text, at: at)
    }

    private mutating func assistant(_ o: [String: Any], _ at: Date, _ b: TranscriptBuilder) {
        guard let msg = o["message"] as? [String: Any] else { return }
        if let m = msg["model"] as? String, !m.hasPrefix("<") { b.meta.model = m }
        let final = (msg["stop_reason"] as? String) == "end_turn"
        let uuid = o["uuid"] as? String ?? "a-\(at.timeIntervalSince1970)"
        for (i, it) in ((msg["content"] as? [[String: Any]]) ?? []).enumerated() {
            switch it["type"] as? String {
            case "text":
                b.agent(id: i == 0 ? uuid : "\(uuid)-\(i)", text: it["text"] as? String ?? "", at: at, final: final)
            case "tool_use":
                let name = it["name"] as? String ?? "tool"
                let input = it["input"] as? [String: Any] ?? [:]
                let id = it["id"] as? String
                b.step(callId: id, Steps.claude(name, input), at: at)
                if name == "AskUserQuestion" {
                    askCall = id
                    b.waiting = "Asked you a question"
                }
            default:
                break
            }
        }
    }

    static func tag(_ name: String, in s: String) -> String? {
        guard let a = s.range(of: "<\(name)>"), let z = s.range(of: "</\(name)>", range: a.upperBound..<s.endIndex) else { return nil }
        return String(s[a.upperBound..<z.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripTags(_ s: String) -> String {
        var t = s
        for pattern in [#"<pasted_content[^>]*>"#, #"</pasted_content>"#, #"<command-message>[\s\S]*?</command-message>"#] {
            t = t.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Codex

/// `~/.codex/sessions/YYYY/MM/DD/rollout-<ts>-<id>.jsonl`. Newer builds record `item_completed` events;
/// older ones record `user_message`/`agent_message` events and tool calls as response items. Both are read.
struct CodexParser: LineParser {
    private var sawItems = false
    private var seq = 0

    mutating func feed(_ o: [String: Any], into b: TranscriptBuilder) {
        let p = o["payload"] as? [String: Any] ?? [:]
        let stamp = o["timestamp"] as? String ?? ""
        let at = Time.parse(stamp) ?? b.lastEventAt ?? Date.distantPast
        seq += 1
        switch o["type"] as? String ?? "" {
        case "session_meta":
            if let cwd = p["cwd"] as? String { b.meta.cwd = cwd }
            if let g = p["git"] as? [String: Any], let br = g["branch"] as? String { b.meta.branch = br }
        case "turn_context":
            if let m = p["model"] as? String { b.meta.model = m }
            if let cwd = p["cwd"] as? String { b.meta.cwd = cwd }
        case "event_msg":
            event(p, at, "\(stamp)#\(o["ordinal"].map { "\($0)" } ?? "\(seq)")", b)
        case "response_item":
            item(p, at, b)
        default:
            break
        }
    }

    private mutating func event(_ p: [String: Any], _ at: Date, _ key: String, _ b: TranscriptBuilder) {
        switch p["type"] as? String ?? "" {
        case "user_message":
            guard !sawItems, let m = p["message"] as? String, !Self.injected(m) else { return }
            b.user(id: "cx-u-" + key, text: m, at: at)
        case "agent_message":
            guard !sawItems, let m = p["message"] as? String else { return }
            b.agent(id: "cx-a-" + key, text: m, at: at)
        case "task_complete":
            b.turnEnd(at: at, final: p["last_agent_message"] as? String)
        case "turn_aborted":
            b.interrupted(at: at, text: "Turn stopped")
        case "token_count":
            if let info = p["info"] as? [String: Any], let tot = info["total_token_usage"] as? [String: Any],
               let n = tot["total_tokens"] as? Int { b.meta.tokens = n }
        case "exec_approval_request":
            b.waiting = "Needs approval to run a command"
        case "apply_patch_approval_request":
            b.waiting = "Needs approval to edit files"
        case "request_user_input":
            b.waiting = "Asked you a question"
        case "exec_command_begin", "patch_apply_begin":
            b.waiting = nil
        case "error":
            b.note(p["message"] as? String ?? "Codex reported an error", at: at, error: true, id: "cx-e-" + key)
        case "item_completed":
            sawItems = true
            guard let it = p["item"] as? [String: Any] else { return }
            completed(it, at, b)
        default:
            break
        }
    }

    private func completed(_ it: [String: Any], _ at: Date, _ b: TranscriptBuilder) {
        let id = it["id"] as? String ?? UUID().uuidString
        switch it["type"] as? String ?? "" {
        case "UserMessage":
            let text = Self.texts(it["content"])
            guard !text.isEmpty, !Self.injected(text) else { return }
            b.user(id: id, text: text, at: at)
        case "AgentMessage":
            b.agent(id: id, text: Self.texts(it["content"]), at: at, final: (it["phase"] as? String) == "final_answer")
        case "CommandExecution":
            b.step(callId: id, Steps.codexCommand(it["command"]), at: at)
            let code = it["exit_code"] as? Int
            if (it["status"] as? String) == "failed" || (code != nil && code != 0) { b.result(callId: id, failed: true) }
            b.waiting = nil
        case "FileChange":
            for (path, change) in (it["changes"] as? [String: Any]) ?? [:] {
                let kind = (change as? [String: Any])?["type"] as? String
                b.step(callId: id + path, Steps.edit(path.replacingOccurrences(of: "file://", with: ""), created: kind == "add"), at: at)
            }
            b.waiting = nil
        case "McpToolCall":
            let server = it["server"] as? String ?? ""
            let tool = it["tool"] as? String ?? "tool"
            b.step(callId: id, Steps.other(server.isEmpty ? tool : "\(server) \(tool)"), at: at)
        case "WebSearch":
            b.step(callId: id, Step(.web, "searched the web", detail: it["query"] as? String), at: at)
        case "ImageView":
            let path = (it["path"] as? String ?? "").replacingOccurrences(of: "file://", with: "")
            b.step(callId: id, Step(.read, "looked at " + Steps.base(path), detail: path), at: at)
        default:
            break
        }
    }

    private func item(_ p: [String: Any], _ at: Date, _ b: TranscriptBuilder) {
        let call = p["call_id"] as? String
        switch p["type"] as? String ?? "" {
        case "function_call":
            let name = p["name"] as? String ?? ""
            let args = (p["arguments"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } ?? [:]
            switch name {
            case "shell", "exec_command", "shell_command", "container.exec", "local_shell":
                b.step(callId: call, Steps.codexCommand(args["command"] ?? args["cmd"]), at: at)
            case "update_plan":
                b.step(callId: call, Step(.plan, "updated its plan"), at: at)
            case "apply_patch":
                patch(args["input"] as? String ?? "", call, at, b)
            case "wait", "write_stdin", "js", "view_image":
                break
            default:
                if !sawItems { b.step(callId: call, Steps.other(name), at: at) }
            }
        case "local_shell_call":
            let action = p["action"] as? [String: Any] ?? [:]
            b.step(callId: call, Steps.codexCommand(action["command"]), at: at)
        case "custom_tool_call":
            if (p["name"] as? String) == "apply_patch" { patch(p["input"] as? String ?? "", call, at, b) }
        case "web_search_call":
            if !sawItems { b.step(callId: call, Step(.web, "searched the web"), at: at) }
        default:
            break
        }
    }

    private func patch(_ input: String, _ call: String?, _ at: Date, _ b: TranscriptBuilder) {
        var n = 0
        for line in input.split(separator: "\n") {
            for (prefix, created) in [("*** Update File: ", false), ("*** Add File: ", true)] where line.hasPrefix(prefix) {
                b.step(callId: (call ?? "patch") + "#\(n)", Steps.edit(String(line.dropFirst(prefix.count)), created: created), at: at)
                n += 1
            }
        }
        if n == 0 { b.step(callId: call, Step(.edit, "edited files"), at: at) }
    }

    static func texts(_ content: Any?) -> String {
        guard let arr = content as? [[String: Any]] else { return content as? String ?? "" }
        return arr.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    /// Context Codex injects as user messages: environment blocks, AGENTS.md, skill and plugin wrappers.
    static func injected(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("<environment_context>") || t.hasPrefix("<user_instructions>") || t.hasPrefix("# AGENTS.md")
            || t.hasPrefix("<permissions") || t.hasPrefix("<turn_aborted>") || t.hasPrefix("<skill")
    }
}

// MARK: - Copilot CLI

/// `~/.copilot/session-state/<id>/events.jsonl`. Events from subagents carry an `agentId` and stay out of the chat.
struct CopilotParser: LineParser {
    private var lastHadTools = true
    private var askCall: String?

    mutating func feed(_ o: [String: Any], into b: TranscriptBuilder) {
        let d = o["data"] as? [String: Any] ?? [:]
        if d["agentId"] != nil || o["agentId"] != nil { return }
        let at = Time.parse(o["timestamp"]) ?? b.lastEventAt ?? Date.distantPast
        let id = o["id"] as? String ?? "cp-\(at.timeIntervalSince1970)"
        switch o["type"] as? String ?? "" {
        case "session.start", "session.resume":
            if let ctx = d["context"] as? [String: Any], let cwd = ctx["cwd"] as? String { b.meta.cwd = cwd }
            if let m = d["selectedModel"] as? String { b.meta.model = m }
        case "session.model_change":
            if let m = d["newModel"] as? String { b.meta.model = m }
        case "user.message":
            if let s = d["source"] as? String, !s.isEmpty, s != "user" { return }
            b.user(id: id, text: d["content"] as? String ?? "", at: at)
        case "assistant.message":
            if let m = d["model"] as? String { b.meta.model = m }
            let tools = (d["toolRequests"] as? [Any])?.count ?? 0
            lastHadTools = tools > 0
            b.agent(id: d["messageId"] as? String ?? id, text: d["content"] as? String ?? "", at: at, final: tools == 0)
        case "tool.execution_start":
            let name = d["toolName"] as? String ?? "tool"
            let args = d["arguments"] as? [String: Any] ?? [:]
            if let step = Steps.copilot(name, args) {
                b.step(callId: d["toolCallId"] as? String, step, at: at)
            }
            if name == "ask_user" {
                askCall = d["toolCallId"] as? String
                b.waiting = "Asked you a question"
            }
        case "tool.execution_complete":
            if let c = d["toolCallId"] as? String {
                b.result(callId: c, failed: (d["success"] as? Bool) == false, at: at)
                if c == askCall { askCall = nil; b.waiting = nil }
            }
        case "permission.requested":
            let req = d["permissionRequest"] as? [String: Any] ?? [:]
            b.waiting = Self.permission(req["kind"] as? String)
        case "permission.completed":
            b.waiting = nil
        case "assistant.turn_end":
            if !lastHadTools { b.turnEnd(at: at) }
        case "session.task_complete":
            b.turnEnd(at: at, final: d["summary"] as? String)
        case "abort":
            b.interrupted(at: at, text: "You stopped the agent")
        case "session.error":
            b.note(d["message"] as? String ?? "Copilot reported an error", at: at, error: true, id: id)
        default:
            break
        }
    }

    static func permission(_ kind: String?) -> String {
        switch kind {
        case "shell": "Needs permission to run a command"
        case "write": "Needs permission to edit a file"
        case "url": "Needs permission to open a URL"
        case "mcp": "Needs permission to use a tool"
        case "read": "Needs permission to read a file"
        default: "Needs your permission"
        }
    }
}
