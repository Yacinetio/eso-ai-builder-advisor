import type { AiCompletion, AiProvider } from "./client.js";
import type { ChatMessage } from "./prompt.js";

export interface NativeProviderOptions {
  apiKey: string;
  model: string;
  baseUrl?: string;
  timeoutMs?: number;
  fetchImpl?: typeof fetch;
}

async function postJson(
  name: string,
  url: string,
  headers: Record<string, string>,
  payload: unknown,
  options: NativeProviderOptions,
): Promise<Record<string, any>> {
  const { timeoutMs = 180_000, fetchImpl = fetch } = options;
  const response = await fetchImpl(url, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...headers },
    body: JSON.stringify(payload),
    signal: AbortSignal.timeout(timeoutMs),
  });
  const body = await response.text();
  if (!response.ok) throw new Error(`${name} returned HTTP ${response.status}: ${body.slice(0, 300)}`);
  return JSON.parse(body) as Record<string, any>;
}

const number = (value: unknown): number | undefined => (typeof value === "number" ? value : undefined);

/** Anthropic Messages API (the system prompt is a top-level field, not a message). */
export class AnthropicProvider implements AiProvider {
  readonly name = "Anthropic";
  readonly model: string;

  constructor(private readonly options: NativeProviderOptions) {
    this.model = options.model;
  }

  async complete(messages: ChatMessage[]): Promise<AiCompletion> {
    const base = (this.options.baseUrl ?? "https://api.anthropic.com").replace(/\/$/, "");
    const system = messages.filter((m) => m.role === "system").map((m) => m.content).join("\n\n");
    const json = await postJson(
      this.name,
      `${base}/v1/messages`,
      { "x-api-key": this.options.apiKey, "anthropic-version": "2023-06-01" },
      {
        model: this.model,
        max_tokens: 4096,
        temperature: 0.4,
        ...(system ? { system } : {}),
        messages: messages.filter((m) => m.role !== "system").map((m) => ({ role: m.role, content: m.content })),
      },
      this.options,
    );
    const content = (Array.isArray(json.content) ? json.content : [])
      .filter((block: any) => block?.type === "text" && typeof block.text === "string")
      .map((block: any) => block.text as string)
      .join("");
    if (!content) throw new Error(`${this.name} returned an empty response`);
    const prompt = number(json.usage?.input_tokens);
    const completion = number(json.usage?.output_tokens);
    return {
      content,
      usage: prompt !== undefined && completion !== undefined ? { promptTokens: prompt, completionTokens: completion } : undefined,
    };
  }
}

/** Google Gemini generateContent API. */
export class GeminiProvider implements AiProvider {
  readonly name = "Gemini";
  readonly model: string;

  constructor(private readonly options: NativeProviderOptions) {
    this.model = options.model;
  }

  async complete(messages: ChatMessage[]): Promise<AiCompletion> {
    const base = (this.options.baseUrl ?? "https://generativelanguage.googleapis.com").replace(/\/$/, "");
    const system = messages.filter((m) => m.role === "system").map((m) => m.content).join("\n\n");
    const json = await postJson(
      this.name,
      `${base}/v1beta/models/${encodeURIComponent(this.model)}:generateContent`,
      { "x-goog-api-key": this.options.apiKey },
      {
        ...(system ? { systemInstruction: { parts: [{ text: system }] } } : {}),
        contents: messages
          .filter((m) => m.role !== "system")
          .map((m) => ({ role: m.role === "assistant" ? "model" : "user", parts: [{ text: m.content }] })),
        generationConfig: { temperature: 0.4, responseMimeType: "application/json" },
      },
      this.options,
    );
    const parts: any[] = json.candidates?.[0]?.content?.parts ?? [];
    const content = parts.map((part) => (typeof part?.text === "string" ? part.text : "")).join("");
    if (!content) throw new Error(`${this.name} returned an empty response`);
    const prompt = number(json.usageMetadata?.promptTokenCount);
    const completion = number(json.usageMetadata?.candidatesTokenCount);
    return {
      content,
      usage: prompt !== undefined && completion !== undefined ? { promptTokens: prompt, completionTokens: completion } : undefined,
    };
  }
}
