import type { AddonResponse, BuildRequest, FollowUpRequest } from "../bridge.js";
import { formatChecks, runChecks } from "../checks.js";
import { CATEGORIES, MAX_SUGGESTIONS, STAT_KEYS } from "./schema.js";

export interface ChatMessage {
  role: "system" | "user" | "assistant";
  content: string;
}

const CHANGE_LEVEL_RULES: Record<string, string> = {
  minor:
    "MINOR TWEAKS ONLY: keep the current sets, class skill lines and overall playstyle. Only suggest swaps that are cheap and easy: traits, enchants, glyphs, mundus, food, champion point slots, attribute points and at most 1-2 skill swaps.",
  moderate:
    "MODERATE CHANGES: the player accepts swapping one or two sets, several skills, and passives/subclass lines, but wants to keep the same core identity (class and weapon style).",
  full:
    "FULL REBUILD ALLOWED: propose the best build for the goal, even if it means replacing all sets, weapons, skill bars and subclass choices.",
};

const FOCUS_RULES: Record<string, string> = {
  all: "",
  gear:
    "Focus: GEAR ONLY. Only suggest changes to gear, sets, traits, enchants, glyphs and poisons (categories gear, sets, traits, enchants). Do not suggest skill, passive or champion point changes.",
  skills:
    "Focus: SKILLS ONLY. Only suggest changes to skill bars, morphs, passives, skill lines/subclassing and rotation (categories skills, passives, subclass, rotation). Do not suggest gear or champion point changes.",
  champion:
    "Focus: CHAMPION POINTS ONLY. Only suggest changes to slotted champion stars and point distribution (category champion). Do not suggest gear or skill changes.",
  stats:
    "Focus: ATTRIBUTES AND BUFFS ONLY. Only suggest changes to attribute points, mundus stone, food and potions (categories attributes, mundus, food).",
};

/** Instruction limiting the analysis to one part of the build (empty for a full analysis). */
export function focusInstruction(focus: unknown): string {
  return FOCUS_RULES[String(focus ?? "all")] ?? "";
}

const SYSTEM_PROMPT = `You are an expert Elder Scrolls Online (ESO) theorycrafter.
You receive a JSON export of a player's character (gear, sets, traits, enchants, skill bars, purchased passives and skill lines, champion points, attributes, stats and active buffs) plus their goal.
The export also contains "armorWeights" (light/medium/heavy piece counts), "consumables" (mundus stone, food, quickslotted potion; a missing entry means none was detected), an optional "companion" and item flags such as "mythic". Poison items use the "poison" and "backupPoison" slots. A skill line with "subclass": true is a class line from a different class than the character (subclassing).
Give concrete, actionable advice to reach the goal while respecting how much the player accepts to change.

Rules:
- Base every suggestion on the exported data. Reference the exact current item/skill/set you want to replace.
- Respect the requested change level strictly.
- Prefer widely available or easy-to-farm options unless a full rebuild is allowed.
- The game is updated frequently. If a recommendation may be affected by recent balance changes you are not sure about, say so in "warnings".
- Do not invent stats. If data is missing, mention it in "warnings".
- "statChanges" values are estimates of the same stats as in the export's "stats" (same numbers and scale), computed from the current value plus the effect of your suggestions. Only include a stat when you can justify the change; the player sees them labelled as estimates.
- For each suggestion, "impact" summarizes what the player gains from that change in a few words (always give it; a rough estimate is fine), and "gains" estimates how much that change alone moves the exported stats (same scale, signed). For champion points and passives use their real values at the player's rank when you know them. Omit "gains" when you cannot justify a number.
- "actions" lists only the skill-bar and champion-bar changes from your suggestions that the addon can apply with one click. Use the exact skill/star names and the "slot" numbers of the export (skill slots 3-8 where 8 is the ultimate, champion slots 1-12). Only include skills the player has already purchased and champion stars that already have points; never invent names. Omit "actions" if there is no such change.
- Keep each text field short (max ~300 characters); the result is shown in a small in-game window.
- Return at most ${MAX_SUGGESTIONS} suggestions, most impactful first.

Respond with ONLY a JSON object, no markdown, matching:
{
  "summary": string,            // 2-4 sentences: overall verdict and biggest win
  "archetype": string,          // short label of the detected build, e.g. "Stamina Nightblade DPS"
  "suggestions": [
    {
      "category": one of ${JSON.stringify(CATEGORIES)},
      "priority": "high" | "medium" | "low",
      "title": string,
      "current": string,        // what the player has now (optional)
      "recommended": string,    // what to change it to; write set, item and skill names exactly as the game spells them (the addon links sets for a tooltip preview)
      "reason": string,         // why it helps the goal
      "impact": string,         // optional, short estimate of the overall effect, e.g. "~3% more damage"
      "gains": [                // optional estimated stat changes from THIS suggestion alone
        { "stat": one of ${JSON.stringify(STAT_KEYS)}, "change": number /* e.g. 250 or -1200 */ }
      ]
    }
  ],
  "statChanges": [              // optional rough estimate of the stats AFTER applying all suggestions; omit stats you cannot estimate
    { "stat": one of ${JSON.stringify(STAT_KEYS)}, "expected": number, "note": string /* optional, short */ }
  ],
  "actions": [                  // optional one-click changes
    { "type": "slotSkill", "bar": "front" | "back", "slot": 3-8, "name": string }
    | { "type": "slotChampion", "slot": 1-12, "name": string }
  ],
  "warnings": string[]
}`;

const LANGUAGE_NAMES: Record<string, string> = {
  de: "German",
  fr: "French",
  es: "Spanish",
  ru: "Russian",
  zh: "Chinese",
  ja: "Japanese",
};

/** Instruction asking the model to answer in the player's client language (empty for English/unknown). */
export function languageInstruction(code: unknown): string {
  const name = typeof code === "string" ? LANGUAGE_NAMES[code.toLowerCase()] : undefined;
  if (!name) return "";
  return `Language: write every player-facing text (summary, archetype, title, current, recommended, reason, warnings) in ${name}. Keep the JSON keys and the "category" and "priority" values in English. Use the exact item, set and skill names from the export.`;
}

const FOLLOW_UP_PROMPT = `You are an expert Elder Scrolls Online (ESO) theorycrafter answering a follow-up about one suggestion you made earlier.
Answer in plain text (no JSON, no markdown), at most 600 characters, concrete and specific to the player's exported build. Do not invent stats; say so when unsure.`;

const FOLLOW_UP_QUESTIONS = {
  why: "Explain why this change helps my goal and how much it matters compared with my other options.",
  alternative:
    "Suggest one or two alternatives to the recommended change that fit the same goal and change level, and when each is better.",
} as const;

/** Conversation for a "Why?" / "Alternative?" follow-up about one suggestion of a previous response. */
export function buildFollowUpMessages(request: BuildRequest, base: AddonResponse, followUp: FollowUpRequest): ChatMessage[] {
  const suggestion = base.suggestions?.[followUp.index - 1];
  if (!suggestion) throw new Error(`Suggestion ${followUp.index} is not in the previous analysis. Run a full analysis first.`);
  const { id: _id, createdAt: _createdAt, preferences: _prefs, followUp: _followUp, model: _model, ...build } = request;
  const prefs = request.preferences ?? {};
  const context = [
    `Goal: ${String(prefs.goal ?? "dps").toUpperCase()}`,
    `Content: ${String(prefs.content ?? "any")}`,
    `Change level: ${CHANGE_LEVEL_RULES[String(prefs.changeLevel ?? "moderate")] ?? CHANGE_LEVEL_RULES.moderate}`,
    languageInstruction(request.language),
  ]
    .filter(Boolean)
    .join("\n");
  return [
    { role: "system", content: FOLLOW_UP_PROMPT },
    {
      role: "user",
      content:
        `${context}\n\nCharacter export (JSON):\n${JSON.stringify(build)}\n\n` +
        `Earlier suggestion:\n${JSON.stringify(suggestion)}\n\n${FOLLOW_UP_QUESTIONS[followUp.kind]}`,
    },
  ];
}

export function buildMessages(request: BuildRequest): ChatMessage[] {
  const prefs = request.preferences ?? {};
  const changeLevel = String(prefs.changeLevel ?? "moderate");
  const goalText = [
    `Goal: ${String(prefs.goal ?? "dps").toUpperCase()}`,
    `Content: ${String(prefs.content ?? "any")}`,
    `Change level: ${CHANGE_LEVEL_RULES[changeLevel] ?? CHANGE_LEVEL_RULES.moderate}`,
    focusInstruction(prefs.focus),
    languageInstruction(request.language),
  ]
    .filter(Boolean)
    .join("\n");

  const { id: _id, createdAt: _createdAt, preferences: _prefs, model: _model, followUp: _followUp, ...build } = request;
  const checks = formatChecks(runChecks(request));
  return [
    { role: "system", content: SYSTEM_PROMPT },
    { role: "user", content: `${goalText}\n\n${checks ? `${checks}\n\n` : ""}Character export (JSON):\n${JSON.stringify(build)}` },
  ];
}
