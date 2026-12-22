import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { EsoVm, ADDON_SOURCE } from "./esoVm.js";
import { esoPaths } from "../src/config.js";
import { toLuaAssignment } from "../src/luaTable.js";
import { readResponse, writeStatus } from "../src/bridge.js";
import { processLatestRequest, sanitizeModel } from "../src/analyzer.js";
import type { AiProvider } from "../src/ai/client.js";
import type { ChatMessage } from "../src/ai/prompt.js";

function copyDir(src: string, dest: string): void {
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dest, entry.name);
    if (entry.isDirectory()) copyDir(s, d);
    else fs.copyFileSync(s, d);
  }
}

const analysis = JSON.stringify({
  summary: "Fine base.",
  archetype: "DK",
  suggestions: [
    { category: "sets", priority: "high", title: "Replace Kinras's Wrath", current: "Kinras's Wrath", recommended: "Pearlescent Ward", reason: "Survivability." },
    { category: "champion", priority: "low", title: "Swap Warfare stars", recommended: "Bulwark", reason: "Mitigation." },
  ],
  warnings: [],
});

test("follow-up questions and the model override work end to end", async () => {
  const esoDir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-eso-"));
  try {
    const paths = esoPaths(esoDir);
    copyDir(ADDON_SOURCE, paths.addonDir);
    fs.mkdirSync(path.dirname(paths.savedVariables), { recursive: true });
    const saveSv = (vm: EsoVm) =>
      fs.writeFileSync(paths.savedVariables, toLuaAssignment("AIBuildAdvisor_SV", vm.json("AIBuildAdvisor_SV")));
    writeStatus(paths, { connected: true, companionRunning: true, provider: "Test", model: "m", connectUrl: "http://localhost:47823/connect" });

    // Full analysis with a model chosen in the addon.
    const vm1 = new EsoVm();
    vm1.loadAddon();
    vm1.start();
    vm1.run('AIBuildAdvisor.sv.settings.model = "my/model"');
    vm1.open("advisor");
    vm1.click("Analyze my build");
    vm1.click("Send build");
    vm1.run("__runTimers()");
    assert.equal(vm1.eval("AIBuildAdvisor.sv.request.model"), "my/model");
    saveSv(vm1);

    const seenModels: string[] = [];
    const calls: ChatMessage[][] = [];
    const source = (request: { model?: string }) => {
      seenModels.push(sanitizeModel(request.model) ?? "default");
      const provider: AiProvider = {
        name: "Test",
        model: "m",
        complete: async (messages) => {
          calls.push(messages);
          return calls.length === 1
            ? analysis
            : { content: "Because it adds mitigation.", usage: { promptTokens: 10, completionTokens: 5, costUsd: 0.01 } };
        },
      };
      return provider;
    };
    assert.equal((await processLatestRequest(paths, source)).outcome, "done");
    assert.deepEqual(seenModels, ["my/model"]);

    // The player marks suggestion 1 as applied, then asks "Why?" about it.
    const vm2 = new EsoVm();
    vm2.runFile(paths.savedVariables);
    vm2.loadAddon(paths.addonDir);
    vm2.start();
    assert.match(vm2.windowText(), /Why\?/);
    vm2.run('__clickTexture("/esoui/art/cadwell/checkboxicon_unchecked.dds")');
    assert.match(vm2.windowText(), /1 of 2 suggestions applied/);
    vm2.click("Sets  1");
    vm2.click("Why?");
    vm2.run("__runTimers()");
    assert.equal(vm2.eval("AIBuildAdvisor.sv.request.followUp.kind"), "why");
    assert.equal(vm2.eval("AIBuildAdvisor.sv.request.followUp.index"), "1");
    saveSv(vm2);

    const result = await processLatestRequest(paths, source);
    assert.equal(result.outcome, "done");
    const question = calls[1]?.[1]?.content ?? "";
    assert.match(question, /Kinras's Wrath/);
    assert.match(question, /Explain why/);
    assert.doesNotMatch(question, /"model"/);
    const stored = readResponse(paths)!;
    assert.equal(stored.suggestions?.length, 2, "the analysis is kept");
    assert.equal(stored.followUps?.[0]?.text, "Because it adds mitigation.");
    assert.equal(stored.usage?.promptTokens !== undefined, true);

    // Next login: answer shown under the suggestion, applied marks preserved.
    const vm3 = new EsoVm();
    vm3.runFile(paths.savedVariables);
    vm3.loadAddon(paths.addonDir);
    vm3.start();
    const text = vm3.windowText();
    // "Applied" marks are keyed by the original request, so follow-ups do not reset them.
    assert.equal(vm3.eval("tostring(AIBuildAdvisor.sv.done.requestId == AIBuildAdvisor_Response.baseRequestId)"), "true");
    assert.match(text, /Why: Because it adds mitigation\./);
  } finally {
    fs.rmSync(esoDir, { recursive: true, force: true });
  }
});

test("a failed follow-up keeps the earlier analysis and reports the error", async () => {
  const esoDir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-eso-"));
  try {
    const paths = esoPaths(esoDir);
    fs.mkdirSync(path.dirname(paths.savedVariables), { recursive: true });
    const request = (id: string, extra = "") => `{ id = "${id}", createdAt = ${id === "r1" ? 1 : 2}, ${extra} character = { name = "X" } }`;
    const writeSv = (req: string) =>
      fs.writeFileSync(paths.savedVariables, `AIBuildAdvisor_SV = { Default = { ["@T"] = { ["$AccountWide"] = { request = ${req} } } } }`);

    const good: AiProvider = { name: "T", model: "m", complete: async () => analysis };
    writeSv(request("r1"));
    await processLatestRequest(paths, good);

    const bad: AiProvider = { name: "T", model: "m", complete: async () => { throw new Error("HTTP 500"); } };
    writeSv(request("r2", 'followUp = { kind = "alternative", index = 2 },'));
    const result = await processLatestRequest(paths, bad);
    assert.equal(result.outcome, "error");
    const stored = readResponse(paths)!;
    assert.equal(stored.state, "done");
    assert.equal(stored.requestId, "r2");
    assert.equal(stored.baseRequestId, "r1");
    assert.equal(stored.suggestions?.length, 2);
    assert.match(stored.followUpError ?? "", /HTTP 500/);

    // Out-of-range index and missing analysis are reported instead of crashing.
    writeSv(request("r3", 'followUp = { kind = "why", index = 9 },'));
    assert.match((await processLatestRequest(paths, good)).response?.followUpError ?? "", /Suggestion 9/);
    fs.rmSync(paths.responseFile);
    writeSv(request("r4", 'followUp = { kind = "why", index = 1 },'));
    assert.match((await processLatestRequest(paths, good)).response?.error ?? "", /full analysis first/);
  } finally {
    fs.rmSync(esoDir, { recursive: true, force: true });
  }
});

test("sanitizeModel only accepts plain model names", () => {
  assert.equal(sanitizeModel(" openai/gpt-4o-mini "), "openai/gpt-4o-mini");
  assert.equal(sanitizeModel("llama3.1:8b"), "llama3.1:8b");
  assert.equal(sanitizeModel("bad model"), undefined);
  assert.equal(sanitizeModel('x"\n'), undefined);
  assert.equal(sanitizeModel(""), undefined);
  assert.equal(sanitizeModel(5), undefined);
});
