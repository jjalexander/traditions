# Cultures (2000) needs, life force and consumption: findings and implementation spec

**Evidence tags**
- **[V]** verified in Cultures.exe (GOG Build 227). Addresses are VAs in the disassembly (scratch analysis, not kept).
- **[D]** read from the installed data (CIF dumps).
- **[M]** stated by the manual. Pages are the printed footer numbers in the manual text dump (scratch analysis, not kept). The
  table of contents numbers run 3 higher: §11.6 is listed at 22 and printed on page 19.
- **[I]** inferred.
- **[U]** unknown, with a lead.

`notes.md` beside this file is the raw evidence log.

**Clock.** One original world tick is 83 ms (measured). Every duration below is given as
`N ticks = S s`, with S = N × 0.083. The engine runs at 60 Hz and matches results, not ticks: it
counts game seconds and fires each periodic rule when its period has elapsed.

**Naming.**
- H is the human record: `0x412170(creature)`, pool `[0x4bcb4c]`, indexed by creature +0x48.
- P is the person block at H+0x170. The probe calls it `person`.
- T is the task block at P+4, which is H+0x174, the probe's `ai`.
- JD is the job-description record for the settler's job level (`0x45b6d7`).
- CT is the creature-type record `[0x4bcf80] + type*0x1d4`.

## Corrections to existing repo docs

These are the results that contradict `docs/GAME_RULES.md`, `docs/JOB_SYSTEM.md` or the manual.

1. **Sleep adds a fixed amount; it does not restore to a level.**
   - A nap outdoors adds 1000/10000. A visit home adds 5000, and another 5000 with furniture.
   - The settler sleeps when rest is below 25%, and repeats naps while it stays below 25%.
   - So the manual's "30% outdoors / 50% at home / full with furniture" [M p.21] is roughly what
     you see, but the rule is additive [V 0x457a8f, 0x457f13..0x457f3d].
   - GAME_RULES' "wakes at that level" is wrong.
2. **Only hunger kills.**
   - Life drains only while food ≤ 50/10000, and otherwise regenerates +2 per needs tick
     [V 0x45a3f4].
   - Sleep, conversation or religion at zero cost no life. The only callers of the life setter
     `0x45a2ad` are:
     - regen (0x45a402);
     - starvation (0x45c129);
     - wounds (0x45bdf8);
     - an AI-only top-up (0x460f6c).
   - GAME_RULES' "a lethal need at zero" should read "food at zero".
3. **Characteristics reduce only the per-work-cycle cost.** Each point takes one off a cost of 20.
   They do not touch walking or the passive decay [V 0x45b872]. At 10 points the work cost halves.
   The manual's "barely exists" [M p.20] is an overstatement.
4. **The per-level rates are flat.** All ten `jobdescription.cif` levels have `Energy 20` and
   `Condition 20` [D]. Only `Motivate` differs between levels, and it doubles as the urgency
   threshold (rule R6).
5. **Women, not druids, bring oil** (good 25) home and light the Sacred Fire [V 0x458cc2,
   0x41a551; task 38 is pushed only by the woman's task 36, 0x457c78]. The manual credits the
   druid [M p.21]. The druid makes the oil at the temple
   (`temple`: `Stock 0 24` mushrooms in, `Stock 1 25` oil out [D]).
6. **Home food is pantry units.**
   - One carried food becomes 2 units, or 4 with crockery [V 0x457d48].
   - One home meal eats 1 unit and gives +5000 [V 0x45796e].
   - A meal at a store, producer or berry bush gives +2000 per good [V 0x4531f4, 0x457b6a].
   - So food eaten at home is worth 5× (10× with crockery) the same good eaten at a store.
7. **A birth needs at least 4 pantry units** [V 0x457c0a]. The manual says 5 [M p.43 §14.4.8.1].

## 0. Religion and the higher trades (asked by the user)

**Which trades need it** [D jobdescription.cif + creatures.cif]

- Religion is required only at JobLevels 4 and 5 (`Motivate 20 20`): toolsmith, iron smelter,
  bowmaker, armour smith, weapon smith, weapon maker, brewer, goldsmith (trainee = level 4,
  master = level 5).
- Levels 2 and 3 (`Motivate 0 20`) need conversation only. Levels 0, 1 and 6-9 need neither.
- `Condition` is the sleep cost (debug label "condition" for P+0x128, 0x4b2090), not religion.
  It is 20 at every level.
- Mapping: Motivate's first number is religion (JD+4, compared with P+0x131); the second is
  conversation (JD+5, compared with P+0x130) [V 0x45b845, 0x45a475, 0x45b8c8]. The manual's
  appendix agrees (the bowmaker lists "religion", the baker does not) [M appendix §16.3].

**Thresholds and what happens** [V]

- Religion runs 0..250 and starts at 250 (0x45a11b).
- It falls by `20 − piety` per work cycle (0x45b8bb) and by 1 per needs tick of 180 ticks = 14.94 s
  (0x45a48d). A man of any other level has it "frozen" (no decay; 0x45a465).

| Religion | Effect |
|---|---|
| < 20 (the Motivate value), urgent | **He does not start work.** 0x45ac43: when 0x45b845 is false, the man's decision skips the work branch and goes to the social choice (0x45ae62 → 0x45b941), which pushes task 29 (pray) |
| < 60 | At every task boundary he first goes to pray (0x45b941 from the busy branch 0x45a5cd and from the end of the decision), then resumes |

- There is no rate penalty, no certificate loss and no experience loss:
  - P+0x130/0x131 are read only by the decay, the costs, 0x45b845, 0x45b941, the UI and debug;
  - the production rate and experience code (0x454adf, 0x45b6f8) never read them.
- He simply stops working, so he also stops learning (experience comes only from finished work).
- With no reachable prayer site and no lit home fire:
  - task 29 fails;
  - the busy branch tries the other need (0x45a620, excluding religion);
  - then idles (task 1);
  - the next decision tries to pray again.
  - So at religion < 20 he never works again until a site exists. Between 20 and 60 he works, with
    a failed prayer attempt and an idle loiter at each task boundary [I: the loop follows from
    the structure; probe P13].
- The same mechanism applies to conversation for levels 2-5 (threshold 20 urgent, 60 at
  boundaries).
- The well-being score H+0x16e (0x416ed1, every needs tick) loses 15 for each need below 15%,
  including religion. It is only averaged into the player statistics (0x41b8e4 → player+0x34),
  with no gameplay effect [V].

**Where he prays, how much and how long**

- **Sacred site** (task 29 param 1):
  - the nearest landscape or house whose landscape type has `MotivateReligion` > 0: every HQ form
    (the blue flame of the main warehouse) 50, temple 50, graveyard 100 [D landscapedefs];
  - he walks there and plays slot 1005 `Motivate_Religion`: 309 frames = 309 ticks = 25.6 s;
  - events 130 fall at frames 100, 200 and 300, each adding the site's value (0x45b578), so one
    prayer at the HQ or temple gives **+150** [V code, D anim; field identity I];
  - one prayer is one task. He prays again only if the value is still < 60, so one prayer almost
    always suffices from below 20.
- **At home with a lit Sacred Fire**: every visit home (task 35, mainly the sleep visit) sets
  religion **+250**, i.e. full, if house+0x6c > 0 (0x457f42) [V]. No animation. It is part of the
  0.83 s stay [I].
- A dwelling's landscape type has no MotivateReligion, so another family's lit fire is not a
  prayer site [I: only temple, HQ and graveyard carry the key].

**Oil and the dish on dwellings** [V]

- Good 25 (oil/incense) is made by the druid in the temple from mushrooms (good 24): `temple`
  `Stock 0 24 10`, `Stock 1 25 20`, `Inhabitant 90/36` [D].
- **Delivery to homes is done by the house's woman, not the druid.**
  - The only code that installs it is task 38 (0x458b8d), which is pushed only by the woman's
    housekeeping task 36 (0x457c78).
  - Task 38 picks a missing item among furniture, crockery and oil, fetches it from wherever it is
    stocked (the temple's outgoing store or a warehouse), and at home calls 0x41a551(2): house+0x6c
    = 40 and house+0x64 |= 2 (the fire lit, which draws the blue flame).
  - The manual says the druid lights it [M p.21]. A full grep finds exactly one writer of the fire
    flag (0x41a562, `or [house+0x64], 2`) and one caller of it (task 38). **Druid delivery to homes:
    [U] not found.** If the druid carries oil at all, it is to stores [I].
  - A home without a woman never gets oil.
- **How long one oil lasts:** house+0x6c falls by 1 every 720 ticks = 59.76 s (0x4198fe, all
  three wear bytes). When it reaches 0 the fire flag is cleared (0x41993a).
  40 × 720 = 28,800 ticks = 2,390 s = **39.8 min**.
- Every man living there gets full religion on each home visit for that time.

**Women and religion** [V]

- A woman's religion value decays (she is not male, so 0x45a465 never freezes it).
- But 0x45b941 can only choose a need whose Motivate > 0, or index 0 (conversation) by default.
  A woman's Motivate is 0 0, so **women never go to pray**.
- Her home visits do top it up, and nothing reads it for her.
- Her window shows only food and sleep. The minimised view's religion bar shows only for adult
  males (0x412059). So religion is effectively men only, as GAME_RULES says.

**UI**

- In a man's window, the religion row label is dim when his level's Motivate[0] is 0
  (0x44df58..: colour 3 when the JD value is 0, else 1): the manual's "grey, frozen" [M p.41].
- Bar: religion × 100 / 250 (0x44dda6). The manual: "if the bar reaches the red area, the Viking
  feels the relevant need" [M p.40]. Where the red zone starts in the bar art is [U: compare the
  bar sprite with 20/250 = 8% and 60/250 = 24%].
- The row's bonus icon is Oil (repo `NEED_ICONS`), lit when the home's fire burns.
- The row bonus byte P+0x12e = 100 with oil, else min(10 × piety, 100) / 2 (0x45bf75).
- The piety spots show the characteristic.

## 1. Data model (original offsets)

### 1.1 Person block P (0x158 bytes, init 0x45a058) [V unless tagged]

| Offset | Type | Name | Range / meaning |
|---|---|---|---|
| +0x000 | u16 | job | job number (MasterJob) |
| +0x002 | u16 | creature type | CT index; 0x45a4a3 etc. test CT+0x18e |
| +0x004 | 0x114 B | T (task block) | 8-entry task stack of 0x1c-byte records at T+0x1c·k, k=1..8: +0 cmd, +4 failed child, +8 state, +0xc state at failure, +0x10 byte counter, +0x12/+0x14 target x,y, +0x18 param |
| T+0xfc = P+0x100 | i32 | last failed command | written by 0x452b3c; the busy branch of the decision reacts to it |
| T+0x100 = P+0x104 | i32 | action type | 4 = wait (0x452dbb), with counter T+0x106 |
| +0x118 | u16 | creature id | back-link |
| +0x11c / +0x120 | i32 | pending player order + parameter | 0x35 = none |
| +0x124 | u16 | decision cooldown | decremented each needs tick; decision skipped while > 0. Writer not found [U: 0x44691f reads it] |
| +0x126 | u16 | **food** ("energy") | 0..10000 (0x45a241). Debug label at 0x4b20a0 |
| +0x128 | u16 | **sleep** ("condition") | 0..10000 (0x45a277). Label at 0x4b2090 |
| +0x12a | u8 | **life** | 0..200 (0x45a2ad); the heart frame (selection.odin) |
| +0x12b..+0x12e | u8×4 | row bonus % | 0..100 per need row, recomputed each needs tick (0x45beec); shown by the window |
| +0x130 | u8 | **conversation** ("motivation social") | 0..250 (0x45a1fb i=0) |
| +0x131 | u8 | **religion** ("motivation religious") | 0..250 (i=1) |
| +0x134 | i32 | chosen motivation | index of the need being satisfied by task 29 |
| +0x138 | u16 | equipment bits | 1 wooden tool, 2 iron tool, 4 shoes, 8 beer (table 0x4b57e8; "Shoes" string 0x4b5850) |
| +0x13a | u8 | shopping cycle | rand%6 at init, +1 per decision; equipment is looked for when it is even (0x45acd1) |
| +0x13b..+0x13e | u8×4 | equipment slot | durability (tools, shoes; 200 on pickup) or units (beer), per bit |
| +0x148 | u8 | experience | see JOB_SYSTEM |
| +0x151 / +0x152 | u8 | carried good / count | |
| +0x154 | u32 | age in needs ticks | +1 per needs tick, never reset |

Init values (0x45a058):

| Field | Baby | Everyone else |
|---|---|---|
| food | 1500 | 3000 + rand%8000 (the setter clamps later) |
| sleep | 4000 | 8000 + rand%2000 |
| life | 200 | 200 |
| conversation, religion | 250 | 250 |

### 1.2 Human record H

- H+0x25..+0x28 are the characteristics: strength, stamina, rhetoric, piety. Each is 0..10
  (0x416ec5; the cap is at 0x416eaa) [V].
- H+0x29 is the unspent bonus points [V].
- A newly created record rolls 6 random +1s across the four characteristics (0x416450) [V]. Which
  creation paths use it (birth, script, or both) is [U: callers of 0x4163xx].
- H+0x22 is a pending birth order [I] (0x457bd5).

### 1.3 Job description JD (jobdescription.cif, per JobLevel) [V layout, D values]

| Offset | Field | Need it drives |
|---|---|---|
| +0 u16 | Energy | food cost per work cycle |
| +2 u16 | Condition | sleep cost per work cycle |
| +4 i8 | Motivate[0] | **religion**: cost per cycle and urgency threshold |
| +5 i8 | Motivate[1] | **conversation**: cost per cycle and urgency threshold |
| +6 u16 | JobEducationValue | |

The pairing is crosswise: P+0x130 goes with JD+5 and P+0x131 with JD+4 (0x45b845, 0x45a475).

| JobLevel | Energy / Condition | Motivate (rel, conv) | Who [D creatures.cif] |
|---|---|---|---|
| 0, 1 | 20 / 20 | 0 0 | civilian, gatherers, contractor, joiner, women, children |
| 2, 3 | 20 / 20 | 0 20 | berry collector, mushroom collector, miller, baker, shepherd, iron miner, coat cutter, cabinet maker, potter, shoemaker, druid, weaver, gold miner |
| 4, 5 | 20 / 20 | 20 20 | toolsmith, iron smelter, bowmaker, armour smith, weapon smith, weapon maker, brewer, goldsmith |
| 6 | 20 / 20 | 0 0 | carriers |
| 7, 8 | 20 / 20 | 0 0 | merchant, scout |
| 9 | 20 / 20 | 0 0 | soldiers, foreign warriors |

The manual's appendix rows agree: baker "food, sleep, conversation", bowmaker "+ religion"
[M appendix §16.3].

### 1.4 Creature type CT [V]

| Field | Meaning |
|---|---|
| +0x18e | MasterType bits: 2 human (0x45a193), 4 male (0x45a4c4), 8 female (0x45ae7e), 16 child (0x45a4a3), 32 baby (0x45a1b3), 64 master, 128 soldier (0x45bb00) |
| +0x16e | MasterJob: 72 merchant (0x41264d); 73 or 30 scout (0x435c1d) |
| +0x18c | `Equipment` mask: 1 2 for workers, 4 for merchant and scout [D] |
| +0x164 | `WalkOn` values ORed together (list parser 0x402adb). Bit 256 marks a "directly controlled" type: it uses beer and reports hunger instead of eating by itself, and sleeps outdoors (0x455147 returns true iff bit 0x100 is set) [V]. Types with `WalkOn 1 4 64 256 512`: scout_trainee, all soldier/spearman/archer ranks, and the Indian/Eskimo warriors [D]. The merchant is not among them |

### 1.5 House [V]

- House+0x54.. is the stock rows in tenths (production spec). A dwelling's row is `Stock 0 2 N`,
  food incoming, N = 5 / 10 / 15 for `residence_tent` / `home_house` / `home_big_house`, and 3 for
  foreign homes [D].
- Deposits add whole units ×10 without clamping (0x41a1b9), so the window can show "12/10"
  [M p.46 §14.6.4.1].
- House+0x6a is crockery wear, +0x6b furniture, +0x6c oil (u8 each). An installed item is set to
  40 (0x41a551).
- House+0x64 bit 1 (value 2) means the Sacred Fire is lit. Oil sets it; oil reaching 0 clears it
  (0x41993a).
- The house type record (0x4186e5 returns it) holds at +0x6e the house's landscape element. That
  element's landscape type has a +0x42 byte, `MotivateReligion`. The house instance's +0x6e is a
  different field (the probe's `idle` column). Values:
  temple and all three HQ forms 50, `graveyard` 100, `maya_chucmol_temple` 100 [D
  landscapedefs; field identity I].

## 2. Rules with formulas

Constants used below (all [V]):

| Name | Value | Notes |
|---|---|---|
| NEED_MAX | 10000 | food and sleep |
| MOT_MAX | 250 | conversation and religion |
| LIFE_MAX | 200 | |
| NEEDS_PERIOD | 180 ticks = 14.94 s | gate 0x41b536 |
| GEAR_WEAR_PERIOD | 360 ticks = 29.88 s | |
| HOUSE_WEAR_PERIOD | 720 ticks = 59.76 s | |

**R1 Passive needs tick, every NEEDS_PERIOD (0x45a3a7)** [V]

```
if !baby:  food -= 10; sleep -= 10
if human:
    if food > 50: life = min(200, life + 2)
    else:         repeat 5: life -= 1; if life == 0 -> die (R14), stop
    age += 1
if child or baby: done
for need in {conversation, religion}:
    if male and JD.Motivate[need] == 0: skip          // "frozen" [M p.20 note]
    need = max(0, need - 1)
recompute row bonus bytes (R17)
```

| Effect | Ticks | Seconds |
|---|---|---|
| Idle food or sleep, 10000 → 2500 | 750 periods = 135,000 ticks | 11,205 s = 3.1 h |
| Life regen, 0 → 200 | 100 periods = 18,000 ticks | 1,494 s = 24.9 min |
| Starvation, 200 → 0 | 40 periods = 7,200 ticks | 597.6 s ≈ 10 min |
| Idle conversation, 250 → 59 | 191 periods = 34,380 ticks | 2,853 s = 47.6 min |

**R2 Walking cost, per completed cell step (0x4122e6 ← 0x413db3/0x413e24, 0x45baab)** [V]

```
cost = 10 * (road ? 1 : 2)             // 0x41d3bf; road = map flag bit0 set and bits 0x30 clear [I: road]
if human and (soldier or merchant or has shoes): cost /= 2
food -= cost; sleep -= cost
```

This is the dominant drain. One step takes ceil(256/WalkSpeed) ticks: 11 at WalkSpeed 24
(measured).

| Walking | Steps | Ticks | Seconds |
|---|---|---|---|
| Continuous, off road, from full food down to 25% | 375 | ≈ 4,125 | 342 s |
| The same with shoes | 750 | ≈ 8,250 | 685 s |

**R3 Work cost, once per work cycle (task 3 state 2, 0x456aa4 → 0x45b872)** [V]

```
food        -= max(0, JD.Energy      - strength)     // 20 - s
sleep       -= max(0, JD.Condition   - stamina)
conversation-= max(0, JD.Motivate[1] - rhetoric)     // only levels 2-5
religion    -= max(0, JD.Motivate[0] - piety)        // only levels 4-5
```

- If the human record is missing, the full Energy and Condition are charged (0x45b920).
- Mapping task-3 state 2 onto the engine's "finished cycle or delivery" is [I]. It is the only
  call site.

**R4 Eating** [V amounts; I loop]

- Trigger:
  - food < 2500 (25%), checked when the task stack is empty (R11) (0x45a92b);
  - for a directly controlled type (CT+0x164 & 0x100) beer is used instead (R5);
  - everyone else pushes **task 21** (eat search). Babies never eat.
- Where [M p.19; V partial: task 21 states 1/5/7 push tasks 23/22, or eat at a store]:
  1. home pantry, if he has a home with food in it (task 23);
  2. otherwise the source he can reach most quickly: a ripe berry bush, a storage building, or a
     food producer's outgoing store (hunter, fisher, berry collector, baker [D `Stock 1 2 20`]).
  The decision is made once at the start and never revised on the way [M p.38].
- Gain per unit eaten:
  - home pantry: 1 unit → food += 5000 (task 23 0x45796e; task 35 0x457ee3);
  - store or producer: 1 food → food += 2000 (task 22, 0x457b6a: house at the cell 0x41e7c0 →
    0x454453 → 0x419990);
  - berry bush: 1 berry → food += 2000 (0x45319e, after the pick-up anim 1002; the bush steps
    "berry … 03" → "… 01" [D AddNextLandscape 2]).
  - Which path is which was swapped in an earlier draft [I from the call chain]. Both give +2000.
- Eat animation: slot 1000 `BaseCharacter_Work_DoEat`, 53 frames = 53 ticks = 4.40 s [D].
- Repeats: a task 21 eats one unit and ends. The idle decision runs again and starts another task
  21 while food < 2500 [I from the structure]. So eating away from home ends at 2500..4499;
  eating at home ends at 7500+.
- On every visit home (task 35), he also eats one unit if food < 7000 and the pantry is not empty
  (0x457ea7).
- Messages:
  - food < 1000 (10%) sends message 0 ("hungry, show me food", [M p.19 "he will ask you for
    help"]), at 0x45aa2a and in the busy branch when task 21 failed (0x45a568);
  - the F7 "Hungry" filter uses the same < 1000 [V 0x4435e3; M p.36 §14.2.9.4.4].

**R5 Beer provisions (0x45a950)** [V]

- Applies to a type with CT+0x164 & 0x100, when food < 2500 and equipment bit 8 is set:
  ```
  n = min((10000 - food) / 400, beer_units)
  food += 400 * n
  beer_units -= n                  // slot P+0x13e; clearing the bit at 0 is [I], no code seen
  ```
- If food is still < 2500, message 0 is sent. He does not look for food himself [M p.30-32].
- Kitting out (0x415fb3 → 0x45b9fd) sets the slot to 200 units [I: the same setter as tools]. So
  one beer good is worth up to 80,000 food, about 10 refills from 25%. That matches "curb his
  hunger several times" [M p.32].
- Discharge loses the beer [M p.49 §14.6.8.5].

**R6 Conversation and religion** [V]

- Two thresholds use the same JD bytes:
  - urgent: value < Motivate (20), via 0x45b845;
  - opportunistic: value < 60, via 0x45b941.
- 0x45b941 selection:
  ```
  best = 0
  for i in {conv=0, rel=1}, excluding the one that just failed:
      m = Motivate(i); v = value(i)
      if m > v: choose i; break
      if m > 0 and v < value(best): best = i
  chosen = (break ? i : best)
  if value(chosen) < 60: push task 29(param = chosen)
  ```
- It runs:
  - after every finished task that is not a soldier's (busy branch default);
  - at the end of the idle decision;
  - first in a man's decision when 0x45b845 says a need is below its Motivate.
- A woman (Motivate 0 0, never "frozen" because she is not male) decays 1 per tick in both. Only
  conversation can be chosen, because `best` stays 0. So a woman goes to chat when conversation
  < 60. Women's religion decays invisibly.
- **Task 29, talk (param 0)** [V 0x45859b, 0x4533db, 0x45b441]:
  - find someone to talk to (0x454cf6 → 0x45627a: a person of the same player who is not inside
    a house and not busy), walk to him, play slot 1007 `social_speak` (247 frames; event 130 at
    frame 2);
  - the event adds +20 to the talker and +20 to the partner if the partner can use it
    (0x45b6b3);
  - the talk may lead to courtship and marriage (0x416c12) [I];
  - one task is one animation, so talks repeat while the value is < 60 [I].
- **Task 29, pray (param 1)**:
  - find a site with MotivateReligion > 0 (temple, HQ, graveyard), walk there, play slot 1005
    `Motivate_Religion` (309 frames = 309 ticks = 25.6 s), with events at frames 100, 200 and 300;
  - each event adds the site's MotivateReligion, so a prayer at a temple or HQ adds +150.
- **Home** [V 0x457642, 0x457efe, 0x457f4b]:
  - walking home (task 32) gives conversation +250 on arrival if married (0x416732);
  - task 35 gives conversation +250 if the spouse is at home (0x4124b5) and religion +250 if the
    home's fire is lit (house+0x6c > 0);
  - this matches "his need … is then completely satisfied" [M p.21].
- Animal-free "MotivateCulture 100" sites (`bigrock01`, Olmec heads) exist [D]. Whether talk
  uses them is [U: 0x45b405 reads the cell value 0x41c911 against 250].

**R7 Sleeping** [V]

- Trigger: sleep < 2500, when idle and after food (0x45aa81), pushes **task 24**.
- Civilian (CT+0x164 bit 0x100 clear) path:
  1. task 2 (restore look);
  2. task 32 (walk home);
  3. task 35 (in the home): sleep +5000, +5000 more with furniture; also R4's meal and R6's
     conversation and religion;
  4. wait 10 executor ticks hidden inside (0x457f8d → 0x452dbb(10)): 10 ticks = 0.83 s
     [I: unit; probe P3].
- If task 32 or 35 fails (no home, unreachable), the parent fails over to state 4 (0x457a76): find
  a spot nearby (0x45312b), lie down, play slot 1001 `Work_Sleep` (325 frames = 325 ticks =
  26.98 s), then sleep +1000.
- A directly controlled type goes straight to state 4. A soldier gets +10000 and a scout +5000
  (0x457a8f).
- Steady state: homeless naps repeat while < 2500, so a homeless settler wakes at 25-35% after
  about 2 naps of 27 s each.

**R8 Women keep house (task 36)** [V 0x457bb2]

- Idle decision for a woman with no urgent need: if she has a home, push task 36.
  - If a birth is ordered (H+0x22 ≠ -1):
    - with ≥ 4 pantry units, start the birth (task 46 with the husband);
    - with fewer, always push task 37 (bring food) (0x457c0e). The random branch below is not
      used.
  - Else r = rand % 3:
    - r ∈ {0, 1}: **task 38**, equip the home. Start at a random index into (furniture 17,
      crockery 18, oil 25) and take the first the home lacks (wear byte 0). Fetch it from a
      producer or store (0x453da6), carry it home, install it (wear = 40). Oil also lights the
      fire. The task fails at once if nothing is missing.
    - r = 2: **task 37**, bring food home. Fetch 1 food from the nearest source and deposit
      count×2 units, ×2 again with crockery (0x457d48).
  - A player-specific flag at [0x4bce17 + player*0x33] == 3 forces r = 2 [U: likely an AI or
    difficulty switch].
- Whether task 37 stops when the pantry is full is [I]: the source finder probably checks room;
  the deposit itself does not clamp.
- All occupants eat from the pantry and benefit from furniture and oil [M p.21, 26].
- Homeless women ask to move into a free home: message 8 when 0x41799e finds one (0x45aabf)
  [M p.26].

**R9 Equipment shopping (men)** [V 0x45acd1]

- On every other idle decision (P+0x13a even), look at item (P+0x13a % 6) / 2 of (wooden tool 12,
  iron tool 13, boots 16).
- Fetch it (task 20) if:
  - the tribe has it in stock somewhere (0x42bdad stock > 0);
  - he does not have it;
  - and his type's Equipment mask allows it, or it is boots.
- Pickup sets the slot to 200 (0x45ba91).

**R10 Wear** [V]

- Personal gear, every GEAR_WEAR_PERIOD (0x45bc44):

  | Item | Wear per period | Removed at | Lifetime |
  |---|---|---|---|
  | wooden tool | −2 | slot ≤ 1 | ≈ 101 periods = 36,360 ticks = 50.3 min |
  | shoes | −2 | slot ≤ 1 | ≈ 50.3 min |
  | iron tool | −1 | slot 0 | ≈ 201 periods = 72,360 ticks = 100.1 min |
  | beer | no time wear | | |

- House gear, every HOUSE_WEAR_PERIOD (0x4198fe), for non-storage houses: crockery, furniture and
  oil each lose 1 (down to 0). When oil reaches 0, the fire goes out (house+0x64 &= ~2).
  Lifetime is 40 periods = 28,800 ticks = 2,390 s = 39.8 min.
- Storage buildings instead decay 27 per-good bytes at record+0x3c (production subsystem; not
  needs).

**R11 When needs are checked (0x45a4e4)** [V structure]

- The decision runs every tick, but acts only:
  1. **between tasks**: the executor 0x4528b2 has just emptied the task stack (busy branch), or the
     stack is empty (idle branch);
  2. while P+0x124 == 0.
- A running task is never broken off for food or sleep. The busy branch only adds the R6 social
  check at the task boundary.
- "He will drop everything" [M p.19] is therefore per task. In practice it happens after the
  current trip or cycle.

**R12 Growth (idle branch)** [V 0x45a662, 0x45a702]

| Stage change | Condition | Ticks after creation | Seconds |
|---|---|---|---|
| baby → child | age > 18 needs ticks | 3,241..3,420 | 269–284 s |
| child → adult | age > 42 needs ticks | 7,561..7,740 | 628–642 s |

- A baby becomes a boy (job 2) or girl (job 3); 0x45ae7e picks the sex from the type.
- A child becomes a civilian (job 0) or woman (job 1) and sends message 7.
- Because age is never reset, a scripted child grows up 10.7 min after the mission starts.

**R13 Life gains and losses** [V]

| Change | Source |
|---|---|
| +2 per needs tick while food > 50 | R1 |
| −5 per needs tick while food ≤ 50 | R1 |
| −damage per hit | 0x45bd1c; "ManHit" sound when male and damage > 6 |
| +10 per AI cycle | AI player's soldiers only (0x460ed2) |

- The manual says "give him some peace and quiet" [M p.39]. That rest is not required: regen
  depends only on food.

**R14 Death** [V 0x45c114, 0x45bdff]

- When life reaches 0:
  - the player's death counter goes up;
  - for the local player: message 0x19 at the position (0x45d1bf) and `Jingle_Death`;
  - `0x411203(creature, 1)` removes the creature and sends its last message 0xff (0x411259).
- Corpse or grave handling after that is [U: 0x411283 tests the type's `Corpse` key; humans have
  none in creatures.cif].
- Workplace, home and spouse release follow from removal [I].
- Every 720 ticks (59.76 s), after tick 720, a player with zero people is eliminated (0x41b92d →
  0x41b98c). For the local player that is `Jingle_Lost`.
- Nobody dies of age [M p.18].

**R15 Soldiers** [V/M]

- No work cost: they run no task 3.
- Walking costs half.
- Hunger: beer (R5), then message 0 [M p.30 "he will let you know"].
- Sleep: if the idle decision is reached they nap outdoors for +10000 (task 24 state 4)
  [I: whether a posted soldier's stack is ever empty; probe P7].
- Manual commands "Eat" (click a place to look for food) and "Sleep" [M p.44-45] map onto
  pending orders P+0x11c [I].

**R16 Children and babies** [V]

| | Food and sleep decay | Social decay | Eats | Sleeps | Other task |
|---|---|---|---|---|---|
| Child | yes (and walking) | no | task 21 | task 24 | task 40, play (walk to a play spot, 0x454fc2) |
| Baby | no | no | never | never | task 41 (spot near mother, 0x4550ce) |

- Both regenerate life and can starve (a baby starts at food 1500 > 50 and never decays, so in
  practice it does not starve).

**R17 Row bonus bytes P+0x12b+row, per needs tick (0x45beec)** [V]

```
row food:  v = (shoes?40:0) + (home?30:0) + (home.crockery?30:0)
row sleep: v = (shoes?40:0) + (home?30:0) + (home.furniture?30:0)
row conv:  v = married-and-home (0x4124b5) ? 100 : 0
row rel:   v = home.oil ? 100 : 0
if JD value for the row <= 0: v = (conv/rel rows: 100, food/sleep rows: v unchanged)  // no halving
else: v = (v + min(10*characteristic, 100 if characteristic >= JD value)) / 2
```

- The characteristic is strength for food, stamina for sleep, and piety for religion.
- **The conversation row reads stamina** (index 1, 0x45bfd5) where the cost uses rhetoric. Treat
  it as an original display bug [I].

## 3. Need-driven behaviour state machine

This is the per-settler decision at a task boundary (R11), in the original's order. "→ T n"
means push task n.

```
on boundary (task stack empty):
  if pending player order:       → that order
  if baby  and age > 18:         become child
  if child and age > 42:         become adult (msg 7)
  if job change pending:         apply
  if food < 2500:
      if controlled type:        beer (R5); if still < 2500 msg 0; fall through
      else if not baby:          → T21 eat; if food < 1000 msg 0; END
  if not on free ground:         → T34 (step out)                       [I]
  if baby:                       → T41; END
  if sleep < 2500:               → T24 sleep; END
  if child:                      → T40 play; END
  if woman:
      if homeless and free home: msg 8
      if conv >= Mot && rel >= Mot (always for women): → T36 housekeeping; END
      else                        social check (R6)
  man:
      workplace bookkeeping (msg 5/9 when lacking)                      [I]
      if conv < Mot[1] or rel < Mot[0]: social check (R6) → T29; END
      if P+0x13a even: equipment (R9) → T20; END
      if workplace: → T3 work (merchant: T5)
      else: social check (R6) → T29, or → T1 idle
on boundary after a failed task (busy branch, by failed command):
  21 eat failed:    msg 0 if food < 1000
  29 social failed: R6 excluding that need
  default:          R6 check (not soldiers), else → T1
```

Need tasks:

| Task | States | Duration | Result |
|---|---|---|---|
| T21 eat | find source → T23 home / walk → T22 at source | walk + 53 ticks (4.4 s) eat anim [I which anim per source] | +5000 per home unit, +2000 elsewhere |
| T24 sleep | T2 → T32 walk home → T35 in home (wait 10) / fail → spot + 325-tick nap | walk + 10 ticks (0.83 s) home, or 325 ticks (27 s) outside | +5000 (+5000 furniture), or +1000 outside |
| T29 talk | find partner → walk → speak anim | walk + 247 ticks (20.5 s), or 494 (41 s) if Speed 6 halves the rate [U] | +20 each |
| T29 pray | find site → walk → pray anim | walk + 309 ticks (25.6 s) | +3 × MotivateReligion (+150 temple/HQ) |
| T32 / T35 | walk home / inside | walk + 10 ticks | conv/rel +250, meal if < 7000, sleep +5000/+10000 |
| T36 → T37 | fetch food → home | walk + take 3 ticks + put 5 ticks (measured) | pantry +2 (+4 crockery) |
| T36 → T38 | fetch item → home | walk + door ticks | wear byte = 40 (39.8 min) |

Failure handling: a failed child task sets the parent's state to 0xff. Each handler then picks a
fallback (sleep falls back to outdoors, eat retries via the decision).

## 4. Life and death

- Range 0..200, starting at 200 [V].
- Heart frame `0x100 + (100 - hp*100/200)/10`: frames 256..266; 199-200 → 256, 0 → 266
  [V, selection.odin].
- Changes: R13. Death: R14.
- The visible result of starvation: food stays ≤ 50 (0.5%) for 40 needs ticks (10 min) from full
  life, while the settler keeps trying task 21 and sends message 0.

## 5. UI

- **Settler window, man (mode 1)** [V 0x44dd70]:
  - each need row has a label, dim when JD's value for that row is 0 (frozen/irrelevant);
  - a 48×5 bar at (22, y+10) with percent = value×100/10000 for food and sleep, value×100/250
    for conversation and religion;
  - two bonus-object icons, 10 characteristic spots and the `+` button. The repo already draws
    all of these from table 0x4b37e8;
  - the row bonus byte (R17) is passed to the icon-tooltip code at 0x44e06f [I: tooltip text].
- **Woman, child (mode 2)**: food and sleep bars at (100, 176/188, 68×7) (repo values).
- **Minimised window** [V 0x4444c0]: four 40×2 bars at (74, 38/41/44/47) for food, sleep,
  conversation and religion. The last two show only for an adult male (0x412099 && 0x412059).
- **Heart**: in the window at (101,35) and over a selected creature: frame from life (§4).
- **Status icons**: lit when owned: shoes, crockery, furniture, oil, home, partner, workplace, tools,
  beer (repo `STATUS_ICON_SPRITES`). Worn gear shows a wear bar into the red [M p.40].
- **Character list (F7)**: food and sleep status per settler; "Hungry" filter = food < 1000
  [V 0x4435e3]; "Single" = 0x4124b5 false [V 0x4435d0].
- **Info lines**: "intentions and activities", plus "how often he has worked and eaten (within the
  last hour)" [M p.40 §14.4.5.7] [U: counters not traced].
- **Messages** (0x45d01b(player, id, creature, 0, 3000)). The id → text table is [U: look for the
  string table used by 0x45d01b / 0x45ce9b].

  | Id | Meaning |
  |---|---|
  | 0 | hungry |
  | 5 | no work / workplace problem [I] |
  | 7 | grown up |
  | 8 | homeless woman found a home |
  | 9 | [I] no workplace |
  | 0xc/0xd | certificate (Jingle_Master) |
  | 0xe | walk-home failure (0x457658) [I] |
  | 0x10 | not his home / home full [I] |
  | 0x19 | died (positional) |

- **House window, dwelling**: "Food n/cap" (units, can overfill), equipment box showing crockery,
  furniture and oil with wear [M p.46]. Wear percent = byte×100/40 [I].

## 6. Probe recipes for the open values

**P0 prerequisite: a small probe extension.**
- The probe can log the needs today only through `raw on` (P+0..0x200 hex per step) and
  `peek`/`poke` with absolute addresses.
- Add to `creature_row` in `tools/original_probe/probe/probe.odin`:
  - person+0x126 (u16 food), +0x128 (u16 sleep), +0x12a (u8 life);
  - +0x130/+0x131 (u8 social, religion), +0x138 (u16 equipment), +0x13b..+0x13e (u8 slots);
  - +0x154 (u32 age), ai+0xfc (failed command);
  - the top task's +0x18 parameter.
- Add house+0x6a/+0x6b/+0x6c and +0x64 to `house_rows`.
- Add a `pokep IDX OFF SIZE VALUE` command that pokes `person_elem(creature IDX)+0x170+OFF`, and a
  `pokeh HOUSE OFF SIZE VALUE` for houses.
- The recipes below assume these columns. Without them, use `raw on` with `watch` on one creature
  and decode the hex.
- All recipes use the GOG Build 227 install, game speed 1 (`speed 1`), and `log start NAME`
  before the action and `log stop` after. Keep logs in `test-tmp`.

| # | Question | Mission | Setup | Log | Settles |
|---|---|---|---|---|---|
| P1 | Needs-tick period and phase | f_009 (Ice Age, used for the mill) | `watch` one idle woman | food/sleep/age per step | Expect −10 every 180 steps on steps ≡ 0 mod 180, and age +1 at the same steps. Confirms R1 and gives the phase for growth timing |
| P2 | Walk cost and the road test | f_009 | send a civilian 30 cells over plain ground (`rclick`), then along a road if one exists | food per step against cell changes | Expect −20 per step off road, −10 on road, −10/−5 with shoes. If no map has roads, settle `0x41f5b2` by `peek` of the flag layer [0x4bd048] under a known road |
| P3 | Home visit length and the wait unit | c1_01_a (has SetCreatureHome, SetCreaturePartner, temple) | `pokep` the husband's sleep to 2400, `watch` him | task id/state, creature flags (+0, bit 8 hidden), action type (ai+0x100), ai+0x106 counter, sleep, social | Ticks from entering hidden to visible; whether ai+0x106 counts 10 world steps. Confirms +5000 and +250 |
| P4 | Furniture and oil effects | c1_01_a | `pokeh` the home's +0x6b = 40 and +0x6c = 40, repeat P3; `poke` religion to 30 | sleep, religion, house+0x64 | Expect sleep +10000 and religion +250. Then check the fire goes out exactly 40 × 720 steps after the oil was set |
| P5 | Eating repetition and amounts | f_009 | `pokep` a worker's food to 2000 with no home; then with a home and pantry `setstock HOUSE 0 50` | task ids 21/22/23, food, pantry tenths | Is it one unit per task 21 (+2000 / +5000)? Is there a second task 21 straight after? The pantry tenths drop per meal (expect 10). Also the eat animation length |
| P6 | Pantry deposit and crockery | c1_01_a | `pokeh` +0x6a = 40 (crockery); watch the wife | task 37, pantry tenths | Expect +20 tenths per trip without crockery and +40 with. Does she stop at capacity? Does she overfill? |
| P7 | Talk and pray gains and durations | f_009 metal smiths (levels 4/5) or c1_01_a | `pokep` a level-4 man's social to 15 and religion to 15 | social, religion, task 29 param, animation id/frame | +20 per speak event; +50 per pray event (3 per prayer); duration of the speak animation at Speed 6 (247 or 494 steps); repeats until ≥ 60 |
| P8 | Starvation and regen | any mission | `pokep` life 20 and food 0 on a homeless man far from food (or `keep` food at 0 by repeated pokes) | life per step, death message | −5 per 180 steps, death at 0, the death handling, and what remains on the map. Then food 6000: +2 per 180 steps |
| P9 | Growth | a mission with a baby or child (`SetCreature … 4/5`, or `2/3`) | none | job, creature type, age | Baby → child at age 19, child → adult at age 43 |
| P10 | Soldiers | a mission with soldiers and a barracks (c1_0x) | kit a soldier with beer, `pokep` food 2000 | slot +0x13e, food, task stack | Beer slot value after kit-out (expect 200), −n per refill, +400 per unit; whether a posted soldier ever pushes task 24 |
| P11 | Confirm CT+0x164 = WalkOn mask | any | `peek` CT+0x164 for a soldier and a civilian type: `[0x4bcf80] + t*0x1d4 + 0x164` | | Expect 0x345 for soldiers and scouts, 0x45 for civilians. This is a check only: the data already says which types |
| P13 | Religion gate on work | f_009 or any mission with a toolsmith/smelter/brewer (level 4/5) working; c1_01_a has a temple | `pokep` the level-4 man's religion (+0x131) to 10. Run A: with the HQ/temple reachable. Run B: the same man on a map part without a site, or `poke` the temple's landscape MotivateReligion byte ([0x4bcf8c]+type*0x6c+0x42) to 0 and do the same for the HQ | task id per boundary (expect 29 param 1, not 3), religion, house stock rows of his workshop | Confirms that work stops below 20 and that run B never resumes. Then set 40: expect work with a prayer detour at each boundary. Measure the work-cycle count between detours |
| P14 | Prayer gain and duration | same | `pokep` religion 10 | religion per step, animation id/frame | Expect +50 at frames 100/200/300 of slot 1005 (309 steps), and a single prayer per trip |
| P15 | Oil life and home fire | c1_01_a (a home with a woman, temple present) | `pokeh` the home +0x6c = 2; watch house +0x64 and +0x6c | house rows | Expect −1 every 720 steps (phase t%720 == 0), fire bit cleared at 0. Then let the wife run task 38 and confirm she (not the druid) carries good 25 and sets +0x6c = 40 |
| P16 | Women's religion | c1_01_a | `pokep` the wife's religion 10 and conversation 200 | task ids | Expect no task 29 param 1, ever |
| P12 | Message texts | any | trigger P5 or P8 | `shot` and the message tooltip | Map ids 0, 7, 8, 0x19 to text |

## 7. Staged implementation plan

The current engine has:
- walkers only for settlers with a work role (`walker_role`, economy_tasks.odin): women,
  children and the unemployed have `.None` and stand still;
- no homes, partners, life or needs;
- the settler window draws every bar full;
- `selection_heart_sprite(200)` everywhere.

Rule code goes in a new pure file so it is testable without the viewer.

**Stage 1. Needs state and passive rules (no new behaviour).**
- New `src/cultures/needs.odin`:
  - `Settler_Needs {food, sleep: u16; life: u8; conversation, religion: u8; age: u32;
    equipment: bit_set[Gear]; gear_slots: [4]u8}`;
  - constants from §2: NEED_MAX, MOT_MAX, LIFE_MAX, NEEDS_PERIOD_TICKS 180, GEAR_WEAR_TICKS 360,
    HOUSE_WEAR_TICKS 720, thresholds 2500 / 1000 / 50 / 60 / 7000;
  - pure procs: `needs_init(kind, rng)`, `needs_tick(n, kind, job_record, male) -> died`,
    `needs_walk_cost(n, road, halved)`, `needs_work_cost(n, job_record, characteristics)`,
    `needs_gain_*`, `needs_social_choice(n, job_record, exclude) -> (index, ok)`,
    `needs_urgent_social(n, job_record) -> bool`, `row_bonus(...)`;
  - each tagged with its address.
- `jobs.odin`: keep JD Energy, Condition and Motivate (already read for `job_needs`) as numbers.
- `job_session.odin`:
  - add `needs: Settler_Needs`, `home: int` (-1), `partner: int` (-1) to `Job_Settler`;
  - seed `needs_init` in `begin_job_session` from the settler's class;
  - read `SetCreatureHome x y hx hy` and `SetCreaturePartner x y px py` in `startup_commands`
    (26 and 14 uses in the missions [D]).
  - `job_session_update` is not the place for the tick: the economy owns the clock.
- `economy.odin`:
  - `Economy` gains `tick_clock: f64`, plus per-house `comfort: [dynamic][3]u8` and `fire_lit`;
  - `economy_step` advances `tick_clock` by SIM_STEP and, for each whole original tick, keeps an
    integer `original_tick` so the %180/%360/%720 gates fire on the same ticks as the original;
  - this means one `for economy.tick_clock >= ORIGINAL_TICK_SECONDS` loop calling
    `needs_world_tick(original_tick)`.
- `walkers.odin`: count completed steps per walker (`steps_done += 1` where `walker_advance`
  finishes a cell). The economy charges `needs_walk_cost` for the delta each step. Roads are not
  modelled, so every step is off road (cost 20) [A until roads exist].
- `economy_tasks.odin`: in `task_credit_work` (one per finished cycle or delivery), call
  `needs_work_cost` [I mapping of task 3 state 2].
- Tests (`needs_test.odin`):
  - idle decay to 25% at 750 periods;
  - starvation 40 periods; regen 100 periods;
  - work cost 20 − strength;
  - walk cost and shoes halving;
  - social frozen for a male at level 0/1;
  - women decay both.

**Stage 2. UI (visible immediately).**
- `viewer_settler_gui.odin`:
  - replace the full bars at lines 913 and 938 with `value*100/max` from `entry.needs`;
  - the label colour rule stays `active` (JD value ≠ 0);
  - heart frame at line 844: `selection_heart_sprite(needs.life)`;
  - `status_icon_lit` returns true for shoes, beer and tools from `equipment`, home from
    `entry.home >= 0`, partner from `entry.partner >= 0`, and crockery, furniture and oil from the
    home's comfort bytes;
  - add the minimised bars only if the minimise button is modelled.
- `selection.odin` `prepare_selection_heart`: use the settler's life.
- `viewer_house_gui.odin`: dwelling "Food n/cap" from pantry units and the equipment box.
- `viewer_jobs.odin` `announce_job_events`: notices for hungry (id 0, once per crossing below
  1000), death (0x19) and grown up (7).

**Stage 3. Need behaviour for existing walkers (workers and carriers).**
- `economy_tasks.odin`:
  - new `Task_Phase` values: `To_Food`, `Eating`, `To_Home`, `In_Home`, `To_Nap`, `Napping`,
    `To_Partner`, `Talking`, `To_Shrine`, `Praying`;
  - a field `need_return: Task_Phase` so work resumes from scratch afterwards (the original
    restarts from the decision, not mid-trip).
- The boundary hook: at the top of `task_decide` (he is in his workplace between errands) and when
  a delivery or fetch ends (`task_send_home` call sites), call `needs_decide(...)`. It returns the
  first applicable rule in the §3 order: food < 2500, sleep < 2500, R6 social, else none. If it
  returns one, start the need errand instead of work.
- Food sources:
  - reuse `nearest_supply(economy, session, player, GOOD_FOOD, …)` for stores and producers'
    outgoing rows;
  - berry bushes come from `nearest_resource` over berry placements (resources.odin already knows
    `berrycollector` products);
  - the home is first if `home >= 0` and the pantry has ≥ 1 unit.
- Durations:
  - eat 53 ticks (`original_ticks_to_seconds`) plus door ticks;
  - nap 325 ticks;
  - home stay 10 ticks [I] plus the measured put-down;
  - talk 247 ticks [U: P7];
  - prayer 309 ticks.
- Partner search: the nearest settler of the same player who is walking or idle (not `hidden`).
  Give the partner +20 too.

**Stage 4. Homes, women and children.**
- `walker_role` gains `.Housekeeper` (a woman with a home), `.Child`, `.Baby` and `.Homeless`
  (role-less adults, who still need food, sleep and social). Every human gets a walker.
- Housekeeper: R8, with tasks 37 and 38 as fetch/deliver errands to her home. Crockery doubles
  the deposit; installs set the comfort byte to 40; oil lights the fire.
- Homeless women: the message-8 notice; the player assigns homes (new ring command "Assign
  dwelling", or `SetCreatureHome` only, in a first cut).
- Children: play walks (task 40); growth at age 19 / 43 needs ticks, through
  `job_session_change_trade` to job 2/3, then 0/1.

**Stage 5. Wear, gear and death.**
- House wear every 720 ticks; gear wear every 360 ticks.
- Equipment shopping R9 (goods 12, 13, 16 from stores).
- Death (R14):
  - remove the walker;
  - release the workplace (`release_workplace`), the home place and the partner link;
  - announce it;
  - run the lost check every 720 ticks.
- Beer and soldiers (R5, R15) once soldiers walk.

**Stage 6. Probe-driven corrections.** Apply P3, P5, P7 and P10 results to the [I]/[U] constants
above, and record them in `docs/PRODUCTION.md`'s measured table and a new `docs/NEEDS.md`.

## Open questions

1. Home-stay length: is the 10 in 0x452dbb executor ticks? (P3)
2. Is eating one unit per task, re-triggered while < 2500, or a loop to a target? (P5)
3. Speak animation rate (Speed 6): 247 or 494 ticks; and whether talks repeat until ≥ 60. (P7)
4. Resolved: the WalkOn 256 types (scout, soldiers, foreign warriors) are the directly controlled
   ones. Still to confirm by P11. (Was: which creature types carry CT+0x164 bit 0x100: beer, outdoor sleep,
   no auto-eat). (P11)
5. The beer slot value after kit-out (assumed 200). (P10)
6. Whether a soldier at his post ever reaches the idle decision (auto-sleep). (P10)
7. Pantry stop condition for task 37, and whether women overfill. (P6)
8. Message id → text table, and the "worked and eaten in the last hour" counters. (P12; string
   table used by 0x45d01b)
9. Who writes the decision cooldown P+0x124 (only init and the decrement were found).
10. The road predicate in 0x41f5b2 (map flag bit 0 without 0x30): confirm it means a road. (P2)
11. Corpse or grave after death (0x411283), and what happens to a widowed spouse and orphaned
    children.
12. The characteristic roll (0x416450, 6 random points): on birth only, or also for scripted
    settlers?
