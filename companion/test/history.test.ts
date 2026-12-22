import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { diffBuilds, formatBuildMarkdown, formatHistory, listCharacters, readHistory, recordHistory, snapshotBuild } from "../src/history.js";
import { loadConfig, esoPaths } from "../src/config.js";
import { processLatestRequest } from "../src/analyzer.js";
import type { AddonResponse, BuildRequest } from "../src/bridge.js";
import type { AiProvider } from "../src/ai/client.js";

const request = (id: string, createdAt: number, sets: string[], front: string[]): BuildRequest => ({
  id,
  createdAt,
  preferences: { goal: "dps", content: "trial" },
  character: { name: "Ondrel Ashborn", class: "Dragonknight", level: 50, championPoints: 300 },
  sets: sets.map((name) => ({ name, equipped: 5, max: 5 })),
  gear: [{ slot: "head", name: "Helm", trait: "Divines", enchant: "Prismatic" }],
  skillBars: { front: front.map((name) => ({ name })), back: [{ name: "Barbed Trap" }] },
  champion: { slotted: [{ name: "Deadly Aim", discipline: "warfare", points: 10 }] },
});

const response = (id: string): AddonResponse => ({
  requestId: id,
  state: "done",
  generatedAt: 1,
  archetype: "Stamina DK",
  summary: "ok",
  suggestions: [{ category: "sets", priority: "high", title: "Swap", recommended: "Pearlescent Ward", reason: "r" }],
  warnings: [],
});

test("snapshots, history files and diffs", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-history-"));
  try {
    const first = request("r1", 100, ["Kinras's Wrath"], ["Molten Whip"]);
    const second = request("r2", 200, ["Pearlescent Ward"], ["Molten Whip", "Cinder Storm"]);
    assert.deepEqual(snapshotBuild(first).gear, ["head: Helm (Divines, Prismatic)"]);

    recordHistory(second, response("r2"), dir);
    recordHistory(first, response("r1"), dir);
    recordHistory(first, response("r1"), dir);
    const entries = readHistory("Ondrel Ashborn", dir);
    assert.deepEqual(entries.map((e) => e.requestId), ["r1", "r2"], "sorted by time, no duplicates");
    assert.equal(entries[0]?.character.class, "Dragonknight");
    assert.deepEqual(listCharacters(dir), ["Ondrel_Ashborn"]);

    const diff = diffBuilds(entries[0]!.build, entries[1]!.build);
    assert.deepEqual(diff.added.sets, ["Pearlescent Ward"]);
    assert.deepEqual(diff.removed.sets, ["Kinras's Wrath"]);
    assert.deepEqual(diff.added.frontBar, ["Cinder Storm"]);
    assert.equal(diff.added.champion, undefined);

    const text = formatHistory(entries);
    assert.match(text, /#2 .*Stamina DK.*\[dps\/trial\]/);
    assert.match(text, /\+ \[sets\] Pearlescent Ward/);
    assert.match(text, /- \[sets\] Kinras's Wrath/);
    assert.match(formatHistory([]), /No analyses/);

    const md = formatBuildMarkdown(entries[1]!);
    assert.match(md, /^# Ondrel Ashborn - Stamina DK/);
    assert.match(md, /## Sets\n- Pearlescent Ward/);
    assert.match(md, /## Front bar\n- Molten Whip\n- Cinder Storm/);
    assert.match(md, /\*\*Swap\*\* \[sets, high\]: Pearlescent Ward/);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("history keeps only the newest 50 entries and survives a corrupt file", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-history-"));
  try {
    for (let i = 0; i < 55; i++) recordHistory(request(`r${i}`, i, ["A"], ["B"]), response(`r${i}`), dir);
    const entries = readHistory("Ondrel Ashborn", dir);
    assert.equal(entries.length, 50);
    assert.equal(entries[0]?.requestId, "r5");
    fs.writeFileSync(path.join(dir, "Ondrel_Ashborn.json"), "{not json");
    assert.deepEqual(readHistory("Ondrel Ashborn", dir), []);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("onAnalysis runs for full analyses only and a failing hook does not break the result", async () => {
  const esoDir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-eso-"));
  try {
    const paths = esoPaths(esoDir);
    fs.mkdirSync(path.dirname(paths.savedVariables), { recursive: true });
    fs.mkdirSync(path.dirname(paths.responseFile), { recursive: true });
    const sv = (extra = "") =>
      fs.writeFileSync(
        paths.savedVariables,
        `AIBuildAdvisor_SV = { Default = { ["@T"] = { ["$AccountWide"] = { request = { id = "r${extra ? 2 : 1}", createdAt = ${extra ? 2 : 1}, ${extra} character = { name = "X" } } } } } }`,
      );
    const provider: AiProvider = {
      name: "T",
      model: "m",
      complete: async (messages) =>
        messages[0]!.content.includes("follow-up")
          ? "Because."
          : JSON.stringify({ summary: "s", suggestions: [{ category: "sets", priority: "low", title: "t", recommended: "r", reason: "y" }], warnings: [] }),
    };
    const seen: string[] = [];
    const logs: string[] = [];
    sv();
    const first = await processLatestRequest(paths, provider, {
      log: (m) => logs.push(m),
      onAnalysis: (r) => {
        seen.push(r.id);
        throw new Error("disk full");
      },
    });
    assert.equal(first.outcome, "done");
    assert.ok(logs.some((l) => /Could not record history: disk full/.test(l)));

    sv('followUp = { kind = "why", index = 1 },');
    await processLatestRequest(paths, provider, { onAnalysis: (r) => seen.push(r.id) });
    assert.deepEqual(seen, ["r1"], "follow-ups are not recorded");
  } finally {
    fs.rmSync(esoDir, { recursive: true, force: true });
  }
});

test("an explicit ESO folder is the only one served", () => {
  const config = loadConfig({ esoDir: "C:\\Games\\ESO\\pts" });
  assert.deepEqual(config.esoDirs, ["C:\\Games\\ESO\\pts"]);
  assert.equal(config.esoDir, "C:\\Games\\ESO\\pts");
});
