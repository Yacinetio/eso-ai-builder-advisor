import type { Credentials } from "../auth/credentials.js";
import type { ChatMessage } from "./prompt.js";

export interface AiProvider {
  readonly name: string;
  readonly model: string;
  complete(messages: ChatMessage[]): Promise<string>;
}

export interface OpenAICompatibleOptions {
  name: string;
  baseUrl: string;
  apiKey?: string;
  model: string;
  headers?: Record<string, string>;
  timeoutMs?: number;
  fetchImpl?: typeof fetch;
}

/** Works with OpenRouter, OpenAI and local OpenAI-compatible servers (Ollama, LM Studio). */
export class OpenAICompatibleProvider implements AiProvider {
  readonly name: string;
  readonly model: string;

  constructor(private readonly options: OpenAICompatibleOptions) {
    this.name = options.name;
    this.model = options.model;
  }

  async complete(messages: ChatMessage[]): Promise<string> {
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
      }),
      signal: AbortSignal.timeout(timeoutMs),
    });

    const body = await response.text();
    if (!response.ok) {
      throw new Error(`${this.name} returned HTTP ${response.status}: ${body.slice(0, 300)}`);
    }
    const json = JSON.parse(body) as { choices?: Array<{ message?: { content?: string } }>; model?: string };
    const content = json.choices?.[0]?.message?.content;
    if (!content) throw new Error(`${this.name} returned an empty response`);
    return content;
  }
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
  if (process.env.OPENAI_API_KEY && !credentials) {
    return new OpenAICompatibleProvider({
      name: "OpenAI",
      baseUrl: "https://api.openai.com/v1",
      apiKey: process.env.OPENAI_API_KEY,
      model: model === "openrouter/auto" ? "gpt-4o-mini" : model,
    });
  }
  if (credentials?.provider === "openrouter") {
    return new OpenAICompatibleProvider({
      name: "OpenRouter",
      baseUrl: "https://openrouter.ai/api/v1",
      apiKey: credentials.apiKey,
      model,
      headers: {
        "HTTP-Referer": "https://github.com/eso-ai-build-advisor",
        "X-Title": "ESO AI Build Advisor",
      },
    });
  }
  return null;
}
