// @ts-check
import { defineConfig } from "eslint/config";
import narwhal from "eslint-config-narwhal";
import simpleImportSort from "eslint-plugin-simple-import-sort";
import tseslint from "typescript-eslint";

export default defineConfig(
	narwhal({
		typescript: true,
		typechecked: true,
		strict: true,
		stylistic: true,
		prettier: true,
	}),
	{
		ignores: [
			"**/dist/**",
			"**/.astro/**",
			"**/node_modules/**",
			"public/**",
			"**/*.astro",
			"src/env.d.ts",
			"**/.cloudflare/**",
		],
	},
	{
		languageOptions: {
			parserOptions: {
				projectService: {
					allowDefaultProject: ["*.mts", "*.mjs"],
					defaultProject: "tsconfig.json",
				},
				tsconfigRootDir: import.meta.dirname,
			},
		},
	},
	{
		files: ["*.mjs", "**/*.mjs"],
		extends: [tseslint.configs.disableTypeChecked],
	},
	{
		plugins: {
			"simple-import-sort": simpleImportSort,
		},
		rules: {
			"simple-import-sort/imports": "error",
			"simple-import-sort/exports": "error",
		},
	},
	{
		files: ["**/*.test.ts"],
		rules: {
			"@typescript-eslint/no-floating-promises": "off",
		},
	},
	{
		rules: {
			"@typescript-eslint/no-explicit-any": "error",
			"unicorn/prefer-ternary": "off",
			"unicorn/no-null": "off",
			"unicorn/single-line-block-comment-style": "off",
			"unicorn/no-asterisk-prefix-in-documentation-comments": "off",
		},
	},
);
