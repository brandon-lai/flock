---
version: alpha
name: Flock
description: >
  A Slack-style workspace where every Claude Code, Codex and Copilot thread on your
  Mac is a direct message, finished work lands in #review as a post you approve or
  answer in a thread, and #standup reports what each agent got done.
colors:
  primary: "#007650"
  primary-hover: "#005c3d"
  primary-tint: "#dffaec"
  on-primary: "#fdfcfd"
  aub-100: "#feecfe"
  aub-300: "#e2b1e2"
  aub-600: "#874689"
  aub-700: "#6b346d"
  aub-800: "#4f2550"
  aub-850: "#3d1d3e"
  aub-900: "#2f1730"
  aub-950: "#1f101f"
  aub-975: "#1a091b"
  gray-25: "#fdfcfd"
  gray-50: "#faf8fa"
  gray-100: "#f4f2f4"
  gray-150: "#ebe8eb"
  gray-200: "#e0dde0"
  gray-300: "#c7c2c7"
  gray-400: "#a69fa6"
  gray-500: "#857d85"
  gray-600: "#676167"
  gray-700: "#514b51"
  gray-800: "#3b363b"
  gray-850: "#2d2a2d"
  gray-900: "#232123"
  gray-950: "#171517"
  green-300: "#8bd7b2"
  green-500: "#009867"
  green-600: "#007650"
  green-800: "#00432c"
  blue-300: "#93caff"
  blue-600: "#0067ab"
  red-400: "#f9706a"
  red-600: "#b51f27"
  amber-100: "#fff0da"
  amber-200: "#f8d9aa"
  amber-400: "#d29418"
  amber-800: "#4c3200"
  amber-900: "#2f1e00"
  clay-600: "#a04218"
  indigo-600: "#5850bc"
  background: "#fdfcfd"
  surface: "#f4f2f4"
  on-surface: "#232123"
  on-surface-muted: "#676167"
  rule: "#e0dde0"
  link: "#0067ab"
  sidebar: "#3d1d3e"
  sidebar-rail: "#2f1730"
  on-sidebar: "#feecfe"
  on-sidebar-dim: "#e2b1e2"
  sidebar-selected: "#0067ab"
  presence: "#009867"
  badge: "#b51f27"
  needs-you: "#fff0da"
  on-needs-you: "#4c3200"
  open-tint: "#e9f0f7"
  focus-ring: "#0067ab"
  dark-background: "#171517"
  dark-surface: "#232123"
  dark-on-surface: "#f4f2f4"
  dark-on-surface-muted: "#a69fa6"
  dark-sidebar: "#1f101f"
  dark-sidebar-rail: "#1a091b"
  dark-link: "#93caff"
typography:
  display:
    fontFamily: Lato
    fontSize: 64px
    fontWeight: 900
    lineHeight: 1.02
    letterSpacing: -0.02em
  headline:
    fontFamily: Lato
    fontSize: 32px
    fontWeight: 900
    lineHeight: 1.15
    letterSpacing: -0.01em
  channel-title:
    fontFamily: Lato
    fontSize: 18px
    fontWeight: 900
    lineHeight: 1.2
  body-lg:
    fontFamily: Lato
    fontSize: 19px
    fontWeight: 400
    lineHeight: 1.5
  message:
    fontFamily: Lato
    fontSize: 15px
    fontWeight: 400
    lineHeight: 1.47
  sender:
    fontFamily: Lato
    fontSize: 15px
    fontWeight: 900
    lineHeight: 1.33
  sidebar-item:
    fontFamily: Lato
    fontSize: 15px
    fontWeight: 400
    lineHeight: 1.87
  meta:
    fontFamily: Lato
    fontSize: 12px
    fontWeight: 400
    lineHeight: 1.4
    fontFeature: "'tnum' 1"
  mono:
    fontFamily: SF Mono
    fontSize: 12px
    fontWeight: 400
    lineHeight: 1.5
rounded:
  pill: 9999px
  chip: 6px
  avatar: 8px
  avatar-sm: 4px
  control: 8px
  card: 8px
  composer: 8px
  sheet: 12px
  window: 12px
spacing:
  unit: 4px
  xs: 4px
  sm: 8px
  md: 16px
  lg: 20px
  xl: 32px
  section: 120px
  rail: 70px
  sidebar: 260px
  thread-pane: 400px
  avatar: 36px
  gutter: 56px
  target-web: 44px
  target-mac: 28px
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.control}"
    height: 28px
    padding: 12px
  button-primary-hover:
    backgroundColor: "{colors.primary-hover}"
  button-secondary:
    backgroundColor: "{colors.background}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.control}"
    height: 28px
    padding: 12px
  button-secondary-hover:
    backgroundColor: "{colors.surface}"
  sidebar:
    backgroundColor: "{colors.sidebar}"
    textColor: "{colors.on-sidebar-dim}"
  sidebar-item-selected:
    backgroundColor: "{colors.sidebar-selected}"
    textColor: "{colors.gray-25}"
    rounded: "{rounded.chip}"
  sidebar-item-hover:
    backgroundColor: "{colors.sidebar-rail}"
  badge:
    backgroundColor: "{colors.badge}"
    textColor: "{colors.gray-25}"
    rounded: "{rounded.pill}"
  message-row:
    backgroundColor: "{colors.background}"
    textColor: "{colors.on-surface}"
    padding: 8px
  message-row-hover:
    backgroundColor: "{colors.gray-50}"
  needs-you-row:
    backgroundColor: "{colors.needs-you}"
    textColor: "{colors.on-needs-you}"
  review-card:
    backgroundColor: "{colors.background}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.card}"
    padding: 12px
  reaction-pill:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.pill}"
    height: 24px
  reaction-pill-mine:
    backgroundColor: "{colors.primary-tint}"
    textColor: "{colors.green-800}"
  composer:
    backgroundColor: "{colors.background}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.composer}"
  avatar-claude:
    backgroundColor: "{colors.clay-600}"
    textColor: "{colors.gray-25}"
    rounded: "{rounded.avatar}"
    size: 36px
  avatar-codex:
    backgroundColor: "{colors.gray-800}"
    textColor: "{colors.gray-25}"
    rounded: "{rounded.avatar}"
    size: 36px
  avatar-copilot:
    backgroundColor: "{colors.indigo-600}"
    textColor: "{colors.gray-25}"
    rounded: "{rounded.avatar}"
    size: 36px
---

# Flock design

## Overview

**Scene.** An engineer at a desk with a long day of other work in front of them and
three to ten coding agents running on long tasks in terminals, editors and the
background. They don't watch the agents. They come back between meetings, at
lunch and first thing in the morning, and want to know what got done, what needs
an answer, and what is still going, then answer, approve and get back to work.
Office light by day, a dark room some evenings: Flock follows the system
appearance.

**Mechanism in one sentence.** Flock reads every agent's own session log, shows
each thread as a direct message you can keep talking in, and when an agent
finishes a stretch of work it posts the result to #review, where you approve it or
reply in a thread and the reply goes back to that agent.

**The world is pinned by the PRD: Slack.** The request says "style this after
slack as a general messages platform", so that wins outright and is rendered in
every atom. The audience knows that world by heart: an aubergine sidebar with a
workspace rail, channels with `#`, direct messages with presence dots, bold
sender names over 15px Lato, a day divider pill that sticks, a hover toolbar on
every message, reaction pills, "3 replies" under a post that opens a thread
pane on the right, a composer with a green send button, ⌘K to jump anywhere.
Flock uses the vocabulary, not the brand: no Slack logo, no Slack name, and its
own colour ramps (built in OKLCH, tinted, with no pure white) rather than
Slack's hex values.

What the world gives each atom:

- **Type.** Lato, the face Slack set its messages in for a decade, at 15px with
  a 1.47 line height. Sender names are Lato Black. Times are 12px with tabular
  figures. Code and paths are SF Mono.
- **Colour.** The classic aubergine theme: an aubergine sidebar, a blue selected
  row, a green presence dot, a red mention badge, a near-white message pane, and
  a green primary button. Needs-you messages get the pale amber background Slack
  gives a highlighted message.
- **Rhythm.** Rows, never cards, in the message list. Consecutive messages from
  the same sender collapse under one name, and the time moves into the gutter on
  hover. The only bordered blocks are the attachment-style review card and code.

**Signature: the #review post.** When an agent finishes, a message from that
agent appears in #review: a bold headline in the agent's words, a two-line
summary, a compact attachment with a left rule listing the files it touched and
the commands it ran, and a row of actions: **Approve** (green), **Reply in
thread**, **Show changes**, **Open in Terminal**. Approving adds a check-mark
reaction pill and dims the post to muted text (never opacity), leaving it in
place until you leave the channel so it doesn't vanish under the pointer;
replying opens the thread pane, sends your reply
to that agent, and the agent's next result threads under it as a reply. On the web
the same post is the hero, and clicking Approve or Reply works.

**Mirror test.** A neighbouring agent-manager PRD lands on a dark dashboard with
neon status chips, a kanban of agent cards and a terminal font. Flock is a
light, aubergine, message-first workspace in a humanist sans, with no cards as
layout and no terminal costume, because the PRD asked for a messages platform.

### Modes per surface

| Surface | Mode | What that means here |
| --- | --- | --- |
| Mac app (sidebar, channels, DMs, threads) | Operate | Familiar Slack patterns, dense, quiet; the brand lives in the details. |
| New message, ⌘K, agent profile | Operate | Slack's sheets and switcher, keyboard first. |
| Settings (Mac) | Operate | A stock macOS form with the system accent. |
| `/` landing (web) | Persuade | The product's own window is the hero; download on the first screen. |
| 404 (web) | Persuade | A channel that doesn't exist, in the same window. |

## Colors

Posture: **committed**. Aubergine fills the sidebar (about a fifth of the window),
and everything else is restrained. Ramps were generated in OKLCH with culori and
converted to hex for tooling: a tinted gray ramp (hue 326, chroma 0.002 to
0.014), aubergine (hue 326), green (162), blue (248), red (25), amber (78), plus
two avatar hues, clay (42) and indigo (282). Every text pair below was measured.

- **Primary, green-600 (#007650).** Approve, Send, Create. gray-25 on green-600
  measures 5.53:1; hover goes to green-700 (7.90:1). It is never decoration.
- **Sidebar, aub-850 (#3d1d3e)** with aub-900 for the workspace rail, the header
  and hover rows. Channel and DM names are aub-300 (8.05:1), unread names are
  aub-100 and bold (12.6:1). Dark appearance uses aub-950 and aub-975.
- **Selected row, blue-600 (#0067ab)** with gray-25 text, 5.82:1, as in the
  classic theme. Links are blue-600 on the pane (5.82:1) and blue-300 in dark
  (10.49:1). The focus ring is blue-600 in light and blue-300 in dark.
- **Presence, green-500.** A filled dot means the agent is working right now
  and a hollow ring means it isn't, so the shape carries the state, not the
  colour. A red badge with a count means it needs you; a stopped agent gets a
  red "!" badge. Tooltips, VoiceOver labels and the quick switcher spell the
  state out, so no state lives in a dot colour alone.
- **Pane.** gray-25 (#fdfcfd), never pure white. Text gray-900 (15.62:1), muted
  gray-600 (5.89:1, and 5.41:1 on the gray-100 hover row). gray-500 is 3.89:1
  and never carries text. Dark: gray-950 pane, gray-100 text (16.31:1), gray-400
  muted (7.03:1; 6.19:1 on gray-900).
- **Needs you, amber-100** behind the message, amber-800 text on the label
  (10.62:1). Dark: amber-900 with amber-200 (11.86:1). Amber marks only an
  open question in #review and the DM message an agent is waiting on, never
  a post that is merely new.
- **Open thread, blue-600 at 8%** (`open-tint`, #e9f0f7 on the pane): the post
  whose thread is open gets this neutral selected tint, not amber. "Sent back"
  and "Answered" are neutral pills; green stays for Approve.
- **Avatars.** Claude Code clay-600, Codex gray-800, Copilot indigo-600, each
  with a gray-25 glyph (6.24:1, 11.55:1, 6.24:1). Provider identity is the avatar
  colour plus its name; it is never the only signal.
- **Badge, red-600** with gray-25 (6.43:1).

Shadcn mapping on the web: `--background` gray-25, `--foreground` gray-900,
`--muted-foreground` gray-600, `--primary` green-600, `--primary-foreground`
gray-25, `--accent` gray-100, `--border` gray-200, `--ring` blue-600,
`--destructive` red-600, `--sidebar` aub-850. Dark tokens live on
`[data-theme="dark"]`.

The **Settings window uses the native system accent**. It is a stock macOS
window and should feel like one.

## Typography

- **Lato** (OFL, bundled in the app and loaded on the web): Regular, Bold and
  Black, plus Italic. Messages 15/22, sender names Black 15, channel title Black
  18, sidebar items 15 with a 28px row, meta 12 with tabular figures.
- **SF Mono** in the app and `ui-monospace` on the web for paths, commands and
  code blocks, at 12–13px.
- The web display size is fluid, 64px at 1440 and 40px at 390. The token records
  the maximum because the linter refuses `clamp()`.
- Nothing is set in capitals or letter-spaced. Sidebar section headers
  ("Channels", "Direct messages") are sentence case, as Slack sets them.

## Layout

- **App.** A 70pt workspace rail, a 260pt sidebar, the conversation, and an
  optional 400pt thread pane on the right. The conversation header is 49pt
  with the channel name, its topic and a search field that opens ⌘K.
- **Messages.** A 36pt rounded-square avatar in a 56pt gutter, sender and time
  on one line, text below. Day dividers are a rule with a centred pill that
  sticks under the header.
- **Web.** A 1200px max width. The hero is the app window, built in HTML from
  the same tokens, with the #review post live inside it.
- **Targets.** 44px on the web. The app uses 28pt controls (the macOS regular
  size) with rows at least 28pt tall, because it is pointer-first and dense.

## Elevation & Depth

- The window is flat. The sidebar is set off by colour, not shadow.
- The review card is the one bordered block: a 1px gray-200 border (a real
  border, because it reads as an attachment) and a 4px left rule in the agent's
  avatar colour.
- The hover toolbar, the ⌘K switcher and menus float: a ring of gray-900 at 8%
  plus `0 4px 12px` gray-900 at 12%, over a transparent border.

## Shapes

Avatars 8pt (4pt at 20pt), controls and the composer 8pt, sidebar rows 6pt
inside 8pt of sidebar padding, reaction pills fully round, sheets 12pt. The
composer's inner send button is 4pt inside an 8pt box with 4pt of padding, so
the radii stay concentric.

## Components

- **Sidebar row.** 28pt tall, 16pt left inset, `#` or avatar, name, then a
  presence dot or a badge on the right. Unread rows are bold aub-100. Muted
  rows are aub-300 at reduced emphasis and never badge.
- **Message row.** Hover fills gray-50 and shows the floating toolbar (react,
  reply in thread, open in terminal, more). Agent work between messages is one
  collapsed line ("Edited 3 files, ran 5 commands") that expands in place.
- **Review card.** Headline (Black 15), summary (2 lines), a bordered
  attachment listing the first three files with an "and N more" disclosure,
  the counts and duration, and the action row. On the web, Approve and the
  "Approved. Reopen" pill replace each other and keyboard focus follows. Status reads as a reaction pill:
  a check for approved, a speech bubble for "changes requested", and a thread
  footer "N replies, last reply 5m ago".
- **Standup message.** Posted by "Standup" at the scheduled time: a one-line
  headline ("4 agents shipped, 1 needs you"), then one section per agent with
  its avatar, Done, Now and Blocked.
- **Composer.** An 8pt rounded box with a 1px gray-300 border that darkens on
  focus. Return sends, Shift-Return adds a line. The send button turns green
  only when there is text. When an agent is open in a terminal or editor,
  the composer is replaced by a notice and an **Open in Terminal** button:
  Flock never types into someone else's live session.
- **Typing indicator.** "Claude Code is working · Editing cart.ts" under the
  last message, with three dots that fade in sequence (a fade only, under
  reduced motion).

## Motion

- Curve `--ease-out: cubic-bezier(0.23, 1, 0.32, 1)`, 150ms for presses and
  hovers, 200ms for the thread pane and sheets, 150ms exits.
- The one authored moment: a new #review post slides in 8pt and fades over
  200ms. Under reduced motion it only fades.
- Nothing animates on keyboard-driven or hundred-a-day actions: switching
  channels, sending, approving.
- Times read in minutes ("5m"), never ticking seconds.

## Do's and Don'ts

- Do keep every agent thread a direct message, and every finished result a
  #review post.
- Do say what an agent is doing in the typing line, in its own words.
- Do keep green for the one primary action per surface.
- Don't type into a session someone has open in a terminal or editor.
- Don't use cards as layout, eyebrows, gradient text or emoji as icons.
- Don't invent numbers on the web page. It shows the app, not metrics.

## Verification notes

- **Renders.** The Mac app renders every screen light and dark from demo data
  (`swift run Flock --snapshot <dir>`, 36 captures). The web page was captured
  at 1440, 768 and 390, light and dark, with the thread, the Changes dialog,
  the Terminal popover, an answered question, an approved post and the 404
  open. No element passes the viewport or the frame that holds it.
- **Lowest contrast pairs.** Web: blue-600 links on the open-thread tint,
  5.18:1 (#0067ab on #e9f0f7). Mac: gray-600 muted text on the gray-100 hover
  row, 5.41:1. Measured with `contrast.mjs` on every open state in both
  schemes, zero failures. The hero's message pane scrolls, so it was measured
  with its panes expanded: text scrolled out of that pane is clipped, and the
  tool otherwise measures it against the aubergine band behind the window.
- **Keyboard.** Every Tab stop on the page draws a ring and has a name. Escape
  closes the Changes dialog, the Terminal popover and the thread pane, and
  focus returns to the control that opened each. The button's `outline-none`
  was removed because in Tailwind 4 it cancelled the focus ring.
- **Known lint findings.** sloplint gate 20 (no Hallmark stamp) is hallmark's
  own bookkeeping. Its WARN 58 on the 11-word h1 is kept: the two lines are the
  product's thesis. The motion scan scores 84; its two "dropdown has no
  transition" findings (`ui/dialog.tsx`, `ui/popover.tsx`) are false positives,
  because both animate through Base UI's `data-starting-style` and
  `data-ending-style`, with opacity and a 0.96 scale over 200ms in and 150ms out.
- **Accepted.** The sticky "Today" pill sits over the text scrolling beneath
  it, as Slack's does. The live hero scrolls to the newest post as it arrives,
  so the top post can be partly scrolled off.
- **Review.** A fresh-eyes reviewer with no build context gave round 1 a
  `fix` verdict with 12 findings. All 12 were fixed on the Mac and the web,
  and round 2 returned `ship`. Its two LOW notes were fixed after that:
  - In a narrow thread pane the branch drops to its own line (with a tooltip)
    instead of shrinking to "fix…ch".
  - The file disclosure reads "Show fewer" when open on both platforms.
    Message text keeps "Show less", because files are counted and text isn't.
- **Production.** https://flock-flame.vercel.app was probed live at 1440 and
  390: no sideways scroll and no spill. Its 30 Tab stops all draw a ring and
  have a name.
