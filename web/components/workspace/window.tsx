import {
  Bell,
  ChevronDown,
  Hash,
  House,
  Plus,
  Search,
  Settings,
  SquarePen,
} from "lucide-react"
import { cn } from "@/lib/utils"
import {
  channels as demoChannels,
  dms as demoDms,
  type ChannelRow,
  type DmRow,
} from "@/lib/demo"
import { Avatar, CountBadge, Presence } from "./atoms"

// A static replica of the Mac app's window. The chrome (title bar, rail, sidebar) is aria-hidden
// decoration with no hover or focus; only the main and thread panes are live.
export function WorkspaceWindow({
  selected,
  reviewCount,
  channels = demoChannels,
  dms = demoDms,
  thread,
  label,
  className,
  children,
}: {
  selected: { channel: string } | { dm: number }
  reviewCount: number
  channels?: ChannelRow[]
  dms?: DmRow[]
  thread?: React.ReactNode
  label: string
  className?: string
  children: React.ReactNode
}) {
  return (
    <div
      role="region"
      aria-label={label}
      className={cn(
        "flex flex-col overflow-hidden rounded-xl border border-transparent bg-rail text-start shadow-window",
        className
      )}
    >
      <TitleBar />
      <div className="flex min-h-0 flex-1">
        <Rail />
        <div className="mr-1 mb-1 ml-1 flex min-h-0 min-w-0 flex-1 overflow-hidden rounded-lg lg:ml-0">
          <Sidebar
            selected={selected}
            reviewCount={reviewCount}
            channels={channels}
            dms={dms}
          />
          <div className="relative flex min-w-0 flex-1 bg-background">
            <div className="flex min-w-0 flex-1 flex-col">{children}</div>
            {thread}
          </div>
        </div>
      </div>
    </div>
  )
}

function TitleBar() {
  return (
    <div
      aria-hidden
      className="relative flex h-10 shrink-0 items-center px-3.5"
    >
      <div className="flex gap-2">
        <span className="size-3 rounded-full bg-sidebar-border" />
        <span className="size-3 rounded-full bg-sidebar-border" />
        <span className="size-3 rounded-full bg-sidebar-border" />
      </div>
      <div className="absolute inset-x-0 mx-auto hidden h-7 w-[min(560px,56%)] items-center gap-2 rounded-md bg-sidebar px-2.5 text-[13px] text-on-sidebar-dim shadow-[inset_0_0_0_1px_var(--band-ring)] sm:flex">
        <Search className="size-3.5" strokeWidth={2.25} />
        <span className="truncate">Search agents, projects and channels</span>
        <span className="ms-auto text-meta font-bold">⌘K</span>
      </div>
    </div>
  )
}

function Rail() {
  return (
    <div
      aria-hidden
      className="hidden w-[70px] shrink-0 flex-col items-center gap-4 pt-1.5 pb-3 lg:flex"
    >
      <span className="flex size-9 items-center justify-center rounded-lg bg-on-sidebar text-[17px] font-black text-band">
        F
      </span>
      <RailItem label="Home" active>
        <House className="size-[18px]" strokeWidth={2.25} />
      </RailItem>
      <RailItem label="Activity" badge={1}>
        <Bell className="size-[18px]" strokeWidth={2.25} />
      </RailItem>
      <div className="flex-1" />
      <RailItem label="New">
        <Plus className="size-[18px]" strokeWidth={2.5} />
      </RailItem>
      <RailItem label="Settings">
        <Settings className="size-[18px]" strokeWidth={2.25} />
      </RailItem>
      <Avatar who="you" size={36} className="rounded-lg" />
    </div>
  )
}

function RailItem({
  label,
  active,
  badge,
  children,
}: {
  label: string
  active?: boolean
  badge?: number
  children: React.ReactNode
}) {
  return (
    <div className="flex flex-col items-center gap-1 text-[11px] font-bold text-on-sidebar">
      <span
        className={cn(
          "relative flex size-9 items-center justify-center rounded-lg",
          active ? "bg-sidebar-accent" : "",
          label === "New" && "rounded-full bg-sidebar-accent"
        )}
      >
        {children}
        {badge ? (
          <CountBadge
            count={badge}
            className="absolute -top-1.5 -right-2 ring-2 ring-rail"
          />
        ) : null}
      </span>
      {label}
    </div>
  )
}

function Sidebar({
  selected,
  reviewCount,
  channels,
  dms,
}: {
  selected: { channel: string } | { dm: number }
  reviewCount: number
  channels: ChannelRow[]
  dms: DmRow[]
}) {
  return (
    <div
      aria-hidden
      className="hidden w-[220px] shrink-0 flex-col overflow-hidden bg-sidebar text-[15px] text-on-sidebar-dim md:flex lg:w-[260px]"
    >
      <div className="flex h-[49px] shrink-0 items-center justify-between border-b border-sidebar-border ps-4 pe-2.5">
        <span className="text-lg font-black text-on-sidebar">Flock</span>
        <span className="flex size-8 items-center justify-center rounded-full bg-on-sidebar text-band">
          <SquarePen className="size-4" strokeWidth={2.25} />
        </span>
      </div>
      <div className="flex min-h-0 flex-1 flex-col gap-px overflow-hidden px-2 py-2.5">
        <Row>
          <Bell className="size-4 shrink-0" strokeWidth={2.25} />
          <span className="flex-1">Activity</span>
          <CountBadge count={1} />
        </Row>
        <Section>Channels</Section>
        {channels.map((c) => {
          const on = "channel" in selected && selected.channel === c.name
          const count = c.name === "review" ? reviewCount : 0
          return (
            <Row key={c.name} selected={on} bold={c.unread || count > 0}>
              <Hash className="size-4 shrink-0" strokeWidth={2.25} />
              <span className="min-w-0 flex-1 truncate">{c.name}</span>
              {count > 0 ? (
                <CountBadge count={count} />
              ) : c.working ? (
                <span className="me-1.5 size-2 rounded-full bg-presence" />
              ) : null}
            </Row>
          )
        })}
        <Section>Direct messages</Section>
        {dms.map((d, i) => {
          const on = "dm" in selected && selected.dm === i
          return (
            <Row
              key={d.title}
              selected={on}
              bold={d.unread || d.state === "needs-you"}
            >
              <span className="relative shrink-0">
                <Avatar who={d.provider} size={18} />
                <Presence
                  working={d.state === "working"}
                  className={cn("size-2", on && "ring-sidebar-primary")}
                />
              </span>
              <span className="min-w-0 flex-1 truncate">{d.title}</span>
              {d.state === "needs-you" ? <CountBadge count={1} /> : null}
            </Row>
          )
        })}
        <Row>
          <Plus className="size-4 shrink-0" strokeWidth={2.25} />
          <span>New message</span>
        </Row>
      </div>
    </div>
  )
}

function Section({ children }: { children: React.ReactNode }) {
  return (
    <div className="mt-3.5 mb-0.5 flex h-7 items-center gap-1.5 px-2 text-on-sidebar-dim">
      <ChevronDown className="size-3.5" strokeWidth={2.5} />
      {children}
    </div>
  )
}

function Row({
  selected,
  bold,
  children,
}: {
  selected?: boolean
  bold?: boolean
  children: React.ReactNode
}) {
  return (
    <div
      className={cn(
        "flex h-7 shrink-0 items-center gap-2 rounded-md px-2",
        bold && "font-bold text-on-sidebar",
        selected && "bg-sidebar-primary text-sidebar-primary-foreground"
      )}
    >
      {children}
    </div>
  )
}
