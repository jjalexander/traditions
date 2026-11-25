## Verification of the house employee sign spec

**Verdict:** the core of the spec holds. I re-derived it from Cultures.exe and from screenshot matching: the art, the shield-per-job rule, the gate, the 25 px stack, the offset routine, the draw order and the resident banners. Three things would make an implementation look or behave wrong:
1. The remap is chosen by the player's **colour**, not the player index.
2. The proposed texture-key sentinel is a trap.
3. A few minor factual slips; school houses also want an explicit rule.

All my scratch files are in (scratch analysis, not kept). I did not edit any repo file. The worktree is being edited by other sessions while I worked: `git status` grew from 5 to 18 modified files, and `draw_map_house_item` moved from line 1709 to 1767. So I cite procedures by name, not by line.

---

### Verdict per claim

**1. The art is `data_v/ve_graphics/bobmanager/house_signs_packed.bmd`, bobs 1, 2, 3 = sign01, sign02, sign03. CONFIRMED.**
- The landscapedefs dump has sign01–03 at Mode 29, FirstBob 1/2/3, Elements 1, BobLibs "house_signs_packed" "house_signs_masked", RemapName "sign_Player01", ShadingFactor 220, and no FirstShadowBob.
- I re-ran the BMD probe (`r_signs/probe.exe` (scratch analysis, not kept)). The library has 32 sprites:
  - bob 1: 22x49, hotspot (-10,-42)
  - bob 2: 18x48, hotspot (-11,-41)
  - bob 3: 22x43, hotspot (-14,-37)
  - bob 0: empty
- The most common pixel of bob 2 is (0,27,123) with sign_player00 and (103,0,0) with sign_player01.
- **Wrong (cosmetic):** "no other element references this library, bobs 30/31 unreferenced". The incense overlays `weihrauch_house` (bob 30) and `weihrauch_tent` (bob 31) use it, and `residence_tent` lists `Overlay ... "weihrauch_tent"`. They are not signs.

**2. Startup lookup. CONFIRMED.**
- 0x4011c5–0x40122b formats `sign%2.2d` (string at 0x4aa1e4) for 1..5 into +0x268..0x270.
- It formats `signResident%2.2d` (0x4aa1d0) for 1..3 into +0x272..0x276.
- The lookup goes through 0x405152, which searches landscape elements by name (stride 0x6c).
- The only indexed word reads are 0x4147b9 (indexes 0..2) and 0x419221 (indexes 0..2).

**3. Remap. Mechanism CONFIRMED; the engine mapping is WRONG.**
- The chain is 0x406011 (mode 0x1d or 0x5b, and argument a11 at [ebp+0x30] is not 0xff) → 0x42a3a5 → colour byte `[0x4bce13 + player*0x33]` → 0x42b74f.
- 0x42b74f treats a colour of 10 or more as 0, then takes the name from `[0x4ac944 + 4*colour]`. That table holds "sign_player00".."sign_player09"; I dumped it.
- **The spec's `fmt.tprintf("sign_player%02d", player)` and "player 1 is red" are wrong.** Missions set colours with `PlayerColor`:
  - f_001 has `PlayerColor 1 8`.
  - c1_01 has `PlayerColor 1 3`.
  - c1_03 has `PlayerColor 1 7`.
- The engine already has the right helper: `player_colour(view.player_colors, player)` in person_colors.odin. `view.player_colors` is filled by `mission_player_colors`, and the settler window already uses this helper. Both are in the uncommitted diff.

**4. Shield per worker (0x414787). CONFIRMED.**
- It starts with index 1 (sign02).
- 0x412619 (job desc via 0x4125b3, `desc+0x16e` = MasterJob, from creature+6) gives 17 or 0x3c → index 0.
- Then `desc+0x18e` bit 7 → index 2. The soldier test is applied last.
- The frame argument is 0 (a9=0, a10=-1), so the element's FirstBob is drawn.
- The remap argument a11 is `[creature+3]`, the worker's own player byte.
- Shading uses the house cell (`house+0xc` / `house+0xe`).
- In job data, job 60 is carrier_a_trainee and job 17 is carrier_a_master; `soldier_a` (MasterJob 82) has MasterType 2 4 128.

**5. Gate and collection (0x418d1d–0x418e15). CONFIRMED.**
- It checks `cmp byte [desc+0xe4],0`. In the house draw, `edi = [0x4bcf84] + type*0x6b8`.
- It scans 12 slots at `house+0x1c` (4 bytes each). A slot counts when its id is not 0xffff and `test byte [slot],0x48` passes.
- The extra predicate 0x414784 is `mov al,1; ret`, so it always passes.
- There is no player test anywhere in the sign path, so other players' houses also show signs. This is from code only; every house in the screenshots belongs to player 0.
- **Wrong (cosmetic):** there are 73 `[House]` sections and 73 `SignOffset` lines, not 74. Every house has one.
- **Wrong (cosmetic):** "the construction branch ends at 0x419118". 0x419118 is the tail of the normal branch. The construction branch (house flag bit 4, from 0x418af4) falls through from 0x418d17. Both reach 0x418d1d.

**6. Slot flags (0x4133fd–0x413474). CONFIRMED.** The order of tests is:
1. School gives 0x20. The test is 0x419e1a: house flag 8 and State bit 32. It comes first, whatever the job.
2. Builder gives 0x10. The test is 0x435c06: job 55 or 11.
3. Carrier: 0x412635 tests jobs 17/60 via 0x412bfe, which prefers creature+8 over creature+6.
   - At a house that is not a store (0x419dff, State 8), not a barracks (0x419e3d, State 64) and not a dwelling (State 1), the carrier gets 0x40.
   - A second carrier there is refused: 0x418808(0x40) → fail.
   - A carrier at a store, barracks or dwelling falls through to the worker rule below.
4. Everyone else gets 0x08 while the count of 0x08 slots is below NumberOfWorkers (0x418907, `desc+0x60`).
- A new worker takes the first free slot. A creature already in a slot has the new flags ORed in (0x418700–0x41875b).

**7. Stack. CONFIRMED.**
- At 0x418dc6, `y += 25 - 25n`. Each sign is drawn and then `y += 25` (0x418e0c), in slot order.
- With one worker the sign is exactly on the anchor; the last sign always lands on the anchor.
- This comes from code only; f_001 has one worker per house.

**8. Resident banners (0x419166–0x419276). CONFIRMED from code.**
- Gate: house desc State has bit 1 (`[desc+0x48]&1`; the State parser at 0x403e99 ORs the values into desc+0x48), and the family count at `house+0x4c` is 1..8.
- Per-family flags are the OR of each slot's flags 1/2/4. The slot is keyed by the family byte (only `family != 0xff` is checked; the code's comparison of the id against 0xffff never matches).
- Banner choice: 3 → signresident02, 7 → signresident03, any other non-zero value → signresident01. A family with zero flags is skipped and does not advance y.
- Start y is `sign_y + 30 - 30m`; each drawn banner adds 30.
- Remap player is `[house+1]`, the house owner.
- Animation frame, at 0x405ea0 (with a10 < 0, Elements > 1, and element flag bit 4 clear): `FirstBob + (tick[0x4bcfb8] + house_y/3 + 2*house_x) % 8`.
- The meaning of flags 1/2/4 as man/woman/child is still inferred.

**9. Position. CONFIRMED.**
- The parser tag is the first four characters `sign` (0x7369676e, compared at 0x403cfa). With esi = desc+0xe0 (from 0x40397a) it writes `[esi+4]=1`, `[esi+8]=dx`, `[esi+0xc]=dy`.
- The offset routine 0x4352d1, given a view pointer:
  - `ox = (dx*view[+4] + 0x7f) >> 8`
  - `oy = (dy*view[+0] + 0x7f) >> 8`
  - if `dy & 1`, then `ox += view[+0x20]`. The parity comes from dy alone; dx and dy are signed words.
- The result is added to the house's screen origin (0x418d39–0x418d56), so it carries the house cell's height.
- **Independent screenshot check (shot 74):**
  - I template-matched each sign. Then I placed every house sprite at `sign anchor − (36dx + 18·odd, 20dy)` and searched ±6 px around that point (`check_offsets.py` (scratch analysis, not kept)).
  - 9 of 10 signs: the correct house wins at shift (0,0):
    - stock_tent 0.39
    - HQ 0.30
    - goldsmith 0.55
    - potter 0.88
    - brewery 0.72
    - armory 0.72
    - swords 0.27
    - bows 0.44
    - shoemaker 0.85
  - The gold miner wins at (-1,1) with 0.29, but its score surface is flat, so it is consistent within ±1 px.
  - Potter (74,100) and brewery (65,118) are 324 px apart in x, which is 9×36. So the screenshots use the 36/20 view, and the engine's 32/14 view gives `(32dx + 16·odd, 14dy)`.

**10. Draw order. CONFIRMED.** The sign is drawn last in the house item: after the body (0x418e46), overlays, the creatures inside (the 0x41912b loop, skipped when State has 1024), and the construction layers.

**11. Selection shade. CONFIRMED.** When argument a7 (`[creature+0x58]&1`) is set and a6 is 0, 0x405a99 takes its shade from `[0x4bcfb4]` (0x405ab3–0x405ab9). Otherwise the shade is `128 + (cell_light − 128)*ShadingFactor/256` (0x405ad1–0x405af0). The engine applies no landscape light, so drawing with WHITE matches how it draws houses.

**12. "The settler window draws the person's shield (0x445b1c)". UNVERIFIED, likely misattributed.**
- 0x445b1c does call 0x414787 at (0x32,0x2d) on a sub-surface.
- My crop of the shot-74 settler window (`settler74.png` (scratch analysis, not kept)) shows only the GUI life heart next to the name and a small heart over the person. There is no post-and-shield.
- This does not affect house signs.

**13. Signs persist. CONFIRMED.**
- My matching over shots 66–74 (`match_signs.py` (scratch analysis, not kept)) finds the same anchors in every shot.
- Where a sign drops out (68, 69, 72, 74), it is covered by a tooltip or panel (`vanish.png` (scratch analysis, not kept)).
- A sign means "worker assigned", not "worker present". No hidden state was found.

**14. Engine claims. CONFIRMED with caveats.**
- `MAP_HALF_WIDTH` is 32, a full cell step: `landscape_position` uses half-steps × 32/2. `TERRAIN_HALF_HEIGHT` is 14.
- The house `position` comes from `landscape_position` and includes the vertex height.
- `remap_color_index` matches names case-insensitively, so "sign_player00" finds the RemapTable "Sign_Player00". The derived tables are "Player 00", with a space.
- The f_001 probe gives 16 Worker slots, with 4 carriers (job 17) at the HQ, the stock_tent and the two stock_houses.
- The `mission_test` house fixture has no SignOffset, so its count of 3 unmodelled fields is unchanged. If State is also parsed, that count drops to 2.
- The spec's unit-test numbers (16,42), (80,14), (-64,28), (-16,42) are correct.

---

## Corrected spec

### Data
- **houses.cif** (`data_v/ve_graphics/houses/houses.cif`): `SignOffset dx dy`, two signed integers; all 73 houses have one. Optionally `State`, values ORed: 1 = dwelling, 8 = store, 32 = school, 64 = barracks.
- **landscapedefs.cif:** elements `sign01`, `sign02`, `sign03`, plus `signresident01/02/03` for the banners.
  - Look them up by name with `find_landscape` once at map load.
  - Draw `element.first_bob` from `packed_library` (house_signs_packed). Do not hard-code bob numbers.
  - Skip the masked library: these elements have no shadow.
- **Remap:** `fmt.tprintf("sign_player%02d", player_colour(view.player_colors, player))`. Never use the element's own `sign_Player01`, and never use the raw player index.

### Rules
- **Who gets a sign:** settlers with `workplace == W` and `slot == .Worker || slot == .Carrier`. No sign for Student, Visitor or None.
  - Add an explicit rule that a house whose State includes 32 (school) shows no worker signs. The original sets 0x20 there before anything else. `school_house` has no Inhabitant lines today, so this is defensive.
  - Builders get no sign.
- **Which shield, as an element index:**
  1. Start with 1 (sign02, heart).
  2. If `settler.jobs.job` is 17 or 60, use 0 (sign01, round).
  3. Then, if the job type's flags include `MASTER_TYPE_SOLDIER` (128), use 2 (sign03, octagonal). This test is applied last.
- **Order:** slot order, i.e. first free slot at assignment. Keep a per-workplace assignment order: on `occupy_workplace`, put the settler in the lowest free index of a 12-entry array; on `release_workplace`, clear that entry. Settler index is only an approximation; it differs once someone leaves and a later worker fills the gap.
- **Anchor:** `base = house_position + zoom * {dx*32 + (dy&1 != 0 ? 16 : 0), dy*14}`. In Odin `dy & 1` handles negative dy correctly.
- **Stack:** for n signs, sign i (0-based) is drawn at `base + {0, zoom*25*(i+1-n)}`. The last sign sits on the anchor.
- **Banners** (only when n == 0, the house is a dwelling, and 1–8 families live there):
  - `y0 = base.y + zoom*(30 - 30m)`.
  - For each family with non-zero flags: flags 3 → signresident02, 7 → signresident03, else signresident01.
  - Frame: `first_bob + (anim_tick + house_y/3 + 2*house_x) % 8`, using the original formula rather than `landscape_instance_phase`. Whether `0x4bcfb8` is the same 71 ms clock as `landscape_animation_frame` is unverified.
  - Colour: the house owner's colour. The engine models no families yet, so defer banners and keep a TODO-free note in the docs.
- **Visibility:** all players' houses, not only the local player's.
- **Draw order:** inside `draw_map_house_item`, after the house's packed sprite. If house overlays are added later, the signs must come after them. Draw with tint WHITE.
- **Culling:** the house's own cull margin covers the signs. The largest offset is (0,9), which is 126 px at zoom 1.

### Code changes
1. **mission.odin, `House_Definition`:**
   - Add `sign_x, sign_y: int` and `has_sign: bool`.
   - In `parse_houses`, parse `SignOffset`: exactly two `definition_integer` values, otherwise `.Invalid_Field`. Add it to the known-fields case.
   - Optional: `state: int`, the OR of all State integers. If added to known fields, update the `mission_test` expectation from 3 to 2.
2. **Pure helpers in a new `house_signs.odin`:**
   - `house_sign_element_slot(book, job) -> int`, returning 0, 1 or 2 as above.
   - `house_sign_offset(dx, dy) -> rl.Vector2`, unzoomed.
   - `house_sign_stack_y(i, n) -> int`, returning `25*(i+1-n)`.
3. **Map_View:**
   - `sign_elements: [3]int` and `has_sign_elements: bool`, set at load.
   - A per-house list of signs, for example `house_signs: [dynamic][dynamic]House_Sign` indexed like `mission_houses`, with `House_Sign{slot: int, colour: int}`.
   - Fill it from viewer_jobs whenever assignments change, matching workplace to house by (x,y) as `job_workplace_at_cell` does.
   - The job session lives in `viewer.jobs`, not in `Map_View`, so the house draw needs this copy.
4. **Texture cache:**
   - Add a remap override to `Map_Texture_Key` with **0 meaning the element's own remap and colour+1 meaning `sign_player(colour)`**. Do not use -1: existing constructions (`landscape_texture`, `creature_texture`, the creature preload, and two tests in viewer_map_test) leave the field at 0.
   - Give `landscape_texture` an optional `remap_override := ""`, or add a sibling procedure. It must pass the override to **both** `sprite_rgba` and the sealed-page `upload_sprite` path.
   - Sign textures created after `map_sprite_pages_seal` (viewer.odin) get one texture each, at most 3×10. For page packing, preload them in the viewer.odin landscape preload loop for each house-owning player's colour.
5. **`draw_map_house_item`:** after the packed sprite, `for sign, i in view.house_signs[index]`:
   ```
   tex := landscape_texture(view, assets, view.sign_elements[sign.slot], first_bob, false, override)
   draw_sprite_entry(view, &view.textures[tex], base + {0, zoom*f32(house_sign_stack_y(i, n))}, zoom, rl.WHITE)
   ```

### Verification
- **Unit tests:**
  - `house_sign_offset`: (0,3) gives (16,42); (2,1) gives (80,14); (-2,2) gives (-64,28); (-1,3) gives (-16,42); (-3,-2) gives (-96,-28).
  - `house_sign_stack_y`: n=1 gives {0}; n=3 gives {-50,-25,0}.
  - `house_sign_element_slot`: job 17 → 0, job 60 → 0, job 23 → 1, job 82 → 2.
  - `parse_houses` with `SignOffset 1 3` gives (1,3,true).
  - A colour test: a mission with `PlayerColor 1 8` gives `sign_player08` for player 1.
  - Installed-data test, skipped without the game:
    - sign01..03 have FirstBob 1..3 in house_signs_packed, which has 32 sprites.
    - The most common pixel of bob 2 is (0,27,123) with sign_player00 and (103,0,0) with sign_player01.
- **Live check, Ragnarok – The Last Stand (f_001):**
  - One heart in front of each of 12 houses: potter, bows, armory, swords, goldsmith, brewery, gold miner, shoemaker, temple, miner, shepherd and webmill.
  - One round shield at the HQ, the stock_tent and both stock_houses.
  - Nothing at homes, the school, towers or barracks.
  - No signs on player 1's 3 houses, which have no scripted workers.
- **Pixel check of position:** only possible in the 36/20 view. Run `check_offsets.py` (scratch analysis, not kept) on an engine capture taken at 36/20, or keep position in the unit tests.

Everything is in (scratch analysis, not kept). To open first: `bobs123.png`, `crop74_a.png` / `crop74_b.png`, `settler74.png` and `vanish.png` (all scratch analysis, not kept).
- `bmd/` holds every sprite rendered with sign_player00 and sign_player01 (scratch analysis, not kept).
- `bobs123.png`: bobs 1–3 in player colours 0 and 1.
- `crop74_a.png` and `crop74_b.png`: the two heart signs from the issue, at 4x.
- `match_signs.py`: sign matching over shots 66–74.
- `check_offsets.py`: the house-at-predicted-origin check.
- `vanish.png`: the occlusion cases.
- `settler74.png`: the settler window crop.
