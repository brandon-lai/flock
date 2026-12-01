// Everything the interface knows, in one snapshot. Components read slices with `useStore`.
import { useEffect, useState, useSyncExternalStore } from "react"
import { toast } from "sonner"
import { act, call, emit, native, onEvent } from "./bridge"
import { derive, presets, type SidebarStyle, type ThemeDef } from "./theme"
import type { AppState, BridgeEvent, Route, Transcript } from "./types"

export type GroupBy = "none" | "project" | "provider" | "state"
export type SortBy = "attention" | "recent" | "name"
export type Density = "compact" | "comfortable" | "roomy"
export type SectionId = "starred" | "channels" | "dms"

export interface UiPrefs {
  theme: string
  themes: ThemeDef[]
  appearance: "system" | "light" | "dark"
  sidebarStyle: SidebarStyle
  density: Density
  messageSize: number
  groupBy: GroupBy
  sortBy: SortBy
  sections: SectionId[]
  collapsed: Record<string, boolean>
  sidebarWidth: number
  sidebarCollapsed: boolean
  previews: boolean
  work: "summary" | "expanded"
  sendWith: "enter" | "cmdEnter"
  inset: boolean
  split: string | null
  splitSize: number
  route: Route | null
  layout: string
}

export const defaultPrefs: UiPrefs = {
  theme: "flock",
  themes: [],
  appearance: "system",
  sidebarStyle: "colored",
  density: "comfortable",
  messageSize: 14,
  groupBy: "none",
  sortBy: "attention",
  sections: ["starred", "channels", "dms"],
  collapsed: {},
  sidebarWidth: 248,
  sidebarCollapsed: false,
  previews: false,
  work: "summary",
  sendWith: "enter",
  inset: true,
  split: null,
  splitSize: 42,
  route: null,
  layout: "slack",
}

/// Whole-window arrangements, like herdr’s layouts. Each one only sets prefs, so any of them can be tuned after.
export const layouts: { id: string; name: string; note: string; prefs: Partial<UiPrefs> }[] = [
  { id: "slack", name: "Slack", note: "Coloured sidebar, one conversation at a time.", prefs: { sidebarStyle: "colored", density: "comfortable", groupBy: "none", previews: false, inset: true, split: null } },
  { id: "linear", name: "Linear", note: "Quiet sidebar, tighter rows, agents grouped by project.", prefs: { sidebarStyle: "neutral", density: "compact", groupBy: "project", previews: false, inset: true, split: null } },
  { id: "control", name: "Mission control", note: "Agents grouped by state with previews, Shepherd open beside.", prefs: { sidebarStyle: "colored", density: "comfortable", groupBy: "state", previews: true, inset: true, split: "boss" } },
  { id: "focus", name: "Focus", note: "Sidebar tucked away and a larger reading size.", prefs: { sidebarCollapsed: true, messageSize: 15, inset: false, split: null } },
]

export type Dialog =
  | { kind: "search"; query?: string }
  | { kind: "new"; provider?: string; folder?: string; prompt?: string }
  | { kind: "rename"; key: string; name: string; placeholder: string }
  | { kind: "changes"; id: string; turn?: string }
  | { kind: "orders" }
  | null

export interface ModCommand {
  id: string
  title: string
  keywords?: string
  run(): void
}

interface Snap {
  state: AppState | null
  transcripts: Record<string, Transcript>
  route: Route
  back: Route[]
  forward: Route[]
  prefs: UiPrefs
  booted: boolean
  failed: string | null
  fullscreen: boolean
  css: string
  dialog: Dialog
  /// The app clock minus this machine’s; the demo runs on a fixed date.
  skew: number
  commands: ModCommand[]
  /// A message to scroll to once its conversation renders.
  reveal: { threadId: string; itemId?: string; turnKey?: string } | null
}

let snap: Snap = {
  state: null,
  transcripts: {},
  route: { kind: "inbox" },
  back: [],
  forward: [],
  prefs: defaultPrefs,
  booted: false,
  failed: null,
  fullscreen: false,
  css: "",
  dialog: null,
  skew: 0,
  commands: [],
  reveal: null,
}

const subs = new Set<() => void>()
const subscribe = (fn: () => void) => {
  subs.add(fn)
  return () => subs.delete(fn)
}

export function get() {
  return snap
}

export function set(patch: Partial<Snap> | ((s: Snap) => Partial<Snap>)) {
  snap = { ...snap, ...(typeof patch === "function" ? patch(snap) : patch) }
  for (const fn of subs) fn()
}

export function useStore<T>(sel: (s: Snap) => T): T {
  return useSyncExternalStore(subscribe, () => sel(snap))
}

export const now = () => Date.now() + snap.skew

/// Re-renders relative times twice a minute.
export function useNow(every = 30_000) {
  const [, tick] = useState(0)
  useEffect(() => {
    const t = setInterval(() => tick((n) => n + 1), every)
    return () => clearInterval(t)
  }, [every])
  return now()
}

// MARK: Routing

export function routeKey(r: Route): string | null {
  if (r.kind === "dm") return r.id
  if (r.kind === "channel") return r.key
  if (r.kind === "boss") return "boss"
  return null
}

const same = (a: Route, b: Route) => JSON.stringify(a) === JSON.stringify(b)

export function navigate(route: Route, opts: { replace?: boolean } = {}) {
  const s = snap
  if (route.kind === "dm" && s.state?.boss.threadId === route.id) route = { kind: "boss" }
  if (same(route, s.route)) return
  set({
    route,
    back: opts.replace ? s.back : [...s.back.slice(-40), s.route],
    forward: opts.replace ? s.forward : [],
    dialog: null,
  })
  afterRoute(route)
}

export function goBack() {
  const s = snap
  const prev = s.back[s.back.length - 1]
  if (!prev) return
  set({ route: prev, back: s.back.slice(0, -1), forward: [s.route, ...s.forward] })
  afterRoute(prev)
}

export function goForward() {
  const s = snap
  const next = s.forward[0]
  if (!next) return
  set({ route: next, forward: s.forward.slice(1), back: [...s.back, s.route] })
  afterRoute(next)
}

function afterRoute(route: Route) {
  const key = routeKey(route)
  void call("focus", { key })
  if (route.kind !== "settings") savePrefs({ route })
}

export function openDialog(d: Dialog) {
  set({ dialog: d })
}

// MARK: Transcripts

const inflight = new Map<string, Promise<void>>()

export function loadTranscript(id: string, opts: { earlier?: boolean; force?: boolean } = {}) {
  if (!opts.force && !opts.earlier && snap.transcripts[id]) return Promise.resolve()
  const running = inflight.get(id)
  if (running && !opts.earlier) return running
  const p = call<Transcript>("transcript", { id, earlier: !!opts.earlier })
    .then((t) => {
      if (t && Array.isArray(t.items)) set((s) => ({ transcripts: { ...s.transcripts, [id]: t } }))
    })
    .finally(() => inflight.delete(id))
  inflight.set(id, p)
  return p
}

// MARK: Prefs and theme

let saveTimer: ReturnType<typeof setTimeout> | undefined

export function savePrefs(patch: Partial<UiPrefs>) {
  const prefs = { ...snap.prefs, ...patch }
  set({ prefs })
  applyTheme(prefs)
  clearTimeout(saveTimer)
  saveTimer = setTimeout(() => void call("ui", { prefs: snap.prefs }), 400)
}

export function allThemes(p: UiPrefs = snap.prefs) {
  return [...presets, ...p.themes]
}

export function currentTheme(p: UiPrefs = snap.prefs): ThemeDef {
  return allThemes(p).find((t) => t.id === p.theme) ?? presets[0]
}

const media = window.matchMedia("(prefers-color-scheme: dark)")
let lastChrome = ""

export function applyTheme(p: UiPrefs = snap.prefs) {
  const mode = p.appearance === "system" ? (media.matches ? "dark" : "light") : p.appearance
  const d = derive(currentTheme(p), mode, p.sidebarStyle)
  const root = document.documentElement
  let el = document.getElementById("flock-theme")
  if (!el) {
    el = document.createElement("style")
    el.id = "flock-theme"
    document.head.appendChild(el)
  }
  const extra = { "msg-size": `${p.messageSize}px`, "sidebar-w": `${p.sidebarWidth}px` }
  // Tripled so the derived theme outranks the stylesheet's `:root[data-theme="dark"]` fallbacks.
  el.textContent = `:root:root:root{${Object.entries({ ...d.vars, ...extra }).map(([k, v]) => `--${k}:${v};`).join("")}}`
  root.dataset.theme = mode
  root.dataset.density = p.density
  root.dataset.sidebar = p.sidebarStyle
  const chrome = `${d.frameHex}|${d.frameDark}`
  if (native && chrome !== lastChrome) {
    lastChrome = chrome
    void call("chrome", { background: d.frameHex, dark: d.frameDark })
  }
}

media.addEventListener("change", () => applyTheme())

/// The app’s page zoom, so header geometry can stay in step with the traffic lights, which don’t zoom.
function setZoom(z?: number) {
  if (typeof z === "number" && z > 0) document.documentElement.style.setProperty("--zoom", String(z))
}

function applyCSS(css: string) {
  let el = document.getElementById("flock-custom")
  if (!el) {
    el = document.createElement("style")
    el.id = "flock-custom"
    document.head.appendChild(el)
  }
  el.textContent = css
}

// MARK: Events and boot

const commandHandlers: Record<string, () => void> = {
  settings: () => navigate({ kind: "settings" }),
  new: () => openDialog({ kind: "new" }),
  search: () => openDialog(snap.dialog?.kind === "search" ? null : { kind: "search" }),
  sidebar: () => savePrefs({ sidebarCollapsed: !snap.prefs.sidebarCollapsed }),
  "go:inbox": () => navigate({ kind: "inbox" }),
  "go:boss": () => navigate({ kind: "boss" }),
  "go:standup": () => navigate({ kind: "channel", key: "#standup" }),
  "unread:next": () => jumpUnread(1),
  "unread:prev": () => jumpUnread(-1),
  back: goBack,
  forward: goForward,
}

export function runCommand(name: string) {
  commandHandlers[name]?.()
}

/// The sidebar’s order, published by the sidebar so unread jumps follow what you see.
let sidebarOrder: string[] = []
export function setSidebarOrder(keys: string[]) {
  sidebarOrder = keys
}

function jumpUnread(dir: 1 | -1) {
  const s = snap.state
  if (!s) return
  const unread = new Set([...s.threads.filter((t) => t.unread && !t.hidden).map((t) => t.id), ...s.channels.filter((c) => c.unread).map((c) => c.key)])
  const order = sidebarOrder.filter((k) => unread.has(k))
  if (!order.length) return toast("You’re all caught up")
  const cur = routeKey(snap.route)
  const i = cur ? sidebarOrder.indexOf(cur) : -1
  const next = dir === 1 ? order.find((k) => sidebarOrder.indexOf(k) > i) ?? order[0] : [...order].reverse().find((k) => sidebarOrder.indexOf(k) < i) ?? order[order.length - 1]
  navigate(next.startsWith("#") ? { kind: "channel", key: next } : next === "boss" ? { kind: "boss" } : { kind: "dm", id: next })
}

function handle(e: BridgeEvent) {
  switch (e.type) {
    case "state":
      set({ state: e.state, skew: e.state.now - Date.now() })
      break
    case "transcripts":
      for (const id of e.ids) if (snap.transcripts[id] || isOpen(id)) void loadTranscript(id, { force: true })
      break
    case "navigate":
      navigate(e.route as Route)
      break
    case "command":
      runCommand(e.name)
      break
    case "toast":
      if (e.error) toast.error(e.text)
      else toast(e.text)
      break
    case "css":
      set({ css: e.css })
      applyCSS(e.css)
      break
    case "fullscreen":
      set({ fullscreen: e.on })
      break
    case "zoom":
      setZoom(e.value)
      break
  }
}

function isOpen(id: string) {
  const s = snap
  const boss = s.state?.boss.threadId
  return (s.route.kind === "dm" && s.route.id === id) || (s.route.kind === "boss" && boss === id) || s.prefs.split === id || (s.prefs.split === "boss" && boss === id)
}

export async function boot() {
  onEvent(handle)
  applyTheme()
  installModAPI()
  try {
    const hello = await call<{ state: AppState; ui: Partial<UiPrefs> | null; css: string; zoom?: number }>("hello")
    setZoom(hello.zoom)
    const prefs = { ...defaultPrefs, ...(hello.ui ?? {}) }
    set({ state: hello.state, skew: hello.state.now - Date.now(), prefs, booted: true, css: hello.css })
    applyTheme(prefs)
    applyCSS(hello.css)
    const route = prefs.route ?? { kind: "inbox" }
    set({ route })
    void call("focus", { key: routeKey(route) })
  } catch (e) {
    set({ failed: e instanceof Error ? e.message : String(e), booted: true })
  }
  window.dispatchEvent(new Event("flock:ready"))
}

// MARK: Mods: ~/.config/flock/custom.js runs in this page and can use window.flock.

function installModAPI() {
  const api = {
    version: 1,
    call: (method: string, params?: Record<string, unknown>) => call(method, params ?? {}),
    act: (method: string, params?: Record<string, unknown>) => act(method, params ?? {}),
    state: () => snap.state,
    route: () => snap.route,
    navigate: (r: Route) => navigate(r),
    prefs: () => snap.prefs,
    setPrefs: (p: Partial<UiPrefs>) => savePrefs(p),
    on: (fn: (e: BridgeEvent) => void) => onEvent(fn),
    toast: (text: string) => emit({ type: "toast", text }),
    command: (c: ModCommand) => set((s) => ({ commands: [...s.commands.filter((x) => x.id !== c.id), c] })),
    theme: (t: ThemeDef) => savePrefs({ themes: [...snap.prefs.themes.filter((x) => x.id !== t.id), t], theme: t.id }),
  }
  ;(window as unknown as { flock: typeof api }).flock = api
}
