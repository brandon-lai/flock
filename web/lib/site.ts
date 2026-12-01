export const site = {
  name: "Flock",
  title: "Flock: every coding agent is a DM",
  description:
    "A Slack-style Mac app for Claude Code, Codex and GitHub Copilot. Every session is a DM, finished work is filed under its project's channel, a standup runs on your schedule, and Shepherd, a boss agent, keeps the rest moving.",
  repo: "https://github.com/brandon-lai/flock",
  download:
    "https://github.com/brandon-lai/flock/releases/latest/download/Flock.zip",
  version: "0.2.0",
}

export function siteUrl() {
  const host = process.env.VERCEL_PROJECT_PRODUCTION_URL
  return new URL(host ? `https://${host}` : "http://localhost:3000")
}
