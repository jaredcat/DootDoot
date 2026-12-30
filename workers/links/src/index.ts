import { handleRequest } from "./handler.ts";

export default {
	fetch(request: Request, environment: Env): Promise<Response> {
		return handleRequest(request, environment);
	},
};
