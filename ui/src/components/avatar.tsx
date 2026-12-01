import { cn } from "@/lib/utils"
import type { AgentState, Provider } from "@/lib/types"

/// Simple marks drawn for Flock, one per provider, on currentColor.
export function ProviderMark({ provider, className }: { provider: Provider | "boss" | "flock"; className?: string }) {
  const common = { viewBox: "0 0 16 16", className: cn("size-[60%]", className), fill: "none", stroke: "currentColor", strokeWidth: 1.6, strokeLinecap: "round" as const, strokeLinejoin: "round" as const }
  switch (provider) {
    case "claude":
      return (
        <svg {...common} aria-hidden="true">
          <path d="M8 2v12M2 8h12M3.8 3.8l8.4 8.4M12.2 3.8l-8.4 8.4" />
        </svg>
      )
    case "codex":
      return (
        <svg {...common} aria-hidden="true">
          <path d="M3 4.5 6.5 8 3 11.5M8.5 12h4.5" />
        </svg>
      )
    case "copilot":
      return (
        <svg {...common} aria-hidden="true">
          <rect x="2" y="5" width="5" height="5" rx="2" />
          <rect x="9" y="5" width="5" height="5" rx="2" />
          <path d="M7 7.5h2M5 13h6" />
        </svg>
      )
    case "boss":
      return (
        <svg {...common} aria-hidden="true">
          <path d="M6 14V6a3 3 0 1 1 6 0v.5" />
          <path d="M6 14h2" />
        </svg>
      )
    default:
      return (
        <svg {...common} aria-hidden="true">
          <path d="M3 9.5c2-4 7-6 10-5-1 3-4 7-8 7.5M3 9.5 2 13M5.5 7 7 9" />
        </svg>
      )
  }
}

const tile: Record<string, string> = {
  claude: "bg-claude",
  codex: "bg-codex",
  copilot: "bg-copilot",
  boss: "bg-primary",
  flock: "bg-primary",
}

const sizes = {
  xs: "size-4 rounded-[4px]",
  sm: "size-5 rounded-[5px]",
  md: "size-6 rounded-md",
  lg: "size-8 rounded-lg",
  xl: "size-9 rounded-lg",
  "2xl": "size-16 rounded-xl",
}

export type AvatarSize = keyof typeof sizes

interface AvatarProps {
  provider: Provider | "boss" | "flock"
  src?: string
  name?: string
  size?: AvatarSize
  state?: AgentState
  className?: string
  /// The ring around the state dot, so it reads on whatever the avatar sits on.
  ring?: string
}

export function Avatar({ provider, src, name, size = "lg", state, className, ring = "ring-background" }: AvatarProps) {
  return (
    <span className={cn("relative inline-flex shrink-0", sizes[size], className)}>
      {src ? (
        <img src={src} alt="" className={cn("size-full object-cover outline outline-1 -outline-offset-1 outline-black/10 dark:outline-white/10", sizes[size])} draggable={false} />
      ) : (
        <span className={cn("grid size-full place-items-center text-badge-foreground", tile[provider], sizes[size])} title={name}>
          <ProviderMark provider={provider} />
        </span>
      )}
      {state && <StateDot state={state} className={cn("absolute -right-0.5 -bottom-0.5 ring-2", ring, size === "xs" || size === "sm" ? "size-2" : "size-2.5")} />}
    </span>
  )
}

const stateName: Record<AgentState, string> = {
  working: "Working",
  needsYou: "Needs you",
  failed: "Stopped on an error",
  idle: "Idle",
}

/// State is carried by shape as well as colour: a solid dot while working, a diamond when it needs
/// you, a crossed dot when it stopped on an error and a hollow ring when idle.
export function StateDot({ state, className, decorative }: { state: AgentState; className?: string; decorative?: boolean }) {
  return (
    <span
      {...(decorative ? { "aria-hidden": true } : { role: "img", "aria-label": stateName[state], title: stateName[state] })}
      className={cn("inline-grid size-2 shrink-0 place-items-center rounded-full bg-(--tw-ring-color)", className)}
    >
      <svg viewBox="0 0 10 10" className="size-full overflow-visible" aria-hidden>
        {state === "working" && <circle cx="5" cy="5" r="5" className="fill-presence" />}
        {state === "needsYou" && <path d="M5 -.4 10.4 5 5 10.4 -.4 5Z" className="fill-warning" />}
        {state === "failed" && (
          <>
            <circle cx="5" cy="5" r="5" className="fill-destructive" />
            <path d="M3.3 3.3 6.7 6.7M6.7 3.3 3.3 6.7" strokeWidth="1.5" strokeLinecap="round" className="stroke-badge-foreground" />
          </>
        )}
        {state === "idle" && <circle cx="5" cy="5" r="4.1" fill="none" strokeWidth="1.8" className="stroke-current opacity-60" />}
      </svg>
    </span>
  )
}

export function MeAvatar({ initials, src, size = "lg" }: { initials: string; src?: string; size?: AvatarSize }) {
  if (src) return <Avatar provider="flock" src={src} size={size} />
  return (
    <span className={cn("grid shrink-0 place-items-center bg-tint text-[11px] font-semibold text-on-tint", sizes[size])} aria-hidden>
      {initials}
    </span>
  )
}

/// Reads an image file, crops it square and shrinks it, then returns base64 PNG for the bridge.
export async function squareImage(file: File, size = 256): Promise<string> {
  const url = URL.createObjectURL(file)
  try {
    const img = new Image()
    img.src = url
    await img.decode()
    const side = Math.min(img.naturalWidth, img.naturalHeight)
    const c = document.createElement("canvas")
    c.width = c.height = size
    const ctx = c.getContext("2d")!
    ctx.imageSmoothingQuality = "high"
    ctx.drawImage(img, (img.naturalWidth - side) / 2, (img.naturalHeight - side) / 2, side, side, 0, 0, size, size)
    return c.toDataURL("image/png").split(",")[1]
  } finally {
    URL.revokeObjectURL(url)
  }
}

export function pickImage(): Promise<File | null> {
  return new Promise((resolve) => {
    const input = document.createElement("input")
    input.type = "file"
    input.accept = "image/png,image/jpeg,image/gif,image/webp,image/heic"
    input.onchange = () => resolve(input.files?.[0] ?? null)
    input.oncancel = () => resolve(null)
    input.click()
  })
}
