import type { EsoPaths } from "./config.js";
import { buildMessages } from "./ai/prompt.js";
import { parseAnalysis } from "./ai/schema.js";
import type { AiProvider } from "./ai/client.js";
import { readLatestRequest, readResponse, writeResponse, type AddonResponse } from "./bridge.js";

export interface ProcessResult {
  outcome: "no-request" | "already-handled" | "done" | "error" | "no-provider";
  requestId?: string;
  response?: AddonResponse;
}

const now = () => Math.floor(Date.now() / 1000);

/**
 * Reads the newest request from SavedVariables and, if it has not been answered yet,
 * asks the AI and writes the result to the addon's Data/Response.lua.
 */
export async function processLatestRequest(
  paths: EsoPaths,
  provider: AiProvider | null,
  options: { force?: boolean; log?: (msg: string) => void } = {},
): Promise<ProcessResult> {
  const log = options.log ?? (() => {});
  const request = readLatestRequest(paths);
  if (!request) return { outcome: "no-request" };

  const existing = readResponse(paths);
  if (!options.force && existing?.requestId === request.id && existing.state !== "analyzing") {
    return { outcome: "already-handled", requestId: request.id };
  }

  if (!provider) {
    const response: AddonResponse = {
      requestId: request.id,
      state: "error",
      generatedAt: now(),
      error: "The companion is not connected to an AI provider. Press Connect AI.",
    };
    writeResponse(paths, response);
    return { outcome: "no-provider", requestId: request.id, response };
  }

  const character = request.character ?? {};
  log(`Analyzing ${String(character.name ?? "character")} (request ${request.id}) with ${provider.name} / ${provider.model}...`);
  writeResponse(paths, { requestId: request.id, state: "analyzing", generatedAt: now(), provider: provider.name, model: provider.model });

  try {
    const raw = await provider.complete(buildMessages(request));
    const analysis = parseAnalysis(raw);
    const response: AddonResponse = {
      requestId: request.id,
      state: "done",
      generatedAt: now(),
      provider: provider.name,
      model: provider.model,
      ...analysis,
    };
    writeResponse(paths, response);
    return { outcome: "done", requestId: request.id, response };
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    const response: AddonResponse = {
      requestId: request.id,
      state: "error",
      generatedAt: now(),
      provider: provider.name,
      model: provider.model,
      error: message.slice(0, 300),
    };
    writeResponse(paths, response);
    return { outcome: "error", requestId: request.id, response };
  }
}
