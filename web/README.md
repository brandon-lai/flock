# Flock site

The landing page for [Flock](../README.md). The hero is the app window rebuilt in
HTML from the same tokens as the Mac app ([DESIGN.md](../DESIGN.md)), with a live
#review post you can approve or reply to. It runs no agents and needs no
environment variables.

```sh
npm ci
npm run dev     # http://localhost:3000
npm run build
```

Next.js app router, shadcn/ui on Base UI, Tailwind 4. Deployed on Vercel from
`main`, with this folder as the project's root directory.
