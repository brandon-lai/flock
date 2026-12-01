// The demo, for a browser: the same JSON the app exports (`Flock --demo-json`), held in memory so every
// call that changes something visibly does. Nothing here runs inside Flock.
import { emit } from "./bridge"
import { providerShort } from "./format"
import type { AppState, ChatItem, Outcome, SearchHit, Thread, Transcript } from "./types"

interface Demo {
  state: AppState
  transcripts: Record<string, Transcript>
}

let demo: Demo | null = null
let loading: Promise<Demo> | null = null
let orders = "Keep every project moving. Tell me when something needs a decision, not when it’s going fine."

async function load(): Promise<Demo> {
  if (demo) return demo
  loading ??= fetch("./__demo.json")
    .then((r) => {
      if (!r.ok) throw new Error("No demo data. Run Flock --demo-json ui/.demo/demo.json")
      return r.json()
    })
    .then((d: Demo) => (demo = d))
  return loading
}

const done = (text?: string, id?: string): Outcome => ({ ok: true, text, id })
const fail = (error: string): Outcome => ({ ok: false, error })

function pushState() {
  if (demo) emit({ type: "state", state: structuredClone(demo.state) })
}

function thread(id: unknown): Thread | undefined {
  if (!demo || typeof id !== "string") return undefined
  if (id === "boss") return demo.state.threads.find((t) => t.boss)
  return demo.state.threads.find((t) => t.id === id || t.sessionId.startsWith(id))
}

function transcript(id: string): Transcript {
  demo!.transcripts[id] ??= { id, items: [], turns: [], startsMidway: false, digests: {} }
  return demo!.transcripts[id]
}

const prefsKey = "flock.ui"

export async function mockCall(method: string, p: Record<string, unknown>): Promise<unknown> {
  const d = await load()
  const s = d.state
  const key = (p.key ?? p.id) as string | undefined
  switch (method) {
    case "hello": {
      const saved = localStorage.getItem(prefsKey)
      return { state: s, ui: saved ? JSON.parse(saved) : null, native: false, css: "" }
    }
    case "state":
      return s
    case "agents":
      return s.threads.filter((t) => p.all || !t.hidden)
    case "transcript": {
      const t = thread(p.id)
      return t ? transcript(t.id) : fail("No such agent")
    }
    case "focus":
    case "read": {
      const k = p.key as string
      const t = thread(k)
      if (t) t.unread = false
      const c = s.channels.find((c) => c.key === k)
      if (c) c.unread = false
      pushState()
      return done()
    }
    case "send":
    case "reply": {
      const t = thread(p.id)
      const text = String(p.text ?? "").trim()
      if (!t || !text) return fail("Nothing to send")
      if (t.state === "working") {
        t.queued = [...t.queued, text]
        pushState()
        return done("Queued until it finishes")
      }
      const tr = transcript(t.id)
      const turn = `${t.sessionId}-t${tr.turns.length}`
      const at = s.now
      tr.items.push({ id: `${turn}-u`, kind: "user", at, text, steps: [], final: false, error: false, turn })
      tr.turns.push({ key: turn, prompt: text, started: at, files: [], commands: [], steps: 0, outcome: "running" })
      Object.assign(t, { state: "working", activity: "reading the request", updated: at, running: true })
      pushState()
      emit({ type: "transcripts", ids: [t.id] })
      setTimeout(() => {
        const reply: ChatItem = {
          id: `${turn}-a`, kind: "agent", at: at + 4000, steps: [], final: true, error: false, turn,
          text: "This is the demo, so nothing ran. In Flock, your message goes to the agent’s own session and its reply lands here.",
        }
        tr.items.push(reply)
        Object.assign(tr.turns[tr.turns.length - 1], { ended: at + 4000, final: reply.text, outcome: "completed" })
        Object.assign(t, { state: "idle", activity: undefined, running: false, lastAgentAt: at + 4000, preview: reply.text })
        pushState()
        emit({ type: "transcripts", ids: [t.id] })
      }, 2400)
      return done()
    }
    case "unqueue": {
      const t = thread(p.id)
      if (t) t.queued = []
      pushState()
      return done()
    }
    case "create": {
      const provider = p.provider as Thread["provider"]
      const folder = String(p.folder || "~/Code/demo")
      const project = folder.split("/").filter(Boolean).pop() ?? "demo"
      const sessionId = `demo-${Math.random().toString(16).slice(2, 10)}`
      const id = `${provider}:${sessionId}`
      const prompt = String(p.prompt ?? "")
      const t: Thread = {
        id, provider, sessionId, title: prompt.slice(0, 60) || "New agent", name: String(p.name || prompt.slice(0, 60) || "New agent"),
        customName: (p.name as string) || undefined, cwd: folder, project, projectPath: folder, created: s.now, updated: s.now,
        state: prompt ? "working" : "idle", live: true, host: "flock", preview: prompt, hidden: false, muted: false, starred: false,
        unread: false, boss: false, byBoss: false, running: !!prompt, pending: false, autonomy: p.autonomy as Thread["autonomy"],
        queued: [], resume: "", activity: prompt ? "starting" : undefined,
      }
      s.threads.unshift(t)
      if (prompt) {
        transcript(id).items.push({ id: `${id}-u`, kind: "user", at: s.now, text: prompt, steps: [], final: false, error: false, turn: `${sessionId}-t0` })
      }
      pushState()
      return done("Started", id)
    }
    case "stop":
    case "takeOver": {
      const t = thread(p.id)
      if (!t) return fail("No such agent")
      if (method === "stop") Object.assign(t, { state: "idle", running: false, activity: undefined, block: undefined })
      else Object.assign(t, { block: undefined, host: "flock", live: false })
      pushState()
      return done(method === "stop" ? "Stopped" : "It’s yours now")
    }
    case "rename": {
      const name = String(p.name ?? "").trim()
      if (key === "boss") s.boss.name = name || "Shepherd"
      const t = thread(key)
      if (t) {
        t.customName = name || undefined
        t.name = name || t.title
        if (t.boss) s.boss.name = name || "Shepherd"
      }
      const c = s.channels.find((c) => c.key === key)
      if (c) {
        c.customName = name || undefined
        c.name = name || (c.path?.split("/").pop() ?? c.key.slice(1))
      }
      pushState()
      return done()
    }
    case "hide": {
      const t = thread(key)
      if (t) t.hidden = p.hidden !== false
      const c = s.channels.find((c) => c.key === key)
      if (c) c.hidden = p.hidden !== false
      pushState()
      return done()
    }
    case "toggle": {
      const t = thread(key)
      const flag = p.flag as "muted" | "starred"
      if (t) t[flag] = typeof p.on === "boolean" ? p.on : !t[flag]
      pushState()
      return done()
    }
    case "avatar": {
      const url = p.data ? `data:image/png;base64,${p.data}` : undefined
      if (key === "me") s.me.avatar = url
      else if (key === "boss") s.boss.avatar = url
      const t = thread(key)
      if (t) t.avatar = url
      if (t?.boss) s.boss.avatar = url
      const c = s.channels.find((c) => c.key === key)
      if (c) c.avatar = url
      pushState()
      return done()
    }
    case "settings":
      Object.assign(s.settings, p.patch)
      pushState()
      return done()
    case "boss":
      Object.assign(s.boss, p.patch)
      pushState()
      return done()
    case "boss.orders":
      if (typeof p.text === "string") orders = p.text
      return done(orders)
    case "boss.reset":
      return done()
    case "ui":
      localStorage.setItem(prefsKey, JSON.stringify(p.prefs))
      return done()
    case "search":
      return search(d, String(p.q ?? ""), Number(p.limit ?? 40))
    case "standup":
      emit({ type: "navigate", route: { kind: "channel", key: "#standup" } })
      return done()
    case "projects": {
      const seen = new Map<string, { path: string; name: string; at: number }>()
      for (const t of s.threads) if (!t.boss && !seen.has(t.projectPath)) seen.set(t.projectPath, { path: t.projectPath, name: t.project, at: t.updated })
      return [...seen.values()]
    }
    case "changes": {
      const t = thread(p.id)
      return {
        title: t?.name ?? "Changes", project: t?.project ?? "",
        text: "diff --git a/src/auth/passkey.ts b/src/auth/passkey.ts\n--- a/src/auth/passkey.ts\n+++ b/src/auth/passkey.ts\n@@ -12,6 +12,14 @@ export async function verify(\n   const challenge = await store.take(id)\n-  if (!challenge) return null\n+  if (!challenge) {\n+    log.warn(\"passkey: challenge expired\", { id })\n+    return { ok: false, reason: \"expired\" }\n+  }\n",
        note: "The demo shows a sample diff.",
      }
    }
    case "approve": {
      const post = s.posts.find((x) => x.id === p.id)
      if (post) post.status = "approved"
      pushState()
      return done()
    }
    case "copy":
      await navigator.clipboard?.writeText(String(p.text ?? "")).catch(() => {})
      return done("Copied")
    case "pickFolder":
      return done("/Users/you/Code/new-project")
    case "notify":
      emit({ type: "toast", text: String(p.text ?? "") })
      return done()
    default:
      return done()
  }
}

function ranges(text: string, terms: string[]): [number, number][] {
  const low = text.toLowerCase()
  const out: [number, number][] = []
  for (const t of terms) {
    let i = low.indexOf(t)
    while (i >= 0 && out.length < 12) {
      out.push([i, t.length])
      i = low.indexOf(t, i + t.length)
    }
  }
  return out.sort((a, b) => a[0] - b[0])
}

function snippet(text: string, terms: string[]): { snippet: string; ranges: [number, number][] } {
  // Like the native index: Markdown syntax (links, tables, emphasis) is read as the words it shows.
  const flat = text
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/^\s*\|?\s*:?-{3,}.*$/gm, "")
    .replace(/[|*`#>]+/g, " ")
    .replace(/\s+/g, " ")
  const i = Math.max(0, flat.toLowerCase().indexOf(terms[0]))
  const start = Math.max(0, i - 50)
  const snip = (start > 0 ? "…" : "") + flat.slice(start, start + 160)
  return { snippet: snip, ranges: ranges(snip, terms) }
}

function search(d: Demo, raw: string, limit: number): SearchHit[] {
  let state: string | undefined
  let provider: string | undefined
  let project: string | undefined
  const terms: string[] = []
  for (const tok of raw.toLowerCase().split(/\s+/).filter(Boolean)) {
    const [k, v] = tok.split(":")
    if (v && k === "is") state = v === "waiting" || v === "needs" ? "needsyou" : v
    else if (v && k === "from") provider = v
    else if (v && k === "in") project = v
    else terms.push(tok.replace(/"/g, ""))
  }
  const hits: SearchHit[] = []
  const all = (s: string) => terms.every((t) => s.toLowerCase().includes(t))
  for (const t of d.state.threads) {
    if (state && t.state.toLowerCase() !== state) continue
    if (provider && t.provider !== provider) continue
    if (project && !t.project.toLowerCase().includes(project)) continue
    const head = `${t.name} ${t.title} ${t.project} ${t.branch ?? ""}`
    if (!terms.length || all(head)) {
      hits.push({
        id: `agent:${t.id}`, kind: "agent", threadId: t.id, title: t.name, titleRanges: ranges(t.name, terms),
        subtitle: `${providerShort[t.provider]} · ${t.project}`, snippet: t.preview, ranges: [], score: 100, at: t.updated,
      })
    }
    if (!terms.length) continue
    const tr = d.transcripts[t.id]
    let n = 0
    for (const it of tr?.items ?? []) {
      if (n >= 3) break
      const text = [it.text, ...it.steps.map((s) => `${s.label} ${s.detail ?? ""}`)].join(" ")
      if (!all(text)) continue
      n++
      const sn = snippet(text, terms)
      hits.push({
        id: `msg:${it.id}`, kind: it.kind === "user" ? "prompt" : "message", threadId: t.id, itemId: it.id, turnKey: it.turn,
        title: t.name, titleRanges: [], subtitle: `${providerShort[t.provider]} · ${t.project}`, ...sn, score: 50 - n, at: it.at,
      })
    }
    for (const turn of tr?.turns ?? []) {
      for (const f of turn.files) {
        if (!all(f)) continue
        const rel = f.startsWith(t.projectPath + "/") ? f.slice(t.projectPath.length + 1) : f
        hits.push({
          id: `file:${t.id}:${f}`, kind: "file", threadId: t.id, turnKey: turn.key, title: rel, titleRanges: ranges(rel, terms),
          subtitle: `${providerShort[t.provider]} · ${t.project}`, snippet: turn.prompt, ranges: ranges(turn.prompt, terms), score: 60, at: turn.ended ?? turn.started,
        })
      }
    }
  }
  return hits.sort((a, b) => b.score - a.score || (b.at ?? 0) - (a.at ?? 0)).slice(0, limit)
}
