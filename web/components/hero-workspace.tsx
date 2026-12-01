"use client"

import * as React from "react"
import {
  arrivingPost,
  channels as baseChannels,
  dms as baseDms,
  providerName,
  reviewPosts,
  type Reply,
} from "@/lib/demo"
import { ReviewPost, type PostStatus } from "./workspace/post"
import { ThreadPane } from "./workspace/thread-pane"
import { WorkspaceWindow } from "./workspace/window"

const NOW = "03:14"
const ARRIVAL_DELAY = 1500

// The landing page's live #review. Every control works on local state; nothing leaves the page.
export function HeroWorkspace() {
  const [arrived, setArrived] = React.useState(false)
  const [status, setStatus] = React.useState<Record<string, PostStatus>>({
    keychain: "closed",
    ratelimit: "open",
    grid: "open",
    terraform: "open",
  })
  const [replies, setReplies] = React.useState<Record<string, Reply[]>>(() =>
    Object.fromEntries(
      [...reviewPosts, arrivingPost].map((p) => [p.id, p.replies])
    )
  )
  const [working, setWorking] = React.useState<Record<string, boolean>>({})
  const [notes, setNotes] = React.useState<Record<string, string>>({})
  const [thread, setThread] = React.useState<string | null>(null)

  const root = React.useRef<HTMLDivElement>(null)
  const list = React.useRef<HTMLDivElement>(null)
  const trigger = React.useRef<HTMLElement | null>(null)

  const posts = arrived ? [...reviewPosts, arrivingPost] : reviewPosts
  const openCount = posts.filter((p) => status[p.id] !== "closed").length
  const threadPost = posts.find((p) => p.id === thread)

  // The arriving post waits until the window is actually on screen, so nobody misses it.
  React.useEffect(() => {
    const el = root.current
    if (!el) return
    let timer: ReturnType<typeof setTimeout> | undefined
    const io = new IntersectionObserver(
      ([entry]) => {
        if (entry.isIntersecting) {
          timer = setTimeout(() => setArrived(true), ARRIVAL_DELAY)
          io.disconnect()
        }
      },
      { threshold: 0.4 }
    )
    io.observe(el)
    return () => {
      io.disconnect()
      clearTimeout(timer)
    }
  }, [])

  React.useLayoutEffect(() => {
    const el = list.current
    if (!el) return
    const still = matchMedia("(prefers-reduced-motion: reduce)").matches
    el.scrollTo({
      top: el.scrollHeight,
      behavior: arrived && !still ? "smooth" : "auto",
    })
  }, [arrived])

  const closeThread = () => {
    setThread(null)
    if (trigger.current?.isConnected) trigger.current.focus()
    else list.current?.focus()
  }

  const send = (id: string, text: string) => {
    const post = posts.find((p) => p.id === id)!
    setReplies((r) => ({
      ...r,
      [id]: [...r[id], { from: "you", text, at: NOW }],
    }))
    setStatus((s) => ({ ...s, [id]: "sent" }))
    setWorking((w) => ({ ...w, [id]: true }))
    setNotes((n) => ({
      ...n,
      [id]: `Sent to ${providerName[post.provider]}. It picks the same session back up, and its next result posts in this thread.`,
    }))
  }

  const dms = arrived
    ? baseDms.map((d) =>
        d.title === arrivingPost.task
          ? { ...d, state: "idle" as const, unread: true }
          : d
      )
    : baseDms
  const channels = arrived
    ? baseChannels.map((c) =>
        c.name === arrivingPost.project
          ? { ...c, working: false, unread: true }
          : c
      )
    : baseChannels

  return (
    <div ref={root}>
      <WorkspaceWindow
        label="A sample Flock window showing the #review channel"
        selected={{ channel: "review" }}
        reviewCount={openCount}
        dms={dms}
        channels={channels}
        className="h-[600px] md:h-[640px]"
        thread={
          threadPost && (
            <ThreadPane
              key={threadPost.id}
              post={threadPost}
              replies={replies[threadPost.id]}
              note={notes[threadPost.id]}
              working={!!working[threadPost.id]}
              onSend={(text) => send(threadPost.id, text)}
              onClose={closeThread}
            />
          )
        }
      >
        <div className="flex h-[49px] shrink-0 items-center gap-3 border-b border-rule px-4 sm:px-5">
          <div className="min-w-0 flex-1">
            <h2 className="text-[17px] leading-tight font-black"># review</h2>
            <p className="truncate text-meta text-muted-foreground">
              Finished work from every agent, posted when it stops. Approve it,
              or reply to send it back.
            </p>
          </div>
          <p className="shrink-0 rounded-md bg-surface px-2 py-1 text-meta font-bold text-muted-foreground tabular-nums">
            {openCount} {openCount === 1 ? "needs" : "need"} review
          </p>
        </div>

        <div
          ref={list}
          tabIndex={-1}
          className="min-h-0 flex-1 overflow-y-auto overscroll-contain pt-2 pb-4"
        >
          {posts.map((p, i) => (
            <React.Fragment key={p.id}>
              {i === 1 && (
                <div className="relative mx-4 my-2 flex justify-center sm:mx-5">
                  <span
                    aria-hidden
                    className="absolute inset-x-0 top-1/2 h-px bg-rule"
                  />
                  <span className="relative rounded-full bg-background px-3 py-0.5 text-meta font-bold shadow-border">
                    Today
                  </span>
                </div>
              )}
              <ReviewPost
                post={p}
                status={status[p.id]}
                replies={replies[p.id]}
                working={!!working[p.id]}
                threadOpen={thread === p.id}
                arriving={p.id === arrivingPost.id}
                onToggleClosed={() =>
                  setStatus((s) => ({
                    ...s,
                    [p.id]: s[p.id] === "closed" ? "open" : "closed",
                  }))
                }
                onOpenThread={(el) => {
                  trigger.current = el
                  setThread(p.id)
                }}
              />
            </React.Fragment>
          ))}
        </div>
        <p aria-live="polite" className="sr-only">
          {arrived
            ? `New in #review: ${providerName[arrivingPost.provider]}, ${arrivingPost.headline}`
            : ""}
        </p>
      </WorkspaceWindow>
    </div>
  )
}
