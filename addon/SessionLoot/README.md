# Session Loot

A separate ESO add-on for recording your own loot and the group loot events the game exposes. It does not require Deal Radar, a server, or other players to install it.

## Install and start

Copy the `SessionLoot` folder into `Documents\Elder Scrolls Online\live\AddOns\`. Install Tamriel Trade Centre and keep its price data up to date if you want prices; the tracker works without TTC, but prices will be unknown. Enable the add-on in ESO, type `/sessionloot` (or `/sloot`) and press **Start / Resume**. A new install starts paused.

**Pause** stops recording without clearing the session. **Reset session** requires a second click and clears the local session and pauses recording; press **Start / Resume** to start a new one. The session and recording state persist across UI reloads and logouts.

The session timer counts elapsed wall-clock time while recording is on and stops while paused. It continues across reloads and while logged out, so pause before logging out if you want to exclude that time. Reset clears the timer.

## Using the window

- Search by item or looter, cycle the looter selector through everyone, yourself, the team, or an individual, and use the minimum quality and unit-price filters. Use Previous/Next for more results. Hover an item for its tooltip.
- **Hide** hides a teammate's rows locally; **Unhide all** restores them. It does not delete their loot or change the overall totals.
- **Whisper** opens an unsent message to a looter. Toggle **Whisper: item link** to include the item link or open an empty whisper. Review and send the message yourself.
- **My loot** and **All** are totals for the full session; **Shown** is the filtered total. All use TTC's average unit price multiplied by quantity. Unpriced quantities are shown separately and excluded, not treated as known zero-value items. Prices are estimates from the local TTC data and can be stale or missing; bound items are not necessarily saleable.

## Important limitations

ESO decides which loot events are available to your client. Group loot may be incomplete due to game rules, distance, loot type, or other restrictions; this is not a synchronized or shared session, and it cannot retrieve events that your client did not receive. Only item loot events with an item link are recorded; currency, quest items, and non-item rewards are not tracked. A teammate's character name is used if their account name cannot be resolved from the current group.

The interface uses the keyboard UI. This add-on has not yet been verified in a live ESO client.

## Development

With Python and `lupa` installed, run the simulated ESO tests from the directory containing `SessionLoot`:

```powershell
python -c "from lupa import LuaRuntime; LuaRuntime().execute(open('SessionLoot/tests/SessionLootTests.lua', encoding='utf-8').read())"
```
