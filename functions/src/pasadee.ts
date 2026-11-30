/** Pure helpers for the Pasadee callables (no firebase imports). */

export class PasadeeRequestError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "PasadeeRequestError";
  }
}

export class PasadeeUpstreamError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "PasadeeUpstreamError";
  }
}

export type ChatRole = "system" | "user" | "assistant";
export interface ChatMessage {
  role: ChatRole;
  content: string;
}
export interface ChatRequest {
  messages: ChatMessage[];
  maxTokens: number;
  temperature: number;
}
export type EmbedBackend = "wangchanberta" | "openai";

const MAX_MESSAGES = 60;
const MAX_SYSTEM_CHARS = 12000;
const MAX_TURN_CHARS = 8000;
const MAX_TOTAL_CHARS = 40000;
const MAX_EMBED_CHARS = 4000;

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

export function validateChatRequest(data: unknown): ChatRequest {
  if (!isRecord(data)) throw new PasadeeRequestError("Expected an object.");
  const raw = data.messages;
  if (!Array.isArray(raw) || raw.length < 1 || raw.length > MAX_MESSAGES) {
    throw new PasadeeRequestError(`messages must be an array of 1..${MAX_MESSAGES}.`);
  }
  const messages: ChatMessage[] = [];
  let total = 0;
  let hasUser = false;
  for (const m of raw) {
    if (!isRecord(m)) throw new PasadeeRequestError("Each message must be an object.");
    const { role, content } = m;
    if (role !== "system" && role !== "user" && role !== "assistant") {
      throw new PasadeeRequestError("Invalid message role.");
    }
    if (typeof content !== "string" || content.length === 0) {
      throw new PasadeeRequestError("Message content must be a non-empty string.");
    }
    const limit = role === "system" ? MAX_SYSTEM_CHARS : MAX_TURN_CHARS;
    if (content.length > limit) {
      throw new PasadeeRequestError(`${role} message exceeds ${limit} characters.`);
    }
    total += content.length;
    if (role === "user") hasUser = true;
    messages.push({ role, content });
  }
  if (total > MAX_TOTAL_CHARS) {
    throw new PasadeeRequestError(`Total content exceeds ${MAX_TOTAL_CHARS} characters.`);
  }
  if (!hasUser) throw new PasadeeRequestError("At least one user message is required.");

  const maxTokens = data.maxTokens ?? 1024;
  if (!Number.isInteger(maxTokens) || (maxTokens as number) < 1 || (maxTokens as number) > 2048) {
    throw new PasadeeRequestError("maxTokens must be an integer 1..2048.");
  }
  const temperature = data.temperature ?? 0.4;
  if (
    typeof temperature !== "number" ||
    !Number.isFinite(temperature) ||
    temperature < 0 ||
    temperature > 1
  ) {
    throw new PasadeeRequestError("temperature must be a number 0..1.");
  }
  return { messages, maxTokens: maxTokens as number, temperature };
}

export function buildTyphoonBody(req: ChatRequest, model: string) {
  return {
    model,
    messages: req.messages,
    max_tokens: req.maxTokens,
    temperature: req.temperature,
  };
}

export function parseTyphoonReply(json: unknown): string {
  const choices = isRecord(json) ? json.choices : undefined;
  const first = Array.isArray(choices) ? choices[0] : undefined;
  const message = isRecord(first) ? first.message : undefined;
  const content = isRecord(message) ? message.content : undefined;
  if (typeof content !== "string" || content.trim().length === 0) {
    throw new PasadeeUpstreamError("Unexpected Typhoon response shape.");
  }
  return content;
}

export function validateEmbedRequest(data: unknown): { text: string; backend: EmbedBackend } {
  if (!isRecord(data)) throw new PasadeeRequestError("Expected an object.");
  if (typeof data.text !== "string") throw new PasadeeRequestError("text must be a string.");
  const text = data.text.trim();
  if (text.length < 1 || text.length > MAX_EMBED_CHARS) {
    throw new PasadeeRequestError(`text must be 1..${MAX_EMBED_CHARS} characters.`);
  }
  if (data.backend !== "wangchanberta" && data.backend !== "openai") {
    throw new PasadeeRequestError("backend must be 'wangchanberta' or 'openai'.");
  }
  return { text, backend: data.backend };
}

/** Mean-pool a HuggingFace feature-extraction result ([1, seq, hidden] or [seq, hidden]). */
export function meanPoolHf(raw: unknown): number[] {
  if (!Array.isArray(raw) || raw.length === 0) {
    throw new PasadeeUpstreamError("Unexpected HuggingFace response shape");
  }
  const first: unknown = raw[0];
  const seq: unknown[] =
    Array.isArray(first) && first.length > 0 && Array.isArray(first[0])
      ? (first as unknown[])
      : raw;
  if (seq.length === 0 || !Array.isArray(seq[0])) {
    throw new PasadeeUpstreamError("Empty embedding sequence");
  }
  const hidden = (seq[0] as unknown[]).length;
  if (hidden === 0) throw new PasadeeUpstreamError("Empty embedding vector");
  const pooled = new Array<number>(hidden).fill(0);
  for (const row of seq) {
    if (!Array.isArray(row) || row.length < hidden) {
      throw new PasadeeUpstreamError("Ragged embedding sequence");
    }
    for (let i = 0; i < hidden; i++) {
      const v = row[i];
      if (typeof v !== "number" || !Number.isFinite(v)) {
        throw new PasadeeUpstreamError("Non-numeric embedding value");
      }
      pooled[i] += v;
    }
  }
  for (let i = 0; i < hidden; i++) pooled[i] /= seq.length;
  return pooled;
}

export function parseOpenAiEmbedding(json: unknown): number[] {
  const data = isRecord(json) ? json.data : undefined;
  const first = Array.isArray(data) ? data[0] : undefined;
  const emb = isRecord(first) ? first.embedding : undefined;
  if (
    !Array.isArray(emb) ||
    emb.length === 0 ||
    !emb.every((v) => typeof v === "number" && Number.isFinite(v))
  ) {
    throw new PasadeeUpstreamError("Unexpected OpenAI embedding response shape.");
  }
  return emb as number[];
}

/** False for undefined, blank, or the "unset" sentinel stored in Secret Manager. */
export function isSecretConfigured(value: string | undefined): boolean {
  if (value === undefined) return false;
  const v = value.trim();
  return v !== "" && v !== "unset";
}
