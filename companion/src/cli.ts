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
import { writeStatus, readLatestRequest, readResponse } from "./bridge.js";
import { formatBuildMarkdown, formatHistory, listCharacters, readHistory, recordHistory } from "./history.js";
import {
  DEFAULT_LIBRARY_URL, buildFromRequest, encodeShareCode, fetchCommunityBuilds, formatLibraryList, mergeBuilds, parseBuildsText,
  readCommunityCache, readLocalLibrary, readSavedBuilds, saveToLocalLibrary, validateLibraryFolder, writeCommunityCache, writeLibraryFile,
  type SharedBuild,
} from "./library.js";
import { ESO_HUB_BUNDLE_FILE, ESO_HUB_CLASSES, readEsoHubBuilds, syncEsoHub, writeEsoHubBundle } from "./esohub.js";
import { autostartEnabled, currentTarget, disableAutostart, enableAutostart, startCompanionNow } from "./autostart.js";

const HELP = `AI Build Advisor companion

Usage: aiba <command> [options]

Commands:
  watch           (default) Run the companion: local sign-in server + SavedVariables watcher
                  for every ESO server found (live, liveeu, pts) unless --eso-dir is given
  connect         Sign in to OpenRouter in your browser and store the API key
  disconnect      Remove the stored API key
  analyze         Analyze the latest exported build once (use --force to re-run)
  install-addon   Copy the addon into your ESO AddOns folder(s), and make the companion start at login
                  (pass --no-autostart to skip that)
  update-addon    Update an already installed addon to the bundled version
  autostart       on | off | status: start the companion by itself when you log in to your computer
  history [name]  List recorded analyses of a character with what changed between them
  export [name]   Write the latest analysis of a character as shareable Markdown (--out <file>)
  library <cmd>   Share and import builds as JSON (see below)
  doctor          Show detected paths and connection state

Library commands (the in-game Library page shows these builds after /reloadui):
  library sync               Download the community library and publish it to the addon
  library eso-hub            Download every build listed on eso-hub.com (with ESO-Hub's permission) and put them
                             in the addon; --class <name> for one class, --force to download again,
                             --bundle to also write them into the addon shipped with this app (maintainers)
  library add                Save your latest export (or --build <saved name>) as a shareable JSON file
                             with --name, --author, --notes, --tags a,b
  library import <file|url>  Add builds from a JSON file, a share code file or a URL
  library list               Show your builds and the community builds
  library export             Write your builds as one JSON file (--out <file>)
  library publish            Re-write the addon's library from your builds and the last sync
  library index <folder>     Check a folder of build files and write index.json (for contributors)

Options:
  --eso-dir <dir>   ESO user folder, e.g. "Documents\\Elder Scrolls Online\\live"
  --model <id>      Model id (default: openrouter/auto, or the provider's own default)
  --port <n>        Local server port (default: 47823)
  --out <file>      Output file for export
  --url <url>       Library index URL (default: the project's community library, or AIBA_LIBRARY_URL)
  --force           Re-analyze even if the latest request was already answered

Other AI providers (instead of the OpenRouter sign-in), through environment variables:
  AIBA_PROVIDER=openai|anthropic|gemini|ollama   pick one explicitly
  OPENAI_API_KEY, ANTHROPIC_API_KEY, GEMINI_API_KEY   used automatically when not signed in to OpenRouter
  OLLAMA_HOST       Ollama address (default: http://localhost:11434, no key needed)
  AIBA_BASE_URL     any OpenAI-compatible endpoint (with AIBA_API_KEY)
`;

let logFile: string | null = null;
const log = (msg: string) => {
  const line = `[${new Date().toLocaleTimeString()}] ${msg}`;
  console.log(line);
  if (logFile) {
    try {
      fs.appendFileSync(logFile, line + "\n");
    } catch {
      // Logging must never stop the companion.
    }
  }
};

/** Background runs have no console, so their output goes to companion.log (restarted when it grows past 512 KB). */
function startLogFile(): void {
  const file = path.join(configDir(), "companion.log");
  try {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    if (fs.existsSync(file) && fs.statSync(file).size > 512 * 1024) fs.rmSync(file);
    logFile = file;
  } catch {
    logFile = null;
  }
}

/** The options worth keeping in the login entry, so the background companion serves the same folder and port. */
function autostartArgs(values: { "eso-dir"?: string | undefined; port?: string | undefined }): string[] {
  return [...(values["eso-dir"] ? ["--eso-dir", values["eso-dir"]] : []), ...(values.port ? ["--port", values.port] : [])];
}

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

async function runWatch(config: AppConfig, background = false): Promise<void> {
  if (background) startLogFile();
  const dirs = requireDirs(config);
  const servers = dirs.map((dir) => ({ dir, paths: esoPaths(dir), busy: false, rerun: false }));

  let server: Awaited<ReturnType<typeof startCompanionServer>>;
  try {
    server = await startCompanionServer({
      port: config.port,
      log,
      onConnected: () => publishAllStatus(config, server.connectUrl, true),
    });
  } catch (err) {
    if ((err as NodeJS.ErrnoException).code === "EADDRINUSE") {
      log(`The companion is already running (port ${config.port} is taken), so there is nothing to start.`);
      return;
    }
    throw err;
  }
  publishAllStatus(config, server.connectUrl, true);
  if (readLocalLibrary().length + readCommunityCache().length > 0) publishLibrary(config);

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
function runInstallAddon(config: AppConfig, update = false, autostartOptions: { args: string[]; enabled: boolean } = { args: [], enabled: true }): void {
  const dirs = requireDirs(config);
  const source = addonSourceDir();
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
  setUpAutostart(update, autostartOptions);
}

/**
 * Makes the companion start by itself at login. A fresh install turns it on (unless declined) and starts it now;
 * an update only refreshes an entry that already exists, so a user who turned it off stays opted out.
 */
function setUpAutostart(update: boolean, options: { args: string[]; enabled: boolean }): void {
  const target = currentTarget(options.args);
  if (update ? !autostartEnabled(target) : !options.enabled) return;
  try {
    const entry = enableAutostart(target);
    if (!entry) {
      log("Start at login is not supported on this system - run \"aiba watch\" yourself.");
      return;
    }
    log(`The companion now starts by itself at login (${entry.file}). Turn it off with: aiba autostart off`);
    startCompanionNow(target);
    log(`Companion started in the background. Its log: ${path.join(configDir(), "companion.log")}`);
  } catch (err) {
    log(`Could not set up start at login (${err instanceof Error ? err.message : String(err)}) - run "aiba watch" yourself.`);
  }
}

function runAutostart(action: string | undefined, args: string[]): void {
  const target = currentTarget(args);
  switch (action ?? "status") {
    case "on": {
      setUpAutostart(false, { args, enabled: true });
      return;
    }
    case "off":
      console.log(disableAutostart(target) ? "The companion no longer starts at login." : "Start at login was not enabled.");
      return;
    case "status":
      console.log(autostartEnabled(target) ? "The companion starts at login." : "The companion does not start at login (turn it on with: aiba autostart on).");
      return;
    default:
      console.log("Usage: aiba autostart [on|off|status]");
      process.exitCode = 1;
  }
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

interface LibraryFlags {
  name?: string;
  author?: string;
  notes?: string;
  tags?: string;
  build?: string;
  url?: string;
  out?: string;
  class?: string;
  force?: boolean;
  bundle?: boolean;
}

/** The addon folder shipped with the companion (the source used by install-addon). */
function addonSourceDir(): string {
  const here = path.dirname(fileURLToPath(import.meta.url));
  return path.resolve(here, "..", "..", "..", "addon", "AIBuildAdvisor");
}

/** Your builds and the last community sync go to Data/Library.lua; eso-hub builds have their own file. */
function publishLibrary(config: AppConfig): void {
  const builds = mergeBuilds(readLocalLibrary(), readCommunityCache());
  let folders = 0;
  for (const dir of requireDirs(config)) {
    const paths = esoPaths(dir);
    if (!fs.existsSync(paths.addonDir)) {
      log(`Addon not installed at ${paths.addonDir} - run "aiba install-addon".`);
      continue;
    }
    writeLibraryFile(paths, builds, "companion");
    folders++;
  }
  log(`Published ${builds.length} builds to ${folders} ESO folder(s). In game: /reloadui, then open the Library page.`);
}

async function readBuildsFrom(target: string): Promise<SharedBuild[]> {
  if (/^https?:\/\//i.test(target)) return fetchCommunityBuilds(target);
  const { builds, problems } = parseBuildsText(fs.readFileSync(target, "utf8"));
  if (builds.length === 0) throw new Error(problems[0] ?? "No builds found.");
  return builds;
}

async function runLibrary(config: AppConfig, args: string[], flags: LibraryFlags): Promise<void> {
  const [sub, target] = args;
  switch (sub) {
    case "sync": {
      const url = flags.url ?? process.env.AIBA_LIBRARY_URL ?? DEFAULT_LIBRARY_URL;
      const builds = await fetchCommunityBuilds(url);
      writeCommunityCache(builds);
      log(`Downloaded ${builds.length} builds from ${url}`);
      if (config.esoDirs.length > 0) publishLibrary(config);
      return;
    }
    case "eso-hub": {
      const classes = flags.class?.split(",").map((c) => c.trim().toLowerCase()).filter(Boolean);
      log(`Reading builds from eso-hub.com (${(classes?.length ? classes : ESO_HUB_CLASSES).join(", ")}). The first run takes about 30 minutes (pages are read slowly on purpose).`);
      const result = await syncEsoHub({ ...(classes?.length ? { classes } : {}), refresh: flags.force === true, log });
      log(`eso-hub.com: ${result.builds.length} builds ready (${result.fetched} downloaded now${result.failed ? `, ${result.failed} failed` : ""}).`);
      const all = readEsoHubBuilds();
      if (flags.bundle) {
        const file = path.join(addonSourceDir(), ...ESO_HUB_BUNDLE_FILE.split("/"));
        log(`Bundled ${writeEsoHubBundle(file, all)} builds into ${file}.`);
      }
      for (const dir of config.esoDirs) {
        const paths = esoPaths(dir);
        if (!fs.existsSync(paths.addonDir)) continue;
        writeEsoHubBundle(path.join(paths.addonDir, ...ESO_HUB_BUNDLE_FILE.split("/")), all);
        log(`Updated the eso-hub builds in ${paths.addonDir}. In game: /reloadui, then open the Library page.`);
      }
      return;
    }
    case "add": {
      const tags = flags.tags?.split(",").map((t) => t.trim()).filter(Boolean);
      const meta = { ...(flags.author ? { author: flags.author } : {}), ...(flags.notes ? { notes: flags.notes } : {}), ...(tags?.length ? { tags } : {}) };
      let build: SharedBuild | null = null;
      for (const dir of requireDirs(config)) {
        const paths = esoPaths(dir);
        if (flags.build) {
          const saved = readSavedBuilds(paths).find((b) => b.name.toLowerCase() === flags.build?.toLowerCase());
          if (saved) build = parseBuildsText(JSON.stringify({ ...saved, ...meta, ...(flags.name ? { name: flags.name } : {}) })).builds[0] ?? null;
        } else {
          const request = readLatestRequest(paths);
          if (request) build = buildFromRequest(request, { name: flags.name ?? "My build", ...meta }, readResponse(paths));
        }
        if (build) break;
      }
      if (!build) throw new Error(flags.build ? `No saved build named "${flags.build}". Save it in game, then /reloadui.` : "No exported build found. Press Analyze in game once, then /reloadui.");
      if (!flags.name && !flags.build) build.name = [build.class, build.archetype ?? build.goal, "build"].filter(Boolean).join(" ");
      const file = saveToLocalLibrary(build);
      console.log(`Saved "${build.name}" to ${file}`);
      console.log("No character name is included. Share the file (or its contents), or add it to the community library with a pull request.");
      publishLibrary(config);
      return;
    }
    case "import": {
      if (!target) throw new Error("Usage: aiba library import <file|url>");
      const builds = await readBuildsFrom(target);
      for (const build of builds) saveToLocalLibrary(build);
      log(`Imported ${builds.length} build(s) into ${path.basename(configDir())}/library.`);
      if (config.esoDirs.length > 0) publishLibrary(config);
      return;
    }
    case "list":
      console.log(`Your builds:\n${formatLibraryList(readLocalLibrary())}\n\nCommunity builds:\n${formatLibraryList(readCommunityCache())}\n\neso-hub.com builds:\n${formatLibraryList(readEsoHubBuilds())}`);
      return;
    case "export": {
      const builds = readLocalLibrary();
      const json = JSON.stringify(builds, null, 2) + "\n";
      if (flags.out) {
        fs.writeFileSync(flags.out, json, "utf8");
        console.log(`Wrote ${builds.length} build(s) to ${flags.out}. Paste the file's contents into the in-game Builds page to import.`);
      } else console.log(builds.map(encodeShareCode).join("\n"));
      return;
    }
    case "publish":
      return publishLibrary(config);
    case "index": {
      if (!target) throw new Error("Usage: aiba library index <folder> [--out <file>]");
      const { builds, problems } = validateLibraryFolder(target);
      for (const problem of problems) console.error(`- ${problem}`);
      if (problems.length > 0) {
        process.exitCode = 1;
        return;
      }
      const out = flags.out ?? path.join(path.dirname(path.resolve(target)), "index.json");
      fs.writeFileSync(out, JSON.stringify({ format: "aiba-library", version: 1, builds }, null, 2) + "\n", "utf8");
      console.log(`${builds.length} build(s) are valid. Wrote ${out}`);
      return;
    }
    default:
      console.log(HELP);
      process.exitCode = 1;
  }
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
  console.log(`Start at login:     ${autostartEnabled(currentTarget()) ? "on" : "off (turn on with: aiba autostart on)"}`);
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
      name: { type: "string" },
      author: { type: "string" },
      notes: { type: "string" },
      tags: { type: "string" },
      build: { type: "string" },
      url: { type: "string" },
      class: { type: "string" },
      bundle: { type: "boolean", default: false },
      background: { type: "boolean", default: false },
      "no-autostart": { type: "boolean", default: false },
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
      return runWatch(config, values.background);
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
      return runInstallAddon(config, false, { args: autostartArgs(values), enabled: !values["no-autostart"] });
    case "update-addon":
      return runInstallAddon(config, true, { args: autostartArgs(values), enabled: true });
    case "autostart":
      return runAutostart(positionals[1], autostartArgs(values));
    case "history":
      return runHistory(positionals[1]);
    case "export":
      return runExport(positionals[1], values.out);
    case "library":
      return runLibrary(config, positionals.slice(1), {
        ...(values.name ? { name: values.name } : {}),
        ...(values.author ? { author: values.author } : {}),
        ...(values.notes ? { notes: values.notes } : {}),
        ...(values.tags ? { tags: values.tags } : {}),
        ...(values.build ? { build: values.build } : {}),
        ...(values.url ? { url: values.url } : {}),
        ...(values.out ? { out: values.out } : {}),
        ...(values.class ? { class: values.class } : {}),
        force: values.force,
        bundle: values.bundle,
      });
    case "doctor":
      return runDoctor(config);
    default:
      console.log(HELP);
      process.exitCode = 1;
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : err);
  // exitCode instead of exit(): exiting while fetch sockets are closing crashes Node on Windows
  // ("Assertion failed: !(handle->flags & UV_HANDLE_CLOSING)").
  process.exitCode = 1;
});
