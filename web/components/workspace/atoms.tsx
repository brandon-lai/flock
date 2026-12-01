import { Asterisk, CodeXml, Plane, Sunrise } from "lucide-react"
import { cn } from "@/lib/utils"
import { providerName, type Provider } from "@/lib/demo"

export type Who = Provider | "you" | "standup"

const fill: Record<Who, string> = {
  claude: "bg-claude",
  codex: "bg-codex",
  copilot: "bg-copilot",
  you: "bg-you",
  standup: "bg-bot",
}

// The app's rounded-square avatars: provider colour plus its glyph (staroflife, </> and airplane in SF Symbols).
export function Avatar({
  who,
  size = 36,
  className,
}: {
  who: Who
  size?: 18 | 20 | 24 | 36
  className?: string
}) {
  const icon = size >= 36 ? "size-5" : size >= 24 ? "size-3.5" : "size-3"
  return (
    <span
      aria-hidden
      className={cn(
        "relative inline-flex shrink-0 items-center justify-center text-on-avatar",
        fill[who],
        size >= 36 ? "rounded-lg" : "rounded-sm",
        className
      )}
      style={{ width: size, height: size }}
    >
      {who === "claude" && <Asterisk className={icon} strokeWidth={3.25} />}
      {who === "codex" && <CodeXml className={icon} strokeWidth={2.5} />}
      {who === "copilot" && (
        <Plane className={cn(icon, "fill-current")} strokeWidth={1.5} />
      )}
      {who === "standup" && <Sunrise className={icon} strokeWidth={2.25} />}
      {who === "you" && (
        <span
          className={cn(
            "font-black",
            size >= 36 ? "text-[13px]" : "text-[8px]"
          )}
        >
          BL
        </span>
      )}
    </span>
  )
}

export function whoName(who: Who) {
  if (who === "you") return "You"
  if (who === "standup") return "Standup"
  return providerName[who]
}

// Filled dot: working now. Hollow ring: idle. Sits on the avatar's corner, ringed in the sidebar colour.
export function Presence({
  working,
  className,
}: {
  working: boolean
  className?: string
}) {
  return (
    <span
      aria-hidden
      className={cn(
        "absolute -right-1 -bottom-1 size-2.5 rounded-full ring-2 ring-sidebar",
        working
          ? "bg-presence"
          : "bg-sidebar shadow-[inset_0_0_0_1.5px_var(--on-sidebar-dim)]",
        className
      )}
    />
  )
}

export function CountBadge({
  count,
  className,
}: {
  count: number
  className?: string
}) {
  return (
    <span
      className={cn(
        "inline-flex h-[18px] min-w-[18px] shrink-0 items-center justify-center rounded-full bg-badge px-1.5 text-[11px] leading-none font-black text-on-badge tabular-nums",
        className
      )}
    >
      {count}
    </span>
  )
}

export function ProjectTag({ children }: { children: React.ReactNode }) {
  return (
    <span className="rounded-sm bg-surface px-1.5 py-px text-meta text-muted-foreground">
      {children}
    </span>
  )
}

export function TypingLine({
  who,
  detail,
  className,
}: {
  who: Provider
  detail?: string
  className?: string
}) {
  return (
    <p
      className={cn(
        "flex min-w-0 items-center gap-2 text-[13px] text-muted-foreground",
        className
      )}
    >
      <span aria-hidden className="flex shrink-0 gap-0.5">
        <span className="typing-dot size-1.5 rounded-full bg-muted-foreground" />
        <span className="typing-dot size-1.5 rounded-full bg-muted-foreground" />
        <span className="typing-dot size-1.5 rounded-full bg-muted-foreground" />
      </span>
      <span className="truncate">
        <span className="font-bold text-foreground">{providerName[who]}</span>{" "}
        is working
        {detail ? <> · {detail}</> : null}
      </span>
    </p>
  )
}
