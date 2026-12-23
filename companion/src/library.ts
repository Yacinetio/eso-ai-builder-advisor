import fs from "node:fs";
import path from "node:path";
import { configDir, type EsoPaths } from "./config.js";
import { parseLuaAssignments, toLuaAssignment, type LuaValue } from "./luaTable.js";
import { writeFileAtomic, type AddonResponse, type BuildRequest } from "./bridge.js";

/**
 * Shared builds: one JSON format for the in-game Builds page, share codes (`AIBA1:` + JSON), the local library
 * and the community library. Every reader runs `sanitizeBuild`, which mirrors the whitelist in the addon's Builds.lua.
 */
export const CODE_PREFIX = "AIBA1:";
export const LIBRARY_GLOBAL = "AIBuildAdvisor_Library";
export const MAX_LIBRARY_ENTRIES = 300;
export const DEFAULT_LIBRARY_URL = "https://raw.githubusercontent.com/Yacinetio/eso-ai-builder-advisor/master/library/index.json";
const MAX_DOWNLOAD_BYTES = 2_000_000;

export interface SharedGear {
  slot: string;
  name: string;
  set?: string;
  trait?: string;
  enchant?: string;
  armorType?: string;
  weaponType?: string;
}

export interface SharedBuild {
  name: string;
  author?: string;
  url?: string;
  notes?: string;
  goal?: string;
  content?: string;
  archetype?: string;
  summary?: string;
  tags?: string[];
  class?: string;
  level?: number;
  championPoints?: number;
  savedAt?: number;
  likes?: number;
  mundus?: string;
  food?: string;
  gear: SharedGear[];
  sets: { name: string; equipped?: number; max?: number }[];
  skillBars: { front: { slot: number; name: string }[]; back: { slot: number; name: string }[] };
  champion: { slot: number; name: string }[];
  stats?: Record<string, number>;
  attributes?: { health?: number; magicka?: number; stamina?: number };
}

const isObject = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);
const list = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);
const text = (v: unknown, max = 120): string | undefined => (typeof v === "string" && v ? v.slice(0, max) : undefined);
const whole = (v: unknown, min: number, max: number): number | undefined =>
  typeof v === "number" && Number.isInteger(v) && v >= min && v <= max ? v : undefined;
const put = <T extends object>(target: T, key: string, value: unknown): void => {
  if (value !== undefined) (target as Record<string, unknown>)[key] = value;
};

function sanitizeBar(v: unknown): { slot: number; name: string }[] {
  const out: { slot: number; name: string }[] = [];
  for (const entry of list(v)) {
    const slot = isObject(entry) ? whole(entry.slot, 3, 8) : undefined;
    const name = isObject(entry) ? text(entry.name) : undefined;
    if (slot !== undefined && name && out.length < 6) out.push({ slot, name });
  }
  return out;
}

/** Rebuilds a build from untrusted data, keeping only known fields of the expected type and size. */
export function sanitizeBuild(raw: unknown): SharedBuild | null {
  if (!isObject(raw)) return null;
  const name = text(raw.name);
  if (!name) return null;
  const skillBars = isObject(raw.skillBars) ? raw.skillBars : {};
  const build: SharedBuild = {
    name,
    gear: [],
    sets: [],
    skillBars: { front: sanitizeBar(skillBars.front), back: sanitizeBar(skillBars.back) },
    champion: [],
  };
  put(build, "author", text(raw.author, 60));
  put(build, "url", typeof raw.url === "string" && /^https:\/\/[^\s"<>]{1,200}$/.test(raw.url) ? raw.url : undefined);
  put(build, "notes", text(raw.notes, 400));
  put(build, "goal", text(raw.goal, 24));
  put(build, "content", text(raw.content, 24));
  put(build, "archetype", text(raw.archetype, 80));
  put(build, "summary", text(raw.summary, 400));
  put(build, "class", text(raw.class));
  put(build, "level", whole(raw.level, 0, 100));
  put(build, "championPoints", whole(raw.championPoints, 0, 100000));
  put(build, "savedAt", whole(raw.savedAt, 0, 4102444800));
  put(build, "likes", whole(raw.likes, 0, 10_000_000));
  put(build, "mundus", text(raw.mundus, 60));
  put(build, "food", text(raw.food, 80));

  const tags = list(raw.tags).map((t) => text(t, 24)).filter((t): t is string => !!t).slice(0, 6);
  if (tags.length) build.tags = tags;

  if (isObject(raw.stats)) {
    const stats: Record<string, number> = {};
    for (const [key, value] of Object.entries(raw.stats)) {
      if (Object.keys(stats).length >= 24) break;
      if (/^[A-Za-z][A-Za-z0-9]{0,23}$/.test(key) && typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 100_000_000) {
        stats[key] = Math.round(value * 100) / 100;
      }
    }
    if (Object.keys(stats).length) build.stats = stats;
  }
  if (isObject(raw.attributes)) {
    const attributes: NonNullable<SharedBuild["attributes"]> = {};
    for (const key of ["health", "magicka", "stamina"] as const) put(attributes, key, whole(raw.attributes[key], 0, 64));
    if (Object.keys(attributes).length) build.attributes = attributes;
  }

  for (const item of list(raw.gear)) {
    if (!isObject(item) || build.gear.length >= 16) continue;
    const slot = text(item.slot);
    const itemName = text(item.name);
    if (!slot || !itemName) continue;
    const gear: SharedGear = { slot, name: itemName };
    for (const key of ["set", "trait", "enchant", "armorType", "weaponType"] as const) put(gear, key, text(item[key]));
    build.gear.push(gear);
  }
  for (const set of list(raw.sets)) {
    const setName = isObject(set) ? text(set.name) : undefined;
    if (!isObject(set) || !setName || build.sets.length >= 10) continue;
    const entry: SharedBuild["sets"][number] = { name: setName };
    put(entry, "equipped", whole(set.equipped, 0, 12));
    put(entry, "max", whole(set.max, 0, 12));
    build.sets.push(entry);
  }
  for (const star of list(raw.champion)) {
    const slot = isObject(star) ? whole(star.slot, 1, 12) : undefined;
    const starName = isObject(star) ? text(star.name) : undefined;
    if (slot !== undefined && starName && build.champion.length < 12) build.champion.push({ slot, name: starName });
  }
  return build;
}

const sortKeys = (value: unknown): unknown =>
  Array.isArray(value)
    ? value.map(sortKeys)
    : isObject(value)
      ? Object.fromEntries(Object.keys(value).sort().map((k) => [k, sortKeys(value[k])]))
      : value;

/** Same text the in-game Export button produces, so it can be pasted into the Builds page. */
export function encodeShareCode(build: SharedBuild): string {
  return CODE_PREFIX + JSON.stringify(sortKeys(build));
}

export interface ParsedBuilds {
  builds: SharedBuild[];
  problems: string[];
}

/** Reads builds from share codes, one JSON build, a JSON array, or an index file ({ "builds": [...] }). */
export function parseBuildsText(input: string): ParsedBuilds {
  const source = input.trim();
  const result: ParsedBuilds = { builds: [], problems: [] };
  if (!source) {
    result.problems.push("Nothing to import.");
    return result;
  }
  const candidates: unknown[] = [];
  if (source.startsWith("[") || source.startsWith("{")) {
    try {
      const json: unknown = JSON.parse(source);
      candidates.push(...(Array.isArray(json) ? json : isObject(json) && Array.isArray(json.builds) ? json.builds : [json]));
    } catch (err) {
      result.problems.push(`The JSON is damaged (${err instanceof Error ? err.message : String(err)}).`);
      return result;
    }
  } else {
    const parts = source.split(CODE_PREFIX).slice(1);
    if (parts.length === 0) {
      result.problems.push("This is not an AI Build Advisor code or JSON file.");
      return result;
    }
    for (const part of parts) {
      try {
        candidates.push(JSON.parse(part.trim()));
      } catch {
        result.problems.push("A code is damaged.");
      }
    }
  }
  for (const candidate of candidates) {
    const build = sanitizeBuild(candidate);
    if (build) result.builds.push(build);
    else result.problems.push("An entry has no build in it.");
  }
  return result;
}

export interface BuildMeta {
  name: string;
  author?: string;
  notes?: string;
  tags?: string[];
}

const slotsOf = (v: unknown): unknown[] => (isObject(v) ? list(v.slotted) : []);

/** Converts an exported request (and its analysis, when available) into a shareable build. No character name is kept. */
export function buildFromRequest(request: BuildRequest, meta: BuildMeta, response?: AddonResponse | null): SharedBuild {
  const character = isObject(request.character) ? request.character : {};
  const consumables = isObject(request.consumables) ? request.consumables : {};
  const analysis = response && response.requestId === request.id && response.state === "done" ? response : undefined;
  const build = sanitizeBuild({
    name: meta.name,
    author: meta.author,
    notes: meta.notes,
    tags: meta.tags,
    goal: request.preferences?.goal,
    content: request.preferences?.content,
    archetype: analysis?.archetype,
    summary: analysis?.summary,
    savedAt: request.createdAt,
    class: character.class,
    level: character.level,
    championPoints: character.championPoints,
    gear: request.gear,
    sets: request.sets,
    skillBars: request.skillBars,
    champion: slotsOf(request.champion),
    stats: request.stats,
    attributes: request.attributes,
    mundus: consumables.mundus,
    food: consumables.food,
  });
  if (!build) throw new Error("The export has no usable build data.");
  return build;
}

/** Finds the builds saved in the in-game Builds page, anywhere in the SavedVariables. */
export function extractSavedBuilds(savedVariables: Record<string, LuaValue>): SharedBuild[] {
  const found: SharedBuild[] = [];
  const visit = (node: unknown, depth: number) => {
    if (depth > 6 || typeof node !== "object" || node === null) return;
    for (const [key, value] of Object.entries(node)) {
      if (key === "builds" && Array.isArray(value)) {
        for (const entry of value) {
          const build = sanitizeBuild(entry);
          if (build) found.push(build);
        }
      } else visit(value, depth + 1);
    }
  };
  visit(savedVariables["AIBuildAdvisor_SV"], 0);
  return found;
}

export function readSavedBuilds(paths: EsoPaths): SharedBuild[] {
  if (!fs.existsSync(paths.savedVariables)) return [];
  return extractSavedBuilds(parseLuaAssignments(fs.readFileSync(paths.savedVariables, "utf8")));
}

// ---------------------------------------------------------------------------
// Local and community storage
// ---------------------------------------------------------------------------
export const libraryDir = () => path.join(configDir(), "library");
const COMMUNITY_FILE = "community.cache.json";

const slug = (name: string) => name.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "-").replace(/^-+|-+$/g, "").slice(0, 60) || "build";
const keyOf = (b: SharedBuild) => `${b.name.toLowerCase()}|${(b.author ?? "").toLowerCase()}`;

function readJsonBuilds(file: string): SharedBuild[] {
  try {
    return parseBuildsText(fs.readFileSync(file, "utf8")).builds;
  } catch {
    return [];
  }
}

/** Builds you saved or imported yourself (one JSON file each). */
export function readLocalLibrary(dir = libraryDir()): SharedBuild[] {
  if (!fs.existsSync(dir)) return [];
  return fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".json") && f !== COMMUNITY_FILE && !f.endsWith(".cache.json"))
    .sort()
    .flatMap((f) => readJsonBuilds(path.join(dir, f)));
}

export function readCommunityCache(dir = libraryDir()): SharedBuild[] {
  const file = path.join(dir, COMMUNITY_FILE);
  return fs.existsSync(file) ? readJsonBuilds(file) : [];
}

export function saveToLocalLibrary(build: SharedBuild, dir = libraryDir()): string {
  const file = path.join(dir, `${slug(build.name)}${build.author ? `-${slug(build.author)}` : ""}.json`);
  writeFileAtomic(file, JSON.stringify(sortKeys(build), null, 2) + "\n");
  return file;
}

/** Local builds win over community ones with the same name and author. */
export function mergeBuilds(...lists: SharedBuild[][]): SharedBuild[] {
  const seen = new Set<string>();
  const merged: SharedBuild[] = [];
  for (const entries of lists) {
    for (const build of entries) {
      const key = keyOf(build);
      if (seen.has(key)) continue;
      seen.add(key);
      merged.push(build);
    }
  }
  return merged.slice(0, MAX_LIBRARY_ENTRIES);
}

export async function fetchCommunityBuilds(url: string, fetchImpl: typeof fetch = fetch): Promise<SharedBuild[]> {
  const parsed = new URL(url);
  const local = parsed.hostname === "localhost" || parsed.hostname === "127.0.0.1";
  if (parsed.protocol !== "https:" && !(local && parsed.protocol === "http:")) {
    throw new Error("The library URL must use https.");
  }
  const response = await fetchImpl(url, { signal: AbortSignal.timeout(20_000), redirect: "follow" });
  if (!response.ok) throw new Error(`The library server returned HTTP ${response.status}.`);
  const body = await response.text();
  if (body.length > MAX_DOWNLOAD_BYTES) throw new Error("The library file is too large.");
  const { builds, problems } = parseBuildsText(body);
  if (builds.length === 0) throw new Error(problems[0] ?? "The library file has no builds.");
  return builds;
}

export function writeCommunityCache(builds: SharedBuild[], dir = libraryDir()): void {
  writeFileAtomic(path.join(dir, COMMUNITY_FILE), JSON.stringify(builds.map((b) => sortKeys(b))) + "\n");
}

/** Writes the library the addon shows (Data/Library.lua, loaded on /reloadui). */
export function writeLibraryFile(paths: EsoPaths, builds: SharedBuild[], source: string): void {
  const file = path.join(paths.addonDir, "Data", "Library.lua");
  const header = "Generated by the AI Build Advisor companion app. Do not edit by hand.";
  const value = { updatedAt: Math.floor(Date.now() / 1000), source, builds: builds.slice(0, MAX_LIBRARY_ENTRIES) };
  writeFileAtomic(file, toLuaAssignment(LIBRARY_GLOBAL, value, header));
}

export function formatLibraryList(builds: SharedBuild[]): string {
  if (builds.length === 0) return "The library is empty. Try: aiba library sync";
  return builds
    .map((b) => {
      const meta = [b.class, b.goal, b.content, b.archetype].filter(Boolean).join(" / ");
      return `- ${b.name}${b.author ? ` by ${b.author}` : ""}${meta ? ` (${meta})` : ""}`;
    })
    .join("\n");
}

/** Checks every build file in a folder (used by contributors and the maintainers' index). */
export function validateLibraryFolder(dir: string): { builds: SharedBuild[]; problems: string[] } {
  const builds: SharedBuild[] = [];
  const problems: string[] = [];
  const seen = new Set<string>();
  const files = fs.readdirSync(dir).filter((f) => f.endsWith(".json")).sort();
  for (const file of files) {
    const parsed = parseBuildsText(fs.readFileSync(path.join(dir, file), "utf8"));
    problems.push(...parsed.problems.map((p) => `${file}: ${p}`));
    for (const build of parsed.builds) {
      if (!build.author) problems.push(`${file}: "${build.name}" needs an author.`);
      if (build.skillBars.front.length + build.skillBars.back.length === 0) problems.push(`${file}: "${build.name}" has no skills.`);
      if (seen.has(keyOf(build))) problems.push(`${file}: duplicate build "${build.name}" by ${build.author ?? "?"}.`);
      seen.add(keyOf(build));
      builds.push(build);
    }
  }
  return { builds, problems };
}
