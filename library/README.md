# Community build library

Builds shared by players, as plain JSON files. The companion downloads `index.json` and the addon shows the builds on its **Library** page, where one click copies a build to your saved builds (or compares it with your current character).

## Use it

```powershell
aiba library sync      # download the community builds and publish them to the addon
aiba library eso-hub   # import the top builds of every class from eso-hub.com (credited, with an Open guide link)
```

Then type `/reloadui` in game and open **Library** (or `/aiba library`).

The eso-hub builds already ship with the addon and are refreshed weekly by a GitHub Action, so `aiba library eso-hub` is only needed to get builds added since your last addon update.

Nothing is changed on your character when you add a build. Use **Equip skills & stars** on the Builds page for that, which asks for confirmation twice.

## Share your own build

1. In game, press **Analyze** once (or save a build on the **Builds** page), then `/reloadui`.
2. Run:

   ```powershell
   aiba library add --name "Stam DK Trial" --author "YourName" --notes "Why it works" --tags stamina,pve
   # or, for a build saved on the Builds page:
   aiba library add --build "Trial DPS" --author "YourName"
   ```

   This writes a JSON file under your companion config folder (`library/`) and publishes it to your own Library page. It holds the class, level, champion points, gear (set, trait, enchantment, weight), sets, skill bars, champion stars, attributes, combat stats, mundus and food. **Your character name is never included.** When you analyzed the build, the AI's archetype and summary are added too.
3. Send the file to a friend. They can run `aiba library import file.json`, or paste its contents into the in-game **Builds** page and press **Import builds**.

Without the companion, the in-game **Export** button gives a share code (`AIBA1:...`) with the same data.

### Add it to the community library

1. Put your file in `library/builds/` (one build per file, any file name).
2. Run `npm run build` in `companion/`, then:

   ```powershell
   node dist/src/cli.js library index ../library/builds
   ```

   This checks the files (author, at least one skill, no duplicates) and rewrites `library/index.json`.
3. Open a pull request with your build file and the updated `index.json`. CI repeats the check.

## File format

One JSON object per build (or an array of them). Only the fields below are kept; everything else is dropped when the file is read, in the companion and again in the addon.

| Field | Type | Limit |
|-------|------|-------|
| `name` (required) | text | 120 characters |
| `author` | text | 60 |
| `notes`, `summary` | text | 400 |
| `goal`, `content` | text (`dps`, `tank`, `healer`, `trial`, `dungeon`...) | 24 |
| `archetype` | text | 80 |
| `tags` | list of text | 6 tags, 24 characters each |
| `class`, `mundus`, `food` | text | 120 / 60 / 80 |
| `level`, `championPoints` | whole number | 0-100 / 0-100000 |
| `attributes` | `{ health, magicka, stamina }` | 0-64 each |
| `stats` | `{ maxHealth, weaponDamage, ... }` numbers | 24 entries |
| `gear` | `{ slot, name, set, trait, enchant, armorType, weaponType }` | 16 items |
| `sets` | `{ name, equipped, max }` | 10 sets |
| `skillBars` | `{ front: [{ slot, name }], back: [...] }`, slots 3-8 | 6 per bar |
| `champion` | `[{ slot, name }]`, slots 1-12 | 12 stars |

See [`builds/example-stamina-dragonknight.json`](builds/example-stamina-dragonknight.json).

## Trust and privacy

- Files are data only: the addon never runs code from them.
- `aiba library sync` only downloads. It sends nothing about you.
- The URL can be changed with `--url` or `AIBA_LIBRARY_URL` (https only), for example to follow a friend's own library.
