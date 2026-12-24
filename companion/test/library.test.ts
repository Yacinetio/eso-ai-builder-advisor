import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { EsoVm } from "./esoVm.js";
import type { EsoPaths } from "../src/config.js";
import type { BuildRequest, AddonResponse } from "../src/bridge.js";
import {
  buildFromRequest, encodeShareCode, fetchCommunityBuilds, mergeBuilds, parseBuildsText, readCommunityCache, readLocalLibrary,
  sanitizeBuild, saveToLocalLibrary, validateLibraryFolder, writeCommunityCache, writeLibraryFile, type SharedBuild,
} from "../src/library.js";

function newVm(): EsoVm {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  return vm;
}

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), "aiba-lib-"));

const sample = (name: string, cls = "Dragonknight", extra: Partial<SharedBuild> = {}): SharedBuild => ({
  name,
  author: "Tester",
  class: cls,
  level: 50,
  championPoints: 1800,
  goal: "dps",
  tags: ["pve"],
  stats: { maxHealth: 21500, weaponDamage: 5400 },
  gear: [{ slot: "head", name: "Helm", set: "Kinras's Wrath", trait: "Divines" }],
  sets: [{ name: "Kinras's Wrath", equipped: 5, max: 5 }],
  skillBars: { front: [{ slot: 4, name: "Ash Cloud" }], back: [{ slot: 3, name: "Burning Talons" }] },
  champion: [{ slot: 5, name: "Exploiter" }],
  ...extra,
});

const publish = (vm: EsoVm, builds: SharedBuild[]) => {
  const dir = tmp();
  const paths = { addonDir: dir } as EsoPaths;
  writeLibraryFile(paths, builds, "test");
  vm.run(fs.readFileSync(path.join(dir, "Data", "Library.lua"), "utf8"));
  vm.run("AIBuildAdvisor.Library.Reset()");
  fs.rmSync(dir, { recursive: true, force: true });
};

test("sanitizeBuild keeps known fields and drops the rest", () => {
  const build = sanitizeBuild({
    name: "X", evil: { a: 1 }, level: "high", author: "A".repeat(200), tags: ["a", 5, "b"],
    stats: { maxHealth: 100, "bad key!": 1, negative: -5, text: "x" },
    gear: [{ slot: "head", name: "Cap", extra: "y" }, 5],
    champion: [{ slot: 99, name: "Bad" }, { slot: 3, name: "Good" }],
  })!;
  assert.equal((build as unknown as Record<string, unknown>).evil, undefined);
  assert.equal(build.level, undefined);
  assert.equal(build.author?.length, 60);
  assert.deepEqual(build.tags, ["a", "b"]);
  assert.deepEqual(build.stats, { maxHealth: 100 });
  assert.deepEqual(build.gear, [{ slot: "head", name: "Cap" }]);
  assert.deepEqual(build.champion, [{ slot: 3, name: "Good" }]);
  assert.equal(sanitizeBuild({ level: 5 }), null);
  assert.equal(sanitizeBuild("text"), null);
});

test("builds are read from codes, JSON, arrays and index files", () => {
  const a = sample("A");
  const b = sample("B");
  assert.equal(parseBuildsText(`${encodeShareCode(a)}\n${encodeShareCode(b)}`).builds.length, 2);
  assert.equal(parseBuildsText(JSON.stringify(a)).builds.length, 1);
  assert.equal(parseBuildsText(JSON.stringify([a, b])).builds.length, 2);
  assert.equal(parseBuildsText(JSON.stringify({ format: "aiba-library", builds: [a, b] })).builds.length, 2);
  assert.match(parseBuildsText("nonsense").problems[0] ?? "", /not an AI Build Advisor code/);
  assert.match(parseBuildsText("[oops").problems[0] ?? "", /damaged/);
  const mixed = parseBuildsText(`${encodeShareCode(a)}\nAIBA1:{oops`);
  assert.equal(mixed.builds.length, 1);
  assert.equal(mixed.problems.length, 1);
});

test("share codes work both ways between the companion and the addon", () => {
  const vm = newVm();
  const imported = vm.json<{ name: string; stats: Record<string, number>; tags: string[]; author: string }[]>(
    `(AIBuildAdvisor.Builds.ImportMany(${JSON.stringify(encodeShareCode(sample("From companion")))}))`,
  );
  assert.equal(imported[0]?.name, "From companion");
  assert.equal(imported[0]?.author, "Tester");
  assert.deepEqual(imported[0]?.tags, ["pve"]);
  assert.equal(imported[0]?.stats.weaponDamage, 5400);

  vm.run("AIBuildAdvisor.Builds.Save('Exported')");
  const code = vm.eval("AIBuildAdvisor.Builds.Encode(AIBuildAdvisor.Builds.List()[2])") ?? "";
  const back = parseBuildsText(code).builds[0]!;
  assert.equal(back.name, "Exported");
  assert.ok(back.stats && Object.keys(back.stats).length > 0, "a saved build carries the combat stats");
  assert.ok(back.attributes, "and the attribute points");
  assert.ok(back.gear.length > 0);
});

test("an exported request becomes a shareable build without the character name", () => {
  const vm = newVm();
  const request = vm.json<BuildRequest>("AIBuildAdvisor.Collector.Collect({ goal = 'dps', content = 'trial' })");
  const response = { requestId: request.id, state: "done", generatedAt: 1, archetype: "Stamina DK", summary: "Solid." } as AddonResponse;
  const build = buildFromRequest(request, { name: "Mine", author: "Me", tags: ["x"] }, response);
  assert.equal(build.name, "Mine");
  assert.equal(build.goal, "dps");
  assert.equal(build.archetype, "Stamina DK");
  assert.ok(build.gear.length > 0 && build.skillBars.front.length > 0 && build.champion.length > 0);
  assert.ok(build.stats && Object.keys(build.stats).length > 0);
  const characterName = String((request.character as Record<string, unknown>).name);
  assert.ok(!JSON.stringify(build).includes(characterName), "no character name in the shared file");

  const other = buildFromRequest(request, { name: "Mine" }, { ...response, requestId: "different" });
  assert.equal(other.summary, undefined, "an analysis of another request is not attached");
});

test("the local library saves files, merges and caches the community list", () => {
  const dir = tmp();
  const file = saveToLocalLibrary(sample("Mine"), dir);
  assert.ok(fs.existsSync(file));
  saveToLocalLibrary(sample("Other", "Sorcerer"), dir);
  writeCommunityCache([sample("Mine"), sample("Theirs")], dir);
  const local = readLocalLibrary(dir);
  assert.deepEqual(local.map((b) => b.name).sort(), ["Mine", "Other"], "the community cache is not mixed into your own builds");
  const community = readCommunityCache(dir);
  assert.equal(community.length, 2);
  assert.deepEqual(mergeBuilds(local, community).map((b) => b.name), ["Mine", "Other", "Theirs"], "your build wins over the same community one");
  fs.rmSync(dir, { recursive: true, force: true });
});

test("the community list is downloaded safely", async () => {
  const body = JSON.stringify({ format: "aiba-library", version: 1, builds: [sample("A"), sample("B")] });
  const ok = (async () => new Response(body)) as unknown as typeof fetch;
  assert.equal((await fetchCommunityBuilds("https://example.com/index.json", ok)).length, 2);
  assert.equal((await fetchCommunityBuilds("http://localhost:1/index.json", ok)).length, 2);
  await assert.rejects(fetchCommunityBuilds("http://example.com/index.json", ok), /https/);
  const missing = (async () => new Response("no", { status: 404 })) as unknown as typeof fetch;
  await assert.rejects(fetchCommunityBuilds("https://example.com/index.json", missing), /HTTP 404/);
  const junk = (async () => new Response("<html>")) as unknown as typeof fetch;
  await assert.rejects(fetchCommunityBuilds("https://example.com/index.json", junk));
});

test("the builds shipped in the repository are valid and the index is current", () => {
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..", "..", "library");
  const { builds, problems } = validateLibraryFolder(path.join(root, "builds"));
  assert.deepEqual(problems, []);
  assert.ok(builds.length >= 2);
  const index = JSON.parse(fs.readFileSync(path.join(root, "index.json"), "utf8")) as { builds: SharedBuild[] };
  assert.deepEqual(index.builds, builds);
});

test("validation reports missing authors and duplicates", () => {
  const dir = tmp();
  fs.writeFileSync(path.join(dir, "a.json"), JSON.stringify(sample("Dup")));
  fs.writeFileSync(path.join(dir, "b.json"), JSON.stringify(sample("Dup")));
  fs.writeFileSync(path.join(dir, "c.json"), JSON.stringify({ ...sample("NoAuthor"), author: undefined }));
  fs.writeFileSync(path.join(dir, "d.json"), "{broken");
  const { problems } = validateLibraryFolder(dir);
  assert.ok(problems.some((p) => /duplicate/.test(p)));
  assert.ok(problems.some((p) => /needs an author/.test(p)));
  assert.ok(problems.some((p) => /damaged/.test(p)));
  fs.rmSync(dir, { recursive: true, force: true });
});

test("the Library page is empty until the companion publishes builds", () => {
  const vm = newVm();
  const text = vm.open("library");
  assert.match(text, /The community library is empty/);
  assert.match(text, /aiba library sync/);
});

test("the Library page lists, filters, pages and adds builds", () => {
  const vm = newVm();
  const builds = [
    sample("Stam DK", "Dragonknight", { notes: "Great for trials." }),
    sample("Mag Sorc", "Sorcerer"),
    ...Array.from({ length: 5 }, (_, i) => sample(`Filler ${i + 1}`, "Templar")),
  ];
  publish(vm, builds);

  let text = vm.open("library");
  assert.match(text, /7 builds/);
  assert.match(text, /Stam DK/);
  assert.match(text, /Great for trials\./);
  assert.match(text, /by Tester/);
  assert.match(text, /Health 21,500/);
  assert.match(text, /Page 1 of 2/);
  assert.doesNotMatch(text, /Filler 5/, "the sixth and seventh builds are on page 2");

  vm.click("Next");
  assert.match(vm.windowText(), /Page 2 of 2/);
  assert.match(vm.windowText(), /Filler 5/);

  vm.click("Sorcerer");
  text = vm.windowText();
  assert.match(text, /Mag Sorc/);
  assert.doesNotMatch(text, /Stam DK/);
  assert.doesNotMatch(text, /Page \d of/, "one page needs no pager");

  vm.click("Add to my builds");
  assert.match(vm.windowText(), /Added "Mag Sorc" to your builds\./);
  assert.equal(vm.eval("#AIBuildAdvisor.Builds.List()"), "1");
  assert.equal(vm.eval("AIBuildAdvisor.Builds.List()[1].author"), "Tester");
  vm.click("Add to my builds");
  assert.equal(vm.eval("AIBuildAdvisor.Builds.List()[2].name"), "Mag Sorc (2)", "adding twice renames");

  vm.click("Compare with me");
  assert.match(vm.windowText(), /A: Mag Sorc\n/);
  assert.match(vm.windowText(), /B: Current character/);
  assert.equal(vm.eval("#AIBuildAdvisor.Builds.List()"), "2", "comparing does not save the build");
});

test("the Library filters by role, mode and subclassing, searches and sorts by match", () => {
  const vm = newVm();
  const hub = (name: string, cls: string, tags: string[], extra: Partial<SharedBuild> = {}) =>
    sample(name, cls, { tags: ["eso-hub", ...tags], url: `https://eso-hub.com/en/builds/x/${name.replace(/ /g, "-")}`, ...extra });
  publish(vm, [
    hub("Tank Warden", "Warden", ["PvE", "Tank"], {
      likes: 3, sets: [{ name: "Ebon Armory" }], skillBars: { front: [{ slot: 3, name: "Frost Cloak" }], back: [] }, champion: [],
    }),
    hub("Gank Blade", "Nightblade", ["PvP", "Stamina", "Subclassing"], {
      likes: 40, sets: [{ name: "Kinras's Wrath" }, { name: "Order's Wrath" }],
      skillBars: { front: [{ slot: 3, name: "Ash Cloud" }], back: [{ slot: 3, name: "Burning Talons" }] },
    }),
    hub("Heal Templar", "Templar", ["PvE", "Healer"], { sets: [{ name: "Spell Power Cure" }], skillBars: { front: [{ slot: 3, name: "Breath of Life" }], back: [] }, champion: [] }),
  ]);
  // The character wears Kinras's Wrath and slots Ash Cloud and Burning Talons, like the Gank Blade.
  vm.run(`AIBuildAdvisor.Builds.Snapshot = function(name)
    return AIBuildAdvisor.Builds.Sanitize({ name = name, sets = { { name = "Kinras's Wrath" } },
      skillBars = { front = { { slot = 4, name = "Ash Cloud" } }, back = { { slot = 5, name = "Burning Talons" } } },
      champion = { { slot = 5, name = "Exploiter" } } })
  end`);

  let text = vm.open("library");
  assert.match(text, /Showing all 3 builds/);
  for (const chip of ["Stamina DPS", "Tank", "Healer", "PvE & PvP", "PvP", "Subclassing", "Class skills only", "Most liked", "Closest to my build"]) {
    assert.ok(text.includes(chip), `chip ${chip}`);
  }

  vm.click("Tank");
  text = vm.windowText();
  assert.match(text, /1 of 3 builds match/);
  assert.match(text, /Tank Warden/);
  vm.click("All roles");
  vm.click("Subclassing");
  assert.match(vm.windowText(), /Gank Blade/);
  assert.doesNotMatch(vm.windowText(), /Heal Templar/);
  vm.click("Class skills only");
  assert.match(vm.windowText(), /2 of 3 builds match/);
  vm.click("PvE & PvP");

  vm.run("AIBuildAdvisor.Pages.libSearch = 'spell power'; AIBuildAdvisor.UI.Refresh()");
  text = vm.windowText();
  assert.match(text, /1 of 3 builds match/);
  assert.match(text, /Heal Templar/);
  vm.click("Reset");
  assert.match(vm.windowText(), /Showing all 3 builds/);

  vm.click("Closest to my build");
  text = vm.windowText();
  assert.ok(text.indexOf("Gank Blade") < text.indexOf("Tank Warden"), "the closest build comes first");
  assert.match(text, /You already have 1\/2 sets, 2\/2 skills and 1\/1 champion stars of this build\./);
  assert.match(text, /80% match/);
  vm.click("Most liked");
  text = vm.windowText();
  assert.ok(text.indexOf("Gank Blade") < text.indexOf("Tank Warden") && text.indexOf("Tank Warden") < text.indexOf("Heal Templar"));
  assert.match(text, /40 likes/);

  vm.run("AIBuildAdvisor.Pages.libSearch = 'gank'; AIBuildAdvisor.UI.Refresh()");
  vm.click("Compare with me");
  text = vm.windowText();
  assert.match(text, /A: Gank Blade/);
  assert.match(text, /Current character has 80% of "Gank Blade"/);
  vm.click("Add to my builds");
  assert.equal(vm.eval("AIBuildAdvisor.Builds.List()[1].name"), "Gank Blade");
  vm.click("Open guide");
  assert.match(String(vm.eval("__log.urls[#__log.urls]")), /Gank-Blade/);
  vm.click("Back to Library");
  assert.match(vm.windowText(), /COMMUNITY BUILDS/);
});

test("set names preview like linked items in the Library, Build Compare, Gear tab and AI advice", () => {
  const vm = newVm();
  publish(vm, [sample("Link Blade", "Nightblade", { sets: [{ name: "Order's Wrath" }, { name: "Mystery Crafted" }] })]);
  const last = (log: string) => String(vm.eval(`__log.${log}[#__log.${log}]`));

  // Lookups: game names, "(5)" counts and the "Perfected" variant; longest names win in free text.
  assert.equal(vm.eval('AIBuildAdvisor.Items.SetLink("pillar of nirn (5)")'), "|H1:item:3012:370:50|h|h", "the chest piece");
  assert.equal(vm.eval('tostring(AIBuildAdvisor.Items.SetLink("Mystery Crafted"))'), "nil");
  vm.run(`__found = AIBuildAdvisor.Items.FindSets("Swap Kinras's Wrath for Perfected Arms of Relequen, not Pillar of Nirnish")`);
  assert.equal(vm.eval("#__found"), "2");
  assert.equal(vm.eval("__found[1].name .. ' | ' .. __found[2].name"), "Kinras's Wrath | Perfected Arms of Relequen");

  let text = vm.open("library");
  assert.match(text, /Order's Wrath\nMystery Crafted/);
  vm.hover("Order's Wrath");
  assert.equal(last("tooltips"), "|H1:item:3032:370:50|h|h");
  vm.click("Order's Wrath");
  assert.equal(last("popups"), "|H1:item:3032:370:50|h|h");
  vm.run("__shift = true");
  vm.click("Order's Wrath");
  vm.run("__shift = false");
  assert.equal(last("chatLinks"), "|H1:item:3032:370:50|h|h");
  vm.hover("Mystery Crafted");
  assert.match(last("tooltips"), /No preview/);
  const popups = Number(vm.eval("#__log.popups"));
  vm.click("Mystery Crafted");
  assert.equal(Number(vm.eval("#__log.popups")), popups, "unknown sets open nothing");

  vm.click("Compare with me");
  vm.hover("Order's Wrath");
  assert.equal(last("tooltips"), "|H1:item:3032:370:50|h|h");

  // Gear cells: the build's head piece is a legendary of its set with its trait; your own piece opens as itself.
  vm.hover("Kinras's Wrath | Divines");
  assert.equal(last("tooltips"), "|H1:item:3021:370:50|h|h");
  vm.run(`__gear = AIBuildAdvisor.Items.GearLink({ set = "Pillar of Nirn", slot = "chest", armorType = "Heavy", trait = "ITEMTRAITTYPE_18" })`);
  assert.equal(vm.eval("__gear"), "|H1:item:3012:370:50|h|h");
  assert.equal(last("pieceTraits"), "3012:18", "the trait is passed to the game");
  assert.equal(vm.eval('AIBuildAdvisor.Items.GearLink({ link = "|H1:item:1:2:3|h|h", set = "Pillar of Nirn", slot = "head" })'), "|H1:item:1:2:3|h|h");
  assert.equal(vm.eval('tostring(AIBuildAdvisor.Items.GearLink({ set = "Mystery Crafted", slot = "head" }))'), "nil");

  vm.open("gear");
  vm.click("Pillar of Nirn Hat");
  assert.equal(last("popups"), "|H1:item:101:363:50|h|h", "an equipped item opens as itself");
  vm.click("Pillar of Nirn Hat");
  assert.equal(last("popups"), "|H1:item:101:363:50|h|h", "an equipped item opens as itself");

  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  vm.run(`AIBuildAdvisor_Response = { requestId = AIBuildAdvisor.sv.request.id, state = "done", generatedAt = 2, summary = "s",
    warnings = {}, suggestions = { { category = "sets", priority = "high", title = "Swap a set",
      current = "Kinras's Wrath", recommended = "Pearlescent Ward on the body", reason = "r" } } }`);
  text = vm.open("advice");
  assert.match(text, /SETS\nPearlescent Ward\nKinras's Wrath/);
  vm.hover("Pearlescent Ward");
  assert.equal(last("tooltips"), "|H1:item:3062:370:50|h|h");
});

test("the Gear, Skills and Champion tabs compare with the picked build and can apply it", () => {
  const vm = newVm();
  const build = sample("Tab Blade", "Dragonknight", {
    gear: [
      { slot: "head", name: "Heavy Head", set: "Pillar of Nirn", armorType: "Heavy", trait: "Divines", enchant: "Glyph of Magicka" },
      { slot: "ring1", name: "Ring", set: "Kinras's Wrath", trait: "Bloodthirsty" },
    ],
    skillBars: { front: [{ slot: 3, name: "Molten Whip" }], back: [{ slot: 3, name: "Ash Cloud" }] },
    champion: [{ slot: 5, name: "Exploiter" }, { slot: 6, name: "Hardy" }],
  });
  publish(vm, [build]);

  let text = vm.open("champion");
  assert.match(text, /compare with another build/i);
  assert.match(text, /Choose a build in the Library/, "nothing to compare yet");

  vm.open("library");
  vm.click("Compare with me");

  text = vm.open("champion");
  assert.match(text, /Library: /);
  assert.match(text, /Exploiter/);
  assert.match(text, /Apply \d+ changes from this build/);
  vm.click("Open full comparison");
  assert.match(vm.open("versus"), /Build A/);
  vm.run("AIBuildAdvisor.Pages.openDropdown = 'vsB'");
  assert.match(vm.open("versus"), /Current character[\s\S]*Library: Tab Blade[\s\S]*Library: Tab Blade/, "the open list shows every choice");
  vm.run("AIBuildAdvisor.Pages.openDropdown = nil");

  text = vm.open("skills");
  assert.match(text, /Molten Whip/);
  assert.match(text, /Front bar/);
  assert.match(text, /Apply \d+ changes from this build/);

  text = vm.open("gear");
  assert.match(text, /Pillar of Nirn \| Heavy \| Divines/, "library gear shows set, weight and trait");
  assert.match(text, /An addon cannot swap gear/);
  assert.doesNotMatch(text, /Apply \d+ changes from this build/);
});

test("the library cannot push more builds than the saved list holds", () => {
  const vm = newVm();
  publish(vm, [sample("Lib")]);
  vm.run("for i = 1, 12 do AIBuildAdvisor.Builds.Save('B' .. i) end");
  vm.open("library");
  vm.click("Add to my builds");
  assert.match(vm.windowText(), /You can keep 12 builds/);
  assert.equal(vm.eval("#AIBuildAdvisor.Builds.List()"), "12");
});

test("hostile library data is cleaned before it is shown", () => {
  const vm = newVm();
  vm.run(`AIBuildAdvisor_Library = { updatedAt = 1, source = "x", builds = {
    { name = "Ok", class = "Templar", skillBars = {}, evil = "x" }, { name = 5 }, "text", {} } }`);
  vm.run("AIBuildAdvisor.Library.Reset()");
  assert.equal(vm.eval("#AIBuildAdvisor.Library.All()"), "1");
  assert.match(vm.open("library"), /Ok/);
});

test("the Stats table shows in Build Compare when both builds have stats", () => {
  const vm = newVm();
  vm.run("AIBuildAdvisor.Builds.Save('Mine')");
  vm.run(
    `AIBuildAdvisor.Builds.ImportMany(${JSON.stringify(encodeShareCode(sample("Theirs", "Dragonknight", { stats: { maxHealth: 30000, weaponDamage: 5400 } })))})`,
  );
  vm.run("AIBuildAdvisor.Pages.vsA = 'Mine'; AIBuildAdvisor.Pages.vsB = 'Theirs'");
  const text = vm.open("versus");
  assert.match(text, /Stats/);
  assert.match(text, /30,000/);
  assert.match(text, /Max Health/);
});
