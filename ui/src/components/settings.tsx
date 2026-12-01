import { useEffect, useMemo, useState, type ReactNode } from "react"
import { ArrowDown, ArrowUp, Check, Copy, FolderOpen, ImagePlus, RotateCcw, Trash2 } from "lucide-react"
import { Avatar, MeAvatar } from "@/components/avatar"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Slider } from "@/components/ui/slider"
import { Switch } from "@/components/ui/switch"
import { clearPhoto, copy, postStandup, setPhoto, unhide } from "@/lib/actions"
import { act, call, native } from "@/lib/bridge"
import { dragRegion } from "@/lib/chrome"
import { providerName, tildePath } from "@/lib/format"
import { allThemes, currentTheme, layouts, navigate, openDialog, savePrefs, useStore, type GroupBy, type SectionId, type SortBy, type UiPrefs } from "@/lib/store"
import { derive, isColor, parseSlack, presets, toHex, toSlack, type ThemeDef } from "@/lib/theme"
import type { Autonomy, Boss, Provider, Settings } from "@/lib/types"
import { cn } from "@/lib/utils"

const tabs = [
  { id: "appearance", name: "Appearance" },
  { id: "layout", name: "Layout" },
  { id: "sidebar", name: "Sidebar" },
  { id: "shepherd", name: "Shepherd" },
  { id: "standup", name: "Standup" },
  { id: "agents", name: "Agents" },
  { id: "notifications", name: "Notifications" },
  { id: "profile", name: "Profile" },
  { id: "advanced", name: "Advanced" },
] as const

export function SettingsView({ tab }: { tab?: string }) {
  const bossName = useStore((s) => s.state?.boss.name ?? "Shepherd")
  const current = tabs.find((t) => t.id === tab)?.id ?? "appearance"
  return (
    <div className="flex h-full min-w-0 flex-col">
      <header {...dragRegion()} className="drag-region flex h-(--head) shrink-0 items-center border-b border-border head-x">
        <h1 className="text-[14px] font-semibold">Settings</h1>
      </header>
      <div className="flex min-h-0 flex-1">
        <nav aria-label="Settings sections" className="flex w-[180px] shrink-0 flex-col gap-px overflow-y-auto border-r border-border p-2">
          {tabs.map((t) => (
            <button
              key={t.id}
              type="button"
              aria-current={current === t.id ? "page" : undefined}
              onClick={() => navigate({ kind: "settings", tab: t.id }, { replace: true })}
              className={cn(
                "flex h-8 items-center rounded-md px-2.5 text-left text-muted-foreground transition-[background-color,color] duration-150 ease-out hover:bg-accent hover:text-foreground",
                current === t.id && "bg-accent-strong font-medium text-foreground",
              )}
            >
              {t.id === "shepherd" ? bossName : t.name}
            </button>
          ))}
        </nav>
        <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain">
          <div className="mx-auto flex max-w-[680px] flex-col gap-8 px-8 py-6">
            {current === "appearance" && <AppearancePane />}
            {current === "layout" && <LayoutPane />}
            {current === "sidebar" && <SidebarPane />}
            {current === "shepherd" && <ShepherdPane />}
            {current === "standup" && <StandupPane />}
            {current === "agents" && <AgentsPane />}
            {current === "notifications" && <NotificationsPane />}
            {current === "profile" && <ProfilePane />}
            {current === "advanced" && <AdvancedPane />}
          </div>
        </div>
      </div>
    </div>
  )
}

// MARK: Building blocks

function Section({ title, note, children }: { title: string; note?: ReactNode; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-3" aria-label={title}>
      <div>
        <h2 className="text-[14px] font-semibold">{title}</h2>
        {note && <p className="mt-0.5 text-pretty text-muted-foreground">{note}</p>}
      </div>
      {children}
    </section>
  )
}

function Rows({ children }: { children: ReactNode }) {
  return <div className="flex flex-col divide-y divide-border rounded-lg bg-card shadow-ring">{children}</div>
}

function Row({ label, note, children, htmlFor }: { label: string; note?: ReactNode; children: ReactNode; htmlFor?: string }) {
  return (
    <div className="flex min-h-12 items-center gap-4 px-3.5 py-2.5">
      <div className="min-w-0 flex-1">
        <label htmlFor={htmlFor} className="block font-medium">
          {label}
        </label>
        {note && <p className="text-pretty text-[12.5px] text-muted-foreground">{note}</p>}
      </div>
      <div className="flex shrink-0 items-center gap-2">{children}</div>
    </div>
  )
}

function Toggle({ label, note, checked, onChange }: { label: string; note?: ReactNode; checked: boolean; onChange: (v: boolean) => void }) {
  const id = `sw-${label.replace(/\W+/g, "-").toLowerCase()}`
  return (
    <Row label={label} note={note} htmlFor={id}>
      <Switch id={id} checked={checked} onCheckedChange={(v) => onChange(!!v)} />
    </Row>
  )
}

export function Segmented<T extends string>({ value, options, onChange, label }: { value: T; options: { id: T; name: string }[]; onChange: (v: T) => void; label: string }) {
  return (
    <div role="radiogroup" aria-label={label} className="inline-flex gap-0.5 rounded-lg bg-muted p-0.5">
      {options.map((o) => (
        <button
          key={o.id}
          type="button"
          role="radio"
          aria-checked={value === o.id}
          onClick={() => onChange(o.id)}
          className={cn(
            "press h-7 rounded-md px-2.5 text-[12.5px] font-medium text-muted-foreground hover:text-foreground",
            value === o.id && "bg-background text-foreground shadow-ring",
          )}
        >
          {o.name}
        </button>
      ))}
    </div>
  )
}

function Choice<T extends string>({ value, options, onChange, label }: { value: T; options: { id: T; name: string }[]; onChange: (v: T) => void; label: string }) {
  return (
    <Select value={value} onValueChange={(v) => v && onChange(v as T)} items={options.map((o) => ({ value: o.id, label: o.name }))}>
      <SelectTrigger size="sm" aria-label={label} className="min-w-36">
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        {options.map((o) => (
          <SelectItem key={o.id} value={o.id}>
            {o.name}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  )
}

const patchSettings = (patch: Partial<Settings>) => act("settings", { patch })
const patchBoss = (patch: Partial<Boss>) => act("boss", { patch })

// MARK: Appearance

function ThemeTile({ t, selected, onClick, mode, style }: { t: ThemeDef; selected: boolean; onClick: () => void; mode: "light" | "dark"; style: UiPrefs["sidebarStyle"] }) {
  const d = useMemo(() => derive(t, mode, style), [t, mode, style])
  const v = d.vars
  return (
    <button
      type="button"
      role="radio"
      aria-checked={selected}
      onClick={onClick}
      className={cn(
        "press group/tile flex flex-col gap-2 rounded-xl p-1.5 text-left shadow-ring hover:shadow-ring-hover",
        selected && "ring-2 ring-primary",
      )}
    >
      <span className="flex h-16 overflow-hidden rounded-lg outline outline-1 -outline-offset-1 outline-black/10 dark:outline-white/10" style={{ background: v.frame }} aria-hidden>
        <span className="flex w-[38%] flex-col gap-1 p-1.5" style={{ background: v.sidebar }}>
          <span className="h-1.5 w-3/4 rounded-full opacity-60" style={{ background: v["sidebar-foreground"] }} />
          <span className="h-2.5 rounded-sm" style={{ background: v["sidebar-selected"] }} />
          <span className="h-1.5 w-2/3 rounded-full opacity-40" style={{ background: v["sidebar-foreground"] }} />
          <span className="h-1.5 w-1/2 rounded-full opacity-40" style={{ background: v["sidebar-foreground"] }} />
        </span>
        <span className="m-1 ml-0 flex flex-1 flex-col justify-end gap-1 rounded-md p-1.5" style={{ background: v.background }}>
          <span className="h-1.5 w-4/5 rounded-full opacity-25" style={{ background: v.foreground }} />
          <span className="flex items-center gap-1">
            <span className="h-1.5 flex-1 rounded-full opacity-25" style={{ background: v.foreground }} />
            <span className="size-2.5 rounded-sm" style={{ background: v.primary }} />
          </span>
        </span>
      </span>
      <span className="flex items-center gap-1.5 px-1 pb-0.5 text-[12.5px] font-medium">
        <span className="truncate">{t.name}</span>
        {selected && <Check className="ml-auto size-3.5 text-primary" />}
      </span>
    </button>
  )
}

function AppearancePane() {
  const prefs = useStore((s) => s.prefs)
  const dark = useMediaDark()
  const mode = prefs.appearance === "system" ? (dark ? "dark" : "light") : prefs.appearance
  const themes = allThemes(prefs)
  const custom = prefs.themes
  const cur = currentTheme(prefs)
  const [slack, setSlack] = useState("")
  const [slackError, setSlackError] = useState("")

  const importSlack = () => {
    const parsed = parseSlack(slack)
    if (!parsed?.sidebar || !parsed.accent) {
      setSlackError("That doesn’t look like a Slack theme. It should be 4 or 8 colours separated by commas, like #3F0E40,#350D36,#1164A3,#FFFFFF.")
      return
    }
    const id = `custom-${Date.now().toString(36)}`
    const t: ThemeDef = { ...parsed, id, name: `Imported ${custom.length + 1}`, sidebar: parsed.sidebar, accent: parsed.accent }
    savePrefs({ themes: [...custom, t], theme: id })
    setSlack("")
    setSlackError("")
  }

  return (
    <>
      <Section title="Appearance">
        <Rows>
          <Row label="Mode" note="System follows macOS.">
            <Segmented
              label="Mode"
              value={prefs.appearance}
              onChange={(v) => savePrefs({ appearance: v })}
              options={[
                { id: "system", name: "System" },
                { id: "light", name: "Light" },
                { id: "dark", name: "Dark" },
              ]}
            />
          </Row>
          <Row label="Sidebar" note="Coloured uses the theme’s sidebar colour; neutral keeps it quiet and lets the accent carry the theme.">
            <Segmented
              label="Sidebar colour"
              value={prefs.sidebarStyle}
              onChange={(v) => savePrefs({ sidebarStyle: v })}
              options={[
                { id: "colored", name: "Coloured" },
                { id: "neutral", name: "Neutral" },
              ]}
            />
          </Row>
        </Rows>
      </Section>

      <Section title="Theme" note="Every theme is checked so text stays readable in light and dark.">
        <div role="radiogroup" aria-label="Theme" className="grid grid-cols-[repeat(auto-fill,minmax(140px,1fr))] gap-2.5">
          {themes.map((t) => (
            <ThemeTile key={t.id} t={t} selected={t.id === cur.id} mode={mode} style={prefs.sidebarStyle} onClick={() => savePrefs({ theme: t.id })} />
          ))}
        </div>
      </Section>

      <ThemeEditor key={cur.id} base={cur} />

      <Section title="Slack themes" note="Paste a theme someone shared from Slack, or copy yours to share.">
        <div className="flex gap-2">
          <Input
            aria-label="Slack theme colours"
            value={slack}
            onChange={(e) => {
              setSlack(e.target.value)
              setSlackError("")
            }}
            placeholder="#3F0E40,#350D36,#1164A3,#FFFFFF,#350D36,#FFFFFF,#2BAC76,#CD2553"
            className="font-mono text-[12px]"
            aria-invalid={!!slackError}
          />
          <Button variant="secondary" disabled={!slack.trim()} onClick={importSlack}>
            Import
          </Button>
          <Button variant="ghost" onClick={() => void copy(toSlack(cur), "Theme copied in Slack’s format")}>
            <Copy />
            Copy mine
          </Button>
        </div>
        {slackError && <p className="text-[12.5px] text-destructive">{slackError}</p>}
      </Section>
    </>
  )
}

function ThemeEditor({ base }: { base: ThemeDef }) {
  const prefs = useStore((s) => s.prefs)
  const mine = prefs.themes.some((t) => t.id === base.id)
  const [name, setName] = useState(mine ? base.name : `My ${base.name}`)
  const [sidebar, setSidebar] = useState(base.sidebar)
  const [accent, setAccent] = useState(base.accent)
  const [presence, setPresence] = useState(base.presence ?? "")
  const [badge, setBadge] = useState(base.badge ?? "")

  const draft = (): ThemeDef => ({
    ...base,
    id: mine ? base.id : `custom-${Date.now().toString(36)}`,
    name: name.trim() || "My theme",
    sidebar,
    accent,
    presence: presence && isColor(presence) ? presence : undefined,
    badge: badge && isColor(badge) ? badge : undefined,
  })
  const valid = isColor(sidebar) && isColor(accent)
  // What the optional colours resolve to when left blank, so their swatches show the real default.
  const resolvedMode = document.documentElement.dataset.theme === "dark" ? "dark" : "light"
  const fallback = useMemo(() => {
    if (!valid) return { presence: undefined, badge: undefined }
    const v = derive({ ...draft(), presence: undefined, badge: undefined }, resolvedMode, prefs.sidebarStyle).vars
    return { presence: toHex(v.presence), badge: toHex(v.badge) }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sidebar, accent, valid, resolvedMode, prefs.sidebarStyle])
  const save = () => {
    const t = draft()
    savePrefs({ themes: [...prefs.themes.filter((x) => x.id !== t.id), t], theme: t.id })
  }

  return (
    <Section title={mine ? `Edit ${base.name}` : "Make your own"} note={mine ? "Changes apply when you save." : `Starts from ${base.name}. Flock works out every other shade from these.`}>
      <Rows>
        <Row label="Name" htmlFor="theme-name">
          <Input id="theme-name" value={name} onChange={(e) => setName(e.target.value)} className="h-8 w-48" />
        </Row>
        <ColorRow label="Sidebar" value={sidebar} onChange={setSidebar} />
        <ColorRow label="Accent" note="Buttons, links and focus." value={accent} onChange={setAccent} />
        <ColorRow label="Working dot" note="Optional." value={presence} onChange={setPresence} placeholder="Theme default" fallback={fallback.presence} />
        <ColorRow label="Badge" note="Optional." value={badge} onChange={setBadge} placeholder="Theme default" fallback={fallback.badge} />
      </Rows>
      <div className="flex gap-2">
        <Button onClick={save} disabled={!valid}>
          {mine ? "Save theme" : "Save as new theme"}
        </Button>
        {mine && (
          <Button
            variant="ghost"
            className="text-destructive hover:text-destructive"
            onClick={() => savePrefs({ themes: prefs.themes.filter((t) => t.id !== base.id), theme: presets[0].id })}
          >
            <Trash2 />
            Delete
          </Button>
        )}
      </div>
    </Section>
  )
}

function ColorRow({ label, note, value, onChange, placeholder, fallback }: { label: string; note?: string; value: string; onChange: (v: string) => void; placeholder?: string; fallback?: string }) {
  const id = `color-${label.replace(/\W+/g, "-").toLowerCase()}`
  const ok = !value || isColor(value)
  return (
    <Row label={label} note={note} htmlFor={id}>
      <span className="relative size-8 overflow-hidden rounded-md shadow-ring">
        <input
          type="color"
          aria-label={`${label} colour picker`}
          value={value && isColor(value) ? toHex(value) ?? fallback ?? "#808080" : fallback ?? "#808080"}
          onChange={(e) => onChange(e.target.value)}
          className="absolute -inset-2 size-12 cursor-default border-0 bg-transparent p-0"
        />
      </span>
      <Input id={id} value={value} onChange={(e) => onChange(e.target.value.trim())} placeholder={placeholder} aria-invalid={!ok} className="h-8 w-32 font-mono text-[12px] placeholder:font-sans" />
    </Row>
  )
}

function useMediaDark() {
  const [dark, setDark] = useState(() => window.matchMedia("(prefers-color-scheme: dark)").matches)
  useEffect(() => {
    const m = window.matchMedia("(prefers-color-scheme: dark)")
    const fn = () => setDark(m.matches)
    m.addEventListener("change", fn)
    return () => m.removeEventListener("change", fn)
  }, [])
  return dark
}

// MARK: Layout

function LayoutPane() {
  const prefs = useStore((s) => s.prefs)
  return (
    <>
      <Section title="Layouts" note="Starting points for the whole window. Pick one, then adjust anything below.">
        <div role="radiogroup" aria-label="Layout" className="grid grid-cols-2 gap-2.5">
          {layouts.map((l) => (
            <button
              key={l.id}
              type="button"
              role="radio"
              aria-checked={prefs.layout === l.id}
              onClick={() => savePrefs({ ...l.prefs, layout: l.id })}
              className={cn(
                "press flex flex-col gap-1 rounded-xl px-3.5 py-3 text-left shadow-ring hover:shadow-ring-hover",
                prefs.layout === l.id && "ring-2 ring-primary",
              )}
            >
              <LayoutGlyph id={l.id} />
              <span className="mt-1.5 flex items-center gap-1.5 font-semibold">
                {l.name}
                {prefs.layout === l.id && <Check className="ml-auto size-3.5 text-primary" />}
              </span>
              <span className="text-pretty text-[12.5px] text-muted-foreground">{l.note}</span>
            </button>
          ))}
        </div>
      </Section>

      <Section title="Window">
        <Rows>
          <Row label="Density" note="Row height in the sidebar.">
            <Segmented
              label="Density"
              value={prefs.density}
              onChange={(v) => savePrefs({ density: v })}
              options={[
                { id: "compact", name: "Compact" },
                { id: "comfortable", name: "Comfortable" },
                { id: "roomy", name: "Roomy" },
              ]}
            />
          </Row>
          <Row label="Message size" note={`${prefs.messageSize}px`}>
            <Slider
              aria-label="Message size"
              className="w-40"
              min={12}
              max={18}
              step={1}
              value={[prefs.messageSize]}
              onValueChange={(v) => savePrefs({ messageSize: Array.isArray(v) ? v[0] : (v as number) })}
            />
          </Row>
          <Toggle label="Floating panel" note="Inset the conversation on a frame, like Linear. Off runs it edge to edge." checked={prefs.inset} onChange={(v) => savePrefs({ inset: v })} />
          <Row label="Agent work" note="How the steps between your message and the answer show.">
            <Segmented
              label="Agent work"
              value={prefs.work}
              onChange={(v) => savePrefs({ work: v })}
              options={[
                { id: "summary", name: "One line" },
                { id: "expanded", name: "Every step" },
              ]}
            />
          </Row>
          <Row label="Send with">
            <Segmented
              label="Send with"
              value={prefs.sendWith}
              onChange={(v) => savePrefs({ sendWith: v })}
              options={[
                { id: "enter", name: "Enter" },
                { id: "cmdEnter", name: "⌘ Enter" },
              ]}
            />
          </Row>
        </Rows>
      </Section>
    </>
  )
}

function LayoutGlyph({ id }: { id: string }) {
  const bar = "rounded-[2px] bg-current"
  return (
    <span className="flex h-12 w-20 gap-1 rounded-md bg-muted p-1 text-subtle-foreground" aria-hidden>
      {id !== "focus" && <span className={cn("w-4 opacity-70", bar, id === "linear" && "opacity-30")} />}
      <span className={cn("flex-1 opacity-30", bar)} />
      {id === "control" && <span className={cn("w-5 opacity-50", bar)} />}
    </span>
  )
}

// MARK: Sidebar

const sectionName: Record<SectionId, string> = { starred: "Starred", channels: "Channels", dms: "Direct messages" }

function SidebarPane() {
  const prefs = useStore((s) => s.prefs)
  const state = useStore((s) => s.state)
  const hidden = [
    ...(state?.channels ?? []).filter((c) => c.hidden).map((c) => ({ key: c.key, name: `#${c.name}`, icon: <Avatar provider="flock" src={c.avatar} size="sm" /> })),
    ...(state?.threads ?? []).filter((t) => t.hidden).map((t) => ({ key: t.id, name: t.name, icon: <Avatar provider={t.provider} src={t.avatar} size="sm" /> })),
  ]
  const move = (i: number, d: -1 | 1) => {
    const s = [...prefs.sections]
    const j = i + d
    if (j < 0 || j >= s.length) return
    ;[s[i], s[j]] = [s[j], s[i]]
    savePrefs({ sections: s })
  }
  return (
    <>
      <Section title="Direct messages">
        <Rows>
          <Row label="Group by">
            <Choice<GroupBy>
              label="Group by"
              value={prefs.groupBy}
              onChange={(v) => savePrefs({ groupBy: v })}
              options={[
                { id: "none", name: "Nothing" },
                { id: "project", name: "Project" },
                { id: "provider", name: "Agent type" },
                { id: "state", name: "Status" },
              ]}
            />
          </Row>
          <Row label="Sort by">
            <Choice<SortBy>
              label="Sort by"
              value={prefs.sortBy}
              onChange={(v) => savePrefs({ sortBy: v })}
              options={[
                { id: "attention", name: "Needs attention" },
                { id: "recent", name: "Most recent" },
                { id: "name", name: "Name" },
              ]}
            />
          </Row>
          <Toggle label="Show previews" note="A second line under each agent with what it’s doing or asking." checked={prefs.previews} onChange={(v) => savePrefs({ previews: v })} />
        </Rows>
      </Section>
      <Section title="Section order">
        <Rows>
          {prefs.sections.map((s, i) => (
            <Row key={s} label={sectionName[s]}>
              <Button variant="ghost" size="icon-sm" aria-label={`Move ${sectionName[s]} up`} disabled={i === 0} onClick={() => move(i, -1)}>
                <ArrowUp />
              </Button>
              <Button variant="ghost" size="icon-sm" aria-label={`Move ${sectionName[s]} down`} disabled={i === prefs.sections.length - 1} onClick={() => move(i, 1)}>
                <ArrowDown />
              </Button>
            </Row>
          ))}
        </Rows>
      </Section>
      <Section title="Hidden" note="Hidden agents and channels keep running and still show up in search. Right-click anything in the sidebar to hide it.">
        {hidden.length ? (
          <Rows>
            {hidden.map((h) => (
              <div key={h.key} className="flex h-11 items-center gap-2.5 px-3.5">
                {h.icon}
                <span className="min-w-0 flex-1 truncate">{h.name}</span>
                <Button size="xs" variant="secondary" onClick={() => void unhide(h.key)}>
                  Show
                </Button>
              </div>
            ))}
          </Rows>
        ) : (
          <p className="text-muted-foreground">Nothing hidden.</p>
        )}
      </Section>
    </>
  )
}

// MARK: Shepherd

function ShepherdPane() {
  const boss = useStore((s) => s.state?.boss)
  const installed = useStore((s) => s.state?.installed ?? [])
  const home = useStore((s) => s.state?.paths.home ?? "")
  const [name, setName] = useState(boss?.name ?? "")
  const [model, setModel] = useState(boss?.model ?? "")
  const [confirm, setConfirm] = useState(false)
  if (!boss) return null
  return (
    <>
      <Section
        title={boss.name}
        note="A manager agent you can talk to. It watches the others, starts new ones when work needs splitting up, restarts what fails for a fixable reason, and suggests better ways of working."
      >
        <Rows>
          <Toggle label="On" checked={boss.enabled} onChange={(v) => void patchBoss({ enabled: v })} />
          <Row label="Name" htmlFor="boss-name">
            <Input id="boss-name" value={name} onChange={(e) => setName(e.target.value)} onBlur={() => name.trim() && name !== boss.name && void act("rename", { key: "boss", name: name.trim() })} className="h-8 w-44" />
          </Row>
          <Row label="Photo">
            <Avatar provider="boss" src={boss.avatar} size="lg" />
            <Button size="sm" variant="secondary" onClick={() => void setPhoto("boss")}>
              <ImagePlus />
              Choose…
            </Button>
            {boss.avatar && (
              <Button size="sm" variant="ghost" onClick={() => void clearPhoto("boss")}>
                Remove
              </Button>
            )}
          </Row>
          <Row label="Runs on">
            <Choice<Provider>
              label="Runs on"
              value={boss.provider}
              onChange={(v) => void patchBoss({ provider: v })}
              options={(["claude", "codex", "copilot"] as Provider[]).filter((p) => installed.includes(p) || p === boss.provider).map((p) => ({ id: p, name: providerName[p] }))}
            />
          </Row>
          <Row label="Model" htmlFor="boss-model" note="Leave empty for the provider’s default.">
            <Input id="boss-model" value={model} onChange={(e) => setModel(e.target.value)} onBlur={() => model !== (boss.model ?? "") && void patchBoss({ model: model.trim() || undefined })} placeholder="Default" className="h-8 w-44" />
          </Row>
          <Row label="Check in" note="How often it looks over everything when nothing has happened.">
            <Choice
              label="Check in"
              value={String(boss.heartbeatMinutes)}
              onChange={(v) => void patchBoss({ heartbeatMinutes: Number(v) })}
              options={[
                { id: "15", name: "Every 15 minutes" },
                { id: "30", name: "Every 30 minutes" },
                { id: "60", name: "Every hour" },
                { id: "120", name: "Every 2 hours" },
                { id: "240", name: "Every 4 hours" },
                { id: "0", name: "Only when something happens" },
              ]}
            />
          </Row>
        </Rows>
      </Section>
      <Section title="What it may do">
        <Rows>
          <Toggle label="Act on its own" note="Start, stop and message agents without asking first. Off, it only suggests." checked={boss.acts} onChange={(v) => void patchBoss({ acts: v })} />
          <Toggle label="Improve Flock" note="Suggest, and with your go-ahead build, changes to Flock itself: new views, workflows and fixes." checked={boss.improveFlock} onChange={(v) => void patchBoss({ improveFlock: v })} />
          <Row label="Flock’s source" note={boss.sourcePath ? tildePath(boss.sourcePath, home) : "Where it edits Flock. Without one it writes custom.css and custom.js instead."}>
            <Button
              size="sm"
              variant="secondary"
              onClick={async () => {
                const o = await call<{ ok: boolean; text?: string }>("pickFolder", { start: boss.sourcePath })
                if (o.ok && o.text) void patchBoss({ sourcePath: o.text })
              }}
            >
              <FolderOpen />
              Choose…
            </Button>
          </Row>
          {boss.sourcePath && (
            <Toggle label="Load the interface from source" note="Shows its interface changes as soon as it builds them. Turn off to go back to the shipped interface." checked={boss.devUI} onChange={(v) => void patchBoss({ devUI: v })} />
          )}
        </Rows>
      </Section>
      <Section title="Conversation">
        <div className="flex flex-wrap gap-2">
          <Button variant="secondary" onClick={() => void navigate({ kind: "boss" })}>
            Open conversation
          </Button>
          <Button variant="secondary" onClick={() => openDialog({ kind: "orders" })}>
            Standing orders…
          </Button>
          {confirm ? (
            <>
              <Button variant="destructive" onClick={() => void act("boss.reset").then(() => setConfirm(false))}>
                Start over
              </Button>
              <Button variant="ghost" onClick={() => setConfirm(false)}>
                Keep it
              </Button>
            </>
          ) : (
            <Button variant="ghost" onClick={() => setConfirm(true)}>
              <RotateCcw />
              Start a fresh conversation…
            </Button>
          )}
        </div>
        <p className="text-[12.5px] text-muted-foreground">Its notes and orders live in {tildePath(boss.workspace, home)}.</p>
      </Section>
    </>
  )
}

// MARK: Standup

const dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

function StandupPane() {
  const settings = useStore((s) => s.state?.settings)
  if (!settings) return null
  const s = settings.standup
  const time = `${String(s.hour).padStart(2, "0")}:${String(s.minute).padStart(2, "0")}`
  const set = (patch: Partial<typeof s>) => void patchSettings({ standup: { ...s, ...patch } })
  return (
    <Section title="Standup" note="At this time Flock asks every agent what it did, what it’s on and what’s blocking it, then posts the answers in #standup. Agents with nothing new stay quiet.">
      <Rows>
        <Toggle label="Post a standup" checked={s.enabled} onChange={(v) => set({ enabled: v })} />
        <Row label="Time" htmlFor="standup-time">
          <Input
            id="standup-time"
            type="time"
            value={time}
            disabled={!s.enabled}
            onChange={(e) => {
              const [h, m] = e.target.value.split(":").map(Number)
              if (Number.isFinite(h) && Number.isFinite(m)) set({ hour: h, minute: m })
            }}
            className="h-8 w-28"
          />
        </Row>
        <Row label="Days">
          <div className="flex gap-1" role="group" aria-label="Days">
            {dayNames.map((d, i) => {
              const key = i + 1
              return (
                <button
                  key={d}
                  type="button"
                  aria-pressed={s.days.includes(key)}
                  disabled={!s.enabled}
                  onClick={() => set({ days: s.days.includes(key) ? s.days.filter((x) => x !== key) : [...s.days, key].sort() })}
                  className={cn(
                    "press h-7 w-9 rounded-md text-[12px] font-medium shadow-ring disabled:opacity-50",
                    s.days.includes(key) ? "bg-primary text-primary-foreground shadow-none" : "text-muted-foreground hover:text-foreground",
                  )}
                >
                  {d}
                </button>
              )
            })}
          </div>
        </Row>
      </Rows>
      <div>
        <Button variant="secondary" onClick={() => void postStandup()}>
          Post one now
        </Button>
      </div>
    </Section>
  )
}

// MARK: Agents

function AgentsPane() {
  const settings = useStore((s) => s.state?.settings)
  const installed = useStore((s) => s.state?.installed ?? [])
  const summarizer = useStore((s) => s.state?.summarizer)
  if (!settings) return null
  return (
    <>
      <Section title="New agents">
        <Rows>
          <Row label="Start with">
            <Choice<Provider>
              label="Default agent"
              value={settings.defaultProvider}
              onChange={(v) => void patchSettings({ defaultProvider: v })}
              options={(["claude", "codex", "copilot"] as Provider[]).map((p) => ({ id: p, name: providerName[p] + (installed.includes(p) ? "" : " (not installed)") }))}
            />
          </Row>
          <Row label="Permissions">
            <Choice<Autonomy>
              label="Default permissions"
              value={settings.defaultAutonomy}
              onChange={(v) => void patchSettings({ defaultAutonomy: v })}
              options={[
                { id: "readOnly", name: "Read only" },
                { id: "edits", name: "Edits" },
                { id: "full", name: "Full auto" },
              ]}
            />
          </Row>
          {(["claude", "codex", "copilot"] as Provider[]).map((p) => (
            <ModelRow key={p} provider={p} value={settings.models[p] ?? ""} onSave={(v) => void patchSettings({ models: { ...settings.models, [p]: v } })} />
          ))}
        </Rows>
      </Section>
      <Section title="History">
        <Rows>
          <Row label="Show agents from the last">
            <Choice
              label="History"
              value={String(settings.days)}
              onChange={(v) => void patchSettings({ days: Number(v) })}
              options={[
                { id: "3", name: "3 days" },
                { id: "7", name: "Week" },
                { id: "14", name: "2 weeks" },
                { id: "30", name: "Month" },
                { id: "90", name: "3 months" },
              ]}
            />
          </Row>
          <Toggle
            label="Better summaries"
            note={summarizer ? "Long replies get a short summary written by a small, fast model on this Mac." : "Needs Apple Intelligence. Without it, Flock summarizes from the reply’s own first lines."}
            checked={settings.refineSummaries}
            onChange={(v) => void patchSettings({ refineSummaries: v })}
          />
        </Rows>
      </Section>
    </>
  )
}

function ModelRow({ provider, value, onSave }: { provider: Provider; value: string; onSave: (v: string) => void }) {
  const [v, setV] = useState(value)
  const id = `model-${provider}`
  return (
    <Row label={`${providerName[provider]} model`} htmlFor={id}>
      <Input id={id} value={v} onChange={(e) => setV(e.target.value)} onBlur={() => v !== value && onSave(v.trim())} placeholder="Default" className="h-8 w-44" />
    </Row>
  )
}

// MARK: Notifications

function NotificationsPane() {
  const settings = useStore((s) => s.state?.settings)
  if (!settings) return null
  return (
    <Section title="Notifications" note="Flock only notifies for agents you aren’t looking at, and never for muted ones.">
      <Rows>
        <Toggle label="When an agent needs you" checked={settings.notifyNeedsYou} onChange={(v) => void patchSettings({ notifyNeedsYou: v })} />
        <Toggle label="When an agent finishes" checked={settings.notifyFinished} onChange={(v) => void patchSettings({ notifyFinished: v })} />
      </Rows>
      <div>
        <Button variant="secondary" onClick={() => void act("notify", { text: "Notifications are working." })}>
          Send a test
        </Button>
      </div>
    </Section>
  )
}

// MARK: Profile

function ProfilePane() {
  const me = useStore((s) => s.state?.me)
  if (!me) return null
  return (
    <Section title="Profile" note="How you appear in conversations.">
      <Rows>
        <Row label="Photo">
          <MeAvatar initials={me.initials} src={me.avatar} size="lg" />
          <Button size="sm" variant="secondary" onClick={() => void setPhoto("me")}>
            <ImagePlus />
            Choose…
          </Button>
          {me.avatar && (
            <Button size="sm" variant="ghost" onClick={() => void clearPhoto("me")}>
              Remove
            </Button>
          )}
        </Row>
        <Row label="Name" note="From your Mac account.">
          <span className="text-muted-foreground">{me.name}</span>
        </Row>
      </Rows>
    </Section>
  )
}

// MARK: Advanced

const modDocs = `// ~/.config/flock/custom.js runs in Flock’s window.
flock.state()                    // agents, channels, settings
flock.navigate({ kind: "dm", id })
flock.call("send", { id, text }) // any bridge method
flock.on(event => …)             // "state", "transcripts", …
flock.command({ id, title, run }) // adds to ⌘K
flock.theme({ id, name, sidebar, accent })
flock.setPrefs({ density: "compact" })`

function AdvancedPane() {
  const config = useStore((s) => s.state?.paths.config ?? "")
  const home = useStore((s) => s.state?.paths.home ?? "")
  const css = useStore((s) => s.css)
  return (
    <>
      <Section
        title="Make it yours"
        note={
          <>
            Flock loads <code className="font-mono text-[12px]">custom.css</code> and <code className="font-mono text-[12px]">custom.js</code> from {tildePath(config, home) || "its config folder"}. CSS
            restyles anything; JS can add commands, themes and panels through <code className="font-mono text-[12px]">window.flock</code>. Shepherd can write both for you.
          </>
        }
      >
        <div className="flex flex-wrap gap-2">
          <Button variant="secondary" onClick={() => void act("customize", { file: "custom.css" })}>
            Edit custom.css
          </Button>
          <Button variant="secondary" onClick={() => void act("customize", { file: "custom.js" })}>
            Edit custom.js
          </Button>
          <Button variant="ghost" onClick={() => void act("config.open")}>
            <FolderOpen />
            Open config folder
          </Button>
        </div>
        {css.trim() && <p className="text-[12.5px] text-muted-foreground">custom.css is active ({css.split("\n").length} lines).</p>}
        <pre className="selectable overflow-x-auto rounded-lg bg-code px-3.5 py-3 font-mono text-[12px] leading-relaxed shadow-ring">{modDocs}</pre>
      </Section>
      <Section title="Troubleshooting">
        <div className="flex flex-wrap gap-2">
          <Button variant="secondary" onClick={() => void act("refresh")}>
            Rescan agents
          </Button>
          {native && (
            <Button variant="secondary" onClick={() => void act("ui.reload")}>
              Reload interface
            </Button>
          )}
          {!native && (
            <Button variant="secondary" onClick={() => location.reload()}>
              Reload interface
            </Button>
          )}
        </div>
      </Section>
      <Section title="Command line" note="Flock ships a flock command so agents (and you) can list, read, start and message agents from a terminal.">
        <pre className="selectable overflow-x-auto rounded-lg bg-code px-3.5 py-3 font-mono text-[12px] leading-relaxed shadow-ring">{`flock agents            # who’s running
flock read <agent>      # latest reply
flock new claude ~/Code/app "Fix the flaky test"
flock send <agent> "Ship it"
flock wait <agent>      # block until it finishes`}</pre>
      </Section>
    </>
  )
}
