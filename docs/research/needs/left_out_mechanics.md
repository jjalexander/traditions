# Needs: the left-out mechanics (second pass)

Research into the 13 needs mechanics the first pass left out or did not settle. Static reading of
Cultures.exe plus one probe run (Bone Valley, for beginners, player 0; logs were kept in the
untracked `test-tmp/` as bv1_*/bv3_*.csv). Where this file and `fork_a.md` / `fork_b.md` (the full
static traces) differ, this file wins.

Tags: [V] code read at the address; [D] game data; [M] manual; [O] observed with the probe;
[I] inferred or a negative search; [U] unknown; [A] guessed value.

## Task table

Task N's handler is `[0x459f68 + 4(N-1)]`; debug names at stride 0x65 from 0x4b4849 - 21*0x65 [V].

| Task | Name | Handler |
|---|---|---|
| 1 | Waiting | |
| 2 | ResetToCitizen | |
| 9 | Work_GetResource | 0x4573d7 |
| 19 | Drop_Good | 0x4584d3 |
| 20 | Get_Equipment | 0x458a0a |
| 21 | Eat | |
| 22 | Eat_Picking | |
| 23 | Eat_At_Home | |
| 24 | Sleep | |
| 25 | Goto_Partner | |
| 26 | Search_Partner | |
| 29 | Motivation_Searching | |
| 30 | Motivation_Using | no-op |
| 31 | Find Food near Position | |
| 32 | Goto_Home | |
| 34 | Search_Free_Position | |
| 35 | Stay_In_House | |
| 36 | Woman | |
| 37 | Woman_Get_Food | |
| 38 | Woman_Beautify_Home | |
| 39 | Woman_Look_For_Family | 0x457de6 (dead code) |
| 46 | Have_Sex_At_Home | 0x459bf1 |
| 47 | Guard_House | |
| 50 | Wait_for_time | |
| 51 | Stay_in_barracks | |
| 53 | Nothing | the "no order" value 0x35 |

## Corrections to spec_needs.md and docs/NEEDS.md

- The switch on P+0x100 (SPEC R11) runs only after a root task **fails**, in the same tick, and
  usually pushes Waiting. After a root task **succeeds**, the idle decision runs on the next tick.
  Waiting itself ends in success. (Agrees with `spec_needs_verify.md` and
  `../combat/remaining_mechanics.md`.)
- Talking gives +20 per animation event (7 for a woman, 10 for a man, 12 facing E), not +20 per talk.
- A talk lasts 494 ticks, not 247.
- Scripted settlers do get the 6 characteristic points.
- MotivateCulture is never parsed.
- Message 5 is "wants to marry".
- Task 37 goes home first.
- Task 39 is dead code.

## Q1. Druids and oil (high confidence)

- The druid is an ordinary workshop worker (job 36, temple `Stock 0 24` -> `Stock 1 25` [D]). Task 3
  Work has no branch for job 36; its special cases are jobs 12/17/20/56/60/63 [V 0x456b17, 0x456999].
- His oil goes into the temple's outgoing row; carriers and women take it from there.
- The only installer of oil is the woman's task 38 (0x458b8d -> 0x41a551, the fire bit). Task 38 is
  pushed only by task 36 [V 0x457c78; other `push 0x26` sites are a text table at 0x452806 and
  non-task code].
- Leave out druid delivery to homes: the manual's "goes from house to house" [M p.25/33] has no code
  [I: negative search].

## Q2. Pantry full (high confidence) [V + O]

- Task 37: state 0 Goto_Home -> state 1 task 9 Work_GetResource -> state 2 Goto_Home -> state 3
  deposit [V 0x457c86]. She walks home first.
- Room check: task 9's search 0x4534e0, for a woman with a home (0x412079 female, 0x41245b home),
  first calls `0x419b44(good 2)`, "row full" [V 0x453543]. Full when stored >= the row's capacity
  (house type row +4) [V 0x419ba9..0x419bae]. If full the task fails: no food run.
- The deposit does not clamp: count x 2, x 2 again with crockery [V 0x457d48]; she overfills by at
  most one delivery.
- [O, house 0, residence tent, capacity 5 units, crockery]: from 40 tenths one delivery gave 80
  tenths (8/5). The next task 37 failed at task 9 in the same tick after Goto_Home; tasks 37 and 36
  failed and she stepped out with task 34. Caveat: her home was poked into H+4, with no house slot.
- Failed task 36 fallback [V; O]: inside a house -> task 34 (step out); otherwise the social check
  (< 60); else a 1-in-4 chance to talk even with high conversation; else Waiting. A homeless woman
  talked again at conversation 166 [O].

## Q3. Death (high confidence) [V; skeleton O]

Starvation (0x45c114) and wounds (0x45bd1c) both call 0x411203(creature, 1). In order:

1. Death counter: starvation only (+1 at player+0x24). Wounds credit the kill statistics and worsen
   diplomacy by -100 instead.
2. Message 0x19 and Jingle_Death.
3. A permanent `human_skeleton_NN` (NN = rand%10 + 1) replaces whatever landscape is on his cell.
   Humans have no `Corpse` key [V 0x4112ed; D]. [O]: a starved soldier died at the first needs tick
   after the poke and his cell became `human_skeleton_01`.
4. Everyone drops him from their acquaintances and from "wants to marry".
5. His home and workplace slots are freed.
6. The spouse's H+0xc becomes -1: single, keeps the home, may remarry.
7. The child/mother link H+0xe is cleared on the other side. Orphans keep their home.
8. The carried good and gear are lost [I: nothing reads them on this path].

Open: whether the skeleton blocks walking or building (`FlagSet 2 4 8 16`) [U].

## Q4. Soldiers' rest and the Eat/Sleep commands (high confidence) [V + O]

- Field soldiers reach the idle decision regularly: Waiting (72 ticks) -> idle decision ->
  Soldier_Guard -> fail -> Waiting.
- Barracks (51) and towers (47): the stay loop leaves when sleep < 2500 or food < 2500; food < 2500
  also sends message 0x12 [V 0x459273].
- Idle decision for WalkOn-0x100 types (soldiers, scouts):
  1. food < 2500: beer, then message 0 if still < 2500 (never task 21);
  2. position check (task 34);
  3. sleep < 2500: task 24;
  4. post: Guard 13 / barracks 33 -> 51 / house 47 (a scout gets Waiting).
  There is never a social check.
- Task 24 for these types: no walk home; walk to a free spot nearby (his own cell if free); play
  slot 1001 for 325 ticks; sleep +10000 (scout +5000). [O]: a soldier with sleep poked to 2000
  pushed task 24 at the next decision, lay down on his own cell, played `Infantry_Work_Sleep` for
  325 ticks, ended at 10000, then Guard.
- Sleep! (order 0x13): only WalkOn-0x100 types; refused if Sleep is already on the stack; clears the
  stack, leaves any building, pushes task 24 whatever his sleep value.
- Eat! (order 0x12): pushes task 31 at the picked cell: walk there, run the food search from that
  cell (same finder as Q8), go to the source, Eat_Picking +2000 (one good), eat animation 1000 (53
  ticks), done. Nothing found: a player counter goes up, wait 10 ticks, the task fails. One order =
  +2000.
- Open: whether a soldier in a barracks or tower naps inside or outside [U]; message deduplication [U].

## Q5. Talking (high confidence on the rule) [V + O]

- Trigger: value < 60, or urgent < Motivate (SPEC R6).
- Partner search (0x454cf6, param 0):
  1. Code 20: an unmarried adult (0x412099) targets his favourite acquaintance: 0x416cca returns
     the chosen one if H+0x20 ("wants to marry") is set, else the acquaintance with the highest
     affection among the 4 slots. Range CT+0x168 / 3 [V table 0x4b5730]. Needs a free standing
     cell next to that person (0x455067, predicate 0x4563d3).
  2. Else code 19: the nearest same-player human not inside a building (flag 0x40 clear,
     creature+2 != 1, not himself; predicate 0x45627a), range CT+0x168 / 1. A busy worker counts.
     Which of WalkRange and JobWalkRange CT+0x168 holds is [I].
  3. Else signposts: category 0x1d, registered for cells holding a human [V 0x42ea9e].
  4. None: Waiting, the task fails, and the other need is tried (busy switch case 29).
- The talk: walk next to the partner, play social_speak (slot 1007) at Speed 6 = 2 ticks a frame,
  247 frames = 494 ticks = 41 s [D speed; O].
- Each event 130 [V 0x45b441]: if the partner is no longer on the target cell the talk aborts
  (0x452ce8); else the talker gets +20 and the partner +20 if 0x45b6b3; if they are of opposite sex
  and the partner is unmarried, the talker gains +300 affection (Q11).
- Event counts [D]: woman 7 (frames 2, 40, 80, 120, 160, 200, 240) -> +140 per full talk [O: 29 ->
  49 -> 69 -> ... -> 167]; man 10, 12 facing E -> +200 / +240.
- The partner is not frozen; he only has to stay on his cell. The partner's +20 was not observed
  (partners were capped at 250) [U].
- MotivateCulture is ignored: the landscape parser handles 'mode' (+0x28) and 'motr' (+0x42) but not
  'motc' [V 0x404619..0x404643; key table 0x4acf60]. `bigrock01` and the Olmec heads do nothing.

## Q6. Decision cooldown P+0x124 (high confidence)

- Debug label "freeze: %d" [V 0x4b23e0, 0x44691f]; decremented once per needs tick [V 0x45a3af];
  while > 0 the whole brain call is skipped (0x411993 tests H+0x294 = P+0x124).
- No writer other than init = 0 [V 0x45a104; I]. [O]: 0 for every player-0 settler throughout.
- Implement nothing (always 0).

## Q7. Characteristics (high confidence) [V + O]

- The human-record init 0x416409 always rolls 6 random +1s (rand & 3) across the four
  characteristics [V 0x416450], for every human: script SetCreature (0x42d15b), birth (0x41555f),
  0x418159 and 0x435ba3 (through 0x41102b -> 0x4114fd -> 0x416367).
- [O]: all 22 scripted player-0 settlers had points summing to 6.
- Bonus points come later, at a certificate (0x417040 from 0x45b7f5).
- Implement: roll 6 for every human, scripted or born.

## Q8. Berry bushes as food (mechanic high confidence; women's berries [I])

- The food search 0x453da6(pos, good 2, ...), through table 0x4aa9a8 (good 2 -> code 35), matches
  landscape Mode 35 (food piles and ripe berry bushes, "berry 01a 03") plus houses holding food
  [V; D]. Radius for good 2 is CT+0x166 [V 0x453dee].
- Users: anyone on task 21 (adults, children; not babies, not WalkOn-0x100 types). Soldiers and
  scouts only via Eat!.
- The meal: task 22 at a house takes 1 food; at a bush, slot 1002 pick-up (the bush steps down a
  stage); then food +2000 and the eat animation (slot 1000, 53 ticks) [V 0x457b1d, 0x45319e,
  0x4578c1].
- Women: task 37's task 9 calls the same finder with good 2 [V 0x453557]. A house cell -> take from
  the house; otherwise the 1002 pick-up on the landscape [V 0x45747e..0x4574db]. So she gathers
  berries for the home and deposits 2 units (4 with crockery). Which event gives the carried berry
  is [I]. [O]: one woman took food from the main warehouse; no bush was near.

## Q9. Tools and shoes (high confidence) [V + O]

- Who: adult men reaching the man branch of the decision (no urgent social need, not soldiers or
  scouts, not school-bound).
- When: k = P+0x13a mod 6, then P+0x13a++ (starts at rand%6). On even k he checks item k/2: k 0
  wooden tool (good 12, bit 1), k 2 iron tool (good 13, bit 2), k 4 shoes (good 16, bit 4).
- Conditions: the tribe statistic for that good > 0 [V 0x42bdad]; he lacks the bit; his Equipment
  mask allows it, or it is shoes [V]. Masks [D]: workshop and gathering trades `1 2`; merchant and
  scout trainees `4`; civilians, carriers and contractors get shoes only.
- Task 20: nearest source (0x453da6, no signposts), walk, take 1, equip on the spot (slot 200). No
  home trip. [O]: an iron tool taken at the HQ door; gear 1 -> 3 in the same tick. First fetches at
  the first decision after mission start.
- Source gone or not found: task 20 fails, then Waiting; he retries when the 6-step cycle returns to
  that item. [O]: several shoe fetches failed at the search while the tribe count was > 0; why the
  count and the reachable stock disagree is [U].

## Q10. Barracks beer (high confidence) [V; not observed]

- Only the player's barracks option 9, for a soldier inside the finished barracks, offered only if
  he has no beer bit or a slot < 100. Costs 1 beer good from the barracks (`Stock 0 26 100` [D]).
  Sets bit 8 and slot P+0x13e = 200, fixed, not added [V 0x415fb3 -> 0x45b9fd -> 0x45ba91].
- Drinking: only at the idle decision with food < 2500: n = min((10000 - food)/400, units);
  food += 400n; units -= n. No time wear. Bit 8 is never cleared at 0 units [V]. The window shows
  units x 100 / 200.
- Open: whether discharge clears the bit [U]; the manual says the beer is lost.

## Q11. Births, families, marriage (high confidence on the rules) [V]

- Affection: each talk event calls 0x416c12(partner) when talker and partner are of opposite sex and
  the partner is unmarried; applies only if the talker is unmarried and not already "wants to
  marry". Known acquaintance +300 [V 0x416c5e]; new one takes a free slot at 300; all 4 full,
  nothing. At >= 9000: H+0x20 = 1, slot 0 = the partner, message 5 "wants to marry". A man needs
  about 3 talks with the same woman, a woman about 5. Decay: -1 per needs tick for each slot below
  9000; freed at 0 (0x416bca). A man re-sends message 5 at every idle decision.
- Marriage never happens by itself for the human player. Task 26 Search_Partner is started only by
  the player's "Look for spouse" (0x42d5dd), the AI (unmarried women, rand%100 <= 15 per pass), or
  script SetCreaturePartner (direct marriage). Task 26 takes the nearest eligible person within 50
  [A unit]: same player, adult, unmarried, opposite sex; women skip soldiers; affection ignored. The
  target is frozen with task 50 (50 ticks); they marry on the same cell.
- marry(a, b): both get H+0xc; the couple moves with their families into the home nearer the man's
  workplace (else a's home, else whichever exists); both get pending order 25 Goto_Partner (anim
  1009 on meeting); Jingle_Marriage and the marriage counter.
- Homes are assigned only by the player's "Assign dwelling", SetCreatureHome, marriage, birth, or
  the AI (AI tribes only). The human player's settlers never move in by themselves. set_home and
  leave_home move the whole family. Capacity: house type +0x4a = 0/1/2/3 -> 1/2/3/5 families (a
  woman with husband and child, or a lone resident; a child always fits). A homeless woman only
  sends message 8, naming the first finished dwelling with room within 30; answering it is [U]. A
  grown child leaves the home and the mother link.
- Task 39 is dead code: its handler only searches for her spouse and walks next to him; no push of
  0x27 exists among the push entry points (0x452a00, 0x452a49, 0x452e94, 0x452f2c, 0x452f54,
  0x452eef, jmp 0x457dda); the pending-order setter 0x45a383 is only called with 0x19, 0x2a, 0x10,
  0x2e [I strong].
- Birth order (H+0x22 = 4 boy, 5 girl), only for a woman alive, adult, married, homed, with no
  current child link: by the player's "Give birth to a boy/girl", or the AI (food statistic below
  its limit, pantry >= 3, rand%100 <= 5 girl, 6..40 boy).
- Task 36 with an order: pantry < 4 units -> task 37; no spouse -> order cleared; otherwise she
  pushes task 46 and gives her husband pending order 46.
- Task 46: drop the good; go home; when the spouse is inside both wait 50 (house+0x64 bit 4
  meanwhile); she takes 4 pantry units and starts the birth effect; the baby (job 4/5) appears at
  the house, linked to the mother, in the home's child slot, with 6 random points. One child per
  mother until it grows up (642 s) or dies. The wait-50 unit and the effect time are [A].

## Q12. Player elimination (high confidence) [V]

- Every 720 ticks, once tick > 720, a player is eliminated if the population word of his latest
  statistics sample is 0. Population counts every creature with that owner byte (babies, children,
  soldiers, scouts); houses do not count.
- Effects: state 1 -> 3 / 2 -> 4; the AI controller switched off; message 0x1b to the local player
  if he has contact; houses and goods untouched; the local player gets the loss screen and
  Jingle_Lost (map reveal in multiplayer).

## Q13. Roads (high confidence) [V]

- Layer: map chunk `rtsm`, u16 per cell, at [0x4bd048]. A road is bit 0 set with (bits & 0x30) == 0
  (0x41f5b2). 0x10 is a water channel, 0x20 a snow path.
- Writers: map load; the contractor's animation action 3 (the road cell plus neighbouring planned
  road markers; clears adjacent snow); action 5 digs water. Walking never writes it.
- Effects: needs cost per step 10 on a road, 20 off it (halved for soldiers, merchants and shoes);
  step speed x 6/4 when the destination cell is a road (0x4172f1), +-2 for slope; path search: a
  road-to-road step costs 1, other steps the terrain cost 1..4, for every WalkOn-4 creature.
- Maps with roads [D]: c1_01 88 cells, f_001 303, m_014 2756. f_009 has none.
- Open: direction codes 10/11, which halve the speed [U].

## Guessed values [A]

- The Search_Partner radius unit (50).
- The wait-50 unit in task 46 and the birth effect's flight time.
- Which of WalkRange and JobWalkRange CT+0x166 and +0x168 hold.

## Probe additions (tools/original_probe)

- Creature log columns: person `food` (+0x126), `sleep` (+0x128), `life` (+0x12a), `conv` (+0x130),
  `relig` (+0x131), `freeze` (+0x124), `failed` (+0x100), `order` (+0x11c), `gear` (+0x138), `beer`
  (+0x13e); human record `home` (H+4), `work` (H+6), `spouse` (H+0xc), `link` (H+0xe), `wants`
  (H+0x20), `birth` (H+0x22), `chars` (H+0x25..0x29, hex).
- House log columns: `crockery6a`, `furniture6b`, `oil6c`, `families4c`.
- Commands: `pokep IDX OFF SIZE VALUE` (creature person block + OFF; negative OFF reaches the human
  record, -368 = its start) and `pokeh HOUSE OFF SIZE VALUE`.

## Not settled: recipes for the next probe run

- Barracks/tower nap location: assign a soldier to a barracks, poke sleep to 2000.
- Beer kit-out: expect slot 200 after "Support with beer".
- Women picking berries: a homed woman, an empty store, a ripe bush in range; log task 9 states, the
  carried good and the bush's cell.
- The druid never visiting dwellings: a mission with a temple.
- Answering message 8.
- Birth timing: poke H+0x22 (person -334) = 4 on a married, homed woman with the pantry >= 40 tenths.
- The partner's +20 per talk event: use a partner below 250.
