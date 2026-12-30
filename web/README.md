# DootDoot web

pnpm workspace for the public `dootdoot.dev` site and the links Worker.

```text
site/             Marketing site, legal pages, and markdown twins
workers/links/    App Links, well-known files, and self-hosted entity redirects
```

Install and run from this directory:

```bash
pnpm install
pnpm dev
pnpm --filter dootdoot-site preview
pnpm dev:links
pnpm test
pnpm check
pnpm lint:fix
```

`pnpm deploy` publishes the site Worker first, then the links Worker. The site owns the `dootdoot.dev` custom domain. The links Worker attaches path routes for `/.well-known/*` and `/task|notes|project|area*`.
