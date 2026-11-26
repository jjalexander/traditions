# Cultures GUI and window-layout evidence

## Reader and repeatable checks

`tools/cultures_ui.py` reads the decrypted GUI CIF definitions. Its synthetic
suite is installation-independent:

```text
python tools/test_cultures_ui.py
python -I tools/cultures_ui.py --check
python -I tools/cultures_ui.py --layout Papyrus16_Long
```

The optional corpus check reads `D:\GOG Games\Cultures` by default and validates
36 GUI screens, 565 controls, 25 window layouts, 60 sprite-backed layout parts,
and 208 PCX palette/remap references (69 distinct PCX files). It reports metadata only; it does not
export sprite or image pixels. Normal builds and tests do not use the
installation.

## Source structure

`data/gui/gui.cif` and `data/gui/layout.cif` use the strict CIF framing and text
handling in `cultures_archive.py`. `parse_sections()` preserves every field,
argument, and source order using `shlex`; it does not discard arguments whose
semantics are unknown.

`parse_gui()` accepts the six section kinds found in the installed source:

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
are rejected. This acceptance does **not** claim that palette and remap sets
render identically or share runtime behavior; it records the reference kinds
actually present in the source.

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

## Build window (engine stand-in)

The original's build window (0x444b79) is a tree of 37 entries. Its art,
positions and order were not read. The engine (`viewer_build_gui.odin`)
reuses the Change Trade frame instead [A]:

- the frame is sprite 173, 232x270, with the listbox at (18,30,196,218),
  12-pixel rows, arrows 170/171 and close box 122;
- the C key opens it [A];
- a row starts placing, with a green or red footprint preview;
- a left click sends `Command_Place_Site`.

The root `CULTURES_UI_FORMAT.md` has the details under "In-game windows".

## Remaining unknowns

- Runtime meaning of every control argument beyond the validated geometry,
  layout, and style references.
- The short layout part's integer and the signed fifth full-part value.
- Declared-height composition and hotspot placement.
- Palette versus remap selection and all color-index transformations.
- Nine-part stretching/tiling and original hit-testing or focus behavior.
- Text-manager indices, localized string loading, and font glyph/color mapping.
- Exact screen appearance and interaction compared with the original renderer.

These declarations provide a validated import foundation, not a claim that the
current Bevy HUD already reproduces the original UI.
