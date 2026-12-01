import Foundation

/// Captions for tool calls: verb first, lower case, short enough for a typing indicator
/// ("Codex is running npm test…"). The shell classifier follows deskmates' (MIT, same author).
public enum Steps {
    /// One line for a run of steps: "Edited 3 files, ran 2 commands".
    public static func caption(_ steps: [Step]) -> String {
        let edits = Set(steps.filter { $0.kind == .edit }.compactMap { $0.path ?? $0.label })
        let runs = steps.filter { $0.kind == .run }.count
        let reads = steps.filter { $0.kind == .read || $0.kind == .search }.count
        let web = steps.filter { $0.kind == .web }.count
        let other = steps.count - steps.filter { [.edit, .run, .read, .search, .web].contains($0.kind) }.count
        var parts: [String] = []
        if !edits.isEmpty { parts.append(edits.count == 1 ? "Edited \((edits.first! as NSString).lastPathComponent)" : "Edited \(edits.count) files") }
        if runs > 0 { parts.append("ran \(runs) \(runs == 1 ? "command" : "commands")") }
        if reads > 0 { parts.append("read \(reads) \(reads == 1 ? "file" : "files")") }
        if web > 0 { parts.append("checked the web \(web == 1 ? "once" : "\(web) times")") }
        if other > 0 { parts.append("\(other) other \(other == 1 ? "step" : "steps")") }
        guard var s = parts.first else { return "Worked" }
        s = s.prefix(1).uppercased() + s.dropFirst()
        return ([s] + parts.dropFirst()).joined(separator: ", ")
    }

    static func base(_ path: String) -> String {
        let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
        let name = (trimmed as NSString).lastPathComponent
        return name.isEmpty ? trimmed : name
    }

    static func clip(_ s: String, _ n: Int) -> String {
        let one = s.split(whereSeparator: \.isNewline).first.map(String.init) ?? s
        let t = one.trimmingCharacters(in: .whitespaces)
        return t.count <= n ? t : String(t.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func host(_ url: String) -> String {
        URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? clip(url, 24)
    }

    public static func edit(_ path: String?, created: Bool = false) -> Step {
        guard let p = path, !p.isEmpty else { return Step(.edit, created ? "wrote a file" : "edited a file") }
        return Step(.edit, (created ? "wrote " : "edited ") + base(p), detail: p, path: p)
    }

    public static func read(_ path: String?) -> Step {
        guard let p = path, !p.isEmpty else { return Step(.read, "read a file") }
        return Step(.read, "read " + base(p), detail: p)
    }

    public static func search(_ pattern: String?) -> Step {
        guard let p = pattern?.trimmingCharacters(in: .whitespaces), !p.isEmpty else { return Step(.search, "searched the code") }
        return Step(.search, "searched for " + clip(p, 26), detail: p)
    }

    public static func web(_ url: String?) -> Step {
        guard let u = url, !u.isEmpty else { return Step(.web, "searched the web") }
        return Step(.web, "read " + host(u), detail: u)
    }

    public static func other(_ tool: String) -> Step {
        let name = tool.replacingOccurrences(of: "mcp__", with: "").replacingOccurrences(of: "__", with: " ").replacingOccurrences(of: "_", with: " ")
        return Step(.other, "used " + clip(name, 26), detail: tool)
    }

    // MARK: Shell

    private static let readers: Set<String> = ["cat", "head", "tail", "less", "more", "bat", "nl", "wc", "sed", "awk", "jq", "file", "stat", "diff", "open"]
    private static let searchers: Set<String> = ["rg", "grep", "egrep", "ag", "ack", "fd", "find", "ls", "tree", "which", "locate", "mdfind"]
    private static let prefixes: Set<String> = ["sudo", "time", "command", "exec", "nohup", "env", "caffeinate"]
    private static let skippable: Set<String> = ["cd", "pushd", "popd", "export", "source", ".", "set", "echo", "printf", "true", "sleep", "mkdir", "unset", "trap"]
    private static let managers: Set<String> = ["npm", "pnpm", "yarn", "bun", "npx", "bunx", "cargo", "go", "swift", "git", "gh", "make", "docker", "uv", "pip", "pip3", "python", "python3", "node", "deno", "xcodebuild", "brew", "vercel", "supabase", "pytest", "ruby", "bundle", "rails", "dotnet", "gradle", "mvn"]

    /// Splits a shell line on `&&`, `||`, `;`, `|` and newlines, ignoring quoted text.
    static func segments(_ command: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var quote: Character?
        let it = Array(command)
        var i = 0
        while i < it.count {
            let c = it[i]
            if let q = quote {
                cur.append(c)
                if c == q { quote = nil }
            } else if c == "'" || c == "\"" {
                quote = c
                cur.append(c)
            } else if c == "\n" || c == ";" || c == "|" || (c == "&" && i + 1 < it.count && it[i + 1] == "&") {
                out.append(cur)
                cur = ""
                if (c == "&" || c == "|") && i + 1 < it.count && it[i + 1] == c { i += 1 }
            } else {
                cur.append(c)
            }
            i += 1
        }
        out.append(cur)
        return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func words(_ segment: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var quote: Character?
        var has = false
        for c in segment {
            if let q = quote {
                if c == q { quote = nil } else { cur.append(c) }
            } else if c == "'" || c == "\"" {
                quote = c
                has = true
            } else if c == " " || c == "\t" {
                if has || !cur.isEmpty { out.append(cur) }
                cur = ""
                has = false
            } else {
                cur.append(c)
            }
        }
        if has || !cur.isEmpty { out.append(cur) }
        return out
    }

    public static func shell(_ command: String) -> Step {
        let full = command.trimmingCharacters(in: .whitespacesAndNewlines)
        var chosen: [String] = []
        for seg in segments(full) {
            var w = words(seg)
            while let f = w.first, f.contains("="), !f.hasPrefix("-"), !f.hasPrefix("=") { w.removeFirst() }
            while let f = w.first, prefixes.contains(f) { w.removeFirst() }
            guard let f = w.first else { continue }
            if skippable.contains(f) || f.hasPrefix("#") { continue }
            chosen = w
            break
        }
        guard let first = chosen.first else { return Step(.run, "ran a command", detail: full) }
        let program = base(first)
        let args = Array(chosen.dropFirst().prefix { !$0.hasPrefix("<") && !$0.hasPrefix(">") && !$0.contains("<<") && !$0.hasPrefix("2>") && !$0.hasPrefix("&>") })
        let operands = args.filter { !$0.hasPrefix("-") }

        if readers.contains(program) {
            if let file = operands.last(where: { $0.contains(".") || $0.contains("/") }) {
                return Step(.read, "read " + base(file), detail: full)
            }
            return Step(.read, "read a file", detail: full)
        }
        if ["rg", "grep", "egrep", "ag", "ack"].contains(program) {
            var s = search(operands.first)
            s.detail = full
            return s
        }
        if searchers.contains(program) { return Step(.search, "looked through files", detail: full) }
        if program == "curl" || program == "wget", let url = operands.first(where: { $0.hasPrefix("http") }) {
            return Step(.web, "fetched " + host(url), detail: full)
        }
        var shown = [program]
        if managers.contains(program) {
            for a in args {
                if a.hasPrefix("-") { continue }
                shown.append(a)
                if shown.count == 3 || !(a == "run" || a == "exec" || a == "-m" || a == "x") { break }
            }
        }
        return Step(.run, clip("ran " + shown.joined(separator: " "), 34), detail: full)
    }

    // MARK: Per provider

    public static func claude(_ name: String, _ input: [String: Any]) -> Step {
        let path = (input["file_path"] ?? input["notebook_path"] ?? input["path"]) as? String
        switch name {
        case "Edit", "MultiEdit", "NotebookEdit": return edit(path)
        case "Write": return edit(path, created: true)
        case "Read": return read(path)
        case "Bash", "BashOutput": return shell(input["command"] as? String ?? "")
        case "Grep": return search(input["pattern"] as? String)
        case "Glob": return Step(.search, "found " + clip(input["pattern"] as? String ?? "files", 26))
        case "WebFetch": return web(input["url"] as? String)
        case "WebSearch": return Step(.web, "searched the web for " + clip(input["query"] as? String ?? "", 22), detail: input["query"] as? String)
        case "Task", "Agent": return Step(.delegate, "asked a helper to " + clip((input["description"] as? String ?? "help").lowercased(), 24), detail: input["prompt"] as? String)
        case "TodoWrite", "TaskCreate", "TaskUpdate": return Step(.plan, "updated its plan")
        case "AskUserQuestion": return Step(.ask, "asked you a question")
        case "ExitPlanMode": return Step(.plan, "proposed a plan", detail: input["plan"] as? String)
        default: return other(name)
        }
    }

    public static func copilot(_ name: String, _ args: [String: Any]) -> Step? {
        let path = (args["path"] ?? args["file_path"]) as? String
        switch name {
        case "edit", "str_replace", "str_replace_editor", "apply_patch": return edit(path)
        case "create", "write": return edit(path, created: true)
        case "view", "read": return read(path)
        case "bash", "powershell", "shell": return shell(args["command"] as? String ?? "")
        case "write_bash", "read_bash", "stop_bash", "list_bash": return nil
        case "grep", "rg", "lexical_code_search", "semantic_code_search": return search((args["pattern"] ?? args["query"]) as? String)
        case "glob": return Step(.search, "found " + clip(args["pattern"] as? String ?? "files", 26))
        case "web_fetch", "fetch": return web(args["url"] as? String)
        case "web_search": return Step(.web, "searched the web", detail: args["query"] as? String)
        case "task", "read_agent", "write_agent": return name == "task" ? Step(.delegate, "asked a helper to " + clip((args["description"] as? String ?? "help").lowercased(), 24)) : nil
        case "ask_user": return Step(.ask, "asked you a question")
        case "report_intent", "sql", "store_memory", "vote_memory", "task_complete", "think", "update_todo", "skill", "fetch_copilot_cli_documentation", "tool_search_tool", "session_store_sql": return nil
        default: return other(name)
        }
    }

    public static func codexCommand(_ command: Any?) -> Step {
        if let arr = command as? [String] {
            // ["/bin/zsh", "-lc", "<script>"] carries the real command last.
            if arr.count >= 3, arr[1] == "-lc" || arr[1] == "-c" { return shell(arr[2]) }
            return shell(arr.joined(separator: " "))
        }
        return shell(command as? String ?? "")
    }
}
