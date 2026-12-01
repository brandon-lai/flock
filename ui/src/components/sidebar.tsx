import { useEffect, useMemo, useRef, type ReactNode } from "react"
import { ChevronLeft, ChevronRight, ChevronDown, EyeOff, Hash, Inbox, PanelLeft, Plus, Search, Settings, SquarePen } from "lucide-react"
import { Avatar, MeAvatar, ProviderMark, StateDot } from "@/components/avatar"
import { EntityContextMenu } from "@/components/entity-menu"
import { Kbd } from "@/components/ui/kbd"
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover"
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip"
import { unhide } from "@/lib/actions"
import { dragRegion } from "@/lib/chrome"
import { attention, mod, providerName, stateLabel } from "@/lib/format"
import { goBack, goForward, navigate, openDialog, routeKey, savePrefs, setSidebarOrder, useStore, type SectionId } from "@/lib/store"
import type { AgentState, Channel, Thread } from "@/lib/types"
import { cn } from "@/lib/utils"

export function Sidebar() {
  const state = useStore((s) => s.state)
  const prefs = useStore((s) => s.prefs)
  const route = useStore((s) => s.route)
  const back = useStore((s) => s.back.length)
  const fwd = useStore((s) => s.forward.length)
  const fullscreen = useStore((s) => s.fullscreen)
  const current = routeKey(route)

  const threads = useMemo(() => (state?.threads ?? []).filter((t) => !t.boss && !t.hidden), [state])
  const boss = state?.threads.find((t) => t.boss)
  const channels = useMemo(() => (state?.channels ?? []).filter((c) => !c.hidden), [state])
  const standup = channels.find((c) => c.kind === "standup")
  const projectChannels = channels.filter((c) => c.kind !== "standup")
  const needs = threads.filter((t) => t.state === "needsYou" && !t.muted).length
  const hiddenCount = (state?.threads ?? []).filter((t) => t.hidden).length + (state?.channels ?? []).filter((c) => c.hidden).length

  const sorted = useMemo(() => sortThreads(threads, prefs.sortBy), [threads, prefs.sortBy])
  const starred = sorted.filter((t) => t.starred)
  const dms = sorted.filter((t) => !t.starred)

  // Publish the visible order so ⌥⇧⌘↓ walks unread rows the way you see them.
  useEffect(() => {
    const keys = ["boss", ...(standup ? [standup.key] : [])]
    for (const s of prefs.sections) {
      if (s === "starred") keys.push(...starred.map((t) => t.id))
      if (s === "channels") keys.push(...projectChannels.map((c) => c.key))
      if (s === "dms") keys.push(...dms.map((t) => t.id))
    }
    setSidebarOrder(keys)
  })

  const resize = useRef<{ x: number; w: number } | null>(null)

  return (
    <aside
      aria-label="Sidebar"
      className="relative flex h-full shrink-0 flex-col bg-sidebar text-sidebar-foreground"
      style={{ width: "var(--sidebar-w)" }}
    >
      <div {...dragRegion()} className={cn("drag-region flex h-(--head) shrink-0 items-center gap-0.5 pr-2", fullscreen ? "pl-3" : "pl-(--lights-w)")}>
        <SideIcon label="Hide sidebar" kbd="⌃⌘S" onClick={() => savePrefs({ sidebarCollapsed: true })}>
          <PanelLeft />
        </SideIcon>
        <SideIcon label="Back" kbd={`${mod}[`} onClick={goBack} disabled={!back}>
          <ChevronLeft />
        </SideIcon>
        <SideIcon label="Forward" kbd={`${mod}]`} onClick={goForward} disabled={!fwd}>
          <ChevronRight />
        </SideIcon>
        <span className="flex-1" />
        <SideIcon label="New agent" kbd={`${mod}N`} onClick={() => openDialog({ kind: "new" })}>
          <SquarePen />
        </SideIcon>
      </div>

      <div className="px-2 pb-2">
        <button
          type="button"
          onClick={() => openDialog({ kind: "search" })}
          className="press flex h-8 w-full items-center gap-2 rounded-lg bg-sidebar-accent px-2.5 text-left text-sidebar-muted hover:text-sidebar-foreground"
        >
          <Search className="size-3.5" strokeWidth={2} />
          <span className="flex-1">Search</span>
          <Kbd className="bg-transparent text-[11px] text-sidebar-muted">{mod}K</Kbd>
        </button>
      </div>

      <nav className="min-h-0 flex-1 overflow-y-auto overscroll-contain px-2 pb-3" aria-label="Conversations">
        <Row icon={<Inbox className="size-4" />} name="Inbox" selected={route.kind === "inbox"} onClick={() => navigate({ kind: "inbox" })} badge={needs || undefined} />
        {state?.boss.enabled !== false && (
          <BossRow boss={boss} name={state?.boss.name ?? "Shepherd"} avatar={state?.boss.avatar} selected={route.kind === "boss"} />
        )}
        {standup && <ChannelRow c={standup} selected={current === standup.key} />}

        {prefs.sections.map((s) => (
          <SectionBlock key={s} id={s} starred={starred} channels={projectChannels} dms={dms} current={current} />
        ))}
      </nav>

      <div className="flex h-12 shrink-0 items-center gap-1 border-t border-sidebar-border px-2">
        <button
          type="button"
          onClick={() => navigate({ kind: "settings", tab: "profile" })}
          className="press flex h-8 min-w-0 flex-1 items-center gap-2 rounded-md px-1.5 text-left hover:bg-sidebar-accent"
        >
          <MeAvatar initials={state?.me.initials ?? "?"} src={state?.me.avatar} size="sm" />
          <span className="truncate font-medium">{state?.me.name ?? "You"}</span>
        </button>
        {hiddenCount > 0 && <HiddenPopover count={hiddenCount} />}
        <SideIcon label="Settings" kbd={`${mod},`} onClick={() => navigate({ kind: "settings" })}>
          <Settings />
        </SideIcon>
      </div>

      <div
        role="separator"
        tabIndex={0}
        aria-orientation="vertical"
        aria-label="Resize sidebar"
        aria-valuemin={200}
        aria-valuemax={380}
        aria-valuenow={prefs.sidebarWidth}
        className="absolute inset-y-0 -right-1 z-10 w-2 cursor-col-resize outline-none after:absolute after:inset-y-0 after:left-[3px] after:w-[2px] after:bg-ring after:opacity-0 after:transition-opacity after:duration-150 focus-visible:after:opacity-100 focus-visible:after:transition-none hover:after:opacity-40"
        onKeyDown={(e) => {
          const step = e.shiftKey ? 32 : 8
          const next =
            e.key === "ArrowLeft" ? prefs.sidebarWidth - step : e.key === "ArrowRight" ? prefs.sidebarWidth + step : e.key === "Home" ? 200 : e.key === "End" ? 380 : null
          if (next === null) return
          e.preventDefault()
          savePrefs({ sidebarWidth: Math.min(380, Math.max(200, next)) })
        }}
        onPointerDown={(e) => {
          resize.current = { x: e.clientX, w: prefs.sidebarWidth }
          try {
            e.currentTarget.setPointerCapture(e.pointerId)
          } catch {
            /* the pointer may already be up */
          }
        }}
        onPointerMove={(e) => {
          if (!resize.current) return
          const w = Math.round(Math.min(380, Math.max(200, resize.current.w + e.clientX - resize.current.x)))
          document.documentElement.style.setProperty("--sidebar-w", `${w}px`)
        }}
        onPointerUp={(e) => {
          if (!resize.current) return
          const w = Math.round(Math.min(380, Math.max(200, resize.current.w + e.clientX - resize.current.x)))
          resize.current = null
          document.documentElement.style.removeProperty("--sidebar-w")
          savePrefs({ sidebarWidth: w })
        }}
        onDoubleClick={() => savePrefs({ sidebarWidth: 248 })}
      />
    </aside>
  )
}

function sortThreads(list: Thread[], by: string) {
  const out = [...list]
  if (by === "name") out.sort((a, b) => a.name.localeCompare(b.name))
  else if (by === "recent") out.sort((a, b) => b.updated - a.updated)
  else out.sort((a, b) => attention(a) - attention(b) || b.updated - a.updated)
  return out
}

const sectionTitle: Record<SectionId, string> = { starred: "Starred", channels: "Channels", dms: "Direct messages" }

function SectionBlock({ id, starred, channels, dms, current }: { id: SectionId; starred: Thread[]; channels: Channel[]; dms: Thread[]; current: string | null }) {
  const prefs = useStore((s) => s.prefs)
  const collapsed = !!prefs.collapsed[id]
  if (id === "starred" && !starred.length) return null
  if (id === "channels" && !channels.length) return null

  const toggle = () => savePrefs({ collapsed: { ...prefs.collapsed, [id]: !collapsed } })
  // A folded section still shows what’s unread or open, the way Slack does.
  const keep = (key: string, unread: boolean) => !collapsed || unread || key === current

  let body: ReactNode
  if (id === "starred") body = starred.filter((t) => keep(t.id, t.unread)).map((t) => <DMRow key={t.id} t={t} selected={current === t.id} />)
  else if (id === "channels") body = channels.filter((c) => keep(c.key, c.unread)).map((c) => <ChannelRow key={c.key} c={c} selected={current === c.key} />)
  else body = <DMGroups dms={dms.filter((t) => keep(t.id, t.unread))} current={current} />

  return (
    <section className="mt-4" aria-label={sectionTitle[id]}>
      <div className="group/section flex h-7 items-center">
        <button
          type="button"
          onClick={toggle}
          aria-expanded={!collapsed}
          className="flex h-7 min-w-0 flex-1 items-center gap-1 rounded-md px-2 text-left text-[12px] font-medium text-sidebar-muted hover:text-sidebar-foreground"
        >
          {sectionTitle[id]}
          <ChevronDown className={cn("size-3 transition-transform duration-150 ease-out", collapsed && "-rotate-90")} strokeWidth={2.25} />
        </button>
        {id === "dms" && (
          <SideIcon label="New agent" onClick={() => openDialog({ kind: "new" })} className="size-6 opacity-0 group-hover/section:opacity-100 focus-visible:opacity-100">
            <Plus />
          </SideIcon>
        )}
      </div>
      <div className="flex flex-col gap-px">{body}</div>
    </section>
  )
}

const stateOrder: AgentState[] = ["needsYou", "working", "failed", "idle"]

function DMGroups({ dms, current }: { dms: Thread[]; current: string | null }) {
  const groupBy = useStore((s) => s.prefs.groupBy)
  if (groupBy === "none") return <>{dms.map((t) => <DMRow key={t.id} t={t} selected={current === t.id} />)}</>
  const groups = new Map<string, Thread[]>()
  const label = (t: Thread) => (groupBy === "project" ? t.project || "No project" : groupBy === "provider" ? providerName[t.provider] : stateLabel[t.state])
  const order = (t: Thread) => (groupBy === "state" ? stateOrder.indexOf(t.state) : 0)
  for (const t of [...dms].sort((a, b) => order(a) - order(b))) {
    const k = label(t)
    groups.set(k, [...(groups.get(k) ?? []), t])
  }
  return (
    <>
      {[...groups].map(([name, list]) => (
        <div key={name} className="mt-1.5 first:mt-0">
          <div className="flex h-6 items-center gap-1.5 px-2 text-[12px] text-sidebar-muted">
            <span className="truncate">{name}</span>
            <span className="tabular-nums opacity-70">{list.length}</span>
          </div>
          {list.map((t) => <DMRow key={t.id} t={t} selected={current === t.id} />)}
        </div>
      ))}
    </>
  )
}

interface RowProps {
  icon: ReactNode
  name: string
  selected: boolean
  unread?: boolean
  muted?: boolean
  badge?: number
  trailing?: ReactNode
  preview?: string
  onClick: () => void
}

function Row({ icon, name, selected, unread, muted, badge, trailing, preview, onClick, ...rest }: RowProps) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-current={selected ? "page" : undefined}
      {...rest}
      className={cn(
        "group/row flex w-full min-w-0 items-center gap-2 rounded-md px-2 text-left transition-[background-color,color] duration-150 ease-out",
        preview ? "py-1.5" : "h-[var(--row-h)]",
        selected
          ? "bg-sidebar-selected text-sidebar-selected-foreground"
          : cn("hover:bg-sidebar-accent", unread ? "text-sidebar-foreground" : "text-sidebar-muted hover:text-sidebar-foreground"),
        muted && !selected && "opacity-60",
      )}
    >
      <span className={cn("grid shrink-0 place-items-center self-start", preview ? "mt-px" : "self-center")}>{icon}</span>
      <span className="flex min-w-0 flex-1 flex-col">
        <span className={cn("truncate", unread && "font-semibold")}>{name}</span>
        {preview && <span className={cn("truncate text-[12px]", selected ? "opacity-80" : "text-sidebar-muted")}>{preview}</span>}
      </span>
      {trailing}
      {!!badge && (
        <span className="grid h-[18px] min-w-[18px] place-items-center rounded-full bg-badge px-1 text-[11px] font-semibold text-badge-foreground tabular-nums">
          <span aria-hidden>{badge}</span>
          <span className="sr-only">, {badge} waiting on you</span>
        </span>
      )}
      {unread && <span className="sr-only">, unread</span>}
    </button>
  )
}

function DMRow({ t, selected }: { t: Thread; selected: boolean }) {
  const previews = useStore((s) => s.prefs.previews)
  const bossName = useStore((s) => s.state?.boss.name ?? "Shepherd")
  const preview = previews ? (t.state === "working" ? t.activity : t.state === "needsYou" ? t.waitingFor : undefined) ?? t.preview : undefined
  return (
    <EntityContextMenu target={{ kind: "thread", thread: t }}>
      <Row
        icon={<Avatar provider={t.provider} src={t.avatar} size="sm" state={t.state} ring={selected ? "ring-sidebar-selected" : "ring-sidebar"} />}
        name={t.name}
        selected={selected}
        unread={t.unread}
        muted={t.muted}
        preview={preview}
        onClick={() => navigate({ kind: "dm", id: t.id })}
        trailing={
          t.byBoss ? (
            <Tooltip>
              <TooltipTrigger render={<span className="grid size-4 shrink-0 place-items-center rounded-[4px] bg-sidebar-accent text-sidebar-muted" />}>
                <ProviderMark provider="boss" className="size-3" />
              </TooltipTrigger>
              <TooltipContent side="right">Started by {bossName}</TooltipContent>
              <span className="sr-only">, started by {bossName}</span>
            </Tooltip>
          ) : undefined
        }
      />
    </EntityContextMenu>
  )
}

function BossRow({ boss, name, avatar, selected }: { boss?: Thread; name: string; avatar?: string; selected: boolean }) {
  const row = (
    <Row
      icon={<Avatar provider="boss" src={avatar} size="sm" state={boss?.state === "working" ? "working" : boss?.state === "needsYou" ? "needsYou" : undefined} ring={selected ? "ring-sidebar-selected" : "ring-sidebar"} />}
      name={name}
      selected={selected}
      unread={boss?.unread}
      onClick={() => navigate({ kind: "boss" })}
    />
  )
  return boss ? <EntityContextMenu target={{ kind: "thread", thread: boss }}>{row}</EntityContextMenu> : <EntityContextMenu target={{ kind: "boss" }}>{row}</EntityContextMenu>
}

function ChannelRow({ c, selected }: { c: Channel; selected: boolean }) {
  return (
    <EntityContextMenu target={{ kind: "channel", channel: c }}>
      <Row
        icon={c.avatar ? <Avatar provider="flock" src={c.avatar} size="sm" /> : <Hash className="size-4" strokeWidth={2} />}
        name={c.name}
        selected={selected}
        unread={c.unread}
        badge={c.badge || undefined}
        onClick={() => navigate({ kind: "channel", key: c.key })}
        trailing={c.working > 0 && !selected ? <StateDot state="working" className="size-1.5" /> : undefined}
      />
    </EntityContextMenu>
  )
}

function SideIcon({ label, kbd, children, className, ...props }: { label: string; kbd?: string; children: ReactNode; className?: string; onClick: () => void; disabled?: boolean }) {
  return (
    <Tooltip>
      <TooltipTrigger
        render={
          <button
            type="button"
            aria-label={label}
            {...props}
            className={cn(
              "press grid size-7 shrink-0 place-items-center rounded-md text-sidebar-muted hover:bg-sidebar-accent hover:text-sidebar-foreground disabled:opacity-40 disabled:hover:bg-transparent [&_svg]:size-4",
              className,
            )}
          >
            {children}
          </button>
        }
      />
      <TooltipContent side="bottom">
        {label}
        {kbd && <Kbd className="ml-1.5">{kbd}</Kbd>}
      </TooltipContent>
    </Tooltip>
  )
}

function HiddenPopover({ count }: { count: number }) {
  const state = useStore((s) => s.state)
  const hidden = [
    ...(state?.channels ?? []).filter((c) => c.hidden).map((c) => ({ key: c.key, name: `#${c.name}`, icon: <Hash className="size-4" /> })),
    ...(state?.threads ?? []).filter((t) => t.hidden).map((t) => ({ key: t.id, name: t.name, icon: <Avatar provider={t.provider} src={t.avatar} size="sm" /> })),
  ]
  return (
    <Popover>
      <PopoverTrigger
        render={
          <button type="button" aria-label={`${count} hidden`} className="press flex h-7 items-center gap-1 rounded-md px-1.5 text-[12px] text-sidebar-muted hover:bg-sidebar-accent hover:text-sidebar-foreground">
            <EyeOff className="size-3.5" />
            <span className="tabular-nums">{count}</span>
          </button>
        }
      />
      <PopoverContent side="top" align="end" className="w-72 p-1.5">
        <p className="px-2 pt-1 pb-2 text-[12px] text-muted-foreground">Hidden from the sidebar. They still run, and search still finds them.</p>
        <ul className="max-h-72 overflow-y-auto overscroll-contain">
          {hidden.map((h) => (
            <li key={h.key} className="flex h-8 items-center gap-2 rounded-md px-2 hover:bg-accent">
              {h.icon}
              <span className="min-w-0 flex-1 truncate">{h.name}</span>
              <button type="button" className="press rounded px-1.5 py-0.5 text-[12px] font-medium text-link hover:bg-accent-strong" onClick={() => void unhide(h.key)}>
                Show
              </button>
            </li>
          ))}
        </ul>
      </PopoverContent>
    </Popover>
  )
}
