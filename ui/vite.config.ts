import fs from "node:fs"
import path from "node:path"
import tailwindcss from "@tailwindcss/vite"
import react from "@vitejs/plugin-react"
import { defineConfig, type Plugin, type PreviewServer, type ViteDevServer } from "vite"

/// Serves the demo snapshot (written by `Flock --demo-json ui/.demo/demo.json`) to the browser build.
function demo(): Plugin {
  const file = path.resolve(__dirname, ".demo/demo.json")
  const serve = (server: ViteDevServer | PreviewServer) => {
    server.middlewares.use("/__demo.json", (_req, res) => {
      if (!fs.existsSync(file)) {
        res.statusCode = 404
        res.end("Run: mac/.build/debug/Flock --demo-json ui/.demo/demo.json")
        return
      }
      res.setHeader("content-type", "application/json")
      res.setHeader("cache-control", "no-store")
      fs.createReadStream(file).pipe(res)
    })
  }
  return { name: "flock-demo", configureServer: serve, configurePreviewServer: serve }
}

// The app loads the build from flock://app/, so every asset path is relative.
export default defineConfig({
  base: "./",
  plugins: [react(), tailwindcss(), demo()],
  resolve: { alias: { "@": path.resolve(__dirname, "./src") } },
  build: { outDir: "dist", emptyOutDir: true, chunkSizeWarningLimit: 2000, target: "safari17" },
  server: { port: 5199, strictPort: true },
  preview: { port: 5199, strictPort: true },
})
