import XCTest
import SQLite3
@testable import FlockCore

final class ParserTests: XCTestCase {
    func fixture(_ name: String) -> String {
        Bundle.module.url(forResource: "Fixtures/" + name, withExtension: nil)!.path
    }

    func parse(_ provider: Provider, _ name: String) -> TranscriptBuilder {
        let b = TranscriptBuilder()
        var p = AnyParser(provider)
        for o in JSONLTail(path: fixture(name)).read().objects { p.feed(o, into: b) }
        return b
    }

    func testClaudeTurnsFilesAndInterruptions() {
        let b = parse(.claude, "claude.jsonl")
        XCTAssertEqual(b.meta.title, "Cart rounding fix")
        XCTAssertEqual(b.meta.model, "claude-opus-5")
        XCTAssertEqual(b.meta.branch, "feat/cart")
        // The meta line and the task notification aren't prompts.
        XCTAssertEqual(b.turns.map(\.prompt), ["Fix the cart total rounding bug", "Also add a test for negative quantities"])
        let first = b.turns[0]
        XCTAssertEqual(first.outcome, .completed)
        XCTAssertEqual(first.files, ["/tmp/flock-fixture/shop/src/cart.ts"])
        XCTAssertEqual(first.commands, ["npm test -- cart"])
        XCTAssertTrue(first.final?.contains("round to the cent") ?? false)
        XCTAssertEqual(b.turns[1].outcome, .interrupted)
        XCTAssertEqual(b.turns[1].files, ["/tmp/flock-fixture/shop/src/cart.test.ts"])
        let work = b.items.first { $0.kind == .work }
        XCTAssertEqual(work?.steps.first?.failed, true, "the failing test run is marked")
        XCTAssertEqual(b.items.filter { $0.kind == .agent && $0.final }.count, 1)
    }

    func testHeadlessClaudeTurnEndsOnStopHookSummary() {
        let b = TranscriptBuilder()
        var p = AnyParser(.claude)
        let lines: [[String: Any]] = [
            ["type": "user", "timestamp": "2026-12-01T10:00:00.000Z", "uuid": "u1", "message": ["role": "user", "content": "Reply ok"]],
            ["type": "assistant", "timestamp": "2026-12-01T10:00:02.000Z", "uuid": "a1", "message": ["role": "assistant", "stop_reason": "end_turn", "content": [["type": "text", "text": "ok"]]]],
            ["type": "system", "subtype": "stop_hook_summary", "timestamp": "2026-12-01T10:00:03.000Z", "uuid": "s1"],
        ]
        for o in lines { p.feed(o, into: b) }
        XCTAssertEqual(b.turns.last?.outcome, .completed)
        XCTAssertEqual(b.turns.last?.final, "ok")
    }

    func testCodexItemsAndQuestionEnding() {
        let b = parse(.codex, "codex.jsonl")
        XCTAssertEqual(b.turns.count, 1, "injected environment context isn't a prompt")
        let t = b.turns[0]
        XCTAssertEqual(t.prompt, "Upgrade the payments SDK to v5")
        XCTAssertEqual(t.outcome, .completed)
        XCTAssertEqual(t.files, ["/tmp/flock-fixture/shop/package.json"])
        XCTAssertEqual(b.meta.tokens, 48210)
        XCTAssertEqual(b.meta.model, "gpt-6.1-sol")
        // The final answer appears once even though task_complete repeats it.
        XCTAssertEqual(b.items.filter { $0.kind == .agent && $0.text.hasPrefix("Upgraded") }.count, 1)
        XCTAssertNotNil(Extract.question(t.final ?? ""))
    }

    func testCopilotSkipsSubagentsAndAutopilotAndKeepsSummary() {
        let b = parse(.copilot, "copilot.jsonl")
        XCTAssertEqual(b.turns.map(\.prompt), ["Write release notes for 2.4"])
        XCTAssertFalse(b.items.contains { $0.text == "subagent chatter" })
        XCTAssertFalse(b.items.contains { $0.text == "continue" })
        XCTAssertNil(b.waiting, "the permission prompt was answered")
        XCTAssertEqual(b.turns[0].files, ["/tmp/flock-fixture/shop/RELEASE.md"])
        XCTAssertEqual(b.turns[0].final, "Wrote RELEASE.md for 2.4 with 14 entries across three sections.")
        XCTAssertEqual(b.items.last?.text, "Wrote RELEASE.md for 2.4 with 14 entries across three sections.")
        XCTAssertEqual(b.turns[0].outcome, .completed)
    }

    func testCopilotPermissionMakesItWait() {
        let b = TranscriptBuilder()
        var p = AnyParser(.copilot)
        p.feed(["type": "user.message", "id": "1", "timestamp": "2026-11-30T11:00:01.000Z", "data": ["content": "deploy"]], into: b)
        p.feed(["type": "permission.requested", "id": "2", "timestamp": "2026-11-30T11:00:02.000Z", "data": ["permissionRequest": ["kind": "shell"]]], into: b)
        XCTAssertEqual(b.waiting, "Needs permission to run a command")
    }
}

final class TailTests: XCTestCase {
    var dir: String!

    override func setUp() {
        dir = NSTemporaryDirectory() + "flock-tail-" + UUID().uuidString
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(atPath: dir) }

    func append(_ path: String, _ s: String) {
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        let h = FileHandle(forWritingAtPath: path)!
        h.seekToEndOfFile()
        h.write(Data(s.utf8))
        try? h.close()
    }

    func testCarriesPartialLinesAndSkipsNoise() {
        let p = dir + "/a.jsonl"
        append(p, "{\"n\":1}\n{\"type\":\"api-request\",\"x\":1}\n{\"n\":")
        let t = JSONLTail(path: p)
        XCTAssertEqual(t.read().objects.compactMap { $0["n"] as? Int }, [1])
        append(p, "2}\n")
        XCTAssertEqual(t.read().objects.compactMap { $0["n"] as? Int }, [2])
    }

    func testStartsMidwayOnALineBoundaryAndResetsOnTruncation() {
        let p = dir + "/b.jsonl"
        append(p, (1...50).map { "{\"n\":\($0),\"pad\":\"xxxxxxxxxxxxxxxxxxxx\"}\n" }.joined())
        let t = JSONLTail(path: p, window: 200)
        let first = t.read()
        XCTAssertTrue(t.startedMidway)
        XCTAssertEqual(first.objects.last?["n"] as? Int, 50)
        XCTAssertTrue(first.objects.count < 10)
        try? "{\"n\":99}\n".write(toFile: p, atomically: false, encoding: .utf8)
        let again = t.read()
        XCTAssertTrue(again.reset)
        XCTAssertEqual(again.objects.compactMap { $0["n"] as? Int }, [99])
    }
}

final class ReviewTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func thread(_ state: AgentState = .idle) -> AgentThread {
        var t = AgentThread(provider: .claude, sessionId: "s1", title: "Cart", cwd: "/tmp/shop", created: now.addingTimeInterval(-7200), updated: now)
        t.state = state
        return t
    }

    func turn(_ key: String, ended: TimeInterval, steps: Int, files: [String] = [], final: String?, outcome: Turn.Outcome = .completed) -> Turn {
        var t = Turn(key: key, prompt: "do " + key, started: now.addingTimeInterval(ended - 60))
        t.ended = now.addingTimeInterval(ended)
        t.steps = steps
        t.files = files
        t.final = final
        t.outcome = outcome
        return t
    }

    func testMergesASpanOfTurnsIntoOnePost() {
        let turns = [turn("a", ended: -600, steps: 3, files: ["/tmp/shop/a.ts"], final: "First."),
                     turn("b", ended: -300, steps: 2, files: ["/tmp/shop/a.ts", "/tmp/shop/b.ts"], final: "Fixed the totals. Tests pass.")]
        let r = Review.pending(thread: thread(), turns: turns, through: now.addingTimeInterval(-3600), now: now)
        let post = try! XCTUnwrap(r.post)
        XCTAssertEqual(post.id, "claude:s1|b")
        XCTAssertEqual(post.files, ["/tmp/shop/a.ts", "/tmp/shop/b.ts"])
        XCTAssertEqual(post.steps, 5)
        XCTAssertEqual(post.prompts, ["do a", "do b"])
        XCTAssertEqual(post.headline, "Fixed the totals.")
        XCTAssertEqual(post.kind, .finished)
        XCTAssertEqual(r.through, now.addingTimeInterval(-300))
        // Nothing new after the watermark moves.
        XCTAssertNil(Review.pending(thread: thread(), turns: turns, through: r.through!, now: now).post)
    }

    func testWaitsWhileWorkingAndForAutopilotToSettle() {
        let turns = [turn("a", ended: -5, steps: 1, final: "Done.")]
        XCTAssertNil(Review.pending(thread: thread(.working), turns: turns, through: .distantPast, now: now).post)
        let early = Review.pending(thread: thread(), turns: turns, through: .distantPast, now: now)
        XCTAssertNil(early.post)
        XCTAssertNil(early.through, "not settled yet, so the watermark stays")
    }

    func testChatsWithoutToolsAndInterruptionsDontPost() {
        let chat = [turn("a", ended: -300, steps: 0, final: "Hello!")]
        let r = Review.pending(thread: thread(), turns: chat, through: .distantPast, now: now)
        XCTAssertNil(r.post)
        XCTAssertNotNil(r.through, "skipped, but marked as considered")
        XCTAssertNotNil(Review.pending(thread: thread(), turns: chat, through: .distantPast, now: now, includeChats: true).post)
        let cut = [turn("b", ended: -300, steps: 4, final: nil, outcome: .interrupted)]
        XCTAssertNil(Review.pending(thread: thread(), turns: cut, through: .distantPast, now: now).post)
    }

    func testQuestionsAndFailuresAreLabelled() {
        let q = [turn("a", ended: -300, steps: 2, final: "Moved the call sites. Should I delete the shim?")]
        XCTAssertEqual(Review.pending(thread: thread(), turns: q, through: .distantPast, now: now).post?.kind, .question)
        let f = [turn("b", ended: -300, steps: 2, final: nil, outcome: .failed)]
        let post = Review.pending(thread: thread(), turns: f, through: .distantPast, now: now).post
        XCTAssertEqual(post?.kind, .failed)
        XCTAssertEqual(post?.headline, "The run stopped on an error.")
    }
}

final class StandupTests: XCTestCase {
    func testCompilesDoneNowAndBlockers() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let since = now.addingTimeInterval(-86400)
        var a = AgentThread(provider: .codex, sessionId: "a", title: "Payments", cwd: "/tmp/pay", created: since, updated: now)
        a.state = .idle
        var b = AgentThread(provider: .claude, sessionId: "b", title: "Docs", cwd: "/tmp/docs", created: since, updated: now)
        b.state = .needsYou
        b.waitingFor = "Needs your permission"
        var c = AgentThread(provider: .copilot, sessionId: "c", title: "Old", cwd: "/tmp/old", created: since, updated: since.addingTimeInterval(-10))
        c.state = .idle
        var t1 = Turn(key: "t1", prompt: "upgrade", started: now.addingTimeInterval(-500))
        t1.ended = now.addingTimeInterval(-400); t1.outcome = .completed; t1.steps = 4; t1.files = ["x"]
        t1.final = "Upgraded the SDK to 5.2. Two call sites changed."
        var old = Turn(key: "t0", prompt: "earlier", started: since.addingTimeInterval(-900))
        old.ended = since.addingTimeInterval(-800); old.outcome = .completed; old.steps = 2; old.final = "Earlier work."
        var yes = Turn(key: "t2", prompt: "ship it?", started: now.addingTimeInterval(-300))
        yes.ended = now.addingTimeInterval(-200); yes.outcome = .completed; yes.steps = 1; yes.final = "Yes."
        let post = Standup.compile(threads: [b, a, c], turns: [a.id: [old, t1, yes]], since: since, now: now)
        XCTAssertEqual(post.entries.count, 2, "an agent idle since before the last standup is left out")
        let pay = post.entries.first { $0.threadId == a.id }!
        XCTAssertEqual(pay.done, ["Upgraded the SDK to 5.2."], "a bare \"Yes.\" isn't work done")
        XCTAssertEqual(pay.files, 1)
        XCTAssertEqual(post.entries.first { $0.threadId == b.id }?.blocker, "Needs your permission")
        XCTAssertEqual(post.headline, "1 agent finished work, 1 needs you.")
    }

    func testScheduleSkipsWeekendsAndCatchesUp() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let s = StandupSchedule(enabled: true, hour: 9, minute: 30, days: [2, 3, 4, 5, 6])
        // Saturday 2026-11-28 12:00 → next is Monday 2026-11-30 09:30.
        let sat = cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 12))!
        let next = s.next(after: sat, calendar: cal)!
        XCTAssertEqual(cal.dateComponents([.month, .day, .hour, .minute], from: next), DateComponents(month: 11, day: 30, hour: 9, minute: 30))
        // Mac asleep through Monday's standup: due on wake, not again after it runs.
        let monNoon = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12))!
        let friday = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 9, minute: 31))!
        XCTAssertTrue(s.due(last: friday, now: monNoon, calendar: cal))
        XCTAssertFalse(s.due(last: monNoon, now: monNoon.addingTimeInterval(60), calendar: cal))
        XCTAssertFalse(StandupSchedule(enabled: false).due(last: nil, now: monNoon, calendar: cal))
    }
}

final class MarkdownTests: XCTestCase {
    func testBlocks() {
        let md = """
        ## Summary
        Fixed **two** bugs in `cart.ts`:

        - Rounding
          continues here
        - Tax order

        1. First
        2. Second

        ```swift
        let x = 1
        ```

        | File | Change |
        | --- | --- |
        | a.ts | fix |
        """
        let b = Markdown.blocks(md)
        XCTAssertEqual(b[0], .heading(2, "Summary"))
        XCTAssertEqual(b[1], .paragraph("Fixed **two** bugs in `cart.ts`:"))
        XCTAssertEqual(b[2], .bullets([ListItem(text: "Rounding continues here", depth: 0), ListItem(text: "Tax order", depth: 0)]))
        XCTAssertEqual(b[3], .numbered(start: 1, [ListItem(text: "First", depth: 0), ListItem(text: "Second", depth: 0)]))
        XCTAssertEqual(b[4], .code(lang: "swift", "let x = 1"))
        XCTAssertEqual(b[5], .table(header: ["File", "Change"], rows: [["a.ts", "fix"]]))
        XCTAssertEqual(Markdown.inline("See [the PR](https://x.y) and **this** `code`"), "See the PR and this code")
    }

    func testExtractSkipsFillerAndLabels() {
        XCTAssertEqual(Extract.headline("Done! Cart totals now round to the cent. Tests pass."), "Cart totals now round to the cent.")
        XCTAssertEqual(Extract.headline("**What changed**\n\nThe build is green again."), "The build is green again.")
        XCTAssertEqual(Extract.headline("I didn't publish it:\n\n- The upload stalled.\n- Retry later."), "I didn't publish it: The upload stalled.")
        XCTAssertEqual(Extract.headline("Use e.g. main.swift for this. Next."), "Use e.g. main.swift for this.")
        XCTAssertTrue(Extract.summary(String(repeating: "word ", count: 200) + ".").count <= 240)
        XCTAssertNil(Extract.question("All done."))
    }

    func testBriefNeverRepeatsTheHeadline() {
        let done = Extract.brief("Done! Rate limiting is in. Every key gets 60 a minute. Tests pass.")
        XCTAssertEqual(done.headline, "Rate limiting is in.")
        XCTAssertEqual(done.summary, "Every key gets 60 a minute. Tests pass.")
        let asking = Extract.brief("The grid is a server component now. The bundle dropped 65 kB. Should I move the filters too?")
        XCTAssertEqual(asking.headline, "Should I move the filters too?")
        XCTAssertEqual(asking.summary, "The grid is a server component now. The bundle dropped 65 kB.")
        XCTAssertEqual(Extract.brief("Fixed it.").summary, "")
    }
}

final class LauncherTests: XCTestCase {
    func testArgumentsPerProviderAndAutonomy() {
        let claude = Launcher.command(LaunchSpec(provider: .claude, cwd: "/p", prompt: "-fix it", autonomy: .edits, newSessionId: "u1"))
        XCTAssertEqual(claude.arguments, ["-p", "--output-format", "stream-json", "--verbose", "--session-id", "u1", "--permission-mode", "acceptEdits"])
        XCTAssertEqual(claude.stdin, "-fix it", "the prompt goes in on stdin so a leading dash isn't a flag")

        let codexNew = Launcher.command(LaunchSpec(provider: .codex, cwd: "/p", prompt: "go", model: "gpt-6.1-sol", autonomy: .readOnly))
        XCTAssertEqual(codexNew.arguments, ["exec", "--json", "--skip-git-repo-check", "-C", "/p", "-s", "read-only", "-m", "gpt-6.1-sol", "-"])
        let codexResume = Launcher.command(LaunchSpec(provider: .codex, cwd: "/p", prompt: "more", autonomy: .edits, resume: "t1"))
        XCTAssertEqual(codexResume.arguments, ["exec", "resume", "t1", "--json", "--skip-git-repo-check", "-c", "sandbox_mode=\"workspace-write\"", "-"])

        let copilot = Launcher.command(LaunchSpec(provider: .copilot, cwd: "/p", prompt: "-x", autonomy: .full, resume: "s9"))
        XCTAssertEqual(copilot.arguments, ["--prompt=-x", "--output-format", "json", "--no-ask-user", "--stream", "off", "--resume=s9", "--allow-all"])
        XCTAssertNil(copilot.stdin)
        let ro = Launcher.command(LaunchSpec(provider: .copilot, cwd: "/p", prompt: "x", autonomy: .readOnly))
        XCTAssertTrue(ro.arguments.contains("--deny-tool=write"))
        XCTAssertFalse(ro.arguments.contains("--allow-all"))
    }

    func testCodexSessionIdFromFirstLine() {
        XCTAssertEqual(Launcher.codexSessionId(fromLine: #"{"type":"thread.started","thread_id":"019a-1"}"#), "019a-1")
        XCTAssertNil(Launcher.codexSessionId(fromLine: #"{"type":"turn.started"}"#))
        XCTAssertNil(Launcher.codexSessionId(fromLine: "not json"))
    }
}

final class DiscoveryTests: XCTestCase {
    var home: String!

    override func setUp() {
        home = NSTemporaryDirectory() + "flock-home-" + UUID().uuidString
    }

    override func tearDown() { try? FileManager.default.removeItem(atPath: home) }

    func copy(_ name: String, to rel: String) {
        let dst = home + "/" + rel
        try? FileManager.default.createDirectory(atPath: (dst as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try! FileManager.default.copyItem(atPath: Bundle.module.url(forResource: "Fixtures/" + name, withExtension: nil)!.path, toPath: dst)
    }

    func testMonitorFindsAllThreeProviders() {
        copy("claude.jsonl", to: ".claude/projects/-tmp-shop/1c1d0000-0000-4000-8000-000000000001.jsonl")
        copy("codex.jsonl", to: ".codex/sessions/2026/11/30/rollout-2026-11-30T10-00-00-019a0000-0000-7000-8000-000000000001.jsonl")
        copy("copilot.jsonl", to: ".copilot/session-state/5c1d0000-0000-4000-8000-000000000003/events.jsonl")
        copy("workspace.yaml", to: ".copilot/session-state/5c1d0000-0000-4000-8000-000000000003/workspace.yaml")
        let m = Monitor(home: home, days: 7)
        let snap = m.poll()
        XCTAssertEqual(Set(snap.threads.map(\.provider)), [.claude, .codex, .copilot])
        let byProvider = Dictionary(uniqueKeysWithValues: snap.threads.map { ($0.provider, $0) })
        XCTAssertEqual(byProvider[.claude]?.title, "Cart rounding fix")
        XCTAssertEqual(byProvider[.codex]?.title, "Upgrade the payments SDK to v5")
        XCTAssertEqual(byProvider[.copilot]?.title, "Release notes 2.4")
        XCTAssertEqual(byProvider[.copilot]?.cwd, "/tmp/flock-fixture/shop")
        XCTAssertEqual(byProvider[.codex]?.tokens, 48210)
        XCTAssertTrue(snap.threads.allSatisfy { !$0.live && $0.state != .working }, "old logs with no process aren't live")
        XCTAssertEqual(snap.changed.count, 3)
        XCTAssertTrue(m.poll().changed.isEmpty, "a second poll with no writes reads nothing")
    }

    func testTitlesFromBlockScalarsCommandsAndPaths() throws {
        let ws = Discovery.yaml(text: "id: x\nname: |-\n  /build [File: Skill Receipts PRD.pdf; ref=file_1]\n\n  <t3_context version=\"1\">\ncwd: /tmp/a\n")
        XCTAssertEqual(ws["cwd"], "/tmp/a")
        XCTAssertEqual(ws["name"], "/build [File: Skill Receipts PRD.pdf; ref=file_1]\n\n<t3_context version=\"1\">")
        XCTAssertEqual(Monitor.cleanTitle(ws["name"]!), "/build Skill Receipts PRD.pdf")
        XCTAssertEqual(Monitor.cleanTitle(#"/build /Users/me/Downloads/PRD\ Kairo.pdf"#), "/build PRD Kairo.pdf")
        let orca = "You are working inside Orca, a dispatched worker.\n\n=== CLI ===\norca send\n\n=== TASK ===\nRun the /build skill on \"/Users/me/Downloads/Skill Receipts PRD.pdf\" (19 pages)."
        XCTAssertEqual(Monitor.taskBlock(orca).map(Monitor.cleanTitle), "Run the /build skill on \"Skill Receipts PRD.pdf\" (19 pages).")
        XCTAssertNil(Monitor.taskBlock("Fix the TASK === parser"))
        let head = FileManager.default.temporaryDirectory.appendingPathComponent("head-\(UUID().uuidString).jsonl")
        let event = try JSONSerialization.data(withJSONObject: ["type": "user.message", "data": ["content": orca + "\nMore."]])
        try (event + Data("\n".utf8)).write(to: head)
        XCTAssertEqual(Monitor.headTask(head.path), "Run the /build skill on \"/Users/me/Downloads/Skill Receipts PRD.pdf\" (19 pages).")
        XCTAssertEqual(Monitor.cleanTitle("[Orca: first run rules.]\n\n## First run"), "First run")
        XCTAssertTrue(Monitor.isBareCommand("/refine"))
        XCTAssertFalse(Monitor.isBareCommand("/build PRD.pdf"))
    }

    func testCompressedCodexThreadsComeFromTheHistoryDatabase() throws {
        let id = "019a0000-0000-7000-8000-0000000000aa"
        let rollout = home + "/.codex/sessions/2026/11/20/rollout-2026-11-20T10-00-00-\(id).jsonl"
        try FileManager.default.createDirectory(atPath: (rollout as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: rollout + ".zst", contents: Data([0x28, 0xB5, 0x2F, 0xFD]))
        let now = Int(Date().timeIntervalSince1970)
        exec(home + "/.codex/state_5.sqlite", """
        CREATE TABLE threads (id TEXT, rollout_path TEXT, created_at INTEGER, updated_at INTEGER, cwd TEXT, title TEXT, source TEXT, model TEXT, tokens_used INTEGER, archived INTEGER);
        INSERT INTO threads VALUES ('\(id)', '\(rollout)', \(now - 900), \(now - 600), '/tmp/site', 'Ship the site', 'vscode', 'gpt-6.1-sol', 900, 0);
        INSERT INTO threads VALUES ('child', '\(rollout)', \(now - 900), \(now - 600), '/tmp/site', 'sub', '{"subagent":{}}', 'gpt', 1, 0);
        """)
        exec(home + "/.codex/thread_history_1.sqlite", """
        CREATE TABLE thread_turns (thread_id TEXT, turn_id TEXT, rollout_ordinal INTEGER, status TEXT, error_json TEXT, started_at INTEGER, completed_at INTEGER);
        CREATE TABLE thread_items (thread_id TEXT, turn_id TEXT, item_id TEXT, rollout_ordinal INTEGER, created_at_ms INTEGER, completed_at_ms INTEGER, item_json TEXT, item_type TEXT);
        INSERT INTO thread_turns VALUES ('\(id)', 'T1', 1, 'completed', NULL, \(now - 900), \(now - 600));
        INSERT INTO thread_items VALUES ('\(id)', 'T1', 'i1', 1, \((now - 900) * 1000), NULL, '{"type":"userMessage","id":"i1","content":[{"type":"text","text":"Ship the site"}]}', 'userMessage');
        INSERT INTO thread_items VALUES ('\(id)', 'T1', 'i2', 2, \((now - 800) * 1000), NULL, '{"type":"fileChange","id":"i2","changes":[{"path":"/tmp/site/index.html","kind":{"type":"add"}}]}', 'fileChange');
        INSERT INTO thread_items VALUES ('\(id)', 'T1', 'i3', 3, \((now - 700) * 1000), NULL, '{"type":"agentMessage","id":"i3","text":"The site is live.","phase":"final_answer"}', 'agentMessage');
        """)
        let snap = Monitor(home: home, days: 7).poll()
        XCTAssertEqual(snap.threads.map(\.title), ["Ship the site"], "subagent threads are left to their parent")
        let view = try XCTUnwrap(snap.changed["codex:" + id])
        XCTAssertEqual(view.turns.first?.files, ["/tmp/site/index.html"])
        XCTAssertEqual(view.turns.first?.outcome, .completed)
        XCTAssertEqual(view.items.last?.text, "The site is live.")
    }

    func exec(_ path: String, _ sql: String) {
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &db), SQLITE_OK)
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        sqlite3_close(db)
    }

    func testStoreRoundTripsAndToleratesOldFiles() throws {
        let path = home + "/state.json"
        var s = StoreData()
        s.starred = ["claude:x"]
        s.settings.standup.hour = 8
        s.lastStandupAt = Date(timeIntervalSince1970: 1_800_000_000)
        try Store.save(s, to: path)
        let back = try XCTUnwrap(Store.load(from: path))
        XCTAssertEqual(back.starred, ["claude:x"])
        XCTAssertEqual(back.settings.standup.hour, 8)
        XCTAssertEqual(back.lastStandupAt, s.lastStandupAt)
        try #"{"version":1,"settings":{"days":3}}"#.write(toFile: path, atomically: true, encoding: .utf8)
        let old = try XCTUnwrap(Store.load(from: path))
        XCTAssertEqual(old.settings.days, 3)
        XCTAssertEqual(old.settings.standup.hour, 9)
        XCTAssertTrue(old.posts.isEmpty)
    }
}
