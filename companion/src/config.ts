import fs from "node:fs";
import os from "node:os";
import path from "node:path";

export const ADDON_NAME = "AIBuildAdvisor";
export const DEFAULT_PORT = 47823;
export const DEFAULT_MODEL = "openrouter/auto";
export const COMPANION_VERSION = "0.1.0";

export interface AppConfig {
  /** First ESO folder; kept for commands that act on one server. */
  esoDir: string | null;
  /** Every ESO folder to serve: just the explicit one, or all detected servers (live, liveeu, pts). */
  esoDirs: string[];
  model: string;
  port: number;
}

export interface EsoPaths {
  savedVariables: string;
  addonDir: string;
  responseFile: string;
  statusFile: string;
}

export function configDir(): string {
  const base = process.env.APPDATA ?? path.join(os.homedir(), ".config");
  return path.join(base, "eso-ai-build-advisor");
}

export function findEsoDirs(): string[] {
  const home = os.homedir();
  const documents = [
    path.join(home, "Documents"),
    path.join(home, "OneDrive", "Documents"),
    process.env.OneDrive ? path.join(process.env.OneDrive, "Documents") : null,
  ].filter((p): p is string => p !== null);

  const found = new Set<string>();
  for (const doc of documents) {
    for (const server of ["live", "liveeu", "pts"]) {
      const dir = path.join(doc, "Elder Scrolls Online", server);
      if (fs.existsSync(path.join(dir, "AddOns"))) found.add(dir);
    }
  }
  return [...found];
}

export function loadConfig(overrides: Partial<AppConfig> = {}): AppConfig {
  let fileConfig: Partial<AppConfig> = {};
  const file = path.join(configDir(), "config.json");
  if (fs.existsSync(file)) {
    fileConfig = JSON.parse(fs.readFileSync(file, "utf8")) as Partial<AppConfig>;
  }
  const envPort = process.env.AIBA_PORT ? Number(process.env.AIBA_PORT) : undefined;
  const explicitDir = overrides.esoDir ?? process.env.AIBA_ESO_DIR ?? fileConfig.esoDir;
  const esoDirs = explicitDir ? [explicitDir] : findEsoDirs();
  return {
    esoDir: esoDirs[0] ?? null,
    esoDirs,
    model: overrides.model ?? process.env.AIBA_MODEL ?? fileConfig.model ?? DEFAULT_MODEL,
    port: overrides.port ?? envPort ?? fileConfig.port ?? DEFAULT_PORT,
  };
}

export function esoPaths(esoDir: string): EsoPaths {
  const addonDir = path.join(esoDir, "AddOns", ADDON_NAME);
  return {
    savedVariables: path.join(esoDir, "SavedVariables", `${ADDON_NAME}.lua`),
    addonDir,
    responseFile: path.join(addonDir, "Data", "Response.lua"),
    statusFile: path.join(addonDir, "Data", "Status.lua"),
  };
}
