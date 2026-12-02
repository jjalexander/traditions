# Traditions — an Odin-native Cultures recreation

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
./bin/traditions.exe --game "D:/GOG Games/Cultures" --smoke-test game      # mission: select a creature, order it to walk, drive the job system; the lobby's all-computer game
```

**Headless games.** `--autoplay MAP --minutes N --seed S --ai script` plays a mission with no
window, every player a computer, as fast as the processor allows: its simulation steps run back
to back with no clock (the window's game speed stops at x16). For those runs build with
`-o:speed`. The default build is about ten times slower (f_005, seed 1, 30 game minutes: 6.9 s
real, 4.4 game minutes a second, against 0.3-0.5 for the default build over longer runs):

```sh
odin build src -collection:traditions=src -out:bin/traditions-fast.exe -o:speed
./bin/traditions-fast.exe --game "D:/GOG Games/Cultures" --autoplay data_m/f_005.map --minutes 240 --seed 1 --ai script
```

Several runs can go side by side, one per processor core.

Double-click a tutorial row to start it. A double-click on a beginner scenario or a
free game opens the **lobby** (player selection): one row per player of the
mission; click a row's icon to switch it between Human (helmet) and Computer, at
most one Human. With every row Computer you watch the computer (the rule script
`config/ai/default.per`) play
every tribe. The crossed swords start the game, the signpost or Escape goes back
(CULTURES_UI_FORMAT.md, "Lobby"; docs/AI.md).

In a mission: **left-click a creature or
a building to select it** (empty ground clears the selection; a creature in
front of a building wins), **right-click a cell to send the selected creature
there** (another player's settler, or anything behind the chart, takes no
order; a right-click on a creature never sends anyone walking: it selects your
own, has a selected soldier attack an enemy, and otherwise does nothing), WASD or right-drag to pan, the wheel to zoom, Home to recentre, `+`/`-`
to change the game speed (x0.25 to x16, Backspace back to x1), Space or Pause to pause and
resume (a win pauses the game; Space runs it on), `G` to
show each house's footprint, clear ring and door, and in grey the ground that is
not buildable (water, cliffs), `F9` to switch the map's pixel art
between sharp (even square pixels, the default) and smooth (stair steps drawn as
diagonals), the HUD's toggles at the top left (click them, or press `M`, `P`
and `I`) to hide or show its three panels: Military (each faction's living
archers, swordsmen and spearmen, each by rank I, II and III, and the total; your
row in yellow), Civilians (each faction's living men, women and children) and
Goods (every good each faction has stored in its houses), `F7` (or its toggle)
for the People list at the top right: one faction's people with their trade,
workplace, what they are doing, food, sleep and life, filtered by faction, type
(men, women, children, soldiers), trade (click a row's trade; the trade chip
clears it) and defect (single, unemployed, homeless, hungry, childless, bonus
points), as the original's list of characters; a click on a row selects that
person, closes the list and centres the view on them,
and Escape to go back a
screen. A selected creature shows the original's heart above its head; a
selected building has no marker, its sprite pulses in brightness instead. The
heart, the walk animation and its facing all come from the mission layer, not
from window coordinates.

A selected settler gets the original's settler window, drawn from the game's own
art, in the bottom-right corner. **Right-clicking one of your settlers opens his
command ring**: Go to, Assign workplace, Detach workplace and Change profession.
Go to and Assign workplace then wait for a left-click on the map or on a house;
a right-click gives them up. `B` opens Change Trade at the mouse (click a row),
`E` waits for a workplace or school, `1`-`4` (or the window's `+` buttons) spend
a bonus point and `F8` opens the technology chart. Escape closes the chart, the
list, a waiting command or the ring first (see `docs/JOB_SYSTEM.md`).

A selected building gets the original's house window in the same corner: a live
view of the house (click it, or the jump button, to centre the map there), its
name and the people working, studying or staying in it. Point at a figure for
the name and trade; click one of your own people to select them. Your storage
also shows its capacity. A school lists the trades it teaches (the wheel or the
arrows scroll it). The close box or Escape closes the window and clears the
selection.

**Peace treaty.** For the first 30 game minutes nobody can attack anybody,
you included; the time left shows at the top of the screen
(`config/combat.yaml`, `peace_minutes`). After it the computer players attack
whoever they think they can beat. Set `peace_soldiers` instead to keep the
peace until one player has that many soldiers (or start the game, or autoplay, with
`--truce-soldiers N`).

**Soldiers.** Assign a man (not a carrier) or a soldier to a barracks to send
him in; its house window then offers the rows his kit allows. A bow and a tunic
make an Archer I, a sword and iron armour a Swordsman I, a spear and leather
armour a Spearman I. Two gold raise a soldier one rank, up to III. Beer and
Leave are rows too. Assign an archer to your finished tower or headquarters to
station him there. He shoots at enemies within the house's view, and comes out
only to eat and sleep. Detach workplace takes him out.

**Game-state API.** Start the game (or an autoplay run) with `--api PORT` and
it answers read-only JSON on `http://127.0.0.1:PORT/`: `/state` for the time,
the truce and each player's people, soldiers, food and hostility, `/player/N`
for his goods, houses and sites, `/player/N/settlers` for each settler. See
`docs/API.md`.

See `docs/ODIN_FOUNDATION.md` for architecture, viewer controls, and
diagnostics, `docs/JOB_SYSTEM.md` for the trades and workplaces, `docs/GAME_RULES.md` for the
original's rules gathered from survival-test, and
`docs/VISUAL_PARITY.md` for the current comparison checklist against the
original game. This is an engine foundation, not a playable recreation.

# Format Documentation

- `CULTURES_CDF_FORMAT.md` - `remaptables.cdf` and other compiled CDF tables
- `CULTURES_GRAPHICS_FORMAT.md` - BMD packed/masked sprites, row entries, palettes, GUI style palettes
- `CULTURES_HOUSE_FORMAT.md` - house doors, footprints (`BaseArea`) and clear rings (`ExtendedArea`), the map grid, and the original's in-game projection (14/32/1.2) the engine uses
- `CULTURES_MAP_FORMAT.md` - map versions 11/12, layers, placements, transitions
- `CULTURES_MISSION_FORMAT.md` - mission scripts (`*_a.cif`), house/creature placement, walk-data animations
- `CULTURES_UI_FORMAT.md` - GUI layouts, language tables, fonts, hotspots, bitmap-button states

Installed-data diagnostics live in `tools/probes/` (`tools/probes/README.md`);
they read a `--game` installation at runtime and never bundle original data.

# Project History

The project grew out of survival-test (`H:\Rust Projects\survival-test`), a
Rust/Bevy survival game that had begun recreating Cultures. Only its
language-agnostic Cultures research notes came over, in `claudedocs/`. The Rust
prototype, its data tables, its Python format readers and their history stay in
survival-test (branches `main`, `cultures-mechanics`, `feature/two-d-sprites`).
Where the notes name `survival_sim`, the Bevy HUD or `tools/*.py`, they describe
that repository. The format findings were first established with those Python
readers; `--check` reproduces their corpus totals with the Odin readers.

Some earlier work also lives in these locations:

- `C:\Users\jj\.t3\worktrees\survival-test\t3-bafc193b`
- `H:\Rust Projects\survival-test`
