export const CATEGORIES = [
  "gear", "sets", "traits", "enchants", "skills", "passives", "subclass",
  "champion", "attributes", "mundus", "food", "rotation", "other",
] as const;
export type Category = (typeof CATEGORIES)[number];

export const PRIORITIES = ["high", "medium", "low"] as const;
export type Priority = (typeof PRIORITIES)[number];

export interface Suggestion {
  category: Category;
  priority: Priority;
  title: string;
  current?: string;
  recommended: string;
  reason: string;
}

/** Keys of the stats the addon exports (`request.stats`); the only ones a comparison can use. */
export const STAT_KEYS = [
  "maxHealth", "maxMagicka", "maxStamina", "spellDamage", "weaponDamage", "spellCritical", "weaponCritical",
  "spellPenetration", "physPenetration", "magickaRecovery", "staminaRecovery", "healthRecovery",
  "spellResistance", "physResistance", "critResistance",
] as const;
export type StatKey = (typeof STAT_KEYS)[number];

/** AI estimate of one stat after all suggestions are applied. `current` is filled in by the companion from the export. */
export interface StatChange {
  stat: StatKey;
  expected: number;
  current?: number;
  note?: string;
}

export interface Analysis {
  summary: string;
  archetype?: string;
  suggestions: Suggestion[];
  statChanges?: StatChange[];
  warnings: string[];
}

export const MAX_SUGGESTIONS = 15;
const MAX_NOTE = 160;
const MAX_TEXT = 700;

export class AnalysisFormatError extends Error {}

function text(value: unknown, field: string, required: boolean): string | undefined {
  if (value === undefined || value === null || value === "") {
    if (required) throw new AnalysisFormatError(`Missing field: ${field}`);
    return undefined;
  }
  if (typeof value !== "string") throw new AnalysisFormatError(`Field ${field} must be a string`);
  const trimmed = value.trim();
  return trimmed.length > MAX_TEXT ? trimmed.slice(0, MAX_TEXT - 3) + "..." : trimmed;
}

function stripFences(raw: string): string {
  const trimmed = raw.trim();
  const fenced = /^```(?:json)?\s*([\s\S]*?)\s*```$/i.exec(trimmed);
  if (fenced?.[1]) return fenced[1];
  const first = trimmed.indexOf("{");
  const last = trimmed.lastIndexOf("}");
  return first >= 0 && last > first ? trimmed.slice(first, last + 1) : trimmed;
}

/** Validates and normalizes the model output into a safe, bounded Analysis. */
export function parseAnalysis(raw: string): Analysis {
  let data: unknown;
  try {
    data = JSON.parse(stripFences(raw));
  } catch {
    throw new AnalysisFormatError("AI response was not valid JSON");
  }
  if (typeof data !== "object" || data === null) throw new AnalysisFormatError("AI response must be a JSON object");
  const obj = data as Record<string, unknown>;

  if (!Array.isArray(obj.suggestions)) throw new AnalysisFormatError("Missing field: suggestions");

  const suggestions: Suggestion[] = obj.suggestions.slice(0, MAX_SUGGESTIONS).map((entry, idx) => {
    if (typeof entry !== "object" || entry === null) throw new AnalysisFormatError(`Suggestion ${idx} is not an object`);
    const s = entry as Record<string, unknown>;
    const category = String(s.category ?? "other").toLowerCase();
    const priority = String(s.priority ?? "medium").toLowerCase();
    const current = text(s.current, `suggestions[${idx}].current`, false);
    return {
      category: (CATEGORIES as readonly string[]).includes(category) ? (category as Category) : "other",
      priority: (PRIORITIES as readonly string[]).includes(priority) ? (priority as Priority) : "medium",
      title: text(s.title, `suggestions[${idx}].title`, true)!,
      ...(current ? { current } : {}),
      recommended: text(s.recommended, `suggestions[${idx}].recommended`, true)!,
      reason: text(s.reason, `suggestions[${idx}].reason`, true)!,
    };
  });

  const order: Record<Priority, number> = { high: 0, medium: 1, low: 2 };
  suggestions.sort((a, b) => order[a.priority] - order[b.priority]);

  const warnings = Array.isArray(obj.warnings)
    ? obj.warnings.filter((w): w is string => typeof w === "string").slice(0, 5).map((w) => text(w, "warning", true)!)
    : [];

  const archetype = text(obj.archetype, "archetype", false);
  const statChanges = parseStatChanges(obj.statChanges);
  return {
    summary: text(obj.summary, "summary", true)!,
    ...(archetype ? { archetype } : {}),
    suggestions,
    ...(statChanges.length ? { statChanges } : {}),
    warnings,
  };
}

/** Lenient: the estimate is optional, so malformed or unknown entries are dropped instead of failing the analysis. */
function parseStatChanges(value: unknown): StatChange[] {
  if (!Array.isArray(value)) return [];
  const seen = new Set<string>();
  const out: StatChange[] = [];
  for (const entry of value) {
    if (typeof entry !== "object" || entry === null) continue;
    const e = entry as Record<string, unknown>;
    const stat = String(e.stat ?? "");
    const expected = typeof e.expected === "string" ? Number(e.expected) : e.expected;
    if (!(STAT_KEYS as readonly string[]).includes(stat) || seen.has(stat)) continue;
    if (typeof expected !== "number" || !Number.isFinite(expected) || expected < 0 || expected > 10_000_000) continue;
    seen.add(stat);
    const note = typeof e.note === "string" ? e.note.trim().slice(0, MAX_NOTE) : "";
    out.push({ stat: stat as StatKey, expected: Math.round(expected), ...(note ? { note } : {}) });
  }
  return out;
}

/** Adds the player's real value of each stat (from the export), so the AI can only change the "after" side. */
export function attachCurrentStats(changes: StatChange[] | undefined, stats: unknown): StatChange[] | undefined {
  if (!changes?.length || typeof stats !== "object" || stats === null) return undefined;
  const source = stats as Record<string, unknown>;
  const out: StatChange[] = [];
  for (const change of changes) {
    const current = source[change.stat];
    if (typeof current === "number" && Number.isFinite(current)) out.push({ ...change, current: Math.round(current) });
  }
  return out.length ? out : undefined;
}
