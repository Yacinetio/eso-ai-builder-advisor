import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { EsoVm, ADDON_SOURCE } from "./esoVm.js";
import { esoPaths } from "../src/config.js";
import { toLuaAssignment } from "../src/luaTable.js";
import { writeStatus } from "../src/bridge.js";
import { processLatestRequest } from "../src/analyzer.js";
import type { AiProvider } from "../src/ai/client.js";
import type { ChatMessage } from "../src/ai/prompt.js";

function freshGame(): EsoVm {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  return vm;
}

function copyDir(src: string, dest: string): void {
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dest, entry.name);
    if (entry.isDirectory()) copyDir(s, d);
    else fs.copyFileSync(s, d);
  }
}

test("every page renders with the expected content", () => {
  const vm = freshGame();

  const advisor = vm.open("advisor");
  assert.match(advisor, /Companion offline/);
  assert.match(advisor, /Companion app not detected/);
  assert.match(advisor, /Choose your goal/);
  assert.match(advisor, /Analyze my build/);

  const character = vm.open("character");
  assert.match(character, /Ondrel Ashborn/);
  assert.match(character, /Dark Elf Dragonknight/);
  assert.match(character, /64 \/ 64 points/);
  assert.match(character, /Boon: The Thief/);
  assert.match(character, /Ghastly Eye Bowl/);
  assert.doesNotMatch(character, /Major Resolve/, "short buffs are not listed");

  const gear = vm.open("gear");
  assert.match(gear, /Pillar of Nirn\n5 \/ 5\nCOMPLETE/);
  assert.match(gear, /Kinras's Wrath\n3 \/ 5\nPARTIAL/);
  assert.match(gear, /Maelstrom Dual Daggers/);
  vm.hover("Maelstrom Dual Daggers");
  assert.equal(vm.eval("__log.tooltips[#__log.tooltips]"), "|H1:item:110:363:50|h|h");

  const skills = vm.open("skills");
  assert.match(skills, /Molten Whip/);
  assert.match(skills, /Standard of Might/);
  assert.match(skills, /Empty/);
  assert.match(skills, /Combustion 2/);
  vm.hover("Barbed Trap");
  assert.equal(vm.eval("__log.tooltips[#__log.tooltips]"), "1002");

  const champion = vm.open("champion");
  assert.match(champion, /1,850 Champion Points/);
  assert.match(champion, /Deadly Aim/);
  assert.match(champion, /Empty slot/, "missing Warfare star shows an empty slot");

  const advice = vm.open("advice");
  assert.match(advice, /No analysis yet/);

  // Switching pages hides the previous page content.
  assert.doesNotMatch(vm.open("champion"), /Maelstrom Dual Daggers/);
});

test("re-rendering pages is stable (controls are reused, not duplicated)", () => {
  const vm = freshGame();
  vm.open("gear");
  const count = () => Number(vm.eval("(function() local n = 0 for _ in pairs(__controls) do n = n + 1 end return n end)()"));
  vm.open("advisor");
  vm.click("Tank");
  vm.open("gear");
  const before = count();
  for (let i = 0; i < 5; i++) {
    vm.click("Refresh");
    vm.open("advisor");
    vm.click("Tank");
    vm.click("Healer");
    vm.open("gear");
  }
  assert.equal(count(), before, "control count must stay bounded");
});

test("slash commands and keybinding open the right pages", () => {
  const vm = freshGame();
  vm.run('SLASH_COMMANDS["/aiba"]("skills")');
  assert.match(vm.windowText(), /Action bars/);
  vm.run('SLASH_COMMANDS["/aiba"]("")');
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.hidden)"), "true", "toggle closes the window");
  vm.run("AIBuildAdvisor.UI.Toggle()");
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.hidden)"), "false");
  vm.run('SLASH_COMMANDS["/aiba"]("connect")');
  assert.equal(vm.eval("__log.urls[1]"), "http://localhost:47823/connect");
});

test("full flow: wizard -> SavedVariables -> companion -> in-game results", async () => {
  // 1. Player configures the wizard and submits.
  const vm = freshGame();
  vm.open("advisor");
  vm.click("Tank");
  vm.click("Infinite Archive");
  vm.click("Full rebuild");
  vm.click("Analyze my build");
  assert.match(vm.windowText(), /Send your build\?/);
  vm.click("Send build");
  vm.run("__runTimers()");
  assert.equal(vm.eval("__log.reloads"), "1");

  const request = vm.json<Record<string, any>>("AIBuildAdvisor.sv.request");
  assert.deepEqual(request.preferences, { goal: "tank", content: "archive", changeLevel: "full" });
  assert.equal(request.gear.length, 10);
  assert.equal(request.sets.length, 2);
  assert.equal(request.skillBars.front.length, 4);
  assert.equal(request.champion.slotted.length, 11);
  assert.ok(request.gear.every((g: Record<string, unknown>) => g.link === undefined && g.icon === undefined),
    "UI-only fields are not sent to the AI");

  // 2. The game writes SavedVariables on reload.
  const esoDir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-eso-"));
  try {
    const paths = esoPaths(esoDir);
    copyDir(ADDON_SOURCE, paths.addonDir);
    const sv = vm.json("AIBuildAdvisor_SV");
    fs.mkdirSync(path.dirname(paths.savedVariables), { recursive: true });
    fs.writeFileSync(paths.savedVariables, toLuaAssignment("AIBuildAdvisor_SV", sv));

    // 3. The companion analyzes it.
    let sentMessages: ChatMessage[] = [];
    const provider: AiProvider = {
      name: "OpenRouter",
      model: "test/model",
      complete: async (messages) => {
        sentMessages = messages;
        return "```json\n" + JSON.stringify({
          summary: "Solid base, but you are built for damage, not tanking.",
          archetype: "Dragonknight \"Tank\" (currently DPS)",
          suggestions: [
            { category: "champion", priority: "medium", title: "Swap Warfare stars", current: "Deadly Aim", recommended: "Bulwark", reason: "Mitigation." },
            { category: "sets", priority: "high", title: "Replace Kinras's Wrath", current: "Kinras's Wrath", recommended: "Pearlescent Ward", reason: "Group survivability.\nCore tank set." },
            { category: "gear", priority: "low", title: "Use heavy armor – Ébène", recommended: "Heavy armor with Sturdy", reason: "Resistances." },
          ],
          warnings: ["Patch notes may have changed Pearlescent Ward."],
        }) + "\n```";
      },
    };
    writeStatus(paths, { connected: true, companionRunning: true, provider: "OpenRouter", model: "test/model", connectUrl: "http://localhost:47823/connect" });
    const result = await processLatestRequest(paths, provider);
    assert.equal(result.outcome, "done");
    const userMessage = sentMessages[1]?.content ?? "";
    assert.match(userMessage, /Goal: TANK/);
    assert.match(userMessage, /Content: archive/);
    assert.match(userMessage, /FULL REBUILD/);
    assert.match(userMessage, /Pillar of Nirn/);

    // 4. Player reloads: the addon reads Status.lua/Response.lua and opens the results.
    const vm2 = new EsoVm();
    vm2.runFile(paths.savedVariables);
    vm2.loadAddon(paths.addonDir);
    vm2.start();
    let text = vm2.windowText();
    assert.equal(vm2.eval("tostring(__controls.AIBA_Window.hidden)"), "false", "results open automatically");
    assert.match(text, /Connected - OpenRouter/);
    assert.match(text, /Dragonknight "Tank" \(currently DPS\)/);
    assert.match(text, /Things to double-check/);
    assert.match(text, /0 of 3 suggestions applied/);
    assert.match(text, /Use heavy armor – Ébène/);
    assert.match(text, /Group survivability\.\nCore tank set\./);
    // High priority first.
    assert.ok(text.indexOf("Replace Kinras's Wrath") < text.indexOf("Swap Warfare stars"));
    assert.ok(text.indexOf("Swap Warfare stars") < text.indexOf("Use heavy armor"));

    // Category filter chips.
    vm2.click("Sets  1");
    text = vm2.windowText();
    assert.match(text, /Replace Kinras's Wrath/);
    assert.doesNotMatch(text, /Swap Warfare stars/);
    vm2.click("All  3");
    assert.match(vm2.windowText(), /Swap Warfare stars/);

    // Applied checklist + hide applied.
    vm2.run('__clickTexture("/esoui/art/cadwell/checkboxicon_unchecked.dds")');
    assert.match(vm2.windowText(), /1 of 3 suggestions applied/);
    vm2.click("Hide applied");
    text = vm2.windowText();
    assert.equal((text.match(/SUGGESTION \d/g) ?? []).length, 2);

    // Results were marked as seen -> no auto-open on next login.
    assert.equal(vm2.eval("AIBuildAdvisor.sv.lastSeenResponseId"), request.id);
  } finally {
    fs.rmSync(esoDir, { recursive: true, force: true });
  }
});

test("error responses are shown with recovery actions", () => {
  const vm = new EsoVm();
  vm.run(`
    AIBuildAdvisor_SV = { Default = { ["@Tester"] = { ["$AccountWide"] = { request = { id = "r1", createdAt = 1 } } } } }
  `);
  vm.loadAddon();
  vm.run('AIBuildAdvisor_Response = { requestId = "r1", state = "error", error = "HTTP 401: invalid key" }');
  vm.start();
  const text = vm.open("advice");
  assert.match(text, /The analysis failed/);
  assert.match(text, /HTTP 401: invalid key/);
  assert.match(text, /Check for results/);
});
