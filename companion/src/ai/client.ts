import type { Credentials } from "../auth/credentials.js";
import { DEFAULT_MODEL } from "../config.js";
import { AnthropicProvider, GeminiProvider } from "./native.js";
import type { ChatMessage } from "./prompt.js";

export interface TokenUsage {
  promptTokens: number;
  completionTokens: number;
  /** Price in USD when the provider reports it (OpenRouter does). */
  costUsd?: number;
}

export interface AiCompletion {
  content: string;
  usage?: TokenUsage;
}

export interface AiProvider {
  readonly name: string;
  readonly model: string;
  complete(messages: ChatMessage[]): Promise<string | AiCompletion>;
}

export interface OpenAICompatibleOptions {
  name: string;
  baseUrl: string;
  apiKey?: string;
  model: string;
  headers?: Record<string, string>;
  /** Extra JSON body fields, e.g. OpenRouter's `usage: { include: true }`. */
  extraBody?: Record<string, unknown>;
  timeoutMs?: number;
  fetchImpl?: typeof fetch;
}

function parseUsage(raw: unknown): TokenUsage | undefined {
  if (typeof raw !== "object" || raw === null) return undefined;
  const usage = raw as Record<string, unknown>;
  const prompt = usage.prompt_tokens;
  const completion = usage.completion_tokens;
  if (typeof prompt !== "number" || typeof completion !== "number") return undefined;
  const cost = usage.cost;
  return { promptTokens: prompt, completionTokens: completion, ...(typeof cost === "number" ? { costUsd: cost } : {}) };
}

/** Works with OpenRouter, OpenAI and local OpenAI-compatible servers (Ollama, LM Studio). */
export class OpenAICompatibleProvider implements AiProvider {
  readonly name: string;
  readonly model: string;

  constructor(private readonly options: OpenAICompatibleOptions) {
    this.name = options.name;
    this.model = options.model;
  }

  async complete(messages: ChatMessage[]): Promise<AiCompletion> {
    const { baseUrl, apiKey, headers, timeoutMs = 180_000, fetchImpl = fetch } = this.options;
    const response = await fetchImpl(`${baseUrl.replace(/\/$/, "")}/chat/completions`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(apiKey ? { Authorization: `Bearer ${apiKey}` } : {}),
        ...headers,
      },
      body: JSON.stringify({
        model: this.model,
        messages,
        temperature: 0.4,
        response_format: { type: "json_object" },
        ...this.options.extraBody,
      }),
      signal: AbortSignal.timeout(timeoutMs),
    });

    const body = await response.text();
    if (!response.ok) {
      throw new Error(`${this.name} returned HTTP ${response.status}: ${body.slice(0, 300)}`);
    }
    const json = JSON.parse(body) as { choices?: Array<{ message?: { content?: string } }>; model?: string; usage?: unknown };
    const content = json.choices?.[0]?.message?.content;
    if (!content) throw new Error(`${this.name} returned an empty response`);
    return { content, usage: parseUsage(json.usage) };
  }
}

export const DEFAULT_MODELS = {
  openai: "gpt-4o-mini",
  anthropic: "claude-sonnet-4-5",
  gemini: "gemini-2.5-flash",
  ollama: "llama3.1",
} as const;

export type EnvProviderId = keyof typeof DEFAULT_MODELS;

// The generic default means "the user did not choose a model", so each provider uses its own default.
const modelFor = (provider: EnvProviderId, model: string) => (model === DEFAULT_MODEL ? DEFAULT_MODELS[provider] : model);

/**
 * Providers configured through environment variables:
 *  - AIBA_PROVIDER=openai|anthropic|gemini|ollama picks one explicitly;
 *  - otherwise a key in OPENAI_API_KEY / ANTHROPIC_API_KEY / GEMINI_API_KEY (or GOOGLE_API_KEY) selects it,
 *    unless an OpenRouter sign-in exists (it wins when nothing is forced).
 * Ollama needs no key; OLLAMA_HOST overrides http://localhost:11434.
 */
export function createEnvProvider(model: string, hasCredentials: boolean, env: NodeJS.ProcessEnv = process.env): AiProvider | null {
  const forced = (env.AIBA_PROVIDER ?? "").trim().toLowerCase();
  const keys = {
    openai: env.OPENAI_API_KEY,
    anthropic: env.ANTHROPIC_API_KEY,
    gemini: env.GEMINI_API_KEY ?? env.GOOGLE_API_KEY,
  };
  let choice: EnvProviderId | null = null;
  if (forced in DEFAULT_MODELS) choice = forced as EnvProviderId;
  else if (!hasCredentials) choice = (["openai", "anthropic", "gemini"] as const).find((id) => keys[id]) ?? null;
  if (!choice) return null;

  if (choice === "ollama") {
    const host = (env.OLLAMA_HOST ?? "http://localhost:11434").replace(/\/$/, "");
    return new OpenAICompatibleProvider({
      name: "Ollama",
      baseUrl: `${/^https?:\/\//.test(host) ? host : `http://${host}`}/v1`,
      model: modelFor("ollama", model),
      timeoutMs: 600_000,
    });
  }
  const apiKey = keys[choice];
  if (!apiKey) return null;
  if (choice === "anthropic") return new AnthropicProvider({ apiKey, model: modelFor("anthropic", model) });
  if (choice === "gemini") return new GeminiProvider({ apiKey, model: modelFor("gemini", model) });
  return new OpenAICompatibleProvider({
    name: "OpenAI",
    baseUrl: "https://api.openai.com/v1",
    apiKey,
    model: modelFor("openai", model),
  });
}

export function createProvider(credentials: Credentials | null, model: string): AiProvider | null {
  if (process.env.AIBA_BASE_URL) {
    return new OpenAICompatibleProvider({
      name: "Custom endpoint",
      baseUrl: process.env.AIBA_BASE_URL,
      apiKey: process.env.AIBA_API_KEY,
      model,
    });
  }
  const fromEnv = createEnvProvider(model, credentials !== null);
  if (fromEnv) return fromEnv;
  if (credentials?.provider === "openrouter") {
    return new OpenAICompatibleProvider({
      name: "OpenRouter",
      baseUrl: "https://openrouter.ai/api/v1",
      apiKey: credentials.apiKey,
      model,
      extraBody: { usage: { include: true } },
      headers: {
        "HTTP-Referer": "https://github.com/eso-ai-build-advisor",
        "X-Title": "ESO AI Build Advisor",
      },
    });
  }
  return null;
}
