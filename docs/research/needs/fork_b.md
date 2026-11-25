> Full static trace; where it differs from left_out_mechanics.md, that file wins.

# Fork B: soldiers' rest, equipment, barracks beer, roads

Static analysis of Cultures.exe (GOG Build 227), the disassembly (scratch analysis, not kept). Tags: [V] read in the code
(address), [D] data, [M] manual, [I] inferred, [U] unknown, [A] guessed value.
P = person block (H+0x170), T = task block (P+4). Task N's handler is table 0x459f68[N-1].

## 0. A correction that matters for every question: when the idle decision runs

The spec's R11 says the busy-branch switch runs whenever the stack empties. That is only true for a
**failed** root task. [V]

- The task step 0x456883 returns `al = 1` after a success pop (0x452b1a leaves the record cleared, and
  0x459f46 → 0x4569f7 returns 1) and `al = 0` only after a failure pop (0x452b3c, `xor al, al`).
- The executor 0x4528b2 returns "busy" whenever the step returned 1, even if the stack is now empty
  (0x4528fa). It returns 0 only when the step returned 0 and slot 1 is empty (0x4528fe).
- So:
  - **root task succeeds** → the decision returns; on the **next tick** the stack is empty and the
    **idle decision** runs (food, beer, sleep, ... at 0x45a662..);
  - **root task fails** → the same tick, the busy-branch switch on the failed command P+0x100 runs
    (0x45a52e), which nearly always pushes Waiting (1).
- Push 0x452e94 clears P+0x100 (0x452bf9: `and [T+0xfc], 0`), so a stale failure never leaks.
- The combat spec's §3.1 case 1 ("a task popped and left the stack empty → Waiting") is the failure
  case only. Waiting (1) itself ends with a success pop (state 3), so after each Waiting cycle the idle
  decision runs.

Busy-branch switch on the failed command (0x45a52e..0x45a62d) [V]:

| Failed task | Fallback |
|---|---|
| 3 Work | inside a house (creature flag 0x40): task 34 Search_Free_Position; else as default |
| 5, 13, 20, 24 | Waiting (1) |
| 21 Eat | message 0 if food < 1000 (and not 0x4120de), then Waiting |
| 29 Motivation | 0x45b941(the failed need) — try the other need — then Waiting |
| 36 Woman | inside a house: task 34; else social check 0x45b941(2), else if sim rand & 3 == 0 task 29 (talk, P+0x134 = 0), else Waiting |
| default | **soldier (MasterType 0x80): Waiting**; anyone else: social check 0x45b941(2), else Waiting |

## Q4. Soldiers' rest, and the Eat / Sleep commands

### Rule

1. A soldier reaches the idle decision regularly [V]:
   - **No house** (field soldier, posted with Go to): his loop is Waiting (1) → success → idle decision
     → Soldier_Guard (13) → with no enemy in reach Soldier_Guard state 0 pops failure → busy switch
     (failed 13) → Waiting. One loop is one Waiting cycle, 72 ticks = 5.98 s (combat spec §3.2) plus
     2 ticks [I]. After a strike, Soldier_Guard pops success (state 3) → idle decision directly.
   - **Barracks** (house type State bit 64): Goto_Workhouse (33) then Stay_in_barracks (51). Its loop
     state 1 (0x459273) checks every tick: if **sleep < 2500 or food < 2500**, pop success (leave the
     task) → idle decision. Food < 2500 also sends message **0x12** (0x4592ca) [V].
   - **Other house** (tower etc.): Guard_House (47) shares the same check in its state 2 (after each
     scan cycle, same code 0x459273) [V].
2. The idle decision for a directly controlled type (CT+0x164 & 0x100), in this order [V 0x45a92b..]:
   1. food < 2500: drink beer (R5 / Q10); if food is still < 2500, message 0 (no 0x412099 check, so
      it is sent at every such decision) [V 0x45a9cc..0x45a9f2]. He never pushes task 21: he does not
      look for food himself.
   2. position check (task 34 if his cell is not a free standing cell) [V 0x45a9fd].
   3. **sleep < 2500: task 24 Sleep** [V 0x45aa81].
   4. Soldier: no house → Soldier_Guard 13; barracks → 33; other house → 47 [V 0x45abd1..0x45ac3c].
      A non-soldier directly controlled type (scout) → Waiting [V 0x45abfc].
   - No social check ever (the soldier branch at 0x45abd1 comes before 0x45ac41).
3. **Sleep task 24 for a directly controlled type** [V 0x4579c4]:
   - state 0 jumps straight to state 4 (0x457a19); no walk home;
   - state 4: find a free spot nearby (0x45312b) and walk there; none → the task fails;
   - state 5: play slot 1001 `*_Work_Sleep` (soldiers: `Infantry_Work_Sleep` / `Pikeman_Work_Sleep`,
     325 frames = 325 ticks = 26.98 s [D]);
   - state 6: sleep += 10000 for MasterType 0x80, 5000 for a scout (0x45a1ea), else 1000 (0x457a8f).
   - So a soldier wakes full after one nap.
4. While Sleep (24) is on his stack a soldier [V, combat spec §2.1 / §3.5 / §5.1]:
   - refuses attack orders 0xE/0xF and the Eat/Sleep orders;
   - is not called to help;
   - if hit, his whole stack is cleared (he wakes with no gain).
5. **Sleep! order (0x13, 0x4554de)** [V]:
   - only for WalkOn 0x100 types, refused when Sleep (24) is already on the stack;
   - 0x455559 clears the stack, stops the walk and leaves any building (0x412909);
   - pushes task 24 directly, whatever his sleep value. So it is the nap above (+10000).
6. **Eat! order (0x12, 0x455491, picked position)** [V]:
   - same gates and clear as Sleep!, then pushes task **31 Find Food near Position** with the picked
     cell.
   - Task 31 (0x4576eb):
     - state 0: walk to the picked cell;
     - state 1: search a food source from there (0x4530c9 → 0x453da6(pos, good 2, signposts allowed,
       0)). Found: walk to it. Not found: the player's counter [0x4bcb58]+0x2c+player·0x1c += 1
       [I: a statistic], wait 10, then fail;
     - state 3: push task 22 Eat_Picking: at a house (store or producer holding food) take 1 food,
       food += 2000; at a berry bush play slot 1002 and pick 1 berry, food += 2000 (0x457b1d,
       0x45319e);
     - state 4: play slot 1000 (eat, 53 ticks [D]) and drop the carried good;
     - state 5: 0x45ce9b(player, creature, 0) [I: clears his hunger message], pop success;
     - if Eat_Picking failed: back to state 1 (search again from the picked cell).
   - **One Eat! order = one food = +2000.** Several orders are needed to fill a soldier.
   - Manual: "tell the soldier when and where to eat"; for the scout, "make his way to this spot and
     look for something to eat" [M 14.5.2.3, 14.4.10.3].

### Open
- Whether a soldier in a tower or barracks naps inside or walks out to a spot (0x45312b from inside
  a house) [U: probe].
- The barracks food loop: with food < 2500 and no beer he pops, re-decides, goes back in and pops
  again, so messages 0x12 and 0 fire every few ticks [I]. Whether the message system dedupes is [U].

## Q9. Equipment: tools and shoes

### Rule [V 0x45acd1..0x45ad54 unless tagged]

1. **Who**: only an adult man who reaches the man branch of the idle decision:
   - not a woman (her branch ends at 0x45ab03), child (task 40) or baby;
   - not a directly controlled type (soldiers, scouts: 0x45abd1 branch);
   - no urgent social need (0x45b845 false → social instead, 0x45ac4a);
   - not a student bound for school: a workplace whose type has State bit 32 (school_house, 0x419e1a)
     sends him to Goto_Workhouse (33) first.
2. **When**: at each such decision, k = P+0x13a mod 6, then P+0x13a += 1 (u8, starts at rand % 6).
   If k is even, he considers item k/2 of table 0x4b57e8: 0 wooden tool (bit 1, good 12), 1 iron tool
   (bit 2, good 13), 2 shoes (bit 4, good 16). So each item is considered once every 6 decisions, and
   on odd k nothing is considered.
3. **Conditions** (all):
   - the tribe's goods count for that good in the current statistics record is > 0 (0x42bdad(player)
     → +0xf0 + good·2) [V read; I: what it counts, probably goods held in the tribe's buildings];
   - he lacks the bit (P+0x138);
   - his type's `Equipment` mask (CT+0x18c) has the bit, **or the item is shoes** (anyone may fetch
     shoes) [V 0x45ad3e].
   - Masks [D creatures.cif]: every workshop and gathering trade, trainee and master, `Equipment 1 2`
     (both tools); merchant_trainee and scout_trainee `Equipment 4`; civilians, carriers, contractors
     and the rest none. So civilians and carriers fetch only shoes.
   - Wooden and iron tools are separate bits: a man with an iron tool still fetches a wooden one [V].
4. **Then**: push task **20 Get_Equipment** with param = good, and end the decision (no work this
   time).
5. **Task 20** (0x458a0a) [V]:
   - state 0: claim (0x455a46/0x455b1a [I: reserve]), find a source with 0x453da6(pos, good, no
     signposts, 0) — the same finder as women's task 38 and the Eat order; search radius CT+0x166 for
     goods 2, 12, 13 and CT+0x168 otherwise (shoes) [V offsets; I: which of WalkRange/JobWalkRange each
     is]. None → fail;
   - walk there;
   - state 1: the house on his cell; take 1 of the good (0x454453(house, good, 1)). Gone or no house →
     fail;
   - state 2: set the gear bit with slot 200 (0x45b9fd(bit, 1)), drop the carried good, pop success.
   - He equips at the source: no trip home.
6. **If it is gone when he arrives**: Get_Equipment fails → busy switch case 20 → Waiting (1). He
   tries again only when the 6-decision cycle comes back to that item.
7. Sources: any house the source finder accepts for the good [I: storage buildings and the producer's
   outgoing row, as for task 38]; nearest by path search, not by straight distance [I].

### Open
- What exactly the tribe count at stats+0xf0 sums (stores only, or all rows) [U].
- Whether the claim stops two men fetching the same last item [U].

## Q10. Barracks beer kit-out

### Rule [V]

1. **When**: a player command in the barracks window, option 9 "Support with beer" (text 348), for a
   soldier who is inside the finished barracks (combat spec §1.5). There is no automatic kit-out.
2. **Offered only if** the soldier has no beer bit or his beer slot is < 100 (0x415aab..0x415ac7).
3. **Cost**: barracks row 9 at 0x4ab0c8 = [26, 255, 1, 0, 255, 255, 255, 255]: **one beer good (26)**
   from the barracks stock (0x419ae3 check, 0x419990 take) [V].
4. **Effect**: 0x45b9fd(8, 1) at 0x415fb3: bit 8 set and the beer slot P+0x13e = **200** (0x45ba91,
   fixed, not added to the remainder) [V].
5. **Barracks stock**: `barracks_house` `Stock 0 26 100` (beer incoming, 10 units) [D]; carriers bring
   it (manual 13.2.1) [M].
6. **Consumption** (0x45a950), only at the idle decision with food < 2500 and bit 8 set:
   `n = min((10000 - food) / 400, units); food += 400·n; units -= n` [V]. From 2400: n = 19, food
   10000, units -19. So one beer good gives about 10 fill-ups [I arithmetic].
7. **No time wear** (0x45bc44 skips bit 8) and **the bit is never cleared** at 0 units: the only
   clearer is 0x45b9fd(bit, 0), called only by the tool/shoe wear (0x45bc85, 0x45bcbc) [V for the
   callers listed; I that no indirect path clears it]. At 0 units drinking gives n = 0, and the window
   shows 0% (units·100/200, 0x450296).
8. Window: "Beer" row = units × 100 / 200 % [V 0x45027a..0x45029f; M 14.6.8.4.5].

### Open
- Whether a release (option 10) or discharge clears bit 8. The manual says discharge loses the beer
  [M p.49]. P+0x138 writers outside the needs code (0x47510e, 0x480dd5, 0x49215f, 0x49274b) are
  probably save/load and memcpy [U].

## Q13. Roads

### Rule

1. **The road layer** is the map chunk `rtsm`, u16 per cell, saved and loaded at 0x421c33 into
   map+0x7c = [0x4bd048] [V].
   - bit 0: an overlay is present;
   - bits 0x30: its kind: 0x00 road, 0x10 water channel, 0x20 snow path [V for the tests; I names from
     road.cif `road`/`river`/`snow` and the call sites below].
2. **Road predicate** 0x41f5b2: bit 0 set and (bits & 0x30) == 0 [V]. Water and snow overlays are
   not roads.
3. **Writers** [V]:
   - map load (preplaced);
   - animation action 3 (0x45af68), a contractor's road-building event: makes the event cell a road
     (0x43664b → 0x41f490 → 0x41f3b0(pos, 0)), and each of the 6 neighbours that carries this player's
     planned road marker ([0x4bd06c] list, type 1) and is not yet a road. A new road also removes snow
     overlays (state 0x20) on adjacent cells (0x41f55a);
   - action 5: water channel, state 0x10 (0x41f535, "dig for water" [M 14.2.2.2]).
   - Task 7 Construct_On_Position (0x457ff1) dispatches on the marker type: 1 road (needs a carried
     good, skips cells already road), 3 water.
   - Nothing writes the road bit on walking [V: only these two setters].
4. **Effects** [V]:
   - **Needs cost per completed step** (0x4122e6 → 0x41d3bf): 10 × (road ? 1 : 2), then halved for
     soldiers, merchants and shoes. Tested on the creature's cell at step completion [I: the arrival
     cell].
   - **Walking speed** (0x41723f, step start): speed = walk type's speed (+0xb4), −2 uphill / +2
     downhill (height difference ≥ 2), then **× 6 / 4 if the destination cell is a road** (0x4172f1),
     halved for direction codes 10/11 [U meaning], at least 1. So roads make walkers 1.5× faster
     [M "walk much faster", 15.10].
   - **Path search** (0x4259c4, 0x42605d): for a creature whose WalkOn mask (CT+0x164) has bit 4, a
     step between two road cells costs 1, other steps the terrain value (+0x72 of the region records
     at [0x4bcf70]) clamped to 1..4 (1000 = blocked) [V structure; I semantics]. Every walking human
     has WalkOn 4 [D], so settlers prefer roads [M 11.12 "they will use them automatically"].
   - Some placement searches skip road cells (0x423b41, 0x456026) [V; I: build sites, sleeping or
     planting spots].
5. **Which maps have roads** [D, scan of every `rtsm`, scratch analysis, not kept]: finished road cells (0x01):
   c1_01 88, c1_10 76, c1_11 352, f_001 303, f_003 241, f_008 22, m_003 211, m_009 404, m_013 234,
   m_014 2756. Ice Age f_009 has none (6905 snow, 1246 water cells).

### Open
- The meaning of direction codes 10/11 in the speed halving [U].
- Whether the needs cost tests the cell left or the cell entered [I: entered].

## Probe recipes

All on GOG Build 227 with the probe's needs columns (person+0x126/0x128, +0x138, +0x13e, top task id
and state, P+0x100). Use `speed` to fast-forward waits.

| # | Question | Mission | Setup | Log | Expect |
|---|---|---|---|---|---|
| B1 | Field soldier sleeps by himself | f_009 (player 0: archers 80 ×3, soldier_c 84, spearmen 86 ×2; barracks at 75,186) or f_001 | `poke` a field soldier's person+0x128 (u16) = 2000 | task id/state per tick, sleep, animation id | Within one Waiting cycle (≈74 ticks): task 24, state 4→5→6, slot 1001 for 325 ticks, then sleep +10000 (capped 10000) |
| B2 | Barracks soldier leaves to sleep | f_009: assign a soldier to the barracks (ring "Assign workplace") | when he is in Stay_in_barracks (51), poke sleep 2000; later food 2000 | task id, position, flag 0x40, messages | Pops 51 the same tick; nap inside or outside (settles the open point); food < 2500 gives message 0x12 then 0 |
| B3 | Eat! gives one food | f_009 or f_001 | soldier food 2000, Eat! on a cell next to a store with food | task 31 states, food | +2000 once, slot 1000 played, task ends; food still < 2500 → message 0 at the next decision |
| B4 | Sleep! | same | Sleep! with sleep 9000 | task 24, sleep | Nap anyway; sleep capped at 10000 |
| B5 | Beer kit-out and drinking | f_009 (barracks), setstock barracks beer row to 30 tenths | Support with beer; read +0x138 and +0x13e; then food 2400 | slot, food | slot 200; after the decision: food 10000, slot 181; bit 8 stays at slot 0 |
| B6 | Option availability | same | poke slot +0x13e = 120, then 90 | barracks window `shot` | option 9 missing at 120, offered at 90 |
| B7 | Shopping cycle | f_009 or f_010, a worker with a store holding wooden tools | log P+0x13a, task id at each boundary | task 20 param 12 on every 6th decision; slot 200 at pickup; no home trip |
| B8 | Equipment gone | same | `setstock` the store's tool row to 0 while he walks | task 20 fail → task 1 |
| B9 | Road cost and speed | f_001 (303 road cells) or m_014 | walk a civilian along a road and then off it (`rclick`) | cell, step countdown, food per step | food −10 per road step and −20 off road; road steps take ceil(256/(speed·1.5)) ticks |
