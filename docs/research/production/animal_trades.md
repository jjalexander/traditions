# Animal trades: huntsman, fisherman, shepherd, and the animals

Evidence tags: **[V]** code read at an address in Cultures.exe; **[D]** installed game data
(`z_creature_descriptions.cif`, `z_animation_descriptions.cif`, `landscapedefs.cif`, mission
scripts); **[M]** manual; **[I]** inferred; **[U]** unknown, with a lead; **[A]** guessed value
(none in this report). "[V] by absence" means a linear disassembly listing has no other reader or
writer of the field. Addresses are Cultures.exe VAs (scratch analysis, not kept). Animation lengths
are given in frames; how many frames play per world tick is [U] (spec_production.md §0; every
animation here declares `Speed 12`, and the earlier passes read that as one frame per 83 ms tick).

Builds on: production/spec_production.md (§2.2 deposit rates, §3.1 table, §3.3 search),
combat/behaviour.md §3 and §7 (task stack, hunting kill), combat/damage.md (death 0x411203),
survey/job-data.md (ids, placements).

## 1. Shared machinery

### 1.1 Task codes and routing [V]

Task names are indexed by code at 0x4b4000 (0x65-byte records); handlers by code−1 at 0x459f68.
The codes this report uses:

| Code | Name | Handler |
|---|---|---|
| 3 | Work | 0x456950 |
| 9 | Work_GetResource | 0x4573d7 |
| 11 | Work_GoHunting | 0x4586b4 (state table 0x45a038, 8 states) |
| 12 | Work_Shepherd | 0x45887f |
| 18 | Work_Produce | 0x456fb5 |
| 33 | Goto_Workhouse | 0x457571 |

The Work task chooses the sub-task from the worker's job (creature +6) at 0x456b17:

- jobs 12 / 56 (huntsman) → task 11 Work_GoHunting;
- jobs 20 / 63 (shepherd) → task 12 Work_Shepherd;
- jobs 17 / 60 (carrier) → task 9;
- everyone else: a house with input rows → workshop cycle; otherwise task 9 Work_GetResource.
  The fisherman (13 / 54) therefore runs the ordinary gatherer task, like the woodcutter.

### 1.2 The job search [V]

0x4534e0 switches on the job and calls the generic search 0x453f8a(centre, &out, kind). The
search reads entry `kind` of the 8-byte table 0x4b5730: handler (dword), radius divisor (byte +4),
candidate count (byte +5).

- Radius = `JobWalkRange / divisor` (0x453fc9). The unit is still [U] (spec_production §3.3).
- 0x42656b collects up to `count` matching cells into an array and returns
  `array[rand % found]` (0x426643..0x426656). With count 1 that is the first match found; with
  count 2 it is one of the first two at random.
- The cells offered to the handler come from 0x42605d, which takes the searcher's `WalkOn` flags
  (creature type +0x164, 0x411fc2) and the path code 0x425385. That it expands over cells the
  searcher can walk on, nearest first, is [I]; it explains why the fisher's handler looks at the
  neighbours of the cell (§4).
- The `0x14` and `8` arguments to 0x42656b are unread [U].

| Trade | Kind | Handler | Divisor | Count | Centre |
|---|---|---|---|---|---|
| huntsman | 5 | 0x455f48 | 1 (100) | 1 | working-area centre (0x412170) |
| fisherman | 9 | 0x456083 | 3 (100/3 = 33) | 2 | working-area centre |
| shepherd | 11 | 0x45618f | 1 (100) | 2 | the house's reference cell (0x418a7a = house cell + type offset +0x64/+0x68), not the working-area centre |

On failure the fisherman raises notification 0x17 for his house (0x45d0e8 with 3000, 0x453876)
[V; I: the "nothing to gather" message]. The huntsman and shepherd branches raise nothing.

### 1.3 Animation events and the replay gate [V]

Events map to work actions through 0x4141c1 (byte table 0x414317, jump table 0x4142bf); the
actions run in 0x45ae9e (jump table 0x45b65b).

| Event | Action | Handler | Gated | Used by |
|---|---|---|---|---|
| 120 | 0 | 0x45af1c take the pile good (count 1) and apply event 2 to it | yes | PickUp, frame 10 of 19 |
| 126 | 7 | spear projectile, kind 0 | no | SpearThrow, frame 12 of 57 |
| 127 | 6 | 0x45b0d9 kill the first huntable animal on the target cell | no | Prick, frame 16 of 27 |
| (landing) | 8 | 0x45b0d9, same kill | – | spear landing (0x431b9a) |
| 129 | 10 | 0x45b405 fish catch | no | Angle, frame 462 of 471 |
| 132 | 13 | 0x45b39a shear | yes | Shear_N, frame 230 of 232 |

"Gated" events fire only when creature word +0x32 == 1 (0x4141fa) [V]. When an animation
starts, +0x32 is set from a byte at +0x3a of the animation record, minimum 1 (0x41406f) [V].
Two points are [I]:

- that the byte is the animation's `Replays`, and that +0x32 counts the remaining plays (its
  decrement was not read);
- consequently, that a gated event fires only on the last play of a replayed animation.

behaviour.md's asterisk is this gate.

### 1.4 Map regions and their huntable counters [V]

- 0x41c911(pos) / 0x41c8f2(x, y) give the cell's region index (0xff = none, < 0xfa valid). The
  region table is `[0x4bcb68]+8`, 16-byte records.
- **Record +0xc counts the huntable animals standing in that region.**
  - It is incremented when a creature whose type has `AnimalHuntable` is put on the map
    (0x411eec..0x411f0e).
  - It is decremented when one is removed (0x411289..0x4112b3 inside 0x411203). Removal with
    or without a corpse both count.
- Record +0 == 1 marks the region kind the fisherman and the fish placement test. `SetCreature`
  requires it for creatures whose `WalkOn` has bit 2 (the fish, `WalkOn 16 2`;
  0x428e92..0x428ebb). Kind 1 is a connected water body (cells whose six triangles all carry
  pattern flag 2), kind 0 land (a triangle with flag 4); the builder 0x42210b and its floods are
  read in fishing_reach.md [V].

## 2. The animals

### 2.1 Data [D]

| Type (job id) | Group | Huntable | Corpse | WalkRange / JobWalkRange | Energy |
|---|---|---|---|---|---|
| rabbit (180), snow_rabbit (179) | rabbits | yes | good_cadaver_02 | 30 / 20 | 1200 |
| boar (194) | boars | yes | good_cadaver_01 | 60 / 60 | – |
| brownbear (181), icebear (182), bison (196) | animals | yes | good_cadaver_bear_01 / _icebear_01 / _bison_01 | 80 / 55 | 500 |
| fish 01..05 (186..190) | fishes | yes | none | 40 / 40 | – |
| sheep (185), sheepnude (193) | sheeps / animals | no | good_cadaver_01 | 80 / 60 | 1700 (sheep only) |
| muli (184) | animals | no | good_cadaver_01 | 100 / 50 | – |
| butterflies (191, 192), moskitoes (195) | animals | no | – | 20 / 30 | – |

All are `MasterType 1` (animal). Land animals walk on `WalkOn 128 8`, fish on `WalkOn 16 2`.
In the mission scripts every animal is placed by `SetCreature 255 <job> <x> <y> <n>`
(survey/job-data.md).

### 2.2 Placement: `<n>` is a count [V]

The `SetCreature` handler reads the fifth field as a count and creates that many creatures on the
cell (loop 0x428ed3..0x428eed via 0x435b91 → 0x41102b). For water creatures it first checks that
the cell is in a kind-1 region and 0x41f6d8(x, y) holds; otherwise the command is dropped.
`c1_02_a: SetCreature 255 190 182 40 10` therefore places 10 `fish 05`. This settles the open
`<n>` in survey/job-data.md.

At creation an animal gets an animal-variables record (creature +0x48, list `[0x4bcb40]`)
[V]. 0x414adf is called on it with the creation cell (0x41118c..0x41119f) [V], and the wander
reads the anchor from record +4/+6 (0x412f56 → 0x414af4) [V]. That 0x414adf writes +4/+6 is [I]:
the setter body was not read.

### 2.3 What an animal does each tick [V]

Every world tick each creature is updated (0x41b71a loop → 0x4118dd). Humans go to the AI brain.
An animal that is not executing a request (creature byte 0, mask 4 clear, 0x4119ed; requests
set it, e.g. 0x414569) rolls r = rand():

- **r % 3 == 0: stand.** Request 6 (0x414564) with duration `(r & 15) + 1` units and the wait
  animation (0xffff). One unit is 12 ticks (behaviour.md: 0x4130ce's 20 = 240 ticks), so the
  stand lasts 12..192 ticks.
  - In the same branch, **if r % 12 == 0 and the animal is a `sheepnude` (193), it becomes a
    `sheep` (185)**: job and type are swapped (0x411a28..0x411a46). This is the only wool
    regrowth.
- **Otherwise: wander** (0x412f35).
  - For each of the 6 directions it counts how many consecutive steps (up to 8) stay in the
    animal's region, are passable for it, and stay within **hex distance 10 of the anchor**
    (0x413013..0x41301e).
    - Land animals reject cells whose 0x41cc68 flag bit 0 is set.
    - Water animals require 0x41f6bd(cell).
  - It picks a direction biased by the current facing (offset table 0x4aaf80) with random
    choice. It then issues request 3, "walk n steps in direction d" (0x4145cd).
  - **If no direction has a step, the animal is deleted without a corpse** (0x411a5e →
    0x411203(id, 0)). Creature +0xa is its own id, written at 0x41154f.

So animals stay near where they were placed: within 10 cells of the anchor and in the same region.
They do not herd, flee, follow anyone or migrate.

### 2.4 What animals do not do [V by absence unless noted]

- **No eating or starving.** `AnimalFoodList` (+0x1c0/+0x1c4) is read only by its parser and the
  free routine. Accessor 0x402f83's callers read only +6 (`AnimalHuntable`). `Energy` (+0x16c)
  has no reader in game logic: the one `+0x16c` read at 0x40ebc8 is on a GUI object.
  `AnimalNoNecessityToEat` (+0x1c7), `AnimalSimpleMovement` (+0x1c8) and `AnimalChildInterest`
  (+0x1c9) are written only (the `+0x1c8` compares at 0x40f306.. and 0x43c979 are on other
  structures [I]).
- **No reproduction.** 0x41102b (create creature) has four callers: births of human babies
  (0x41555f, job 4/5), a command-queue creation (0x42d15b; [I] script/AI `CreateCreatures`),
  mission `SetCreature` (0x435ba3), and the rabbit spawner (§2.5). Fish and sheep are never
  created during play.
- **No attacking.** Bears, bison and boars are placid (combat/behaviour.md §7; M p.29).
- **No ageing or natural death** in the animal branch. Animals leave the map only by:
  - a hunter's kill, which leaves the corpse;
  - a fish catch on `fish 01`, with no corpse;
  - a wander with no legal step, with no corpse;
  - deletion flag 0x20 (0x41b73f), set elsewhere [U].
- The sheep's and mule's `Corpse` is therefore never used: they are not huntable, and only the
  kill actions pass leaveCorpse = 1 [I].

### 2.5 Rabbit respawn at hunter tents [V]

0x41802a runs every **3600 ticks (5 min)**: gate `tick % 3600` at 0x41b222, inside the
`% 120` gate. For each house named `hunter_tent` (string compare at 0x418060):

1. It skips the tent unless 0x4188ba(house, 8) finds an inhabitant slot (house +0x1c, 12 slots
   of 4 bytes) whose flag byte has bit 3 set. That bit marks the tent's employed hunter [I].
2. It caps spawns at 3 tents per player per pass (counter at 0x418080).
3. From the house reference cell it probes cells with the cadaver/huntable test 0x455f48.
   - The walk does 9 rounds. Each round steps once in direction 4 and then `r` times in
     direction `r`; directions 6..9 are no-ops in the cell-step helper 0x423eda.
   - So it probes about 19 cells, mostly toward direction 4, up to about 9-14 cells out. This
     looks like a broken ring walk, but it is what the code does.
4. If none of them holds a huntable animal or a cadaver, it walks 4 cells in direction 4. It then
   tests the cells 5, 6, 7 and 8 steps out in direction 4 with 0x4563d3(cell, null).
   - With a null second argument that function skips the creature check, so the test is only
     0x41dbf6(cell) = cell flag bit 0 (0x41cce2) clear. That this means "passable" is [I].
   - A creature already on the cell does not block the spawn.
5. On the first such cell it creates **one rabbit (180)** for player 255 (0x418159).

The probe calls 0x455f48 on cells directly, without the walk-flag search. A huntable fish on a
probed water cell therefore also suppresses the spawn [I].

Direction 4 is the "y−1" step of 0x423eda: NW in behaviour.md's 0 = E .. 5 = NE numbering [I].
This is the only animal respawn in the game. Snow rabbits, boars, bears, bison, fish and sheep
never come back.

## 3. Huntsman (hunter_tent, jobs 56 / 12)

### 3.1 Target [V]

0x455f48(cell, &id) accepts a cell when either:

- it holds a Mode-31 landscape element (a **cadaver piece lying there**; id stays 0xffff), or
- its creature list (0x41ca23, entries in `[0x4bcb50]`, entry byte +1 == 0) holds an animal
  whose type has `AnimalHuntable`; id = that animal.

With search count 1 the hunter takes the first such cell the search reaches from the
working-area centre, radius JobWalkRange 100. That this is the nearest one is [I] (§1.2). Nothing reserves a target, so two hunters can pick the same animal. Fish are
huntable in the data, but the walk-flag search should never offer water cells to a hunter [I].

### 3.2 Work_GoHunting states (0x45a038) [V]

| State | Address | What happens |
|---|---|---|
| 0 | 0x4586c7 | retry counter +0x10 = 0; next |
| 1 | 0x457557 | job search; fail → task fails. Else walk to the found cell (0x452da6); arrival → 2 |
| 2 | 0x4586d0 | Search again. **Cadaver on the target** → state 4, then the range test below takes it to 5. **Animal**: if it is on a neighbouring or the same cell (0x424250, 6-neighbour ring test) or within hex distance < 16 (0x423e23, 0x458763), turn to it (0x45321e) and go to 3. Otherwise walk to it again (retry counter +0x10); arrival → 3 |
| 3 | 0x458788 | Re-test the target cell with 0x455f48. If it is gone, retry from state 1 (retry counter +0x10). If an animal is found, **freeze it**: 0x4130ce(animal, 20) = stop + stand 20 units (240 ticks). If it is adjacent or on the same cell, play **Prick** (anim 2000); else play **SpearThrow** (anim 2002) toward it (0x452ca5); end of animation → 4 |
| 4 | 0x458197 | walk to the target cell (0x452d4f); arrival → 5 |
| 5 | 0x45883a | If a Mode-31 element is on the target cell, play PickUp (1002) there (event 120 → action 0: carry that pile's good ×1, apply event 2 to it); end → 6. Else → 6 empty-handed |
| 6 | 0x456ca0 | push task 33 Goto_Workhouse (carry home and deliver); its end → 7 |
| 7 | 0x45886f | 0x412b8d(1, 1); task succeeds |

**Retries [V].** States 2 and 3 share the one retry byte +0x10. It is zeroed only in state 0,
and state 3's retry goes back to state 1 without clearing it. So there are at most 4 retries in
total (re-walks plus lost targets) per hunt; the next retry fails the task.

**Kill [V, behaviour.md §7].**

- Prick's event 127 (frame 16) kills the first huntable animal on the target cell outright.
- SpearThrow releases a kind-0 projectile at frame 12. It flies `max(3, 2d + 3)` ticks; on
  landing action 8 kills the first huntable animal on that cell, if the hunter is still in the
  animation.
- Since state 2 only throws at d < 16, `12 + 2d + 3 < 57` always holds, and the 240-tick freeze
  keeps the animal on the cell.
- There is no life, damage or miss chance: hunting is an instant kill.
- The kill is 0x411203(animal, 1). It places the type's `Corpse` element on the animal's cell if
  the cell is free, or after removing an element with FlagSet bit 2 (damage.md §death).

### 3.3 The cadaver chain [D landscapedefs; V event-2 transition 0x41e34f]

Each pickup is one Cadaver (good 27) and advances the element by `AddNextLandscape 2`:

| Animal | Elements | Pickups |
|---|---|---|
| rabbit, snow rabbit | `good_cadaver_02` → `_03` → remove | **2** |
| boar (also the unused sheep and mule corpse) | `good_cadaver_01` → `_02` → `_03` → remove | **3** |
| brown bear, ice bear, bison | `…_01` → `_02` → `_03` → `_04` (all Mode 31) → `_05` | **4** |

`_05` is Mode 0 with no successor: a carcass remnant that stays. It has FlagSet 2, so a later
corpse or skeleton placed on that cell removes it.

One hunt trip brings home one piece. The rest of the carcass is found by the next searches,
because 0x455f48 accepts Mode-31 cells [V]. If the search is nearest-first [I], the hunter
normally clears the carcass before chasing a new animal. The carry walk types are `Walk_Cadaver` 2003 [D].

### 3.4 Delivery [V, spec_production §2.2]

Delivering a Cadaver at the tent adds `rate/10` tenths to **Pelt (4) and Food (2)**
(0x4572a3, 0x457324); rate is 100/25 per bonus. One rabbit is therefore 2.0 pelt + 2.0 food for a
plain trainee, a boar 3+3, and a bear or bison 4+4.

## 4. Fisherman (fisher_tent, jobs 54 / 13)

### 4.1 Target [V]

The handler 0x456083(cell, &water) accepts a cell that passes 0x424294 (→ 0x42291c(x, y),
meaning [U]) and lies next to a region of kind 1 whose huntable counter (+0xc) is non-zero, that
is, water that still holds fish. It works on a **half-resolution grid**:

1. 0x4243b9 converts the placement cell to a coarse cell (0x42285a).
2. It makes the ring-1 walk of 0x424250 on the coarse grid: one step in direction 4, then steps in
   directions 0..5 (0x4243fc is the coarse-grid step).
3. It tests the coarse cell reached after steps 0, 2, 4 and 5; the cells after steps 1 and 3 are
   skipped (0x4560b9..0x4560be). That is 4 of the 6 coarse neighbours.
4. Each tested coarse cell is converted back to the placement cell `(2x + (y & 1), 2y)` (0x422839
   in 0x41c932). Its region is read from the byte map `[0x4bd050]`.

So the water cell is about two placement cells from the shore cell. `&water` receives it in
placement coordinates. The search returns the shore cell (radius 100/3, one of the first two
matches at random). The task target (+0x12/+0x14) is set to the water cell (0x45384d..0x453860).
Why steps 1 and 3 are skipped is [U].

**The fisherman never targets a fish creature.** He fishes a water body. Which fish pays is
decided at the catch.

### 4.2 Work_GetResource for the fisherman [V]

| State | Address | What happens |
|---|---|---|
| 0 | 0x457549 | clear the carried good, job search, walk to the shore cell |
| 1 | 0x457529 | turn toward the water cell |
| 2 | 0x4574e5 | 0x45327b picks **Angle** (2000) with "no pickup" flag 0 (0x4533d6), and he plays it toward the water. Flag 0 advances the state at once (0x457524 → 0x459dee) [V]; the animation's end then advances it again, so state 3 (PickUp) is skipped [I: assumes the interpreter is not run while the animation plays] |
| 4 | 0x457436 | Register the carried good (0x455b4e). A man → push task 33 Goto_Workhouse |

**Catch** (Angle event 129 at frame 462, ungated; action 10 at 0x45b405):

1. Take the region of the target water cell.
2. 0x42274a(region) scans the whole map row by row (y outer, x inner) for the **first** cell in
   that region holding a fish (type MasterJob 186..190). It is not the nearest fish.
3. That fish is a `fish 01` (186): it is removed with no corpse (0x411203(id, 0)), which
   decrements the region counter.
4. It is a `fish 0n` with n > 1: its job and type step down to `fish 0(n−1)` (0x422812..0x42282c).
5. If a fish was found, the fisherman carries **Food (2) ×1** (0x45b431 → 0x45a347).
6. If none was found, he goes home empty. The carried-good check at 0x457444 compares a
   zero-extended byte with 0xffff, so it never takes the "nothing carried" path [V].

So **a `fish 0n` creature is n catches**, and fish are a finite stock per water body:
`Σ n` over the fish placed in it. Most placements are `fish 05` (4411 of 5436 fish placements,
job-data.md). Delivery adds `rate/10` tenths of Food (spec_production §2.2): 1.0 per catch for a
plain trainee.

Fish keep wandering inside their water region near their anchor (§2.3). Fish 186..190 differ
only in their walk art (`Fish_Walk`, `_2`.. `_5`). That the art shows the school shrinking is [I].

## 5. Shepherd (shepherd_house, jobs 63 / 20)

### 5.1 Work_Shepherd [V]

**Search** (job search, kind 11, at 0x453a70):

- From the **house reference cell**, radius 100, one of the first two cells holding a creature
  whose MasterJob is **185** (a woolly sheep, 0x4561de). A `sheepnude` (193) is never chosen.
- On success it calls 0x41433f(1002, 0) on the shepherd [U meaning].
- It freezes the sheep (0x4130ce(sheep, 20), 240 ticks) and the shepherd walks to the sheep's
  cell.

| State | Address | What happens |
|---|---|---|
| 0 | 0x457557 | search as above; fail → task fails |
| 1 | 0x458899 | On arrival, look for a woolly sheep **on his own cell** (0x45618f(mypos)); none → task fails. Stop the sheep, start its `Sheep_Work` (2000, 235 frames) in its facing (0x402dcd, 0x4145e9), and play **Shear_N** (2000, 232 frames) himself; end → 2 |
| 2 | 0x456ca0 | push task 33 Goto_Workhouse |

**Shear** (event 132 at frame 230, gated on the last play; action 13 at 0x45b39a):

1. The woolly sheep on the shepherd's cell becomes `sheepnude` (job and type 193) and is set to
   its stand animation (1000).
2. The shepherd carries **Wool (9) ×1**.
3. Delivery adds `rate/10` tenths of Wool, with rate 100/25 per bonus by the `Production`
   default (spec_production §2.1-2.2).

**Wool per shearing is exactly one carried unit** (1.0 wool for a plain trainee).

### 5.2 Herding and regrowth [V]

- The shepherd does **not** herd, lead or pen sheep. Sheep wander within 10 cells of where the
  mission placed them (§2.3). A shepherd's house must be built within his search radius of
  existing sheep.
- There is no sheep breeding. Sheep are a fixed flock (1120 sheep and 10 sheepnude placements in
  all missions, job-data.md).
- Wool regrows only through the idle roll in §2.3: on each idle decision a nude sheep has a 1/12
  chance (r % 12 == 0) of becoming woolly again.
  - A decision follows the end of every stand (12..192 ticks) or wander walk (1..8 steps).
  - That gives on average 12 decisions per regrowth. Of those, 4 are stands averaging 102 ticks;
    the walk time per step is [U].
  - A frozen or sheared sheep does not decide while its request runs.

## 6. Timings

| Item | Value | Tag |
|---|---|---|
| Prick | 27 frames; kill at frame 16 | [D] |
| SpearThrow | 57 frames; release at frame 12; flight max(3, 2d+3) ticks | [D] / [V 0x43180b] |
| PickUp / Drop | 19 frames (take at frame 10) / 22 frames (event at frame 10) | [D] |
| Angle | 471 frames; catch at frame 462 | [D] |
| Shear_N / Sheep_Work | 232 frames (wool at frame 230) / 235 frames | [D] |
| Freeze of hunted animal or sheep | 20 units = 240 ticks | [V 0x4130ce, behaviour.md] |
| Animal stand | (rand & 15) + 1 units = 12..192 ticks, chosen on 1 decision in 3 | [V 0x411a08] |
| Animal wander | 1..8 steps in one direction, within 10 of the anchor; walk speed per step [U] | [V 0x412f35] |
| Wool regrowth | 1 idle decision in 12 | [V 0x411a1b] |
| Rabbit respawn pass | every 3600 ticks (5 min); ≤ 1 rabbit per tent, ≤ 3 tents per player | [V 0x41b222, 0x418080] |
| Hunter range for attacking | hex distance < 16, else re-walk (shared limit of 4 retries per hunt) | [V 0x458763, 0x45876b] |
| Search radius | JobWalkRange 100: hunter /1, fisher /3, shepherd /1 (unit [U]) | [V/D] |

One cycle is roughly:

- **hunter**: walk out, freeze, Prick 27 or Throw 57, walk to the corpse, PickUp 19, walk home,
  deliver; later trips collect the remaining pieces;
- **fisher**: walk to the shore, Angle 471, walk home;
- **shepherd**: walk out, Shear 232, walk home.

## 7. Corrections to earlier notes

- spec_production §3.1 "bear/ice bear/bison … (≥5)": these give **4** cadavers. `_05` is a Mode-0
  remnant that cannot be picked up. Rabbit 2 and boar 3 stand.
- spec_production §3.1 fisherman "fish creatures 186-190 … food per catch [I]": he targets
  **water with fish**, not a fish. Each catch is 1 Food and steps one fish down a level or
  removes `fish 01`.
- spec_production §3.1 shepherd "`sheep` → `sheepnude` (193) [I]; regrowth [U]": confirmed [V],
  with regrowth 1 in 12 idle decisions.
- spec_production §3.2 "Animal `Energy` … [U]": unused [V by absence].
- combat/behaviour.md §7 "On the same cell he plays Prick": Prick is played when the animal is on
  the **same or a neighbouring** cell (0x424250 is a ring-1 test). Otherwise he throws, and only
  from hex distance < 16.
- survey/job-data.md `SetCreature … <n>` "meaning unknown": **count of creatures created** [V].
- damage_verify.md "animals decrement a spawn-area counter": the counter is the **region's
  huntable count** (record +0xc), not a spawn area.

## 8. Implementation rules

1. **Animals as simulated creatures.** Give every placed animal an anchor = its placement cell
   and run the idle roll each tick when it is not busy:
   - 1/3 stand `(r & 15) + 1` × 12 ticks;
   - otherwise walk 1..8 steps in one hex direction, staying in its region, on cells it can walk
     on, within hex distance 10 of the anchor;
   - if no direction is possible, delete it without a corpse.

   A seeded RNG keeps tests deterministic.
2. **`SetCreature … n`** places n creatures on the cell. Water creatures (`WalkOn` bit 2) are
   placed only on water-region cells.
3. **Region counters.** Keep per-region counts of huntable animals: +1 on placement, −1 on any
   removal.
4. **Animals never eat, breed, age, attack or flee.** Ignore `Energy`, `AnimalFoodList` and the
   other Animal* flags except `AnimalHuntable`.
5. **Hunter.**
   - Search (radius JobWalkRange from the working-area centre, nearest first, over walkable
     cells) for a cell with a cadaver piece (Mode 31) or a huntable animal.
   - Walk there. If the target is a cadaver, pick it up.
   - If the target is an animal, re-check it: within hex distance < 16 or adjacent, freeze it
     for 240 ticks and play Prick (adjacent or same cell) or SpearThrow (otherwise). Else re-walk,
     at most 4 times.
   - The kill is instant and certain on the event frame or at spear landing, and leaves the
     corpse element.
   - Walk to the corpse, pick up one piece (event 2), carry it home. The deposit adds rate/10
     tenths to both Pelt and Food.
   - Retry limit: 4 retries in total per hunt (re-walks in state 2 and lost targets in state 3
     share one counter), then the task fails.
6. **Cadaver yields**: rabbit 2, boar 3, bear, ice bear and bison 4. Leave the big animals'
   `_05` remnant on the map.
7. **Rabbit respawn.**
   - Every 3600 ticks, for each `hunter_tent` with its hunter (≤ 3 tents per player per pass):
     if the probe around the tent finds no huntable animal and no cadaver, create one rabbit on
     the first cell 5-8 steps in direction 4 (NW) from the tent's reference cell whose cell flag
     bit 0 is clear. Creatures on the cell do not block it.
   - Reproduce the probe pattern literally (§2.5) or use "within 9 cells" and record the
     difference.
8. **Fisherman.**
   - Search (radius JobWalkRange/3, one of the two nearest at random) for a shore cell. On the
     half-resolution grid (coarse cell = placement cell / 2), one of 4 of its 6 coarse neighbours
     (ring-walk steps 0, 2, 4, 5) must be in a water region with a fish count > 0. That puts the
     water about 2 placement cells away. If exact reproduction is too costly, "a water cell with
     fish within 2 cells" is the approximation; record it.
   - Walk there, face the water, play Angle. At frame 462, take the first fish of that water
     body in row-major map order: `fish 01` is removed, otherwise it steps down one level. Carry
     1 Food, walk home, deposit rate/10 tenths.
   - No PickUp. With no fish, go home empty.
   - No search hit raises the "nothing found" notification.
9. **Fish are finite**: a water body yields Σ level over its fish, and nothing restocks it.
10. **Shepherd.**
    - Search from the house reference cell (radius JobWalkRange, one of the two nearest) for a
      woolly sheep (185). Freeze it 240 ticks and walk onto its cell.
    - If it is still there, both play their 232/235-frame animations. At frame 230 the sheep
      becomes `sheepnude` (193) and the shepherd carries 1 Wool home (deposit rate/10 tenths).
    - If the sheep has moved, the task fails and the next Work cycle searches again.
11. **Wool regrowth**: in rule 1's stand branch, a nude sheep becomes woolly when `r % 12 == 0`.
    No timer.
12. **Gated events** (PickUp 120, Shear 132) fire only on the last replay of their animation [I,
    §1.3]. The creature entries list `0` after the slot id for both [D]. If that field is the
    replay count [I], they fire on their single play.
13. Animal work, kills and catches belong to the economy/job layer, not combat. Critters stay
    player 255, untargetable by soldiers (combat/SPEC.md §3.11).
14. Engine state today: animals are drawn from the mission placements and are not simulated
    (docs/PRODUCTION.md "Not modelled"; economy_tasks.odin comments). Rules 1-11 are all new
    work.

## 9. Open questions with leads

| Question | Lead |
|---|---|
| Frames per tick for creature animations (Angle 471 ≈ 39 s at 1/tick) | spec_production §0; time one fishing cycle on the original |
| Walk speed of animals and of workers per cell | walk data `z_walkdata_descriptions.cif`, creature request 3 (0x4145cd) and its executor |
| JobWalkRange unit (cells, or path cost) | 0x42605d / 0x425385 (the search expansion); measure a hunter on a map with a single rabbit at known distances |
| Whether the search really expands only over walkable cells (so hunters never target fish) | 0x42605d, its use of the flags argument (bit 0x80 at 0x4260fa) and 0x41e9a6 |
| Meaning of the `0x14` and `8` arguments of 0x42656b | 0x42605d arguments +0x14/+0x18 |
| Meaning of inhabitant flag bit 3 (0x4188ba(house, 8)) gating the rabbit spawner | writers of house slot bytes at +0x1c (job assignment code) |
| Facing bias of the wander direction | offset table 0x4aaf80 and 0x41269f |
| Who sets creature flag 0x20 (deleted at 0x41b73f) | grep `or byte ptr [reg], 0x20` on creatures |
| 0x41433f(1002, 0) on the shepherd after a successful search | 0x41433f |
| Why the fisher skips ring-walk steps 1 and 3, and what 0x42291c tests on the shore cell | 0x4560b9, 0x42291c; observe on the original |
| Which sheep is frozen when the shepherd's search picks one of two candidates: the id out-parameter may come from the other handler call | 0x42605d (how the handler's out-pointer is filled per candidate), 0x4543b3 |
| Animal `WalkRange` / `JobWalkRange`: no reader seen for animals, since the wander uses a fixed 10 | callers of 0x411ff4 / +0x166 with an animal creature |
| Whether the interpreter runs while an animation plays (it decides whether the fisher really skips state 3) | 0x4528b2 / 0x452908 (task tick, movement mode 3) |
| What the command-queue creature creation (0x42d15b) is used for (AI `CreateCreatures`?) | the command switch around 0x42d13e and `AI_MainTask_CreateCreatures` |
| Corpse placement on a cell already holding a non-removable element (no cadaver?) | 0x41e17d / 0x41e89b (damage.md) |
| Whether the hunter tent's delivery counts the cadaver against output capacity / stops when the Pelt or Food row is full | spec_production §2.4 lead 0x453f8a case at 0x4540f1 |
