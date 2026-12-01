import { useEffect, useMemo, useRef, useState, type ReactNode } from "react"
import { Command as CommandPrimitive } from "cmdk"
import {
  ArrowRight, Check, ChevronDown, Columns2, FileText, FolderOpen, Hash, Inbox, MessageSquare, Palette, PanelLeft, Plus, Search, Send, Settings, SquareTerminal, User,
} from "lucide-react"
import { Avatar, ProviderMark } from "@/components/avatar"
import { Button } from "@/components/ui/button"
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import { Field, FieldDescription, FieldLabel } from "@/components/ui/field"
import { Input } from "@/components/ui/input"
import { Kbd } from "@/components/ui/kbd"
import { Select, SelectContent, SelectItem, SelectSeparator, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Spinner } from "@/components/ui/spinner"
import { Textarea } from "@/components/ui/textarea"
import { postStandup } from "@/lib/actions"
import { act, call } from "@/lib/bridge"
import { ago, mod, providerName, tildePath } from "@/lib/format"
import { allThemes, get, navigate, openDialog, savePrefs, set, useNow, useStore, type Dialog as DialogState } from "@/lib/store"
import type { Autonomy, ChangeSet, Provider, SearchHit } from "@/lib/types"
import { cn } from "@/lib/utils"

export function Dialogs() {
  const d = useStore((s) => s.dialog)
  const close = () => openDialog(null)
  return (
    <>
      <SearchDialog open={d?.kind === "search"} initial={d?.kind === "search" ? d.query : undefined} onClose={close} />
      <NewAgentDialog d={d?.kind === "new" ? d : null} onClose={close} />
      <RenameDialog d={d?.kind === "rename" ? d : null} onClose={close} />
      <OrdersDialog open={d?.kind === "orders"} onClose={close} />
      <ChangesDialog d={d?.kind === "changes" ? d : null} onClose={close} />
    </>
  )
}

// MARK: Search

function Highlight({ text, ranges }: { text: string; ranges: [number, number][] }) {
  if (!ranges.length) return <>{text}</>
  const out: ReactNode[] = []
  let i = 0
  for (const [start, len] of [...ranges].sort((a, b) => a[0] - b[0])) {
    if (start < i) continue
    if (start > i) out.push(text.slice(i, start))
    out.push(
      <mark key={start} className="rounded-[3px] bg-highlight px-px text-inherit">
        {text.slice(start, start + len)}
      </mark>,
    )
    i = start + len
  }
  out.push(text.slice(i))
  return <>{out}</>
}

interface Action {
  id: string
  title: string
  icon: ReactNode
  keywords?: string
  kbd?: string
  run: () => void
}

function actions(): Action[] {
  const s = get()
  const list: Action[] = [
    { id: "new", title: "Start a new agent", icon: <Plus />, kbd: `${mod}N`, keywords: "create spawn claude codex copilot", run: () => openDialog({ kind: "new" }) },
    { id: "inbox", title: "Go to Inbox", icon: <Inbox />, keywords: "home", run: () => navigate({ kind: "inbox" }) },
    { id: "boss", title: `Talk to ${s.state?.boss.name ?? "Shepherd"}`, icon: <ProviderMark provider="boss" />, keywords: "boss manager shepherd", run: () => navigate({ kind: "boss" }) },
    { id: "standup", title: "Post a standup now", icon: <Send />, keywords: "status report daily", run: () => void postStandup() },
    { id: "sidebar", title: s.prefs.sidebarCollapsed ? "Show sidebar" : "Hide sidebar", icon: <PanelLeft />, kbd: `${mod}⇧D`, run: () => savePrefs({ sidebarCollapsed: !s.prefs.sidebarCollapsed }) },
    ...(s.prefs.split ? [{ id: "split", title: "Close side panel", icon: <Columns2 />, run: () => savePrefs({ split: null }) }] : []),
    { id: "settings", title: "Open settings", icon: <Settings />, kbd: `${mod},`, keywords: "preferences", run: () => navigate({ kind: "settings" }) },
    { id: "themes", title: "Change theme", icon: <Palette />, keywords: "colors appearance dark light", run: () => navigate({ kind: "settings", tab: "appearance" }) },
    ...allThemes().map((t) => ({ id: `theme:${t.id}`, title: `Theme: ${t.name}`, icon: <span className="size-3.5 rounded-sm" style={{ background: t.sidebar }} />, keywords: "theme color", run: () => savePrefs({ theme: t.id }) })),
    { id: "dark", title: "Appearance: dark", icon: <Palette />, keywords: "theme night", run: () => savePrefs({ appearance: "dark" }) },
    { id: "light", title: "Appearance: light", icon: <Palette />, keywords: "theme day", run: () => savePrefs({ appearance: "light" }) },
    ...s.commands.map((c) => ({ id: `mod:${c.id}`, title: c.title, icon: <ArrowRight />, keywords: c.keywords, run: c.run })),
  ]
  return list
}

const filters = [
  { token: "is:working", note: "agents running now" },
  { token: "is:waiting", note: "agents that need you" },
  { token: "from:claude", note: "one provider" },
  { token: "in:", note: "one project" },
]

const kindIcon: Record<SearchHit["kind"], ReactNode> = {
  agent: <MessageSquare />,
  project: <Hash />,
  message: <MessageSquare />,
  prompt: <User />,
  file: <FileText />,
  command: <SquareTerminal />,
}

const groupOf: Record<SearchHit["kind"], string> = {
  agent: "Agents",
  project: "Projects",
  message: "Messages",
  prompt: "Messages",
  file: "Files",
  command: "Commands",
}

const groupCap = 5

function SearchDialog({ open, initial, onClose }: { open: boolean; initial?: string; onClose: () => void }) {
  const [q, setQ] = useState("")
  const [hits, setHits] = useState<SearchHit[]>([])
  const [busy, setBusy] = useState(false)
  const threads = useStore((s) => s.state?.threads)
  const at = useNow()
  const seq = useRef(0)

  useEffect(() => {
    if (open) setQ(initial ?? "")
  }, [open, initial])

  useEffect(() => {
    if (!open) return
    const query = q.trim()
    if (!query) {
      setHits([])
      return
    }
    const n = ++seq.current
    setBusy(true)
    const timer = setTimeout(async () => {
      try {
        const r = await call<SearchHit[]>("search", { q: query, limit: 40 })
        if (n === seq.current) setHits(Array.isArray(r) ? r : [])
      } finally {
        if (n === seq.current) setBusy(false)
      }
    }, 70)
    return () => clearTimeout(timer)
  }, [q, open])

  const acts = useMemo(() => {
    if (!open) return []
    const all = actions()
    const query = q.trim().toLowerCase()
    if (!query) return all.filter((a) => ["new", "boss", "standup", "settings"].includes(a.id))
    if (/\b(in|from|is|has):/.test(query)) return []
    return all.filter((a) => `${a.title} ${a.keywords ?? ""}`.toLowerCase().includes(query)).slice(0, 6)
  }, [q, open])

  const recent = useMemo(() => (threads ?? []).filter((t) => !t.hidden && !t.boss).sort((a, b) => b.updated - a.updated).slice(0, 6), [threads])

  const [expanded, setExpanded] = useState<string[]>([])
  useEffect(() => setExpanded([]), [q])

  const groups = useMemo(() => {
    const g = new Map<string, SearchHit[]>()
    for (const h of hits) {
      const k = groupOf[h.kind]
      g.set(k, [...(g.get(k) ?? []), h])
    }
    return [...g]
  }, [hits])

  const pick = (h: SearchHit) => {
    onClose()
    if (h.kind === "project" && h.projectPath) return navigate({ kind: "channel", key: `#${h.projectPath}` })
    if (!h.threadId) return
    if (h.itemId || h.turnKey) set({ reveal: { threadId: h.threadId, itemId: h.itemId, turnKey: h.turnKey } })
    navigate({ kind: "dm", id: h.threadId })
  }

  const run = (a: Action) => {
    onClose()
    a.run()
  }

  return (
    <Dialog open={open} onOpenChange={(o) => !o && onClose()}>
      <DialogContent showCloseButton={false} className="top-[14vh] max-w-[calc(100%-2rem)] translate-y-0 gap-0 overflow-hidden p-0 shadow-float ring-0 sm:max-w-[640px]">
        <DialogTitle className="sr-only">Search</DialogTitle>
        <DialogDescription className="sr-only">Search agents, messages, files and commands, or run an action.</DialogDescription>
        <CommandPrimitive shouldFilter={false} loop className="flex min-w-0 flex-col" label="Search">
          <div className="flex h-12 items-center gap-2.5 border-b border-border px-4">
            {busy ? <Spinner className="size-4 text-muted-foreground" /> : <Search className="size-4 text-muted-foreground" />}
            <CommandPrimitive.Input
              value={q}
              onValueChange={setQ}
              autoFocus
              placeholder="Search agents, messages, files…"
              className="h-full flex-1 bg-transparent text-[15px] outline-none placeholder:text-subtle-foreground focus-visible:outline-none"
            />
            <Kbd>esc</Kbd>
          </div>
          <CommandPrimitive.List className="max-h-[min(460px,60vh)] scroll-py-2 overflow-y-auto overscroll-contain p-1.5">
            {q.trim() && !busy && !hits.length && !acts.length && (
              <CommandPrimitive.Empty className="px-3 py-8 text-center text-muted-foreground">
                Nothing matches “{q.trim()}”. Try fewer words, or a filter like <code className="font-mono">is:working</code>.
              </CommandPrimitive.Empty>
            )}
            {!q.trim() && (
              <>
                <Group heading="Recent">
                  {recent.map((t) => (
                    <Item key={t.id} value={`recent:${t.id}`} onSelect={() => pick({ id: t.id, kind: "agent", threadId: t.id } as SearchHit)}>
                      <Avatar provider={t.provider} src={t.avatar} size="sm" state={t.state} />
                      <span className="min-w-0 flex-1 truncate">{t.name}</span>
                      <span className="shrink-0 text-[12px] text-muted-foreground">
                        {t.project} · {ago(t.updated, at)}
                      </span>
                    </Item>
                  ))}
                </Group>
                <Group heading="Narrow it down">
                  <div className="flex flex-wrap gap-1.5 px-2 pt-0.5 pb-1.5">
                    {filters.map((f) => (
                      <button
                        key={f.token}
                        type="button"
                        onClick={() => setQ(`${f.token}${f.token.endsWith(":") ? "" : " "}`)}
                        className="press inline-flex h-7 items-center gap-1.5 rounded-md bg-muted px-2 text-[12px] hover:bg-accent-strong"
                      >
                        <code className="font-mono font-medium">{f.token}</code>
                        <span className="text-muted-foreground">{f.note}</span>
                      </button>
                    ))}
                  </div>
                </Group>
              </>
            )}
            {groups.map(([name, list]) => {
              // A long group shows its best few, so the groups under it stay on screen.
              const shown = list.length > groupCap && !expanded.includes(name) ? list.slice(0, groupCap - 1) : list
              return (
                <Group key={name} heading={name}>
                  {shown.map((h, i) => (
                    // Several files from one turn share its prompt; say it once.
                    <HitItem key={h.id} h={i > 0 && h.kind === "file" && list[i - 1].snippet === h.snippet ? { ...h, snippet: "" } : h} at={at} onSelect={() => pick(h)} />
                  ))}
                  {shown.length < list.length && (
                    <Item value={`more:${name}`} onSelect={() => setExpanded((e) => [...e, name])}>
                      <span className="grid size-5 place-items-center text-muted-foreground"><ChevronDown className="size-4" /></span>
                      <span className="flex-1 truncate text-muted-foreground">Show all {list.length} {name.toLowerCase()}</span>
                    </Item>
                  )}
                </Group>
              )
            })}
            {acts.length > 0 && (
              <Group heading="Actions">
                {acts.map((a) => (
                  <Item key={a.id} value={`act:${a.id}`} onSelect={() => run(a)}>
                    <span className="grid size-5 place-items-center text-muted-foreground [&_svg]:size-4">{a.icon}</span>
                    <span className="flex-1 truncate">{a.title}</span>
                    {a.kbd && <Kbd>{a.kbd}</Kbd>}
                  </Item>
                ))}
              </Group>
            )}
          </CommandPrimitive.List>
          <div className="flex h-9 items-center gap-3 border-t border-border px-4 text-[12px] text-muted-foreground">
            <span className="flex items-center gap-1"><Kbd>↑</Kbd><Kbd>↓</Kbd> to move</span>
            <span className="flex items-center gap-1"><Kbd>↵</Kbd> to open</span>
            <span className="ml-auto truncate">Searches titles, messages, prompts, files and commands across every agent</span>
          </div>
        </CommandPrimitive>
      </DialogContent>
    </Dialog>
  )
}

function Group({ heading, children }: { heading: string; children: ReactNode }) {
  return (
    <CommandPrimitive.Group
      heading={heading}
      className="pb-1 [&_[cmdk-group-heading]]:flex [&_[cmdk-group-heading]]:h-7 [&_[cmdk-group-heading]]:items-center [&_[cmdk-group-heading]]:px-2.5 [&_[cmdk-group-heading]]:text-[12px] [&_[cmdk-group-heading]]:font-medium [&_[cmdk-group-heading]]:text-muted-foreground"
    >
      {children}
    </CommandPrimitive.Group>
  )
}

function Item({ value, onSelect, children, className }: { value: string; onSelect: () => void; children: ReactNode; className?: string }) {
  return (
    <CommandPrimitive.Item
      value={value}
      onSelect={onSelect}
      className={cn("flex min-h-9 items-center gap-2.5 rounded-lg px-2.5 py-1.5 text-[13px] data-[selected=true]:bg-accent-strong", className)}
    >
      {children}
    </CommandPrimitive.Item>
  )
}

function HitItem({ h, at, onSelect }: { h: SearchHit; at: number; onSelect: () => void }) {
  const t = useStore((s) => (h.threadId ? s.state?.threads.find((x) => x.id === h.threadId) : undefined))
  return (
    <Item value={h.id} onSelect={onSelect} className="items-start">
      <span className="mt-px grid size-5 shrink-0 place-items-center text-muted-foreground [&>svg]:size-4">
        {h.kind === "agent" && t ? <Avatar provider={t.provider} src={t.avatar} size="sm" state={t.state} /> : kindIcon[h.kind]}
      </span>
      <span className="flex min-w-0 flex-1 flex-col">
        <span className="flex items-baseline gap-2">
          <span className="truncate font-medium">
            <Highlight text={h.title} ranges={h.titleRanges} />
          </span>
          <span className="min-w-0 truncate text-[12px] text-muted-foreground">{h.subtitle}</span>
          {h.at && <span className="ml-auto shrink-0 text-[12px] text-subtle-foreground tabular-nums">{ago(h.at, at)}</span>}
        </span>
        {h.snippet && (
          <span className="line-clamp-2 text-[12.5px] text-muted-foreground">
            <Highlight text={h.snippet} ranges={h.ranges} />
          </span>
        )}
      </span>
    </Item>
  )
}

// MARK: New agent

const autonomyInfo: { id: Autonomy; name: string; note: string }[] = [
  { id: "readOnly", name: "Read only", note: "Reads and answers. Changes nothing." },
  { id: "edits", name: "Edits", note: "Edits files in the folder. Asks before commands." },
  { id: "full", name: "Full auto", note: "Edits and runs commands without asking." },
]

function NewAgentDialog({ d, onClose }: { d: Extract<DialogState, { kind: "new" }> | null; onClose: () => void }) {
  const state = useStore((s) => s.state)
  const installed = state?.installed ?? []
  const [provider, setProvider] = useState<Provider>("claude")
  const [folder, setFolder] = useState("")
  const [projects, setProjects] = useState<{ path: string; name: string; at: number }[]>([])
  const [name, setName] = useState("")
  const [prompt, setPrompt] = useState("")
  const [autonomy, setAutonomy] = useState<Autonomy>("edits")
  const [model, setModel] = useState("")
  const [busy, setBusy] = useState(false)
  const open = !!d

  useEffect(() => {
    if (!d || !state) return
    const pref = (d.provider as Provider) ?? state.settings.defaultProvider
    setProvider(installed.includes(pref) ? pref : installed[0] ?? pref)
    setFolder(d.folder ?? "")
    setPrompt(d.prompt ?? "")
    setName("")
    setModel("")
    setAutonomy(state.settings.defaultAutonomy)
    void call<{ path: string; name: string; at: number }[]>("projects").then((p) => {
      const list = Array.isArray(p) ? p : []
      setProjects(list)
      if (!d.folder && list[0]) setFolder((f) => f || list[0].path)
    })
    // Only when the dialog opens.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const home = state?.paths.home ?? ""
  const folders = useMemo(() => {
    const list = [...projects]
    if (folder && !list.some((p) => p.path === folder)) list.unshift({ path: folder, name: folder.split("/").pop() ?? folder, at: 0 })
    return list
  }, [projects, folder])

  const pick = async () => {
    const o = await call<{ ok: boolean; text?: string }>("pickFolder", { start: folder || undefined })
    if (o.ok && o.text) setFolder(o.text)
  }

  const start = async () => {
    if (!folder || busy) return
    setBusy(true)
    const o = await act("create", { provider, folder, autonomy, model: model.trim() || undefined, prompt: prompt.trim(), name: name.trim() || undefined })
    setBusy(false)
    if (o.ok && o.id) {
      onClose()
      navigate({ kind: "dm", id: o.id })
    }
  }

  return (
    <Dialog open={open} onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="gap-0 p-0 shadow-float ring-0 sm:max-w-[560px]">
        <DialogHeader className="px-5 pt-5 pb-4">
          <DialogTitle className="text-[15px]">New agent</DialogTitle>
          <DialogDescription>It gets its own conversation in the sidebar. Flock runs it in the background, so no terminal window opens.</DialogDescription>
        </DialogHeader>
        <form
          className="flex flex-col gap-4 px-5 pb-5"
          onSubmit={(e) => {
            e.preventDefault()
            void start()
          }}
        >
          <div role="radiogroup" aria-label="Agent" className="grid grid-cols-3 gap-2">
            {(["claude", "codex", "copilot"] as Provider[]).map((p) => {
              const ok = installed.includes(p)
              const on = provider === p
              return (
                <button
                  key={p}
                  type="button"
                  role="radio"
                  aria-checked={on}
                  disabled={!ok}
                  onClick={() => setProvider(p)}
                  className={cn(
                    "press flex h-[68px] flex-col items-start justify-between rounded-lg px-3 py-2.5 text-left shadow-ring hover:shadow-ring-hover disabled:opacity-50",
                    on && "ring-2 ring-primary",
                  )}
                >
                  <span className="flex w-full items-center">
                    <Avatar provider={p} size="sm" />
                    {on && <Check className="ml-auto size-3.5 text-primary" />}
                  </span>
                  <span className="text-[13px] font-medium">
                    {providerName[p]}
                    {!ok && <span className="block text-[12px] font-normal text-muted-foreground">Not installed</span>}
                  </span>
                </button>
              )
            })}
          </div>

          <Field>
            <FieldLabel htmlFor="new-prompt">What should it do?</FieldLabel>
            <Textarea
              id="new-prompt"
              value={prompt}
              onChange={(e) => setPrompt(e.target.value)}
              placeholder="Add passkey sign-in next to passwords, with tests"
              className="max-h-48 min-h-20"
              onKeyDown={(e) => {
                if (e.key === "Enter" && (e.metaKey || e.ctrlKey)) {
                  e.preventDefault()
                  void start()
                }
              }}
            />
            <FieldDescription>Leave it empty to start it idle and message it later.</FieldDescription>
          </Field>

          <div className="grid grid-cols-[1fr_auto] items-end gap-2">
            <Field>
              <FieldLabel id="new-folder-label">Folder</FieldLabel>
              <Select value={folder} onValueChange={(v) => v && setFolder(String(v))} items={folders.map((f) => ({ value: f.path, label: tildePath(f.path, home) }))}>
                <SelectTrigger className="w-full" aria-labelledby="new-folder-label">
                  <SelectValue placeholder="Choose a project" />
                </SelectTrigger>
                <SelectContent>
                  {folders.map((f) => (
                    <SelectItem key={f.path} value={f.path}>
                      <FolderOpen className="text-muted-foreground" />
                      {tildePath(f.path, home)}
                    </SelectItem>
                  ))}
                  {folders.length > 0 && <SelectSeparator />}
                </SelectContent>
              </Select>
            </Field>
            <Button type="button" variant="outline" onClick={() => void pick()}>
              Choose…
            </Button>
          </div>

          <Field>
            <FieldLabel id="autonomy-label">Permissions</FieldLabel>
            <div role="radiogroup" aria-labelledby="autonomy-label" className="grid grid-cols-3 gap-1 rounded-lg bg-muted p-1">
              {autonomyInfo.map((a) => (
                <button
                  key={a.id}
                  type="button"
                  role="radio"
                  aria-checked={autonomy === a.id}
                  onClick={() => setAutonomy(a.id)}
                  className={cn("press h-7 rounded-md text-[12.5px] font-medium text-muted-foreground hover:text-foreground", autonomy === a.id && "bg-background text-foreground shadow-ring")}
                >
                  {a.name}
                </button>
              ))}
            </div>
            <FieldDescription>{autonomyInfo.find((a) => a.id === autonomy)?.note}</FieldDescription>
          </Field>

          <div className="grid grid-cols-2 gap-2">
            <Field>
              <FieldLabel htmlFor="new-name">Name</FieldLabel>
              <Input id="new-name" value={name} onChange={(e) => setName(e.target.value)} placeholder="From the task" />
            </Field>
            <Field>
              <FieldLabel htmlFor="new-model">Model</FieldLabel>
              <Input id="new-model" value={model} onChange={(e) => setModel(e.target.value)} placeholder={state?.settings.models[provider] || "Its default"} />
            </Field>
          </div>

          <DialogFooter className="mx-0 mb-0 -mx-5 -mb-5 mt-1 flex-row items-center justify-end gap-2 rounded-b-xl border-t border-border bg-muted/50 px-5 py-3">
            <span className="mr-auto text-[12px] text-muted-foreground">
              <Kbd>{mod}</Kbd> <Kbd>↵</Kbd> to start
            </span>
            <Button type="button" variant="ghost" onClick={onClose}>
              Cancel
            </Button>
            <Button type="submit" disabled={!folder || busy || !installed.includes(provider)}>
              {busy && <Spinner />}
              Start agent
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  )
}

// MARK: Rename

function RenameDialog({ d, onClose }: { d: Extract<DialogState, { kind: "rename" }> | null; onClose: () => void }) {
  const [name, setName] = useState("")
  useEffect(() => {
    if (d) setName(d.name)
  }, [d])
  const save = async () => {
    if (!d) return
    const o = await act("rename", { key: d.key, name: name.trim() })
    if (o.ok) onClose()
  }
  return (
    <Dialog open={!!d} onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="shadow-float ring-0 sm:max-w-[420px]">
        <DialogHeader>
          <DialogTitle className="text-[15px]">Rename</DialogTitle>
          <DialogDescription>Only changes what Flock calls it. Leave it empty to go back to “{d?.placeholder}”.</DialogDescription>
        </DialogHeader>
        <form
          onSubmit={(e) => {
            e.preventDefault()
            void save()
          }}
          className="flex flex-col gap-4"
        >
          <Input autoFocus aria-label="Name" value={name} onChange={(e) => setName(e.target.value)} placeholder={d?.placeholder} maxLength={80} onFocus={(e) => e.currentTarget.select()} />
          <DialogFooter className="mx-0 mb-0 border-0 bg-transparent p-0">
            <Button type="button" variant="ghost" onClick={onClose}>
              Cancel
            </Button>
            <Button type="submit">Save</Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  )
}

// MARK: Standing orders

function OrdersDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const boss = useStore((s) => s.state?.boss.name ?? "Shepherd")
  const [text, setText] = useState("")
  const [loaded, setLoaded] = useState(false)
  useEffect(() => {
    if (!open) return
    setLoaded(false)
    void call<{ ok: boolean; text?: string }>("boss.orders").then((o) => {
      setText(o.text ?? "")
      setLoaded(true)
    })
  }, [open])
  const save = async () => {
    const o = await act("boss.orders", { text })
    if (o.ok) onClose()
  }
  return (
    <Dialog open={open} onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="shadow-float ring-0 sm:max-w-[560px]">
        <DialogHeader>
          <DialogTitle className="text-[15px]">Standing orders for {boss}</DialogTitle>
          <DialogDescription>
            {boss} reads these before every check-in. Say what matters, what it may do on its own, and when to bother you.
          </DialogDescription>
        </DialogHeader>
        <Textarea
          aria-label="Standing orders"
          value={text}
          disabled={!loaded}
          onChange={(e) => setText(e.target.value)}
          className="min-h-56 font-mono text-[12.5px] leading-relaxed"
          placeholder={"- Restart failed agents if the fix is obvious\n- Never push to main\n- Message me only for decisions"}
        />
        <DialogFooter className="mx-0 mb-0 border-0 bg-transparent p-0">
          <Button variant="ghost" onClick={onClose}>
            Cancel
          </Button>
          <Button onClick={() => void save()} disabled={!loaded}>
            Save orders
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}

// MARK: Changes

function ChangesDialog({ d, onClose }: { d: Extract<DialogState, { kind: "changes" }> | null; onClose: () => void }) {
  const [set_, setSet] = useState<ChangeSet | null>(null)
  const [error, setError] = useState<string | null>(null)
  useEffect(() => {
    if (!d) return
    setSet(null)
    setError(null)
    void call<ChangeSet & { ok?: boolean; error?: string }>("changes", { id: d.id, turn: d.turn })
      .then((c) => (c && typeof c.text === "string" ? setSet(c) : setError(c?.error ?? "Flock couldn’t read the changes.")))
      .catch((e) => setError(String(e)))
  }, [d])

  const files = useMemo(() => parseDiff(set_?.text ?? ""), [set_])

  return (
    <Dialog open={!!d} onOpenChange={(o) => !o && onClose()}>
      <DialogContent className="flex max-h-[82vh] flex-col gap-0 overflow-hidden p-0 shadow-float ring-0 sm:max-w-[min(1000px,calc(100%-4rem))]">
        <DialogHeader className="border-b border-border px-5 py-3.5 pr-12">
          <DialogTitle className="truncate text-[15px]">{set_?.title ?? "Changes"}</DialogTitle>
          <DialogDescription>
            {set_ ? `${set_.project} · ${files.length === 1 ? "1 file" : `${files.length} files`} · +${files.reduce((n, f) => n + f.add, 0)} −${files.reduce((n, f) => n + f.del, 0)}` : "Reading the diff…"}
          </DialogDescription>
        </DialogHeader>
        <div className="selectable min-h-0 flex-1 overflow-auto overscroll-contain bg-background">
          {error && <p className="p-5 text-destructive">{error}</p>}
          {!set_ && !error && (
            <div className="grid h-full place-items-center">
              <Spinner className="text-muted-foreground" />
            </div>
          )}
          {set_?.note && <p className="border-b border-border bg-muted px-5 py-2 text-[12px] text-muted-foreground">{set_.note}</p>}
          {set_ && !files.length && !set_.text.trim() && <p className="p-5 text-muted-foreground">No uncommitted changes in these files right now. They may already be committed.</p>}
          {set_ && !files.length && set_.text.trim() && <pre className="p-5 font-mono text-[12px] whitespace-pre-wrap">{set_.text}</pre>}
          {files.map((f) => (
            <section key={f.path} className="border-b border-border">
              <h3 className="sticky top-0 z-10 flex h-9 items-center gap-2 border-b border-border bg-card px-4 font-mono text-[12px]">
                <FileText className="size-3.5 text-muted-foreground" />
                <span className="min-w-0 flex-1 truncate">{f.path}</span>
                <span className="text-[var(--diff-add-fg)]">+{f.add}</span>
                <span className="text-[var(--diff-del-fg)]">−{f.del}</span>
              </h3>
              <pre className="overflow-x-auto py-1 font-mono text-[12px] leading-[1.6]">
                {f.lines.map((l, i) => (
                  <div
                    key={i}
                    className={cn(
                      "min-w-fit px-4 whitespace-pre",
                      l.startsWith("+") && "bg-[var(--diff-add)] text-[var(--diff-add-fg)]",
                      l.startsWith("-") && "bg-[var(--diff-del)] text-[var(--diff-del-fg)]",
                      l.startsWith("@@") && "bg-muted text-muted-foreground",
                    )}
                  >
                    {l || " "}
                  </div>
                ))}
              </pre>
            </section>
          ))}
        </div>
      </DialogContent>
    </Dialog>
  )
}

function parseDiff(text: string) {
  const files: { path: string; lines: string[]; add: number; del: number }[] = []
  let cur: (typeof files)[number] | null = null
  for (const line of text.split("\n")) {
    if (line.startsWith("diff --git")) {
      const m = / b\/(.+)$/.exec(line)
      cur = { path: m?.[1] ?? line.slice(11), lines: [], add: 0, del: 0 }
      files.push(cur)
      continue
    }
    if (!cur) continue
    if (/^(index |--- |\+\+\+ |new file|deleted file|similarity|rename )/.test(line)) continue
    if (line.startsWith("+")) cur.add++
    else if (line.startsWith("-")) cur.del++
    cur.lines.push(line)
  }
  return files
}
