## Heads and hair overlays for people: research result and implementation spec

### Summary

The original draws every person in three passes. They all use the same bob index and the same anchor, and each layer uses its own BMD record hotspot.
1. The body comes from the animation's `BobLibrary`.
2. The head comes from `Overlay_Head_NN`, where NN is the person's head byte.
3. The "cap" comes from `Overlay_Cap_NN`. For adults this is mostly a hair-top or headscarf layer that uses palette row 4. Masters and soldiers get a job hat instead.

All three layers use the person's own 256-entry colour table.

How the layers are chosen:
- The head and cap are rolled once, when the person is created. The roll uses the game's RNG inside a per-tribe range (`OverlayRange <category> <min> <max>` in `tribes.cif`).
- The category depends on sex and age: man, woman, boy or girl.
- Babies get no overlays.
- A job hat byte, which depends on the creature type, overrides the cap.

**Second bug found on the way:** BMD header offset 4 is the library's **first bob index**. It is 2800 for `base_charakter_2_packed` and 0 in every other BMD. The original subtracts it before every lookup. The engine indexes `sprites[frame]` directly, so it wrongly reports the Base_Charakter_2 creatures (Indianer and others) as "frames beyond the installed library".

---

### 1. Evidence

**V** means verified (disassembly or byte-exact data). **S** means static only (disassembly plus data agreement, no screenshot). **I** means inferred.

#### 1.1 Animation CDF `data_v/ve_graphics/creatures/z_animation_descriptions.cdf` (V)

Writer is at 0x401f34, reader at 0x401db4. My python parser consumes exactly 733,906 bytes for all 877 records, ending at EOF. Records have variable length, so the "770-byte stride" and the "58,612 unexplained bytes" are explained.

```
u32 count (877)
per record:
  70 bytes  raw copy of in-memory AnimationType bytes 0x00..0x45 (0x401ff4 push 0x46)
     +0x00 name (NUL padded, 0x32 bytes)   +0x38 u16 frame count   +0x3c u16 event count
     +0x3e u8 =100, +0x3f u8 =100 (defaults 0x4019bd)   +0x40 u16 ShadowBobOffset
     +0x42/+0x44 u16 CarryGoodRemapTables ids (-1 = none)
  45 library slots (0x402002: 0x2d), in-memory +0x48 + 4*k:
     slot 0 = BobLibrary, slots 1..27 = Overlay_Head_00..26, slots 28..43 = Overlay_Cap_00..15, slot 44 = ShadowBobLibrary
     each slot: u8 present; if 1: u8 len, len chars, NUL
  u16 bobs[frame count]   (BobOffset already added: 0x401ad4 add eax,[ebp-0x14])
  events[event count] * 6 bytes (3 x u16)
```

**The overlay slots carry no per-animation choice.** All 877 records list the same 25 heads (00..17 and 20..26; 18 and 19 are absent) and the same caps 00..09. This includes animals, fish and particles. The INI compiler at 0x401b10–0x401bcb simply tries `sprintf("Overlay_Head_%2.2d", 0..26)` and `"Overlay_Cap_%2.2d", 0..15` and loads each one whose `ve_graphics\bobmanager\%s.bmd` exists (exists-check 0x4021b9). The engine therefore does not need to read the CDF. It can build the names itself. `overlay_head_7.bmd` and `overlay_head_8.bmd` can never be named by `%2.2d` and are unused.

#### 1.2 Per-person fields and the lookup (V)

- Person object: `+0x3c` head byte, `+0x3d` personal cap byte, `+0x3e` job-hat byte. 0xff means none; all three are set to 0xff at creation, 0x4115a9.
- Lookups (AnimationType stride 0x104, array at `[0x4bcf78]`):
  - body library at 0x414c5b (`+0x48`)
  - head library at 0x414c70 (`+0x4c + 4*head`)
  - cap library at 0x414c8b (`+0xb8 + 4*cap`)
  - bob index at 0x414ca9: `bobs[frame]`, **one index shared by all three layers**
- Cap selection (0x41369b and 0x413cdf): use `+0x3e` if it is not 0xff, else `+0x3d`.

#### 1.3 Draw routine (V)

The map creature drawer is at 0x41357d–0x413b95. It draws in this order:
1. Shadow: 0x41377f.
2. Body: lib `[ebp-0x18]`, bob `[ebp-4]`, at (x, y).
3. Head: lib `[ebp-0x10]`, same bob, at (x, y').
4. Cap: lib `[ebp-0xc]`, at (x, y').

All four remap branches pass the same remap/table argument to all three layers: 0x413837, 0x413850, 0x413a97 (`push esi`); 0x4138b9…; 0x41394b…; 0x4139ce….

- **Vertical offset:** y' = y + `[0x4bcb3c]` + nod. `[0x4bcb3c]` is a debug offset that a cheat clamps to −6..6 (0x43e42c–0x43e4ae) and is 0 in play. The nod applies only while person `+0x40` is nonzero: `(6 - |c-6|)*2/3` px, where c is set to 12 at 0x4130ea (called from 0x45bd9e) and decremented once per tick at 0x411966. This is optional.
- **Lookup rule:** both the per-bob drawer 0x484760 and the lookup 0x487af0 compute `index = bob - lib[+4]`. They skip silently (no draw, no error) if `index >= lib[+8]` (unsigned) or the record's encoding is 0.
- **Header fields:** `lib[+4..+0x1f]` is the 28-byte BMD header after the version (read at 0x48460e). So `lib[+4]` is file offset 4, the first bob index, and `lib[+8]` is the record count.
- **Hit-testing** tries body, then head, then cap at the same position: 0x408fb7–0x408fe9 and 0x4349fe–0x434a8e.

#### 1.4 Choosing head and cap: 0x411727, called at creation (0x411657) and on growing up (0x45a6dc, 0x45a7ea)

Status: V for the code, S for women, children and babies.

```
tribe = tribe of person's player (0x412d14: player byte +3 must be < 6, players table 0x4bce17 stride 0x33, tribe id < 5; else NONE -> nothing is set)
person+0x3e = 0xff
flags = creature type +0x18e low byte (MasterType OR: human 2, male 4, female 8, child 16, baby 32, master 64, soldier 128)
if flags&4 and !(flags&0x30):                       // adult man: 3 draws
    head = pick(0, rng()); cap = pick(5, rng())
    if rng() % 100 < 20: cap = 0xff                  // 20% bare (0x41177b..0x41178c)
elif flags&8 and !(flags&0x30):                     // adult woman: 2 draws
    head = pick(1, rng()); cap = pick(6, rng())
elif flags&16:                                      // child: 1 draw
    head = pick((flags&0x3c)==0x14 ? 2 : 3, rng()); cap = 0xff
else: nothing                                       // baby: 0 draws, head stays 0xff (the body art has the head drawn in: the user saw babies with heads in this engine, 2026-11-27 [I])
pick(cat, r) (0x4081b1): if max[cat]==0xff -> 0xff else min[cat] + r % (max-min+1)
```

- Ranges are stored at tribe `+0x2b0 + 2*cat` as (min, max). Thirteen categories are initialised to 0xff (0x407e9f, memset 0x1a bytes). They are parsed from `OverlayRange cat min max` at 0x408129–0x408154.
- `rng()` is the global Park-Miller generator at 0x41be55 → 0x48d600, the same generator as the colour code (multiply by 16807, Carta reduction).

#### 1.5 Job hat: 0x45c09d (V)

Called on a type change: 0x415fd9, 0x45a8fb, and at creation inside 0x412945.

```
type = creature type of the person; job = type +0x16e (MasterJob)
person+0x3e = 0xff; if no tribe: done
if flags&128: cat = 9 + soldier_class(job)       // 0x40303e: jobs 43,80,83,86 -> 1; 81,84,87 -> 2; else 0
elif job == 30 or job == 73: cat = 7             // 0x403027 (73 = scout_trainee)
elif flags&64: cat = 8                           // masters
else: done
person+0x3e = pick(cat, 1)                       // constant r=1, not random
```

Static order caveat (I): at creation, 0x412945 (hat) runs at 0x4115cb before 0x411727 at 0x411657. 0x411727 resets `+0x3e` to 0xff (0x411744). So a freshly created master or soldier seems to get no hat until a later type change. This is **not visually verified**. Check it against a mission-placed master in a screenshot before relying on it.

Categories 4 and 12 are never reached: 9 + class is at most 11. If category 12 (`OverlayRange 12 20 21`) were used as a cap index it would overrun the 16-slot cap array.

#### 1.6 Tribe ranges (`data_v/vg_logic/tribes/tribes.cif`)

Record counts match the bodies (S):
- head 00–05, 11–14, 20/21 and caps 00–02: 7948 records (men; covers both Base_Charakter libraries, with base 2800)
- head 09: 8252
- head 06/10/17 and caps 06–09: 946 = `basegirl_charakter`
- head 07/15: 269 = `base_children_boy`
- head 08/16: 294 = `base_children_girl`
- No overlay has 138 records = `base_baby`

| Tribe | man head (cat 0) | woman head (1) | boy (2) | girl (3) | man hair cap (5) | woman cap (6) | job hats 7/8/9/10/11 |
|---|---|---|---|---|---|---|---|
| 0 Vikings | 0–4 | 6 | 7 | 8 | 0 | 6–8 | 2 / 1 / 3 / 4 / 5 |
| 1 (2nd section) | 0–4 | 6 | 7 | 8 | 0 | 6–8 | 2 / 1 / 3 / 4 / 5 |
| 2 Maya | 13–14 | 17 | 7 | 8 | none | 9 | none |
| 3 Eskimo | 9 | 10 | 15 | 16 | none | none | none |
| 4 Indians | 11–12 | 17 | 7 | 8 | none | 9 | none |

Palette rows the overlays use (sampled): heads use rows 1 (skin), 2, 4 (hair) and 9 (beard). Cap 00 uses row 4 only. Cap 01 uses rows 3 and 11. These rows are already filled by `build_person_colors`.

#### 1.7 Screenshot proof (V, one man)

Subject: the registered frame-247 building constructor, `Screenshot (73).png`. The body's top-left is at (1014,849) and the body hotspot is (−11,−27), so the anchor is (1025,876).

| Layer | Hotspot | Size | Cost at predicted spot | Next best |
|---|---|---|---|---|
| `overlay_head_00` bob 247 | (−7,−34) | 17×22 | 1027 at (0,0) | 2761 at (−1,0) |
| `overlay_cap_00` bob 247 | (−7,−37) | 15×10 | 2 at (0,0) | 2112 |

Other heads (01–04) and cap 01 score 1747–4806 and their best spot is off-prediction. The cost is the within-index colour variance.

Full composite with one shared index-to-colour map:
- body, head, cap: **2**
- body, cap, head: 425
- head first: 960
- cap, head, body: 1362

Shared palette and per-layer palette score the same (2 / 2), so all layers use one table.

Independent palette check:
- Sampled row 4 = Remap16 `hair blond bright` × 0.714 (mean squared error 17.7; next best 424).
- Row 1 = `skin pale 3` × 0.709.

Both are options in civilian's `RemapRandom 4` and `RemapRandom 1` lines. The scale matches the ~0.69–0.71 sprite lighting already documented.

**Comparison image:** `head_compare.png` (scratch analysis, not kept). Panels: original crop | body only (today) | body+head_00+cap_00 | |composite − original| ×4. The last two panels use colours sampled per index from the same screenshot, so the diff panel shows geometry, order and table sharing; it is **not** independent proof of colours. The variance numbers and the hair/skin fit above are the proof.

#### 1.8 Base index (V)

- The data path agrees: 2800 + 5452 = 8252, which is the record count of `base_charakter_masked` and of `overlay_head_09`.
- Every one of the 3,179 `Base_Charakter_2_packed` frames in the CDF (range 2910..8176), minus 2800, lands on a non-empty record. Zero misses.
- The 386 men's-head bobs that have no `base_charakter_packed` body are exactly the bobs at `2800 + i` of `base_charakter_2_packed`.
- No other BMD in `data_v.lib` has a nonzero offset 4.

---

### 2. Implementation spec

1. **`src/cultures/graphics.odin` and `cache.odin`**
   - Rename `unknown_4` to `first_bob`. The cache format is unchanged.
   - Add a helper:
   ```odin
   // The original subtracts header offset 4 before every bob lookup (0x487af0, 0x484760).
   bmd_bob :: proc(library: ^Bmd_File, bob: int) -> (^Sprite, bool) {
       index := bob - int(library.first_bob)
       if index < 0 || index >= len(library.sprites) { return nil, false }
       sprite := &library.sprites[index]
       if sprite.encoding == 0 || sprite.width <= 0 || sprite.height <= 0 { return nil, false }
       return sprite, true
   }
   ```
   - Use it in `creature_texture`, `creature_animation_frames_available` (compare `last - first_bob < len`), `animation_frames_available` in `semantic_checks.odin`, and the shadow path.
   - Update the comments that say "Indianer… frame 7144 of a 5452-sprite library". 7144 − 2800 = 4344 is valid.
   - Fix the header table in `CULTURES_GRAPHICS_FORMAT.md`: offset 4 is the first bob index.
   - Expected visible effect: Base_Charakter_2 creatures stop being "unsupported".

2. **`src/cultures/jobs.odin`**
   - Add `Overlay_Range :: struct { min, max: u8 }` and `overlay_ranges: [13]Overlay_Range` to `Tribe`, initialised to `{255, 255}`.
   - Parse `"OverlayRange"`: exactly 3 ints, `0 <= cat < 13`, values 0..255.
   - Update `jobs_test.odin:173`: tribes `unmodelled_fields` becomes 0. Assert that `OverlayRange 5 0 0` parsed to `ranges[5] == {0,0}` and that `ranges[4] == {255,255}`.

3. **New file `src/cultures/person_overlays.odin`**, with an installation-free test file `person_overlays_test.odin`.
   - Constants: `OVERLAY_NONE :: 255`, `OVERLAY_HEADS :: 27`, `OVERLAY_CAPS :: 16`.
   - `overlay_pick(ranges: ^[13]Overlay_Range, cat: int, r: u32) -> u8`, implementing 0x4081b1.
   - `roll_person_overlays(flags: int, ranges: ^[13]Overlay_Range, rng: ^Person_Rng) -> (head, cap: u8)`, implementing §1.4 exactly. Draw counts are 3, 2, 1 and 0 for man, woman, child and baby.
   - `job_hat_overlay(flags, master_job: int, ranges) -> u8`, implementing §1.5 and `soldier_class`.
   - `overlay_library_name(head: bool, index: int) -> string`, returning `fmt.tprintf("Overlay_Head_%02d" / "Overlay_Cap_%02d", index)`.
   - Use a separate RNG stream so the existing colour draws do not shift, for example `person_rng_seed(person_colors_seed(source) ~ 0x4f564c59)`. The original uses one global stream that the engine does not reproduce (I).
   - Tests:
     - Viking man, `rng()%100 < 20` → cap 255.
     - Woman → head 6, cap in 6..8.
     - Boy (flags 2|4|16) → head 7, cap 255.
     - Girl → head 8.
     - Baby → 255/255 with no draws consumed.
     - Eskimo man → head 9, cap 255.
     - `soldier_b` (job 83, flags 134) → hat 4.
     - Master (flags 70) → hat 1.
     - Scout (job 73) → hat 2.
     - Player ≥ 6 → no overlays.

4. **`src/cultures/viewer_map.odin`**
   - **`Mission_Creature_Draw`:** add `head, cap, job_hat: u8`, all defaulting to `OVERLAY_NONE` (also for animals).
   - **`Map_View`:** add `player_overlay_ranges: [MAX_JOB_PLAYERS][13]Overlay_Range`.
   - **`load_map_creatures`:**
     - Fill the per-player ranges with a `mission_tribe_ids` that mirrors `mission_tribe_colors` (StartUp `Tribe <player> <id>`, default tribe 0). Players 6 and 7 stay none (0x412d17). Copy the ranges before `tribe_set` is destroyed.
     - For a human draw (`master_type & MASTER_TYPE_HUMAN`), call `roll_person_overlays`.
     - Leave `job_hat` at none for placements (creation clears it, see the §1.5 caveat). Alternatively set it from `job_hat_overlay`, behind a clearly named flag, until a screenshot settles the question.
   - **`Map_Texture_Key`:** add `layer: u8` (0 body or shadow, 1 head, 2 cap). `map_forget_creature_textures` already matches by element.
   - **`creature_overlay_texture(view, assets, draw_index, frame, layer)`:**
     - Library comes from `overlay_library_name`, resolved through `map_find_animation_library`. The short-name match handles `data_v\ve_graphics\bobmanager\overlay_head_00.bmd`.
     - The sprite comes from `bmd_bob(lib, draw.frame)`, the same bob as the body.
     - Build the colour table exactly as for the body: the person table plus `apply_person_carry_rows`.
     - Upload with `upload_sprite` or `sprite_rgba`. Index 0 is transparent; no overlay sprite contains a literal 0 pixel.
     - A missing library, out-of-range bob or encoding 0 must cache an empty entry **silently**. It must not increment `unresolved_frames` or `unsupported_frames` and must not print ABSENT ART, because the original skips silently.
   - **`draw_map_creature_item`:** draw shadow, then body, then head, then cap, all at the same `position`. `draw_sprite_entry` already applies each entry's own hotspot. The cap shown is `job_hat` if it is not 255, else `cap`. Optionally add the nod offset later.
   - **`mission_creature_at`:** also test the head and cap rects (layer keys 1 and 2), after the body (0x408fb7).
   - **`viewer.odin` around line 381:** add warm-up calls for the head and cap textures.

5. **`src/cultures/viewer_jobs.odin` around line 216 (job change)**
   - Recompute only `draw.job_hat = job_hat_overlay(new type flags, master_job, ranges of player)`, as 0x45a8fb/0x415fd9 → 0x45c09d does.
   - Keep `head` and `cap`.
   - Re-roll head and cap only on age transitions (0x45a6dc, 0x45a7ea). Done in `regrow_person_overlays` (person_overlays.odin) since growth (NEEDS R12) exists: without it a baby born in the session stayed headless after growing up, and a scripted child kept a child head on an adult body. The re-roll's random stream is per person and age, not the original's global generator [I].

6. **Verification**
   - Unit tests: as in step 3, plus a `bmd_bob` test on a synthetic BMD with `first_bob = 2800`.
   - Optional whole-installation check: every `Base_Charakter_2` frame resolves, giving 0 unsupported.
   - Visual check:
     - Run `<exe> --game "D:/GOG Games/Cultures" --smoke-test map --map-zoom 1` on the Screenshot (73) mission.
     - Force the constructor's overlays to head 0, cap 0 (the RNG will not reproduce the original's choice).
     - Run `python reg.py "<engine screenshot>" <anchor x> <anchor y> 247 base_charakter_packed,overlay_head_00,overlay_cap_00` (`reg.py`: (scratch analysis, not kept)).
     - Expect a best offset of (0,0) for all three layers.
     - The head should sit on the shoulders exactly as in `head_compare.png`.

### 3. Open or unverified points
- Women, children, babies, other tribes and job hats are static only. No screenshot person of those kinds was registered.
- Whether mission-placed masters and soldiers show their hat at start is unresolved (§1.5 caveat).
- The exact RNG stream order versus the colour draws is not reproduced.
- Heads 22–26, cap slots 10–15 and categories 4 and 12 are unused by any tribe range.
- **Warriors of one tribe owned by a player of another have no head art (2026-11-27).** Head records exist only for the bodies of the head's own tribe [D, probe over every warrior animation's bobs with `bmd_bob`]:
  - Viking soldier/spearman/archer bodies (`Base_Charakter_packed`, bobs 5390–6682): frames in heads 00 and 13, none in 09 or 11.
  - `indian soldier/spearman/archer` (`Base_Charakter_2_packed`): frames in head 11 only (not 00, 09, 13).
  - `escimo spearman`: head 09 only; `escimo archer`: 09 complete, 00/11/13 lack 6 of 23 animations.
  - Since the range comes from the owner's tribe (0x412d14), a mismatch draws no head. The missions do this for enemies only (mission creature ids are MasterJob numbers): Indian players (tribe 4) own Viking `soldier_*`/`spearman_*`/`archer_*` in c1_04–c1_09, c1_12, f_002–f_005, m_001 and m_014; Eskimo players (tribe 3) own `spearman_a` in c1_01, `soldier_a`/`spearman_*` in c1_02, f_005 and m_013 [D]. Maya players (tribe 2) own Viking types too, but head 13 has their frames. No player 0 owns a foreign warrior.
  - **Settled: the original never creates them.** Every creation goes through 0x41102b (callers 0x41555f, 0x418159, 0x42d15b, 0x435ba3), which for a player slot below 6 reads the tribe (word at 0x4bce17 + 0x33·player) and swaps the job before 0x4114fd builds the person [V, 0x411057–0x4110b7]: jobs 79–81 → Inuit 43 / Native Americans 40, 82–84 → 43 / 41, 85–87 → 43 / 42; other tribes and jobs unchanged. It is fixed code, not `AllowedJobs`, though it agrees with those lists (the Maya allow 79–87 and head 13 has the Viking frames).
  - [O] original probe, campaign mission 2 (c1_02): the script's player 1 `soldier_a` ×2 at (71,143), (70,144) and `spearman_a` ×3 at (62,119), (72,146), (96,170), and player 2's `spearman_c` ×4 at (102,61), (103,62), (90,49), (123,19), are all `escimo spearman`, job 43, at exactly those cells.
  - Engine: `mission_apply_tribe_jobs` (tribe_warriors.odin) swaps the scripted jobs at load, so these warriors get their tribe's body and their tribe's heads fit.
  - The civilians' work and carry animations were not covered by this check. The other tribes' heads lack most of them, and the engine draws a borrowed or substituted head there (`head_fallback.md`, 2026-12-01).
  - Coverage checked [D]: heads 00–04, 09, 11–14 against every warrior type's walk, wait, work and attack bobs (Viking warriors: complete in 00–04, 13, 14; Indian warriors: 11, 12; `escimo spearman`: 09). Then every non-baby human placed by any installed mission, after the swap, against every head of his tribe's range for his age and sex, over his walk style's walk and wait animations: 419 of 420 (type, head) pairs complete. The one gap: `druid_master` of the Inuit (3 placed) with head 09 lacks frames in 8 animations; whether the original shows him headless there is [U].

### 4. Scratch files

All were in a scratch directory (scratch analysis, not kept). No repo file was edited.

| File | What it is |
|---|---|
| `cdf_anim.py` | Exact CDF parser |
| `bmd.py` | BMD decoder |
| `reg.py` | Per-layer registration |
| `comp.py` | Draw-order and palette test |
| `checks.py` | Base-index loop and hair/skin Remap16 fit |
| `render_cmp.py` | Builds `head_compare.png` |
| `ex/` | Archive entries extracted for analysis (scratch only) |
