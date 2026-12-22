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

## Phase 1 — In-game validation and polish (v0.2) ⏳

- ⏳ Test on live servers (NA, EU and PTS). Verify these API calls and art paths against the current client:
  - `GetSlotTexture`, crafted abilities, champion APIs, tooltips;
  - `ZO_ScrollContainer` sizing.
- ⏳ Settings panel through LibAddonMenu-2.0 (optional dependency). Options:
  - launcher visibility and scale;
  - window scale and opacity;
  - default goal;
  - auto-open results.
- ⏳ Gamepad-mode fallback (keyboard UI only for now). Show a message in gamepad mode.
- ⏳ Localization scaffolding (`lang/en.lua`, `de`, `fr`, `ru`, `zh`), and send the client language so the AI answers in it.
- ⏳ Collect more data:
  - mundus stone, food and potion detection;
  - armor weight counts, subclassing lines;
  - companion and mythic flags, poisons, outfit-independent weapon types.
- ⏳ Error UX: show a detailed "companion not running" help card, a retry button and the last-seen timestamp.
- ⏳ Accessibility: font-size option and a high-contrast theme.

## Phase 2 — Smarter advice (v0.3) ⏳

- ⏳ **Knowledge base (RAG).** Ship a versioned item-set and skill database (from LibSets data or UESP exports) and patch notes.
  - The companion injects the relevant facts so the AI does not hallucinate set bonuses.
- ⏳ **Data-backed checks before the AI.** Run deterministic rules locally and send their results with the build:
  - missing 5-piece set bonuses;
  - mismatched trait or enchant;
  - wrong resource stat;
  - empty skill or champion slots.
- ⏳ **More providers.**
  - Native Anthropic and Gemini.
  - OpenAI OAuth where available.
  - Local Ollama presets.
  - A model picker in the addon (written to Status).
- ⏳ **Follow-up questions.** A "Why?" or "Alternative?" button on each suggestion sends a follow-up request with conversation context.
- ⏳ Cost display: tokens and estimated price per analysis, shown in the advice footer.

## Phase 3 — Desktop app (v0.5) ⏳

- ⏳ Tray app (Tauri preferred for size, Electron as fallback):
  - auto-start with the game;
  - watches all ESO servers;
  - notifications.
- ⏳ OS keychain storage for API keys (Windows Credential Manager / macOS Keychain).
- ⏳ One-click addon install and update; detect Minion-managed installs.
- ⏳ Signed installers and auto-update.

## Phase 4 — Build management (v0.7) 💡

- 💡 Build history: keep every analysis per character, compare before and after, and track the applied checklist.
- 💡 Side-by-side "current vs recommended" bars and gear diff in game.
- 💡 Integration with Armory / Wizard's Wardrobe / Dressing Room style loadouts:
  - export the recommended setup;
  - mark the items you already own (with an inventory and bank scan).
- 💡 Export to the build-sharing format and link to build-site templates.
- 💡 Group mode: analyze a trial group composition (buff and debuff coverage) from multiple members.

## Phase 5 — Release and community (v1.0) ⏳

- ⏳ Publish on ESOUI (Minion) with screenshots, changelog and FAQ, and publish the companion releases on GitHub.
- ⏳ Privacy policy, opt-in telemetry (off by default), crash reporting for the companion.
- ⏳ CI: GitHub Actions running `npm test` and `check:lua` and packaging the addon zip and companion binaries.
- ⏳ APIVersion bump checklist for each ESO update.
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
