import { useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from "react"
import {
  ArrowDown, ArrowUp, ChevronRight, CircleAlert, FileDiff, FilePen, FileText, Globe, ListChecks, MessageCircleQuestion, MoreHorizontal,
  ScrollText, Search, SquareTerminal, Star, Users, X, Dot, Hand, Loader,
} from "lucide-react"
import { Avatar, MeAvatar, ProviderMark, StateDot } from "@/components/avatar"
import { EntityDropdown } from "@/components/entity-menu"
import { Markdown } from "@/components/markdown"
import { toast } from "sonner"
import { Button } from "@/components/ui/button"
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip"
import { openTerminal, rename, takeOver, toggle } from "@/lib/actions"
import { act } from "@/lib/bridge"
import { dragRegion } from "@/lib/chrome"
import { agoLong, caption, clock, dayLabel, duration, plural, providerName, providerShort, stateLabel } from "@/lib/format"
import { get, loadTranscript, now, openDialog, savePrefs, set, useNow, useStore } from "@/lib/store"
import type { ChatItem, Digest, Step, Thread, Transcript, Turn } from "@/lib/types"
import { cn } from "@/lib/utils"

// MARK: Grouping

interface Group {
  key: string
  turn?: Turn
  prompts: ChatItem[]
  /// Narration and tool steps: how it got there.
  work: ChatItem[]
  /// What it concluded.
  finals: ChatItem[]
  errors: ChatItem[]
  notes: ChatItem[]
  at: number
}

const isCheckIn = (t: string) => t.startsWith("[Flock check-in]")

function groupItems(tr: Transcript): Group[] {
  const turns = new Map(tr.turns.map((t) => [t.key, t]))
  const groups: Group[] = []
  const byKey = new Map<string, Group>()
  for (const it of tr.items) {
    const key = it.turn ?? it.id
    let g = byKey.get(key)
    if (!g) {
      g = { key, turn: it.turn ? turns.get(it.turn) : undefined, prompts: [], work: [], finals: [], errors: [], notes: [], at: it.at }
      byKey.set(key, g)
      groups.push(g)
    }
    if (it.kind === "user") g.prompts.push(it)
    else if (it.kind === "note") g.notes.push(it)
    else if (it.error) g.errors.push(it)
    else if (it.kind === "agent" && it.final) g.finals.push(it)
    else g.work.push(it)
  }
  return groups
}

// MARK: Thread view

export function ThreadView({ id, boss, inSplit }: { id: string | undefined; boss?: boolean; inSplit?: boolean }) {
  const t = useStore((s) => s.state?.threads.find((x) => x.id === id))
  const tr = useStore((s) => (id ? s.transcripts[id] : undefined))

  useEffect(() => {
    if (id) void loadTranscript(id)
  }, [id])

  if (!t && !boss) {
    return (
      <div className="grid h-full place-items-center text-muted-foreground">
        <p>That agent isn’t here any more. It may have been removed from disk.</p>
      </div>
    )
  }

  return (
    <div className="flex h-full min-w-0 flex-col">
      {boss ? <BossHeader t={t} inSplit={inSplit} /> : <ThreadHeader t={t!} inSplit={inSplit} />}
      <Conversation t={t} tr={tr} boss={boss} />
      <Composer t={t} boss={boss} />
    </div>
  )
}

export function HeaderIcon({ label, onClick, children, active }: { label: string; onClick: () => void; children: ReactNode; active?: boolean }) {
  return (
    <Tooltip>
      <TooltipTrigger
        render={
          <Button variant="ghost" size="icon-sm" aria-label={label} aria-pressed={active} onClick={onClick} className="text-muted-foreground hover:text-foreground">
            {children}
          </Button>
        }
      />
      <TooltipContent side="bottom">{label}</TooltipContent>
    </Tooltip>
  )
}

function ThreadHeader({ t, inSplit }: { t: Thread; inSplit?: boolean }) {
  const files = useStore((s) => {
    const tr = s.transcripts[t.id]
    return tr ? new Set(tr.turns.flatMap((x) => x.files)).size : 0
  })
  return (
    <header {...dragRegion()} className="drag-region flex h-(--head) shrink-0 items-center gap-2.5 border-b border-border head-x">
      <Avatar provider={t.provider} src={t.avatar} size="md" state={t.state} />
      <div className="flex min-w-0 flex-1 items-baseline gap-2">
        <button type="button" onClick={() => rename({ kind: "thread", thread: t })} className="min-w-0 truncate rounded-sm text-[14px] font-semibold hover:underline hover:decoration-subtle-foreground" title="Rename">
          {t.name}
        </button>
        <span className="hidden min-w-0 truncate text-[12px] text-muted-foreground @[520px]:inline">
          {providerShort[t.provider]} · {t.project}
          {t.branch && ` · ${t.branch}`}
        </span>
      </div>
      <StatePill t={t} />
      <div className="flex shrink-0 items-center gap-0.5">
        {files > 0 && (
          <Button variant="ghost" size="sm" onClick={() => openDialog({ kind: "changes", id: t.id })} className="gap-1.5 text-muted-foreground hover:text-foreground">
            <FileDiff />
            <span className="tabular-nums">{files}</span>
            <span className="sr-only">changed files</span>
          </Button>
        )}
        {t.host === "terminal" && (
          <HeaderIcon label={`Show in ${t.block?.label ?? "terminal"}`} onClick={() => void openTerminal(t)}>
            <SquareTerminal />
          </HeaderIcon>
        )}
        {!inSplit && (
          <HeaderIcon label={t.starred ? "Unstar" : "Star"} active={t.starred} onClick={() => void toggle(t.id, "starred")}>
            <Star className={cn(t.starred && "fill-current text-warning")} />
          </HeaderIcon>
        )}
        <EntityDropdown
          target={{ kind: "thread", thread: t }}
          trigger={
            <Button variant="ghost" size="icon-sm" aria-label="More" className="text-muted-foreground hover:text-foreground">
              <MoreHorizontal />
            </Button>
          }
        />
        {inSplit && (
          <HeaderIcon label="Close side panel" onClick={() => savePrefs({ split: null })}>
            <X />
          </HeaderIcon>
        )}
      </div>
    </header>
  )
}

function StatePill({ t }: { t: Thread }) {
  if (t.state === "idle") return null
  return (
    <span
      className={cn(
        "hidden h-6 shrink-0 items-center gap-1.5 rounded-full px-2 text-[12px] font-medium @[420px]:inline-flex",
        t.state === "working" && "bg-tint text-on-tint",
        t.state === "needsYou" && "bg-warning-tint text-on-warning-tint",
        t.state === "failed" && "bg-destructive-tint text-destructive",
      )}
    >
      <StateDot state={t.state} className="size-2" decorative />
      {stateLabel[t.state]}
    </span>
  )
}

function BossHeader({ t, inSplit }: { t?: Thread; inSplit?: boolean }) {
  const boss = useStore((s) => s.state?.boss)
  const at = useNow()
  if (!boss) return null
  const target = t ? ({ kind: "thread", thread: t } as const) : ({ kind: "boss" } as const)
  return (
    <header {...dragRegion()} className="drag-region flex h-(--head) shrink-0 items-center gap-2.5 border-b border-border head-x">
      <Avatar provider="boss" src={boss.avatar} size="md" state={t?.state === "working" ? "working" : undefined} />
      <div className="flex min-w-0 flex-1 items-baseline gap-2">
        <button type="button" onClick={() => rename(target)} className="min-w-0 truncate rounded-sm text-[14px] font-semibold hover:underline hover:decoration-subtle-foreground" title="Rename">
          {boss.name}
        </button>
        <span className="hidden min-w-0 truncate text-[12px] text-muted-foreground @[520px]:inline">
          {boss.enabled ? `Checks in every ${duration(boss.heartbeatMinutes * 60_000)}` : "Paused"}
          {boss.lastHeartbeat ? ` · last ${agoLong(boss.lastHeartbeat, at)}` : ""}
        </span>
      </div>
      {t && <StatePill t={t} />}
      <div className="flex shrink-0 items-center gap-0.5">
        <HeaderIcon label="Standing orders" onClick={() => openDialog({ kind: "orders" })}>
          <ScrollText />
        </HeaderIcon>
        <EntityDropdown
          target={target}
          trigger={
            <Button variant="ghost" size="icon-sm" aria-label="More" className="text-muted-foreground hover:text-foreground">
              <MoreHorizontal />
            </Button>
          }
        />
        {inSplit && (
          <HeaderIcon label="Close side panel" onClick={() => savePrefs({ split: null })}>
            <X />
          </HeaderIcon>
        )}
      </div>
    </header>
  )
}

// MARK: Conversation

function Conversation({ t, tr, boss }: { t?: Thread; tr?: Transcript; boss?: boolean }) {
  const scroller = useRef<HTMLDivElement>(null)
  const atBottom = useRef(true)
  const [away, setAway] = useState(false)
  const reveal = useStore((s) => s.reveal)
  const me = useStore((s) => s.state?.me)
  const bossState = useStore((s) => s.state?.boss)
  const at = useNow()
  const groups = useMemo(() => (tr ? groupItems(tr) : []), [tr])
  const id = t?.id
  const last = tr?.items[tr.items.length - 1]
  const signature = `${id}|${tr?.items.length}|${last?.text.length}|${last?.steps.length}|${t?.state}|${t?.queued.length}`

  // Start at the latest message, and stay there while new ones arrive unless you’ve scrolled up to read.
  useLayoutEffect(() => {
    const el = scroller.current
    if (el && atBottom.current) el.scrollTop = el.scrollHeight
  }, [signature])

  useLayoutEffect(() => {
    atBottom.current = true
    setAway(false)
  }, [id])

  useEffect(() => {
    if (!reveal || reveal.threadId !== id || !tr) return
    const el = scroller.current?.querySelector<HTMLElement>(
      reveal.itemId ? `[data-item="${CSS.escape(reveal.itemId)}"]` : reveal.turnKey ? `[data-turn="${CSS.escape(reveal.turnKey)}"]` : "",
    )
    set({ reveal: null })
    if (!el) return
    atBottom.current = false
    el.scrollIntoView({ block: "center" })
    el.classList.remove("flash")
    void el.offsetWidth
    el.classList.add("flash")
  }, [reveal, id, tr])

  const onScroll = () => {
    const el = scroller.current
    if (!el) return
    const near = el.scrollHeight - el.scrollTop - el.clientHeight < 80
    atBottom.current = near
    if (near === away) setAway(!near)
  }

  if (!tr) {
    return (
      <div className="flex flex-1 flex-col gap-6 px-5 pt-6" aria-busy="true" aria-label="Loading conversation">
        {[0, 1, 2].map((i) => (
          <div key={i} className="flex gap-3" style={{ opacity: 1 - i * 0.25 }}>
            <div className="size-8 rounded-lg bg-muted" />
            <div className="flex flex-1 flex-col gap-2 pt-1">
              <div className="h-3 w-32 rounded bg-muted" />
              <div className="h-3 w-[70%] rounded bg-muted" />
              <div className="h-3 w-[55%] rounded bg-muted" />
            </div>
          </div>
        ))}
      </div>
    )
  }

  const liveKey = t?.state === "working" ? groups[groups.length - 1]?.key : undefined

  return (
    <div className="relative min-h-0 flex-1">
      <div ref={scroller} onScroll={onScroll} className="h-full overflow-y-auto overscroll-contain" role="log" aria-label="Conversation" aria-live="polite" aria-relevant="additions">
        <div className="mx-auto flex max-w-[880px] flex-col pt-4 pb-6">
          {tr.startsMidway && (
            <div className="flex justify-center pb-3">
              <Button variant="secondary" size="sm" onClick={() => id && void loadTranscript(id, { earlier: true })}>
                Load earlier messages
              </Button>
            </div>
          )}
          {tr.recap && (
            <div className="mx-5 mb-4 rounded-lg bg-muted px-3 py-2 text-[13px] text-muted-foreground">
              <span className="font-medium text-foreground">Earlier: </span>
              {tr.recap}
            </div>
          )}
          {boss && !groups.length && <BossIntro />}
          {!boss && !groups.length && t && <EmptyThread t={t} />}
          <DaySections
            items={groups}
            at={(g) => g.at}
            now={at}
            render={(g) => (
              <TurnBlock key={g.key} g={g} t={t} boss={boss} bossName={bossState?.name} bossAvatar={bossState?.avatar} me={me} live={g.key === liveKey} digest={g.turn ? tr.digests[g.turn.key] : undefined} />
            )}
          />
          {t?.state === "working" && groups.length > 0 && groups[groups.length - 1].prompts.length > 0 && !groups[groups.length - 1].work.length && !groups[groups.length - 1].finals.length && (
            <Starting t={t} boss={boss} />
          )}
          {t?.state === "needsYou" && t.waitingFor && <WaitingFor text={t.waitingFor} />}
        </div>
      </div>
      {away && (
        <button
          type="button"
          onClick={() => {
            const el = scroller.current
            if (el) el.scrollTo({ top: el.scrollHeight, behavior: "smooth" })
          }}
          className="press absolute bottom-3 left-1/2 flex h-7 -translate-x-1/2 items-center gap-1.5 rounded-full bg-popover px-3 text-[12px] font-medium shadow-float hover:bg-accent"
        >
          <ArrowDown className="size-3.5" />
          Latest
        </button>
      )}
    </div>
  )
}

/** One section per day, so a day's sticky pill scrolls away with its day instead of stacking over the next one. */
export function DaySections<T>({ items, at, now, render }: { items: T[]; at: (x: T) => number; now: number; render: (x: T) => ReactNode }) {
  const days: { label: string; items: T[] }[] = []
  for (const x of items) {
    const label = dayLabel(at(x), now)
    const last = days[days.length - 1]
    if (last?.label === label) last.items.push(x)
    else days.push({ label, items: [x] })
  }
  return days.map((d, i) => (
    <section key={`${i}-${d.label}`} aria-label={d.label} className="flex flex-col">
      <DayDivider label={d.label} />
      {d.items.map(render)}
    </section>
  ))
}

function DayDivider({ label }: { label: string }) {
  return (
    <div className="sticky top-0 z-10 my-2 flex items-center px-5" role="separator">
      <div className="h-px flex-1 bg-border" />
      <span className="mx-2 rounded-full bg-background px-2.5 py-0.5 text-[12px] font-medium shadow-ring">{label}</span>
      <div className="h-px flex-1 bg-border" />
    </div>
  )
}

export function MessageRow({ avatar, name, at, children, item, className }: { avatar: ReactNode; name: ReactNode; at: number; children: ReactNode; item?: string; className?: string }) {
  return (
    <div data-item={item} className={cn("group/msg flex gap-3 rounded-none px-5 py-1.5 hover:bg-accent/60", className)}>
      <div className="w-8 shrink-0 pt-0.5">{avatar}</div>
      <div className="min-w-0 flex-1">
        <div className="flex items-baseline gap-2">
          <span className="text-[14px] font-semibold">{name}</span>
          <time className="text-[12px] text-subtle-foreground tabular-nums" dateTime={new Date(at).toISOString()}>
            {clock(at)}
          </time>
        </div>
        {children}
      </div>
    </div>
  )
}

function TurnBlock({ g, t, boss, bossName, bossAvatar, me, live, digest }: {
  g: Group
  t?: Thread
  boss?: boolean
  bossName?: string
  bossAvatar?: string
  me?: { name: string; initials: string; avatar?: string }
  live: boolean
  digest?: Digest
}) {
  const agentName = boss ? bossName ?? "Shepherd" : t?.name ?? "Agent"
  const agentAvatar = boss ? <Avatar provider="boss" src={bossAvatar} size="lg" /> : <Avatar provider={t?.provider ?? "flock"} src={t?.avatar} size="lg" />
  const hasAgent = g.work.length > 0 || g.finals.length > 0 || g.errors.length > 0
  const agentAt = [...g.work, ...g.finals, ...g.errors][0]?.at ?? g.at

  return (
    <div data-turn={g.turn?.key} className="flex flex-col">
      {g.prompts.map((p) =>
        isCheckIn(p.text) ? (
          <CheckIn key={p.id} item={p} />
        ) : (
          <MessageRow key={p.id} item={p.id} at={p.at} name={me?.name ?? "You"} avatar={<MeAvatar initials={me?.initials ?? "Y"} src={me?.avatar} size="lg" />}>
            <Markdown text={p.text} className="text-foreground" />
          </MessageRow>
        ),
      )}
      {g.notes.map((n) => (
        <p key={n.id} data-item={n.id} className="px-5 py-1 text-center text-[12px] text-muted-foreground">
          {n.text}
        </p>
      ))}
      {hasAgent && (
        <MessageRow at={agentAt} name={agentName} avatar={agentAvatar}>
          <div className="mt-0.5 flex flex-col gap-1.5">
            {g.work.length > 0 && <WorkSummary g={g} live={live} t={t} />}
            {g.finals.map((f, i) => (
              <Final key={f.id} item={f} digest={i === g.finals.length - 1 ? digest : undefined} />
            ))}
            {g.errors.map((e) => (
              <div key={e.id} data-item={e.id} className="flex gap-2 rounded-lg bg-destructive-tint px-3 py-2 text-[13px]">
                <CircleAlert className="mt-0.5 size-4 shrink-0 text-destructive" />
                <p className="selectable min-w-0 whitespace-pre-wrap">{e.text}</p>
              </div>
            ))}
            {g.turn?.outcome === "interrupted" && !live && <p className="text-[12px] text-muted-foreground">Stopped before it finished.</p>}
          </div>
        </MessageRow>
      )}
    </div>
  )
}

function Final({ item, digest }: { item: ChatItem; digest?: Digest }) {
  const [open, setOpen] = useState(false)
  const reveal = useStore((s) => s.reveal)
  const words = item.text.split(/\s+/).length
  useEffect(() => {
    if (reveal?.itemId === item.id) setOpen(true)
  }, [reveal, item.id])

  // Long answers lead with Flock’s own two-line read of them; the full reply is one click away.
  if (digest && !open) {
    return (
      <div data-item={item.id} className="flex flex-col gap-1.5">
        <div className="rounded-lg bg-tint/60 px-3 py-2.5 shadow-ring">
          <p className="mb-1 text-[12px] font-medium text-on-tint">Flock’s summary</p>
          <p className="text-[var(--msg-size)] leading-snug font-semibold text-balance">{digest.headline}</p>
          <p className="selectable mt-1 text-[var(--msg-size)] leading-[1.55] text-pretty text-foreground/90">{digest.summary}</p>
        </div>
        <button type="button" onClick={() => setOpen(true)} className="press flex h-7 w-fit items-center gap-1 rounded-md px-1.5 -ml-1.5 text-[12px] font-medium text-link hover:bg-accent">
          Read the full reply
          <span className="font-normal text-muted-foreground">· {plural(words, "word")}</span>
          <ChevronRight className="size-3.5" />
        </button>
      </div>
    )
  }
  return (
    <div data-item={item.id}>
      <Markdown text={item.text} />
      {digest && (
        <button type="button" onClick={() => setOpen(false)} className="press mt-1 -ml-1.5 h-7 rounded-md px-1.5 text-[12px] font-medium text-link hover:bg-accent">
          Show the summary
        </button>
      )}
    </div>
  )
}

const stepIcon: Record<Step["kind"], ReactNode> = {
  edit: <FilePen />,
  read: <FileText />,
  run: <SquareTerminal />,
  search: <Search />,
  web: <Globe />,
  delegate: <Users />,
  ask: <MessageCircleQuestion />,
  plan: <ListChecks />,
  other: <Dot />,
}

/// The middle of a turn (narration and tool calls) folded into one line, so a 40-step run reads like a sentence.
function WorkSummary({ g, live, t }: { g: Group; live: boolean; t?: Thread }) {
  const pref = useStore((s) => s.prefs.work)
  const reveal = useStore((s) => s.reveal)
  const [open, setOpen] = useState(pref === "expanded")
  const at = useNow(live ? 1000 : 30_000)
  const steps = g.work.flatMap((w) => w.steps)
  const cap = caption(steps)
  const started = g.turn?.started ?? g.work[0]?.at ?? g.at
  const ended = g.turn?.ended ?? g.work[g.work.length - 1]?.at
  const took = live ? Math.max(0, at - started) : ended ? ended - started : 0
  const narration = g.work.filter((w) => w.kind === "agent" && w.text)
  const lastNote = narration[narration.length - 1]?.text

  useEffect(() => {
    if (reveal?.itemId && g.work.some((w) => w.id === reveal.itemId)) setOpen(true)
  }, [reveal, g.work])

  return (
    <div className="flex flex-col">
      <button
        type="button"
        aria-expanded={open}
        onClick={() => setOpen(!open)}
        className="group/work -ml-1.5 flex min-h-7 w-fit max-w-full items-center gap-1.5 rounded-md px-1.5 text-left text-[13px] text-muted-foreground hover:bg-accent hover:text-foreground"
      >
        {live ? <Loader className="size-3.5 shrink-0 motion-safe:animate-spin-slow" /> : <ListChecks className="size-3.5 shrink-0" />}
        <span className="shrink-0 whitespace-nowrap font-medium text-foreground/80">{live ? "Working" : "Worked"}{took >= 1000 ? ` ${duration(took)}` : ""}</span>
        {cap && <span className="truncate">· {cap}</span>}
        <ChevronRight className={cn("size-3.5 shrink-0 transition-transform duration-150 ease-out", open && "rotate-90")} />
      </button>
      {live && !open && (
        <p className="shimmer-text mt-0.5 truncate text-[13px]">{t?.activity ? capitalize(t.activity) : lastNote ? firstLine(lastNote) : "Thinking"}</p>
      )}
      {open && (
        <ol className="mt-1 mb-1 ml-[5px] flex flex-col gap-1 border-l border-border pl-3.5">
          {g.work.map((w) =>
            w.kind === "agent" ? (
              <li key={w.id} data-item={w.id} className="text-[13px] text-muted-foreground">
                <Markdown text={w.text} className="text-[13px] [--msg-size:13px]" />
              </li>
            ) : (
              w.steps.map((s, i) => (
                <li key={`${w.id}-${i}`} data-item={i === 0 ? w.id : undefined} className={cn("flex min-w-0 items-center gap-2 text-[12.5px] [&>svg]:size-3.5 [&>svg]:shrink-0", s.failed ? "text-destructive" : "text-muted-foreground")}>
                  {stepIcon[s.kind]}
                  <span className="shrink-0 text-foreground/80">{s.label}</span>
                  {s.detail && <span className="selectable min-w-0 truncate font-mono text-[12px]" title={s.detail}>{s.detail}</span>}
                </li>
              ))
            ),
          )}
          {live && <li className="shimmer-text text-[12.5px]">{t?.activity ? capitalize(t.activity) : "Thinking"}</li>}
        </ol>
      )}
    </div>
  )
}

const capitalize = (s: string) => s.charAt(0).toUpperCase() + s.slice(1)
const firstLine = (s: string) => s.split("\n").find((l) => l.trim())?.replace(/[*_`#>]/g, "").trim() ?? s

function CheckIn({ item }: { item: ChatItem }) {
  const [open, setOpen] = useState(false)
  const body = item.text.replace(/^\[Flock check-in\]\s*/, "")
  const head = body.split("\n")[0].replace(/:$/, "")
  return (
    <div data-item={item.id} className="px-5 py-1">
      <button type="button" aria-expanded={open} onClick={() => setOpen(!open)} className="-ml-1.5 flex h-7 max-w-full min-w-0 items-center gap-2 rounded-md px-1.5 text-[12px] whitespace-nowrap text-muted-foreground hover:bg-accent hover:text-foreground">
        <span className="grid size-5 shrink-0 place-items-center rounded-md bg-muted text-foreground [&_svg]:size-3">
          <ProviderMark provider="flock" />
        </span>
        <span className="shrink-0">Flock sent a check-in</span>
        <span className="min-w-0 truncate text-subtle-foreground">· {head} · {clock(item.at)}</span>
        <ChevronRight className={cn("size-3.5 shrink-0 transition-transform duration-150 ease-out", open && "rotate-90")} />
      </button>
      {open && <pre className="selectable mt-1 ml-7 rounded-lg bg-muted px-3 py-2 font-sans text-[12.5px] whitespace-pre-wrap text-muted-foreground">{body}</pre>}
    </div>
  )
}

function Starting({ t, boss }: { t: Thread; boss?: boolean }) {
  const bossState = useStore((s) => s.state?.boss)
  return (
    <MessageRow
      at={now()}
      name={boss ? bossState?.name ?? "Shepherd" : t.name}
      avatar={boss ? <Avatar provider="boss" src={bossState?.avatar} size="lg" /> : <Avatar provider={t.provider} src={t.avatar} size="lg" />}
    >
      <p className="shimmer-text text-[13px]">{t.activity ? capitalize(t.activity) : "Reading your message"}</p>
    </MessageRow>
  )
}

function WaitingFor({ text }: { text: string }) {
  return (
    <div className="mt-2 mr-5 ml-16 flex gap-2.5 rounded-lg bg-warning-tint px-3 py-2.5 text-on-warning-tint">
      <Hand className="mt-0.5 size-4 shrink-0" />
      <div className="min-w-0">
        <p className="text-[13px] font-semibold">Waiting for you</p>
        <p className="selectable text-[13px]">{text}</p>
      </div>
    </div>
  )
}

function EmptyThread({ t }: { t: Thread }) {
  return (
    <div className="flex flex-col items-start gap-3 px-5 pt-10 pb-6">
      <Avatar provider={t.provider} src={t.avatar} size="2xl" />
      <div>
        <h2 className="text-[18px] font-semibold">{t.name}</h2>
        <p className="mt-1 text-muted-foreground">
          A {providerName[t.provider]} agent in <span className="text-foreground">{t.project}</span>. Tell it what to work on.
        </p>
      </div>
    </div>
  )
}

const bossIdeas = [
  "What’s everyone working on, and what’s stuck?",
  "Start an agent to fix whatever is failing in CI",
  "Look at how I use Flock and suggest one improvement",
  "Every evening, write me a summary of what shipped",
]

function BossIntro() {
  const boss = useStore((s) => s.state?.boss)
  return (
    <div className="flex flex-col items-start gap-4 px-5 pt-10 pb-6">
      <Avatar provider="boss" src={boss?.avatar} size="2xl" />
      <div className="max-w-[60ch]">
        <h2 className="text-[18px] font-semibold text-balance">{boss?.name ?? "Shepherd"} looks after your other agents</h2>
        <p className="mt-1 text-pretty text-muted-foreground">
          It checks in when agents finish, fail or need you, restarts what it can, starts new agents when work needs splitting up, and
          suggests better ways to run things, including changes to Flock itself. Ask it anything.
        </p>
      </div>
      <div className="flex flex-wrap gap-2">
        {bossIdeas.map((q) => (
          <Button key={q} variant="outline" size="sm" className="h-auto min-h-8 py-1.5 text-left whitespace-normal" onClick={() => window.dispatchEvent(new CustomEvent("flock:compose", { detail: q }))}>
            {q}
          </Button>
        ))}
      </div>
    </div>
  )
}

// MARK: Composer

function Composer({ t, boss }: { t?: Thread; boss?: boolean }) {
  const id = boss ? "boss" : t?.id
  const sendWith = useStore((s) => s.prefs.sendWith)
  const bossName = useStore((s) => s.state?.boss.name ?? "Shepherd")
  const [text, setText] = useState("")
  const [sending, setSending] = useState(false)
  const ref = useRef<HTMLTextAreaElement>(null)
  const drafts = useRef(new Map<string, string>())
  const block = t?.block
  const locked = block && (block.kind === "notInstalled" || ((block.kind === "terminal" || block.kind === "editor") && !block.canType))

  // One draft per conversation, kept while you look elsewhere.
  useLayoutEffect(() => {
    if (!id) return
    setText(drafts.current.get(id) ?? "")
    if (!locked) ref.current?.focus({ preventScroll: true })
  }, [id, locked])

  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    el.style.height = "auto"
    el.style.height = `${Math.min(el.scrollHeight, 280)}px`
  }, [text])

  useEffect(() => {
    const fill = (e: Event) => {
      const q = (e as CustomEvent<string>).detail
      setText(q)
      requestAnimationFrame(() => ref.current?.focus())
    }
    window.addEventListener("flock:compose", fill)
    return () => window.removeEventListener("flock:compose", fill)
  }, [])

  const update = (v: string) => {
    setText(v)
    if (id) drafts.current.set(id, v)
  }

  const send = async () => {
    const body = text.trim()
    if (!body || !id || sending) return
    setSending(true)
    const o = await act("send", { id, text: body })
    setSending(false)
    if (o.ok) {
      update("")
      if (o.text && !/^sent$/i.test(o.text)) toastQuiet(o.text)
      if (!boss && t) void loadTranscript(t.id, { force: true })
      else {
        const bid = get().state?.boss.threadId
        if (bid) void loadTranscript(bid, { force: true })
      }
    }
  }

  const name = boss ? bossName : t?.name ?? "agent"
  const placeholder = !t && !boss
    ? ""
    : block?.kind === "terminal" && block.canType
      ? `Message ${name} in ${block.label ?? "its terminal"}`
      : block?.kind === "working"
        ? `Message ${name}. It’ll read it when it finishes this step.`
        : `Message ${name}`

  return (
    <div className="shrink-0 px-4 pb-4">
      <div className="mx-auto max-w-[848px]">
        {t && t.queued.length > 0 && (
          <div className="mb-2 flex items-start gap-2 rounded-lg bg-muted px-3 py-2 text-[13px]">
            <Loader className="mt-0.5 size-3.5 shrink-0 text-muted-foreground" />
            <div className="min-w-0 flex-1">
              <p className="font-medium">{t.queued.length === 1 ? "1 message waiting" : `${t.queued.length} messages waiting`} until {t.name} finishes</p>
              {t.queued.map((q, i) => (
                <p key={i} className="truncate text-muted-foreground">{q}</p>
              ))}
            </div>
            <Button variant="ghost" size="xs" onClick={() => void act("unqueue", { id: t.id })}>
              Cancel
            </Button>
          </div>
        )}
        {t && block && block.kind !== "working" && <BlockBanner t={t} />}
        <div
          className={cn(
            "rounded-xl bg-card shadow-ring transition-[box-shadow] duration-150 ease-out focus-within:shadow-[0_0_0_1px_var(--ring),var(--ring-shadow)]",
            locked && "opacity-60",
          )}
        >
          <textarea
            ref={ref}
            value={text}
            rows={1}
            disabled={!!locked || (!t && !boss)}
            aria-label={placeholder || "Message"}
            placeholder={placeholder}
            onChange={(e) => update(e.target.value)}
            onKeyDown={(e) => {
              if (e.key !== "Enter" || e.nativeEvent.isComposing) return
              const wantsSend = sendWith === "enter" ? !e.shiftKey && !e.altKey : e.metaKey || e.ctrlKey
              if (wantsSend) {
                e.preventDefault()
                void send()
              }
            }}
            className="block max-h-[280px] w-full resize-none bg-transparent px-3.5 pt-3 pb-1 text-[var(--msg-size)] leading-[1.5] outline-none placeholder:text-subtle-foreground focus-visible:outline-none disabled:cursor-not-allowed"
          />
          <div className="flex items-center gap-2 px-2 pb-2 pl-3.5">
            <span className="flex-1 truncate text-[12px] text-subtle-foreground">
              {text ? (
                sendWith === "enter" ? "Enter to send · Shift Enter for a new line" : "⌘ Enter to send"
              ) : null}
            </span>
            <Button size="icon-sm" aria-label="Send" disabled={!text.trim() || !!locked || sending} onClick={() => void send()} className="rounded-lg">
              {sending ? <Loader className="motion-safe:animate-spin" /> : <ArrowUp />}
            </Button>
          </div>
        </div>
      </div>
    </div>
  )
}

function toastQuiet(text: string) {
  toast(text)
}

function BlockBanner({ t }: { t: Thread }) {
  const b = t.block!
  const [asking, setAsking] = useState(false)
  if (b.kind === "notInstalled") {
    return (
      <Banner icon={<CircleAlert />}>
        {providerName[t.provider]} isn’t installed on this Mac, so Flock can show this conversation but can’t continue it.
      </Banner>
    )
  }
  if (b.canType) {
    return (
      <Banner icon={<SquareTerminal />} actions={<Button variant="ghost" size="xs" onClick={() => void openTerminal(t)}>Show window</Button>}>
        Open in {b.label}. What you send here is typed into that window, so you can keep using both.
      </Banner>
    )
  }
  return (
    <Banner
      icon={<SquareTerminal />}
      actions={
        <>
          <Button variant="ghost" size="xs" onClick={() => void openTerminal(t)}>
            Show in {b.label ?? "terminal"}
          </Button>
          <Button
            size="xs"
            disabled={asking}
            onClick={async () => {
              setAsking(true)
              await takeOver(t)
              setAsking(false)
            }}
          >
            Continue here
          </Button>
        </>
      }
    >
      {t.name} is open in {b.label ?? "another app"}, which doesn’t accept typed input from other apps. Reply there, or continue it here and Flock closes it there first.
    </Banner>
  )
}

function Banner({ icon, children, actions }: { icon: ReactNode; children: ReactNode; actions?: ReactNode }) {
  return (
    <div className="mb-2 flex items-center gap-2.5 rounded-lg bg-muted px-3 py-2 text-[13px] text-muted-foreground [&>svg]:size-4 [&>svg]:shrink-0">
      {icon}
      <p className="min-w-0 flex-1 text-pretty">{children}</p>
      {actions && <div className="flex shrink-0 items-center gap-1">{actions}</div>}
    </div>
  )
}

