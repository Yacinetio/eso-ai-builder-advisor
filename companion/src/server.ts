import http from "node:http";
import { randomBytes } from "node:crypto";
import { buildAuthUrl, createPkcePair, exchangeCode } from "./auth/openrouterPkce.js";
import { saveCredentials, loadCredentials, type Credentials } from "./auth/credentials.js";

export interface CompanionServerOptions {
  port: number;
  credentialsDir?: string;
  exchange?: (code: string, verifier: string) => Promise<string>;
  onConnected?: (credentials: Credentials) => void;
  log?: (msg: string) => void;
}

export interface CompanionServer {
  connectUrl: string;
  close(): Promise<void>;
}

const PENDING_TTL_MS = 10 * 60 * 1000;

function page(title: string, message: string): string {
  return `<!doctype html><html><head><meta charset="utf-8"><title>${title}</title>
<style>body{font-family:system-ui,sans-serif;background:#1b1b1f;color:#eee;display:flex;align-items:center;justify-content:center;height:100vh;margin:0}
.card{background:#2a2a30;padding:32px 40px;border-radius:12px;max-width:520px;border:1px solid #c9a227}h1{color:#ffd700;margin-top:0}</style>
</head><body><div class="card"><h1>${title}</h1><p>${message}</p></div></body></html>`;
}

function escapeHtml(text: string): string {
  return text.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

/**
 * Local HTTP server (localhost only) that the in-game "Connect AI" button opens.
 * /connect starts the OpenRouter PKCE flow, /callback finishes it, /status reports connection state.
 */
export async function startCompanionServer(options: CompanionServerOptions): Promise<CompanionServer> {
  const log = options.log ?? (() => {});
  const exchange = options.exchange ?? ((code, verifier) => exchangeCode(code, verifier));
  const pending = new Map<string, { verifier: string; expires: number }>();
  const base = `http://localhost:${options.port}`;

  const handler: http.RequestListener = (req, res) => {
    void (async () => {
      const url = new URL(req.url ?? "/", base);
      const send = (status: number, body: string, type = "text/html; charset=utf-8") => {
        res.writeHead(status, { "Content-Type": type, "Cache-Control": "no-store" });
        res.end(body);
      };

      if (req.method !== "GET") return send(405, "Method not allowed", "text/plain");

      if (url.pathname === "/connect") {
        const now = Date.now();
        for (const [key, value] of pending) if (value.expires < now) pending.delete(key);
        const { verifier, challenge } = createPkcePair();
        const state = randomBytes(16).toString("hex");
        pending.set(state, { verifier, expires: now + PENDING_TTL_MS });
        res.writeHead(302, { Location: buildAuthUrl({ callbackUrl: `${base}/callback`, challenge, state }) });
        return res.end();
      }

      if (url.pathname === "/callback") {
        const code = url.searchParams.get("code");
        const state = url.searchParams.get("state") ?? "";
        const entry = pending.get(state);
        if (!code || !entry || entry.expires < Date.now()) {
          return send(400, page("Connection failed", "The sign-in link expired or was not started from the addon. Press <b>Connect AI</b> again."));
        }
        pending.delete(state);
        try {
          const apiKey = await exchange(code, entry.verifier);
          const credentials: Credentials = { provider: "openrouter", apiKey, createdAt: new Date().toISOString() };
          saveCredentials(credentials, options.credentialsDir);
          options.onConnected?.(credentials);
          log("Connected to OpenRouter.");
          return send(200, page("Connected!", "AI Build Advisor is connected to OpenRouter.<br><br>Go back to ESO and type <b>/reloadui</b> to refresh the status."));
        } catch (err) {
          const message = err instanceof Error ? err.message : String(err);
          log(`Connection failed: ${message}`);
          return send(502, page("Connection failed", escapeHtml(message)));
        }
      }

      if (url.pathname === "/status") {
        const credentials = loadCredentials(options.credentialsDir);
        return send(200, JSON.stringify({ connected: !!credentials, provider: credentials?.provider ?? null }), "application/json");
      }

      return send(404, "Not found", "text/plain");
    })().catch((err) => {
      log(`Server error: ${String(err)}`);
      if (!res.headersSent) res.writeHead(500);
      res.end();
    });
  };

  // "localhost" may resolve to IPv4 or IPv6 depending on the browser, so listen on both loopbacks.
  const servers: http.Server[] = [];
  for (const host of ["127.0.0.1", "::1"]) {
    const server = http.createServer(handler);
    try {
      await new Promise<void>((resolve, reject) => {
        server.once("error", reject);
        server.listen(options.port, host, () => resolve());
      });
      servers.push(server);
    } catch (err) {
      if (host === "127.0.0.1") throw err;
    }
  }

  return {
    connectUrl: `${base}/connect`,
    close: () => Promise.all(servers.map((s) => new Promise<void>((r) => s.close(() => r())))).then(() => undefined),
  };
}
