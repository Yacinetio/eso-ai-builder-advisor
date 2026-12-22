import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createHash } from "node:crypto";
import { parseLuaAssignments, serializeLua, toLuaAssignment, escapeLuaString, LuaParseError } from "../src/luaTable.js";
import { parseAnalysis, AnalysisFormatError, MAX_SUGGESTIONS } from "../src/ai/schema.js";
import { buildMessages, languageInstruction } from "../src/ai/prompt.js";
import { runChecks, formatChecks } from "../src/checks.js";
import { OpenAICompatibleProvider } from "../src/ai/client.js";
import { createPkcePair, challengeFor, buildAuthUrl, exchangeCode } from "../src/auth/openrouterPkce.js";
import { loadCredentials } from "../src/auth/credentials.js";
import { startCompanionServer } from "../src/server.js";
import { extractLatestRequest } from "../src/bridge.js";
import { EsoVm } from "./esoVm.js";

test("Lua parser reads real SavedVariables syntax", () => {
  const parsed = parseLuaAssignments(`
-- comment
AIBuildAdvisor_SV =
{
    ["Default"] = {
        ["@Me"] = { ["$AccountWide"] = {
            ["version"] = 1,
            ["neg"] = -2.5e1,
            ["hex"] = 0x1F,
            ["flag"] = false,
            ["list"] = { [1] = "a", [2] = "b\\n\\"q\\"\\65", },
            ["long"] = [[x]],
            bare = nil,
        } },
    },
}
Other = "x"`);
  const aw = (parsed.AIBuildAdvisor_SV as any).Default["@Me"]["$AccountWide"];
  assert.equal(aw.version, 1);
  assert.equal(aw.neg, -25);
  assert.equal(aw.hex, 31);
  assert.equal(aw.flag, false);
  assert.deepEqual(aw.list, ["a", 'b\n"q"A']);
  assert.equal(aw.long, "x");
  assert.equal("bare" in aw, false);
  assert.equal(parsed.Other, "x");
  assert.throws(() => parseLuaAssignments("X = { ["), LuaParseError);
});

test("Lua serializer round-trips and is valid Lua for the game", () => {
  const value = {
    text: "line1\nline2 \"quoted\" \\ back – ünicode",
    n: 3, f: 1.5, yes: true,
    arr: [1, "two", { three: 3 }],
    "weird key": "ok", skip: undefined, empty: [],
  };
  const lua = toLuaAssignment("Thing", value, "generated");
  const back = parseLuaAssignments(lua).Thing as any;
  assert.equal(back.text, value.text);
  assert.deepEqual(back.arr, value.arr);
  assert.equal(back["weird key"], "ok");
  assert.equal("skip" in back, false);

  const vm = new EsoVm();
  vm.run(lua);
  assert.equal(vm.eval("Thing.text"), value.text);
  assert.equal(vm.eval("Thing.arr[3].three"), "3");
  assert.equal(vm.eval("tostring(#Thing.arr)"), "3");

  assert.equal(escapeLuaString("a\r\n\0]]"), '"a\\r\\n\\000]]"');
  assert.match(serializeLua([]), /^\{\s*\}$/);
});

test("parseAnalysis validates, normalizes and bounds AI output", () => {
  const many = Array.from({ length: 30 }, (_, i) => ({
    category: i === 0 ? "MAGIC" : "Skills", priority: i === 1 ? "high" : "urgent",
    title: `T${i}`, recommended: "R", reason: "x".repeat(2000),
  }));
  const result = parseAnalysis("Sure! Here it is:\n" + JSON.stringify({ summary: " S ", suggestions: many, warnings: ["w", 3, "a", "b", "c", "d", "e"] }));
  assert.equal(result.summary, "S");
  assert.equal(result.suggestions.length, MAX_SUGGESTIONS);
  assert.equal(result.suggestions[0]!.title, "T1", "high priority sorted first");
  assert.equal(result.suggestions[1]!.category, "other");
  assert.equal(result.suggestions[1]!.priority, "medium");
  assert.equal(result.suggestions[1]!.reason.length, 700);
  assert.equal(result.warnings.length, 5);
  assert.equal(result.archetype, undefined);

  assert.throws(() => parseAnalysis("not json"), AnalysisFormatError);
  assert.throws(() => parseAnalysis('{"summary":"s"}'), /suggestions/);
  assert.throws(() => parseAnalysis('{"summary":"s","suggestions":[{"title":"t"}]}'), /recommended/);
});

test("prompt encodes goal and change level but not request metadata", () => {
  const base = { id: "abc-1", createdAt: 5, character: { name: "Zed" } };
  const minor = buildMessages({ ...base, preferences: { goal: "healer", content: "trial", changeLevel: "minor" } });
  assert.equal(minor[0]!.role, "system");
  assert.match(minor[1]!.content, /Goal: HEALER/);
  assert.match(minor[1]!.content, /MINOR TWEAKS ONLY/);
  assert.match(minor[1]!.content, /"name":"Zed"/);
  assert.doesNotMatch(minor[1]!.content, /abc-1/);
  const fallback = buildMessages({ ...base, preferences: { changeLevel: "nonsense" } });
  assert.match(fallback[1]!.content, /Goal: DPS/);
  assert.match(fallback[1]!.content, /MODERATE CHANGES/);
  assert.doesNotMatch(fallback[1]!.content, /Focus:/, "no focus means the whole build");
  const champion = buildMessages({ ...base, preferences: { focus: "champion" } });
  assert.match(champion[1]!.content, /CHAMPION POINTS ONLY/);
  assert.match(champion[0]!.content, /"gains"/);
});

test("parseAnalysis keeps valid per-suggestion gains and impact", () => {
  const result = parseAnalysis(JSON.stringify({
    summary: "s",
    suggestions: [{
      title: "t", recommended: "r", reason: "x", impact: " ~5% damage ",
      gains: [
        { stat: "weaponDamage", change: "250.4" }, { stat: "weaponDamage", change: 1 }, { stat: "nope", change: 3 },
        { stat: "maxStamina", change: 0 }, { stat: "maxHealth", change: 5e9 }, { stat: "spellDamage", change: -80 },
      ],
    }, { title: "u", recommended: "r", reason: "x", gains: "lots" }],
  }));
  assert.equal(result.suggestions[0]!.impact, "~5% damage");
  assert.deepEqual(result.suggestions[0]!.gains, [{ stat: "weaponDamage", change: 250 }, { stat: "spellDamage", change: -80 }]);
  assert.equal(result.suggestions[1]!.gains, undefined);
  assert.equal(result.suggestions[1]!.impact, undefined);
});

test("PKCE pair and authorization URL follow RFC 7636 / OpenRouter docs", async () => {
  const { verifier, challenge } = createPkcePair();
  assert.match(verifier, /^[A-Za-z0-9\-._~]{43,128}$/);
  assert.equal(challenge, createHash("sha256").update(verifier).digest("base64url"));
  assert.equal(challengeFor("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM");

  const url = new URL(buildAuthUrl({ callbackUrl: "http://localhost:1/callback", challenge, state: "st" }));
  assert.equal(url.origin + url.pathname, "https://openrouter.ai/auth");
  assert.equal(url.searchParams.get("callback_url"), "http://localhost:1/callback");
  assert.equal(url.searchParams.get("code_challenge_method"), "S256");
  assert.equal(url.searchParams.get("state"), "st");

  let body: any;
  const fakeFetch = (async (_url: string, init: RequestInit) => {
    body = JSON.parse(String(init.body));
    return new Response(JSON.stringify({ key: "sk-or-123" }), { status: 200 });
  }) as unknown as typeof fetch;
  assert.equal(await exchangeCode("c0de", verifier, fakeFetch), "sk-or-123");
  assert.deepEqual(body, { code: "c0de", code_verifier: verifier, code_challenge_method: "S256" });

  const failFetch = (async () => new Response("nope", { status: 403 })) as unknown as typeof fetch;
  await assert.rejects(exchangeCode("c", verifier, failFetch), /403/);
});

test("companion server runs the OAuth PKCE flow on localhost", async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "aiba-cred-"));
  const port = 47900 + Math.floor(Math.random() * 90);
  const exchanged: string[] = [];
  const server = await startCompanionServer({
    port, credentialsDir: dir,
    exchange: async (code, verifier) => {
      exchanged.push(code);
      assert.ok(verifier.length >= 43);
      return "sk-or-test";
    },
  });
  try {
    const base = `http://127.0.0.1:${port}`;
    const connect = await fetch(`${base}/connect`, { redirect: "manual" });
    assert.equal(connect.status, 302);
    const auth = new URL(connect.headers.get("location")!);
    assert.equal(auth.hostname, "openrouter.ai");
    const state = auth.searchParams.get("state")!;

    const forged = await fetch(`${base}/callback?code=x&state=forged`);
    assert.equal(forged.status, 400);
    assert.equal(loadCredentials(dir), null);

    const ok = await fetch(`${base}/callback?code=good&state=${state}`);
    assert.equal(ok.status, 200);
    assert.match(await ok.text(), /Connected!/);
    assert.deepEqual(exchanged, ["good"]);
    assert.equal(loadCredentials(dir)?.apiKey, "sk-or-test");

    const replay = await fetch(`${base}/callback?code=good&state=${state}`);
    assert.equal(replay.status, 400, "state is single-use");

    const status = await (await fetch(`${base}/status`)).json();
    assert.deepEqual(status, { connected: true, provider: "openrouter" });
    assert.equal((await fetch(`${base}/nope`)).status, 404);
  } finally {
    await server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("extractLatestRequest finds the newest request across characters/accounts", () => {
  const sv = {
    AIBuildAdvisor_SV: {
      Default: {
        "@A": { $AccountWide: { request: { id: "old", createdAt: 10 } } },
        "@B": { $AccountWide: { request: { id: "new", createdAt: 20, preferences: { goal: "tank" } } } },
      },
    },
  };
  assert.equal(extractLatestRequest(sv)?.id, "new");
  assert.equal(extractLatestRequest({}), null);
  assert.equal(extractLatestRequest({ AIBuildAdvisor_SV: { Default: {} } }), null);
});

test("prompt asks for the player's language only when it is not English", () => {
  const base = { id: "r", createdAt: 1, preferences: { goal: "dps" } };
  const german = buildMessages({ ...base, language: "de" })[1]!.content;
  assert.match(german, /Language: write every player-facing text .* in German/);
  assert.equal(languageInstruction("en"), "");
  assert.equal(languageInstruction(undefined), "");
  assert.doesNotMatch(buildMessages({ ...base, language: "en" })[1]!.content, /Language:/);
});


test("local checks find deterministic problems and feed the prompt", () => {
  const vm = new EsoVm();
  vm.loadAddon();
  vm.start();
  const request = vm.json<any>("AIBuildAdvisor.Collector.Collect({ goal = 'dps', content = 'any', changeLevel = 'minor' })");
  const ids = runChecks(request).map((f) => f.id);
  assert.ok(ids.includes("set-partial"), "Kinras's Wrath is 3/5");
  assert.ok(ids.includes("front-bar-empty"));
  assert.ok(ids.includes("champion-empty"));
  assert.ok(!ids.includes("no-mundus") && !ids.includes("no-food"), "mundus and food are present");
  assert.match(buildMessages(request)[1]!.content, /Local pre-checks[\s\S]*Kinras's Wrath/);

  const bare = runChecks({
    id: "r", createdAt: 1, preferences: { goal: "dps" },
    character: { championPoints: 100 },
    gear: [{ slot: "head", trait: "None" }, { slot: "mainHand", trait: "Sharpened", enchant: "Glyph" }, { slot: "poison" }],
    sets: [{ name: "Lone", equipped: 1, max: 5 }, { name: "Mythic", equipped: 1, max: 1 }],
    skillBars: { front: [{}, {}, {}, {}, {}, {}], back: [] },
    attributes: { magicka: 64, stamina: 0, unspent: 3 },
    stats: { spellDamage: 1000, weaponDamage: 2000 },
  });
  const byId = Object.fromEntries(bare.map((f) => [f.id, f.text]));
  assert.match(byId["set-lone-piece"]!, /Lone/);
  assert.equal(byId["set-partial"], undefined);
  assert.match(byId["missing-trait"]!, /head/);
  assert.doesNotMatch(byId["missing-trait"]!, /main hand/);
  assert.match(byId["missing-enchant"]!, /head/);
  assert.doesNotMatch(byId["missing-enchant"]!, /poison|main hand/);
  assert.match(byId["attributes-unspent"]!, /3/);
  assert.ok(byId["resource-mismatch"]);
  assert.equal(byId["champion-empty"], undefined, "low champion points do not fill every slot");
  assert.equal(byId["front-bar-empty"], undefined);
  assert.ok(byId["no-backup-weapon"]);
  assert.equal(formatChecks([]), "");
});

test("token usage and cost are read from the provider and written to the response", async () => {
  const fakeFetch = (async () =>
    new Response(JSON.stringify({
      choices: [{ message: { content: JSON.stringify({ summary: "ok", suggestions: [], warnings: [] }) } }],
      usage: { prompt_tokens: 1200, completion_tokens: 300, cost: 0.0123 },
    }))) as unknown as typeof fetch;
  const provider = new OpenAICompatibleProvider({ name: "OpenRouter", baseUrl: "http://x", model: "m", fetchImpl: fakeFetch });
  const completion = await provider.complete([{ role: "user", content: "hi" }]);
  assert.deepEqual(typeof completion === "string" ? null : completion.usage, { promptTokens: 1200, completionTokens: 300, costUsd: 0.0123 });
});
