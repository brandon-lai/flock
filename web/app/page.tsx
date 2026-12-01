import Image, { getImageProps } from "next/image"
import { ArrowUpRight, Download } from "lucide-react"
import { buttonVariants } from "@/components/ui/button"
import { Kbd } from "@/components/ui/kbd"
import { cn } from "@/lib/utils"
import { site } from "@/lib/site"

const wrap = "mx-auto w-full max-w-[1200px] px-5 sm:px-8"
const full = "(min-width: 1200px) 1136px, (min-width: 640px) calc(100vw - 64px), calc(100vw - 40px)"

export default function Home() {
  return (
    <>
      <a
        href="#main"
        className="fixed start-3 top-3 z-50 rounded-lg bg-background px-4 py-2.5 font-semibold shadow-float not-focus-visible:sr-only"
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
              preload
            />
            <span className="text-lg font-semibold tracking-tight">
              {site.name}
            </span>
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
          <h1 className="arrive text-display font-semibold">
            <span className="block">Every agent is a DM.</span>
            <span className="block">One of them runs the others.</span>
          </h1>
          <div className="arrive [--i:1]">
            <p className="mt-6 max-w-[60ch] text-lead text-on-band-dim">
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
              <a
                href={site.repo}
                className={buttonVariants({ variant: "band" })}
              >
                View source on GitHub
              </a>
            </div>
            <p className="mt-4 text-[13px] text-on-band-dim">
              Version {site.version} for macOS 14 or later on Apple silicon.
              Notarized by Apple. Free and open source under MIT.
            </p>
          </div>
        </div>
      </header>

      <main id="main" tabIndex={-1} className="outline-none">
        <div className="relative">
          <div
            aria-hidden
            className="absolute inset-x-0 top-0 h-[42%] bg-band"
          />
          <figure className={cn(wrap, "arrive relative [--i:2]")}>
            <Shot
              src="/shots/boss.webp"
              dark="/shots/boss-dark.webp"
              width={1280}
              height={940}
              sizes={full}
              loading="eager"
              fetchPriority="high"
              onBand
              alt="Flock’s window. The sidebar lists Inbox, Shepherd, #standup, six project channels and nine agent DMs. Shepherd’s DM is open. Asked what everyone got done today, it answers: three finished, two are working, one needs you, above a table of six agents with their projects and statuses."
            />
            <figcaption className="mt-4 max-w-[70ch] text-[13px] text-muted-foreground">
              Shepherd, after a day of meetings: one failure fixed, one question
              saved for you, and every agent’s status in one table.
            </figcaption>
          </figure>
        </div>

        <section aria-labelledby="running" className="pt-20 md:pt-[120px]">
          <div className={wrap}>
            <Intro id="running" title="Already running? It’s already there.">
              <p>
                Flock reads the session logs the three CLIs already write, in{" "}
                <Path>~/.claude</Path>, <Path>~/.codex</Path> and{" "}
                <Path>~/.copilot</Path>. Sessions you started in a terminal, an
                editor or Flock show up within seconds and stay current while
                they run.
              </p>
              <p>
                Each avatar says what its agent is doing in shape as well as
                colour: a dot while it works, a diamond when it needs you, a
                cross when it failed, a ring when it’s done.
              </p>
              <p className="text-muted-foreground">
                Message one that’s open in Terminal or iTerm2 and Flock types
                into its own tab. tmux, WezTerm and kitty work through their
                CLIs. Anywhere else, <strong className="text-foreground">Continue here</strong>{" "}
                moves the session into Flock.
              </p>
            </Intro>
            <Shot
              src="/shots/inbox.webp"
              dark="/shots/inbox-dark.webp"
              width={1280}
              height={800}
              sizes={full}
              className="mt-12"
              alt="Flock’s Inbox, grouped. Needs you: a Copilot agent asking whether filter state should live in the URL or a cookie. Stopped on an error: one. Working: three, each showing the command it’s running. Finished: five, each with its one-line result and how many files it changed."
            />
          </div>
        </section>

        <section
          aria-labelledby="start"
          className="mt-20 bg-surface md:mt-[120px]"
        >
          <div
            className={cn(
              wrap,
              "grid items-center gap-12 py-20 md:py-[120px] lg:grid-cols-[minmax(0,5fr)_minmax(0,6fr)] lg:gap-16"
            )}
          >
            <Copy id="start" title="Start one by sending it a message.">
              <p>
                Press <Kbd>⌘N</Kbd>, pick Claude Code, Codex or Copilot, choose
                the folder, and write the brief the way you’d brief a teammate.
                It runs in the background with the CLI you’re already signed in
                to. No terminal window opens.
              </p>
              <p>
                <strong>Read only</strong> reads and plans.{" "}
                <strong>Edits</strong> changes files in the folder and asks
                before commands. <strong>Full auto</strong> runs anything, for
                projects you trust.
              </p>
              <p className="text-muted-foreground">
                Its replies land in its DM, and each finished answer is filed
                under the project’s channel. There’s no approval step.
              </p>
            </Copy>
            <Shot
              src="/shots/new-crop.webp"
              dark="/shots/new-crop-dark.webp"
              float
              width={560}
              height={567}
              sizes="(min-width: 640px) 560px, calc(100vw - 40px)"
              className="max-w-[560px] justify-self-center lg:justify-self-end"
              alt="The New agent dialog. Claude Code is selected over Codex and Copilot. Below it are a brief field, the folder ~/Code/atlas-api, permissions set to Edits, optional Name and Model fields, and a Start agent button."
            />
          </div>
        </section>

        <section aria-labelledby="read" className="py-20 md:py-[120px]">
          <div className={wrap}>
            <Intro id="read" title="A forty-step run, read as one line.">
              <p>
                The tool calls fold into one line, like “Worked 1h 32m · Edited
                16 files, ran 9 commands”, that opens when you want the steps.
              </p>
              <p>
                A final reply over 200 words leads with Flock’s summary, a
                headline and two lines taken from the agent’s own words. The
                full reply is one click away.
              </p>
              <p className="text-muted-foreground">
                Replies render as Markdown with tables, callouts, highlighted
                code and chips for the files and agents they mention. On macOS
                26 with Apple Intelligence, long replies are rewritten on the
                Mac and checked against the original first.
              </p>
            </Intro>
            <Shot
              src="/shots/passkeys-crop.webp"
              dark="/shots/passkeys-crop-dark.webp"
              width={1025}
              height={365}
              sizes="(min-width: 1089px) 1025px, (min-width: 640px) calc(100vw - 64px), calc(100vw - 40px)"
              className="mt-12 max-w-[1025px]"
              alt="A Claude Code DM called Passkey sign-in. Under the brief, the reply reads: Worked 1h 32m · Edited 16 files, ran 9 commands, read 7 files and searched once. Then a box titled Flock’s summary: Passkey sign-in works end to end, and two sentences on registering, signing in and removing passkeys. Below it: Read the full reply · 239 words."
            />
          </div>
        </section>

        <section aria-labelledby="shepherd" className="bg-band text-on-band">
          <div className={cn(wrap, "py-20 md:py-[120px]")}>
            <div className="grid gap-6 md:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] md:gap-16">
              <h2 id="shepherd" className="text-headline font-semibold">
                Shepherd runs the rest.
              </h2>
              <div className="grid max-w-[62ch] gap-4 text-lead">
                <p>
                  A pinned DM with the agent you talk to about everything else.
                  It’s a real Claude Code, Codex or Copilot session with the{" "}
                  <Path band>flock</Path> command, so it reads any agent,
                  starts new ones when work needs splitting up, messages, waits
                  on and stops them, and posts the standup.
                </p>
                <p className="text-on-band-dim">
                  Flock checks in with it when something happens: an agent
                  finishes, fails or needs you. With{" "}
                  <strong className="text-on-band">Act on its own</strong> on,
                  it restarts what failed for a reason it can fix and saves
                  your questions for one message. Off, it only suggests.
                </p>
                <p className="text-on-band-dim">
                  With <strong className="text-on-band">Improve Flock</strong>{" "}
                  on, it can change Flock itself: <Path band>custom.css</Path>{" "}
                  and <Path band>custom.js</Path> for small things, or the
                  interface code when you point it at Flock’s source.
                </p>
              </div>
            </div>
            <Shot
              src="/shots/shepherd-settings.webp"
              dark="/shots/shepherd-settings-dark.webp"
              width={1280}
              height={800}
              sizes={full}
              onBand
              className="mt-12"
              alt="Shepherd’s settings. It’s on, named Shepherd, runs on Claude Code and checks in every hour. Under What it may do, Act on its own and Improve Flock are on, and Flock’s source has no folder chosen yet."
            />
            <div className="mt-12 grid gap-6 md:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] md:gap-16">
              <p className="max-w-[44ch] text-on-band-dim">
                The same command works for you and for any other agent. Add{" "}
                <Path band>--json</Path> for the raw answer.
              </p>
              <Code label="The flock command" band>
                {`flock agents
flock read "Fix broken links" --last 2
flock new --provider copilot --folder ~/Code/docs \\
          --autonomy full "Find and fix every broken link"
flock wait "Link checker"`}
              </Code>
            </div>
          </div>
        </section>

        <section aria-labelledby="standup">
          <div
            className={cn(
              wrap,
              "grid items-center gap-12 py-20 md:py-[120px] lg:grid-cols-[minmax(0,4fr)_minmax(0,8fr)] lg:gap-16"
            )}
          >
            <Copy id="standup" title="A standup, on your schedule.">
              <p>
                Pick the days and the time. It starts at 9:30 on weekdays.
                #standup gets one message: what each agent finished since the
                last one, what it’s on now, and what’s in its way.
              </p>
              <p className="text-muted-foreground">
                If the Mac was asleep at standup time, it posts when you’re
                back. <strong className="text-foreground">Post now</strong>{" "}
                posts one whenever you ask.
              </p>
            </Copy>
            <Shot
              src="/shots/standup-crop.webp"
              dark="/shots/standup-crop-dark.webp"
              width={896}
              height={705}
              sizes="(min-width: 1200px) 715px, (min-width: 1024px) 60vw, (min-width: 640px) calc(100vw - 64px), calc(100vw - 40px)"
              alt="#standup with yesterday’s 9:30 standup from Flock: Since Sun 9:30 AM, 10 agents active, 6 finished something. One line per agent, each marked Now, Done, Stopped on an error or Blocked."
            />
          </div>
        </section>

        <section
          aria-labelledby="yours"
          className="border-t border-rule py-20 md:py-[120px]"
        >
          <div className={wrap}>
            <Intro id="yours" title="Make it yours.">
              <p>
                Eleven themes, each checked so text stays readable in light and
                dark. Make your own from a sidebar colour and an accent, or
                paste a Slack theme string.
              </p>
              <p>
                Four layouts: Slack, Linear, Mission control and Focus. Open a
                second conversation beside the first. Rename any agent or
                channel, give it a photo, or hide it until it has news.
              </p>
              <p className="text-muted-foreground">
                Anything past that is <Path>custom.css</Path> and{" "}
                <Path>custom.js</Path> away, or one message to Shepherd.
              </p>
            </Intro>
            <div className="mt-12 grid gap-8 md:grid-cols-2 md:gap-6">
              <figure>
                <Shot
                  src="/shots/appearance.webp"
                  width={1280}
                  height={800}
                  sizes="(min-width: 1200px) 556px, (min-width: 768px) calc(50vw - 44px), calc(100vw - 40px)"
                  alt="Appearance settings: mode set to System, eleven theme swatches from Flock and Aubergine to Arctic and Blossom, and Make your own with a sidebar and an accent colour."
                />
                <figcaption className="mt-3 text-[13px] text-muted-foreground">
                  Eleven themes, or your own from two colours.
                </figcaption>
              </figure>
              <figure>
                <Shot
                  src="/shots/midnight.webp"
                  width={1280}
                  height={800}
                  sizes="(min-width: 1200px) 556px, (min-width: 768px) calc(50vw - 44px), calc(100vw - 40px)"
                  alt="The same window in the Midnight theme in dark mode, open on a Codex DM about a keychain crash."
                />
                <figcaption className="mt-3 text-[13px] text-muted-foreground">
                  Midnight, in dark mode.
                </figcaption>
              </figure>
            </div>
          </div>
        </section>

        <section aria-labelledby="rest" className="border-t border-rule">
          <div className={cn(wrap, "py-20 md:py-[120px]")}>
            <h2 id="rest" className="max-w-[20ch] text-headline font-semibold">
              The rest of running a dozen agents at once.
            </h2>
            <dl className="mt-10 grid max-w-[920px] text-message">
              {spec.map(([term, detail]) => (
                <div
                  key={term}
                  className="grid gap-1 border-t border-rule py-4 md:grid-cols-[240px_minmax(0,1fr)] md:gap-8"
                >
                  <dt className="font-semibold">{term}</dt>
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
            <h2 id="privacy" className="text-headline font-semibold">
              It all stays on your Mac.
            </h2>
            <div className="grid max-w-[62ch] gap-4 text-lead">
              <p>
                There’s no Flock server and no account. It reads the logs the
                CLIs already write and keeps its own state, like names, photos,
                drafts, themes and the standup schedule, in{" "}
                <Path>~/Library/Application Support/Flock</Path>. It makes no
                network requests of its own.
              </p>
              <p className="text-muted-foreground">
                Agents you start, Shepherd included, run through the CLI you’re
                signed in to with the permissions you picked, so the only
                traffic is theirs, on your usual quota. Summaries are written
                on the Mac.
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
              <h2 id="install" className="text-headline font-semibold">
                Install
              </h2>
              <p className="mt-4 text-muted-foreground">
                macOS 14 or later on Apple silicon. To start agents from Flock,
                install and sign in to at least one of <Path>claude</Path>,{" "}
                <Path>codex</Path> or <Path>copilot</Path>.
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
                  Open it. Your current sessions show up as DMs within a few
                  seconds.
                </Step>
                <Step>
                  Say hello to Shepherd, or turn it off in Settings, where the
                  standup time is too. The first message you type into a
                  Terminal or iTerm2 session asks macOS for permission once.
                </Step>
              </ol>
              <div className="border-t border-rule pt-6">
                <h3 className="font-semibold">Build it yourself</h3>
                <p className="mt-1 text-muted-foreground">
                  With Xcode 16 or later and Node 22 installed:
                </p>
                <Code label="Build from source">
                  {`git clone ${site.repo}\ncd flock && scripts/bundle.sh`}
                </Code>
                <p className="mt-2 text-muted-foreground">
                  It builds the interface, then puts Flock.app in{" "}
                  <Path>dist/</Path>, signed with your own certificate.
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
          <span className="font-semibold text-foreground">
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
    "Inbox",
    "Needs you, Failed, Working and Finished, in one list across every provider.",
  ],
  [
    "Project channels",
    "Every folder an agent works in gets a channel of its finished results, newest first, with a box to start another agent there.",
  ],
  [
    "Find anything",
    <>
      <Kbd>⌘K</Kbd> searches agent names and your renames, projects, every
      message and the files each agent touched, ranked and highlighted.
    </>,
  ],
  [
    "Show changes",
    "The diff a run left behind, file by file, without leaving the conversation.",
  ],
  [
    "Queued messages",
    "A message sent to a busy agent waits above the composer until it’s free.",
  ],
  ["Stop", "Stops a run Flock started, mid-step."],
  [
    "Notifications",
    "When an agent finishes, fails or needs you, and as a count on the Dock icon.",
  ],
  [
    "Star and mute",
    "Keep the agents you care about on top and the noisy ones quiet.",
  ],
  [
    "Light and dark",
    "Follows macOS, or pick one. Every theme has both.",
  ],
]

function Shot({
  onBand,
  float,
  dark,
  className,
  ...props
}: React.ComponentProps<typeof Image> & {
  onBand?: boolean
  float?: boolean
  /** The dark-mode capture, swapped in by prefers-color-scheme. */
  dark?: string
}) {
  const look = cn(
    "h-auto w-full rounded-xl",
    float ? "shadow-float" : onBand ? "shadow-shot-band" : "shadow-window"
  )
  if (!dark) {
    return <Image quality={85} {...props} className={cn(look, className)} />
  }
  const {
    props: { srcSet: darkSet },
  } = getImageProps({ quality: 85, ...props, src: dark })
  const {
    props: { srcSet: lightSet, ...rest },
  } = getImageProps({ quality: 85, ...props })
  return (
    <picture className={cn("block", className)}>
      <source
        media="(prefers-color-scheme: dark)"
        srcSet={darkSet}
        sizes={props.sizes}
      />
      <source
        media="(prefers-color-scheme: light)"
        srcSet={lightSet}
        sizes={props.sizes}
      />
      {/* eslint-disable-next-line @next/next/no-img-element -- art-directed through getImageProps */}
      <img {...rest} alt={props.alt} className={look} />
    </picture>
  )
}

function Intro({
  id,
  title,
  children,
}: {
  id: string
  title: string
  children: React.ReactNode
}) {
  return (
    <div className="grid gap-6 md:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] md:gap-16">
      <h2 id={id} className="max-w-[18ch] text-headline font-semibold">
        {title}
      </h2>
      <div className="grid max-w-[62ch] gap-4 text-lead">{children}</div>
    </div>
  )
}

function Copy({
  id,
  title,
  children,
}: {
  id: string
  title: string
  children: React.ReactNode
}) {
  return (
    <div className="grid max-w-[62ch] gap-4 text-lead">
      <h2 id={id} className="mb-2 text-headline font-semibold">
        {title}
      </h2>
      {children}
    </div>
  )
}

function Path({
  band,
  children,
}: {
  band?: boolean
  children: React.ReactNode
}) {
  return (
    <code
      className={cn(
        "rounded-sm px-1 py-px font-mono text-[0.86em] break-words",
        band ? "bg-band-hover text-on-band" : "bg-code"
      )}
    >
      {children}
    </code>
  )
}

function Step({ children }: { children: React.ReactNode }) {
  return (
    <li className="relative ps-10 [counter-increment:step] before:absolute before:start-0 before:top-0 before:flex before:size-7 before:items-center before:justify-center before:rounded-full before:bg-surface before:text-[13px] before:font-semibold before:content-[counter(step)]">
      {children}
    </li>
  )
}

function Code({
  label,
  band,
  children,
}: {
  label: string
  band?: boolean
  children: React.ReactNode
}) {
  return (
    <pre
      tabIndex={0}
      aria-label={label}
      className={cn(
        "mt-3 overflow-x-auto overscroll-x-contain rounded-lg px-4 py-3 font-mono text-[13px] leading-relaxed focus-visible:outline-offset-2",
        band
          ? "mt-0 bg-band-hover text-on-band focus-visible:outline-focus-on-band"
          : "bg-code"
      )}
    >
      <code>{children}</code>
    </pre>
  )
}
