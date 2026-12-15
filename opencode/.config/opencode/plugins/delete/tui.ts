import { Plugin } from "@opencode/plugin/tui";

/**
 * OpenCode port of the pi /delete extension.
 *
 * Move the TUI back to OpenCode's normal home screen first, then remove the
 * old session. Going home before deleting means the UI is never sitting in a
 * session that has just disappeared. OpenCode stores sessions in its
 * database, so `session.remove` is the equivalent of pi's
 * `rmSync(sessionFile)` - and it also removes child sessions.
 */
export default Plugin.define({
	id: "delete.session.tui",
	setup(context) {
		context.keymap.layer(() => ({
			mode: "global",
			commands: [
				{
					id: "delete.session",
					title: "Delete session and start fresh",
					description: "Delete the current session and return to the home screen",
					group: "Session",
					palette: true,
					slash: { name: "delete" },
					run: async () => {
						const route = context.ui.router.current();
						if (route.type !== "session") {
							context.ui.toast.show({ message: "Nothing to delete.", variant: "info" });
							return;
						}

						const sessionID = route.sessionID;

						try {
							context.ui.router.navigate({ type: "home" });
							context.ui.tabs.close(sessionID);

							await context.client.session.remove({ sessionID });
							context.data.session.invalidate(sessionID);
							context.ui.toast.show({ message: "Session deleted. Fresh start.", variant: "success" });
						} catch (error) {
							const message = error instanceof Error ? error.message : String(error);
							context.ui.toast.show({ message: `Delete failed: ${message}`, variant: "error" });
						}
					},
				},
			],
		}));
	},
});
