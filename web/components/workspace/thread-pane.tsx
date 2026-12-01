"use client"

import * as React from "react"
import { SendHorizontal, X } from "lucide-react"
import { Button } from "@/components/ui/button"
import { Textarea } from "@/components/ui/textarea"
import { cn } from "@/lib/utils"
import { providerName, type Post, type Reply } from "@/lib/demo"
import { Avatar, TypingLine } from "./atoms"
import { Attachment, PostHeader } from "./post"

export function ThreadPane({
  post,
  replies,
  note,
  working,
  onSend,
  onClose,
}: {
  post: Post
  replies: Reply[]
  note?: string
  working: boolean
  onSend: (text: string) => void
  onClose: () => void
}) {
  const [draft, setDraft] = React.useState("")
  const field = React.useRef<HTMLTextAreaElement>(null)
  const list = React.useRef<HTMLDivElement>(null)

  React.useEffect(() => {
    field.current?.focus({ preventScroll: true })
  }, [post.id])

  // Like Slack: a thread with no replies opens on the parent post; once there are replies, on the newest.
  React.useLayoutEffect(() => {
    const el = list.current
    if (el) el.scrollTop = replies.length ? el.scrollHeight : 0
  }, [replies.length, post.id])

  const send = () => {
    const text = draft.trim()
    if (!text) return
    onSend(text)
    setDraft("")
  }

  return (
    <aside
      aria-label={`Thread: ${post.task}`}
      onKeyDown={(e) => {
        if (e.key === "Escape") {
          e.stopPropagation()
          onClose()
        }
      }}
      className="absolute inset-0 z-10 flex flex-col bg-background sm:start-auto sm:w-[360px] sm:shadow-float xl:static xl:z-auto xl:shrink-0 xl:border-s xl:border-rule xl:shadow-none"
    >
      <div className="flex h-[49px] shrink-0 items-center gap-2 border-b border-rule ps-4 pe-2">
        <div className="min-w-0 flex-1">
          <h3 className="text-[15px] leading-tight font-black">Thread</h3>
          <p className="truncate text-meta text-muted-foreground">
            #review · {post.project}
          </p>
        </div>
        <Button
          variant="ghost"
          size="icon-sm"
          onClick={onClose}
          aria-label="Close thread"
        >
          <X strokeWidth={2.25} />
        </Button>
      </div>

      <div
        ref={list}
        className="min-h-0 flex-1 overflow-y-auto overscroll-contain py-3"
      >
        <div className="flex gap-2.5 px-4">
          <Avatar who={post.provider} />
          <div className="min-w-0 flex-1">
            <PostHeader post={post} />
            <Attachment post={post} />
          </div>
        </div>

        <div className="mx-4 my-3 flex items-center gap-2 text-meta text-muted-foreground">
          {replies.length > 0
            ? `${replies.length} ${replies.length === 1 ? "reply" : "replies"}`
            : "No replies yet"}
          <span className="h-px flex-1 bg-rule" />
        </div>

        <ol className="grid gap-3 px-4">
          {replies.map((r, i) => (
            <li key={i} className="flex gap-2.5">
              <Avatar who={r.from === "you" ? "you" : post.provider} />
              <div className="min-w-0 flex-1">
                <p className="flex items-baseline gap-2">
                  <span className="text-[15px] font-black">
                    {r.from === "you" ? "You" : providerName[post.provider]}
                  </span>
                  <span className="text-meta text-muted-foreground">
                    {r.at}
                  </span>
                </p>
                <p className="text-message break-words">{r.text}</p>
              </div>
            </li>
          ))}
        </ol>

        {note && (
          <p className="mx-4 mt-3 text-[13px] text-muted-foreground">{note}</p>
        )}
        {working && <TypingLine who={post.provider} className="mx-4 mt-2" />}
      </div>

      <div className="shrink-0 px-3 pb-3">
        <div className="rounded-lg bg-background shadow-[inset_0_0_0_1px_var(--rule-strong)] focus-within:shadow-[inset_0_0_0_1px_var(--focus),0_0_0_1px_var(--focus)]">
          <Textarea
            ref={field}
            rows={2}
            value={draft}
            onChange={(e) => setDraft(e.target.value)}
            onKeyDown={(e) => {
              if (
                e.key === "Enter" &&
                !e.shiftKey &&
                !e.nativeEvent.isComposing
              ) {
                e.preventDefault()
                send()
              }
            }}
            aria-label={`Reply to ${providerName[post.provider]}`}
            placeholder="Reply…"
            className="px-3 pt-2.5"
          />
          <div className="flex items-center gap-2 ps-3 pe-1.5 pb-1.5">
            <p className="flex-1 text-meta text-muted-foreground">
              Return to send · Shift-Return for a new line
            </p>
            <Button
              size="icon-sm"
              variant={draft.trim() ? "default" : "ghost"}
              disabled={!draft.trim()}
              onClick={send}
              aria-label="Send reply"
              className={cn(!draft.trim() && "text-muted-foreground")}
            >
              <SendHorizontal strokeWidth={2.25} />
            </Button>
          </div>
        </div>
      </div>
    </aside>
  )
}
