# DootDoot site

Static marketing and legal site for `https://dootdoot.dev`.

This package builds the Astro site, then a Cloudflare Worker serves those static assets. The Worker owns the `dootdoot.dev` custom domain and negotiates `Accept: text/markdown` to the matching `.md` twin.

Deep links stay on [`workers/links`](../workers/links/). Install and run from the [`web/`](../) workspace:

```bash
pnpm install
pnpm --filter dootdoot-site dev
pnpm --filter dootdoot-site preview
pnpm --filter dootdoot-site check
```

`dev` runs Astro for page editing. `preview` builds the Worker and serves the built assets, including `Accept: text/markdown` negotiation.

TypeScript, Prettier, and `eslint-config-narwhal` cover this package. Astro pages are formatted with `prettier-plugin-astro`.
