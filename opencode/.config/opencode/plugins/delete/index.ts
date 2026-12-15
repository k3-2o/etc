import { Plugin } from "@opencode/plugin";

/**
 * Server half of the /delete plugin.
 *
 * The command itself lives in tui.ts: deleting the current session and
 * opening a fresh one is a terminal-side action, so it needs the CLI plugin
 * context (router, tabs, toasts). This entrypoint exists so the directory is
 * a complete OpenCode plugin package; it has no server-side behavior.
 */
export default Plugin.define({
	id: "delete.session.server",
	setup() {},
});
