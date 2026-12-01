# Verification autoplays: warrior draw, kit reach, breeding, pelts (Nov 2026)

What our engine's computer players do after the warrior-draw, kit-reach, wild-animal breeding and
pelt-reserve changes, measured in headless autoplay. This file covers our engine, not the original;
every figure is **[O]** (observed in autoplay). The rules themselves are in docs/AI.md ("The next
warrior", "Pelts are kept for a huntsman's tent") and docs/PRODUCTION.md (breeding).

## Method

- Build: `odin build src -collection:traditions=src -out:bin/ap-speed.exe -o:speed` (README,
  headless games).
- Matrix: maps `data_m/f_001.map`, `f_005.map`, `f_010.map` x seeds 1-3, 300 game minutes each,
  `--ai script --truce-soldiers 30 --trace-sites`, the nine games in parallel. 36 player-games.
- Traces were read with scratch scripts (not kept): per player the kit draws, stalls and the step
  before each stall, warriors armed by kit, animals per species per minute, and at minute 299 the
  pelts held/fetchable, people and warriors armed.
- Runs (the trace folders are under `test-tmp/`, not tracked):

| Run | Code | What changed |
|---|---|---|
| verify | before the fixes | weighted draw and breeding in, no hunting floor, no reach check |
| verify2 | 1753351 | hunting floor (breed_keep 2), mate range 12, stall rule, dead-food rule |
| verify3 | 46c5c23 | nested unlocks followed by the reach check, review fixes |
| verify4 | 2b0dd41 | pelt reserve and supply-pelts |
| verify5 | 816d1af | the hold needs a tent a man could work |
| verify6 | e6cb2b7 | hunting judged at the huntsmen's 40-step reach, builders' goods only, pelt brake, herd target, no teardown with pelts |
| verify7 | 8669c3e | review fixes: enemy keeps, owed tent sites, brake releases men |
| verify8 | 96d9109 | a species' last animals not deleted when boxed in |
| verify9 | de65c25 | review fixes: release waits a ground-memory, stranded workshop pelts used, no hold while a tent site waits, boxed-in kept animals move to an open cell |
| verify10 | c33a213 | the shepherd's working area flooded from the door, new traces (kit_chains_verify9.md) |
| verify11 | 513a415 | keep-staffed leaves a supplier alone, reach loops refused, garrison draws none, kits in stock drawn last |
| verify12 | c7a1bd2 | a recruit on his way is not free, one recruit at a time, idle tradesmen recruited |
| verify13 | 8119cce | no idle builder recruited, nor a man a site of his trade will want; kits in stock only with a staffed barracks |
| verify14 | 10d5313 | a recruit on no errand and fed and rested to 50 %; recruit-order trace (kit_chains_verify9.md) |
| verify15 | f7e5ef5 | the recruit bar at 30 % |
| verify16 | ae15f89 | give-births without `population < population-limit` (docs/AI.md, "No people limit"); before main's stop of weapon workshops at ten of each military good (2b04319) was merged |
| verify17 | 2533b52 | shepherds' sites need a sheep within 8 steps, sheepless shepherds' houses torn down (shepherd_sites_verify16.md); carries main's weapon-workshop stop |
| verify18 | 50cd8bb | shepherds' sites within 15 steps of a sheep, torn down only with none within the shepherd's 40-step search |
| verify19 | 62df553 | a shepherd's site scored by twice its walk to the nearest sheep |
| base20 | f2cfbbe | verify19's rules with main merged, rerun as the baseline for verify20-23 (teardown_replacement.md) |
| verify20 | 0c41993 | a dead house torn down only once a replacement has been found; dead houses take nobody new |
| verify21 | 0b34125 | pursue-kit looks past dead houses; only land houses gated as dead |
| verify22 | 9631787 | a failed replacement search waits on its own, not in the row's retry wait |
| verify23 | 65131be | a dead land house has no free places |
| verify24 | b8e74bb | a dead wood hut no longer bars a first wood hut the tribe cannot pay for |
| verify25 | 7fa72bb | a dead house without a replacement comes down when a site wants its refund |
| verify26 | 960e95e | a player with no store builds one, paid for or not; same games as verify25 (no store fell). The rule's effect was measured on replays of verify24's store losses (hunters_without_store.md) |
| verify27 | 41dbf33 | an army that beat the defenders tears the whole base down (docs/AI.md, "Then the whole base"): houses lost 163 → 364, people 4583 → 4313, warriors armed 708 → 605, score 53364 → 43086, nobody wiped out |
| verify28 | b83f06a | armies set out only with food and sleep at 90 % (was 50 %), soldiers in no army kept there. Against verify27: army minutes 399 → 551 (mean stretch 5.3 → 7.3 minutes), armies formed 331 → 212, attack orders 9810 → 5664, houses lost 364 → 323, killed 493 → 571, people 4313 → 4307, warriors armed 605 → 501, food stored 10197 → 8817, starved 4 → 16 (13 of them f_001 seed 3 player 0, razed by the garrison, which had not attacked him in verify27), score 43086 → 39342; nobody wiped out. f_010 player 2's soldiers hovered at 86-89 food and missed the line: 15-19 armies against 44-53. Superseded by verify29-30 (not on main) |
| verify29 | 31c58a9 | an army gets ready before it sets out: each soldier sleeps until his sleep is full, then eats until his food is full (99 % counts as full), at most 240 s; idle soldiers and selection back at 50 %. Against verify27: armies 331 → 237 (17 more broke up after getting ready), houses lost 364 → 317, killed 493 → 533, people 4313 → 4208, warriors armed 605 → 605, food stored 10197 → 8674, starved 4 → 13, score 43086 → 40960; mean getting ready 74 s. The f_001 garrison (soldiers only, a fixed food stock) ate its stock to 0 getting ready, 3 starved in each game, its soldiers 33-41 → 10-38. f_005 seed 2 player 1 left 43 soldiers out at 240 s: armies formed every 6 minutes sent soldiers at 93-98 % food to eat, 2-7 points a meal, and 20-30 of them waited on one store holding 8-14 food, most searches failing on food promised to the others [O: probe]. With probe prints over the same games: no soldier left an army for hunger, tiredness or an errand; 178 left by dying, 72 for stalled walks, 23 of those within 60 s of setting out in 3 of 237 armies, all soldiers just back from failed meals |
| verify30 | bbe8191 | the user's rule: every soldier of the army is sent to sleep, then eats until he has been over 85 % food (one already over it eats nothing). Against verify27 (and verify29): armies 331 (237) → 333, broken up after getting ready 17 → 10, soldiers left out at 240 s 43 → 0, mean getting ready 74 → 56 s, houses lost 364 (317) → 286, killed 493 (533) → 557, retreats 46 (31) → 35, people 4313 (4208) → 4362, warriors armed 605 (605) → 647, soldiers 613 (565) → 593, food stored 10197 (8674) → 10722, starved 4 (13) → 5, score 43086 (40960) → 45424; nobody wiped out. The f_001 garrison: nobody starved, food left 55, 26 and 0 (verify27 81, 60, 60). Army minutes (marching only, getting ready not counted) 399 (343) → 350 |
| verify31 | bdbed42 | the user's rule: no attack the food cannot feed. No army when the store meals that take its soldiers over 85 % exceed the food in stores and food houses, or a soldier who must eat has none within 50 cells; called off while getting ready when that comes true, or when not all are ready after 240 s. Against verify30: armies 333 → 216, called off for food 7, not formed for food 4458 decisions (every 10 s), houses lost 286 → 221, killed 557 → 280, score 45424 → 56595. f_010 player 2, 36-52 armies a game in verify30, sent none: it held 62-74 food for 15-22 meals, but 2-4 of its soldiers stood 54-55 cells from it [O: probe] |
| verify32 | e76e4a5 | each meal of a soldier getting ready ordered at the door of the nearest house with food; only the total food checked. Against verify30 (and verify31): armies 333 (216) → 279, called off for food 0 (7) → 3, not formed for food 0 (4458) → 352 decisions, 347 of them the f_001 seed 3 garrison after its food ran out, houses lost 286 (221) → 407, killed 557 (280) → 452, people 4362 (4553) → 4115, warriors armed 647 (623) → 518, food stored 10722 (11365) → 9486, starved 5 (7) → 6, score 45424 (56595) → 39582; nobody wiped out. f_010 player 2 sent 21, 47 and 69 armies. Score by game went both ways (f_005 seed 3 and f_010 seed 2 up; f_001 seed 3, where the garrison took 78 of player 0's houses, and f_010 seeds 1 and 3 down) |
| verify33 | 0344dbb | the user's rule: no school; pioneer staffs every empty workshop no free man can work by Change Trade, from a house the man may leave, a food house too (keep-food-men 0). Against verify32: school builds 22 → 0, enrol orders 154 → 0, pioneer sends 844 → 10836, staffed 620 → 1170, houses lost 407 → 295, killed 452 → 536, armies 279 → 209, people 4115 → 4065, warriors armed 518 → 528, soldiers 570 → 496, masters 1198 → 1071, trained 1273 → 1143, food stored 9486 → 8433, starved 6 → 11, pelts held 1069 → 748, score 39582 → 38270; nobody wiped out. Most sends: f_005 seed 1 player 1 1734, f_010 seed 2 player 0 1188. A probe printing every staffing order (f_005 seed 1, f_010 seed 2, f_001 seed 1) found men going round in two loops: a lone man went between two empty houses every 5 s on the strength of a man who could take either place, and pioneer sent the lone man back, not that man (f_005 seed 1 player 1, a shepherd between the shepherd's and shoemaker's houses, 130 moves in 15 minutes, the hunter master counted on staying in his full tent; f_010 seed 2 player 1, a miner among the miner's, smelter's and potter's houses, 526 moves in 107 minutes); build-food, feed or staff-empty-food took a workshop's lone man into a food house one place short and pioneer took him back (f_010 seed 2 player 2, a goldsmith 400 moves in 150 minutes) |
| verify34 | 1b5457e (measured on b862d98, before ff4d15e) | pioneer sends a man whose house needs nobody after him first; a lone man only when pioneer has such a man for the house he leaves; a kept house's spare man may go; a food house's man only while it keeps as many men as feed fills it to, a hunter's tent once it has had more men than game for 30 s. Against verify32 (and verify33): pioneer sends 844 (10836) → 408 (25-62 a game), staffed 620 (1170) → 1006, school builds 0, houses lost 407 (295) → 359, killed 452 (536) → 557, armies 279 (209) → 201, people 4115 (4065) → 4420, warriors armed 518 (528) → 602, soldiers 570 (496) → 549, masters 1198 (1071) → 1118, trained 1273 (1143) → 1193, food stored 9486 (8433) → 9748, starved 6 (11) → 4, pelts held 1069 (748) → 863, score 39582 (38270) → 41071; nobody wiped out. Masters stay below verify32's, which schools still made. With the spare man first and the food rule only, the probe still found a third loop: two lone men went between the miner's and stone collector's houses 136 times in 53 minutes, the man counted on a kept house's spare woodworker pioneer did not take then (f_001 seed 1 player 0); hence the kept house's spare man and the lone man's check. With all of it, over 150 minutes (f_005 seeds 1 and 3, f_010 seed 2, f_001 seed 1): 35-48 pioneer moves a game, at most 7 for one man (a goldsmith whom feed or build-food and pioneer still passed between his house and a hunter's tent 1-2 minutes apart as its game count flickered). Not measured together with ff4d15e's war changes (verify35) |
| verify35 | ff4d15e (on 0344dbb, staffing by Change Trade) | a player with no defence near is the weakest target (more houses first on a tie); an army walks to a house's door, its flood from the open cell nearest the goal, and passes over a house it finds no way to; a lost store is rebuilt where the people stand. Against verify33 (same base): houses lost 295 → 1501 (60-167 for 13 player-games, who rebuilt and lost again), attack orders 7593 → 23524, armies 209 → 76 (each stays out tearing houses down), retreats 16 → 37, not formed for food 266 → 18 decisions, killed 536 → 520, people 4065 → 3649, warriors armed 528 → 512, soldiers 496 → 496, food stored 8433 → 5054, starved 11 → 7, score 38270 → -6717; nobody wiped out (people are spared). Before (probe on b862d98, f_005 and f_010 seeds 1-3): 123 armies whose defenders were gone went home at once, the house they were to walk to a blocked cell (its door open in 121), 38 marches to a defender or manned house failed so too, 15 armies were beaten; one storeless player's new store stood with 8 of his 76 people within 15 cells (f_010 seed 1, player 0) |
| verify36 | e85ecd9 (on main ef07f9c: verify35's rules and the pioneer churn fix) | the user's rule: once the defenders are gone the army kills the target's adults (children cannot be struck) before his houses, and marches to his people when no house is left; a player with people and no house stays a target, one with nobody on the map is none. Against verify35: players wiped out 0 → 17 of 36, killed 520 → 1997, people 3649 → 1509, houses lost 1501 → 707 (fewer rebuilt), attack orders 23524 → 33841, armies 76 → 65, retreats 37 → 37, soldiers 496 → 341, warriors armed 512 → 452, food stored 5054 → 3493, starved 7 → 3, score -6717 → -38730. Left alive: f_005 seed 1 the Mayans alone (146); seed 2 both Native tribes and the Mayans, the Vikings 1; seed 3 the second Native tribe (75) and the Mayans (5); f_010 seeds 1 and 3 the Mayans (49, 53) and one Viking in seed 3; seed 2 the Mayans (62), the Natives (174) and 2 Vikings; f_001 both players in every seed (the garrison 13-22) |

## Summary

- **The draws follow the shares; the warriors armed do not.** In verify8 the draws split
  38 / 29 / 32 % (spear / archer / sword) against shares of 40 / 25 / 35. But 75% of the men
  armed are spearmen, and more players arm one kind only than in verify3.
- **No kit is drawn that is out of reach** (0 blocked late).
- **No species dies out** in verify8. Several end at the hunting floor of 2 (see Breeding).
- **Pelts.** Players ending with no pelt fell from 20 to 11 of 36. Kills and pelts held about
  tripled, warriors armed doubled, and people rose 3.6%.
- **One map lost out.** f_001's civilian player armed fewer men than before (see Open).

## Results

### The warrior draw follows its shares; the men armed lean to the spearman

Shares are spearman 40, archer 25, swordsman 35 (`SCRIPT_KIT_SHARES`).

| Run | Draws (spear / archer / sword) | Armed (spear / archer / sword) | Players arming one kind only |
|---|---|---|---|
| verify | 422 / 135 / 35 | 101 / 85 / 106 | 17 of 36 |
| verify3 | 300 / 256 / 285 | 91 / 42 / 76 (44 % spearmen) | 13 |
| verify4 | 305 / 244 / 273 | 148 / 53 / 67 | 12 |
| verify6 | 397 / 311 / 340 | 287 / 60 / 53 | 16 |
| verify7 | 402 / 306 / 334 | 336 / 60 / 51 | 17 |
| verify8 | 401 / 307 / 334 (38 / 29 / 32 %) | 335 / 60 / 51 (75 % spearmen) | 18 |
| verify9 | 378 / 298 / 331 (38 / 30 / 33 %) | 310 / 60 / 54 (73 % spearmen) | 14 |

- In verify the swordsman was almost never drawn: its kit was out of reach and the draw was not
  reach-aware.
- From verify3 on, all three kits are drawn. The archer comes out above its 25 share and the
  spearman below 40. A kit set aside after a stall drops out of the first pass, and the
  spearman's chain (joiner) stalls most often.
- Kits blocked late in the game: 0 in every run from verify3 on. Once the reach check covered
  nested locks, no player waited with a kit out of reach.
- **The men armed do not follow the draws.**
  - In verify8 about 84% of spearman draws end in a man armed with that kit, against about 20%
    for the archer and 15% for the swordsman. (The armed totals also count men armed off the
    draw.)
  - Cause, from the code [V: `ai_kit_option`, `ai_arm_recruits`]: when the barracks lacks the drawn
    kit, a man is armed with the first complete kit in the fixed order swordsman, spearman, archer,
    and the draw stays.
  - The spearman's kit (spear and leather, no iron) is complete most often, more so since the
    pelt fixes brought leather. The archer's bow and the swordsman's iron come rarely.
  - How kits are armed is the user's decision; nothing is changed here (see Open).

### Breeding keeps every species alive

| Run | Species extinct at minute 300 | Born | Killed |
|---|---|---|---|
| verify | snow rabbits, ice bears (f_001, f_010) | | |
| verify3 | none | 534 | 520 |
| verify4 | none | 948 | 956 |
| verify7 | snow rabbits, f_001 seed 1 (the last two deleted, boxed in, no kill) | 1458 | 1504 |
| verify8 | none | 1456 | 1502 |
| verify9 | none (10 species at 2 or fewer) | 1511 | 1543 |

- Births track kills, though kills now run slightly ahead (1502 against 1456 in verify8). No
  species went over its placed count (the map ceiling).
- **Species that end at 2 or fewer:** 4 in verify3, 7 in verify4, 11 in verify8.
  - In verify8, on f_001 three species end at the floor of 2 in all three seeds: species 179
    (placed 15), 182 (placed 8) and 181 (placed 2, never hunted).
  - On f_010 seed 2, species 179 and 182 end at 2.
- The last two of a species are never hunted, but a herd held at the floor gives no pelts. On
  the small f_001 map, more hunting brings the herds down to the floor sooner.

### Pelts: breeding alone did not keep them coming

Every house costs a pelt, and only hunting brings pelts in.

| Run | Players ending with no pelt held | ... none fetchable | Pelts held, all players | Kills | Warriors armed | People |
|---|---|---|---|---|---|---|
| verify3 | 20 of 36 | 25 | 340 | 519 | 209 | 2560 |
| verify4 | 16 | 20 | 707 | 955 | 268 | 2520 |
| verify5 | 16 | 20 | 707 | 927 | 282 | 2528 |
| verify6 | 12 | 18 | 1139 | 1531 | 400 | 2641 |
| verify7 | 12 | 17 | 1061 | 1501 | 447 | 2653 |
| verify8 | 11 | 17 | 1062 | 1499 | 446 | 2653 |
| verify9 | 11 | 15 | 1287 | 1541 | 424 | 2652 |

- In verify3 the herds stood full on f_005, about 200 animals, yet 20 players ended with no pelt.
- At f_005 seed 2, minute 120, every tribe's hunter's tent had seen no game for up to 7199 s
  (0/3 men). Meanwhile 12-35 animals grazed 41-80 steps from each store.
- That long-dead tent counted as room for a hunter. It therefore barred every new tent
  (`ai_food_room`), and with no pelt nothing else was affordable.
- verify4 adds three rules:
  - the long-dead room exception;
  - `supply-pelts`, a tent by the nearest huntable animal;
  - the pelt reserve.
- The result: kills nearly doubled, pelts held doubled, and warriors armed rose by 28%. People
  fell by 1.6%, within run-to-run noise. 16 players still end with no pelt (see Open).

- An investigation of verify4's zero-pelt players (traces and code, each finding checked by a
  second reader) found:
  - **Tents went dead too soon.** A tent was judged dead with no game within 15 steps of its
    anchor, while hunters search 40 from the door. About 50 f_005 tents went dead 3 minutes
    after they were finished, and their crews were cut to one man while still bringing pelts in.
  - **build-food blocked supply-pelts.** A failed build-food search round the store started the
    tent row's retry wait, which kept supply-pelts off for hours.
  - **Tent sites starved.** Affordability counted pelts in workshop input rows, which builders
    never fetch, so tent sites stood unfinished at 24/32 and counted as hunting.
  - **The hold engaged too late**, at the last pelt.
  - **Teardowns lost pelts.** A torn-down tent dropped 8-16 pelts on the ground.
  - **Lone animals.** The target was a single animal, which walked off while the tent was built.
- A code review of the fixes found more:
  - game in an enemy's keep counted as huntable;
  - a tent site still owed its pelt counted as hunting;
  - men already in pelt workshops kept drawing pelts;
  - two kit material checks still counted input rows.
- All are fixed (docs/AI.md, "Pelts are kept for a huntsman's tent"). From verify3 to verify8:
  - zero-pelt endings fell from 20 to 11;
  - kills almost tripled;
  - pelts held tripled;
  - warriors armed doubled;
  - people rose by 3.6%.
- In verify7 one species died out through a different route. The last two snow rabbits on f_001
  seed 1 were deleted with no free step (0x411a5e), boxed in beside a building, with no kill.
  verify8 keeps a species' last two from that deletion (docs/PRODUCTION.md), and no species died
  out.

## Open

- **11 of 36 players end verify8 with no pelt.** Their `AUTOPLAY end pelts` lines show:
  - 3 are the f_001 garrison (player 1): no civilians, no tent placed, no hold.
  - f_005 seed 1 player 3: hold on, 1 tent placed, 9 pelt-workshop men released.
  - The other 7 (f_005 seeds 1-3 players 0 and 4, f_010 seeds 2 and 3 player 1): no hunting, no
    hold, 2-3 tents placed each, 0-22 men released.
  - So supply-pelts did place tents for them, and those tents later lost their game. Why the hold
    is off at the end is not in the trace. It could be no herd within 80 walk steps, the tent row
    waiting out a failed search, or nobody able to work a tent [I: not checked].
- **The army mix** (see the draw section): the draws follow the user's weighted random, but the
  men armed are 75% spearmen, because `ai_kit_option` arms off the draw in a fixed order. Changing
  that (for example, arming only the drawn kit, or the complete kit furthest below its share)
  is the user's decision.
- **f_001's civilian player (player 0) armed fewer men.** Swordsmen across the three seeds
  went 15 / 27 / 16 in verify3 and 10 / 15 / 6 in verify8. Three of its species end at the floor,
  so its hunting and pelts are capped; not investigated further.
- **The trace's game bands count fish.** On f_010 they overstate the land game. Left as is, so
  the runs stay comparable.
