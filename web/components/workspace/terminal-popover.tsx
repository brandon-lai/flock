"use client"

import { Button } from "@/components/ui/button"
import {
  Popover,
  PopoverContent,
  PopoverDescription,
  PopoverTitle,
  PopoverTrigger,
} from "@/components/ui/popover"
import { resumeCommand, type Post } from "@/lib/demo"
import { useCopy } from "./changes-dialog"

// On the Mac this button opens Terminal at the project and resumes the session. The page can't open
// Terminal, so it shows the exact command instead.
export function TerminalPopover({ post }: { post: Post }) {
  const { copied, copy } = useCopy()
  const command = `cd ${post.cwd} && ${resumeCommand(post.provider, post.sessionId)}`
  return (
    <Popover>
      <PopoverTrigger render={<Button variant="secondary" size="sm" />}>
        Open in Terminal
      </PopoverTrigger>
      <PopoverContent
        align="start"
        side="top"
        sideOffset={8}
        className="w-[400px] gap-3 p-4"
      >
        <div className="grid gap-1">
          <PopoverTitle className="text-[15px] font-black">
            Open in Terminal
          </PopoverTitle>
          <PopoverDescription className="text-[13px] text-muted-foreground">
            Flock opens a new Terminal window and picks the session back up:
          </PopoverDescription>
        </div>
        <code className="block rounded-md bg-code px-3 py-2 font-mono text-[12px] leading-relaxed break-all">
          {command}
        </code>
        <div className="flex items-center gap-3">
          <p className="flex-1 text-meta text-muted-foreground">
            If it&apos;s already running in a terminal or an editor, Flock
            switches to that window instead. It never types into a live session.
          </p>
          <Button variant="secondary" size="sm" onClick={() => copy(command)}>
            {copied ? "Copied" : "Copy"}
          </Button>
        </div>
      </PopoverContent>
    </Popover>
  )
}
