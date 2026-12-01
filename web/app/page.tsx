import Image from "next/image"
import { ArrowUpRight, Download } from "lucide-react"
import { buttonVariants } from "@/components/ui/button"
import { Kbd } from "@/components/ui/kbd"
import { HeroWorkspace } from "@/components/hero-workspace"
import {
  NewMessageFigure,
  PickedUpFigure,
  StandupFigure,
} from "@/components/figures"
import { cn } from "@/lib/utils"
import { site } from "@/lib/site"

const wrap = "mx-auto w-full max-w-[1200px] px-5 sm:px-8"

export default function Home() {
  return (
    <>
      <a
        href="#main"
        className="fixed start-3 top-3 z-50 rounded-lg bg-background px-4 py-2.5 font-bold shadow-float not-focus-visible:sr-only"
      >
        Skip to content
      </a>

      <header className="bg-band text-on-band">
        <nav
          aria-label="Site"
          className={cn(wrap, "flex h-16 items-center gap-2")}
        >
          <a
            href="/"
            className="-ms-1 flex h-11 items-center gap-2.5 rounded-lg px-1 focus-visible:outline-focus-on-band"
          >
            <Image
              src="/mark.png"
              alt=""
              width={28}
              height={28}
              className="rounded-[7px]"
              priority
            />
            <span className="text-lg font-black">{site.name}</span>
          </a>
          <div className="flex-1" />
          <a
            href={site.repo}
            className={buttonVariants({
              variant: "band",
              size: "sm",
              className: "shadow-none",
            })}
          >
            GitHub
          </a>
          <a href={site.download} className={buttonVariants({ size: "sm" })}>
            Download
          </a>
        </nav>

        <div className={cn(wrap, "pt-14 pb-10 md:pt-20")}>
          <h1 className="text-display font-black">
            <span className="block">Every agent is a DM.</span>
            <span className="block">Every finished job is a post.</span>
          </h1>
          <p className="mt-6 max-w-[62ch] text-lead text-on-band-dim">
            Your Claude Code, Codex and Copilot sessions, in a Slack-style Mac
            app.
          </p>
          <div className="mt-8 flex flex-wrap gap-3">
            <a
              href={site.download}
              className={buttonVariants({
                className: "focus-visible:outline-focus-on-band",
              })}
            >
              <Download strokeWidth={2.5} />
              Download for Mac
            </a>
            <a href={site.repo} className={buttonVariants({ variant: "band" })}>
              View source on GitHub
            </a>
          </div>
          <p className="mt-4 text-[13px] text-on-band-dim">
            Version {site.version} for macOS 14 or later on Apple silicon. Free
            and open source under MIT.
          </p>
        </div>
      </header>

      <main id="main" tabIndex={-1} className="outline-none">
        <div className="relative">
          <div
            aria-hidden
            className="absolute inset-x-0 top-0 h-[45%] bg-band"
          />
          <div className={cn(wrap, "relative")}>
            <p className="mb-3 text-[13px] font-bold text-on-band-dim">
              This window is live. Approve a post, or reply in its thread.
            </p>
            <HeroWorkspace />
          </div>
        </div>

        <Feature
          id="picked-up"
          title="Already running? It’s already there."
          figure={<PickedUpFigure />}
        >
          <p>
            Flock reads the session logs the three CLIs already write, in{" "}
            <Path>~/.claude/projects</Path>, <Path>~/.codex/sessions</Path> and{" "}
            <Path>~/.copilot/session-state</Path>. Every session from the last
            14 days becomes a DM, whether you started it in a terminal, an
            editor or Flock.
          </p>
          <p>
            A filled dot means the agent is working right now. A red badge means
            it’s waiting on you. A session that’s open in your terminal stays
            yours: Flock follows along and never types into it.
          </p>
        </Feature>

        <Feature
          title="Start an agent by sending it a message."
          figure={<NewMessageFigure />}
          flip
        >
          <p>
            Press <Kbd>⌘N</Kbd>, pick Claude Code, Codex or Copilot, pick the
            project folder, and write the brief the way you’d brief a teammate.
            It runs in the background with the CLI you’re already signed in to.
          </p>
          <p>
            Permissions decide how far it goes. <strong>Read only</strong> reads
            and plans. <strong>Edit files</strong> edits the project and stops
            for anything else. <strong>Full auto</strong> runs any command
            without asking, for projects you trust.
          </p>
          <p>
            Its replies land in its DM. When it stops, its result lands in
            #review.
          </p>
        </Feature>

        <Feature
          title="A standup, on your schedule."
          figure={<StandupFigure />}
        >
          <p>
            Pick the days and the time. At standup, every agent reports what it
            finished since the last one, what it’s on now, and what it needs
            from you, in one message in #standup.
          </p>
          <p>
            If the Mac was asleep at standup time, it posts when you’re back.{" "}
            <Kbd>⇧⌘S</Kbd> posts one now.
          </p>
        </Feature>

        <section aria-labelledby="rest" className="border-t border-rule">
          <div className={cn(wrap, "py-20 md:py-[120px]")}>
            <h2 id="rest" className="max-w-[20ch] text-headline font-black">
              The rest of running a dozen agents at once.
            </h2>
            <dl className="mt-10 grid max-w-[920px] text-message">
              {spec.map(([term, detail]) => (
                <div
                  key={term}
                  className="grid gap-1 border-t border-rule py-4 md:grid-cols-[240px_minmax(0,1fr)] md:gap-8"
                >
                  <dt className="font-bold">{term}</dt>
                  <dd className="text-muted-foreground">{detail}</dd>
                </div>
              ))}
            </dl>
          </div>
        </section>

        <section aria-labelledby="privacy" className="bg-surface">
          <div
            className={cn(
              wrap,
              "grid gap-6 py-20 md:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] md:gap-16 md:py-[120px]"
            )}
          >
            <h2 id="privacy" className="text-headline font-black">
              It all stays on your Mac.
            </h2>
            <div className="grid max-w-[62ch] gap-4 text-lead">
              <p>
                There’s no Flock server and no account. It reads the files the
                CLIs already write and never changes them. Its own state, like
                what you approved, your drafts and your schedule, lives in{" "}
                <Path>~/Library/Application Support/Flock</Path>.
              </p>
              <p className="text-muted-foreground">
                Agents you start run through the CLI you’re signed in to, with
                the permissions you picked, so the only traffic is theirs.
                Summaries are written on the Mac.
              </p>
            </div>
          </div>
        </section>

        <section aria-labelledby="install">
          <div
            className={cn(
              wrap,
              "grid gap-10 py-20 md:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] md:gap-16 md:py-[120px]"
            )}
          >
            <div>
              <h2 id="install" className="text-headline font-black">
                Install
              </h2>
              <p className="mt-4 text-muted-foreground">
                macOS 14 or later on Apple silicon. To start agents from
                Flock, install and sign in to at least one of{" "}
                <Path>claude</Path>, <Path>codex</Path> or <Path>copilot</Path>.
              </p>
              <a
                href={site.download}
                className={buttonVariants({ className: "mt-6" })}
              >
                <Download strokeWidth={2.5} />
                Download Flock.zip
              </a>
            </div>
            <div className="grid grid-cols-[minmax(0,1fr)] gap-8">
              <ol className="grid list-none grid-cols-[minmax(0,1fr)] gap-5 text-message [counter-reset:step]">
                <Step>Unzip it and drag Flock into Applications.</Step>
                <Step>
                  Open it. This build is signed but not notarized, so the first
                  time macOS says it can’t check it. Open{" "}
                  <strong>System Settings › Privacy &amp; Security</strong>,
                  scroll down, and click <strong>Open Anyway</strong>. Or run
                  this once in Terminal:
                  <Code label="Remove the quarantine flag">
                    xattr -dr com.apple.quarantine /Applications/Flock.app
                  </Code>
                </Step>
                <Step>
                  That’s it. Your current sessions show up as DMs within a few
                  seconds. Set the standup time in Settings.
                </Step>
              </ol>
              <div className="border-t border-rule pt-6">
                <h3 className="font-black">Build it yourself</h3>
                <p className="mt-1 text-muted-foreground">
                  With Xcode 16 or later installed:
                </p>
                <Code label="Build from source">
                  git clone {site.repo} && cd flock && scripts/bundle.sh
                </Code>
                <p className="mt-2 text-muted-foreground">
                  It puts Flock.app in <Path>dist/</Path>, signed with your
                  own certificate.
                </p>
              </div>
            </div>
          </div>
        </section>
      </main>

      <footer className="border-t border-rule">
        <div
          className={cn(
            wrap,
            "flex flex-wrap items-center gap-x-6 gap-y-2 py-8 text-[13px] text-muted-foreground"
          )}
        >
          <span className="font-bold text-foreground">
            {site.name} {site.version}
          </span>
          <span>MIT licence</span>
          <a
            href={site.repo}
            className="-mx-1 inline-flex h-11 items-center gap-1 rounded-md px-1 text-link underline-offset-4 hover:underline"
          >
            Source on GitHub
            <ArrowUpRight className="size-3.5" strokeWidth={2.25} />
          </a>
          <span className="basis-full sm:ms-auto sm:basis-auto">
            Not affiliated with Slack, Anthropic, OpenAI or GitHub.
          </span>
        </div>
      </footer>
    </>
  )
}

const spec: [string, React.ReactNode][] = [
  [
    "Activity",
    "One list of what’s waiting on you, what’s ready to review, and what stopped on an error.",
  ],
  [
    "Project channels",
    "Each project gets a channel with every agent that has worked in it, and a box to start a new one there.",
  ],
  [
    "Show changes",
    "The diff a run left behind, file by file, without leaving the post.",
  ],
  [
    "Open in Terminal",
    "Resumes the session in Terminal at the project, or switches to the window it’s already open in.",
  ],
  ["Stop", "Stops an agent Flock started, mid-run."],
  [
    "Jump anywhere",
    <>
      <Kbd>⌘K</Kbd> finds any agent, project or channel. <Kbd>⌘1</Kbd>{" "}
      <Kbd>⌘2</Kbd> <Kbd>⌘3</Kbd> open #review, #standup and Activity.
    </>,
  ],
  [
    "Notifications",
    "When an agent finishes, needs you, or replies in a thread, and as a count on the Dock icon.",
  ],
  [
    "Star, mute, archive",
    "Keep the agents you care about on top and the finished ones out of the way.",
  ],
  [
    "On-device summaries",
    "On macOS 26 with Apple Intelligence on, long results get a short headline and summary written on the Mac. Everywhere else, the post keeps the agent’s own words.",
  ],
]

function Feature({
  id,
  title,
  figure,
  flip,
  children,
}: {
  id?: string
  title: string
  figure: React.ReactNode
  flip?: boolean
  children: React.ReactNode
}) {
  const headingId =
    id ??
    title
      .toLowerCase()
      .replace(/[^a-z]+/g, "-")
      .replace(/^-|-$/g, "")
  return (
    <section id={id} aria-labelledby={`${headingId}-h`}>
      <div
        className={cn(
          wrap,
          "grid items-center gap-10 py-20 md:py-[120px] lg:gap-16",
          flip
            ? "lg:grid-cols-[minmax(0,7fr)_minmax(0,5fr)]"
            : "lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)]"
        )}
      >
        <div
          className={cn(
            "grid max-w-[62ch] gap-4 text-lead",
            flip && "lg:order-2"
          )}
        >
          <h2 id={`${headingId}-h`} className="mb-2 text-headline font-black">
            {title}
          </h2>
          {children}
        </div>
        <div className="min-w-0">{figure}</div>
      </div>
    </section>
  )
}

function Path({ children }: { children: React.ReactNode }) {
  return (
    <code className="rounded-sm bg-code px-1 py-px font-mono text-[0.86em] break-words">
      {children}
    </code>
  )
}

function Step({ children }: { children: React.ReactNode }) {
  return (
    <li className="relative ps-10 [counter-increment:step] before:absolute before:start-0 before:top-0 before:flex before:size-7 before:items-center before:justify-center before:rounded-full before:bg-surface before:text-[13px] before:font-black before:content-[counter(step)]">
      {children}
    </li>
  )
}

function Code({
  label,
  children,
}: {
  label: string
  children: React.ReactNode
}) {
  return (
    <pre
      tabIndex={0}
      aria-label={label}
      className="mt-3 overflow-x-auto overscroll-x-contain rounded-lg bg-code px-4 py-3 font-mono text-[13px] leading-relaxed focus-visible:outline-offset-2"
    >
      <code>{children}</code>
    </pre>
  )
}
