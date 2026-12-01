import Foundation

/// Codex compresses older rollouts to `.jsonl.zst`, which macOS can't decode without a third-party library.
/// Its app server keeps the same history in `thread_history_1.sqlite` (camelCase item types, one row per item),
/// so compressed threads are read from there instead.
enum CodexHistory {
    static func dbPath(home: String) -> String { home + "/.codex/thread_history_1.sqlite" }

    @discardableResult
    static func load(thread: String, db path: String, into b: TranscriptBuilder, limit: Int = 3000) -> Bool {
        guard let db = SQLiteReader(path: path) else { return false }
        guard let turns = db.rows("SELECT turn_id, status, error_json, started_at, completed_at, rollout_ordinal FROM thread_turns WHERE thread_id = ? ORDER BY rollout_ordinal", [thread]),
              let rows = db.rows("SELECT turn_id, item_id, created_at_ms, completed_at_ms, item_json FROM thread_items WHERE thread_id = ? AND item_type NOT IN ('reasoning', 'contextCompaction', 'sleep') ORDER BY rollout_ordinal DESC LIMIT ?", [thread, limit])
        else { return false }
        var byTurn: [String: [[String: Any]]] = [:]
        for r in rows.reversed() {
            guard let turn = r["turn_id"] as? String, let json = r["item_json"] as? String,
                  var o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else { continue }
            o["_at"] = r["completed_at_ms"] ?? r["created_at_ms"]
            byTurn[turn, default: []].append(o)
        }
        if rows.count >= limit { b.startsMidway = true }
        for t in turns {
            guard let id = t["turn_id"] as? String else { continue }
            let items = byTurn[id] ?? []
            if items.isEmpty, rows.count >= limit { continue }
            let started = Time.parse(t["started_at"]) ?? Date.distantPast
            for it in items { feed(it, b, fallback: started) }
            let end = Time.parse(t["completed_at"]) ?? b.lastEventAt ?? started
            switch t["status"] as? String ?? "" {
            case "completed":
                b.turnEnd(at: end)
            case "interrupted":
                b.interrupted(at: end, text: "Turn stopped")
            case "failed":
                let err = (t["error_json"] as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                b.note(err?["message"] as? String ?? "Codex reported an error", at: end, error: true, id: "cx-err-" + id)
            default:
                break
            }
        }
        return true
    }

    static func feed(_ it: [String: Any], _ b: TranscriptBuilder, fallback: Date) {
        let id = it["id"] as? String ?? UUID().uuidString
        let at = Time.parse(it["_at"]) ?? b.lastEventAt ?? fallback
        switch it["type"] as? String ?? "" {
        case "userMessage":
            let text = CodexParser.texts(it["content"])
            guard !text.isEmpty, !CodexParser.injected(text) else { return }
            b.user(id: id, text: text, at: at)
        case "agentMessage":
            b.agent(id: id, text: it["text"] as? String ?? "", at: at, final: (it["phase"] as? String) == "final_answer")
        case "commandExecution":
            b.step(callId: id, Steps.codexCommand(it["command"]), at: at)
            let code = it["exitCode"] as? Int
            if (it["status"] as? String) == "failed" || (code != nil && code != 0) { b.result(callId: id, failed: true) }
        case "fileChange":
            for (n, c) in ((it["changes"] as? [[String: Any]]) ?? []).enumerated() {
                let kind = (c["kind"] as? [String: Any])?["type"] as? String
                b.step(callId: "\(id)#\(n)", Steps.edit(c["path"] as? String, created: kind == "add"), at: at)
            }
        case "mcpToolCall":
            let server = it["server"] as? String ?? ""
            let tool = it["tool"] as? String ?? "tool"
            let title = (it["arguments"] as? [String: Any])?["title"] as? String
            b.step(callId: id, title.map { Step(.other, Steps.clip($0.prefix(1).lowercased() + $0.dropFirst(), 60)) } ?? Steps.other(server.isEmpty ? tool : "\(server) \(tool)"), at: at)
            if (it["status"] as? String) == "failed" { b.result(callId: id, failed: true) }
        case "webSearch":
            b.step(callId: id, Step(.web, "searched the web", detail: it["query"] as? String), at: at)
        case "imageView":
            let path = it["path"] as? String ?? ""
            b.step(callId: id, Step(.read, "looked at " + Steps.base(path), detail: path), at: at)
        case "imageGeneration":
            b.step(callId: id, Step(.other, "generated an image"), at: at)
        case "subAgentActivity":
            if (it["kind"] as? String) == "started" {
                b.step(callId: id, Step(.delegate, "started a helper agent", detail: it["agentPath"] as? String), at: at)
            }
        default:
            break
        }
    }
}
