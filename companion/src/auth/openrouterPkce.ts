import { createHash, randomBytes } from "node:crypto";

// OpenRouter OAuth PKCE: https://openrouter.ai/docs/guides/overview/auth/oauth
// The user signs in on openrouter.ai and we receive a user-owned API key, billed to their own credits.
export const OPENROUTER_AUTH_URL = "https://openrouter.ai/auth";
export const OPENROUTER_KEYS_URL = "https://openrouter.ai/api/v1/auth/keys";

export interface PkcePair {
  verifier: string;
  challenge: string;
}

export function challengeFor(verifier: string): string {
  return createHash("sha256").update(verifier).digest("base64url");
}

export function createPkcePair(): PkcePair {
  const verifier = randomBytes(32).toString("base64url");
  return { verifier, challenge: challengeFor(verifier) };
}

export function buildAuthUrl(params: { callbackUrl: string; challenge: string; state: string }): string {
  const url = new URL(OPENROUTER_AUTH_URL);
  url.searchParams.set("callback_url", params.callbackUrl);
  url.searchParams.set("code_challenge", params.challenge);
  url.searchParams.set("code_challenge_method", "S256");
  url.searchParams.set("state", params.state);
  url.searchParams.set("key_label", "ESO AI Build Advisor");
  return url.toString();
}

export async function exchangeCode(code: string, verifier: string, fetchImpl: typeof fetch = fetch): Promise<string> {
  const response = await fetchImpl(OPENROUTER_KEYS_URL, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ code, code_verifier: verifier, code_challenge_method: "S256" }),
    signal: AbortSignal.timeout(30_000),
  });
  if (!response.ok) {
    throw new Error(`OpenRouter key exchange failed: HTTP ${response.status} ${(await response.text()).slice(0, 200)}`);
  }
  const { key } = (await response.json()) as { key?: string };
  if (!key) throw new Error("OpenRouter key exchange returned no key");
  return key;
}
