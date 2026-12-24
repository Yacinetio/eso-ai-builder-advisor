# ESOUI listing: what to enter

Upload at <https://www.esoui.com/downloads/> → **Upload AddOn** (account with a verified email needed). Minion shows the addon after ESOUI approves it.

## Files to upload
- **File:** `release\AIBuildAdvisor-0.1.0.zip` (build it with `powershell -File scripts\package-addon.ps1`). One top folder `AIBuildAdvisor/`, matching the manifest name.
- **Images:** `docs\screenshots\*.png`. These come from the interactive preview, not the game: replace them with in-game captures before publishing if you can.

## Form fields

| Field | Value |
|---|---|
| Title | AI Build Advisor |
| Version | 0.1.0 (must equal `## Version:` in `AIBuildAdvisor.txt`) |
| Category | Build Utilities (or Miscellaneous) |
| Compatibility | The current game version(s): `APIVersion` in the manifest is `101047 101048`. Update it after each ESO patch |
| Required add-ons | None |
| Optional add-ons | LibAddonMenu-2.0 (adds the settings panel) |
| Licence | Choose one in the form. The repository has no LICENSE file yet: add one (for example MIT) first |
| Website / source | https://github.com/Yacinetio/eso-ai-builder-advisor |
| Bug reports | GitHub issues of the repository above |
| Donations (optional) | In-game: mail gold or send a Crown Store gift to @Garokt |
| Changes (first upload) | Initial release |

## Description (paste in the description box, BBCode)

```
[b]AI Build Advisor[/b] reviews your character (gear, sets, skills, passives, champion points, attributes, mundus and food) and gives you recommendations for your goal, inside the game. It also ships about 1,000 community builds you can compare with your character without any AI.

[size="4"][b]Works without anything else (no AI, no companion)[/b][/size]
[list]
[*]Character, Gear & Sets, Skills and Champion pages with full item and ability tooltips.
[*]Library: about 1,000 builds from eso-hub.com (used with ESO-Hub's permission), filtered by class, role, PvE/PvP and more. Each build links back to its guide on eso-hub.com.
[*]Compare any build with your character on every page (gear, skills, champion points) and see what you already have.
[*]Set names are clickable: hover for the game's tooltip, click to open it, Shift+click to link it in chat.
[*]Save up to 12 builds, export and import them as text codes, equip skills and champion stars again.
[*]Build Compare: two builds side by side with the differences highlighted.
[/list]

[size="4"][b]AI recommendations (needs the free companion app)[/b][/size]
[list]
[*]Pick a goal (damage, tank, heal...), a content type and how much change you accept.
[*]Analyze the whole build or only one tab (gear, skills, champion points, attributes).
[*]Every suggestion shows the expected gain and a "Why?" / "Alternative?" follow-up.
[*]Apply skill bar and champion star changes after two confirmations (refused in combat, with Undo). Gear is never swapped for you.
[/list]

[size="4"][b]Why a companion app?[/b][/size]
ESO addons cannot reach the internet. A small local program (Node.js) reads the addon's data, asks the AI provider you choose (OpenAI, Anthropic, Gemini, Ollama...) with your own API key, and writes the answer back. It starts by itself when you log in to your computer. The AI is optional: everything in the first list works without it.

[size="4"][b]Install[/b][/size]
[list=1]
[*]Install the addon with Minion (or unzip into Documents\Elder Scrolls Online\live\AddOns).
[*]Optional, for AI: install the companion from https://github.com/Yacinetio/eso-ai-builder-advisor (README: Install). Needs Node.js 20+.
[*]Type /aiba in game.
[/list]

[size="4"][b]Privacy[/b][/size]
Nothing is sent anywhere by the addon. The companion sends your character export (gear, sets, skills, champion points, attributes, stats, plus character name, class, race and level) only to the AI provider you configured. No account data, chat or friends are sent. The API key stays on your PC and the local server only listens on 127.0.0.1.

[size="4"][b]Support and ideas[/b][/size]
Open the Support tab in the addon (/aiba support), or use GitHub issues. Tips are optional: mail gold or a Crown Store gift to @Garokt.
```

## Before you click Submit
1. Add a LICENSE file to the repository.
2. `cd companion; npm test; npm run check:lua` pass.
3. Version in the form = manifest version = `companion/package.json`.
4. Credit ESO-Hub in the description (done above) and keep the "by author (eso-hub.com)" lines in the addon.
5. Re-build the zip after any addon change; the committed zip is only a snapshot.

## Updating later
Bump `## Version:` and `## AddOnVersion:` in the manifest, move the CHANGELOG entries under the new version, rebuild the zip, and upload it with "Update AddOn" on the ESOUI page. See `docs\RELEASING.md`.
