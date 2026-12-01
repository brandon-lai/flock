// Sample workspace for the landing page's live window. Every string here is the kind of thing the
// Mac app shows; none of it is a claim about Flock itself.

export type Provider = "claude" | "codex" | "copilot"
export type PostKind = "finished" | "question" | "failed"

export const providerName: Record<Provider, string> = {
  claude: "Claude Code",
  codex: "Codex",
  copilot: "Copilot",
}

// The command Flock's "Open in Terminal" runs, per provider (FlockCore AgentThread.resumeCommand).
export function resumeCommand(p: Provider, id: string) {
  if (p === "claude") return `claude --resume ${id}`
  if (p === "codex") return `codex resume ${id}`
  return `copilot --resume=${id}`
}

export type DiffLine = { kind: "add" | "del" | "ctx" | "hunk"; text: string }
export type ChangedFile = {
  path: string
  added: number
  removed: number
  diff?: DiffLine[]
}

export type Reply = { from: "you" | "agent"; text: string; at: string }

export type Post = {
  id: string
  provider: Provider
  project: string
  at: string
  kind: PostKind
  headline: string
  summary: string
  task: string
  asked: string
  files: ChangedFile[]
  commands: number
  minutes: number
  branch?: string
  cwd: string
  sessionId: string
  replies: Reply[]
}

const rateLimitDiff: DiffLine[] = [
  {
    kind: "hunk",
    text: "@@ -12,7 +12,11 @@ export function buildServer(config: Config) {",
  },
  { kind: "ctx", text: "  const app = fastify({ logger: config.logger })" },
  { kind: "ctx", text: "  app.register(auth)" },
  { kind: "del", text: "  app.register(routes)" },
  { kind: "add", text: "  app.register(rateLimit, {" },
  { kind: "add", text: "    redis: config.redis," },
  { kind: "add", text: '    exempt: ["/healthz"],' },
  { kind: "add", text: "  })" },
  { kind: "add", text: "  app.register(routes)" },
  { kind: "ctx", text: "  return app" },
  { kind: "ctx", text: "}" },
]

const keychainDiff: DiffLine[] = [
  { kind: "hunk", text: "@@ -31,6 +31,10 @@ final class SessionStore {" },
  { kind: "ctx", text: "    func restore() async throws -> Session? {" },
  {
    kind: "add",
    text: "        // The keychain item is unavailable until first unlock.",
  },
  {
    kind: "add",
    text: "        if !UIApplication.shared.isProtectedDataAvailable {",
  },
  { kind: "add", text: "            await protectedDataBecameAvailable()" },
  { kind: "add", text: "        }" },
  { kind: "ctx", text: "        let data = try keychain.read(Self.account)" },
  {
    kind: "ctx",
    text: "        return try decoder.decode(Session.self, from: data)",
  },
]

const gridDiff: DiffLine[] = [
  { kind: "hunk", text: "@@ -1,9 +1,7 @@" },
  { kind: "del", text: '"use client"' },
  { kind: "del", text: "" },
  { kind: "ctx", text: 'import { getProducts } from "@/lib/catalog"' },
  { kind: "ctx", text: 'import { ProductCard } from "./product-card"' },
  { kind: "ctx", text: "" },
  { kind: "del", text: "export function ProductGrid({ filters }: Props) {" },
  { kind: "del", text: "  const { data } = useProducts(filters)" },
  {
    kind: "add",
    text: "export async function ProductGrid({ filters }: Props) {",
  },
  { kind: "add", text: "  const data = await getProducts(filters)" },
]

const terraformDiff: DiffLine[] = [
  { kind: "hunk", text: "@@ -3,11 +3,11 @@ terraform {" },
  { kind: "ctx", text: "    aws = {" },
  { kind: "ctx", text: '      source  = "hashicorp/aws"' },
  { kind: "del", text: '      version = "~> 5.82"' },
  { kind: "add", text: '      version = "~> 6.4"' },
  { kind: "ctx", text: "    }" },
  { kind: "ctx", text: "    random = {" },
  { kind: "del", text: '      version = "~> 3.6"' },
  { kind: "add", text: '      version = "~> 3.7"' },
]

export const reviewPosts: Post[] = [
  {
    id: "keychain",
    provider: "codex",
    project: "ledger-ios",
    at: "Yesterday at 18:42",
    kind: "finished",
    headline: "Fixed the launch crash.",
    summary:
      "The app read the keychain before the phone had been unlocked. It now waits until protected data is available before restoring the session.",
    task: "Crash on launch when the keychain is locked",
    asked:
      "The app crashes on launch if the phone is locked. Find out why and fix it.",
    files: [
      {
        path: "Ledger/Session/SessionStore.swift",
        added: 4,
        removed: 0,
        diff: keychainDiff,
      },
      { path: "Ledger/App/LedgerApp.swift", added: 4, removed: 2 },
      { path: "Ledger/Session/ProtectedData.swift", added: 22, removed: 0 },
      { path: "LedgerTests/LockedLaunchTests.swift", added: 41, removed: 0 },
      { path: "Ledger.xcodeproj/project.pbxproj", added: 8, removed: 0 },
    ],
    commands: 1,
    minutes: 38,
    branch: "fix/keychain-launch",
    cwd: "~/code/ledger-ios",
    sessionId: "019b2e41-7c0d-7f62-a1d8-5b9c3e0f42aa",
    replies: [
      {
        from: "you",
        text: "Can you add a test that launches with the phone locked?",
        at: "18:51",
      },
      {
        from: "agent",
        text: "Added LockedLaunchTests. It locks the simulator, launches the app, and passes.",
        at: "19:06",
      },
    ],
  },
  {
    id: "ratelimit",
    provider: "claude",
    project: "atlas-api",
    at: "02:22",
    kind: "finished",
    headline: "Rate limiting is in.",
    summary:
      "Every request with an API key now goes through a token bucket in Redis, so the limit holds across all three replicas instead of letting each key through three times.",
    task: "Add rate limiting to the public API",
    asked:
      "The public API has no rate limiting. Add per-key limits (60 a minute by default, configurable per plan), return 429 with Retry-After, and keep the health check exempt. Tests too.",
    files: [
      { path: "src/server.ts", added: 5, removed: 1, diff: rateLimitDiff },
      { path: "src/middleware/rate-limit.ts", added: 64, removed: 0 },
      { path: "src/config/plans.ts", added: 12, removed: 2 },
      { path: "test/rate-limit.test.ts", added: 88, removed: 0 },
    ],
    commands: 3,
    minutes: 53,
    branch: "feat/rate-limits",
    cwd: "~/code/atlas-api",
    sessionId: "6f1c2a9e-3b7d-4e10-9a55-c2d8f0e7b311",
    replies: [],
  },
  {
    id: "grid",
    provider: "copilot",
    project: "storefront",
    at: "02:46",
    kind: "question",
    headline: "Should filter state live in the URL or in a cookie?",
    summary:
      "ProductGrid and ProductCard are server components now, and the first page of products renders on the server. URL params give shareable links and a working back button; a cookie keeps URLs clean, but filters stick between visits.",
    task: "Move the product grid to server components",
    asked:
      "Move the product grid on /shop to React Server Components. Keep the filters working.",
    files: [
      {
        path: "app/shop/product-grid.tsx",
        added: 2,
        removed: 4,
        diff: gridDiff,
      },
      { path: "app/shop/product-card.tsx", added: 3, removed: 9 },
      { path: "app/shop/page.tsx", added: 11, removed: 6 },
    ],
    commands: 1,
    minutes: 52,
    branch: "rsc-product-grid",
    cwd: "~/code/storefront",
    sessionId: "b81d03f5-2e6a-4c9b-8f47-1a0e95c6d2b4",
    replies: [],
  },
]

// The post that arrives while the page is open: the page's one authored moment.
export const arrivingPost: Post = {
  id: "terraform",
  provider: "codex",
  project: "infra",
  at: "03:05",
  kind: "finished",
  headline: "The Terraform plan is clean.",
  summary:
    "Bumped the AWS provider to 6.4 and the random provider to 3.7. The plan shows no changes to existing resources.",
  task: "Bump Terraform providers and plan",
  asked:
    "Bump our Terraform providers to the latest majors and run a plan. Don't apply.",
  files: [
    { path: "versions.tf", added: 4, removed: 4, diff: terraformDiff },
    { path: ".terraform.lock.hcl", added: 38, removed: 38 },
  ],
  commands: 4,
  minutes: 21,
  branch: "chore/tf-providers",
  cwd: "~/code/infra",
  sessionId: "019b2f07-44a1-7d3e-b0c2-9e61f8a5d7c0",
  replies: [],
}

export type DmRow = {
  provider: Provider
  title: string
  state: "working" | "idle" | "needs-you"
  unread?: boolean
}

export const dms: DmRow[] = [
  {
    provider: "codex",
    title: "Fix the flaky checkout webhook test",
    state: "working",
    unread: true,
  },
  {
    provider: "codex",
    title: "Bump Terraform providers and plan",
    state: "working",
  },
  {
    provider: "copilot",
    title: "Move the product grid to server components",
    state: "needs-you",
    unread: true,
  },
  {
    provider: "claude",
    title: "Add rate limiting to the public API",
    state: "idle",
    unread: true,
  },
  {
    provider: "codex",
    title: "Crash on launch when the keychain is locked",
    state: "idle",
  },
  { provider: "claude", title: "Dark theme for checkout", state: "idle" },
  {
    provider: "copilot",
    title: "Fix broken links in the guides",
    state: "idle",
  },
]

export type ChannelRow = { name: string; working?: boolean; unread?: boolean }

export const channels: ChannelRow[] = [
  { name: "review" },
  { name: "standup" },
  { name: "atlas-api", working: true, unread: true },
  { name: "docs" },
  { name: "infra", working: true },
  { name: "ledger-ios", unread: true },
  { name: "storefront", unread: true },
]

export type StandupEntry = {
  provider: Provider
  task: string
  project: string
  done?: string
  files?: number
  now?: string
  question?: string
}

export const standup: {
  at: string
  headline: string
  since: string
  entries: StandupEntry[]
} = {
  at: "09:30",
  headline: "3 agents finished work, 2 still working, 1 needs you.",
  since: "Since yesterday at 09:30",
  entries: [
    {
      provider: "claude",
      task: "Add rate limiting to the public API",
      project: "atlas-api",
      done: "Rate limiting is in.",
      files: 4,
    },
    {
      provider: "codex",
      task: "Crash on launch when the keychain is locked",
      project: "ledger-ios",
      done: "Fixed the launch crash.",
      files: 5,
    },
    {
      provider: "copilot",
      task: "Move the product grid to server components",
      project: "storefront",
      done: "ProductGrid and ProductCard are server components now.",
      files: 3,
      question: "Should filter state live in the URL or in a cookie?",
    },
    {
      provider: "codex",
      task: "Fix the flaky checkout webhook test",
      project: "atlas-api",
      now: "running go test -run TestCheckoutWebhook -count=50",
    },
    {
      provider: "codex",
      task: "Bump Terraform providers and plan",
      project: "infra",
      now: "running terraform plan -out=tfplan",
    },
  ],
}
