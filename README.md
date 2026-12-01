# Flock

**Flock is a Mac app that lays out every Claude Code, Codex and GitHub Copilot
session as a direct message in a Slack-style workspace, posts each finished job
to #review, and runs a daily standup so you know where every project stands.**

- Site: https://flock-flame.vercel.app
- Download: [Flock.zip](https://github.com/brandon-lai/flock/releases/latest/download/Flock.zip)
  (macOS 14 or later, Apple silicon), signed with Developer ID and notarized by Apple
- Design: [DESIGN.md](DESIGN.md)

## What it does

- **Every agent is a DM.** Flock reads the session logs that `claude`, `codex`
  and `copilot` already write (`~/.claude`, `~/.codex`, `~/.copilot`), so the
  sessions you have running right now show up as soon as it opens, along with
  everything from the last 14 days (a setting). Each DM shows the conversation, a collapsed line for the agent's tool
  work ("Edited 3 files, ran 5 commands"), and a typing line saying what it's
  doing.
- **Every finished job is a post in #review.** When an agent stops, Flock posts
  its result: a headline in the agent's own words, a short summary, the files
  it touched, the commands it ran, and how long it took. **Approve** closes it.
  **Reply in thread** sends your reply to that agent, and its next result
  threads under your reply. **Show changes** opens the git diff for those
  files. **Open in Terminal** resumes the session in Terminal. A question
  ("Should I keep it in the URL or a cookie?") becomes an **Answer** post, and
  a failed run gets **Reply** and **Dismiss**.
- **New message starts an agent.** Pick Claude Code, Codex or Copilot, a
  folder, a permission level and a model, then write the brief. It runs
  headless in the background, its replies show up in the DM, and #review gets
  the result. Messaging an existing DM resumes that session.
- **Standup.** On the days and at the time you choose (9:30 on weekdays by
  default), #standup gets one message: each agent's work finished since the last
  standup, what it's on now, and what it's waiting on you for. If the Mac was
  asleep it catches up when it wakes. **Post standup now** is in the channel.
- **A channel per project.** Every project an agent has worked in gets a
  channel. It holds that project's #review posts, shows its agents, and starts
  new ones in that folder.
- **Also:** an Activity feed of everything waiting on you, ⌘K to jump to any
  agent or channel (opening on the ones waiting on you), stars and mutes,
  notifications when an agent finishes or needs you, a Dock badge, Stop for a
  run Flock started, and light and dark appearance.

## Decisions

The request left these open. Each one was decided and is shipped this way.

| Question | Decision | Why |
| --- | --- | --- |
| How does it pick up agents that are already running? | It reads each CLI's own session store, read-only, and tails the newest transcripts every two seconds. | No wrapper or plugin to install, and it works for sessions started before Flock existed. Flock never writes to those stores. |
| What counts as "done"? | A turn that ended: Claude's turn-end record, Codex's and Copilot's task-complete events, or an open turn with no new events for 90 seconds (3 minutes for Codex). A turn that ends on a question is a question, not a result. | Agents on long tasks stop many times. Each stop is one reviewable unit, and a question needs an answer rather than an approval. |
| Can you message a session that's open in a terminal or editor? | No. The composer is replaced by **Open in Terminal**. | Writing into someone else's live session from a second process corrupts it. Flock only resumes sessions that nothing else holds. |
| What can new agents do? | You pick per agent: Read only, Edit files (the default) or Full auto. These map to each CLI's own flags (`--permission-mode`, `-s`/`sandbox_mode`, `--allow-tool`). | Headless agents can't stop to ask permission. The default lets them edit the project but not run arbitrary shell commands. |
| Who writes the summary? | The agent. The headline and summary come from its final message. On macOS 26 with Apple Intelligence, long results are rewritten on device, and the rewrite is checked against the source before it replaces it. | No API key, no network call, and no summary that says something the agent didn't. |
| What goes in a standup? | Per agent: work finished since the last standup, what it's on now, what it needs from you. Chat-only turns ("Yes.") aren't counted as work. | That's the question you asked it to answer: what's the status of each project. |
| Do chat-only turns go to #review? | Off by default; one switch in Settings. | #review is for work to look at, not every reply. |

## What works, and what doesn't

**Works, verified on this Mac against the real CLIs:**
discovering existing sessions for all three providers, live state (working,
waiting on you, finished, failed), starting new Claude Code, Codex and Copilot
agents headlessly, resuming them from a DM or a thread reply, #review posts with
approve, reply, git diff and Open in Terminal, the scheduled and manual standup,
project channels, Activity, ⌘K, notifications and the Dock badge.

**Limits:**

- **Apple silicon only.**
- **Show changes** diffs the files against `HEAD` in the project's git repo. If
  you commit the work before opening it, there's nothing to show.
- **Stop** only stops runs Flock started. Sessions running in a terminal belong
  to that terminal.
- The web page's hero is a working replica of the app with demo data. It runs
  no agents.

## Privacy

Everything stays on your Mac. Flock reads the three CLIs' local logs and keeps
its own state (read marks, posts, drafts, settings) in
`~/Library/Application Support/Flock`. It makes no network requests of its own.
The agents it starts talk to their providers exactly as they do when you run
them yourself.

## Build from source

Needs Xcode 16 or later (Swift 6) and at least one of the `claude`, `codex` or
`copilot` CLIs on your `PATH`.

```sh
cd mac
swift test                      # FlockCore: parsers, state, review, standup
swift run Flock                 # run the app
swift run Flock --snapshot out  # render every screen, light and dark, from demo data
cd .. && scripts/bundle.sh      # dist/Flock.app and dist/Flock.zip
```

`scripts/bundle.sh` signs with your Developer ID certificate if you have one,
otherwise your Apple Development one. A build like that runs on your own Mac.
For a download that opens anywhere, notarize it:

```sh
NOTARY_PROFILE=<profile> NOTARIZE=1 scripts/bundle.sh
# or, with an App Store Connect API key:
ASC_KEY_PATH=… ASC_KEY_ID=… ASC_ISSUER_ID=… NOTARIZE=1 scripts/bundle.sh
```

This needs a paid Apple Developer team. Create the profile once with
`xcrun notarytool store-credentials`. Without a local Developer ID certificate,
the script has Xcode re-sign the app with the team's cloud-managed one. For that,
Xcode must be signed in to the team as its Account Holder or an Admin. The script
then submits the zip to Apple, waits, and staples the ticket.

The site is in `web/` (Next.js, shadcn/ui on Base UI, Tailwind 4):

```sh
cd web && npm ci && npm run dev
```

## Layout

- `mac/Sources/FlockCore`: reads and tails the session stores, works out each
  agent's state, launches and resumes the CLIs, builds #review posts and
  standups. No UI.
- `mac/Sources/Flock`: the SwiftUI app.
- `scripts/`: the bundler and the icon renderer (the icon is drawn in code).
- `web/`: the landing page, deployed on Vercel from `main`.

## License

MIT. See [LICENSE](LICENSE).
