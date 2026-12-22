import { test } from "node:test";
import assert from "node:assert/strict";
import { EsoVm } from "./esoVm.js";
import { toLuaAssignment } from "../src/luaTable.js";

function newVm(): EsoVm {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  return vm;
}

const setEdit = (vm: EsoVm, multiLine: boolean, text: string) =>
  vm.run(`for _, c in pairs(__controls) do if c.isEdit and c.multiLine == ${multiLine} then c:SetText(${JSON.stringify(text)}) end end`);

const getEdit = (vm: EsoVm, multiLine: boolean) =>
  vm.run(`for _, c in pairs(__controls) do if c.isEdit and c.multiLine == ${multiLine} then return c:GetText() end end`) ?? "";

const slotAshCloud = (vm: EsoVm) =>
  vm.run(`local A = AIBuildAdvisor.Applier
    A.Apply(A.Plan({ { type = "slotSkill", bar = "front", slot = 4, name = "Ash Cloud" } }))`);

test("a build is saved, listed, replaced by name and deleted", () => {
  const vm = newVm();
  assert.equal(vm.eval("AIBuildAdvisor.Builds.Save('Main')"), "saved");
  assert.equal(vm.eval("AIBuildAdvisor.Builds.Save('main')"), "updated", "same name replaces");
  assert.equal(vm.eval("#AIBuildAdvisor.Builds.List()"), "1");
  const first = vm.json<{ name: string; skillBars: { front: { name: string }[] }; gear: unknown[]; champion: unknown[] }[]>(
    "AIBuildAdvisor.Builds.List()",
  )[0]!;
  assert.equal(first.name, "main", "the replacing save keeps the newest spelling");
  assert.ok(first.gear.length > 0);
  assert.ok(first.skillBars.front.length > 0);
  assert.ok(first.champion.length > 0);

  assert.equal(vm.eval("select(2, AIBuildAdvisor.Builds.Save('   '))"), "Give the build a name first.");
  vm.run("for i = 1, 11 do AIBuildAdvisor.Builds.Save('B' .. i) end");
  assert.match(vm.eval("select(2, AIBuildAdvisor.Builds.Save('One too many'))") ?? "", /You can keep 12 builds/);
  assert.equal(vm.eval("tostring(AIBuildAdvisor.Builds.Delete(1))"), "true");
  assert.equal(vm.eval("#AIBuildAdvisor.Builds.List()"), "11");
});

test("share codes round-trip and bad codes are rejected", () => {
  const vm = newVm();
  vm.run("AIBuildAdvisor.Builds.Save('Main \"quoted\" \\\\ build')");
  const code = vm.eval("AIBuildAdvisor.Builds.Encode(AIBuildAdvisor.Builds.List()[1])") ?? "";
  assert.match(code, /^AIBA1:\{/);

  const decoded = vm.json<{ name: string; gear: unknown[] }>(`AIBuildAdvisor.Builds.Decode(${JSON.stringify(code)})`);
  assert.equal(decoded.name, 'Main "quoted" \\ build');
  const original = vm.json<{ gear: unknown[] }>("AIBuildAdvisor.Builds.List()[1]");
  assert.deepEqual(decoded.gear, original.gear);

  const reason = (text: string) => vm.eval(`select(2, AIBuildAdvisor.Builds.Decode(${JSON.stringify(text)}))`);
  assert.match(reason("hello") ?? "", /not an AI Build Advisor code/);
  assert.match(reason("AIBA1:{broken") ?? "", /damaged/);
  assert.match(reason("AIBA1:[1,2]") ?? "", /no build/);
  assert.match(reason("") ?? "", /Paste a build code/);
  assert.match(reason("AIBA1:" + "[".repeat(50)) ?? "", /damaged/);

  // Unknown fields and wrong types never reach the saved list.
  const hostile = 'AIBA1:{"name":"X","evil":{"a":1},"level":"high","gear":[{"slot":"head","name":"Cap","extra":"y"},5],"champion":[{"slot":99,"name":"Bad"}]}';
  const clean = vm.json<Record<string, unknown>>(`AIBuildAdvisor.Builds.Decode(${JSON.stringify(hostile)})`);
  assert.equal(clean.evil, undefined);
  assert.equal(clean.level, undefined);
  assert.deepEqual(clean.gear, [{ slot: "head", name: "Cap" }]);
  assert.equal(Object.keys(clean.champion as object).length, 0);
});

test("one or several builds can be imported from codes or JSON", () => {
  const vm = newVm();
  vm.run("AIBuildAdvisor.Builds.Save('Main')");
  slotAshCloud(vm);
  vm.run("AIBuildAdvisor.Builds.Save('Alt')");
  const codes = vm.eval("AIBuildAdvisor.Builds.EncodeAll()") ?? "";
  assert.equal(codes.split("\n").length, 2);

  const other = newVm();
  const count = (text: string) => other.eval(`#(AIBuildAdvisor.Builds.ImportMany(${JSON.stringify(text)}))`);
  assert.equal(count(codes), "2");
  assert.equal(other.eval("AIBuildAdvisor.Builds.List()[2].name"), "Alt");
  assert.equal(count(codes), "2", "duplicates are renamed");
  assert.equal(other.eval("AIBuildAdvisor.Builds.List()[3].name"), "Main (2)");

  const json = `[${codes.split("\n").map((c) => c.slice(6)).join(",")}]`;
  const third = newVm();
  assert.equal(third.eval(`#(AIBuildAdvisor.Builds.ImportMany(${JSON.stringify(json)}))`), "2");
  assert.equal(third.eval(`#(AIBuildAdvisor.Builds.ImportMany(${JSON.stringify(codes.split("\n")[0]!.slice(6))}))`), "1", "raw JSON build");

  assert.match(third.eval("select(2, AIBuildAdvisor.Builds.ImportMany('nonsense'))[1]") ?? "", /No sets, skills or champion stars found/);
  const mixed = `${codes.split("\n")[0]!}\nAIBA1:{oops`;
  const fourth = newVm();
  assert.equal(fourth.eval(`#(AIBuildAdvisor.Builds.ImportMany(${JSON.stringify(mixed)}))`), "1");
});

test("the Builds page saves, exports, imports and deletes", () => {
  const vm = newVm();
  let text = vm.open("builds");
  assert.match(text, /No saved builds yet/);
  assert.match(text, /0 of 12 slots used/);

  setEdit(vm, false, "Tank PvE");
  vm.click("Save build");
  text = vm.windowText();
  assert.match(text, /Tank PvE/);
  assert.match(text, /Build saved\./);
  assert.match(text, /1 of 12 slots used/);

  vm.click("Export");
  const code = getEdit(vm, true);
  assert.match(code, /^AIBA1:/);

  vm.click("Delete");
  assert.match(vm.windowText(), /Delete this build\?/);
  vm.click("Delete build");
  assert.match(vm.windowText(), /No saved builds yet/);

  setEdit(vm, true, "garbage");
  vm.click("Import builds");
  assert.match(vm.windowText(), /No sets, skills or champion stars found/);

  setEdit(vm, true, code);
  vm.click("Import builds");
  assert.match(vm.windowText(), /Imported "Tank PvE"\./);
  assert.equal(getEdit(vm, true), "", "the box is cleared after a good import");
});

test("a build written as text (e.g. from eso-hub) is imported and compared without AI", () => {
  const vm = newVm();
  const parse = (text: string) => vm.json<Record<string, any>>(`AIBuildAdvisor.Builds.ParseText(${JSON.stringify(text)})`);

  const build = parse([
    "**Build name:** Stamina Arcanist PvE",
    "Class: Arcanist",
    "Role: Damage dealer",
    "Sets: Pillar of Nirn (5), Kinras's Wrath x5; Slimecraw",
    "Front bar:",
    "1. Molten Whip",
    "• Ash Cloud",
    "- Barbed Trap",
    "Back bar: Engulfing Flames, Shooting Star",
    "Potions:",
    "Heroism Potion",
    "Champion:",
    "Deadly Aim, Boundless Vitality",
    "Steed's Blessing",
    "Fitness: Pain's Refuge",
    "Source:",
    "https://eso-hub.com/en/builds/example",
  ].join("\r\n"));
  assert.equal(build.name, "Stamina Arcanist PvE");
  assert.equal(build.class, "Arcanist");
  assert.equal(build.goal, "dps");
  assert.equal(build.author, "https://eso-hub.com/en/builds/example");
  assert.deepEqual(build.sets, [
    { name: "Pillar of Nirn", equipped: 5 }, { name: "Kinras's Wrath", equipped: 5 }, { name: "Slimecraw" },
  ]);
  assert.deepEqual(build.skillBars.front, [
    { slot: 3, name: "Molten Whip" }, { slot: 4, name: "Ash Cloud" }, { slot: 5, name: "Barbed Trap" },
  ]);
  assert.deepEqual(build.skillBars.back, [{ slot: 3, name: "Engulfing Flames" }, { slot: 4, name: "Shooting Star" }]);
  // Explicit trees first, then stars without a tree go to the tree the game reports.
  assert.deepEqual(build.champion, [
    { slot: 9, name: "Pain's Refuge" }, { slot: 5, name: "Deadly Aim" }, { slot: 10, name: "Boundless Vitality" }, { slot: 1, name: "Steed's Blessing" },
  ]);
  assert.equal(JSON.stringify(build).includes("Heroism"), false, "unknown headings are ignored");

  assert.match(vm.eval("select(2, AIBuildAdvisor.Builds.ParseText('Name: Only a name'))") ?? "", /No sets, skills or champion stars/);

  // Library -> eso-hub links and the text template; Builds -> import -> Build Compare.
  let text = vm.open("library");
  assert.match(text, /Builds on eso-hub\.com/i);
  assert.match(text, /The community library is empty/);
  vm.click("Sorcerer builds");
  assert.equal(vm.eval("__log.urls[#__log.urls]"), "https://eso-hub.com/en/builds/sorcerer");
  vm.click("Import a build as text");
  assert.match(getEdit(vm, true), /^Name: \nClass: [\s\S]*Front bar: [\s\S]*Warfare: /);

  setEdit(vm, true, "Name: Hub build\nFront bar: Ash Cloud\nWarfare: Master-at-Arms");
  vm.click("Import builds");
  assert.match(vm.windowText(), /Imported "Hub build"\./);
  vm.click("Compare two builds");
  text = vm.windowText();
  assert.match(text, /Hub build/);
  assert.match(text, /Current character/);
  assert.match(text, /Master-at-Arms/);
});

test("a saved build can be equipped again through two confirmations", () => {
  const vm = newVm();
  vm.run("AIBuildAdvisor.Builds.Save('Original')");
  slotAshCloud(vm);
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Ash Cloud");

  vm.open("builds");
  vm.click("Equip skills & stars");
  assert.match(vm.windowText(), /Equip "Original"\?/);
  vm.click("Continue");
  assert.match(vm.windowText(), /Are you sure\?/);
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Ash Cloud");
  vm.click("Yes, apply now");
  assert.equal(vm.eval("GetSlotName(4, HOTBAR_CATEGORY_PRIMARY)"), "Barbed Trap");
});

test("two builds are compared side by side without the AI", () => {
  const vm = newVm();
  let text = vm.open("versus");
  assert.match(text, /No saved builds yet/);

  vm.run("AIBuildAdvisor.Builds.Save('Original')");
  slotAshCloud(vm);
  vm.run("AIBuildAdvisor.Builds.Save('Changed')");

  text = vm.open("versus");
  assert.match(text, /A: Original/);
  assert.match(text, /B: Changed/);
  assert.match(text, /1 differences/);
  assert.match(text, /Barbed Trap/);
  assert.match(text, /Ash Cloud/);

  const diff = vm.json<{ differences: number; front: { label: string; same: boolean }[] }>(
    "AIBuildAdvisor.Builds.Compare(AIBuildAdvisor.Builds.List()[1], AIBuildAdvisor.Builds.List()[2])",
  );
  assert.equal(diff.differences, 1);
  assert.deepEqual(diff.front.filter((row) => !row.same).map((row) => row.label), ["4"]);

  // Switching B to the live character (which has Ash Cloud slotted) leaves A different from it too.
  // Both chip rows list the live character, so the selection is set directly.
  vm.run("AIBuildAdvisor.Pages.vsB = '@current'");
  assert.match(vm.open("versus"), /B: Current character/);

  vm.run("AIBuildAdvisor.Pages.vsA = 'Changed'; AIBuildAdvisor.Pages.vsB = '@current'");
  assert.match(vm.open("versus"), /These builds are identical\./);

  // Compare button on the Builds page jumps here with the build preselected.
  vm.run("AIBuildAdvisor.Builds.Delete(2)");
  vm.open("builds");
  vm.click("Compare with...");
  assert.match(vm.windowText(), /A: Original/);
});

test("saved builds and the undo list survive the SavedVariables file format", () => {
  const vm = newVm();
  vm.run("AIBuildAdvisor.Builds.Save('Main \"quoted\"')");
  const sv = vm.json<{ Default: Record<string, Record<string, { builds?: unknown[] }>> }>("AIBuildAdvisor_SV");
  const account = sv.Default["@Tester"]!["$AccountWide"]!;
  assert.equal(account.builds?.length, 1);
  const lua = toLuaAssignment("AIBuildAdvisor_SV", sv);
  assert.match(lua, /AIBuildAdvisor_SV/);
  assert.match(lua, /Main \\"quoted\\"/);
});
