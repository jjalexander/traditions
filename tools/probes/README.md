# Installed-data probes

Small Odin programs used to inspect a legal Cultures (2000) installation while
implementing and verifying the readers. They never bundle, copy, or cache
proprietary data: each probe opens the archives under `--game` at runtime and
prints findings to stdout or writes PPM images to `--out`.

Build and run one probe with the repository as the working directory:

```sh
odin run tools/probes/mission_report.odin -file -collection:traditions=src \
    -- --game "D:/GOG Games/Cultures" c1_01
```

`-file` keeps each probe a single program; the shared helpers live in
`tools/probe/support.odin`. `--out` defaults to `test-tmp`, which is ignored by
git, so generated images never enter source control.

| Probe | Purpose |
| --- | --- |
| `mission_report.odin` | Mission script contents: `MapFile`, `StartPos`, placed houses with the landscape element named by `houses.cif`'s `TempLandscape`, and creature counts per declared type. Optional map-name filter. |
| `terrain_report.odin` | Terrain group composition per map as percentages, plus the pattern of one cell (`--cell X,Y`). |
| `landscape_refs.odin` | Resolves every unique landscape placement name in the installed maps and reports missing libraries and frame ranges that exceed their library. |
| `shadow_ranges.odin` | Lists landscape elements whose declared shadow range exceeds the masked library, together with how many placements are reachable in the installed maps. |
| `atlas_dump.odin` | Writes terrain/transition atlas PCX files as PPM with palette index zero shown as magenta, exposing authored margins (`[set-id ...]`). |
| `palette_dump.odin` | Prints a PCX's 256-entry palette and writes its raster as PPM (`--archive` selects the library). |
| `gui_report.odin` | Parsed GUI declaration: manager singletons, style palette/remap records in declaration order, screens with their controls, sprites, text ids, control rectangles, full listbox/palette-button arguments, and the layout part summary. Optional screen-name filter. |
| `house_footprints.odin` | Each house's door (`EntryPoint`) and its element's `BaseArea`, `ExtendedArea` and `SpecialArea` vertex counts, with where the door falls and a summary (see `CULTURES_HOUSE_FORMAT.md`). Optional house-name filter. |
| `placement_flags.odin` | Which map cells a placement's `BaseArea`/`ExtendedArea` offsets fall on: rates of each `sfgm`/`2ocm`/`rtsm` bit at the candidate cells, per anchor-row parity. Settles the footprint index rule (`footprint_cell`). |
| `ground_grid.odin` | Candidate global grids compared over every map and mission: overlap counts, placement row/column parities, adjacent-row symmetry (the half-cell odd-row shift), element shape symmetry, and anchor elevation spread. |
| `sprite_sheet.odin` | Writes a BMD sprite range as PPM with either a named palette PCX or a grey ramp (`--library`, `--palette`, `--archive`, `first-last`). |

Examples used while establishing the campaign-mission view:

```sh
# Which map a campaign mission uses and where its settlement starts
odin run tools/probes/mission_report.odin -file -collection:traditions=src \
    -- --game "$GAME" c1_01

# Terrain at the ship-house cell
odin run tools/probes/terrain_report.odin -file -collection:traditions=src \
    -- --game "$GAME" c1_01 --cell 222,128

# Atlas margins that cause dark cell edges
odin run tools/probes/atlas_dump.odin -file -collection:traditions=src \
    -- --game "$GAME" 1 2 3 6
```

These probes are diagnostics, not build dependencies: the engine, tests, and
`--check` never invoke them.
