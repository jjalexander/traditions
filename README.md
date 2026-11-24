# Traditions â€” an Odin-native Cultures recreation



Traditions is intended as a Julius-style engine for Cultures (2000): the game

logic and presentation are implemented in Odin, while a legally obtained

original installation supplies proprietary data at runtime. No original assets

are bundled.



```sh

mkdir -p bin

odin build src -collection:traditions=src -out:bin/traditions.exe

odin test src/cultures

./bin/traditions.exe --game "D:/GOG Games/Cultures" --check
./bin/traditions.exe --game "D:/GOG Games/Cultures"                   # Main, Singleplayer, Tutorial menus
./bin/traditions.exe --game "D:/GOG Games/Cultures" --gui-all-screens # full GUI inspector
./bin/traditions.exe --game "D:/GOG Games/Cultures" --vsync           # tear-free presentation (VSync is off by default)
./bin/traditions.exe --game "D:/GOG Games/Cultures" --smoke-test menus     # Main -> Singleplayer -> Tutorial -> back
./bin/traditions.exe --game "D:/GOG Games/Cultures" --smoke-test game      # mission: select a creature, order it to walk

```



In a mission: double-click a scenario row to start it, **left-click a creature to
select it** (empty ground clears the selection), **right-click a cell to send it
there**, WASD or right-drag to pan, the wheel to zoom, Home to recentre and Escape
to go back a screen. The selection ring, the walk animation and its facing all
come from the mission layer, not from window coordinates.

See `docs/ODIN_FOUNDATION.md` for architecture, viewer controls, and

diagnostics, and `docs/VISUAL_PARITY.md` for the current comparison checklist

against the original game. This is an engine foundation, not a playable

recreation.



# Format Documentation



- `CULTURES_CDF_FORMAT.md` - `remaptables.cdf` and other compiled CDF tables

- `CULTURES_GRAPHICS_FORMAT.md` - BMD packed/masked sprites, row entries, palettes, GUI style palettes

- `CULTURES_MAP_FORMAT.md` - map versions 11/12, layers, placements, projection, elevation, transitions

- `CULTURES_MISSION_FORMAT.md` - mission scripts (`*_a.cif`), house/creature placement, walk-data animations

- `CULTURES_UI_FORMAT.md` - GUI layouts, language tables, fonts, hotspots, bitmap-button states



Installed-data diagnostics live in `tools/probes/` (`tools/probes/README.md`);

they read a `--game` installation at runtime and never bundle original data.



# Project Documentation



## Work History



- Some work has been done in the following locations:

  - `C:\Users\jj\.t3\worktrees\survival-test\t3-bafc193b`

  - `H:\Rust Projects\survival-test`



These directories contain previous Rust code and related files that were part of earlier development efforts.

