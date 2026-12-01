// Owned copy of shadcn's button (base-nova). Changed from upstream: named transitions that include
// `scale`, a 0.96 press instead of translate-y, solid hover steps instead of /80 fills, an instant
// outline focus ring, 44px web targets (`sm` keeps a 36px face with a 44px hit area), and Flock's
// variants (primary green, a ringed secondary, and an on-band pair for the aubergine hero).
// No `outline-none` at rest: in Tailwind 4 it sets `--tw-outline-style: none`, which
// `focus-visible:outline-2` then reads back, so the ring never drew.
import { Button as ButtonPrimitive } from "@base-ui/react/button"
import { cva, type VariantProps } from "class-variance-authority"
import { cn } from "cn"

const buttonVariants = cva(
  "group/button relative inline-flex shrink-0 cursor-pointer items-center justify-center rounded-lg border border-transparent font-semibold whitespace-nowrap transition-[background-color,color,box-shadow,scale,opacity] duration-150 ease-(--ease-out) select-none focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-focus disabled:pointer-events-none disabled:opacity-50 motion-safe:not-disabled:not-data-disabled:not-aria-[haspopup]:active:scale-[0.96] data-disabled:pointer-events-none data-disabled:opacity-50 [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4",
  {
    variants: {
      variant: {
        default: "bg-primary text-primary-foreground hover:bg-primary-hover",
        secondary:
          "bg-secondary text-secondary-foreground shadow-[inset_0_0_0_1px_var(--rule-strong)] hover:bg-secondary-hover hover:shadow-[inset_0_0_0_1px_var(--gray-400)] dark:hover:shadow-[inset_0_0_0_1px_var(--gray-600)]",
        ghost: "text-foreground hover:bg-accent",
        band: "text-on-band shadow-[inset_0_0_0_1px_var(--band-ring)] hover:bg-band-hover focus-visible:outline-focus-on-band",
        link: "text-link underline-offset-4 hover:underline",
      },
      size: {
        default: "h-11 gap-2 px-5 text-[15px] has-[>svg:first-child]:ps-4",
        sm: "h-9 gap-1.5 px-3 text-sm after:absolute after:inset-x-0 after:-inset-y-1 has-[>svg:first-child]:ps-2.5",
        icon: "size-11",
        "icon-sm": "size-9 after:absolute after:-inset-1",
      },
    },
    defaultVariants: {
      variant: "default",
      size: "default",
    },
  }
)

function Button({
  className,
  variant = "default",
  size = "default",
  ...props
}: ButtonPrimitive.Props & VariantProps<typeof buttonVariants>) {
  return (
    <ButtonPrimitive
      data-slot="button"
      className={cn(buttonVariants({ variant, size, className }))}
      {...props}
    />
  )
}

export { Button, buttonVariants }
