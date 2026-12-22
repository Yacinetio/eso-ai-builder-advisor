import { test } from "node:test";
import assert from "node:assert/strict";
import { EsoVm } from "./esoVm.js";

test("the gear page shows weight, trait, enchant, stats and set bonuses", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  const text = vm.open("gear");
  assert.match(text, /ARMOR WEIGHT\n.*4 Heavy \/ 3 Medium/);
  assert.match(text, /Divines/);
  assert.match(text, /Glyph of Magicka/);
  assert.match(text, /Adds 868 Maximum Magicka/);
  assert.match(text, /Armor 1,?820/);
  assert.match(text, /87%/);
  assert.match(text, /Bonus 1 of Pillar of Nirn/);
  assert.match(text, /Pillar of Nirn\n5 \/ 5\nCOMPLETE/);
});

test("the export carries the new item details without UI-only fields", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  const gear = vm.json<Array<Record<string, any>>>("AIBuildAdvisor.sv.request.gear");
  const dagger = gear.find((item) => item.name === "Maelstrom Dual Daggers")!;
  assert.equal(dagger.weaponPower, 1362);
  assert.equal(dagger.enchantMaxCharges, 40);
  assert.equal(dagger.link, undefined);
  assert.equal(dagger.traitDescription, undefined);
});
