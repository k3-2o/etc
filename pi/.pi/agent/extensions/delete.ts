import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { existsSync, rmSync } from "node:fs";

export default function deleteCommand(pi: ExtensionAPI) {
	pi.registerCommand("delete", {
		description: "Delete this session and start a new one",
		handler: async (_args, ctx) => {
			const file = ctx.sessionManager.getSessionFile();

			if (!file || !existsSync(file)) {
				ctx.ui.notify("Nothing to delete.", "info");
				return;
			}

			const { cancelled } = await ctx.newSession({
				withSession: (next) => {
					rmSync(file, { force: true });
					next.ui.notify("Session deleted. Fresh start.", "info");
				},
			});

			if (cancelled) {
				ctx.ui.notify("Delete aborted.", "info");
			}
		},
	});
}