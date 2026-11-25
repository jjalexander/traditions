## Frame-rate fix: independent check of the spec

**Result:** I rebuilt the fix myself on a fresh copy of the current worktree and measured it with my own benchmark harness. The headline holds: at full zoom-out (0.2) on c1_01 the default build goes from 12.0 to 122 fps, and every tested map stays above 70 fps. Two things in the spec have changed or need correcting:
- **The patch no longer applies.** It did when I started. Another session has since been editing the worktree, and is now applying this fix itself with a 2048 page built from decoded pixels.
- **Not fully pixel-safe at the bottom edge.** Three trees on m_009 reach 4 world px further than the new culling allows (details under claim 4).

### Method
- **Copies:** I copied the current `src` to `r_fps_verify/cur` (untouched) and `r_fps_verify/fix` (every patch hunk applied by hand with Edit). Neither contains `selection.odin`, which appeared later.
- **Harness:** both copies get the same scratch-only benchmark (`cultures/bench.odin` plus hooks in `viewer.odin` and `main.odin`). It starts the map in Game mode, pins the camera at the map centre, warms up for 60 frames, then averages wall time over 300 frames.
- **Window:** 1920x1061 (the monitor clamped the height). The visible part of the 800x600 layer is {0, 78.96, 800, 442.08}.
- **Builds:** default and `-o:speed`, built from both copies.
- Scratch root for all files below: (scratch analysis, not kept)

### Verdict per claim

**1. Frame rates before and after: CONFIRMED.** Raw results are in `matrix.txt` (scratch analysis, not kept). Frame rate, current build → fixed build:

| map, zoom | default build | `-o:speed` |
|---|---|---|
| c1_01, 0.2 | 12.0 → 122.1 (frame 83.1 → 8.2 ms; terrain 57.9 → 5.7; world 25.2 → 2.5) | 27.8 → 354.9 |
| c1_01, 1.0 | 34.9 → 1305 | 127.6 → 1354 |
| c1_05, 0.2 | 2.3 → 89.8 | 10.0 → 238 |
| c1_05, 1.0 | 14.1 → 820 | 65.4 → 1867 |
| m_009, 0.2 | 1.5 → 72.4 (terrain 601.5 → 6.1 ms) | 7.6 → 179 |
| m_009, 1.0 | 14.0 → 790 | 74.3 → 2086 |

- The counters match the spec exactly: 64,489 lookups per frame on c1_01, 197,438 on m_009, and 30,567 after the fix.
- The spec could not finish m_009 at 0.2 on the default build. I could: 1.5 fps.
- The old code is slow at zoom 1.0 too (14 fps on c1_05 and m_009, default build). So the problem is not only zoom-out: confirmed.

**2. Transition lookup: CONFIRMED.**
- **Data:** the dump of `data_v/ve_graphics/pattern1/patterndefs_normal.cif` has 359 `[PatternDef]`, 96 `[Transition]` and 24 `[TransitionDef]` sections.
- **Scan cost:** `match_terrain_transition` (terrain.odin ~393) exits early only on identical set_id/id. Otherwise it scans every transition with up to four `entry_name_equal` calls each; both match flags are computed before the `continue`.
- **In-engine equivalence:** comparing the lookup with the scan over all 128,881 installed pairs gave 0 mismatches (103,433 Unmatched, 24,780 Matched, 668 Ambiguous, 0 Unsupported).
- **By reasoning:**
  - The scan's Unsupported and definition values only matter when exactly one transition matches.
  - A matched transition with no definition gives (-1, Matched) in both versions.
- The new unit test passes.

**3. Patch applies to the current worktree: WRONG now, true when the spec was written.**
- At my first check `git apply --check` returned 0.
- Within this session another session changed `viewer.odin`: `prepare_selection_heart` now runs before `BeginTextureMode`, and `draw_mission_selection` and `draw_job_markers` left the game branch. The `viewer.odin` hunk then failed.
- By the end, `terrain.odin`, `viewer_map.odin`, `terrain_test.odin` and `viewer_settler_gui.odin` all reject it, because the repo already contains a version of this fix.
  - That version uses `TERRAIN_PAGE_SIZES {2048, 4096}`, keeps decoded pixels in `Map_Atlas`, and places `map_cull_rect` exactly as recommended below.
- My numbers come from the snapshot before `selection.odin` appeared.

**4. Culling to the visible layer: CONFIRMED for every view I tested, with a small bottom-edge exception.**
- **The old behaviour:** `map_cull_width()`/`map_cull_height()` fall back to `GetScreenWidth()`/`GetScreenHeight()` while drawing into the 800x600 layer.
- **Sprite counts at 0.2:** c1_01 10,397 → 3,586; m_009 55,544 → 11,897.
- **Test:** I added `--bench-wide-cull` to the fixed copy. It captures the layer with a huge cull rectangle, so the terrain page is identical and any differing pixel is a culling error.
  - Views: m_009 at 0.2 and at 3.0 (centre); m_009 at 1.0 on the bottom edge (three x positions) and the right edge; m_009 at 3.0 on the bottom edge; c1_01 at 0.2, 1.0 (bottom edge) and 3.0.
  - Rows 77–522: 0 differing pixels in all ten views.
  - The only differences are 17 px on m_009 and 5 px on c1_01, all in row 523. The bilinear upscale reads only rows 78–521, so they are never seen.
  - This also confirms the 2 px slack, which the spec had only reasoned about.
- **Risk the spec missed:**
  - The visible-list filter in `draw_map_world` tests the cell's y without elevation, with a margin of 420·zoom.
  - Elevation lifts a sprite by up to 306 world px (`terrain_elevation_offset`, `TERRAIN_ELEVATION_FIXED` = 307, height 255).
  - The old cull, at the window's bottom, gave about 540 layer px of accidental slack below the visible rows.
  - Analysis of every placement's first frame:
    - c1_01: highest point is 250 (`headquarter_ship_house`), so nothing exceeds the margin.
    - m_009: 3 `pine 01a` placements reach 424 > 420. Near the bottom edge they could lose their top ~4·zoom px.
    - No placement exceeds the per-item position margins (350 landscape, 500 house).
  - Fix: extend the bottom margin of the list filter by the maximum lift. Use `cell_y > cull_bottom + (420 + 310) * camera.zoom`, or add `terrain_elevation_offset` to `cell_y`.

**5. Terrain page: CONFIRMED.**
- **Atlas layout:** all 27 atlases are 256x256, and the shelf pack fills only rows 0–521 of the 4096² page.
- **Speedup:** with the old harness's toggle (`r_fps/prof.exe --profile-no-batch-fix` (scratch analysis, not kept), c1_01, 0.2, default build) the page is worth 120 → 63 fps, saving terrain 3 ms and Present 4.6 ms. Draw calls go from 2,920 to 9.
- **Pixel differences:** current vs fixed builds differ by 56, 48, 9 and 5 of 354,400 px (c1_01 at 0.2 and 1.0, m_009 at 0.2 and 1.0, rows 79–522).
  - They form diagonal runs on triangle edges; none are on settlers, so the simulation clock is not the cause.
  - The claim that the page removes an existing crack is confirmed: `cap/crack_c101.png` (scratch analysis, not kept) shows a 1 px black diagonal over ice in the current build that is gone in the fixed one.
- **Smaller page:** a 2048² page fits easily (7 slots per shelf, 4 shelves = 1,040 rows). 4096 wastes 64 MB of VRAM plus a 64 MB temporary buffer. Atlases are point-filtered with raylib's default REPEAT wrap; the page is POINT.

**6. Creature shadow cache: CONFIRMED.**
- Toggle cost: c1_01 at 0.2 runs at 55.4 fps without the cache and 120.4 with it; world time is 12.2 vs 2.5 ms.
- The cached answer is stable: `map_find_animation_library` decodes on demand and keeps a list of missing libraries, so the answer per animation never changes.
- It is also called at viewer.odin:380 during loading, which is harmless.

**7. Root-cause order: PARTLY WRONG.** Frame rate when one fix is switched off and the others stay on (c1_01, 0.2, default build):

| fix switched off | fps (all fixes on: 120.4) |
|---|---|
| transition lookup | 20.9 |
| creature shadow cache | 55.4 |
| terrain page | 62.6 |
| culling | 71.2 |

The spec ranks culling second and the shadow cache fourth. The two numbers interact, but the shadow cache is the larger cost here.

**8. Sprite pages at 4096 bring no gain: CONFIRMED.** `--profile-no-page-fix` gives 119.8 vs 120.4 fps.

**9. The per-frame `pattern_indices` pre-load is safe to remove: CONFIRMED.** `load_map_view` calls `map_atlas` for every pattern and every TransitionDef, so every atlas is loaded before the first frame.

**10. Fans lie inside their outer triangle: CONFIRMED.**
- In `terrain_transition_fan`, the interior point has x = the apex x (±1) and y = the average of the three ys. Its bounding box stays inside the outer triangle's.
- So skipping a side's lookups when that side is off screen changes nothing drawn, only the HUD and smoke counters.

**11. Tests and smoke runs: CONFIRMED, with my own counts.**
- **Tests:** `odin test` on the fixed copy finished 161 tests, all passing. The spec's 149 is stale. One pre-existing leak warning comes from `row_text_files_resolve_to_their_mission_scripts_and_picture_paths`.
- **Map smoke:** exits 0 on both builds. Transitions drawn/matched/unmatched/ambiguous: current 490/1201/15765/68, fixed 490/561/3598/38.
- **Game smoke:** exits 0 on both builds.
  - f_005: `terrain_ms` 18.5 → 0.6.
  - c1_04: `steady_ms` 4.1 → 0.9, `pan_ms` 6.0 → 3.3.
- I ran the smoke tests from scratch directories with an `mvp/` junction to the repo, never from the repo root.
- The doc counters are at `docs/VISUAL_PARITY.md:650` (the spec said 630).

**12. "Other phases ~0 ms; `sort_world_draws` runs only at load": INCOMPLETE.**
- `map_view_move_world_creature` (viewer_map.odin ~382) runs on every cell crossing of a walking settler, and the pinned-camera benchmark never exercises it. Each call:
  - scans `world_draws` linearly (111k entries on m_009);
  - calls `ordered_remove` and `inject_at`;
  - rebuilds the row offsets;
  - invalidates the visible list.
- I measured only the invalidation, by forcing a visible-list rebuild every frame (`--bench-invalidate`): c1_01 at 0.2 runs at 114.7 vs 122 fps, and m_009 at 0.2 at 78.5 fps. That is cheap.
- The memmove and row-offset cost with many walkers is unmeasured.

**Not checked:**
- the settler window's 9.0 → 0.37 ms;
- the `rlgl.Color4f` brightness above 1.0 concern (it exists today and the patch does not change it).

### Corrected spec

1. **terrain.odin and terrain_test.odin:** as in the patch.
   - Add `Terrain_Transition_Lookup`, `build_terrain_transition_lookup`, `lookup_terrain_transition` and `destroy_terrain_transition_lookup`.
   - Add the test `terrain_transition_lookup_agrees_with_the_scan`.
2. **viewer_map.odin:** as in the patch, with three changes:
   - **(a) Culling:**
     - Replace `map_cull_extent`/`map_cull_width`/`map_cull_height` with `map_cull_rect` and `map_cull_bounds()`. Use the bounds in `map_triangle_visible`, `visible_cell_range`, `visible_row_band`, `visible_column_band`, the list rebuild in `draw_map_world`, and the landscape, house and creature culls.
     - Add `visible_cull` to `Map_View` and to the list's cache key.
     - In the list rebuild, raise the bottom test to `cell_y > cull_bottom + (420 + 310) * camera.zoom`. 310 covers the maximum elevation lift of 306.
   - **(b) Terrain loop:**
     - Build `screen_a`/`screen_b` once per cell and skip the cell when neither side is visible.
     - Do a side's three lookups only when that side is visible.
     - Use `map_pattern_index` and `lookup_terrain_transition`.
     - Remove the per-frame `pattern_indices` pre-load.
   - **(c) Terrain page:**
     - Build it in `load_map_view` after the atlases load: try 2048² first and fall back to 4096², with a 2-texel clamped edge frame.
     - Build it from the decoded PCX RGBA pixels, not `LoadImageFromTexture`.
     - Give `Map_Atlas` a `page_x`/`page_y` (-1 means not in the page).
     - `terrain_binding` returns the page texture and offsets, and `emit_map_vertex` writes UV = (offset + point) / page size.
     - Draw order is unchanged.
     - Free the page in `destroy_map_view`.
   - **(d) Shadows:** `creature_shadow_available` caches its answer per animation in `Map_View.shadow_available: []i8` (-1 = not yet known). Free it in `destroy_map_view`.
3. **viewer.odin, game branch (re-based on the current block):**
   - After `prepare_selection_heart(...)`, `rl.BeginTextureMode(viewer.game_layer)` and `ClearBackground`, set `visible := viewer_camera_view(&viewer)` and `map_cull_rect = {visible.x-2, visible.y-2, visible.width+4, visible.height+4}`.
   - Then call `draw_map_terrain` and `draw_map_world`, and set `map_cull_rect = {}` before `draw_house_ground`.
   - Map mode and the smoke captures (`capture_mission_layer`, `smoke_capture_jobs`) keep a zero rect, which culls to the window.
4. **viewer_settler_gui.odin:**
   - Save `map_cull_rect`, set it to `{0, 0, w, h}` for the live view, then restore it.
   - Save and restore `visible_cull` next to `visible_draws`, `visible_camera` and `visible_valid`.
5. **docs/VISUAL_PARITY.md:650:** update the map smoke counters to drawn/matched 490/561, unmatched 3598, ambiguous 38, unsupported 0.

### How to verify
- **Unit tests:** run `odin test src/cultures -collection:traditions=src`; the lookup test is included.
- **Smoke runs:** run `--smoke-test map` and `--smoke-test game` from a scratch directory that has `mvp/`, not from the repo root, because they write `test-tmp/`. Expect the counters above and `SMOKE GAME heavy ... terrain_ms` at about 0.6.
- **Frame rate:** build the harness at `r_fps_verify/fix` and run `fix.exe --game "D:/GOG Games/Cultures" --bench data_m/c1_01.map --bench-zoom 0.2`. Expect about 120 fps on the default build and above 70 on m_009.
- **Culling:** run `fix_b.exe ... --bench-capture A.png` and the same with `--bench-wide-cull`, then `python diff.py A.png B.png 77 523`. Expect 0 differing pixels.
- **Interactive:** start c1_01, maximise the window at 1080p, zoom fully out and watch the FPS readout.

Files were in the scratch directory (scratch analysis, not kept):
- `matrix.txt` (benchmark results)
- `cur/`, `fix/` (the two copies; `cultures/bench.odin` is the harness)
- `cur.exe`, `fix.exe`, `cur_speed.exe`, `fix_speed.exe`, `cur_b.exe`, `fix_b.exe`
- `diff.py`
- `cap/` (captures; `cap/crack_c101.png` is the crack comparison)
- `smoke_cur/`, `smoke_fix/` (smoke outputs)
- `matrix.sh`, `cull.sh`
