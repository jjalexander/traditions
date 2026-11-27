# Odin engine foundation

`src/` is the native Odin implementation. The two Python scripts in `tools/`
compare captures and extract manual images; the build and the executable never
invoke them. The Rust/Bevy prototype this project grew out of lives in
survival-test (see `README.md`).

## Build and test

```sh
mkdir -p bin
odin build src -collection:traditions=src -out:bin/traditions.exe
odin test src/cultures
```

The normal game requires an original Cultures (2000) installation. Select it
explicitly; there is no machine-specific default and no bundled replacement
asset set:

```sh
./bin/traditions.exe --game "D:/GOG Games/Cultures"
./bin/traditions.exe --game "D:/GOG Games/Cultures" --check
```

`--map-center X,Y` and `--map-zoom Z` frame one terrain world point, which is
how mission captures target a base instead of the whole-map default view. Both
accept only explicit numbers and reject malformed values with exit status 2.

The initial entry point verifies that the installation directory, `data_l`, and
all three required archives exist, then parses every archive before reporting
success. The optional `--check` mode additionally parses every CIF entry in
all three archives and reports file/line totals. Running without `--game`,
with a nonexistent path, or with missing archives produces a diagnostic and
nonzero exit status. Later engine work will
use the same validated installation object rather than introducing a fallback
proprietary-data source.

## Implementation boundaries

- `src/cultures/archive.odin` reads version-1 `.lib` indexes in place. Entry
  lookup treats slash direction and ASCII case as equivalent while retaining
  original entry-name bytes. Payloads must begin after the directory and fit
  inside the archive.
- `src/cultures/cif.odin` decrypts the independent index and text blocks and
  validates the known header, both line counts, strictly increasing offsets,
  line kinds, NUL termination, and exact file consumption. Text remains byte
  data; unknown higher-level field semantics are not guessed.
- `src/cultures/installation.odin` owns validated paths without consulting a
  hard-coded installation location.
- `src/main.odin` is the installation-dependent executable entry point.
- Synthetic Odin tests construct all archive/CIF fixtures in memory or temporary
  directories. They never read Cultures files.

The reference evidence in `claudedocs/` (research notes carried over from survival-test)
and the GUI/format documents remains useful for implementing later
PCX/BMD/FNT/CDF/map readers. A format is only
listed as supported after its native reader has strict synthetic tests and an
optional installed-corpus check. Unknown bytes and fields remain preserved.

No proprietary archive contents, images, audio, maps, or extracted files are
copied into this repository or into `bin/`.

## Interactive viewer

The viewer has three modes and a deterministic capture path:

- `F1`/`F2`/`F3` switch between map, sprite library, and GUI screens. Campaign
  missions are listed first in chapter/mission order and labelled from their
  filename (`data_m/c1_01.map` becomes `Campaign 1 - Mission 01`), followed by
  free, multiplayer, scenario, and island map families in path order.
- `Left`/`Right` (and `Page Up`/`Page Down`) move through maps, animations, or
  GUI screens; `V` in GUI mode cycles the Viking sequences for inspection only.
- `Home`/`WASD`/right-drag/scroll wheel control the map camera; `R`/`S` select
  sprite remap tables and `+`/`-` change sprite scale.
- `S` in GUI mode forces a bitmap-button artwork state (normal, hover, pressed,
  then the control's repeated artwork). Pointer hover selects the same state
  while the viewer is interactive, and smoke captures disable hover so every
  recorded screen stays in its ordinary state.
- `F12` writes `test-tmp/viewer-<mode>.png`.
- All viewer chrome text uses `HUD_TEXT_SIZE` (20) or `HUD_TITLE_SIZE` (30).
  raylib's built-in font is a 10-pixel bitmap, so any other size resamples the
  glyphs and looks uneven; a synthetic test keeps both constants on multiples of
  ten. The map HUD lines sit on a translucent panel because the map is drawn
  underneath the chrome.

`--smoke-test map|sprites|gui` renders settled frames, writes captures, and
exits with destructors run; GUI mode also prints `unresolved=<n>` per screen.

Listbox screens draw the selected map's preview picture (`data_m\<map>.pcx`, 175x130)
inside the parchment panel and its name under it, and collapse runs of whitespace
in installed row texts so the labels match the original menus.

`traditions --game PATH` opens directly in the focused menu presentation (Main
Menu, Singleplayer, Tutorial) at a window that renders the declared 800x600 menus
at 1:1; the map and sprite inspectors are reachable with F1/F2, and
`--map-center`/`--map-zoom` still open the map inspector because they ask for a
map view. `--smoke-test map|sprites` likewise selects those modes.

MVP content layout: the tutorial list belongs to this repository, not to the
installation. Tutorials are directories under `mvp/tutorials/`, beginner scenarios under
`mvp/scenarios/` and free scenarios under `mvp/freeplay/`, all read in sorted order, with a plain-text `tutorial.cif` of `key: value` lines: `name`, `description`,
`map` (an installed map path) and optionally `preview` (`#` starts a comment). The
format is parsed strictly � unknown keys, malformed lines and a missing `name`/`map`
are reported for that directory and it is skipped, never guessed at. The menu structure itself is hardcoded: the focused screens (Main,
Singleplayer, Tutorial) and the action ids that connect them (101, 106, 108, �) live
in `menu_flow.odin`.

Extraction at startup: the engine creates `<game>/traditions-cache/` inside the
player's installation and extracts every visual library it can use (all 314 `.bmd`
entries of `data_v.lib`) before the menus appear, writing each decoded library keyed by
the source file's content hash. Cold start: ~30 s with an "Extracting game data n/N"
line and ~109 MB of cache; warm start: ~1 s, because extractable files are skipped.
Missions then never pay for decoding (first mission 0.23 s). An updated installation
invalidates entries by hash. The directory is derived data from the player's own
files: it stays inside their installation, is never committed, and can be deleted at
any time.

The window runs without VSync and without a frame-rate cap (`SetTargetFPS(0)`), so the
frame-rate HUD shows the real render cost. Game time is separate from the render rate
(`sim_clock.odin`): the mission advances in fixed steps of exactly 1/60 s. Each frame
adds its real duration, capped at 0.25 s so a hitch cannot snowball, to an f64
accumulator and runs one `viewer_sim_step` per whole step in it. The game speed
(`+`/`-`, x0.25 to x16, Backspace for x1) scales the time added, not the step: a faster
game runs more 1/60 s steps per real second and plays out exactly as at x1. A step is the only
place game time passes: the walk order and its walk frames, then the job session
(study and work timers, with the education notices of that step). Everything else runs
once per drawn frame: input (key presses and clicks are read once, and the commands
they give, such as assign, change trade or go to, apply at once between steps),
camera panning and zoom, the menus and job windows, and cosmetic clocks such as the
landscape animation and the selection pulse. No step runs in the menus or while a
mission loads, and entering a mission starts the clock empty, so the load is not caught
up. The walker is drawn between his last two steps, by how far the clock is into the
next one (`viewer_walk_render`, also used by the follow camera); a new order or a load
draws him where he is rather than as a walk. Smoke runs step once per frame and drive
their own fixed-delta loops, never wall-clock time. The HUD shows the steps of the last
second beside the frame rate (`FPS 2050  sim 60`); over 5 s on c1_01 the step count was
300 both uncapped (about 2050 fps) and with `--vsync` (60 fps).

The engine matches the original's results, not its clock. Cultures.exe advances its world
in 83 ms ticks (0x41b7b4); the engine does not emulate that tick. Every original duration
is converted to real time (ticks × 83 ms) and counted down in 1/60 s steps, keeping the
remainder so long runs do not drift. A periodic gate becomes a timer with the same period,
and a sweep over the map does the same work per second. Quantities, probabilities and the
order of events stay as in the original. Animations play for their measured real
duration and pick their frame by elapsed time.

Each frame is composed into a window-sized `frame_layer` render texture and reaches the
display through one blit (`frame_begin`/`frame_present`). Composing off-screen keeps a
long frame from being presented half-finished, which is what made a maximised window show
bands of earlier frames. `--vsync` additionally presents in step with the display for
players who prefer a tear-free picture over the true frame cost.

raylib's `EndTextureMode` always returns to the window rather than to the previously
bound target, so the GUI and mission layers re-enter the frame layer through
`resume_frame_target` after ending their own composition; without it their blits went to
the window and the frame-layer blit covered them with the clear colour.

A mission is playable in the narrowest sense that matters: one creature can be selected and
sent to a cell. Picking maps the window pointer back into mission-layer space
(`game_pointer_to_layer`), names the cell under it (`map_cell_at_layer`) and takes the
front-most sprite at that point (`mission_creature_at`, measured against the sprite's
hotspot rect). As in the original, the selection draws no ground marker: the selected
creature gets the settler window's heart (`vg_gui_icons.bmd` sprite 256, remapped with
`sign_playerNN` for the owner's colour; a critter, which has no player, takes a colour none
of the six player slots plays in: white, else black, else the first free one, where the
original reads past its player table) 46 world pixels above its draw point, and its body,
head and cap pulse in light over 819 ms (Cultures.exe 0x413582; `selection.odin`). The heart
is drawn inside the creature's own draw, so it sorts with the world and scales with the zoom.
The pulse levels and their brightness come from `gouraud.dat`. Nothing marks the selected
settler's workplace.

A left-click selects a house as well. The selection holds a creature or a house, never both:
a click replaces it with what lies under the pointer, a creature winning over a house at the
same point, and empty ground clears it (0x4330a8, 0x4333c1; `selection_after_click`).
`mission_house_at_layer` walks the world order backwards, so the house drawn in front wins,
and tests the body sprite's own pixels (index 0, or encoding three's coverage, is a hole) in
the decoded library, since sealed sprite pages keep no CPU copy; only a body already drawn can
be clicked, and the shadow and signs take no clicks. A selected house gets no marker: its body
takes the same 819 ms pulse as its light level, without the creature's ShadingFactor blend
(0x418bc4), so it swings from 67/133 to 200/133 of its normal colour (about 0.50x to 1.50x).
Its shadow and its employee signs keep their normal light. With a house selected no settler is,
so no settler window is shown. Hovering a house (outline and name) is not modelled.

The mission path separates two different outcomes instead of lumping them together:

- `unresolved_creatures` / `unresolved_frames` mean a reference we failed to resolve: a walk
  type, animation or library that should be there is missing or undecodable. The game smoke
  fails with exit 2 if either is non-zero on the missions it loads.
- `unsupported_creatures` / `unsupported_frames` mean the declaration is valid but **this
  installation does not ship the art**: a frame lies outside its library's records. Such a
  creature is named on stderr (`UNSUPPORTED CREATURE ... frames beyond the installed library`),
  counted, and left out instead of being drawn as an invisible draw.

A BMD's records start at the bob in its header offset 4, which the original subtracts before
every lookup (0x484760, 0x487af0); see `CULTURES_GRAPHICS_FORMAT.md`. Only
`Base_Charakter_2_packed` has a nonzero one, 2800: the Indianer variants' `BobOffset 7144` is
its record 4344 of 5452. Read that way every placed creature in the shipped missions has
installed art. Before the engine honoured offset 4 it reported the Indian soldiers, spearmen
and archers as absent art (13 in f_010, 20 in f_005, 21 in `c1_03`).

The corpus check names any such gap per mission (`UNSUPPORTED MISSION CREATURE ART ...`) and
counts it in the summary: `Missions: ... 0 unresolved, 0 without installed art`. The game smoke
keeps checking the beginner and heavy starts for absent art and nothing unresolved
(`SMOKE GAME absent art beginner unsupported_creatures=0 (expected 0) unresolved_creatures=0
...`), so a change fails the run. `c1_01` and `c1_04` (the largest campaign order) must have all
four counters at zero too.

Validation happens while the mission loads and covers the whole mission, not just what the
camera requests: every placed creature's stand animation and every direction animation its
walk type declares are checked against their packed libraries
(`creature_animation_frames_available`, `creature_walk_animations_available`).

Landscape shadows use the element's declared shadow frame range against its masked library
(`landscape_shadow_fits`). When that range does not fit — 53 elements would only fit if frames
were element-relative and 34 not at all — the installation ships no shadow art for those frames,
so the shadow is skipped. Borrowing a sprite from another element was tried and painted large
misplaced shapes over the terrain, so absence is left absent. The corpus check counts these as
`elements without installed shadow art` rather than as unresolved frame references
(`Map landscapes: 7893 resolved names, 0 unresolved names, 0 out-of-range frame references, 768
placed elements without installed shadow art`; the last number counts one entry per map that
places such an element, so it is larger than the 87 distinct element declarations). Empty (0x0) placeholder sprites inside a library mean the
element has no sprite for that frame by authoring: they are cached, drawn as nothing, and not
counted as failures.

Creature shadows follow the same rule as landscape shadows: masked libraries that ship no
sprites at all (`fishes_masked.bmd` is a 32-byte stub) are skipped, so absent shadow art is not
reported as an unresolved frame. `--check` still names animation libraries whose declared frame
ranges fall outside their packed data; those declarations are never substituted.

A settler's move order follows a path: `order_route` runs the economy's A* over its walk grid
(pathfinding.odin) from the cell he is sorted at, and the walk visits the path's cells
(`Mission_Move.waypoints`), round houses, water and landscape objects; a blocked target sends
him to the open cell nearest it, and no way there refuses the order. A site placed on the next
cell of his route makes him take a new path from where he is. A creature without a walk grid
(an animal, a map without an economy) walks a straight line. Each leg resolves the
matching animation for its travel direction through the walk table's authored order (East,
South-East, South-West, West, North-West, North-East; vertical is north then south), and the
speed comes from the same table's `WalkSpeed` (docs/research/movement/pathing.md). `walk_speed_pixels_per_second` converts that value at the
installation's 71 ms animation frame clock, with `WALK_SPEED_UNITS_PER_PIXEL` (eighth-pixel
units) kept as a single named conversion because the unit itself is our reading of the
authored number. Positions interpolate in world space with a sub-cell offset on the draw, so
framing and the selection heart follow the creature while it walks; arrival snaps it into the
target cell and restores the stand animation. Depth order follows too: each time the walker
crosses into another cell (`mission_move_cell`: the nearer end of the route's leg, or for a
straight walk interpolated in cell space so terrain height does not shift it), `map_view_move_world_creature` re-sorts him into the world order after
whatever stands on that cell and rebuilds the row offsets, which cover every map row. Order
targets are clamped to the map.

The session runs one order at a time. A new order replaces the running one: the walker it
interrupts stops where he is in his stand pose, anchored to the cell he is sorted at, and re-ordering the walker himself keeps the
stand pose he had before his first order. The order goes out when the right button comes up
within `ORDER_CLICK_SLOP` pixels of where it went down, so a right-drag only pans. A
right-click on one of player 0's own settlers opens his command ring instead
(`viewer_right_click`). Nothing behind the technology chart takes orders, and another
player's settler refuses them (`viewer_takes_walk_order`). Loading another mission drops a
running order.

Visibility tests are viewport-relative (`map_triangle_visible`, the landscape item cull):
the `MAP_VIEW_OFFSET_Y` strip belongs to positioning, and testing against it culled every
triangle and sprite in the top rows of the mission layer, which showed as a blank band
across the top of the map.

Panning and zooming stop at the map edge (`map_clamp_camera`, `map_world_size`): a view
that runs past the terrain edge shows the background as an empty strip, which reads as
missing terrain. A map smaller than the view is centred instead of pinned to one side.
In the game session the view is the part of the 800x600 mission layer the window shows
(`game_visible_layer`, `map_clamp_camera_to`): the layer covers the window, so a window
wider or taller than 4:3 cuts a strip off two sides, and the camera stops at what is shown,
not at the layer's edge. Otherwise the map's top and bottom rows stay out of reach,
most of all when zoomed out. Home recentres on the mission start in the layer, too.

The camera, picking and culling work in the 800x600 view's coordinates, but the live
session draws the layer at the size the window shows it (`game_layer_scale`,
`scaled_map_camera`): a 1600x1200 window gets a 1600x1200 layer drawn with the zoom and
offsets doubled. Drawing at 800x600 and stretching that to the window scaled every sprite
twice, nearest-neighbour by the zoom and then bilinear by the window, which made zoomed-in
art blocky and blurred at once. The world pass also draws through a sharp bilinear
shader (`render_sharp.odin`): at a zoom that is no whole number, nearest sampling made
some art pixels a screen pixel wider than others; the shader keeps each art pixel a hard
square and blends only the one screen pixel where two meet (alpha-weighted, so
transparent texels leave no dark fringe), and is plain bilinear when zoomed out. Textures
keep `.POINT`; the shader reads texels itself. If it fails to compile the pass draws as
before. `F9` switches to a smooth filter: the same sampling plus corner smoothing after
Scale2x's test (a quadrant whose two neighbours toward the corner match each other, not
the pixel, and do not continue past it), filling the corner beyond the 45-degree line
through the edge midpoints, antialiased; it applies once an art pixel spans more than
1.5 screen pixels.

The wheel moves between fixed zoom levels counted in screen pixels per art pixel
(`ZOOM_SCREEN_LEVELS`: 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6), converted to the camera's
zoom with the window's scale (`map_zoom_next_level`), instead of 1.1x steps that left
art pixels unevenly sized. Sprites are drawn at whole target pixels
(`draw_sprite_entry` rounds the position), so they do not shimmer while the camera or a
walker moves by fractions of a pixel. Captures (`capture_mission_layer`, the smoke helpers)
still draw at 800x600 so reference images stay comparable.

Landscape animation uses the 71 ms frame clock plus a per-placement phase
(`landscape_instance_phase`, derived from the placement's cell and name id): driving every
copy from the clock alone made all instances of an element animate in lockstep.

Mission sprites are packed into shared pages (`MAP_SPRITE_PAGE_SIZE`, 1 px transparent
pad, `.POINT` sampling) instead of one texture per sprite frame: a texture per sprite made
raylib flush its batch on nearly every world draw. On Heirs of Vinland the session holds
41 GPU textures instead of 5296 (7 pages plus late arrivals) and the world pass switches
texture 277 times for 612 sprites instead of 582. Pages keep their CPU copy only while
the load pass fills them (`map_sprite_pages_seal`). A sprite first drawn in play (a new
walk direction, a house just built, a sign) goes into free space on a page too: only its
rect is uploaded (`UpdateTextureRec`, after flushing the queued draws), and a new GPU-only
page opens when the pages are full. Before, each such sprite got a texture of its own: a
game reached thousands, and closing it froze for over a second while raylib unloaded and
logged each one [O: the user].

People and animals do not use those pages (`creature_sprites.odin`). Every person wears
a colour table of his own, so baking colours into the sprites gave each person a texture
per frame and carry animation, made when he was first drawn in it and kept until the
window closed: a long game reached about 167,000 textures. Instead each frame is stored
once, as palette indices, in index pages shared by every draw (keyed by library and
bob, written rect by rect so they stay open for the whole game). The colours live in one
palette texture: the system palette, a carry palette per distinct CarryGoodRemapTables
list (rows 14 and 15, transparent where the list paints nothing), and one palette per
person's table and per remap name. The world shader (`render_sharp.odin`) looks every
texel up before it filters. Indexed quads are told apart by a
texture-coordinate offset, so the world pass keeps a single shader and batch; the palette
texture sits on its own texture unit, which raylib's batch never rebinds. With
`--texture-probe 30` (Bone Valley, a computer player on every faction, the mission layer
drawn twice a game second with the camera on each settler in turn) the map view held
38,266 textures after 30 game minutes before, rising by about 600 a minute, and 718
after: 8 sprite pages, 4 index pages, the palette texture (141 palettes) and 705
landscape and sign frames first drawn after loading, which the art set bounds. The probe
then draws every creature's current shadow, body, head and cap both ways (palette, and the
former RGBA decode with the person's table and carry rows) through the sharp and smooth
world filters at zoom 1 and 2 and through raylib's point sampling at 0.5, 1, 1.5 and 2.
After 10 game minutes that is 1,020 layers: 203 with a carry palette, 620 animals' remap
palettes, 300 shadows (no creature frame used encoding three and no carry palette left a
row to the person; those paths have only the unit test). Point sampling matches the RGBA
frame placed in a page of the same size exactly, and both filters do too except a few
pixels by at most 2/255, under the dimmed selection light and at smooth's edge blends
(likely because the offset coordinates sample a hair off the texel centre). Against a
frame in a texture of its own, point sampling at fractional zooms and the smooth filter
pick or blend other texels at some edges, as the old code already did between its pages
and its per-sprite textures; the game smoke test's captures differ from the old build's
only there (the house window's figures, the zoom-0.5 capture) and in a timed notice.

Zoomed out, the frame used to be dominated by the terrain pass (about 12 fps on c1_01
and under 2 on m_009 at zoom 0.2 in a 1920x1080 window, default build). Four changes
bring that to about 107 and 83 fps (about 410 and 270 with `-o:speed`):
- Transition lookup table: `build_terrain_transition_lookup` gives each pattern one bit
  per Transition whose SrcGroup, and one per Transition whose DestGroup, names its Group
  or MainGroup, so `lookup_terrain_transition` answers `match_terrain_transition` with an
  AND and a popcount instead of scanning 96 transitions with name compares, six times per
  cell. A test checks both agree on every pattern pair.
- Culling to the visible layer: the game session sets `map_cull_rect` to the part of the
  mission layer the window shows (plus 2 px of slack) instead of
  culling to the window, which drew up to 5.8 times the visible area. A cell's three
  transition lookups per side are skipped when that side's outer triangle is off screen,
  because every fan lies inside it. Each world item keeps its own cull (body, shadow,
  head and cap layers, house signs and the selection heart are drawn inside it), with
  margins that cover the measured sprite reach: up to 239 world px above the anchor for
  landscape, 120 for signs, 104 for creatures, 54 for the heart. The visible list tests
  the cell before elevation, so its bottom margin adds `WORLD_ELEVATION_LIFT` (306 px
  at height 255).
- Terrain page: `build_terrain_page` copies every terrain and transition atlas, decoded
  from its PCX, into one 2048x2048 texture (4096 if they did not fit), each framed by
  2 texels of clamped edge copies, so the terrain pass binds one texture and raylib
  flushes only at the vertex limit instead of on every atlas change (about 4,800 times a
  frame). UVs carry the atlas offset; a fragment exactly on a triangle edge can now land
  on the neighbouring texel, which changes a few edge pixels per capture.
- Creature shadows: whether an animation's shadow library ships sprites is cached per
  animation (`Map_View.shadow_available`) instead of searching the libraries by name for
  every creature every frame.

The wheel zoom is centred on the view: `map_zoom_about` keeps the world point in the
middle of the screen where it is, and the camera target never follows the pointer. The
anchor is expressed in camera space, because `map_screen_point` adds `MAP_VIEW_OFFSET_Y`
(74 px) after the camera transform; scaling a screen position that still contains that
offset made the view drift by 74 px per notch. `game_pointer_to_layer` is kept for
pointer picking, which has to undo the same aspect fit.

The frame rate is shown in a small top-right HUD during interactive runs (menus,
mission and inspectors); it is suppressed while extraction/loading progress is on
screen and never appears in smoke captures, so parity images stay clean.

Escape pops one screen through the menu flow (Tutorial -> Singleplayer -> Main Menu);
raylib's default close-on-Escape is disabled so the window is closed with its own close
control.

A mission start shows a loading screen between the double-click and the world: the map
name centred, a progress bar and percentage driven by the map parse, the landscape
sprite uploads and the creature animation batches (plus the FPS HUD). The world appears
once everything is prepared.

Minimal game session: a single click on a list row selects it (highlight, preview and
label follow); a second click on the same row within 0.45 s � a double-click � starts
that mission, and Enter starts the selected row as well. The declared list screens
carry no Start control, so the list itself is the only way to begin a mission. The session renders at the screen's declared `RESOLUTION` (800x600 in this
installation) and loads `data_m/<row>.map`, renders terrain, transitions, landscape, mission houses and
creatures, and responds to `WASD`/right-drag pan,
wheel zoom and `Home`; `Esc` returns to the menus. Mission scripts resolve as `<map>_a.cif` first and fall back
to `<map>.cif`, because tutorial missions ship without the `_a` suffix. A tutorial
whose map is not installed (i_002/i_004 here) reports it in a notice instead of
leaving the menu. `--smoke-test game` walks the real path (Tutorial screen, first
row, start request, Escape back) and prints the map and object counts.

The session runs the job system (`docs/JOB_SYSTEM.md`):
- Clicking one of player 0's settlers shows the original's settler window, drawn
  from the game's own GUI art.
- Right-clicking him opens his command ring (Go to, Assign and Detach
  workplace, Change profession).
- `B` opens Change Trade at the mouse, `E` waits for a workplace, `1`-`4` spend
  a bonus point, and `F8` shows the technology chart.

The windows are drawn in window space at a whole-number scale (1 up to a
1080-row window). The settler's live view renders into its own small target
before the frame layer is bound again, at half scale as in the original, so his
heart shows above him there too. It culls to that target
(`map_cull_rect`, saved and restored round it) and uses its own visible-object list,
saving the main view's list together with its camera and cull rect, so the main view's
cached list survives. The temp allocator is reset once per frame. `--smoke-test game` plays these keys and
clicks in Tutorial 1 and f_010 and prints `SMOKE GAME jobs ...` lines.

`--smoke-test game` asserts that every mission it loads is fully supported
(`smoke_require_supported_content`) and only then exercises the order loop on the heavy beginner
map. It selects the
first drawable creature inside the view, then clicks that sprite through the cover transform
and clicks empty ground, printing `SMOKE GAME click picked=0 ok=true ground_cleared=true`, so
the input wiring itself is covered rather than only its parts. With that creature selected it
left-clicks player 0's house nearest the middle of the view through the job-window pointer
path, then empty ground, printing
`SMOKE GAME house select house=0 name=headquarter_ship_house ... selected=true had_creature=true creature_cleared=true brightness_t0=0.504 brightness_peak=1.504 ... ground_cleared=true`,
and captures `test-tmp/game-house-unselected.png`, `game-house-select.png` (pulse at t = 0)
and `game-house-select-peak.png` (t = 409 ms); a click that does not select the house or
ground that does not clear it exits 2. It captures
`test-tmp/game-select.png`, sends the creature four cells left and three up, prints

`SMOKE GAME order creature=0 from=254,214 target=250,211 speed=42.3 ticks=40 frames=12 animation=BaseCharacter_Walk_SmallHammer_NW`

steps the move on a fixed 71 ms delta while capturing `test-tmp/game-order-before.png`,
`game-order-walk.png` and `game-order-after.png`. At the tenth step it orders the walker to
the same cell again, and it finishes with `SMOKE GAME order landed screen=162,273` and
`SMOKE GAME order arrived=true steps=40 at=250,211 offset=0.0,0.0 reordered=true stand_restored=true depth_cell=250,211`.
`stand_restored` compares the arrival pose with the draw as it stood before the first order;
`depth_cell` is the cell the world order sorts him at, which must be the target.
A run that ends anywhere but the target cell, or in any other pose, exits 2. The smoke then
leaves an order to walk back unfinished, and the c1_01 start that follows must report
`walk order dropped=true`. The three captures are the visual
evidence: the heart follows the creature, the walk frame differs from the stand frame, and the
landing frame shows the creature standing in the target cell.

The focused mode is a working menu flow: clicks act through the action ids the
controls declare (Main `101` -> Singleplayer; Singleplayer `108` -> Tutorial and
`106` -> back; Tutorial `106` -> back). Pressing shows the pressed artwork, releasing
inside performs the transition, Escape pops one screen, and ids that belong to
screens outside this build (multiplayer, options, credits, new scenario/campaign,
load/continue, easy maps, exit) change nothing and name themselves in an on-screen
notice. The flow keeps a bounded four-screen history, so Back never wraps around.
`--smoke-test menus` drives the same router without a human, prints
`MENU FLOW n/4 -> <screen>` per step and `SMOKE MENUS ok transitions=4`.

The GUI viewer defaults to a focused menu mode that presents exactly three
declared screens: `Main Screen`, `Singleplayer Screen` and `Single Tutorial
Screen` (`GUI_FOCUSED_SCREEN_NAMES`, resolved from each section's `NAME`, never
from a compiled order). Left/Right moves between those menus, Tab cycles campaign
segments, Up/Down moves the scenario row, and the status line names the mode.
`--gui-all-screens` restores the full inspector over every declared screen; the
focused mode falls back to all screens with a stderr diagnostic when a required
menu is missing. GUI smoke runs use the same focused set, so the default capture
is 1/3 Main Screen, 2/3 Singleplayer Screen, 3/3 Single Tutorial Screen.
Four options make GUI parity captures reproducible without a live pointer:
`--gui-screen NAME` selects one screen by name substring, ignoring case and the
separators that differ between menu labels and declared names ("Single Player"
selects "Singleplayer Screen"), `--gui-pointer X,Y`
fixes the pointer at viewport coordinates so per-control hover artwork is
recorded deterministically, `--gui-state 0-4` forces one artwork state, and
`--campaign-segment N` pins the Select Campaign board to one declared segment
(the 13 segment paintings each produce a distinct capture), and `--scenario-row N`
pins the highlighted scenario row, clamped to the rows the current screen shows.
In the interactive viewer Tab cycles campaign segments, Up/Down moves the
scenario row, and the listbox scrolls to keep the selected row visible.
A focused run writes `test-tmp/viewer-gui-focus.png` and prints
`SMOKE GUI FOCUS <screen> state=<n> pointer=<x,y> unresolved=<n>`; malformed
values exit with status 2, and `--gui-screen NAME` naming no declared screen also
exits 2. Without flags, `--smoke-test gui` captures the three focused menus; with
`--gui-all-screens` it walks all 36 declared screens.
GUI screens are composed at their declared 800x600 resolution into a render
target and blitted once to the window, matching the original's display scaling,
and GUI smoke runs use a window whose derived scale is exactly 1.0 so captures
are pixel-exact.

The map viewer also draws the mission script's starting settlement: `StartPos`
sets the default camera, `SetHouse` placements resolve through `houses.cif`'s
`TempLandscape` to landscape elements, and `SetCreature` placements resolve
through `CreatureType` -> `WalkDataType` to a standing animation frame. All three
object kinds share the landscape depth order, so scripted houses and settlers are
occluded by whatever the landscape places in front of them. The HUD reports
`MISSION script objects houses ... creatures ... unmodelled commands ...`.
See `CULTURES_MISSION_FORMAT.md` for the script fields, the walk-animation table,
and why a `SetCreature` id is the creature type's `MasterJob` job number.

Installed-data probes under `tools/probes/` (`tools/probes/README.md`) inspect
missions, terrain composition, landscape references, shadow ranges, atlases,
palettes, and sprite ranges against a `--game` installation. They are
diagnostics only and are never invoked by the engine, tests, or `--check`.

`--check` also validates installed maps, mission scripts and the job tables, and
prints the family split, mission coverage and job coverage:

```
Map families: 13 campaign missions, 12 free, 17 multiplayer, 2 scenarios, 2 islands
Maps: 51 supported, 457 compressed layers, 1445703 landscape placements; 8 unsupported; 0 corrupt; 574 entries in other/unexamined formats
Map landscapes: 7893 resolved names, 0 unresolved names, 0 out-of-range frame references, 768 placed elements without installed shadow art
Missions: 29 scripts, 782 placed houses (0 unresolved), 8335 placed creatures by job number (8335 drawable, 0 unmapped, 0 unresolved, 0 without installed art), 2678 unmodelled script commands
Jobs: 99 job types, 10 job levels, 5 tribes, 55 workplaces; 276 job references (0 unresolved), 222 house references (0 unresolved), 0 unresolved job levels
Job rules: 30 trades with a certificate, 8 open from the start, 32 opened by a job (32 by exactly one, 3 employed by no house); tribe 0 opens 37 of 39 allowed houses once every certificate is held; 82 people's jobs (0 without a look)
Mission jobs: 45 scripts, 2888 settlers (316 placed as masters), 361 scripted workplaces (347 fit the job, 5 cells unmatched, 0 ambiguous), 84 forbidden jobs, 102 forbidden houses, 8 allowed houses, 47 tribe commands, 0 ignored commands
Other formats: 224 .txt 223 .mp3 102 .wav 22 .sal 2 .dat 1 .exe
```

The three job lines are explained in `docs/JOB_SYSTEM.md`.

Unsupported entries name their reason, including the legacy map version
(`unsupported map version 6 requires further analysis` for the five
`data_v/ve_edit/macromaps` files), and entries without a reader are grouped by
extension instead of being counted as examined.

`docs/VISUAL_PARITY.md` records which comparisons have actually been made
against the original game and which remain open.
