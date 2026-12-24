import fs from "node:fs";
import path from "node:path";
import { writeFileAtomic } from "./bridge.js";
import { libraryDir, sanitizeBuild, type SharedBuild } from "./library.js";
import { escapeLuaString } from "./luaTable.js";

/**
 * Builds from eso-hub.com (used with ESO-Hub's permission). Each class page embeds its top builds as JSON;
 * each build page is read for its sets, skill bars, slotted champion stars, attributes, mundus and food.
 * Requests are sequential and spaced out, and builds already downloaded are not fetched again.
 */
export const ESO_HUB_ORIGIN = "https://eso-hub.com";
export const ESO_HUB_CLASSES = ["arcanist", "dragonknight", "necromancer", "nightblade", "sorcerer", "templar", "warden"] as const;
export const ESO_HUB_CACHE_FILE = "esohub.cache.json";
export const ESO_HUB_GLOBAL = "AIBuildAdvisor_EsoHub";
export const ESO_HUB_BUNDLE_FILE = "Bundled/EsoHubBuilds.lua";
/** eso-hub serves 30 builds per list page and stops after page 5. */
const LIST_PAGE_SIZE = 30;
const MAX_LIST_PAGES = 5;
const USER_AGENT = "AIBuildAdvisor/0.1 (+https://github.com/Yacinetio/eso-ai-builder-advisor)";
const MAX_PAGE_BYTES = 3_000_000;
const BUILD_URL = /^https:\/\/eso-hub\.com\/en\/builds\/[^/?#]+\/[0-9a-f-]{36}\/[a-z0-9-]+$/;

export interface EsoHubEntry {
  name: string;
  url: string;
  author?: string;
  class?: string;
  role?: string;
  gameMode?: string;
  subclassing?: boolean;
  likes?: number;
}

const ENTITIES: Record<string, string> = { amp: "&", quot: '"', "#039": "'", apos: "'", lt: "<", gt: ">", nbsp: " " };
export const decodeEntities = (s: string): string =>
  s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+\d*);/gi, (all, code: string) => {
    if (code in ENTITIES) return ENTITIES[code]!;
    if (code[0] === "#") {
      const n = code[1] === "x" || code[1] === "X" ? parseInt(code.slice(2), 16) : parseInt(code.slice(1), 10);
      return Number.isFinite(n) && n > 0 && n < 0x110000 ? String.fromCodePoint(n) : all;
    }
    return all;
  });
const plain = (html: string): string => decodeEntities(html.replace(/<[^>]*>/g, " ")).replace(/\s+/g, " ").trim();

/** The builds listed on a class page (the `initial-data` of its search component). */
export function parseEsoHubList(html: string): EsoHubEntry[] {
  const raw = html.match(/<dynamic-search-new\b[^>]*\binitial-data="([^"]*)"/)?.[1];
  if (!raw) return [];
  let data: unknown;
  try {
    data = JSON.parse(decodeEntities(raw));
  } catch {
    return [];
  }
  const entries: EsoHubEntry[] = [];
  for (const item of Array.isArray(data) ? data : []) {
    if (typeof item !== "object" || item === null) continue;
    const r = item as Record<string, unknown>;
    if (typeof r.name !== "string" || typeof r.url !== "string" || !BUILD_URL.test(r.url)) continue;
    const name = r.name.replace(/[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\uFE0F\u200D]/gu, "").replace(/\s+/g, " ").trim();
    if (!name) continue;
    const entry: EsoHubEntry = { name, url: r.url };
    if (typeof r.author === "string") entry.author = r.author;
    if (typeof r.class === "string") entry.class = r.class;
    if (typeof r.combat_role === "string") entry.role = r.combat_role;
    if (typeof r.game_mode === "string") entry.gameMode = r.game_mode;
    if (r.subclassing === true) entry.subclassing = true;
    if (typeof r.likes === "number") entry.likes = r.likes;
    entries.push(entry);
  }
  return entries;
}

/** The HTML between the first match of `start` and the first match of any `end` after it. */
function section(html: string, start: RegExp, ends: RegExp[]): string {
  const from = html.search(start);
  if (from < 0) return "";
  const rest = html.slice(from + 1);
  const stops = ends.map((e) => rest.search(e)).filter((i) => i >= 0);
  return rest.slice(0, stops.length ? Math.min(...stops) : undefined);
}

function parseBar(html: string): { slot: number; name: string }[] {
  const bar: { slot: number; name: string }[] = [];
  for (const li of html.split(/<li\b/).slice(1)) {
    const name = li.match(/<a class="block font-bold"[^>]*>([\s\S]*?)<\/a>/)?.[1];
    const position = li.match(/text-center w-12">\s*([^<]+?)\s*</)?.[1];
    if (!name || !position) continue;
    const slot = /ultimate/i.test(position) ? 8 : Number(position) + 2;
    if (slot >= 3 && slot <= 8 && !bar.some((s) => s.slot === slot)) bar.push({ slot, name: plain(name) });
  }
  return bar.sort((a, b) => a.slot - b.slot);
}

const TREE_BASE: Record<string, number> = { craft: 1, combat: 5, conditioning: 9 };
const TWO_HANDED = /^(?:Frontbar|Backbar)?\s*(?:Bow|[\w ]*Staff|Greatsword|Battle Axe|Maul)\b/;

function parseSets(html: string): { name: string; equipped?: number }[] {
  const sets: { name: string; equipped?: number }[] = [];
  const groups = html.split(/<a href="https:\/\/eso-hub\.com\/en\/sets\/[^"]+"[^>]*class="text-xl font-bold[^"]*">/).slice(1);
  for (const group of groups) {
    const name = plain(group.slice(0, group.indexOf("</a>")));
    let pieces = 0;
    for (const piece of group.split(/<div class="flex items-center gap-6 bg-white\/5/).slice(1)) {
      pieces += TWO_HANDED.test(plain(piece.replace(/^[^>]*>/, ""))) ? 2 : 1;
    }
    if (name && !sets.some((s) => s.name === name)) sets.push(pieces ? { name, equipped: Math.min(pieces, 12) } : { name });
  }
  return sets;
}

function parseChampion(html: string): { slot: number; name: string }[] {
  const used: Record<string, number> = { craft: 0, combat: 0, conditioning: 0 };
  const stars: { slot: number; name: string }[] = [];
  for (const m of html.matchAll(/<a href="https:\/\/eso-hub\.com\/en\/champion-points\/star\/[^"\/?#]+"[^>]*>([\s\S]*?)<\/a>/g)) {
    const block = m[1]!;
    // The Craft tree's icons are named "world".
    const icon = block.match(/champion_bar_(craft|world|combat|conditioning)_/)?.[1];
    const tree = icon === "world" ? "craft" : icon;
    const name = block.match(/<div class="grow shrink font-medium">([^<]+)<\/div>/)?.[1];
    if (!tree || !name || used[tree]! >= 4) continue;
    stars.push({ slot: TREE_BASE[tree]! + used[tree]!, name: plain(name) });
    used[tree]!++;
  }
  return stars;
}

const ARMOR_SLOTS: Record<string, string> = {
  head: "head", shoulders: "shoulders", chest: "chest", hands: "hands", belt: "waist", legs: "legs", feet: "feet", neck: "neck",
};
const SLOT_NAMES: Record<string, string> = {
  head: "Head", shoulders: "Shoulders", chest: "Chest", hands: "Hands", waist: "Waist", legs: "Legs", feet: "Feet", neck: "Necklace",
};

/** Every worn piece of the "Armor Sets" section: slot, set, weight or weapon, trait and enchant (eso-hub names no exact items). */
function parseGear(html: string): NonNullable<SharedBuild["gear"]> {
  const gear: NonNullable<SharedBuild["gear"]> = [];
  const groups = html.split(/<a href="https:\/\/eso-hub\.com\/en\/sets\/[^"]+"[^>]*class="text-xl font-bold[^"]*">/).slice(1);
  let rings = 0;
  for (const group of groups) {
    const set = plain(group.slice(0, group.indexOf("</a>")));
    for (const piece of group.split(/<div class="flex items-center gap-6 bg-white\/5/).slice(1)) {
      const icon = piece.match(/characterwindow\/gearslot_(\w+)\.png"[^>]*>[\s\S]*?<\/picture>([\s\S]*?)<\/div>/);
      if (!icon) continue;
      const kind = icon[1]!;
      const label = plain(icon[2]!);
      const trait = piece.match(/\/traits\/(?:weapon|armor|jewelry)\/[^"]*"[^>]*>([\s\S]*?)<\/a>/)?.[1];
      const enchant = piece.match(/\/enchanting-runes-and-glyphs\/glyph\/[^"]*"[^>]*>([\s\S]*?)<\/a>/)?.[1];
      const item: NonNullable<SharedBuild["gear"]>[number] = { slot: "", name: "" };
      if (kind === "mainhand") {
        const bar = /Backbar/.test(piece) ? "backup" : "main";
        const second = /\(Secondary\)/.test(label);
        const weapon = label.replace(/\((?:Primary|Secondary)\)/, "").trim() || "Weapon";
        item.slot = bar === "main" ? (second ? "offHand" : "mainHand") : second ? "backupOff" : "backupMain";
        item.name = weapon;
        item.weaponType = weapon;
      } else if (kind === "ring") {
        if (rings >= 2) continue;
        item.slot = rings++ === 0 ? "ring1" : "ring2";
        item.name = "Ring";
      } else if (ARMOR_SLOTS[kind]) {
        item.slot = ARMOR_SLOTS[kind]!;
        item.name = kind === "neck" ? "Necklace" : `${label} ${SLOT_NAMES[item.slot]}`.trim();
        if (kind !== "neck" && /^(Light|Medium|Heavy)$/.test(label)) item.armorType = label;
      } else continue;
      if (set) item.set = set;
      if (trait) item.trait = plain(trait);
      if (enchant) item.enchant = plain(enchant);
      if (!gear.some((g) => g.slot === item.slot)) gear.push(item);
    }
  }
  return gear;
}

function parseAttributes(html: string): SharedBuild["attributes"] {
  const block = section(html, />\s*Attributes\s*</, [/<\/ul>/]);
  const out: Record<string, number> = {};
  for (const m of block.matchAll(/<div>\s*(Health|Magicka|Stamina)\s*<\/div>\s*<div class="points">\s*(\d+)/g)) {
    const value = Number(m[2]);
    if (value <= 64) out[m[1]!.toLowerCase()] = value;
  }
  return Object.keys(out).length ? out : undefined;
}

const GOALS: [RegExp, string][] = [[/tank/i, "tank"], [/heal|support/i, "healer"], [/damage|dps|stamina|magicka/i, "dps"], [/solo/i, "hybrid"]];

/** Turns one build page into a shared build, or null when it has no skills. */
export function parseEsoHubBuild(html: string, entry: EsoHubEntry): SharedBuild | null {
  const skills = section(html, />\s*Front Bar\s*</, [/>\s*Champion Points\s*</, /Plan a skill bar/]);
  const back = skills.search(/>\s*Back Bar\s*</);
  const front = parseBar(back >= 0 ? skills.slice(0, back) : skills);
  const backBar = back >= 0 ? parseBar(skills.slice(back)) : [];
  if (front.length + backBar.length === 0) return null;

  const armorHtml = section(html, />\s*Armor Sets\s*</, [/>\s*Skills\s*</, />\s*Front Bar\s*</]);
  const sets = parseSets(armorHtml);
  const gear = parseGear(armorHtml);
  // Only the build's slotted stars carry a champion_bar_* icon, so the whole page can be scanned
  // (the "Champion Points" heading also appears in the site menu).
  const champion = parseChampion(html);
  const description = html.match(/<meta name="description" content="([^"]*)"/)?.[1];
  const mundus = html.match(/href="https:\/\/eso-hub\.com\/en\/mundus-stones\/[^"]+"[^>]*>([\s\S]*?)<\/a>/)?.[1];
  const food = html.match(/href="https:\/\/eso-hub\.com\/en\/food-drinks\/[^"]+"[^>]*>([\s\S]*?)<\/a>/)?.[1];
  const tags = ["eso-hub", entry.gameMode, entry.role, entry.subclassing ? "Subclassing" : undefined].filter((t): t is string => !!t);

  return sanitizeBuild({
    name: entry.name,
    author: entry.author ? `${entry.author} (eso-hub.com)` : "eso-hub.com",
    url: entry.url,
    class: entry.class,
    goal: GOALS.find(([re]) => re.test(entry.role ?? ""))?.[1],
    content: entry.gameMode?.toLowerCase() === "pvp" ? "pvp" : undefined,
    notes: description ? decodeEntities(description).trim() : undefined,
    likes: entry.likes,
    tags,
    gear,
    sets,
    skillBars: { front, back: backBar },
    champion,
    attributes: parseAttributes(html),
    mundus: mundus ? plain(mundus) : undefined,
    food: food ? plain(food) : undefined,
  });
}

// ---------------------------------------------------------------------------
// Download
// ---------------------------------------------------------------------------
export interface EsoHubCache {
  builds: Record<string, SharedBuild | null>;
}

const cacheFile = (dir: string) => path.join(dir, ESO_HUB_CACHE_FILE);

export function readEsoHubCache(dir = libraryDir()): EsoHubCache {
  try {
    const raw = JSON.parse(fs.readFileSync(cacheFile(dir), "utf8")) as { builds?: Record<string, unknown> };
    const builds: EsoHubCache["builds"] = {};
    for (const [url, value] of Object.entries(raw.builds ?? {})) {
      if (BUILD_URL.test(url)) builds[url] = value === null ? null : sanitizeBuild(value);
    }
    return { builds };
  } catch {
    return { builds: {} };
  }
}

export function writeEsoHubCache(cache: EsoHubCache, dir = libraryDir()): void {
  writeFileAtomic(cacheFile(dir), JSON.stringify(cache) + "\n");
}

/** Builds from the last eso-hub download, most liked first as listed. */
export function readEsoHubBuilds(dir = libraryDir()): SharedBuild[] {
  return Object.values(readEsoHubCache(dir).builds).filter((b): b is SharedBuild => !!b);
}

export interface EsoHubOptions {
  classes?: readonly string[];
  perClass?: number;
  delayMs?: number;
  refresh?: boolean;
  fetchImpl?: typeof fetch;
  log?: (msg: string) => void;
  dir?: string;
}

class HttpError extends Error {
  constructor(readonly status: number, url: string) {
    super(`eso-hub.com returned HTTP ${status} for ${url}`);
  }
}

async function getPageOnce(url: string, fetchImpl: typeof fetch): Promise<string> {
  const response = await fetchImpl(url, {
    headers: { "User-Agent": USER_AGENT, Accept: "text/html,application/xhtml+xml", "Accept-Language": "en" },
    signal: AbortSignal.timeout(20_000),
  });
  if (!response.ok) {
    await response.body?.cancel().catch(() => {});
    throw new HttpError(response.status, url);
  }
  const body = await response.text();
  if (body.length > MAX_PAGE_BYTES) throw new Error(`The page ${url} is too large.`);
  return body;
}

/** One retry after a pause for "too many requests"/"forbidden" answers, which are often temporary. */
async function getPage(url: string, fetchImpl: typeof fetch, retryDelayMs: number): Promise<string> {
  try {
    return await getPageOnce(url, fetchImpl);
  } catch (err) {
    if (!(err instanceof HttpError) || ![403, 429, 503].includes(err.status)) throw err;
    if (retryDelayMs > 0) await new Promise((r) => setTimeout(r, retryDelayMs));
    return getPageOnce(url, fetchImpl);
  }
}

const BLOCKED_HELP =
  "eso-hub.com refused the request (HTTP 403). Its protection sometimes blocks automatic downloads from some networks or after many requests. " +
  "Wait a while and run the command again (builds already downloaded are kept), try another network (e.g. without VPN), or use the Library's eso-hub links and \"Import a build as text\".";

/** Downloads the listed builds of each class, skipping builds already in the cache unless `refresh` is set. */
export async function syncEsoHub(
  options: EsoHubOptions = {},
): Promise<{ builds: SharedBuild[]; fetched: number; failed: number; blocked: boolean }> {
  const fetchImpl = options.fetchImpl ?? fetch;
  const log = options.log ?? (() => {});
  const delay = options.delayMs ?? 1500;
  const retryDelay = delay > 0 ? Math.max(delay * 10, 15_000) : 0;
  const wait = () => (delay > 0 ? new Promise((r) => setTimeout(r, delay)) : Promise.resolve());
  const classes = options.classes?.length ? options.classes : ESO_HUB_CLASSES;
  for (const cls of classes) {
    if (!ESO_HUB_CLASSES.includes(cls as (typeof ESO_HUB_CLASSES)[number])) throw new Error(`Unknown class "${cls}". Use: ${ESO_HUB_CLASSES.join(", ")}`);
  }
  const cache = readEsoHubCache(options.dir);
  const ordered: string[] = [];
  let fetched = 0;
  let failed = 0;
  let refusedInARow = 0;
  let blocked = false;
  let complete = true;
  let first = true;
  const refused = (err: unknown) => err instanceof HttpError && [403, 429, 503].includes(err.status);

  for (const cls of classes) {
    if (blocked) break;
    if (!first) await wait();
    first = false;
    let entries: EsoHubEntry[] = [];
    const limit = options.perClass ?? LIST_PAGE_SIZE * MAX_LIST_PAGES;
    try {
      for (let page = 1; page <= MAX_LIST_PAGES && entries.length < limit; page++) {
        if (page > 1) await wait();
        const url = `${ESO_HUB_ORIGIN}/en/builds/${cls}${page > 1 ? `?page=${page}` : ""}`;
        const found = parseEsoHubList(await getPage(url, fetchImpl, retryDelay));
        entries.push(...found.filter((e) => !entries.some((known) => known.url === e.url)));
        if (found.length < LIST_PAGE_SIZE) break;
      }
      entries = entries.slice(0, limit);
    } catch (err) {
      failed++;
      complete = false;
      log(`${cls}: could not read the build list: ${err instanceof Error ? err.message : String(err)}`);
      if (refused(err) && ++refusedInARow >= 2) blocked = true;
      if (entries.length === 0 || blocked) continue;
    }
    log(`${cls}: ${entries.length} builds listed`);
    for (const entry of entries) {
      if (ordered.includes(entry.url)) continue;
      ordered.push(entry.url);
      if (!options.refresh && entry.url in cache.builds) continue;
      await wait();
      try {
        cache.builds[entry.url] = parseEsoHubBuild(await getPage(entry.url, fetchImpl, retryDelay), entry);
        fetched++;
        refusedInARow = 0;
        if (!cache.builds[entry.url]) log(`  skipped "${entry.name}" (no skills found)`);
      } catch (err) {
        failed++;
        log(`  could not read "${entry.name}": ${err instanceof Error ? err.message : String(err)}`);
        if (refused(err) && ++refusedInARow >= 2) {
          blocked = true;
          complete = false;
          break;
        }
      }
    }
    writeEsoHubCache(cache, options.dir);
  }
  if (blocked) log(BLOCKED_HELP);

  const kept: EsoHubCache = { builds: {} };
  for (const url of ordered) if (url in cache.builds) kept.builds[url] = cache.builds[url] ?? null;
  // Builds of classes not read this time (other classes, or a failed/blocked run) stay.
  if (options.classes?.length || !complete) {
    for (const [url, build] of Object.entries(cache.builds)) if (!(url in kept.builds)) kept.builds[url] = build;
  }
  writeEsoHubCache(kept, options.dir);
  return { builds: Object.values(kept.builds).filter((b): b is SharedBuild => !!b), fetched, failed, blocked };
}

// ---------------------------------------------------------------------------
// Bundle shipped with the addon
// ---------------------------------------------------------------------------
const LUA_IDENTIFIER = /^[A-Za-z_][A-Za-z0-9_]*$/;

/** Lua literal without whitespace, one build per line, so the bundled file stays small. */
function compactLua(value: unknown): string {
  if (value === null || value === undefined) return "nil";
  if (typeof value === "boolean") return value ? "true" : "false";
  if (typeof value === "number") return Number.isFinite(value) ? String(value) : "0";
  if (typeof value === "string") return escapeLuaString(value);
  if (Array.isArray(value)) return `{${value.map(compactLua).join(",")}}`;
  if (typeof value === "object") {
    const parts = Object.entries(value as Record<string, unknown>)
      .filter(([, v]) => v !== undefined)
      .map(([k, v]) => `${LUA_IDENTIFIER.test(k) ? k : `[${escapeLuaString(k)}]`}=${compactLua(v)}`);
    return `{${parts.join(",")}}`;
  }
  throw new TypeError(`Cannot serialize ${typeof value} to Lua`);
}

/** The Lua file the addon ships in Bundled/: every eso-hub build, readable without the companion. */
export function esoHubBundleLua(builds: SharedBuild[], updatedAt = Math.floor(Date.now() / 1000)): string {
  const lines = [
    "-- Builds from eso-hub.com, used with ESO-Hub's permission. Each build links to its guide and credits its author.",
    `-- Generated by the AI Build Advisor companion ("aiba library eso-hub --bundle"). Do not edit by hand.`,
    `${ESO_HUB_GLOBAL} = { updatedAt = ${updatedAt}, source = "eso-hub.com", builds = {} }`,
    `local B = ${ESO_HUB_GLOBAL}.builds`,
  ];
  for (const build of builds) {
    const clean = sanitizeBuild(build);
    if (clean) lines.push(`B[#B + 1] = ${compactLua(clean)}`);
  }
  return lines.join("\n") + "\n";
}

export function writeEsoHubBundle(file: string, builds: SharedBuild[]): number {
  const content = esoHubBundleLua(builds);
  writeFileAtomic(file, content);
  return content.split("\n").filter((l) => l.startsWith("B[")).length;
}
