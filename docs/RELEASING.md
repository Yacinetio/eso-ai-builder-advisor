# Release checklist

## For every ESO update (APIVersion bump)

1. Check the new API version on the UESP "Add-on API version" page.
2. Update `## APIVersion:` in `addon/AIBuildAdvisor/AIBuildAdvisor.txt` (the current and the next PTS version).
3. Run `cd companion; npm test; npm run check:lua`.
4. Log in on a live client and verify the items listed as unverified in `ROADMAP.md` (collector functions, mundus/food detection, quickslot, companion, subclass, LAM options).
5. Watch the chat and `/script` errors for removed or renamed API functions; every collector call is wrapped in `pcall`, so failures show up as missing data.

## Releasing

1. Update `ADDON.version` in `AIBuildAdvisor.lua`, `## Version:` and `## AddOnVersion:` in the manifest, and the companion version in `companion/package.json`.
2. Move the Changelog entries from "Unreleased" to the new version.
3. Wait for CI to pass, or build the zip yourself with `powershell -File scripts\package-addon.ps1` (writes `release\AIBuildAdvisor-<version>.zip`, folder `AIBuildAdvisor/` at the top, `/` separators).
4. Upload the zip to ESOUI (Minion lists it from there) and create a GitHub release.
5. `docs\screenshots` holds the images for the ESOUI listing. They come from the interactive preview (`docs\preview`), not the game; replace them with in-game captures when you have them.
