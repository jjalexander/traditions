# Cultures GUI and window-layout evidence

## Reader and repeatable checks

`parse_gui` (`src/cultures/ui.odin`) reads the decrypted GUI CIF definitions. Its synthetic
tests are installation-independent:

```text
odin test src/cultures -collection:traditions=src
./bin/traditions.exe --game "D:/GOG Games/Cultures" --check
odin run tools/probes/gui_report.odin -file -collection:traditions=src -- --game "D:/GOG Games/Cultures"
```

The optional corpus check reads `D:\GOG Games\Cultures` by default and validates
36 GUI screens, 565 controls, 25 window layouts, 60 sprite-backed layout parts,
and 208 PCX palette/remap references (69 distinct PCX files). It reports metadata only; it does not
export sprite or image pixels. Normal builds and tests do not use the
installation.

## Source structure

`data/gui/gui.cif` and `data/gui/layout.cif` use the strict CIF framing of
`parse_cif`. `parse_definition` (`src/cultures/cif_text.odin`) preserves every field,
argument, and source order, splitting arguments with POSIX-style quoting; it does
not discard arguments whose semantics are unknown.

`parse_gui` accepts the six section kinds found in the installed source:

| Section | Count | Fields |
|---|---:|---|
| `REMAPTABLESET` | 23 | `NAME`, repeated `REMAPTABLE` |
| `PALETTESET` | 34 | `NAME`, repeated `PALETTE` |
| `TEXTMANAGER` | 1 | repeated `TEXTMANAGER` |
| `BOBMANAGER` | 1 | `BOBMANAGER`, repeated `BOBMANAGER_EXTRA` |
| `SOUNDSET` | 1 | `NAME`, repeated `SOUND` |
| `GUI_SCREEN` | 36 | name/background/resolution and original controls |

The accepted control tags are the 12 tags in the source: field, custom field,
overlay field, button, custom button, bitmap button, bitmap button overlay,
palette button, list box, slider, and input variants exactly as enumerated in
`GUI_SCHEMAS`. Unknown sections or fields are rejected so new formats remain
visible for analysis. There are 35 `BACKGROUND` declarations; every screen has
one `RESOLUTION`, and every installed value is `800 600`.

Names need only be unique within a section kind. In particular, `Campaign` is
legitimately both a remap set and a palette set. Rejecting that as a global
duplicate loses valid source data.

### Style references are not all remap sets

For ordinary controls, arguments 6 and 7 are style names. Sliders omit the
layout argument, so their corresponding style names are arguments 5 and 6.
Other arguments are preserved without assigning speculative meanings.

Each style reference must resolve to a declared remap set **or** palette set.
`Default Minus` and `Default Plus`, used by custom fields on the sound-options
screen, are declared only as palette sets. All other missing-reference cases
are rejected.

### Style palettes resolve pixels directly

Both kinds retain the referenced PCX's 256-entry palette and use it as the
palette for the control's source pixels. The common drawer selects that palette
object at `0x485452–0x48547f` (per-entry palette pointer, then the bitmap's own
`+0x38`, then the global `0x4cf008` drawing palette), converts it to
display-format words once in `0x483b90`, and stores `word ptr [edi + eax*2]` at
`0x485554`. Authoring observations agree: `gui_rahmen_packed.bmd` sprite 16
(the `Shield_Top` title plaque) resolves to coherent wood in
`Palette_Shield_Top.pcx`, the five `MainDisplay` ornament sprites resolve to the
dark stone seen on the shipped shield, and `Font White`'s grey ramp produces
white/grey glyphs.

`0x44760e`/`0x483f20` build a separate 256-byte table with the weighted
nearest-colour routine `0x483a30` (weights 15/65/29 for R/G/B, first minimum
wins). That table converts a source index into the **8-bit display palette**
and is required only on an 8-bit destination surface, where `0x485360` stores
the composed index directly. A 32-bit RGB renderer therefore follows the
palette-resolved path; quantising every GUI pixel through the display palette
only adds a visible hue shift away from the authored artwork.

The reminder of this section's reference kinds is preserved: identical
reference acceptance does not assert that every style record is state
equivalent. `REMAPTABLESET` styles carry several palette records per state
(for example `Default` cycles Grey80/White/Orange/Grey) and mapping control
states to record indices remains unverified.

All non-slider controls reference one of the parsed layouts. Geometry is checked
as integer data at the evidenced argument positions. Control IDs, text indices,
button-state indices, sound-set behavior, focus order, and most remaining flag
semantics have not been established.

## Nine-part window layouts

Each `GUI_LAYOUT` has a unique name, one font path, and exactly one declaration
for each of these parts:

```text
BOB_UP_LEFT       BOB_UP_CENTER       BOB_UP_RIGHT
BOB_MIDDLE_LEFT   BOB_MIDDLE_CENTER   BOB_MIDDLE_RIGHT
BOB_DOWN_LEFT     BOB_DOWN_CENTER     BOB_DOWN_RIGHT
```

The 225 installed part declarations have four valid source forms:

| Arguments | Count | Preserved interpretation |
|---|---:|---|
| 0 | 164 | explicitly empty part |
| 1 | 1 | integer-only `Headline`/`BOB_UP_LEFT 8`; meaning unknown |
| 4 | 52 | BMD path, sprite index, declared width, declared height |
| 5 | 8 | the four-value form plus a signed extra integer |

A full example is:

```text
BOB_UP_CENTER "GUI\\Graphics\\gui_rahmen_packed.bmd" 86 207 43
BOB_MIDDLE_LEFT
FONT "GUI\\Graphics\\Fonts\\Font16.fnt"
```

The fifth values can be negative and are not assumed to be offsets, frame
numbers, or flags. The one-argument headline declaration is not rewritten into
a BMD reference.

For all 60 full sprite-backed parts:

- the normalized BMD path exists;
- the sprite index is in range;
- declared width exactly equals the decoded BMD sprite width;
- declared height is greater than or equal to decoded sprite height.

Width agreement is exact across the corpus. Height differences range from 0 to
22 pixels, so declared height must not be replaced by sprite height. Its
composition, clipping, border, or target-size semantics remain unverified. The
reader enforces only non-truncating height, not a guessed fixed padding value.

All 25 fonts resolve through the existing FNT decoder to five files: Font8,
Font10, Font16, Font20, and Font24. All full parts reference the single
`gui_rahmen_packed.bmd` library. GUI/remap PCX paths omit the archive entry's
leading `data/`; normalizing that prefix and slash/case differences is a path
resolution rule, not a semantic asset merge.

## Custom-field hotspots

`MoorH` is declared as a 92x81 custom field at 650,0 on every common-menu
screen, using sprite 97 of `gui_rahmen_packed.bmd` with the `Default` style,
and it also has its own `PALETTESET MoorH` (`Palette_MoorH.pcx`). The
executable keeps a dedicated cursor string `data_l\MouseMH.cur`, and its
resource switch maps the name `MoorH` to that cursor slot (`0x473577`); an
update path at `0x4701f3` copies the resolved figure into that cursor object
while the pointer is inside the 800x600 surface. None of the four available
original menu captures shows the figure in the declared 92x81 region, so the
field is a compiled cursor hotspot rather than menu artwork: the viewer keeps
the region for pointer hover but does not paint the figure. `MoorH` is the only
installed custom field of this kind and is listed explicitly instead of being
matched by a geometric heuristic.

## Bitmap-button states

`GUI_BITMAPBUTTON` and `GUI_BITMAPBUTTON_O` controls carry the text and tooltip
ids followed by five sprite ids (`GUI_BITMAP_SPRITE_ARGUMENT = 10`,
`GUI_BITMAP_STATE_COUNT = 5`). The installed five-id groups are symmetric, for
example 7, 8, 9, 8, 7 for `MainMenu Multi` and 1, 2, 3, 2, 1 for the first
ornament, which fixes the order: ordinary, hovered, pressed, then the two
return states. The viewer selects the ordinary frame normally, the hovered frame
while the pointer is inside the control, and the pressed frame while a pointer
button is held inside it. Forcing a state with the inspection key still works
and deterministic captures keep the ordinary frame.

The repeated per-style palette records are the per-state palettes, in the same
order. `Campaign` declares `Palette_Campaign.pcx`,
`Palette_Campaign_MouseOver.pcx`, `Palette_Campaign_Pressed.pcx`,
`Palette_Campaign.pcx`, `Palette_Campaign.pcx`; styles whose records repeat one
file (`MainDisplay`, `Shield_Top`, `Arrow`, `Box`, `MapBox`, the `Font` styles)
have no per-state colour variation. The viewer resolves a control's pixels
through the record for the state it draws (`gui_style_path_at`) and falls back
to the first record for states without their own entry.

## In-game windows

The mission's own windows do not come from `data\gui` at all. Each is one whole
sprite of `data_v\gg_menu\bobs\vg_gui_icons.bmd`, its buttons are sprites of the
same library, and its text uses the `data_v\gg_menu\fonts` fonts
(`viewer_ingame_gui.odin`, `viewer_settler_gui.odin`). Addresses below are
Cultures.exe Build 227.

- **Pixels.** Sprites resolve through the system palette
  `data_v\gg_system\palette.pcx`, index 0 transparent, and land at the point plus
  their signed hotspot. A button draws its shadow first: the sprite at the same
  index of `vg_gui_icons_masked.bmd` (encoding 2), which halves the colour
  beneath. Its icon follows, in the remap table of its kind (0x448212):
  `gui_buttons_yellow`, `gui_buttons_green` and `gui_buttons_small`, each with
  `_mouseover` and `_clicked` variants for the pointer states. The red kind's
  `gui_buttons_red` is not in this installation's `remaptables.cdf`. Its sprite
  (the Go to cross) is already red in the plain palette.
- **Text.** A style (table 0x4b2528) names a font and a 256-entry ramp
  (`data_v\gg_menu\palettes`):
  - style 1 is `font00_7` with `weiss.pcx`; style 3 the same with
    `darkgrey.pcx`; style 4 with `grey.pcx`, which holds a gold ramp; style 6
    is `font00_10` with `weiss.pcx`.
  - A glyph pixel of value v takes `palette[nearest(ramp[v])]`. Here nearest is
    the system palette entry with the least (29|dR|)² + (65|dG|)² + (15|dB|)²,
    and the first such entry wins (0x483a30).
  - Glyph slot = byte − 32. `[` (slot 0x3b) is the master's crown, which every
    master name ("[ Druid") starts with, and 0xa7 is the ↳ indent arrow.
  - A glyph advances its width + 1. A space advances as wide as `i` (3 pixels in
    `font00_7`).
  - Styles 1–6 draw 3 pixels above the given point. There is no shadow or
    blending.
- **Bars** (0x4477f0):
  - A one-pixel bevel: `background_00_dark.pcx` top and left,
    `background_00_bright.pcx` right and bottom.
  - The inner rectangle is tiled with the dark texture from its own corner.
  - Then pct% of the inner width is filled column by column with
    `colorbar_00.pcx`'s palette at `min(255, column share × 255)`. The bar is cut
    off, not squeezed.
  - A master's education bar is a solid fill with palette entry 235.
- **Settler window** (0x44d3b0), at the screen's bottom-right corner:
  - A man's (soldiers included) is sprite 123, 212x380. Everyone else's is
    sprite 167, 212x240.
  - Both carry a live view, a heart (sprite 256 + (100 − life%)/10), the name,
    status icons (table 0x4b3790: lit/dark sprite pairs 203–224, shown by
    class) and a function bar of 20x20 small buttons at (11 + 20i, h − 30).
  - A man's adds the trade, the education bar at (94,54,51,5), info lines from
    (27,97) 12 pixels apart, the diplomas list at (24,175,160,56), and four needs
    rows at y = 252/272/292/312. Each needs row has a label, a bar, two status
    icons, ten pips (286/287) and a "+" button (117).
  - Then the bonus line at (22,334).
- **Change Trade** (0x4418ee): sprite 173, 232x270, placed at the mouse
  (x − 10, y + 20) and kept on the screen.
  - A listbox at (18,30,196,218) with 12-pixel rows. The rows follow the order
    table at 0x4b3d68 ({trainee, master, indent, flags}), not the technology
    tree.
  - The current trade is gold.
  - A list longer than the box gets yellow arrows 170/171 and scrolls a third of
    its height per step.
- **Command ring** (0x44c030): a right-click on one of the player's settlers
  centres the ring on the mouse.
  - Coin k sits at (cx + sin(a)·r − 16, cy − 16 − cos(a)·r), the offsets
    truncated, with a = 40°·k and r = 50. After a full circle the step becomes
    30° and r grows by 35.
  - The commands follow the list at 0x44c588.
  - Go to (110, red) and Assign workplace (101, yellow) wait for a left-click on
    the map, with a hint under the pointer ("Send to", "Choose a workplace").
    A right-press gives the command up.
- **House window** (0x450615), at the screen's bottom-right corner
  (`viewer_house_gui.odin`):
  - The kind follows the house type's `State` flags in `houses.cif` (parser
    0x403e99, ORed into type +0x48 up to the first token that is not a
    number), tested in this order (0x44cc5c): a
    construction site (house byte & 4); 8 storage, the player's own or
    another's; 32 school; 64 barracks; 1 dwelling; 2 workshop; anything else.
    The other flags are 16 fountain and 128 defended.
  - The panel table at 0x4b2be8 (0x38-byte rows: size, frame sprite, live view
    rect, people rect) gives, by kind:

    | Kind | Size | Sprite | Live view | People box | Name at |
    | --- | --- | --- | --- | --- | --- |
    | dwelling (5) | 212x344 | 134 + overlay 135 | 31,19,144,144 | 25,255,156,54 | 29,175 |
    | workshop (6), other (12) | 212x344 | 134 | 31,19,144,144 | 25,255,156,54 | 29,175 |
    | own storage (7) | 300x450 | 136 | 27,17,132,128 | 101,353,167,57 | 173,20 |
    | another's storage (8) | 192x370 | 156 | 26,15,132,128 | none | 28,149 |
    | school (9) | 300x450 | 162 + overlay 163 | 28,15,132,128 | 40,355,220,54 | 172,22 |
    | barracks (10) | 300x450 | 162 | 26,13,128,128 | 35,355,220,54 | 172,20 |
    | construction site (11) | 212x344 | 134 | | | |

  - The live view sits in a one-pixel bevel and is centred on the cell two rows
    above the house's (0x44ce24) at half scale. A click on it, or the Jump to
    house button, centres the map there.
  - The name is the type's `NameText` row of `ongame_houses`, drawn as the first
    info line (style 1, wrapped at width − 20, 0x451e28). Another player's
    storage draws it as plain text instead. The condition bar takes the next
    12-pixel row. On the player's own storage, the line after it reads
    "Capacity %d" (text 329, 0x44f782). The number is the store's size,
    `Level` × 100 from `houses.cif` (set at 0x45d625, read back by 0x41a419).
    The engine writes the shared room instead, as text 329 with the goods held
    followed by "/total" ("Capacity 130/400"; docs/PRODUCTION.md, Storage).
  - The player's storage also lists, by the original's code
    (`docs/research/production/merchants_and_stores.md` §3): up to 5 goods by
    descending demand with max(1, demand/4) "!" (0x44f7cd), the goods with their
    counts, a green marker (icon 0x89) when required > 0 and a red one (0x8a)
    when minimum > 0 (0x449c4c), and the selected good's minimum and required
    with - / + buttons (ids 50004-50007, commands 37-40, step 1 or 10 with the
    input bit 0x02, taken as Shift). Their positions were not read. The engine
    places them itself [A]: the items required right of the live view from y
    46, the goods list at (22, 152, 256x144) with the selected row outlined
    white, the selected good's count and limit at y 300 with - / + at x 236 /
    252, required and minimum at y 316 with - / + at x 106 / 122 and 236 / 252
    (sprites 141 and 117, the settler window's bonus buttons). The limit row is
    the engine's own (the user's per-good limit).
  - The close box is sprite 122 at (w − 29, 10, 19, 19). The function bar
    holds 20x20 small buttons at (15 + 20i, h − 30), from the command list at
    0x44c910 and the house button table 0x4b36b0. The player's own house lists
    Toggle defence mode (153) on a defended house, Trade offers (154) on a
    storage once trading is open, Jump to house (125), Online help (288) and
    Burn (144). Another player's house lists only Jump to house.
  - The people box (control 0x4483e9) shows one figure per person at the
    house, at most 50 (0x448a8f), filled in this order (0x448995): the house's
    places 0..11, then on a storage the player's people whose home list names
    it (0x448aa2, flags 0x10000), then the house's visitor list (0x448bd1).
    A stable bubble sort then orders them by rank: storage residents (0),
    residents by home number (10·(n + 1) + 0..2, n from 0x4187df), workers
    (flag 0x08, 100),
    carriers (0x40, 200), trainees (0x20, 300), constructors (0x10, 500) and
    visitors (1000). Figure i stands at x = 20 + i·step, with step =
    min((w − 40)/(n − 1), 30) summed as a float and truncated, and its feet at
    h − 15. The box takes the mouse only inside its rect, where its figures
    are drawn clipped, and tests the body and a second bob by pixel (0x4485c5,
    0x487bf0), the last figure first. The engine tests body, head and cap by
    opaque pixel.
  - Hovering a figure gives (0x448686) its name; for a man ", ", his trade and
    two spaces; then " (", the roles each after a space, ")": Worker (text
    389), Constructor (390), Trainee (391), Carrier (392), lib 1 text 10 for
    flag 0x10000 and " %s %d" with text 393 ("lives in home number %d") and
    n + 1 for a resident. Without flags it ends " (Visitor)" (394). A click selects one of
    the player's own people (0x44b503).
  - The school adds a listbox at (107,151,162,170) of the master trades the
    owner's tribe knows, crowned and sorted ignoring case (0x4492ad,
    `_stricmp`). A row is gold (style 4) when the chosen pupil may learn it,
    else white. The list keeps a pixel offset: rows sit at y + offset + 12·row,
    clipped to the box, and a wheel step or arrow click moves it h/3 pixels
    (0x448dd4, 0x448e0f), clamped to [h − total − 1, 0] (0x4493bd). Up to
    three pupil slots sit at (34, 148 + 61k, 63, 58), each with a study bar at
    (44, 195 + 61k, 45, 8) and the pupil at (55, 190 + 61k). The hovered slot
    is outlined in grey (palette entry 56) and the chosen one in white (entry
    48), its pupil lit.
  - A left click on the school window's own area chooses the pupil whose slot
    it hits, or none (0x44b711, 0x450e5e); with none chosen the first is shown
    (0x451030). A click on a course row outlines it in white (0x448e3a) and
    sends command 0x22 (house, chosen pupil, job, 0x44b377), which starts that
    course. The row index (+0x70) is cleared by every rebuild of the rows
    (0x4492ec), and the content routine rebuilds them whenever it draws with a
    house selected (0x44fd10); how that interleaves with the list's own draw
    was not traced. The engine keeps the row until another pupil is chosen.
  - Other kinds draw their data with the same parts: a condition bar under the
    name (0x44f1a8), goods rows with an icon, name, right-aligned "%d/%d" and
    arrow (0x44efe5), the dwelling's household icons (0x44f27e), "Production:"
    with - / + buttons (0x450862), a workshop's required goods (0x450b47), the
    storage's trade page, the trade window's offers (0x44faaf)
    and the barracks' recruits (0x44ff38). The engine leaves these out, because
    nothing it models fills them yet; the same holds for the people box's
    residents and constructors, whom the session does not keep.
  - Burn (144) sends the demolish order (`Command_Demolish`). A building site
    (kind 11, not read) opens its type's panel with a progress line instead of
    its own window [A]. Its builders are labelled "(builder)" [A], because
    text 390 (Constructor) is not wired.
- **Build window** (0x444b79, UI mode 4 for placing). In the original it is a
  tree of 37 entries whose art, positions and order were not read. The engine
  uses this stand-in (`viewer_build_gui.odin`) [A]:
  - The C key opens the Change Trade frame (sprite 173, 232x270, placed at the
    mouse like Change Trade) with its listbox (18,30,196,218), 12-pixel rows,
    arrows 170/171 and close box 122 at (w − 29, 6).
  - The rows are the player's build menu by `ongame_houses` name.
  - A row click closes the window and starts placing. Each frame, the
    pointer's cell is snapped to its terrain point. The house's ExtendedArea
    and BaseArea cells are painted as ground tiles, green (60,200,80) when
    the placement check passes and red (220,50,40) when it fails. The verdict
    sits under the pointer in the picking hint's style.
  - A left click sends `Command_Place_Site`. A refusal keeps placing and
    shows the reason as a notice. Escape or a right-press gives up.

Compared with the user's 1920x1080 captures, the engine's windows are
pixel-exact wherever the content is the same. The originals ran in 16-bit
colour, so the comparison quantises the engine's frame to RGB565 first. For the
house window this covers the frame's opaque wood, the close box, the Jump to
house button and the start of the name ("Main" in a storage's name). The school
was checked against an 800x600 screenshot that is not palette-exact; there its
name and course list line up to the pixel, but the colours differ slightly.

## Lobby (player selection)

A double-click (or Enter) on a row of the beginner list (`Select Easy Map Screen`) or the free-game
list (`Select Map Screen`) opens the player selection screen instead of starting the mission. The
tutorials still start at once. The screen is the original's declared `MP Lobby` (evidence:
`docs/research/interface/lobby_screen.md`), added to the focused menu set and the menu flow
(`menu_flow.odin`): its plaque reads "Lobby" (text 60), the parchment box shows the row's map
picture and name, the Viking with the shield stands on the left, the crossed swords (`Start Game`,
action id 146) start the mission, and the signpost (id 106) or Escape returns to the list. Enter on
the lobby is Start. `Chat Back` (sprite 54) has an empty rect and is drawn from its point as the
top-left corner, which frames the chat input and list [I].

gui.cif declares no player rows, so the engine draws them (`viewer_lobby.odin`) at its own
positions [A] (docs/TO_MEASURE.md, Interface): one row per player slot the mission defines (players
0-5 with people or houses in the script; Bone Valley has five), 38 pixels apart from (222, 84),
each with

- the type icon (`gui_rahmen_packed.bmd` sprite 67, a Viking helmet, for the Human; sprite 64, a
  computer, for a Computer), which a left click cycles;
- the names, read-only, in two lines: the player's tribe name (StartUp `NameTribe <p> <text>`,
  "The Sorensens"; the Human's in the orange ramp) and, small below it, the chief (`NameChief`,
  "Ejorn Sorens") and the tribe kind from `Tribe` ("Vikings"; no tribe icon was found). The text
  ids resolve through the map's text file (`data_m\f_010txt.cif`), where `sn <id>` sets an id and
  each following `s` takes the next one [D]. The original names a lobby computer player by his
  NameChief [V 0x46acc8] and the human by the name typed on `MP Player Name`, which this build has
  not; the engine shows the NameChief for both. A player without NameTribe shows his tribe kind,
  one without NameChief "Player N" [A];
- the colour dot (sprite 72 through the `Player Color <name>` palette of the mission's colour);
- the team, "-": the engine has no teams.

At most one slot is Human: a Computer clicked becomes the Human and the previous Human a Computer;
the Human clicked becomes a Computer, so every slot can be Computer (a spectator game). The default
is slot 0 Human, the rest Computer. The plug icons (65/66, open and closed slot) are not used: the
missions' slots are fixed.

The chat list shows a placeholder line: the chat belongs to the network game, which this build has
not. The status line (the screen's `Error Text` field) says whom the human plays, or that the game
is a spectator game.

Start gives the mission its setup (`lobby_setup`): the local player is the Human's slot (the
windows, orders and notices follow it), or none with no Human. Each Computer slot gets the latest
computer player (brain3, `LOBBY_COMPUTER_BRAIN`) when the mission has loaded; it thinks once per
game second, as in the autoplay harness, and orders through `player_command_apply` (docs/AI.md).
With no local player the camera is free, the windows open with the foreign player's view, and every
order the mouse or a window gives is refused; the build window has nothing to build.

## Remaining unknowns

- Runtime meaning of every control argument beyond the validated geometry,
  layout, and style references.
- The short layout part's integer and the signed fifth full-part value.
- Declared-height composition and hotspot placement.
- Mapping the repeated per-style palette records to ordinary/hover/pressed
  states (sprite selection is evidenced, palette selection is not).
- Nine-part stretching/tiling and original hit-testing or focus behavior.
- Text-manager indices, localized string loading, and font glyph/color mapping
  for the front-end menus (the in-game styles are described above).
- Exact screen appearance and interaction compared with the original renderer.
- The original lobby's player rows: positions, which icon marks which slot state, the name field.

These declarations provide a validated import foundation, not a claim that the
current Odin viewer already reproduces every original UI state.
