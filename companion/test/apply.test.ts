import { test } from "node:test";
import assert from "node:assert/strict";
import { parseAnalysis } from "../src/ai/schema.js";
import { EsoVm } from "./esoVm.js";

const base = { summary: "s", suggestions: [], warnings: [] };

test("actions keep only changes the addon can apply safely", () => {
  const analysis = parseAnalysis(
    JSON.stringify({
      ...base,
      actions: [
        { type: "slotSkill", bar: "front", slot: 4, name: " Ash Cloud " },
        { type: "slotSkill", bar: "front", slot: 4, name: "Duplicate slot" },
        { type: "slotSkill", bar: "middle", slot: 4, name: "Bad bar" },
        { type: "slotSkill", bar: "back", slot: 2, name: "Bad slot" },
        { type: "slotChampion", slot: "9", name: "Hardy" },
        { type: "slotChampion", slot: 13, name: "Bad slot" },
        { type: "buyItem", slot: 1, name: "Unknown type" },
        { type: "slotChampion", slot: 1 },
        "nonsense",
      ],
    }),
  );
  assert.deepEqual(analysis.actions, [
    { type: "slotSkill", bar: "front", slot: 4, name: "Ash Cloud" },
    { type: "slotChampion", slot: 9, name: "Hardy" },
  ]);
  assert.equal(parseAnalysis(JSON.stringify(base)).actions, undefined);
  assert.equal(parseAnalysis(JSON.stringify({ ...base, actions: "nope" })).actions, undefined);
});

function vmWithActions(actions: string) {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  vm.run(`AIBuildAdvisor_Response = { requestId = AIBuildAdvisor.sv.request.id, state = "done", generatedAt = 2, summary = "s",
    warnings = {}, suggestions = {}, actions = ${actions} }`);
  return vm;
}

const ACTIONS = `{
  { type = "slotSkill", bar = "front", slot = 4, name = "Ash Cloud" },
  { type = "slotChampion", slot = 8, name = "Eye of the Mage" },
  { type = "slotChampion", slot = 9, name = "Hardy" },
  { type = "slotSkill", bar = "back", slot = 3, name = "Not A Skill" },
  { type = "slotChampion", slot = 1, name = "Steed's Blessing" } }`;

test("applying needs two confirmations and changes the bars, champion slots and can be undone", () => {
  const vm = vmWithActions(ACTIONS);
  let text = vm.open("compare");
  assert.match(text, /APPLY TO YOUR CHARACTER/);
  assert.match(text, /Front bar - Skill 2: Barbed Trap {2}> {2}Ash Cloud/);
  assert.match(text, /Champion - Warfare 4: empty {2}> {2}Eye of the Mage/);
  assert.match(text, /Hardy \(not enough points in this star\)/);
  assert.match(text, /Not A Skill \(not purchased or not found\)/);
  assert.match(text, /Steed's Blessing \(already set\)/);
  assert.match(text, /Apply 2 changes to my character/);
  assert.doesNotMatch(text, /Undo last apply/);

  vm.click("Apply 2 changes to my character");
  assert.match(vm.windowText(), /Apply the recommended changes\?/);
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Barbed Trap", "nothing changes after the first popup");

  vm.click("Continue");
  assert.match(vm.windowText(), /Are you sure\?/);
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Barbed Trap", "nothing changes before the second confirmation");

  vm.click("Yes, apply now");
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Ash Cloud");
  assert.equal(vm.eval("GetChampionSkillName(GetSlotBoundId(8, HOTBAR_CATEGORY_CHAMPION))"), "Eye of the Mage");

  text = vm.windowText();
  assert.match(text, /1 skills changed, 1 champion slots sent, 0 failed/);
  assert.match(text, /Apply 0 changes to my character/);
  assert.match(text, /Undo last apply/);

  vm.click("Undo last apply");
  vm.click("Continue");
  vm.click("Yes, apply now");
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Barbed Trap");
  assert.doesNotMatch(vm.windowText(), /Undo last apply/);
});

test("cancelling either popup applies nothing, and combat blocks applying", () => {
  const vm = vmWithActions(ACTIONS);
  vm.open("compare");
  vm.click("Apply 2 changes to my character");
  vm.click("Cancel");
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Barbed Trap");

  vm.click("Apply 2 changes to my character");
  vm.click("Continue");
  vm.click("Cancel");
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Barbed Trap");

  vm.run("__setInCombat(true)");
  vm.click("Apply 2 changes to my character");
  assert.doesNotMatch(vm.windowText(), /Apply the recommended changes\?/);
  assert.match(vm.windowText(), /You are in combat/);
});
