# Cultures (2000) resource production: findings and implementation spec

Evidence tags: **[V]** verified in the installed data or in Cultures.exe disassembly
(address given); **[M]** stated by the manual (section number); **[I]** inferred from
strong circumstantial evidence; **[U]** unknown, with a lead. Addresses are Cultures.exe
VAs in the disassembly (scratch analysis, not kept). No proprietary bytes need to enter the repo:
everything below is read from the installation at runtime, and the numbers here are
facts, not copied data.

## 0. Clock (needed to convert every constant)

- **World tick = 83 ms, 12 ticks per game second [V].** 0x41b7b4 runs a world tick when
  `timeGetTime` has advanced 0x53 (83) ms since the last one, and advances its deadline by
  83 each time. 0x41b7f2 formats the tick counter as h:m:s by dividing by 12, then 60, 60.
  The per-tick world update (0x41b145, called from the in-game loop at 0x4524a5) uses
  modulo gates on the tick counter `[obj+8]`: %12 (each second), %36, %120, %360 (30 s),
  %3600 (5 min).
- At the engine's fixed 60 Hz step, one original tick is 83 ms ≈ 4.98 sim steps: **treat
  it as 5** (the game itself counts 12 ticks as one second). Run the economy on a tick
  counter (`step % 5 == 0`), not on seconds.
- The repo's `ANIMATION_FRAME_SECONDS :: 0.071` comes from a different 71 ms timer
  (0x475fa9, `add ecx, 0x47`) [I: GUI/animation]. Whether creature animation frames
  advance one per 83 ms world tick (`Speed 12` = 12 frames/s) or per 71 ms is **[U]**;
  every animation declares Speed 12 or 6. Durations below are given in frames and ticks
  so either reading can be applied.

## 1. Goods

Source: `data_v/ve_graphics/goods/goods.cif` [V]. Each `[Good]` has `Name`, `Type` (the id
every other table uses), `Gfx "<landscape element>" <up to N>` (pile art for 1,2,3,4,10000)
and `NameText`. Sections are not in Type order.

| Type | Name (cif) | Manual name | Origin |
|---|---|---|---|
| 0 | Stone | stone | raw: rocks (stonemason) |
| 1 | Wood | wood | raw: trees (woodcutter) |
| 2 | Food | food | raw: fish, game, berries/fruit; produced: bakery |
| 3 | Clay | clay | raw: mud stones / clay lumps (clay-worker) |
| 4 | Pelt | leather | raw: game (via cadaver) |
| 5 | Gold ore | gold nuggets | raw: gold rocks (gold digger) |
| 6 | Grain | grain/wheat | raw: fields (farmer sows and harvests) |
| 7 | Flour | flour | mill |
| 8 | Water | water | well (no worker) |
| 9 | Wool | wool | raw: sheep (shepherd) |
| 10 | Iron ore | iron ore | raw: ore rocks (iron miner) |
| 11 | Gold | gold | goldsmith |
| 12 | Tools A | wooden tools | carpenter (`joiner_tent`) |
| 13 | Tools B | iron tools | toolsmith |
| 14 | Clothing A | leather armour | leather workshop (`coatcutter_house`) |
| 15 | Clothing B | tunics | weaving mill (`webmill_house`), also `tailor_house` |
| 16 | Boots | shoes | shoemaker |
| 17 | Furniture | furniture | furniture workshop (`cabinetmaker_house`) |
| 18 | Crockery | crockery | potter |
| 19 | Iron | iron | smelting works |
| 20 | spear | spears | spearmaker |
| 21 | bow | bows | bowmaker |
| 22 | sword | swords | swordmaker |
| 23 | armor | iron armour | armourer (`weapon_smithery_armory`) |
| 24 | herbs | mushrooms | mushroom collector (`herb_house`) |
| 25 | incense | oil | temple (druid) |
| 26 | beer | beer | brewery |
| 27 | Cadaver | (carcass) | hunter's intermediate; never stored in a warehouse |

Pairings 12-15, 17, 24, 25 are [I] from the producing house plus its `StockGFX` art name
(e.g. `coatcutter leather armor`, `webmill cloth`, `herb herbs`, `cabinetmaker box`).

**Carry sizes.**
- A settler carries **one good at a time** [V]. Every call to the carry setter 0x45a347
  (`[person+0x151]` = good, `[person+0x152]` = count) passes count 1: 0x456e15, 0x4574c7,
  0x458421, 0x458548, 0x458b17, 0x45b437. Carriers included.
- A merchant's cart holds 10 [V: 10-slot loop at 0x45c5ee over `+8..+0x11`; M 11.10.5.4].
- Goods lying on the ground are landscape elements `good_<x>01..05`. Each pickup steps
  05→04→…→01→remove, so a ground pile holds up to 5 [I].
- **Stock units [V].** A workshop or gatherer house stores each row in **tenths** of a good,
  as a u16 at `house+0x54+2*row`. 0x41a24c reads it as stored/10; 0x41a1b9 adds whole units
  ×10 and saturates at 0xffff (6553 goods). A storage building stores whole units at
  `store+6+2*good` (record from 0x41a4c8).
- Storage buildings accept goods 0..26 only [V: 0x41a2d9 rejects ≥ 0x1b]. Cadaver (27) is
  never stored.

## 2. Production rules

### 2.1 Data per house (`houses.cif`) [V]

- `Stock <dir> <good> <capacity> <pileflag> 0 0`. dir 0 = incoming, 1 = outgoing. The parser
  (0x403fbd) stores 16-byte rows at type+0x114: dir bool, good u16 +2, capacity u16 +4,
  flag u16 +6. The row count is at type+0x110.
- The fourth number is a **draw-the-pile flag** [V/I]. The stock-drawing loop skips a row
  whose flag is 0 (0x418e86). Every flag-1 row has a matching `StockGFX <good> "<element>"`.
  Inputs and some outputs (shoes, tunics at `tailor_house`, armour, gold, all Maya, Eskimo
  and Indian outputs) are 0.
- `Production <base> <bonus>` is stored at type+0x1b6/+0x1b8 (0x403de3). **When absent, the
  defaults are 100 and 25** [V: 0x4039ae, 0x4039b7]. That applies to shepherd,
  berry collector, fountain and all Maya, Eskimo and Indian gatherers.
- `NumberOfWorkers` defaults to 1 [V: 0x4039c0]. `ExplorationRadius` defaults to 25.
- `State` flags are ORed at type+0x48 [V: 0x403e99]. Value 8 = storage
  (0x419dff tests bit 3) [V]. 16 = well [V: 0x4198b7]. The others are [I]: 1 dwelling,
  2 workplace, 4 common, 32 school, 64 barracks, 128 defended, 512/1024 foreign tribe.
- `Level` is at type+0x4a [V: 0x403c3c]. **Storage capacity per good = Level × 100**
  [V: 0x45d625 `imul ax, 0x64`]. That gives:
  - `stock_tent` 100;
  - `stock_house`, headquarters 200;
  - `maya_stock`, `eskimoes_stock`, `indians_stock` 100.

  This matches M 11.11.3.1-2.

### 2.2 Production quantity per cycle [V]

`rate = base + bonus × n`, where n counts three independent bonuses:

1. the worker's creature type is a master: type+0x18e mask 0x40, i.e. `MasterType` 64
   (0x454a9d, 0x4571fe);
2. the worker carries **wooden tools**: person+0x138 mask 1 (0x454ab5, 0x4571d2);
3. the worker carries **iron tools**: person+0x138 mask 2 (0x454ac9, 0x4571e8).

Equipment masks are set when a settler takes a good (0x458a81):

- good 12 (Tools A) sets mask 1;
- good 13 (Tools B) sets mask 2;
- good 16 (Boots) sets mask 4.

Each mask gets a durability byte of 200 at person+0x13b+bit index (0x45ba91), which wears
down (0x45bc14..) [I]. Which settlers may take which equipment follows creature
`Equipment` (type+0x18c): workers list `1 2`, merchant and scout `4` [I].

The output added is **`rate*10/100` tenths, truncated** (0x454adf, 0x4572d4, 0x457324).
It goes to the house's **first** outgoing row only (0x419e60(1) finds the first dir-1 row).
The amount is **not clamped to the row capacity** (0x41a27f only saturates at 0xffff).

Output per cycle, in goods, for 0/1/2/3 bonuses:

| House | Inputs (1 each per cycle) | Output | base/bonus | n=0 | 1 | 2 | 3 |
|---|---|---|---|---|---|---|---|
| woodworker_tent | – (gathers) | Wood | 100/10 | 1.0 | 1.1 | 1.2 | 1.3 |
| hunter_tent | – (cadaver) | Pelt **and** Food | 100/25 | 1.0+1.0 | 1.2+1.2 | 1.5+1.5 | 1.7+1.7 |
| stonecollector_tent, clayworker_tent, fisher_tent | – | Stone / Clay / Food | 100/25 | 1.0 | 1.2 | 1.5 | 1.7 |
| shepherd_house, berrycollector_house (no line → default) | – | Wool / Food | 100/25 | 1.0 | 1.2 | 1.5 | 1.7 |
| farmer_tent | – | Grain | 75/17 | 0.7 | 0.9 | 1.0 | 1.2 |
| miner_house, gold_miner_house | – | Iron ore / Gold ore | 100/50 | 1.0 | 1.5 | 2.0 | 2.5 |
| herb_house | – | herbs | 100/34 | 1.0 | 1.3 | 1.6 | 2.0 |
| miller_house | Grain | Flour | 100/34 | 1.0 | 1.3 | 1.6 | 2.0 |
| baker_house | Flour, Water | Food | 100/100 | 1.0 | 2.0 | 3.0 | 4.0 |
| joiner_tent | Wood | Tools A | 100/50 | 1.0 | 1.5 | 2.0 | 2.5 |
| toolsmith_house | Wood, Iron | Tools B | 100/50 | same | | | |
| iron_smelter_house | Iron ore, Wood | Iron | 100/50 | same | | | |
| potter_house | Clay | Crockery | 100/50 | same | | | |
| cabinetmaker_house | Wood | Furniture | 100/50 | same | | | |
| shoemaker_house | Pelt | Boots | 100/50 | same | | | |
| tailor_house / webmill_house | Wool | Clothing B | 100/50 | same | | | |
| weaponsmithery_bows_house | Wood, Pelt | bow | 100/50 | same | | | |
| weaponsmithery_swords_house, weapon_smithery_armory | Wood, Iron | sword / armor | 100/50 | same | | | |
| goldsmithery_house | Wood, Gold ore | Gold | 100/50 | same | | | |
| temple | herbs | incense | 100/50 | same | | | |
| brewery_house | Grain, Water | beer | 100/50 | same | | | |
| coatcutter_house, weaponsmithery_spears_house | Pelt / Wood | Clothing A / spear | 50/17 | 0.5 | 0.6 | 0.8 | 1.0 |
| maya_goldmine | – | Gold ore | 50/17 | 0.5 | 0.6 | 0.8 | 1.0 |
| maya_goldsmith | Wood, Gold ore | Gold | 100/34 | 1.0 | 1.3 | 1.6 | 2.0 |

Notes on the table:
- The input lists are the `Stock 0` rows [V]. The manual omits some, e.g. the toolsmith's
  and smelter's wood.
- Where the manual and the data differ, the data is used. Examples: the bowmaker's leather,
  and the weaving mill takes 3 workers in the data.
- Truncation matters: a farmer trainee yields 7 tenths per sheaf.

**Hunter special case [V: 0x4572a3, 0x457324].** A hunter delivering a Cadaver (good 27)
adds rate/10 tenths to **Pelt (4) and to Food (2)**.

**Gatherers vs carriers delivering [V: 0x4572ac..0x457319].**
- Delivering a good that is **not** an input row of the house: a gatherer bringing his
  product adds rate/10 tenths.
- A carrier (job 17 or 60; 0x412619) bringing an input deposits the carried count as is
  (0x454421).
- A worker who brings his own input adds exactly 1.0 (10 tenths): the rate stays fixed at
  100 on that path (0x457192, 0x4572c2).

### 2.3 Workshop cycle [V: consume, countdown, deposit; I: timing]

Each worker runs the cycle independently: the per-creature job state machine at
0x456fb5, sub-state `[ai+8]`. While an animation plays, the AI is in wait mode 3. When the
animation ends, the wait handler advances the sub-state by one (0x452954..0x452980) [V].

1. **State 2 (start), 0x457066 → 0x454885.**
   - If the house has input rows and every one holds ≥ 1 whole unit (0x4546fe → 0x419ec5),
     consume **1 whole unit of every input row** (0x45473f → 0x419a09(1, dir 0)) and set the
     house's working-animation flags (0x419c0c 2/4).
   - Then play work animation 2007 if creature flag `[creature]&0x40` is set, else 2001
     (0x452c10).
   - Then set the countdown `[ai+0x18] = 50` ticks (0x4570ce). Contractors skip this.
   - If inputs are missing, the step fails and the worker goes to fetch them [M 11.10.4.2.1].
2. **State 3, 0x457015.** Count `[ai+0x18]` down one per tick. At zero, if the flag is set,
   play animation 2008. Then advance (0x459dee).
3. **State 4, 0x456ff0.**
   - Deposit (0x454a02 → 0x454a0a): add the output, clear the animation flags.
   - On every deposit of an operational house (`[house]&8`, set when the house is
     completed at 0x4192cb; `&4` marks one not ready), subtract `rate` from the
     production-quantity counter `[house+0x70]`. At 0 the worker reports "finished"
     (event 0xb).
   - The counter starts at 0xffffffff (0x419321), too large to reach 0, so infinite.
   - How the player's quantity of 1-9 is written there (presumably N×100) is [U].
   - Then gain experience (0x45b6f8, §2.5) and go to the next job command.

**Duration [I]** = animation 2007 (or 2001) + **50 counts of `[ai+0x18]`** (4.17 s if it
counts once per world tick, [I]) + animation 2008 if any, plus walking to fetch and
deliver.

Most workshop trades declare only a 2007 animation, and the creature flag `[creature]&0x40`
that chooses 2007/2008 over 2001 was not traced. A requested animation the creature lacks
(0x452c10 fails its lookup) presumably costs no time. Verify the per-trade durations on
the original before relying on them.

Work animations per trade [V z_animation_descriptions; Frames/Replays as declared; whether
Replays counts extra plays is U]:

| Trade | Animation | Frames, Replays |
|---|---|---|
| baker | 2007, 2008 | 60, 0 each |
| joiner, weaver | 2007 | 124, 2 |
| coatcutter | 2007 | 396 |
| toolsmith, goldsmith | 2007 | 553 |
| potter | 2007 | 526 |
| shoemaker | 2007 | 472 |
| bowmaker, spearmaker | 2007 | 185 |
| armourer, swordsmith | 2007 | 313 |
| miller, cabinetmaker, iron smelter, brewer, druid | none | 50-tick wait only |

At 12 frames/s this would make a toolsmith cycle about 46 s + 4.2 s, and a baker's about
14.2 s [I].

**Nothing in the code scales the cycle time by experience or tools** [V for the code read:
the bonuses only raise quantity]. Manual 11.10.3.1.1 agrees: "produces more goods from a
specific quantity of raw material in a specific period".

### 2.4 What stops production

- **Missing input**: the cycle does not start; the worker (or the carrier) fetches it
  [V 0x419ec5; M 14.6.5.1 note].
- **Output storeroom full**: is_full(row) = stock ≥ capacity [V 0x419b44]. The worker or
  carrier carries products to the nearest storage building before continuing
  [M 11.10.4.2.3, 14.6.5.2]. The deposit itself does not clamp, so a store can overrun by up
  to one cycle's output. Where the full check gates the next cycle is [U]; leads: the
  search dispatcher 0x453f8a, whose case at 0x4540f1 builds a 28-entry is_full table.
- **Production quantity reached** (0-9 or infinite, set per workshop) [V 0x41a68d;
  M 11.10.4.3.3, 14.6.5.3].
- **No worker**: a workplace with no worker increments `[house+0x6e]` every 30 s. At 40
  (20 min) it raises notification 0x16 [V 0x41988a]. Needs (hunger, sleep) interrupt work
  [M 11.6].

### 2.5 Experience: correction to the job system [V]

0x45b6f8 runs:

- after each completed workshop cycle (0x457002);
- after each gatherer delivery (0x4571af);
- a second time on a gatherer delivery when count × rate > base and the worker is not a
  master (0x457297). In practice that means a trainee with tools.

- Progress byte `person+0x148` += the job level's `JobEducationValue` (level record +6, an
  8-byte record; parser 0x408891).
- At ≥ 100:
  - a trainee whose `EducatesJobType` < 49 gets that certificate bit in `person+0x140`
    (64-bit), with a tribe-first notification 0xd;
  - in both the trainee and master cases, 0x417040 runs (bonus point, [I]) and the progress
    resets to 0.

So a woodcutter trainee (level 0, value 20) earns his certificate after **5 completed
deliveries without tools**, or 3 with tools (40 per delivery). This replaces `WORK_UNIT_SECONDS`/`EXPERIENCE_PER_CERTIFICATE` [A] in
docs/JOB_SYSTEM.md. Experience should be driven by completed cycles.

### 2.6 Well [V]

`fountain_tent` (State 16, `Stock 1 8 5`) has no worker. Every 360 ticks (30 s; gate
0x419826), if the map value at the well, `0x41c4df(x, y, layer 4)`, is ≥ 10 and water is
below its capacity of 5, it adds 1 Water (0x4198d1..0x4198ec). That layer 4 is ground
wetness is [I], from M 16.3.5: a well needs access to water.

## 3. Gathering

### 3.1 Who gathers what [V creatures/landscape data; M 16.3]

Landscape `Mode` classifies what can be worked or picked up. Goods lying around use one
mode per good; table 0x4aa9a8 maps good → mode [V]:

| Good | Mode | Good | Mode |
|---|---|---|---|
| stone 0 | 13 | wood 1 | 11 |
| food 2 | 35 | clay 3 | 34 |
| pelt 4 | 32 | gold ore 5 | 54 |
| grain 6 | 33 | flour 7 | 36 |
| iron ore 10 | 38 | cadaver 27 | 31 |
| … 39..56 | other goods | | |

| Trade (trainee/master job) | House | Works on | Work anim (frames×replays) | Yield chain |
|---|---|---|---|---|
| woodcutter 50/7 | woodworker_tent | trees Mode 10 | CutTree 34×5 | ev4 → `… falling` → ev4 → `on ground` (Mode 11) → each pickup (ev2) one wood → `rest a/b/c` → remove. Pine 4 wood, birch 2, dead tree 1 (`trunk`) |
| stonemason 51/8 | stonecollector_tent | rocks Mode 12 | CutStone 32×5 | `stone 01a 01` ev4 → `cracked` (Mode 13, 1 stone picked) ev2 → `stone 01a 02` … → `06` → remove: **6 stones per full rock**; a rock placed at a later stage yields fewer |
| clay-worker 57/14 | clayworker_tent | mud stones Mode 23; loose clay Mode 34 | DigClay 23×6 | `stone mud01a 01..06`: 6 clay; `clay03→02→01→remove`: 3 |
| iron miner 66/21 | miner_house | ore Mode 24 | CutStone | `ore 01..04`: 4 iron ore |
| gold digger 91/37 | gold_miner_house | gold Mode 25 | CutStone | `gold 01..04`: 4 gold ore |
| mushroom collector 53/10 | herb_house | mushrooms Mode 14 | PickupHerbs 29×5 | 1 each → remove; mushrooms are Seedling+Reproduce, so they respawn |
| fruit collector 52/9 | berrycollector_house | ripe bushes Mode 35, fruit trees | PickupBerries 29×5, PickupApples 24×5, **PlantTree 97** | ripe `berry xx 03` ev2 → `01`, regrows ev1 p8 → `02` ev1 p5 → `03`; fruit tree ev2 → `empty` → ev1 p3 `bloom` → ev1 p3 back |
| farmer 58/15 | farmer_tent | fertile ground; ripe grain Mode 22 | ThrowOut 26×5 (sow), Harvest 22×6 | sows `grain 01a` (Seedling) → ev1 p1 → `01b` → `01c` → `01d` (Mode 22) → ev4 → `good_grain_01` (Mode 33) → pickup → remove: one grain (×rate) per sown cell |
| hunter 56/12 | hunter_tent | huntable animals (`AnimalHuntable`: rabbit, snow rabbit, boar, brown bear, ice bear, bison, fish) | Prick 27, SpearThrow 57 | corpse element per creature (`Corpse`): rabbit `good_cadaver_02` (2 pickups), boar `_01` (3), bear/ice bear/bison `_<x>_01.._05` (≥5); each pickup is one Cadaver → home → pelt + food |
| fisherman 54/13 | fisher_tent | fish creatures 186-190 | Angle 471 | food per catch [I: walk 2002 food; fish have no Corpse] |
| shepherd 63/20 | shepherd_house | sheep (185) | Shear 232 | `sheep` → `sheepnude` (193) [I]; wool per shearing; regrowth [U] |

Corrected by [animal_trades.md](animal_trades.md) §7: bear, ice bear and bison give 4 cadavers,
not ≥5; the fisherman targets water with fish (1 Food a catch, one fish steps down a level);
the shearing is [V] with regrowth on 1 idle decision in 12. The mushroom, farmer and fruit
collector rows are corrected by [wells_growth_planting.md](wells_growth_planting.md) §1.

Planting [V data, I mechanics]:
- There is **no forester**.
- Trees spread by themselves (`Reproduce`, `ReproduceData`).
- The farmer sows grain (ThrowOut animation, Seedling `grain 01a`).
- The fruit collector plants fruit trees (PlantTree animation; `fruit tree small` is a
  Seedling).
- The scout clears trees without yielding wood [M 11.10.5.5.2].

### 3.2 Landscape growth and regrowth [V]

`AddNextLandscape <event> "<next>" <p>` (6-byte entries at element+0x68, count at +0x40):

- **event 1 = grow by itself**, with chance parameter p;
- event 2 = picked up or taken;
- event 4 = worked, cut or harvested.

Applying an event replaces the element with `next` (0x41e34f). "remove" deletes it.

- **Growth sweep** (0x42397b → 0x423993): every 2nd tick the sweep processes
  `width*height/2000` cells from a moving cursor. The whole map is swept every **4000 ticks
  = 333 s ≈ 5.6 min**.
  - When a cell's element has a growth entry with p ≤ 1, it advances on this visit.
  - Otherwise it advances when `(x + random) % p == 0`, a 1/p chance per visit (0x423a54..).
  - Grain therefore ripens in 3 visits, 11-17 min after sowing (the first visit comes
    0-5.6 min after sowing).
  - A picked berry bush needs about 8+5 = 13 visits on average, about 72 min.
- **Reproduction**: `Reproduce` flag (element+0x48 bit 1) and `ReproduceData a b c` (bytes
  +0x49/+0x4a/+0x4b).
  - On a visit with `(x + random) % c == 0`, the element spawns a random Seedling of its
    group (0x405385) at up to `a + rnd % (b-a)` positions/attempts round itself.
  - The target ground's water/nutrition must fit the seedling's `WaterNecessity/Limit`,
    `NutritionalNecessity/Limit` (checks against element+0x44/+0x45) [V structure, I field
    pairing].
  - So forests regrow; rocks, ore, gold and mud stones never do [M 11.15].
- `Energy` on landscape elements (bush 1000, fruit tree 200, grass 700) is stored at
  element+0x4c [V]. Its use is [U]; the leading guess is food value for eating directly
  (M 11.6.1 berries). Animal `Energy` (rabbit 1200, sheep 1700, bear 500) is [U]; it is unused
  [V by absence, animal_trades.md §7].
- The parameter on event 2/4 entries (berry p30/p5, grain ev4 p1) is unused by the
  transition handler 0x41e34f [V]. Its meaning is [U].

### 3.3 How a worker finds a resource

- Search radius: creature `JobWalkRange` (type+0x168, getter 0x411ff4) [V]. Value 100 for
  almost all trades, farmer 30, fruit collector 60, woman 200.
- Searches for **goods** 2 (Food), 12 (Tools A) and 13 (Tools B) use `WalkRange` (150)
  instead (0x453ddf). The same argument is matched against the good column of table
  0x4aa9a8 [V]: settlers look farther for food and tools.
- Search kinds in table 0x4b5730 (23 entries: handler, divisor byte) divide JobWalkRange by
  the divisor, e.g. 3 or 6 (0x453fc9..) [V structure].
- The radius unit is [U]. Measure: a woodcutter placed with the nearest tree at known cell
  distances.
- The search runs from the **centre of the working area** (default the house; settable),
  outwards to the **nearest** match [M 11.10.4.4].
- If nothing is found, the search hops to the nearest **signpost** (0x42f021) and searches
  again from there, signpost to signpost. Then the settler asks the player for help
  [V 0x453e88..0x453f69; M 11.13].
- Store "items required" (demand) [V]:
  - A failed search near a storage building increments that store's demand counter for
    the good (store+0x3c+good, capped at 20) (0x426554 → 0x45d6b8).
  - Every 30 s each demand counter drops by 1 (0x419943, under the 360-tick gate).

## 4. Storage and transport

### 4.1 Storage buildings [V]

- `State` flag 8: `stock_tent`, `stock_house`, the three headquarters, `maya_stock`,
  `eskimoes_stock`, `indians_stock`.
- Capacity is Level×100 per good, for all goods 0..26 (0x45d625).
- `has_room(g, n)` is `count + n ≤ capacity` (0x45d697). Additions clamp at the capacity
  (0x41a1b9 store branch).
- Store record (0xac bytes, pool 0x4bd870, index at house+0x68; created 0x45d5c7):

  | Offset | Field |
  |---|---|
  | +0 | house |
  | +2 | player |
  | +4 | capacity |
  | +6 | count[27], u16 |
  | +0x3c | auto demand[27], 0..20 |
  | +0x57 | **required amount**[27], u8 0..255 |
  | +0x72 | **minimum stock**[27], u8 0..255 |
  | +0x8d | 6 trade offers of 4 bytes (give, want, ratio 1..8 : 1..8) [V 0x45d73a] |
  | +0xa8 | serial |

  - `need(g) = max(demand[g], required[g])` (0x45d784).
  - `takeable(g) = max(0, count[g] − minimum[g])` (0x45d7a2).
  - Both are changed with ± (0x45d6ce, 0x45d704; clamped 0..255).
  - The labels "required" and "minimum" are [I] from behaviour plus M 11.11.3.4 and
    14.6.6.4-5 (a merchant fills up to required, never takes below minimum).
- The warehouse window shows the "items required" exclamation marks from demand only,
  not need(g) [V 0x44f7cd; corrected by `merchants_and_stores.md` §9].

### 4.2 Who carries what [M; partly V]

- **Workshop worker without a carrier**:
  - fetches his inputs from the nearest source in his working area: the producer's
    outgoing store, or failing that a warehouse [M 11.10.4.2.1];
  - carries products to the nearest storage building when his store is full
    [M 11.10.4.2.3].
- **Workshop carrier** (one place at houses with a `Stock 0` row; job 60/17):
  - fetches the raw materials;
  - takes finished goods to the nearest storage building;
  - the centre of his working area picks the preferred source [M 11.10.5.3.1; data per
    JOB_SYSTEM.md].
- **Storage carrier** (stores list carriers 60/17 as inhabitants; up to 3 at the supply
  tent, 5 at the warehouse/HQ [D NumberOfWorkers; M 16.3]): collects finished goods from
  surrounding workplaces outwards from his working-area centre and brings them in
  [M 11.10.5.3.2].
- **Barracks carrier** (up to 5 in the data): brings the military kit from producers or
  warehouses [M 11.10.5.3.3].
- **Merchant**:
  - 10 goods at a time between his two storage buildings;
  - prefers the most needed or requested goods, need(g);
  - fills a store up to its required amount and never takes it below its minimum;
  - in trade mode only, he sets his **own** store's demand for the payment good to 20
    (0x45c545 loop) [V; corrected by `merchants_and_stores.md` §9, which describes the
    whole merchant].
- **Consumers take directly from any outgoing store or warehouse**: food from fisher,
  hunter, bakery and fruit farm stores; women take furniture and crockery from the potter
  or joiner [M 11.6.1, 11.11.1.3, 11.11.2.2].
- **Contractors** fetch building materials from warehouses, producers or the ground
  [M 11.10.5.2].
- Priorities and reservation [U]: the original does not coordinate contractors
  [M 11.10.5.2], so double fetches happen. Promise counters are our own design.

## 5. Consumption by people (separate subsystem; summary only)

- **Food** [M 11.6.1, 11.11.1.2]:
  - A hungry settler eats from his dwelling first (house food stock: `residence_tent`
    `Stock 0 2 5`, `home_house` 10, `home_big_house` 15, foreign homes 3 [D]).
  - Otherwise he goes to the quickest of: a ripe berry bush, a storage building, or a food
    producer's store.
  - Women restock the dwelling, and crockery doubles the food [M 11.11.1.3].
  - The dwelling stock may overfill, "12/10" [M 14.6.4.1].
- **Sleep** improves with furniture. **Religion**: oil (incense) lights the Sacred Fire at
  dwellings, plus the temple and HQ [M 11.6, 11.11.5].
- Dwelling wear counters at house+0x6a (3 bytes) drop by 1 every 720 ticks (60 s)
  (0x4198fe..) [V decrement; I meaning: furniture/crockery/oil].
- Need rates per job level come from `jobdescription.cif` Energy/Condition/Motivate
  [D, docs/JOB_SYSTEM.md]. Need thresholds compare `Motivate` bytes (+4/+5) with
  person+0x130/+0x131 (0x45b845) [V structure].
- **Equipment**: tools and shoes are consumed by pickup (§2.2). Barracks kit:
  - spearman: spear + Clothing A;
  - archer: bow + Clothing B;
  - swordsman: sword + armor;
  - promotion costs gold, and beer serves as provisions [M 16.3.15; D barracks
    `Stock 0` rows, 100 each].
- **Construction** costs (`ConstructionSet` 0..5 in houses.cif; the cost table lives
  elsewhere, [U]) and road stones: the manual table is in M 16.3 and docs/GAME_RULES.md.

## 6. Mission script commands that set economic state [V]

- `SetHouse <player> "<type>" <x> <y> <state>`: places a house; state 1 = built [I].
- `AddHouseStock <x> <y> <good> <n>` (handler 0x428599; 1554 uses):
  - `<good>` is a Name, matched without case (lookup 0x403332 → 0x498c50; scripts write
    both "spear" and "Spear"), **or a number** (an integer token is taken as the Type,
    0x4285cf).
  - It adds n whole units to the house on that cell via 0x419961.
  - It is **ignored** if:
    - the house is flagged `[house]&4` (not ready) [I];
    - the good is ≥ 27 at a store;
    - the house has no `Stock` row for that good (0x41a2d9 → −1).
  - **Stores clamp to capacity**, so `indians_stock` given 500 food holds 100 (scripts
    m_014 and others).
  - Workshops add without a capacity clamp (saturating at 6553).
- `AddHousStock` (1 use, misspelt): not in the original's command table (0x4abe18..), so it
  is ignored [I].
- `SetTradeOffer <x> <y> <slot> <goodA> <nA> <goodB> <nB>`: a store's trade-offer slot
  (6 slots); A is what the store gives, B what it wants, counts at most 8
  [V 0x428be8..0x428cbd; corrected by `merchants_and_stores.md` §9].
- `AddGoal 2 <?> <good type> <n>`: "collect N of good" (c1_01: 100 food, 30 wood,
  30 leather, matching its text rows 100-102) [V]. The second field (0) is [I] the player.
- `AI_AddTribute`, `MultiplayerTradingGoal`: goods-related, out of scope.
- None of the installed scripts set production quantities, required/minimum stock, or
  per-house production state.

## 7. Implementation plan

The other agent's uncommitted `goods.odin`, `economy.odin`, `pathfinding.odin` and the
`mission.odin` diff (State, Stock, Production parsing) are the base. **Divergences from
the evidence to fix there:**

1. **Storage capacity.** `storage_capacity` keys on the name `stock_tent` and gives Maya,
   Eskimo and Indian stores 200. Use `Level × 100`, which needs `Level` parsed.
2. **AddHouseStock.**
   - At a store: clamp to capacity.
   - At a non-store with no row for the good: drop the command (currently "set anyway").
   - Accept a numeric good.
3. **Tenths.** Workshop and gatherer stocks need tenths: either store `amount_tenths`, or
   keep int goods plus a per-row remainder. Production adds `rate/10` tenths, and inputs
   and display use whole units (`/10`).
4. **The `flag` comment** ("meaning not known"): it is the pile-drawn flag (0x418e86).
5. **Production defaults** 100/25 when the line is absent. NumberOfWorkers defaults to 1.
6. **Store accepts goods 0..26.** Cadaver is never stored.
7. **Deposit clamping.** `stock_add` clamps at capacity. The original's production deposit
   (0x41a27f) does not: an outgoing store can exceed its capacity by up to one cycle.
   Stores (0x41a1b9) do clamp.

### 7a. Abstract economy layer (no walking)

Data:

```
Economy_Tick :: 5                       // sim steps per original tick (60 Hz / 12)
House_Stock  { tenths: [GOOD_TYPES]int, capacity, incoming/outgoing masks, storage,
               first_output: int, production: [2]int, quantity_left: int (-1 = infinite) }
Store_Policy { demand, required, minimum: [GOOD_TYPES]u8 }   // storage only
Work_Cycle   { phase: enum{Idle, Fetching, Working, Delivering}, ticks_left: int }  // per worker settler
Economy      { stocks, policies, cycles, tick: int, report }
```

Procs (new `production.odin`, pure; called from `viewer_jobs_sim_step`):

- `economy_step(economy, session, houses, creatures, levels)`: once per original tick.
  Advances every worker's `Work_Cycle`, runs the 30 s gate (wells, demand decay, idle
  counter) and the 60 s dwelling wear when that subsystem exists.
- `production_rate(house_def, master, wood_tools, iron_tools) -> int`, and
  `production_tenths(rate) = rate*10/100`.
- `workshop_can_start(stock)`, `workshop_consume(stock)`, `workshop_deposit(stock, rate)`
  (first output row; hunter cadaver rule as a separate `gatherer_deliver(stock, good, rate)`).
- `cycle_ticks(creature_type, animations) = anim(2007|2001) + 50 + anim(2008)` [I]. Keep
  it in one proc so measurements can correct it. Animation frames are converted with one
  constant `ANIMATION_FRAMES_PER_TICK` (1 at 12 fps [U]).
- Abstract transport:
  - a worker with a missing input "fetches" it from the nearest source holding takeable
    stock (producer outgoing row, else store minus minimum), with a fixed fetch delay
    proportional to cell distance (`workplace_distance` already exists);
  - a full output is "delivered" to the nearest store with room, with the same delay
    model;
  - carriers shorten the worker's delay: the worker skips fetch/deliver while the carrier
    does it.
- Experience: move `settler_work` to `on_cycle_complete(settler)` += JobEducationValue,
  threshold 100 (§2.5). Remove the `WORK_UNIT_SECONDS`/`EXPERIENCE_PER_CERTIFICATE`
  assumptions in `job_rules.odin`, and update docs/JOB_SYSTEM.md.
- Gatherers in 7a: a gatherer's cycle = search + work animation + carry home, taken from a
  **resource budget** per house: the count of yield units in reach, from the map's
  landscape placements (`Landscape_Data`) and the stage chains, with an abstract walk
  time. The landscape is decremented as in 7b so the two layers agree.

Files touched:
- `mission.odin`: parse `Level`.
- `economy.odin`: the fixes above.
- new `production.odin` and `landscape_life.odin`: stage chains, growth sweep, harvest.
- `job_rules.odin` and `job_session.odin`: cycle-driven experience.
- `viewer_jobs.odin`: call `economy_step`.
- the house window (viewer_house_gui) to show `in a/b`, `out a/b` as `tenths/10`.

Tests (synthetic CIF text, installation-independent), in the style of the existing
`*_test.odin`:
- rate table: 100/10, 75/17 truncation (7, 9, 10, 12 tenths), 50/17, 100/100;
- defaults when `Production` is absent;
- first-output-only;
- cadaver → pelt + food;
- consume 1 of each input; no start when any input is < 1 whole unit;
- quantity counter stops at 0, and −1 never stops;
- store capacity Level×100;
- AddHouseStock clamp, dropped command for a missing row, numeric good, case-insensitive
  name;
- need/takeable formulas;
- demand +1 capped at 20, −1 per 360 ticks;
- well +1 per 360 ticks to 5 only when wet ≥ 10;
- growth: p ≤ 1 advances each visit; full sweep period = 2000 visits × 2 ticks;
- stage chain yields: stone 6, pine 4, birch 2, ore 4, mud 6, clay 3, grain 1;
- certificate after ceil(100/JobEducationValue) cycles.

Smoke checks against the original:
1. f_010 woodcutter: count the deliveries until the certificate, expected 5 (3 if he
   carries tools).
2. A baker with 1 flour + 1 water makes exactly 1 food and stops.
3. c1_01: the HQ shows food 12 / wood 10 / stone 2, and `stock_house` 200 capacity
   (window text).
4. An Indian store shows food 100 after `AddHouseStock … 500`.
5. In-game clock vs wall clock: 12 ticks/s.
6. Time 10 consecutive toolsmith cycles on the original against the computed 553 frames
   + 50 ticks, to settle the animation speed [U].

### 7b. Visible gathering and transport

- **Walking.** Replace the straight-line `Mission_Move` with path following on the other
  agent's `pathfinding.odin` (hex A*, `Walk_Grid`).
  - The grid must mark blocked cells from: terrain walkability (creature `WalkOn` flags,
    e.g. `1 4 64`, against terrain type flags [U mapping]), house `BaseArea`, and blocking
    landscape elements (FlagSet bits [U]).
  - Roads speed walking [M 11.12] (cost modifier). Each settler gets a `Path_Search` budget
    per tick so long searches spread over ticks.
- **Per-settler job script.** States matching the original: search (radius JobWalkRange,
  signpost fallback), walk to target, work animation with replays, apply event 4, pick up
  (event 2, carry one good), walk home, drop, deposit. Then experience.
- **Landscape mutation.** Make map placements mutable (`Landscape_Placement.name_id`
  replaced by the `next` element). Remove on "remove". Run the growth/reproduction sweep
  on the real tick, with seeds checked against terrain water/nutrition.
- **Carriers and merchants** as walking agents using the same search, with promise
  counters (our addition) to avoid double fetches.
- **Ground piles**: dropped goods become `good_<x>0n` elements, max 5 per cell.
- Tests:
  - deterministic replays with a seeded RNG: woodcutter on a synthetic 1-tree map →
    exactly 4 wood (pine);
  - farmer on 3 cells → 3×7 tenths;
  - path search unit tests (blocked cells, budgets).

  Smoke: f_010 woodcutter visibly felling, carrying and depositing, with the house stock
  rising by 1.0 (1.1 as master) per trunk piece.

## Open items (leads)

| Item | Lead |
|---|---|
| Animation frame rate per tick | 71 vs 83 ms; measure |
| JobWalkRange unit | |
| Output-full gate location | 0x453f8a |
| Carrier source/target ranking | 0x453f8a cases 3..22, table 0x4b5730 |
| Sheep wool regrowth | |
| Event-2/4 parameter meaning | |
| Landscape and animal `Energy` | |
| Exact reproduction radius semantics | 0x424031 |
| Durability wear rate of tools/boots | 0x45bc14 |
| ConstructionSet cost table | |
