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

test("the addon uses a raised registered top-level window", () => {
  const vm = freshGame();
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.registeredTopLevel)"), "true");
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.canSceneHide)"), "false");
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.drawTier == DT_HIGH)"), "true");
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.drawLayer == DL_OVERLAY)"), "true");
  vm.open("advisor");
  vm.click("Tank");
  assert.equal(vm.eval("AIBuildAdvisor.sv.preferences.goal"), "tank");
  vm.click("Analyze my build");
  assert.match(vm.windowText(), /Send your build\?/);
  assert.equal(vm.eval("tostring(AIBuildAdvisor.UI.modal.aibaHit.mouseEnabled)"), "true", "the dialog blocks clicks behind it");
  assert.equal(vm.eval("tostring(__controls.AIBA_Modal.ctype == CT_TOPLEVELCONTROL and __controls.AIBA_Modal.drawLayer == DL_OVERLAY)"), "true",
    "the dialog is its own raised window, drawn above the main one");
  vm.run("AIBuildAdvisor.UI.Close()");
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.hidden)"), "true");
  vm.open("advisor");
  assert.doesNotMatch(vm.windowText(), /Send your build\?/, "reopening dismisses a stale confirmation");
  assert.equal(vm.eval("tostring(AIBuildAdvisor.UI.modal.hidden)"), "true", "the hidden dialog never takes the mouse");
  vm.open("character");
  assert.match(vm.windowText(), /Ondrel Ashborn/, "opening a page while visible refreshes it");
});

test("mouse handlers live on invisible hit areas, never on backdrops", () => {
  const vm = freshGame();
  for (const page of ["advisor", "character", "gear", "skills", "champion", "advice", "compare", "builds", "versus", "library"]) {
    vm.open(page);
  }
  const offenders = String(vm.eval(`(function()
    local bad = {}
    for name, c in pairs(__controls) do
      local mouse = c.handlers.OnMouseUp or c.handlers.OnMouseEnter or c.handlers.OnMouseDown
      local fill = c.anchors[1] and c.anchors[1][1] == "fill"
      if mouse and c.ctype ~= CT_TOPLEVELCONTROL and not (c.ctype == CT_CONTROL and fill and c.mouseEnabled) then
        bad[#bad + 1] = name
      end
    end
    table.sort(bad)
    return table.concat(bad, ",")
  end)()`));
  assert.equal(offenders, "");
  vm.open("advisor");
  vm.click("Character");
  assert.match(vm.windowText(), /Ondrel Ashborn/, "sidebar navigation goes through the hit area");
});

test("/aiba mouse reports the control under the cursor", () => {
  const vm = freshGame();
  vm.open("advisor");
  vm.run('SLASH_COMMANDS["/aiba"]("mouse")');
  vm.run("__mouseOver = __controls.AIBA_WindowClose");
  vm.run("__runUpdates()");
  vm.run("__runUpdates()");
  const chat = () => String(vm.eval('table.concat(__log.chat, "\\n")'));
  assert.match(chat(), /Mouse diagnostic started/);
  assert.match(chat(), /Mouse over: AIBA_WindowClose < AIBA_Panel\d+ < AIBA_Window {2}\[click handler: yes\]/);
  assert.equal((chat().match(/Mouse over: AIBA_WindowClose/g) ?? []).length, 1, "only changes are printed");
  vm.run('SLASH_COMMANDS["/aiba"]("mouse")');
  assert.match(chat(), /Mouse diagnostic stopped/);
  assert.equal(vm.eval("tostring(next(EVENT_MANAGER.updates))"), "nil");
});

test("full flow: wizard -> SavedVariables -> companion -> in-game results", async () => {
  // 1. Player configures the wizard and submits.
  const vm = freshGame();
  vm.open("advisor");
  vm.click("Tank");
  vm.click("Infinite Archive");
  vm.click("Full rebuild");
  vm.click("Skills & passives");
  vm.click("Analyze my build");
  assert.match(vm.windowText(), /Send your build\?/);
  vm.click("Send build");
  vm.run("__runTimers()");
  assert.equal(vm.eval("__log.reloads"), "1");

  const request = vm.json<Record<string, any>>("AIBuildAdvisor.sv.request");
  assert.deepEqual(request.preferences, { goal: "tank", content: "archive", changeLevel: "full", focus: "skills" });
  assert.equal(request.gear.length, 11);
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
            { category: "champion", priority: "medium", title: "Swap Warfare stars", current: "Deadly Aim", recommended: "Bulwark", reason: "Mitigation.",
              impact: "~2% less damage, far more mitigation", gains: [{ stat: "weaponDamage", change: -120 }, { stat: "physResistance", change: 1500 }, { stat: "bogus", change: 9 }] },
            { category: "sets", priority: "high", title: "Replace Kinras's Wrath", current: "Kinras's Wrath", recommended: "Pearlescent Ward", reason: "Group survivability.\nCore tank set." },
            { category: "gear", priority: "low", title: "Use heavy armor – Ébène", recommended: "Heavy armor with Sturdy", reason: "Resistances." },
          ],
          warnings: ["Patch notes may have changed Pearlescent Ward."],
          statChanges: [
            { stat: "maxHealth", expected: 20000, note: "Heavy armor adds health." },
            { stat: "weaponDamage", expected: 100 },
            { stat: "bogus", expected: 5 },
          ],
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
    assert.match(userMessage, /SKILLS ONLY/);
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
    // Per-suggestion estimated gain.
    assert.match(text, /EXPECTED GAIN\n~2% less damage, far more mitigation\n-120 Weapon damage, {2}\+1,500 Physical resist {2}\(estimate\)/);
    assert.doesNotMatch(text, /bogus/i);
    assert.equal((text.match(/EXPECTED GAIN/g) ?? []).length, 1, "suggestions without an estimate show no gain row");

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

    // Compare tab: stats before/after and current -> recommended.
    const compare = vm2.open("compare");
    assert.match(compare, /STATS: BEFORE AND AFTER/);
    assert.match(compare, /Max health/);
    assert.match(compare, /\+12,877 {2}\(\+180\.8%\)/);
    assert.match(compare, /-35,023 {2}\(-99\.7%\)/);
    assert.doesNotMatch(compare, /bogus/i);
    assert.doesNotMatch(compare, /Max magicka/, "stats without an estimate are not listed");
    assert.match(compare, /1 of 3 suggestions applied/);
    assert.match(compare, /Replace Kinras's Wrath[\s\S]*Kinras's Wrath[\s\S]*Pearlescent Ward/);
    assert.match(compare, /APPLIED/);
    assert.match(compare, /TO DO/);
    vm2.hover("Max health");
    assert.equal(vm2.eval("__log.tooltips[#__log.tooltips]"), "Heavy armor adds health.");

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

test("the request carries the extra build data and the client language", () => {
  const vm = new EsoVm();
  vm.run('__language = "de"');
  vm.loadAddon(undefined, "de");
  vm.start();
  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  const request = vm.json<Record<string, any>>("AIBuildAdvisor.sv.request");

  assert.equal(request.language, "de");
  assert.deepEqual(request.armorWeights, { light: 0, medium: 3, heavy: 4 });
  assert.deepEqual(request.consumables, {
    mundus: "Boon: The Thief",
    food: "Ghastly Eye Bowl",
    potion: "Crown Tri-Restoration Potion",
  });
  assert.deepEqual(request.companion, { active: true, name: "Bastian Hallix" });
  const kinds = Object.fromEntries(request.buffs.map((b: any) => [b.name, b.kind]));
  assert.deepEqual(kinds, { "Boon: The Thief": "mundus", "Ghastly Eye Bowl": "food", "Major Resolve": undefined });
  assert.equal(request.gear.find((g: any) => g.slot === "poison")?.name, "Lethal Poison");
  assert.equal(request.gear.find((g: any) => g.slot === "ring1")?.mythic, true);
  assert.equal(request.gear.find((g: any) => g.slot === "head")?.mythic, undefined);
});

test("strings fall back to English when a language has no translation", () => {
  const vm = new EsoVm();
  vm.run('__language = "fr"');
  vm.loadAddon(undefined, "fr");
  vm.start();
  assert.match(vm.eval('AIBuildAdvisor.L("LAUNCHER_SHOWN")') ?? "", /Launcher button shown/);
  vm.run('AIBuildAdvisor.Strings.fr.LAUNCHER_SHOWN = "Bouton affiché."');
  assert.equal(vm.eval('AIBuildAdvisor.L("LAUNCHER_SHOWN")'), "Bouton affiché.");
  assert.equal(vm.eval('AIBuildAdvisor.L("UNKNOWN_KEY")'), "UNKNOWN_KEY");
  assert.equal(vm.eval('AIBuildAdvisor.L("CONNECT_URL", "http://x")'), "Open this URL in your browser to connect: http://x");
});

test("the header toggle shows or hides the launcher icon", () => {
  const vm = freshGame();
  const hidden = () => vm.eval("tostring(AIBuildAdvisor.sv.launcher.shown)");
  assert.equal(hidden(), "true");
  vm.open("advisor");
  assert.match(vm.windowText(), /Icon: shown/);
  vm.click("Icon: shown");
  assert.equal(hidden(), "false");
  assert.match(vm.windowText(), /Icon: hidden/);
  assert.match(vm.windowText(), /Launcher button hidden\./);
  vm.click("Icon: hidden");
  assert.equal(hidden(), "true");
  assert.match(vm.windowText(), /Icon: shown/);
});

test("gamepad mode shows a notice instead of the keyboard UI", () => {
  const vm = freshGame();
  vm.run("__gamepad = true");
  vm.run('SLASH_COMMANDS["/aiba"]("")');
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.hidden)"), "true");
  assert.match(vm.eval("__log.chat[#__log.chat]") ?? "", /not available in gamepad mode/);
  vm.run("__gamepad = false");
  vm.run('SLASH_COMMANDS["/aiba"]("")');
  assert.equal(vm.eval("tostring(__controls.AIBA_Window.hidden)"), "false");
});

function gameWithLam(setup = ""): EsoVm {
  const vm = new EsoVm();
  vm.run("__installLam()");
  vm.loadAddon();
  if (setup) vm.run(setup);
  vm.start();
  return vm;
}

test("settings panel registers with LibAddonMenu and applies window settings", () => {
  const vm = gameWithLam();
  assert.equal(vm.eval("tostring(AIBuildAdvisor.Settings.panel ~= nil)"), "true");
  const names = vm.json<string[]>("(function() local n = {} for _, o in ipairs(__log.lam.options.AIBuildAdvisorSettings) do if o.type ~= 'header' then n[#n + 1] = o.name end end return n end)()");
  assert.deepEqual(names, ["Window scale (%)", "Window opacity (%)", "Launcher button scale (%)", "Show launcher button",
    "Default goal", "Open results automatically", "AI model", "Font size", "High contrast theme"]);

  vm.run("AIBuildAdvisor.Settings.Set('windowScale', 90); AIBuildAdvisor.Settings.Set('windowOpacity', 80); AIBuildAdvisor.Settings.Set('launcherScale', 500)");
  assert.equal(vm.eval("__controls.AIBA_Window.scale"), "0.9");
  assert.equal(vm.eval("__controls.AIBA_Window.alpha"), "0.8");
  assert.equal(Number(vm.eval("__controls.AIBA_Launcher.scale")), 2, "values are clamped");

  vm.run("AIBuildAdvisor.Settings.SetDefaultGoal('tank')");
  assert.equal(vm.eval("AIBuildAdvisor.sv.preferences.goal"), "tank");

  vm.run('SLASH_COMMANDS["/aiba"]("settings")');
  assert.equal(vm.eval("__log.lam.opened[1]"), "AIBuildAdvisorSettings");
});

test("without LibAddonMenu /aiba settings explains how to get the panel", () => {
  const vm = freshGame();
  vm.run('SLASH_COMMANDS["/aiba"]("settings")');
  assert.match(vm.eval("__log.chat[#__log.chat]") ?? "", /LibAddonMenu-2\.0/);
});

test("results do not open automatically when the setting is off", async () => {
  const vm = new EsoVm();
  vm.run(`
    AIBuildAdvisor_SV = { Default = { ["@Tester"] = { ["$AccountWide"] = { request = { id = "r1", createdAt = 1 }, settings = { autoOpenResults = false } } } } }
  `);
  vm.loadAddon();
  vm.run('AIBuildAdvisor_Response = { requestId = "r1", state = "done", summary = "ok", suggestions = {}, provider = "P", model = "m" }');
  vm.start();
  assert.equal(vm.eval("tostring(__controls.AIBA_Window == nil or __controls.AIBA_Window.hidden)"), "true");
  assert.equal(vm.eval("tostring(AIBuildAdvisor.HasUnseenResults())"), "true", "the badge still shows new results");
});

test("accessibility: font scale and high contrast update the theme in place", () => {
  const vm = freshGame();
  const base = Number(vm.eval("AIBuildAdvisor.Theme.BASE_COLORS.border[2]"));
  vm.run("AIBuildAdvisor.Theme.ApplyAppearance(130, true)");
  assert.match(vm.eval("AIBuildAdvisor.Theme.FONTS.body") ?? "", /\|(\d+)/);
  const bigger = Number(vm.eval("AIBuildAdvisor.Theme.FONTS.body:match('|(%d+)')"));
  vm.run("AIBuildAdvisor.Theme.ApplyAppearance(100, false)");
  const normal = Number(vm.eval("AIBuildAdvisor.Theme.FONTS.body:match('|(%d+)')"));
  assert.ok(bigger > normal, "130% font is larger");
  assert.equal(Number(vm.eval("AIBuildAdvisor.Theme.COLORS.border[2]")), base, "back to the base palette");

  vm.run("AIBuildAdvisor.Theme.ApplyAppearance(100, true)");
  assert.equal(Number(vm.eval("AIBuildAdvisor.Theme.COLORS.border[2]")), 1);
  assert.equal(vm.eval("AIBuildAdvisor.Theme.HEX.text"), "FFFFFF");
});

test("companion help card explains how to recover and Retry reloads the UI", () => {
  const vm = freshGame();
  let text = vm.open("advisor");
  assert.match(text, /Companion app not detected/);
  assert.match(text, /aiba watch/);
  assert.match(text, /aiba install-addon/);
  assert.match(text, /Retry/);
  vm.click("Retry");
  vm.run("__runTimers()");
  assert.equal(vm.eval("__log.reloads"), "1");

  text = vm.open("advice");
  assert.match(text, /No analysis yet/);
  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  text = vm.open("advice");
  assert.match(text, /Companion app not detected/, "waiting without a companion shows the help card");

  const stopped = new EsoVm();
  stopped.loadAddon();
  stopped.run('AIBuildAdvisor_Status = { connected = true, companionRunning = false, provider = "OpenRouter", model = "m", updatedAt = 1766400000 - 7500 }');
  stopped.start();
  text = stopped.open("advisor");
  assert.match(text, /The companion reported that it was stopped/);
  assert.match(text, /Last companion update: 2 h ago/);
  assert.match(text, /Retry/);
});

test("the advice footer shows token usage and cost when reported", () => {
  const vm = new EsoVm();
  vm.run(`
    AIBuildAdvisor_SV = { Default = { ["@Tester"] = { ["$AccountWide"] = { request = { id = "r1", createdAt = 1 } } } } }
  `);
  vm.loadAddon();
  vm.run('AIBuildAdvisor_Response = { requestId = "r1", state = "done", summary = "ok", suggestions = {}, provider = "P", model = "m", usage = { promptTokens = 1200, completionTokens = 300, costUsd = 0.0123 } }');
  vm.start();
  assert.match(vm.open("advice"), /Tokens: 1200 in \/ 300 out {2}-? {2}cost about \$0\.0123/);
  vm.run("AIBuildAdvisor_Response.usage = nil");
  assert.doesNotMatch(vm.open("advice"), /Tokens:/);
});

test("FormatAge produces readable ages", () => {
  const vm = freshGame();
  const ages = vm.json<string[]>("{ AIBuildAdvisor.FormatAge(5), AIBuildAdvisor.FormatAge(300), AIBuildAdvisor.FormatAge(7200), AIBuildAdvisor.FormatAge(200000) }");
  assert.deepEqual(ages, ["just now", "5 min ago", "2 h ago", "2 d ago"]);
});

test("class lines of another class are flagged as subclass lines", () => {
  const vm = freshGame();
  vm.run("AIBuildAdvisor.SubmitAnalysis()");
  const lines = vm.json<Array<Record<string, any>>>("AIBuildAdvisor.sv.request.skillLines");
  const byName = Object.fromEntries(lines.map((l) => [l.name, l.subclass]));
  assert.equal(byName["Ardent Flame"], false);
  assert.equal(byName["Herald of the Tome"], true);
  assert.equal(byName["Dual Wield"], undefined, "weapon lines are never flagged");
});
