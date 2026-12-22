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
4. The companion writes `Data/Response.lua` with `state = "analyzing"`, calls the AI with the system prompt and the build JSON, then validates the reply (`schema.ts`).
5. The companion writes `Data/Response.lua` with `state = "done"`, or `"error"` with a message.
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
  skillLines = { { type, name, rank, passives = { { name, rank, maxRank } } } },
  champion = { total, slotted = { { discipline, name, points } } },
  attributes = { magicka, health, stamina }, stats = { ... }, buffs = { ... },
}
```

### Response

Stored in `Data/Response.lua`:

```lua
AIBuildAdvisor_Response = {
  requestId = "1717171717-4821", state = "done", generatedAt = 1717171800,
  provider = "OpenRouter", model = "openrouter/auto",
  summary = "...", archetype = "Stamina Dragonknight DPS",
  suggestions = { { category = "sets", priority = "high", title, current, recommended, reason } },
  warnings = { "..." },
}
```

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
| `AIBuildAdvisor.lua` | Option lists, SavedVariables, state machine (`none/waiting/analyzing/error/done`), actions, slash commands |
| `Collector.lua` | Read-only export of the character; every API call is wrapped in `pcall` |
| `Theme.lua` | Palette, fonts, icons, categories, and widget toolkit (buttons, cards, chips, pills, progress bars, `Canvas` for control reuse) |
| `UI.lua` | Window shell: header, sidebar categories with badges, pages, scene (cursor and Esc), modal, toast, HUD launcher |
| `Pages.lua` | Page renderers: Advisor wizard, Character, Gear & Sets, Skills, Champion, AI Advice |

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
