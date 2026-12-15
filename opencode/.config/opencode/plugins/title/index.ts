import { Plugin } from "@opencode/plugin";

/**
 * Session titler that mirrors OpenCode's built-in title path.
 *
 * The built-in title request is tool-less, and the free tier rejects that
 * request shape. This plugin reuses the exact built-in title agent and the
 * exact user message OpenCode already prepared for the title hook, but runs
 * the generation through a temporary session so tools are present and the
 * free tier accepts it.
 *
 * If that fails, it falls back to a deterministic title from the first
 * message. Remove this directory to return to the stock behavior.
 */

function textOf(message: any): string {
  if (!message) return "";
  if (typeof message.content === "string") return message.content;
  if (!Array.isArray(message.content)) return "";
  return message.content
    .filter((part: any) => part?.type === "text" && typeof part.text === "string")
    .map((part: any) => part.text)
    .join(" ");
}

function unwrap(text: string): string {
  const message = text.match(/<message>([\s\S]*?)<\/message>/i);
  if (message) return message[1];
  const conversation = text.match(/<conversation>([\s\S]*?)<\/conversation>/i);
  if (conversation) {
    const original = conversation[1].match(/Original request:\s*([\s\S]*?)(?:\nRecent conversation:|$)/i);
    return original ? original[1] : conversation[1];
  }
  return text;
}

const LEAD =
  /^(?:please\s+)?(?:(?:can|could|would)\s+you\s+|i\s+(?:need|want)\s+(?:you\s+)?to\s+|help\s+me\s+)?(?:explain|describe|tell\s+me\s+about|walk\s+me\s+through|summari[sz]e|show\s+me|give\s+me)\s+/i;

const TRAILING_STOPWORDS = new Set([
  "a", "an", "and", "are", "as", "at", "be", "by", "can", "do", "does", "for",
  "from", "how", "i", "in", "is", "it", "of", "on", "or", "that", "the", "this",
  "to", "was", "we", "what", "when", "where", "which", "why", "with", "you",
]);

const CLAUSE_BREAK = new Set([
  "and", "are", "because", "but", "can", "could", "did", "do", "does", "if",
  "is", "or", "should", "so", "that", "to", "was", "were", "when", "where",
  "which", "who", "whom", "whose", "will", "would",
]);

function cleanTitle(input: string): string {
  const line = input
    .split("\n")
    .map((part) => part.trim())
    .find(Boolean) ?? "";
  let title = line
    .replace(/^title\s*:\s*/i, "")
    .replace(/^["'`]+|["'`]+$/g, "")
    .replace(/[.!?]+$/g, "")
    .trim();
  if (title.length > 60) title = title.slice(0, 57).trimEnd() + "...";
  return title;
}

function fallbackTitle(input: string): string {
  let value = unwrap(input)
    .replace(/```[\s\S]*?```/g, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/https?:\/\/\S+/g, " ")
    .replace(/[*_`#>~]/g, " ")
    .replace(/\s+/g, " ")
    .trim();

  value = value.replace(LEAD, "");
  value = value.replace(/^what\s+(?:is|are|does|do)\s+/i, "");
  value = value.replace(/^what\s+(?:a|an|the)\s+/i, "");
  value = value.replace(/^how\s+(?:do|does|is|are|to)\s+/i, "");
  value = value.replace(/\s+(?:in|with)\s+(?:one|a)\s+(?:sentence|paragraph|line|few words)\.?$/i, "");
  value = value.replace(/\s+(?:please|thanks|thank you)\.?$/i, "");

  const sentence = value.split(/(?<=[.!?])\s/)[0] ?? value;
  const words = sentence
    .replace(/[.!?]+$/g, "")
    .replace(/^(?:a|an|the)\s+/i, "")
    .trim()
    .split(" ")
    .filter(Boolean);

  const kept: string[] = [];
  for (const word of words) {
    if (kept.length >= 6) break;
    if (kept.length >= 2 && CLAUSE_BREAK.has(word.toLowerCase())) break;
    kept.push(word);
  }
  while (kept.length > 1 && TRAILING_STOPWORDS.has(kept[kept.length - 1].toLowerCase())) {
    kept.pop();
  }

  let title = kept.join(" ");
  if (title.length > 60) title = title.slice(0, 57).trimEnd() + "...";
  if (!title) return "";
  return title.charAt(0).toUpperCase() + title.slice(1);
}

export default Plugin.define({
  id: "title.local",
  async setup(ctx) {
    const registration = await ctx.session.hook("title", async (event: any) => {
      if (event.result !== undefined) return;

      const messages: any[] = event.messages ?? [];
      const exact = messages.map(textOf).join("\n").trim();
      if (!exact) return;

      let temporary: string | undefined;
      try {
        const existing: any = await ctx.session.get({ sessionID: event.sessionID });
        const created: any = await ctx.session.create({
          agent: "title",
          // Use the session's own model. The title agent's default small model
          // is a paid model on this account and fails before answering.
          model: existing?.model ?? event.model,
          location: existing?.location,
          // The title agent denies every tool by default. Allow only read so
          // the request still carries a tool definition without exposing
          // write/edit/shell to the titling model.
          permissions: [
            { action: "*", resource: "*", effect: "deny" },
            { action: "read", resource: "*", effect: "allow" },
          ],
        });
        temporary = created?.id ?? created?.data?.id;
        if (!temporary) throw new Error("temporary title session was not created");

        const timeout = new Promise<never>((_, reject) => {
          setTimeout(() => reject(new Error("title generation timed out")), 25_000);
        });
        const generated: any = await Promise.race([
          ctx.session.generate({ sessionID: temporary, prompt: exact }),
          timeout,
        ]);
        const text = typeof generated === "string" ? generated : generated?.text;
        const title = typeof text === "string" ? cleanTitle(text) : "";
        if (title && title.length >= 2 && !/^new session$/i.test(title)) {
          event.result = title;
          return;
        }
      } catch (error) {
        console.warn("[title.local] built-in title generation failed, using fallback:", error);
      } finally {
        if (temporary) {
          await Promise.resolve(ctx.session.remove({ sessionID: temporary })).catch(() => {});
        }
      }

      const fallback = fallbackTitle(exact);
      if (fallback) event.result = fallback;
    });
    return () => registration.dispose();
  },
});
