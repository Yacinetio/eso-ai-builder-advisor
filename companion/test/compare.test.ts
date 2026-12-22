import { test } from "node:test";
import assert from "node:assert/strict";
import { attachCurrentStats, parseAnalysis } from "../src/ai/schema.js";
import { EsoVm } from "./esoVm.js";

const base = { summary: "s", suggestions: [], warnings: [] };

test("stat estimates are validated: unknown stats, duplicates and bad numbers are dropped", () => {
  const analysis = parseAnalysis(
    JSON.stringify({
      ...base,
      statChanges: [
        { stat: "maxHealth", expected: 21000.4, note: "  heavy armor  " },
        { stat: "maxHealth", expected: 1 },
        { stat: "weaponDamage", expected: "1500" },
        { stat: "bogus", expected: 5 },
        { stat: "spellDamage", expected: -3 },
        { stat: "maxMagicka", expected: "lots" },
        "nonsense",
      ],
    }),
  );
  assert.deepEqual(analysis.statChanges, [
    { stat: "maxHealth", expected: 21000, note: "heavy armor" },
    { stat: "weaponDamage", expected: 1500 },
  ]);
  assert.equal(parseAnalysis(JSON.stringify(base)).statChanges, undefined);
  assert.equal(parseAnalysis(JSON.stringify({ ...base, statChanges: "nope" })).statChanges, undefined);
});

test("the current value always comes from the export, never from the AI", () => {
  const changes = [
    { stat: "maxHealth" as const, expected: 20000, current: 999999 } as never,
    { stat: "maxMagicka" as const, expected: 5000 },
  ];
  const result = attachCurrentStats(changes, { maxHealth: 18000.2 });
  assert.deepEqual(result, [{ stat: "maxHealth", expected: 20000, current: 18000 }]);
  assert.equal(attachCurrentStats(changes, undefined), undefined);
  assert.equal(attachCurrentStats(undefined, { maxHealth: 1 }), undefined);
});

test("the compare tab explains itself before an analysis exists", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  const text = vm.open("compare");
  assert.match(text, /Nothing to compare yet/);
  assert.match(text, /Go to Advisor/);
  vm.run('SLASH_COMMANDS["/aiba"]("compare")');
  assert.match(vm.windowText(), /Nothing to compare yet/);
});

test("the compare tab lists what changed since the build was exported and spots matching suggestions", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  vm.run(`AIBuildAdvisor_Response = { requestId = AIBuildAdvisor.sv.request.id, state = "done", generatedAt = 2, summary = "s", warnings = {},
    suggestions = {
      { category = "skills", priority = "high", title = "Swap skill", current = "Molten Whip", recommended = "Cinder Storm", reason = "r" },
      { category = "sets", priority = "low", title = "Other", current = "A", recommended = "Pearlescent Ward", reason = "r" } } }`);
  let text = vm.open("compare");
  assert.match(text, /No changes yet/);
  assert.doesNotMatch(text, /DETECTED IN GAME/);

  vm.run("__setBarSkill(HOTBAR_CATEGORY_PRIMARY, 3, 1099, 'Cinder Storm')");
  text = vm.open("compare");
  assert.doesNotMatch(text, /No changes yet/);
  assert.match(text, /Front bar\n\+ {2}Cinder Storm\n- {2}Molten Whip/);
  assert.equal((text.match(/DETECTED IN GAME/g) ?? []).length, 1, "only the matching suggestion is detected");
});

test("the compare tab works without stat estimates", () => {
  const vm = new EsoVm();
  vm.run(`
    AIBuildAdvisor_SV = { Default = { ["@Tester"] = { ["$AccountWide"] = { request = { id = "r1", createdAt = 1 } } } } }
  `);
  vm.loadAddon();
  vm.run(`AIBuildAdvisor_Response = { requestId = "r1", state = "done", generatedAt = 2, summary = "s", warnings = {},
    suggestions = { { category = "sets", priority = "high", title = "Swap set", current = "A", recommended = "B", reason = "r" } } }`);
  vm.start();
  const text = vm.open("compare");
  assert.match(text, /The AI gave no stat estimate/);
  assert.match(text, /Swap set/);
  assert.match(text, /0 of 1 suggestions applied/);
});
