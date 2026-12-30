import assert from "node:assert/strict";
import { describe, test } from "node:test";

import {
	handleRequest,
	isMarkdownRequest,
	markdownTwinPath,
} from "../src/worker/handler.ts";

describe("markdown helpers", () => {
	test("maps page paths to markdown twins", () => {
		assert.equal(markdownTwinPath("/"), "/index.md");
		assert.equal(markdownTwinPath("/index.html"), "/index.md");
		assert.equal(markdownTwinPath("/privacy-policy"), "/privacy-policy.md");
		assert.equal(
			markdownTwinPath("/privacy-policy.html"),
			"/privacy-policy.md",
		);
		assert.equal(markdownTwinPath("/terms/"), "/terms.md");
	});

	test("detects Accept: text/markdown", () => {
		assert.equal(
			isMarkdownRequest(
				new Request("https://dootdoot.dev/", {
					headers: { accept: "text/markdown" },
				}),
			),
			true,
		);
		assert.equal(
			isMarkdownRequest(
				new Request("https://dootdoot.dev/", {
					headers: { accept: "text/html" },
				}),
			),
			false,
		);
	});
});

describe("handleRequest", () => {
	test("delegates marketing pages to the assets binding", async () => {
		const environment = {
			assets: {
				fetch: (request: Request) => {
					const url = new URL(request.url);
					if (url.pathname === "/index.md") {
						return Promise.resolve(
							new Response("# DootDoot", {
								headers: { "content-type": "text/markdown; charset=utf-8" },
							}),
						);
					}
					return Promise.resolve(
						new Response("<html>home</html>", {
							headers: { "content-type": "text/html; charset=utf-8" },
						}),
					);
				},
			},
		} as Env;

		const html = await handleRequest(
			new Request("https://dootdoot.dev/"),
			environment,
		);
		assert.equal(html.status, 200);
		assert.match(await html.text(), /home/);
		assert.match(html.headers.get("vary") ?? "", /Accept/i);

		const markdown = await handleRequest(
			new Request("https://dootdoot.dev/", {
				headers: { accept: "text/markdown" },
			}),
			environment,
		);
		assert.equal(markdown.status, 200);
		assert.match(markdown.headers.get("content-type") ?? "", /text\/markdown/);
		assert.equal(await markdown.text(), "# DootDoot");
	});
});
