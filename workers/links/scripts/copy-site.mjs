import { cpSync, existsSync, rmSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const distribution = path.join(root, "..", "..", "site", "dist");

if (!existsSync(distribution)) {
	throw new Error("site/dist is missing. Run the Astro build first.");
}

const publicDirectory = path.join(root, "public");
rmSync(publicDirectory, { recursive: true, force: true });
cpSync(distribution, publicDirectory, { recursive: true });

const sitemapIndex = path.join(publicDirectory, "sitemap-index.xml");
if (existsSync(sitemapIndex)) {
	cpSync(sitemapIndex, path.join(publicDirectory, "sitemap.xml"));
}
