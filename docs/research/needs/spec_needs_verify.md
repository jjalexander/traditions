# Skeptic re-check of docs/research/needs/spec_needs.md

Every rule below was re-derived from the disassembly (scratch analysis, not kept) (VAs), the CIF dumps and the manual.
Verdicts: **C** confirmed, **R** refuted (correction given), **U** uncertain.

## 0. The control-flow fact the spec got wrong (affects R6, R11, section 0, section 3)

The decision `0x45a4e4` has two branches. The spec calls the first one the "busy branch, after every
finished task". It is not. Re-derivation:

- Task step `0x456883` returns **1** after a normal step, including the step in which the root task
  pops successfully (`0x459e94 → 0x452b1a`, then `0x459f46: cmp [esi],0 / je 0x4569f7: mov al,1`).
  It returns **0** only when the step ends in failure (`0x459f5c → 0x452b3c`, which returns al=0,
  `0x459f63 jmp 0x4569f9`) or the stack was empty.
- Executor `0x4528b2` returns 0 only if the step returned 0 **and** slot 1 (`T+0x1c`) is empty, i.e.
  only when the **root task failed** (a failing child leaves its parent in slot 1).
- So after a successful root task the executor reports "busy" and the decision returns at
  `0x45a51b`. On the next tick `[P+0x20]` (slot 1) is empty and the **idle branch** (`0x45a637`)
  runs the full decision (food, sleep, social gate, work).
- The `0x45a52e` switch on `P+0x100` (= `T+0xfc`, the failed command written by `0x452b3c`, cleared
  by `0x452bf9` inside every root push `0x452e94`) is therefore the **root-task-failed handler**:
  - 0x03 work failed: creature flag 0x40 → task 34, else the default.
  - 0x05, 0x0d, 0x14, 0x18 (sleep) failed: task 1 (idle), no social check.
  - 0x15 eat failed: message 0 if food < 1000 and not a baby, then task 1.
  - 0x1d talk/pray failed: `0x45b941(exclude = P+0x134)`, then task 1 (the push fails harmlessly if
    0x45b941 pushed).
  - 0x24 housekeeping failed: flag 0x40 → task 34; else `0x45b941(2)`; else **with probability 1/4
    (`rand & 3 == 0`, 0x45a601) a talk (task 29 param 0) regardless of the conversation value**;
    else task 1.
  - default (any other failed root task, not a soldier): `0x45b941(2)`, else task 1.
- Consequence: the opportunistic "< 60" social check (`0x45b941`) runs only
  1. after a root task **failed**;
  2. in the idle branch for a man whose `0x45b845` is false (urgent), who has no workplace and finds
     no job (`0x45adc0 → 0x45ae62`), or who fails the `0x4128c3/0x412909` check (`0x45ab59`);
  3. never for a woman in the idle branch (her Motivate is 0 0, so `0x45b845` is always true and she
     always gets task 36, `0x45ab01`).
- A man whose conversation/religion is between his Motivate (20) and 60 and who has a workplace goes
  straight to work (`0x45ac41 → 0x45ac50 → … → 0x45ae5e push 3`). **There is no prayer detour at
  each task boundary.**
- Task 3 (work) is one cycle per root task (state 3 `0x45886f` pops), so the full idle decision does
  run between work cycles: "needs are checked only between tasks" is right.

## 1. Verdict table

| # | Rule (spec) | Verdict | Correction / note | Evidence |
|---|---|---|---|---|
| 1 | R11: needs checked only between root tasks, never interrupting | **C with exceptions** | True for the decision. But some long-running tasks poll needs and end themselves: task 47 (pushed only in the soldier branch, 0x45ac33; "at his post" is [I]) pops when sleep < 2500 or food < 2500 and sends message 0x12 when food < 2500; task 15 pops on sleep/food < 2500; task 14 pops when food ≤ 50 | 0x459281..0x4592d6, 0x459759..0x45977e, 0x459878 |
| 2 | Busy branch = "after every finished task", runs R6 (spec R6, §0, §3, R11) | **R** | It runs only when the **root task failed**; successful tasks lead to the idle branch next tick | 0x4569f7, 0x452b3c, 0x4528fe, 0x45a50e..0x45a632 |
| 3 | §0: religion 20..60 → "at every task boundary he first goes to pray, then resumes" | **R** | With a workplace he works; R6 only after a failed root task (e.g. a failed work task) or when he has no work | 0x45ac41..0x45ae5e |
| 4 | Religion < 20 (levels 4-5) / conversation < 20 (levels 2-5) blocks work | **C** | `0x45b845` false → `0x45ae62` → task 29, never task 3. With no site: task 29 fails (state 5 pushes an idle child, then fails), failed-root handler retries the other need / idles, next decision tries again; he never works until a site exists or a home visit with oil refills religion | 0x45b845, 0x45ac43, 0x45859b, 0x45a620 |
| 5 | Motivate first number → JD+4 → religion (P+0x131); second → JD+5 → conversation (P+0x130) | **C** | Parser stores the two numbers at +4 and +5; debug labels confirm P+0x130 "motivation social", P+0x131 "motivation religious" | 0x40886d..0x40888c, 0x4461ec..0x44621c |
| 6 | Levels 2-3 need conversation only; 4-5 both; others neither | **C** | jobdescription: L2/3 `Motivate 0 20`, L4/5 `20 20` | jobdescription.cif |
| 7 | 0x45b941 selection and < 60 push | **C** | Note the `exclude` does not stop the default index 0: a level 2-3 man whose talk failed retries talk at once | 0x45b941..0x45b9fa |
| 8 | Man with Motivate 0 has the need "frozen"; women decay both | **C** | | 0x45a45e..0x45a491 |
| 9 | R1 passive tick: food −10, sleep −10 (not babies); life +2 if food > 50 else 5×(−1); age +1; social −1 | **C** | Age +1 happens in both life branches unless he died | 0x45a3a7..0x45a499 |
| 10 | Only hunger kills (among needs); life setter callers | **C** | Callers of 0x45a2ad: 0x45a402, 0x45bdf8 (wounds), 0x45c129 (starvation), 0x460f6c (AI). No other writer of P+0x12a besides init. Sleep/social at 0 have no effect on life. Wounds also kill | grep `call 0x45a2ad`, `+0x12a` |
| 11 | Regen needs no rest | **C** | Only `food > 50` is tested | 0x45a3f4 |
| 12 | Home meal +5000 per unit | **C, incomplete** | Task 23 is **walk home → take 1 unit, +5000 → then task 35 (a full home visit)**: sleep +5000 (+5000 furniture), conversation +250 if married, religion +250 if oil, and a second unit if food is still < 7000. So eating at home also refreshes sleep. No eat animation at home (the 53-tick anim is only on the away path, task 21 state 6) | 0x457904..0x45797e, 0x4598fd (state=2), 0x457915 push 0x23 |
| 13 | Away meal +2000 (store/producer at 0x457b6a; berry at 0x45319e) | **C (amounts, order), U (choice metric)** | Task 21: state 1 always tries task 23 (home) first; on its failure (state 3) 0x4530c9 calls the generic good finder 0x453da6(good 2, count 1) and walks there; task 22 takes 1 good from a house at the cell (0x454453 → 0x419990, +2000 at 0x457b6a), or with no house plays pickup 1002 and then 0x45319e gives +2000 (0x4531f4); then eat anim 1000 (53 frames). Whether 0x453da6 picks the "quickest" source (manual) was not traced | 0x4577ad..0x4578ff, 0x457af9..0x457b89, 0x4530c9, 0x45319e |
| 14 | Hungry message 0 at food < 1000 | **C, refine** | In the idle branch only for an **adult** (0x412099: not child, not baby). In the failed-eat handler: if not a baby. Controlled types: if still < 2500 after beer | 0x45aa2a..0x45aa64, 0x45a568..0x45a5a0, 0x45a9cc |
| 15 | Sleep: < 2500; home +5000 (+5000 furniture); outdoors +1000; soldier +10000; scout +5000 | **C** | Fallback to outdoors when task 32 or 35 fails (parent state 1 or 2). Soldier test is MasterType bit 0x80, scout is 0x45a1ea (job 73/30) | 0x4579c4..0x457ade |
| 16 | Outdoor nap 325 frames | **C for men; refine** | Woman_00_Sleep is 440 frames, boy/girl_00_Sleep 477 frames | z_animation_descriptions |
| 17 | Home visit conversation +250 "if the spouse is at home (0x4124b5)" | **R** | 0x4124b5 = H+0xc ≠ 0xffff = **married** (spouse anywhere). Same for the row bonus (needs home **and** married) | 0x4124b5, 0x416732, 0x457ef3, 0x45bfb6 |
| 18 | Task 32 arrival conversation +250 if married | **C** | Applies to every walk home: tasks 23, 24, 37, 38 all push task 32 (0x457dd8) | 0x45766a..0x457695 |
| 19 | Religion +250 per home visit with oil (house+0x6c > 0) | **C** | Tests the oil wear byte, not the fire bit (equivalent) | 0x457f42..0x457f5b |
| 20 | Prayer: site MotivateReligion (landscape +0x42), +value per event 130, 3 events → +150 temple/HQ, +300 graveyard/maya temple | **C** | `motr` fourcc stored at +0x42; event 130 → handler index 11 = 0x45b441; Motivate_Religion has events at 100/200/300 | 0x404683, 0x414317 table, 0x45b531..0x45b58f, CIF |
| 21 | Talk: +20 to talker and partner **per talk**, "event 130 at frame 2"; talks repeat while < 60 | **R** | social_speak (slot 1007) has **10** event-130 frames (2, 75, 85, 101, 126, 146, 165, 196, 217, 235; the E variant 12). Each adds +20 to the talker and +20 to the partner (if the partner is not a child/baby), so one full talk ≈ **+200** each (cap 250) [I: assumes each listed frame event fires once at Speed 6; the iterator 0x414bb2 was not read]. Woman_00_social_speak has 7 → +140. If the partner is not found at an event, 0x452ce8 marks the animation interrupted and the task **fails** after the partial gain | anim CIF, 0x45b441..0x45b52c, 0x452908 case 3 |
| 22 | Talk can lead to courtship (0x416c12) | **C** | At each talk event when the partner is the opposite sex (0x412059) and the partner is unmarried (0x416732 false) | 0x45b4d8..0x45b514 |
| 23 | Women never pray | **C** | Motivate 0 0 → 0x45b941 can only return index 0; the forced talk at 0x45a616 is param 0. (Woman_00_Motivate_Religion exists in the data but is unreachable from these paths) | 0x45b941, 0x45a60a |
| 24 | A woman talks when conversation < 60 | **R (path)** | Not from the idle decision (she always gets task 36). Only after a failed root task: mostly task 36 failing (a homeless woman's task 36 fails at once, 0x457bc8 → 0x459146 = state 0xff; a housed woman's task 38 with nothing missing fails at once, 2/3 of rolls) → 0x45b941(2) if < 60, else a 1-in-4 talk regardless of value | 0x45ab01, 0x45a5e0..0x45a616, 0x458cf5, 0x459146 |
| 25 | Walking cost 10×(road?1:2), halved for soldier/merchant/shoes, charged to food and sleep per step | **C** | | 0x4122e6, 0x41d3bf, 0x45baab |
| 26 | Map flag bit 0 without 0x30 = road | **U (likely)** | Bit 0 marks a "way" cell with a 2-bit subtype in 0x30. The road-building code clears subtype-0x20 neighbours (0x41f55a) and writes subtype 0 via 0x41f3b0(cell,0); 0x41f535 writes subtype 0x10. So subtype 0 = finished road fits; 0x10/0x20 (probably planned/under construction, or signpost) cost full | 0x41f4b0..0x41f4f7, 0x41f535, 0x41f5b2, 0x41f5d4 |
| 27 | Babies: food never decays, so they do not starve | **R (reason), C (outcome)** | The passive tick skips babies, but the walking cost does not: task 41 walks the baby to its mother (0x4550ce) and every step costs 20 food; babies never eat (food < 2500 falls through for babies, 0x45aa14). A baby can reach food ≤ 50 and lose life, but the baby stage (19 needs ticks) is shorter than the 40 ticks needed to die | 0x458f31, 0x4122e6, 0x45aa14 |
| 28 | Women, not druids, install oil and light the fire | **C** | (a) The only writer of the fire bit is 0x41a562 inside 0x41a551; (b) an unlimited grep of byte writes to +0x6a/+0x6b/+0x6c finds only 0x41a55b (install) and the wear loop 0x419918; the other hits (0x40eb42, 0x40ebd6, 0x42daf5, 0x42e261, 0x42e41a, 0x43cde9, 0x43fdf2, 0x468328, 0x47eb49..71, 0x480600) are GUI/engine objects, not houses; (c) 0x41a551's only caller is task 38 (0x458c29); task 38 is pushed only by task 36 (0x457c7a); (d) pending-order setter 0x45a383 is called with orders 0x19, 0x2a, 0x10, 0x2e only, never 0x26; (e) no druid job id (36/90) is tested; a druid's work path is task 3 → task 18 (work anim, production 0x454a02, experience 0x45b6f8), with no delivery branch; task 3's job-specific cases are only jobs 12/17/20/56/60/63. Druid delivery to homes: **not found** | greps above, 0x456b17..0x456b67, 0x456fb5.. |
| 29 | Task 38 item choice and goods | **C** | Random start in {furniture 17 → +0x6b, crockery 18 → +0x6a, oil 25 → +0x6c}; first with wear 0; fails at once if none missing. Install = 40; oil sets +0x64 bit 1 | 0x458c55..0x458ced, 0x458c01..0x458c29, 0x41a551 |
| 30 | House wear −1 per 720 ticks for the three bytes; fire out at oil 0 | **C** | | 0x4198fe..0x419941 |
| 31 | Task 36: birth needs ≥ 4 pantry units; rand%3 → 38/38/37; flag ==3 forces 37 | **C** | Birth also needs a husband (H+0xc), else the order is cancelled. "Units": 0x419ae3(2,0) → 0x41a24c returns row tenths / 10; a meal (0x419990(2,1,0)) checks ≥ 1 unit and subtracts 1 unit = 10 tenths via 0x41a1b9 | 0x457bb2..0x457c81, 0x41a24c, 0x419990 |
| 32 | Pantry deposit = count × 2, × 2 with crockery; deposit unclamped (×10 tenths) | **C** | 0x454421 → 0x419961 → 0x41a1b9(row, units×10), no clamp below 0xffff. Only into a same-player house with type flag 8 and house-type +0x48 bit 1 at her cell | 0x457d41..0x457d93, 0x454421, 0x41a1fd..0x41a23d |
| 33 | Beer for controlled types (CT+0x164 bit 0x100 = WalkOn 256) | **C** | n = min((10000−food)/400, slot); food += 400n; slot −= n; the bit is not cleared at 0. WalkOn parser ORs into +0x164. Types: scout_trainee, soldier/spearman/archer a-c, Indian/Eskimo warriors. Controlled types then fall through the decision (no task 21) | 0x45a950..0x45a9c5, 0x402adb, creatures.cif |
| 34 | Beer slot = 200 on kit-out | **U (likely)** | 0x45b9fd sets any granted gear slot to 200; whether the barracks kit (0x415fb3) passes bit 8 was not traced | 0x45ba91, 0x415fa5 |
| 35 | Age-up: baby → child at age > 18; child → adult at age > 42 (message 7) | **C** | Only in the idle branch (stack empty). Baby → job 3 if female else 2; child → job 1 if female else 0. Child → adult also clears parent links (0x416777/0x416764). No message for baby → child | 0x45a662..0x45a81a |
| 36 | Work cost per cycle (20 − characteristic) | **C** | Missing human record: full Energy and Condition only | 0x45b872..0x45b938 |
| 37 | Row bonus R17 | **C** | Conversation row: 100 needs a home and marriage; reads stamina (index 1) | 0x45beec..0x45c09c |
| 38 | Gear wear (R10) and shopping (R9) | **C, refine** | Wear: wooden tool and shoes −2, removed when slot ≤ 1; iron −1, removed at 0; beer skipped (0x45bc44..0x45bd10). The shopping counter P+0x13a only advances when a man reaches the equipment step (after the social gate and the task-33 check), not on every decision | 0x45acd1..0x45ad54, 0x45bc44 |
| 39 | Init values | **C** | Non-babies start with food 3000..10999 (stored unclamped) | 0x45a0bb..0x45a0e8 |
| 40 | Clock gates: needs 180, gear 360, house 720 ticks from the world tick | **C** | 0x41b528..0x41b569 compute t%12, t%180, t%360, t%720 from [world+8]; 0x4118dd gates 0x45a3a7 and 0x45bc44 | 0x41b518, 0x4118dd |
| 41 | Work cost has one call site (task 3 state 2) | **C** | Only `call 0x45b872` is 0x456aa4 | grep |
| 42 | No production-rate / experience penalty from low social | **C** | Readers of the social bytes: needs code, the well-being score (0x416fb3/0x416fd0), mini view (0x44458d), debug (0x4461ee), window (0x44dd9e). 0x411144 / 0x4178c7 index a player record (0x42a42e), not P | grep `0x45a233`, `+0x130` |
| 43 | R14 death | **C** | Death counter [players+0x24+p*0x1c]++; local player: message 0x19 at the position (only if 0x414e51 gives an id) and the 0x4b5860 jingle; 0x411203(id,1) removes | 0x45c136..0x45c1cf |

**Not re-checked:** the lost check (0x41b92d, every 720 ticks); the claim that the well-being
score 0x416ed1 has no gameplay effect; the UI bar coordinates and message-id meanings; the talk
partner criteria (0x45627a); the measured 83 ms tick and the duration of a 309/247-frame animation
in ticks (the Speed 12 vs Speed 6 rate); the AI top-up 0x460ed2.

## 2. Important mechanics the spec does not mention

1. **The failed-root-task handler** (section 0 above) is the only place the busy-branch switch runs,
   and it is where women get most of their talks (the 1-in-4 random talk after task 36 fails).
2. **Home meal = meal + full home visit** (task 23 pushes task 35): +5000 food, +5000/+10000 sleep,
   +250 conversation if married, +250 religion with oil, possibly a second unit.
3. **Talk gains come per event**: about +200 per talk for men (10 events), +140 for women (7), for
   both talker and partner; an interrupted talk (partner gone) fails mid-way.
4. **Needs-polling tasks**: soldier at post (47), tasks 14 and 15 end themselves on low food/sleep
   (47 also sends message 0x12). This settles the spec's open question 6: a posted soldier does
   reach the idle decision when food or sleep < 2500.
5. **Babies lose food when walking** and never eat.
6. **Prayer-site search is radius-limited**: 0x454cf6 searches locally (0x12) and then with a
   0x1e range; a temple beyond that is not found [I: exact metric not traced].
7. **Sleep animation length differs by body**: women 440, children 477 frames.
8. **Message 0 in the idle branch only for adults.**
9. **Task 21 throttle**: in state 3 it waits while a per-player counter `[player+0x2c]` is at least
   a stock-derived limit (0x41b839), and increments that counter when no food is found (0x457847).
   Effect not traced [U].
10. **Courtship timers** decay each needs tick for unmarried humans (0x416bca), alongside 0x416e3a and
    the well-being score 0x416ed1.

## 3. Consequences for the Odin code (not edited)

- `economy_needs.odin:51-54` runs `needs_after_task` (the < 60 check) after every Work and
  Housekeep decision: wrong. It should run only when the previous root errand **failed**, with the
  per-command cases above (and the 1-in-4 talk for failed housekeeping).
- `needs.odin` `needs_work_gate` `.Social_First`: no such state in the original.
- `talk_gain = 20` per talk: should be +20 per event, 10 events for men (12 facing E), 7 for women.
- `needs_settler_home_visit(…, task_spouse_home(…))` and the row bonus use "spouse at home": the
  original uses "married".
- The home meal should push a home visit (task 35 effects) and play no eat animation.
- Babies should pay the walking cost.
