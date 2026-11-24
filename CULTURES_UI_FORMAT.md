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

## Remaining unknowns

- Runtime meaning of every control argument beyond the validated geometry,
  layout, and style references.
- The short layout part's integer and the signed fifth full-part value.
- Declared-height composition and hotspot placement.
- Mapping the repeated per-style palette records to ordinary/hover/pressed
  states (sprite selection is evidenced, palette selection is not).
- Nine-part stretching/tiling and original hit-testing or focus behavior.
- Text-manager indices, localized string loading, and font glyph/color mapping.
- Exact screen appearance and interaction compared with the original renderer.

These declarations provide a validated import foundation, not a claim that the
current Odin viewer already reproduces every original UI state.
