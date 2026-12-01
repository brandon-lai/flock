import { memo, useState, type ComponentProps, type ReactNode } from "react"
import ReactMarkdown, { defaultUrlTransform, type Components } from "react-markdown"
import rehypeHighlight from "rehype-highlight"
import rehypeRaw from "rehype-raw"
import rehypeSanitize, { defaultSchema } from "rehype-sanitize"
import remarkGfm from "remark-gfm"
import { Check, Copy, FileText, Info, Lightbulb, OctagonAlert, TriangleAlert } from "lucide-react"
import { Avatar } from "@/components/avatar"
import { act } from "@/lib/bridge"
import { fileName } from "@/lib/format"
import { get, navigate, useStore } from "@/lib/store"
import { cn } from "@/lib/utils"

// Agents write Markdown, and sometimes a little HTML. Flock renders both, but only a safe subset:
// no scripts, styles, iframes or event handlers, whatever the agent sends.
const schema = {
  ...defaultSchema,
  tagNames: [...(defaultSchema.tagNames ?? []), "mark", "abbr", "u"],
  protocols: { ...defaultSchema.protocols, href: [...(defaultSchema.protocols?.href ?? []), "flock"] },
  attributes: {
    ...defaultSchema.attributes,
    code: [...(defaultSchema.attributes?.code ?? []), ["className", /^language-./]],
    abbr: ["title"],
  },
}

const urlTransform = (url: string) => (url.startsWith("flock:") ? url : defaultUrlTransform(url))

type Hast = { type: string; tagName?: string; value?: string; children?: Hast[]; properties?: Record<string, unknown> }

/// GitHub alerts (`> [!NOTE]`) become callouts. Runs after sanitizing, so the data attribute survives.
function rehypeAlerts() {
  const walk = (node: Hast) => {
    for (const child of node.children ?? []) {
      if (child.tagName === "blockquote") {
        const p = child.children?.find((c) => c.tagName === "p")
        const first = p?.children?.[0]
        const m = first?.type === "text" ? /^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*/i.exec(first.value ?? "") : null
        if (m && first) {
          first.value = (first.value ?? "").slice(m[0].length)
          child.properties = { ...child.properties, dataAlert: m[1].toLowerCase() }
        }
      }
      walk(child)
    }
  }
  return (tree: Hast) => walk(tree)
}

const alertIcon: Record<string, ReactNode> = {
  note: <Info />,
  tip: <Lightbulb />,
  important: <Info />,
  warning: <TriangleAlert />,
  caution: <OctagonAlert />,
}

const pathLike = /^(~|\.{0,2})?\/?[\w.@-]+(\/[\w.@-]+)+\.\w{1,8}$|^[\w-]+\.(tsx?|jsx?|swift|go|rs|py|rb|md|mdx|json|ya?ml|toml|css|html|sql|sh|prisma|tf)$/
const sha = /^[0-9a-f]{7,40}$/

// Shorten long names in text, so the chip ends at the ellipsis instead of at a fixed width past it.
const clip = (c: ReactNode) => {
  const s = Array.isArray(c) && c.every((x) => typeof x === "string") ? c.join("") : c
  return typeof s === "string" && s.length > 30 ? `${s.slice(0, 28).trimEnd()}…` : s
}

function AgentLink({ id, children }: { id: string; children: ReactNode }) {
  const t = useStore((s) => s.state?.threads.find((x) => x.id === id))
  return (
    <button
      type="button"
      onClick={() => navigate({ kind: "dm", id })}
      className="press inline-flex max-w-full items-baseline gap-1 rounded-md bg-tint py-px pr-1.5 pl-0.5 align-baseline text-[0.93em] leading-[1.35] font-medium text-on-tint hover:bg-accent-strong"
    >
      {/* The label carries the baseline so the chip sits on the line like a word; the avatar centres itself. */}
      <Avatar provider={t?.provider ?? "flock"} src={t?.avatar} size="xs" state={t?.state} ring="ring-tint" className="self-center" />
      <span className="min-w-0 truncate">{clip(children)}</span>
    </button>
  )
}

function CodeBlock({ children, ...props }: ComponentProps<"pre">) {
  const [copied, setCopied] = useState(false)
  const code = (children as { props?: { className?: string; children?: unknown } } | undefined)?.props
  const lang = /language-([\w+-]+)/.exec(code?.className ?? "")?.[1]
  const text = (node: unknown): string =>
    typeof node === "string" ? node : Array.isArray(node) ? node.map(text).join("") : (node as { props?: { children?: unknown } })?.props ? text((node as { props: { children?: unknown } }).props.children) : ""
  return (
    <div className="group/code relative my-2 overflow-hidden rounded-lg bg-code shadow-ring">
      <div className="flex h-7 items-center justify-between border-b border-border/70 pr-1 pl-3 text-[12px] text-muted-foreground">
        <span className="font-mono">{lang ?? "text"}</span>
        <button
          type="button"
          aria-label={copied ? "Copied" : "Copy code"}
          onClick={() => {
            void act("copy", { text: text(code?.children).replace(/\n$/, "") })
            setCopied(true)
            setTimeout(() => setCopied(false), 1400)
          }}
          className="press grid size-6 place-items-center rounded-md hover:bg-accent-strong hover:text-foreground [&_svg]:size-3.5"
        >
          {copied ? <Check /> : <Copy />}
        </button>
      </div>
      <pre {...props} className="selectable overflow-x-auto px-3 py-2.5 font-mono text-[12.5px] leading-[1.6]">
        {children}
      </pre>
    </div>
  )
}


function numeric(children: ReactNode): boolean {
  const text = typeof children === "string" || typeof children === "number" ? String(children) : Array.isArray(children) && children.every((c) => typeof c === "string" || typeof c === "number") ? children.join("") : ""
  return /^[\s$€£+−-]*[\d.,:%]+[\s\d.,:%a-z×]*$/i.test(text.trim()) && /\d/.test(text)
}

const components: Components = {
  a({ href = "", children }) {
    const agent = /^flock:agent\/(.+)$/.exec(href)
    if (agent) return <AgentLink id={decodeURIComponent(agent[1])}>{children}</AgentLink>
    return (
      <a
        href={href}
        className="text-link underline decoration-link/40 hover:decoration-link"
        onClick={(e) => {
          e.preventDefault()
          if (/^https?:|^mailto:/.test(href)) void act("open", { kind: "url", url: href })
        }}
      >
        {children}
      </a>
    )
  },
  pre: CodeBlock,
  code({ className, children, ...props }) {
    if (className) return <code className={className} {...props}>{children}</code>
    const text = String(children)
    if (pathLike.test(text)) {
      return (
        <button
          type="button"
          title={`Open ${text}`}
          className="press inline-flex translate-y-px items-center gap-1 rounded-md bg-code px-1 py-px align-baseline font-mono text-[0.86em] shadow-ring hover:shadow-ring-hover"
          onClick={() => {
            const cwd = currentCwd()
            if (cwd) void act("open", { kind: "path", path: text.startsWith("/") || text.startsWith("~") ? text : `${cwd}/${text}` })
          }}
        >
          <FileText className="size-3 shrink-0 opacity-60" />
          <code>{text.includes("/") ? <><span className="text-muted-foreground">{text.slice(0, text.lastIndexOf("/") + 1)}</span>{fileName(text)}</> : text}</code>
        </button>
      )
    }
    return <code className={cn("rounded-md bg-code px-1 py-px font-mono text-[0.86em] shadow-ring", sha.test(text) && "text-muted-foreground")}>{children}</code>
  },
  blockquote({ children, ...props }) {
    const kind = (props as { "data-alert"?: string })["data-alert"]
    if (!kind) return <blockquote className="my-2 border-l-2 border-border pl-3 text-muted-foreground">{children}</blockquote>
    return (
      <div
        role="note"
        className={cn(
          "my-2 flex gap-2.5 rounded-lg px-3 py-2 [&>div>p]:my-0 [&_svg]:mt-[3px] [&_svg]:size-4 [&_svg]:shrink-0",
          kind === "warning" ? "bg-warning-tint text-on-warning-tint" : kind === "caution" ? "bg-destructive-tint text-foreground [&_svg]:text-destructive" : "bg-tint text-foreground [&_svg]:text-on-tint",
        )}
      >
        {alertIcon[kind]}
        <div className="min-w-0 flex-1">{children}</div>
      </div>
    )
  },
  table({ children }) {
    return (
      <div className="my-2 overflow-x-auto rounded-lg shadow-ring">
        <table className="w-full border-collapse text-[0.93em]">{children}</table>
      </div>
    )
  },
  th: ({ children, style }) => <th style={style} className="border-b border-border bg-muted px-3 py-1.5 text-left font-semibold">{children}</th>,
  // Tabular figures only where the cell is a number: Inter's tnum also widens hyphens, so "atlas-web" would spread out.
  td: ({ children, style }) => (
    <td style={style} className={cn("border-b border-border px-3 py-1.5 align-top [tr:last-child>&]:border-b-0", numeric(children) && "tabular-nums")}>
      {children}
    </td>
  ),
  input: ({ checked }) => <input type="checkbox" checked={checked} readOnly className="mr-1.5 translate-y-[2px]" />,
  details: ({ children }) => <details className="group/details my-2 rounded-lg px-3 py-1.5 shadow-ring">{children}</details>,
  summary: ({ children }) => <summary className="cursor-default font-medium marker:text-muted-foreground">{children}</summary>,
  img: ({ src, alt }) => <img src={typeof src === "string" ? src : undefined} alt={alt ?? ""} className="my-2 max-h-80 rounded-lg outline outline-1 -outline-offset-1 outline-black/10 dark:outline-white/10" />,
  hr: () => <hr className="my-3 border-border" />,
}

function currentCwd() {
  const s = get()
  const r = s.route
  const id = r.kind === "dm" ? r.id : r.kind === "boss" ? s.state?.boss.threadId : undefined
  return s.state?.threads.find((t) => t.id === id)?.cwd
}

export const Markdown = memo(function Markdown({ text, className }: { text: string; className?: string }) {
  return (
    <div className={cn("md selectable", className)}>
      <ReactMarkdown
        remarkPlugins={[remarkGfm]}
        rehypePlugins={[rehypeRaw, [rehypeSanitize, schema], rehypeAlerts, [rehypeHighlight, { detect: false, ignoreMissing: true }]]}
        urlTransform={urlTransform}
        components={components}
      >
        {text}
      </ReactMarkdown>
    </div>
  )
})
