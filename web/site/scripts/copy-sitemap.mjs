import { cpSync, existsSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const distribution = path.join(
	path.dirname(fileURLToPath(import.meta.url)),
	"..",
	"dist",
);
const sitemapIndex = path.join(distribution, "sitemap-index.xml");

if (!existsSync(sitemapIndex)) {
	throw new Error(
		"dist/sitemap-index.xml is missing. Run the Astro build first.",
	);
}

cpSync(sitemapIndex, path.join(distribution, "sitemap.xml"));
