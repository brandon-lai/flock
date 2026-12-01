// The contract with the Swift side (mac/Sources/Flock/Bridge.swift). Dates are milliseconds since 1970.

export type Provider = "claude" | "codex" | "copilot"
export type AgentState = "working" | "needsYou" | "idle" | "failed"
export type Host = "terminal" | "editor" | "flock" | "none"
export type Autonomy = "readOnly" | "edits" | "full"
export type StepKind = "edit" | "read" | "run" | "search" | "web" | "delegate" | "ask" | "plan" | "other"

export interface SendBlock {
  kind: "working" | "terminal" | "editor" | "notInstalled"
  /// The app the session is open in: "Terminal", "iTerm2", "VS Code"…
  label?: string
  /// Flock can type into that app for you.
  canType?: boolean
}

export interface Thread {
  id: string
  provider: Provider
  sessionId: string
  title: string
  /// What to call it: your name for it, else its title.
  name: string
  customName?: string
  cwd: string
  project: string
  projectPath: string
  branch?: string
  model?: string
  created: number
  updated: number
  state: AgentState
  live: boolean
  host: Host
  waitingFor?: string
  activity?: string
  tokens?: number
  preview: string
  hidden: boolean
  muted: boolean
  starred: boolean
  unread: boolean
  avatar?: string
  boss: boolean
  /// Started by the boss agent.
  byBoss: boolean
  running: boolean
  pending: boolean
  autonomy?: Autonomy
  block?: SendBlock
  queued: string[]
  lastAgentAt?: number
  resume: string
  error?: string
}

export interface Channel {
  key: string
  kind: "standup" | "project" | "review"
  name: string
  customName?: string
  path?: string
  hidden: boolean
  avatar?: string
  unread: boolean
  working: number
  agents: number
  badge: number
}

export interface Step {
  kind: StepKind
  label: string
  detail?: string
  path?: string
  failed: boolean
}

export interface ChatItem {
  id: string
  kind: "user" | "agent" | "work" | "note"
  at: number
  text: string
  steps: Step[]
  final: boolean
  error: boolean
  turn?: string
}

export interface Turn {
  key: string
  prompt: string
  started: number
  ended?: number
  final?: string
  files: string[]
  commands: string[]
  steps: number
  outcome: "running" | "completed" | "interrupted" | "failed"
}

export interface Digest {
  at: number
  headline: string
  summary: string
  refined: boolean
}

export interface Transcript {
  id: string
  items: ChatItem[]
  turns: Turn[]
  startsMidway: boolean
  recap?: string
  digests: Record<string, Digest>
}

export interface StandupEntry {
  threadId: string
  provider: Provider
  title: string
  project: string
  done: string[]
  moreDone: number
  files: number
  state: AgentState
  activity?: string
  blocker?: string
  lastActive: number
}

export interface StandupPost {
  id: string
  at: number
  since: number
  entries: StandupEntry[]
  manual: boolean
}

export interface Reply {
  id: string
  at: number
  text: string
  files: string[]
  fromAgent: boolean
}

export interface ReviewPost {
  id: string
  threadId: string
  provider: Provider
  project: string
  projectPath: string
  branch?: string
  title: string
  prompts: string[]
  headline: string
  summary: string
  final: string
  files: string[]
  commands: number
  steps: number
  started: number
  ended: number
  kind: "finished" | "question" | "failed"
  status: "open" | "approved" | "changesRequested"
  replies: Reply[]
  postedAt: number
  refined: boolean
  turnKeys: string[]
}

export interface StandupSchedule {
  enabled: boolean
  hour: number
  minute: number
  days: number[]
}

export interface Settings {
  standup: StandupSchedule
  days: number
  defaultProvider: Provider
  defaultAutonomy: Autonomy
  models: Record<string, string>
  notifyFinished: boolean
  notifyNeedsYou: boolean
  reviewChats: boolean
  refineSummaries: boolean
  backfillHours: number
  reviewChannel: boolean
}

export interface Boss {
  enabled: boolean
  name: string
  provider: Provider
  model?: string
  threadId?: string
  heartbeatMinutes: number
  lastHeartbeat?: number
  acts: boolean
  improveFlock: boolean
  sourcePath?: string
  devUI: boolean
  workspace: string
  avatar?: string
}

export interface AppState {
  demo: boolean
  loaded: boolean
  version: string
  me: { name: string; initials: string; avatar?: string }
  threads: Thread[]
  channels: Channel[]
  standups: StandupPost[]
  posts: ReviewPost[]
  settings: Settings
  boss: Boss
  installed: Provider[]
  paths: { config: string; home: string; workspace: string }
  summarizer: boolean
  nextStandup?: number
  /// The app’s clock (fixed in the demo).
  now: number
}

export interface SearchHit {
  id: string
  kind: "agent" | "project" | "message" | "prompt" | "file" | "command"
  threadId?: string
  projectPath?: string
  itemId?: string
  turnKey?: string
  title: string
  titleRanges: [number, number][]
  subtitle: string
  snippet: string
  ranges: [number, number][]
  score: number
  at?: number
}

export interface Outcome {
  ok: boolean
  text?: string
  error?: string
  id?: string
}

export interface ChangeSet {
  title: string
  project: string
  text: string
  note?: string
}

export type Route =
  | { kind: "inbox" }
  | { kind: "boss" }
  | { kind: "dm"; id: string }
  | { kind: "channel"; key: string }
  | { kind: "settings"; tab?: string }

export type BridgeEvent =
  | { type: "state"; state: AppState }
  | { type: "transcripts"; ids: string[] }
  | { type: "navigate"; route: Route }
  | { type: "command"; name: string }
  | { type: "toast"; text: string; error?: boolean }
  | { type: "css"; css: string }
  | { type: "fullscreen"; on: boolean }
  | { type: "zoom"; value: number }
