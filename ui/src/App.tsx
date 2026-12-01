import { useEffect, useRef, useState, type CSSProperties } from "react"
import { PanelLeft } from "lucide-react"
import { Dialogs } from "@/components/dialogs"
import { SettingsView } from "@/components/settings"
import { Sidebar } from "@/components/sidebar"
import { ThreadView } from "@/components/thread"
import { Button } from "@/components/ui/button"
import { Empty, EmptyContent, EmptyDescription, EmptyHeader, EmptyTitle } from "@/components/ui/empty"
import { Kbd } from "@/components/ui/kbd"
import { Spinner } from "@/components/ui/spinner"
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip"
import { InboxView, ProjectView, StandupView } from "@/components/views"
import { native } from "@/lib/bridge"
import { goBack, goForward, navigate, routeKey, runCommand, savePrefs, useStore } from "@/lib/store"
import type { Route } from "@/lib/types"
import { cn } from "@/lib/utils"

export function App() {
  const booted = useStore((s) => s.booted)
  const failed = useStore((s) => s.failed)
  useShortcuts()
  if (!booted) return <Booting />
  if (failed) return <Failed message={failed} />
  return <Shell />
}

function Shell() {
  const prefs = useStore((s) => s.prefs)
  const route = useStore((s) => s.route)
  const fullscreen = useStore((s) => s.fullscreen)
  const bossThread = useStore((s) => s.state?.boss.threadId)
  const collapsed = prefs.sidebarCollapsed
  // A hidden sidebar runs the panel edge to edge so its header lines up with the traffic lights.
  const inset = prefs.inset && !collapsed
  // Room the header leaves for the traffic lights plus the floating sidebar toggle.
  const lights = collapsed ? (fullscreen ? "calc(12px + 2.75rem)" : "calc(var(--lights-w) + 2.75rem)") : "0px"

  const split = prefs.split
  const here = routeKey(route)
  const showSplit = !!split && split !== here && !(split === "boss" && here === "boss") && !(bossThread && split === bossThread && here === "boss")

  return (
    <div className="flex h-dvh w-full overflow-hidden bg-frame">
      {!collapsed && <Sidebar />}
      {collapsed && <SidebarToggle fullscreen={fullscreen} />}
      {!native && !fullscreen && <FauxLights />}
      <main
        className={cn(
          "relative flex min-w-0 flex-1 overflow-hidden bg-background",
          inset ? "my-2 mr-2 rounded-xl shadow-panel" : "border-l border-border",
          collapsed && "border-l-0",
        )}
      >
        <section aria-label="Main" className="@container relative min-w-0 flex-1" style={{ "--lights": lights } as CSSProperties}>
          <RouteView route={route} />
        </section>
        {showSplit && <Split id={split!} />}
      </main>
      <Dialogs />
    </div>
  )
}

function RouteView({ route }: { route: Route }) {
  const channel = useStore((s) => (route.kind === "channel" ? s.state?.channels.find((c) => c.key === route.key) : undefined))
  const bossId = useStore((s) => s.state?.boss.threadId)
  switch (route.kind) {
    case "inbox":
      return <InboxView />
    case "boss":
      return <ThreadView key="boss" id={bossId} boss />
    case "dm":
      return <ThreadView key={route.id} id={route.id} />
    case "channel":
      if (!channel) return <Gone what="channel" />
      return channel.kind === "standup" ? <StandupView key={channel.key} channel={channel} /> : <ProjectView key={channel.key} channel={channel} />
    case "settings":
      return <SettingsView tab={route.tab} />
  }
}

function Gone({ what }: { what: string }) {
  return (
    <Empty className="h-full">
      <EmptyHeader>
        <EmptyTitle>This {what} isn’t here any more</EmptyTitle>
        <EmptyDescription>Its folder may have been moved or deleted.</EmptyDescription>
      </EmptyHeader>
      <EmptyContent>
        <Button variant="secondary" onClick={() => navigate({ kind: "inbox" })}>
          Go to Inbox
        </Button>
      </EmptyContent>
    </Empty>
  )
}

/// In a browser there is no window chrome, so draw where the traffic lights sit in the app. Keeps the demo honest
/// about how much room the header gives up to them.
function FauxLights() {
  return (
    <span aria-hidden className="pointer-events-none fixed top-[18px] left-[17px] z-40 flex gap-2">
      {["bg-(--mac-close)", "bg-(--mac-min)", "bg-(--mac-zoom)"].map((c) => (
        <span key={c} className={cn("size-3 rounded-full shadow-(--mac-edge)", c)} />
      ))}
    </span>
  )
}

function SidebarToggle({ fullscreen }: { fullscreen: boolean }) {
  return (
    <Tooltip>
      <TooltipTrigger
        render={
          <Button
            variant="ghost"
            size="icon-sm"
            aria-label="Show sidebar"
            onClick={() => savePrefs({ sidebarCollapsed: false })}
            className={cn("fixed top-[calc((var(--head)-1.75rem)/2)] z-30 text-muted-foreground hover:text-foreground", fullscreen ? "left-3" : "left-(--lights-w)")}
          >
            <PanelLeft />
          </Button>
        }
      />
      <TooltipContent side="bottom">
        Show sidebar <Kbd className="ml-1.5">⌃⌘S</Kbd>
      </TooltipContent>
    </Tooltip>
  )
}

// MARK: Split

const clampSplit = (n: number) => Math.min(65, Math.max(28, n))

function Split({ id }: { id: string }) {
  const size = useStore((s) => s.prefs.splitSize)
  const bossId = useStore((s) => s.state?.boss.threadId)
  const exists = useStore((s) => id === "boss" || !!s.state?.threads.some((t) => t.id === id))
  const ref = useRef<HTMLDivElement>(null)
  const drag = useRef<{ x: number; w: number; total: number } | null>(null)

  // A split onto an agent that has since gone closes itself.
  useEffect(() => {
    if (!exists) savePrefs({ split: null })
  }, [exists])
  if (!exists) return null

  const pct = (e: React.PointerEvent) => {
    const d = drag.current!
    return clampSplit(((d.w - (e.clientX - d.x)) / d.total) * 100)
  }

  return (
    <>
      <div
        role="separator"
        tabIndex={0}
        aria-orientation="vertical"
        aria-label="Resize split"
        aria-valuemin={28}
        aria-valuemax={65}
        aria-valuenow={Math.round(size)}
        className="relative z-10 w-px shrink-0 cursor-col-resize bg-border outline-none before:absolute before:inset-y-0 before:-inset-x-1 after:absolute after:inset-y-0 after:-left-px after:w-[3px] after:bg-ring after:opacity-0 after:transition-opacity after:duration-150 focus-visible:after:opacity-100 focus-visible:after:transition-none hover:after:opacity-40 max-[860px]:hidden"
        onPointerDown={(e) => {
          const pane = ref.current
          const parent = pane?.parentElement
          if (!pane || !parent) return
          drag.current = { x: e.clientX, w: pane.getBoundingClientRect().width, total: parent.getBoundingClientRect().width }
          try {
            e.currentTarget.setPointerCapture(e.pointerId)
          } catch {
            /* the pointer may already be up */
          }
        }}
        onPointerMove={(e) => {
          if (drag.current && ref.current) ref.current.style.flexBasis = `${pct(e)}%`
        }}
        onPointerUp={(e) => {
          if (!drag.current) return
          const p = pct(e)
          drag.current = null
          savePrefs({ splitSize: p })
        }}
        onDoubleClick={() => savePrefs({ splitSize: 40 })}
        onKeyDown={(e) => {
          const step = e.shiftKey ? 10 : 2
          const next = e.key === "ArrowLeft" ? size + step : e.key === "ArrowRight" ? size - step : e.key === "Home" ? 65 : e.key === "End" ? 28 : null
          if (next === null) return
          e.preventDefault()
          savePrefs({ splitSize: clampSplit(next) })
        }}
      />
      <section ref={ref} aria-label="Beside" className="@container min-w-[320px] shrink-0 max-[860px]:hidden" style={{ flexBasis: `${size}%`, "--lights": "0px" } as CSSProperties}>
        {id === "boss" || id === bossId ? <ThreadView key="split-boss" id={bossId} boss inSplit /> : <ThreadView key={`split-${id}`} id={id} inSplit />}
      </section>
    </>
  )
}

// MARK: Shortcuts

function useShortcuts() {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.defaultPrevented || e.isComposing) return
      const cmd = e.metaKey || e.ctrlKey
      if (!cmd) return
      // The app’s menu owns these; the browser build has no menu, so it handles them here.
      if (!native) {
        const k = e.key.toLowerCase()
        const plain = !e.shiftKey && !e.altKey
        if (plain && k === "k") return fire(e, "search")
        if (plain && k === "n") return fire(e, "new")
        if (plain && k === ",") return fire(e, "settings")
        if (plain && k === "1") return fire(e, "go:inbox")
        if (plain && k === "2") return fire(e, "go:boss")
        if (plain && k === "3") return fire(e, "go:standup")
        if (e.ctrlKey && e.metaKey && k === "s") return fire(e, "sidebar")
        if (e.altKey && e.shiftKey && e.key === "ArrowDown") return fire(e, "unread:next")
        if (e.altKey && e.shiftKey && e.key === "ArrowUp") return fire(e, "unread:prev")
      }
      if (!e.shiftKey && !e.altKey && e.key === "[") {
        e.preventDefault()
        goBack()
      } else if (!e.shiftKey && !e.altKey && e.key === "]") {
        e.preventDefault()
        goForward()
      }
    }
    window.addEventListener("keydown", onKey)
    return () => window.removeEventListener("keydown", onKey)
  }, [])
}

function fire(e: KeyboardEvent, name: string) {
  e.preventDefault()
  runCommand(name)
}

// MARK: Boot

function Booting() {
  // Hello is usually back in a few milliseconds; only show a spinner if it isn’t.
  const [slow, setSlow] = useState(false)
  useEffect(() => {
    const t = setTimeout(() => setSlow(true), 400)
    return () => clearTimeout(t)
  }, [])
  return (
    <div className="grid h-dvh place-items-center bg-frame text-muted-foreground" aria-busy>
      {slow && <Spinner className="size-5" />}
    </div>
  )
}

function Failed({ message }: { message: string }) {
  return (
    <div className="grid h-dvh place-items-center bg-frame p-6">
      <Empty className="max-w-md rounded-xl bg-background shadow-panel">
        <EmptyHeader>
          <EmptyTitle>Flock couldn’t start</EmptyTitle>
          <EmptyDescription className="selectable font-mono text-[12px]">{message}</EmptyDescription>
        </EmptyHeader>
        <EmptyContent>
          <Button onClick={() => location.reload()}>Try again</Button>
        </EmptyContent>
      </Empty>
    </div>
  )
}
