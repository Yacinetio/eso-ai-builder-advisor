import { test } from "node:test";
import assert from "node:assert/strict";
import { AnthropicProvider, GeminiProvider } from "../src/ai/native.js";
import { createEnvProvider, DEFAULT_MODELS } from "../src/ai/client.js";

const messages = [
  { role: "system" as const, content: "SYS" },
  { role: "user" as const, content: "BUILD" },
];

function recordingFetch(reply: unknown) {
  const calls: Array<{ url: string; headers: Record<string, string>; body: any }> = [];
  const impl = (async (url: string, init: RequestInit) => {
    calls.push({ url, headers: init.headers as Record<string, string>, body: JSON.parse(String(init.body)) });
    return new Response(JSON.stringify(reply));
  }) as unknown as typeof fetch;
  return { calls, impl };
}

test("Anthropic provider sends the system prompt separately and reads text and usage", async () => {
  const { calls, impl } = recordingFetch({
    content: [{ type: "text", text: '{"a":' }, { type: "text", text: "1}" }],
    usage: { input_tokens: 10, output_tokens: 4 },
  });
  const provider = new AnthropicProvider({ apiKey: "k", model: "claude-x", fetchImpl: impl });
  const result = await provider.complete(messages);
  assert.deepEqual(result, { content: '{"a":1}', usage: { promptTokens: 10, completionTokens: 4 } });
  assert.equal(calls[0]!.url, "https://api.anthropic.com/v1/messages");
  assert.equal(calls[0]!.headers["x-api-key"], "k");
  assert.equal(calls[0]!.body.system, "SYS");
  assert.deepEqual(calls[0]!.body.messages, [{ role: "user", content: "BUILD" }]);
  assert.ok(calls[0]!.body.max_tokens > 0);
});

test("Gemini provider maps roles and requests JSON output", async () => {
  const { calls, impl } = recordingFetch({
    candidates: [{ content: { parts: [{ text: "{}" }] } }],
    usageMetadata: { promptTokenCount: 7, candidatesTokenCount: 3 },
  });
  const provider = new GeminiProvider({ apiKey: "g", model: "gemini-x", fetchImpl: impl });
  const result = await provider.complete([...messages, { role: "assistant", content: "A" }]);
  assert.deepEqual(result, { content: "{}", usage: { promptTokens: 7, completionTokens: 3 } });
  assert.match(calls[0]!.url, /\/v1beta\/models\/gemini-x:generateContent$/);
  assert.equal(calls[0]!.headers["x-goog-api-key"], "g");
  assert.equal(calls[0]!.body.systemInstruction.parts[0].text, "SYS");
  assert.deepEqual(calls[0]!.body.contents.map((c: any) => c.role), ["user", "model"]);
  assert.equal(calls[0]!.body.generationConfig.responseMimeType, "application/json");
});

test("native providers report HTTP errors and empty replies", async () => {
  const failing = (async () => new Response("bad key", { status: 401 })) as unknown as typeof fetch;
  await assert.rejects(new AnthropicProvider({ apiKey: "k", model: "m", fetchImpl: failing }).complete(messages), /Anthropic returned HTTP 401/);
  const empty = recordingFetch({ candidates: [] });
  await assert.rejects(new GeminiProvider({ apiKey: "k", model: "m", fetchImpl: empty.impl }).complete(messages), /empty response/);
});

test("environment variables select the AI provider", () => {
  const generic = "openrouter/auto";
  assert.equal(createEnvProvider(generic, false, {}), null);
  assert.equal(createEnvProvider(generic, false, { ANTHROPIC_API_KEY: "a" })?.name, "Anthropic");
  assert.equal(createEnvProvider(generic, false, { ANTHROPIC_API_KEY: "a" })?.model, DEFAULT_MODELS.anthropic);
  assert.equal(createEnvProvider("my-model", false, { GOOGLE_API_KEY: "g" })?.model, "my-model");
  assert.equal(createEnvProvider(generic, false, { GEMINI_API_KEY: "g" })?.name, "Gemini");
  assert.equal(createEnvProvider(generic, false, { OPENAI_API_KEY: "o" })?.name, "OpenAI");
  // An OpenRouter sign-in wins unless a provider is forced.
  assert.equal(createEnvProvider(generic, true, { OPENAI_API_KEY: "o" }), null);
  assert.equal(createEnvProvider(generic, true, { AIBA_PROVIDER: "openai", OPENAI_API_KEY: "o" })?.name, "OpenAI");
  // A forced provider without a key is not usable; Ollama needs none.
  assert.equal(createEnvProvider(generic, false, { AIBA_PROVIDER: "anthropic" }), null);
  const ollama = createEnvProvider(generic, false, { AIBA_PROVIDER: "ollama", OLLAMA_HOST: "10.0.0.5:11434" });
  assert.equal(ollama?.name, "Ollama");
  assert.equal(ollama?.model, DEFAULT_MODELS.ollama);
});
