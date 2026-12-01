import { useMemo, type ReactNode } from "react"
import { CalendarClock, CircleAlert, FileDiff, FolderOpen, Hand, Hash, MoreHorizontal, Plus, Send } from "lucide-react"
import { Avatar, ProviderMark, StateDot } from "@/components/avatar"
import { EntityDropdown } from "@/components/entity-menu"
import { Markdown } from "@/components/markdown"
import { DaySections, HeaderIcon, MessageRow } from "@/components/thread"
import { Button } from "@/components/ui/button"
import { Empty, EmptyContent, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from "@/components/ui/empty"
import { postStandup, reveal as revealFolder } from "@/lib/actions"
import { dragRegion } from "@/lib/chrome"
import { ago, duration, plural, providerShort, stateLabel, tildePath } from "@/lib/format"
import { navigate, openDialog, set, useNow, useStore } from "@/lib/store"
import type { Channel, ReviewPost, StandupPost, Thread } from "@/lib/types"
import { cn } from "@/lib/utils"

function ViewHeader({ icon, title, sub, children }: { icon?: ReactNode; title: ReactNode; sub?: ReactNode; children?: ReactNode }) {
  return (
    <header {...dragRegion()} className="drag-region flex h-(--head) shrink-0 items-center gap-2.5 border-b border-border head-x">
      {icon}
      <div className="flex min-w-0 flex-1 items-baseline gap-2">
        <h1 className="truncate text-[14px] font-semibold">{title}</h1>
        {sub && <span className="hidden min-w-0 truncate text-[12px] text-muted-foreground @[520px]:inline">{sub}</span>}
      </div>
      <div className="flex shrink-0 items-center gap-1">{children}</div>
    </header>
  )
}

const openPost = (p: ReviewPost) => {
  set({ reveal: { threadId: p.threadId, turnKey: p.turnKeys[p.turnKeys.length - 1] } })
  navigate({ kind: "dm", id: p.threadId })
}

// MARK: Inbox

export function InboxView() {
  const state = useStore((s) => s.state)
  const at = useNow()
  const threads = useMemo(() => (state?.threads ?? []).filter((t) => !t.boss && !t.hidden), [state])
  const needs = threads.filter((t) => t.state === "needsYou")
  const failed = threads.filter((t) => t.state === "failed")
  const working = threads.filter((t) => t.state === "working").sort((a, b) => b.updated - a.updated)
  const finished = useMemo(
    () =>
      (state?.posts ?? [])
        .filter((p) => p.kind === "finished" && threads.some((t) => t.id === p.threadId && t.state === "idle"))
        .sort((a, b) => b.ended - a.ended)
        .slice(0, 12),
    [state, threads],
  )
  const empty = !needs.length && !failed.length && !working.length && !finished.length
  const parts = [needs.length && `${needs.length} need${needs.length === 1 ? "s" : ""} you`, working.length && `${working.length} working`].filter(Boolean)

  return (
    <div className="flex h-full min-w-0 flex-col">
      <ViewHeader title="Inbox" sub={parts.join(" · ") || "All clear"}>
        <Button size="sm" variant="ghost" className="text-muted-foreground hover:text-foreground" onClick={() => openDialog({ kind: "new" })}>
          <Plus />
          New agent
        </Button>
      </ViewHeader>
      <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain">
        {empty ? (
          <Empty className="h-full">
            <EmptyHeader>
              <EmptyMedia variant="icon">
                <ProviderMark provider="flock" />
              </EmptyMedia>
              <EmptyTitle>Nothing waiting</EmptyTitle>
              <EmptyDescription>When an agent finishes, gets stuck or needs a decision, it shows up here first.</EmptyDescription>
            </EmptyHeader>
            <EmptyContent>
              <Button onClick={() => openDialog({ kind: "new" })}>Start an agent</Button>
            </EmptyContent>
          </Empty>
        ) : (
          <div className="mx-auto flex max-w-[880px] flex-col gap-6 px-3 py-4">
            {needs.length > 0 && (
              <InboxSection title="Needs you" count={needs.length}>
                {needs.map((t) => (
                  <InboxRow key={t.id} t={t} at={at} line={t.waitingFor ?? t.preview} tone="warning" icon={<Hand />} />
                ))}
              </InboxSection>
            )}
            {failed.length > 0 && (
              <InboxSection title="Stopped on an error" count={failed.length}>
                {failed.map((t) => (
                  <InboxRow key={t.id} t={t} at={at} line={t.error ?? t.preview} tone="destructive" icon={<CircleAlert />} />
                ))}
              </InboxSection>
            )}
            {working.length > 0 && (
              <InboxSection title="Working" count={working.length}>
                {working.map((t) => (
                  <InboxRow key={t.id} t={t} at={at} line={t.activity ? t.activity.charAt(0).toUpperCase() + t.activity.slice(1) : "Working"} live />
                ))}
              </InboxSection>
            )}
            {finished.length > 0 && (
              <InboxSection title="Finished" count={finished.length}>
                {finished.map((p) => {
                  const t = threads.find((x) => x.id === p.threadId)!
                  return <InboxRow key={p.id} t={t} at={at} when={p.ended} line={p.headline} meta={p.files.length ? plural(p.files.length, "file") : undefined} onOpen={() => openPost(p)} />
                })}
              </InboxSection>
            )}
          </div>
        )}
      </div>
    </div>
  )
}

function InboxSection({ title, count, children }: { title: string; count: number; children: ReactNode }) {
  return (
    <section aria-label={title}>
      <h2 className="flex h-7 items-center gap-2 px-2 text-[12px] font-medium text-muted-foreground">
        {title}
        <span className="tabular-nums text-subtle-foreground">{count}</span>
      </h2>
      <ul className="flex flex-col">{children}</ul>
    </section>
  )
}

function InboxRow({ t, at, line, icon, tone, live, when, meta, onOpen }: {
  t: Thread
  at: number
  line: string
  icon?: ReactNode
  tone?: "warning" | "destructive"
  live?: boolean
  when?: number
  meta?: string
  onOpen?: () => void
}) {
  return (
    <li>
      <button
        type="button"
        onClick={onOpen ?? (() => navigate({ kind: "dm", id: t.id }))}
        className="group/inbox flex w-full items-start gap-3 rounded-lg px-2 py-2 text-left transition-[background-color] duration-150 ease-out hover:bg-accent"
      >
        <Avatar provider={t.provider} src={t.avatar} size="lg" state={t.state} />
        <span className="flex min-w-0 flex-1 flex-col gap-0.5">
          <span className="flex items-baseline gap-2">
            <span className={cn("truncate font-semibold", !t.unread && "font-medium")}>{t.name}</span>
            <span className="shrink-0 text-[12px] text-muted-foreground">
              {providerShort[t.provider]} · {t.project}
            </span>
            <span className="ml-auto shrink-0 text-[12px] text-subtle-foreground tabular-nums">{ago(when ?? t.updated, at)}</span>
          </span>
          <span
            className={cn(
              "flex min-w-0 items-start gap-1.5 text-[13px] [&>svg]:mt-[2px] [&>svg]:size-3.5 [&>svg]:shrink-0",
              tone === "warning" ? "text-on-warning-tint" : tone === "destructive" ? "text-destructive" : "text-muted-foreground",
            )}
          >
            {icon}
            <span className={cn("line-clamp-2 min-w-0 text-pretty", live && "shimmer-text")}>{line}</span>
            {meta && <span className="ml-auto shrink-0 pl-2 text-[12px] text-subtle-foreground">{meta}</span>}
          </span>
        </span>
      </button>
    </li>
  )
}

// MARK: Standup

const weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

function nextLabel(at: number | undefined, now: number) {
  if (!at) return "Off"
  const d = new Date(at)
  const time = d.toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" })
  const days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() - new Date(new Date(now).setHours(0, 0, 0, 0)).getTime()) / 86_400_000)
  return days === 0 ? `today at ${time}` : days === 1 ? `tomorrow at ${time}` : `${weekdays[d.getDay()]} at ${time}`
}

export function StandupView({ channel }: { channel: Channel }) {
  const posts = useStore((s) => s.state?.standups)
  const next = useStore((s) => s.state?.nextStandup)
  const at = useNow()
  const sorted = useMemo(() => [...(posts ?? [])].sort((a, b) => a.at - b.at), [posts])

  return (
    <div className="flex h-full min-w-0 flex-col">
      <ViewHeader
        icon={channel.avatar ? <Avatar provider="flock" src={channel.avatar} size="md" /> : <Hash className="size-4 text-muted-foreground" />}
        title={channel.name}
        sub={next ? `Next standup ${nextLabel(next, at)}` : "Scheduled standups are off"}
      >
        <HeaderIcon label="Schedule" onClick={() => navigate({ kind: "settings", tab: "standup" })}>
          <CalendarClock />
        </HeaderIcon>
        <Button size="sm" variant="secondary" onClick={() => void postStandup()}>
          <Send />
          Post now
        </Button>
        <EntityDropdown
          target={{ kind: "channel", channel }}
          trigger={
            <Button variant="ghost" size="icon-sm" aria-label="More" className="text-muted-foreground hover:text-foreground">
              <MoreHorizontal />
            </Button>
          }
        />
      </ViewHeader>
      <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain">
        <div className="mx-auto flex min-h-full max-w-[880px] flex-col justify-end pt-4 pb-6">
          <div className="px-5 pb-4">
            <span className="grid size-12 place-items-center rounded-xl bg-muted text-muted-foreground [&_svg]:size-5">
              <CalendarClock />
            </span>
            <h2 className="mt-3 text-[18px] font-semibold">#{channel.name}</h2>
            <p className="mt-1 max-w-[60ch] text-pretty text-muted-foreground">
              Every morning Flock asks each agent what it got done, what it’s on now and what’s in its way, and posts the answers here. Change the
              time in Settings, or post one now.
            </p>
          </div>
          <DaySections items={sorted} at={(p) => p.at} now={at} render={(p) => <StandupMessage key={p.id} post={p} />} />
        </div>
      </div>
    </div>
  )
}

function StandupMessage({ post }: { post: StandupPost }) {
  const threads = useStore((s) => s.state?.threads)
  const since = new Date(post.since).toLocaleString(undefined, { weekday: "short", hour: "numeric", minute: "2-digit" })
  const shipped = post.entries.filter((e) => e.done.length).length
  return (
    <MessageRow
      at={post.at}
      name={
        <>
          Flock <span className="ml-1 text-[12px] font-normal text-muted-foreground">{post.manual ? "standup you asked for" : "daily standup"}</span>
        </>
      }
      avatar={
        <span className="grid size-8 place-items-center rounded-lg bg-muted text-foreground [&_svg]:size-4">
          <ProviderMark provider="flock" />
        </span>
      }
    >
      <p className="text-[var(--msg-size)] text-muted-foreground">
        Since {since}: {plural(post.entries.length, "agent")} active, {shipped} finished something.
      </p>
      <ul className="mt-2 flex flex-col gap-2.5">
        {post.entries.map((e) => {
          const t = threads?.find((x) => x.id === e.threadId)
          return (
            <li key={e.threadId} className="flex gap-2.5">
              <Avatar provider={e.provider} src={t?.avatar} size="md" state={e.state} className="mt-0.5" />
              <div className="min-w-0 flex-1 text-[var(--msg-size)]">
                <p className="flex items-baseline gap-2">
                  <button type="button" onClick={() => navigate({ kind: "dm", id: e.threadId })} className="truncate font-semibold hover:underline">
                    {t?.name ?? e.title}
                  </button>
                  <span className="shrink-0 text-[12px] text-muted-foreground">{e.project}</span>
                </p>
                {e.done.map((d, i) => (
                  <p key={i} className="selectable text-pretty">
                    <span className="text-success">Done</span> · {d}
                  </p>
                ))}
                {e.moreDone > 0 && <p className="text-[12px] text-muted-foreground">and {e.moreDone} more</p>}
                {e.state === "working" && e.activity && <p className="text-muted-foreground">Now · {e.activity}</p>}
                {e.blocker && e.state === "failed" && <p className="font-medium text-destructive">{e.blocker}</p>}
                {e.blocker && e.state !== "failed" && (
                  <p className="text-on-warning-tint">
                    <span className="font-medium">Blocked</span> · {e.blocker}
                  </p>
                )}
                {!e.done.length && e.state !== "working" && !e.blocker && <p className="text-muted-foreground">{stateLabel[e.state]}, nothing new.</p>}
              </div>
            </li>
          )
        })}
      </ul>
    </MessageRow>
  )
}

// MARK: Project channel

export function ProjectView({ channel }: { channel: Channel }) {
  const state = useStore((s) => s.state)
  const at = useNow()
  const agents = useMemo(() => (state?.threads ?? []).filter((t) => !t.boss && t.projectPath === channel.path), [state, channel.path])
  const posts = useMemo(() => (state?.posts ?? []).filter((p) => p.projectPath === channel.path).sort((a, b) => a.postedAt - b.postedAt), [state, channel.path])

  return (
    <div className="flex h-full min-w-0 flex-col">
      <ViewHeader
        icon={channel.avatar ? <Avatar provider="flock" src={channel.avatar} size="md" /> : <Hash className="size-4 text-muted-foreground" />}
        title={channel.name}
        sub={channel.path && tildePath(channel.path, state?.paths.home ?? "")}
      >
        <Roster agents={agents} />
        {channel.path && (
          <HeaderIcon label="Reveal in Finder" onClick={() => void revealFolder(channel.path!)}>
            <FolderOpen />
          </HeaderIcon>
        )}
        <Button size="sm" variant="secondary" onClick={() => openDialog({ kind: "new", folder: channel.path })}>
          <Plus />
          New agent
        </Button>
        <EntityDropdown
          target={{ kind: "channel", channel }}
          trigger={
            <Button variant="ghost" size="icon-sm" aria-label="More" className="text-muted-foreground hover:text-foreground">
              <MoreHorizontal />
            </Button>
          }
        />
      </ViewHeader>
      <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain">
        <div className="mx-auto flex min-h-full max-w-[880px] flex-col justify-end pt-4 pb-6">
          <div className="px-5 pb-4">
            <span className="grid size-12 place-items-center rounded-xl bg-muted text-muted-foreground [&_svg]:size-5">
              {channel.avatar ? <Avatar provider="flock" src={channel.avatar} size="xl" /> : <Hash />}
            </span>
            <h2 className="mt-3 text-[18px] font-semibold">#{channel.name}</h2>
            <p className="mt-1 max-w-[60ch] text-pretty text-muted-foreground">
              When an agent in this project finishes a piece of work, Flock posts what it did here, so you can catch up on {channel.name} in one place.
            </p>
          </div>
          <DaySections
            items={posts}
            at={(p) => p.postedAt}
            now={at}
            render={(p) => <ResultMessage key={p.id} post={p} t={agents.find((x) => x.id === p.threadId)} />}
          />
          {!posts.length && agents.length > 0 && (
            <p className="px-5 text-muted-foreground">
              Nothing posted yet. {plural(agents.length, "agent")} {agents.length === 1 ? "has" : "have"} worked here; results appear as they finish.
            </p>
          )}
        </div>
      </div>
    </div>
  )
}

function Roster({ agents }: { agents: Thread[] }) {
  const shown = [...agents].sort((a, b) => b.updated - a.updated).slice(0, 4)
  if (!shown.length) return null
  return (
    <div className="mr-1 hidden items-center @[560px]:flex" aria-label={`${plural(agents.length, "agent")} in this project`}>
      {shown.map((t, i) => (
        <button
          key={t.id}
          type="button"
          title={`${t.name} · ${stateLabel[t.state]}`}
          onClick={() => navigate({ kind: "dm", id: t.id })}
          className={cn("press rounded-md ring-2 ring-background", i > 0 && "-ml-1.5")}
        >
          <Avatar provider={t.provider} src={t.avatar} size="md" />
        </button>
      ))}
      {agents.length > shown.length && <span className="ml-1 text-[12px] text-muted-foreground tabular-nums">+{agents.length - shown.length}</span>}
    </div>
  )
}

const kindLabel: Record<ReviewPost["kind"], string> = { finished: "Finished", question: "Has a question", failed: "Stopped on an error" }

function ResultMessage({ post, t }: { post: ReviewPost; t?: Thread }) {
  const took = post.ended - post.started
  return (
    <MessageRow at={post.postedAt} name={t?.name ?? post.title} avatar={<Avatar provider={post.provider} src={t?.avatar} size="lg" state={t?.state} />}>
      <div className="mt-1 flex max-w-[680px] flex-col gap-2 rounded-lg bg-card px-3.5 py-3 shadow-ring">
        <div className="flex items-center gap-2 text-[12px]">
          <span
            className={cn(
              "inline-flex h-5 items-center gap-1 rounded-full px-1.5 font-medium",
              post.kind === "finished" && "bg-tint text-on-tint",
              post.kind === "question" && "bg-warning-tint text-on-warning-tint",
              post.kind === "failed" && "bg-destructive-tint text-destructive",
            )}
          >
            <StateDot state={post.kind === "finished" ? "idle" : post.kind === "question" ? "needsYou" : "failed"} className={cn("size-1.5", post.kind === "finished" && "bg-success shadow-none opacity-100")} />
            {kindLabel[post.kind]}
          </span>
          <span className="text-muted-foreground">
            {post.branch && `${post.branch} · `}took {duration(took)}
          </span>
        </div>
        <p className="text-[var(--msg-size)] font-semibold text-balance">{post.headline}</p>
        {post.summary && <Markdown text={post.summary} className="text-foreground/90" />}
        <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
          <Button size="xs" variant="secondary" onClick={() => openPost(post)}>
            Open conversation
          </Button>
          {post.files.length > 0 && (
            <Button size="xs" variant="ghost" onClick={() => openDialog({ kind: "changes", id: post.threadId, turn: post.turnKeys[post.turnKeys.length - 1] })}>
              <FileDiff />
              {plural(post.files.length, "file")}
            </Button>
          )}
          {post.commands > 0 && <span className="text-[12px] text-muted-foreground">{plural(post.commands, "command")} run</span>}
        </div>
      </div>
    </MessageRow>
  )
}

