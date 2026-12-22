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

test("each build tab analyzes only its part and shows its own suggestions with gains", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  vm.run("AIBuildAdvisor.sv.preferences.focus = 'all'");
  let text = vm.open("champion");
  assert.match(text, /AI review of Champion points/);
  vm.click("Analyze only this");
  assert.match(vm.windowText(), /Analyze only Champion points\?/);
  vm.click("Send build");
  vm.run("__runTimers()");
  assert.equal(vm.eval("__log.reloads"), "1");
  assert.equal(vm.eval("AIBuildAdvisor.sv.request.preferences.focus"), "champion");
  assert.equal(vm.eval("AIBuildAdvisor.sv.preferences.focus"), "all", "the Advisor choice is kept");
  assert.equal(vm.eval("AIBuildAdvisor.sv.lastPage"), "champion", "the results open on the same tab");
  assert.match(vm.open("champion"), /Waiting for the companion/);
  assert.doesNotMatch(vm.open("skills"), /Waiting for the companion/, "other tabs are not part of this analysis");

  vm.run(`AIBuildAdvisor_Response = { requestId = AIBuildAdvisor.sv.request.id, state = "done", generatedAt = 2, summary = "s",
    warnings = {}, suggestions = {
      { category = "champion", priority = "high", title = "Slot Fighting Finesse", recommended = "Fighting Finesse",
        reason = "More crit damage.", impact = "~2% more damage", gains = { { stat = "weaponDamage", change = 0 } } },
      { category = "skills", priority = "low", title = "Not for this tab", recommended = "x", reason = "y" } } }`);
  text = vm.open("champion");
  assert.match(text, /AI SUGGESTIONS FOR THIS TAB/);
  assert.match(text, /Slot Fighting Finesse/);
  assert.match(text, /EXPECTED GAIN/);
  assert.match(text, /~2% more damage/);
  assert.doesNotMatch(text, /Not for this tab/);
  vm.click("All suggestions");
  assert.match(vm.windowText(), /Not for this tab/);
});

test("a thank-you popup follows the first analysis and can be turned off", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  const finish = () => {
    vm.run("AIBuildAdvisor.SubmitAnalysis()");
    vm.run("__runTimers()");
    vm.run(`AIBuildAdvisor_Response = { requestId = AIBuildAdvisor.sv.request.id, state = "done", generatedAt = 2, summary = "s",
      warnings = {}, suggestions = {} }`);
    vm.open("advice");
    vm.run("__runTimers()");
  };
  finish();
  assert.equal(vm.eval("tostring(__controls.AIBA_Modal.hidden)"), "false");
  assert.match(vm.windowText(), /Enjoying AI Build Advisor\?/);
  assert.match(vm.windowText(), /@Garokt/);
  vm.click("Mail gold");
  assert.equal(vm.eval("__log.mail.to"), "@Garokt");

  finish();
  assert.equal(vm.eval("tostring(__controls.AIBA_Modal.hidden)"), "true", "not after every analysis");
  vm.run("AIBuildAdvisor.UI.ShowSupport()");
  vm.click("Don't ask again");
  assert.equal(vm.eval("tostring(AIBuildAdvisor.sv.support.hidden)"), "true");
  for (let i = 0; i < 5; i++) finish();
  assert.equal(vm.eval("tostring(__controls.AIBA_Modal.hidden)"), "true");
});

test("the Support tab thanks the authors and offers contact for enhancements", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  vm.run('SLASH_COMMANDS["/aiba"]("support")');
  const text = vm.windowText();
  assert.match(text, /Thank the authors/);
  assert.match(text, /@Garokt/);
  assert.match(text, /Ideas, enhancements and bugs/);
  vm.click("Open GitHub issues");
  assert.equal(vm.eval("__log.urls[#__log.urls]"), "https://github.com/Yacinetio/eso-ai-builder-advisor/issues");
  vm.open("support");
  vm.click("Mail an idea");
  assert.equal(vm.eval("__log.mail.to"), "@Garokt");
  assert.equal(vm.eval("__log.mail.subject"), "AI Build Advisor - idea");
  vm.open("support");
  vm.click("Don't show it again");
  assert.equal(vm.eval("tostring(AIBuildAdvisor.sv.support.hidden)"), "true");
  assert.match(vm.windowText(), /Turned off/);
  vm.click("Show it again");
  assert.equal(vm.eval("tostring(AIBuildAdvisor.sv.support.hidden)"), "false");
});
