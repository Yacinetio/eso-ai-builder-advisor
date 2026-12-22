#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { loadConfig, esoPaths, findEsoDirs, configDir, ADDON_NAME, type AppConfig, type EsoPaths } from "./config.js";
import { loadCredentials, clearCredentials } from "./auth/credentials.js";
import { createProvider } from "./ai/client.js";
import { processLatestRequest, sanitizeModel, type ProviderSource } from "./analyzer.js";
import { startCompanionServer } from "./server.js";
import { writeStatus } from "./bridge.js";
import { formatBuildMarkdown, formatHistory, listCharacters, readHistory, recordHistory } from "./history.js";

const HELP = `AI Build Advisor companion

Usage: aiba <command> [options]

Commands:
  watch           (default) Run the companion: local sign-in server + SavedVariables watcher
                  for every ESO server found (live, liveeu, pts) unless --eso-dir is given
  connect         Sign in to OpenRouter in your browser and store the API key
  disconnect      Remove the stored API key
  analyze         Analyze the latest exported build once (use --force to re-run)
  install-addon   Copy the addon into your ESO AddOns folder(s)
  update-addon    Update an already installed addon to the bundled version
  history [name]  List recorded analyses of a character with what changed between them
  export [name]   Write the latest analysis of a character as shareable Markdown (--out <file>)
  doctor          Show detected paths and connection state

Options:
  --eso-dir <dir>   ESO user folder, e.g. "Documents\\Elder Scrolls Online\\live"
  --model <id>      Model id (default: openrouter/auto, or the provider's own default)
  --port <n>        Local server port (default: 47823)
  --out <file>      Output file for export
  --force           Re-analyze even if the latest request was already answered

Other AI providers (instead of the OpenRouter sign-in), through environment variables:
  AIBA_PROVIDER=openai|anthropic|gemini|ollama   pick one explicitly
  OPENAI_API_KEY, ANTHROPIC_API_KEY, GEMINI_API_KEY   used automatically when not signed in to OpenRouter
  OLLAMA_HOST       Ollama address (default: http://localhost:11434, no key needed)
  AIBA_BASE_URL     any OpenAI-compatible endpoint (with AIBA_API_KEY)
`;

const log = (msg: string) => console.log(`[${new Date().toLocaleTimeString()}] ${msg}`);

function openBrowser(url: string): void {
  const [cmd, args] =
    process.platform === "win32"
      ? ["cmd", ["/c", "start", "", url]]
      : process.platform === "darwin"
        ? ["open", [url]]
        : ["xdg-open", [url]];
  spawn(cmd as string, args as string[], { detached: true, stdio: "ignore" }).unref();
}

function requireDirs(config: AppConfig): string[] {
  if (config.esoDirs.length === 0) {
    throw new Error('ESO folder not found. Pass --eso-dir "C:\\Users\\you\\Documents\\Elder Scrolls Online\\live".');
  }
  return config.esoDirs;
}

function providerSource(config: AppConfig): ProviderSource {
  return (request) => createProvider(loadCredentials(), sanitizeModel(request.model) ?? config.model);
}

function publishAllStatus(config: AppConfig, connectUrl: string, running: boolean): void {
  for (const dir of config.esoDirs) publishStatus(esoPaths(dir), config, connectUrl, running);
}

function publishStatus(paths: EsoPaths, config: AppConfig, connectUrl: string, running: boolean): void {
  const credentials = loadCredentials();
  const provider = createProvider(credentials, config.model);
  if (!fs.existsSync(paths.addonDir)) {
    log(`Addon not installed at ${paths.addonDir} - run "aiba install-addon".`);
    return;
  }
  writeStatus(paths, {
    connected: provider !== null,
    companionRunning: running,
    provider: provider?.name,
    model: provider?.model,
    connectUrl,
  });
}

async function runWatch(config: AppConfig): Promise<void> {
  const dirs = requireDirs(config);
  const servers = dirs.map((dir) => ({ dir, paths: esoPaths(dir), busy: false, rerun: false }));

  const server = await startCompanionServer({
    port: config.port,
    log,
    onConnected: () => publishAllStatus(config, server.connectUrl, true),
  });
  publishAllStatus(config, server.connectUrl, true);

  const check = async (state: (typeof servers)[number], force = false) => {
    if (state.busy) {
      state.rerun = true;
      return;
    }
    state.busy = true;
    const tag = servers.length > 1 ? `[${path.basename(state.dir)}] ` : "";
    try {
      const result = await processLatestRequest(state.paths, providerSource(config), {
        force,
        log: (msg) => log(tag + msg),
        onAnalysis: (request, response) => recordHistory(request, response),
      });
      if (result.outcome === "done") {
        log(`${tag}Done (${result.response?.suggestions?.length ?? 0} suggestions). In game: press "Check for results" (or type /reloadui).`);
      } else if (result.outcome === "error" || result.outcome === "no-provider") {
        log(`${tag}Failed: ${result.response?.error ?? result.response?.followUpError}`);
      }
    } catch (err) {
      log(`${tag}Could not read SavedVariables yet: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      state.busy = false;
      if (state.rerun) {
        state.rerun = false;
        void check(state);
      }
    }
  };

  for (const state of servers) log(`Watching ${state.paths.savedVariables}`);
  log(`In-game "Connect AI" opens ${server.connectUrl}`);
  // Polling is more reliable than fs.watch for files the game rewrites on every reload.
  for (const state of servers) {
    fs.watchFile(state.paths.savedVariables, { interval: 1000 }, (curr, prev) => {
      if (curr.mtimeMs !== prev.mtimeMs) setTimeout(() => void check(state), 500);
    });
  }
  await Promise.all(servers.map((state) => check(state)));

  const shutdown = async () => {
    for (const state of servers) fs.unwatchFile(state.paths.savedVariables);
    publishAllStatus(config, server.connectUrl, false);
    await server.close();
    process.exit(0);
  };
  process.on("SIGINT", () => void shutdown());
  process.on("SIGTERM", () => void shutdown());
}

async function runConnect(config: AppConfig): Promise<void> {
  clearCredentials();
  const server = await startCompanionServer({ port: config.port, log });
  log(`Opening ${server.connectUrl} in your browser...`);
  openBrowser(server.connectUrl);
  await new Promise<void>((resolve) => {
    const timer = setInterval(() => {
      if (loadCredentials()) {
        clearInterval(timer);
        resolve();
      }
    }, 500);
  });
  await server.close();
  if (config.esoDirs.length > 0) publishAllStatus(config, server.connectUrl, false);
  log("Connected. Start the companion with: aiba watch");
}

function copyDir(src: string, dest: string, keepExisting: (rel: string) => boolean, rel = ""): void {
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dest, entry.name);
    const r = path.join(rel, entry.name);
    if (entry.isDirectory()) copyDir(s, d, keepExisting, r);
    else if (!(fs.existsSync(d) && keepExisting(r))) fs.copyFileSync(s, d);
  }
}

function readManifestVersion(addonDir: string): string | null {
  const file = path.join(addonDir, `${ADDON_NAME}.txt`);
  if (!fs.existsSync(file)) return null;
  return /^##\s*Version:\s*(.+)$/m.exec(fs.readFileSync(file, "utf8"))?.[1]?.trim() ?? null;
}

/** Copies the bundled addon into every ESO folder (also used to update). Companion-written Data files are kept. */
function runInstallAddon(config: AppConfig, update = false): void {
  const dirs = requireDirs(config);
  const here = path.dirname(fileURLToPath(import.meta.url));
  const source = path.resolve(here, "..", "..", "..", "addon", "AIBuildAdvisor");
  if (!fs.existsSync(source)) throw new Error(`Addon source not found at ${source}`);
  const bundled = readManifestVersion(source);
  for (const dir of dirs) {
    const paths = esoPaths(dir);
    const installed = readManifestVersion(paths.addonDir);
    if (update && installed === null) {
      log(`Skipped ${paths.addonDir}: not installed (use install-addon).`);
      continue;
    }
    copyDir(source, paths.addonDir, (rel) => rel.startsWith("Data" + path.sep));
    log(
      installed && installed !== bundled
        ? `Addon updated ${installed} -> ${bundled} in ${paths.addonDir}.`
        : `Addon ${installed ? "reinstalled" : "installed"} (${bundled ?? "?"}) in ${paths.addonDir}.`,
    );
  }
  log('Enable "AI Build Advisor" in the in-game AddOns menu. If you manage addons with Minion, it may overwrite or ignore this copy.');
}

function runHistory(character: string | undefined): void {
  const names = listCharacters();
  if (!character) {
    console.log(names.length ? `Characters with history:\n  ${names.join("\n  ")}\n\nUse: aiba history <name>` : "No analyses recorded yet.");
    return;
  }
  const match = names.find((n) => n.toLowerCase() === character.replace(/[^\p{L}\p{N}_-]+/gu, "_").toLowerCase());
  console.log(formatHistory(match ? readHistory(match) : []));
}

function runExport(character: string | undefined, out: string | undefined): void {
  const names = listCharacters();
  const wanted = character?.replace(/[^\p{L}\p{N}_-]+/gu, "_").toLowerCase();
  const match = wanted ? names.find((n) => n.toLowerCase() === wanted) : names.length === 1 ? names[0] : undefined;
  const entries = match ? readHistory(match) : [];
  const latest = entries[entries.length - 1];
  if (!latest) {
    console.error(names.length ? `Pick a character: ${names.join(", ")}` : "No analyses recorded yet.");
    process.exitCode = 1;
    return;
  }
  const markdown = formatBuildMarkdown(latest);
  if (out) {
    fs.writeFileSync(out, markdown, "utf8");
    console.log(`Wrote ${out}`);
  } else console.log(markdown);
}

function runDoctor(config: AppConfig): void {
  const credentials = loadCredentials();
  const provider = createProvider(credentials, config.model);
  console.log(`Config folder:      ${configDir()}`);
  console.log(`Detected ESO dirs:  ${findEsoDirs().join(", ") || "(none)"}`);
  console.log(`Serving ESO dirs:   ${config.esoDirs.join(", ") || "(none)"}`);
  for (const dir of config.esoDirs) {
    const paths = esoPaths(dir);
    const version = readManifestVersion(paths.addonDir);
    console.log(`  ${path.basename(dir)}: addon ${version ? `v${version}` : "not installed"}, SavedVariables ${fs.existsSync(paths.savedVariables) ? "found" : "not yet"}`);
  }
  console.log(`AI provider:        ${provider ? `${provider.name} / ${provider.model}` : "not connected (run: aiba connect)"}`);
}

async function main(): Promise<void> {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      "eso-dir": { type: "string" },
      model: { type: "string" },
      port: { type: "string" },
      force: { type: "boolean", default: false },
      out: { type: "string" },
      help: { type: "boolean", short: "h", default: false },
    },
  });
  if (values.help) {
    console.log(HELP);
    return;
  }
  const config = loadConfig({
    ...(values["eso-dir"] ? { esoDir: values["eso-dir"] } : {}),
    ...(values.model ? { model: values.model } : {}),
    ...(values.port ? { port: Number(values.port) } : {}),
  });

  switch (positionals[0] ?? "watch") {
    case "watch":
      return runWatch(config);
    case "connect":
      return runConnect(config);
    case "disconnect":
      console.log(clearCredentials() ? "Disconnected." : "No stored credentials.");
      publishAllStatus(config, `http://localhost:${config.port}/connect`, false);
      return;
    case "analyze": {
      for (const dir of requireDirs(config)) {
        const result = await processLatestRequest(esoPaths(dir), providerSource(config), {
          force: values.force,
          log,
          onAnalysis: (request, response) => recordHistory(request, response),
        });
        log(`Result (${path.basename(dir)}): ${result.outcome}${result.response?.error ? ` - ${result.response.error}` : ""}`);
      }
      return;
    }
    case "install-addon":
      return runInstallAddon(config);
    case "update-addon":
      return runInstallAddon(config, true);
    case "history":
      return runHistory(positionals[1]);
    case "export":
      return runExport(positionals[1], values.out);
    case "doctor":
      return runDoctor(config);
    default:
      console.log(HELP);
      process.exitCode = 1;
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : err);
  process.exit(1);
});
