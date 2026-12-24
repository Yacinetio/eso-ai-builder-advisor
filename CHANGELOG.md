# Changelog

## Unreleased

### Added
- **Reagents tab** (`/aiba reagents`): the addon remembers every alchemy plant you pick (Columbine, Lady's Smock, mushrooms, water plants, Nirnroot) with the zone and the spot on the map. Choose a reagent to see **Where to go** (the best spots over all zones, with the reagent's share of plants picked there; click one to open the world map on it with a waypoint), the zones where it is most common (its share of all plants picked there, ranked once a zone has 5 plants), then the hot spots in a zone. Optional pins show the best spots of the chosen reagent on the world map. It only uses your own pickups (grows with use), needs no other addon and sends nothing anywhere. Chest and monster drops are counted too. The side menu buttons are slightly smaller to fit 12 pages.
- **Compare on every tab.** The Gear & Sets, Skills and Champion tabs have a "Compare with another build" block: pick the library build you chose with "Compare with me" (or any saved build) from a list and see your character next to it for that tab only, with the number of differences. Skills and Champion also get **Apply N changes from this build** (two confirmations). Gear is compared but cannot be swapped by an addon; set names stay clickable for previews.
- **Build Compare uses drop-down lists** for Build A and Build B instead of a wall of chips.
- **eso-hub gear is now imported:** every worn piece (slot, set, weight or weapon, trait, enchant) shows in Library comparisons. Gear is compared on set, weight, trait and enchant, since eso-hub names no exact items. Fixed: Craft-tree champion stars (eso-hub's "world" icons) were skipped. Builds written in eso-hub's other layout (the author published only skills and passives) still have no gear or champion data.
- **The companion starts by itself.** `aiba install-addon` now makes it start at every login (hidden background process: Windows Startup folder, macOS LaunchAgent, Linux autostart) and starts it right away, so nobody has to run `aiba watch`. `aiba autostart on|off|status` controls it, `--no-autostart` skips it, `update-addon` refreshes it, `doctor` shows it. Background output goes to `companion.log`; a second `aiba watch` now says it is already running instead of failing.
- **Support** tab (last in the menu, `/aiba support`): thank the authors (mail gold or a Crown Store gift to @Garokt) and contact us for ideas, enhancements and bugs (in-game mail or GitHub issues). The thank-you popup can be turned on or off there.
- Thank-you popup after your first AI analysis (then every 5th): optionally mail gold or gift a Crown Store item to @Garokt. "Don't ask again" turns it off; **Support the addon** on the AI Advice page or `/aiba support` opens it any time.
- **Analyze only this** on the Character, Gear & Sets, Skills and Champion tabs: the AI reviews only that part (your Advisor choice is kept), and the tab then lists its own suggestions with the expected gain of each change. Results open on the same tab.
- **eso-hub builds ship inside the addon** (`Bundled/EsoHubBuilds.lua`, about 1,000 builds: every list page of every class). No companion, no AI and no download needed: open **Library**, filter by class, role (Stamina/Magicka DPS, Tank, Healer...), PvE/PvP, subclassing or search by name/author/set/skill, sort by popularity, likes or **Closest to my build**, then **Compare with me** to see the build side by side with your character and what you already have ("1/2 sets, 2/2 skills..."). Each card shows a match %.
- **Set previews like linked items:** set names in the Library, saved builds, Build Compare, the Gear tab and AI suggestions are clickable. Hover shows the game's own item tooltip (bonuses, trait, weight), click opens it like an item linked in chat, Shift+click links it in chat. Sets come from the game's Sets collection, so uncollected sets work too; crafted sets only when you wear them, and names must match the client language. Equipped items on the Gear tab open the same way.
- A weekly GitHub Action (`.github/workflows/esohub-builds.yml`) downloads only the builds added on eso-hub since the last run, commits the new bundle and publishes an addon zip, so players get new builds just by updating the addon.
- `aiba library eso-hub` (`--class warden`, `--force`, `--bundle` for maintainers): imports the top builds of every class from eso-hub.com into the **Library**, with ESO-Hub's permission. Each build keeps its author ("by <author> (eso-hub.com)") and an **Open guide** button back to the full guide. Downloads are slow on purpose (one page every 1.5 s) and cached, so later runs only fetch new builds.
- eso-hub.com build pages (by class, subclassing, one-bar) linked from the **Library** page; they open in the browser.
- Plain-text build import on the **Builds** page (**Text template**: `Sets:`, `Front bar:`, `Back bar:`, `Warfare:`/`Fitness:`/`Craft:` or `Champion:` …). Imported builds open next to your character on **Build Compare**, no AI needed.
- Advisor step "What should the AI review?": whole build, gear & sets, skills, champion points, or attributes/mundus/food.
- Per-suggestion estimated gain (impact plus stat changes) on AI Advice cards.
- Collector: poisons, armor weights, mythic flag, mundus and food, quickslot consumable, companion, client language, subclass lines.
- Localization scaffolding (`lang/*.lua`) with a prompt language instruction; gamepad-mode fallback message.
- LibAddonMenu settings panel (window, launcher, default goal, AI model, font size, high contrast); `/aiba settings`.
- Companion help card and Retry button.
- Local pre-checks (`companion/src/checks.ts`) whose findings go into the prompt.
- Token and cost display in the advice footer.
- Native Anthropic and Gemini providers, an Ollama preset, per-provider default models.
- "Why?" and "Alternative?" follow-up questions on every suggestion.
- `aiba watch` serves all ESO servers; `aiba update-addon`; per-character build history with `aiba history`; `aiba export` writes an analysis as Markdown.
- A model override set in the addon (`settings.model`).
- **Compare** tab (`/aiba compare`): stats before / now / estimated after with the difference, and every suggestion as current → recommended. The AI returns optional `statChanges`; the companion validates them and adds the real "before" values from the export.
- Compare tab: "changed since the analysis" list (live build vs the exported one) and "detected in game" marks on suggestions.
- Gear page: weight (light/medium/heavy), type, trait, enchantment with charges, armor rating / weapon power, condition, level, crafted flag, and set bonus lines with progress.
- Apply to your character: the AI can return optional `actions` (skill bar and champion star changes). The Compare tab applies them after two confirmations, refuses in combat, and offers "Undo last apply". Does not spend points or equip gear.
- **Builds** page (`/aiba builds`): save up to 12 builds, equip skills and stars again, update, delete, and export or import them as `AIBA1:` text codes (one or many, or a JSON list; validated and size-limited).
- **Build Compare** page (`/aiba versus`): two saved, imported or current builds side by side (gear, sets, bars, champion) with differences highlighted. Works without any AI.
- **Library** page (`/aiba library`) and `aiba library` commands: a shared build database. Builds are JSON with gear, skills, champion stars, attributes, combat stats, mundus and food, never your character name. `aiba library sync` downloads the community catalog (`library/index.json` in this repository, extended by pull requests), `aiba library add` shares your own build, and the page filters by class and adds a build to your saved ones or compares it with your character.
- Saved builds now keep stats, attributes, mundus, food, author, notes and tags, and Build Compare shows a Stats table when both builds have stats.
- The side menu fits 10 pages (smaller buttons).
- The window header has an **Icon: shown / hidden** button that shows or hides the floating launcher icon (also `/aiba launcher` and the settings panel).

### Fixed
- Item, skill and info tooltips (gear hover) no longer draw behind the addon window or its popups.
- Set and gear previews from library builds, saved builds and AI advice show a **legendary** (champion 160) item instead of a green or blue one. Build Compare gear cells now hover (and click, Shift+click) as the matching piece of the set, with the build's trait and armor weight. The enchantment cannot be put in an item link, so it stays in the row text. If the game does not confirm the quality, the old preview is used.

## 0.1.0

- First MVP: wizard, build export, companion, OpenRouter sign-in, AI advice window.
