// Themes: a sidebar colour and an accent, like Slack’s, turned into every token the interface uses.
// Each derived pair is pushed along its own lightness ramp until it measures 4.5:1, so a custom
// theme can’t produce unreadable text.
import { converter, formatHex, parse, wcagContrast, type Oklch } from "culori"

export interface ThemeDef {
  id: string
  name: string
  /// The sidebar, and the frame around the conversation.
  sidebar: string
  /// Buttons, links, focus rings, unread dots.
  accent: string
  /// Optional Slack-style overrides.
  selected?: string
  selectedText?: string
  presence?: string
  badge?: string
}

export type Mode = "light" | "dark"
export type SidebarStyle = "colored" | "neutral"

export const presets: ThemeDef[] = [
  { id: "flock", name: "Flock", sidebar: "#3d1d3e", accent: "#007650" },
  { id: "aubergine", name: "Aubergine", sidebar: "#3f0e40", accent: "#1164a3", selected: "#1164a3", selectedText: "#ffffff", presence: "#2bac76", badge: "#cd2553" },
  { id: "midnight", name: "Midnight", sidebar: "#151827", accent: "#5e6ad2" },
  { id: "moss", name: "Moss", sidebar: "#1e3328", accent: "#2f7d55" },
  { id: "ember", name: "Ember", sidebar: "#341710", accent: "#c2521d" },
  { id: "slate", name: "Slate", sidebar: "#232b38", accent: "#2f6fdb" },
  { id: "ocean", name: "Ocean", sidebar: "#0f2e3d", accent: "#0f7c8f" },
  { id: "mono", name: "Mono", sidebar: "#1d1c1f", accent: "#3a3940" },
  { id: "sand", name: "Sand", sidebar: "#ece3d3", accent: "#a4501a" },
  { id: "arctic", name: "Arctic", sidebar: "#e4ebf3", accent: "#2563eb" },
  { id: "blossom", name: "Blossom", sidebar: "#f3e1e8", accent: "#b03a6b" },
]

const toOklch = converter("oklch")

function ok(hex: string): Oklch {
  const c = toOklch(parse(hex) ?? parse("#3d1d3e")!)!
  return { mode: "oklch", l: c.l, c: c.c ?? 0, h: c.h ?? 0 }
}

const mk = (l: number, c: number, h: number): Oklch => ({ mode: "oklch", l: clamp(l, 0, 1), c: Math.max(0, c), h })
const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v))
const css = (c: Oklch) => `oklch(${(c.l * 100).toFixed(1)}% ${c.c.toFixed(3)} ${(c.h ?? 0).toFixed(1)})`
const hex = (c: Oklch) => formatHex(c) ?? "#000000"
const contrast = (a: Oklch, b: Oklch) => wcagContrast(a, b)

/// Moves `fg` along its lightness ramp, away from `bg`, until every background measures `ratio`.
function legible(fg: Oklch, bgs: Oklch[], ratio = 4.5): Oklch {
  const darker = bgs[0].l > 0.6
  let c = { ...fg }
  for (let i = 0; i < 60 && bgs.some((b) => contrast(c, b) < ratio); i++) {
    c = mk(c.l + (darker ? -0.01 : 0.01), c.c, c.h ?? 0)
  }
  return c
}

/// Moves a filled colour until `text` on it measures `ratio`.
function fillFor(fill: Oklch, text: Oklch, ratio = 4.5): Oklch {
  const lighten = text.l < 0.5
  let c = { ...fill }
  for (let i = 0; i < 60 && contrast(c, text) < ratio; i++) c = mk(c.l + (lighten ? 0.01 : -0.01), c.c, c.h ?? 0)
  return c
}

export interface Derived {
  vars: Record<string, string>
  /// For the native window behind the page.
  frameHex: string
  frameDark: boolean
}

export function derive(t: ThemeDef, mode: Mode, style: SidebarStyle): Derived {
  const side = ok(t.sidebar)
  const acc = ok(t.accent)
  // Neutrals lean toward the sidebar’s hue, or the accent’s when the sidebar is grey.
  const h = side.c > 0.02 ? side.h! : acc.h ?? 260
  const tint = side.c > 0.02 ? 1 : 0.6
  const n = (l: number, c = 0.006) => mk(l, c * tint, h)
  const dark = mode === "dark"
  const v: Record<string, string> = {}

  // Content
  const bg = dark ? n(0.205, 0.008) : n(0.993, 0.002)
  const fg = dark ? n(0.955, 0.004) : n(0.215, 0.014)
  const muted = dark ? n(0.245, 0.009) : n(0.967, 0.006)
  const raised = dark ? n(0.235, 0.009) : n(0.997, 0.0015)
  const hover = dark ? n(0.26, 0.01) : n(0.955, 0.008)
  const hoverStrong = dark ? n(0.3, 0.012) : n(0.925, 0.01)
  const border = dark ? n(0.3, 0.012) : n(0.912, 0.008)
  const input = dark ? n(0.34, 0.012) : n(0.87, 0.01)
  const mutedFg = legible(dark ? n(0.72, 0.012) : n(0.5, 0.016), [bg, muted, hover, raised])
  // Timestamps and placeholders: quieter than muted, still 4.5:1 wherever they render.
  const subtleFg = legible(dark ? n(0.64, 0.01) : n(0.56, 0.012), [bg, muted, raised])

  // Accent
  const onPrimary = dark ? n(0.985, 0.002) : n(0.99, 0.002)
  let primary = fillFor(mk(acc.l, acc.c, acc.h ?? 0), onPrimary)
  if (dark && primary.l < 0.42) primary = fillFor(mk(0.5, acc.c, acc.h ?? 0), onPrimary)
  const primaryHover = mk(primary.l - 0.04, primary.c, primary.h ?? 0)
  const link = legible(mk(dark ? Math.max(acc.l, 0.72) : Math.min(acc.l, 0.52), Math.min(acc.c, 0.16), acc.h ?? 0), [bg, muted, hover])
  const tintBg = dark ? mk(0.27, Math.min(acc.c, 0.06), acc.h ?? 0) : mk(0.955, Math.min(acc.c, 0.04), acc.h ?? 0)
  const onTint = legible(mk(dark ? 0.85 : 0.4, Math.min(acc.c, 0.12), acc.h ?? 0), [tintBg])

  Object.assign(v, {
    background: css(bg), foreground: css(fg), card: css(raised), "card-foreground": css(fg),
    popover: css(raised), "popover-foreground": css(fg), primary: css(primary), "primary-hover": css(primaryHover),
    "primary-foreground": css(onPrimary), secondary: css(muted), "secondary-hover": css(hoverStrong),
    "secondary-foreground": css(fg), muted: css(muted), "muted-foreground": css(mutedFg), "subtle-foreground": css(subtleFg),
    accent: css(hover), "accent-strong": css(hoverStrong), "accent-foreground": css(fg), border: css(border),
    input: css(input), ring: css(mk(primary.l, primary.c, primary.h ?? 0)), link: css(link), tint: css(tintBg),
    "on-tint": css(onTint), code: css(dark ? n(0.235, 0.01) : n(0.962, 0.008)),
  })

  // Status ramps: only the roles something renders.
  const red = legible(mk(dark ? 0.72 : 0.53, 0.18, 25), [bg, muted])
  const amberBg = dark ? mk(0.3, 0.05, 75) : mk(0.96, 0.05, 85)
  const amberFg = legible(mk(dark ? 0.85 : 0.42, 0.1, 70), [amberBg])
  const green = legible(mk(dark ? 0.74 : 0.52, 0.14, 155), [bg, muted])
  Object.assign(v, {
    destructive: css(red), "destructive-tint": css(dark ? mk(0.29, 0.06, 25) : mk(0.955, 0.03, 25)),
    warning: css(mk(0.78, 0.15, 75)), "warning-tint": css(amberBg), "on-warning-tint": css(amberFg),
    success: css(green), highlight: css(dark ? mk(0.42, 0.09, 85) : mk(0.9, 0.11, 95)),
  })

  // Sidebar and frame
  let frame: Oklch
  if (style === "neutral") frame = dark ? n(0.175, 0.008) : n(0.962, 0.006)
  else if (dark && side.l > 0.4) frame = mk(0.24, Math.min(side.c, 0.05), side.h ?? h)
  else if (dark) frame = mk(Math.min(side.l, 0.27), side.c * 0.85, side.h ?? h)
  else frame = side
  const frameDark = frame.l < 0.6
  const sFg = frameDark ? mk(0.965, Math.min(side.c, 0.02), h) : mk(0.22, Math.min(frame.c * 1.6, 0.03), h)
  const sHover = mk(frame.l + (frameDark ? 0.055 : -0.035), frame.c, frame.h ?? h)
  const sMuted = legible(mk(frameDark ? 0.8 : 0.45, Math.min(frame.c * 1.4, 0.05), h), [frame, sHover])
  let sSel: Oklch, sSelFg: Oklch
  if (t.selected && style === "colored" && !dark) {
    sSel = ok(t.selected)
    sSelFg = legible(t.selectedText ? ok(t.selectedText) : sFg, [sSel])
  } else if (t.selected && style === "colored") {
    sSel = fillFor(ok(t.selected), n(0.98, 0.002))
    sSelFg = n(0.98, 0.002)
  } else {
    sSel = mk(frame.l + (frameDark ? 0.1 : -0.065), frame.c, frame.h ?? h)
    sSelFg = legible(frameDark ? mk(0.99, 0.004, h) : mk(0.17, Math.min(frame.c * 2, 0.04), h), [sSel])
  }
  const presence = t.presence ? ok(t.presence) : mk(0.72, 0.17, 155)
  const badgeBg = t.badge ? ok(t.badge) : mk(0.58, 0.2, 25)
  Object.assign(v, {
    frame: css(frame), sidebar: css(frame), "sidebar-foreground": css(sFg), "sidebar-muted": css(sMuted),
    "sidebar-accent": css(sHover), "sidebar-accent-foreground": css(sFg), "sidebar-selected": css(sSel),
    "sidebar-selected-foreground": css(sSelFg), "sidebar-border": css(mk(frame.l + (frameDark ? 0.08 : -0.06), frame.c, frame.h ?? h)),
    "sidebar-primary": css(primary), "sidebar-primary-foreground": css(onPrimary), "sidebar-ring": css(primary),
    presence: css(presence), badge: css(fillFor(badgeBg, n(0.99, 0.002))), "badge-foreground": css(n(0.99, 0.002)),
  })

  // Depth: rings over transparent borders. Dark mode swaps to a light ring.
  v["ring-shadow"] = dark ? "0 0 0 1px oklch(100% 0 0 / 0.07)" : `0 0 0 1px oklch(20% 0.02 ${h.toFixed(0)} / 0.08), 0 1px 2px oklch(20% 0.02 ${h.toFixed(0)} / 0.04)`
  v["ring-shadow-hover"] = dark ? "0 0 0 1px oklch(100% 0 0 / 0.12)" : `0 0 0 1px oklch(20% 0.02 ${h.toFixed(0)} / 0.13), 0 1px 2px oklch(20% 0.02 ${h.toFixed(0)} / 0.06)`
  v["float-shadow"] = dark
    ? "0 0 0 1px oklch(100% 0 0 / 0.08), 0 12px 32px oklch(0% 0 0 / 0.45)"
    : `0 0 0 1px oklch(20% 0.02 ${h.toFixed(0)} / 0.08), 0 12px 32px oklch(20% 0.03 ${h.toFixed(0)} / 0.14)`
  v["panel-ring"] = dark ? "0 0 0 1px oklch(100% 0 0 / 0.06)" : `0 0 0 1px oklch(20% 0.02 ${h.toFixed(0)} / ${frameDark ? 0.3 : 0.07})`

  return { vars: v, frameHex: hex(frame), frameDark }
}

/// Slack’s theme string: column BG, menu BG, active item, active item text, hover item, text, active presence, mention badge.
export function parseSlack(s: string): Partial<ThemeDef> | null {
  const parts = s.split(/[,\s]+/).map((p) => p.trim()).filter(Boolean).map((p) => (p.startsWith("#") ? p : "#" + p))
  if (parts.length < 2 || parts.some((p) => !parse(p))) return null
  if (parts.length >= 8) {
    return { sidebar: parts[0], selected: parts[2], selectedText: parts[3], accent: parts[2], presence: parts[6], badge: parts[7] }
  }
  // Slack’s newer four-colour strings, and Flock’s own two-colour ones.
  return { sidebar: parts[0], accent: parts[parts.length >= 4 ? 2 : 1], selected: parts.length >= 4 ? parts[2] : undefined }
}

export function toSlack(t: ThemeDef): string {
  const side = ok(t.sidebar)
  const darker = hex(mk(side.l - 0.04, side.c, side.h ?? 0))
  const hoverHex = hex(mk(side.l + (side.l < 0.6 ? 0.06 : -0.04), side.c, side.h ?? 0))
  const text = side.l < 0.6 ? "#FFFFFF" : "#1D1C1D"
  return [t.sidebar, darker, t.selected ?? t.accent, t.selectedText ?? "#FFFFFF", hoverHex, text, t.presence ?? "#2BAC76", t.badge ?? "#CD2553"]
    .map((c) => c.toUpperCase())
    .join(",")
}

export const isColor = (s: string) => !!parse(s)

/// Any CSS colour as #rrggbb, for `<input type="color">`, which takes nothing else.
export const toHex = (s?: string) => {
  const c = s ? parse(s) : undefined
  return c ? formatHex(c) : undefined
}
