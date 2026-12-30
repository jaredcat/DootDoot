# DootDoot link Worker

Cloudflare Worker for `https://dootdoot.dev`.

- Serves the marketing site from sibling [`site/`](../../site/)
- Serves `/.well-known/assetlinks.json`
- Redirects `/task|notes|project|area/:uid?host=` to the user's tududi server
- Negotiates `Accept: text/markdown` to the matching `.md` twin
- Does not store entity ids, hosts, or task content

The `dootdoot.dev` zone lives on the CodeKitties Cloudflare account. [`cloudflare.config.ts`](cloudflare.config.ts) pins that account and attaches the custom domain.

`pnpm site:build` builds [`site/`](../../site/) and writes the Astro output to `public/`, which the Vite plugin uploads as Worker static assets.

## Before deploy

1. Confirm [`src/handler.ts`](src/handler.ts) lists every Play App Signing SHA-256, including classical and post-quantum keys. Add the upload-key fingerprint too if you sideload release builds.
2. Install dependencies in both packages:

```bash
pnpm --dir ../../site install
pnpm install
```

## Deploy

```bash
cf auth login
pnpm run deploy
```

`cf deploy` publishes Worker `dootdoot-links` to custom domain `dootdoot.dev`. Confirm HTTPS with no redirect on:

- `https://dootdoot.dev/`
- `https://dootdoot.dev/.well-known/assetlinks.json`
- `https://dootdoot.dev/privacy-policy`
- `https://dootdoot.dev/robots.txt`
- `https://dootdoot.dev/sitemap.xml`
- `https://dootdoot.dev/llms.txt`

## Test and check

```bash
pnpm test
pnpm check
pnpm --dir ../../site check
```
