# Why archer and swordsman kits rarely become soldiers (verify9, Nov 2026)

Our engine, not the original. An investigation of the verify9 autoplays (see
`verification_autoplay.md`): 4 readers (archer chain, sword chain, wool and sheep, pursue-kit) read
the traces in `test-tmp/verify9/` and `src/cultures/computer_script_ai.odin`. A second reader checked
each finding and tried to refute it. Only findings that held are listed as results. Tags: [O] seen
in a verify9 trace, [V] read in our code (line numbers are as of commit 9f53c41), [D] game data,
[I] inferred, [U] unknown. Rules of the original are cited from `docs/research/` where they apply.

## Summary

- **No archer was armed from a tunic the AI made.** All 60 armed archers are f_010 players 2 and
  4, 10 each per seed; both start with 10 tunics and 10 bows [O].
- **Made kits mostly stay in the barracks.** At game end barracks held about 91 complete sword
  kits (against 54 swordsmen armed), 43 archer kits (f_005 seeds 2 and 3, player 1) and many spear
  kits [O]. Across the 9 games 899 recruits were sent and 424 armed [O].
- **The tunic chain stops at the master shepherd.** The weaving mill (the only tunic house the
  build menu offers) unlocks with master 20, the shepherd [D]. Only f_005 player 1 in seeds 2 and 3
  earned one during play; f_001 player 0 starts with one and never got wool [O].
- **The sword chain's end is often wood-starved, and pursue-kit cannot see it**, because it counts
  wood sitting in other workshops' input rows as held [V][O].
- **The kit draw wastes picks** on kits that cannot move: the f_001 garrison (no civilians) draws
  every kit through a goods cycle the reach test accepts, and placement failures are not checked [V][O].

## 1. Kits made but not armed

| Player | Barracks at the end | Armed of that kit |
|---|---|---|
| f_005_2 P1 | 23 tunics, 36 bows; 16 leather, 14 spears | Archer 0 |
| f_005_3 P1 | 20 / 20 / 20 / 20 (archer and spear kits) | Archer 0, recruits=11 kitted=3 |
| f_001 P0, seeds 1-3 | 18 / 11 / 25 sword kits | |
| f_005_2 P0 | 13 sword, 13 spear kits | recruits=4 kitted=2 |
| f_010_1 P4 | 28 spear kits | recruits=48 kitted=20 |

- **Recruits come only from job 0** [V `ai_arm_recruits`, about line 4268; draft about 4918]. The
  barracks accepts any non-soldier (player_commands.odin, `BARRACKS_ANY_CIVILIAN`), and
  command_recruits takes any man who is not a carrier [V]. Late in the game free men all have a
  trade: f_005_3 P1 ended with 6 idle hunters (jobs 12 and 56) beside 40 kits [O].
- **About half the recruits sent are never armed** (899 sent, 424 armed) [O]. f_001_3 P0 had 12
  recruits, all drafted, 6 armed [O]. Likely mechanism [I, code read, not traced]: the recruit order
  clears his workplace, no pending entry records him, so `ai_free`/`ai_available` still see him
  as free and staffing rules can send him elsewhere; the 30 s loop can also re-order the same man.
- **Population sits at the cap** (people 80, ordered 0) in the kit-heavy players [O]. In f_005_2 P1
  free was 0-2 from minute 246, so even a wider recruit test finds few men there [O].
- **Pursue-kit keeps chasing a kit that is already in stock**, and even frees workers for it
  (step Freed toolsmith in f_005_2 P0 and f_005_3 P0 while sword kits sat in the barracks) [V][O].
- The fixed arming order (swordsman, spearman, archer) is the user's decision and was left alone.

## 2. Archer kit: bow and tunic

- Bow: weaponsmithery_bows_house, wood + pelt [D job-data]. Bows are made and pile up in barracks
  wherever the house stands (f_001 P0 made 81/79/106) [O]. Not the bottleneck.
- Tunic: webmill_house, wool -> tunic, workers 71/27, locked behind master 20 (shepherd) [D
  job-data.md:205, 305, 409]. The first weaver must be a shepherd master; later ones can come from
  school (job_rules.odin:25) [V]. tailor_house has the same recipe but is left out of the menu
  (economy_construction.odin:53) [V].
- Chain: hunter master 12 -> shepherd trainee 63 -> 7 wool deliveries (level 2, 15 each, certificate
  at 100) -> master 20 -> webmill unlocked -> weaver -> wool from the shepherd -> tunic [D][V].
- The webmill was unlocked in 5 of 33 civilian player-runs (f_001 P0 x3 from the start, f_005_2/3
  P1) and made tunics in 2 (37 and 52) [O].
- While the archer is the target, the pass usually ends at the shepherd's house (Making good=-1
  toward master 20: 508 samples; Unstaffed: 140) [O]. 9 player-runs never built a shepherd's house
  (unaffordable all game) [O].

### Sheep and wool

- How sheep work in our engine, matching the original (animal_trades.md section 5):
  - The shepherd searches woolly sheep (185) within JobWalkRange 100 x 0.4 [A] = 40 steps, flooded
    from the house's placement cell (economy_hunting.odin sheep_find) [V].
  - He freezes the sheep for 240 ticks (about 20 s) and shears only if it is on his own cell when he
    arrives [V; original 0x4130ce, 0x458899]. Beyond about 22 walked steps the sheep may have moved;
    the chance it is still there falls to about 0.3 at 25 steps and 0.08 at 40 [I, computed].
  - Nude sheep (193) regrow on 1 idle decision in 12 [V; original 0x411a1b]. Sheep never breed and
    hunters never take them [V]. A boxed-in sheep is deleted (0x411a5e); the refuge is for breeding
    game only [V].
- Maps place 4 sheep on f_001, 18 in 6 flocks on f_005, 27 in 7 flocks on f_010; no nude sheep [D,
  decoded from the mission scripts].
- **The AI ignores sheep when placing the shepherd's house** [V: no sheep resource in
  Player_Map_Resource, ai_food_resource or ai_search_from]. 13 of the 21 houses the AI built have
  their nearest flock anchor beyond 40 steps (11 beyond 50) [I, straight-line from the map anchors].
- **Houses in range were dry too** [O]: f_010 P1's house 15-21 steps from sheep (all seeds), f_005_1
  P1 (21 steps), f_010_1 P0 (18) never made a master. Only the f_005 P1 house at 80,252 (3 steps
  from a flock) did. Why is not in the traces [U].
- **f_001 P0** [O]: shepherd master 20 and weaver master 27 from the start, sheep 4, webmill
  in9=0 made=0 for 300 minutes in every seed. At minute 5 (10 in seed 2) the webmill's worker
  changes from settler 29 to 28 while the kit reads Unstaffed at the shepherd's house [O]. [I]
  The weaver left for a food house; the shepherd master was then sent to the empty webmill as a
  weaver trainee (keep-staffed pass 2 may take the only worker of an unkept workshop that makes
  no food or building material). Minutes 1-4 show no wool either, so the move is not the whole
  cause [O][U].
- **Nothing traces sheep or wool**: the animals line prints breeding species only, the shepherd's
  house has no input row so the chain line skips it, and `counts.shorn`/`regrown`/`gathered[wool]`
  exist but are never printed [V autoplay.odin].

## 3. Swordsman kit: sword and iron armour

- 223 of the 331 swordsman draws went to player-runs that never had an iron house [O]; the 101
  draws of players with a sword workshop or armoury produced all 54 swordsmen [O]. 30 of the 54
  are f_001 P0, which starts with the armoury, the sword workshop and iron [O].
- **Wood held in input rows counts as available.** `view.goods` sums every house's stock, input
  rows included (player_view.odin:447) [V]. Pursue-kit skips an input when `view.goods[input] > 0`
  (about line 4768; also 4774, 4792, 4883) [V]. Input rows are never a fetch source
  (economy_tasks.odin:455) [V]. So wood stuck in the bows house or armoury hides a starved smelter:
  f_001_1 minute 180 menu wood 8 held / 0 fetchable, all 8 in the armoury and sword workshop rows,
  smelter in1=0, step Making iron_smelter [O]. Held wood with 0 fetchable lasted 136-152 of the
  starved minutes for f_010 P0 and f_005_1 P0 [O]. Detaching a hoarder does not return its stock
  (player_commands.odin:410) [V].
- **ai_kit_moving counts one input as moving** (about 4363-4371) [V]: a smelter holding 1 ore and no
  wood kept Swordsman the target for 88 and 165 minutes in f_001 seeds 1 and 3 without a stall [O].
  Inputs are taken at the start of production, so a busy house can show empty rows [V
  economy_tasks.odin:1162].
- Wood is the binding input in 7 of 13 iron player-runs (5 of 6 on f_010); ore or iron in 6 (3 of 4
  on f_005) [O]. Ore deposits run out (miner DEAD from minute 179); stored ore carries the smelter
  on [O]. The weapon workshops come up late (minutes 168-290) [O].

## 4. Pursue-kit and the draw

- **Cycles count as reachable** [V `ai_kit_reachable`, `good in visited^` returns true]. The f_001
  garrison (player 1, soldiers only) drew 127 kits and stalled 124 times at Material hunter_tent:
  pelt -> hunter_tent -> pelt closes a cycle [O]. docs/AI.md said it waits at Blocked; it did not
  [O]. "step=Blocked" appears 0 times in verify9 [O].
- `visited` serves two purposes, goods already proven and goods on the current path; a fix must
  split them, or wood shared by the sword workshop and the smelter would read as out of reach [V].
- **Placement failures are not part of reach**: 213 stalls end at Retrying (miner 53, clayworker
  52, farmer 50) [O]. Site retries expire after 120 s, before a kit set aside for 900 s is drawn
  again [V].
- **Progress the stall clock misses** [V][O]: a trainee earning a certificate at a gatherer's trade
  house (f_005_1 P1 earned master 21 inside a 5-minute pick and was set aside), and a chain-house site
  placed by another rule (step None, 10 stalls). The comment on ai_kit_moving says a man learning a
  trade counts; the code does not. Counting only "a trainee is there" would hold a dry shepherd
  forever; his education rising is the usable signal (Player_Settler_View.education).
- **Trainee churn is possible but was not observed** [V][U]: change_trade zeroes experience
  (job_rules.odin:335); several takers (keep-staffed, ai_food_staffer, pioneer) can move a released
  trainee. No trace follows a trainee.

## Findings that did not hold

- "Wood, not iron, binds the iron chain for most players": map-dependent (f_010 yes, f_005 no).
- "The webmill stands unstaffed once unlocked": it was staffed within a minute of being built.
- "One miner caps sword output": fuller crews empty a finite deposit sooner; wood bound more often.
- "f_001 P0 arms only swordsmen and its sword draws never time out": they time out, late, and most
  of its swordsmen came from the fixed arming order under other targets.
- "Bow progress is invisible under the scarcer-good rule": by design, and harmless in the traces.
- "Setting a kit aside restarts its chain from zero": at most one trainee's progress is at risk.

## Settled after the investigation (new traces, Nov 30)

New autoplay lines (`sheep:`, `shepherds P:`, `barracks P:`, `end recruits P:`, the kit line's
`age=`) answered the open questions.

- **Why no shepherd made wool: the search area** [O][V]. sheep_find flooded its working area from
  the house's placement cell, which the house's own cells wall in. On f_001 seed 1 that area held 7
  cells and none of the 4 sheep, while the same flood from the door held 2140 cells and all 4.
  Every search (109 of 109 in 12 minutes) found nothing. The flood came in with commit 42326cb
  (Nov 28); every other trade floods from the door, as that commit meant. Fixed in c33a213: the
  area is flooded from the door. f_001's shepherd then sheared 8 sheep in 5 minutes. The one f_005
  site that worked before (80,252) must have had an open cell beside its placement cell [I].
- **f_001's shepherd was moved into the webmill** [O][V]. At minute 5 the weaver left for the new
  farm (staff-empty-food), and keep-staffed pass 2, staffing the webmill for pursue-kit, took the
  only shepherd: pass 2 may take the only worker of an unkept workshop that makes no food or
  building material. Fixed in 451a4fd: it never takes him from a house that makes what the kept
  house takes in. In 40 minutes f_001 then made 42 wool and 31 tunics, against none before.
- **Recruits are not lost, they are re-ordered** [O, verify10]. 894 recruit orders went to 457
  distinct men: while a recruit walks to the barracks he still counts as free, and the 30 s loop
  orders the same man again. Of the 457: 281 soldiers at the end, 122 dead, 43 working elsewhere
  (taken by a staffing rule on the way), 6 free, 5 in a barracks. So about 9% leak; the rest of the
  sent-versus-armed gap is repeat orders and men killed.
- **The limit after the wool fix is men, not goods** [O, verify10]. At minute 300 the barracks of
  f_001 player 0 held 10 / 8 / 23 full kits and his stores 262-345 tunics, with no free man and the
  people at the cap.

verify10 (c33a213, the search-area fix alone) against verify9 [O]:

| | verify9 | verify10 |
|---|---|---|
| Tunics made (webmill made=) | 89 (f_005_2/3 P1) | 1145 (f_001 x3, f_005_2, f_010 x3) |
| Archers armed | 60 (all from starting stock) | 99 |
| Spearmen / swordsmen armed | 310 / 54 | 253 / 51 |
| Warriors armed | 424 | 403 |
| People | 2652 | 2654 |
| Players ending with no pelt | 11 | 11 |

verify11 (513a415: also keep-staffed leaves a supplier alone, loops refused in the reach test, no
kit for a garrison, kits in stock drawn last) [O]:

| | verify10 | verify11 |
|---|---|---|
| Warriors armed (spear / archer / sword) | 403 (253 / 99 / 51) | 420 (285 / 99 / 36) |
| Tunics made | 1145 | 870 |
| Full kits left in barracks at minute 300 (spear / archer / sword) | 139 / 101 / 64 | 114 / 90 / 63 |
| People | 2654 | 2616 |
| Players ending with no pelt | 11 | 13 |
| f_001 garrison: kits drawn | 42 a game | none (no man who is no soldier) |

- The swordsman fall is spread over single players whose games diverged (f_010_2 player 0 armed
  10 swordsmen in verify10 and none in verify11, while f_010_3 player 0 went from no warrior to 18
  spearmen); no single cause is visible [I].
- Kits still pile up unused: the limit is men.

verify12 (c7a1bd2: also a recruit on his way is not free, one recruit at a time, idle tradesmen
recruited when no civilian is free) [O]:

| | verify11 | verify12 |
|---|---|---|
| Recruit orders / men sent | 911 / 475 | 481 / 437 |
| Recruits taken by a staffing rule on the way | 45 | 1 |
| Recruits who are soldiers at the end | 293 | 365 |
| Warriors armed (spear / archer / sword) | 420 (285 / 99 / 36) | 435 (316 / 78 / 41) |
| Tunics made | 870 | 654 |
| People | 2616 | 2651 |
| Players ending with no pelt (held / fetchable) | 13 / 16 | 10 / 20 |

- The recruit fixes do what they were for: repeat orders fell from 436 to 44, the leak is gone,
  and 25% more recruits end as soldiers.
- More recruits mostly arm spearmen: under the fixed arming order (swordsman, spearman, archer
  when the decided-on warrior's kit is not full; the user's decision) the spearman's kit is the one
  most often full.
- Archers fell from 99 to 78, most of it one player: f_010_3 player 1 armed 17 in verify11 and none
  in verify12. In verify12 he ran out of pelts (the spearman's kit out of reach through the pelt
  loop) before his webmill, which costs a pelt like every hut, went up; his shepherd master made 95
  wool for nothing. Run-to-run divergence in the pelt economy, not the recruit rule [I].
- Per-player swings of 10-20 warriors between runs of the same seed after any change (verify10-12)
  mean the 9-game matrix cannot resolve mix changes smaller than that.

verify13 (8119cce: also no idle builder recruited, nor a tradesman a site of his trade is being
built for; kits count as in stock only while a barracks has its carrier) [O]:

| | verify12 | verify13 |
|---|---|---|
| Warriors armed (spear / archer / sword) | 435 (316 / 78 / 41) | 427 (294 / 96 / 37) |
| Tunics made | 654 | 1070 |
| Full kits left in barracks at minute 300 (spear / archer / sword) | 126 / 86 / 66 | 141 / 123 / 43 |
| Recruit orders / men sent | 481 / 437 | 563 / 432 |
| Recruits taken by a staffing rule on the way | 1 | 2 |
| Recruits who are soldiers at the end | 365 | 358 |
| People | 2651 | 2662 |
| Players ending with no pelt (held / fetchable) | 10 / 20 | 13 / 18 |

- Warriors armed and people are within the run-to-run swing (f_005 seed 3 played out the same in
  both runs). The two rules close holes the code review found and gain nothing measurable.
- **Repeat recruit orders rose again**: orders less men sent went 436 (verify11), 44 (verify12),
  131 (verify13). This is a change from 8119cce, not swing. On f_005 seed 1 players 0-2 recruited
  exactly as in verify12, while player 3 diverged at minute 247: verify12 sent a recruit, and
  verify13, with one free man, sent none (the narrower `ai_recruit_for` passed him over). Player 3
  then got 39 orders for 17 men (19 for 19 in verify12).
- Most of the rise is f_010_2 player 1: 87 orders for 10 men, 9 of whom became soldiers. From
  minute 249 his barracks held 2 full spear kits, and from minute 250 2-8 full archer kits. Yet no
  recruit was seen walking in any minute sample from 242 to 272, so orders went out pass after pass
  and none took. verify12 had the same on a smaller scale (f_010_2 player 4, 46 orders for 28 men).
- Cause: settled by the recruit-order trace below.

### Repeat recruit orders: the trace (Dec 1)

A new `--trace-sites` line, `AUTOPLAY recruit order P:`, prints each order that sends a man who is
no soldier to a barracks. It gives the result, his errand before the order (the view's, from before
the turn), and his food and sleep against the engine's lines (2500 of 10000 each). It also counts
the barracks carrier's assignment (now marked `role=carrier`). f_010 seed 2 and
f_005 seed 1 were rerun at 8119cce (traces in `test-tmp/rtrace/`, not tracked). The runs matched
verify13: the same end recruit counts, 87 / 10 for f_010_2 player 1 and 39 / 17 for f_005_1
player 3 [O]. Of the 261 lines, 9 are carrier assignments (each player's first; the end lines count
252 recruit orders) [O].

- **No order was refused**: all returned `None` [O].
- **110 recruit orders sent a man already below the food or sleep line** [O]. Inside a barracks,
  task 51 walks such a man out at once (`task_barracks_stay`, food or sleep under the line) [V]. So
  he never waits inside for a turn and is never armed.
- **84 recruit orders broke off a meal (64), a sleep (16) or fetching gear (4)** [O]. The order
  clears his task stack (`order_barracks` → `task_order_clear`) [V].
- **The loop.** f_010_2 player 1, settler 247 (job 8), was ordered at food 2592 and sleep 3110,
  just above the lines [O]. He walked in below them, walked out, and set out to eat. The next 30 s
  pass found him free (no workplace, errand no longer the barracks) and ordered him again, which
  cancelled the meal [V]. He got 63 orders, one every 30 s, alternating `before=Eat` and
  `before=None`, while his food fell from 2592 to 0 and his sleep from 3110 to 0 [O]. Settler 228
  (f_005_1 player 3) got 23 the same way [O].
- **Dead recruits are mostly not this.** Only settler 247's starvation was traced. Recruits who
  end up dead ("gone") rose from 70 (verify13) to 75 and 81 with the loop gone, and in rtrace
  f_005_1 player 1 lost 14 of 28 recruits with no repeat order at all [O]. Most are likely
  soldiers killed later [I].
- **Fix** (docs/AI.md, Soldiers; `ai_recruit_fit`): arm-recruits and the draft send only a man on
  no errand, fed and rested to `SCRIPT_RECRUIT_FIT` (30 % [A]). Untracked men have no needs and
  pass, as in task 51's own check.
- **A 50 % bar was tried first (verify14, 10d5313) and armed fewer men** [O]:

  | | verify13 | verify14 (50 %) |
  |---|---|---|
  | Recruit orders / men sent | 563 / 432 | 386 / 386 |
  | Recruits who are soldiers at the end | 358 | 311 |
  | Warriors armed (spear / archer / sword) | 427 (294 / 96 / 37) | 386 (265 / 88 / 33) |
  | People | 2662 | 2654 |

  - Repeat orders went to 0, but f_010_2 player 1 armed 1 man instead of 9. He sent nobody after
    minute 236, with 7-19 free men and full spear and archer kits in his barracks; a free job-0 man
    stood idle to the end [O].
  - Of the rtrace recruit orders made on no errand, 21 went to 17 men above both lines but under 50 %
    sleep, all of whom a 50 % bar would have kept back [O]. One who sleeps outdoors gets 1000
    (10 %) per sleep (`outdoor_sleep`, needs.odin) [V], so he wakes at about 35 % and never
    reaches 50 %; at home it is 5000.
  - So the bar is 30 %: 5 points above the walk-out line, about 2 minutes of walking at the sleep
    drain seen in the trace (sleep 3110 → 2880 in 60 s) [O][A].

verify15 (the 30 % bar) [O]:

| | verify13 | verify14 (50 %) | verify15 (30 %) |
|---|---|---|---|
| Recruit orders / men sent | 563 / 432 | 386 / 386 | 409 / 409 |
| Recruit orders to a man below a line / breaking off an errand | not traced | 0 / 0 | 0 / 0 |
| Recruits who are soldiers at the end | 358 | 311 | 328 |
| Warriors armed (spear / archer / sword) | 427 (294 / 96 / 37) | 386 (265 / 88 / 33) | 409 (277 / 91 / 41) |
| People | 2662 | 2654 | 2642 |
| Players ending with no pelt (held / fetchable) | 13 / 18 | 12 / 16 | 14 / 17 |

- Repeat orders are gone, and no order went to a man who would walk out again.
- Warriors armed are within the range of verify9-13 (403-435), though the lowest since verify10.
  Most of the fall against verify13 is three players: f_005_1 player 1 (28 → 21), f_010_1 player
  4 (27 → 21) and f_010_2 player 1 (9 → 5).
  - f_005_1 player 1 diverged from verify13 around minute 200 [O]. His barracks held no full kit
    from minute 198 to 217 (no leather armour), and after that 21 spear kits with 0-1 free men.
    The limit there is goods, then men, not the bar.
  - f_010_2 player 1 sent the same first three men in both runs [O]. Settler 247, who starved under
    63 orders in verify13, was sent once in verify15, after he had eaten (food 4267), and armed.
  - **The 4 fewer were paid for by his death in verify13**, not held back by the draft. These are
    settlers 388-391, drafted at full needs at minute 284 in rtrace (`drafted=4`; verify15
    `drafted=0`) [O]. Births need `population < population-limit` (80, `config/ai/default.per`,
    the give-births rule) [V]. Player 1 stood at 80 people from minute 143 in both runs [O]:
    - In rtrace, 247's last order came at minute 272 at food 0 and sleep 0. At minute 273 the people
      fell to 79, give-births fired for the 4 ready mothers (people 83 by minute 275; births 62
      against verify15's 58), and their sons grew up at minute 284 [O].
    - In verify15 nobody died, the people stayed at 80, no birth was ordered, and no boy grew up to
      draft [O].
    - So the draft skipped nobody. At the population limit a death lets births through. The army of
      a player at the limit is bounded by the limit itself (soldiers count as people), the
      follow-up already listed [I].
- **The limit is gone since verify16** (the user's decision; docs/AI.md, "No people limit").
  Warriors armed rose from 409 to 664, and the full kits left in barracks fell from 337 to 25 [O].

## What the verify9 traces could not show (gaps; all traced since c33a213)

- Barracks stock per minute (the chain line skips houses with no output row; barracks appear only at
  the end), the miner and the shepherd's house (no input row).
- Sheep alive, shorn, regrown; shepherd searches, misses and shears; wool held.
- Recruits on their way to a barracks.
- Whether pursue-kit ran in a given minute (it pauses while food is short; the kit line then shows
  a stale step).
