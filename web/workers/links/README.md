# DootDoot link Worker

Cloudflare Worker for DootDoot App Links on `https://dootdoot.dev`.

- Serves `/.well-known/assetlinks.json`
- Redirects `/task|notes|project|area/:uid?host=` to the user's tududi server
- Does not store entity ids, hosts, or task content

The marketing site is a separate Worker in [`site/`](../../site/). That Worker owns the `dootdoot.dev` custom domain. This Worker attaches routes for `/.well-known/*` and `/task|notes|project|area*`.

The `dootdoot.dev` zone lives on the CodeKitties Cloudflare account. [`cloudflare.config.ts`](cloudflare.config.ts) pins that account.

## Before deploy

1. Confirm [`src/handler.ts`](src/handler.ts) lists every Play App Signing SHA-256, including classical and post-quantum keys. Add the upload-key fingerprint too if you sideload release builds.
2. From [`web/`](../../): `pnpm install`.

## Deploy

```bash
cf auth login
pnpm --filter dootdoot-links deploy
```

Deploy the site Worker first so `dootdoot.dev` is attached to `dootdoot-site`. Then deploy this Worker to publish the link routes. Confirm:

- `https://dootdoot.dev/.well-known/assetlinks.json`
- `https://dootdoot.dev/task/{uid}?host={tududiBaseUrl}` redirects when the app is not installed

## Test and check

```bash
pnpm --filter dootdoot-links test
pnpm --filter dootdoot-links check
```
