# DootDoot link Worker

Stateless Cloudflare Worker for `https://dootdoot.dev`.

- Serves `/.well-known/assetlinks.json` and `/.well-known/apple-app-site-association`
- Redirects `/task|notes|project|area/:uid?host=` to the user's tududi server
- Does not store entity ids, hosts, or task content

The `dootdoot.dev` zone lives on the CodeKitties Cloudflare account. [`cloudflare.config.ts`](cloudflare.config.ts) pins that account and attaches the custom domain.

## Before deploy

1. Replace placeholders in [`src/handler.js`](src/handler.js):
   - Play Console → App integrity → **App signing** SHA-256 (colon-separated). Add the upload-key fingerprint too if you sideload release builds.
   - Apple Developer Team ID in `REPLACE_WITH_APPLE_TEAM_ID.com.codekitties.dootdoot`.
2. From this directory: `pnpm install`.

## Deploy

```bash
cf auth login
pnpm run deploy
```

`cf deploy` publishes Worker `dootdoot-links` to custom domain `dootdoot.dev`. Confirm HTTPS with no redirect on:

- `https://dootdoot.dev/.well-known/assetlinks.json`
- `https://dootdoot.dev/.well-known/apple-app-site-association`

## Test

```bash
pnpm test
```
