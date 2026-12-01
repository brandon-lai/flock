import { toast } from "sonner"
import { pickImage, squareImage } from "@/components/avatar"
import { act } from "./bridge"
import { get, navigate, openDialog, savePrefs } from "./store"
import type { Channel, Thread } from "./types"

export type Target = { kind: "thread"; thread: Thread } | { kind: "channel"; channel: Channel } | { kind: "boss" }

export function keyOf(t: Target) {
  return t.kind === "thread" ? (t.thread.boss ? "boss" : t.thread.id) : t.kind === "channel" ? t.channel.key : "boss"
}

export function nameOf(t: Target) {
  const s = get().state
  return t.kind === "thread" ? t.thread.name : t.kind === "channel" ? t.channel.name : s?.boss.name ?? "Shepherd"
}

export function rename(t: Target) {
  const name = nameOf(t)
  const placeholder = t.kind === "thread" ? t.thread.title : t.kind === "channel" ? t.channel.path?.split("/").pop() ?? name : "Shepherd"
  openDialog({ kind: "rename", key: keyOf(t), name: t.kind === "thread" ? t.thread.customName ?? "" : t.kind === "channel" ? t.channel.customName ?? "" : name, placeholder })
}

export async function setPhoto(key: string) {
  const file = await pickImage()
  if (!file) return
  try {
    const data = await squareImage(file)
    const o = await act("avatar", { key, data })
    if (o.ok) toast("Photo updated")
  } catch {
    toast.error("That file isn’t an image Flock can read.")
  }
}

export async function clearPhoto(key: string) {
  await act("avatar", { key })
}

export async function hide(t: Target) {
  const key = keyOf(t)
  const o = await act("hide", { key, hidden: true })
  if (!o.ok) return
  const r = get().route
  if ((r.kind === "dm" && r.id === key) || (r.kind === "channel" && r.key === key)) navigate({ kind: "inbox" }, { replace: true })
  if (get().prefs.split === key) savePrefs({ split: null })
  toast(`Hid ${nameOf(t)}`, {
    description: "Find it again in search, or under Settings › Sidebar.",
    action: { label: "Undo", onClick: () => void act("hide", { key, hidden: false }) },
  })
}

export const unhide = (key: string) => act("hide", { key, hidden: false })

export const toggle = (key: string, flag: "muted" | "starred", on?: boolean) => act("toggle", { key, flag, on })

export function openBeside(key: string) {
  const r = get().route
  const current = r.kind === "dm" ? r.id : r.kind === "boss" ? "boss" : null
  if (current === key) {
    toast("That one is already open.")
    return
  }
  savePrefs({ split: key })
}

export async function stop(t: Thread) {
  const o = await act("stop", { id: t.id })
  if (o.ok) toast(o.text ?? `Stopped ${t.name}`)
}

export async function takeOver(t: Thread) {
  const o = await act("takeOver", { id: t.id })
  if (o.ok) toast(o.text ?? `${t.name} continues here`)
}

export const openTerminal = (t: Thread) => act("open", { kind: "terminal", id: t.id })

export async function copy(text: string, what = "Copied") {
  const o = await act("copy", { text })
  if (o.ok) toast(what)
}

export const reveal = (path: string) => act("open", { kind: "finder", path })

export async function postStandup() {
  const o = await act("standup")
  if (o.ok) toast("Standup posted")
}
