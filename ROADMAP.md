# Roadmap

Status legend: ✅ done · 🚧 in progress · ⏳ planned · 💡 idea

## Phase 0 — MVP (v0.1) ✅

Goal: get the full loop working end-to-end on PC.

- ✅ **Addon architecture.** The Lua addon writes requests to SavedVariables and reads `Data/Status.lua` and `Data/Response.lua`.
- ✅ **Build collector.**
  - Character, attributes, stats, buffs.
  - 14 gear slots with trait, enchant, quality and set.
  - Set bonuses, both skill bars (including scribed skills), purchased skill lines and passives.
  - Champion slottables.
- ✅ **Polished UI.**
  - Themed window with sidebar categories: Advisor, Character, Gear & Sets, Skills, Champion, AI Advice.
  - Connection pill, step-by-step wizard, goal / content / change-level cards.
  - Confirmation modal, toasts, draggable HUD launcher with status badge, keybinding and slash commands.
- ✅ **AI Advice page.**
  - Summary, warnings, category filters with counts, priority colors.
  - "Current → change to" rows and an applied-checklist with progress.
- ✅ **Companion CLI** (`aiba`).
  - OpenRouter OAuth PKCE over localhost, `watch` / `analyze` / `connect` / `install-addon` / `doctor`.
  - OpenAI-compatible providers.
- ✅ **AI contract.** Strict JSON schema, validation and bounds, and change-level rules in the prompt.
- ✅ **Tests.**
  - Headless E2E test of the real addon code in a Lua VM with a strict ESO API mock.
  - Unit tests for parser, serializer, schema, PKCE and server.
  - Lua 5.1 syntax and global-leak checks.

**Exit criteria:** a player can connect, analyze and read results in under 2 minutes.

## Phase 1 — In-game validation and polish (v0.2) 🚧

- ⏳ Test on live servers (NA, EU and PTS). Verify these API calls and art paths against the current client:
  - `GetSlotTexture`, crafted abilities, champion APIs, tooltips;
  - `ZO_ScrollContainer` sizing;
  - the new heuristics and calls: mundus detection (buff icon / `Boon:` name), food detection (buff duration ≥ 10 min), `GetCVar("language.2")`, `GetSlotItemLink` on the quickslot wheel, `HasActiveCompanion`, poison slots, `IsInGamepadPreferredMode`;
  - the `lang/$(language).lua` manifest line.
- ✅ Settings panel through LibAddonMenu-2.0 (optional dependency, `/aiba settings`). Options: launcher visibility and scale, window scale and opacity, default goal, auto-open results, font size and high-contrast theme. Needs a check against the real LibAddonMenu on a live client.
- ✅ Gamepad-mode fallback: in gamepad mode the window does not open and a chat message explains how to switch to keyboard and mouse mode. A real gamepad UI is still 💡.
- 🚧 Localization: all UI texts go through `ADDON.L` (the English text is the key; message ids live in `lang/en.lua`), the other `lang/*.lua` files are empty (English fallback), and the client language is sent to the AI so it answers in it. Still to do: the actual translations.
- 🚧 Collect more data. Done: mundus, food and quickslotted potion detection; armor weight counts; companion; mythic flag; poisons; subclass labelling (`subclass = true` on class lines of another class, via the optional `GetSkillLineClassId`, unverified: the label is absent if the function does not exist); weapon types come from the item link, so they are outfit-independent.
- ✅ Error UX: the "companion not detected / not running" help card (start steps, last-seen text from the status timestamp), a Retry button (reloads the UI), and the same help on the Advice page while waiting.
- ✅ Accessibility: font size (100/115/130%) and a high-contrast theme. Both apply after a UI reload. At 130% some fixed layouts may be tight, so check them on a live client.

## Phase 2 — Smarter advice (v0.3) 🚧

- ⏳ **Knowledge base (RAG).** Ship a versioned item-set and skill database (from LibSets data or UESP exports) and patch notes.
  - The companion injects the relevant facts so the AI does not hallucinate set bonuses.
- ✅ **Data-backed checks before the AI** (`companion/src/checks.ts`). Local rules run on the export and their findings go into the prompt as facts. Done: partial or lone set pieces, missing traits and enchants, empty front/back bar slots, missing backup weapon, empty champion slots (only from 300 CP), unspent attribute points, no mundus or food detected, resource/damage mismatch for DPS goals. The rules use only language-independent data. Still to do: rules that need the knowledge base (trait or enchant fit for a set, wrong resource for a class).
- 🚧 **More providers.** Done: native Anthropic and Gemini APIs, an Ollama preset, per-provider default models, all selected through environment variables (see the README), and a model override typed into the addon settings (`request.model`, sent with every request and used by the companion). Still to do:
  - OpenAI OAuth where available;
  - a model dropdown fed by the provider's model list, and the active model shown from Status;
  - sign-in flows and keychain storage for the new providers (planned with the desktop app).
- ✅ **Follow-up questions.** Every suggestion has "Why?" and "Alternative?" buttons. They send a new request with `followUp = { kind, index }`; the companion answers about that suggestion using the earlier analysis plus the fresh build export, and writes back the same analysis with a `followUps` list (and `baseRequestId`, so the applied marks survive). A failed follow-up keeps the analysis and shows `followUpError`. Needs a UI reload per question, like every request.
- ✅ Cost display: token counts (and the price when the provider reports it, as OpenRouter does through `usage.cost`) are stored in `Response.usage` and shown in the advice footer.

## Phase 3 — Desktop app (v0.5) ⏳

- 🚧 Tray app (Tauri preferred for size, Electron as fallback). Not started; the headless part is done: `aiba watch` serves every ESO server (live, liveeu, pts). Still to do:
  - auto-start with the game;
  - notifications.
- ⏳ OS keychain storage for API keys (Windows Credential Manager / macOS Keychain).
- 🚧 One-click addon install and update: `aiba install-addon` / `aiba update-addon` work on every ESO server and show the version change. Minion-managed installs cannot be detected reliably (Minion leaves no marker), so this only warns that Minion may overwrite the copy. A GUI one-click is part of the tray app.
- ⏳ Signed installers and auto-update.

## Phase 4 — Build management (v0.7) 💡

- 🚧 Build history: the companion records every full analysis per character (`history/<name>.json`, newest 50) and `aiba history <name>` shows what changed between analyses (sets, gear, bars, champion stars). Still to do: an in-game history view and tracking the applied checklist across analyses.
- ✅ Saved builds: the **Builds** page (`/aiba builds`) saves, updates, deletes, equips (skills and champion stars, double confirmation, undo) and exports/imports builds as `AIBA1:` codes, one or many.
- ✅ Build Compare page (`/aiba versus`): any two saved, imported or current builds side by side (gear, sets, bars, champion), no AI needed.
- ✅ Shared build library: the **Library** page (`/aiba library`), `aiba library sync|add|import|list|export|index`, and a community catalog in [library/](library/README.md) (JSON files plus `index.json`, extended by pull requests and validated by CI). Still to do: ratings and a hosted submission form (a git-hosted catalog needs no server).
- 🚧 Side-by-side comparison. Done: the **Compare** tab (`/aiba compare`) with a stats table (before at analysis time, now, AI-estimated after, change in value and %) every suggestion as current → recommended with its applied state, and a live "changed since the analysis" diff (sets, bar skills, champion, gear) that flags suggestions already done in game. The companion fills "before" from the export and drops unknown stats; "after" is an AI estimate and is labelled as one. Still to do: a visual bar-by-bar and gear diff with icons, and a knowledge-base computed (not estimated) stat preview.
- 💡 Integration with Armory / Wizard's Wardrobe / Dressing Room style loadouts:
  - export the recommended setup;
  - mark the items you already own (with an inventory and bank scan).
- 🚧 Export: `aiba export <name> [--out file]` writes the latest analysis (build plus advice) as shareable Markdown. Still to do: build-site formats and templates.
- 💡 Group mode: analyze a trial group composition (buff and debuff coverage) from multiple members.

## Phase 5 — Release and community (v1.0) ⏳

- ⏳ Publish on ESOUI (Minion) with screenshots, changelog and FAQ, and publish the companion releases on GitHub.
- 🚧 Privacy policy ([PRIVACY.md](PRIVACY.md)) is done. Opt-in telemetry and crash reporting are not started.
- 🚧 CI: `.github/workflows/ci.yml` runs `npm test` and `check:lua` and packages the addon zip. Companion binaries are not built yet.
- ✅ APIVersion bump checklist for each ESO update: [docs/RELEASING.md](docs/RELEASING.md). A [CHANGELOG.md](CHANGELOG.md) is kept.
- 💡 Consoles: addons are now possible on console, but they cannot talk to a PC companion. Investigate a QR-code / web-companion flow.

## Constraints and risks

| Risk | Impact | Mitigation |
|---|---|---|
| ESO addons cannot do HTTP; SavedVariables only flush on reload/logout | A UI reload is needed to send and to receive | Explain it clearly in the UI; keep reloads one click; investigate a debounced auto-reload |
| ESO API changes every update | Collector or UI breakage | Every API call is wrapped in `pcall`; the strict mock and tests; APIVersion checklist |
| AI hallucinations or outdated meta | Bad advice | Knowledge base injection, the warnings section, the disclaimer, current → change-to transparency |
| API cost for the user | User surprise | User-owned OpenRouter key, cost display, cheap default model |
| ZeniMax ToS | Addon takedown | No automation of gameplay; read-only data; the user triggers everything; no data leaves the PC without consent (confirmation modal) |
| Key security | Leaked key | Localhost-only server, PKCE plus single-use `state`, file mode 0600, then OS keychain in Phase 3 |
