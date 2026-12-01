import { readFile } from "node:fs/promises"
import { join } from "node:path"
import { ImageResponse } from "next/og"
import { hex } from "@/lib/design"

export const ogSize = { width: 1200, height: 630 }
export const ogAlt =
  "Flock: every agent is a DM, every finished job is a post. A #review post from Claude Code in atlas-api reads “Rate limiting is in.” with an Approve button."

// Satori can't read CSS variables, so this uses the hex mirror of the palette in lib/design.ts. It also
// can't parse Lato's GSUB extension lookups, so assets/og holds Latin subsets with layout tables removed.
export async function renderOg() {
  const [regular, bold, black] = await Promise.all(
    ["Lato-Regular.ttf", "Lato-Bold.ttf", "Lato-Black.ttf"].map((f) =>
      readFile(join(process.cwd(), "assets", "og", f))
    )
  )
  return new ImageResponse(
    <div
      style={{
        display: "flex",
        width: "100%",
        height: "100%",
        background: hex.aub850,
        fontFamily: "Lato",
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
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              width: 44,
              height: 44,
              borderRadius: 11,
              background: hex.aub100,
              color: hex.aub850,
              fontSize: 26,
              fontWeight: 900,
            }}
          >
            F
          </div>
          <div style={{ fontSize: 30, fontWeight: 900, color: hex.gray25 }}>
            Flock
          </div>
        </div>
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 10,
            width: 436,
            fontSize: 46,
            fontWeight: 900,
            lineHeight: 1.06,
            color: hex.gray25,
            letterSpacing: -0.5,
          }}
        >
          <div style={{ display: "flex" }}>Every agent is a DM.</div>
          <div style={{ display: "flex", flexDirection: "column" }}>
            <span>Every finished job</span>
            <span>is a post.</span>
          </div>
        </div>
        <div style={{ fontSize: 22, color: hex.aub300 }}>
          For Claude Code, Codex and GitHub Copilot on the Mac
        </div>
      </div>

      <div
        style={{
          display: "flex",
          flexDirection: "column",
          marginLeft: 40,
          marginTop: 64,
          width: 660,
          height: 620,
          background: hex.gray25,
          borderRadius: "16px 0 0 0",
        }}
      >
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            padding: "18px 28px",
            borderBottom: `1px solid ${hex.gray200}`,
          }}
        >
          <div style={{ fontSize: 24, fontWeight: 900, color: hex.gray900 }}>
            # review
          </div>
          <div style={{ fontSize: 16, color: hex.gray600 }}>
            Finished work from every agent, posted when it stops.
          </div>
        </div>
        <div style={{ display: "flex", gap: 16, padding: "24px 28px" }}>
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              width: 48,
              height: 48,
              borderRadius: 10,
              background: hex.clay600,
              flexShrink: 0,
            }}
          >
            <svg
              width="28"
              height="28"
              viewBox="0 0 24 24"
              fill="none"
              stroke={hex.gray25}
              strokeWidth="3.25"
              strokeLinecap="round"
            >
              <path d="M12 6v12" />
              <path d="M17.196 9 6.804 15" />
              <path d="m6.804 9 10.392 6" />
            </svg>
          </div>
          <div style={{ display: "flex", flexDirection: "column", width: 500 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
              <span
                style={{ fontSize: 20, fontWeight: 900, color: hex.gray900 }}
              >
                Claude Code
              </span>
              <span
                style={{
                  fontSize: 15,
                  color: hex.gray600,
                  background: hex.gray100,
                  padding: "1px 8px",
                  borderRadius: 4,
                }}
              >
                atlas-api
              </span>
              <span style={{ fontSize: 15, color: hex.gray600 }}>02:22</span>
            </div>
            <div
              style={{
                fontSize: 21,
                fontWeight: 700,
                color: hex.gray900,
                marginTop: 4,
              }}
            >
              Rate limiting is in.
            </div>
            <div
              style={{
                fontSize: 19,
                color: hex.gray900,
                lineHeight: 1.45,
                marginTop: 2,
              }}
            >
              Every request with an API key now goes through a token bucket in
              Redis, so the limit holds across all three replicas.
            </div>
            <div
              style={{
                display: "flex",
                marginTop: 14,
                border: `1px solid ${hex.gray200}`,
                borderRadius: 8,
                padding: "10px 14px 10px 0",
              }}
            >
              <div
                style={{
                  width: 4,
                  marginLeft: 6,
                  marginRight: 12,
                  borderRadius: 2,
                  background: hex.clay600,
                }}
              />
              <div style={{ display: "flex", flexDirection: "column" }}>
                <div
                  style={{ fontSize: 17, fontWeight: 700, color: hex.gray900 }}
                >
                  Add rate limiting to the public API
                </div>
                <div
                  style={{
                    display: "flex",
                    gap: 16,
                    fontSize: 15,
                    color: hex.gray600,
                    marginTop: 2,
                  }}
                >
                  <span>4 files</span>
                  <span>3 commands</span>
                  <span>53 min</span>
                  <span>feat/rate-limits</span>
                </div>
              </div>
            </div>
            <div style={{ display: "flex", gap: 10, marginTop: 16 }}>
              <div
                style={{
                  display: "flex",
                  alignItems: "center",
                  height: 40,
                  padding: "0 16px",
                  borderRadius: 8,
                  background: hex.green600,
                  color: hex.gray25,
                  fontSize: 17,
                  fontWeight: 700,
                }}
              >
                <svg
                  width="18"
                  height="18"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke={hex.gray25}
                  strokeWidth="3"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                  style={{ marginRight: 6 }}
                >
                  <path d="M20 6 9 17l-5-5" />
                </svg>
                Approve
              </div>
              {["Reply in thread", "Show changes"].map((l) => (
                <div
                  key={l}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    height: 40,
                    padding: "0 14px",
                    borderRadius: 8,
                    border: `1px solid ${hex.gray300}`,
                    color: hex.gray900,
                    fontSize: 17,
                    fontWeight: 700,
                  }}
                >
                  {l}
                </div>
              ))}
            </div>
          </div>
        </div>
      </div>
    </div>,
    {
      ...ogSize,
      fonts: [
        { name: "Lato", data: regular, weight: 400, style: "normal" },
        { name: "Lato", data: bold, weight: 700, style: "normal" },
        { name: "Lato", data: black, weight: 900, style: "normal" },
      ],
    }
  )
}
