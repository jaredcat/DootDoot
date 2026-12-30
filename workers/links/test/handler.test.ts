import assert from "node:assert/strict";
import { describe, test } from "node:test";

import {
	handleRequest,
	isMarkdownRequest,
	markdownTwinPath,
	normalizeHost,
	stripUid,
} from "../src/handler.ts";

function get(pathname: string): Promise<Response> {
	return handleRequest(new Request(`https://dootdoot.dev${pathname}`));
}

function isRecord(value: unknown): value is Record<string, unknown> {
	return typeof value === "object" && value !== null;
}

describe("normalizeHost", () => {
	test("accepts https origins and strips /api", () => {
		assert.equal(
			normalizeHost("https://app.tududi.com/api/"),
			"https://app.tududi.com",
		);
	});

	test("allows http LAN hosts", () => {
		assert.equal(
			// Product behavior: self-hosted tududi on a LAN may be plain HTTP.
			// eslint-disable-next-line sonarjs/no-clear-text-protocols -- LAN http is intentional
			normalizeHost("http://zima.local:3002"),
			// eslint-disable-next-line sonarjs/no-clear-text-protocols -- LAN http is intentional
			"http://zima.local:3002",
		);
	});

	test("rejects javascript and credentials", () => {
		assert.equal(normalizeHost("javascript:alert(1)"), null);
		assert.equal(normalizeHost("https://user:pass@evil.example"), null);
		assert.equal(normalizeHost(""), null);
	});
});

describe("stripUid", () => {
	test("drops tududi slug suffixes", () => {
		assert.equal(stripUid("abc123-clean-the-backyard"), "abc123");
	});
});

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
	test("serves assetlinks.json as JSON", async () => {
		const response = await get("/.well-known/assetlinks.json");
		assert.equal(response.status, 200);
		assert.match(
			response.headers.get("content-type") ?? "",
			/application\/json/,
		);
		const body: unknown = await response.json();
		assert.ok(Array.isArray(body));
		const first: unknown = body[0];
		assert.ok(isRecord(first));
		assert.ok(isRecord(first.target));
		assert.equal(first.target.package_name, "com.codekitties.dootdoot");
		assert.ok(Array.isArray(first.target.sha256_cert_fingerprints));
		assert.deepEqual(first.target.sha256_cert_fingerprints, [
			"7A:1E:74:19:98:5C:BB:24:CE:40:46:91:86:D8:C0:E2:02:5B:40:78:B9:CA:CF:5E:02:E2:2D:2A:34:FC:F4:8A",
			"03:E0:F9:4B:CD:3F:50:31:FE:0C:E4:B7:B8:C1:5C:00:14:65:C7:0D:28:C7:8D:F1:C6:3F:2C:63:F7:07:EE:0F",
			"43:F7:BD:EC:0C:74:1B:70:81:34:1A:F0:90:8A:4B:87:F2:24:5E:F5:96:00:0E:91:E6:B2:20:FD:88:20:13:CE",
		]);
	});

	test("does not publish an Apple app site association", async () => {
		const wellKnown = await get("/.well-known/apple-app-site-association");
		const root = await get("/apple-app-site-association");
		assert.equal(wellKnown.status, 404);
		assert.equal(root.status, 404);
	});

	test("redirects a valid task link to the tududi host", async () => {
		const response = await get(
			"/task/tsk_abc?host=" + encodeURIComponent("https://app.tududi.com"),
		);
		assert.equal(response.status, 302);
		assert.equal(
			response.headers.get("location"),
			"https://app.tududi.com/task/tsk_abc",
		);
	});

	test("redirects notes, projects, and areas and keeps a path prefix", async () => {
		const host = encodeURIComponent("https://home.example/tududi");
		const notes = await get(`/notes/n1?host=${host}`);
		const project = await get(`/project/p1-slug?host=${host}`);
		const area = await get(`/area/a1?host=${host}`);
		assert.equal(
			notes.headers.get("location"),
			"https://home.example/tududi/notes/n1",
		);
		assert.equal(
			project.headers.get("location"),
			"https://home.example/tududi/project/p1",
		);
		assert.equal(
			area.headers.get("location"),
			"https://home.example/tududi/area/a1",
		);
	});

	test("rejects missing or invalid host", async () => {
		const missing = await get("/task/tsk_abc");
		assert.equal(missing.status, 400);
		const bad = await get(
			"/task/tsk_abc?host=" + encodeURIComponent("javascript:alert(1)"),
		);
		assert.equal(bad.status, 400);
		const text = await bad.text();
		assert.match(text, /valid tududi server/);
	});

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
