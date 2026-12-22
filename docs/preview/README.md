# Interactive preview

A clickable demo of the whole AI Build Advisor window (all 9 pages) so you can try the flows before touching the game.

It is a **single static file** (`index.html`) with sample data. It needs no install, no server, no internet, and it does not talk to ESO or any AI.

## Run it

### Option 1: double-click (easiest)
1. Open the folder `docs\preview`.
2. Double-click `index.html`. It opens in your default browser.

### Option 2: from a terminal
From the repository root:

```powershell
Start-Process .\docs\preview\index.html
```

### Option 3: local web server (optional)
Only needed if your browser blocks local files.

```powershell
cd docs\preview
python -m http.server 8080
```

Then open <http://localhost:8080>.

Any modern browser works (Edge, Chrome, Firefox). The window scales to fit your screen.

## What to try

| Step | Where | What happens |
|------|-------|--------------|
| 1 | **Advisor** | Pick goal, content and change level, then **Analyze my build**. After about 3 seconds you land on AI Advice (a "New" badge appears if you stay elsewhere). |
| 2 | **AI Advice** | Filter by category, tick suggestions as done, **Hide done**, press **Why?** or **Alternative?**. |
| 3 | **Compare** | See stats before and after, then **Apply N changes**. Two popups ask for confirmation. Afterwards **Undo last apply** appears. |
| 4 | **Character**, **Gear & Sets**, **Skills**, **Champion** | Read-only views of the sample character. Skills and Champion change after you apply. |
| 5 | **Builds** | **Save build**, **Update**, **Delete**, **Equip skills & stars**. **Export** fills the code box, **Export all** exports every build. Paste codes, a JSON build list, or a build written as text (**Text template**) and press **Import builds**. |
| 6 | **Build Compare** | Choose build A and build B (or "Current character"). Differences are highlighted in gold, with a difference count. No AI needed. |

Extra controls in the top bar:
- **Simulate "in combat"**: tick it, then try Apply or Equip. The change is refused, like in the real game.
- **Reset demo**: restores the sample data.
- **Esc** closes any popup.

## Notes
- All data is fake (a Dragonknight, level 50, CP 1850). Nothing is saved: refreshing the page also resets it.
- The real addon follows the same flows, but runs inside ESO. See the main [README](../../README.md) for installing the addon and companion.
- Share codes here use the `AIBA1:` prefix like the addon, but the sample data fields are simplified, so do not expect to paste them into the real game.
