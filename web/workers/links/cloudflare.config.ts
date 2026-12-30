import { defineConfig, triggers } from "cf/config";

export default defineConfig({
	accountId: "7f99f18b7ace728b9cce32c4a414378c",
	worker: {
		name: "dootdoot-links",
		compatibilityDate: "2026-12-29",
		entrypoint: "src/index.ts",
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
		triggers: [
			triggers.fetch({
				pattern: "dootdoot.dev/.well-known/*",
				zone: "dootdoot.dev",
			}),
			triggers.fetch({
				pattern: "dootdoot.dev/task*",
				zone: "dootdoot.dev",
			}),
			triggers.fetch({
				pattern: "dootdoot.dev/notes*",
				zone: "dootdoot.dev",
			}),
			triggers.fetch({
				pattern: "dootdoot.dev/project*",
				zone: "dootdoot.dev",
			}),
			triggers.fetch({
				pattern: "dootdoot.dev/area*",
				zone: "dootdoot.dev",
			}),
		],
	},
});
