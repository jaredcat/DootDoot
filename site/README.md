# DootDoot site

Static marketing and legal site for `https://dootdoot.dev`.

The Cloudflare Worker in [`workers/links`](../workers/links/) builds this package and serves the output. Local Worker preview: `pnpm --dir ../workers/links dev`.

## Setup

```bash
pnpm install
```

## Check

```bash
pnpm check
```

TypeScript, Prettier, and `eslint-config-narwhal` cover this package. Astro pages are formatted with `prettier-plugin-astro`.
