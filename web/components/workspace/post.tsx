"use client"

import * as React from "react"
import {
  Check,
  ChevronRight,
  CircleCheck,
  Clock,
  File,
  GitBranch,
  MessageCircleQuestion,
  Reply as ReplyIcon,
  SquareTerminal,
  TriangleAlert,
  Undo2,
} from "lucide-react"
import { Button } from "@/components/ui/button"
import { cn } from "@/lib/utils"
import { providerName, type Post, type Reply } from "@/lib/demo"
import { Avatar, ProjectTag } from "./atoms"
import { ChangesDialog } from "./changes-dialog"
import { TerminalPopover } from "./terminal-popover"

export type PostStatus = "open" | "closed" | "sent"

const bar = {
  claude: "bg-claude",
  codex: "bg-codex",
  copilot: "bg-copilot",
} as const

const closeLabel = {
  finished: "Approve",
  question: "Mark done",
  failed: "Dismiss",
} as const
const closedLabel = {
  finished: "Approved",
  question: "Done",
  failed: "Dismissed",
} as const

export function PostHeader({ post, closed }: { post: Post; closed?: boolean }) {
  return (
    <>
      <p className="flex flex-wrap items-baseline gap-x-2">
        <span className="text-[15px] font-black">
          {providerName[post.provider]}
        </span>
        <ProjectTag>{post.project}</ProjectTag>
        <span className="text-meta text-muted-foreground">{post.at}</span>
      </p>
      <p
        className={cn(
          "text-message font-bold",
          closed && "text-muted-foreground"
        )}
      >
        {post.kind === "question" && !closed && (
          <span className="me-1.5 inline-flex h-5 items-center gap-1 rounded-sm bg-needs-you px-1.5 align-[1px] text-meta font-black text-on-needs-you shadow-[inset_0_0_0_1px_var(--needs-you-rule)]">
            <MessageCircleQuestion className="size-3.5" strokeWidth={2.5} />
            Asking you
          </span>
        )}
        {post.kind === "failed" && !closed && (
          <span className="me-1.5 inline-flex h-5 items-center gap-1 rounded-sm bg-danger-tint px-1.5 align-[1px] text-meta font-black text-danger">
            <TriangleAlert className="size-3.5" strokeWidth={2.5} />
            Stopped on an error
          </span>
        )}
        {post.headline}
      </p>
      <p className={cn("text-message", closed && "text-muted-foreground")}>
        {post.summary}
      </p>
    </>
  )
}

// The attachment: the one bordered block. A rule in the agent's colour, the task it was given, what
// it touched, and the first files with the rest behind a disclosure.
export function Attachment({ post }: { post: Post }) {
  const [all, setAll] = React.useState(false)
  const id = React.useId()
  const shown = all ? post.files : post.files.slice(0, 3)
  const rest = post.files.length - 3
  return (
    <div className="relative mt-2 rounded-lg border border-rule py-2 ps-4 pe-3">
      <span
        aria-hidden
        className={cn(
          "absolute inset-y-2 start-1.5 w-1 rounded-full",
          bar[post.provider]
        )}
      />
      <p className="text-[14px] font-bold">{post.task}</p>
      <p className="line-clamp-2 text-[13px] text-muted-foreground">
        Asked: {post.asked}
      </p>
      <ul className="mt-1 flex flex-wrap gap-x-3.5 gap-y-0.5 text-meta text-muted-foreground [&_svg]:size-3.5 [&_svg]:shrink-0">
        <li className="flex items-center gap-1">
          <File strokeWidth={2} /> {post.files.length} files
        </li>
        <li className="flex items-center gap-1">
          <SquareTerminal strokeWidth={2} /> {post.commands}{" "}
          {post.commands === 1 ? "command" : "commands"}
        </li>
        <li className="flex items-center gap-1">
          <Clock strokeWidth={2} /> {post.minutes} min
        </li>
        {post.branch && (
          <li className="flex min-w-0 items-center gap-1">
            <GitBranch strokeWidth={2} />{" "}
            <span className="truncate">{post.branch}</span>
          </li>
        )}
      </ul>
      <ul
        id={id}
        aria-label="Files changed"
        className="mt-1 grid font-mono text-[12px] leading-[1.6] text-muted-foreground"
      >
        {shown.map((f) => (
          <li key={f.path} className="truncate">
            {f.path}
          </li>
        ))}
      </ul>
      {rest > 0 && (
        <button
          type="button"
          aria-expanded={all}
          aria-controls={id}
          onClick={() => setAll((v) => !v)}
          className="relative -ms-1 mt-0.5 inline-flex h-6 cursor-pointer items-center gap-0.5 rounded-sm ps-0.5 pe-1.5 text-meta font-bold text-link transition-colors duration-150 ease-(--ease-out) after:absolute after:inset-x-0 after:-inset-y-2.5 hover:bg-surface"
        >
          <ChevronRight
            className={cn(
              "size-3.5 transition-[rotate] duration-150 ease-(--ease-out)",
              all && "rotate-90"
            )}
            strokeWidth={2.5}
          />
          {all ? "Show fewer" : `and ${rest} more`}
        </button>
      )}
    </div>
  )
}

export function ReviewPost({
  post,
  status,
  replies,
  working,
  threadOpen,
  arriving,
  onToggleClosed,
  onOpenThread,
}: {
  post: Post
  status: PostStatus
  replies: Reply[]
  working: boolean
  threadOpen: boolean
  arriving?: boolean
  onToggleClosed: () => void
  onOpenThread: (trigger: HTMLElement) => void
}) {
  const closed = status === "closed"
  const replyFirst = post.kind !== "finished" && !closed
  const needsYou = post.kind === "question" && status === "open" && !threadOpen
  const open = (e: React.MouseEvent<HTMLElement>) =>
    onOpenThread(e.currentTarget)

  // Approve and the Approved pill replace each other, so focus follows to whichever one is now there.
  const closeButton = React.useRef<HTMLButtonElement>(null)
  const pill = React.useRef<HTMLButtonElement>(null)
  const refocus = React.useRef(false)
  const toggle = (e: React.MouseEvent<HTMLButtonElement>) => {
    refocus.current = document.activeElement === e.currentTarget
    onToggleClosed()
  }
  React.useEffect(() => {
    if (!refocus.current) return
    refocus.current = false
    ;(closed ? pill : closeButton).current?.focus()
  }, [closed])

  return (
    <article
      aria-label={`${providerName[post.provider]} in ${post.project}: ${post.headline}`}
      className={cn(
        "flex gap-2.5 px-4 py-2 transition-colors duration-150 ease-(--ease-out) hover:bg-pane-hover sm:px-5",
        // Amber means "this needs you": an open question. The post whose thread is open gets the neutral tint.
        needsYou && "bg-needs-you hover:bg-needs-you",
        threadOpen && "bg-open-tint hover:bg-open-tint",
        arriving && "post-arrive"
      )}
    >
      <Avatar who={post.provider} className={cn(closed && "opacity-50")} />
      <div className="min-w-0 flex-1">
        <PostHeader post={post} closed={closed} />
        <Attachment post={post} />

        {!closed && (
          <div className="mt-2 flex flex-wrap gap-2">
            {replyFirst && (
              <Button size="sm" onClick={open}>
                <ReplyIcon strokeWidth={2.5} />
                {post.kind === "question" ? "Answer" : "Reply in thread"}
              </Button>
            )}
            {!closed && (
              <Button
                ref={closeButton}
                size="sm"
                variant={post.kind === "finished" ? "default" : "secondary"}
                onClick={toggle}
              >
                {post.kind === "finished" && <Check strokeWidth={3} />}
                {closeLabel[post.kind]}
              </Button>
            )}
            {!replyFirst && (
              <Button size="sm" variant="secondary" onClick={open}>
                Reply in thread
              </Button>
            )}
            {post.files.length > 0 && <ChangesDialog post={post} />}
            <TerminalPopover post={post} />
          </div>
        )}

        {closed && (
          // Like a Slack reaction: click it to take it back.
          <button
            ref={pill}
            type="button"
            onClick={toggle}
            aria-label={`${closedLabel[post.kind]}. Reopen`}
            title="Click to reopen"
            className="relative mt-2 inline-flex h-6 cursor-pointer items-center gap-1 rounded-full bg-primary-tint px-2 text-meta font-bold text-on-primary-tint shadow-[inset_0_0_0_1px_var(--primary-tint-ring)] transition-[scale] duration-150 ease-(--ease-out) after:absolute after:-inset-2.5 motion-safe:active:scale-[0.96]"
          >
            <CircleCheck
              className="size-3.5 text-primary dark:text-on-primary-tint"
              strokeWidth={2.5}
            />
            {closedLabel[post.kind]}
          </button>
        )}
        {status === "sent" && (
          <p className="mt-2 inline-flex h-6 items-center gap-1 rounded-full bg-surface-strong px-2 text-meta font-bold shadow-[inset_0_0_0_1px_var(--rule-strong)]">
            <Undo2
              className="size-3.5 text-muted-foreground"
              strokeWidth={2.5}
            />
            {post.kind === "question" ? "Answered" : "Sent back"}
          </p>
        )}

        {replies.length > 0 && (
          <div className="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-1">
            <button
              type="button"
              onClick={open}
              aria-label={`${replies.length} ${replies.length === 1 ? "reply" : "replies"}, last reply at ${replies[replies.length - 1].at}`}
              className="relative -ms-1 inline-flex h-8 cursor-pointer items-center gap-2 rounded-md ps-1 pe-2 transition-colors duration-150 ease-(--ease-out) after:absolute after:inset-x-0 after:-inset-y-1.5 hover:bg-surface"
            >
              <span aria-hidden className="flex -space-x-1">
                {replies.some((r) => r.from === "you") && (
                  <Avatar who="you" size={20} />
                )}
                {replies.some((r) => r.from === "agent") && (
                  <Avatar who={post.provider} size={20} />
                )}
              </span>
              <span className="text-[13px] font-bold text-link">
                {replies.length} {replies.length === 1 ? "reply" : "replies"}
              </span>
              <span className="text-meta text-muted-foreground">
                Last reply at {replies[replies.length - 1].at}
              </span>
            </button>
            {working && (
              <span className="flex items-center gap-1.5 text-meta text-muted-foreground">
                <span aria-hidden className="flex gap-0.5">
                  <span className="typing-dot size-1.5 rounded-full bg-muted-foreground" />
                  <span className="typing-dot size-1.5 rounded-full bg-muted-foreground" />
                  <span className="typing-dot size-1.5 rounded-full bg-muted-foreground" />
                </span>
                {providerName[post.provider]} is on it
              </span>
            )}
          </div>
        )}
      </div>
    </article>
  )
}
