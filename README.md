# AI Build Advisor for The Elder Scrolls Online

Also included: [Session Loot](addon/SessionLoot/README.md), a separate add-on for tracking loot sessions and visible group loot.

Review your character in game and ask an AI how to improve it for your goal.

1. Press **Connect AI** in the addon. Your browser opens the provider's sign-in page (OpenRouter OAuth PKCE). The addon then shows **Connected**.
2. Browse your build by category: **Character**, **Gear & Sets**, **Skills**, **Champion**.
3. In **Build Advisor**, pick a goal (DPS / Tank / Healer / Hybrid), the content you play, and how much you are willing to change:
   - **Fine-tune**: keep everything, small swaps only.
   - **Rework**: swap a set or a few skills.
   - **Full rebuild**: anything goes.
4. Press **Analyze my build**. The companion app sends your build to the AI.
5. Read the results in **AI Advice**:
   - suggestions are color-coded by priority, filterable by category, and can be ticked off as you apply them;
   - each suggestion shows **current → change to** and the reason.
6. Open **Compare** to see your current build next to the recommended one: a stats table (before, now, and the AI's estimate after the changes, with the difference) and every suggestion as current → recommended with its applied state. It also lists what you changed in game since the analysis (sets, bar skills, champion stars, gear) and marks suggestions whose recommended item shows up in that list as "detected in game". The "after" numbers are rough AI estimates, never game values; "before" comes straight from your export.
7. **Apply to your character** (on the Compare tab): when the AI proposes skill-bar and champion-star changes, one button slots them for you. You confirm twice (what changes, then "Are you sure?"), it is blocked in combat, and **Undo last apply** puts the previous skills and stars back. Only skills you own and stars with enough points can be slotted. Gear, sets and spending points stay manual.

### Gear page

Equipped items with weight (light/medium/heavy), type, trait, enchantment (with charges), armor rating or weapon power, condition, required level and crafted flag, plus set progress bars with bonus lines (active bonuses in green) and a summary of armor weights, missing traits and missing enchantments.

### Builds and Build Compare (no AI needed)

- **Builds** (`/aiba builds`): save your current gear, skill bars and champion stars under a name (up to 12). Each saved build can be equipped again (skills and stars, with the same double confirmation), updated, exported as a text code (`AIBA1:...`) or deleted. Paste one or several codes (or a JSON build list) into the import box to add builds from friends; imports are validated and size-limited, and duplicate names get a number.
- **Build Compare** (`/aiba versus`): pick any two saved or imported builds, or your current character, and see gear (slot by slot), sets, both skill bars and champion stars side by side. Rows that differ are highlighted, with a total count of differences, plus a Stats table when both builds have stats.
- **Library** (`/aiba library`): about 1,000 builds from eso-hub.com ship inside the addon (with ESO-Hub's permission) and are refreshed every week, so you get new ones just by updating the addon. Filter by class, role, PvE/PvP and subclassing, search, sort by **Closest to my build**, then **Compare with me**. No AI or companion needed. It is also a shared build database. Builds are JSON with gear, skills, champion stars, attributes, combat stats, mundus and food, never your character name. Run `aiba library sync` to download the community catalog, `/reloadui`, then browse by class and add a build to your saved ones or compare it with your character. Share your own with `aiba library add`. See [library/README.md](library/README.md). The page also links to the build guides on eso-hub.com; copy one into the Builds page's **Text template** and press **Import builds** to compare it with your character without AI.
```
┌──────────── ESO client ────────────┐         ┌──────── Companion (Node) ────────┐
│ AIBuildAdvisor addon (Lua)         │         │ aiba watch                       │
│  Collector → SavedVariables ───────┼──file──▶│  reads request ─▶ AI provider    │
│  UI  ◀── Data/Response.lua ◀───────┼──file───┤  writes response                 │
│  Connect AI → browser ─────────────┼──http──▶│  localhost:47823 OAuth PKCE      │
└────────────────────────────────────┘         └──────────────────────────────────┘
```

ESO addons cannot make network calls. A small companion app on your PC therefore does the AI work. Data moves through files, and the UI reloads briefly when you send a build and when you load the results. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

**Try it first:** open [docs/preview/index.html](docs/preview/index.html) in a browser for a clickable demo of every page (sample data, no install). See [docs/preview/README.md](docs/preview/README.md).

## Install

Requirements: ESO on PC/Mac, [Node.js](https://nodejs.org) 20 or newer, and Git (or download the repository as a ZIP).

### Step by step (Windows)

1. **Get the code**
   ```powershell
   git clone https://github.com/Yacinetio/eso-ai-builder-advisor.git
   cd eso-ai-builder-advisor
   ```
2. **Start ESO once.** Launch the game, get to the character select screen, then quit. This creates `Documents\Elder Scrolls Online\live` (or `liveeu` on the EU server). If this folder does not exist, step 4 fails with "ESO folder not found".
3. **Build the companion.** Open PowerShell in the `companion` folder (not the repository root):
   ```powershell
   cd companion
   npm install
   npm run build
   npm link
   ```
   If you skip `npm link`, replace `aiba` with `node dist\src\cli.js` in every command below.
4. **Install the addon into ESO.** This copies `addon\AIBuildAdvisor` to `Documents\Elder Scrolls Online\live\AddOns` for you; you do not copy anything by hand.
   ```powershell
   aiba install-addon
   aiba doctor
   ```
   `doctor` prints the folders it found and the connection state. If ESO is in a non-standard place, pass it: `aiba install-addon --eso-dir "C:\path\to\Elder Scrolls Online\live"`.
5. **Connect an AI.** Either run `aiba connect` (OpenRouter sign-in in your browser), or set a key before starting the companion, for example `$env:OPENAI_API_KEY = "..."`, `ANTHROPIC_API_KEY` or `GEMINI_API_KEY`. A local Ollama needs no key (`$env:AIBA_PROVIDER = "ollama"`).
6. **The companion starts by itself.** Step 4 also made it start every time you log in to your computer (a hidden background process, no window), and started it right now. You never run `aiba watch` by hand. It writes `companion.log` in `%APPDATA%\eso-ai-build-advisor`, and `aiba autostart off` turns it off (`aiba autostart on` turns it back on, `aiba install-addon --no-autostart` skips it). Run `aiba watch` yourself only if you want to see its output.
7. **Enable the addon in game.** Open **AddOns**, tick **AI Build Advisor** (and "Allow out of date addons" if the addon is marked out of date), then log in to a character.
8. **Open it:**
   - type `/aiba`,
   - or bind a key under *Controls → AI Build Advisor*,
   - or click the floating launcher button (hide or show it with the **Icon** button at the top right of the window, or `/aiba launcher`).
9. **Analyze.** On the Advisor page press **Analyze**. The UI reloads briefly to hand the build to the companion, and again to load the advice. Results appear on the AI Advice and Compare pages.
10. **Optional, ready-made builds:** run `aiba library eso-hub` (top builds of every class from eso-hub.com, a few minutes the first time) and/or `aiba library sync` (community builds), type `/reloadui`, then open the **Library** page (`/aiba library`).
11. **Optional, reagent map:** just harvest plants as usual. The **Reagents** page (`/aiba reagents`) shows where each alchemy reagent is most common, from your own pickups, and can pin the best spots on the world map. No companion needed.

To update later: `git pull`, `npm run build` in `companion`, then `aiba update-addon`, and `/reloadui` in game.

On macOS the steps are the same, with the ESO folder under `~/Documents/Elder Scrolls Online/live` (pass `--eso-dir` if it is not found).

### Companion commands

| Command | What it does |
|---|---|
| `aiba watch` | Runs the local auth server and answers analysis requests for every ESO server found (live, liveeu, pts). Started for you at login after `install-addon`; says so and exits if it is already running |
| `aiba autostart [on\|off\|status]` | Starts the companion by itself when you log in (Windows Startup folder, macOS LaunchAgent, Linux autostart). `install-addon` turns it on; `update-addon` refreshes it if it is on |
| `aiba connect` / `aiba disconnect` | Connects or disconnects OpenRouter from the terminal |
| `aiba analyze [--force]` | Answers the latest request once |
| `aiba install-addon` | Installs the addon in every ESO folder (keeps your Data files) |
| `aiba update-addon` | Updates an installed addon to the bundled version and shows old → new |
| `aiba history [name]` | Lists a character's recorded analyses and what changed between them |
| `aiba export [name] [--out file]` | Writes the latest analysis as shareable Markdown |
| `aiba doctor` | Shows the detected folders and connection state |
| `aiba library sync` | Downloads the community builds and publishes them to the addon's Library page |
| `aiba library eso-hub` | Imports the top builds of every class from eso-hub.com (with ESO-Hub's permission) into the Library; `--class <name>` for one class, `--force` to download again |
| `aiba library add [--name n] [--author a] [--notes t] [--tags a,b] [--build saved]` | Turns your latest export (or a saved build) into a shareable build file, without your character name |
| `aiba library import <file>` | Adds builds from a file or share code to your library |
| `aiba library list`, `export [--out file]` | Lists your library, or writes it as one JSON file the in-game import box accepts |
| `aiba library index <folder>` | Validates a folder of build files and writes `index.json` (for contributors) |

Analyses are recorded per character in the config folder (`history/<name>.json`, newest 50). Nothing is uploaded.

Options:
- `--eso-dir <dir>`: serve only this ESO folder, e.g. `...\Elder Scrolls Online\liveeu`. Without it, all detected servers are served.
- `--model <id>`: the model to use, default `openrouter/auto`.
- `--port <n>`: the local server port, default `47823`.

Environment variables:
- `AIBA_ESO_DIR`, `AIBA_MODEL`, `AIBA_PORT`: same as the options above.
- `AIBA_PROVIDER` (`openai`, `anthropic`, `gemini` or `ollama`): pick a provider explicitly. Without it, a set `OPENAI_API_KEY`, `ANTHROPIC_API_KEY` or `GEMINI_API_KEY` is used when you are not signed in to OpenRouter. Each provider has its own default model unless you pass `--model`.
- `OLLAMA_HOST`: address of a local Ollama (default `http://localhost:11434`; no key needed).
- `AIBA_BASE_URL` + `AIBA_API_KEY`: any other OpenAI-compatible endpoint, such as LM Studio.

### In-game commands

| Command | Opens or does |
|---|---|
| `/aiba` | Toggle the window |
| `/aiba character`, `gear`, `skills`, `champion`, `advice`, `compare`, `builds`, `versus`, `library` | Open that page |
| `/aiba connect` | Start the AI sign-in |
| `/aiba analyze` | Send the build with the saved preferences |
| `/aiba launcher` | Show or hide the floating button |
| `/aiba settings` | Open the settings panel (needs the optional LibAddonMenu-2.0 addon) |

## Privacy

- The data sent is your character export only:
  - gear, sets, skills, passives, champion points, attributes, stats and buffs;
  - character name, class, race and level.
- No account data, chat or friends are sent.
- The API key stays in `%APPDATA%\eso-ai-build-advisor\credentials.json` on your PC and is billed to your own OpenRouter account.
- The local server only listens on `127.0.0.1` / `::1`.

## Development

```powershell
cd companion
npm test            # unit tests + headless end-to-end test of the addon UI (fengari Lua VM + strict ESO API mock)
npm run check:lua   # Lua 5.1 syntax check and global-leak check for the addon
```

Project layout:
- `addon/AIBuildAdvisor`: the ESO addon.
- `companion/src`: the companion CLI.
- `companion/test/esoMock`: the ESO API mock used by the tests.

The eso-hub builds in `addon/AIBuildAdvisor/Bundled/EsoHubBuilds.lua` are generated by `node dist/src/cli.js library eso-hub --bundle`. The **Refresh eso-hub builds** workflow runs it every Monday (or by hand from the Actions tab), keeps its download cache in `library/esohub.cache.json` so only new builds are fetched, commits the changes and publishes an addon zip release.

The plan is in [ROADMAP.md](ROADMAP.md).

> AI advice can be wrong or outdated after balance patches. This project is not affiliated with ZeniMax Online Studios or Bethesda.
