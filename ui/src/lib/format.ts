import type { AgentState, Provider, Step, Thread } from "./types"

export const providerName: Record<Provider, string> = { claude: "Claude Code", codex: "Codex", copilot: "Copilot" }
export const providerShort: Record<Provider, string> = { claude: "Claude", codex: "Codex", copilot: "Copilot" }

export const stateLabel: Record<AgentState, string> = {
  working: "Working",
  needsYou: "Needs you",
  idle: "Idle",
  failed: "Stopped on an error",
}

const MIN = 60_000
const HOUR = 60 * MIN
const DAY = 24 * HOUR

export function ago(at: number | undefined, now: number): string {
  if (!at) return ""
  const d = Math.max(0, now - at)
  if (d < MIN) return "now"
  if (d < HOUR) return `${Math.floor(d / MIN)}m`
  if (d < DAY) return `${Math.floor(d / HOUR)}h`
  if (d < 7 * DAY) return `${Math.floor(d / DAY)}d`
  return new Date(at).toLocaleDateString(undefined, { month: "short", day: "numeric" })
}

export function agoLong(at: number | undefined, now: number): string {
  if (!at) return ""
  const d = Math.max(0, now - at)
  if (d < MIN) return "just now"
  if (d < HOUR) return plural(Math.floor(d / MIN), "minute") + " ago"
  if (d < DAY) return plural(Math.floor(d / HOUR), "hour") + " ago"
  if (d < 2 * DAY) return "yesterday"
  return `${Math.floor(d / DAY)} days ago`
}

export function clock(at: number): string {
  return new Date(at).toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" })
}

export function dayLabel(at: number, now: number): string {
  const a = new Date(at)
  const n = new Date(now)
  const start = (d: Date) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
  const diff = Math.round((start(n) - start(a)) / DAY)
  if (diff === 0) return "Today"
  if (diff === 1) return "Yesterday"
  if (diff < 7) return a.toLocaleDateString(undefined, { weekday: "long" })
  return a.toLocaleDateString(undefined, { weekday: "long", month: "long", day: "numeric" })
}

export function duration(ms: number): string {
  if (ms < MIN) return `${Math.max(1, Math.round(ms / 1000))}s`
  if (ms < HOUR) return `${Math.round(ms / MIN)}m`
  const h = Math.floor(ms / HOUR)
  const m = Math.round((ms % HOUR) / MIN)
  return m ? `${h}h ${m}m` : `${h}h`
}

export function plural(n: number, word: string, many?: string) {
  return `${n} ${n === 1 ? word : many ?? word + "s"}`
}

export function tildePath(path: string, home: string) {
  return home && path.startsWith(home) ? "~" + path.slice(home.length) : path
}

export function fileName(path: string) {
  return path.split("/").filter(Boolean).pop() ?? path
}

/// "Edited 3 files, ran 12 commands and read 9 files": what a stretch of work amounted to.
export function caption(steps: Step[]): string {
  const files = (k: Step["kind"]) => new Set(steps.filter((s) => s.kind === k).map((s) => s.path ?? s.label)).size
  const count = (k: Step["kind"]) => steps.filter((s) => s.kind === k).length
  const parts: string[] = []
  const edits = files("edit")
  const runs = count("run")
  const reads = files("read")
  const searches = count("search")
  const web = count("web")
  const delegated = count("delegate")
  if (edits) parts.push(`edited ${plural(edits, "file")}`)
  if (runs) parts.push(`ran ${plural(runs, "command")}`)
  if (reads) parts.push(`read ${plural(reads, "file")}`)
  if (searches) parts.push(searches === 1 ? "searched once" : `searched ${searches} times`)
  if (web) parts.push(`looked up ${plural(web, "page")}`)
  if (delegated) parts.push(`handed off ${plural(delegated, "task")}`)
  const rest = steps.length - edits - runs - reads - searches - web - delegated
  if (!parts.length) return rest > 0 ? plural(steps.length, "step") : ""
  const text = parts.length > 1 ? parts.slice(0, -1).join(", ") + " and " + parts[parts.length - 1] : parts[0]
  return text[0].toUpperCase() + text.slice(1)
}

export function initials(name: string) {
  const words = name.replace(/[^\p{L}\p{N}\s]/gu, " ").split(/\s+/).filter(Boolean)
  return ((words[0]?.[0] ?? "?") + (words[1]?.[0] ?? "")).toUpperCase()
}

/// How urgently an agent wants you: needs you, failed, working, then the rest.
export function attention(t: Thread) {
  return t.state === "needsYou" ? 0 : t.state === "failed" ? 1 : t.state === "working" ? 2 : 3
}

export const isMac = /Mac/.test(navigator.platform)
export const mod = isMac ? "⌘" : "Ctrl"
