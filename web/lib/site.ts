export const site = {
  name: "Flock",
  title: "Flock: your coding agents, in a workspace you already know",
  description:
    "A Mac app that turns every Claude Code, Codex and GitHub Copilot session into a direct message, posts finished work to #review for you to approve or send back, and writes a daily standup.",
  repo: "https://github.com/brandon-lai/flock",
  download:
    "https://github.com/brandon-lai/flock/releases/latest/download/Flock.zip",
  version: "0.1.0",
}

export function siteUrl() {
  const host = process.env.VERCEL_PROJECT_PRODUCTION_URL
  return new URL(host ? `https://${host}` : "http://localhost:3000")
}
