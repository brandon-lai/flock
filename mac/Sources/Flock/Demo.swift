import FlockCore
import Foundation

/// Deterministic sample data for `--demo` and `--snapshot`: five projects, all three agents, every state.
/// Posts and standups go through the real `Review.pending` and `Standup.compile`, so they read exactly as live ones do.
@MainActor
enum Demo {
    struct Spec {
        var provider: Provider
        var session: String
        var title: String
        var project: String
        var branch: String?
        var model: String?
        var state: AgentState = .idle
        var live = false
        var host: FlockCore.Host = .none
        var activity: String?
        var waitingFor: String?
        var startedAgo: Double
        var items: [Line]
        var turns: [Work]
        var cwd: String? = nil
    }

    typealias Line = (Double, ChatItem.Kind, String, [Step])
    typealias Work = (prompt: String, started: Double, ended: Double?, final: String?, files: [String], commands: [String], steps: Int, outcome: Turn.Outcome)

    static func line(_ m: Double, _ k: ChatItem.Kind, _ text: String, _ steps: [Step] = []) -> Line { (m, k, text, steps) }
    static func work(_ m: Double, _ steps: [Step]) -> Line { (m, .work, "", steps) }
    static func turn(_ prompt: String, _ started: Double, _ ended: Double?, _ final: String?, _ files: [String], _ commands: [String],
                     _ steps: Int, _ outcome: Turn.Outcome) -> Work {
        (prompt, started, ended, final, files, commands, steps, outcome)
    }

    static let root = NSHomeDirectory() + "/Code"

    static func install(into model: AppModel) {
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 / 60).rounded(.down) * 60)
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

        var threads: [AgentThread] = []
        var views: [String: TranscriptView] = [:]
        var allTurns: [String: [Turn]] = [:]

        for s in specs {
            let cwd = s.cwd ?? root + "/" + s.project
            var t = AgentThread(provider: s.provider, sessionId: s.session, title: s.title, cwd: cwd,
                                created: ago(s.startedAgo), updated: ago(s.items.last?.0 ?? s.startedAgo))
            t.branch = s.branch
            t.model = s.model
            t.state = s.state
            t.live = s.live
            t.host = s.host
            t.activity = s.activity
            t.waitingFor = s.waitingFor
            t.tokens = 18_000 + s.items.count * 6_400
            t.transcript = cwd + "/.session.jsonl"
            if s.state == .working { t.updated = ago(1) }
            // Like a real transcript: each prompt opens a turn, and the turn's last answer is its final once it ended.
            var turnIndex = 0
            var seenUser = false
            let items = s.items.enumerated().map { i, it -> ChatItem in
                if it.1 == .user { if seenUser { turnIndex += 1 }; seenUser = true }
                let ended = turnIndex < s.turns.count && s.turns[turnIndex].ended != nil
                let lastOfTurn = i == s.items.count - 1 || s.items[i + 1].1 == .user
                return ChatItem(id: "\(s.session)-\(i)", kind: it.1, at: ago(it.0), text: it.2, steps: it.3,
                                final: it.1 == .agent && lastOfTurn && ended, turn: "\(s.session)-t\(turnIndex)")
            }
            t.preview = items.last.map { ($0.kind == .user ? "You: " : "") + ($0.kind == .work ? Steps.caption($0.steps) : Monitor.cleanTitle($0.text)) } ?? ""
            let turns: [Turn] = s.turns.enumerated().map { i, d in
                var turn = Turn(key: "\(s.session)-t\(i)", prompt: d.prompt, started: ago(d.started))
                turn.ended = d.ended.map(ago)
                turn.final = d.final
                turn.files = d.files.map { cwd + "/" + $0 }
                turn.commands = d.commands
                turn.steps = d.steps
                turn.outcome = d.outcome
                return turn
            }
            views[t.id] = TranscriptView(items: items, turns: turns, startsMidway: false, recap: nil)
            allTurns[t.id] = turns
            threads.append(t)
        }
        threads.sort { $0.updated > $1.updated }

        var data = StoreData()
        data.installedAt = ago(60 * 24 * 3)
        for t in threads {
            let (post, _) = Review.pending(thread: t, turns: allTurns[t.id] ?? [], through: .distantPast,
                                           now: (allTurns[t.id]?.compactMap(\.ended).max() ?? now).addingTimeInterval(25))
            if var post { post.postedAt = post.ended.addingTimeInterval(25); data.posts.append(post) }
        }
        data.posts.sort { $0.postedAt < $1.postedAt }

        func edit(_ session: String, _ change: (inout ReviewPost) -> Void) {
            if let i = data.posts.firstIndex(where: { $0.threadId.hasSuffix(session) }) { change(&data.posts[i]) }
        }
        edit("d0c5-mig") { $0.status = .approved }
        edit("5f0e-dark") { $0.status = .approved }
        edit("1ed9-kc") { p in
            p.replies = [
                Reply(at: p.postedAt.addingTimeInterval(9 * 60),
                      text: "Good. Existing installs still have items saved with the old accessibility class though, so they'll keep crashing. Can you migrate them?",
                      fromAgent: false),
                Reply(at: p.postedAt.addingTimeInterval(23 * 60),
                      text: "Done. `KeychainMigration.run()` re-saves existing items with `kSecAttrAccessibleAfterFirstUnlock` on the first launch after the update. A version flag makes sure it runs once.\n\nAdded `KeychainMigrationTests`, which seeds an item with the old class and checks it moves. All 212 tests pass.",
                      fromAgent: true, files: [root + "/ledger-ios/Ledger/Keychain/KeychainMigration.swift", root + "/ledger-ios/LedgerTests/KeychainMigrationTests.swift"]),
            ]
            p.files += [root + "/ledger-ios/Ledger/Keychain/KeychainMigration.swift", root + "/ledger-ios/LedgerTests/KeychainMigrationTests.swift"]
        }

        let yesterday = Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: now.addingTimeInterval(-86400)) ?? ago(60 * 24)
        var today = Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: now) ?? ago(120)
        if today > now { today = ago(5) }
        // Shepherd reports on the others; it never appears in a standup itself, as in AppModel.postStandup.
        let reporting = threads.filter { !$0.id.hasSuffix("-shepherd") }
        data.standups = [
            Standup.compile(threads: reporting, turns: allTurns, since: yesterday.addingTimeInterval(-86400), now: yesterday),
            Standup.compile(threads: reporting, turns: allTurns, since: yesterday, now: today),
        ]
        data.lastStandupAt = today

        let first = threads.first { $0.title.hasPrefix("Add rate limiting") }!
        data.starred = [first.id]
        for t in threads where t.state == .idle { data.read[t.id] = now }
        data.read["#standup"] = now
        data.read["#review"] = ago(50)
        data.settings.standup = StandupSchedule(enabled: true, hour: 9, minute: 30, days: [2, 3, 4, 5, 6])
        data.managed[first.id] = ManagedAgent(threadId: first.id, provider: .claude, cwd: first.cwd, autonomy: .edits, model: nil,
                                              created: first.created, placeholder: first.id, firstPrompt: "")

        for t in threads where t.host == .flock && t.state == .working {
            data.managed[t.id] = ManagedAgent(threadId: t.id, provider: t.provider, cwd: t.cwd, autonomy: .edits, model: t.model,
                                              created: t.created, placeholder: t.id, firstPrompt: "")
            model.active[t.id] = Runs.Run(id: t.id, threadId: t.id, provider: t.provider, pid: 0, started: t.updated, log: "")
        }

        // v2: Shepherd, names, a queued follow-up, an agent Shepherd started, and a terminal Flock can type into.
        func find(_ suffix: String) -> AgentThread? { threads.first { $0.sessionId.hasSuffix(suffix) } }
        if let boss = find("shepherd") {
            data.boss.threadId = boss.id
            data.managed[boss.id] = ManagedAgent(threadId: boss.id, provider: .claude, cwd: boss.cwd, autonomy: .full, model: nil,
                                                 created: boss.created, placeholder: boss.id, firstPrompt: "")
            data.managed[boss.id]?.by = "boss"
            data.read[boss.id] = ago(30)
            data.boss.lastHeartbeat = ago(35)
        }
        if let links = find("links-net") {
            data.managed[links.id] = ManagedAgent(threadId: links.id, provider: .copilot, cwd: links.cwd, autonomy: .full, model: nil,
                                                  created: links.created, placeholder: links.id, firstPrompt: "")
            data.managed[links.id]?.by = "boss"
            data.names[links.id] = "Link checker"
            model.active[links.id] = Runs.Run(id: links.id, threadId: links.id, provider: .copilot, pid: 0, started: links.updated, log: "")
        }
        if let kc = find("1ed9-kc") { data.names[kc.id] = "Keychain crash" }
        if let flaky = find("flaky") { data.queued[flaky.id] = ["When the suite is green, also run it with -race."] }
        if let tf = find("-tf") {
            model.terminals[tf.id] = AppModel.TerminalSlot(pid: 0, target: TerminalTarget(app: .iterm, tty: "/dev/ttys004", canType: true, label: "iTerm2"))
        }
        if let pk = find("passkeys") { data.read[pk.id] = ago(60) }

        model.data = data
        model.threads = threads
        model.views = views
        model.loaded = true
    }

    // MARK: The cast

    static let rateLimitFinal = """
    Rate limiting is in. Every request with an API key now goes through a token bucket in Redis, so the limit holds across all three replicas instead of letting each key through three times.

    **What changed**
    - `internal/http/ratelimit.go`: the middleware. Returns `429` with `Retry-After` and `X-RateLimit-Remaining`.
    - `internal/plans/limits.go`: reads each plan's limit from the `plans` table and caches it for 60 seconds. Default is 60 a minute.
    - `cmd/api/main.go`: wires it in after auth, so limits are per key. `/healthz` and `/metrics` are exempt.
    - `internal/http/ratelimit_test.go`: 14 cases, including bursts, plan changes and Redis being down (it fails open and logs).

    `go test ./...` passes. Unauthenticated requests get 20 a minute per IP; that number is a guess, so change `AnonLimit` if it's wrong.
    """

    static let storefrontQuestion = """
    `ProductGrid` and `ProductCard` are server components now, and the first page of products renders on the server. The bundle for `/shop` dropped from 182 kB to 117 kB.

    Before I move the filters: their state lives in `useState` today, which won't survive server rendering. Should I keep it in the URL search params (shareable links, back button works) or in a cookie (cleaner URLs, but filters stick between visits)?
    """

    static let keychainFinal = """
    Fixed the launch crash. The app read the session token from the keychain in `application(_:didFinishLaunchingWithOptions:)`, and when iOS relaunches it in the background before the first unlock, that read fails and the force-unwrap after it crashes.

    - Session items are now saved with `kSecAttrAccessibleAfterFirstUnlock`.
    - The token read waits for `protectedDataDidBecomeAvailable` when the keychain is locked, instead of crashing.
    - Removed the force-unwrap in `SessionStore.current`.

    Reproduced it on the simulator with a locked device and a background push. It no longer crashes, and the 210 existing tests pass.
    """

    static let darkFinal = """
    Checkout has a dark theme. I added dark values for the 14 colour tokens the checkout flow uses in `tokens.css`, under `[data-theme="dark"]`, and replaced the 6 hard-coded hex colours I found in `CheckoutSummary.tsx` and `PaymentForm.tsx` with tokens.

    Contrast on every text pair is at least 4.6:1. Screenshots of each step are in `docs/checkout-dark/`.
    """

    static let migrationFinal = """
    The v3 migration guide is in `guides/migrate-v3.mdx`. It walks through the four breaking changes in the order people hit them: the new auth header, renamed webhook events, cents instead of decimal amounts, and pagination cursors. Every change has a before and after snippet in Go, TypeScript and Python.
    """

    static let linksFinal = """
    I couldn't finish. The link checker has to fetch every external URL, and this session is read-only with no network access. It stopped after the 41 internal links, which are all fine.

    Run it again with Full auto, or run `npm run check-links` yourself and I'll fix what it finds.
    """

    // MARK: v2 cast

    static let passkeyFinal = """
    Passkey sign-in works end to end. People can register a passkey from **Settings › Security**, sign in with it from the login page, and remove it later. Passwords still work, so nobody is locked out.

    ## What changed

    | Area | Files | Notes |
    | --- | --- | --- |
    | Database | `db/schema.prisma` | New `PasskeyCredential` table: public key, counter, transports, last used |
    | API | `routes/api/passkeys/*` | Register, sign in, list and delete. Challenges expire after 5 minutes |
    | Login | `routes/login.tsx`, `PasskeyButton.tsx` | The button only shows where the browser supports WebAuthn |
    | Settings | `security.tsx`, `PasskeyList.tsx` | Add, rename and remove passkeys |

    ## How it's protected

    - The signature counter has to go up on every sign-in. A credential whose counter goes backwards is rejected and flagged, which catches a cloned authenticator.
    - Challenges are single-use and stored on the server, so a replayed response fails.
    - The relying party ID comes from the environment, so production needs it set:

    ```bash
    AUTH_RP_ID=atlas.app
    AUTH_RP_NAME="Atlas"
    ```

    ## Tests

    `npm test` passes with 38 new cases, and the Playwright run signs in with a virtual authenticator in Chromium and WebKit.

    ## Before you ship

    1. Set `AUTH_RP_ID` in production, or every registration fails with *"The RP ID is invalid for this domain"*.
    2. Decide whether a passkey can replace the password entirely. Right now it's an extra way in, not a replacement.
    """

    static var passkeyItems: [Line] {
        let narration: [(Double, String, [Step])] = [
            (139, "I'll start by reading how sign-in works today.",
             [Step(.read, "Read session.ts", path: "auth/session.ts"), Step(.read, "Read password.ts", path: "auth/password.ts"),
              Step(.read, "Read login.tsx", path: "routes/login.tsx"), Step(.search, "Searched for “webauthn”"), Step(.read, "Read package.json", path: "package.json")]),
            (134, "There's no WebAuthn code yet. I'll use @simplewebauthn since the API already runs on Node 22.",
             [Step(.run, "Ran npm i @simplewebauthn/server @simplewebauthn/browser", detail: "npm i @simplewebauthn/server @simplewebauthn/browser"),
              Step(.read, "Read schema.prisma", path: "db/schema.prisma")]),
            (130, "Adding a table for passkey credentials.",
             [Step(.edit, "Edited schema.prisma", path: "db/schema.prisma"), Step(.run, "Ran npx prisma migrate dev --name passkeys", detail: "npx prisma migrate dev --name passkeys")]),
            (124, "Now the registration endpoints.",
             [Step(.edit, "Edited register.ts", path: "auth/passkeys/register.ts"), Step(.edit, "Edited register.ts", path: "routes/api/passkeys/register.ts"),
              Step(.edit, "Edited challenges.ts", path: "auth/passkeys/challenges.ts")]),
            (117, "And the sign-in side.",
             [Step(.edit, "Edited authenticate.ts", path: "auth/passkeys/authenticate.ts"), Step(.edit, "Edited login.ts", path: "routes/api/passkeys/login.ts"),
              Step(.run, "Ran npm run typecheck", detail: "npm run typecheck", failed: true)]),
            (112, "The typecheck failed: the challenge store returns `string | undefined`. Fixing that.",
             [Step(.edit, "Edited challenges.ts", path: "auth/passkeys/challenges.ts"), Step(.run, "Ran npm run typecheck", detail: "npm run typecheck")]),
            (106, "Let me check how the login page shows errors before adding the button.",
             [Step(.read, "Read login.tsx", path: "routes/login.tsx"), Step(.read, "Read Button.tsx", path: "components/ui/Button.tsx"), Step(.read, "Read errors.ts", path: "lib/errors.ts")]),
            (98, "Adding the passkey button and the browser side of the flow.",
             [Step(.edit, "Edited login.tsx", path: "routes/login.tsx"), Step(.edit, "Edited PasskeyButton.tsx", path: "components/auth/PasskeyButton.tsx"),
              Step(.edit, "Edited passkeys.ts", path: "lib/passkeys.ts")]),
            (88, "Now account settings, so people can add and remove passkeys.",
             [Step(.edit, "Edited security.tsx", path: "routes/settings/security.tsx"), Step(.edit, "Edited PasskeyList.tsx", path: "components/settings/PasskeyList.tsx"),
              Step(.edit, "Edited [id].ts", path: "routes/api/passkeys/[id].ts")]),
            (77, "Writing tests. The end-to-end path uses Playwright's virtual authenticator.",
             [Step(.edit, "Edited passkeys.spec.ts", path: "tests/passkeys.spec.ts"), Step(.edit, "Edited register.test.ts", path: "auth/passkeys/register.test.ts"),
              Step(.edit, "Edited authenticate.test.ts", path: "auth/passkeys/authenticate.test.ts"), Step(.run, "Ran npm test", detail: "npm test", failed: true)]),
            (66, "One test fails because the challenge expires during the test's clock jump. Reading the lifetime from config instead.",
             [Step(.edit, "Edited challenges.ts", path: "auth/passkeys/challenges.ts"), Step(.edit, "Edited auth.ts", path: "config/auth.ts"),
              Step(.run, "Ran npm test", detail: "npm test"), Step(.run, "Ran npx playwright test tests/passkeys.spec.ts", detail: "npx playwright test tests/passkeys.spec.ts")]),
            (56, "All green. Checking the replayed-counter case before I finish.",
             [Step(.edit, "Edited authenticate.ts", path: "auth/passkeys/authenticate.ts"), Step(.edit, "Edited authenticate.test.ts", path: "auth/passkeys/authenticate.test.ts"),
              Step(.run, "Ran npm test", detail: "npm test"), Step(.run, "Ran npm run lint", detail: "npm run lint")]),
        ]
        var out: [Line] = [line(140, .user, "Add passkey sign-in next to passwords: register from settings, sign in from the login page, remove them later. Tests for all of it.")]
        for (m, text, steps) in narration {
            out.append(line(m, .agent, text))
            out.append(work(m - 1, steps))
        }
        out.append(line(48, .agent, passkeyFinal))
        return out
    }

    static let shepherdHello = """
    On it. I'll check in whenever an agent finishes, stops, or needs you, and stay quiet otherwise.

    While you're out I'll restart anything that fails for a reason I can fix, and save questions that need you for one message.
    """

    static let shepherdCheckIn = """
    **One failure fixed, one question for you.**

    - **Fix broken links** stopped because its session was read-only with no network. I started [Link checker](flock:agent/copilot:e1f2a3b4-c5d6-4e7f-8a9b-0c1d2e3f4a5b-links-net) in `docs` with Full auto; it has found 7 broken links and is fixing them.
    - **[Move the product grid to server components](flock:agent/copilot:c7d1e2f3-a4b5-4c6d-8e7f-90a1b2c3d4e5-rsc)** needs you: should filter state live in the URL or a cookie? I'd pick the URL, so links are shareable and the back button works. Say the word and I'll pass it on.
    """

    static let shepherdStatus = """
    Three finished, two are working, one needs you.

    | Agent | Project | Status |
    | --- | --- | --- |
    | [Passkey sign-in](flock:agent/claude:6b7c8d9e-0f1a-4b2c-8d3e-4f5a6b7c8d9e-passkeys) | atlas-web | Done. Needs `AUTH_RP_ID` set before it ships |
    | [Add rate limiting](flock:agent/claude:8a1c3f52-7d4e-4b8a-9c1f-2e6d0b5a7f30-ratelimit) | atlas-api | Done. 60 requests a minute per key |
    | [Keychain crash](flock:agent/codex:019a4a11-2233-7445-8667-788990aabbcc-1ed9-kc) | ledger-ios | Done, including the migration for existing installs |
    | [Fix the flaky checkout webhook test](flock:agent/codex:019a4b2c-5d6e-7f80-91a2-b3c4d5e6f7a8-flaky) | atlas-api | Working. Found the race, testing the fix |
    | [Link checker](flock:agent/copilot:e1f2a3b4-c5d6-4e7f-8a9b-0c1d2e3f4a5b-links-net) | docs | Working. 2 of 7 links fixed |
    | [Move the product grid](flock:agent/copilot:c7d1e2f3-a4b5-4c6d-8e7f-90a1b2c3d4e5-rsc) | storefront | **Waiting on you:** URL or cookie for filters |

    The passkey work is the biggest change today. I'd review it first.
    """

    static var shepherdItems: [Line] {
        [
            line(1200, .user, "Keep an eye on everything while I'm in meetings today."),
            line(1198, .agent, shepherdHello),
            line(36, .user, """
            \(Shepherd.checkInTag) Since Mon 10:05:

            Stopped on an error:
            - Fix broken links in the guides (Copilot, docs, id copilot:b2c3d4e5-f6a7-4b8c-9d0e-1f2a3b4c5d6e-links)

            Needs an answer:
            - Move the product grid to server components (Copilot, storefront): Should filter state live in the URL or a cookie?

            Working now: 2 (Fix the flaky checkout webhook test, Bump Terraform providers and plan)
            """),
            work(35, [Step(.run, "Ran flock read links", detail: "flock read links --last 1"),
                      Step(.run, "Ran flock new --provider copilot", detail: "flock new --provider copilot --folder ~/Code/docs --name \"Link checker\" --autonomy full \"Run npm run check-links…\""),
                      Step(.run, "Ran flock agents", detail: "flock agents")]),
            line(33, .agent, shepherdCheckIn),
            line(6, .user, "What did everyone get done today?"),
            work(5.5, [Step(.run, "Ran flock agents", detail: "flock agents")]),
            line(5, .agent, shepherdStatus),
        ]
    }

    static var specs: [Spec] {
        [
            Spec(provider: .claude, session: "8a1c3f52-7d4e-4b8a-9c1f-2e6d0b5a7f30-ratelimit", title: "Add rate limiting to the public API", project: "atlas-api",
                 branch: "feat/rate-limits", model: "claude-sonnet-4-5", startedAgo: 95,
                 items: [
                    line(95, .user, "The public API has no rate limiting. Add per-key limits (60 a minute by default, configurable per plan), return 429 with Retry-After, and keep the health check exempt. Tests too."),
                    work(93, [Step(.read, "Read router.go", path: "internal/http/router.go"), Step(.read, "Read auth.go", path: "internal/http/auth.go"),
                                     Step(.search, "Searched for “redis”"), Step(.read, "Read plans.go", path: "internal/plans/plans.go"),
                                     Step(.read, "Read main.go", path: "cmd/api/main.go")]),
                    line(90, .agent, "The API runs three replicas, so an in-memory limiter would let each key through three times. I'll use a token bucket in Redis, which is already a dependency:\n\n1. Middleware in `internal/http/ratelimit.go`\n2. Plan limits from the `plans` table, cached for 60 seconds\n3. `/healthz` and `/metrics` exempt"),
                    work(88, [Step(.edit, "Edited ratelimit.go", path: "internal/http/ratelimit.go"), Step(.edit, "Edited limits.go", path: "internal/plans/limits.go"),
                                     Step(.edit, "Edited main.go", path: "cmd/api/main.go"), Step(.edit, "Edited ratelimit_test.go", path: "internal/http/ratelimit_test.go"),
                                     Step(.run, "Ran go test ./internal/http/...", detail: "go test ./internal/http/...", failed: true),
                                     Step(.edit, "Edited ratelimit.go", path: "internal/http/ratelimit.go"),
                                     Step(.run, "Ran go test ./...", detail: "go test ./..."), Step(.run, "Ran go vet ./...", detail: "go vet ./...")]),
                    line(42, .agent, rateLimitFinal),
                 ],
                 turns: [turn("The public API has no rate limiting. Add per-key limits (60 a minute by default, configurable per plan), return 429 with Retry-After, and keep the health check exempt. Tests too.",
                          95, 42, rateLimitFinal, ["internal/http/ratelimit.go", "internal/plans/limits.go", "cmd/api/main.go", "internal/http/ratelimit_test.go"],
                          ["go test ./internal/http/...", "go test ./...", "go vet ./..."], 13, .completed)]),

            Spec(provider: .codex, session: "019a4b2c-5d6e-7f80-91a2-b3c4d5e6f7a8-flaky", title: "Fix the flaky checkout webhook test", project: "atlas-api",
                 branch: "fix/webhook-race", model: "gpt-5-codex", state: .working, live: true, host: .flock,
                 activity: "running go test -run TestCheckoutWebhook -count=50", startedAgo: 26,
                 items: [
                    line(26, .user, "TestCheckoutWebhook fails about once in ten CI runs. Find out why and fix it properly, no retries or sleeps."),
                    work(24, [Step(.read, "Read webhook_test.go", path: "internal/checkout/webhook_test.go"), Step(.run, "Ran go test -run TestCheckoutWebhook -count=40", detail: "go test -run TestCheckoutWebhook -count=40", failed: true)]),
                    line(14, .agent, "Reproduced it: 4 failures in 40 runs. The webhook handler can run before the order row is committed, because the test fires the webhook from a goroutine started inside the transaction. Moving the publish to an after-commit hook now."),
                    work(9, [Step(.edit, "Edited orders.go", path: "internal/checkout/orders.go"), Step(.edit, "Edited webhook_test.go", path: "internal/checkout/webhook_test.go")]),
                 ],
                 turns: [turn("TestCheckoutWebhook fails about once in ten CI runs. Find out why and fix it properly, no retries or sleeps.", 26, nil, nil, [], [], 5, .running)]),

            Spec(provider: .copilot, session: "c7d1e2f3-a4b5-4c6d-8e7f-90a1b2c3d4e5-rsc", title: "Move the product grid to server components", project: "storefront",
                 branch: "rsc-product-grid", model: "gpt-5", state: .needsYou, waitingFor: "Should filter state live in the URL or a cookie?", startedAgo: 70,
                 items: [
                    line(70, .user, "Move the product grid on /shop to React Server Components. Keep the filters working."),
                    work(66, [Step(.read, "Read page.tsx", path: "app/shop/page.tsx"), Step(.edit, "Edited ProductGrid.tsx", path: "components/ProductGrid.tsx"),
                                     Step(.edit, "Edited ProductCard.tsx", path: "components/ProductCard.tsx"), Step(.run, "Ran npm run build", detail: "npm run build")]),
                    line(18, .agent, storefrontQuestion),
                 ],
                 turns: [turn("Move the product grid on /shop to React Server Components. Keep the filters working.", 70, 18, storefrontQuestion,
                          ["components/ProductGrid.tsx", "components/ProductCard.tsx", "app/shop/page.tsx"], ["npm run build"], 7, .completed)]),

            Spec(provider: .codex, session: "019a4a11-2233-7445-8667-788990aabbcc-1ed9-kc", title: "Crash on launch when the keychain is locked", project: "ledger-ios",
                 branch: "fix/keychain-launch", model: "gpt-5-codex", startedAgo: 60 * 5,
                 items: [
                    line(300, .user, "Crashlytics shows a spike of launch crashes in SessionStore.current on iOS 18. Looks keychain related. Fix it."),
                    work(296, [Step(.read, "Read SessionStore.swift", path: "Ledger/Session/SessionStore.swift"), Step(.read, "Read AppDelegate.swift", path: "Ledger/AppDelegate.swift"),
                                      Step(.edit, "Edited SessionStore.swift", path: "Ledger/Session/SessionStore.swift"), Step(.edit, "Edited Keychain.swift", path: "Ledger/Keychain/Keychain.swift"),
                                      Step(.run, "Ran xcodebuild test", detail: "xcodebuild test -scheme Ledger")]),
                    line(262, .agent, keychainFinal),
                    line(253, .user, "Good. Existing installs still have items saved with the old accessibility class though, so they'll keep crashing. Can you migrate them?"),
                    work(251, [Step(.edit, "Edited KeychainMigration.swift", path: "Ledger/Keychain/KeychainMigration.swift"), Step(.edit, "Edited KeychainMigrationTests.swift", path: "LedgerTests/KeychainMigrationTests.swift"),
                                      Step(.run, "Ran xcodebuild test", detail: "xcodebuild test -scheme Ledger")]),
                    line(239, .agent, "Done. `KeychainMigration.run()` re-saves existing items with `kSecAttrAccessibleAfterFirstUnlock` on the first launch after the update. A version flag makes sure it runs once.\n\nAdded `KeychainMigrationTests`, which seeds an item with the old class and checks it moves. All 212 tests pass."),
                 ],
                 turns: [turn("Crashlytics shows a spike of launch crashes in SessionStore.current on iOS 18. Looks keychain related. Fix it.", 300, 262, keychainFinal,
                          ["Ledger/Session/SessionStore.swift", "Ledger/Keychain/Keychain.swift", "Ledger/AppDelegate.swift"], ["xcodebuild test -scheme Ledger"], 9, .completed),
                         turn("Good. Existing installs still have items saved with the old accessibility class though, so they'll keep crashing. Can you migrate them?", 253, 239,
                              "Done. `KeychainMigration.run()` re-saves existing items with `kSecAttrAccessibleAfterFirstUnlock` on the first launch after the update. A version flag makes sure it runs once.\n\nAdded `KeychainMigrationTests`, which seeds an item with the old class and checks it moves. All 212 tests pass.",
                              ["Ledger/Keychain/KeychainMigration.swift", "LedgerTests/KeychainMigrationTests.swift"], ["xcodebuild test -scheme Ledger"], 3, .completed)]),

            Spec(provider: .claude, session: "5f0e9a8b-7c6d-4e5f-a1b2-c3d4e5f6a7b8-5f0e-dark", title: "Dark theme for checkout", project: "storefront",
                 branch: "checkout-dark", model: "claude-opus-4-1", startedAgo: 60 * 7,
                 items: [
                    line(420, .user, "Add a dark theme to the checkout flow using our tokens. No hard-coded colours."),
                    work(415, [Step(.read, "Read tokens.css", path: "styles/tokens.css"), Step(.edit, "Edited tokens.css", path: "styles/tokens.css"),
                                      Step(.edit, "Edited CheckoutSummary.tsx", path: "components/checkout/CheckoutSummary.tsx"),
                                      Step(.edit, "Edited PaymentForm.tsx", path: "components/checkout/PaymentForm.tsx"), Step(.run, "Ran npm run test:contrast", detail: "npm run test:contrast")]),
                    line(380, .agent, darkFinal),
                 ],
                 turns: [turn("Add a dark theme to the checkout flow using our tokens. No hard-coded colours.", 420, 380, darkFinal,
                          ["styles/tokens.css", "components/checkout/CheckoutSummary.tsx", "components/checkout/PaymentForm.tsx"], ["npm run test:contrast"], 8, .completed)]),

            Spec(provider: .copilot, session: "b2c3d4e5-f6a7-4b8c-9d0e-1f2a3b4c5d6e-links", title: "Fix broken links in the guides", project: "docs",
                 model: "claude-sonnet-4.5", state: .failed, startedAgo: 60 * 3,
                 items: [
                    line(180, .user, "Find and fix every broken link under /guides."),
                    work(176, [Step(.search, "Searched for links in guides/"), Step(.run, "Ran npm run check-links", detail: "npm run check-links", failed: true)]),
                    line(171, .agent, linksFinal),
                 ],
                 turns: [turn("Find and fix every broken link under /guides.", 180, 171, linksFinal, [], ["npm run check-links"], 3, .failed)]),

            Spec(provider: .codex, session: "019a49ff-0011-7223-8445-566778899aab-tf", title: "Bump Terraform providers and plan", project: "infra",
                 branch: "main", model: "gpt-5-codex", state: .working, live: true, host: .terminal,
                 activity: "running terraform plan -out=tfplan", startedAgo: 12,
                 items: [
                    line(12, .user, "Bump the AWS and Cloudflare providers to the latest minor versions and run a plan. Don't apply."),
                    work(10, [Step(.edit, "Edited versions.tf", path: "versions.tf"), Step(.run, "Ran terraform init -upgrade", detail: "terraform init -upgrade")]),
                 ],
                 turns: [turn("Bump the AWS and Cloudflare providers to the latest minor versions and run a plan. Don't apply.", 12, nil, nil, [], [], 2, .running)]),

            Spec(provider: .claude, session: "d0c5e1f2-a3b4-4c5d-8e6f-7a8b9c0d1e2f-d0c5-mig", title: "Write the v3 migration guide", project: "docs",
                 model: "claude-sonnet-4-5", startedAgo: 60 * 26,
                 items: [
                    line(1560, .user, "Write the v3 migration guide from CHANGELOG.md. Order it by what people hit first, with before and after code in Go, TypeScript and Python."),
                    work(1555, [Step(.read, "Read CHANGELOG.md", path: "CHANGELOG.md"), Step(.edit, "Edited migrate-v3.mdx", path: "guides/migrate-v3.mdx")]),
                    line(1490, .agent, migrationFinal),
                 ],
                 turns: [turn("Write the v3 migration guide from CHANGELOG.md.", 1560, 1490, migrationFinal, ["guides/migrate-v3.mdx", "guides/_sidebar.json"], ["npm run lint:mdx"], 6, .completed)]),

            Spec(provider: .claude, session: "6b7c8d9e-0f1a-4b2c-8d3e-4f5a6b7c8d9e-passkeys", title: "Passkey sign-in", project: "atlas-web",
                 branch: "feat/passkeys", model: "claude-opus-4-1", startedAgo: 140,
                 items: passkeyItems,
                 turns: [turn("Add passkey sign-in next to passwords: register from settings, sign in from the login page, remove them later. Tests for all of it.",
                          140, 48, passkeyFinal,
                          ["db/schema.prisma", "auth/passkeys/register.ts", "auth/passkeys/authenticate.ts", "auth/passkeys/challenges.ts",
                           "routes/api/passkeys/register.ts", "routes/api/passkeys/login.ts", "routes/api/passkeys/[id].ts", "routes/login.tsx",
                           "components/auth/PasskeyButton.tsx", "lib/passkeys.ts", "routes/settings/security.tsx", "components/settings/PasskeyList.tsx",
                           "tests/passkeys.spec.ts", "auth/passkeys/register.test.ts", "auth/passkeys/authenticate.test.ts", "config/auth.ts"],
                          ["npm i @simplewebauthn/server @simplewebauthn/browser", "npx prisma migrate dev --name passkeys", "npm run typecheck",
                           "npm test", "npx playwright test tests/passkeys.spec.ts", "npm run lint"], 52, .completed)]),

            Spec(provider: .copilot, session: "e1f2a3b4-c5d6-4e7f-8a9b-0c1d2e3f4a5b-links-net", title: "Re-run the link check with network access", project: "docs",
                 model: "claude-sonnet-4.5", state: .working, live: true, host: .flock, activity: "editing guides/webhooks.mdx", startedAgo: 33,
                 items: [
                    line(33, .user, "Run `npm run check-links` under /guides with network access and fix every broken external link. Keep anchors that still resolve. When you're done, list what you changed."),
                    work(31, [Step(.run, "Ran npm run check-links", detail: "npm run check-links")]),
                    line(22, .agent, "Found 7 broken external links out of 212. Five moved and redirect-free copies exist; two pages are gone, so I'll point those at the archived versions. Fixing them now."),
                    work(4, [Step(.edit, "Edited auth.mdx", path: "guides/auth.mdx"), Step(.edit, "Edited webhooks.mdx", path: "guides/webhooks.mdx")]),
                 ],
                 turns: [turn("Run `npm run check-links` under /guides with network access and fix every broken external link.", 33, nil, nil, [], [], 3, .running)]),

            Spec(provider: .claude, session: "0a1b2c3d-4e5f-4a6b-8c7d-8e9f0a1b2c3d-shepherd", title: "Shepherd", project: "shepherd",
                 model: "claude-sonnet-4-5", startedAgo: 60 * 20,
                 items: shepherdItems,
                 turns: [
                    turn("Keep an eye on everything while I'm in meetings today.", 1200, 1198, shepherdHello, [], [], 2, .completed),
                    turn("\(Shepherd.checkInTag) Since Mon 10:05:", 36, 33, shepherdCheckIn, [], ["flock read links", "flock new --provider copilot --folder ~/Code/docs"], 4, .completed),
                    turn("What did everyone get done today?", 6, 5, shepherdStatus, [], ["flock agents"], 1, .completed),
                 ],
                 cwd: Shepherd.workspace),
        ]
    }
}
