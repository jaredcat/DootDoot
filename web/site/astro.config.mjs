// @ts-check
import sitemap, { ChangeFreqEnum } from "@astrojs/sitemap";
import { defineConfig } from "astro/config";

export default defineConfig({
	site: "https://dootdoot.dev",
	output: "static",
	trailingSlash: "never",
	build: {
		format: "file",
	},
	integrations: [
		sitemap({
			filter: (page) => !page.includes("/404"),
			changefreq: ChangeFreqEnum.MONTHLY,
			priority: 0.7,
			lastmod: new Date(),
			serialize(item) {
				if (
					item.url === "https://dootdoot.dev/" ||
					item.url === "https://dootdoot.dev"
				) {
					item.priority = 1;
					item.changefreq = ChangeFreqEnum.WEEKLY;
				}
				return item;
			},
		}),
	],
});
