import { bindings, defineConfig } from "cf/config";

export default defineConfig({
	accountId: "7f99f18b7ace728b9cce32c4a414378c",
	worker: {
		name: "dootdoot-site",
		compatibilityDate: "2026-12-29",
		entrypoint: "src/worker/index.ts",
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
		assets: {
			htmlHandling: "drop-trailing-slash",
			notFoundHandling: "404-page",
			runWorkerFirst: true,
		},
		env: {
			assets: bindings.assets(),
		},
		domains: ["dootdoot.dev"],
	},
});
