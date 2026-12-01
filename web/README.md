# Flock site

The landing page for [Flock](../README.md). Every picture on it is a screenshot
of the real interface (`ui/`, `npm run dev`) running on the demo data, captured
at 2x in light and dark; the page swaps them with `prefers-color-scheme`. It
runs no agents and needs no environment variables.

```sh
npm ci
npm run dev     # http://localhost:3000
npm run build
```

Next.js app router, shadcn/ui on Base UI, Tailwind 4. Deployed on Vercel from
`main`, with this folder as the project's root directory.
