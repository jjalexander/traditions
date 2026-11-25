## House employee signs: implementation spec

I did not edit any repo file. `git status` in the worktree already shows uncommitted changes to person_colors*.odin, viewer.odin, viewer_map.odin and viewer_settler_gui.odin. They were there before this research and are not mine.

### Summary
- **What it is:** each worker in a house is shown by one small post with a shield, drawn in the worker's player colour.
- **Art:** `data_v/ve_graphics/bobmanager/house_signs_packed.bmd`.
- **Colour:** the remap is `sign_playerNN`, where NN is the player's colour index. Player 0 is blue, player 1 is red.
- **Which shield:**
  - Carrier (job 17 or 60): round shield, bob 1.
  - Soldier (MasterType 128): octagonal shield, bob 3.
  - Everyone else: heart shield with a plank below it, bob 2.
- **Where:** each house type gives a `SignOffset dx dy` in houses.cif. It is turned into a pixel offset from the house's draw origin.
- **Several workers:** the shields stack vertically, 25 px apart.
- **Homes:** a dwelling with no workers shows animated family banners instead.
- **Draw order:** the sign is drawn inside the house's own draw, after the house body.

### 1. Art and remap (verified)
**Landscape elements** in landscapedefs.cif, around dump lines 8631–8710. All are GroupName "signs", Mode 29, ShadingFactor 220, and declare `RemapName "sign_Player01"`. Every one uses `BobLibs "house_signs_packed" "house_signs_masked"`.

| Element | FirstBob | Elements | Picture |
|---|---|---|---|
| sign01 | 1 | 1 | round shield with spokes |
| sign02 | 2 | 1 | heart shield with plank |
| sign03 | 3 | 1 | octagonal shield |
| sign04 | 4 | 1 | long shield |
| sign05 | 5 | 1 | striped banner |
| signresident02 | 6 | 8 | banner with two rings |
| signresident01 | 14 | 8 | plain banner |
| signresident03 | 22 | 8 | banner with three rings |

- No other element references this library. Bobs 30 and 31 (goblets) are referenced by no element. Bob 0 is empty.
- **Sprite sizes and hotspots** (from the BMD):

| Bob | Size | Hotspot |
|---|---|---|
| 1 | 22x49 | -10,-42 |
| 2 | 18x48 | -11,-41 |
| 3 | 22x43 | -14,-37 |
| 6–29 | 31–32 x 54 | about -15,-48 |

- **Startup lookup (0x4011c5–0x40122b):** at startup the exe looks up elements named `sign%2.2d` 1..5 and stores them in words at `[0x4bcac0]+0x268..0x270`. It does the same for `signResident%2.2d` 1..3 at `+0x272..0x276`.
  - The only reads are `0x4147b9`, which indexes 0..2 (sign01–03), and `0x419221`, which indexes 0..2 (signresident01–03).
  - So sign04 and sign05 are loaded but never used.
- **Remap is per player, so the element's own remap must be ignored.**
  - The element draw routine `0x405a99` handles Mode 0x1d and 0x5b at 0x406011–0x40602b: when argument a11 is not 0xff, it calls `0x42a3a5(player)`.
  - That routine uses the player's colour byte at `0x4bce13 + player*0x33`, the same colour field that people's colours use (`0x42a3bf`).
  - It then takes the name from the table at `0x4ac944[colour]`, which holds "sign_player00".."sign_player09" (strings at 0x4acb18 downwards).
  - These names match the remaptables RemapTables `Sign_Player00..09`, which load files `sign01.pcx..sign10.pcx`. They are plain tables, not the derived "Player 00" RemapTable16 entries.
  - The engine already maps colour index to player index (person_colors.odin line 288). So the remap is `fmt.tprintf("sign_player%02d", player)`.

### 2. Which signs a house shows (from disassembly; screenshot-confirmed for one worker per house)
House draw routine is `0x418aa3`; the sign part runs from 0x418d1d to 0x419276.

1. **Gate:** the house type's SignOffset was given (`[desc+0xe4]`, `0x418d4f`). Every one of the 74 house types has a SignOffset.
   - The construction-site branch also ends in this code (0x419118, then 0x418d1d). Builders carry slot flag 0x10 (`0x413415`), so they never get a sign.
   - There is no local-player test on this path, so all players' houses show signs. This is from disassembly only; the screenshots contain player-0 houses only.
2. **Worker signs:** the house has 12 slots at `house+0x1c`, each {flags byte, family byte, creature id word}. The draw collects every slot whose id is valid and whose flags include 0x48 (`0x418d86`).
   - **Slot flags are set at 0x4133fd–0x413474:**
     - 0x20: anyone at a school (State 32).
     - 0x10: a builder (job 55 or 11).
     - 0x40: the single carrier of a non-store, non-barracks, non-dwelling house.
     - 0x08: an ordinary worker, while the count is below `NumberOfWorkers` (house desc +0x60).
     - 1/2/4: residents.
   - **Shield per worker (`0x414787`):** the creature desc stride is 0x1d4 and the table is at `[0x4bcf80]`.
     - Start with index 1, which is sign02 (heart).
     - If MasterJob (`desc+0x16e`) is 17 or 60, use index 0, sign01 (`0x412619`).
     - Then, if MasterType (`desc+0x18e`, the OR of all MasterType values) has bit 0x80, use index 2, sign03 (`0x4147a3`).
     - Frame is FirstBob, since Elements is 1. Remap player is the worker's own player byte (`[creature+3]`).
   - **Layout for n workers:** y starts at `sign_y + 25 - 25n` and goes down 25 px per sign (`0x418dc6`, `0x418e0c`), in slot order. The last sign lands on the sign anchor, and each later sign overlaps the one above it.
     - The 25 px step is a fixed constant, not a projection step.
     - I derived the stacking from the code. It is not seen in the screenshots: f_001 assigns one worker per house.
3. **Resident banners** (only when there are no worker signs; code only, never seen, defer):
   - Applies when the house type's State includes 1 (dwelling; `[desc+0x48]&1`, which is the OR of State values; parser at 0x403e99) and the family count `[house+0x4c]` is between 1 and 8.
   - Each family's flags are the OR of its members' slot flags 1/2/4, which I take to be man, woman and child (inferred).
   - Flags 3 use signresident02 (two rings). Flags 7 use signresident03 (three rings). Any other non-zero value uses signresident01 (plain).
   - Start y is `sign_y + 30 - 30m`. Each drawn family adds 30, and an empty family is skipped without adding 30 (0x4191ec–0x419270).
   - Animation frame is `(tick[0x4bcfb8] + house_y/3 + 2*house_x) % 8` (0x405ea0). Remap player is the house owner `[house+1]`.
4. **Selection highlight** (inferred): flag 0x58 bit 0 is set when a creature is added to the selection (`0x412001`, called from 0x43341e). For a selected worker, `0x405a99` takes its shade from the global `[0x4bcfb4]` (`0x435c73`) instead of the cell's light. Banners do the same through house flag 2 (`0x4186f6`).
5. **The settler window** draws the selected person's shield too (`0x445b1c`, at 0x32,0x2d). Screenshot 74's bottom panel shows the heart.

### 3. Position and draw order
- **houses.cif parser:** tag `sign`, at 0x403d49 with esi = desc+0xe0. It stores the flag at desc+0xe4, dx at +0xe8 and dy at +0xec.
- **Offset routine `0x4352d1(dx, dy, view, &ox, &oy)`:**
  - `ox = dx*cell + (dy odd ? cell/2 : 0)`
  - `oy = dy*row`
  - The parity comes from dy alone (`0x435303`), not from house_y+dy. There is no height lookup at the sign cell.
  - The result is a pixel offset added to the house's draw origin: `sign = house_origin + (ox, oy)`, so it carries the house cell's height. It is **not** `map_cell_world(house.x+dx, house.y+dy)`.
- **Engine projection** (in-game 1, 32/14): `(32*dx + 16*(dy&1), 14*dy)`, scaled by the zoom.
- **Shading cell:** the house cell (a1/a2 = house+0xc/+0xe).
- **Draw order:** inside the house item, after the house body, overlays and indoor creatures. It is not a separately sorted item.
- **Measured against screenshot 74:** the screenshots use the "in-game 0" projection, 20/36 (CULTURES_HOUSE_FORMAT.md view table), so pixel offsets there are (36dx + 18·odd, 20dy).
  - House origins were found by template matching; sign origins are the match position minus the hotspot.

| House (cell) | SignOffset | Measured offset | Formula at 36/20 |
|---|---|---|---|
| potter (74,100) | 0,3 | 18,60 | 18,60 |
| brewery (65,118) | 0,3 | 18,60 | 18,60 |
| bows (87,106) | 2,3 | 90,60 | 90,60 |
| swords (88,136) | 2,1 | 90,20 | 90,20 |
| armory (67,110) | -2,2 | -72,40 | -72,40 |
| gold miner (89,126) | 0,2 | 0,40 | 0,40 |
| goldsmith (79,106) | -1,3 | -18,60 | -18,60 |

  - Projected from the potter's origin, HQ (74,116) with offset (1,3) and stock_tent (98,100) with offset (1,3) predict the two round-shield signs within 3 px; the difference is terrain height. Shoemaker (47,102) predicts the heart sign at (35,379).
  - Every one of the 10 signs in shot 74 is accounted for. The other scripted workplaces (temple, miner, shepherd, webmill, two stock_houses) fall under the GUI panels or off screen.
- **The engine's job session agrees:** a probe of f_001 puts all 16 SetCreatureWork settlers in a Worker slot. The four carriers (job 17) are at the HQ, the stock_tent and the two stock_houses. The engine's level-6 carrier test is exactly jobs {17, 60}.

### 4. Engine changes
1. **mission.odin `House_Definition`:** add `sign_x, sign_y: int, has_sign: bool`.
   - Parse `SignOffset` (two integers) in `parse_houses` and add it to the known-fields case.
   - The mission_test fixture contains no SignOffset, so its count of 3 unmodelled fields is unchanged.
   - Optionally parse `State` as an OR of flags (needed only for banners).
2. **New pure helpers** (for example in viewer_map.odin or a new house_signs.odin):
   - `house_sign_frame(book, job) -> int`: 1 if job is 17 or 60; else 3 if `job_type.flags & MASTER_TYPE_SOLDIER`; else 2. This mirrors the exe's order, where the soldier test is applied last.
   - `house_sign_offset(dx, dy) -> (f32, f32)`: `{dx*MAP_HALF_WIDTH + (dy&1 != 0 ? MAP_HALF_WIDTH/2 : 0), dy*TERRAIN_HALF_HEIGHT}`, in world px before zoom. MAP_HALF_WIDTH is 32.
   - `house_sign_stack_y(i, n) -> int`: `25*(i+1-n)`.
3. **Who counts:** settlers with `slot == .Worker || slot == .Carrier` and `workplace` equal to that house's workplace. Students (school, flag 0x20) and Visitors get no sign; for Visitors the original's flag is not verified.
   - Order them by assignment order. The original uses slot order, which is first-free-slot at assignment (`0x41873e`). Settler index is an acceptable approximation.
   - Give Map_View a per-house list that viewer_jobs fills when assignments change, for example `house_signs: [dynamic]House_Sign_Draw{house_draw: int, frame: int, player: int}`. Match workplace to house draw by (x,y), as `job_workplace_at_cell` does.
4. **Texture with a per-player remap:** `landscape_texture` bakes in `element.remap_name`, which for these elements is red sign_Player01.
   - Add `remap_player: int` to `Map_Texture_Key`, with -1 meaning the element's own remap.
   - Add a variant that passes `fmt.tprintf("sign_player%02d", player)` to `sprite_rgba`. `remap_color_index` matches names case-insensitively against the tables.
   - Find elements "sign01/02/03" with `find_landscape` once at map load.
5. **`draw_map_house_item`:** after the house's packed sprite is drawn:
   - Take `base = position + house_sign_offset(def.sign_x, def.sign_y) * zoom`.
   - For each of the house's n signs: `p = base + {0, house_sign_stack_y(i, n) * zoom}`, then `draw_sprite_entry(view, &tex(sign0N, frame, player), p, zoom, rl.WHITE)`.
   - Skip the masked library: the sign elements have no FirstShadowBob.

### 5. Verification
- **Unit tests:**
  - `house_sign_offset(0,3) == {16,42}`, `(2,1) == {80,14}`, `(-2,2) == {-64,28}`, `(-1,3) == {-16,42}`.
  - `house_sign_stack_y`: for n=1 it gives {0}; for n=3 it gives {-50,-25,0}.
  - `house_sign_frame`: job 17 gives 1, job 60 gives 1, job 23 (potter) gives 2, job 82 (soldier_a) gives 3.
  - `parse_houses` on a fixture with `SignOffset 1 3` gives sign 1,3.
  - Installed-data test, skipped without the game: landscape sign01..03 have FirstBob 1..3 in house_signs_packed, which has 32 sprites. The `sign_player00` remap of bob 2 has dominant pixel (0,27,123) (deep blue), and `sign_player01` is red.
- **Pixel check of the sprite:** see `compare74.png` (scratch analysis, not kept) below. The remaining difference is the 16-bit display plus ShadingFactor 220 lighting. A screenshot check of position only works if the engine draws at 36/20, so keep position in the unit test.
- **Live check:** start Ragnarok – The Last Stand (f_001, scenario row 0). Expect:
  - one heart shield in front of the potter, bows, armory, swords, goldsmith, brewery, gold miner, shoemaker, temple, miner, shepherd and webmill;
  - one round shield at the HQ, the stock_tent and both stock_houses;
  - none at homes, school, towers or barracks.

### Files (all (scratch analysis, not kept))
- `house_signs_sheet.png` (scratch analysis, not kept): bobs 1–5, 6, 14, 22, 30, 31 with sign_player00..03.
- `compare74.png` (scratch analysis, not kept): each of the 10 shot-74 signs, shown as screenshot crop, then our player-0 sprite pasted at the match, then 3x difference.
- `stack_mock.png` (scratch analysis, not kept): the code-derived stack for n=1..3.
- `matches74.png` and `nosign74.png` (scratch analysis, not kept): crops of the matched signs, and of homes, school and military houses with no sign.
- Probes:
  - `probe/main.odin` (scratch analysis, not kept): renders a BMD with a remap.
  - `probe_houses/main.odin` (scratch analysis, not kept): house sprites, hotspots and SignOffset; output in `houses.txt` (scratch analysis, not kept).
  - `probe_jobs/main.odin` (scratch analysis, not kept): engine job session for f_001.
- Scripts: `match.py`, `match_houses.py`, `deliver.py` (scratch analysis, not kept).
- Disassembly: `full.asm` is the whole .text section. `housedraw.asm` starts at the house draw routine. Both (scratch analysis, not kept).
