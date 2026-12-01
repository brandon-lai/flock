import XCTest
@testable import FlockCore

final class SearchTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let root = "/Users/nobody/Dev/flock"

    func thread(_ id: String, _ title: String, provider: Provider = .claude, cwd: String? = nil, state: AgentState = .idle,
                hoursAgo: Double = 1) -> AgentThread {
        let updated = now.addingTimeInterval(-hoursAgo * 3600)
        var t = AgentThread(provider: provider, sessionId: id, title: title, cwd: cwd ?? root, created: updated.addingTimeInterval(-600), updated: updated)
        t.state = state
        return t
    }

    func item(_ id: String, _ kind: ChatItem.Kind, _ text: String, turn: String? = nil, final: Bool = false, steps: [Step] = []) -> ChatItem {
        ChatItem(id: id, kind: kind, at: now.addingTimeInterval(-3600), text: text, steps: steps, final: final, turn: turn)
    }

    func doc(_ t: AgentThread, name: String? = nil, _ items: [ChatItem], turns: [Turn] = []) -> SearchDoc {
        SearchDoc(thread: t, name: name ?? t.title, items: items, turns: turns)
    }

    func turn(_ key: String, _ prompt: String, files: [String] = [], commands: [String] = []) -> Turn {
        var t = Turn(key: key, prompt: prompt, started: now.addingTimeInterval(-3600))
        t.files = files
        t.commands = commands
        return t
    }

    func index(_ docs: [SearchDoc]) -> SearchIndex {
        let idx = SearchIndex()
        idx.semantic = false
        for d in docs { idx.update(d) }
        return idx
    }

    func highlighted(_ text: String, _ ranges: [[Int]]) -> [String] {
        let ns = text as NSString
        return ranges.map { ns.substring(with: NSRange(location: $0[0], length: $0[1])) }
    }

    func testParseFiltersAndPhrases() {
        let q = SearchQuery.parse("Fix the “Cart Total” in:Flock from:cc is:waiting has:files has:cmd from:co")
        XCTAssertEqual(q.terms, ["fix", "the", "cart total"])
        XCTAssertEqual(q.phrases, ["cart total"])
        XCTAssertEqual(q.project, "flock")
        XCTAssertEqual(q.provider, .claude, "the ambiguous from:co doesn't clear it")
        XCTAssertEqual(q.state, .needsYou)
        XCTAssertEqual(q.has, ["files", "commands"])

        let r = SearchQuery.parse(#"in:"My Äpp" from:gh is:work KeychainMigration.swift"#)
        XCTAssertEqual(r.project, "my app")
        XCTAssertEqual(r.provider, .copilot)
        XCTAssertEqual(r.state, .working)
        XCTAssertEqual(r.terms, ["keychainmigration", "swift"])
        XCTAssertTrue(SearchQuery.parse("   ").isEmpty)
        XCTAssertFalse(SearchQuery.parse("is:idle").isEmpty)
    }

    func testExactBeatsPrefixBeatsTypo() {
        let idx = index([
            doc(thread("a", "Task one"), [item("u", .user, "Move the token into the keychain")]),
            doc(thread("b", "Task two"), [item("u", .user, "Audit all keychains today")]),
            doc(thread("c", "Task three"), [item("u", .user, "Fix the keychian typo")]),
            doc(thread("d", "Task four"), [item("u", .user, "Nothing to see")]),
        ])
        let prompts = { (q: String) in idx.search(q, now: self.now).filter { $0.kind == .prompt }.compactMap(\.threadId) }
        XCTAssertEqual(prompts("keychain"), ["claude:a", "claude:b", "claude:c"])
        XCTAssertEqual(Set(prompts("keych")), ["claude:a", "claude:b", "claude:c"], "prefixes match while typing")
        XCTAssertEqual(prompts("keychian").first, "claude:c", "the exact token first")
        XCTAssertTrue(prompts("keychian").contains("claude:a"), "a transposition is one typo")
        XCTAssertTrue(prompts("kez").isEmpty, "no typo tolerance under four letters")
    }

    func testCamelCasePathPartsAndCompounds() {
        let file = root + "/Sources/FlockCore/KeychainMigration.swift"
        let idx = index([doc(thread("a", "Storage"), [item("m", .agent, "Renamed the keychain_migration flag", turn: "t1")],
                             turns: [turn("t1", "Move secrets", files: [file])])])
        let files = idx.search("migration", now: now).filter { $0.kind == .file }
        XCTAssertEqual(files.map(\.title), ["Sources/FlockCore/KeychainMigration.swift"])
        XCTAssertEqual(highlighted(files[0].title, files[0].titleRanges), ["Migration"])
        XCTAssertEqual(files[0].turnKey, "t1")

        let joined = idx.search("keychainmigration", now: now)
        XCTAssertTrue(joined.contains { $0.kind == .file })
        let message = joined.first { $0.kind == .message }
        XCTAssertEqual(message.map { highlighted($0.snippet, $0.ranges) }, ["keychain_migration"])
        XCTAssertTrue(idx.search("flockcore", now: now).contains { $0.kind == .file })
    }

    func testEveryTermMatchesOneHitPerTurnAndPhrases() {
        let chatty = (0..<6).map { item("d\($0)", .agent, "Starting deploy number \($0)", turn: "t\($0)") }
        let idx = index([
            doc(thread("a", "Shop"), [
                item("u1", .user, "Fix the cart rounding bug", turn: "t1"),
                item("a1", .agent, "Fixed: the cart rounding now uses cents", turn: "t1", final: true),
                item("u2", .user, "Now fix a total cart layout", turn: "t2"),
            ]),
            doc(thread("b", "Releases"), chatty),
        ])
        let both = idx.search("cart rounding", now: now).filter { $0.kind == .message || $0.kind == .prompt }
        XCTAssertEqual(both.map(\.itemId), ["u1"], "one hit for the turn, and only the turn with both words")
        XCTAssertTrue(idx.search("cart zebra", now: now).isEmpty)
        let phrase = idx.search(#""cart rounding""#, now: now).filter { $0.kind == .prompt || $0.kind == .message }
        XCTAssertEqual(phrase.map(\.itemId), ["u1"])
        XCTAssertTrue(idx.search(#""rounding cart""#, now: now).filter { $0.kind == .prompt || $0.kind == .message }.isEmpty)
        let prose = idx.search(#""fix a total ca""#, now: now).filter { $0.kind == .prompt }
        XCTAssertEqual(prose.map(\.itemId), ["u2"], "single letters and a cut-short last word")
        XCTAssertEqual(prose.first.map { highlighted($0.snippet, $0.ranges) }, ["fix", "a", "total", "cart"])
        XCTAssertEqual(idx.search("deploy", now: now).filter { $0.kind == .message }.count, 3, "one chatty thread can't flood")
    }

    func testNameOutranksDeepMention() {
        var filler = (0..<300).map { item("f\($0)", .agent, "Working through the auth refactor, step \($0) of many") }
        filler[250].text = "Also noticed the keychain is read twice on launch"
        let idx = index([
            doc(thread("a", "Session one", hoursAgo: 24 * 30), name: "Keychain cleanup", []),
            doc(thread("b", "Refactor auth", hoursAgo: 0), filler),
        ])
        let hits = idx.search("keychain", now: now)
        XCTAssertEqual(hits.first?.kind, .agent)
        XCTAssertEqual(hits.first?.threadId, "claude:a")
        XCTAssertEqual(hits.first.map { highlighted($0.title, $0.titleRanges) }, ["Keychain"])
        XCTAssertTrue(hits.contains { $0.kind == .message && $0.threadId == "claude:b" && $0.itemId == "f250" })
    }

    func testFilters() {
        let shop = "/Users/nobody/Dev/shop"
        let idx = index([
            doc(thread("a", "One", provider: .claude, state: .working), [item("m", .agent, "deploy the build", turn: "t")],
                turns: [turn("t", "ship it", files: [root + "/a.swift"])]),
            doc(thread("b", "Two", provider: .codex, cwd: shop, state: .needsYou), [item("m", .agent, "deploy the build")]),
            doc(thread("c", "Three", provider: .copilot, state: .idle), [item("m", .agent, "deploy the build")]),
        ])
        let threads = { (q: String) in Set(idx.search(q, now: self.now).compactMap(\.threadId)) }
        XCTAssertEqual(threads("deploy"), ["claude:a", "codex:b", "copilot:c"])
        XCTAssertEqual(threads("deploy from:codex"), ["codex:b"])
        XCTAssertEqual(threads("deploy is:working"), ["claude:a"])
        XCTAssertEqual(threads("deploy in:sho"), ["codex:b"])
        XCTAssertEqual(threads("deploy has:files"), ["claude:a"])
        let waiting = idx.search("is:needs", now: now)
        XCTAssertEqual(waiting.map(\.id), ["agent:codex:b"])
    }

    func testFilesAndCommandsAreDedupedWithRelativeTitles() {
        let file = root + "/src/cart.ts"
        let idx = index([
            doc(thread("a", "One"), [], turns: [turn("t1", "Fix rounding", files: [file], commands: ["npm test -- cart"])]),
            doc(thread("b", "Two"), [], turns: [turn("t1", "Add tests", files: [file], commands: ["npm test -- cart"])]),
        ])
        let hits = idx.search("cart", now: now)
        XCTAssertEqual(hits.filter { $0.kind == .file }.map(\.title), ["src/cart.ts"])
        let commands = hits.filter { $0.kind == .command }
        XCTAssertEqual(commands.map(\.title), ["npm test -- cart"])
        XCTAssertEqual(highlighted(commands[0].title, commands[0].titleRanges), ["cart"])
        XCTAssertEqual(Set(hits.map(\.id)).count, hits.count, "ids are unique")
    }

    func testHighlightRangesAreUTF16() {
        let text = "🎉🎉 Café déjà vu: the **keychain** is fixed 👍🏽 for naïve users"
        let long = String(repeating: "👩‍👩‍👧 emoji ", count: 120) + "then the keychain broke " + String(repeating: "and more 🎉 ", count: 60)
        let idx = index([doc(thread("a", "Notes"), [item("m", .agent, text), item("n", .user, long)])])
        let message = idx.search("keychain", now: now).first { $0.kind == .message }!
        XCTAssertEqual(highlighted(message.snippet, message.ranges), ["keychain"])
        XCTAssertFalse(message.snippet.contains("**"), "Markdown is stripped")
        let accent = idx.search("cafe naive", now: now).first { $0.kind == .message }!
        XCTAssertEqual(highlighted(accent.snippet, accent.ranges), ["Café", "naïve"])

        let prompt = idx.search("keychain", now: now).first { $0.kind == .prompt }!
        XCTAssertTrue(prompt.snippet.hasPrefix("…") && prompt.snippet.hasSuffix("…"))
        XCTAssertLessThanOrEqual(prompt.snippet.count, 184)
        XCTAssertEqual(highlighted(prompt.snippet, prompt.ranges), ["keychain"])
    }

    func testIncrementalUpdateAndRemove() {
        let t = thread("a", "Plans")
        let idx = index([doc(t, [item("m", .agent, "the alpha plan")]), doc(thread("b", "Other"), [item("m", .agent, "the alpha draft")])])
        XCTAssertEqual(idx.search("alpha", now: now).filter { $0.kind == .message }.count, 2)

        idx.update(doc(t, [item("m", .agent, "the bravo plan, revised")]))
        idx.update(doc(t, [item("m", .agent, "the bravo plan, revised")]))
        XCTAssertEqual(idx.search("alpha", now: now).compactMap(\.threadId), ["claude:b", "claude:b"])
        XCTAssertEqual(idx.search("bravo", now: now).filter { $0.kind == .message }.map(\.threadId), ["claude:a"])

        idx.update(doc(t, name: "Roadmap", [item("m", .agent, "the bravo plan, revised")]))
        XCTAssertEqual(idx.search("roadmap", now: now).first?.id, "agent:claude:a")

        idx.remove(threadId: "claude:b")
        XCTAssertEqual(idx.count, 1)
        XCTAssertTrue(idx.search("alpha", now: now).isEmpty)
        XCTAssertTrue(idx.search("draft", now: now).isEmpty)
    }

    func testTwoLetterPrefixesOnlyReachNames() {
        let idx = index([
            doc(thread("a", "Kanban board"), [item("m", .agent, "Moved the kangaroo sprite", turn: "t")],
                turns: [turn("t", "art", files: [root + "/Kanji.swift"])]),
            doc(thread("b", "Other"), [item("m", .agent, "ka is the Egyptian soul; kangaroo too")]),
        ])
        let hits = idx.search("ka", now: now)
        XCTAssertEqual(Set(hits.map(\.id)), ["agent:claude:a", "file:\(root)/Kanji.swift", "agent:claude:b", "message:claude:b:m"],
                       "the exact word reaches messages; prefixes of it only names and paths")
        XCTAssertTrue(idx.search("kan", now: now).contains { $0.id == "message:claude:a:m" })
    }

    func testEmptyQueryAndFiltersAlone() {
        let idx = index([
            doc(thread("old", "Older", state: .working, hoursAgo: 5), []),
            doc(thread("new", "Newer", state: .working, hoursAgo: 1), []),
            doc(thread("idle", "Idle", state: .idle), []),
        ])
        XCTAssertTrue(idx.search("", now: now).isEmpty)
        XCTAssertTrue(idx.search("  ", now: now).isEmpty)
        XCTAssertEqual(idx.search("is:working", now: now).map(\.id), ["agent:claude:new", "agent:claude:old"])
    }

    func testProjectHitsUseCustomNames() {
        let idx = index([doc(thread("a", "Checkout"), [item("m", .agent, "deploy the payments service")])])
        idx.setProjectNames([root: "Payments"])
        let hits = idx.search("payments", now: now)
        XCTAssertEqual(hits.first?.kind, .project)
        XCTAssertEqual(hits.first?.title, "Payments")
        XCTAssertEqual(hits.first?.projectPath, root)
        XCTAssertEqual(idx.search("deploy in:pay", now: now).compactMap(\.threadId).first, "claude:a")
        XCTAssertTrue(idx.search("deploy in:shop", now: now).isEmpty)
    }

    func testIndexesAndAnswersQuicklyAtScale() {
        // 200 threads × 400 items. FLOCK_SEARCH_PERF_BYTES raises the text per item (default ~300 bytes keeps debug runs short).
        let bytes = Int(ProcessInfo.processInfo.environment["FLOCK_SEARCH_PERF_BYTES"] ?? "") ?? 300
        var rng: UInt64 = 42
        func next(_ n: Int) -> Int {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return Int((rng >> 33) % UInt64(n))
        }
        let syllables = ["ka", "lo", "mi", "ne", "ra", "to", "su", "vi", "de", "po", "gu", "she", "tra", "bel", "con", "dor"]
        var vocab = (0..<6000).map { _ in (0..<(2 + next(3))).map { _ in syllables[next(syllables.count)] }.joined() }
        vocab += ["the", "and", "build", "deploy", "cart", "total", "payment", "flow", "keychain", "migration", "KeychainMigration.swift",
                  "npm", "test", "swift", "fix", "rounding", "Sources/FlockCore/Search.swift", "refactor", "auth", "token"]
        var docs: [SearchDoc] = []
        for t in 0..<200 {
            var th = thread("s\(t)", vocab[next(vocab.count)] + " " + vocab[next(vocab.count)], state: t % 7 == 0 ? .working : .idle, hoursAgo: Double(t))
            th.branch = "feat/" + vocab[next(vocab.count)]
            var items: [ChatItem] = []
            var turns: [Turn] = []
            for i in 0..<400 {
                var words: [String] = []
                var len = 0
                while len < bytes {
                    let w = vocab[next(vocab.count)]
                    words.append(w)
                    len += w.utf8.count + 1
                }
                if i % 97 == 0 { words.insert(contentsOf: ["the", "payment", "flow", "broke"], at: words.count / 2) }
                let key = "t\(i / 10)"
                let kind: ChatItem.Kind = i % 10 == 0 ? .user : i % 10 == 5 ? .work : .agent
                let steps = kind == .work ? [Steps.edit(root + "/src/\(vocab[next(vocab.count)]).swift"), Steps.shell("npm test -- " + vocab[next(vocab.count)])] : []
                items.append(ChatItem(id: "i\(i)", kind: kind, at: th.updated.addingTimeInterval(Double(i - 400)), text: words.joined(separator: " "),
                                      steps: steps, final: i % 10 == 9, turn: key))
                if i % 10 == 0 { turns.append(turn(key, words.prefix(8).joined(separator: " "))) }
            }
            docs.append(SearchDoc(thread: th, name: th.title, items: items, turns: turns))
        }

        let idx = SearchIndex()
        let start = Date()
        for d in docs { idx.update(d) }
        let indexing = Date().timeIntervalSince(start)
        let again = Date()
        for d in docs.prefix(50) { idx.update(d) }
        let reupdate = Date().timeIntervalSince(again) / 50

        #if DEBUG
        let bound = 0.15
        #else
        let bound = 0.05
        #endif
        var report = [String(format: "indexed 80k items (~%d B each) in %.2fs; unchanged update %.2fms", bytes, indexing, reupdate * 1000)]
        let queries = ["keychain", "keych", "migraton", "cart total", "deploy the build", "ka", "con", "is:working deploy",
                       "\"payment flow\"", "\"the payment fl\"", "fix the rounding in cart total"]
        for q in queries {
            var best = Double.infinity
            var count = 0
            for _ in 0..<3 {
                let s = Date()
                count = idx.search(q, now: now).count
                best = min(best, Date().timeIntervalSince(s))
            }
            report.append(String(format: "%@ → %d hits in %.1fms", q, count, best * 1000))
            XCTAssertLessThan(best, bound, q)
            XCTAssertGreaterThan(count, 0, q)
        }
        idx.semantic = false
        let s = Date()
        _ = idx.search("deploy the build", now: now)
        report.append(String(format: "without semantic re-rank: %.1fms", Date().timeIntervalSince(s) * 1000))
        print(report.joined(separator: "\n"))
    }
}
