import type { BuildRequest } from "./bridge.js";

export type CheckSeverity = "warn" | "info";

export interface CheckFinding {
  id: string;
  severity: CheckSeverity;
  text: string;
}

type Obj = Record<string, unknown>;

const asObj = (value: unknown): Obj => (typeof value === "object" && value !== null && !Array.isArray(value) ? (value as Obj) : {});
// The export may come from a Lua table, so lists can also be keyed objects.
const asList = (value: unknown): Obj[] =>
  Array.isArray(value) ? (value as Obj[]) : typeof value === "object" && value !== null ? (Object.values(value) as Obj[]) : [];
const num = (value: unknown): number | undefined => (typeof value === "number" && Number.isFinite(value) ? value : undefined);
const str = (value: unknown): string => (typeof value === "string" ? value.trim() : "");

const SLOT_LABELS: Record<string, string> = {
  head: "head", shoulders: "shoulders", chest: "chest", hands: "hands", waist: "waist", legs: "legs", feet: "feet",
  neck: "necklace", ring1: "ring 1", ring2: "ring 2", mainHand: "main hand", offHand: "off hand",
  backupMain: "backup main hand", backupOff: "backup off hand",
};

// Item traits and enchants only apply to these slots (poisons have neither).
const ENCHANTABLE = new Set(Object.keys(SLOT_LABELS));

// Champion slots 1-4 Craft, 5-8 Warfare, 9-12 Fitness (same layout as the addon collector).
const CP_SLOTS_PER_DISCIPLINE = 4;
const CP_DISCIPLINES = ["Craft", "Warfare", "Fitness"];
// Below this many champion points not every slot is unlocked yet, so empty slots are expected.
const CP_FULL_BAR_MIN = 300;

const isMissingTrait = (trait: string) => trait === "" || trait === "0" || /^(none|no trait)$/i.test(trait);

/**
 * Deterministic checks over the exported build. They only use language-independent data
 * (counts, presence, numbers), so they work for every client language. The findings are given
 * to the AI as facts and are never shown as AI output.
 */
export function runChecks(request: BuildRequest): CheckFinding[] {
  const findings: CheckFinding[] = [];
  const add = (id: string, severity: CheckSeverity, text: string) => findings.push({ id, severity, text });

  const gear = asList(request.gear);
  const sets = asList(request.sets);
  const bars = asObj(request.skillBars);
  const champion = asObj(request.champion);
  const attributes = asObj(request.attributes);
  const stats = asObj(request.stats);
  const consumables = asObj(request.consumables);
  const character = asObj(request.character);
  const prefs = asObj(request.preferences);

  // Set bonuses: a 5-piece set needs all its pieces for the full bonus.
  for (const set of sets) {
    const name = str(set.name);
    const equipped = num(set.equipped);
    const max = num(set.max);
    if (!name || equipped === undefined || max === undefined || max < 5 || equipped >= max) continue;
    if (equipped === 1) add("set-lone-piece", "warn", `Only 1 piece of "${name}" is equipped, so its bonuses are almost entirely wasted (set has ${max} pieces).`);
    else add("set-partial", "info", `"${name}" is partially equipped (${equipped}/${max} pieces); the remaining bonuses are not active.`);
  }

  // Missing traits and enchants.
  const noTrait: string[] = [];
  const noEnchant: string[] = [];
  for (const item of gear) {
    const slot = str(item.slot);
    if (!ENCHANTABLE.has(slot)) continue;
    const label = SLOT_LABELS[slot] ?? slot;
    if (isMissingTrait(str(item.trait))) noTrait.push(label);
    if (!str(item.enchant)) noEnchant.push(label);
  }
  if (noTrait.length) add("missing-trait", "warn", `No trait on: ${noTrait.join(", ")}.`);
  if (noEnchant.length) add("missing-enchant", "warn", `No enchantment on: ${noEnchant.join(", ")}.`);

  // Empty slots.
  const front = asList(bars.front).length;
  const back = asList(bars.back).length;
  const hasBackupWeapon = gear.some((item) => str(item.slot) === "backupMain");
  if (front > 0 && front < 6) add("front-bar-empty", "warn", `The front bar has ${6 - front} empty slot(s) (${front}/6 used, including the ultimate).`);
  if (front === 0) add("front-bar-none", "warn", "No skills were found on the front bar.");
  if (hasBackupWeapon && back === 0) add("back-bar-none", "warn", "A backup weapon is equipped but the back bar has no skills.");
  else if (back > 0 && back < 6) add("back-bar-empty", "warn", `The back bar has ${6 - back} empty slot(s) (${back}/6 used, including the ultimate).`);
  if (!hasBackupWeapon && gear.some((item) => str(item.slot) === "mainHand")) {
    add("no-backup-weapon", "info", "No backup weapon is equipped (a second bar needs one).");
  }

  const cp = num(character.championPoints) ?? 0;
  const slotted = asList(champion.slotted);
  if (cp >= CP_FULL_BAR_MIN && slotted.length < CP_DISCIPLINES.length * CP_SLOTS_PER_DISCIPLINE) {
    const missing = CP_DISCIPLINES.map((discipline) => {
      const used = slotted.filter((star) => str(star.discipline) === discipline).length;
      return CP_SLOTS_PER_DISCIPLINE - used > 0 ? `${discipline} (${CP_SLOTS_PER_DISCIPLINE - used})` : "";
    }).filter(Boolean);
    add("champion-empty", "warn", `Empty champion slots: ${missing.join(", ")}.`);
  }

  // Attributes.
  const unspent = num(attributes.unspent);
  if (unspent && unspent > 0) add("attributes-unspent", "warn", `${unspent} unspent attribute point(s).`);

  // Consumables (detection is heuristic, so only "none detected" is reported).
  if (!str(consumables.mundus)) add("no-mundus", "warn", "No mundus stone detected.");
  if (!str(consumables.food)) add("no-food", "warn", "No food or drink buff detected.");

  // Resource stat vs. damage type (damage builds only).
  if (str(prefs.goal) === "dps") {
    const magickaPoints = num(attributes.magicka);
    const staminaPoints = num(attributes.stamina);
    const spell = num(stats.spellDamage);
    const weapon = num(stats.weaponDamage);
    if (magickaPoints !== undefined && staminaPoints !== undefined && spell !== undefined && weapon !== undefined && spell !== weapon) {
      const resource = magickaPoints > staminaPoints ? "magicka" : staminaPoints > magickaPoints ? "stamina" : null;
      const damage = spell > weapon ? "spell" : "weapon";
      const bigger = Math.max(spell, weapon);
      const smaller = Math.min(spell, weapon);
      const clear = smaller === 0 ? bigger > 0 : bigger / smaller >= 1.15;
      if (resource && clear && ((resource === "magicka" && damage === "weapon") || (resource === "stamina" && damage === "spell"))) {
        add("resource-mismatch", "warn", `Most attribute points are in ${resource} but ${damage} damage (${bigger}) is clearly higher than the matching ${resource === "magicka" ? "spell" : "weapon"} damage (${smaller}).`);
      }
    }
  }

  return findings;
}

/** Text block for the prompt; empty when there is nothing to report. */
export function formatChecks(findings: CheckFinding[]): string {
  if (findings.length === 0) return "";
  const lines = findings.map((finding) => `- [${finding.severity}] ${finding.text}`);
  return `Local pre-checks (computed from the export; treat them as facts, but remember that detection of mundus/food is heuristic):\n${lines.join("\n")}`;
}
