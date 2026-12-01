import type { NextConfig } from "next"

const nextConfig: NextConfig = {
  // Screenshots carry small UI text, so they're served at 85 rather than the default 75.
  images: { qualities: [75, 85] },
}

export default nextConfig
