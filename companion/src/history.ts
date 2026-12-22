import fs from "node:fs";
import path from "node:path";
import { configDir } from "./config.js";
import type { AddonResponse, BuildRequest } from "./bridge.js";

/** Compact record of one analysis, kept per character so builds can be compared over time. */
export interface HistoryEntry {
  requestId: string;
  createdAt: number;
  character: { name: string; class?: string; level?: number; championPoints?: number };
  preferences: { goal?: string; content?: string; changeLevel?: string; focus?: string };
  provider?: string;
  model?: string;
  archetype?: string;
  summary?: string;
  suggestions: { category: string; priority: string; title: string; recommended: string }[];
  build: BuildSnapshot;
}

export interface BuildSnapshot {
  sets: string[];
  gear: string[];
  frontBar: string[];
  backBar: string[];
  champion: string[];
}

export interface BuildDiff {
  added: Partial<Record<keyof BuildSnapshot, string[]>>;
  removed: Partial<Record<keyof BuildSnapshot, string[]>>;
}

const MAX_ENTRIES = 50;
const asArray = (v: unknown): Record<string, unknown>[] =>
  Array.isArray(v) ? v.filter((x): x is Record<string, unknown> => typeof x === "object" && x !== null) : [];
const str = (v: unknown): string | undefined => (typeof v === "string" && v ? v : undefined);

export function snapshotBuild(request: BuildRequest): BuildSnapshot {
  const bars = (request.skillBars ?? {}) as Record<string, unknown>;
  const champion = (request.champion ?? {}) as Record<string, unknown>;
  const bar = (key: string) => asArray(bars[key]).map((s) => str(s.name)).filter((n): n is string => !!n);
  return {
    sets: asArray(request.sets).map((s) => str(s.name)).filter((n): n is string => !!n),
    gear: asArray(request.gear)
      .map((g) => {
        const name = str(g.name);
        if (!name) return undefined;
        const extra = [str(g.trait), str(g.enchant)].filter(Boolean).join(", ");
        return `${str(g.slot) ?? "?"}: ${name}${extra ? ` (${extra})` : ""}`;
      })
      .filter((n): n is string => !!n),
    frontBar: bar("front"),
    backBar: bar("back"),
    champion: asArray(champion.slotted).map((s) => str(s.name)).filter((n): n is string => !!n),
  };
}

export function toHistoryEntry(request: BuildRequest, response: AddonResponse): HistoryEntry {
  const c = (request.character ?? {}) as Record<string, unknown>;
  const num = (v: unknown) => (typeof v === "number" ? v : undefined);
  return {
    requestId: request.id,
    createdAt: request.createdAt,
    character: {
      name: str(c.name) ?? "Unknown",
      ...(str(c.class) ? { class: str(c.class) } : {}),
      ...(num(c.level) !== undefined ? { level: num(c.level) } : {}),
      ...(num(c.championPoints) !== undefined ? { championPoints: num(c.championPoints) } : {}),
    },
    preferences: { ...request.preferences },
    ...(response.provider ? { provider: response.provider } : {}),
    ...(response.model ? { model: response.model } : {}),
    ...(response.archetype ? { archetype: response.archetype } : {}),
    ...(response.summary ? { summary: response.summary } : {}),
    suggestions: (response.suggestions ?? []).map((s) => ({
      category: s.category,
      priority: s.priority,
      title: s.title,
      recommended: s.recommended,
    })),
    build: snapshotBuild(request),
  };
}

export function historyDir(): string {
  return path.join(configDir(), "history");
}

function fileFor(dir: string, characterName: string): string {
  const safe = characterName.replace(/[^\p{L}\p{N}_-]+/gu, "_").slice(0, 60) || "unknown";
  return path.join(dir, `${safe}.json`);
}

export function readHistory(characterName: string, dir = historyDir()): HistoryEntry[] {
  const file = fileFor(dir, characterName);
  if (!fs.existsSync(file)) return [];
  try {
    const data: unknown = JSON.parse(fs.readFileSync(file, "utf8"));
    return Array.isArray(data) ? (data as HistoryEntry[]) : [];
  } catch {
    return [];
  }
}

export function listCharacters(dir = historyDir()): string[] {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -5));
}

/** Appends an entry (replacing one with the same request id) and keeps the newest MAX_ENTRIES. */
export function recordHistory(request: BuildRequest, response: AddonResponse, dir = historyDir()): HistoryEntry {
  const entry = toHistoryEntry(request, response);
  const entries = readHistory(entry.character.name, dir).filter((e) => e.requestId !== entry.requestId);
  entries.push(entry);
  entries.sort((a, b) => a.createdAt - b.createdAt);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(fileFor(dir, entry.character.name), JSON.stringify(entries.slice(-MAX_ENTRIES), null, 2), "utf8");
  return entry;
}

export function diffBuilds(before: BuildSnapshot, after: BuildSnapshot): BuildDiff {
  const diff: BuildDiff = { added: {}, removed: {} };
  for (const key of Object.keys(after) as (keyof BuildSnapshot)[]) {
    const a = new Set(before[key] ?? []);
    const b = new Set(after[key] ?? []);
    const added = [...b].filter((x) => !a.has(x));
    const removed = [...a].filter((x) => !b.has(x));
    if (added.length) diff.added[key] = added;
    if (removed.length) diff.removed[key] = removed;
  }
  return diff;
}

export function formatDiff(diff: BuildDiff): string[] {
  const lines: string[] = [];
  for (const key of Object.keys(diff.added) as (keyof BuildSnapshot)[]) for (const v of diff.added[key] ?? []) lines.push(`+ [${key}] ${v}`);
  for (const key of Object.keys(diff.removed) as (keyof BuildSnapshot)[]) for (const v of diff.removed[key] ?? []) lines.push(`- [${key}] ${v}`);
  return lines;
}

/** Shareable Markdown summary of one analysis (build plus the advice that was given). */
export function formatBuildMarkdown(e: HistoryEntry): string {
  const c = e.character;
  const date = new Date(e.createdAt * 1000).toISOString().slice(0, 10);
  const list = (title: string, items: string[]) => (items.length ? [`## ${title}`, ...items.map((i) => `- ${i}`), ""] : []);
  const goal = [e.preferences.goal, e.preferences.content].filter(Boolean).join(" / ");
  const out = [
    `# ${c.name}${e.archetype ? ` - ${e.archetype}` : ""}`,
    "",
    [c.class, c.level !== undefined ? `Level ${c.level}` : "", c.championPoints !== undefined ? `${c.championPoints} CP` : "", goal, date]
      .filter(Boolean)
      .join(" | "),
    "",
    ...(e.summary ? [e.summary, ""] : []),
    ...list("Sets", e.build.sets),
    ...list("Front bar", e.build.frontBar),
    ...list("Back bar", e.build.backBar),
    ...list("Champion", e.build.champion),
    ...list("Gear", e.build.gear),
    ...list(
      "Advice",
      e.suggestions.map((s) => `**${s.title}** [${s.category}, ${s.priority}]: ${s.recommended}`),
    ),
    "_Generated by AI Build Advisor. AI advice can be wrong; verify it in game._",
    "",
  ];
  return out.join("\n");
}

export function formatHistory(entries: HistoryEntry[]): string {
  if (entries.length === 0) return "No analyses recorded yet.";
  const out: string[] = [];
  entries.forEach((e, i) => {
    const date = new Date(e.createdAt * 1000).toISOString().slice(0, 16).replace("T", " ");
    const goal = [e.preferences.goal, e.preferences.content].filter(Boolean).join("/");
    out.push(`#${i + 1}  ${date}  ${e.archetype ?? "(no archetype)"}  [${goal || "?"}]  ${e.suggestions.length} suggestions`);
    const prev = entries[i - 1];
    if (prev) {
      const lines = formatDiff(diffBuilds(prev.build, e.build));
      out.push(...(lines.length ? lines.map((l) => `      ${l}`) : ["      (build unchanged since the previous analysis)"]));
    }
  });
  return out.join("\n");
}
