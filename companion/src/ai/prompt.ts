import type { BuildRequest } from "../bridge.js";
import { CATEGORIES, MAX_SUGGESTIONS } from "./schema.js";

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

const SYSTEM_PROMPT = `You are an expert Elder Scrolls Online (ESO) theorycrafter.
You receive a JSON export of a player's character (gear, sets, traits, enchants, skill bars, purchased passives and skill lines, champion points, attributes, stats and active buffs) plus their goal.
Give concrete, actionable advice to reach the goal while respecting how much the player accepts to change.

Rules:
- Base every suggestion on the exported data. Reference the exact current item/skill/set you want to replace.
- Respect the requested change level strictly.
- Prefer widely available or easy-to-farm options unless a full rebuild is allowed.
- The game is updated frequently. If a recommendation may be affected by recent balance changes you are not sure about, say so in "warnings".
- Do not invent stats. If data is missing, mention it in "warnings".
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
      "recommended": string,    // what to change it to
      "reason": string          // why it helps the goal
    }
  ],
  "warnings": string[]
}`;

export function buildMessages(request: BuildRequest): ChatMessage[] {
  const prefs = request.preferences ?? {};
  const changeLevel = String(prefs.changeLevel ?? "moderate");
  const goalText = [
    `Goal: ${String(prefs.goal ?? "dps").toUpperCase()}`,
    `Content: ${String(prefs.content ?? "any")}`,
    `Change level: ${CHANGE_LEVEL_RULES[changeLevel] ?? CHANGE_LEVEL_RULES.moderate}`,
  ].join("\n");

  const { id: _id, createdAt: _createdAt, preferences: _prefs, ...build } = request;
  return [
    { role: "system", content: SYSTEM_PROMPT },
    { role: "user", content: `${goalText}\n\nCharacter export (JSON):\n${JSON.stringify(build)}` },
  ];
}
