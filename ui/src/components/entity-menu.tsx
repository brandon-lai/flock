import type { ReactElement, ReactNode } from "react"
import {
  BellOff, BellRing, Columns2, Copy, EyeOff, FolderOpen, ImagePlus, ImageOff, MailOpen, Pencil, ScrollText, Square, Star, StarOff, SquareTerminal,
} from "lucide-react"
import {
  ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuSeparator, ContextMenuTrigger,
} from "@/components/ui/context-menu"
import {
  DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { act } from "@/lib/bridge"
import * as A from "@/lib/actions"
import { get, openDialog, savePrefs } from "@/lib/store"

interface Item {
  label: string
  icon: ReactNode
  run: () => void
  destructive?: boolean
}

type Entry = Item | "-"

function entries(t: A.Target, place: "sidebar" | "header"): Entry[] {
  const key = A.keyOf(t)
  const out: Entry[] = []
  const s = get()
  const split = s.prefs.split
  if (t.kind !== "channel") {
    if (split === key) out.push({ label: "Close side panel", icon: <Columns2 />, run: () => savePrefs({ split: null }) })
    else if (place === "sidebar") out.push({ label: "Open beside", icon: <Columns2 />, run: () => A.openBeside(key) })
  }
  out.push({ label: "Rename…", icon: <Pencil />, run: () => A.rename(t) })
  const avatar = t.kind === "thread" ? t.thread.avatar : t.kind === "channel" ? t.channel.avatar : s.state?.boss.avatar
  out.push({ label: avatar ? "Change photo…" : "Set photo…", icon: <ImagePlus />, run: () => void A.setPhoto(key) })
  if (avatar) out.push({ label: "Remove photo", icon: <ImageOff />, run: () => void A.clearPhoto(key) })
  if (t.kind === "boss" || (t.kind === "thread" && t.thread.boss)) {
    out.push({ label: "Standing orders…", icon: <ScrollText />, run: () => openDialog({ kind: "orders" }) })
  }
  if (t.kind === "thread" && !t.thread.boss) {
    const th = t.thread
    out.push("-")
    out.push(th.starred
      ? { label: "Unstar", icon: <StarOff />, run: () => void A.toggle(key, "starred", false) }
      : { label: "Star", icon: <Star />, run: () => void A.toggle(key, "starred", true) })
    out.push(th.muted
      ? { label: "Unmute", icon: <BellRing />, run: () => void A.toggle(key, "muted", false) }
      : { label: "Mute", icon: <BellOff />, run: () => void A.toggle(key, "muted", true) })
    if (th.unread) out.push({ label: "Mark as read", icon: <MailOpen />, run: () => void act("read", { key }) })
    out.push("-")
    if (th.live && th.host !== "flock") out.push({ label: `Show in ${th.block?.label ?? "terminal"}`, icon: <SquareTerminal />, run: () => void A.openTerminal(th) })
    out.push({ label: "Copy resume command", icon: <Copy />, run: () => void A.copy(th.resume, "Resume command copied") })
    out.push({ label: "Reveal folder", icon: <FolderOpen />, run: () => void A.reveal(th.cwd || th.projectPath) })
    if (th.running || (th.state === "working" && th.host === "flock")) {
      out.push({ label: "Stop", icon: <Square />, run: () => void A.stop(th), destructive: true })
    }
  }
  if (t.kind === "channel") {
    if (t.channel.unread) out.push({ label: "Mark as read", icon: <MailOpen />, run: () => void act("read", { key }) })
    if (t.channel.path) out.push({ label: "Reveal folder", icon: <FolderOpen />, run: () => void A.reveal(t.channel.path!) })
  }
  if (!(t.kind === "thread" && t.thread.boss) && t.kind !== "boss") {
    out.push("-")
    out.push({ label: "Hide from sidebar", icon: <EyeOff />, run: () => void A.hide(t) })
  }
  return out
}

export function EntityContextMenu({ target, children }: { target: A.Target; children: ReactElement }) {
  return (
    <ContextMenu>
      <ContextMenuTrigger render={children} />
      <ContextMenuContent className="min-w-52">
        {entries(target, "sidebar").map((e, i) =>
          e === "-" ? (
            <ContextMenuSeparator key={i} />
          ) : (
            <ContextMenuItem key={e.label} onClick={e.run} variant={e.destructive ? "destructive" : "default"}>
              {e.icon}
              {e.label}
            </ContextMenuItem>
          ),
        )}
      </ContextMenuContent>
    </ContextMenu>
  )
}

export function EntityDropdown({ target, trigger }: { target: A.Target; trigger: ReactElement }) {
  return (
    <DropdownMenu>
      <DropdownMenuTrigger render={trigger} />
      <DropdownMenuContent align="end" className="min-w-52">
        {entries(target, "header").map((e, i) =>
          e === "-" ? (
            <DropdownMenuSeparator key={i} />
          ) : (
            <DropdownMenuItem key={e.label} onClick={e.run} variant={e.destructive ? "destructive" : "default"}>
              {e.icon}
              {e.label}
            </DropdownMenuItem>
          ),
        )}
      </DropdownMenuContent>
    </DropdownMenu>
  )
}
