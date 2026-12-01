import {
  Check,
  ChevronDown,
  ChevronRight,
  Folder,
  Hand,
  Hash,
  SquareTerminal,
  Sunrise,
} from "lucide-react"
import { cn } from "@/lib/utils"
import { providerName, standup, type Provider } from "@/lib/demo"
import { Avatar, Presence, TypingLine } from "./workspace/atoms"

// Inert replicas of three Mac app screens. Each is one image to assistive tech (role="img" with a
// label); the prose beside it carries the same facts.

function Frame({
  label,
  className,
  children,
}: {
  label: string
  className?: string
  children: React.ReactNode
}) {
  return (
    <div
      role="img"
      aria-label={label}
      className={cn(
        "flex overflow-hidden rounded-xl border border-transparent bg-background text-start shadow-window select-none",
        className
      )}
    >
      {children}
    </div>
  )
}

const pickedUp: {
  provider: Provider
  title: string
  working: boolean
  selected?: boolean
  bold?: boolean
}[] = [
  {
    provider: "codex",
    title: "Fix the flaky checkout webhook test",
    working: true,
    selected: true,
  },
  {
    provider: "codex",
    title: "Bump Terraform providers and plan",
    working: true,
  },
  {
    provider: "copilot",
    title: "Move the product grid to server components",
    working: false,
    bold: true,
  },
  {
    provider: "claude",
    title: "Add rate limiting to the public API",
    working: false,
    bold: true,
  },
  { provider: "claude", title: "Dark theme for checkout", working: false },
  {
    provider: "copilot",
    title: "Fix broken links in the guides",
    working: false,
  },
]

export function PickedUpFigure() {
  return (
    <Frame
      label="A Codex session started in Terminal, shown in Flock as a direct message: the request, Codex's progress, and that it is working now. Where the composer would be, a note says the session is open in a terminal, so you answer it there."
      className="h-[480px]"
    >
      <div className="hidden w-[200px] shrink-0 flex-col gap-px bg-sidebar px-2 py-3 text-[14px] text-on-sidebar-dim sm:flex">
        <p className="mb-1 flex h-7 items-center gap-1.5 px-2">
          <ChevronDown className="size-3.5" strokeWidth={2.5} /> Direct messages
        </p>
        {pickedUp.map((d) => (
          <p
            key={d.title}
            className={cn(
              "flex h-7 items-center gap-2 rounded-md px-2",
              d.bold && "font-bold text-on-sidebar",
              d.selected && "bg-sidebar-primary text-sidebar-primary-foreground"
            )}
          >
            <span className="relative shrink-0">
              <Avatar who={d.provider} size={18} />
              <Presence
                working={d.working}
                className={cn("size-2", d.selected && "ring-sidebar-primary")}
              />
            </span>
            <span className="truncate">{d.title}</span>
          </p>
        ))}
      </div>
      <div className="flex min-w-0 flex-1 flex-col">
        <div className="flex h-[52px] shrink-0 items-center gap-2.5 border-b border-rule px-4">
          <span className="relative">
            <Avatar who="codex" size={24} />
            <Presence working className="ring-background" />
          </span>
          <div className="min-w-0">
            <p className="truncate text-[15px] leading-tight font-black">
              Fix the flaky checkout webhook test
            </p>
            <p className="truncate text-meta text-muted-foreground">
              atlas-api on fix/webhook-race, open in a terminal
            </p>
          </div>
        </div>
        <div className="flex min-h-0 flex-1 flex-col justify-end gap-3 overflow-hidden mask-t-from-[calc(100%-48px)] px-4 py-3 text-message">
          <Message who="you" at="02:38">
            TestCheckoutWebhook fails about once in ten CI runs. Find out why
            and fix it properly, no retries or sleeps.
          </Message>
          <Message who="codex" at="02:40">
            <Work>Ran 1 command, read 1 file</Work>
          </Message>
          <Message who="codex" at="02:50">
            <p>
              Reproduced it: 4 failures in 40 runs. The handler can run before
              the order row is committed, so I&apos;m moving the publish to an
              after-commit hook.
            </p>
            <Work>Edited 2 files</Work>
          </Message>
          <TypingLine
            who="codex"
            detail="running go test -count=50"
            className="ps-[46px]"
          />
        </div>
        <div className="shrink-0 px-3 pb-3">
          <div className="flex items-center gap-3 rounded-lg bg-surface px-3 py-2.5">
            <SquareTerminal
              className="size-4 shrink-0 text-muted-foreground"
              strokeWidth={2}
            />
            <p className="min-w-0 flex-1 text-[13px] text-muted-foreground">
              This session is open in a terminal. Flock won&apos;t type into a
              session you have open, so answer it there.
            </p>
            <span className="hidden h-8 shrink-0 items-center rounded-lg bg-background px-2.5 text-[13px] font-bold shadow-[inset_0_0_0_1px_var(--rule-strong)] md:flex">
              Open in Terminal
            </span>
          </div>
        </div>
      </div>
    </Frame>
  )
}

function Message({
  who,
  at,
  children,
}: {
  who: "you" | Provider
  at: string
  children: React.ReactNode
}) {
  return (
    <div className="flex gap-2.5">
      <Avatar who={who} />
      <div className="min-w-0 flex-1">
        <p className="flex items-baseline gap-2">
          <span className="text-[15px] font-black">
            {who === "you" ? "You" : providerName[who]}
          </span>
          <span className="text-meta text-muted-foreground">{at}</span>
        </p>
        {children}
      </div>
    </div>
  )
}

function Work({ children }: { children: React.ReactNode }) {
  return (
    <p className="mt-0.5 flex items-center gap-1 text-[13px] text-muted-foreground">
      <ChevronRight className="size-3.5" strokeWidth={2.5} />
      {children}
    </p>
  )
}

export function NewMessageFigure() {
  const providers: Provider[] = ["claude", "codex", "copilot"]
  return (
    <Frame
      label="Flock's New message sheet: Claude Code picked as the recipient, the atlas-api folder, Edit files permissions, and a brief typed into the message field."
      className="flex-col gap-4 bg-popover p-5 sm:p-6"
    >
      <p className="text-[22px] leading-tight font-black">New message</p>
      <Field label="To">
        {/* Three equal columns cut "Claude Code" short at phone widths, so the choices stack there. */}
        <div className="grid gap-2 sm:grid-cols-3">
          {providers.map((p) => (
            <span
              key={p}
              className={cn(
                "flex min-w-0 items-center gap-2 rounded-lg px-2 py-2 shadow-[inset_0_0_0_1px_var(--rule-strong)]",
                p === "claude" &&
                  "bg-surface shadow-[inset_0_0_0_2px_var(--focus)]"
              )}
            >
              <Avatar who={p} size={24} />
              <span className="truncate text-[14px] font-bold">
                {providerName[p]}
              </span>
            </span>
          ))}
        </div>
      </Field>
      <Field label="In">
        <span className="flex h-9 items-center gap-2 rounded-lg px-3 text-[14px] shadow-[inset_0_0_0_1px_var(--rule-strong)]">
          <Folder className="size-4 text-muted-foreground" strokeWidth={2} />
          ~/code/atlas-api
          <ChevronDown className="size-3.5" strokeWidth={2.5} />
        </span>
      </Field>
      <Field label="Permissions">
        <span className="inline-flex w-fit rounded-lg bg-surface p-0.5 text-[13px]">
          {["Read only", "Edit files", "Full auto"].map((l) => (
            <span
              key={l}
              className={cn(
                "rounded-md px-2.5 py-1 text-muted-foreground",
                l === "Edit files" &&
                  "bg-background font-bold text-foreground shadow-border"
              )}
            >
              {l}
            </span>
          ))}
        </span>
        <span className="mt-1 block text-meta text-muted-foreground">
          Edits files in the project. Stops if it needs anything else.
        </span>
      </Field>
      <div className="grid gap-1.5">
        <span className="text-[14px] font-bold">Message</span>
        <span className="block min-h-[96px] rounded-lg px-3 py-2.5 text-[14px] shadow-[inset_0_0_0_1px_var(--rule-strong)]">
          The public API has no rate limiting. Add per-key limits (60 a minute
          by default, configurable per plan), return 429 with Retry-After, and
          keep the health check exempt. Tests too.
          <span
            aria-hidden
            className="ms-px inline-block h-[1.1em] w-px translate-y-[0.2em] bg-primary"
          />
        </span>
      </div>
      <div className="flex flex-wrap items-center justify-end gap-x-4 gap-y-3">
        <span className="min-w-[200px] flex-1 text-meta text-muted-foreground">
          It runs in the background. Its replies show up in your DMs, and
          #review gets the result.
        </span>
        <span className="flex gap-2">
          <span className="flex h-9 items-center rounded-lg px-3 text-[14px] font-bold shadow-[inset_0_0_0_1px_var(--rule-strong)]">
            Cancel
          </span>
          <span className="flex h-9 items-center rounded-lg bg-primary px-3.5 text-[14px] font-bold text-primary-foreground">
            Start
          </span>
        </span>
      </div>
    </Frame>
  )
}

function Field({
  label,
  children,
}: {
  label: string
  children: React.ReactNode
}) {
  return (
    <div className="grid gap-1.5 sm:grid-cols-[96px_minmax(0,1fr)] sm:items-start sm:gap-3">
      <span className="text-[14px] font-bold sm:pt-2">{label}</span>
      <div className="min-w-0">{children}</div>
    </div>
  )
}

export function StandupFigure() {
  return (
    <Frame
      label={`The #standup channel, posted every weekday at 09:30. Today's standup: ${standup.headline} It lists what each agent finished, what it's running now, and the one question waiting for you.`}
      className="flex-col"
    >
      <div className="flex h-[52px] shrink-0 items-center gap-3 border-b border-rule px-4">
        <div className="min-w-0 flex-1">
          <p className="flex items-center gap-0.5 text-[17px] leading-tight font-black">
            <Hash className="size-4" strokeWidth={2.75} />
            standup
          </p>
          <p className="truncate text-meta text-muted-foreground">
            Every weekday at 09:30
          </p>
        </div>
        <span className="flex h-8 shrink-0 items-center gap-1.5 rounded-lg px-2.5 text-[13px] font-bold shadow-[inset_0_0_0_1px_var(--rule-strong)]">
          <Sunrise className="size-4" strokeWidth={2} />
          Post standup now
        </span>
      </div>
      <div className="flex gap-2.5 px-4 py-4">
        <Avatar who="standup" />
        <div className="min-w-0 flex-1">
          <p className="flex items-baseline gap-2">
            <span className="text-[15px] font-black">Standup</span>
            <span className="rounded-sm bg-surface px-1 text-[11px] font-bold text-muted-foreground">
              App
            </span>
            <span className="text-meta text-muted-foreground">
              {standup.at}
            </span>
          </p>
          <p className="text-message font-bold">{standup.headline}</p>
          <p className="text-meta text-muted-foreground">{standup.since}</p>
          <ul className="mt-3 grid grid-cols-[minmax(0,1fr)] gap-3">
            {standup.entries.map((e) => (
              <li key={e.task} className="grid grid-cols-[18px_minmax(0,1fr)] gap-x-2">
                <Avatar who={e.provider} size={18} className="mt-0.5" />
                <p className="min-w-0 text-[14px]">
                  <span className="font-bold">{e.task}</span>{" "}
                  <span className="text-meta text-muted-foreground">
                    {providerName[e.provider]} · {e.project}
                  </span>
                </p>
                <div className="col-start-2 grid min-w-0 grid-cols-[minmax(0,1fr)] gap-0.5 text-[14px]">
                  {e.done && (
                    <p className="flex gap-1.5">
                      <Check
                        className="mt-[3px] size-3.5 shrink-0 text-primary dark:text-on-primary-tint"
                        strokeWidth={3}
                      />
                      <span>
                        {e.done}{" "}
                        <span className="text-meta text-muted-foreground">
                          {e.files} files changed
                        </span>
                      </span>
                    </p>
                  )}
                  {e.now && (
                    <p className="flex items-center gap-1.5 text-muted-foreground">
                      <span
                        aria-hidden
                        className="mx-[3px] size-2 shrink-0 rounded-full bg-presence"
                      />
                      <span className="truncate">Now: {e.now}</span>
                    </p>
                  )}
                  {e.question && (
                    <p className="mt-0.5 flex w-fit items-center gap-1.5 rounded-sm bg-needs-you px-1.5 py-0.5 text-[13px] text-on-needs-you">
                      <Hand className="size-3.5 shrink-0" strokeWidth={2.25} />
                      {e.question}
                    </p>
                  )}
                </div>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </Frame>
  )
}
