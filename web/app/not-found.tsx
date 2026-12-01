import Image from "next/image"
import Link from "next/link"
import { buttonVariants } from "@/components/ui/button"

export const metadata = { title: "No such channel · Flock" }

export default function NotFound() {
  return (
    <main className="flex min-h-dvh items-center justify-center bg-band px-5 py-16 text-on-band">
      <div className="w-full max-w-[520px]">
        <p className="text-[15px] font-semibold text-on-band-dim">
          # no-such-channel
        </p>
        <h1 className="mt-3 text-headline font-semibold">
          This channel doesn’t exist.
        </h1>
        <div className="mt-8 flex gap-3 border-t border-band-ring pt-6">
          <Image
            src="/mark.png"
            alt=""
            width={36}
            height={36}
            className="size-9 shrink-0 rounded-lg"
          />
          <div className="min-w-0">
            <p className="text-message">
              <span className="font-semibold">Flock</span>
            </p>
            <p className="mt-0.5 text-message text-on-band-dim">
              Nothing lives at this address. It may have been renamed, or the
              link was mistyped.
            </p>
          </div>
        </div>
        <Link
          href="/"
          className={buttonVariants({
            className: "mt-8 focus-visible:outline-focus-on-band",
          })}
        >
          Back to Flock
        </Link>
      </div>
    </main>
  )
}
