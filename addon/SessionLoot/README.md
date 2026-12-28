# Session Loot

A separate ESO add-on for recording your own loot and the group loot events the game exposes. It does not require Deal Radar, a server, or other players to install it.

## Install and start

**Easiest:** double-click `Install.bat` in this folder. It finds your Documents folder and copies the add-on into `Documents\Elder Scrolls Online\live\AddOns\SessionLoot`. Manual install: copy the `SessionLoot` folder there yourself.

Then enable **Session Loot** in the ESO Add-Ons menu (or type `/reloadui` if you are already in game). Install Tamriel Trade Centre and keep its price data up to date if you want prices; the tracker works without TTC, but prices will be unknown.

Click the round **loot button** at the right edge of the screen (drag it anywhere), or type `/sloot` (or `/sessionloot`), then press **Start**. A new install starts paused. The button has a green dot while recording and an amber dot while paused; hover it for a summary.

**Pause** stops recording and **Resume** continues the same session. **Stop** ends the run and saves it to History, but the session stays on screen (state STOPPED, timer frozen) so you can keep reading it. Press **New session** (the Start button) to begin a fresh one, or **Discard session** (second click to confirm) to clear it without starting. Discard on a running session does not save it. The session and recording state persist across UI reloads and logouts.

The session timer counts elapsed wall-clock time while recording is on and stops while paused. It continues across reloads and while logged out, so pause before logging out if you want to exclude that time. Pause and Resume keep the timer; Discard clears it, and so does starting a new session after Stop.

## History

**Stop** does not throw the loot away: the run is saved to History and also stays on screen. Press **History** in the window header to see your saved runs (date, duration, drops, items and value; the last 25 are kept).

- **View** opens a saved run in the normal loot table, read only, with the same sorting, search and filters. Press **Back to live session** to return.
- **Delete** removes one saved run. **Clear history** removes all of them (click twice to confirm).

## Settings

Press **Settings** in the window header (or type `/sloot settings`). Changes apply immediately.

- **Show the loot button**: hide or show the screen button. `/sloot icon` does the same from chat.
- **Start recording at login**: resume recording automatically, so you never forget to press Start.
- **Item link in whispers**: whispers mention the item, or open empty.
- **Window size** (70-130%) and **Window opacity** (50-100%).
- **Loot button position**: put the button back at the screen edge if you lose it.

If LibAddonMenu-2.0 is installed, the same options are also in the game's Settings > Add-Ons > Session Loot.

## Using the window

- The table scrolls with the **mouse wheel** or by dragging the scroll bar on its right; there are no pages. Click a **column title** (Item, Qty, Looter, TTC avg, Value, When) to sort by it, and click it again to reverse the order. The default is newest first.
- Search by item or looter. The **Looter** drop-down picks Everyone, Only me, Team only, or one specific player. **Quality** and **Min price** are chips you click to cycle. **Stack items** merges identical items into one row per looter (summed quantity, newest time). Hover an item for its tooltip.
- **Hide** hides a teammate's rows locally; **Unhide all** restores them. It does not delete their loot or change the overall totals.
- **Whisper** opens an unsent message to a looter. Review and send the message yourself.
- **My loot** and **All loot** are totals for the full session; **Shown** is the filtered total. All use TTC's average unit price multiplied by quantity. Unpriced quantities are shown separately and excluded, not treated as known zero-value items; `--` means no price is known. Prices are estimates from the local TTC data and can be stale or missing; bound items are not necessarily saleable.

## Key bindings

Set your keys in the game menu > **Controls > Keybindings > Session Loot** (the Settings page has a **Set keys** button that opens the game menu and shows the current keys). Two actions are available: open / close the window, and start / pause recording. They are not bound by default, so they never clash with your other keys.

## Support

Press **Support** in the window header (or type `/sloot support`). It lets you mail gold or send a Crown Store gift to **@Garokt**, or mail an idea or bug report. It is entirely optional.

## Important limitations

ESO decides which loot events are available to your client. Group loot may be incomplete due to game rules, distance, loot type, or other restrictions; this is not a synchronized or shared session, and it cannot retrieve events that your client did not receive. Only item loot events with an item link are recorded; currency, quest items, and non-item rewards are not tracked. A teammate's character name is used if their account name cannot be resolved from the current group.

The interface uses the keyboard UI. This add-on has not yet been verified in a live ESO client.

## Development

With Python and `lupa` installed, run the simulated ESO tests from the directory containing `SessionLoot`:

```powershell
python -c "from lupa import LuaRuntime; LuaRuntime().execute(open('SessionLoot/tests/SessionLootTests.lua', encoding='utf-8').read())"
```
