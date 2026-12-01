# Flock

**Flock is a Mac app that lays out every Claude Code, Codex and GitHub Copilot
session as a direct message in a Slack-style workspace, files each finished
answer under its project's channel, runs a daily standup, and gives you
Shepherd, a boss agent that manages the rest.**

- Site: https://flock-flame.vercel.app
- Download: [Flock.zip](https://github.com/brandon-lai/flock/releases/latest/download/Flock.zip)
  (macOS 14 or later, Apple silicon), signed with Developer ID and notarized by Apple
- Design: [DESIGN.md](DESIGN.md)

## What it does

- **Every agent is a DM.** Flock reads the session logs that `claude`, `codex`
  and `copilot` already write (`~/.claude`, `~/.codex`, `~/.copilot`), so the
  sessions you have running right now show up as soon as it opens. A forty-step
  run reads as one line ("Worked 1h 32m · Edited 16 files, ran 9 commands") that
  expands, and a long final reply leads with a two-line digest and **Read the full
  reply** one click away.
- **Talk to it wherever it runs.** A session Flock started is resumed headlessly.
  A session open in Terminal or iTerm2 gets your message typed into its own tab
  (Apple Events); tmux, WezTerm and kitty sessions are typed into through their
  CLIs. Terminals that can't be scripted (Ghostty, Warp, Alacritty, an editor's
  panel) get **Continue here**, which ends the terminal copy and carries on in
  Flock. A message sent to a busy agent waits above the composer until it's free.
- **New message starts an agent.** Pick Claude Code, Codex or Copilot, a folder,
  a permission level and a model, then write the brief.
- **Shepherd, the boss agent.** A pinned DM you talk to about everything else. It
  runs as a Claude Code, Codex or Copilot session in `~/.config/flock/shepherd`
  with the `flock` command, so it can list, read, start, message, wait on, stop,
  rename and hide agents, post a standup and notify you. Flock checks in with it
  when something happened (an agent finished, failed, or needs you), and it acts
  on its standing orders or stays quiet. Agents it starts carry its mark in the
  sidebar. It can also change Flock: `custom.css` and `custom.js` for small
  things, and with a source folder set, the `ui/` code itself, loaded live.
- **Projects as channels.** Every folder an agent works in gets a channel listing
  its finished results, newest first. There's no approval step.
- **Standup.** On the days and at the time you choose (9:30 on weekdays by
  default), #standup gets one message: each agent's work done since the last
  one, what it's on now, and what it's blocked on.
- **Make it yours.** Eleven theme presets, a custom theme from two colours, and
  Slack theme strings in and out. Four layouts (Slack, Linear, Mission control,
  Focus), density, sidebar grouping, message size, and a second conversation
  open beside the first. Rename, hide and set a photo for any DM, channel or
  Shepherd.
- **⌘K finds anything:** agent names and your renames, projects, every message,
  and the files each agent touched, ranked and highlighted, plus commands.
- **Also:** an Inbox grouped by Needs you, Failed, Working and Finished; stars and
  mutes; notifications and a Dock badge; light, dark or system appearance.

## The `flock` command

Flock writes `~/.config/flock/bin/flock`, a wrapper for the running app. Shepherd
uses it, and so can you or any other agent:

```sh
flock agents [--all]                     # list conversations
flock read <agent> [--last N]            # the last N turns
flock new --provider claude|codex|copilot --folder <path> [--name <name>] \
          [--autonomy readOnly|edits|full] [--model <model>] <prompt | ->
flock send <agent> <message | ->         # queued if it's busy
flock wait <agent> [--timeout <seconds>]
flock stop | rename | hide | show <agent|#channel>
flock search <query>
flock open <agent|#channel|inbox|shepherd|settings>   # bring Flock up on it
flock notify [--title <title>] <text>
flock standup
flock ui reload                          # after editing ui/ or custom.js
flock state                              # everything, as JSON
```

Add `--json` to any command for the raw answer.

## Decisions

The requests left these open. Each one was decided and is shipped this way.

| Question | Decision | Why |
| --- | --- | --- |
| How does it pick up agents that are already running? | It reads each CLI's own session store, read-only, and tails the newest transcripts every two seconds. | No wrapper or plugin to install, and it works for sessions started before Flock existed. |
| Can you type into a session that's open in a terminal? | Yes, where the terminal can be scripted: Terminal and iTerm2 by Apple Events, tmux by `send-keys`, WezTerm and kitty by their CLIs. Elsewhere, **Continue here** ends the terminal copy and resumes the session in Flock. | Typing into the terminal's own input is the only safe way to reach a live session: a second process writing to the same session would fork it. |
| Is there a #review channel? | Off. Results stay in the DM and the project's channel. | Agents mostly run on full auto, so approving results was a second inbox of the same thing. |
| What is the boss agent? | Shepherd: an ordinary agent session with instructions, memory, standing orders and the `flock` command, which Flock checks in with when something changed. It answers `NOTHING` to stay quiet. | A real CLI session can do anything an agent can (start agents, edit code, build Flock) without Flock reimplementing any of it. Check-ins only go out when there's news, because each one costs tokens. |
| Who writes the summaries? | The agent. The digest comes from its final message. On macOS 26 with Apple Intelligence, long replies are rewritten on device, and the rewrite is checked against the source before it's used. | No API key, no network call, and no summary that says something the agent didn't. |
| Should replies render as rich HTML? | Rich, but not raw HTML. Replies are sanitized Markdown with tables, callouts, highlighted code with copy, and file and agent chips. | Agent output is untrusted text, and the page it renders in can type into your terminals. |
| How is the interface built? | An AppKit window hosting one WebKit view: React, shadcn/ui on Base UI and Tailwind 4, talking to the Swift engine over a JSON bridge. | Themes, layouts, the mod API and Shepherd editing the interface all need a UI that can be restyled and rebuilt at runtime. The engine stays native. |
| What titles do sessions get? | The session's own name, else the first prompt with file paths reduced to names and harness preambles skipped. A bare command gets its folder ("/refine ting"). | Several real sessions came up as "\|" (a YAML block scalar read literally) or as an orchestrator's preamble. |

## What works, and what doesn't

**Works, verified on this Mac against the real CLIs:** discovering existing
sessions for all three providers, live state, starting and resuming agents,
typing into Terminal and iTerm2 sessions, Shepherd, project channels, the
scheduled and manual standup, ⌘K search, themes and layouts, rename, hide and
photos, notifications and the Dock badge.

**Limits:**

- **Apple silicon only.**
- The first message typed into Terminal or iTerm2 asks for macOS's permission
  to control that app.
- **Stop** only stops runs Flock started.
- Shepherd's check-ins and anything it starts use your agents' normal quota.
- The web page's pictures are screenshots of the app running on demo data. The
  page runs no agents.

## Privacy

Everything stays on your Mac. Flock reads the three CLIs' local logs and keeps
its own state (names, photos, read marks, drafts, settings) in
`~/Library/Application Support/Flock`. It makes no network requests of its own.
The agents it starts talk to their providers exactly as they do when you run
them yourself.

## Build from source

Needs Xcode 16 or later (Swift 6), Node 22, and at least one of the `claude`,
`codex` or `copilot` CLIs on your `PATH`.

```sh
cd ui && npm ci && npm run build && cd ..   # the interface, into ui/dist
cd mac && swift test                        # FlockCore: parsers, titles, search, terminals, standup
swift run Flock                             # run the app (reads ../ui/dist)
swift run Flock --demo                      # with demo agents instead of yours
cd .. && scripts/bundle.sh                  # dist/Flock.app and dist/Flock.zip
```

To work on the interface with hot reload, run `npm run dev` in `ui/` (port 5199)
and start the app with `FLOCK_UI_URL=http://localhost:5199 swift run Flock`.
`swift run Flock --demo-json ../ui/.demo/demo.json` writes demo data the dev
server uses in a plain browser.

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
the script has Xcode re-sign the app with the team's cloud-managed one, which
needs Xcode signed in to the team as its Account Holder or an Admin.

The site is in `web/` (Next.js, shadcn/ui on Base UI, Tailwind 4):
`cd web && npm ci && npm run dev`.

## Layout

- `mac/Sources/FlockCore`: reads and tails the session stores, works out each
  agent's state and title, launches and resumes the CLIs, types into terminals,
  searches, and builds digests and standups. No UI.
- `mac/Sources/Flock`: the app: the window and bridge, Shepherd, the `flock`
  command's socket server, and on-device summaries.
- `ui/`: the interface (React, shadcn/ui, Tailwind 4, Vite).
- `scripts/`: the bundler and the icon renderer (the icon is drawn in code).
- `web/`: the landing page, deployed on Vercel from `main`.

## License

MIT. See [LICENSE](LICENSE).
