# Recreating Cultures (2000)

## Target

The long-term target is a playable recreation of the original Cultures, using the installed game as its reference. This is a different target from the earlier Cultures-inspired survival design: where the two disagree, original behavior is the desired default.

Start with the Viking single-player game. Campaign fidelity, original graphics, military gameplay, and secondary features are separate milestones rather than prerequisites for the first playable slice. Multiplayer and the original editor are not initial targets.

The local reference installation is `D:/GOG Games/Cultures`. Tools accept another installation path so development does not depend on one machine. The Rust simulation and normal game data must remain runnable without that installation; original files are references for extraction, comparison, and tests, not runtime dependencies. Do not add proprietary game assets to source control without a separate distribution decision.

## Verified source material

The `data_l/*.lib` archives have a simple indexed format, and their `.cif` definition files are decrypted by `tools/cultures_archive.py`. Inventory of the installed copy:

| Archive | Entries | Relevant contents |
|---|---:|---|
| `data.lib` | 145 | Shared images, fonts, sounds, definitions and model data |
| `data_m.lib` | 475 | 45 `.map` files, mission definitions, campaign scripts and localized text |
| `data_v.lib` | 913 | Viking graphics, models, audio, terrain, houses, goods, tribes, jobs and creature definitions |

The mission archive includes maps `c1_01` through `c1_13`, `f_001` through `f_012`, tutorial maps, and multiplayer/skirmish maps. Their encrypted CIF companions provide a source for mission behavior and starting conditions. Map bytes and mission semantics still need format analysis; a filename's presence must not be mistaken for support for that mission.

Definitions already identified include:

- `data_v/ve_graphics/landscape/landscapedefs.cif`
- `data_v/ve_graphics/houses/houses.cif`
- `data_v/ve_graphics/goods/goods.cif`
- `data_v/vg_logic/tribes/tribes.cif`
- `data_v/vg_logic/jobs/jobdescription.cif`
- `data_v/ve_graphics/creatures/z_creature_descriptions.cif`
- `data_v/ve_graphics/creatures/z_animation_descriptions.cif`

The older footprint extractor now uses the common archive reader. Its `--check` currently confirms all 37 Viking footprints and doors against the installation. That is a verified match only for those footprint properties, not for complete building behavior.

Reference readers now also cover PCX images, BMD sprites, FNT bitmap fonts, textual animation declarations, and the GUI/window-layout definitions. `CULTURES_GRAPHICS_FORMAT.md` and `CULTURES_UI_FORMAT.md` record byte layouts, corpus checks, source irregularities, and unresolved semantics. `CULTURES_CDF_FORMAT.md` preserves preliminary serialized-CDF observations without treating guessed fields as established. Serialized CDF records, palette/remap composition, original text rendering, and unresolved animation fallbacks remain open; readable declarations are not evidence that the original renderer has been reproduced.

## Working rules

1. **Record evidence.** Mark mechanics as extracted data, manual documentation, observed game behavior, or an approximation. Do not silently turn guesses into confirmed rules.
2. **Keep the simulation independent.** `survival_sim` remains deterministic, renderer-independent and testable headlessly.
3. **Separate original rules from compatibility.** Existing survival behavior must not constrain an original-rule implementation. If a behavior is retained temporarily as a placeholder, say so.
4. **Build vertical slices.** A small original scenario playable end to end is more useful than disconnected, partially decoded systems.
5. **Test extracted constants and simulation behavior.** Use exact data comparisons where formats are known and regression tests for game rules. Tests requiring the proprietary installation must be optional and clearly named.
6. **Do not claim binary or behavioral equivalence prematurely.** Matching a definition or appearance does not establish that the original simulation is reproduced.

## Milestones

### 0. Reference tooling — started

- [x] Index archives without extracting them.
- [x] Decrypt and print CIF files.
- [x] Compare Viking footprints and doors.
- [ ] Export searchable, structured summaries of houses, goods, jobs and tribes.
- [x] Decode map headers, compressed layers and landscape placements; document known and unknown fields.
- [x] Decode PCX images, BMD sprites and FNT bitmap fonts, with strict synthetic and corpus checks.
- [x] Parse textual animation declarations and audit their direct BMD references without hiding unresolved references.
- [x] Parse GUI screens, styles, and nine-part layouts; cross-check referenced sprites, fonts, palettes, and remaps.
- [ ] Establish serialized CDF records, palette/remap composition, unresolved animation fallbacks, and original-renderer comparisons.
- [x] Add synthetic format tests alongside optional checks against the installation.

### 1. Original economy and settlement rules

- Reconcile the manual, CIF definitions and current TOML descriptions.
- Specify resources, recipes, job prerequisites, construction costs, storage and carrying accurately.
- Replace approximations in household needs, domestic work and logistics with observed original behavior.
- Reproduce one manageable settlement using deterministic headless tests.
- Keep current procedural graphics temporarily so rendering does not block rule work.

### 2. First original scenario

- Decode terrain, heights, resources, roads and starting entities for a selected original map.
- Decode its starting group, objectives, events and victory/failure conditions.
- Load that scenario from ordinary recreated data, not by requiring Cultures at runtime.
- Compare its initial state against the reference and complete it in an automated test.

**Tutorial 1 (`i_001`) is the selected first vertical slice.** It has one Viking player, four settlers, a ship headquarters, wildlife and five sequential hunting/housing/family stages, with no enemy settlement, trade or combat. Tutorial 2 reuses its map. See `CULTURES_TUTORIAL_1.md` for the verified startup state, mission sequence and capability gaps. `CULTURES_MAP_FORMAT.md` records the decoded binary structures.

### 3. Original presentation

- Decode terrain images, building models/sprites, settler animations, palettes and UI graphics.
- Reproduce camera projection, animation timing, selection feedback and information panels.
- Keep procedural assets as fallback and development aids, including the building gallery.

### 4. Military game

- Military professions and their prerequisite economy.
- Equipment, training, unit orders, hostile tribes and combat.
- Towers, defensive behavior and mission-specific military events.

### 5. Complete single-player game

- All campaign scenarios, tutorials and free-play modes.
- Save/load, campaign progression, localized text and original audio.
- Behavioral comparisons for late-game and combat systems.

### 6. Secondary targets

Only after the core recreation: multiplayer, editor support, extra platforms, quality-of-life options and non-original content. These should be optional extensions rather than changes to the faithful default mode.

## Immediate next task

Associate the decoded `i_001` layers with terrain geometry using small original editor maps, then import its landscape names/placements into recreated map data. Decode the original creature definitions needed for Tutorial 1's settlers and wildlife. In parallel, summarize the original goods/jobs/tribes definitions into a gap list against `survival_sim`; the scenario's mission evaluator should implement only opcode meanings supported by cross-scenario evidence.
