import { readFile } from "node:fs/promises"
import { join } from "node:path"
import { ImageResponse } from "next/og"
import { hex } from "@/lib/design"

export const ogSize = { width: 1200, height: 630 }
export const ogAlt =
  "Flock: every agent is a DM, and one of them runs the others. Shepherd’s DM reads “Three finished, two are working, one needs you.” above a table of four agents and where each one stands."

type Mark = "claude" | "codex" | "copilot" | "boss"
const tile: Record<Mark, string> = {
  claude: hex.clay600,
  codex: hex.gray800,
  copilot: hex.indigo600,
  boss: hex.green600,
}
// The app's provider marks (ui/src/components/avatar.tsx), on a 16-unit grid.
const marks: Record<Mark, React.ReactNode> = {
  claude: <path d="M8 2v12M2 8h12M3.8 3.8l8.4 8.4M12.2 3.8l-8.4 8.4" />,
  codex: <path d="M3 4.5 6.5 8 3 11.5M8.5 12h4.5" />,
  copilot: (
    <>
      <rect x="2" y="5" width="5" height="5" rx="2" />
      <rect x="9" y="5" width="5" height="5" rx="2" />
      <path d="M7 7.5h2M5 13h6" />
    </>
  ),
  boss: <path d="M6 14V6a3 3 0 1 1 6 0v.5M6 14h2" />,
}

function Avatar({ kind, size }: { kind: Mark; size: number }) {
  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        width: size,
        height: size,
        borderRadius: size * 0.24,
        background: tile[kind],
        flexShrink: 0,
      }}
    >
      <svg
        width={size * 0.6}
        height={size * 0.6}
        viewBox="0 0 16 16"
        fill="none"
        stroke={hex.gray25}
        strokeWidth="1.6"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        {marks[kind]}
      </svg>
    </div>
  )
}

const rows: [Mark, string, string, string][] = [
  ["claude", "Passkey sign-in", "Done", hex.green600],
  ["codex", "Keychain crash", "Done", hex.green600],
  ["codex", "Fix the flaky checkout test", "Working", hex.gray600],
  ["copilot", "Move the product grid", "Waiting on you", hex.amber700],
]

// Satori can't read CSS variables, so this uses the hex mirror of the palette in lib/design.ts. It also
// can't parse Inter's GSUB lookups, so assets/og holds Latin subsets of the static TTFs without GSUB.
export async function renderOg() {
  const dir = join(process.cwd(), "assets", "og")
  const [regular, semibold, bold, mark] = await Promise.all([
    readFile(join(dir, "Inter-Regular.ttf")),
    readFile(join(dir, "Inter-SemiBold.ttf")),
    readFile(join(dir, "Inter-Bold.ttf")),
    readFile(join(process.cwd(), "public", "mark.png")),
  ])
  const markSrc = `data:image/png;base64,${mark.toString("base64")}`
  return new ImageResponse(
    <div
      style={{
        display: "flex",
        width: "100%",
        height: "100%",
        background: hex.aub850,
        fontFamily: "Inter",
      }}
    >
      <div
        style={{
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          width: 500,
          padding: "64px 0 64px 64px",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
          {/* eslint-disable-next-line @next/next/no-img-element -- Satori */}
          <img src={markSrc} width={44} height={44} style={{ borderRadius: 11 }} alt="" />
          <div style={{ fontSize: 30, fontWeight: 600, color: hex.gray25, letterSpacing: -0.6 }}>
            Flock
          </div>
        </div>
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            width: 436,
            fontSize: 44,
            fontWeight: 600,
            lineHeight: 1.1,
            color: hex.gray25,
            letterSpacing: -1.4,
          }}
        >
          <span>Every agent is a DM.</span>
          <span style={{ marginTop: 14 }}>One of them runs</span>
          <span>the others.</span>
        </div>
        <div style={{ fontSize: 21, color: hex.aub300, lineHeight: 1.4 }}>
          For Claude Code, Codex and GitHub Copilot on the Mac
        </div>
      </div>

      <div
        style={{
          display: "flex",
          flexDirection: "column",
          marginLeft: 36,
          marginTop: 64,
          width: 664,
          height: 620,
          background: hex.gray25,
          borderRadius: "16px 0 0 0",
        }}
      >
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 12,
            padding: "18px 28px",
            borderBottom: `1px solid ${hex.gray200}`,
          }}
        >
          <Avatar kind="boss" size={30} />
          <span style={{ fontSize: 22, fontWeight: 600, color: hex.gray900 }}>
            Shepherd
          </span>
          <span style={{ fontSize: 17, color: hex.gray600 }}>
            Checks in every 1h
          </span>
        </div>
        <div style={{ display: "flex", gap: 16, padding: "26px 28px 0" }}>
          <Avatar kind="boss" size={44} />
          <div style={{ display: "flex", flexDirection: "column", width: 540 }}>
            <div style={{ display: "flex", alignItems: "baseline", gap: 10 }}>
              <span style={{ fontSize: 20, fontWeight: 600, color: hex.gray900 }}>
                Shepherd
              </span>
              <span style={{ fontSize: 15, color: hex.gray600 }}>6:18 PM</span>
            </div>
            <div style={{ fontSize: 20, color: hex.gray900, marginTop: 6 }}>
              Three finished, two are working, one needs you.
            </div>
            <div
              style={{
                display: "flex",
                flexDirection: "column",
                marginTop: 18,
                border: `1px solid ${hex.gray200}`,
                borderRadius: 10,
              }}
            >
              {rows.map(([kind, name, status, color], i) => (
                <div
                  key={name}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    padding: "13px 16px",
                    borderTop: i ? `1px solid ${hex.gray200}` : "none",
                  }}
                >
                  <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                    <Avatar kind={kind} size={24} />
                    <span style={{ fontSize: 18, fontWeight: 600, color: hex.gray900 }}>
                      {name}
                    </span>
                  </div>
                  <span style={{ fontSize: 17, fontWeight: i === 3 ? 700 : 400, color }}>
                    {status}
                  </span>
                </div>
              ))}
            </div>
            <div style={{ fontSize: 18, color: hex.gray900, marginTop: 18 }}>
              The passkey work is the biggest change today.
            </div>
          </div>
        </div>
      </div>
    </div>,
    {
      ...ogSize,
      fonts: [
        { name: "Inter", data: regular, weight: 400, style: "normal" },
        { name: "Inter", data: semibold, weight: 600, style: "normal" },
        { name: "Inter", data: bold, weight: 700, style: "normal" },
      ],
    }
  )
}
