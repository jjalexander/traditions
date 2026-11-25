# Adversarial verification: people's heads and hair overlays

**Verdict:** the core of the spec is correct, and I re-derived it independently. Four things need correcting:
- The §1.6 record counts have errors.
- The `first_bob` fix list is incomplete.
- The availability check needs a lower bound.
- The default for the job hat at creation stays static-only. My reading of the code supports the spec's default (no hat), but I found no screenshot that proves it.

I edited no repo file. The worktree has someone else's uncommitted edits (`person_colors*.odin`, `viewer.odin`, `viewer_map.odin`, `viewer_settler_gui.odin`), so the line numbers below may drift.

## Rendered proof

**`head_verify.png`** (scratch analysis, not kept)

The image has five panels:
1. The original crop from Screenshot (73).
2. The body only.
3. Body + `overlay_head_00` + `overlay_cap_00`, all at bob 247, each layer at its own hotspot, from the anchor (1025,876).
4. A mask: blue = body; green = overlay pixels predicted only from colours learned on visible body pixels (held out); yellow = overlay pixels whose index never appears in the body (in-sample).
5. |composite − original| ×4. It is black.

**Hold-out test** (my own decoder and harness, `holdout.py`):
- I learned the index→colour map only from body pixels that the overlays do not cover, then predicted the overlay pixels whose index also appears in the body (the face skin: 63 pixels).
- The mean squared error per pixel is **0.02** at the predicted spot.
- Every alternative scores between 4,397 and 8,996:
  - heads 01–05, 11 or 13
  - caps 01 or 02
  - overlay bobs 245, 246, 248, 249, 255 or 256
  - any ±1 px shift of the whole layer
  - overlays placed at the body's hotspot instead of their own (7,266)
- So these four things are verified by data independent of the spec's own proof: the same bob index, each layer's own BMD hotspot, a colour table shared with the body, and overlays drawn over the body.
- With no cap, head pixels score 957, so the cap is drawn over the head.

**Women, children, baby and hat composites** (false-colour palette): `others.png` (scratch analysis, not kept). By eye:
- The `basegirl`, `children_boy` and `children_girl` bodies are headless, with a neck stub.
- head 06 + cap 06, head 17 + cap 09, head 10, head 07, head 15 and head 08 each sit on the neck at their own hotspot.
- `base_baby` is complete without any overlay.
- cap_01 (masters' hat) on head_00 sits correctly, and head_09 (Eskimo) sits correctly.

## Verdict per key claim

| # | Claim | Verdict | My evidence |
|---|---|---|---|
| 1 | CDF layout: u32 count; per record 0x46 raw bytes, 45 slots (u8 present, then u8 len + chars + NUL), u16 bobs[+0x38], 6-byte events[+0x3c] | **Confirmed** | Reader 0x401db4: `push 0x46` at 0x401e74; loop count 0x2d at 0x401e82; 0x42489c reads 1 byte; 0x4248e7 reads a u8 len then len+1 bytes; bobs 2*[+0x38] at 0x401eaf; events 6*[+0x3c] at 0x401ed9. My own parser (`cdf.py`) ends at exactly 733,906 = EOF for all 877 records. |
| 2 | All 877 records list the same heads (00–17, 20–26) and caps 00–09; the INI compiler builds the names with sprintf | **Confirmed** | All 877 records share one overlay slot tuple. Format strings at 0x4aa4c8 `Overlay_Head_%2.2d` and 0x4aa4b4 `Overlay_Cap_%2.2d`; loops at 0x401b2d (0x1b) and 0x401b82 (0x10); exists check 0x4021b9; path `ve_graphics\bobmanager\%s.bmd` at 0x4aa4e0. `overlay_head_7/8` can never be named. |
| 3 | Slot k is at `+0x48+4k`; lookups 0x414c5b, 0x414c70 (`+0x4c+4*head`), 0x414c8b (`+0xb8+4*cap`), 0x414ca9 (one `bobs[frame]` for all layers) | **Confirmed** | Disassembly as stated (0x41 × 4 = 0x104 stride). The shadow is 0x414ce1: lib `+0xf8` (slot 44), bob `bobs[frame] + [+0x40]`. ShadowBobOffset is 0 in all 877 records. |
| 4 | Person `+0x3c` head, `+0x3d` cap, `+0x3e` job hat; draw uses the hat if it is not 0xff, else the cap | **Confirmed** | 0x413681–0x4136bc and 0x413cc8–0x413cf9. Init to 0xff at 0x4115a9–0x4115b1. |
| 5 | Draw order is shadow, body, head, cap; x is shared; head and cap use y' = y + `[0x4bcb3c]` + nod; one remap argument for all three layers | **Confirmed** | 0x41377f (shadow); body pushes `ebx`=y; head and cap push `[ebp+0x18]`; `esi` is pushed for all three in every branch (0x413830/47/60, 0x4139c3/eb/19 etc.). `[0x4bcb3c]` is 0 in the file image (raw offset 772924), and only a chat command at 0x43e42c/0x43e46c changes it, by ±3 clamped to ±6. The nod counter at 0x4130ea (=12) and 0x411966 (decrement) matches. |
| 6 | A bob is skipped silently if `bob - lib[+4] >= lib[+8]` (unsigned) or encoding is 0; `lib[+4]` is file offset 4 | **Confirmed** | 0x484760: `sub eax, [ecx+4]`; `cmp eax, [ecx+8]`; `jae` exit; `cmp word [rec], 0`; `je` exit. Same in 0x487af0. 0x483280 reads a u16 type and a u16 sub (= version 25), then 0x4845e0 reads 0x1c bytes into `[+4]`, so `[+4]` = file offset 4. |
| 7 | Offset 4 = 2800 only in `base_charakter_2_packed`; every B_C_2 frame minus 2800 lands on a non-empty record | **Confirmed** | I scanned every `.bmd` in bobmanager; the only nonzero one is B_C_2 (25, 2800, 5452, …). 3,179 frames (2910..8176), 0 misses. The 386 head_00 records without a `base_charakter_packed` body are exactly B_C_2 bodies. |
| 8 | Roll at 0x411727: man 3 draws (head cat 0, cap cat 5, 20% bare); woman 2 draws (cat 1, cat 6); child 1 draw (cat 2 if `(flags&0x3c)==0x14`, else cat 3; cap 0xff); else nothing | **Confirmed** | Disassembly matches exactly (the `jbe` after `test` behaves as `je`). The RNG is always called before `pick`, so the draw counts are fixed. Data check: baby_male = 38 and baby_female = 42 (both have 0x20, no 0x10), so they get nothing; boy_00 = 22 gives cat 2; girl_00 = 26 gives cat 3. |
| 9 | `pick` 0x4081b1: 0xff if max==0xff, else min + r%(max−min+1); ranges at tribe `+0x2b0+2*cat`, parsed from `OverlayRange` at 0x408129 | **Confirmed** | Disassembly. Keyword tag `ovra` (0x6f767261) is compared at 0x4080b9. |
| 10 | `pick` is called only with categories 0,1,2,3,5,6 (0x411727) and 7/8/9–11 (0x45c108); categories 4 and 12 are never used | **Confirmed** (new) | All six callers of 0x4081b1 enumerated: 0x411761, 0x411773, 0x4117a0, 0x4117b2, 0x4117e0, 0x45c108. Byte writes to person `+0x3c..+0x3e` occur only at 0x4115a9–b1, 0x411744–e8, 0x45c0c0 and 0x45c10d. Heads 22–26 and `OverlayRange 12 20 21` are therefore dead data in this exe. The spec's framing that category 12 "would overrun the cap array" is moot. |
| 11 | Job hat 0x45c09d: soldier gives cat 9+class (43,80,83,86→1; 81,84,87→2; else 0); job 30 or 73 gives cat 7; master gives cat 8; r = 1 | **Confirmed** | Disassembly of 0x45c09d, 0x40303e and 0x403027. Creature-type `+0x18e` is the OR of MasterType values (0x40295f) and `+0x16e` is MasterJob (0x402977). Vikings: soldier_a/spearman_a/archer_a → cap 03; *_b → cap 04; *_c → cap 05; scout_trainee → cap 02; every master (flags 70) → cap 01. |
| 12 | At creation the hat is set (0x4115cb → 0x412945 → 0x45c09d) and then cleared by 0x411727 (0x411744), so placed masters, soldiers and scouts start with no hat | **Unverified visually; static evidence supports it** | Order confirmed. Re-runs of 0x412945: 0x415f2b (in 0x415e03, from command dispatcher 0x42cfa1); 0x455d0b (in 0x455c44, from command dispatcher 0x42d2e5); 0x45a926 (job change); and 0x457ba8 (task type 2 of state machine 0x456883). The last runs only when 0x4128c3 says the type is stale (`person+4 != data+0x172`), and creation just made it current. Creation helper 0x411e77 places the person and never touches `+0x3e`. Screenshots (66)–(74) are all one mid-game settlement, so they cannot settle it. See the experiment under "Open points". |
| 13 | §1.6 record counts | **Partly wrong** | `overlay_head_05` = **6683**, not 7948. Caps 03/04/05 = 6683, all non-empty only in 5390..6682 (soldier animations). Heads 22/23/24/25/26 = 6662/6662/7883/7895/6641. The rest matches: heads 00–04, 11–14, 20, 21 and caps 00–02 = 7948; head_09 = 8252; heads 06/10/17 and caps 06–09 = 946; heads 07/15 = 269; heads 08/16 = 294; none = 138 (baby). Heads 20 and 21 are byte-size copies of 12 and 11. |
| 14 | Tribe table (0 Vikings … 4 Indians) | **Confirmed** | `tribes.cif` lines 55–66, 121–131, 147–151, 163–166, 182–186. |
| 15 | Hit test tries body, then head, then cap | **Confirmed** at 0x408fb7/0x408fd0/0x408fd9 (same point, same bob) | 0x4349fe not checked. |
| 16 | Row-4 hair = Remap16 blond × 0.714 | **Not re-derived** | Not needed: one table is passed to every layer (claim 5), and the held-out face pixels match the body's skin row exactly. |
| 17 | Babies need no overlay; children and women do | **Confirmed** (code, data counts, composites) | |
| 18 | Branch 0x413700 (not in the spec) clears head and cap | **Irrelevant to people** | It uses the WalkType table at `[0x4bcf7c]` (stride 0xbc). `+0x44/+0x48/+0x50` hold `TurnFrames` data, which only `Muli_Walk` (an animal) declares. |
| 19 | No human placement with player ≥ 6 | **Confirmed** | Across all 151 `data_m` CIF dumps (scratch analysis, not kept), SetCreature players are 0–5 or 255, and every 255 placement is an animal (type ≥ 100). |

Two side findings, outside this issue but touching the same code:
- `validate_animation` (animation.odin ~281) and the sprite viewer's shadow frames use `shadow_bob_offset + bob` without `bob_offset`. The original uses `BobOffset + bob + ShadowBobOffset`.
- The map path is unaffected, because every ShadowBobOffset is 0.

## Corrected, complete implementation spec

### A. Base index (`first_bob`)
1. **`graphics.odin` and `cache.odin`:** rename `unknown_4` to `first_bob` (u32). The cache bytes are unchanged.
2. **Add the lookup helper** (original 0x484760 / 0x487af0):
   ```odin
   bmd_bob :: proc(library: ^Bmd_File, bob: int) -> (^Sprite, bool) {
       index := bob - int(library.first_bob)
       if index < 0 || index >= len(library.sprites) { return nil, false }
       sprite := &library.sprites[index]
       if sprite.encoding == 0 || sprite.width <= 0 || sprite.height <= 0 { return nil, false }
       return sprite, true
   }
   ```
3. **Use it everywhere an animation bob is turned into a sprite:**
   - `viewer_map.odin`: `creature_texture` (body and shadow).
   - `creature_animation_frames_available`: check both bounds, `first_bob <= bob < first_bob + len`.
   - `semantic_checks.odin`: `animation_frames_available`.
   - `animation.odin`: `validate_animation`, for both bounds and for the shadow.
   - `viewer_resources.odin`: `upload_bmd_textures`, by mapping each selected frame through `- first_bob` before indexing.
   - `viewer_sprites.odin`: the callers of `selected_animation_frames`.
   - `landscape_texture` can stay as it is (every landscape library has `first_bob` = 0), but using the helper is harmless.
4. **Fix the docs and comments:**
   - `semantic_checks.odin:39`, `viewer_map.odin` ~792, `docs/ODIN_FOUNDATION.md:146–148` (frame 7144 of B_C_2 is index 4344, which is valid).
   - `CULTURES_GRAPHICS_FORMAT.md` header table: offset 4 is the first bob index.
5. **Expected effect:** Indianer and B_C_2 creatures stop being "UNSUPPORTED"; `unsupported_creatures` drops for missions that place them.

### B. Tribe overlay ranges (`jobs.odin`)
1. Add `Overlay_Range :: struct { min, max: u8 }` and `overlay_ranges: [13]Overlay_Range` to `Tribe`, initialised to `{255, 255}` (original 0x407e9f).
2. Parse `"OverlayRange"`: exactly 3 ints, `0 <= cat < 13`, values 0..255; otherwise `.Invalid_Field`. A later line for the same category overwrites the earlier one.
3. **Tests:**
   - `jobs_test.odin:173`: `book.tribes.unmodelled_fields` becomes **0**. Assert `overlay_ranges[5] == {0,0}` and `overlay_ranges[4] == {255,255}`.
   - `person_colors_test.odin:262` already expects 0 and stays green.

### C. New `src/cultures/person_overlays.odin` (+ `person_overlays_test.odin`, no installation needed)
1. **Constants and flags:**
   - `OVERLAY_NONE :: 255`, `OVERLAY_HEADS :: 27`, `OVERLAY_CAPS :: 16`.
   - MasterType bits: animal 1, human 2, male 4, female 8, child 16, baby 32, master 64, soldier 128.
2. **`overlay_pick(ranges: ^[13]Overlay_Range, cat: int, r: u32) -> u8`:** if `max == 255`, return 255; otherwise return `min + r % (max - min + 1)`, using unsigned arithmetic.
3. **`roll_person_overlays(flags: int, ranges, rng: ^Person_Rng) -> (head, cap: u8)`:**
   - Male, not child and not baby: `head = pick(0, next())`, `cap = pick(5, next())`; then if `next() % 100 < 20`, set `cap = 255`. Three draws.
   - Else female, not child and not baby: `head = pick(1, next())`, `cap = pick(6, next())`. Two draws.
   - Else child (`flags & 16`): `head = pick((flags & 0x3c) == 0x14 ? 2 : 3, next())`, `cap = 255`. One draw.
   - Else (baby): 255/255 and no draws.
   - The RNG must be called even when the range is 255.
   - If the person has no tribe, return 255/255 with no draws.
4. **`job_hat_overlay(flags, master_job: int, ranges) -> u8`:**
   - Soldier (`flags & 128`): `pick(9 + soldier_class(job), 1)`, where `soldier_class` is 1 for jobs {43,80,83,86}, 2 for {81,84,87}, else 0.
   - Else job 30 or 73: `pick(7, 1)`.
   - Else master (`flags & 64`): `pick(8, 1)`.
   - Else 255.
5. **`overlay_library_name(head: bool, index: int) -> string`:** `fmt.tprintf("Overlay_Head_%02d" | "Overlay_Cap_%02d", index)`.
6. **RNG stream:** use a separate stream, `person_rng_seed(person_colors_seed(source) ~ 0x4f564c59)`, so the colour draws do not shift. The original's global Park-Miller stream (0x41be55 → 0x48d600, with an extra draw at 0x4115fc before the roll) is not reproduced.
7. **Tests:**
   - Viking man where the third draw `% 100 < 20` → cap 255; otherwise cap 0.
   - Viking woman → head 6, cap in 6..8.
   - boy_00 (22) → head 7, cap 255; girl_00 (26) → head 8.
   - baby_male (38) and baby_female (42) → 255/255 with zero draws consumed.
   - Eskimo man → head 9, cap 255; Maya man → head 13..14.
   - soldier_b (job 83, flags 134) → 4; spearman_c (87) → 5; archer_a (79) → 3.
   - Master (70) → 1; scout_trainee (73, flags 6) → 2; merchant_trainee (72) → 255.
   - Indian soldier (job 41, Indian ranges) → 255.
   - No tribe → nothing.

### D. Map view (`viewer_map.odin`)
1. **`Mission_Creature_Draw`:** add `head, cap, job_hat: u8`. They must default to 255 for every draw, so set them explicitly in the struct literal in `load_map_creatures`; Odin's zero value is 0, not 255.
2. **`Map_View`:** add `player_overlay_ranges: [MAX_JOB_PLAYERS][13]Overlay_Range`, plus a per-player flag recording whether the player has a tribe.
3. **Per-player ranges in `load_map_creatures`:**
   - Resolve each player's tribe id the way `mission_tribe_colors` does (StartUp `Tribe <player> <id>`, default tribe 0). Add a `mission_tribe_ids` beside it.
   - Copy that tribe's ranges before `tribe_set` is destroyed.
   - Players ≥ 6 get no tribe (0x412d17).
   - The default of tribe 0 versus 1 is immaterial, since both have identical ranges for categories 0–11.
4. **Roll per person:** for each draw whose type has `MASTER_TYPE_HUMAN`, set `head, cap = roll_person_overlays(master_type, ranges[player], &rng)`. This is independent of whether `has_colors` is set.
5. **`job_hat` at placement:** leave it at 255, which follows the static reading of claim 12. Put `job_hat_overlay` behind a named constant, such as `PLACED_PEOPLE_WEAR_JOB_HAT :: false`, so a screenshot can flip it.
6. **`Map_Texture_Key`:** add `layer: u8` (0 body or shadow, 1 head, 2 cap). `map_forget_creature_textures` already matches on `element`, so it also drops overlay textures.
7. **New `creature_overlay_texture(view, assets, draw_index, frame: int, layer: u8) -> (int, bool)`:**
   - Index: `head` for layer 1; for layer 2, `job_hat` if it is not 255, else `cap`. If the index is 255, or ≥ 27 / ≥ 16, cache an empty entry.
   - Library: `map_find_animation_library(view, assets, overlay_library_name(...))`. The short-name match already resolves `data_v\ve_graphics\bobmanager\overlay_head_00.bmd`.
   - Sprite: `bmd_bob(lib, frame)`, with the same absolute bob as the body (`draw.frame`).
   - Colours: exactly as for the body. Use the person table plus `apply_person_carry_rows` when `has_colors`; otherwise use `draw.remap`, passing the same args to `sprite_rgba`/`upload_sprite`.
   - Index 0 stays transparent. No overlay sprite contains a literal 0 pixel; I checked all 37 overlay BMDs.
   - A missing library, an index outside the library, or encoding 0 caches an empty `Map_Texture` **silently**: no `unresolved_frames`, no `unsupported_frames`, no ABSENT ART line. The original skips these without error, and many cases are legitimate (for example, B_C_2 tree walks have no head_11 record, and bobs ≥ 7948 have no head_00 record).
   - Pack the texture into sprite pages exactly like `creature_texture`.
8. **`draw_map_creature_item`:** draw shadow, body, head, then cap, all at the same `position`. `draw_sprite_entry` applies each entry's own hotspot. Do not add a vertical offset (the debug offset is 0); the nod (`(6 - |c-6|)*2/3` px down while a counter runs 12→0) is optional and needs a trigger the engine does not have.
9. **`mission_creature_at`:** after the body, also test the head rect and then the cap rect (0x408fb7 order).
10. **`viewer.odin` warm-up (~line 381):** warm the head and cap textures per draw, not per animation, because overlays vary by person.

### E. Job changes (`viewer_jobs.odin`, ~216)
1. After `map_forget_creature_textures`, set `draw.job_hat = job_hat_overlay(new_type.master_type, new_type.master_job, view.player_overlay_ranges[player])`. This mirrors 0x45a8fb → 0x45c09d. It is set to 255 when the person has no tribe.
2. Keep `head` and `cap`. Re-roll them only on child→adult transitions (0x45a6dc, 0x45a7ea), which the engine does not model yet.

### F. Verification
1. **Unit tests:** section C; the `bmd_bob` test on a synthetic BMD with `first_bob = 2800` (bob 2799 absent, 2800 → index 0, 2800+len absent); the updated tribes test.
2. **Whole-installation check (optional):** every B_C_2 frame resolves through `bmd_bob`, and no creature in the shipped missions reports UNSUPPORTED for "frames beyond the installed library".
3. **Visual check:**
   - Build to a scratch exe; run `--game "D:/GOG Games/Cultures" --smoke-test map --map-zoom 1` with overlays forced to head 0, cap 0 for one man drawing bob 247.
   - Apply the hold-out harness `holdout.py` (scratch analysis, not kept) to the engine screenshot. Edit SHOT/AX/AY to the engine screenshot and anchor.
   - Expect a held-out error near 0 at offset (0,0), with every ±1 shift in the thousands. The look should match panel 3 of `head_verify.png`.

## Open points
- **Job hat on mission-placed masters, soldiers and scouts.** The static reading is "no hat until a type change", but this is not visually verified. Experiment to settle it: start campaign mission c1_01 in the original. Its script places a `scout_trainee` (job 73) at cell (220,145), which would wear `overlay_cap_02` if hats applied at placement. A user-supplied screenshot settles it, and the constant in D5 is then set.
- **Women, children, other tribes and hats on screen.** These are verified from code, data counts and composites only. No original screenshot of them was registered.
- **RNG stream order.** The original's global RNG order is not reproduced, so which head and cap a given person gets will differ from the original.

## Scratch files
All were in a scratch directory (scratch analysis, not kept).

| File | What it is |
|---|---|
| `lib.py` | My own archive reader |
| `cdf.py` | Independent CDF parser; writes `recs.pkl` |
| `mybmd.py` | Independent BMD decoder that applies `first_bob` |
| `survey.py` | Overlay counts, encodings and the literal-0 scan |
| `bodies.py` | `first_bob` and coverage checks |
| `bc2cov.py` | Head coverage per B_C_2 animation |
| `holdout.py` | The decisive registration test |
| `render.py` | Builds `head_verify.png` |
| `others.py` | Builds `others.png` |
| `d.py` | Disassembly helper |
| `callers.py` | Caller search |
| `writes.py`, `writes2.py` | Scans for writes to person `+0x3c..+0x3e` |
| `draw.txt` | Disassembly of the draw routine 0x413582–0x413b95 |
