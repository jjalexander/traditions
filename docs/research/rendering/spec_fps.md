## Frame-rate drop when zoomed out: measurements, causes and a tested fix

**Result:** I built the fixes as a prototype in a scratch copy. At full zoom-out (0.20) on a 1920x1061 window the frame rate rose by 9–35x. On the default build, which is what CI and `BUILDING.md` use, every map now runs at 71–109 fps where it ran at 2.3–11.8. On an `-o:speed` build it runs at 170–338 fps where it ran at 7.5–28.5.

The patch applies to the current worktree (`git apply --check` returns 0, with line offsets). The clean fixed tree builds, all 149 tests pass, and the map and game smoke tests exit 0. Output is pixel-identical except for a few pixels on terrain triangle edges, explained in the pixel section.

Two things to know before reading the numbers:
- **Snapshot:** everything was measured on commit `f98bd1e`. Other sessions modified files in the worktree while I worked (`git status` now shows many `M` files). I never edited the repo. The draw call sites the patch touches are the same in the current tree.
- **Window:** the window was 1920x1061 (the monitor clamped it from 1080). The over-draw described below grows with window size.

### What I measured with
- **Harness:** instrumented copy at (scratch analysis, not kept). It has its own git repo; `git -C <that dir> diff` shows the instrumentation (mostly `cultures/profile.odin` plus hooks in `main.odin` and `viewer.odin`).
- **Options added:** `--profile <map>`, `--profile-zoom`, `--profile-select`, `--profile-capture`, and `--profile-no-{cull,match,batch,page,creature}-fix` to switch each fix off.
- **Method:** the map is opened in Game mode with the camera pinned at the map centre and clamped. I timed each phase with `time.tick_now` (optionally followed by a flush and `glFinish`) and counted cells, triangles, terrain batches (draw calls), transition lookups, sprites and texture switches. Each figure is the average of 300 frames after 30 warm-up frames.
- **Caveat:** the before/after numbers come from that copy with fixes switched by flags. The clean tree (`src_fix`) was verified by build, tests and smoke tests only.
- **Raw results:** (scratch analysis, not kept)
- **Zoom limits:** `map_zoom_about` (viewer.odin:1086) clamps zoom to 0.20–3.0; the session's default is 1.0, or 0.75 without a start position. The map is drawn into an 800x600 layer (`game_view_size`) and then scaled up to cover the window. At 16:9 only layer rows 79–521 are visible (`game_visible_layer`).

### Measured breakdown, frame time in ms (fps)

| build | map, zoom | before: frame / terrain / world | after: frame / terrain / world |
|---|---|---|---|
| default | c1_01 (260x200), 0.2 | 84.4 (11.8) / 59.3 / 25.1 | 9.2 (109) / 6.1 / 2.9 |
| default | c1_01, 1.0 | 29.5 (33.9) / 25.5 / 3.9 | 0.95 (1048) / 0.65 / 0.11 |
| default | c1_05 (400x400), 0.2 | 442.7 (2.3) / 402 / 40.4 | 12.6 (79.5) / 6.9 / 5.3 |
| default | c1_05, 1.0 | 90.5 (11.0) / 83.5 / 6.9 | 1.5 (679) |
| default | m_009 (500x500), 0.2 | timed out (under ~2 fps) | 14.1 (71.1) / 6.2 / 7.7 |
| default | m_009, 0.5 | 181 (5.5) / 172 / 8.7 | 3.1 (318) |
| default | m_009, 1.0 | 73.4 (13.6) / 71.0 / 2.3 | 1.6 (633) |
| `-o:speed` | c1_01, 0.2 | 35.1 (28.5) / 23.9 / 11.1 | 2.96 (338) / 1.8 / 1.1 |
| `-o:speed` | c1_05, 0.2 | 102 (9.8) / 85.5 / 16.5 | 4.4 (229) |
| `-o:speed` | m_009, 0.2 | 133.9 (7.5) / 109 / 24.6 | 5.9 (170) / 2.0 / 3.8 |
| `-o:speed` | m_009, 1.0 | 13.7 (72.9) | 0.94 (1068) |

- **Other phases:** the simulation update, job tick, GUI, the blit and Present were about 0 ms throughout. `sort_world_draws` runs only at load. Per-frame allocations: none measured as significant.
- **Settler selected:** the settler window's live view phase went from 9.0 ms to 0.37 ms (c1_01, zoom 0.2, default build).
- **GPU vs driver:** on c1_01 with the other fixes on and batching off, Present takes 7 ms. That cost is driver time from about 2,900 terrain draw calls.
- **Which build the user runs:** CI and `BUILDING.md` use the default build; `docs/VISUAL_PARITY.md` uses `-o:speed`. The reported ~25 fps fits `-o:speed` on c1_01 (28.5) or the default build at zoom 1.0 (34). On the default build the old code was slow at zoom 1.0 as well (11–14 fps on c1_05 and m_009), so the problem is not only zoom-out.

### Root causes, in order of cost
1. **Linear transition matching inside the terrain loop.**
   - `draw_map_terrain` makes up to 6 `match_terrain_transition` calls per cell (terrain.odin:393). Each call scans all 96 `[Transition]` entries with up to four case-insensitive `entry_name_equal` compares, plus the 24 `[TransitionDef]` entries on a match.
   - The early exit applies only to an identical pattern id. Neighbouring tiles such as "Field 01" and "Field 02" differ in id but share a group, so nearly every lookup runs the whole scan and ends Unmatched.
   - `patterndefs_normal.cif` holds 359 PatternDef, 96 Transition and 24 TransitionDef.
   - The lookups ran before the visibility test, even for cells off screen.
   - Measured: 64,489 lookups per frame on c1_01 and 197,438 on m_009. Switching transitions off cut terrain time from 17.9 ms to 5.1 ms (`-o:speed`, c1_01).
2. **Culling against the window instead of the 800x600 layer.**
   - `map_cull_width()`/`map_cull_height()` (viewer_map.odin:1160) fall back to `GetScreenWidth()`/`GetScreenHeight()` = 1920x1061, but the game draws into the 800x600 layer, of which 800x442 is seen. That is up to 5.8x the needed area for terrain cells, triangles, the visible-draw list and the sprite culls.
   - Counters on m_009 at zoom 0.2: 32,955 cells and 55,481 sprites before; 10,208 cells and 11,897 sprites after.
3. **One texture switch per terrain triangle.**
   - There are 27 terrain/transition atlases of 256x256 (`text_%03d.pcx`), and `terrain_batch_begin`/`terrain_batch_end` flush raylib's batch on every switch.
   - Measured: 4,854 flushes per frame on c1_01 and 9,227 on m_009. With one texture page this drops to 9 (flushes only at the 4,096-vertex limit).
   - Smaller related cost: every frame `draw_map_terrain` walked all 65,536 `pattern_indices` calling `map_atlas`.
4. **Uncached creature shadow lookup.**
   - `creature_shadow_available` calls `map_find_animation_library` for every on-screen creature every frame: a linear name compare over every loaded library.
   - Measured: 9.5 ms for 104 creatures (~92 µs each) on c1_01, default build; 0.09 ms with a cache per animation.
5. **Not worth fixing:** sprite texture switches (1.8k–8.5k after the fix). Moving to 4096 sprite pages (8 pages became 2) gave no measurable gain (c1_01 110.9 vs 110.5 fps; m_009 75.8 vs 75.0), so I left that change out.

### Fix spec
The ready patch is (scratch analysis, not kept). Apply it from the repo root with `git apply`. The patched source tree is (scratch analysis, not kept); the untouched snapshot is (scratch analysis, not kept).

1. **terrain.odin**
   - Add `Terrain_Transition_Lookup` with `words`, `source_masks`, `destination_masks` (patterns x words of u64), `definition`, and `unsupported`.
   - `build_terrain_transition_lookup`: bit t is set in a pattern's source mask when its Group or MainGroup matches Transition t's SrcGroup (same for destination). `definition[t]` is the first TransitionDef with that name.
   - `lookup_terrain_transition(terrain, lookup, src_idx, dst_idx)`: identity returns Unmatched; otherwise popcount of `src & dst` gives 0 → Unmatched, more than 1 → Ambiguous, one bit with Type ≠ 0 → Unsupported, else Matched with that definition. Also add `destroy_terrain_transition_lookup`.
   - Verified equivalent to `match_terrain_transition` on all 128,881 installed pattern pairs: 0 mismatches (103,433 Unmatched, 24,780 Matched, 668 Ambiguous).
2. **terrain_test.odin:** new test `terrain_transition_lookup_agrees_with_the_scan` compares lookup and scan over every pair, including MainGroup, Ambiguous and Unsupported cases and more than 64 transitions.
3. **viewer_map.odin, culling**
   - Replace `map_cull_extent`, `map_cull_width` and `map_cull_height` with `map_cull_rect: rl.Rectangle` (zero size means the window) and `map_cull_bounds() -> (left, top, right, bottom)`.
   - Use the bounds in `map_triangle_visible`, `visible_cell_range`, `visible_row_band`, `visible_column_band`, the list rebuild in `draw_map_world`, and the landscape, house and creature culls.
   - Add `visible_cull` to `Map_View` and include it in the visible-draw cache key.
4. **viewer.odin, game branch (~1717):**
   - Before `draw_map_terrain`, set `map_cull_rect` to `viewer_camera_view` grown by 2 px on each side (slack for the bilinear upscale). Reset it to `{}` after `draw_map_world`.
   - `capture_mission_layer` and the capture at viewer_jobs.odin:762 leave it zero, so they still cull to the whole window or layer.
5. **viewer_settler_gui.odin:** set `map_cull_rect = {0,0,w,h}` for the live view and restore it afterwards. Also save and restore `visible_cull` next to `visible_draws`, `visible_camera` and `visible_valid`; without that the main list is rebuilt every frame while a settler window is open.
6. **viewer_map.odin, terrain loop:**
   - Look up transitions by pattern index: add `map_pattern_index` and store the lookup on `Map_View` as `transition_lookup`, built in `load_map_view`.
   - Compute `screen_a` and `screen_b` once per cell. Skip the cell when neither is visible, and skip a side's three transition lookups when that side is off screen; every fan lies inside its outer triangle, with at most a ±1 world-unit interior shift.
   - Remove the per-frame `pattern_indices` loop; all atlases are loaded in `load_map_view`.
7. **viewer_map.odin, terrain page:**
   - In `load_map_view`, after the atlases load, `build_terrain_page` shelf-packs every atlas into a single 4096² page. Each atlas gets a 2-texel frame copied from its edge texels.
   - `Map_Atlas` gains `page_x`/`page_y`, set to -1 in `map_atlas`, so an atlas loaded later falls back to its own texture.
   - `terrain_binding` returns the page texture and offsets. `emit_map_vertex` writes UV = (offset + point) / page size.
   - Draw order is unchanged, so the terrain needs no reordering; I rejected bucketing by atlas because steep terrain projects overlapping triangles, so order matters.
   - Free the page in `destroy_map_view`.
8. **viewer_map.odin, shadows:** `creature_shadow_available` caches its answer per animation in `Map_View.shadow_available: []i8`, where -1 means not yet known.

**Suggested changes before merging (untested):**
- 27 atlases at 260x260 fit a 2048² page (7x7 slots). That avoids 64 MB of VRAM plus a 64 MB temporary buffer; I only tested 4096.
- Build the page from the decoded PCX pixels rather than reading textures back with `LoadImageFromTexture`.

### Pixel and visual checks
- **Everything except the terrain page is pixel-identical.** Game-layer captures in the visible rows 79–521 show 0 differing pixels on c1_01 at zoom 0.2 and 1.0, m_009 at 0.2, and f_004 at 0.6, compared with the unfixed build.
- **The terrain page is a deliberate pixel change.**
  - With the page the counts were 56, 47, 9 and 14 of 353,600 pixels, all on triangle edges.
  - Cause: with the atlas offset in the UVs, a fragment on an exact edge can interpolate a hair outside its UV triangle.
  - A frame that wraps the atlas like `GL_REPEAT` drew new background-coloured cracks. The clamped edge frame I kept adds none.
  - It also removes cracks that already exist in the current build, such as a 1 px dark diagonal on ice at c1_01 zoom 1.0. Side-by-side crops: (scratch analysis, not kept) and (scratch analysis, not kept).
- **Clean tree smoke captures** ((scratch analysis, not kept) vs (scratch analysis, not kept)): every `game-*.png` differs by 0–122 pixels out of 480,000. The map smoke differs by 93 pixels outside the HUD text rows.
- **The 2 px cull slack was reasoned, not tested:** I compared layer captures, never the final upscaled window.

### Tests and smoke runs (clean tree)
- `odin test src_fix/cultures`: 149 tests pass (148 before). The same 13 leak reports appear before and after.
- `--smoke-test map` exits 0. Transitions drawn stay at 490; matched/unmatched/ambiguous went from 1201/15765/68 to 561/3598/38 because lookups now run only for visible sides.
  - Those counters are documented in `docs/VISUAL_PARITY.md:630` (260/2890/74171/159). They were already stale against the current build; update them when the patch lands.
- `--smoke-test game` exits 0 on both builds. It needs `mvp/` in the working directory, because `mvp.odin:18` uses relative paths. Its own timings: f_005 terrain 18.3 → 0.6 ms, steady world 3.4 → 1.0 ms; c1_04 steady world 4.0 → 1.0 ms.

### How to verify after implementing
1. Run `odin test src/cultures -collection:traditions=src` (it includes the new lookup test).
2. Run `--smoke-test map` and `--smoke-test game` from the repo root and check the `SMOKE GAME heavy ... terrain_ms` line: about 0.6 vs 18.3 on the default build.
3. Interactive check: start c1_01, maximise the window at 1920x1080 and zoom fully out. The FPS readout should stay above 60, measured at about 109 on the default build.
4. For exact numbers, rebuild the `src_copy` harness and run `prof.exe --game "D:/GOG Games/Cultures" --profile data_m/c1_01.map --profile-zoom 0.2` (and the same for `data_m/m_009.map`). Compare the `PROFILE` line with the table above. The `--profile-no-*-fix` options switch each fix off.

### Further headroom, not done
- On the default build at zoom 0.2, about 6 ms per frame is spent building terrain vertices through rlgl immediate mode. A static terrain mesh per chunk, built once and drawn under a camera transform, would remove nearly all of it.
- Another ~3–8 ms goes to landscape items (about 0.5 µs each: two texture-map lookups and a `DrawTexturePro`).
- One observation I did not check: terrain brightness can exceed 1, up to 1.5 for light values above 127 (36% of c1_01's vertices). It is passed to `rlgl.Color4f`, whose conversion of float to unsigned char is undefined in C for values above 1. This exists today and the patch does not change it.

Files were in the scratch directory (scratch analysis, not kept):
- `fps_fix.patch`
- `src_fix/` (patched tree)
- `src_orig/` (untouched snapshot)
- `src_copy/` (instrumented harness)
- `matrix.txt`
- `cap/` (game-layer captures and crops)
- `smoke_orig/`, `smoke_fix/` (smoke outputs and captures)
- `diff.py`
