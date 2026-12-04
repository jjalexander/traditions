# Wells, ground water, landscape growth and planting

Third pass on the production research, after `spec_production.md` (§2.6, §3.2) and the
survey files. Its goal is to settle the mechanics of wells and water, landscape growth and
regrowth, and planting well enough to implement them.

Evidence tags: **[V]** code read at a Cultures.exe address; **[D]** installed game data (CIFs
in `data_l/*.lib`); **[M]** manual (`Manual.pdf`, page); **[I]** inferred; **[U]** unknown;
**[A]** guessed value. Method: a linear capstone disassembly of `.text`, a PE reader for
`.data`, and decrypted CIF dumps (`landscapedefs`, `patterndefs_normal`,
`z_animation_descriptions`, `z_creature_descriptions`, `houses`) (scratch analysis, not
kept). The game was not run. Addresses are VAs.

Grids: the **cell grid** is the map's full resolution (`[0x4bcfdc]` x `[0x4bcfe0]`, the
engine's `width x depth`). The **terrain grid** is half that in each direction
(`[0x4bcffc]` x `[0x4bd000]`, the engine's `width x depth / 4` layers). Ring walks use the
hex step 0x423eda (directions 0-5, odd/even row rules in `combat/behaviour_verify.md` C3).

## 1. Corrections to spec_production.md

These replace the matching statements in `spec_production.md`. That file is left unedited.

| spec_production.md says | Correct reading | Evidence |
|---|---|---|
| §2.6: the well reads "map value 0x41c4df(x, y, layer 4)", and layer 4 is ground wetness [I] | The 4 is a **ring radius**, not a layer. 0x41c4df returns the **maximum** water value over hex rings 1..3 round the well's cell; the centre cell is not sampled. The data is the high nibble of the map's `oibm` layer. | [V] 0x41c4df, 0x41c3ce; §2 below |
| §3.1: mushrooms are Seedling+Reproduce, so they respawn | Mushrooms have `Reproduce` but no `ReproduceData`, so the chance divisor (+0x4b) is 0 and the sweep skips them (0x423a9a). They do **not** respawn through the growth sweep. The same holds for `Reproduce` elements whose group has no Seedling (group `trees`) and for groups with c = 0. | [V] 0x423a8d..0x423a9c; [D] |
| §3.2: reproduction spawns at "up to `a + rnd % (b-a)` positions/attempts round itself" | It draws **one radius** `R = a + (x + r3) % (b - a)` and walks only the hex ring at distance R. It places one seedling on the **first** cell that fits, then stops. | [V] 0x423ae3..0x423bb5 |
| §3.2: the seedling's water/nutrition pairing is [I] | [V]: `WaterNecessity` = +0x44, `WaterLimit` = +0x45, `NutritionalNecessity` = +0x46, `NutritionalLimit` = +0x47. The parser keyword table at 0x4acf90 has the tags; the dispatch is at 0x404739..0x4048b1. | [V] |
| §3.2: "`(x + random) % p`" per cell | The sweep draws **three** randoms per sweep call (0x4239c2..0x4239d2), not one per cell. All the cells of one call share r1, r2 and r3. | [V] |
| §3.1: farmer sows `grain 01a` | He sows a **random Seedling of group `grain`**: either `grain 01a` (3 growth steps to ripe) or `grain 01b` (2 steps). | [V] 0x454f42; [D] |
| §3.1: the fruit collector plants fruit trees (PlantTree) | The PlantTree handler exists and places a random `fruits` Seedling. **No code path that starts it was found**: no call of the search with kind 10, and no code that plays the berry collector's animation 2003. "Fruit collector plants" is unconfirmed. | §6.3 |

## 2. Ground water and nutrition: the `oibm` layer

**Storage [V].** The map loader dispatches on the chunk tag (0x421496..0x4217da). The `oibm`
chunk (LE u32 0x6d62696f) loads through the one-byte layer reader 0x421916 into map
struct +0x80. 0x421e48 copies that pointer to `[0x4bd04c]`. It holds one byte per
terrain-grid point:

- **high nibble = water**, read by 0x41c3ce;
- **low nibble = nutrition**, read by 0x41c2c0.

The setters are 0x41c61a (high) and 0x41c560 (low).

**It is recomputed from the terrain [V].** 0x41d5c2(point) rewrites both nibbles:

- **Nutrition** = 0x41d3d0. Take the pattern `MaxNutritional` (+0xa9 of the 0xac-byte pattern
  record at `[0x4bcf70]`) of the point's two triangles. The result is
  `(sum_own + sum_ring1 / 6) / 4`, where:
  - `sum_own` is the two triangles of the point itself;
  - `sum_ring1` is the two triangles of each of the 6 neighbours (12 values).

  So it is the mean of the own-cell average and the neighbour average.
- **Water** = 0x41d4b7: the same formula with the pattern `MaxWater` (+0xa8), plus the
  dug-water bonus (see "Digging for water" below). The bonus is added in 8 bits and the result
  is masked with `& 0x0f`. **It wraps, it does not clamp.**
- The pattern keywords are `MaxWater` 0x776d6178 → +0xa8 and `MaxNutritional` 0x6e6d6178 →
  +0xa9 [V 0x406644..0x40668a; keyword table 0x4ace60].
- The triangle patterns come from the two u16 layers `[0x4bd01c]`/`[0x4bd020]` (map +0x50,
  +0x54). At load, 0x41f1db/0x41f0ff build them from the map's `apem`/`bpem`
  (`[0x4bd024]`/`[0x4bd028]`) through 0x407102 [V]. 0x407102 only looks up the (set, id) pair in
  the pattern table and returns its index (0xffff, then the default pattern, when absent); it does
  not change the ground under roads or rivers, which are drawn over it from `rtsm`
  (roads_drawing.md). An earlier [I] here read it as a mapping that put roads into the layers.

**When the layer is recomputed [V]:**

- 0x41d6be recomputes the whole map (rect `0x4bd008`). It is called from 0x4363ba and
  0x436605, which sit in the map initialisation sequences. They follow 0x41e171, 0x41dac2,
  0x41dbd7, 0x41de86 and 0x41dc06 [I: mission start and load].
- 0x41d606 recomputes one point and its ring 1. It runs whenever an `rtsm` mark is set
  (0x41f3fc) or cleared (0x41f5a7).

The stored `oibm` chunk is therefore overwritten at init. **An implementation may compute
the layer from patterns and `rtsm` alone.**

**Reading at a cell [V 0x41c3ce, 0x42285a, 0x42289b].**

- A cell (x, y) maps to terrain point `(hx, y >> 1)` with sub-position (sx, sy = y & 1):
  - y & 3 = 0 or 3: `hx = x >> 1` and `sx = x & 1`;
  - y & 3 = 1: `hx = (x + 1) >> 1` and `sx = (x - 1) & 1`;
  - y & 3 = 2: `hx = (x - 1) >> 1` and `sx = (x - 1) & 1`.
- On a terrain point (sx = sy = 0), the cell takes that point's nibble.
- Otherwise it takes `(own + neighbour) >> 1`:
  - with sx = 1 and sy = 0, the neighbour is the next point in the row;
  - with sy = 1, it is a point in the next row (hx or hx + 1 by row parity).
- Coordinates wrap at the map edges.

**Values [D patterndefs_normal].** Pattern (MaxWater, MaxNutritional):

| Ground | Water, nutrition |
|---|---|
| meadow bright | 7/4 |
| meadow dark, field, meadow trans, Meadow Maya | 6/4 |
| meadow forest | 6/3 |
| meadow ashore | 8..13/4 |
| sand trans, trans sand, trans conc | 10/0..1 |
| underwater (`unterwasser`) | mostly 8, 12 or 15 / 0..5 |
| swamp | 2..8/0 |
| rock, snow, desert, beach, clay, mountain sides | 0/0 |

So natural wetness ≥ 10 exists only on shores and wet sand. Meadow tops out at 7, and
needs a dug water hole to reach 10.

**Digging for water [V].** The contractor's `BuildRiver` work (§6.4) calls 0x43669b → 0x41f535:

1. 0x41f407(cell, 0x10) checks:
   - the cell's `rtsm` value has no bit 0 (no road, no other mark);
   - every ring-1 neighbour either has no mark or is itself a water hole.
2. 0x41f3b0 writes `rtsm = (old & 0xff01) | 0x10 | 1`.
3. It refreshes the displayed patterns (0x41f331) and recomputes `oibm` at the cell's terrain
   point and its ring (0x41d606).

The bonus 0x41f666 counts the water holes (`rtsm` bit 0 set and `& 0x30 == 0x10`, test
0x41f5d4) on the point's cell and its 6 neighbours, and returns `10 x count` (point → cell
by 0x423e97, [I]).

- With one hole, the water nibble becomes `(base + 10) & 15`, which is enough for a well
  wherever base ≥ 0 and base + 10 ≤ 15.
- With two or more holes in that 7-cell patch the sum wraps (for example base 6 + 20 = 26 →
  10).
- Observed with the probe on snow (water 0 → 10 at two points, a well placed, built and
  producing beside the hole): `well_on_snow_probe.md` [O].

Road cells are `rtsm` bit 0 with `& 0x30 == 0` (0x41f5b2, already in `NEEDS.md`). Type 0x20
(set by the road builder's neighbour clear 0x41f490 → 0x41f55a) is [U].

M p.33 and p.43 (14.2.2.2) describe digging for water as working "in the same way as building
a road", for when no damp ground is near. M p.56 (16.3.5): a well needs "access to water".

## 3. Wells

**Placement [V].** For a house type with `State` bit 0x10 (the well, `fountain_tent`,
`State 16 4`):

- the can-build test 0x436880 (0x4368f3..0x436915) needs `0x41c4df(cell, 4) >= 10`;
- the building-site preview does the same check (0x433afc..0x433b18).

The test is: the maximum water nibble over hex rings 1-3 round the anchor cell is at least 10.

**Production [V 0x419826..0x4198f1].** Every 360 ticks (30 s), when the tick counter
`% 0x168 == 0`, for every built house (not under construction: 0x419769 tests house byte 0
bit 4), if the type has State bit 0x10:

1. `0x41c4df(house x +0xc, y +0xe, 4) >= 10`, re-checked every time. If the ground dries
   (a water hole is gone), production stops.
2. `!is_full(Water)`. is_full is 0x419b44, stock ≥ capacity, with capacity 5 from
   `Stock 1 8 5 1 0 0`.
3. Deposit 1 whole Water: 0x419961(8, 1) → row 0x41a2d9 → 0x41a1b9 adds 10 tenths.

There is no worker and no worker test. The well is also excluded from the idle counter
(§7). Rate: 1 Water per 30 s, at most 5 waiting. [D] `fountain_tent` has no `Workers` line
(survey/job-data.md, "NoW (absent)").

**Who uses Water [D houses].** Only two houses have a Water row:

| House | Water row | Production |
|---|---|---|
| bakery (`baker_house`) | `Stock 0 8 10` | flour + water → food |
| brewery (`brewery_house`) | `Stock 0 8 10` | grain + water → beer |

The well's own row is the output. Settlers do not consume Water: good 8 is not in the needs
research (needs/*), and the goods→mode table entry has no consumer [I]. Carriers move it like
any good.

## 4. Growth sweep [V 0x41b23a → 0x42397b → 0x423993]

The world tick calls 0x42397b every tick. It runs 0x423993 on every 2nd call. Each run:

1. `N = (cellW * cellH) / 2000` (integer division; 0 on very small maps, which then never
   grow).
2. Draw r1, r2 and r3 from the world RNG (0x41be55 → 0x48d600, a Lehmer x16807 generator).
3. From the saved cursor (x, y), visit N cells in row-major order, wrapping at the map end.
   For each cell with a landscape element E (0x41e31f):
   - **Growth.** G = the first `AddNextLandscape` entry of E with event 1 and p > 0 (0x405345;
     entries with p = 0 are skipped). If G exists:
     - p = 1: apply it now;
     - p ≥ 2: apply it only when `(x + r1) % p == 0`;
     - E does **not** reproduce on this visit, whether or not it grew.
   - **Reproduction**, only when E has no such G:
     - needs E `Reproduce` (+0x48 bit 1), c = `ReproduceData` third value (+0x4b) ≠ 0, and
       `(x + r1) % c == 0`;
     - S = `seed[r2 % n]` from E's group's Seedling list (group record 0x405385, list
       +0x28, count +0x24; skip if n = 0);
     - R = `a + (x + r3) % (b - a)` (R = a when a = b), with a = +0x49 and b = +0x4a;
     - walk the hex ring at distance R, starting at the corner reached by R steps in
       direction 4, then each of the 6 sides with R steps (stepping before each test);
     - on the first cell C that passes all of the following, place S (0x41e190) and stop:
       1. not a road (0x41f5b2);
       2. not blocked (0x41dbe3: bit 2 of the cell-flag layer `[0x4bd044]` clear);
       3. runtime u16 layer `[0x4bd034]` at C is 0xffff [I: no house or object there];
       4. water nibble at C in [S.WaterNecessity, S.WaterLimit];
       5. nutrition nibble in [S.NutritionalNecessity, S.NutritionalLimit].
4. Save the cursor.

The test is against the **seedling's** ranges, not the parent's. Missing keys default to 0,
because records are zeroed (0x404307), so a missing Limit allows only value 0.

**Applying an event [V 0x41e34f].**

- Find E's entry for the event (0x405310). An entry is 6 bytes: event, p, u16 next (0xffff =
  `remove` or an unknown name), u16 = 1 (resolved, 0x404ab1).
- Remove E (0x41e25a), then place `next` (0x41e190).
- Placing removes any element on the cell and refuses only when `[0x4bd034]` at the cell is
  not 0xffff.
- There is no footprint or ground test. **Growth never fails.**

**Timing.** The whole map takes 2000 runs = 4000 ticks = 333 s (5.6 min) per visit. A step
with chance p needs p visits on average (geometric). The first visit comes 0-333 s after the
element appears.

**Growth chains by group [D landscapedefs].** Summary; p in brackets.

| Group | Chain and chances | Reproducing stages and `ReproduceData a b c` |
|---|---|---|
| grain | `01a` → `01b` (1) → `01c` (1) → `01d` (1, ripe, Mode 22). Both `01a` and `01b` are seedlings. | none |
| bushes | berries: `berry xx 01` (Seedling) → `02` (8) → `03` (5, ripe, Mode 35). Picking (event 2) sends `03` back to `01`. Ornamental `bush 06 small` → `medium` (2) → full (2). | ripe berries and plain bushes, (2 5 3), (2 6 3), (2 6 4) |
| fruits | `fruit tree small` (Seedling) → `medium` (2-3) → `empty` (2) → `bloom` (3) → full tree (3). Picking (event 2) sends a full tree back to `empty`. | full fruit trees only, (3 8 5), (3 8 7), (3 8 8); see the note below |
| pine, pine snow | `smallest` (Seedling) → `small` (3) → full (3) | full pines, (4 6 4) |
| birch, birch snow | `small` (Seedling) → `medium` (3) → full (2) | full birches, (2 8 9) |
| meadow, meadow_forest, meadow_snow, meadow maya | grass seedlings, mostly no growth step | almost all, (1 4 5..8), (1 4 2) for maya |
| fern, reeds, waterlily | `small` → `medium` (3, 1 for reed flowers) → full | (2 6 7..9), (2 7 6..8), (2 6 3..8) |
| trees, maya | big trees with `Reproduce` but the groups have no seedlings (maya `*_grow_up` steps exist) | effectively none |
| mushroom | no growth; `Reproduce` without `ReproduceData` | none (c = 0) |
| ruin | `ruin_03` → `02` → `01` → `00` → remove, each (3) | none |

Note on fruits: `fruit tree empty` and `bloom` have an event-1 entry, so they grow instead of
reproducing. Only full fruit trees (no event-1 entry) seed new `fruit tree small` round
themselves, at (3 8 5..8). The same rule makes picked berry bushes (`01`, `02`) stop spreading
until ripe again.

Rocks, ore, gold and mud stones have no event-1 or Reproduce entries [D], so they never
regrow (M 11.15). Manual p.30 (11.14.2) says trees, grasses, reeds and other plants all grow
and reproduce. Manual p.19 says berries "gradually grow back".

**Berry regrowth worked through.**

1. Picking (event 2, 0x45af36) turns `berry 01a 03` into `01`.
2. The step to `02` has p = 8: 8 visits on average, 44 min.
3. The step to `03` has p = 5: 28 min.
4. Total about 13 visits, 72 min. Unchanged from the spec.

## 5. Animation events that change the landscape

A creature's animation `Event frame code` fires its action when that frame plays. Codes
120-140 go through table 0x414317 → 0x45ae9e(action) [V 0x4141c1..0x414297].

Most work codes fire **only on the last replay**: they test `creature+0x32 == 1`, and +0x32 is
the remaining-replays counter set from the animation's `Replays` (default 1) at 0x41406f and
decremented per pass at 0x413e52.

| Code (animation) | Action → handler | Effect |
|---|---|---|
| 120 (PickUp, PickupBerries) | 0 → 0x45af1c | carry the cell's good; apply event 2 |
| 123 (BuildStreet) | 3 → 0x43664b | road on the cell and ring 1 |
| 124 (BuildFence) | 4 → 0x4366d1 | place `fencepale1` |
| **125 (BuildRiver)** | **5 → 0x43669b** | **water hole (§2)** |
| **128 (ThrowOut)** | **9 → 0x45b360** | **sow** |
| **131 (PlantTree)** | **12 → 0x45b599** | **plant** |
| 137 (PickupApples) | 18 → 0x45af10 | carry 1 Food; apply event 2 |
| **138 (ScoutLumber)** | **19 → 0x45b5da** | **burn a tree** |
| 139 (Pickupherbs) | 20 → 0x45af16 | carry 1 herbs; apply event 2 |

Frames [D z_animation_descriptions]; Speed 12 for all:

| Animation | Frames | Replays | Event at frame |
|---|---|---|---|
| ThrowOut | 26 | 5 | 24 (last pass) |
| PlantTree | 97 | 1 | 96 |
| BuildRiver | 23 | 5 | 13 (sound `DigHole` at 6) |
| ScoutLumber | 34 | 2 | 15 |

## 6. Planting, sowing, clearing

### 6.1 Farmer sows [V]

The farmer's work search (job switch in 0x4534e0, MasterJob 15/58 → 0x453c05):

1. Try search kind 6: the nearest cell with ripe grain (Mode 22) and no creature on it
   (0x455fd3).
2. Only if that fails (0x453c2e), try kind 7.

Kind 7 picks a random `grain` Seedling once, at search start (0x454005 → 0x454f42: group
lookup `"grain"`, `list[rand % count]`). It then takes the nearest cell that passes 0x455ff4:

1. the cell is free (0x41dbe3), or holds an element whose `FlagSet` includes 2 (+0x29 bit 1,
   grass and the like);
2. not a road;
3. water nibble in the seedling's [WaterNecessity, WaterLimit] (grain 5..8);
4. no creature on the cell (0x41ca23);
5. nutrition nibble in [NutritionalNecessity, NutritionalLimit] (grain 2..6).

Radius: `JobWalkRange / 1` (search table 0x4b5730, kind 7: divisor 1), so 30 for the farmer,
from the work-area centre. The divisor bytes in the table are 1 for kinds 0-8, 10-14 and
17-19, 3 for kinds 9, 16 and 20-22, and 6 for kind 15. The second byte goes to the searcher
(0x454224) and its meaning is [U].

At ThrowOut's last-pass frame 24 (action 9, 0x45b360):

1. It draws a **new** random grain seedling.
2. If the cell is not blocked (0x41dbe3 only), it places the seedling (0x41e190) and grants
   experience (0x45b6f8).

Ground suitability comes only from the `oibm` nibbles; there is no terrain-type test. Ordinary
meadow (6-7/4) and `field` (6/4) qualify. M p.55 (16.3.2): sow "in the fertile soil (green,
grass-coloured ground)".

### 6.2 Harvest and the rest of the grain chain

`grain 01d` (Mode 22) event 4 → `good_grain_01` (spec §3.1, unchanged).

### 6.3 Planting fruit trees (handler [V], trigger [U])

Search kind 10 (handler 0x456118, divisor 1) picks a random Seedling of group `"fruits"` at
search start (0x45400c → 0x454f77; the 4 `fruit tree small 01a..d` share W 6..8, N 4..7). It
tests the cell like the sow test, without the road and creature checks.

At PlantTree frame 96 (action 12, 0x45b599):

1. It draws a new random `fruits` seedling.
2. It re-tests the cell with 0x456118 and places the seedling if the test passes.
3. It then always calls 0x41433f(1000, 0) on the planter [I: return to idle].
4. There is **no** experience call.

Only `berrycollector_trainee/master` (MasterJob 52/9) list PlantTree, as animation slot 2003
[D z_creature_descriptions]. But:

- the fruit collector's branch of the work search (0x4538fa) uses only kind 0, ripe berries
  or a Mode 10 tree with an event-2 entry (0x455e68), and returns failure when nothing is
  found;
- the right-click work test 0x45327b offers only 2000 (berries) and 2002 (apples) for job
  52/9;
- none of the 19 direct callers of 0x453f8a passes kind 10;
- the only `push 0x7d3` (0x4580d2) is the contractor's BuildRiver.

So the planting trigger is not found. Do not implement automatic planting until it is.
Natural spreading of full fruit trees (§4) does happen.

### 6.4 Contractor: roads, water holes, fences [V]

Construction orders sit in the order list `[0x4bd06c]` (query 0x42f958 → type per cell,
removal 0x42f976). The contractor's task (0x457fca..0x4580f6) plays:

| Order type | Animation | Done when |
|---|---|---|
| 1 road | 2002 (BuildStreet) | a road exists (0x41f5b2) |
| 2 fence | 2004 (BuildFence) | a fence exists (0x41ea96); needs him carrying good 1, wood |
| 3 water hole | 2003 (BuildRiver) | a water hole exists (0x41f5d4) |

Only `constructionworker_*` (MasterJob 55/11) have BuildRiver [D].

### 6.5 Scout clears trees [V]

Search kind 15 (0x4566ba: a Mode 10 element on the cell; divisor 6, so radius 100/6 = 16),
called from 0x459e3b. At ScoutLumber frame 15 (last of 2 passes; action 19, 0x45b5da):

1. If the cell still holds a Mode 10 element, remove it (0x41e25a).
2. Place `fire_tree` (0x41e190).

`fire_tree` (group `smoke`, `FlagSet 4 8 16`) is started on the one-shot landscape animator
when placed (0x41e203: FlagSet 8 → 0x42c585) and has only `4 "remove"`. So it burns once and
disappears [I: the animator applies event 4 at the end, 0x42c567/0x42c5ba/0x42c6d4]. No wood
results (M 11.10.5.5.2).

There is **no forester**. The only placements of trees are reproduction (§4) and the
untriggered PlantTree handler [V for the callers found].

## 7. The 30 s and 60 s house gates [V 0x419826..0x41995e]

0x419755 runs for every house every tick. It is called by 0x41b771. Under-construction houses
go to their own path and return.

**Every 360 ticks (30 s):**

- **Idle counter `house+0x6e`.**
  - It is reset to 0 when any of these holds:
    - the house has a worker (0x4187ea scans the 12 occupant slots at +0x1c for flag 8);
    - the type is a store (State 8, 0x419dff), a barracks (State 64, 0x419e3d), a school
      (State 32, 0x419e1a), a well (16) or a residence (State 1).
  - Otherwise it is incremented. On reaching exactly 40 (20 min) it raises notification
    0x16 once (0x45d0e8(player, 0x16, house id, 3000)).
  - It keeps counting past 40 without firing again, until a worker arrives.
  - No other code reads house+0x6e. The other `+0x6e` reads (0x40411f.., 0x453495, 0x45b56a)
    are on house **type** records, through 0x4186e5.
  - Its only effect is the "no worker" notification.
- **Well**: production (§3), checked after the idle counter.
- **Stores**: every demand counter `store+0x3c+good` (27) drops by 1 (spec §3.3).

**Every 720 ticks (60 s), non-stores only:**

- The three bytes `house+0x6a..+0x6c` drop by 1 toward 0.
- When byte 2 reaches 0 on a built house, house flag bit 1 at +0x64 is cleared.
- 0x41a551(i) sets byte i to 40 (40 min) and, for i = 2, sets that flag. It is called from the
  creature task at 0x458c29.
- The GUI 0x44d3fe.. tests the three bytes.
- Not part of this topic. Meaning [U]. Lead: 0x458c29, probably a culture/religion
  motivation effect.

## 8. Implementation rules

1. **Ground layer.** At mission start, compute per terrain point:
   - `water = ((sumA_own + sumA_ring/6) / 4 + 10 * holes) & 15`, where A is the pattern
     MaxWater over the two triangles;
   - `nutrition = (sumN_own + sumN_ring/6) / 4`, where N is MaxNutritional.

   Here `holes` counts `rtsm` water-hole cells on the point's cell and its 6 neighbours.
   Recompute a point and its ring-1 whenever a road or water-hole mark changes. Read a cell's
   value with the half-point interpolation of §2. Keep the 8-bit wrap if exact parity
   matters; it only shows with 2 or more adjacent holes.
2. **Well placement.** Allowed when the max water over rings 1..3 round the anchor cell is
   ≥ 10. Show that same test in the build preview.
3. **Well production.** Every 360 ticks (`tick % 360 == 0`), for each finished well: if the
   ring max is still ≥ 10 and water stock < 5, add 1 Water. No worker.
4. **Water consumers.** Only the bakery and brewery inputs. No settler need.
5. **Growth sweep.** Every 2nd tick, visit `cellW * cellH / 2000` cells from a persistent
   cursor:
   - draw 3 randoms per run;
   - apply the event-1 entry with chance `(x + r1) % p == 0` (p = 1: always);
   - otherwise reproduce per §4.

   Growth replaces the element unconditionally.
6. **Reproduction targets.** The ring at one random radius; first cell that is not a road,
   not blocked, has no house or object, and fits the seedling's water and nutrition ranges.
   Skip elements with c = 0 or no group seedlings (mushrooms, group `trees`).
7. **Farmer.** Search ripe grain (Mode 22) first, else a sow cell within JobWalkRange (30)
   per §6.1, with a random `grain` seedling. At ThrowOut's 5th pass, frame 24: place a fresh
   random grain seedling if the cell is not blocked; +experience.
8. **Contractor water holes.** An order type like roads. The cell must have no mark and no
   road neighbours. Once dug, it is a permanent `rtsm` mark 0x11, plus the recompute.
9. **Scout.** A Mode 10 tree within JobWalkRange/6 → ScoutLumber ×2 → replace with
   `fire_tree` (one-shot, then removed). No wood.
10. **Planting.** Implement the PlantTree effect (random `fruits` seedling, cell re-test, no
    experience) behind a flag, but do not schedule it automatically until a trigger is
    found.
11. **Idle notification.** Count only workplaces with no worker; fire once at 40 × 30 s.

## 9. Open questions with leads

| Question | Lead |
|---|---|
| What starts PlantTree (search kind 10, animation slot 2003) for the fruit collector, if anything | Indirect calls into 0x453f8a's jump-table entry 0x45400c; task-step tables near 0x4559e5 / 0x455ae6 (`'morn'` tasks); the berry collector house's own logic (State 2 house loop 0x419755); possibly dead code |
| Point → cell conversion in the hole bonus | 0x423e97 |
| `rtsm` type 0x20 | 0x41f490 (road placement clears adjacent 0x20 marks via 0x41f55a); 0x41f5f8 needs all 6 triangles to have pattern flag +0x70 & 0x10 |
| Meaning of layer `[0x4bd034]` (map +0x70, not saved) that blocks placement | Writers of `[0x4bd034]`; 0x41d103 |
| The second byte of search table 0x4b5730 | Searcher 0x42656b (`[0x4bcb80]`), argument from 0x454224 |
| House timers +0x6a..+0x6c and flag +0x64 bit 1 | 0x41a551 ← 0x458c29; GUI 0x44d3fe |
| Whether `fire_tree` is removed by the animator at the end of its animation | 0x42c4e7 / 0x42c585 / 0x42c646 and its 0x41e34f calls |
| Whether anything else spawns mushrooms (map scripts, editor groups) | Mission commands; `patternrandomeditgroups` |
| Which init path calls 0x4363ba versus 0x436605 | Callers of the two functions containing them |
