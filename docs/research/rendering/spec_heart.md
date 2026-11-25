## Selection heart: research result and implementation spec

**Summary.** The original never draws a ground ellipse, for a selected person or for anything else. A selected creature gets one sprite above its head. That sprite is the same heart the settler window already draws, at a fixed offset of 46 world pixels above the creature's draw point. A selected building is shown by a brightness pulse, not a marker. Nothing marks the selected settler's workplace. The outlines you can see in the screenshots come from the mouse hovering over something, not from selection.

Nothing in the repo was edited. Every scratch file is in (scratch analysis, not kept).

---

### 1. The heart art (verified)

**Library and sprites**
- Library: `data_v/gg_menu/bobs/vg_gui_icons.bmd`. This is the repo's `INGAME_ICONS_PATH`.
- Sprites 256 to 266. Each is 17x15 with hotspot (-9,-8). Sprite 256 is the full heart and sprite 266 the empty one.
- Rendered sheets:
  - (scratch analysis, not kept) (plain palette)
  - (scratch analysis, not kept) (player-0 remap)
  - (scratch analysis, not kept) (all 11 frames in all 10 player remaps)

**Palette and remap**
- Pixels go through the system palette `data_v/gg_system/palette.pcx`, using the remap `sign_player%02d` from `remaptables.cdf`.
- `ingame_sprite(gui, assets, sprite, remap_name)` already handles this; the settler window uses it at `viewer_settler_gui.odin:836`.

**Draw code** (`Cultures.exe` 0x413aa5 to 0x413b16, inside the creature draw proc 0x413582)
- Condition: the creature's selected bit (`byte [creature+0x58] & 1`) is set, and bit 0 of the draw flags is set. The world draws pass flags 5 or 7 (0x40c7bd, 0x40c9fe).
- Frame: `0x100 + (100 - hp*100/200) / 10`, all integer division. `hp` is `byte [creature_data+0x12a]` with range 0 to 200; `creature_data` is `0x412170()+0x170`, see 0x412f1f. So hp 200 or 199 gives 256, hp 180 gives 257, hp 100 gives 261, hp 0 gives 266.
- Remap: 0x42a3a5 looks up the owner's colour slot, `byte [0x4bce13 + player*0x33]`, with the owner at `byte [creature+3]`. 0x42b74f then turns the slot into a `sign_playerNN` name from the pointer table at 0x4ac944 (strings at 0x4acb18 and up); a slot of 10 or more becomes 0.
  - The original indexes the remap by the player's colour slot, not directly by the player number. The repo currently uses the player number (`viewer_settler_gui.odin:835`).
- Library pointer: `[[0x4bd858]+8]+0x40`. The settler-window heart uses exactly the same pointer and frame formula (0x443014 to 0x443071), and 0x447336 shows `[gui+8]` is `vg_gui_icons.bmd`.

**No animation, no light, no pulse.**
- The draw call 0x487b60 receives only frame, x, y and remap. There is no time input and no shade table.
- The +0x5c timestamp written at select time (0x412001) is never read by the heart code.
- Colour shows the owner's colour. The fill level shows health. Happiness plays no part.

**Pixel proof**
- Template match of sprite 256 with `sign_player00` against `Screenshot (74).png`: mean absolute error 2.93 per channel over all 177 covered pixels, at top-left (1052,826), so the anchor is (1061,834). The leftover error is uniform across the heart, which fits screen colour quantisation.
- Comparison image (original, our render, diff x4): (scratch analysis, not kept).
- At 1080p the heart is **17x15 pixels, not about 50**. The original draws the world 1:1.
- `findheart.py` (scratch analysis, not kept) found the in-world heart in every shot with a selected person:

  | Shot | Heart top-left | Error |
  |---|---|---|
  | 70 | (546,772) | 3.8 |
  | 71 | (578,774) | 2.9 |
  | 72 | (957,486) | 2.9 |
  | 74 | (1052,826) | 2.9 |

  - The window heart is at top-left (1800,727) or (1800,867).
  - No in-world heart appears in shots 66 to 69 (a building is selected) or in shot 73 (the ring menu covers that area).
  - The only other hits are weak sprite-266 matches near (1249,531) with error 9 to 12; those are false positives.
- The settler window's live view in shot 74 also shows the heart, smaller ((scratch analysis, not kept)). So the heart is part of the world draw and appears wherever the world is drawn.

### 2. Placement (verified from code; pixels consistent)

- Heart anchor = the creature's own draw position `(x, y)` (the same `[ebp+0xc]`, `[ebp+0x10]` used for the body's first layer, after the 0x4174a5 adjustment) plus `(0, -46)`. The heart sprite then lands at anchor plus hotspot (-9,-8). The offset comes from `add eax,-0x2e` at 0x413ae7.
- It is a fixed offset from the creature's position, not from the top of its sprite. Gaps from heart bottom to head top are 2 px (shot 74, hair top measured at y=843), about 5 px (71, archer helmet) and about 0 to 2 px (70, 72). Only 74 was measured from pixels; the others are estimates from crops.
- It is drawn inside the creature's own draw call, so it is depth-sorted with the world. Something in front of the creature can cover the heart.
- The original has no zoom. In our engine it should scale exactly like the world sprites: offset and size both times `camera.zoom`. The live-view crop agrees (the heart shrinks with the view).

### 3. Selected building, and multi-selection (verified)

**Selected building**
- No heart and no extra sprite.
- The house draw (0x418bc4) checks `byte [house] & 2`, which select 0x4186f6 sets and deselect 0x4186fa clears. When it is set, the house's light level is replaced by the global pulse `[0x4bcfb4]` (getter 0x435c73). House parts get the same treatment in 0x405a99 when their flag is set.
- The selected creature body also takes the pulse (0x4136e6). That pulse is then scaled by type field +0x1be (0x413784 to 0x4137b0). I think +0x1be is `ShadingFactor`, which is 128 for creatures in `z_creature_descriptions.cif`, but that mapping is not verified.
- The pulse is computed at 0x4013d2(t), called from 0x4524c1 with `t = [edi+0x44]`. I believe the unit is milliseconds but did not trace it.
  - Triangle wave: `v = (t*10)>>4`, folded to 0..255, so the period is 819 t-units.
  - `[0x4bcfb4] = ((L*6>>3) * tri >> 8) + (L>>3)`, with `L = word [[0x4bcac0]+0x5e]`.
  - The value of `[+0x5e]` and the normal level `[+0x5c]` are not resolved, and the repo has no light-level shade tables.
- Pixel evidence, comparing the same building in a selected shot against unselected shot 70 (same camera; a control region is pixel-identical): brewery 0.66x brightness (shot 69), house for three families 1.14x (67), goldsmith 1.23x (68), main warehouse 1.24x (66).
- Our viewer cannot select houses today, so this is a follow-up, not part of this change.

**Multi-selection exists in the engine**
- The selection manager at 0x4bd078 has 50 slots of 16 bytes starting at +0x2c. Slot type 1 is a creature and type 2 a house; the id is at +8. See 0x433334, 0x43334a and 0x433159.
- A plain click clears the selection and adds the clicked object (0x4330a8, then 0x4333c1).
- A click with a modifier toggles the object instead (0x433473 at 0x432a8a). I did not determine whether the modifier is Shift or Ctrl.
- A double-click within 500 ms (0x432a07) runs 0x434d59.
- Every selected creature has its own +0x58 bit, so each one gets its own heart. Only one house is looked up (0x433159).
- The minimap also marks selected creatures (size 2) and the selected house (size 3) in a cycling colour (0x410090 to 0x4100e1, 0x410cbc, 0x410d29). That is out of scope here.

### 4. The workplace (our second ellipse): nothing on selection

- Nothing in the creature or house draw code reacts to the selected settler's workplace.
- The outlines in the screenshots belong to the **hover pass** at 0x40c26e to 0x40c3d6. In it, `[view+0xc4]` means hover is active, `[+0xc8]` is the type and `[+0xcc]` the id. The pass draws the tooltip (0x409135 for creatures, 0x409273 for houses) and then outlines related objects. Each outline is drawn three times through 0x487ca0, at offsets (0,0), (-1,0) and (0,-1) (tables 0x4aadbc and 0x4aadc8). Its colour comes from the colour-cycle table `[[0x4bcac0]+0x288][(t/25)&255]` (0x435c34).
  - **Hovering one of the local player's creatures:** outlines its two houses (0x409746 reads creature fields +4 and +6, probably home and workplace; the order is not verified) and related creatures (+0xc and +0xe, probably family; not verified).
  - **Hovering one of the local player's houses:** outlines up to 12 occupants (slots at house+0x1c, stride 4, id at +0x1e) and those occupants' houses.
- Screenshot 72 settles it. The pointer is on the Temple, which is not selected (its body does not pulse). Both the temple and the selected druid carry the same outline grey (156,158,156) in that frame. The druid is outlined as the temple's worker; his selection plays no part. In shot 74 the pointer is on nothing and no outline is visible.
- So `draw_job_markers` has no counterpart for a selected settler and should be deleted. A hover outline would be a separate feature; I did not decode the outline routine 0x487ca0 itself.

### 5. Implementation spec

**a) Remove the ellipses**
- `viewer.odin`: delete `SELECTION_RING_COLOR`, `SELECTION_RING_SHADOW` (869-870), `draw_mission_selection` (873-888) and its calls at 1063 and 1735.
- `viewer_jobs.odin`: delete `JOB_WORKPLACE_RING` (63), `draw_job_markers` (407-422) and the calls at `viewer.odin` 1739 and `viewer_jobs.odin` 763 and 765.
- Update the ring text in `docs/ODIN_FOUNDATION.md` (lines 137 and 192).

**b) New state on `Map_View`** (in `viewer_map.odin`), so every `draw_map_world` call draws it, the live view included:
```odin
SELECTION_HEART_SPRITE :: 256      // vg_gui_icons.bmd 256..266, full..empty (0x413b05)
SELECTION_HEART_RISE   :: 46       // world px above the creature's draw point (0x413ae7)
Selection_Heart :: struct {
	active:               bool,
	creature:             int,     // index into mission_creature_draws
	texture:              rl.Texture,
	hotspot_x, hotspot_y: int,
	width, height:        int,
}
// field: selection_heart: Selection_Heart
selection_heart_sprite :: proc(hp: int) -> int {              // hp 0..200
	return SELECTION_HEART_SPRITE + (100 - clamp(hp, 0, 200) * 100 / 200) / 10
}
selection_heart_remap :: proc(colour: int) -> string {
	return fmt.tprintf("sign_player%02d", colour >= 0 && colour < 10 ? colour : 0)
}
```

**c) Fill it in once per frame, before the world passes.** Add `prepare_selection_heart(viewer)` and call it where `draw_mission_selection` used to be called, plus before the smoke `draw_map_world` calls at `viewer.odin` 1433-1442 and 1648-1657 if those should show it.
- Set `active = false` by default.
- If `viewer.selected_creature` is a valid index and `ensure_ingame_gui(&viewer.jobs.gui, &viewer.assets)` succeeds:
  - `player := view.mission.creatures[draw.source].player`
  - `entry, ok := ingame_sprite(&viewer.jobs.gui, &viewer.assets, selection_heart_sprite(200), selection_heart_remap(player))`. Life is not modelled, so hp is 200 and the frame is 256, as in the window.
  - Copy the texture, hotspot and size into the struct.
- The Ingame_Gui textures are already point-filtered and remapped exactly.

**d) Draw it inside `draw_map_creature_item`** (`viewer_map.odin` around 1731), right after the body sprite, which reproduces the original's depth order:
```odin
heart := &view.selection_heart
if heart.active && heart.creature == index && heart.texture.id != 0 {
	z := camera.zoom
	p := rl.Vector2{position.x + f32(heart.hotspot_x) * z,
	                position.y + f32(heart.hotspot_y - SELECTION_HEART_RISE) * z}
	rl.DrawTextureEx(heart.texture, p, 0, z, rl.WHITE)
}
```
- No pulse, bob or tint.
- Optional parity fix: the original reads the colour slot through the player record. If the repo models player colours separately, use that slot instead of the player number, in both the window and the world heart.

### 6. Verification

**Unit tests** (`viewer_map_test.odin`):
- `selection_heart_sprite`: 200→256, 199→256, 180→257, 100→261, 0→266.
- `selection_heart_remap`: 0→`sign_player00`, 9→`sign_player09`, 10→`sign_player00`, -1→`sign_player00`.

**Pixel test**
- Build into your scratch dir and run `<exe> --game "D:/GOG Games/Cultures" --smoke-test game`.
- `test-tmp/game-select.png` is the mission layer (from `capture_mission_layer`) at zoom 1.0 for a mission with a start position (`viewer_center_map_viewport`), so the heart is 1:1 there.
- Have the smoke print the selected creature's layer position `(px, py)`. Then template-match `vg_gui_icons` sprite 256 with `sign_player00`, adapting (scratch analysis, not kept) to search a small window. Expect the top-left at exactly `(px-9, py-46-8)` with an error near 0, since our palette is exact. The original screenshots show about 2.9 for the same sprite.
- Also check visually that `test-tmp/game-jobs-1080.png` shows a 17x15 heart scaled by the cover factor and no ellipses.

### 7. Not resolved
- The pulse constants `[0x4bcac0]+0x5c` and `+0x5e`, the unit of `t`, and how a light level maps to a repo tint. The measured brightness ratios of 0.66 to 1.24 are only a stopgap reference.
- What the hover-outline routine 0x487ca0 does internally.
- The exact meaning of creature fields +4, +6, +0xc and +0xe.
- Which modifier key does the multi-select toggle.
- Side note: the window heart in the original sits at `+0x55,+0x1e` from that code's own origin (0x443034 to 0x44303e). The repo uses `101,35` from a different origin, so compare origins before calling it a mismatch.

### Files (all (scratch analysis, not kept))
- Scripts:
  - `findheart.py`: screenshot search
  - `render_heart.py`: sheets and comparison
  - `calls.py`: call-site finder
  - `grepins.py`: instruction grep
  - `d413582.txt`, `d418bc4.txt`: disassembly dumps
  - All of the above: (scratch analysis, not kept)
- Images (all (scratch analysis, not kept)):
  - `heart_compare_74.png`, `hearts_all_players.png`, `hearts_p0.png`, `hearts_plain.png`
  - `c74.png`, `c74_settler8x.png`, `c74_window.png` (live-view heart)
  - `c70_heart.png`, `c71_heart.png`, `c72_heart.png`
  - `statue_72.png` (hover outline on the temple)
  - `b69_560.png`, `b67_1000.png`, `b68_1000.png`, `b66_wh.png` (selected buildings)
  - `diff_72_71.png`
  - `sheet_*.png` (the rejected candidate libraries; `ve_graphics/bobmanager/vg_gui_icons.bmd` #25 is a 10x9 red heart and is not the one used)
