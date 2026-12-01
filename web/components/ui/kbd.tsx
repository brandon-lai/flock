// Owned copy of shadcn's kbd: a keycap drawn with the border ring, in the pane's own text colour.
import { cn } from "cn"

function Kbd({ className, ...props }: React.ComponentProps<"kbd">) {
  return (
    <kbd
      data-slot="kbd"
      className={cn(
        "pointer-events-none inline-flex h-[1.4em] w-fit min-w-[1.4em] items-center justify-center gap-0.5 rounded-sm border border-transparent bg-surface px-1 align-[0.08em] font-sans text-[0.82em] leading-none font-medium text-foreground shadow-border select-none [&_svg:not([class*='size-'])]:size-3",
        className
      )}
      {...props}
    />
  )
}

function KbdGroup({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <kbd
      data-slot="kbd-group"
      className={cn("inline-flex items-center gap-1", className)}
      {...props}
    />
  )
}

export { Kbd, KbdGroup }
