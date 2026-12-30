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

export async function handleRequest(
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
