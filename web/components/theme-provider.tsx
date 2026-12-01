"use client"

import * as React from "react"
import { ThemeProvider as NextThemesProvider } from "next-themes"

// Follows the system appearance, as the Mac app does. The theme lands on `data-theme` so the dark
// tokens live on `[data-theme="dark"]`.
function ThemeProvider({ children }: { children: React.ReactNode }) {
  return (
    <NextThemesProvider
      attribute="data-theme"
      defaultTheme="system"
      enableSystem
      disableTransitionOnChange
    >
      {children}
    </NextThemesProvider>
  )
}

export { ThemeProvider }
