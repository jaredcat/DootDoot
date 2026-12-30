export const PLAY_STORE_URL =
	"https://play.google.com/store/apps/details?id=com.codekitties.dootdoot";

export const SITE_NAME = "DootDoot";
export const SITE_URL = "https://dootdoot.dev";
export const TUDUDI_URL = "https://tududi.com";
export const TUDUDI_CLOUD_URL = "https://app.tududi.com";
export const GITHUB_ISSUES_URL = "https://github.com/jaredcat/DootDoot/issues";
export const ORG_NAME = "CodeKitties LLC";
export const ORG_URL = "https://codekitties.com";

export const SITE_DESCRIPTION =
	"Unofficial tududi companion for Android. Connect to tududi Cloud or a self-hosted server. Your tasks stay on your tududi server.";

export const SITE_TAGLINE = "tududi on your Android phone.";

export const SITE_KEYWORDS = [
	"DootDoot",
	"tududi app",
	"tududi mobile client",
	"tududi Android",
	"tududi companion",
	"self-hosted tududi",
].join(", ");

export const OG_IMAGE_PATH = "/og-card.png";
export const OG_IMAGE_WIDTH = 1200;
export const OG_IMAGE_HEIGHT = 630;
export const OG_IMAGE_ALT =
	"DootDoot — unofficial tududi companion for Android";

export function pagePath(pathname: string): string {
	let end = pathname.length;
	while (end > 1 && pathname.charAt(end - 1) === "/") {
		end -= 1;
	}
	let path = pathname.slice(0, end) || "/";
	if (path.endsWith(".html")) {
		path = path.slice(0, -".html".length) || "/";
	}
	if (path === "/index") {
		return "/";
	}
	return path;
}

export const FAQS = [
	{
		question: "What is DootDoot?",
		answer:
			"DootDoot is an unofficial Flutter companion for tududi. It connects to tududi Cloud or any self-hosted tududi instance so you can work with tasks, projects, areas, notes, and search on Android.",
	},
	{
		question: "Is DootDoot affiliated with tududi?",
		answer:
			"No. DootDoot is not affiliated with tududi or Chris Veleris. tududi Cloud and self-hosted tududi are separate services.",
	},
	{
		question: "Does it work with self-hosted tududi?",
		answer:
			"Yes. Connect to tududi Cloud at https://app.tududi.com or any self-hosted tududi instance you control.",
	},
	{
		question: "Where is my data stored?",
		answer:
			"Your tasks, notes, and projects stay on the tududi server you configure. DootDoot does not operate a backend that stores that content. Credentials stay on the device.",
	},
	{
		question: "What is the difference between free and Pro?",
		answer:
			"The free app covers core tasks, projects, areas, notes, and search, with one account. DootDoot Pro adds calendar, goals, habits, boards, offline cache, widgets, and unlimited accounts.",
	},
] as const;
