import { test } from "node:test";
import assert from "node:assert/strict";
import { EsoVm } from "./esoVm.js";

function freshGame(): EsoVm {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  return vm;
}

/** Picks up `quantity` of a reagent at a map position, like the game's loot event. */
function harvest(vm: EsoVm, itemId: number, x: number, y: number, mapId = 1, mapName = "Summerset^n", quantity = 1): void {
  vm.run(`__map = { id = ${mapId}, name = ${JSON.stringify(mapName)}, x = ${x}, y = ${y} }
__fire(EVENT_LOOT_RECEIVED, "Ondrel", "|H0:item:${itemId}:0:0|h|h", ${quantity}, 0, 0, true, false, "", ${itemId}, false)`);
}

test("the Reagents tab explains itself before anything is recorded", () => {
  const vm = freshGame();
  const text = vm.open("reagents");
  assert.match(text, /Nothing recorded yet/);
  assert.match(text, /Reset recorded data/);
});

test("pickups are recorded per zone and spot, and ranked by share", () => {
  const vm = freshGame();
  // Summerset: 6 Columbine and 2 Lady's Smock. Auridon: 1 Columbine only.
  for (let i = 0; i < 6; i++) harvest(vm, 30157, 0.421, 0.173);
  for (let i = 0; i < 2; i++) harvest(vm, 30160, 0.5, 0.5);
  harvest(vm, 30157, 0.3, 0.3, 2, "Auridon^n");

  assert.equal(vm.eval("AIBuildAdvisor.Harvest.Total()"), "9");
  assert.deepEqual(vm.json("AIBuildAdvisor.Harvest.Items()"), [
    { id: 30157, name: "Columbine", count: 7, zones: 2 },
    { id: 30160, name: "Lady's Smock", count: 2, zones: 1 },
  ]);

  const zones = vm.json<Array<Record<string, unknown>>>("AIBuildAdvisor.Harvest.Zones(30157)");
  assert.equal(zones[0]!.name, "Summerset");
  assert.equal(zones[0]!.share, 0.75);
  assert.equal(zones[0]!.reliable, true);
  assert.equal(zones[1]!.name, "Auridon");
  assert.equal(zones[1]!.reliable, false, "1 plant is too few to rank (no fake 100%)");

  const spots = vm.json<Array<Record<string, number>>>("AIBuildAdvisor.Harvest.Spots(1, 30157)");
  assert.equal(spots.length, 1);
  assert.equal(spots[0]!.count, 6);
  assert.equal(spots[0]!.share, 1);
  assert.equal(spots[0]!.x, 0.425);
});

test("only your own reagent pickups count", () => {
  const vm = freshGame();
  vm.run(`__fire(EVENT_LOOT_RECEIVED, "Other", "|H0:item:30157:0:0|h|h", 1, 0, 0, false, false, "", 30157, false)`);
  vm.run(`__fire(EVENT_LOOT_RECEIVED, "Ondrel", "|H0:item:30157:0:0|h|h", 1, 0, 0, true, true, "", 30157, false)`);
  vm.run(`__fire(EVENT_LOOT_RECEIVED, "Ondrel", "|H0:item:110:0:0|h|h", 1, 0, 0, true, false, "", 110, false)`);
  assert.equal(vm.eval("AIBuildAdvisor.Harvest.Total()"), "0");
});

test("a missing map position still counts the zone, and the spots per zone are capped", () => {
  const vm = freshGame();
  harvest(vm, 30157, 0, 0);
  assert.equal(vm.eval("AIBuildAdvisor.Harvest.Total()"), "1");
  assert.equal(vm.eval("#AIBuildAdvisor.Harvest.Spots(1, 30157)"), "0");

  vm.run("AIBuildAdvisor.Harvest.MAX_CELLS = 3");
  for (let i = 1; i <= 6; i++) harvest(vm, 30157, i / 10, 0.5);
  assert.equal(vm.eval("#AIBuildAdvisor.Harvest.Spots(1, 30157)"), "3");
  assert.equal(vm.eval("AIBuildAdvisor.Harvest.Total()"), "7", "capped spots are still counted in the zone");
});

test("the page lists best zones and hot spots, and reset asks first", () => {
  const vm = freshGame();
  for (let i = 0; i < 5; i++) harvest(vm, 30157, 0.421, 0.173);
  harvest(vm, 30160, 0.6, 0.6);

  const page = vm.open("reagents");
  assert.match(page, /Columbine/);
  assert.match(page, /BEST ZONES/i);
  assert.match(page, /Summerset/);
  assert.match(page, /83%/);
  assert.match(page, /HOT SPOTS IN SUMMERSET/i);
  assert.match(page, /x 42\s+y 17/);

  // Choosing another reagent from the drop-down.
  vm.click("Columbine  -  5 picked in 1 zone(s)");
  vm.click("Lady's Smock  -  1 picked in 1 zone(s)");
  assert.match(vm.windowText(), /17%/);

  vm.click("Reset recorded data");
  assert.match(vm.windowText(), /Reset recorded data\?/);
  assert.equal(vm.eval("AIBuildAdvisor.Harvest.Total()"), "6", "nothing is deleted before confirming");
  vm.click("Reset");
  assert.equal(vm.eval("AIBuildAdvisor.Harvest.Total()"), "0");
  assert.match(vm.windowText(), /Nothing recorded yet/);
});

test("the world map layer shows pins of the chosen reagent for the current map", () => {
  const vm = freshGame();
  assert.equal(vm.eval("__log.pins.types[1]"), "AIBA_REAGENT");
  assert.equal(vm.eval("tostring(__log.pins.enabled)"), "true");

  for (let i = 0; i < 3; i++) harvest(vm, 30157, 0.421, 0.173);
  harvest(vm, 30157, 0.8, 0.2);
  assert.ok(Number(vm.eval("__log.pins.refreshes")) >= 4, "pins refresh after each pickup");

  const created = vm.json<Array<Record<string, unknown>>>(`(function()
    local out = {}
    __log.pins.add({ CreatePin = function(_, pinType, tag, x, y) out[#out + 1] = { pinType = pinType, count = tag.count, x = x, y = y } end })
    return out
  end)()`);
  assert.equal(created.length, 2);
  assert.equal(created[0]!.count, 3);
  assert.equal(created[0]!.pinType, 9000);

  vm.run("AIBuildAdvisor.Harvest.SetPins(false)");
  const none = vm.eval(`(function()
    local out = {}
    __log.pins.add({ CreatePin = function() out[#out + 1] = 1 end })
    return #out
  end)()`);
  assert.equal(none, "0");
});

test("Where to go ranks the best spots over all zones and opens the map on click", () => {
  const vm = freshGame();
  for (let i = 0; i < 4; i++) harvest(vm, 30157, 0.421, 0.173, 1, "Summerset^n");
  harvest(vm, 30160, 0.6, 0.6, 1, "Summerset^n");
  for (let i = 0; i < 6; i++) harvest(vm, 30157, 0.81, 0.32, 2, "Auridon^n");

  const top = vm.json<Array<Record<string, unknown>>>("AIBuildAdvisor.Harvest.TopSpots(30157, 5)");
  assert.equal(top.length, 2);
  assert.equal(top[0]!.zone, "Auridon");
  assert.equal(top[0]!.count, 6);
  assert.equal(top[0]!.share, 1);
  assert.equal(top[1]!.zone, "Summerset");
  assert.equal(top[1]!.share, 0.8);

  const page = vm.open("reagents");
  assert.match(page, /WHERE TO GO/i);
  assert.match(page, /Auridon\s+x 81\s+y 32\s+100% of plants here\s+\(6 picked\)/);

  vm.click("Auridon   x 81  y 32");
  assert.equal(vm.eval("__log.map.id"), "2");
  assert.equal(vm.eval("__log.map.ping.x"), "0.815");
  assert.equal(vm.eval("tostring(AIBuildAdvisor.UI.IsOpen())"), "false", "our window closes so the map is visible");
});

test("recorded harvests survive in the saved variables", () => {
  const vm = freshGame();
  harvest(vm, 30157, 0.421, 0.173);
  assert.equal(vm.eval("AIBuildAdvisor_SV.Default['@Tester']['$AccountWide'].harvest.zones[1].total"), "1");
});
