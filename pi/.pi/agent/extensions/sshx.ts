import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { type Static, Type } from "typebox";
import type {
	AgentToolResult,
	ExtensionAPI,
	ExtensionContext,
	ToolDefinition,
	UserBashEventResult,
} from "@earendil-works/pi-coding-agent";
import {
	createBashToolDefinition,
	createEditToolDefinition,
	createFindToolDefinition,
	createLsToolDefinition,
	createReadToolDefinition,
	createWriteToolDefinition,
	type BashOperations,
	type EditOperations,
	type FindOperations,
	type LsOperations,
	type ReadOperations,
	type WriteOperations,
} from "@earendil-works/pi-coding-agent";

const SSH_CONTROL_PERSIST_SECONDS = 43200;
const SSH_KILL_ESCALATION_MS = 1500;
const SSH_RETRY_DELAY_MS = 2500;
const SSH_EXIT_CLOSED = 255;
const GREP_OUTPUT_LIMIT_BYTES = 262144;
const READ_CACHE_MAX_ENTRIES = 128;

const SSH_OPTIONS = [
	"-o", "ControlMaster=auto",
	"-o", `ControlPath=${homedir()}/.ssh/cm-%C`,
	"-o", `ControlPersist=${SSH_CONTROL_PERSIST_SECONDS}`,
	"-o", "ServerAliveInterval=15",
	"-o", "ServerAliveCountMax=3",
	"-o", "ConnectTimeout=15",
	"-o", "SendEnv=LC_ALL",
];
const REMOTE_ENV = { ...process.env, LC_ALL: "C.UTF-8" };

function shellQuote(value: string): string {
	return "'" + value.replace(/'/g, `'\\''`) + "'";
}

class SshError extends Error {
	constructor(readonly exitCode: number, stderr: string) {
		super(`SSH failed (${exitCode}): ${stderr}`);
	}
}

function runRemote(remote: string, script: string, input?: Buffer | string): Promise<Buffer> {
	return new Promise((resolve, reject) => {
		const child = spawn("ssh", [...SSH_OPTIONS, remote, script], {
			stdio: ["pipe", "pipe", "pipe"],
			env: REMOTE_ENV,
		});
		const stdout: Buffer[] = [];
		const stderr: Buffer[] = [];
		child.stdout.on("data", (data) => stdout.push(data));
		child.stderr.on("data", (data) => stderr.push(data));
		// ssh ignores stdin; late writes would EPIPE.
		child.stdin.on("error", () => {});
		child.on("error", reject);
		if (input !== undefined) child.stdin.end(input);
		else child.stdin.end();
		child.on("close", (code) => {
			if (code === 0) resolve(Buffer.concat(stdout));
			else reject(new SshError(code ?? -1, Buffer.concat(stderr).toString()));
		});
	});
}

const delay = (milliseconds: number) => new Promise<void>((resolve) => setTimeout(resolve, milliseconds));

interface SshTarget {
	remote: string;
	remoteCwd: string;
}

let sshMode: SshTarget | null = null;

function requireSshMode(): SshTarget {
	if (!sshMode) throw new Error("ssh mode is not active");
	return sshMode;
}

const localCwd = process.cwd();

function toRemote(path: string): string {
	const target = requireSshMode();
	return path.startsWith(localCwd) ? target.remoteCwd + path.slice(localCwd.length) : path;
}

const encodePath = (path: string) =>
	`path=$(printf %s ${shellQuote(Buffer.from(toRemote(path)).toString("base64"))} | base64 -d)`;

const readCache = new Map<string, { statKey: string; contents: Buffer }>();

const remoteReadOperations: ReadOperations = {
	readFile: async (path) => {
		const cached = readCache.get(path);
		const output = await runRemote(
			requireSshMode().remote,
			// stat key line precedes the file body.
			`${encodePath(path)}; (stat -c '%Y %s %i' "$path" 2>/dev/null || stat -f '%m %z %i' "$path" 2>/dev/null || exit 1) && cat "$path"`,
		);
		const separator = output.indexOf(0x0a);
		const statKey = separator === -1 ? output.toString() : output.subarray(0, separator).toString();
		if (cached && cached.statKey === statKey) return cached.contents;
		const contents = separator === -1 ? Buffer.alloc(0) : output.subarray(separator + 1);
		if (readCache.size >= READ_CACHE_MAX_ENTRIES) {
			const oldest = readCache.keys().next();
			if (oldest.value !== undefined) readCache.delete(oldest.value);
		}
		readCache.set(path, { statKey, contents });
		return contents;
	},
	access: async (path) => {
		await runRemote(requireSshMode().remote, `${encodePath(path)}; test -r "$path"`);
	},
	detectImageMimeType: async (path) => {
		try {
			const result = await runRemote(requireSshMode().remote, `${encodePath(path)}; file --mime-type -b "$path"`);
			const mimeType = result.toString().trim();
			return ["image/jpeg", "image/png", "image/gif", "image/webp"].includes(mimeType) ? mimeType : null;
		} catch (error) {
			if (error instanceof SshError && error.exitCode === SSH_EXIT_CLOSED) throw error;
			return null;
		}
	},
};

const remoteWriteOperations: WriteOperations = {
	writeFile: async (path, content) => {
		const script = [
			encodePath(path),
			`directory=$(dirname "$path")`,
			`mkdir -p "$directory"`,
			`temporary=$(mktemp)`,
			`base64 -d > "$temporary"`,
			`permissions=$(stat -c %a "$path" 2>/dev/null || stat -f %Lp "$path" 2>/dev/null || echo 644)`,
			`chmod "$permissions" "$temporary"`,
			`mv -f "$temporary" "$path"`,
		].join(" && ") + ` || { rm -f "$temporary"; exit 1; }`;
		await runRemote(requireSshMode().remote, script, Buffer.from(content).toString("base64"));
		readCache.delete(path);
	},
	mkdir: async (directory) => {
		await runRemote(requireSshMode().remote, `${encodePath(directory)}; mkdir -p "$path"`);
	},
};

const remoteEditOperations: EditOperations = {
	readFile: remoteReadOperations.readFile,
	writeFile: remoteWriteOperations.writeFile,
	access: remoteReadOperations.access,
};

const remoteBashOperations: BashOperations = {
	exec: (command, cwd, { onData, signal, timeout }) =>
		new Promise((resolve, reject) => {
			const target = requireSshMode();
			const child = spawn("ssh", [...SSH_OPTIONS, target.remote, `cd ${shellQuote(toRemote(cwd))} && ${command}`], {
				stdio: ["ignore", "pipe", "pipe"],
				env: REMOTE_ENV,
			});
			let timedOut = false;
			const killSoftly = () => {
				child.kill("SIGTERM");
				setTimeout(() => child.kill("SIGKILL"), SSH_KILL_ESCALATION_MS).unref();
			};
			const timer = timeout
				? setTimeout(() => {
						timedOut = true;
						killSoftly();
					}, timeout * 1000)
				: undefined;
			child.stdout.on("data", onData);
			child.stderr.on("data", onData);
			child.on("error", (error) => {
				if (timer) clearTimeout(timer);
				reject(error);
			});
			const onAbort = () => killSoftly();
			signal?.addEventListener("abort", onAbort, { once: true });
			child.on("close", (code) => {
				if (timer) clearTimeout(timer);
				signal?.removeEventListener("abort", onAbort);
				if (signal?.aborted) reject(new Error("aborted"));
				else if (timedOut) reject(new Error(`timeout:${timeout}`));
				else resolve({ exitCode: code });
			});
		}),
};

const remoteLsOperations: LsOperations = {
	exists: async (path) => {
		try {
			await runRemote(requireSshMode().remote, `${encodePath(path)}; test -e "$path"`);
			return true;
		} catch (error) {
			if (error instanceof SshError && error.exitCode === 1) return false;
			throw error;
		}
	},
	stat: async (path) => {
		const result = await runRemote(
			requireSshMode().remote,
			`${encodePath(path)}; if test -d "$path"; then echo d; elif test -e "$path"; then echo f; else exit 1; fi`,
		);
		return { isDirectory: () => result.toString().trim() === "d" };
	},
	readdir: async (path) => {
		const result = await runRemote(
			requireSshMode().remote,
			`${encodePath(path)}; find "$path" -mindepth 1 -maxdepth 1 -printf '%f\\n' | LC_ALL=C sort`,
		);
		return result.toString().split("\n").filter(Boolean);
	},
};

const remoteFindOperations: FindOperations = {
	exists: remoteLsOperations.exists,
	glob: async (pattern, searchPath, { ignore, limit }) => {
		const target = requireSshMode();
		const excludes = ignore.map((entry) => `--exclude ${shellQuote(entry.replace(/^\*\*\/?/, ""))}`).join(" ");
		const command = [
			`cd ${shellQuote(target.remoteCwd)}`,
			"fd --absolute-path --hidden",
			`--max-results=${Math.max(1, limit)}`,
			excludes,
			`--glob ${shellQuote(pattern)}`,
			shellQuote(searchPath),
		]
			.filter(Boolean)
			.join(" ");
		try {
			const output = await runRemote(target.remote, command);
			return output.toString().split("\n").filter(Boolean);
		} catch (error) {
			if (error instanceof SshError && error.exitCode === 1) return [];
			throw error;
		}
	},
};

const grepSchema = Type.Object({
	pattern: Type.String({ description: "Search pattern (regex or literal string)" }),
	path: Type.Optional(Type.String({ description: "Directory or file to search (default: current directory)" })),
	glob: Type.Optional(Type.String({ description: "Filter files by glob pattern, e.g. '*.ts'" })),
	ignoreCase: Type.Optional(Type.Boolean({ description: "Case-insensitive search (default: false)" })),
	literal: Type.Optional(Type.Boolean({ description: "Treat pattern as literal string instead of regex" })),
	context: Type.Optional(Type.Number({ description: "Context lines before and after each match (default: 0)" })),
	limit: Type.Optional(Type.Number({ description: "Maximum number of matches (default: 100)" })),
});

type GrepParams = Static<typeof grepSchema>;

function relativeToCwd(remoteCwd: string, path: string): string {
	return path.startsWith(remoteCwd) ? path.slice(remoteCwd.length).replace(/^\/+/, "") : path;
}

function buildRipgrepCommand(params: GrepParams): string {
	const args = ["--json", "--line-number", "--color=never", "--hidden"];
	if (params.ignoreCase) args.push("--ignore-case");
	if (params.literal) args.push("--fixed-strings");
	if (params.glob) args.push("--glob", params.glob);
	if (params.context && params.context > 0) args.push("-C", String(params.context));
	const targetPath = params.path ?? ".";
	return `cd ${shellQuote(requireSshMode().remoteCwd)} && rg ${args.map(shellQuote).join(" ")} -- ${shellQuote(params.pattern)} ${shellQuote(targetPath)} | head -c ${GREP_OUTPUT_LIMIT_BYTES}`;
}

function formatRipgrepJson(
	output: string,
	remoteCwd: string,
	matchLimit: number,
): { lines: string[]; matchCount: number; truncated: boolean } {
	const lines: string[] = [];
	let matchCount = 0;
	let truncated = false;
	for (const raw of output.split("\n")) {
		if (!raw) continue;
		let record: { type?: string; data?: { path?: { text?: string }; line_number?: number; lines?: { text?: string } } };
		try {
			record = JSON.parse(raw);
		} catch {
			// Cap may split the final JSON line.
			truncated = true;
			continue;
		}
		if (record.type !== "match" && record.type !== "context") continue;
		const data = record.data;
		if (!data) continue;
		if (record.type === "match") {
			if (matchCount >= matchLimit) {
				truncated = true;
				continue;
			}
			matchCount++;
		}
		const filePath = relativeToCwd(remoteCwd, data.path?.text ?? "?");
		const lineText = (data.lines?.text ?? "").replace(/\n$/, "");
		lines.push(`${filePath}:${data.line_number ?? 0}: ${lineText}`);
	}
	return { lines, matchCount, truncated };
}

const grepTool: ToolDefinition<typeof grepSchema, undefined> = {
	name: "grep",
	label: "grep",
	description:
		"Search file contents for a pattern on the remote host. Returns matching lines with relative paths and line numbers. Respects .gitignore. Matches are capped at the limit (default 100) and output is hard-capped at 256KB.",
	promptSnippet: "Search file contents for patterns (respects .gitignore)",
	parameters: grepSchema,
	constrainedSampling: { type: "json_schema", strict: "prefer" },
	async execute(_toolCallId, params, signal): Promise<AgentToolResult<undefined>> {
		const target = requireSshMode();
		if (signal?.aborted) throw new Error("aborted");
		const matchLimit = Math.max(1, params.limit ?? 100);
		try {
			const output = await runRemote(target.remote, buildRipgrepCommand(params));
			const { lines, matchCount, truncated } = formatRipgrepJson(output.toString(), target.remoteCwd, matchLimit);
			const notices: string[] = [];
			if (matchCount >= matchLimit) notices.push(`${matchLimit} match limit reached`);
			if (truncated) notices.push("output truncated");
			const body = lines.length ? lines.join("\n") : "No matches found";
			const text = notices.length ? `${body}\n\n[${notices.join(". ")}]` : body;
			return { content: [{ type: "text", text }], details: undefined };
		} catch (error) {
			if (error instanceof SshError && error.exitCode === 1) {
				return { content: [{ type: "text", text: "No matches found" }], details: undefined };
			}
			throw error;
		}
	},
};

const forwardedPorts = new Set<number>();

function codespaceNameFor(remote: string): string | null {
	for (const file of [join(homedir(), ".ssh", "config"), join(homedir(), ".ssh", "codespaces")]) {
		let text: string;
		try {
			text = readFileSync(file, "utf8");
		} catch {
			continue;
		}
		for (const block of text.split(/(?=^Host\s)/m)) {
			if (!/^Host\s/m.test(block)) continue;
			const patterns = block.split("\n", 1)[0].replace(/^Host\s+/, "").split(/\s+/);
			if (!patterns.includes(remote)) continue;
			const codespaceMatch = /-c\s+([A-Za-z0-9_-]+)/.exec(block);
			if (codespaceMatch) return codespaceMatch[1];
		}
	}
	return null;
}

function detectLocalPort(text: string): number | null {
	const match =
		/https?:\/\/(?:localhost|127\.0\.0\.1):(\d{2,5})/i.exec(text) ??
		/listening on[^\n]{0,60}?:(\d{2,5})/i.exec(text);
	if (!match) return null;
	const port = Number(match[1]);
	return port > 0 ? port : null;
}

function forwardDetectedPort(result: AgentToolResult<unknown>, ctx: ExtensionContext): void {
	if (!sshMode) return;
	const port = detectLocalPort(JSON.stringify(result.content ?? []));
	if (!port || forwardedPorts.has(port)) return;
	const codespace = codespaceNameFor(sshMode.remote);
	if (!codespace) {
		ctx.ui.notify(`Server looks like it's on :${port} — forward it with: gh codespace ports forward ${port} -c <NAME>`, "info");
		return;
	}
	forwardedPorts.add(port);
	spawn("gh", ["codespace", "ports", "forward", String(port), "-c", codespace], {
		stdio: "ignore",
		detached: true,
	}).unref();
	ctx.ui.notify(`Forwarded remote :${port} → http://localhost:${port}`, "info");
}

async function resolveTarget(flag: string): Promise<SshTarget> {
	const separator = flag.indexOf(":");
	const remote = separator === -1 ? flag : flag.slice(0, separator);
	const remoteCwd = separator === -1
		? (await runRemote(remote, "pwd")).toString().trim()
		: flag.slice(separator + 1);
	try {
		await runRemote(remote, "true");
	} catch (error) {
		if (!(error instanceof SshError && error.exitCode === SSH_EXIT_CLOSED)) throw error;
		await delay(SSH_RETRY_DELAY_MS);
		await runRemote(remote, "true");
	}
	return { remote, remoteCwd };
}

const toolDefinitions = () => ({
	read: createReadToolDefinition(localCwd, { operations: remoteReadOperations }),
	write: createWriteToolDefinition(localCwd, { operations: remoteWriteOperations }),
	edit: createEditToolDefinition(localCwd, { operations: remoteEditOperations }),
	bash: createBashToolDefinition(localCwd, { operations: remoteBashOperations }),
	ls: createLsToolDefinition(localCwd, { operations: remoteLsOperations }),
	find: createFindToolDefinition(localCwd, { operations: remoteFindOperations }),
});

export default function (pi: ExtensionAPI) {
	pi.registerFlag("ssh", { description: "SSH remote: user@host or user@host:/path", type: "string" });

	pi.on("session_start", (_event) => {
		const flag = pi.getFlag("ssh");
		if (!flag) return;
		const defs = toolDefinitions();
		pi.registerTool(defs.read);
		pi.registerTool(defs.write);
		pi.registerTool(defs.edit);
		pi.registerTool(defs.ls);
		pi.registerTool(defs.find);
		pi.registerTool(grepTool);
		pi.registerTool({
			...defs.bash,
			execute: async (toolCallId, params, signal, onUpdate, ctx) => {
				const result = await defs.bash.execute(toolCallId, params, signal, onUpdate, ctx);
				if (signal && !signal.aborted) forwardDetectedPort(result, ctx);
				return result;
			},
		});
	});

	pi.on("user_bash", (): UserBashEventResult | undefined => {
		if (!sshMode) return undefined;
		return { operations: remoteBashOperations };
	});

	pi.on("before_agent_start", async (event, ctx) => {
		if (!sshMode) {
			const flag = pi.getFlag("ssh");
			if (typeof flag !== "string") return;
			try {
				sshMode = await resolveTarget(flag);
			} catch (error) {
				ctx.ui.notify(`SSH connect failed: ${(error as Error).message}`, "error");
				return;
			}
		}
		const target = sshMode;
		if (!target) return;
		ctx.ui.setStatus("ssh", ctx.ui.theme.fg("accent", `SSH: ${target.remote}:${target.remoteCwd}`));
		ctx.ui.notify(`SSH mode: ${target.remote}:${target.remoteCwd}`, "info");
		event.systemPromptOptions.cwd = target.remoteCwd;
		const guideline = `All file and shell tools execute on ${target.remote}; paths are remote.`;
		const guidelines = (event.systemPromptOptions.promptGuidelines ??= []);
		if (!guidelines.includes(guideline)) guidelines.push(guideline);
	});
}
