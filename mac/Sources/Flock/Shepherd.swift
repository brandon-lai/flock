import AppKit
import FlockCore
import Foundation

/// The boss agent. It's an ordinary Claude Code, Codex or Copilot session that runs in its own folder with
/// instructions and the `flock` command, so it can read, start and steer every other agent, and change Flock.
/// Flock checks in with it when something happens; it answers NOTHING when there's nothing to do, which stays quiet.
@MainActor
enum Shepherd {
    static var configDirectory: String { NSHomeDirectory() + "/.config/flock" }
    static var workspace: String { configDirectory + "/shepherd" }
    static var binDirectory: String { configDirectory + "/bin" }
    nonisolated static let checkInTag = "[Flock check-in]"

    nonisolated static func isQuiet(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).uppercased() == "NOTHING"
    }

    nonisolated static func isCheckIn(_ text: String) -> Bool { text.hasPrefix(checkInTag) }

    /// Writes the boss's folder (instructions for each CLI, memory, standing orders) and the `flock` command.
    static func prepare(_ m: AppModel) {
        guard !m.demo else { return }
        let fm = FileManager.default
        try? fm.createDirectory(atPath: workspace + "/.github", withIntermediateDirectories: true)
        if !m.installed.isEmpty, !m.installed.contains(m.data.boss.provider), m.data.boss.threadId == nil {
            m.data.boss.provider = [.claude, .codex, .copilot].first { m.installed.contains($0) } ?? .claude
        }
        let text = instructions(m)
        for f in ["CLAUDE.md", "AGENTS.md", ".github/copilot-instructions.md"] {
            let path = workspace + "/" + f
            if (try? String(contentsOfFile: path, encoding: .utf8)) != text { try? text.write(toFile: path, atomically: true, encoding: .utf8) }
        }
        let seeds = [
            "memory.md": "# Memory\n\nNotes \(m.data.boss.name) keeps between conversations: projects, decisions, what the user likes.\n",
            "orders.md": "# Standing orders\n\nWrite what you want \(m.data.boss.name) to always do here. For example:\n\n- Check that every agent's tests pass before you tell me it's done.\n- Keep a running list of follow-ups in memory.md.\n",
        ]
        for (f, body) in seeds where !fm.fileExists(atPath: workspace + "/" + f) {
            try? body.write(toFile: workspace + "/" + f, atomically: true, encoding: .utf8)
        }
        installCommand()
    }

    /// `~/.config/flock/bin/flock` runs this same binary in client mode.
    static func installCommand() {
        guard let exe = Bundle.main.executablePath else { return }
        let fm = FileManager.default
        try? fm.createDirectory(atPath: binDirectory, withIntermediateDirectories: true)
        let path = binDirectory + "/flock"
        let script = "#!/bin/sh\n# Installed by Flock. Talks to the running app.\nexec \(Actions.shellQuote(exe)) cli \"$@\"\n"
        if (try? String(contentsOfFile: path, encoding: .utf8)) != script {
            try? script.write(toFile: path, atomically: true, encoding: .utf8)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
    }

    /// What the boss (and agents it starts) get: the `flock` command on PATH, and the folders they work in.
    static func equip(_ spec: inout LaunchSpec, _ m: AppModel) {
        spec.path = [binDirectory]
        spec.env["FLOCK_SOCKET"] = Control.socketPath
        // Agents started through `flock new` from here are the boss's.
        spec.env["FLOCK_BY"] = "boss"
        if spec.cwd == workspace {
            var dirs = [configDirectory]
            if m.data.boss.improveFlock, let src = m.data.boss.sourcePath, !src.isEmpty { dirs.append(src) }
            spec.addDirs = dirs
        }
    }

    static var orders: String {
        get { (try? String(contentsOfFile: workspace + "/orders.md", encoding: .utf8)) ?? "" }
        set {
            try? FileManager.default.createDirectory(atPath: workspace, withIntermediateDirectories: true)
            try? newValue.write(toFile: workspace + "/orders.md", atomically: true, encoding: .utf8)
        }
    }

    /// A message to the boss. The first one starts its session.
    static func ask(_ m: AppModel, _ body: String) async -> Outcome {
        let b = m.data.boss
        guard b.enabled else { return .fail("\(b.name) is off. Turn it on in Settings.") }
        if let id = b.threadId {
            if m.thread(id) != nil { return await m.send(body, to: id) }
            if !m.loaded { return .fail("Still loading \(b.name)'s conversation. Try again in a moment.") }
        }
        if m.demo { return .fail("This is the demo, so \(b.name) can't run.") }
        prepare(m)
        let r = AppModel.NewAgentRequest(provider: m.data.boss.provider, folder: workspace, autonomy: .full,
                                         model: b.model, prompt: body, name: nil, by: "boss")
        let out = m.create(r)
        if let id = out.id {
            m.data.boss.threadId = id
            m.data.boss.lastHeartbeat = m.clock()
            m.keep(id)
            m.save()
            m.changed()
        }
        return out
    }

    /// Starts over with a fresh session. The old conversation stays as an ordinary DM.
    static func reset(_ m: AppModel) {
        m.data.boss.threadId = nil
        m.bossAnnounced = nil
        m.save()
        m.changed()
    }

    /// Runs on every poll: announces what the boss said, and checks in with it when something changed.
    static func tick(_ m: AppModel, now: Date) {
        let b = m.data.boss
        guard b.enabled, !m.demo, let id = b.threadId, let t = m.thread(id) else { return }
        announce(m, t)
        guard b.heartbeatMinutes > 0, m.loaded else { return }
        let last = b.lastHeartbeat ?? t.created
        guard now.timeIntervalSince(last) >= Double(b.heartbeatMinutes) * 60 else { return }
        guard m.sendBlock(t) == nil, m.data.queued[id]?.isEmpty ?? true, !t.sessionId.isEmpty else { return }
        m.data.boss.lastHeartbeat = now
        m.save()
        // Nothing happened, nothing to think about: a check-in costs tokens, so it only goes when there's news.
        guard let text = report(m, since: last, now: now) else { return }
        m.resume(t, text)
    }

    private static func announce(_ m: AppModel, _ t: AgentThread) {
        guard let turn = m.views[t.id]?.turns.last, turn.ended != nil, let final = turn.final else { return }
        guard m.bossAnnounced != turn.key else { return }
        let first = m.bossAnnounced == nil
        m.bossAnnounced = turn.key
        guard !first, !isQuiet(final), !m.data.muted.contains(t.id) else { return }
        if isCheckIn(turn.prompt) || !NSApp.isActive {
            m.notifier?.post(title: m.data.boss.name, body: Extract.headline(final, limit: 140), route: .boss)
        }
    }

    /// What changed since the last check-in, written for the boss to act on. Nil when nothing did.
    static func report(_ m: AppModel, since: Date, now: Date) -> String? {
        var finished: [String] = [], needs: [String] = [], failed: [String] = [], started: [String] = []
        let others = m.threads.filter { $0.id != m.data.boss.threadId && m.pending[$0.id] == nil }
        for t in others {
            let who = "\(m.name(t)) (\(t.provider.name), \(t.project), id \(t.id))"
            if t.state == .needsYou, t.updated > since {
                needs.append("- \(who): \(t.waitingFor ?? "waiting for an answer")")
                continue
            }
            if t.state == .failed, t.updated > since { failed.append("- \(who)") }
            if t.created > since, m.data.managed[t.id]?.by != "boss" { started.append("- \(who): \(Extract.clip(t.title, 120))") }
            let done = (m.views[t.id]?.turns ?? []).filter { ($0.ended ?? .distantPast) > since && $0.final != nil }
            if let last = done.last, let final = last.final {
                finished.append("- \(who): \(Extract.headline(final, limit: 160))")
            }
        }
        guard !(finished.isEmpty && needs.isEmpty && failed.isEmpty && started.isEmpty) else { return nil }
        let f = DateFormatter()
        f.dateFormat = "EEE HH:mm"
        var s = ["\(checkInTag) Since \(f.string(from: since)):"]
        if !needs.isEmpty { s += ["", "Needs an answer:"] + needs }
        if !failed.isEmpty { s += ["", "Stopped on an error:"] + failed }
        if !finished.isEmpty { s += ["", "Finished:"] + finished }
        if !started.isEmpty { s += ["", "Started by the user:"] + started }
        let working = others.filter { $0.state == .working }
        s += ["", "Working now: \(working.count)" + (working.isEmpty ? "" : " (" + working.prefix(8).map { m.name($0) }.joined(separator: ", ") + ")")]
        s += ["", "Act on this per your instructions. If nothing needs doing or saying, reply with exactly NOTHING."]
        return s.joined(separator: "\n")
    }

    static func instructions(_ m: AppModel) -> String {
        let b = m.data.boss
        let user = NSFullUserName().split(separator: " ").first.map(String.init) ?? "the user"
        let acting = b.acts
            ? "You may start, message and stop agents on your own judgment. Say what you did, briefly."
            : "Ask before you start, message or stop an agent. Propose; act once \(user) says yes."
        var improving = "You may not change Flock. Suggest changes to \(user) instead."
        if b.improveFlock {
            improving = """
            You may change Flock to make it work better for \(user).
            - Without a rebuild: `\(configDirectory)/custom.css` restyles the app and reloads live. `\(configDirectory)/custom.js` runs in the app on load (`flock ui reload` to apply).
            """
            if let src = b.sourcePath, !src.isEmpty {
                improving += """

                - Flock's source is at `\(src)` (a git checkout). The interface is React + shadcn/ui + Tailwind in `ui/src`; \
                `cd \(src)/ui && npm run build` rebuilds it\(b.devUI ? ", and Flock reloads it on its own (live interface is on)" : "; then `flock ui reload`"). \
                The engine is Swift in `mac/`; `scripts/bundle.sh` builds `dist/Flock.app`, `rm -rf /Applications/Flock.app && ditto dist/Flock.app /Applications/Flock.app` installs it, `flock relaunch` restarts it.
                - Work on a branch and commit with a clear message. Don't push without asking. Run `cd mac && swift test` and `cd ui && npm run build` before you call a change done.
                """
            } else {
                improving += "\n- For bigger changes, ask \(user) to set Flock's source folder in Settings › \(b.name)."
            }
        }
        return """
        # You are \(b.name), the boss agent in Flock

        \(user) runs several AI coding agents at once (Claude Code, Codex and GitHub Copilot), often for days and mostly on full auto. \
        Flock is the Mac app that shows each agent as a direct message. You're the one \(user) talks to about all the others. \
        Your job is to keep every project moving with as little of \(user)'s attention as possible.

        Read `orders.md` first: \(user)'s standing orders, which win over anything here. Keep your own notes in `memory.md` \
        (projects, decisions, what \(user) likes, follow-ups) and read it at the start of every conversation.

        ## What you do

        - Know where every agent and project stands. Answer from facts (`flock agents`, `flock read`), not from memory.
        - Unblock agents. When one is waiting on something you can answer from context, answer it with `flock send`. Bring \(user) only real decisions.
        - Start agents for new work. Pick the provider and folder, write a precise prompt with what "done" means, then follow up until it is.
        - Look for what to improve: repeated failures, agents duplicating work, slow loops, missing tests, gaps in \(user)'s workflow, and Flock itself. Do the low-risk ones; propose the rest.
        - Be brief. Lead with the answer. Refer to agents by name and link them as `[name](flock:agent/<id>)` so \(user) can click through.

        ## Permissions (Settings › \(b.name))

        - \(acting)
        - \(improving)

        ## The `flock` command

        ```
        flock agents [--all]                 every agent: id, name, provider, state, project
        flock read <id> [--last 20]          an agent's recent messages
        flock new --provider claude|codex|copilot --folder <path> [--name <name>]
                  [--autonomy full|edits|readOnly] [--model <model>] "<prompt>"
        flock send <id> "<message>"          message an agent (waits if it's busy; types into its terminal if open there)
        flock wait <id> [--timeout 900]      block until it finishes
        flock stop <id>
        flock rename <id> "<name>"
        flock hide <id> | flock show <id>
        flock open <id>|#channel|inbox       bring Flock up on it, to show \(user) something
        flock search "<query>"               every conversation; filters: in:<project> from:claude|codex|copilot is:working|needs|done
        flock standup                        post a standup to #standup now
        flock notify "<text>"                a notification for \(user); use it rarely
        flock ui reload | flock relaunch
        flock state                          everything, as JSON
        ```

        Agents you start are marked as yours in Flock. Give them names that say what they're for.

        ## Check-ins

        Flock sends you a message starting with `\(checkInTag)` when something changed: agents finished, stopped, or need an answer. \
        Handle what you can. \(user) gets your reply as a notification, so make the first line the point. \
        If there's nothing worth \(user)'s attention and nothing to do, reply with exactly `NOTHING` and it stays quiet.
        """
    }
}
