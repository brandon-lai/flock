"use client"

import * as React from "react"
import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog"
import { cn } from "@/lib/utils"
import type { Post } from "@/lib/demo"

function useCopy() {
  const [copied, setCopied] = React.useState(false)
  React.useEffect(() => {
    if (!copied) return
    const t = setTimeout(() => setCopied(false), 1600)
    return () => clearTimeout(t)
  }, [copied])
  return {
    copied,
    copy: (text: string) =>
      navigator.clipboard?.writeText(text).then(
        () => setCopied(true),
        () => {}
      ),
  }
}

export { useCopy }

function unified(post: Post) {
  return post.files
    .filter((f) => f.diff)
    .flatMap((f) => [
      `diff --git a/${f.path} b/${f.path}`,
      `--- a/${f.path}`,
      `+++ b/${f.path}`,
      ...f.diff!.map(
        (l) =>
          (l.kind === "add"
            ? "+"
            : l.kind === "del"
              ? "-"
              : l.kind === "hunk"
                ? ""
                : " ") + l.text
      ),
    ])
    .join("\n")
}

// Mirrors the app's Changes sheet: the files the run touched, then the diff.
export function ChangesDialog({ post }: { post: Post }) {
  const { copied, copy } = useCopy()
  const added = post.files.reduce((n, f) => n + f.added, 0)
  const removed = post.files.reduce((n, f) => n + f.removed, 0)
  return (
    <Dialog>
      <DialogTrigger render={<Button variant="secondary" size="sm" />}>
        Show changes
      </DialogTrigger>
      <DialogContent className="gap-0 p-0 sm:max-w-2xl" showCloseButton>
        <div className="flex items-start gap-3 border-b border-rule py-4 ps-5 pe-14">
          <div className="min-w-0 flex-1">
            <DialogTitle>Changes</DialogTitle>
            <DialogDescription className="truncate">
              {post.project} · {post.task}
            </DialogDescription>
          </div>
          <Button
            variant="secondary"
            size="sm"
            onClick={() => copy(unified(post))}
          >
            {copied ? "Copied" : "Copy diff"}
          </Button>
        </div>
        <div className="border-b border-rule px-5 py-3">
          <p className="mb-2 text-meta text-muted-foreground">
            {post.files.length} files changed,{" "}
            <span className="font-bold text-added">+{added}</span>{" "}
            <span className="font-bold text-removed">−{removed}</span>
          </p>
          <ul className="grid gap-1">
            {post.files.map((f) => (
              <li
                key={f.path}
                className="flex items-baseline gap-3 font-mono text-[12.5px]"
              >
                <span className="min-w-0 flex-1 truncate">{f.path}</span>
                <span className="w-10 text-end text-added tabular-nums">
                  +{f.added}
                </span>
                <span className="w-10 text-end text-removed tabular-nums">
                  −{f.removed}
                </span>
              </li>
            ))}
          </ul>
        </div>
        {/* Scrolls on its own; tabIndex so a keyboard can scroll it too. */}
        <pre
          tabIndex={0}
          aria-label="Diff"
          className="max-h-[min(46dvh,420px)] overflow-auto overscroll-contain py-2 font-mono text-[12.5px] leading-[1.6] focus-visible:-outline-offset-2"
        >
          {/* Rows as wide as the longest line, so the tints follow a horizontal scroll. */}
          <span className="block w-max min-w-full">
            {post.files
              .filter((f) => f.diff)
              .map((f) => (
                <React.Fragment key={f.path}>
                  <span className="block bg-surface px-5 text-muted-foreground">
                    diff --git a/{f.path} b/{f.path}
                  </span>
                  {f.diff!.map((l, i) => (
                    <span
                      key={i}
                      className={cn(
                        "flex px-5",
                        l.kind === "add" && "bg-added-tint text-added",
                        l.kind === "del" && "bg-removed-tint text-removed",
                        l.kind === "hunk" && "bg-surface text-link"
                      )}
                    >
                      <span className="w-5 shrink-0 select-none">
                        {l.kind === "add" ? "+" : l.kind === "del" ? "−" : ""}
                      </span>
                      <span>{l.text || " "}</span>
                    </span>
                  ))}
                </React.Fragment>
              ))}
          </span>
        </pre>
      </DialogContent>
    </Dialog>
  )
}
