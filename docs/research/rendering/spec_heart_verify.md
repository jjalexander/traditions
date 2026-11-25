## Adversarial check of the selection-heart spec

**Overall.** The spec gets the core right: the art, the frame formula, the anchor offset, the remap source, where the heart sits in the draw order, that buildings get no marker, and that nothing marks the workplace. Three things in it are wrong or missing, and each would make the implementation look different from the original:

- **The live view is drawn at about half scale, not 1:1.** The spec's "draw it in every `draw_map_world`" would clip the heart off the top of our live view. Today's `prepare_settler_gui` renders at zoom 1 with the settler at `h/2+18`, so the heart's top lands at y = −3 in the man's window and y = −7 in the woman's.
- **The selected person's body also pulses in brightness.** The spec lists this in its section 3, then leaves it out of the implementation. I resolved the constants the spec left open (below).
- **The colour-slot remark is stale for the current working tree.** The settler window already uses `player_colour(viewer.map_view.player_colors, …)` (`viewer_settler_gui.odin:835`). The spec's step (c), which passes the raw player number, would give the wrong colour on maps with `PlayerColor`, such as f_009.

No repo file was edited. My scratch files are listed at the end.

---

## Verdict per claim

### 1. Art: `data_v/gg_menu/bobs/vg_gui_icons.bmd`, sprites 256–266, 17x15, hotspot (−9,−8) — CONFIRMED
- **Sprite records (my own decode, `verify_heart.py` (scratch analysis, not kept)).** The library has 311 sprites. Records 256 to 266 are all `(enc 1, hx −9, hy −8, w 17, h 15)`, with row offsets 10160 to 10310.
- **Remap check.** I searched shot 74 with all 10 `sign_playerNN` remaps. `sign_player00` gives error 2.93 at top-left (1052,826). Every other remap gives 24 or more.
- **Full-image search.** I matched all 11 frames against shots 66–74 with remap 00. The only hits under error 6 are frame 256:
  - in the world: shot 70 (546,772) err 3.81; shot 71 (578,774); shot 72 (957,486); shot 74 (1052,826), each err 2.93
  - in the window: (1800,727) in shots 71–74 and (1800,867) in shot 70
- **Per-channel error over the 177 covered pixels:** R 4.46, G 2.25, B 2.08, max 7. That pattern fits the original running in 16-bit colour (565). It is not a palette mismatch.
- Comparison image: `verify_compare_74.png` (scratch analysis, not kept) (original | ours | diff ×4, at 8x).
- I did not re-trace 0x447336 (`[gui+8]` is `vg_gui_icons`). The pixel match proves the art without it.

### 2. Draw code at 0x413a9c–0x413b16 — CONFIRMED (re-disassembled)
- **Condition.** `test byte [creature+0x58],1` (0x413a9f) and `word [ebp−0x24] ≠ 0`. That local is `flags & 1` (0x4135d5–0x4135de).
- **Which draws set flag bit 0.** The world draws pass `5 | (2 if [view+0x70])` (0x40c7bd, 0x40c9fe). The GUI and portrait callers pass 0x10, 4, 0x14 or 0x10|8 (0x40da4e, 0x41914e, 0x445af6, 0x448543, 0x44e8ee). So portraits never get a heart.
- **Frame.** `0x100 + (100 − hp*100/200)/10`, integer division (0x413aeb–0x413b05), with `hp = byte [0x412f1f()+0x12a]`.
- **Position.** x is `[ebp+0xc]` and y is `[ebp+0x10] − 0x2e` (0x413ae7). These are the same x and y as the body's first layer (0x413a3c, 0x4139c8). The body's second and third layers use `[ebp+0x18]`, which is y plus `[0x4bcb3c]` plus a bob. The heart does not follow that bob.
- **Draw call.** It goes to 0x487b60 → 0x484760 with (frame, surface, x, y, remap). There is no shade table and no time input, so the heart has no pulse and no animation. CONFIRMED.
- **Order.** The heart is drawn after the body layers and before the 0x10-flag overlay (0x413b1b) and the flag-4 work (0x413b37).
- **Offset from pixels (CONFIRMED).** In shot 74 the heart's bottom row is y=840 and the hair top is y=843, a 2 px gap. The −46 itself is proven only by the code. The pixels agree with it but only indirectly, because I did not render the body sprite to locate the creature's draw point.

### 3. Remap — CONFIRMED, with one correction
- **The chain.**
  - 0x42a3a5 pushes the dword at `0x4bce13 + player*0x33`.
  - 0x42b74f clamps it: if the value is 10 or more it becomes 0. The compare is signed (`cmp eax,0xa; jl`), so a negative value is not clamped.
  - That index picks a name from 0x4ac944: `sign_player00` to `sign_player09` (dumped).
  - 0x4078ac compares that name against the remap list at `[0x4bcac0]+0x70`, which has a 40-byte stride and the name at +8. The draw then uses `[entry+4]`.
- **Where the slot comes from.** `PlayerColor` writes it as a dword at 0x42828a. The repo already models this as `view.player_colors` / `player_colour()` (`person_colors.odin:346`, `viewer_map.odin:749`).
- **Correction.** The spec says "the repo currently uses the player number" and adds a new `selection_heart_remap(player)`. Both are wrong for the current tree. Use `player_colour(view.player_colors, creature.player)`, which already clamps.

### 4. "No animation; colour = owner, fill = health; happiness plays no part" — CONFIRMED for the heart
- Only `hp` feeds the frame.
- +0x5c is the selection timestamp, written at 0x412001. The heart code never reads it.

### 5. Selected creature body pulse — the spec leaves it out of the implementation. VERIFIED IN CODE, constants resolved by me
- **The pulse replaces the body's level.** At 0x4136e6, if `[creature+0x58]&1` (or flag 8), the body light level `[ebp−8]` is replaced by the global pulse `[0x4bcfb4]` (getter 0x435c73).
- **ShadingFactor then scales it.** 0x413784–0x4137b5: `level = N + ((pulse − N) * SF >> 8)` (arithmetic shift), with `SF = word [type+0x1be]` and `N = [0x4bcac0]+0x5c`. If SF is 0, the level is just N.
- **+0x1be is ShadingFactor.** The creature-type loader matches keyword id `'sfac'` (0x402a3d) and jumps to 0x402afb, which writes +0x1be at 0x402b06. The default is **0x80** (0x4024ca).
  - In `z_creature_descriptions.cif` the 13 explicit values are all 128, so every creature uses 128.
  - +0x1bc is `DisableShading` (0x402834). No creature in the file sets it.
- **N and L come from `data_v/ve_graphics/gouraud/gouraud.dat`** (33034 bytes, loaded at 0x4035a0):
  - The loader reads the u16 N at offset 0 into +0x5c, then sets L = 2N+1 into +0x5e.
  - It reads f32 0.05 (offset 2) into +0x60 and f32 0.6 (offset 6) into +0x64.
  - Then come L×256 bytes of 8-bit shade tables (into +0x50). The file holds **N=64 and L=129**, and 10 + 129·256 = 33034 bytes exactly.
- **Pulse formula.** 0x4013d2(t):
  - `v = (t*10)>>4`
  - `tri = (v & 0x100) ? 255 − (v&255) : v&255`
  - `pulse = ((L*6>>3) * tri >> 8) + (L>>3) = (96*tri>>8) + 16`, which runs 16..111
  - The period is 819.2 t-units.
  - Selected creature (SF 128): level runs **40..87**. Selected house: the level is the pulse itself, 16..111 (0x418bc4 / 0x418bd0, CONFIRMED).
- **Brightness for each level, high-colour person path.**
  - 0x413903–0x4139b0: when the creature has a colour table (+0x2f0) and the surface depth `[surface+0x34]` is 2 or 4, the body is drawn with 0x487e70 using the dword `[[0x4bcac0]+0x68][level]`.
  - That table is built at 0x403854 as `trunc(128 * b(k))` (0x403887–0x40388d, constant 128.0 at 0x4a5400).
  - b(k) is computed at 0x4037e9, with constants 1.0, 0.0, 1.5, 0.5 and −0.5 at 0x4a53d8–0x4a53f8:
    ```
    x = 2k/L − 1
    y = x < −0.5 ? 0.5x − 0.5 : (x <= 0.5 ? 1.5x : 0.5(x+1))
    b = max(0, y*0.6 + 0.05 + 1)      // 0.6 and 0.05 are the gouraud.dat floats
    ```
  - Table values: k=40 → 90, k=64 → 133, k=87 → 174, k=16 → 67, k=111 → 200.
  - Relative to an unselected creature at neutral light (133), a selected person therefore swings from about **0.68x to 1.31x** over 819 ms.
  - I inferred, without tracing 0x487e70, that it multiplies colour by `dword/128`.
  - The 8-bit table path (people without a colour table) gives about the same at low levels (0.705 at level 40, from `gouraud.py` (scratch analysis, not kept) luminance) and less at the top (1.27 at level 87).
- **Unit of t: UNVERIFIED.** I found no writer of the loop object's +0x44. The same proc derives `(t/25)&255` as the colour cycle and `(t/250)&1` as a blink, which suggests milliseconds.
- **No visual confirmation possible.**
  - Shot 73 is useless, because the ring menu covers the settler.
  - The druid selected in shot 72 is absent or elsewhere in shots 67–71 (`druid_67_72.png` (scratch analysis, not kept)), so no shot shows the same creature selected and unselected.
  - The spec's house ratios (0.66, 1.14, 1.23, 1.24) fall inside the predicted house range of 67/133 to 200/133 = 0.50..1.50. That fits the model but does not prove it.

### 6. Live view in the settler window — the spec's "the live view crop agrees" hides a scale mismatch. MEASURED
- **The heart there is half size.** In all five shots with the window (70–74), the live view (man's box at screen (1735,725), size 52x66, located by its bevel) holds an **8x7** blue heart at box-relative x 22..29, y 14..20 (shot 70: woman's window, about 3 px higher).
- **The body is half size too.** The settler is about 22 px tall there, against 44 px in the main view.
- **So the original's live view is at about 0.5 scale** and centred on the creature. The heart at half scale puts the creature's draw point at about **(w/2, h/2+8)**: 41 in the 66-high box and about 38 in the 58-high box, ±1 px.
- **The heart stays visible in the live view.** That matches the flag analysis, since the world draw always sets bit 0.
- I did not fully decode how the original renders that view. 0x409b78 → 0x40c436 takes a view object with divisors at +0x20, +0x48, +0x4c and selects table set +0x50, +0x54 or +0x58 by mode. Label this measured from screenshots, not traced in code.
- **Our current mini view is wrong for this.** It renders at zoom 1 with the creature at h/2+18 (`viewer_settler_gui.odin:787–791`), so a heart at −46 would be clipped.

### 7. Buildings get no marker — CONFIRMED
- The house's level is replaced by the pulse when `byte [house] & 2` is set and `[ebp+0x14] == 0` (0x418bc4–0x418bd8).
- Houses are out of scope because the viewer cannot select one.

### 8. 0x40b77d (called right after the hover pass) — NEW, not a selection marker
- `word [0x4bd078]` is a command or placement mode, not a selection count:
  - modes 8, 10 and 12 are tested at 0x434688, 0x434692 and 0x43469c
  - mode 4 draws a house ghost through 0x405a99; modes 5 and 6 draw further ghosts the same way
- When the mode is non-zero, it draws **frame 8 of `map_overlay_icons`**, a 19x18 four-arrow cross. That library goes into `[0x4bcac0]+0x264` at 0x4011ad–0x4011bf. The cross is drawn at the pointer's map cell (0x4bd098, converted by 0x408b3a).
- This is the target cursor for "Go to" and similar picking. Selection draws nothing here, so "one sprite per selected creature and nothing else" holds.
- This might matter later for the repo's `jobs.picking` mode. It is not part of this change.

### 9. Workplace: nothing on selection — CONFIRMED as far as checked
- The creature and house draws contain no workplace reference.
- The hover pass at 0x40c26e reads `[view+0xc4]`, `[+0xc8]` (compared with 3 and with 2) and `[+0xcc]`, and calls 0x409746 and 0x4095ba. The outlines in shots 67 and 72 sit on non-selected people, which fits hover. Delete `draw_job_markers`.

### 10. Not re-derived by me (UNVERIFIED)
- the multi-selection slot layout at 0x4bd078+0x2c, the toggle modifier, and the double-click behaviour
- the minimap marks
- the outline routine 0x487ca0 and the meaning of creature fields +4, +6, +0xc and +0xe
- the range of `hp`
- **The spec's side note that "the window heart is at +0x55,+0x1e" is misattributed.** 0x442d78–0x4432a4 loops over 0x28-pixel rows: it is a list window that draws portraits with 0x413582, flags 0x14. That offset is a list-row offset, not the settler window's heart position.

---

## Corrected implementation spec

### a) Remove the ellipses (unchanged from the spec; line numbers verified)
- **`viewer.odin`.**
  - Delete `SELECTION_RING_COLOR` and `SELECTION_RING_SHADOW` (869–870).
  - Delete `draw_mission_selection` (873–888).
  - Delete its calls at 1063 (`capture_mission_layer`) and 1735 (main loop), and the `draw_job_markers(&viewer)` call at 1739.
- **`viewer_jobs.odin`.** Delete `JOB_WORKPLACE_RING` (63), `draw_job_markers` (407–422), and the calls at 763 and 765.
  - Nothing else uses these constants; `SELECTION_RING_SHADOW` is used only inside these procs.
- **`docs/ODIN_FOUNDATION.md`.** Rewrite lines 137 and 192: the original marks a selection with the heart, not a ground ellipse.

### b) Constants and pure helpers (`viewer_map.odin`; or a new `selection.odin` in package cultures)
```odin
SELECTION_HEART_SPRITE :: 256 // vg_gui_icons.bmd 256..266 full..empty (Cultures.exe 0x413b05)
SELECTION_HEART_RISE   :: 46  // world px above the creature's draw point (0x413ae7)

selection_heart_sprite :: proc(hp: int) -> int {          // hp 0..200
	return SELECTION_HEART_SPRITE + (100 - clamp(hp, 0, 200) * 100 / 200) / 10
}

// 0x4013d2: triangle 0..255..0 over 819.2 time units (t assumed ms).
selection_pulse_triangle :: proc(t_ms: int) -> int {
	v := (t_ms * 10) >> 4
	return v & 0x100 != 0 ? 255 - (v & 255) : v & 255
}
// 0x401424..0x40143b, then the ShadingFactor blend 0x41379c..0x4137b0.
selection_body_level :: proc(t_ms: int, neutral := 64, shading_factor := 128) -> int {
	levels := 2 * neutral + 1
	pulse := ((levels * 6 >> 3) * selection_pulse_triangle(t_ms) >> 8) + (levels >> 3)
	return neutral + ((pulse - neutral) * shading_factor >> 8)   // Odin >> on int is arithmetic
}
// 0x4037e9 * 128 truncated (0x403854); lo = 0.05, hi = 0.6 read from gouraud.dat.
gouraud_level_scale :: proc(k, neutral: int, lo, hi: f64) -> int {
	x := 2 * f64(k) / f64(2 * neutral + 1) - 1
	y := x < -0.5 ? 0.5 * x - 0.5 : (x <= 0.5 ? 1.5 * x : 0.5 * (x + 1))
	b := max(0, y * hi + lo + 1)
	return int(b * 128)
}
```
- **Read `gouraud.dat` once** (path `data_v/ve_graphics/gouraud/gouraud.dat`):
  - u16 N at offset 0
  - f32 lo at offset 2, f32 hi at offset 6
  - shade tables at offset 10, (2N+1)×256 bytes; you can skip them
- If the file is missing, fall back to N=64, lo=0.05, hi=0.6 and count it as unresolved.

### c) State on `Map_View` (so every `draw_map_world` sees it)
```odin
selection_heart: struct {
	active:   bool,
	creature: int,          // index into mission_creature_draws
	entry:    Ingame_Texture, // copy of the cached entry (texture is owned by Ingame_Gui)
},
selection_time_ms: int,     // pulse clock for the selected body
gouraud_neutral: int, gouraud_lo, gouraud_hi: f64, // from gouraud.dat
```

### d) `prepare_selection_heart(viewer: ^Viewer, time: f64)`
- Call it where `draw_mission_selection` was called (`capture_mission_layer`, the main loop, `smoke_capture_jobs`), before `draw_map_world`.
- It also has to run before `prepare_viewer_jobs` / `prepare_settler_gui`. Calling it before the main world pass covers that.
- Steps:
  1. Set `heart.active = false` and `view.selection_time_ms = int(time * 1000)`.
  2. Get `index := viewer.selected_creature`. If it is invalid, return.
  3. If `!ensure_ingame_gui(&viewer.jobs.gui, &viewer.assets)`, return.
  4. Get the creature: `creature := view.mission.creatures[view.mission_creature_draws[index].source]`.
  5. Get the entry: `entry, ok := ingame_sprite(&viewer.jobs.gui, &viewer.assets, selection_heart_sprite(200), fmt.tprintf("sign_player%02d", player_colour(view.player_colors, creature.player)))`. Life is not modelled, so hp is 200 and the frame is 256, as in the window.
  6. If `ok`, set `heart = {true, index, entry^}`.

### e) Draw inside `draw_map_creature_item` (`viewer_map.odin` 1733), right after the body
```odin
selected := view.selection_heart.active && view.selection_heart.creature == index
// body: replace the `rl.WHITE` body draw (not the shadow; 0x487bc0 is unshaded) with
if selected {
	level := selection_body_level(view.selection_time_ms, view.gouraud_neutral)
	m := f32(gouraud_level_scale(level, view.gouraud_neutral, view.gouraud_lo, view.gouraud_hi)) /
	     f32(gouraud_level_scale(view.gouraud_neutral, view.gouraud_neutral, view.gouraud_lo, view.gouraud_hi))
	draw_sprite_entry(view, entry, position, camera.zoom, rl.ColorFromNormalized({min(m, 1), min(m, 1), min(m, 1), 1}))
	if m > 1 {   // raylib tints cannot exceed 1: add src*(m-1) on top -> src*m
		rl.BeginBlendMode(.ADDITIVE)
		draw_sprite_entry(view, entry, position, camera.zoom, rl.ColorFromNormalized({m - 1, m - 1, m - 1, 1}))
		rl.EndBlendMode()
	}
} else { draw_sprite_entry(view, entry, position, camera.zoom, rl.WHITE) }
// heart: no shade, no tint, no bob
if selected && view.selection_heart.entry.texture.id != 0 {
	h := &view.selection_heart.entry
	z := camera.zoom
	p := rl.Vector2{position.x + f32(h.hotspot_x) * z, position.y + f32(h.hotspot_y - SELECTION_HEART_RISE) * z}
	rl.DrawTextureEx(h.texture, p, 0, z, rl.WHITE)
}
```
- Because the heart is drawn in the sorted creature pass, anything sorted in front of the creature can cover it, as in the original.
- If you want the heart without the body pulse first, the pulse block can land as a separate step. It is still part of the original's look.

### f) Live view (`prepare_settler_gui`, `viewer_settler_gui.odin:786–791`)
- Without this change the heart is clipped in the live view. Render the live view at half scale, centred as measured:
```odin
zoom :: 0.5
camera := Map_Camera{
	x    = f32(width) / 2 - world_x * zoom,
	y    = f32(height) / 2 + 8 - world_y * zoom - MAP_VIEW_OFFSET_Y,
	zoom = zoom,
}
```
- `position.y = world_y*zoom + camera.y + MAP_VIEW_OFFSET_Y`, so this puts the draw point at (w/2, h/2+8).
- The target is POINT-filtered, so it behaves like the original's 2:1 decimation.
- Update the comment "world at 1:1 around him". This rests on five screenshots, not traced code.

---

## Verification

### Unit tests (`viewer_map_test.odin`)
| Function | Input → expected |
|---|---|
| `selection_heart_sprite` | 200→256, 199→256, 180→257, 100→261, 0→266, −5→266, 300→256 |
| `selection_pulse_triangle` | 0→0, 409→255, 410→255, 819→0, 204→127 |
| `selection_body_level` | t=0→40, t=409→87, t=819→40 |
| `gouraud_level_scale` (N=64, 0.05, 0.6) | 16→67, 40→90, 64→133, 87→174, 111→200, 128→210, 0→57 |
| gouraud.dat parse | N=64, lo≈0.05, hi≈0.6, size = 10 + 129·256 |

### Pixel check
- Build into the scratch dir and run `--smoke-test game`.
- `test-tmp/game-select.png` comes from `capture_mission_layer`. For a mission with a start position, `viewer_center_map_viewport` sets zoom 1.0 (`viewer.odin:217`), so the heart is 1:1 there.
- Have the smoke print the selected creature's layer point `(px, py) = world*zoom + camera (+MAP_VIEW_OFFSET_Y)`.
- Template-match sprite 256 with `sign_playerCC` (CC = that player's colour). Adapt `verify_heart.py` (scratch analysis, not kept) `match()` to a small window.
  - Expect the top-left at **(px−9, py−54)** with an error near 0.
  - The original screenshots give 2.9 for the same sprite, which is 16-bit quantisation.
- At smoke time 0 the pulse sits at its minimum (level 40), so the selected body is drawn at 90/133 ≈ 0.68 brightness. The heart itself is unaffected.

### Live view
- Capture `jobs.mini_view`, or `test-tmp/game-jobs-1080.png`.
- In the man's 52x66 view, expect an 8–9 x 7–8 blue heart with its top-left near (22–23, 14). The original sits at x 22..29, y 14..20 in all five shots.

### No ellipses
- Check visually that `game-jobs-1080.png` shows no ellipses.

---

## Scratch files (all (scratch analysis, not kept))

| File | What it is |
|---|---|
| `verify_heart.py` | BMD records, remap and frame search over shots 66–74, comparison image |
| `verify_compare_74.png` | original \| ours \| diff ×4, at 8x |
| `gouraud.py` | `gouraud.dat` header and 8-bit table luminance per level |
| `body_pulse.py`, `druid_67_72.png` | attempted body-pulse comparison; inconclusive because the druid moves |
| `w74_4x.png` | the settler window at 4x: window heart 17x15, live-view heart about 8x7 |
| `h74_8x.png` | the world heart and its settler at 8x |
| `live_70.png` … `live_73.png` | the live-view boxes at 6x |
| `s73_74_settler.png` | shot 73 against 74; the ring menu covers the settler in 73 |
