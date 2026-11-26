# The original computer player (AI)

How Cultures.exe runs a computer tribe: its structure, the decision rules a no-cheat computer player
can borrow, and every place where the original cheats. Static read of the AI module
0x45d8b0..0x462162 (scratch capstone disassembly, not kept) and a tally of the 67 mission scripts'
`[AI]` sections in `data_l/data_m.lib` (scratch decoder, not kept). The game was not run.

Tags: **[V]** code read at an address, **[D]** game data, **[I]** inferred, **[U]** unknown.
"Second" means one game second = 12 ticks; "minute" = 720 ticks (combat/data.md §1).

This file **corrects** earlier notes in five places (listed in §9). Where they disagree, this file
wins.

---

## 1. Structure

### 1.1 Objects [V]

- The AI manager is the global `[0x4bd874]`. It holds one AI object per player slot,
  `[mgr+4+p*4]`, 0x733c bytes each.
- The manager creates an object for **every slot whose player kind is non-zero**, humans included
  (0x45d953..0x45d97c). The object's **active byte +4** is set only when the kind is 2 (computer)
  (0x45d967 `sete`).
- The constructor 0x45e09e sets player number +0, active +4, the **first-run flag +5 = 1**, empties the
  tribute lists, and sets **UnitLimit +0x7338 = 80** (0x45e0e5).
- Switching active:
  - `AI_Disable p` clears +4 (0x45da6c, via 0x429bb0);
  - elimination clears +4 (0x41b9ba; needs/fork_a.md Q10);
  - a network command (0x42d85b → 0x41ba40) turns a human slot (kind 1) into a computer slot (kind 2)
    and sets +4 [I: a dropped multiplayer player is taken over];
  - on loading a multiplayer save, +4 is re-synced with the kinds (0x45d8f6..0x45d933).
- Not found: who writes kind 2 for single-player computer players (same open question as
  combat/data.md §13 Q8). The AI thinks only if that kind is 2.

### 1.2 Per-player schedule [V 0x45dff0, 0x45f535]

Called every tick from 0x41b280. Player `p = tick % 12` is served when `p < 6` and its object is
active. So each AI player runs **once per game second**, on its own tick phase. With `n = tick / 12`
(seconds):

| When | Routine | What |
|---|---|---|
| first run (+5 set) | 0x4600d1, 0x45f872, then 0x460298 and 0x45ee5d | default defence setup (§5.1); remember own houses as the rebuild list (§4.3); rebuild soldier list; run tasks |
| every second | 0x4602ba | refresh the field-soldier list (§5.2) |
| every second | 0x45e1af → 0x45ee5d | re-evaluate conditions; if any changed, run the task executor (§2) |
| every second | 0x460428 | release soldiers whose task is no longer active |
| `n % 10 == 0` (10 s) | 0x4604b6 | share soldiers between active Attack/Defend tasks (§5.3) |
| `(n+2) % 3 == 0` (3 s) | 0x4608b9 | per-soldier fight loop (§5.4) |
| `n % 60 == 0` (60 s) | 0x460ed2 | **soldier top-up cheat** (§8) |
| `(n+11) % 15 == 0` (15 s) | 0x45f943, 0x45fb72 | rebuild (§4.3); alarm bell (§5.6) |
| `(n+22) % 30 == 0` (30 s) | 0x45fab9, 0x45e8d7 | **stock top-up cheat** (§8); staffing, builders and homes (§3) |
| `(n+48) % 60 == 0` (60 s) | 0x45fbf3 | births and marriages (§4.1) |
| `(n+9) % 15 == 0` (15 s) | 0x45fd2d | drain the player's message queue (§4.4) |

Event hooks into the AI (from the rest of the game):

| Hook | From | Active gate | Effect |
|---|---|---|---|
| creature created | 0x41102b → 0x45de4e | yes | **certificate cheat** (§8) |
| house placed | 0x41828f → 0x45def0 | yes | nothing beyond the gate test |
| house removed | 0x41833a → 0x45df18 → 0x45f658 | yes | stock trimmed on removal (§8) |
| house hit | 0x41a723 → 0x45df84 → 0x45f750 | yes | sound the alarm (§5.6) |
| creature hit | 0x45bdbe → 0x45df57 → 0x45f780 | **no** | hit reaction (§5.5) |
| diplomacy changed | 0x41c14e → 0x45de1f → 0x460169 | yes | soldiers drop orders against that player |
| goal result | 0x430a7a → 0x45dfc3 → 0x45e8aa | n/a | sets an `OnExternal` condition |
| tribute paid | 0x43602a / 0x4385c7 → 0x45e032 | n/a | price lookup (§6.3) |

---

## 2. Tasks and conditions (the mission-script layer)

Mission `[AI]` commands fill two tables per AI object; argument layouts and histograms are in
combat/data.md §11. What follows adds the executor and evaluator.

### 2.1 Conditions [V 0x45e1af, 0x45e21e, 0x4611a0]

- Up to 100 slots of 72 bytes at +0x8ac: state byte +0, tick it last became true +4, tick it last
  became false +8, kind +0xc, **latch** +0x10, then arguments from +0x18.
- **Latch** (the first `bool` of every `AI_SetCondition_*`): once true, a latched condition never goes
  false again (0x4611ae). `OnTime` is always latched.
- Id 100000 means "always true", 100001 "always false" (0x45e177).
- Each kind has a re-evaluation period in seconds (table 0x4b5e3c): 1 s for kinds 1..5 and 11,
  **10 s** for kinds 6..9, **30 s** for kind 10. One pass loops up to 10 times while anything changes,
  so chains of conditions settle within the same second.

| Kind | Command | True when |
|---|---|---|
| 1 | True | always |
| 2 | OnTime | game tick ≥ minutes × 720 (absolute game time, not relative) |
| 3 | OnConditions | mode 1 = **AND** of the ids, 2 = **OR**, 3 = **NOT** of one id, 4 = **XOR** of two ids (0x45e264..0x45e2fa). 0x46114c only checks the argument count for modes 3 and 4 |
| 4 | OnConditionChangeDelayed | the watched condition became true (bool 1) or false (bool 0) at least `minutes` ago |
| 5 | OnDiplomacyChange | relation category of player a toward b equals the given category (0x41c0fa) |
| 6 | OnCreatureInRange | 0x46147d finds an adult human of the chosen player (or any), optionally only hostile, optionally only soldiers, within r of (x, y) |
| 7 | OnHouseInRange | 0x461661 finds a house (of a type, or any), optionally finished only, of such a player within r |
| 8 | OnPlayerSeen | the contact byte `rec(a)+0x1ac+b` is set (a has met b) |
| 9 | OnPlayerDead | the player's state is 3 or 4 (eliminated) |
| 10 | OnNumberOfSoldiers | **player q's soldier count ≥ n** (0x4361c8 counts every soldier of q, garrisoned ones included). q may be any player |
| 11 | OnExternal | the state was set by a mission goal result (0x45e8aa) |

### 2.2 Task executor [V 0x45ee5d]

- Up to 50 task slots of 40 bytes at +0xc (combat/data.md §11 layout). A slot's "active priority"
  +4 is its priority while its condition holds and it is not done, otherwise 0.
- The executor runs **only when some condition changed state** (and on the first run).

| Type | Command | On activation |
|---|---|---|
| 1, 2 | Defend, Attack | stays active; feeds the soldier allocator (§5.3) |
| 3 | BuildHouse | appends (house, x, y) to the rebuild list (§4.3); done. Never used in missions [D] |
| 4 | ChangeDiplomacy | rel[AI][target] = 30/50/70 for category 0/1/2; done |
| 5 | CreateCreatures | **creates `count` creatures of `job` at (x, y)** with 0x435b91 (the SetCreature creator). Done only if the last argument is non-zero; with 0 it **repeats every time the executor runs while the condition holds** (0x45ef94..0x45efd1) |
| 6 | SelfDestroyPlayer | kills every creature of the AI player (0x411203) |
| 7 | ClearTributes | empties both tribute lists |
| 8 | BuildMilestone | places a milestone at (x, y) or the nearest free cell in rings up to 20 (0x4601a0). Never used [D] |

Missions [D]: `CreateCreatures` appears 216 times, jobs 40..43 (tribal soldiers) and 79..87 (Viking
soldiers), count 1..10. 211 lines are one-shot; 5 (all in c1_10_a) use the repeat form. There, a
chain of conditions spawns soldiers again whenever the tribe has fewer than 6 soldiers and its ally
is alive, e.g. `AI_SetCondition_OnNumberOfSoldiers 1 10 0 6 1` then NOT, AND, and spawns with
cond 14. The typical pattern elsewhere is waves on `OnTime` (20, 60, 90, 120 minutes) and on
`OnCreatureInRange` near the AI base.

---

## 3. Jobs, builders and homes (0x45e8d7, every 30 s) [V]

### 3.1 Pending assignments

- 20 records of 24 bytes at +0x7028: kind (1 worker, 2 builder), house id + serial, creature id +
  serial, wanted job.
- Each pass first walks the records. If house and creature still exist and the creature's current job
  equals the wanted job, it is sent into the house with 0x415c1f (the player's "go into building"
  command). If the job still differs, the record **stays and waits, with no timeout**. If either is
  gone, the record is cleared.

### 3.2 Staffing workplaces (houses with State bit 2)

Houses are visited in id order; only finished houses that do not need repair (0x41a648) are
staffed. Wanted staff:

| House | Wanted | Counted as |
|---|---|---|
| store (State 8: supply tent, warehouse, HQ) | 2 | worker slots (0x41888c(8)) |
| defensible (State 128, e.g. tower) | min(NumberOfWorkers, 2) | worker slots |
| any other workplace | 1 | any occupied worker slot (0x4187ea) |

If short and no record is pending for that house:
1. **Candidate:** the nearest own adult **male, non-soldier, without a workplace**, not already in a
   record, within **200** cells of the house (0x45ec96 mode 1). Bucket search, no path test.
2. **Job:** the house type's **first `Inhabitant` job** (+0x4c, first non-empty of 10). Stores and
   barracks list 60 (carrier) first; towers 79 (archer I) [D survey/job-data.md].
3. If the candidate already has that job, he is sent in at once. Otherwise his wanted job is set with
   0x4128f2 (the same call as the player's Change Trade command, 0x42d289) and a record is made.
- One new worker per house per pass. School (no `Inhabitant`) is never staffed.

### 3.3 Builders

- For a construction site (house not finished): wanted = 3 − builders already on it (0x41888c(0x10)).
  For a finished house that needs repair: wanted = 2.
- Up to `wanted − pending` candidates per pass (same search, radius 200), each given job **11
  (builder)**, or sent in directly if already a builder.

### 3.4 Homes

- For a dwelling (State bit 1) with **no residents** (0x41888c(7) == 0): the nearest own adult
  **woman without a home** within **100** cells (0x45ec96 mode 3) gets `set_home` (0x413214), which
  moves her husband and child with her. One family per empty dwelling per 30 s; a dwelling that
  already has one family is not filled further.

---

## 4. Population, construction and messages

### 4.1 Births and marriages (0x45fbf3, every 60 s) [V]

For every own creature that is an **adult woman with a home** (0x412079, 0x412099, 0x41245b):
- **Married** (0x4124b5): if the tribe's **population** (word 0 of its latest statistics sample,
  0x42bdad; the same number that decides elimination) is **below UnitLimit** (+0x7338, default 80,
  `AI_UnitLimit` 25..80 in missions), she is fertile (0x412adf) and her home's pantry holds **≥ 3**
  food units (0x419ae3(2,0)): roll `rand % 100`: 0..5 → order a girl, 6..40 → order a boy
  (0x415733, the player's "give birth" call), else nothing. So per minute ~6% girl, ~35% boy.
- **Unmarried:** `rand % 100 ≤ 15` → push task 26 Search_Partner on her (0x455894, the same push as the
  player's "Look for spouse"). No check that she is already searching.
- Women without a home are skipped by both rolls.

### 4.2 Food

There is **no food logic** beyond §3 and §4.1: no preference for food trades, no gatherer quota, no
pantry filling. Food comes from staffing every placed workplace with one worker, and from the stock
top-up (§8), which keeps every food producer's output and every store at ≥ 10 food.

### 4.3 Construction: rebuild only (0x45f943, every 15 s) [V]

- **Rebuild list** (up to 50 entries of type, x, y at +0x720c): filled on the first run with every house
  the player owns at that moment (0x45f872), plus any `AI_MainTask_BuildHouse` (never used).
- The AI **never chooses new buildings**. It only rebuilds the houses it started with.
- Per pass, if the list is non-empty and the population is non-zero, and the player has fewer than
  **3 construction sites** (house byte & 4): for each entry whose type has a BuildTime (so not the
  HQ):
  1. skip if an own house of that type stands within **12** cells of the remembered spot (0x436983);
  2. find up to 30 valid sites in rings of radius up to **30** around it (0x461228 → 0x436880);
  3. skip if any hostile soldier is within **20** of the first site (0x4612da);
  4. place a **construction site** there with 0x41828f(player, type, cell, finished = 0), the routine
     the player's build command uses (0x42cf2b). The flag 0 makes a site that needs builders
     (0x4184af → 0x41927d).
- Builders then come from §3.3.

### 4.4 Messages (0x45fd2d, every 15 s) [V call, I meaning]

The AI takes every message queued for its player (0x45cb82) and passes it to 0x43adcf, which
calls 0x45d325 unless the message's type is 4. [I] It acknowledges or discards them so the queue
does not fill; the AI does not act on their content.

---

## 5. Soldiers and fighting

### 5.1 Default defence (first run) [V 0x4600d1]

- Find the player's base cell with 0x435e46 (first with flag 1, else 0) [I: HQ or first house].
- If no `AI_SoldiersDefaultPosition` was given: set it to that cell, radius 15.
- If the mission gave **no AI tasks at all**: add two Defend tasks at that cell, radius 25
  priority 50, and radius 40 priority 100.

### 5.2 Field-soldier list [V 0x4602ba]

- Up to **200** entries of 48 bytes at +0x321c; the count is **+0x3218**. Every second: drop dead
  creatures, non-soldiers and reused ids; add every own soldier with **no workplace** (not garrisoned
  in a tower or barracks) that is not in a pending assignment.
- Each entry keeps a soldier class (1/2/3 from 0x402fdf/0x403003/0x402fb1) [U: not read further], its
  task (type, cell, radius, min, max), and its current order with the target serial.

### 5.3 Sharing soldiers between Attack and Defend tasks (0x45f333, 0x4604b6) [V]

- **Groups.** Active type-1/2 tasks are sorted by priority. Attack tasks on the same cell merge into
  one group: priorities, minimums and maximums add up; the radius is the largest. At most 50 groups.
- **a4 is the minimum** and **a5 the maximum** number of soldiers (0 = no maximum). This replaces the
  "a4 = target player" guess in combat/data.md §11 and combat/SPEC.md §3.10 [V: 0x4610b2 stores a4 at
  group +0x38, a5 at +0x3c; 0x460504..0x46052b compares].
- **Every 10 s:**
  1. share = priority / sum of priorities × 100. wanted = round(share% × soldiers), capped by the
     maximum. A group is eligible if wanted ≥ minimum.
  2. Shares are recomputed among eligible groups only.
  3. Groups in priority order take soldiers: candidates are the soldiers not yet taken this pass,
     sorted by distance to the task cell, **+10000 if the soldier is not already on this task** (so
     assignments are sticky). The group takes min(candidates, wanted) if that is ≥ its minimum.
  4. A soldier given a new task loses his current order.
  5. Soldiers left without a task get **Defend at the default position** (when one is set).
- Attack targets in missions: `AI_MainTask_Attack 1 205 30 40 2 3 10 100000` means "attack cell
  (205, 30), radius 40, at least 2 and at most 3 soldiers, priority 10, always".

### 5.4 Per-soldier loop (every 3 s) [V 0x4608b9]

As in combat/SPEC.md §3.10 (verified again): mode 0 attacks any hostile within 18; Defend attacks
hostiles within 18 or within the task radius, else walks back when more than 10 away; Attack hits a
hostile house at the task cell first, then creatures, else walks to the task cell when farther than
r/2 (a random spread of 3..14 steps within 8 cells, 0x461ed3). Orders are the player's (27 Goto, 43,
44). Before attacking player q, 0x45f640 sets **rel[AI][q] = 30** (the AI's own attitude becomes
hostile); it does not record "seen" (corrects combat/behaviour.md §8).

### 5.5 Hit reaction (0x45f780) [V]

When a soldier in the list is hit: find the nearest hostile **soldier** within 18 of him; clear the
orders of listed soldiers within 18 whose current target is 18 or more away (0x45ff1a); then, unless
the victim already has an order whose target is within 4, order him to attack that enemy.
- **Scope:** 0x45df57 checks only that an AI object exists, **not the active byte**, and objects exist
  for human slots too (§1.1). So this reaction also runs for human players' free soldiers [V gate
  absent; I in effect, not observed].

### 5.6 Alarm bell (0x45fb72 every 15 s, 0x45f750 on a hit) [V]

For each own finished State-128 house (towers, warehouse, HQ):
- alarm off and **≥ 3** hostile soldiers within **30** → alarm on (0x41a14e);
- alarm on and **no** hostile soldier within 30 → all clear (0x41a180);
- the house is hit → alarm on.
The player has the same bell (combat/ranged.md, alarm 0x41a10c).

### 5.7 Army building

The AI **does not train or equip soldiers**. Nothing in the module touches the barracks, kit goods or
the soldier jobs except: tower staffing sets wanted job 79 on a civilian (§3.2; what follows is [U]),
and `CreateCreatures` spawns finished soldiers (§8). [V negative: the module's external calls were
listed; none is a barracks or kit routine.]

---

## 6. Diplomacy

### 6.1 Starting relations

combat/data.md §10: human vs computer starts at 30 unless `SetDiplomacy` says otherwise. The AI
changes relations only through `ChangeDiplomacy` tasks, 0x45f640 before attacking, and tribute.

### 6.2 Help calls

No AI-to-AI help calls exist in the module. Allies cooperate only through mission conditions
(`OnPlayerDead`, `OnDiplomacyChange`, `OnExternal`).

### 6.3 Tribute [V 0x45fdb2, 0x45fec6]

Two price lists of up to 50 entries (5 goods each): level 1 (peace) and level 2 (friendship). The
current price is the entry at each list's index; paying advances the index, so prices escalate.
Enemy → friend costs the current level-1 plus level-2 entries. Payment sets the relation to 50/70
(0x436190). `ClearTributes` empties both lists.

---

## 7. Decision rules usable without cheating

All of these act through player commands or information a player has. Periods are the original's.

1. **Think once per second per player**, staggered by player number; run slow jobs on offsets
   (staffing 30 s, births 60 s, rebuild 15 s, army split 10 s, fight loop 3 s).
2. **Staff every workplace:** 1 worker (2 for stores and defensive buildings), job = the house's first
   allowed job, candidate = nearest idle adult man (no job house, not a soldier) within 200; if he
   lacks the job, issue Change Trade and wait until he has it, then send him in. One new worker per
   house per pass, at most 20 assignments pending. **Without the certificate cheat** a candidate must
   be able to learn the job: restrict choices to jobs the Change Trade list offers him (school /
   experience rules), and time out stuck assignments (the original never does).
3. **Builders:** 3 per construction site (minus those present), 2 per damaged house; job 11.
4. **Homes:** every empty dwelling gets the nearest homeless woman (her family follows) within 100,
   one per dwelling per 30 s.
5. **Families:** each minute, each homed unmarried woman: 16% chance to "Look for spouse". Each homed
   married fertile woman: if population < limit and pantry ≥ 3, 6% girl / 35% boy order.
6. **Rebuild** remembered houses: at most 3 sites at once, skip if the same type stands within 12,
   search rings to 30, avoid sites with enemy soldiers within 20 (use only visible soldiers).
7. **Army:** keep a default defence point (base, r 15) plus Defend rings (r 25 prio 50, r 40 prio
   100). Split field soldiers between tasks by priority with per-task min/max, nearest first, sticky
   assignments; unassigned soldiers defend the default point.
8. **Fight:** engage hostiles within 18; Defend returns home beyond 10; Attack hits buildings at the
   target first, approaches when farther than r/2, drops targets that leave the task radius.
9. **When hit:** retaliate against the nearest hostile soldier within 18; free nearby soldiers whose
   targets are far.
10. **Alarm:** ring when ≥ 3 enemy soldiers are within 30 of a defensive building or it is hit; clear
    when none remain (count only visible enemies).
11. **Script layer:** reuse the condition/task model (latched conditions; AND/OR/NOT/XOR; time,
    range, diplomacy, death, contact, soldier-count triggers) to drive mission AIs, minus the cheating
    tasks.

What the original lacks and a better AI would need: choosing what to build and where, training and
kitting soldiers at the barracks, managing food and goods (it relies on the top-up), and school use.

---

## 8. Cheats to avoid

| # | Cheat | Where | Effect |
|---|---|---|---|
| C1 | **Stock top-up** | 0x45fab9, every 30 s, all AI players | Every finished AI house: each listed good below 10 is raised to 10 (0x419961), above 40 cut to 40 (0x419990). For a **store** 0x41a31a lists **all 27 goods**; for other houses only their **output** rows. So AI stores always hold ≥ 10 of every good, and every producer has ≥ 10 of its product |
| C2 | **Free certificates** | 0x41102b → 0x45de4e | Every creature created for an active AI player (births, SetCreature, CreateCreatures) gets every certificate bit (+0x140) its tribe allows, jobs 0..48 except 45..47. AI settlers never need school or experience |
| C3 | **Spawning soldiers** | task type 5, 0x435b91 | Kitted soldiers from nothing, no goods, no UnitLimit check; the repeat form re-spawns whenever conditions change (c1_10_a) |
| C4 | **Soldier top-up** | 0x460ed2, every 60 s | Every soldier of the player, garrisoned ones included: +5000 food, +5000 rest, **+10 life**. Runs only while the field-soldier list is non-empty |
| C5 | **Seeing through fog** | 0x46147d, 0x461661, 0x4612da, 0x461ada, 0x461dee, 0x4361c8 | All searches walk the creature/house buckets with no visibility test (external-call list of the module has no fog routine). Conditions, target picks, rebuild safety and the alarm see the whole map; `OnNumberOfSoldiers` reads any player's army size |
| C6 | **Skipping the Change Trade filter** | 0x45e8d7 → 0x4128f2 | The AI sets any house's first job directly (builder 11, archer 79), without the list the player's UI filters by certificate. Harmless only together with C2 |
| C7 | **Stock cut when a house goes** | 0x45f658 | When an AI house is removed: store stocks trimmed to 20 stone/wood/food/clay, 10 pelt, 0 of the rest; other houses to 5 per good. [I] limits what a captured or destroyed AI house leaves |
| C8 | **Script-driven diplomacy and suicide** | task types 4, 6 | Relations set without the player's interface; SelfDestroy kills its own creatures |

Not cheats (they use the player's own entry points): births 0x415733, marriage 0x455894, homes
0x413214, construction sites 0x41828f(…, 0), workplace entry 0x415c1f, Change Trade 0x4128f2,
soldier orders 0x455175/0x455208/0x4552ae, alarm 0x41a14e/0x41a180. The AI has no needs top-up for
civilians and no creature or goods cheat beyond C1..C4.

---

## 9. Corrections to earlier notes

- **Birth gate** (needs/left_out_mechanics.md, needs/fork_a.md "food statistic below its limit"): it is
  **population below `AI_UnitLimit`** (+0x7338, default 80), 0x45fcac..0x45fcb5.
- **Marriage roll** reaches only women **who already have a home**.
- **[ai+0x3218]** (combat/damage.md §6.2, combat/data.md, combat/SPEC.md "flag, meaning unknown") is the
  **field-soldier list count**, not a flag.
- **OnConditions modes**: 1 AND, 2 OR, 3 NOT, 4 XOR (combat/data.md §13 Q12 guessed 1/2 and read 3/4 as
  counts).
- **Attack/Defend a4, a5**: minimum and maximum soldiers, not target player (combat/data.md §11,
  §13 Q11; combat/SPEC.md §3.10). The attacked player is whoever is hostile near the task cell.
- **0x45f640** sets the AI's attitude to 30; it is not "record the enemy as seen" (combat/behaviour.md §8).

---

## 10. Open questions with leads

1. **Who writes player kind 2 in single player.** The AI is active only for kind 2 (0x45d967). Lead:
   writers of `[0x4bcdf0 + p*0x33]` in the mission loader; probe: peek the kinds at mission start.
2. **Wanted job 79 on a civilian** (tower staffing): does he go to the barracks and take kit, or
   change job with no goods? Leads: callers of 0x4128f2 in the creature update, 0x45a6bf, 0x45a7b2,
   0x45a7db; barracks kit 0x415e03 (combat/ranged.md).
3. **Does a pending job change need a school** for a creature that already holds the certificate?
   Same leads; affects how much C2 matters.
4. **0x43adcf / 0x45d325**: is a drained message answered (for example accepting a homeless woman's
   home request) or just deleted?
5. **0x435e46**: which cell is the base (HQ, first house, first creature)?
6. **Hit reaction for humans** (§5.5): confirm in game that a human's idle soldier that is hit
   retaliates through 0x45f780 (probe: hit a human soldier with no orders, log its task stack).
7. **Soldier class** at list entry +8 (0x402fdf/0x403003/0x402fb1): read, but no use found.
8. **Repeat CreateCreatures timing**: the executor runs on any condition change of that AI, so the
   real spawn rate depends on how often conditions flip; measure in c1_10_a.
9. **BuildMilestone** (0x4601a0 → 0x42ec46): instant milestone or a site? Never used in missions.
