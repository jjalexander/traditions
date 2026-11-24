# Cultures house ground: doors, footprints and clear rings

This records how the installed game declares the ground a house stands on and its door.
The facts were first read by survival-test's footprint tool (`H:\Rust Projects\survival-test`,
`tools/cultures_footprints.py`) and are re-checked here against `D:\GOG Games\Cultures` with
`tools/probes/house_footprints.odin`. `parse_landscape` reads `BaseArea` and `ExtendedArea`
into `Area_Run`s and `parse_houses` reads `EntryPoint`; `SpecialArea` is accepted unread. In a
mission, `G` shows every house's ground (`draw_house_ground`) as hexagonal tiles: red for the
footprint, yellow for the clear ring, green for the door. Nothing else uses them yet.

```sh
odin run tools/probes/house_footprints.odin -file -collection:traditions=src \
    -- --game "D:/GOG Games/Cultures" [house-name]
```

## Where the fields live

| File | Section | Field | Form |
|---|---|---|---|
| `data_v/ve_graphics/houses/houses.cif` | each house | `TempLandscape` | the landscape element the house is drawn as (matched without case: `hunter_tent` names `Hunter_Tent`) |
| same | each house | `EntryPoint` | `<x> <row>`: the door |
| `data_v/ve_graphics/landscape/landscapedefs.cif` | that element | `BaseArea` | `<first x> <row> <count>`, one line per row: the ground the house covers |
| same | that element | `ExtendedArea` | same form: the `BaseArea` plus a ring round it |
| same | that element | `SpecialArea` | same form: a few vertices, meaning unknown |

A line `BaseArea -1 2 4` covers the four vertices x = -1, 0, 1, 2 of row 2. The coordinates
are small (doors lie between x = -2 and 1, rows -1 to 8), so they are offsets from the house's
placement cell [A].

They lie on a triangle grid one map cell apart (32 px along a row, 14 px between rows) whose odd
rows, counted from the house's row, stand half a step right. The data shows it: the dwelling
tent's `ExtendedArea` rows -5 to 2 start at x = -1, -1, -2, -2, -3, -2, -2, -1, which in half steps
is -1, -2, -3, -4, -5, -4, -3, -2, straight diagonal sides; read with whole-step rows the sides
zigzag.

## One map grid

The offsets are cells of the map's own placement grid, which is the terrain triangle lattice
subdivided twice: even rows hold the terrain vertices and the midpoints between them, 32 px
apart; odd rows hold the midpoints of the slanted edges, 14 px lower and **half a cell (16 px)
right**. (Pixel sizes here are the original's in-game projection 14/32, which the engine now
uses; see "The original's grid". The half-cell rule holds in every projection.)
`map_cell_half_steps` gives a cell's column in half-cell steps, `2x + (y & 1)`, and
`map_cell_world`, `landscape_position`, picking and walks all use it. (The engine used to shift
odd rows a whole cell; that moved every odd-row creature and landscape object half a cell right.)

A footprint offset `(ox, oy)` of a house at `(x, y)` is the map cell

    X = x + ox + ((y & 1) & (oy & 1)),   Y = y + oy

so from an even row it adds straight on, and from an odd row its odd offset rows land one cell
further right. Each footprint keeps its shape on either row, and every tile of every house sits
on the same grid. survival-test placed its footprints with the same rule (`Drawing::place` in
`crates/survival_sim/src/placement.rs`).

The evidence, from all 45 installed maps (`tools/probes/placement_flags.odin`,
`tools/probes/ground_grid.odin`):

- The per-cell `sfgm` layer marks the ground landscape objects stand on. Over 122,621 placements
  with a `BaseArea`, bit 0 is set on 100.0% of the tiles on even offset rows for both anchor
  parities. On odd offset rows it is 100.0% only with the rule above: x + 0 for even-row anchors
  (61.5% at -1, 60.3% at +1) and x + 1 for odd-row anchors (61.6% at 0, 29.2% at -1). Ring tiles
  and the 9 house elements placed on odd rows in `nall` agree.
- Same-element placements on neighbouring rows are spread symmetrically about half a cell
  (about 2.4 million pairs each way): +half a cell, not a whole cell or 0.
- Every `SetHouse` in the 45 mission scripts (1,223 houses) is on an even row, so the old and new
  rules draw those houses identically; the change matters for creatures, landscape objects and
  any house on an odd row.

`draw_house_ground` places each tile by its own cell and lifts each corner by the terrain under
it (`map_ground_offset`, interpolated over the terrain triangle), so neighbouring tiles share
corners on any slope. It used to hang a house's whole sheet of tiles from the house's own
height, and since neighbouring houses stand at heights that differ by amounts other than a
row's height, their tiles fell between each other's rows. Each tile is a regular hexagon on the
ground, foreshortened like the map: 32 px wide, its tip 9.3 px and its side corners 4.7 px above
and below the cell (2/3 and 1/3 of a row). Over the c1_01 ship headquarters (cell 222,128) the footprint covers the hull
and the door sits at the front (`test-tmp/game-house-ground.png`); the Ragnarok - The Last Stand
base (`f_001`, start 74,116) shows neighbouring houses' tiles on one grid
(`test-tmp/game-last-stand-ground.png`).

House sprites still take their height from the nearest terrain vertex (`map_cell_world`), not
the interpolated surface, so on a slope a tile and its house can differ by a few pixels.

## The original's grid

These facts come from the original `Cultures.exe` itself (GOG "Build 227", 2001-06-21): its
disassembly, then the running game with `tools/original_grid` loaded. That DLL draws the
game's own grid over its frames.

The game computes a cell's position in two steps:

1. `0x40be15` maps a fine cell (x, y) to world pixels. It reads its parameters from the main
   view object `V = [[0x4bd834]] + 0x70`, each as a fixed-point number ×256:

       wx = half + round(x * xstep) + (half if y is odd)
       wy = round(y * ystep) - round(h(x, y) * efactor)

   Here half = xstep / 2, and h is the terrain height at the cell from `0x41ce00`. On even rows h
   is the vertex height itself (at vertices) or the mean of two vertices (at edge midpoints);
   the odd-row cases are the slanted-edge midpoints. Terrain vertex (c, r) is fine cell
   (2c + (r & 1), 2r).
2. `0x408b6d` subtracts the camera (`V+0x84`, `V+0x88`) and, at zoom level 1, doubles about the
   viewport centre.

So the original's grid is ours: odd rows stand half a cell right. It also lifts every cell by
the height interpolated over the terrain triangles; our terrain mesh and the ground tiles
(`map_ground_offset`) do the same, but `map_cell_world`, and so house, creature and landscape
sprites, still take the nearest vertex's height. The constant +half in x shifts the whole picture,
terrain included, and changes nothing relative. The running game confirms it: in The Last
Stand at the in-game view, cell 73,116 is drawn at (379, 283) and 73,117 at (395, 297),
16 px right and 14 px down (`grid_overlay.log`).

The spacing is not fixed. The view keeps a projection (row step, cell step, height factor),
and the game animates between projections:

| Projection | Row (fine) | Cell | Height | When |
|---|---:|---:|---:|---|
| `[defaultdisplaydefinition]` fallback (`0x4520e9`) | 19 | 34 | 1.2 | the view's starting value |
| in-game 0 | 20 | 36 | 0.9 | mouse wheel (`0x40fb02`) or a key command; seen only in the disassembly (injected wheel and key input did not switch it) |
| in-game 1 | 14 | 32 | 1.2 | chosen when a map opens (`0x43faac`: `push 1; call 0x40fbca`) |
| in-game 2 | 8.5 | 21 | 0.8 | — |
| in-game 3 | 3 | 4 | 0.3 | — |

The table is hard-coded at `0x452179` and read through `[0x4bd85c]`. When The Last Stand opens,
the view animates from 19/34/1.2 to in-game 1, and play continues at **14 px per row and 32 px
per cell**. Projecting The Last Stand's `SetHouse` cells through the live 14/32/1.2 view puts a
mark at the front of the base of every visible house in a plain frame from the game
(headquarters 74,116 at (411, 283), temple 80,128 at (603, 462)). Sprites are fixed-size pixel
art, so the projection decides where things stand, not their size.

The engine used to draw at the starting value 19/34/1.2, 1.36× taller and 1.06× wider per
cell than the game is played at, which spread the same houses much further apart down the
screen (`test-tmp/original-vs-engine-last-stand.png`). It now uses in-game 1
(`TERRAIN_HALF_HEIGHT` 14, `TERRAIN_HALF_WIDTH` 32, `TERRAIN_ELEVATION_FIXED` 307). Matching a
patch around each of eight Last Stand houses in a plain original frame against our render gives
the same offset for all eight, (-11, +91), with normalised cross-correlation 0.93 to 0.997 (0.76
for the potter's house at the frame edge) (`test-tmp/original-vs-engine-last-stand-1432.png`).
The overlay always reads the live projection.

The running game keeps a byte of ground flags per fine cell: layer `+0x78` of the map object
`[0x4bcb64]`, copied to `0x4bd044` by `0x421d38`. Bit 0 is set on every cell a house or
landscape object covers, bit 2 on its whole ExtendedArea, and bit 1 on land. Checked against two
houses placed with the `footprint_cell` rule:

- The Last Stand's headquarters at 74,116: bit 0 on all 39 BaseArea cells and on none of the 28
  ring cells; bit 2 on all 67 ExtendedArea cells.
- A dwelling tent placed by hand in the running game at 86,100: bit 0 on all 17 BaseArea cells,
  and bit 2 without bit 0 on all 23 ring cells. Nothing else is flagged round it, and no other
  anchor in the neighbourhood fits (the next best 29 of 40).

Neighbouring buildings' rings overlap freely in the flags (bit 2 is just set again).

Layer `+0x68` (16 bits per cell, `0xffff` when empty, copied to `0x4bd034`) marks each house's
special cells with the house's number n: `0x8000|n` on its door, `0xc000|n` on its own cell,
and `0xa000|n` on two more cells for towers, the temple and the barracks (meaning unknown). For
seven houses checked, the door cell is exactly where `EntryPoint` and `footprint_cell` put it:
the tent at 86,100 has its door at 85,101 (offset -1,1 from an even row), the headquarters at
74,116 at 73,119, the temple at 80,128 at 79,133, the barracks at 94,112 at 93,120, and the
towers at 57,134, 65,138 and 59,98 at 56,137, 64,141 and 58,101.
`tools/original_grid` draws this layer in the game (`test-tmp/original-ground-flags.png`).
Layer `+0x7c` (16 bits per cell) holds small direction-like bit patterns along paths, which
suggests roads. Its meaning is not settled: it is non-zero on all 23 of the tent's ring cells
and on 10 of its BaseArea cells.

The overlay re-implements the arithmetic of `0x40be15` and `0x408b6d` (without the clamp
`0x40be15` applies at the world edge) with the view's live parameters. It calls the game only
for the height (`0x41ce00`). The house check above is what shows the copy matches the game.

The overlay hooks the in-game tick's frame upload (`0x4524f2`, `call 0x463381`, thiscall with
three stack arguments). After it, nothing draws until the present (`0x493ff0`), so lines drawn
on the back buffer (`[[[0x4bd8a8]+0xc]+0x1c]`) show for exactly one frame. The map is loaded
when byte `0x4bcfd8` is set; W and H are at `0x4bcfdc`/`0x4bcfe0` (200×200 fine cells in The
Last Stand), and the vertex heights are at `[0x4bd02c]` with a stride of W/2.

## What the installed data shows

Over all 73 houses in `houses.cif`:

- Every house names an element that exists, and every element declares all three areas
  (`BaseArea` 15 to 131 vertices, `SpecialArea` at least 7).
- Every `EntryPoint` has two integers, and every area line has three.
- The `BaseArea` lies inside the `ExtendedArea` in all 73. The rest of the `ExtendedArea` is a
  ring 20 to 64 vertices large, about one vertex wide.
- The door is on the ring in 59 houses, on the `BaseArea` in 13 (a notch the house covers,
  such as `stock_house` and `temple`), and outside both only for `headquarter_tent_house`
  (door -1,4).
- `SpecialArea` lies wholly inside the ring in 65 houses; in the other 8 some of its vertices
  are on the `BaseArea` or outside the `ExtendedArea`.

Sizes (vertices covered by the `BaseArea` / the whole `ExtendedArea`) for some Viking houses;
they match the vertex counts survival-test recorded:

| House | Base | Extended | Door |
|---|---:|---:|---|
| `residence_tent` | 17 | 40 | -1,1 ring |
| `home_house` | 34 | 70 | 0,2 ring |
| `home_big_house` | 55 | 87 | -1,2 ring |
| `stock_tent` | 32 | 66 | 0,2 ring |
| `stock_house` | 42 | 73 | 0,3 base |
| `headquarter_house` | 39 | 67 | -1,3 ring |
| `headquarter_ship_house` | 63 | 106 | -1,4 ring |
| `headquarter_tent_house` | 41 | 73 | -1,4 outside |
| `hunter_tent` | 33 | 61 | 0,2 ring |
| `miller_house` (`miller_house_basic`) | 27 | 51 | 0,1 base |
| `baker_house` | 52 | 92 | -1,1 ring |
| `temple` | 65 | 118 | -1,5 base |

The probe prints the full list.

## Open questions

- Whether the game forbids two houses' `ExtendedArea` rings to overlap. survival-test enforced
  that, but as its own rule [A]; the data only gives the ring, and the authored Last Stand base
  has neighbouring rings overlapping.
- Answered: the original lifts every cell's position by the interpolated height (`0x41ce00`, a
  vertex's height or the mean of two). Our `map_cell_world` still uses the nearest vertex.
- What `SpecialArea` marks.
- Why the tent headquarters' door lies outside its declared ground.
