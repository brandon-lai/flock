import type { Metadata, Viewport } from "next"
import localFont from "next/font/local"

import "./globals.css"
import { ThemeProvider } from "@/components/theme-provider"
import { hex } from "@/lib/design"
import { site, siteUrl } from "@/lib/site"

const lato = localFont({
  src: [
    { path: "../assets/Lato-Regular.ttf", weight: "400", style: "normal" },
    { path: "../assets/Lato-Bold.ttf", weight: "700", style: "normal" },
    { path: "../assets/Lato-Black.ttf", weight: "900", style: "normal" },
  ],
  variable: "--font-lato",
  display: "swap",
})

export const metadata: Metadata = {
  metadataBase: siteUrl(),
  title: site.title,
  description: site.description,
  applicationName: site.name,
  openGraph: {
    title: site.title,
    description: site.description,
    siteName: site.name,
    type: "website",
    url: "/",
  },
  twitter: {
    card: "summary_large_image",
    title: site.title,
    description: site.description,
  },
}

export const viewport: Viewport = {
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: hex.aub850 },
    { media: "(prefers-color-scheme: dark)", color: hex.aub950 },
  ],
}

export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" suppressHydrationWarning className={lato.variable}>
      <body>
        <ThemeProvider>{children}</ThemeProvider>
      </body>
    </html>
  )
}
