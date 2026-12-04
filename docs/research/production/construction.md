# Construction: build menu, placement, sites, builders, completion, demolition, roads, repair

A static read of Cultures.exe (GOG build; linear capstone disassembly of `.text` and a PE reader
for `.data`, scratch analysis, not kept), the decrypted `houses.cif`, `landscapedefs.cif`,
`patterndefs_normal.cif`, `tribes.cif`, `creatures.cif` and `z_animation_descriptions.cif`, and
the manual. The original game was not run. Addresses are virtual addresses in Cultures.exe.

Tags: **[V]** code read at an address, **[D]** game data, **[M]** manual, **[I]** inferred,
**[U]** unknown. No value in this file is guessed, so there is no **[A]** and no new
`docs/TO_MEASURE.md` row. Times are given in sim ticks. Seconds assume 12 ticks per second,
the rate the other research notes use (`spec_production.md` §1 leaves the exact tick length open).

Task codes: the task interpreter 0x456883 jumps through table 0x459f68 with index `code - 1`.
The debug name table at 0x4b4000 (0x65-byte records) is indexed by `code` itself. A dump that puts
both tables on the same row is off by one. The codes used here are:

| Code | Name | Handler |
|---|---|---|
| 3 | Work | 0x456950 |
| 7 | Construct_On_Position | 0x457f94 |
| 8 | Repair_house | 0x4581ce |
| 9 | Work_GetResource | 0x4573d7 |
| 10 | Work_GetResourceForPosition | 0x4583b8 |
| 18 | Work_Produce | 0x456fb5 |
| 19 | Drop_Good | 0x4584d3 |
| 33 | Goto_Workhouse | 0x457571 |

---

## 1. Player commands involved [V]

All of these go through the command executor 0x42cdcb (switch at 0x42ceb2, table 0x42d8b6). The
human UI and the computer player both end in the same calls.

| Cmd | Executor | Arguments | Effect |
|---|---|---|---|
| 49 (0x31) | 0x42ceea | player, cell, house type, `finished` flag (+0x10), optional creature (+0x14) | Refused if the player's state is 3 or 4. Calls **0x41828f(player, type, cell, finished)**. If a creature id is given, that creature then gets the new house as his workplace (0x41334c). |
| 46 (0x2e) | 0x42cf64 | house | **Demolish**: 0x41833a(house, 1), §8 |
| 47 (0x2f) | 0x42d60e | player, start cell, end cell, kind 1/2/3 | Plan a road / fence / water-hole line, §9 |
| 48 (0x30) | 0x42d6e6 | player, cell | Remove that player's planned order on the cell (0x42f976) |
| 30 (0x1e) | 0x415c1f | creature, house | "Go into building": a builder sent to a site becomes its worker; sent to a damaged finished house, he repairs it (§10) |

Commands 33..46 first check that the house slot is in use, that its serial matches, and that its
owner is a valid, active player (0x42ce41..0x42cea0). They do **not** check that the issuer owns the
house. The UI offers house buttons only for the player's own houses [I].

The build click (UI mode 4, 0x432d40 → 0x42c7cc) sends command 49 only if the clicked cell passes
the lattice test 0x42291c (§3.1). The `finished` flag is always 0 from the UI. Mission scripts and
the editor use the finished path [I].

---

## 2. Build menu: which houses can be placed

### 2.1 The list [V]

The build window (0x444b79..) walks a fixed list at 0x4b3ec0. It has 37 entries of (house name,
tree indent): every Viking house of `AllowedHouses` except `merchant_house` and `tailor_house`,
grouped as a tree (dwellings, food, wood, clay/stone/metal, stores, school, barracks). An entry
is shown only if all of these hold:

1. **0x42a48f(player, house)**: the tribe's `AllowedHouses` byte is set **and** the player's
   forbidden byte `P+0x68+house` is clear. `ForbidHouse` sets that byte (0x428789).
2. **0x42a4bc(player, house)**: the player's **unlocked** byte `P+4+house` is set.
3. The house type has **State bit 4** (type +0x48 & 4). Every buildable house in `houses.cif` has
   `State … 4` [D].

The contractor's own "Construct a building" menu (manual 14.4.9.1) shows "all the buildings that
can currently be built", the same set [M p.56]. A second list reader, 0x4392c2 / 0x43930d, uses
the same two predicates for list entries of kind 1 (house) [V].

### 2.2 Unlocking [V]

`P` is the per-player record 0x41c0b5(player).

- **At player init**, 0x41be7d..0x41be93 copies the tribe's `StartHouses` bytes (tribe record
  +0x64) into `P+4`.
- **By job.** 0x42a4e3(player, job) is called whenever a creature is created with a job (creature
  constructor 0x4114fd, at 0x4115c2) and whenever a creature's job is set by Change Trade
  (0x4128f2, at 0x4128ff). The AI uses the same call. For every `JobsAllowsHouse job house` row with
  that job, it unlocks the house (0x42a53d).
- **Chained.** Each unlock re-runs 0x42a56d. Every `HouseNeedsHouses H n h1..hn` row whose needed
  houses are all unlocked also unlocks H, recursively.
- **Mission script.** `AllowHouse p name` (handler at 0x42854e) unlocks directly (0x42a53d).
  `ForbidHouse` hides the house regardless of the unlock.

Viking data [D, `tribes.cif` TribeId 0]:
- `StartHouses` are fisher, hunter, clay-worker, residence, woodworker, farmer, supply tent, school
  and barracks.
- 26 `JobsAllowsHouse` rows, keyed by **master** job ids. For example, hunter master 12 unlocks the
  shoemaker and the shepherd, carrier master 17 unlocks the warehouse, and job 10 unlocks the temple.
- 2 `HouseNeedsHouses` rows: `home_house` needs residence_tent + potter_house; `home_big_house`
  needs home_house + cabinetmaker_house.

This matches the manual: a workplace becomes buildable once its trade's master certificate exists
[M p.23, 11.10.3.1.4 / 11.10.4.1].

---

## 3. Placement validity

### 3.1 Who checks what [V]

| Check | Engine 0x41828f (cmd 49, AI rebuild) | Can-build test 0x436880 (AI site search; UI grid mode 16, 0x434583) | UI build preview 0x433a64 (mode 4) |
|---|---|---|---|
| Anchor on the terrain-point lattice (0x42291c) | no | yes | yes (other cells copy the marker of their lattice point); the mode-4 click also tests it |
| Fog: the anchor point is explored by the player (0x41cbf6 bit `1 << player`) | no | only with its 4th argument set; all three callers pass 0 | yes, through 0x4367c6, when the byte `[0x4bd834]+0x6c` is set ([I] the fog option) |
| Well (type State bit 0x10): max ground water over rings 1-3 ≥ 10 (0x41c4df(cell, 4)) | no | yes | yes |
| ExtendedArea test 0x41fc91 | yes | yes | yes |
| BaseArea + slope test 0x41fb9a | yes | yes | yes |
| An own creature within 40 cells (0x436abd(player, cell, 40)) | no | no | yes |

The 40-cell rule matches the manual, which says an order to build is heard only when one of your
Vikings is nearby [M p.42, 14.2.2]. The preview paints the cells; whether the mode-4 click itself
reads the painted marker before sending command 49 was not found. The click path read (0x432d40 →
0x42c7cc) tests only the lattice, so as read, nothing stops a click on a dark cell that passes the
area tests (§13). 0x436abd walks the player's spatial bucket lists
(`[0x4bcb6c]`, entries in `[0x4bcb50]`) for an entry with byte +1 == 0 within hex distance 40.
Byte +1 == 0 marks a creature entry [I] (animal_trades.md §3.1 reads the same lists that way).

**The original computer player skips the vicinity rule and the fog rule** (0x461228 → 0x436880
with flag 0).

### 3.2 The lattice [V]

0x42289b(x, y) gives the remainders of a cell against the height-point grid. The anchor is valid
when y is even and x is even on rows with y % 4 == 0, odd on rows with y % 4 == 2. So one cell in
four can hold a house anchor.

### 3.3 Footprints [V code, D data]

A house's footprint comes from its `TempLandscape` element in `landscapedefs.cif` (house type +0x6e
→ landscape record +0x5c `BaseArea`, +0x60 `ExtendedArea`; the parser at 0x404355..0x40441e stores
them in that order, and the name strings sit at 0x4ace94 / 0x4acea0). Each area is a list of rows
(dx, dy, length) relative to the anchor; odd rows are shifted one cell (0x42405c).

The per-cell flag byte (layer `[0x4bd044]`, read by 0x41cce2):

| Bit | Set by | Meaning |
|---|---|---|
| 0x01 | an object's **BaseArea** when placed: the house stamp (0x41e465), and landscape placement (0x41e1f1, also 0x41da89) when the element's flag byte +0x29 lacks 0x20; cleared on removal (0x41e29e) | blocked |
| 0x02 | 0x41db0b: all 6 triangles round the cell have pattern flag 8 | buildable ground |
| 0x04 | any object's **ExtendedArea** (0x41f8c8 from 0x41e1fe / 0x41e472) | object margin |
| 0x08 | instead of 0x01, a landscape BaseArea whose element has +0x29 & 0x20 (0x41e1e3 → 0x41f8e4); nothing clears it on removal | [U] |
| 0x10, 0x20..0x80 | 0x41dc4f / 0x41dc82 | walk connectivity, not used here |

**Pattern flag 8** is `GroundFlagSet` (parser 0x4064d8, fourcc `gfst`, ORed into pattern +0x70)
[V]. In `patterndefs_normal.cif` [D], every land pattern carries `4 8 16`: meadow, field, hill,
desert, sand beach, clay, stone mountain, snow, swamp and canyon. Water and underwater
(`unterwasser`), `sand trans`, lava, cliffs (`klippe`), border, fog and transparent do not carry it.
Road and river patterns have no flags.

**The tests:**
- **ExtendedArea** (0x41fc91): every cell must have bit 0x02 and must not have bit 0x01. It may
  overlap other objects' extended areas.
- **BaseArea** (0x41fb9a): every cell must have neither bit 0x01 nor bit 0x04, and its height
  (0x41ce00) must lie in [h0 − d, h0 + d], clamped to 0..255. h0 is the anchor's height and d is
  `BuildGroundDeltaHeight` (type +0x6c, 20 for every house [D]).

The +0x29 & 0x20 bit is `FlagSet 32` [I: by analogy with `FlagSet 8` ↔ +0x29 & 8 at 0x41e203].
No element of the installed `landscapedefs.cif` that has a BaseArea lists FlagSet 32 [D], so in
practice every landscape BaseArea sets 0x01.

**Consequences:**
- Grown trees, rocks, fences, house ruins (`ruin_<house>`), statues and other houses block, because
  they have a BaseArea and an ExtendedArea [D].
- Grass, bushes, small trees, mushrooms, goods piles and the crumbling `ruin_01..03` have no areas
  and do not block. They are removed by the first build step (§5.4).

### 3.4 Not checked [V by the call lists above]

There is no territory, no minimum distance to other houses (beyond the area flags), no road
requirement, and no limit on the number of sites per player in the engine. The order list caps
sites at 50 per player (§9.1), but the site is created even when that entry fails (§4).

---

## 4. Placing a site (0x41828f → 0x4183db) [V]

1. Run the two area tests (§3.3). Allocate a house slot (0x424e2e). On failure return 0xffff.
2. 0x4183db fills the 0x78-byte record:
   - byte +0 = 1 (in use), +1 owner, +2 type, +4 random remap, +6 id, +8 serial, +0xc anchor;
   - occupant slots +0x1c..+0x4b are cleared; +0x52 HP = 0 (from the memset).
3. Stamp 0x41e41d:
   - BaseArea → bit 0x01, ExtendedArea → bit 0x04;
   - **the owner's planned road, fence and water orders on BaseArea cells are deleted** (0x41fdcd
     → 0x42f9d6, which skips type 4);
   - the landscape object on the anchor is removed;
   - the house id goes into the anchor, AdditionalBasePoint and entry cells (buildings.md §1).
4. A **type-4 order** (house site) is added at the entry cell (0x42f793). It fails silently when
   the cell already has an order or the player has 50 sites; the result is ignored.
5. With `finished` = 0, 0x41927d runs:
   - if the type's `BuildTime` is 0 (the three headquarters and `indians_war_tent`, `indians_tower`,
    `indians_temple` [D]), complete at once (0x4192bd);
   - otherwise set flag 4 (under construction) and zero +0x54 (steps done), +0x56 (step budget)
     and +0x58 (goods used);
   - 0x41964e fills the material counters (§5.1).
6. With `finished` = 1: the first-step terrain work (§5.4) runs at once, HP = max, and the house
   completes (0x4192bd).
7. If the AI module exists, it is told (0x45def0).

---

## 5. The site and its progress

### 5.1 Materials [V code, D data]

The material table at 0x4aa628 has 12 bytes per `ConstructionSet`: a word count, then the goods in
order (combat/data.md §3.2).

| Set | Goods in order | n |
|---|---|---|
| 0 | wood, wood, wood, pelt | 4 |
| 1 | wood ×3, grain, clay | 5 |
| 2 | wood ×3, stone ×2, grain | 6 |
| 3 | wood ×3, stone ×4 (unused) | 7 |
| 4 | wood ×3, stone ×7 | 10 |
| 5 | stone ×4 | 4 |

The site keeps three 5-byte arrays over five material slots. The slot order is wood (good 1),
stone (0), clay (3), pelt (4), grain (6) (0x419568 / 0x41959a):

| Offset | Meaning |
|---|---|
| +0x64 | needed: the count of that good in the set (0x41964e) |
| +0x5a | delivered and lying at the site |
| +0x5f | used (built in) |

These bytes overlay fields that only matter for finished houses (+0x64 damage overlay, +0x68
store record). Completion clears +0x54..+0x77.

- **Deliver** (0x41959a): accepted only while delivered + used < needed; then delivered += 1.
  Every deposit into a site goes through 0x454421. A house with flag 4 takes **one unit per
  deposit**, whatever the carried count.
- **Next good** (0x4194e7): the set's goods are used **strictly in set order**. The next one is
  `set.goods[+0x58]`; when +0x58 == n, nothing is left.
- **Can work** (0x4195ec): true when nothing is left, or when the next good has delivered > 0.
- **Use** (0x41960f): delivered −1, used +1, +0x58 += 1, and **step budget +0x56 += BT / n**
  (0x404201).

### 5.2 Build time [V]

`BuildTime` (type +0xb8) is rounded up to a multiple of n when `houses.cif` is loaded
(0x404040..0x404073). It is the **number of build steps**, and every good is worth BT / n steps.

| Houses [D] | BT → rounded | n | Steps per good |
|---|---|---|---|
| tents (set 0) | 30 → 32 | 4 | 8 |
| set-1 houses with BT 32/33 (shepherd, toolsmith, smelter, warehouse, goldsmith, merchant) | → 35 | 5 | 7 |
| other set-1 houses (tower, mines, miller, potter, berry collector, herbalist, webmill) | 28/30 → 30 | 5 | 6 |
| set-2 houses (homes, workshops, school) | 30 | 6 | 5 |
| barracks, temple (set 4) | 30 | 10 | 3 |

### 5.3 The step clock [V]

- The house update 0x419755 runs for every house each time `tick % 12 == 0` (0x41b1cf..0x41b1df
  → 0x41b771). That is **once per 12 ticks** (1 s).
- For a house with flag 4: if the set is empty (n == 0), take a step every update. Otherwise, if
  the budget +0x56 > 0, decrement it and take a step.
- The step does not depend on builders being present. Builders only feed the budget.

**Step 0x4193ee:**
1. On the first step (+0x54 == 0), do the terrain work (§5.4).
2. +0x54 += 1; HP += maxHP / BT (integer; maxHP = 100·n, 0x41a569 clamps to max).
3. When +0x54 == BT: complete (0x4192bd). On success:
   - message 0x15 (house finished) to the owner for 3000 (0x45d0e8);
   - the `Jingle_HouseBuilt` sound if the owner is the local player;
   - add HP twice more, so every house ends at full HP (checked for all 67 types with a BuildTime
     [D]; the three headquarters and three `indians_*` houses have none).

**Drawing [V].** While flag 4 is set, the draw (0x418af2..0x418d1d) shows each `BuildLayer`
entry (type +0xba count, 8-byte entries at +0xbc: two frame words, then **from-step** and
**to-step**). A layer is hidden while steps < from, revealed in proportion to
(steps − from) / (to − from) up to 100 %, then drawn whole. `BuildShadowLayer` (+0xdc frame,
+0xe0 from, +0xe2 to) works the same way. Example [D]: `residence_tent` has layers over steps 0-13,
9-30 and 13-25 of its 32.

### 5.4 First-step terrain work (0x41e56d) [V]

- **ExtendedArea**: every height point inside it is set to the anchor's height (0x41fe65 →
  0x41cda2). The site is flattened.
- **BaseArea**: every landscape object on its cells that is not this house is removed (0x41fd2b →
  0x41e25a).
- 0x4404f1(6, anchor) is called. It is a view or effect call [U].

### 5.5 Unfinished sites [V]

- **No decay.** The flag-4 branch of the house update only spends the budget. A site with no
  builders and no budget stays as it is for ever.
- **HP.** HP starts at 0 and grows only with steps. The damage path 0x41a569 destroys a house when
  HP + delta ≤ 0, so a site with no steps done dies at the first hit [I: combat targeting of sites
  was not traced]. The damage overlay is skipped for sites (0x41a5d1 tests flag 8).
- **No other function.** Under-construction houses skip workers, storage, shooting (byte +0x74 is
  set only for finished houses) and the 30 s and 60 s gates.
- **Stock commands.** `AddHouseStock` on a site is ignored according to spec_production.md §6,
  where that case is tagged [I]; it was not re-read here.
- **Carriers do not deliver to sites.** The carrier branch of the input planner (0x45454b..) requires
  a finished workplace (0x45457c), and only builders choose site materials (0x415788) [V]. Only
  builders bring materials to a site.

---

## 6. Builders

### 6.1 Who [V, D]

- Jobs **55 `constructionworker_trainee`** and **11 `constructionworker_master`**. The predicate
  0x435c06 (job 55 or 11) is used everywhere.
- Both have the animations BuildHouse 2001, BuildStreet 2002 (the master's is "Fast"), BuildRiver
  2003 and BuildFence 2004, plus PickUp 1002 and Drop 1003 [D].
- The manual calls them contractors [M 11.10.5.2, p.30].

### 6.2 How a builder gets a site [V]

1. **Automatically.** In the idle decision, a builder **without a workplace** (0x45ad62..) asks
   0x42f870 for the best unreserved order of his player:
   - score = hex distance;
   - for a type-4 site, the score also adds the site's steps done (+0x54), so emptier sites are
     preferred;
   - the lowest score wins, and the search has no radius limit.
   For a site, he is added as occupant with role **0x10 (builder)** (0x4186fe) and the site becomes
   his workplace (0x4167be). **Sites are never reserved**, so any number of idle builders can join
   the same one. Road, fence and water orders are reserved (§9.3).
2. **By the player.**
   - Command 30 into a site makes it his workplace (0x415d63 → 0x419c75 → 0x41334c). Acceptance
     0x419d74..0x419dc5: any builder is accepted by a house under construction with n > 0, or by any
     house whose HP is below max. **There is no cap** beyond the 12 occupant slots.
   - Command 49 can name a builder to assign at once (the contractor's "Construct a building"
     button, M 14.4.9.1).
3. **The original AI** wants 3 builders per site and 2 per damaged house (ai/computer_player.md
   §3.3). These are AI quotas, not engine limits.

### 6.3 Work loop (task 3 Work, builder branch) [V]

| Work state | What happens |
|---|---|
| 0 (0x456b6e) | The workplace must be a site (flag 4); if it is finished, the workplace is dropped (0x4546a8 → 0x41240b). If the next good is already delivered (0x4195ec): state = 1 and push **Goto_Workhouse (33)**, which walks to the site; its success raises the state to 2. Otherwise state = 1 directly. |
| 1 (0x456ab0) | Push **Work_GetResource (9)**, the fetch; its success raises the state to 2. |
| 2 (0x456a94) | Push **Work_Produce (18)**. |
| 3 (0x45886f) | Pop success; the idle decision restarts Work. |

**Fetch** (Work_GetResource state 0 falls through to 0x4534e0; the builder case is at 0x453765):
- **Choice of good** (0x415788): remaining[slot] = needed − delivered − used. Then subtract one for
  every *other* builder on this site (role 0x10) who carries that good or is fetching it (his
  task-9 parameter). Take the **next good in set order** if its remaining count is > 0. Otherwise
  take the first slot with remaining > 0, in slot order (wood, stone, clay, pelt, grain).
- **Nothing remaining**: the builder **leaves the site** (workplace cleared, 0x4537a0) and becomes
  idle. He picks up orders again through §6.2.
- **Source**: the generic good search 0x453da6(good, count 1) through the good → search-kind table
  0x4aa9a8. Which sources it accepts and how far it searches were not traced [U]. The manual names
  warehouses, production sites and goods lying around [M p.30].
- **No source found**: the fetch fails [V], and so does Work. Whether a "cannot find" message is
  posted for builders is [U]; the other jobs post message 0x17 at 0x4536ff.
- **Pickup**: from a house when standing on its entry cell (0x454453, refused if that house is
  itself a site), otherwise from the ground with PickUp 1002. **A builder carries one good per
  trip.**

**Work_Produce** (code 18), builder branch:
- **State 0** (0x45477f): turn to face the site's anchor. The builder works **outside**.
- **State 1** (0x4570f0), when carrying a good: deposit it into the site (0x454421 → 0x41959a).
  When not carrying, the next good must already be delivered, or the task fails.
  - **A refused deposit** (the good is no longer needed) clears the carried good (0x457359 →
    0x45a39a) before Drop_Good is pushed, and Drop_Good does nothing with empty hands. **The
    surplus good vanishes** [V]. The manual says the contractor puts it down or takes it to another
    site [M p.30]; the code read does not do that.
- **State 2** (0x457066): if the next good is delivered (0x454885 → 0x4195ec), play **BuildHouse
  2001** at his own cell and **use the good at once** (0x454a02 → 0x41960f: budget += BT / n).
  Otherwise pop: success if the site is finished, failure if not.
- **State 3 → 4 → pop**: after the animation, 0x45b6f8 runs (experience, per spec_production.md
  §2.5), then pop success.

**Duration [D].** BuildHouse is 21 frames × `Replays 10` at Speed 12 (1 frame per tick) = **210
ticks (17.5 s) per good**. The house spends that good's BT / n steps (3-8 s) during the animation.
So the builders' animations and trips set the pace, not BT:
- one builder needs at least n × 210 ticks plus fetch trips (tent ≥ 840 ticks, barracks ≥ 2100);
- k builders can use k delivered goods in parallel, but only in set order, because each one
  consumes the current next good.

**Coordination [V].** Builders on the same site do coordinate fetches through the subtraction
above. Builders heading for different sites do not. That partly corrects the manual's "contractors
do not arrange things among themselves" (spec_production.md §4).

---

## 7. Completion (0x4192bd) [V]

1. Flag 4 off, flag 8 (finished) on; +0x54..+0x77 zeroed.
2. **Store houses** (State 8) get a stock record (0x45d5c7). If none is free, the house is
   destroyed at once (0x41833a(id, 0)) and completion fails.
3. +0x70 (the production quantity, cmd 36) = −1, meaning unlimited. 0x419bbb clears the store
   counters; flag 0x10 is set.
4. The type-4 order at the entry cell is removed (0x42f976).
5. **Fog reveal** round the anchor with radius `ExplorationRadius` (0x43672a, the same call as the
   mission command `ExploreMap`).
6. **Builders are released.** Every occupant with role 0x10 is unlinked (0x412328(house, 0x10)) and
   given a short animation call (0x455a7a, tag `shsc`). They become idle and pick up the next order
   (§6.2).
7. +0x64 (dword) = 1 [U meaning].

The house is then staffed like any finished house (spec_production.md; AI: computer_player.md
§3.2).

---

## 8. Demolition and destruction (0x41833a(house, 1) → 0x4184f4) [V]

The same path serves command 46 ("Burn house") and destruction by damage (buildings.md §3).
With argument 1:

1. Dust (when the projectile manager exists), unlink from the sector list, clear the cells.
2. If finished and the type has a `Ruin`, place the ruin landscape. Then **refund (0x417c89)** and
   the `BuildingDown` sound.
3. **Refund 0x417c89** drops goods as ground piles near the anchor. The pile placement 0x42511b is
   called with argument 10, a search reach [I]:
   - **site** (flag 4): for each material slot, **delivered + used**. Everything that was brought
     comes back, including the goods already built in;
   - **finished house**: for each slot, **ceil(c / 2)** where c is that good's count in the set.
     So half the cost comes back, rounded up (a tent: 2 wood + 1 pelt; barracks: 2 wood + 4
     stone);
   - **plus its stock**: a store drops every good in piles of up to 5; any other house drops each
     `Stock` row's contents (0x419ae3). This is the manual's "demolish a dwelling to free its food"
     [M p.36, 11.11.8].
4. A finished store frees its stock record. Every occupant is unlinked, the inside list is ejected,
   and the order at the entry cell is removed.

Argument 0 skips step 2: no ruin, no refund, no sound. It is used by the store-record failure in
§7, by the failed-init path of 0x41828f, and by the remove-all loop 0x4183a7 ([I] map teardown).

Ruins: `ruin_03 → ruin_02 → ruin_01 → ruin_00 → remove`, through `AddNextLandscape` (buildings.md
§3).

---

## 9. Roads, fences and water holes

### 9.1 The order list `[0x4bd06c]` [V]

- One 0x96a-byte record per player (players 0..5): five words of counts by type at +0, then 300
  entries of 8 bytes at +0xa: type, a byte (the house type for site orders, 0x42f7ca; 0 for lines),
  x, y, reservation word.
- Types: 1 road, 2 fence, 3 water hole, 4 house site.
- **Caps per player** (0x42fc1f): 100 roads, 100 fences, 50 water holes, 50 sites, and 300 entries
  in all. These are the manual's "the number of markers is limited for technical reasons" [M p.42,
  14.2.2.1].
- **Display**: the type is also written to bits 5-7 of the per-cell UI byte (0x41d703). The marker
  art is the landscape group `signs` (`build_road_playerNN`, `build_fence_playerNN`,
  `build_house_playerNN`, [D]; drawing not traced). Only the `player01` elements and grey ones
  exist, all Mode 91 (research/interface/road_tool.md) [D].

### 9.2 Planning a line (cmd 47 → 0x42f7e6 / 0x42f814 / 0x42f842 → 0x42fa7f) [V]

- start == end: one order on that cell.
- Otherwise a path search 0x425dc3(start, end, 30) through the path finder `[0x4bcb80]` runs, and
  one order is added on every cell of the found path, start and end included. The meaning of 30
  (step limit or budget) is [U].
- A cell that already has an order is skipped, and so is any cell once the type's cap is reached.
- There is no terrain or ownership test beyond what the path search allows.
- Cmd 48 removes the player's order on one cell.

### 9.3 Builders build them [V]

- **Choice.** Idle builders without a workplace consider road, fence and water orders in the same
  nearest-order choice as sites (§6.2).
- **Reservation.** Taking one sets its reservation to **60** (0x42fcf8). Taking a road reserves the
  6 neighbours as well. 0x42fcb5 lowers every reservation by 1 in the same 12-tick block
  (0x41b1f5), so a reservation lasts **60 s**.
- **Construct_On_Position (task 7)**, state 0:
  - for a road or fence, first push **Work_GetResourceForPosition (10)**; the material is chosen at
    0x454c21: **road → 1 stone**, **fence → 1 wood**;
  - for a water hole, no material is needed: walk with the `rvir` look.
- **State 1 at the cell:**
  - road: must carry stone, and the cell must not already be a road;
  - fence: must carry wood, and the cell must not already have a fence;
  - water: the cell must not already be a water hole.
  - On failure: push Drop_Good, and the task fails.
  - On success: remove the order, use the carried good, and play **BuildStreet 2002** / **BuildFence
    2004** / **BuildRiver 2003**.
- **Animation events** (only on the last replay):
  - **Road, code 123 → action 3 (0x45af68)**: road on the cell (0x43664b → 0x41f490 → `rtsm`;
    landscape on the cell is cleared when no house is there, 0x41e6c6, roads_drawing.md §4), its
    order removed. Then
    **every one of the 6 neighbours holding this player's road order has the order removed and is
    paved if not yet a road**. **One stone paves up to 7 cells.**
  - **Water, code 125 → action 5**: water hole (wells_growth_planting.md §2).
  - **Fence, code 124 → action 4**: `fencepale1`.
- **Durations [D]**, 24 frames each:
  - BuildStreet: `Replays 5` = 120 ticks (trainee); BuildStreetFast: `Replays 2` = 48 ticks (master);
  - BuildRiver and BuildFence: not read [U].

### 9.4 Effects of roads

Covered in needs/left_out_mechanics.md Q13 and fork_b.md Q13: 1.5× walking speed, path cost 1, and
half the needs cost per step. Water holes: wells_growth_planting.md §2.

---

## 10. Repair [V]

- **Trigger.** Only the player, or the AI, sends a builder into a **finished house with HP < max**
  (command 30 → 0x415d78 → 0x455253). The house must pass 0x41a648.
- Idle builders never look for damaged houses, because 0x42f870 knows only the order list. This
  matches the manual: contractors "cannot identify this by themselves" [M p.30; also M p.68, 15.13].
- 0x455253 clears the builder's task stack, **drops his workplace** (0x41240b) and pushes **task 8
  Repair_house** with the house.
- **Task 8:**
  - state 0: walk to the entry cell;
  - state 1: face the house;
  - state 2: play **BuildHouse 2001**;
  - state 3: **HP += 20** (0x41a569(+20), clamped); if HP < max, back to state 2; otherwise pop
    success.
  - The house serial is checked every state, so a destroyed house ends the task.
- **No materials** are used.
- **Rate**: 20 HP per 210 ticks per builder. Several builders stack. A 500-HP tower at half HP needs
  13 cycles from one builder.
- The AI sends **2 builders** per damaged house (computer_player.md §3.3).
- Sites are never repaired: a builder sent to a site works on it instead (§6.2).

---

## 11. Implementation rules

1. **Commands.** Implement `build(player, type, anchor, builder?)`, `demolish(house)`,
   `plan_line(player, kind, start, end)`, `remove_order(player, cell)` and
   `assign(creature, house)`. Human UI and computer players both issue them. Validate inside the
   command with the **union** of §3.1 for both: lattice, area tests, well water, fog (when on), and
   an own creature within 40. The original AI skips the last two; our no-cheat AI must not.
2. **Menu.** Allowed (tribe) ∧ not forbidden ∧ unlocked ∧ State bit 4. Unlock from StartHouses,
   from every job assignment through JobsAllowsHouse, the HouseNeedsHouses closure, and
   `AllowHouse`.
3. **Footprint flags.** Keep per-cell "in some BaseArea" and "in some ExtendedArea" counters (or
   bits) plus "buildable ground" = all 6 triangles' patterns have GroundFlagSet 8.
   - BaseArea: not blocked, not in any margin, height within ±BuildGroundDeltaHeight of the anchor.
   - ExtendedArea: buildable and not blocked.
   - Stamp both on placement, and delete the owner's planned non-site orders under the BaseArea.
4. **Site state.** Per slot: needed, delivered, used. Use goods strictly in ConstructionSet order;
   each use adds BuildTime / n steps. BuildTime is rounded up to a multiple of n at load.
5. **Clock.** Once every 12 ticks, a site with budget spends one step: HP += maxHP / BT. The first
   step flattens the ExtendedArea to the anchor height and clears unblocking landscape from the
   BaseArea. Complete at steps == BT. A set with n == 0 runs without goods. BT == 0 completes at
   placement.
6. **Builders.**
   - An idle builder with no workplace takes the nearest order, scoring sites by distance + steps
     done.
   - Sites are shared without limit. Road, fence and water orders get a 60 s reservation (a road
     reserves its ring too).
   - Fetch one good at a time, choosing per §6.3 after subtracting what the site's other builders
     carry or fetch. Leave the site when nothing is left to fetch.
   - At the site: face the anchor, deposit, then BuildHouse (210 ticks), using the next good at
     animation start.
7. **Surplus.** The original destroys a refused delivery. Recommend dropping it as a pile instead,
   per the manual, and mark it in `docs/PRODUCTION.md` as a deliberate deviation.
8. **Completion.** Message and jingle, store record (destroy if none), fog reveal by
   ExplorationRadius, release the builders, remove the site order.
9. **Demolition and destruction refund.** A site returns delivered + used; a finished house returns
   ceil(c / 2) per good, plus all its stock as piles. Place a ruin only for finished houses with a
   `Ruin`.
10. **Roads.**
    - The line follows a path search; orders are capped (100 / 100 / 50 / 50, 300 in all).
    - A road costs 1 stone and paves the cell plus its ring-1 road orders. A fence costs 1 wood. A
      water hole is free.
    - BuildStreet takes 120 ticks for a trainee and 48 for a master.
11. **Repair.** Manual assignment only. No goods; +20 HP per BuildHouse cycle; the builder loses
    his workplace. The AI quota of 2 per damaged house is an AI choice.

---

## 12. Corrections to earlier notes

| Earlier note | Correction |
|---|---|
| spec_production.md §5: "the cost table lives elsewhere, [U]" | Table 0x4aa628, read in §5.1 (as in combat/data.md §3.2). |
| spec_production.md §4: contractors do not coordinate | Builders on the **same site** subtract each other's carried and fetched goods (0x415788). Builders bound for different sites do not coordinate. |
| wells_growth_planting.md §7: "0x419755 runs for every house every tick" | It runs once every 12 ticks (`tick % 12` gate at 0x41b1cf → 0x41b771). The 30 s and 60 s gates inside it are unaffected. |
| ai/computer_player.md §3.3: 3 builders per site, 2 per damaged house | AI quotas only. The engine accepts any number of builders (up to 12 occupants), and idle builders join sites by themselves. |
| ai/computer_player.md §4.3: the AI places sites with "the routine the player's build command uses" | True for 0x41828f, but the player's UI adds the 40-cell vicinity and fog rules (0x433a64) that the AI's search (0x436880, flag 0) skips. |
| Any dump pairing names from 0x4b4000 with handlers from 0x459f68 by row | Name index = code, handler index = code − 1 (see the table at the top). |

---

## 13. Open questions with leads

| Question | Lead |
|---|---|
| Whether the mode-4 build click checks the painted marker (well water, fog, vicinity) before sending command 49 | the click handler from its start to 0x432940; look for a read of 0x41cafc & 3 at the clicked cell |
| How far the builder's good search reaches, and whether it prefers stores, producers or piles | 0x453da6 with the kind from 0x4aa9a8 (stone → 13, wood → 11, clay → 34, pelt → 32, grain → 33), path search 0x42656b; the 0x23/0x07 value chosen at 0x453df8 |
| Message when a builder finds no material | 0x4537e9 → 0x4559e5(9, 'mron', 1); compare 0x4536ff (message 0x17) |
| Whether soldiers can target sites, and whether a 0-HP site dies at the first blow | task 44 state 0 (0x459687), the hostility and house checks, 0x41a723 |
| Meaning of the path-search argument 30 in road planning | 0x425dc3 |
| Effect of 0x4404f1(6, cell) on the first step and of 0x4404f1(1, cell) on paving | 0x4404f1 (object `[0x4bd834]`) |
| Cell flag bit 0x08 | 0x41f8e4 callers 0x41da82, 0x41e1ea; readers of `[0x4bd044]` bit 3 |
| BuildRiver and BuildFence durations | `z_animation_descriptions.cif` entries `BaseCharacter_Work_BuildRiver_*`, `_BuildFence_*` |
| Whether the fence and water modes are reachable from the Viking UI | UI modes 9-12 (click table 0x432fcb, painter table 0x4336e7); the buttons that set them |
| When a promoted trainee's master job triggers JobsAllowsHouse | the writers of creature +6 besides the constructor 0x4114fd; 0x4128f2 sets only +8 (wanted job) |
| Exact tick length (83 ms or 71 ms) for converting ticks to seconds | spec_production.md §1, timing/timing_verify.md (no measurement yet) |
| Completion's +0x64 = 1 and flag 0x10 | readers of house byte +0 bit 4 and dword +0x64 bit 0 |
