import type { EsoPaths } from "./config.js";
import { buildFollowUpMessages, buildMessages } from "./ai/prompt.js";
import { attachCurrentStats, parseAnalysis } from "./ai/schema.js";
import type { AiProvider, TokenUsage } from "./ai/client.js";
import { readLatestRequest, readResponse, writeResponse, type AddonResponse, type BuildRequest } from "./bridge.js";

export interface ProcessResult {
  outcome: "no-request" | "already-handled" | "done" | "error" | "no-provider";
  requestId?: string;
  response?: AddonResponse;
}

export type ProviderSource = AiProvider | null | ((request: BuildRequest) => AiProvider | null);

const now = () => Math.floor(Date.now() / 1000);
const MAX_FOLLOW_UPS = 30;

function addUsage(a: TokenUsage | undefined, b: TokenUsage | undefined): TokenUsage | undefined {
  if (!a || !b) return b ?? a;
  const costUsd = a.costUsd !== undefined && b.costUsd !== undefined ? a.costUsd + b.costUsd : undefined;
  return {
    promptTokens: a.promptTokens + b.promptTokens,
    completionTokens: a.completionTokens + b.completionTokens,
    ...(costUsd !== undefined ? { costUsd } : {}),
  };
}

/** Model name picked in the addon: a single short token, never trusted for anything but the API model field. */
export function sanitizeModel(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const model = value.trim();
  return /^[\w.:/@+-]{1,100}$/.test(model) ? model : undefined;
}

async function processFollowUp(
  paths: EsoPaths,
  request: BuildRequest,
  provider: AiProvider,
  base: AddonResponse | null,
  log: (msg: string) => void,
): Promise<ProcessResult> {
  const followUp = request.followUp!;
  if (!base || base.state === "error" || !base.suggestions?.length) {
    const response: AddonResponse = {
      requestId: request.id,
      state: "error",
      generatedAt: now(),
      error: "There is no earlier analysis to ask about. Run a full analysis first.",
    };
    writeResponse(paths, response);
    return { outcome: "error", requestId: request.id, response };
  }

  const baseRequestId = base.baseRequestId ?? base.requestId;
  const kept: AddonResponse = { ...base, requestId: request.id, baseRequestId };
  delete kept.followUpError;
  log(`Follow-up (${followUp.kind}) on suggestion ${followUp.index} with ${provider.name} / ${provider.model}...`);
  writeResponse(paths, { ...kept, state: "analyzing", generatedAt: now() });

  try {
    const completion = await provider.complete(buildFollowUpMessages(request, base, followUp));
    const { content, usage } = typeof completion === "string" ? { content: completion, usage: undefined } : completion;
    const answer = content.trim().slice(0, 900);
    if (!answer) throw new Error("The AI returned an empty answer");
    const followUps = [...(base.followUps ?? []), { kind: followUp.kind, index: followUp.index, text: answer, generatedAt: now() }];
    const merged = addUsage(base.usage, usage);
    const response: AddonResponse = {
      ...kept,
      state: "done",
      generatedAt: now(),
      followUps: followUps.slice(-MAX_FOLLOW_UPS),
      ...(merged ? { usage: merged } : {}),
    };
    writeResponse(paths, response);
    return { outcome: "done", requestId: request.id, response };
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    const response: AddonResponse = { ...kept, state: "done", generatedAt: now(), followUpError: message.slice(0, 300) };
    writeResponse(paths, response);
    return { outcome: "error", requestId: request.id, response };
  }
}

/**
 * Reads the newest request from SavedVariables and, if it has not been answered yet,
 * asks the AI and writes the result to the addon's Data/Response.lua.
 */
export async function processLatestRequest(
  paths: EsoPaths,
  providerSource: ProviderSource,
  options: {
    force?: boolean;
    log?: (msg: string) => void;
    /** Called after a full analysis was written (not for follow-ups); used to keep the build history. */
    onAnalysis?: (request: BuildRequest, response: AddonResponse) => void;
  } = {},
): Promise<ProcessResult> {
  const log = options.log ?? (() => {});
  const request = readLatestRequest(paths);
  if (!request) return { outcome: "no-request" };

  const existing = readResponse(paths);
  if (!options.force && existing?.requestId === request.id && existing.state !== "analyzing") {
    return { outcome: "already-handled", requestId: request.id };
  }

  const provider = typeof providerSource === "function" ? providerSource(request) : providerSource;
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

  if (request.followUp) return processFollowUp(paths, request, provider, existing, log);

  const character = request.character ?? {};
  log(`Analyzing ${String(character.name ?? "character")} (request ${request.id}) with ${provider.name} / ${provider.model}...`);
  writeResponse(paths, { requestId: request.id, state: "analyzing", generatedAt: now(), provider: provider.name, model: provider.model });

  try {
    const completion = await provider.complete(buildMessages(request));
    const { content, usage } = typeof completion === "string" ? { content: completion, usage: undefined } : completion;
    const { statChanges: estimated, ...analysis } = parseAnalysis(content);
    const statChanges = attachCurrentStats(estimated, request.stats);
    const response: AddonResponse = {
      requestId: request.id,
      state: "done",
      generatedAt: now(),
      provider: provider.name,
      model: provider.model,
      ...(usage ? { usage } : {}),
      ...analysis,
      ...(statChanges ? { statChanges } : {}),
    };
    writeResponse(paths, response);
    try {
      options.onAnalysis?.(request, response);
    } catch (err) {
      log(`Could not record history: ${err instanceof Error ? err.message : String(err)}`);
    }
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
