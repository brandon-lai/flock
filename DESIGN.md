---
version: alpha
name: Flock
description: >
  A Slack-style Mac app where every Claude Code, Codex and Copilot session is a
  direct message, each project is a channel of results, #standup reports what got
  done, and Shepherd, a boss agent you chat with, runs the rest of the flock.
colors:
  primary: "#017650"
  primary-hover: "#006a45"
  on-primary: "#fcfbfc"
  background: "#fdfcfd"
  foreground: "#1d171d"
  muted: "#f6f3f6"
  muted-foreground: "#686068"
  subtle-foreground: "#726c72"
  accent: "#f3eef3"
  border: "#e5e0e5"
  input: "#d8d2d8"
  link: "#017650"
  tint: "#d9f9e8"
  on-tint: "#005935"
  destructive: "#be2e31"
  warning-tint: "#fff0cc"
  on-warning-tint: "#6f4100"
  sidebar: "#3d1d3e"
  sidebar-foreground: "#fbeffb"
  sidebar-muted: "#cfb3cf"
  sidebar-accent: "#4c2b4d"
  sidebar-selected: "#593759"
  presence: "#22c373"
  badge: "#d73337"
  on-badge: "#fcfbfc"
  claude: "#a8471b"
  codex: "#3b363a"
  copilot: "#5550c0"
  dark-background: "#191619"
  dark-foreground: "#f2eff1"
  dark-card: "#201d20"
  dark-muted-foreground: "#a9a2a9"
  dark-subtle-foreground: "#8f8a8f"
  dark-link: "#5dba90"
  dark-sidebar: "#351b36"
typography:
  title:
    fontFamily: Inter Variable
    fontSize: 15px
    fontWeight: 600
    lineHeight: 1.3
  message:
    fontFamily: Inter Variable
    fontSize: 14px
    fontWeight: 400
    lineHeight: 1.55
  sender:
    fontFamily: Inter Variable
    fontSize: 14px
    fontWeight: 600
    lineHeight: 1.3
  sidebar-item:
    fontFamily: Inter Variable
    fontSize: 14px
    fontWeight: 400
    lineHeight: 1.4
  ui:
    fontFamily: Inter Variable
    fontSize: 13px
    fontWeight: 400
    lineHeight: 1.45
  meta:
    fontFamily: Inter Variable
    fontSize: 12px
    fontWeight: 400
    lineHeight: 1.4
    fontFeature: "'tnum' 1"
  mono:
    fontFamily: JetBrains Mono Variable
    fontSize: 12px
    fontWeight: 400
    lineHeight: 1.5
rounded:
  avatar-xs: 4px
  avatar-sm: 5px
  control: 6px
  row: 6px
  card: 8px
  composer: 12px
  dialog: 12px
  panel: 12px
  pill: 999px
spacing:
  unit: 4px
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 24px
  header: 48px
  lights: 80px
  sidebar: 248px
  row: 28px
  measure: 760px
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.control}"
    height: 28px
  button-primary-hover:
    backgroundColor: "{colors.primary-hover}"
  sidebar:
    backgroundColor: "{colors.sidebar}"
    textColor: "{colors.sidebar-muted}"
  sidebar-row-selected:
    backgroundColor: "{colors.sidebar-selected}"
    textColor: "{colors.sidebar-foreground}"
    rounded: "{rounded.row}"
    height: 28px
  sidebar-row-hover:
    backgroundColor: "{colors.sidebar-accent}"
  badge:
    backgroundColor: "{colors.badge}"
    textColor: "{colors.on-badge}"
    rounded: "{rounded.pill}"
  panel:
    backgroundColor: "{colors.background}"
    textColor: "{colors.foreground}"
    rounded: "{rounded.panel}"
  digest-card:
    backgroundColor: "{colors.tint}"
    textColor: "{colors.foreground}"
    rounded: "{rounded.card}"
    padding: 12px
  needs-you:
    backgroundColor: "{colors.warning-tint}"
    textColor: "{colors.on-warning-tint}"
  composer:
    backgroundColor: "{colors.background}"
    textColor: "{colors.foreground}"
    rounded: "{rounded.composer}"
  avatar-claude:
    backgroundColor: "{colors.claude}"
    textColor: "{colors.on-badge}"
    rounded: "{rounded.avatar-sm}"
  avatar-codex:
    backgroundColor: "{colors.codex}"
    textColor: "{colors.on-badge}"
    rounded: "{rounded.avatar-sm}"
  avatar-copilot:
    backgroundColor: "{colors.copilot}"
    textColor: "{colors.on-badge}"
    rounded: "{rounded.avatar-sm}"
---

# Flock design (v2)

## Overview

**Scene.** An engineer with three to ten coding agents running long jobs in
terminals, editors and the background, often in full-auto mode. They don't watch
the agents. They come back between meetings and first thing in the morning and
want to know what got done, what needs an answer and what is still going, then
answer, start the next thing and get back to work. Office light by day, a dark
room some evenings: Flock follows the system appearance unless told otherwise.

**Mechanism in one sentence.** Flock reads every agent's own session log, shows
each session as a direct message you can keep talking in (including typing into
the terminal it is running in), files each finished answer under its project's
channel, and gives you Shepherd, a boss agent that can start, steer and summarise
the others and change Flock itself.

**The world is pinned by the brief: Slack, made calmer.** The request was "style
this after Slack as a general messages platform", then "modernise it with shadcn,
with Linear as inspiration". So the vocabulary stays Slack's (a coloured sidebar,
`#` channels, DMs with presence, unread bold, a red badge, ⌘K to jump anywhere,
themes defined by a sidebar colour and an accent) and the rendering moves toward
Linear's: Inter, quieter greys, 28px rows, a content panel inset in the window
frame, hairline rings instead of borders, and motion that is quick and rare.

What the world gives each atom:

- **Type.** Inter Variable with `cv11`, `ss03` and tabular figures for times and
  counts (in Markdown tables, only cells that are numbers), on a 13px interface base. Messages are 14px with a 1.55 line height
  (the person can set 13 to 16). Paths, commands and code are JetBrains Mono.
- **Colour.** A theme is two colours, a sidebar and an accent, as in Slack's
  theme picker. Everything else is derived from them (see Colours).
- **Rhythm.** Rows, not cards. An agent's turn reads like a chat message: your
  prompt, one "Worked 4m · Edited 3 files, ran 5 commands" line that expands, and
  the answer. Cards appear only where a block is a self-contained object: the
  digest of a long reply, the standup, a dialog.

**Signature: the long run read as a sentence.** A forty-step agent run collapses
to one line, "Worked 1h 32m · Edited 16 files, ran 9 commands", and a long final
reply leads with Flock's own two-line digest in a tinted card, with "Read the full
reply · 1,240 words" one click away. You can catch up on ten agents in the time
it takes to read ten headlines, and nothing is hidden.

**Mirror test.** A neighbouring agent-manager PRD lands on a dark dashboard with
neon status chips, a kanban of agent cards and a terminal font. Flock is a light
(or system-dark), aubergine, message-first workspace in a humanist sans, with no
cards as layout and no terminal costume.

### Modes per surface

| Surface | Mode | What that means here |
| --- | --- | --- |
| Inbox, DMs, channels, Shepherd, #standup | Operate | Familiar chat patterns, dense and quiet; the brand lives in the details. |
| ⌘K search, new agent, rename, set photo | Operate | Keyboard first, opens instantly, Escape closes. |
| Settings | Operate | One page per topic, live preview, nothing to save. |
| `web/` landing page | Persuade | A screenshot of the app's Shepherd DM is the hero; download on the first screen. |

## Colours

Posture: **committed**. The sidebar colour fills the sidebar and the window frame
around the inset panel (about a fifth of the window). Everything else is
restrained, and the accent is reserved for the one primary action, links, focus
and selection.

**Derivation.** `ui/src/lib/theme.ts` turns a `ThemeDef` (sidebar, accent and
Slack's optional selected, selected-text, presence and badge colours) into every
token in OKLCH with culori:

- Neutrals take the sidebar's hue at chroma 0.002 to 0.016, so a Moss theme gets
  green-tinted greys and Ember gets warm ones. Nothing is pure white or black.
- Every foreground is pushed along its own lightness ramp by `legible()` until it
  measures 4.5:1 against every surface it renders on (the pane, the muted fill
  and raised cards), and filled colours are pushed by `fillFor()` until their
  text measures 4.5:1. A custom theme therefore can't produce unreadable text.
- The sidebar can be "coloured" (Slack) or "neutral" (Linear: the pane's own
  greys, with the accent kept for selection).

**Presets.** Flock (aubergine `#3d1d3e`, green `#007650`), Aubergine (Slack's
classic values, including its blue selection and red badge), Midnight, Moss,
Ember, Slate, Ocean, Mono, and three light sidebars: Sand, Arctic and Blossom.
Custom themes are edited swatch by swatch with a hex field, and themes import
and export as Slack's comma-separated theme string, so a theme pasted from a
Slack workspace works.

**Roles (Flock preset, light; dark values in the front matter).**

- **Primary, green `#017650`.** Send, Create, Start agent. `#fcfbfc` on it
  measures 5.5:1. Hover goes 4% darker.
- **Sidebar `#3d1d3e`.** Names are `sidebar-muted` and unread names are bold
  `sidebar-foreground`; the selected row is `sidebar-selected`.
- **Presence and state.** Each state has its own shape as well as its colour: a
  solid green dot while working, an amber diamond when it is waiting on you, a red
  dot with a cross when it stopped on an error, and a hollow ring when idle. The
  dot carries the state's name for screen readers, the header pill says it in
  words, and the inbox groups by it. One name per state everywhere: "Working",
  "Needs you", "Stopped on an error", "Idle".
- **Needs you, `warning-tint`** behind the question an agent is waiting on, with
  `on-warning-tint` text (7.6:1).
- **Badge, red `#d73337`** with `#fcfbfc`: 4.60:1, the lowest measured pair in
  the app. A screen reader hears ", 1 waiting on you", not "Inbox1".
- **Avatars.** Claude Code clay, Codex graphite and Copilot indigo, each with its
  own mark. Any agent, channel or Shepherd can have a custom photo instead; photos
  get a 1px 10% outline.

## Typography

- **Inter Variable** (OFL, bundled): 400 for text, 500 for controls, 600 for
  names and titles. Nothing is set in capitals or letter-spaced; sidebar sections
  ("Starred", "Channels", "Direct messages") are sentence case.
- **The 13px base.** `html { font-size: 13px }`, so Tailwind's rem spacing is
  scaled to a desktop app. The text steps are pinned in px so the smaller root
  doesn't shrink them: `text-xs` is 12px, `text-sm` 13px and `text-base` 14px.
  Nothing a person reads is below 12px; only count badges, kbd hints and avatar
  initials sit at 11px. Geometry that must line up with native chrome (the
  48pt header and the 80pt traffic-light inset) is in px divided by the page
  zoom (`--head`, `--lights-w`), so headers stay centred on the traffic lights at
  every ⌘+/⌘− zoom level.
- **Messages** render through a sanitised Markdown pipeline (GFM, highlight.js,
  `rehype-sanitize`): headings at 1.2/1.1/1em, tables, task lists, callouts,
  copyable code blocks, file paths as chips that open in the editor, and
  `@agent` mentions as chips with the agent's avatar.

## Layout

- **Window.** A transparent-titlebar `NSWindow` hosting one `WKWebView`. The
  sidebar (248pt, resizable from 200 to 380, collapsible with ⌃⌘S) sits on the
  frame colour, and the content is an inset panel with a 12pt radius and a
  hairline ring. In fullscreen the panel goes edge to edge.
- **Header.** 48pt, with the title, a one-line status ("1 needs you · 3
  working") and, on the right, at most two actions.
- **Measure.** Conversations are capped at a 760px column, centred.
- **Split.** Any conversation can open beside another ("Open beside" in its
  menu). Mission control opens Shepherd beside whatever you're reading.
- **Layouts (Settings → Layout).** Slack (coloured sidebar, one conversation),
  Linear (neutral sidebar, compact rows, agents grouped by project), Mission
  control (grouped by state with previews, Shepherd beside) and Focus (sidebar
  tucked away, 15px messages, no inset). Each is a starting point; density,
  grouping, previews, inset, message size and the sidebar's sections can each be
  changed afterwards, and sections can be reordered or hidden.
- **Targets.** The app is pointer-first and dense: 28pt rows and controls (the
  macOS regular size), with hover rows filling the full width. The minimum
  window is 720×480.

## Elevation & Depth

- The panel sits on the frame with a 1px dark ring at 30%.
- Cards and inputs use a 1px ring at 8% plus a 1px shadow at 4% over a
  transparent border. Menus, popovers and dialogs use the same ring plus a
  `0 12px 32px` float shadow.
- Real borders appear only on dividers, inputs and the composer.
- The dialog scrim is the backdrop at 10%, with no blur, so the conversation
  stays legible behind ⌘K.
- A pick-one card (theme, layout, provider) shows it is chosen the same way
  everywhere: a 2px primary ring and a check.

## Shapes

Avatars 4–5pt at 16–20pt, 8pt at 32pt; rows and controls 6pt; cards 8pt;
composer, dialogs and the inset panel 12pt. The composer's send button is 6pt
inside a 12pt box with 6pt of padding, so the radii stay concentric.

## Components

- **Sidebar row.** 28pt, avatar or `#`, the name (renamed names win), then a
  presence dot or a badge. Unread rows are bold. Rows that Shepherd started carry
  a small tinted Shepherd tile with the tooltip "Started by Shepherd". Every row
  has the same right-click menu: Open beside, Rename, Set photo, Star, Mute, Copy
  resume command, Reveal folder, and Hide from sidebar.
- **Inbox.** Agents grouped by state in this order: Needs you, Stopped on an
  error, Working, Finished. Each row shows the agent's own last line.
- **Day pills.** Each day's messages are their own section, so a sticky
  "Today" pill only sticks within its day and pills never stack.
- **Turn.** Your prompt, the WorkSummary line (live: "Working 2m · Editing
  cart.ts" with a slow spinner), then the answer. A long answer leads with the
  digest card.
- **Composer.** Return sends, Shift-Return adds a line, and a message sent to a
  busy agent waits above the composer ("1 message waiting until Passkey sign-in finishes") and can be cancelled. When the session is
  open in a terminal, Flock types into that terminal (Terminal.app and iTerm2 by
  Apple Events, tmux by `send-keys`, WezTerm and kitty by their CLIs). For
  terminals that can't be scripted (Ghostty, Warp, Alacritty, an editor's panel)
  the composer offers **Continue here**, which resumes the session in Flock.
- **Shepherd.** A pinned DM above the channels. It runs as a Claude Code (or
  Codex or Copilot) session in `~/.config/flock/shepherd` with the `flock` CLI on
  its path, so it can list, read, start, message, wait on, stop, rename and hide
  agents, post a standup and notify you. It can also edit Flock's interface (the
  `ui/` source, or `custom.css` and `custom.js` for a lighter touch) and reload it.
  A periodic check-in lets it act without being asked; its standing orders are
  editable in Settings.
- **#standup.** At the scheduled time (or on demand) each active agent's turns
  since the last standup are summarised as Done, Now and Blocked.
- **Project channels.** One per working folder, listing finished results newest
  first. There is no approval step; full-auto work doesn't need one.
- **⌘K search.** Searches agent names, renamed titles, projects, every message,
  and the files each agent touched, ranked with matches highlighted, plus
  actions ("New Claude Code agent", "Open settings", "Theme: Ocean").

## Motion

- Tokens: `--dur-fast` 150ms, `--dur` 200ms, `--dur-slow` 300ms, with
  `--ease-out: cubic-bezier(0.23, 1, 0.32, 1)`. Exits are faster than entries.
- Menus, popovers and selects: 150ms in and 100ms out, from their trigger
  (`--transform-origin`). Dialogs: 200ms in and 150ms out, centred, because a
  modal belongs to the window, not a trigger. Tooltips: a 500ms intent delay, then
  150ms in and 75ms out at a 0.98 scale.
- Presses scale to 0.96 over 150ms, only under `motion-safe`, never when disabled.
- The one authored moment: a new message rises 12px with a 4px blur over 300ms.
  Under reduced motion it only fades.
- Nothing animates when you switch conversations, send, or move the selection
  with the keyboard. The sidebar and split resize update live while dragging,
  with no easing.
- Indeterminate spinners (2.4s, `animate-spin-slow`) only run under
  `motion-safe`. The working dot doesn't pulse: the spinner and the shimmer on the
  live step already say it is working, and a dot that loops forever is noise.

## Flexibility

- **Rename, hide and photo** for every DM, channel and Shepherd, from the
  context menu, the header or `flock rename|hide|show`.
- **Mod API.** `window.flock` exposes `state`, `route`, `navigate`, `prefs`,
  `setPrefs`, `on(event)`, `toast`, `command` (adds a ⌘K command), `theme` (adds a
  theme), and `call`/`act` for any bridge method. `~/.config/flock/custom.css` and `custom.js` load after the app
  and reload with `flock ui reload`.

## The site

`web/` is a Persuade surface in the same world. It uses the same aubergine band,
green primary and Inter (variable, `cv11` and `ss03`), with semibold headings
tracked in: display -0.035em at a 1.04 line height, headlines -0.025em.

- **Pictures are the product.** Every image is a screenshot of the real
  interface on demo data, in light and dark, swapped with
  `prefers-color-scheme` through `<picture>`. An earlier HTML replica of the
  window was dropped: it drifted from the app and took nearly 2,000 lines to
  maintain.
- **Depth.** Shots on the page take `shadow-window`. Shots on the aubergine band
  take `shadow-shot-band`, which adds a light 2px hairline outside the dark ring,
  because the band is the same colour as the app's sidebar and the window's edge
  would otherwise disappear into it.
- **The one authored moment** is the hero's staged entrance (`.arrive`): the
  headline, the line and buttons, then the screenshot, 100ms apart, each rising
  12px with a 4px blur over 300ms. Under reduced motion they only fade.
- **The OG image** is drawn in the same world with Satori: the mark, the
  headline, and Shepherd's status table. Satori can't read CSS variables, so its
  colours come from `lib/design.ts`.
- **The 404** is a channel that doesn't exist, answered by Flock.
- **Lowest contrast pair on the site:** muted text `#676167` on the surface band
  `#f4f2f4`, 5.41:1 (light). In dark it is the primary button, `#fdfcfd` on
  `#017650`, 5.53:1. Measured at 1440 and 390 on `/` and the 404.
- **Keyboard.** All ten Tab stops on `/` have a name and a ring, starting with a
  skip link. The two scrollable code blocks are focusable.

## Do's and Don'ts

- Do keep every agent a direct message and every finished answer in its project
  channel.
- Do let the agent's own words lead. Flock's digest is labelled "Flock's
  summary", only appears on replies over 200 words, never on Shepherd's (it
  already writes for you), and is one click from the original.
- Do keep the accent for the one primary action per surface.
- Do render agent output as sanitised Markdown. Don't render raw HTML from an
  agent: it is untrusted input in a page that can drive your terminals.
- Don't use cards as layout, eyebrows, gradient text or emoji as icons.

## Verification notes

- **Renders.** 28 states captured from the demo data at 1440, 1024 and 768
  (`npm run dev` in `ui/` serves the same UI against a mock bridge), light and dark: inbox, sidebar at 2x, Shepherd, DMs, digest, needs-you
  and error turns, standup, project channel, all four Settings pages, search
  (empty and with a query), new agent, split, collapsed sidebar, Linear layout,
  the context menu and the Changes dialog.
- **Lowest contrast pair.** The badge count, `#fcfbfc` on `#d73337`, 4.60:1.
  Subtle text (times, counts) is 5.0:1 on the pane in light and 5.29:1 in dark.
  Measured with `contrast.mjs` in both schemes on every route and on the Sand,
  Arctic, Blossom, Aubergine, Midnight and Mono themes, zero failures. Text that
  sits below a scrolled panel's clip is measured against the frame and flagged;
  those are false positives.
- **Keyboard.** All 30 Tab stops on the inbox have a name and draw a ring. The
  sidebar and split resize handles draw a 2px accent line on focus, instantly,
  and move with the arrow keys. Escape closes search, dialogs and menus.
- **Review.** A fresh-eyes reviewer gave round 1 fifteen findings, all fixed, and
  round 2 a **ship** verdict. Its one LOW (icons in search results sized by a
  parent selector) is fixed.
- **Known lint findings.** sloplint gate 20 (no Hallmark stamp) is hallmark's own
  bookkeeping. On the site, WARN 54 (section labelled by a component) is a false
  positive because `Intro` and `Copy` render the `h2` the section points at. WARN
  58 on the 11-word headline is deliberate: the two sentences are the product. WARN F1 on the "Group by"
  label is a false positive (it labels a Select). The motion scan scores 83: its
  "Dialog has no transition" finding on ⌘K is a false positive (it uses
  `DialogContent`, which fades and scales), "dialog grows from its centre" is
  deliberate, and the tooltip delay lives on the provider.
