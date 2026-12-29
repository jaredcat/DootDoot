import { defineConfig } from "cf/config";

export default defineConfig({
	accountId: "7f99f18b7ace728b9cce32c4a414378c",
	worker: {
		name: "dootdoot-links",
		compatibilityDate: "2026-12-29",
		entrypoint: "src/index.js",
		workersDev: true,
		observability: {
			enabled: true,
			redactQueryString: true,
			logs: {
				enabled: true,
				headSamplingRate: 1,
			},
			traces: {
				enabled: true,
			},
		},
		domains: [
			"dootdoot.dev",
		],
	},
});
