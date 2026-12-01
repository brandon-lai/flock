import Link from "next/link"
import { Hash } from "lucide-react"
import { buttonVariants } from "@/components/ui/button"
import { WorkspaceWindow } from "@/components/workspace/window"
import { channels } from "@/lib/demo"

export const metadata = { title: "No such channel · Flock" }

export default function NotFound() {
  return (
    <main className="flex min-h-dvh flex-col bg-band px-3 py-6 sm:px-8 sm:py-12">
      <WorkspaceWindow
        label="A Flock window open on a channel that doesn't exist"
        selected={{ channel: "no-such-channel" }}
        reviewCount={2}
        channels={[...channels, { name: "no-such-channel" }]}
        className="mx-auto h-[min(640px,calc(100dvh-3rem))] w-full max-w-[1200px]"
      >
        <div className="flex h-[49px] shrink-0 items-center border-b border-rule px-4 sm:px-5">
          <h1 className="flex items-center gap-0.5 text-[17px] font-black">
            <Hash className="size-4" strokeWidth={2.75} aria-hidden />
            no-such-channel
          </h1>
        </div>
        <div className="flex flex-1 flex-col items-center justify-center gap-3 px-6 text-center">
          <p className="text-[22px] font-black">This channel doesn’t exist.</p>
          <p className="max-w-[44ch] text-muted-foreground">
            The page you followed isn’t here. Finished work is in #review, where
            it always is.
          </p>
          <Link href="/" className={buttonVariants({ className: "mt-3" })}>
            Go to #review
          </Link>
        </div>
      </WorkspaceWindow>
    </main>
  )
}
