# Architecture

## Why a companion app?

The ESO addon API has no networking. An addon can only:

- persist data to **SavedVariables**, which the client writes to `Documents\Elder Scrolls Online\<server>\SavedVariables\AIBuildAdvisor.lua` on reload or logout;
- read Lua files from its own folder **when the UI loads**;
- open a URL in the browser (`RequestOpenUnsafeURL`, after a confirmation dialog).

The companion (`aiba watch`) closes the loop.

## Flows

### Connect
1. The addon calls `RequestOpenUnsafeURL("http://localhost:47823/connect")`.
2. The companion creates a PKCE verifier/challenge and a single-use `state` (10-minute TTL), then redirects (302) to `https://openrouter.ai/auth?...`.
3. The user approves. OpenRouter redirects to `http://localhost:47823/callback?code=…&state=…`.
4. The companion checks `state`, exchanges the code (POST `/api/v1/auth/keys`), and saves the key in `%APPDATA%\eso-ai-build-advisor\credentials.json`.
5. The companion writes `Data/Status.lua` with `connected = true`. After `/reloadui`, the addon shows **Connected**.

### Analyze
1. The user picks goal, content and change level, presses **Analyze my build**, and confirms.
2. `Collector.Collect()` stores the request in `AIBuildAdvisor_SV[...].request`, then `ReloadUI()` flushes SavedVariables.
3. The companion sees the file change, parses the Lua (`luaTable.ts`) and picks the newest request across all accounts.
4. The companion runs the local checks (`checks.ts`), writes `Data/Response.lua` with `state = "analyzing"`, calls the AI with the system prompt, the check findings and the build JSON, then validates the reply (`schema.ts`).
5. The companion writes `Data/Response.lua` with `state = "done"` (plus token `usage` when known), or `"error"` with a message.
6. The user presses **Check for results** (a reload). The addon matches `response.requestId == request.id` and shows the advice.

## Data contract

### Request

Stored in SavedVariables (`schemaVersion = 1`):

```lua
request = {
  schemaVersion = 1, id = "1717171717-4821", createdAt = 1717171717,
  preferences = { goal = "dps|tank|healer|hybrid", content = "trial|dungeon|arena|archive|overland|pvp", changeLevel = "minor|moderate|full" },
  character = { name, class, race, alliance, level, championPoints, ... },
  gear = { { slot, name, set, trait, enchant, quality, weaponType, armorType, ... } },
  sets = { { name, equipped, max } },
  skillBars = { front = { { slot, id, name, ultimate } }, back = { ... } },
  skillLines = { { type, name, rank, subclass = true|nil, passives = { { name, rank, maxRank } } } },
  champion = { total, slotted = { { discipline, name, points } } },
  attributes = { magicka, health, stamina }, stats = { ... }, buffs = { { name, permanent, remainingSeconds, kind = "mundus|food|nil" } },
  language = "en|de|fr|es|ru|zh|ja",              -- client language; the AI answers in it
  armorWeights = { light, medium, heavy },        -- counts over the 7 armor slots
  consumables = { mundus, food, potion, quickslot },
  companion = { active, name },                   -- only when a companion is active
  model = "gpt-4o-mini",                          -- optional model override from the addon settings
  followUp = { kind = "why|alternative", index = 1 },  -- optional, see "Follow-up request"
}
```

Gear entries may also carry `mythic = true`; poisons use the slots `poison` and `backupPoison`.

### Response

Stored in `Data/Response.lua`:

```lua
AIBuildAdvisor_Response = {
  requestId = "1717171717-4821", state = "done", generatedAt = 1717171800,
  provider = "OpenRouter", model = "openrouter/auto",
  summary = "...", archetype = "Stamina Dragonknight DPS",
  suggestions = { { category = "sets", priority = "high", title, current, recommended, reason } },
  actions = { { type = "slotSkill", bar = "front|back", slot = 3-8, name }, { type = "slotChampion", slot = 1-12, name } },  -- optional, max 24
  warnings = { "..." },
  usage = { promptTokens = 1200, completionTokens = 300, costUsd = 0.0123 },  -- optional; costUsd only if the provider reports it
  baseRequestId = "...",                          -- follow-up responses only: the request that produced the suggestions
  followUps = { { kind = "why|alternative", index = 1, text = "...", generatedAt } },
  followUpError = "...",                          -- a follow-up failed; the earlier analysis is kept
}
```

### Follow-up request

A "Why?" or "Alternative?" click collects a fresh request with two extra fields, `followUp = { kind, index }` (1-based, into the previous response's suggestions) and optionally `model`. The companion answers in plain text using the previous response read from `Data/Response.lua`, then writes that response back with the answer appended to `followUps` and the new `requestId`. `request.model` (set in the addon settings) overrides the companion's default model for any request.

Field values:
- `category` is one of `gear, sets, traits, enchants, skills, passives, subclass, champion, attributes, mundus, food, rotation, other`.
- `priority` is one of `high, medium, low`.
- At most 15 suggestions and 5 warnings; each text is limited to 700 characters.

### Status

Stored in `Data/Status.lua`:

```lua
AIBuildAdvisor_Status = { connected = true, companionRunning = true, provider = "OpenRouter", model = "...",
  connectUrl = "http://localhost:47823/connect", companionVersion = "0.1.0", updatedAt = 1717171700 }
```

The companion writes files atomically (temp file + rename) and escapes all strings, so model output can never inject Lua code.

## Addon modules

| File | Role |
|---|---|
| `AIBuildAdvisor.lua` | Option lists, SavedVariables, state machine (`none/waiting/analyzing/error/done`), actions, slash commands, `ADDON.L` string lookup |
| `lang/*.lua` | String tables per client language (`en` is the fallback; the manifest loads `lang/$(language).lua`). `ADDON.L(key, ...)` looks up the language table, then `en`, then uses the key itself (so English UI text doubles as the key) |
| `Collector.lua` | Read-only export of the character; every API call is wrapped in `pcall` |
| `Applier.lua` | Plans and applies skill-bar and champion-star changes (`actions`), blocked in combat; returns an undo list |
| `Library.lua` | Reads the `AIBuildAdvisor_Library` global written by the companion into `Data/Library.lua` (the addon cannot do HTTP), sanitizes it, filters by class and pages it |
| `Builds.lua` | Saved builds in SavedVariables (`sv.builds`, max 12), a small JSON codec, `AIBA1:` share codes with whitelist sanitizing on import, and the build-to-build comparison |
| `Theme.lua` | Palette, fonts, icons, categories, widget toolkit (buttons, cards, chips, pills, progress bars, `Canvas` for control reuse), and `ApplyAppearance` (font scale, high-contrast palette) |
| `Settings.lua` | User settings (window and launcher scale, opacity, default goal, auto-open, font size, high contrast); builds the optional LibAddonMenu-2.0 panel |
| `UI.lua` | Window shell: header, sidebar categories with badges, pages, scene (cursor and Esc), modal, toast, HUD launcher |
| `Pages.lua` | Page renderers: Advisor wizard, Character, Gear & Sets, Skills, Champion, AI Advice, Compare, Builds, Build Compare |

ESO controls cannot be destroyed, so pages render through a keyed `Canvas` that reuses controls across refreshes. The tests assert that the control count stays bounded.

## Testing

`companion/test/esoMock/eso_mock.lua` is a strict ESO API mock:
- unknown control methods, bad argument types, duplicate names and extra anchors raise errors;
- it includes a fixture character.

`test/addon.test.ts` loads the real addon files in manifest order inside the fengari Lua VM. It then:
- clicks through the UI;
- runs the real companion analyzer on the exported SavedVariables;
- reloads a new VM and checks the rendered results.

The mock runs Lua 5.3, while ESO runs Lua 5.1. `npm run check:lua` covers that gap with a Lua 5.1 syntax check.
