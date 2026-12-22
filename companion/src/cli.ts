#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { loadConfig, esoPaths, findEsoDirs, configDir, type AppConfig, type EsoPaths } from "./config.js";
import { loadCredentials, clearCredentials } from "./auth/credentials.js";
import { createProvider } from "./ai/client.js";
import { processLatestRequest } from "./analyzer.js";
import { startCompanionServer } from "./server.js";
import { writeStatus } from "./bridge.js";

const HELP = `AI Build Advisor companion

Usage: aiba <command> [options]

Commands:
  watch           (default) Run the companion: local sign-in server + SavedVariables watcher
  connect         Sign in to OpenRouter in your browser and store the API key
  disconnect      Remove the stored API key
  analyze         Analyze the latest exported build once (use --force to re-run)
  install-addon   Copy the addon into your ESO AddOns folder
  doctor          Show detected paths and connection state

Options:
  --eso-dir <dir>   ESO user folder, e.g. "Documents\\Elder Scrolls Online\\live"
  --model <id>      Model id (default: openrouter/auto)
  --port <n>        Local server port (default: 47823)
  --force           Re-analyze even if the latest request was already answered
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

function requirePaths(config: AppConfig): EsoPaths {
  if (!config.esoDir) {
    throw new Error('ESO folder not found. Pass --eso-dir "C:\\Users\\you\\Documents\\Elder Scrolls Online\\live".');
  }
  return esoPaths(config.esoDir);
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
  const paths = requirePaths(config);
  let busy = false;
  let rerun = false;

  const server = await startCompanionServer({
    port: config.port,
    log,
    onConnected: () => publishStatus(paths, config, server.connectUrl, true),
  });
  publishStatus(paths, config, server.connectUrl, true);

  const check = async (force = false) => {
    if (busy) {
      rerun = true;
      return;
    }
    busy = true;
    try {
      const provider = createProvider(loadCredentials(), config.model);
      const result = await processLatestRequest(paths, provider, { force, log });
      if (result.outcome === "done") {
        log(`Done (${result.response?.suggestions?.length ?? 0} suggestions). In game: press "Check for results" (or type /reloadui).`);
      } else if (result.outcome === "error" || result.outcome === "no-provider") {
        log(`Failed: ${result.response?.error}`);
      }
    } catch (err) {
      log(`Could not read SavedVariables yet: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      busy = false;
      if (rerun) {
        rerun = false;
        void check();
      }
    }
  };

  log(`Watching ${paths.savedVariables}`);
  log(`In-game "Connect AI" opens ${server.connectUrl}`);
  // Polling is more reliable than fs.watch for files the game rewrites on every reload.
  fs.watchFile(paths.savedVariables, { interval: 1000 }, (curr, prev) => {
    if (curr.mtimeMs !== prev.mtimeMs) setTimeout(() => void check(), 500);
  });
  await check();

  const shutdown = async () => {
    fs.unwatchFile(paths.savedVariables);
    publishStatus(paths, config, server.connectUrl, false);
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
  if (config.esoDir) publishStatus(esoPaths(config.esoDir), config, server.connectUrl, false);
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

function runInstallAddon(config: AppConfig): void {
  const paths = requirePaths(config);
  const here = path.dirname(fileURLToPath(import.meta.url));
  const source = path.resolve(here, "..", "..", "..", "addon", "AIBuildAdvisor");
  if (!fs.existsSync(source)) throw new Error(`Addon source not found at ${source}`);
  // Keep data files written by the companion.
  copyDir(source, paths.addonDir, (rel) => rel.startsWith("Data" + path.sep));
  log(`Addon installed to ${paths.addonDir}. Enable "AI Build Advisor" in the in-game AddOns menu.`);
}

function runDoctor(config: AppConfig): void {
  const credentials = loadCredentials();
  const provider = createProvider(credentials, config.model);
  console.log(`Config folder:      ${configDir()}`);
  console.log(`Detected ESO dirs:  ${findEsoDirs().join(", ") || "(none)"}`);
  console.log(`Using ESO dir:      ${config.esoDir ?? "(none)"}`);
  if (config.esoDir) {
    const paths = esoPaths(config.esoDir);
    console.log(`Addon installed:    ${fs.existsSync(paths.addonDir) ? "yes" : "no"} (${paths.addonDir})`);
    console.log(`SavedVariables:     ${fs.existsSync(paths.savedVariables) ? "found" : "not yet"} (${paths.savedVariables})`);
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
      if (config.esoDir) publishStatus(esoPaths(config.esoDir), config, `http://localhost:${config.port}/connect`, false);
      return;
    case "analyze": {
      const paths = requirePaths(config);
      const result = await processLatestRequest(paths, createProvider(loadCredentials(), config.model), { force: values.force, log });
      log(`Result: ${result.outcome}${result.response?.error ? ` - ${result.response.error}` : ""}`);
      return;
    }
    case "install-addon":
      return runInstallAddon(config);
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
