// One door to the app. In Flock it’s WebKit’s message handler; in a browser it’s the demo mock.
import type { BridgeEvent, Outcome } from "./types"

interface WebKitBridge {
  messageHandlers: { flock: { postMessage(body: unknown): Promise<string> } }
}

declare global {
  interface Window {
    __flock?: { receive(e: BridgeEvent): void }
    __flockNative?: boolean
    webkit?: WebKitBridge
  }
}

export const native = !!window.webkit?.messageHandlers?.flock

type Listener = (e: BridgeEvent) => void
const listeners = new Set<Listener>()

export function onEvent(fn: Listener) {
  listeners.add(fn)
  return () => listeners.delete(fn)
}

export function emit(e: BridgeEvent) {
  for (const fn of listeners) fn(e)
}

window.__flock = { receive: emit }

export async function call<T = Outcome>(method: string, params: Record<string, unknown> = {}): Promise<T> {
  if (native) {
    const raw = await window.webkit!.messageHandlers.flock.postMessage({ method, params })
    return JSON.parse(raw) as T
  }
  const { mockCall } = await import("./mock")
  return (await mockCall(method, params)) as T
}

/// Calls that only change something; failures surface as a toast.
export async function act(method: string, params: Record<string, unknown> = {}): Promise<Outcome> {
  try {
    const o = await call<Outcome>(method, params)
    if (o && o.ok === false && o.error && o.error !== "cancelled") emit({ type: "toast", text: o.error, error: true })
    return o
  } catch (e) {
    const text = e instanceof Error ? e.message : String(e)
    emit({ type: "toast", text, error: true })
    return { ok: false, error: text }
  }
}
