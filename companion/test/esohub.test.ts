import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { ADDON_SOURCE, EsoVm } from "./esoVm.js";
import type { EsoPaths } from "../src/config.js";
import { writeLibraryFile } from "../src/library.js";
import { esoHubBundleLua, parseEsoHubBuild, parseEsoHubList, readEsoHubBuilds, syncEsoHub, type EsoHubEntry } from "../src/esohub.js";

const URL_A = "https://eso-hub.com/en/builds/someone/019ce601-3424-70f3-9593-7259c01df02d/frost-warden";
const URL_B = "https://eso-hub.com/en/builds/other/019ce601-3424-70f3-9593-7259c01df02e/healer-warden";

const escape = (s: string) => s.replace(/&/g, "&amp;").replace(/"/g, "&quot;");
const listPage = (items: unknown[]) =>
  `<html><body><dynamic-search-new type="builds" initial-data="${escape(JSON.stringify(items))}"></dynamic-search-new></body></html>`;

const entryA = {
  name: "Frost Warden \u2744\uFE0F", url: URL_A, author: "Someone", class: "Warden", combat_role: "Magicka Damage Dealer",
  game_mode: "PvE", subclassing: true, likes: 12, guide: "<p>x</p>",
};

const skill = (position: string, name: string) =>
  `<li class="flex"><div class="grow-0 shrink-0 text-[10px] uppercase text-center w-12">${position}</div>` +
  `<a class="block font-bold" href="https://eso-hub.com/en/skills/x/${name.toLowerCase().replace(/ /g, "-")}">${name}</a></li>`;
const star = (tree: string, name: string) =>
  `<a href="https://eso-hub.com/en/champion-points/star/${name.toLowerCase().replace(/ /g, "-")}" target="blank" class="flex">` +
  `<picture><img src="/storage/champion-points/esoui/art/champion/champion_bar_${tree}_selection.png"></picture>` +
  `<div class="grow shrink font-medium">${name}</div><div class="grow-0 shrink-0 font-medium">50</div></a>`;
const set = (name: string, pieces: string[]) =>
  `<a href="https://eso-hub.com/en/sets/${name.toLowerCase().replace(/ /g, "-")}" target="blank" class="text-xl font-bold mb-2">${name}</a>` +
  pieces.map((p) => `<div class="flex items-center gap-6 bg-white/5 p-2"><a href="#">${p}</a></div>`).join("");

const buildPage = `<html><head><meta name="description" content="Frost &amp; ice warden for trials."></head><body>
<nav><a href="/en/champion-points">Champion Points</a> <span>Character</span></nav>
<h2> Armor Sets </h2>
${set("Deadly Strike", ["Head", "Chest", "Legs", "Hands", "Feet"])}
${set("Maw of the Infernal", ["Shoulders", "Waist"])}
${set("Perfected Crushing Wall", ["Frontbar Inferno Staff"])}
<h3>Front Bar</h3><ul>${skill("1", "Arctic Blast")}${skill("2", "Frozen Gate")}${skill("Ultimate", "Glacial Colossus")}</ul>
<h3>Back Bar</h3><ul>${skill("1", "Deep Fissure")}${skill("5", "Bird of Prey")}</ul>
<div>Plan a skill bar</div>
<h2> Champion Points </h2>
${star("combat", "Deadly Aim")}${star("combat", "Biting Aura")}${star("craft", "Steed's Blessing")}${star("conditioning", "Bastion")}
<ul class="discipline_1"><li><a href="https://eso-hub.com/en/champion-points/star/precision">Precision</a></li></ul>
<h2>Attributes</h2><ul><li><div>Magicka</div><div class="points">64</div></li><li><div>Health</div><div class="points">0</div></li></ul>
<a href="https://eso-hub.com/en/mundus-stones/the-thief">The Thief</a>
<a href="https://eso-hub.com/en/food-drinks/bewitched-sugar-skulls">Bewitched Sugar Skulls</a>
</body></html>`;

test("the eso-hub class list is read from the search component", () => {
  const entries = parseEsoHubList(listPage([entryA, { name: "Bad", url: "https://evil.example/x" }, { name: 5 }, "x"]));
  assert.equal(entries.length, 1, "only eso-hub build pages are kept");
  assert.deepEqual(entries[0], {
    name: "Frost Warden", url: URL_A, author: "Someone", class: "Warden", role: "Magicka Damage Dealer",
    gameMode: "PvE", subclassing: true, likes: 12,
  });
  assert.deepEqual(parseEsoHubList("<html></html>"), []);
  assert.deepEqual(parseEsoHubList('<dynamic-search-new initial-data="[oops">'), []);
});

test("worn gear and Craft-tree stars are read from a build page", () => {
  const piece = (slot: string, label: string, bar: string, trait: string, enchant: string) =>
    `<div class="flex items-center gap-6 bg-white/5 rounded px-4 py-2 text-sm"><a href="x" class="relative"><picture><img src="/a.png"></picture>${bar ? `<div>${bar}</div>` : ""}</a>` +
    `<div class="grow shrink"><div class="flex items-center gap-2 font-medium"><picture><source srcset="/storage/icons/gameuiart/characterwindow/gearslot_${slot}.webp"><img src="/storage/icons/gameuiart/characterwindow/gearslot_${slot}.png" alt="Icon icon"></picture> ${label}</div>` +
    `<a href="https://eso-hub.com/en/traits/armor/${trait.toLowerCase()}" class="flex"><div><picture><img src="/t.png"></picture></div> ${trait} </a>` +
    `<a href="https://eso-hub.com/en/enchanting-runes-and-glyphs/glyph/glyph-of-x" class="flex"><picture><img src="/e.png"></picture> ${enchant} </a></div></div>`;
  const page = `<html><body><h2> Armor Sets </h2>
${set("Order's Wrath", [])}${piece("mainhand", 'Dagger <span class="x">&nbsp;(Secondary)</span>', "Backbar", "Charged", "Poison")}${piece("ring", "Ring", "", "Bloodthirsty", "Increase Magical Harm")}
${set("Tide-Born Wildstalker", [])}${piece("belt", "Medium", "", "Divines", "Magicka")}${piece("ring", "Ring", "", "Bloodthirsty", "Increase Magical Harm")}${piece("neck", "Necklace", "", "Bloodthirsty", "Increase Magical Harm")}
<h3>Front Bar</h3><ul>${skill("1", "Arctic Blast")}</ul>
<h2> Champion Points </h2>${star("world", "Steed's Blessing")}${star("combat", "Biting Aura")}
</body></html>`;
  const build = parseEsoHubBuild(page, parseEsoHubList(listPage([entryA]))[0]!)!;
  assert.deepEqual(build.gear, [
    { slot: "backupOff", name: "Dagger", set: "Order's Wrath", trait: "Charged", enchant: "Poison", weaponType: "Dagger" },
    { slot: "ring1", name: "Ring", set: "Order's Wrath", trait: "Bloodthirsty", enchant: "Increase Magical Harm" },
    { slot: "waist", name: "Medium Waist", set: "Tide-Born Wildstalker", trait: "Divines", enchant: "Magicka", armorType: "Medium" },
    { slot: "ring2", name: "Ring", set: "Tide-Born Wildstalker", trait: "Bloodthirsty", enchant: "Increase Magical Harm" },
    { slot: "neck", name: "Necklace", set: "Tide-Born Wildstalker", trait: "Bloodthirsty", enchant: "Increase Magical Harm" },
  ]);
  assert.deepEqual(build.champion, [{ slot: 1, name: "Steed's Blessing" }, { slot: 5, name: "Biting Aura" }], "the Craft tree's icon is named world");
});

test("an eso-hub build page becomes a library build with credit and a link", () => {
  const entry: EsoHubEntry = parseEsoHubList(listPage([entryA]))[0]!;
  const build = parseEsoHubBuild(buildPage, entry)!;
  assert.equal(build.name, "Frost Warden");
  assert.equal(build.author, "Someone (eso-hub.com)");
  assert.equal(build.url, URL_A);
  assert.equal(build.class, "Warden");
  assert.equal(build.goal, "dps");
  assert.equal(build.notes, "Frost & ice warden for trials.");
  assert.deepEqual(build.tags, ["eso-hub", "PvE", "Magicka Damage Dealer", "Subclassing"]);
  assert.deepEqual(build.sets, [
    { name: "Deadly Strike", equipped: 5 },
    { name: "Maw of the Infernal", equipped: 2 },
    { name: "Perfected Crushing Wall", equipped: 2 },
  ], "a two-handed staff counts as two pieces");
  assert.deepEqual(build.skillBars.front, [
    { slot: 3, name: "Arctic Blast" }, { slot: 4, name: "Frozen Gate" }, { slot: 8, name: "Glacial Colossus" },
  ]);
  assert.deepEqual(build.skillBars.back, [{ slot: 3, name: "Deep Fissure" }, { slot: 7, name: "Bird of Prey" }]);
  assert.deepEqual(build.champion, [
    { slot: 5, name: "Deadly Aim" }, { slot: 6, name: "Biting Aura" }, { slot: 1, name: "Steed's Blessing" }, { slot: 9, name: "Bastion" },
  ], "only slotted stars, placed in their own tree");
  assert.deepEqual(build.attributes, { magicka: 64, health: 0 });
  assert.equal(build.mundus, "The Thief");
  assert.equal(build.food, "Bewitched Sugar Skulls");

  assert.equal(parseEsoHubBuild("<html>no skills</html>", entry), null);
  const pvp = parseEsoHubBuild(buildPage, { ...entry, role: "Tank", gameMode: "PvP" })!;
  assert.equal(pvp.goal, "tank");
  assert.equal(pvp.content, "pvp");
});

test("the eso-hub sync downloads politely and reuses its cache", async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-hub-"));
  const requested: string[] = [];
  const fakeFetch = (async (url: string | URL, init?: RequestInit) => {
    requested.push(String(url));
    assert.match(String((init?.headers as Record<string, string>)["User-Agent"]), /AIBuildAdvisor/);
    const body = String(url).endsWith("/builds/warden")
      ? listPage([entryA, { ...entryA, name: "Healer", url: URL_B, combat_role: "Healer" }])
      : String(url) === URL_B ? "<html>broken</html>" : buildPage;
    return new Response(body, { status: 200 });
  }) as typeof fetch;

  const first = await syncEsoHub({ classes: ["warden"], delayMs: 0, fetchImpl: fakeFetch, dir });
  assert.equal(first.fetched, 2);
  assert.equal(first.builds.length, 1, "a page without skills is skipped");
  assert.equal(requested.length, 3);
  assert.equal(readEsoHubBuilds(dir)[0]?.name, "Frost Warden");

  const again = await syncEsoHub({ classes: ["warden"], delayMs: 0, fetchImpl: fakeFetch, dir });
  assert.equal(again.fetched, 0, "cached builds are not downloaded again");
  assert.equal(requested.length, 4, "only the list page is read");

  const forced = await syncEsoHub({ classes: ["warden"], delayMs: 0, fetchImpl: fakeFetch, dir, refresh: true });
  assert.equal(forced.fetched, 2);
  await assert.rejects(syncEsoHub({ classes: ["bard"], delayMs: 0, fetchImpl: fakeFetch, dir }), /Unknown class/);

  const logs: string[] = [];
  const denied = (async () => new Response("Forbidden", { status: 403 })) as typeof fetch;
  const blocked = await syncEsoHub({ classes: ["warden", "sorcerer"], delayMs: 0, fetchImpl: denied, dir, log: (m) => logs.push(m) });
  assert.equal(blocked.blocked, true);
  assert.equal(blocked.builds.length, 1, "builds downloaded before stay when eso-hub refuses");
  assert.match(logs.join("\n"), /refused the request \(HTTP 403\)/);
  assert.equal(readEsoHubBuilds(dir).length, 1);
  fs.rmSync(dir, { recursive: true, force: true });
});

test("eso-hub builds show in the Library with an Open guide button", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  const build = parseEsoHubBuild(buildPage, parseEsoHubList(listPage([entryA]))[0]!)!;
  const out = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-hub-"));
  writeLibraryFile({ addonDir: out } as EsoPaths, [build], "test");
  vm.run(fs.readFileSync(path.join(out, "Data", "Library.lua"), "utf8"));
  fs.rmSync(out, { recursive: true, force: true });
  vm.run(`table.insert(AIBuildAdvisor_Library.builds, { name = "Bad link", class = "Warden", skillBars = {}, url = "javascript:alert(1)" })`);
  vm.run("AIBuildAdvisor.Library.Reset()");
  assert.equal(vm.eval("AIBuildAdvisor.Library.All()[1].url"), URL_A);
  assert.equal(vm.eval("tostring(AIBuildAdvisor.Library.All()[2] and AIBuildAdvisor.Library.All()[2].url)"), "nil", "unsafe links are dropped");

  const text = vm.open("library");
  assert.match(text, /by Someone \(eso-hub\.com\)/);
  vm.click("Open guide");
  assert.equal(vm.eval("__log.urls[#__log.urls]"), URL_A);
});

test("the eso-hub sync reads every list page of a class", async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-hub-"));
  const requested: string[] = [];
  const page = (n: number, count: number) =>
    Array.from({ length: count }, (_, i) => ({
      ...entryA, name: `B${n}-${i}`,
      url: `https://eso-hub.com/en/builds/someone/019ce601-3424-70f3-9593-7259c01d${(n * 100 + i).toString(16).padStart(4, "0")}/b${n}-${i}`,
    }));
  const fakeFetch = (async (url: string | URL) => {
    const u = String(url);
    requested.push(u);
    const m = /\/builds\/warden(?:\?page=(\d+))?$/.exec(u);
    if (m) return new Response(listPage(page(Number(m[1] ?? 1), Number(m[1] ?? 1) === 2 ? 4 : 30)), { status: 200 });
    return new Response(buildPage, { status: 200 });
  }) as typeof fetch;
  const result = await syncEsoHub({ classes: ["warden"], delayMs: 0, fetchImpl: fakeFetch, dir });
  assert.equal(result.builds.length, 34, "page 1 (30) + page 2 (4); a short page is the last one");
  assert.ok(requested.includes("https://eso-hub.com/en/builds/warden?page=2"));
  assert.ok(!requested.some((u) => u.endsWith("?page=3")));
  fs.rmSync(dir, { recursive: true, force: true });
});

test("the bundled eso-hub file is compact Lua the addon reads without the companion", () => {
  const build = parseEsoHubBuild(buildPage, parseEsoHubList(listPage([entryA]))[0]!)!;
  const lua = esoHubBundleLua([build, { ...build, name: "Second", url: URL_B }], 123);
  assert.match(lua, /^-- Builds from eso-hub\.com, used with ESO-Hub's permission/);
  assert.equal(lua.split("\n").filter((l) => l.startsWith("B[#B + 1] = {")).length, 2, "one line per build");

  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  vm.run(lua);
  vm.run("AIBuildAdvisor.Library.Reset()");
  assert.equal(vm.eval("#AIBuildAdvisor.Library.All()"), "2");
  assert.equal(vm.eval("AIBuildAdvisor.Library.All()[1].likes"), "12");
  const text = vm.open("library");
  assert.match(text, /Frost Warden/);
  assert.match(text, /Magicka DPS|Subclassing/);
});

test("the addon ships the eso-hub bundle and loads it", () => {
  const file = path.join(ADDON_SOURCE, "Bundled", "EsoHubBuilds.lua");
  assert.ok(fs.existsSync(file));
  const vm = new EsoVm();
  vm.loadAddon(ADDON_SOURCE, "en", true);
  vm.start();
  const count = Number(vm.eval("#AIBuildAdvisor.Library.All()"));
  if (fs.readFileSync(file, "utf8").includes("B[#B + 1]")) {
    assert.ok(count > 100, `bundled builds load (${count})`);
    const text = vm.open("library");
    assert.match(text, /COMMUNITY BUILDS/);
    assert.match(text, /Stamina DPS\nMagicka DPS\nTank\nHealer/, "eso-hub's \"Damage Dealer\" roles get their own filters");
    vm.click("Magicka DPS");
    assert.match(vm.windowText(), /\d+ of \d+ builds match/);
  }
});
