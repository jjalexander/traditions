viewer-integration =====
# Survey: how a mission runs in the viewer, and where to hook the job system

All line numbers are valid at commit 94908c8 (worktree `job-system-recreation-1cac90`, clean). Each hook also names its proc and a unique code snippet, because another session is editing `viewer.odin`, `viewer_map.odin` and `creatures.odin`, so the numbers will drift. Nothing was built or run. The smoke test writes `test-tmp/` and the installation cache, so the smoke output formats below come from the source code and were not executed.

Build and test commands (README.md:19-21): `odin build src -collection:traditions=src -out:bin/traditions.exe` and `odin test src/cultures`.

## 1. Data structures

### Viewer (src/cultures/viewer.odin:21-64)
- `mode: Viewer_Mode`. The enum is `{ Map, Sprites, GUI, Game }` (line 14).
- `map_view: Map_View` and `map_loaded: bool`.
- `camera: Map_Camera`, which is `{x, y, zoom: f32}` (viewer_map.odin:613).
- `gui: Gui_View` and `gui_loaded`.
- Loading state: `loading, loading_phase, loading_index, load_batch, loading_frames, loading_element, pending_map`.
- Render targets: `game_layer: rl.RenderTexture` (the 800x600 mission layer) and `frame_layer`.
- `game_map: string`, the started map path.
- `selected_creature: int`, an index into `map_view.mission_creature_draws`. The comment says -1 means none.
- `game_notice: string` and `game_notice_until: f64`.
- `screenshot_message_until`, `quit_requested`, and the extraction fields.

There is no job, player or simulation state of any kind.

### Map_View, mission-related fields (viewer_map.odin:139-207)
- `path`
- `mission: Mission_Definition` and `has_mission`
- `house_set: House_Set` and `has_house_set`
- `mission_houses: [dynamic]Mission_House_Draw`
- `creature_set: Creature_Set` and `has_creature_set`
- `animations: Animation_Set` and `walks: Walk_Set`, each with its `has_` flag
- `mission_creature_draws: [dynamic]Mission_Creature_Draw`
- Counters: `unresolved_creatures`, `mission_creatures` (= len(mission.creatures)), `unmodelled_mission_commands`, `unresolved_houses`
- `world_draws: [dynamic]World_Draw`. Each entry is `{kind: .Landscape|.House|.Creature, index, x, y: u16}`, depth-sorted and built once by `prepare_world_order` (viewer_map.odin:362).
- `texture_index: map[Map_Texture_Key]int`. Creature keys are `CREATURE_TEXTURE_BASE (1<<20) + draw_index`.

### Draw structs (viewer_map.odin:425-436)
```odin
Mission_House_Draw :: struct { element: int, x, y: int, player: int }
Mission_Creature_Draw :: struct { animation: int, frame: int, x, y: int, remap: string }
```

**Mission_Creature_Draw has no creature type index, no player/owner and no index back to the script.**
- `animation` is an index into `view.animations.animations`.
- `frame` is a static bob: `animation.bob_offset + animation.bobs[0]`.
- `x, y` is the map cell.
- `remap` is the type's first RemapName.

**Mission_House_Draw keeps `player`, but not the house type name or its index into `house_set`.** `element` is the landscape element index.

### Script structs (mission.odin:22-54)
```odin
Mission_House :: struct { player: int, house_type: string, x, y: int, state: int, has_state: bool, trailing_arguments: int }
Mission_Creature :: struct { player: int, creature_type: int, x, y: int, state: int, has_state: bool, trailing_arguments: int }
Mission_Definition :: struct { cif: Cif, map_file: string, has_start_position: bool, start_x, start_y: int, houses, creatures: [dynamic]..., commands, unmodelled_commands: int }
```
- The full script is kept in `view.mission`, so player, raw type id and house type name are all available there.
- `house_type` slices into `mission.cif`, which is valid while the Map_View lives.
- **There is no local-player concept.** `StartPos <player> <x> <y>` (mission.odin:135-150) validates the player and then discards it. Only x/y are stored, and the last StartPos wins. Every command other than MapFile, StartPos, SetHouse and SetCreature only increments `unmodelled_commands`.

### Definition sets (creatures.odin:11-23, mission.odin:214-224)
- `Creature_Type` keeps `{name, walk_type, has_walk_type, remap_name, has_remap}`.
- `Creature_Set` keeps `{definition: Definition, types, unmodelled_fields}`.
- `House_Definition` keeps `{name, temp_landscape, has_temp_landscape}`.
- `House_Set` keeps `{definition: Definition, houses, unmodelled_fields}`.

The raw `Definition` (cif_text.odin:15-28: `sections: [dynamic]Definition_Section{kind, fields: [dynamic]Definition_Field{key, args: [dynamic]string}}`) is retained. A job module can therefore read the unmodelled job, stock and inhabitant fields straight from `view.creature_set.definition` and `view.house_set.definition` without re-parsing. Two caveats:
- `creature_set.types[i]` is the i-th section with `kind == "CreatureType"`, not `definition.sections[i]`. The same applies to `kind == "House"`.
- Both sets exist only when the mission places creatures (viewer_map.odin:502 returns early) or houses (466 returns early).

Useful helpers:
- `find_house(set: ^House_Set, name: string) -> (int, bool)` (mission.odin:233)
- `find_creature_type(set: ^Creature_Set, type_index: int) -> (^Creature_Type, bool)` (creatures.odin:32)
- `mission_creature_type_index(id: int, declared_types: int) -> (index: int, ok: bool, used_offset: bool)` (creatures.odin:89). Script ids of 100 and up map to id-100.
- `definition_arguments(section: ^Definition_Section, key: string) -> ([]string, bool)` (terrain.odin:136). It returns the last occurrence.
- `section_name(section) -> (string, bool)` (cif_text.odin:188)
- `definition_integer(text) -> (int, bool)` (cif_text.odin:180)
- `entry_name_equal(a, b) -> bool` (archive.odin:27)
- `language_table_entry(table: ^Language_Table, id: int) -> (string, bool)` (language_tab.odin:79). The loaded table is `viewer.gui.language`.

## 2. Mission load path

**Start.** A menu Enter, double-click or `gui.menu_start_requested` reaches `viewer_update` (viewer.odin:651-657). That calls `viewer_start_selected_map(viewer) -> bool` (398), which calls `viewer_start_map(viewer, map_name) -> bool` (375). `viewer_start_map` sets `map_index`, `game_map`, `loading = true` and `loading_phase = 0`. It does not reset `selected_creature`.

**Per frame.** `run_viewer` line 1236 runs `if viewer.loading { viewer_load_creature_batch(&viewer, viewer.load_batch) }`, which calls `viewer_load_creature_batch :: proc(viewer: ^Viewer, batch := 2)` (273).

- **Phase 0** (275-283) calls `viewer_reload_map(viewer)` (420). That runs `destroy_map_view` on the old view (it ends with `view^ = Map_View{}`), then `load_map_view(&viewer.assets, viewer.maps[viewer.map_index])` (viewer_map.odin:220), then centres the camera.
- **Inside `load_map_view`**, line 293 calls `load_map_mission(&view, assets, allocator)` and line 294 calls `load_map_creatures(&view, assets, allocator)`. Line 315 then calls `prepare_world_order(&view)`, which captures draw indices into `world_draws`.
- **`load_map_mission`** (viewer_map.odin:444-499) reads `data_m/<map>_a.cif`, or `<map>.cif` for tutorials, with `parse_mission`. It then parses `houses.cif` (`MAP_HOUSES_PATH`). For each house it runs `find_house` by name, then `find_landscape(TempLandscape)`. Houses that fail are skipped with `unresolved_houses += 1` (lines 483-490). The append is at **492**: `append(&view.mission_houses, Mission_House_Draw{element, x, y, player})`.
- **`load_map_creatures`** (501-549) parses the creature, animation and walk-data CIFs. For each creature it calls `mission_creature_type_index`, then `find_creature_type`, and requires `has_walk_type` and `creature_stand_animation`. Creatures that fail are skipped with `unresolved_creatures += 1` (lines **537, 539**). The append is at **541**: `append(&view.mission_creature_draws, Mission_Creature_Draw{animation, frame, x, y, remap})`.
- **Consequence:** draw index k is the k-th creature that passed the filter. It is *not* `mission.creatures[k]` once anything has been skipped. Houses behave the same way.
- **Phase 1** uploads landscape textures (286-310), then creature textures in batches (311-338).
- **Completion** is at lines **314-320**, the only place `mode` becomes `.Game`:
  ```odin
  if viewer.loading_index >= total {
      map_sprite_pages_seal(&viewer.map_view)
      viewer.loading = false
      viewer.mode = .Game
      return
  }
  ```
  Both the live loop and `viewer_finish_loading` (360-363, used by the smoke test: `for viewer.loading { viewer_load_creature_batch(viewer, 64) }`) pass through this block.

**Invalidation.** `viewer_reload_map` is also called at startup (run_viewer 953, default map `c1_01`, every mode) and by Map-mode cycling (`viewer_cycle_selection`, 563). Any per-draw-index job state must be thrown away whenever `map_view` is rebuilt.

## 3. Frame loop, input and text

### Loop order (run_viewer, viewer.odin:985-1379)
1. Smoke-script switch (988-1228).
2. Map-focus reapply (1231).
3. `viewer_extract_batch` (1235).
4. `viewer_load_creature_batch` (1236).
5. `delta := min(rl.GetFrameTime(), f32(0.1))` (**1237**).
6. `viewer_update(&viewer, delta)` (**1238**).
7. `rl.BeginDrawing()` and `frame_begin` (1239-1240).
8. While extracting or loading, draw that screen and `continue` (1241-1256).
9. Mode switch. The `.Game` case (1258-1286) does the following:
   - Binds `game_layer` at `game_view_size`, which is 800x600 from the GUI RESOLUTION.
   - `draw_map_terrain`, then `draw_mission_selection(&viewer)` (1271), then `game_time := smoke == .None ? rl.GetTime() : 0` (1272), then `draw_map_world(..., game_time)` (1273).
   - `rlgl.DrawRenderBatchActive()` (1276), `EndTextureMode`, `resume_frame_target()`.
   - Blits with `aspect_cover_rect`, which crops instead of letterboxing, at 1281-1283.
10. After the switch, if `smoke == .None`: inspector chrome only for Map, Sprites or unfocused GUI (1323-1324), then `draw_fps_hud()` (1325).
11. `frame_present` (1327).

### Timing
- The only clocks are `delta` (clamped wall-clock frame time, passed to `viewer_update`) and `rl.GetTime()` (forced to 0 in smoke runs).
- There is no simulation tick, pause or game-speed control.
- `ANIMATION_FRAME_SECONDS :: 0.071` (animation.odin:6) drives landscape frames.

### Game-mode input (`viewer_update :: proc(viewer: ^Viewer, delta: f32)`, viewer.odin:574-693)
This is a complete list of everything that fires while `mode == .Game`.

| Line | Input | Effect |
|---|---|---|
| 575-577 | `IsKeyPressed(.F1/.F2/.F3)` | Switches to Map, Sprites or GUI. Unconditional, so it leaves the mission. |
| 578-581 | `IsKeyPressed(.RIGHT/.LEFT/.PAGE_DOWN/.PAGE_UP)` | Calls `viewer_cycle_selection`, which does nothing in `.Game` (566-567). |
| 582 | `IsKeyPressed(.ESCAPE)` | Switches to GUI. Same frame, likely (from reading the code): the GUI block at 636-649 then runs `gui_menu_update`, which reads `IsKeyPressed(.ESCAPE)` again (viewer_gui.odin:1439) and pops one menu screen. |
| 587-590 | `IsKeyDown(.A/.D/.W/.S)` | Camera pan at 420 px/s × delta. |
| 591 | `IsMouseButtonDown(.RIGHT)` | Drag pan with `GetMouseDelta`. |
| 596 | `GetMouseWheelMove` | Zoom about the view centre via `map_zoom_about`. |
| 608 | `IsMouseButtonPressed(.LEFT)` | Selection (see section 4). |
| 622 | `IsKeyPressed(.HOME)` | `viewer_center_map`. |
| 685 | `IsKeyPressed(.F12)` | Screenshot. The file name says "gui" for Game mode. |

- **Free in Game mode:** `.B` and `.F8`.
- **Conflict:** `.A` is held-key camera pan (line 587). An 'a' = assign-workplace binding would pan at the same time unless pan is rebound or gated. Resolving that is the caller's decision.
- A clickable panel also has to swallow left clicks before line 608. Otherwise every click on the panel clears or changes the selection.

### Text in Game mode
- Game mode is deliberately text-free. The comment at viewer.odin:1319-1321 says the game presentation is drawn "without any overlay text". The only overlay is the FPS HUD (`draw_fps_hud`, 697, top-right, window space, interactive runs only).
- **`game_notice` / `game_notice_until` are written but never drawn.** They are assigned at 378-380, 402-404 and 412-414 and freed at 940, and nothing renders them.
- The only notice that is drawn is `gui.menu_notice` (viewer_gui.odin:1522-1524, at 24,136, orange), and only in GUI mode.
- Available text helpers:
  - `HUD_TEXT_SIZE :: 20`, `HUD_TITLE_SIZE :: 30` (viewer.odin:11-12), with `rl.DrawText`.
  - `draw_gui_text :: proc(font_name, style_name: string, text: string, rectangle: rl.Rectangle, scale: f32, offset := rl.Vector2{}, vertical := Gui_Text_Vertical.Centre, outline_override := rl.Color{})` (viewer_gui.odin:893). It uses `rl.GetFontDefault()`, not the installed FNT.

## 4. Selection (commits 48bb2aa and 9a34e39)

- **Click** (viewer.odin:608-621): `layer := game_pointer_to_layer(rl.GetMousePosition(), screenW, screenH, view_width, view_height)` (854, undoes `aspect_cover_rect`). Then `mission_creature_at(&viewer.map_view, layer, &viewer.camera) -> (index: int, ok: bool)` (viewer_map.odin:689). On a hit `selected_creature = picked`, otherwise -1.
- **`mission_creature_at`** walks the draws from last to first. It looks up the cached creature texture (`Map_Texture_Key{CREATURE_TEXTURE_BASE + i, draw.frame}`), skips draws without one, and hit-tests `mission_creature_rect(entry, position, zoom)` (682).
- **Marker:** `draw_mission_selection :: proc(viewer: ^Viewer)` (797-809) draws two `DrawEllipseLines` at the cell centre (`SELECTION_RING_SHADOW`, `SELECTION_RING_COLOR`, 793-794). It is drawn inside `game_layer` between terrain and world (1271), and also in `capture_mission_layer` (813, at 822).
- **Other helpers:**
  - `mission_layer_to_world` (639)
  - `map_cell_at_layer(layer, camera) -> (x, y: int)` (650)
  - `mission_first_drawable_creature` (659)
  - `mission_drawable_creature_in_view(view, assets, camera, w, h) -> int` (669)
- **Initial value bug:** `selected_creature` is never set to -1 at startup. The `Viewer{...}` literal at run_viewer 931 omits it, so it is 0, and neither `viewer_start_map` nor `viewer_reload_map` resets it. Creature 0 therefore shows as selected when a mission starts, and an index from a previous mission survives a mission change. A selected-settler panel would inherit this.

## 5. The `--smoke-test game` path (viewer.odin:1007-1218; exits at `frame >= 11`, line 1377)

| Frame | What it does | Prints (format strings from source, not executed) |
|---|---|---|
| 0 | Drains extraction; lists rows | `SMOKE GAME row=%d label=%q map=%q preview=%q` (Tutorial), `beginner=`, `freeplay=` |
| 1 | Sets `menu_start_requested` | — |
| 2 | One loading batch, then `viewer_finish_loading`; mode is `.Game`; screenshot `test-tmp/game-start.png` | `SMOKE GAME loading batch %d->%d of %d in %.2fs (still loading=%v)`, `SMOKE GAME loading frames=%d`, and at **1060** `SMOKE GAME map=%s houses=%d creatures=%d start_seconds=%.2f`. The map is the Tutorial row 0 map, `data_m/i_001.map` per `mvp/tutorials/01 - first landing/tutorial.cif:3`. Then `viewer_set_mode(.GUI)`. |
| 3 | Single vs double click | `SMOKE GAME single click start=%v double click start=%v (expected false true)` |
| 4 | Double-click start, then Beginner row 0 | `SMOKE GAME double click start_seconds=`, `... double click started map=%s`, and at 1106 `SMOKE GAME beginner start map=%s houses=%d creatures=%d` (expects `f_010`) |
| 5 | Freeplay row 0 | 1117: `SMOKE GAME freeplay start map=%s houses=%d creatures=%d` (expects `f_001`) |
| 6 | Exit action | `SMOKE GAME exit action=%v (expected Quit)` |
| 7 | Heavy map (Beginner row 2); draw timings; `selected_creature = mission_drawable_creature_in_view(...)` (1161); `capture_mission_layer(&viewer, "test-tmp/game-select.png")` | 1163: `SMOKE GAME select creature=%d of %d`; 1167: `SMOKE GAME heavy map=...` |
| 8 | Escape flow | `SMOKE GAME escape went %s -> %s` |
| 9 | `data_m/c1_01.map` | `SMOKE GAME campaign map=...`, then `SMOKE GAME menu ok screen=%s` |

- Failures call `rl.CloseWindow(); os.exit(2)`.
- **The smoke test never runs the live Game branches.** Every case finishes loading and calls `viewer_set_mode(.GUI)` before `viewer_update` (1238) and the draw switch run. Hooks placed in `viewer_update` or in the `.Game` draw case are therefore not exercised by the smoke test.
- A job check line needs an explicit call inside the smoke switch with a fixed dt. The best spots:
  - Right after 1060, in case 2, Tutorial i_001. For example: init the jobs, step N frames with dt = 1/60, then print `SMOKE GAME jobs settlers=%d trades=%d ...`.
  - Right after 1163, in case 7, where a creature is already selected and the per-selection data can be printed.

## 6. Recommended minimal hooks

**Prerequisite: mapping a draw back to its script entry.** Pick one of two options.
- **(A) Add a source index.** Add `source: int` to `Mission_Creature_Draw` and `Mission_House_Draw` (viewer_map.odin:425-436) and set it at the append sites (492, `append(&view.mission_houses, Mission_House_Draw{`; 541, `append(&view.mission_creature_draws, Mission_Creature_Draw{`), with the loop changed to `for creature, source in ...`. That is about 4 lines, but in the contested file. It stays robust if the walking session changes the filter. Existing tests use named-field literals (viewer_map_test.odin:323, 336, 342), so they still compile.
- **(B) Replay the filter.** The job module replays the same skip predicate over `view.mission.creatures`: `mission_creature_type_index` → `find_creature_type` → `has_walk_type` → `creature_stand_animation`. For houses: `find_house` → `has_temp_landscape` → `find_landscape`. This needs no edit to the contested file, but it silently desyncs if the walking session changes `load_map_creatures`. If you choose this, add a length-equality assert against `len(mission_creature_draws)`.

**State location.** Either a package-level global in the new module or one field in `Viewer`. The code already has package globals: `frame_target` and `frame_target_active` (viewer.odin:867-868), `render_vsync_enabled` (789), and `profile_visible` / `rebuild_iterations` (viewer_map.odin:1300-1301). A global means the `Viewer` struct needs no edit.

| Purpose | Hook (proc, anchor snippet, line) | Notes |
|---|---|---|
| Init on mission load | `viewer_load_creature_batch`, inside `if viewer.loading_index >= total {` just before `viewer.mode = .Game` (viewer.odin:318-319). Add `job_session_begin(&viewer.map_view, &viewer.assets)`. | The single place a mission becomes playable. Covers both the interactive and smoke paths. It does not fire for Map-inspector reloads. Free the old state here too, or in `viewer_reload_map` (420-424) if an invalidation is needed for Map mode. |
| Destroy | `run_viewer` defers, next to `defer if viewer.map_loaded { destroy_map_view(&viewer.map_view) }` (935) | One line. |
| Per-frame update + keys | `run_viewer`, right after `viewer_update(&viewer, delta)` (1238). Add `if viewer.mode == .Game && viewer.map_loaded && !viewer.loading { job_frame(&viewer, delta) }`. | One line outside `viewer_update`. `job_frame` can read `IsKeyPressed(.B)` and `IsKeyPressed(.F8)` and `viewer.selected_creature`. An alternative is inside `viewer_update` after the left-click block (`if rl.IsKeyPressed(.HOME) { viewer_center_map(viewer) }`, 622), but `viewer_update` is the more contested area. Whether the walking session will add its own per-frame call at the same spot is unknown (guess). |
| Selected-creature panel | **Option 1, layer space:** in the `.Game` case, after `draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, game_time)` (1273) and before `rlgl.DrawRenderBatchActive()` (1276). **Option 2, window space:** after `rl.DrawTexturePro(viewer.game_layer.texture, source, fit, ...)` (1283). | Option 1 uses the 800x600 game coordinates the original UI uses, but `aspect_cover_rect` crops the layer edges on non-4:3 windows. Option 1 is also absent from `capture_mission_layer` unless added at 823 too. Option 2 is never cropped, but it is not in the layer captures either and must handle window scaling itself. Either option breaks the "text-free game mode" rule at 1319-1321, so update that comment. Guard both with `selected_creature >= 0 && < len(draws)`, and fix the start-at-0 bug (set `selected_creature = -1` in the `Viewer{...}` literal at 931 and in `viewer_start_map`). |
| Keys b / a / F8 | Inside `job_frame` (above). | `.B` and `.F8` are free. `.A` collides with `IsKeyDown(.A)` pan (viewer.odin:587). F1-F3 leave the mission unconditionally. |
| Clicks on the panel | Before `if viewer.mode == .Game && rl.IsMouseButtonPressed(.LEFT) {` (608). | Only needed if the panel is clickable. Otherwise the click deselects the creature. |
| Smoke check line | `run_viewer` smoke `case 2:`, after the `SMOKE GAME map=%s houses=%d creatures=%d start_seconds` print (1060), and optionally `case 7:` after 1163. | Call init and update explicitly with a fixed dt; the live hooks do not run in smoke mode. |

**Tribe-wide unlocking.** Because `StartPos`'s player is discarded and nothing defines a "local player", per-player state must be keyed by `Mission_Creature.player` and `Mission_House.player`. Choosing the human tribe is an open decision. A guess: use the StartPos player, which would need mission.odin to keep it.

## Files read
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/viewer.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/viewer_map.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/viewer_gui.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/viewer_resources.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/viewer_sprites.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/mission.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/cultures/creatures.odin
- H:/Odin Projects/traditions/.claude/worktrees/job-system-recreation-1cac90/src/main.odin

`viewer_resources.odin` and `viewer_sprites.odin` have no mission or session state that matters here: they hold asset archives and the sprite inspector. `Render_Assets.data/visuals/maps` together with `render_asset_bytes(assets, name) -> ([]u8, bool)` (viewer_resources.odin:88) is the way to read job CIFs from the installed game at runtime.

