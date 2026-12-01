import { StrictMode, useEffect, useState } from "react"
import { createRoot } from "react-dom/client"
import { App } from "@/App"
import { Toaster } from "@/components/ui/sonner"
import { TooltipProvider } from "@/components/ui/tooltip"
import { boot, useStore } from "@/lib/store"
import "./index.css"

/// Sonner reads its scheme once, so follow the page's data-theme as it changes.
function ThemedToaster() {
  const prefs = useStore((s) => s.prefs)
  const [theme, setTheme] = useState<"light" | "dark">("light")
  useEffect(() => {
    const read = () => setTheme(document.documentElement.dataset.theme === "dark" ? "dark" : "light")
    read()
    const m = window.matchMedia("(prefers-color-scheme: dark)")
    m.addEventListener("change", read)
    return () => m.removeEventListener("change", read)
  }, [prefs.appearance, prefs.theme])
  return <Toaster theme={theme} position="bottom-right" offset={16} />
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <TooltipProvider delay={500}>
      <App />
      <ThemedToaster />
    </TooltipProvider>
  </StrictMode>,
)

void boot()
