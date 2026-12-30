const LINK_HOST = "dootdoot.dev";
const ENTITY_PATHS = {
	task: "/task",
	notes: "/notes",
	project: "/project",
	area: "/area",
} as const;

type EntityKind = keyof typeof ENTITY_PATHS;

const ASSETLINKS = [
	{
		relation: ["delegate_permission/common.handle_all_urls"],
		target: {
			namespace: "android_app",
			package_name: "com.codekitties.dootdoot",
			sha256_cert_fingerprints: [
				// Play Console Digital Asset Links snippet.
				"7A:1E:74:19:98:5C:BB:24:CE:40:46:91:86:D8:C0:E2:02:5B:40:78:B9:CA:CF:5E:02:E2:2D:2A:34:FC:F4:8A",
				// App signing classical SHA-256.
				"03:E0:F9:4B:CD:3F:50:31:FE:0C:E4:B7:B8:C1:5C:00:14:65:C7:0D:28:C7:8D:F1:C6:3F:2C:63:F7:07:EE:0F",
				// App signing post-quantum SHA-256.
				"43:F7:BD:EC:0C:74:1B:70:81:34:1A:F0:90:8A:4B:87:F2:24:5E:F5:96:00:0E:91:E6:B2:20:FD:88:20:13:CE",
			],
		},
	},
];

export function jsonResponse(body: unknown, status = 200): Response {
	return Response.json(body, {
		status,
		headers: {
			"cache-control": "public, max-age=300",
		},
	});
}

export function htmlResponse(html: string, status = 200): Response {
	return new Response(html, {
		status,
		headers: {
			"content-type": "text/html; charset=utf-8",
			"cache-control": "no-store",
		},
	});
}

export function stripUid(raw: string | null | undefined): string {
	const value = (raw ?? "").trim();
	if (!value) {
		return "";
	}
	return value.split("-", 1)[0] ?? "";
}

export function normalizeHost(raw: string | null | undefined): string | null {
	if (raw == null) {
		return null;
	}
	let value = raw.trim();
	if (!value) {
		return null;
	}
	if (!value.includes("://")) {
		value = `https://${value}`;
	}
	let uri: URL;
	try {
		uri = new URL(value);
	} catch {
		return null;
	}
	if (uri.protocol !== "http:" && uri.protocol !== "https:") {
		return null;
	}
	if (!uri.hostname || uri.username || uri.password) {
		return null;
	}
	let pathname = uri.pathname.endsWith("/")
		? uri.pathname.slice(0, -1)
		: uri.pathname;
	if (pathname === "/api" || pathname === "/api/v1") {
		pathname = "";
	}
	const port = uri.port ? `:${uri.port}` : "";
	return `${uri.protocol}//${uri.hostname}${port}${pathname}`;
}

function errorPage(message: string): Response {
	return htmlResponse(
		`<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>DootDoot link</title>
  </head>
  <body>
    <h1>DootDoot</h1>
    <p>${escapeHtml(message)}</p>
    <p><a href="https://${LINK_HOST}/">Open DootDoot</a></p>
  </body>
</html>`,
		400,
	);
}

function escapeHtml(value: string): string {
	return value
		.replaceAll("&", "&amp;")
		.replaceAll("<", "&lt;")
		.replaceAll(">", "&gt;")
		.replaceAll('"', "&quot;");
}

function isEntityKind(kind: string): kind is EntityKind {
	return Object.hasOwn(ENTITY_PATHS, kind);
}

function entityFromPath(
	pathname: string,
): { kind: EntityKind; uid: string } | null {
	const parts = pathname.split("/").filter(Boolean);
	if (parts.length < 2) {
		return null;
	}
	const kind = parts[0];
	if (!kind || !isEntityKind(kind)) {
		return null;
	}
	const uid = stripUid(parts[1]);
	if (!uid) {
		return null;
	}
	if (parts.length > 2) {
		const isTaskDetails =
			kind === "task" && parts[2] === "details" && parts.length === 3;
		if (!isTaskDetails) {
			return null;
		}
	}
	return { kind, uid };
}

function trimTrailingSlashes(pathname: string): string {
	let end = pathname.length;
	while (end > 1 && pathname.charAt(end - 1) === "/") {
		end -= 1;
	}
	return pathname.slice(0, end) || "/";
}

export function isMarkdownRequest(request: Request): boolean {
	const accept = request.headers.get("accept") ?? "";
	return accept
		.split(",")
		.map((part) => part.trim().split(";", 1)[0]?.trim() ?? "")
		.includes("text/markdown");
}

export function markdownTwinPath(pathname: string): string {
	let trimmed = trimTrailingSlashes(pathname);
	if (trimmed.endsWith(".html")) {
		trimmed = trimmed.slice(0, -".html".length) || "/";
	}
	if (trimmed === "/" || trimmed === "/index") {
		return "/index.md";
	}
	if (trimmed.endsWith(".md")) {
		return trimmed;
	}
	return `${trimmed}.md`;
}

function withDiscoveryHeaders(
	response: Response,
	pathname: string,
	isMarkdown: boolean,
): Response {
	const headers = new Headers(response.headers);
	headers.append("vary", "Accept");
	headers.append(
		"link",
		`<${markdownTwinPath(pathname)}>; rel="alternate"; type="text/markdown"`,
	);
	headers.append("link", `</llms.txt>; rel="describedby"; type="text/plain"`);
	if (isMarkdown) {
		headers.set("content-type", "text/markdown; charset=utf-8");
	}
	return new Response(response.body, {
		status: response.status,
		statusText: response.statusText,
		headers,
	});
}

async function serveSite(
	request: Request,
	environment: Env,
): Promise<Response> {
	const url = new URL(request.url);
	if (isMarkdownRequest(request) && !url.pathname.endsWith(".md")) {
		const twin = new URL(markdownTwinPath(url.pathname), url.origin);
		const markdown = await environment.assets.fetch(new Request(twin, request));
		if (markdown.ok) {
			return withDiscoveryHeaders(markdown, url.pathname, true);
		}
	}
	const asset = await environment.assets.fetch(request);
	const contentType = asset.headers.get("content-type") ?? "";
	if (contentType.includes("text/html") || url.pathname.endsWith(".md")) {
		return withDiscoveryHeaders(
			asset,
			url.pathname,
			url.pathname.endsWith(".md"),
		);
	}
	return asset;
}

export async function handleRequest(
	request: Request,
	environment?: Env,
): Promise<Response> {
	const url = new URL(request.url);
	if (request.method !== "GET" && request.method !== "HEAD") {
		return htmlResponse("Method not allowed", 405);
	}

	if (url.pathname === "/.well-known/assetlinks.json") {
		return jsonResponse(ASSETLINKS);
	}

	const entity = entityFromPath(url.pathname);
	if (entity) {
		const host = normalizeHost(url.searchParams.get("host"));
		if (!host) {
			return errorPage(
				"This link is missing a valid tududi server address (host).",
			);
		}
		const target = `${host}${ENTITY_PATHS[entity.kind]}/${entity.uid}`;
		return Response.redirect(target, 302);
	}

	if (isEntityKind(url.pathname.split("/").find(Boolean) ?? "")) {
		return errorPage("This DootDoot link is not valid.");
	}

	if (environment?.assets) {
		return serveSite(request, environment);
	}

	return htmlResponse("Not found", 404);
}
