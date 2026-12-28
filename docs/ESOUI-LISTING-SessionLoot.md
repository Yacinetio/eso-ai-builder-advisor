# ESOUI / Minion listing: Session Loot

Upload at <https://www.esoui.com/downloads/> → **Upload AddOn** (account with a verified email needed). Minion shows the addon after ESOUI approves it. The addon folder name, the manifest name and the zip's single top folder must all be `SessionLoot`.

## Files to upload
- **File:** `release\SessionLoot-0.5.1.zip`. Rebuild it after any change with `powershell -File scripts\package-addon.ps1 -Addon SessionLoot` (tests and `Install.bat` are left out automatically).
- **Images:** take in-game screenshots of the loot window, the History page and the Support page.

## Form fields

| Field | Value |
|---|---|
| Title | Session Loot |
| Version | 0.5.1 (must equal `## Version:` in `SessionLoot.txt`) |
| Category | Miscellaneous (or Inventory / Bags, Bank, Loot if offered) |
| Compatibility | Current game version; `## APIVersion:` is `101050`. Update it after each ESO patch |
| Required add-ons | None |
| Optional add-ons | Tamriel Trade Centre (prices), LibAddonMenu-2.0 (settings panel) |
| Licence | Choose one in the form (the repository has no LICENSE file yet) |
| Website / source | https://github.com/Yacinetio/eso-ai-builder-advisor (folder `addon/SessionLoot`) |
| Donations (optional) | In-game: mail gold or send a Crown Store gift to @Garokt |
| Changes (first upload) | Initial release |

## Description (BBCode)

```
[b]Session Loot[/b] tracks everything you and your group loot while you play and tells you what it is worth.

[size="4"][b]Features[/b][/size]
[list]
[*]Your loot, the group's loot and a "shown with filters" total, priced with Tamriel Trade Centre averages.
[*]Start, Pause and Stop. Stop saves the run to History and keeps it on screen; New session starts a fresh one, Discard throws it away.
[*]History of your last 25 runs, with view, delete and clear.
[*]Sort by item, quantity, looter, price, value or time. Scroll with the mouse wheel, no pages.
[*]Stack identical items per looter.
[*]Looter drop-down: everyone, only you, team only or one specific player.
[*]Search, quality and minimum price filters. Hover an item for its tooltip.
[*]Whisper a looter with one click (the message is only prepared, you send it).
[*]Draggable loot button, settings for scale and opacity, optional auto-start.
[/list]

[size="4"][b]Install[/b][/size]
Install with Minion, or unzip into Documents\Elder Scrolls Online\live\AddOns. Click the loot button or type /sloot, then press Start.

[size="4"][b]Notes[/b][/size]
Only loot the game reports is recorded. Prices are estimates; "--" means Tamriel Trade Centre has no price. Nothing is sent anywhere.

[size="4"][b]Support and ideas[/b][/size]
Open the Support tab (/sloot support). Tips are optional: mail gold or a Crown Store gift to @Garokt.
```

## Before you click Submit
1. `python -c "from lupa import LuaRuntime; LuaRuntime().execute(open('addon/SessionLoot/tests/SessionLootTests.lua', encoding='utf-8').read())"` prints "Session Loot tests passed".
2. Version in the form = `## Version:` in the manifest; `## AddOnVersion:` increases with every release.
3. Test once in the game (`/reloadui`), then rebuild the zip.

## Updating later
Bump `## Version:` and `## AddOnVersion:` in `SessionLoot.txt` and `VERSION` in `SessionLoot.lua`, rebuild the zip, and upload it with "Update AddOn" on the ESOUI page.
