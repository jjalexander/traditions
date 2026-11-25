reader-patterns =====
# Survey: house style for data readers, tests and `--check` (worktree job-system-recreation-1cac90)

I changed nothing in the repository; `git status --short --ignored` shows only `bin/` and `target/`. The `tools/__pycache__/*.pyc` files are tracked in git and are unchanged. Their mtime of 10:51 is the checkout time, before this session. I ran two small read-only programs from the scratchpad (outside the repo) to look at the installed data, then deleted them. Anything I say about installed data below is marked **[installed obs]**. It is what this one installation shows, not something the code states.

## Test run
`odin test src/cultures` result:
- **109 tests, all passing:** "Finished 109 tests in 102.0958ms. All tests were successful." Wall time was 0.89 s, exit code 0.
- **Runner settings:** 16 threads, memory tracking on.
- **One existing leak warning:** `cultures.row_text_files_resolve_to_their_mission_scripts_and_picture_paths` (`ui_test.odin:739`) leaks 13 allocations, 391 B, from `builder.odin:173`. It does not fail the run.
- **Rule for new tests:** they must free everything, or the runner prints `+++ leak` lines.
- **Stale doc:** `docs/BUILDING.md:105` still says "all 48 synthetic tests".

## 1. Reading a CIF from an archive into a Definition

**Archive layer**
- `ARCHIVE_NAMES :: [3]string{"data.lib","data_m.lib","data_v.lib"}` at `archive.odin:5`.
- `Installation :: struct { root: string, archive_paths: [3]string }` at `installation.odin:16`. The indices follow `ARCHIVE_NAMES`: [0] data.lib, [1] data_m.lib, [2] data_v.lib.
  - `validate_installation :: proc(root: string, allocator := context.allocator) -> (Installation, Installation_Error)` at `:21`.
  - `destroy_installation(^Installation)` at `:68`.
- `installation_archive :: proc(installation: ^Installation, name: string) -> (Archive, Archive_Error)` at `semantic_checks.odin:6`.
  - Matches an archive path by suffix through `extension_is`, then calls `load_archive`. With no match it returns `.Unreadable_File`.
  - It reads the whole .lib file on every call, so each `check_*` reloads `data_v.lib`.
- `load_archive :: proc(path: string, allocator := context.allocator) -> (Archive, Archive_Error)` at `archive.odin:97`. It uses `os.read_entire_file`, and `Archive.data` owns the bytes.
- `archive_read :: proc(archive: ^Archive, name: string) -> ([]u8, bool)` at `archive.odin:109`.
  - Returns a borrowed slice into `archive.data`. Never free it, and don't use it after `destroy_archive`.
  - Lookup uses `entry_name_equal`, so slash direction and ASCII case don't matter. Paths are written as `"data_v/vg_logic/jobs/jobdescription.cif"`.
- `destroy_archive :: proc(archive: ^Archive)` at `archive.odin:119`.
- `entry_name_equal :: proc(a, b: string) -> bool` at `archive.odin:27`. ASCII case-insensitive, and `\` equals `/`. It is also the general case-insensitive name comparison used everywhere.
- Viewer runtime path:
  - `render_asset_bytes :: proc(assets: ^Render_Assets, name: string) -> ([]u8, bool)` at `viewer_resources.odin:88` searches visuals, then data, then maps.
  - `load_render_assets :: proc(installation: ^Installation, allocator := context.allocator) -> (Render_Assets, Render_Error)` at `:36`.
  - Path constants sit at `viewer_map.odin:9-15`, e.g. `MAP_HOUSES_PATH :: "data_v/ve_graphics/houses/houses.cif"` and `MAP_CREATURES_PATH`.
- Binary helpers: `read_u16(data: []u8, at: int) -> u16` at `binary.odin:4` and `read_u32` at `:8`.

**CIF layer** (`cif.odin`)
- `Cif_Error :: enum { None, Too_Short, Unsupported_Header, Invalid_Index, Invalid_Text_Block, Invalid_Line }` at `:3`.
- `Cif_Line :: struct { kind: u8, text: string }` at `:12`. Kind 1 is a section line, kind 2 a field line.
- `Cif :: struct { text: []u8, lines: [dynamic]Cif_Line }` at `:18`. Line text borrows `Cif.text`.
- `decrypt_cif_block :: proc(encrypted, output: []u8)` at `:24`. Key starts at 71, step at 126, step += 33; `out = (v-1) ~ key`.
- `parse_cif :: proc(data: []u8, allocator := context.allocator) -> (Cif, Cif_Error)` at `:35`.
  - Header is sig 65, ver 1, two equal line counts, tag 10, index size = count*4.
  - The text block header is (1, 10, size) and the data must be consumed exactly.
  - Offsets must strictly increase.
  - The index is decrypted into `context.temp_allocator`.
- `destroy_cif :: proc(cif: ^Cif)` at `:94`.

**Definition layer** (`cif_text.odin`)
- `Definition_Error :: enum { None, Invalid_Cif, No_Sections, Field_Outside_Section, Invalid_Field, Invalid_Quote, Invalid_Integer }` at `:5`.
- Types:
  - `Definition_Field :: struct { key: string, args: [dynamic]string }` at `:15`.
  - `Definition_Section :: struct { kind: string, fields: [dynamic]Definition_Field }` at `:20`.
  - `Definition :: struct { cif: Cif, sections: [dynamic]Definition_Section }` at `:25`.
- `parse_definition :: proc(data: []u8, allocator := context.allocator) -> (Definition, Definition_Error)` at `:127`.
  - Every `parse_cif` failure collapses to `.Invalid_Cif`.
  - The key is the text up to the first space or tab. The rest is split by `parse_field_arguments` (`:51`, POSIX-style quoting: `"..."`, `'...'`, backslash escapes).
  - `section.kind` and `field.key` borrow the CIF text. Each arg string is cloned with `allocator` (`clone_bytes`, `:121`).
- `destroy_definition :: proc(definition: ^Definition)` at `:30` frees args, fields, sections and the CIF, then zeroes the struct.
- Fact about allocators: `destroy_cif` and `destroy_definition` take no allocator. Slices and strings are therefore freed with `context.allocator`, while dynamic arrays use their stored allocator. In practice parse and destroy must run under the same `context.allocator`.

**Helpers**
- `definition_arguments :: proc(section: ^Definition_Section, key: string) -> ([]string, bool)` at `terrain.odin:136`.
  - Returns ok only when the key occurs **exactly once**, matched case-insensitively with `entry_name_equal`.
  - With two or more occurrences it returns the last args and `false`.
- `definition_required_arguments(section, key, count: int) -> ([]string, bool)` at `terrain.odin:148`.
- `definition_required_int(section, key) -> (int, bool)` at `terrain.odin:153`.
- `definition_required_string(section, key) -> (string, bool)` at `terrain.odin:161`. Must be non-empty.
- `definition_optional_int(section, key) -> (value: int, present: bool, valid: bool)` at `terrain.odin:169`.
- `definition_optional_string(section, key) -> (string, bool)` at `landscape.odin:97`.
- `landscape_int_field(section, key, required: bool, default_value: int) -> (int, bool)` at `landscape.odin:47`.
- `definition_integer :: proc(text: string) -> (int, bool)` at `cif_text.odin:180`. Base 10 via `strconv.parse_i64_of_base`, range-checked.
- `section_name :: proc(section: ^Definition_Section) -> (string, bool)` at `cif_text.odin:188`. Requires exactly one `Name` field with one non-empty arg.
- `definition_has_kind :: proc(definition: ^Definition, kind: string) -> int` at `cif_text.odin:202` counts sections of that kind.
- `extension_is :: proc(name, extension: string) -> bool` at `corpus.odin:81`. Case-insensitive suffix match.

**Reader pattern** (`creatures.odin:37`, `mission.odin:240`, `creatures.odin:128`)
- Types: `X_Set :: struct { definition: Definition, items: [dynamic]X, unmodelled_fields: int }`.
- `parse_x :: proc(data: []u8, allocator := context.allocator) -> (X_Set, Definition_Error)` works like this:
  - Call `parse_definition` and return its error unchanged.
  - Then `success := false; defer if !success { delete(set.items); destroy_definition(&set.definition) }`.
  - Loop `for &section in set.definition.sections { if section.kind != "House" { continue } ... }`.
  - Required name idiom: `name_args, name_ok := definition_arguments(&section, "Name"); if !name_ok || len(name_args) != 1 || name_args[0] == "" { return X_Set{}, .Invalid_Field }`.
  - Field loop: `for field in section.fields { switch field.key { case "Name", ...: case: set.unmodelled_fields += 1 } }`.
- Item strings borrow `definition` args, so the Set must keep its Definition alive.
- `destroy_x_set :: proc(set: ^X_Set)` starts with `if set == nil { return }`, deletes the items, then `destroy_definition`, then `set^ = X_Set{}`.
- `find_x :: proc(set: ^X_Set, name: string) -> (int, bool)` compares with `entry_name_equal`.
- Index-keyed lookup, e.g. `find_creature_type :: proc(set: ^Creature_Set, type_index: int) -> (^Creature_Type, bool)` at `creatures.odin:32`.
  - The creature index is the order of the `CreatureType` sections only; `view_only` is skipped.
- Matching is mixed: `section.kind ==` and `switch field.key` are case-sensitive, while `definition_arguments` and `section_name` are case-insensitive.

## 2. Test fixtures, naming, running

**Location and form**
- Tests live in the same package (`package cultures`) in `src/cultures/<module>_test.odin`, with `import "core:testing"`.
- Each test is `@(test)` plus `name :: proc(t: ^testing.T)`, using `testing.expect_value(t, got, want)` and `testing.expect(t, cond)`.
- Run with `odin test src/cultures`. Build with `odin build src -collection:traditions=src -out:bin/traditions.exe`.

**Fixture helpers** (all in-memory)
- `append_u16 :: proc(buffer: ^[dynamic]u8, value: u16)` at `cif_test.odin:5`, and `append_u32` at `:9`.
- `encrypt_cif_test_block :: proc(plain: []u8, allocator := context.allocator) -> []u8` at `cif_test.odin:13`. Inverse of the decrypt: `(v ~ key) + 1`.
- `valid_cif_fixture :: proc() -> [dynamic]u8` at `cif_test.odin:25`. Fixed two-line CIF.
- **Main helper:** `make_cif_text_fixture :: proc(lines: []Cif_Line, allocator := context.allocator) -> [dynamic]u8` at `cif_text_test.odin:5`. Builds a complete encrypted CIF from lines; the caller does `defer delete(data)`.
- `delete_test_arguments :: proc(args: ^[dynamic]string)` at `cif_text_test.odin:35`.
- `make_language_table_fixture :: proc(entries: []string) -> [dynamic]u8` at `language_tab_test.odin:5`. Also works for the `.sal` text files (see §4).

**Example in house style** (`mission_test.odin:84-111`)
```odin
@(test)
house_definitions_map_types_to_their_landscape_artwork :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"stock_house\""},
		{kind = 2, text = "BuildTime 30"}, ...}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_houses(data[:])
	defer destroy_house_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	index, found := find_house(&set, "STOCK_HOUSE")
	...
	testing.expect_value(t, set.unmodelled_fields, 3)
}
```

**Naming and coverage**
- Test names are full snake_case sentences: `<subject>_<verb>_<behaviour>`. Examples: `mission_script_rejects_malformed_placement_commands`, `creature_types_resolve_walk_animation_and_default_remap`, `argument_parser_rejects_unclosed_quotes_and_trailing_escapes`.
- Rejection tests mutate one line at a time and check the specific error enum (`cif_text_test.odin:200-223`).
- There is no helper for optional installed-data tests: no `get_env` or `lookup_env`, and no test reads Cultures files.
  - The rule is at `ODIN_FOUNDATION.md:50-51`: tests "construct all archive/CIF fixtures in memory or temporary directories. They never read Cultures files".
  - The only filesystem test writes to `test-tmp/cultures-installation` and cleans up (`archive_test.odin:74-97`).
  - Installed data is exercised only through `--check` and `tools/probes`.

## 3. How `--check` is built

**Entry and exit**
- `main.odin:157-164` calls `cultures.check_corpus(&installation)`.
- When it is not ok: `eprintln("Corpus check found corrupt supported assets; see diagnostics above.")` and `os.exit(1)`.
- Otherwise: `printfln("Validated Cultures installation: %s", installation.root)`.

**`check_corpus`** (`corpus.odin:132`, returns `(Corpus_Stats, bool)` with ok = `corrupt_files == 0`)
- Per-format checks are a `switch` on the extension of every archive entry (`corpus.odin:147-272`), e.g. the `.tab` case at `:219`.
- On success it bumps `stats.<fmt>_files` and its sizes.
- On `.Unsupported_Header` it calls `corpus_unsupported(&stats, name, reason)` (`:122`), which prints to stdout `"UNSUPPORTED %s: %s"`.
- On other errors it calls `corpus_corrupt(&stats, name, error: $E)` (`:127`), which bumps `corrupt_files` and prints to stderr `"CORRUPT %s: %v"`.
- Entries with no reader fall to `other_entries` and per-extension counts. The comment says: "Do not claim to have examined formats for which no reader exists."
- It then calls `run_semantic_checks(installation, &stats)` (`corpus.odin:275`, defined `semantic_checks.odin:648`), which calls in order:
  - `check_animation_semantics`
  - `check_mission_semantics`
  - `check_map_landscape_semantics`
  - `check_remap_semantics`
  - `check_terrain_semantics`
  - `check_gui_semantics`
- Every check has the signature `check_x_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats)`.
- Counters are fields of `Corpus_Stats` (`corpus.odin:23-79`, plain `int` fields such as `mission_houses_unresolved`).

**Summary lines** (stdout, `fmt.printfln`, `corpus.odin:276-342`), in this order:
1. `Checked %d archive entries: %d CIF (%d lines), %d PCX ...`
2. `Remaps: ...`
3. `Terrain: ...`
4. `Animations: %d declarations, %d frames; %d directly resolved; %d unresolved original references`
5. `GUI: ...`
6. `Language tables: %d supported, %d original byte strings, exactly indexed and NUL-terminated`
7. `Missions: %d scripts, %d placed houses (%d unresolved), %d placed creatures (...), %d unmodelled script commands`
8. `Map landscapes: ...`
9. `Map families: ...`
10. `Maps: ... %d unsupported; %d corrupt; %d entries in other/unexamined formats`
11. `Other formats: <count> <.ext> ...`, largest group first.

`docs/ODIN_FOUNDATION.md:239-248` holds a sample of this output, which a new line should also update.

**Diagnostic conventions inside semantic checks**
- Missing or corrupt required file: `stats.corrupt_files += 1` plus a stderr line like `fmt.eprintln("CORRUPT installation: missing house definitions")` or `fmt.eprintfln("CORRUPT house definitions: %v", err)`. The check then returns.
- Unresolved original cross-reference: a stdout line `fmt.printfln("UNRESOLVED <KIND> %s: %s", path, name)` plus a dedicated counter. It does not count as corruption. Examples:
  - `UNRESOLVED MISSION HOUSE %s: %s landscape %s` at `semantic_checks.odin:640`
  - `UNRESOLVED ANIMATION %s: %v at frame %d (%s)` at `:115`
- Inconsistency: `check_mission_semantics` returns silently when `data_v.lib` or `landscapedefs.cif` fails (`:538`, `:581-584`).

**Cross-check example** (`check_mission_semantics`, `semantic_checks.odin:536-646`)
- Inputs, with the creature, animation and walk tables each optional through a `has_*` flag:
  - `parse_houses` (houses.cif)
  - `parse_creatures`
  - `parse_animations`
  - `parse_walk_data`
  - `parse_landscape`
- For each `data_m` map's `<map>_a.cif` (`parse_mission`), each `SetHouse` type is resolved through `find_house`, then `houses[i].temp_landscape`, then `find_landscape`.
- Each creature is resolved through `mission_creature_type_index` (`creatures.odin:89`), then `find_creature_type`, then `creature_stand_animation`.
- Result counters are summed into stats.

**Existing readers for the job-related data**
- **houses.cif:** `parse_houses :: proc(data: []u8, allocator := context.allocator) -> (House_Set, Definition_Error)` at `mission.odin:240`.
  - It models only `Name` and `TempLandscape`: `House_Definition { name, temp_landscape: string, has_temp_landscape: bool }` at `:214`.
  - `House_Set { definition, houses, unmodelled_fields }` at `:220`; `destroy_house_set` at `:226`; `find_house(set, name) -> (int, bool)` at `:233`.
  - Inhabitant, NumberOfWorkers, Stock, Production, Level, BuildTime, NameText and the rest only increment `unmodelled_fields`.
  - It lives in `mission.odin`, not its own file.
- **Creature fields:** `parse_creatures` (`creatures.odin:37`) models Name, WalkType and RemapName.
  - MasterJob, JobLevel, AllowsJobType, ForbidsJobType, EducatesJobType, MasterType and NameText all go to `case: set.unmodelled_fields += 1`.
  - The header comment at `creatures.odin:5-9` says they "describe jobs, inventory and social behaviour and are counted as unmodelled rather than interpreted".
  - A test fixture includes `AllowsJobType 50` (`mission_test.odin:151`).
- **tribes.cif, jobdescription.cif, goods.cif:** no Odin reader. They are named only in the docstring of `tools/cultures_archive.py`, a read-only Python inspector (`--list`, `--show ENTRY`).

**[installed obs]** The `--show` output shows which keys repeat. These are the keys that must be read by iterating `section.fields`, because `definition_arguments` fails on duplicates:
- **`data_v/vg_logic/tribes/tribes.cif`:**
  - 5 `[TribeDescription]` sections.
  - Keys: `JobsAllowsHouse` 52, `AllowedHouses` 39, `OverlayRange` 37, `StartHouses` 29, `AllowedJobs` 12, `TribeId` 5, `HouseNeedsHouses` 4, `ColorReplacement` 3.
- **`data_v/vg_logic/jobs/jobdescription.cif`:** 10 `[JobDescription]` sections, each with `Job`, `JobEducationValue`, `Motivate`, `Energy` and `Condition`.
- **`data_v/ve_graphics/goods/goods.cif`:** 28 `[Good]` sections with `Name`, `NameText` and `Type` once each, plus `Gfx` 140.
- **houses.cif:**
  - 73 `[House]` sections.
  - `Inhabitant` 126 (1 arg, repeated), `Stock` 100 (6 args), `NumberOfWorkers` 36 (1), `Production` 32 (2), `Level` 71 (1), `BuildTime` 67 (1), `NameText` 77 (1).
  - `NameText` appears twice in `maya_temple`, `maya_tower`, `maya_goldsmith` and `maya_goldmine`.
- **z_creature_descriptions.cif:**
  - 99 `CreatureType` sections.
  - `MasterJob` and `JobLevel` appear once in every section (1 arg).
  - `MasterType` takes 1 arg (17 sections), 2 args (34) or 3 args (48).
  - `AllowsJobType` 32, `ForbidsJobType` 30, `EducatesJobType` 36, each 1 arg and repeated within a section.
  - `NameText` appears in 98 sections (1 arg); `escimo archer` has none.
- `data_v/vg_logic/humans/humannames.cif` also exists.

## 4. Language and text tables

**Reader** (`language_tab.odin`)
- `Language_Table_Error :: enum { None, Too_Short, Unsupported_Header, Invalid_Index, Invalid_Text_Block, Invalid_String }` at `:3`.
- `Language_Table :: struct { text: []u8, offsets: []u32, entries: [dynamic]string }` at `:12`.
- `parse_language_table :: proc(data: []u8, allocator := context.allocator) -> (Language_Table, Language_Table_Error)` at `:22`.
  - Same framing as CIF, but the records are contiguous NUL-terminated strings with no kind byte.
  - Bytes are kept verbatim in the original encoding, not UTF-8, because FNT glyph slots use those bytes.
- `language_table_entry :: proc(table: ^Language_Table, id: int) -> (string, bool)` at `:79`. Bounds-checked.
- `destroy_language_table :: proc(table: ^Language_Table, allocator := context.allocator)` at `:84`.

**How the engine loads text today:** only the GUI table.
- `viewer_gui.odin:200-208` calls `gui_default_language_path(&view.gui)` (`ui.odin:229`). That picks the `TEXTMANAGER "<path>" 0` field in gui.cif's `TEXTMANAGER` section.
- **[installed obs]** That field is `GUI\Language_Eng.tab` (id 1 is `GUI\Language_Ger.tab`).
- The path is passed through `gui_archive_path` (adds `data/`), then `render_asset_bytes`, then `parse_language_table`.
- GUI ids come from `gui_display_text_id` (`ui.odin:213`).
- Archive entries: `data/gui/language_eng.tab` and `data/gui/language_ger.tab`, 161 entries each.
- Nothing resolves `NameText` today.

**[installed obs] Where the `NameText` strings live:** `data_v/gg_text/*.sal`. There are 21 files there plus `data_m/c1_txt/c1_txt.sal`:

| File (each in `_eng`, `_ger`, `_fra`) | Entries |
| --- | --- |
| `ongame_creatures_<lang>.sal` | 87 |
| `ongame_houses_<lang>.sal` | 134 |
| `ongame_goods_<lang>.sal` | 112 |
| `ongame_misc_<lang>.sal` | 429 |
| `ongame_misc_2_<lang>.sal` | 102 |
| `ongame_creat_feedback_<lang>.sal` | 61 |
| `system_<lang>.sal` | 40 |

- My scratch run (outside the repo) parsed all 22 `.sal` files and both `.tab` files with the existing `parse_language_table`, and every one returned `.None`.
- `--check` does not dispatch `.sal`: `corpus.odin:219` handles only `.tab`, so the 22 `.sal` files are counted under "Other formats".
- **Creatures, empirical match:**
  - With `NameText` read through `definition_required_int`, then `language_table_entry` on `ongame_creatures_eng.sal`: civilian 1 → "Civilian", carrier_a_trainee 58 → "Carrier", carrier_a_master 59 → "[ Carrier" (verbatim, including the leading "[ "), berrycollector_trainee 2 → "Fruit Collector", woodworker_trainee 28 → "Woodcutter".
  - All 98 ids are in range.
  - Nothing in the code or docs declares this link; it rests on these samples.
- **Houses and goods, a guess:** they probably index `ongame_houses_*` and `ongame_goods_*`. Only entry 0 was checked: residence_tent `NameText 0` → "Dwelling tent", Stone `NameText 0` → "stone". House ids step by 2 and goods ids by 4; I have not interpreted that.
- The code has no language-selection logic for `gg_text`. Choosing `_eng` to match the GUI id-0 table would be a design choice, not existing behaviour.

## 5. Conventions
- **Names:**
  - procs and fields: snake_case, verb first (`parse_x`, `destroy_x`, `find_x`, `check_x_semantics`, `x_entry`)
  - types and enum members: Ada_Case (`Creature_Set`, `Definition_Error.Invalid_Field`)
  - constants: SCREAMING_SNAKE (`MAX_MISSION_HOUSES`, `MISSION_CREATURE_ID_OFFSET`)
  - presence flags pair with values: `has_x: bool` next to `x`
  - indentation: tabs
- **Errors:**
  - One enum per format, starting with `None`.
  - Readers built on `Definition` reuse `Definition_Error` (creatures, houses, walk data, all with `.Invalid_Field` for arity or name problems).
  - Stricter formats have their own enum: `Landscape_Error` (`landscape.odin:3`), `Mission_Error` (`mission.odin:10`).
  - Failure returns a zero value plus the error, with cleanup done by `defer if !success`.
- **Comments:** `//` only, no block comments.
  - A file or type header names the installed file in backticks and says what is modelled and what is counted (`creatures.odin:5-9`, `mission.odin:3-8`, `:211-213`).
  - Proc comments often start with the proc name (`// walk_preview_animation prefers ...`).
  - Comments cite installed evidence, e.g. the five identical good_water redeclarations at `landscape.odin:125-127` and ids 179..196 at `creatures.odin:82-86`.
- **Unknown-field rule** (`ODIN_FOUNDATION.md:45-46`: "unknown higher-level field semantics are not guessed"; `:54-56`: a format counts as supported only with "strict synthetic tests and an optional installed-corpus check. Unknown bytes and fields remain preserved"). Two policies coexist:
  1. **Reject:** the landscape reader whitelists fields with `landscape_field_known` (`landscape.odin:34`) and returns `.Unknown_Field` or `.Unknown_Section` (`:113-118`); animations do the same with `Animation_Error.Unknown_Field`.
  2. **Count, don't interpret:** creatures, houses and missions increment `unmodelled_fields` or `unmodelled_commands` and report the counts. Mission `--check` prints "unmodelled script commands".
  - Inferred mappings must stay visible in the output; for example, the `100+index` animal-id offset is counted and printed.

## Probes
- Location and form: `tools/probes/<name>.odin`, `package main`, importing `p "../probe"` and `traditions "traditions:cultures"`.
- Shared helpers in `tools/probe/support.odin`:
  - `p.parse_args(name, extra) -> Args{game, out, rest}`
  - `p.open_archive(game, "data_v.lib") -> (Archive, bool)`
- Run with `odin run tools/probes/mission_report.odin -file -collection:traditions=src -- --game "D:/GOG Games/Cultures" c1_01`.
- They print with `fmt.println` to stdout and are listed in the table in `tools/probes/README.md`.
- They are diagnostics only and are never called by the engine, tests or `--check` (`ODIN_FOUNDATION.md:234-237`).

