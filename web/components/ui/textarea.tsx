// Owned copy of shadcn's textarea, stripped to the field itself: Flock's composer draws the box,
// border and focus state around it, as Slack's does.
import * as React from "react"
import { cn } from "cn"

function Textarea({ className, ...props }: React.ComponentProps<"textarea">) {
  return (
    <textarea
      data-slot="textarea"
      className={cn(
        "flex field-sizing-content min-h-11 w-full resize-none bg-transparent px-3 py-2.5 text-base outline-none placeholder:text-muted-foreground disabled:cursor-not-allowed disabled:opacity-50 md:text-message",
        className
      )}
      {...props}
    />
  )
}

export { Textarea }
