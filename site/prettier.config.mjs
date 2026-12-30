/** @type {import("prettier").Config} */
export default {
	useTabs: true,
	singleQuote: false,
	semi: true,
	trailingComma: "all",
	printWidth: 80,
	htmlWhitespaceSensitivity: "css",
	bracketSameLine: true,
	plugins: ["prettier-plugin-astro"],
	overrides: [
		{
			files: "*.astro",
			options: {
				parser: "astro",
			},
		},
	],
};
