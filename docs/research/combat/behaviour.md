# Cultures (2000): targeting and fight behaviour

Research notes for recreating combat in traditions. Source: a static read of `Cultures.exe` (GOG build; image base 0x400000; sim code in `.text`), the game's CIF data and the GOG `Manual.pdf`.

- **Tags.** **[V]** means verified in code, at the addresses given. **[D]** means read from installed data. **[M p.N]** cites the manual. **[I]** marks an inference that the code does not settle.
- **Manual pages** are the footer numbers in the manual text dump (scratch analysis, not kept) (`===== PAGE N =====`). The manual's own table of contents uses older numbers (it says "16.2 Soldiers' Values ... 70", but in this PDF that table is on PAGE 54). `GAME_RULES.md` cites p.70-71 for the soldier values. That is the TOC numbering; in this PDF the values are on p.54.
- **Helper scripts** (scratch analysis, not kept): one printed a range of the disassembly with call annotations, the other listed every task-push site with its task code.

---

## 0. Units, clocks and randomness

| Item | Value | Evidence |
|---|---|---|
| Sim tick | 83 ms (0x53), so about 12.05 ticks/s | [V] 0x41b7b4: `timeGetTime - last >= 0x53` advances one tick, then `last += 0x53`. 0x41b7f2 shows game time as `ticks/12` s, then /60, /60. The caller is 0x41b174 (main loop). |
| Creature update | Every tick, for every creature | [V] 0x41b700..0x41b753 loops over all creature ids and calls 0x4118dd. |
| Brain/task interpreter | Runs only when the creature's animation or wait has finished | [V] 0x41196b..0x41197a: if `creature+1` (anim flags) != 0, it calls the animation tick 0x413d74 and returns early unless that tick finished. Then 0x4119b8 calls the brain, 0x45a4e4. |
| Animation timing | `ticks_per_frame = max(1, 12 / Speed)` (integer division) | [V] Parser 0x401c6c ('spd' key) stores `Speed` at anim+0x34 and `0x401000(Speed)` at anim+0x36. 0x401000 is `12/Speed`, raised to 1 if 0. Duration is `Frames * ticks_per_frame` (0x401014). Every combat animation has `Speed 12`, so 1 frame = 1 tick [D]. |
| Frame events | Fire when a new frame starts; ids 101..140 map to "action events" 0..21 | [V] 0x41418b..0x4142b8 uses index table 0x414317 and jump table 0x4142bf (full map in §6). |
| Timed wait | `wait(n)` (0x452dbb) makes the creature wait `12*n` ticks with its walk type's wait animation, then counts `n` more brain ticks | [V] 0x452dbb sets task mode 4 with countdown n and calls creature 0x414564(n, 0xffff). Request 6 → 0x411adb → 0x413f89(`n*12`, anim) stores creature+0x34 = 12n, which drops by 1 per tick (0x413ea4). The task-mode-4 countdown (0x45293e) then takes n more brain ticks. In effect a wait lasts n s + n ticks. |
| Distance metric | Hex distance on an offset-row grid (odd rows shifted) | [V] 0x423e23(x1,y1,x2,y2): `dx=|x2-x1|`, `dy=|y2-y1|`; `dx -= 1` in the half-row case (when dy is odd and the parity and sign of dx match the shift); `d = dy + max(0, dx - dy/2)`. Every radius below is in **cells** of this metric. |
| Ring scan | Rings of radius r: step r times NW (dir 4), then r steps in each of dirs 0..5 | [V] e.g. 0x4557c6..0x45583d. Directions: 0=E, 1=SE, 2=SW, 3=W, 4=NW, 5=NE (the same order as the `AnimationX` lists [D]). |
| Sim RNG | Park–Miller "minimal standard": `s = s*16807 mod (2^31-1)`. Its state lives in the object `[0x4bcb58]+0x14` | [V] 0x41be55 → 0x41b7ac → 0x48d600. The multiplier 16807 is built with lea/shl steps. The result is in [1, 2^31-2]. |
| Second RNG | Same generator, global object 0x4bdfa8, seed 0x5432ace0. `0x464246(n)` returns `rand % (n+1)`, an **inclusive** range [0,n] | [V] 0x46422c, 0x46423c, 0x464246 → 0x48d680 (`div (n+1)`). |

**Randomness in fight behaviour.** Damage has no random element. The combat paths draw from the sim RNG in only two places [V]:

- Soldier_Guard state 0 (0x45917e) checks `rand & 3 == 0`, a 25% chance to first move off an occupied or illegal cell.
- The wait-animation choice (0x408978) is `rand % count` over the walk type's `WaitAnimation` list.

---

## 1. Data the behaviour reads

### 1.1 Creature-type record (stride 0x1d4, table `[0x4bcf80]`)

The parser is at 0x4024a6..0x402c55 (key/tag table at 0x4ad100). This is the creature parser; the animation parser cited in §0 (0x401c6c) is a different function.

| Field | Offset | Parser | Accessor |
|---|---|---|---|
| `AttackDefense a d` | +0x1c2 byte = attack, +0x1c3 byte = defence | [V] 0x40288e | 0x412133 returns attack; **0 is read as 10** [V]. 0x412156 returns defence. |
| `AttackRange r o` | +0x1c4 byte = **attack radius**, +0x1c5 byte = **observation ("guard") radius** | [V] 0x402867 | 0x4120ff returns r; 0x412119 returns o. |
| `ExplorationRadius` | +0x1c0 word (humans; default 15 when 0, set at 0x402c27) | [V] 0x4028b5 | Not used in combat. |
| `AnimalFoodList` | +0x1c0 dword pointer, +0x1c4 word count | [V] 0x402695 | **This is a union with the attack fields.** For animals (MasterType&1), +0x1c0..+0x1c5 hold the food list. The pointer is freed at 0x402ca8. |
| `AnimalHuntable` | +0x1c6 byte | [V] 0x402689 | The hunt kill test, 0x454f27 via 0x402f83. |
| `MasterType` flags | +0x18e word | [V] 0x40295f | Bits: 1 = animal (0x41203b), 2 = human ("has ext", 0x41201b), 4 = male, 8 = female, 0x10 = child, 0x20 = baby (0x412099 tests adult as `!(MT&0x30)`), 0x80 = soldier. |
| `WalkOn` flags | +0x164 word | [V] 0x402adb | Bit 0x100 marks a soldier for task purposes (0x455147). Soldiers have `WalkOn 1 4 64 256 512` and civilians `1 4 64` [D]. |
| `MasterJob` | +0x16e word | [V] 0x402977 | 0x402fb1 is "is archer": soldier with MasterJob ∈ {40, 44, 79..81}. 0x402fdf is "is swordsman": 82..84. |

**Data [D]** (`creatures.cif` = `z_creature_descriptions.cif`, identical files). There are **14** `AttackDefense` and 14 `AttackRange` lines, and every one belongs to a `Group "humans"` soldier type. The "28 entries" in the brief counted both keys. **No animal carries attack data.**

| Type | Job | Attack/Def | AttackRange (attack, observation) | Wait anim fires event 140? |
|---|---|---|---|---|
| soldier_a/b/c (swordsman I-III) | 82-84 | 50/50, 60/55, 70/60 | 1, 12 | yes (wait_Infantry_1: frames 6, 14, 23; _2: 6, 14) |
| spearman_a/b/c | 85-87 | 20/30, 25/30, 30/30 | 2, 12 | yes (wait_Pikeman_1/2: 5, 10, 15, 20, 25) |
| archer_a/b/c | 79-81 | 15/20, 25/20, 35/20 | 8 / 12 / 18, 12 | yes (wait_Archer_SW: 6, 14, 23) |
| indian archer | 40 | 20/15 | 12, 12 | yes |
| indian spearman | 42 | 20/20 | 2, 12 | only wait_Pikeman_Indianer_2 (6, 14, 20, 25, 30); _1 has none |
| indian soldier | 41 | 60/30 | 1, 12 | yes |
| escimo spearman | 43 | 25/30 | 2, 12 | **no** (wait_pikeman_eskimo_1/2 have no events) |
| escimo archer | 44 | 1/20 | 8, 12 | **no** (walk type BaseCharacter_Walk uses the juggle waits) |

The manual's numbers match [M p.54 "Soldiers' Values"; p.49 defines "ATTACK RADIUS" as how far the soldier can be from his target to attack it, and "OBSERVATION RADIUS" as the distance from which he can spot and pursue enemies]. The barracks window shows them as text 313-316 ("Attack strength", "Defence ability", "Attack radius", "Guard range") [V 0x44ed2a..0x44eea7; D ongame_misc_eng.sal].

### 1.2 House-type record (stride 0x6b8, table `[0x4bcf84]`)

`ExplorationRadius` is stored at +0x1bc (default 25) [V: parser base esi = record+0xe0 at 0x40397a; 'expr' handler 0x403c7a writes esi+0xdc; default set at 0x4039a5]. For example `tower_house` has 20 [D]. **It is the enemy-search radius for archers garrisoned in a building and for civilians sheltering there** (§4.6, §4.7). The "defensible" flag is house-type+0x48 bit 0x80 [V 0x415d24].

### 1.3 Animal facts [D]

| Huntable (AnimalHuntable) | Not huntable |
|---|---|
| rabbit 180, snow_rabbit 179, fish 186-190, boar 194, brownbear 181, icebear 182, bison 196 | butterflies 191/192, moskitoes 195, muli 184, sheep 185, sheepnude 193 |

Every mission `SetCreature 255 ...` places an animal job (179-196). No human is ever owned by player 255 [D, all mission scripts].

---

## 2. Who is an enemy (diplomacy)

### 2.1 Table layout [V]

- The diplomacy manager is `[0x4bcb60]`, and per-player records sit at `[mgr + 4 + p*4]`, p = 0..5. 0x41c0b5 returns that pointer.
- **Attitude** of p toward q is `dword [rec_p + 0x194 + q*4]`, range 0..100, or -1 for "none". Stats counters follow at +0x1b4 (houses destroyed) and +0x1cc (people killed) [V 0x41c0dd, 0x41c0c0].
- **Validity:** a player q is valid when `q < 6` and the player-table type dword at `0x4bcdf0 + q*0x33` is nonzero [V 0x42a3d9]. Type 1 is a human slot (a name is copied to +4, 0x470a1d) and type 2 is a computer slot (0x46acc8) [I: labels].

### 2.2 Levels: 0x41c0fa(p, q) [V]

| Condition | Result |
|---|---|
| p == q | 3 (own) |
| invalid record/q, or value == -1 | -1 (none) |
| v ≥ 70 (0x46) | 2 = friendly |
| 31 ≤ v ≤ 69 | 1 = neutral |
| v ≤ 30 (0x1e) | 0 = **hostile** |

- The canonical values per level are hostile 30, neutral 50 and friendly 70 [V 0x41c251, used by the diplomacy GUI 0x45efdf].
- `isHostile(a,b)` is 0x41c270: false if a == b, otherwise `level(a→b) == 0` [V]. Every combat check uses `isHostile(attacker_player, target_player)`, **the attacker's own attitude** [V: 0x4593af, 0x4594a7, 0x45570f, 0x415c03, 0x45b192 and others].
- `isFriendly` is 0x41c29e: true if a == b or `level(b→a) == 2`.

### 2.3 Initial values [V 0x41be95..0x41bf02]

| Pair | Starting attitude |
|---|---|
| self | 100 |
| other valid player | 50 |
| invalid player | -1 |
| human slot (type 1) ↔ computer slot (type 2), both directions | 30 (**hostile**) |

Mission scripts then override with `SetDiplomacy p q v`, which writes `att[p][q] = v` raw through 0x41c14e [V 0x42884c..0x428898; D e.g. "SetDiplomacy 0 1 70"]. [I: the init at 0x41be80 is assumed to run before the script's StartUp commands.]

### 2.4 Neutral critters (player 255) [V]

- `isHostile(x, 255)` is false, because 0x42a3d9(255) fails, so the level is -1.
- The spatial enemy search 0x436ba5 only builds lists for players 0..5 (0x436bba..0x436be4).
- Every target filter also demands a human: the "has ext" bit, MasterType&2 (0x4556e2, 0x415bd4, 0x459471).

Animals are therefore **never targets of soldiers** and never attackers (§7).

### 2.5 "Whoever is struck turns hostile to the striker" [V]

The change is applied **on every hit, before the damage is checked** (so a hit for 0 damage counts too). It is player-wide:

- **Creature hit:** `life.damage` 0x45bd1c calls `diplo.adjust(victim_player, attacker_player, -100)` (0x45bd2e..0x45bd40). 0x41c1f9 clamps `att+delta` to 0..100, so any value becomes 0 = hostile.
- **Building hit:** 0x41a723 calls `diplo.adjust(owner, attacker_player, -100)` (0x41a72d..0x41a73b).
- **Signpost ("milestone") struck:** 0x45b238 and 0x431b78 call `adjust(attacker_player, owner, -100)`. The arguments are **reversed**, so the *attacker's* attitude is lowered, not the owner's. It is already hostile there, so this is a no-op. In effect, destroying someone's signpost does not change the owner's view [V; reads like a bug].
- **Side effects of a level change** (0x41c14e): it notifies the AI manager `[0x4bd874]` through 0x45de1f(p, q, old, new), which feeds `AI_SetCondition_OnDiplomacyChange`. If `rec_q.byte[0x1ac+p]` is set, it posts message 0x1a to q (3000 ms).

This matches [M p.34]: "If someone is attacked, their attitude towards the attacker immediately changes to hostile". Also [M p.33-35].

---

## 3. Data structures used by behaviour

### 3.1 Creature object (table `[[0x4bcb38]+0x1c]`)

| Offset | Meaning |
|---|---|
| +0 | alive flag (0 = dead) |
| +3 | player |
| +4 | type index |
| +0xa | id |
| +0x38 | serial, to detect id reuse (set from tick counter 0x41b7a2 at spawn, 0x41154c) |
| +0x40 | "hit" timer: 12 on a hit (0x4130ea), minus 1 per tick (0x41195d) |
| +0x4c / +0x50 | walk "intent" flags + param (0x412cac), checked at every walk step by 0x412d41 (§4.9) |
| +2 / +0x24 | current / requested movement mode (§3.3) |

The ext object is 0x412170. The brain (life object) is ext+0x170 (0x412f1f) and the task object is ext+0x174 (0x412f2a).

### 3.2 Brain and task object [V]

**Brain = ext+0x170:**

| Offset | Meaning |
|---|---|
| +0x118 | creature id |
| +0x12a byte | **life 0..200**; `0x45a2ad(delta)` clamps and returns true at 0 |
| +0x126 / +0x128 | words 0..10000 (two needs) |
| +0x130.. | bytes 0..250 (needs) |
| +0x11c / +0x120 | pending order (code, param); 0x35 = none (0x45a637) |
| +0x151 / +0x152 | animation selector |

**Task object = brain+4:**

| Offset | Meaning |
|---|---|
| +0 | creature id |
| +0x1c + i*0x1c, i = 0..7 | task stack slots |
| +0xfc | last popped code |
| +0x100 | movement mode 1..4 |
| +0x104 | flag |
| +0x106 / +0x108 | walk target / countdown |
| +0x10a / +0x10c | animation target cell |
| +0x110 | attack target id/serial |

**Slot layout (7 dwords):**

| Offset | Meaning |
|---|---|
| +0 | task code |
| +4 | code of a child that failed |
| +8 | **state** |
| +0xc | saved state |
| +0x12 / +0x14 | position, sentinel 0x8ad0 = none (0x452a28) |
| +0x18 | param (target id, house id, serial) |

**Stack operations:**

| Address | Operation |
|---|---|
| 0x4529cb | push into the first empty slot |
| 0x452a00 | push(code) |
| 0x452a49 | push(code, x, y) |
| 0x452aba | push(code, param) |
| 0x452e94 | setBase(code): only when the stack is empty |
| 0x452f2c / 0x452f54 | setBase with param |
| 0x452bf9 | clear |
| 0x452b78 | stack contains code? |
| 0x452bcb | top slot |
| 0x452b1a | **pop with success**: the parent's state += 1 |
| 0x452b3c | **pop with failure**: parent state = 0xff, parent+4 = code, parent+0xc = old state |

The interpreter is 0x456883: it takes the top non-empty slot and jumps through table 0x459f68 (index = code-1). It is called from 0x4528b2, which first finishes the movement mode (0x452908). A finished mode raises the top slot's state by 1 (0x452974); a failed walk sets it to 0xff (0x452994). Shared exits:

| Address | Effect |
|---|---|
| 0x459dee | state += 1 now |
| 0x459db1 | state = 1 |
| 0x4598fd | state = 2 |
| 0x459e94 | pop success |
| 0x459f46 | return; if state == 0xff → pop failure (0x459f5c) |

Task names come from the debug table at 0x4b4000 (0x65-byte records, printed by 0x452f7e as `"[%d]Task:'%s' State:%d"`):

| Code | Name | Handler | Code | Name | Handler |
|---|---|---|---|---|---|
| 1 | Waiting | 0x4568e4 | 43 | Soldier_Attack_Creature | 0x45934e |
| 11 | Work_GoHunting | 0x4586b4 (sub-table 0x45a038) | 44 | Soldier_Attack_House | 0x459592 |
| 13 | Soldier_Guard | 0x4590f2 | 45 | Soldier_Attack_Milestone | 0x4594c5 |
| 14 | Civil_defense | 0x459852 | 47 | Guard_House | 0x45925e |
| 15 | Follow | 0x459733 | 49 | Civilian_Flight | 0x459e86 |
| 27 | Goto_Position | 0x458d4c | 51 | Stay_in_barracks | 0x459ef1 |
| 28 | Heading_Position | 0x458db3 | 52 | Goto position aggressive | 0x458d6c (**unused**, §4.10) |

### 3.3 Movement and animation primitives [V]

**Task-object movement modes:**

| Mode | Started by | What it does | Finished when |
|---|---|---|---|
| 1 | 0x452d4f(x,y) / 0x452da6(&pos) | walk (creature request 1, 0x414580); clears the walk intent (0x412cbf) | arrival (0x4530a8) |
| 2 | 0x452df3(target_id) | follow a creature (request 2 → 0x4145a3) | creature mode 2 succeeds (adjacent: `hexdist < 2`, 0x411c69) or fails |
| 3 | 0x452c10(anim_id, &pos) | play an animation at a target cell (`anim 0xffff` = wait 6 → 72 ticks with a wait animation) | the creature becomes ready |
| 4 | 0x452dbb(n) | timed wait | after the countdown |

- **Follow fails** when the target is dead, its serial changed, or it stands in a different land region (`0x41c911(pos)` differs; 0x411b46..0x411b62). It also fails when pathing fails.
- **Facing:** 0x45321e(&mypos) turns the creature toward the slot's target cell. It uses creature request 7 (0x414615) with `dir = 0x423d6c(x1,y1,x2,y2,60)`:
  - Doubled coordinates: `X = 2x + (y&1)`, `Y = 2y`.
  - `angle = 90 + atan2(ΔY, ΔX)` in degrees (truncated). When `ΔY == 0` it is 90 for ΔX ≥ 0 and 270 otherwise.
  - `dir = ((angle - 60 + 360) mod 360) / 60`, giving 0 = E ... 5 = NE.

---

## 4. The behaviour state machines

### 4.0 How an idle soldier gets its base task [V 0x45a4e4..0x45ae74]

The brain tick picks a base task in one of two ways:

1. **A task popped and left the stack empty during this tick.** The task tick 0x4528b2 returns 0 only when the interpreter returned 0 and slot 0 is empty (0x4528fe). The brain then switches on the last popped code (taskobj+0xfc = brain+0x100, 0x45a52e):

   | Last popped code | Base task |
   |---|---|
   | 5, 13, 20 | Waiting (1) |
   | 3 (Work) | Search_Free_Position (34) if inside a house, else as below |
   | 21 (Eat) | Waiting, plus a message when need +0x126 < 1000 (0x3e8) |
   | 24 (Sleep) | Waiting |
   | 29, 36 | special cases (not combat) |
   | anything else | **soldier (MT&0x80) → Waiting (1)** (0x45a5b9..0x45a5cb → 0x45a62d); a non-soldier gets 0x45b941(2) |

   **So after every combat task (13, 43, 44, 45, 49) and after Waiting itself, a soldier gets Waiting.**

2. **The stack is already empty when the tick starts** (`[brain+0x20] == 0`, 0x45a505 → 0x45a637). This covers a newly created creature, and any external clear that pushes nothing; the Stop command 0x455428 clears the stack and only starts a bare walk to its own cell (0x45545c..0x455489). With no pending order, the needs-driven selection runs (0x45a662..). For a soldier-like creature (WalkOn&0x100, 0x455147) it reaches 0x45abd1..0x45ac3c:

   | Condition | Base task |
   |---|---|
   | MT&0x80 clear | Waiting (1) (0x45abfc → 0x45ae6f) |
   | soldier, no house assigned (ext+6 == 0xffff, 0x4121ce) | **Soldier_Guard (13)** (0x45ac3a) |
   | soldier with a house, 0x419e3d(house) true | Goto_Workhouse (33) (0x45acca) |
   | soldier with a house, otherwise | Guard_House (47) (0x45ac33) |

The only two places that create Soldier_Guard are this selector (0x45ac3a) and frame action 21 (0x45b64f) [V: every `push 0xd` in the disassembly was checked; the others are memsets, landscape-type ids or message ids].

### 4.1 Idle soldier: base task `Waiting` (1) [V]

The steady idle state is `Waiting` (§4.0, case 1). It is set after any task, combat ones included, and it loops onto itself. **Soldiers do not return to an earlier post.**

| State | Action |
|---|---|
| 0 | Soldier (WalkOn&0x100) → state 1 (0x45693a). A non-soldier pushes ResetToCitizen (2). |
| 1 | If not inside a house (`creature&0x40`) and the cell is not a free standing cell (0x4563d3), walk to the nearest free cell (0x455067 → 0x452d4f). Otherwise state 2. Idle soldiers therefore spread out instead of stacking. |
| 2 | `0x452c10(0xffff, mypos)`: a random wait animation of the walk type for 72 ticks (0x452c64 → 0x414564(6, 0xffff) → 12*6). The brain is frozen meanwhile. |
| 3 | Pop with success. The base task restarts, so the loop is Waiting → Waiting. |

**Auto-engagement while idle comes from the wait animation itself** [V, D]:

- Soldier wait animations carry frame event 140, which maps to action 21 (0x41428c → 0x45ae9e(21)). The action handler requires task mode 3, which Waiting's state 2 has set.
- Action 21 (0x45b614..0x45b64f): if not inside a house, search for an enemy **within AttackRange** (`0x4555ab(&pos, type.AttackRange)`, §5.1). If one is found: stop (0x414756); if the stack has no Soldier_Guard, clear it and push **Soldier_Guard (13)**.
- The check frequency follows the event frames. wait_Infantry_1 fires at frames 6, 14 and 23 of 28, at 1 tick per frame, so the gaps are 8, 9 and 11 ticks (the wrap from frame 23 to frame 6 is 28-23+6 = 11). wait_Infantry_2 (20 frames, events 6 and 14) gives gaps of 8 and 12. Roughly one check every 8-12 ticks (0.7-1.0 s) while idle, with extra jitter when a new Waiting cycle picks a different wait animation and restarts it at frame 0.
- Eskimo spearman, eskimo archer and indian spearman (wait _1) never fire event 140, so they never auto-engage this way [D].
- Animation frames carry on across waits; 0x414b2a does not restart an animation that is already playing.

**In the steady idle loop the auto-engage radius is AttackRange.** That is 1 cell for swordsmen, 2 for spearmen and 8/12/18 for archers, not the observation radius 12. [V: 0x45b61b..0x45b627 passes the result of 0x4120ff straight to 0x4555ab. The only callers of 0x4555ab are 0x412e00, 0x45913d, 0x4591e3, 0x459226, 0x459329, 0x4598cd, 0x459ec5 and 0x45b627. The only caller of 0x412119 (observation radius) is 0x45921a, and nothing reads type+0x1c5 directly: a grep of the disassembly finds only the parser store 0x402883 and the accessor 0x412129.]

**Where the observation radius ("Guard range") applies.** It is used only in Soldier_Guard state 0, when no enemy is within AttackRange (§4.2). Soldier_Guard state 0 is reached in two ways:

- **(a)** As the base task when the brain finds a soldier's stack empty at the start of a tick (§4.0, case 2). This happens to a new soldier, and after a clear that pushes no task. A soldier in stance 1 then walks toward any enemy within 12.
- **(b)** From action 21. That fires only when an enemy is already within AttackRange, so the observation branch runs only if that enemy has left AttackRange before the next interpreter tick.

Once a soldier has been through any task, it idles in Waiting and never reads the observation radius again until something clears its stack. **This conflicts with [M p.49]**, which says the soldier can "spot and pursue" enemies within the observation radius. The search found no other entry point. Confidence is therefore medium, and the in-game test in §10 Q1 should settle it.

[I] For (a) after Stop: the bare walk started by 0x455428 may still be running when Soldier_Guard is set. When that walk finishes, the task tick raises the top slot's state by 1 (0x452974), so Soldier_Guard could start at state 1 and skip the chase. Whether this happens depends on the creature's ready flag during the walk (0x414731), which was not resolved.

Other routes into a fight are the call for help (§4.4) and a player or AI order (§4.3, §8). The manual says "soldiers automatically attack enemies who come anywhere near them" [M p.31]; in the idle loop, "near" means within the attack radius.

### 4.2 `Soldier_Guard` (13): one engagement, then done [V 0x4590f2..0x459259]

| State | Action |
|---|---|
| 0 | Default state = 0xff. With probability 1/4 (`rand&3 == 0`), if the soldier stands on a non-free cell, walk to the nearest free cell (0x455067, 0x452d4f), set state 2, and finish with success on arrival. Otherwise: **(a)** enemy within AttackRange (0x4555ab) → slot pos = enemy cell, face it (0x45321e), state 2. **(b)** If none, and the soldier is in **stance 1** (`ext+0x24 == 1`, 0x459207): enemy within **ObservationRadius** (0x412119 → 0x4555ab) and a free cell near it (0x455067) → state 0, walk there (0x452da6) with walk intent 4, "stop as soon as any enemy is within AttackRange" (0x458daa → 0x412cac(4, 0)). **(c)** Otherwise state stays 0xff and the task pops with failure. |
| 1 | (After the chase walk.) Enemy within AttackRange → face it, state 2. Otherwise 0xff → pop failure. |
| 2 | `anim 2000` (the soldier's attack `AnimationX` set) at the stored cell: 0x45911a → 0x459504 → 0x458d41 → 0x452c10(0x7d0). |
| 3 | Pop success. One strike only; Waiting resumes, and event 140 decides whether to strike again. |
| 0xff | A child failed → state 0. |

**Stance:** `ext+0x24`, set to 1 at ext creation (0x416500). Player commands 20 and 21 set it to 1 and 2 (0x42d562 and 0x42d572, from the command switch at 0x42ceb2, table 0x42d8b6). The UI strings are text 289 "Aggressive mode" and 290 "Defensive mode" [D]. [I] Command 20 is "Aggressive" (1) and 21 is "Defensive" (2), judging by the string order and the code: only stance 1 uses the guard (observation) radius. **The default is 1**, so soldiers chase within 12 by default, but only while Soldier_Guard state 0 runs with no enemy inside AttackRange (§4.0, §4.1). In stance 2 the observation branch is skipped and Soldier_Guard pops with failure.

### 4.3 `Soldier_Attack_Creature` (43): chase and fight one target [V 0x45934e..0x4594c0]

**Entry:** 0x455208(target_id). It does nothing unless the soldier is a soldier (WalkOn&0x100) and not asleep (no task 24 Sleep). It runs 0x412909, then 0x455559: clear the stack, movement mode 0, stop, leave any building. Then it pushes 43 with param = target id. Callers:

- player command 14, right-click on a creature (0x42d4fd);
- the call for help (0x416117);
- the computer player (0x460e33).

| State | Action |
|---|---|
| 0 | Default 0xff. The target must be alive, human ("has ext"), **adult** and `isHostile(me, target)`. Save the serial (`taskobj+0x110 = target+0x38`), then state 1. |
| 1 | Default 0xff. The target must be alive with the same serial. **In range:** `0x455799(&cell, AttackRange, id)` scans rings 1..AttackRange around me for the target's id. If found, slot pos = that cell, face it (0x459050 → 0x45321e), state 2. **Not in range:** follow it (0x452df3, mode 2) with walk intent 2 = `stop when the target is within AttackRange` (0x412cac(2, id)), state 0. The follow ends at adjacency, at the intent stop, or on failure. |
| 2 | Play anim 2000 at the stored cell (as Soldier_Guard state 2). When it ends, state 3. |
| 3 | Default 0xff. The target must be alive, have the same serial and still be hostile. Then state 1 (0x459db1) and the swing repeats. |
| 0xff | Pop with failure. |

- **Giving up a chase:** only these exits [V]:
  1. the target dies or is removed (`[target] == 0`);
  2. the serial changes;
  3. the target stops being hostile (the attacker's view changed);
  4. the target is not adult or not human (checked at state 0);
  5. the follow movement fails (no path, or the target is in another land region);
  6. a new order replaces the stack.

  **There is no distance or time limit** in this task. [M p.45: "they will pursue him if necessary and fight until either he is out of range or the battle comes to a decisive conclusion"; "out of range" probably means unreachable.] For computer-player soldiers, the AI layer drops targets that leave its task radius (§8).
- **When the target dies:** the next state 0/1/3 check fails, the task pops, the stack is empty, and **Waiting** starts at the current position (§4.0, case 1). If an enemy is within AttackRange, event 140 starts Soldier_Guard. An enemy further away than AttackRange is ignored, unless the observation branch of §4.2 is reached as described in §4.1.
- **Swing cadence** [I, from the transitions above]: animation length (infantry 11, pikeman 9, archer 26 ticks; native and eskimo variants in §6) plus about 2 interpreter ticks (state 3→1 in the same tick, 1→2 the next tick, 2 starts the animation) plus the turn time (request 7, `TurnSpeed 64`; not resolved). So roughly 13 ticks (1.1 s) per swordsman swing in a sustained attack.

### 4.4 Call for help ("hurry into the fray") [V 0x415fe9]

- **Trigger:** every resolved hit on a hostile creature calls `0x415fe9(center, victim_player, attacker_id)` **before** applying damage. For melee the centre is the **attacker's** cell (0x45b2c5..0x45b2da); for arrows it is the **struck cell** (0x431b3e..0x431b49).
- **Scan:** hex rings of radius **7..29** around the centre. It steps 6 times NW, then rings start at 7 (0x416000..0x416018) with the ring counter < 0x1e (0x416142). Radii 0..6 are **not** scanned.
- **Who is called:** each creature of the **victim's player** that is human and a soldier (MT&0x80), whose stack contains **Soldier_Guard (13) or Waiting (1)** (so idle or guarding, not walking or already attacking), and which is not dying (0x4130f1: creature mode 1-3 or 7).
- **Effect:** `0x455208(attacker_id)`, so those soldiers start Soldier_Attack_Creature on the attacker, with the unlimited chase of §4.3.
- [M p.31: "if there is fighting nearby, they hurry into the fray"]. Nearby soldiers (≤ 6) and the victim himself only react through their own event-140 check, which uses AttackRange.
- **The ring 7 start was re-checked** [V]. 0x416000..0x41600d steps the centre 6 times NW (0x424031(4, 6)), and both ring counters start at 7 (0x416018..0x41601e). Each ring then steps 1 more NW (0x416021) and walks `r` steps in each of the 6 directions (0x416038..0x416136), until `r < 0x1e` fails (0x416142). The alarm-bell scan 0x417b51 starts its counter at 1 instead. The gap looks deliberate in code, but its purpose is unknown (§10).

### 4.5 What the victim does: `life.damage` 0x45bd1c [V]

In order:

1. The hostility change (§2.5).
2. If dmg == 0, stop.
3. If the victim's cell is on screen, blood particles 0x431f55 and sound 0x4406e8.
4. Hit timer = 12 ticks.
5. If the victim belongs to the local player, call 0x4353a2 [I: the "under attack" alert].
6. Statistics 0x45df57.
7. If the victim is male (MT&4) and dmg > 6, play sound "ManHit".
8. `life -= dmg`, clamped to 0..200.
9. **If dead:** if local, message 0x19 at the victim's position (3000 ms); if `victim_player < 6`, add 1 to `killed[victim_player][attacker_player]`; then `0x411203(id, 1)` removes the creature at once.
10. **If alive:**
    - **Not a soldier** (WalkOn&0x100 clear): the victim flees (0x413106). If its stack does not already hold Civilian_Flight (49), the stack is cleared, it stops, and `setBase(49)`. Then `0x416152(victim_pos, victim_player)` puts **every same-player non-soldier within hex rings 1..3** (ring counter < 4, 0x41624d) into flight the same way.
    - **A soldier** is woken only if asleep: task 24 present → clear (0x455973) and stop. **Soldiers never retreat or flee, whatever their life** (no other branch; also [M p.31]).

### 4.6 `Civilian_Flight` (49) [V 0x459e86..0x459eef, 0x455d2d]

| State | Action |
|---|---|
| 0 | Default 0xff; set the default animation (0x45a39a). Find the nearest enemy within **20** cells (0x4555ab(&pos, 0x14)): hostile soldiers first, otherwise any hostile adult. If found, compute a flee cell with 0x455d2d: `d = direction(enemy → me)`. For each of the 6 directions, count walkable steps up to **10** (same region 0x41c911, not blocked 0x41cc68). Take the first direction among d, d+1, ..., d+5 (mod 6) with at least one step, and walk that many steps. State 0, walk. If no enemy or no exit, state 0xff (ends). |
| 1 | Pop success. Normal life resumes. A new hit starts a new flight leg. |

### 4.7 Civilians sheltering in a building: `Civil_defense` (14) [V 0x459852..0x45995d]

- **Alarm bell:** 0x417a42(house, on), called from 0x41a142, 0x41a174 and 0x41a1ad. It scans the house's entrance cell and hex rings **1..29** (ring counter < 0x1e, 0x417c77) in the same land region. Every same-player human non-soldier gets `0x455854(house)` (setBase 14) unless already in 14. When the bell is turned off, the occupants' stacks are cleared (0x455559).
- A civilian sent to a defensible house while its alarm flag (`house&0x20`) is set also gets 14 (0x415dd6..0x415df4). [M p.27, 32, 47: alarm bells send villagers into storehouses and towers; everyone inside shoots.]

| State | Action |
|---|---|
| 0 | Prepare. |
| 1 | Walk into the house entrance (0x418a7a) with the "enter" flag `+0x104 = 1`. |
| 2 | If the house has occupants (`house+0x74 > 0`) and an enemy is within the house type's **ExplorationRadius** (0x4555ab), spawn an arrow, projectile kind 2, from this civilian at that cell (0x431646). 0x41a84d runs on the house. Then `wait(4)` (48 ticks + 4) and state 2. |
| 3 | State 2. Leave (pop) if need +0x126 < 50. |

Civilian arrows use the civilian's own Attack, which is 0 and so read as 10 (0x412133).

### 4.8 Archers garrisoned in a building: `Guard_House` (47) and `Stay_in_barracks` (51) [V]

- **Garrisoning:** a soldier can be assigned to a building only if it is defensible (`house-type+0x48 & 0x80`), the soldier **is an archer** (0x402fb1) and there is room (0x419c75) (0x415d1d..0x415d56 → 0x41334c). [M p.45: archers can be placed in towers and storehouses.]

**Guard_House:**

| State | Action |
|---|---|
| 0 | Go into the workplace (push Goto_Workhouse 33). |
| 1 | If an enemy is within the house's ExplorationRadius, slot pos = that cell and play anim 2000 (the bow shot, event 135 → arrow from the archer's position). Otherwise `wait(4)`. |
| 2 | If either need word (+0x126 or +0x128) is below 2500, leave (pop; a message 0x12 for one of them). Otherwise state 1. |

**Stay_in_barracks (51):** set by assignment to the barracks (0x415cf4). State 0 enters the house; afterwards it shares only Guard_House's needs check (0x459ef6 → 0x45926c), and **never searches for enemies**. Barracks occupants do not fight. [M: the barracks cannot defend itself.]

### 4.9 Walk intents: in-step checks, `0x412d41` [V]

The walk step loop (0x411cc9, 0x411dc6) calls 0x412d41 on every step while `creature+0x4c != 0`:

| Flag | Set by | Check at each step |
|---|---|---|
| 2 | Soldier_Attack_Creature (param = target id) | target within AttackRange (0x455799) → stop now (0x452cf9 + 0x414756) |
| 4 | Soldier_Guard chase and task 52 | the walker is a soldier and *any* enemy is within AttackRange (0x4555ab) → stop |
| 0x10 | Soldier_Attack_House/_Milestone, archers only (param = target cell) | `hexdist(me, cell) < AttackRange` (strictly less) → stop |
| 8 | Eat (task 21) and Sleep's walk to a free cell (task 24, not for WalkOn 0x100 types) | greeting walk: a settler of his own player standing 1-3 cells ahead switches the walk to slot 1003 (`BaseCharacter_Walk_greet`, civilians only); never stops or reroutes him. Not avoidance (corrected, stacking.md 1) |

### 4.10 Player orders to soldiers [V command switch 0x42ceb2]

| Cmd | Effect |
|---|---|
| 13 | Go to: 0x455175(x, y, aggressive=**0**) → clear, stop, push **Goto_Position (27)**. Walking soldiers do not react to enemies (no walk intent). |
| 14 | Attack creature: 0x455208. |
| 15 | Attack house: 0x4552ae → Soldier_Attack_House (44). |
| 16 | Attack signpost: 0x4552f9 → Soldier_Attack_Milestone (45). |
| 17 | "Stop!": 0x455428 → clear and walk to own cell. |
| 18 | "Eat!": Find_Food_near_Position (31). |
| 19 | "Sleep!". |
| 20 / 21 | Stance 1 / 2. |

- All of these are refused while the soldier sleeps.
- Task 52 "Goto position aggressive" is reachable only through 0x455175 with aggressive ≠ 0, and both callers pass 0 (0x42d46a and 0x460d9c). **It is dead in this build.**
- [M p.45: "Your soldiers can only attack someone towards whom your attitude is hostile". The code enforces this at state 0 of tasks 43, 44 and 45.]

### 4.11 `Soldier_Attack_House` (44) [V 0x459592..0x45972e] and `_Milestone` (45) [V 0x4594c5..0x45958d]

**Task 44** (param = house id; serial kept in slot+0x18):

| State | Action |
|---|---|
| 0 | The house must be valid and `isHostile(me, owner)`. Approach cell from 0x418a7a then 0x45344b(&pos, 1); walk there. Archers get intent 0x10 with the house cell. |
| 1 | Face. |
| 2 | Swing anim 2000 at the house cell (repeats: state=1, animation end → 2). |

Each hit does **Attack/10** to the building (§5.2). A destroyed building (0x41a723 returns 0) is ruined by 0x41833a.

**Task 45** (param = cell):

| State | Action |
|---|---|
| 0 | Needs a landscape object of type 90 (0x5a) at the cell (0x45621f → 0x41e85d) [I: type 90 = the scout-built signpost; "Work_Build_Milestone" is a scout task]. Walk there. |
| 1 | Face. |
| 2 | Object still present → swing; gone → pop success. |

Any hit on the signpost cell removes it (0x41e25a) when the attacker is hostile to its owner. The owner is bits 10..14 of the landscape word, 0x41eab1.

---

## 5. Target search and hit resolution

### 5.1 Finding an enemy: `0x4555ab(&outCell, R)` [V]

| R | Method |
|---|---|
| R > 2 | 0x436ba5(my_player, my_cell, R, &out, soldiersOnly=1), then again with soldiersOnly=0 if nothing was found. It lists the players p in 0..5 with `isHostile(me, p)` and walks the spatial buckets (`[0x4bcb6c]`, per-player lists). It returns the **nearest** creature by hex distance, strictly `< R+1`, that is adult and, in the first pass, a soldier. |
| R ≤ 2 | Ring scan r = 1..R. Accept a creature that is not me, human, adult, of a different player, and `isHostile(me, it)`. Return at once if it is a soldier (MT&0x80); otherwise remember the first civilian found. |

The result is the target's **cell**, not its id. Priority: **hostile soldiers first, then the nearest hostile adult civilian (women included). Children, babies, animals and non-hostile players are never chosen.** `0x455799(&cell, R, id)` is the "is this id within R" test (rings 1..R; distance 0 not tested).

### 5.2 Resolving a strike [V]

The strike lands on the **cell captured when the attack animation started** (task-object +0x10a, 0x452ccc). It is **not bound to the target's id**, and the attacker's distance to the cell is not rechecked.

**Melee, action events 15/17** (frame events 134 swordsman, 136 spearman), 0x45b101..0x45b263. For i = 0..6, the cell is the target cell itself (i=0; table 0x4b582c holds `100` = no step), then target + dir 0..5. On each cell, in order:

1. A building (0x41e78d/0x41e7c0) whose owner I am hostile to → `house.damage(Attack/10)`. Stop.
2. A creature (0x415b8c: the first creature on the cell that is human, adult and owned by a player I am hostile to; not an animal, 0x41203b) → call for help (§4.4), then the damage, then `life.damage` (§4.5). Stop.
   - The damage code is at 0x45b2e2..0x45b317: `d = Attack * (100 - Defence) / 100` (signed integer division, truncated), then `d = (d & 0xffff) * 100 / 100`.
   - Both 100s in the second step are immediates (0x64), so it is a no-op scale factor; it may be left over from a percentage modifier. The arrow path 0x431b57..0x431b65 applies the same `*100/100` to its stored damage.
   - Examples: swordsman III (70) against spearman I (Defence 30) does 70*70/100 = **49**; archer I (15) against swordsman III (Defence 60) does 15*40/100 = **6**; a civilian (Attack 0 → 10) against Defence 20 does **8**. From life 200 (the clamp maximum in 0x45a2ad) these take 5, 34 and 25 hits. [I] That a fresh soldier starts at 200 was not checked here; it belongs to the life/needs dimension.
3. A signpost owned by a hostile player → remove it. Continue to the next cell.

**Arrow, action event 16** (frame event 135), 0x45b32d → projectile kind 2 (0x431646):

- Flight steps = `2*d/3 + 1`, minimum 3, one step per tick (0x43180b..0x431818). d is the hex distance from the shooter to the cell. A hunting projectile (kind 0) takes `2*d + 3`.
- **On landing, the shooter must still be alive with the same serial; otherwise the arrow does nothing** (0x4318d3..0x431903).
- 0x43192e then scans the same 7 cells. Buildings and signposts are checked **only on the centre cell**; creatures on all 7. The damage formula is the same, using the shooter's Attack at the moment of landing.
- If no projectile slot is free (0x43158b returns null), the strike resolves at once.

**Multiple attackers on one target:** nothing reserves a target or caps attackers [V: none of 0x455208, 0x4555ab or 0x436ba5 checks for one]. Each soldier chooses on its own, usually the same nearest hostile soldier. Hits stack. Because strikes land on a cell plus its neighbours, a swing aimed at a target that has moved may strike another hostile on the adjacent cells, or nobody.

---

## 6. Combat animation timeline [D z_animation_descriptions.cif; V event map 0x414317/0x4142bf]

Frame event → action map: 101 = sound; 120→0*, 121→2*, 122→1, 123→3*, 124→4*, 125→5*, 126→**7** (hunting spear throw), 127→**6** (hunting thrust kill), 128→9*, 129→10, 130→11, 131→12, 132→13*, 134→**15** (melee hit), 135→**16** (shoot arrow), 136→**17** (melee hit), 137→18*, 138→19*, 139→20*, 140→**21** (idle enemy check). An asterisk (*) means the event fires only if `creature+0x32 == 1`.

All animations below have `Speed 12`, so 1 tick per frame.

| Animation (anim id 2000 = attack `AnimationX`) | Frames | Strike frame | Event |
|---|---|---|---|
| BaseCharacter_Attack_Infantry_* | 11 | 9 (sound 8) | 134 |
| BaseCharacter_Attack_Pikeman_* | 9 | 2 | 136 |
| BaseCharacter_Attack_Archer_* | 26 | 8 (sound 9) | 135 |
| Attack_Infantry_Indianer_* | 16 | 11 | 134 |
| Attack_Pikeman_Indianer_* / _Eskimo_* | 17 | 2 | 136 |
| Attack_Archer_Indianer_* | 41 | 14 | 135 |
| Attack_SnowBall_Eskimo_* | 39 | 23 | 135 |
| Work_Prick_* (hunter, anim 2000) | 27 | 16 (sound 12) | 127 |
| Work_SpearThrow_* (hunter, anim 2002) | 57 | 12 | 126 |

---

## 7. Animals and hunting

- **No animal ever attacks** [V, D]. Only soldier attack animations carry events 134, 135 and 136 (12/18/18 occurrences, all human soldier anims). `life.damage` has exactly two callers, the melee hit 0x45b323 and the arrow 0x431b71. Animals have no attack/defence data (the union in §1.1). [M p.29: "The animals are all very placid ... they do not need to be afraid".]
- **No soldier ever damages an animal** [V]: 0x415b8c and the combat target searches require MasterType&2 (human), and 0x45b1cc/0x431a4f skip animals.
- **Hunting is a separate job action** (Work_GoHunting 11) [V]:
  - The hunter targets a huntable animal (0x455f48 → 0x454ec7: an animal with `AnimalHuntable`, type+0x1c6 != 0).
  - He freezes it with `0x4130ce(animal, 20)`: stop, then wait 20 → 240 ticks.
  - On the same cell he plays Prick (anim 2000; event 127 → action 6). [Corrected by production/animal_trades.md §7: on the same or a neighbouring cell (0x424250 is a ring-1 test); he throws only from hex distance < 16.] Otherwise he plays SpearThrow (anim 2002; event 126 → action 7 → projectile kind 0, flight `2d+3`). On landing, action 8 runs on the hunter (0x431b9a).
  - Actions 6 and 8 (0x45b0d9) call `0x411203(id, 1)` on the first huntable animal at the captured cell: an **instant kill**, with no life, attack, defence or diplomacy involved.
  - The thrown spear kills only if the animal is still on the cell and the hunter is still in that animation (task mode 3), which holds when `12 + 2d + 3 < 57`.
- Bears, bison and boar are game, not hazards. `AnimalFoodList "rabbits"` on bears and bison is a diet entry, not combat [I: no combat path reads it].

---

## 8. Computer player's attack/defend AI (high level)

**Script commands** (parser 0x428f30.., tag table 0x4abf00; arities from mission files [D]):

| Command | Arguments | What it does [V] |
|---|---|---|
| `AI_MainTask_Attack` | p x y radius a b prio cond | 0x45dac9 → 0x45f126: an AI task record of 40 bytes, type 2, at aiobj+0xc+i*40 (x +0xc, y +0xe, radius +0x10, a +0x14, b +0x18). `prio` is clamped to 0..100 (0x461214). `cond` is the condition id that activates the task; 100000 appears to mean none [I]. The creation tick is stored at +0x24 (`[0x4bcb58]+8`). |
| `AI_MainTask_Defend` | same | 0x45da8e → 0x45f0cd, type 1. |
| `AI_SoldiersDefaultPosition` | p x y radius | 0x45ddbf → aiobj+0x579c..0x57a4. Unassigned, non-busy soldiers get mode 1 (defend) at that point and radius (0x460841..0x4608a4). |
| `AI_SetCondition_*` | up to 100 condition slots (72-byte records at +0x8ac; 0x45e6d9) | Examples: `OnCreatureInRange p id flag x y r ...`, `OnHouseInRange p id flag x y r ... "" n`, `OnNumberOfSoldiers p id flag n m`, `OnPlayerDead p id q`. A task's `cond` matches a condition id: "AI_MainTask_Defend 1 67 139 25 0 0 50 **11**" goes with "AI_SetCondition_OnCreatureInRange 1 **11** 0 67 139 25 ...". |

**Per-soldier loop** (0x4608b9). There are 48-byte soldier entries at +0x321c: creature id, mode (0 none, 1 defend, 2 attack), task cell and radius, last order and its params and serial.

- **Mode 0:** look for an enemy within 18 cells of the soldier (0x460bb6 → 0x461ada) and attack it.
- **Order bookkeeping:**
  - An order to attack a creature is dropped when the target is dead, its serial changed, or `hexdist(target, task cell) > task radius`.
  - An order to attack a house is dropped when the house is gone.
  - While an order stands and the soldier's stack still holds that task, the soldier is left alone.
- **Mode 2 (attack):**
  1. An enemy house near the task cell (0x461e61) → attack the house.
  2. Otherwise, if the soldier is within the task radius: an enemy near him (within 18), then an enemy near the task cell.
  3. Otherwise, if `dist > radius/2`, go to the task cell (0x460d5a: Goto_Position, not aggressive).
- **Mode 1 (defend):** enemies within 18 of the soldier, or within the radius of the task cell. Otherwise return to the task cell when `dist > 10` (0x460b88).
- **Orders used:** Goto_Position (27), Soldier_Attack_Creature (43) through 0x455208, and Soldier_Attack_House (44) through 0x4552ae (0x460d5a, 0x460dd7, 0x460e58).
- **Hostility still gates everything.** An AI soldier attacks only players its tribe is hostile to. Before attacking, 0x45f640(target_player) is called [I: it records the enemy as seen].
- Not resolved: the meaning of a and b (likely soldier counts or types) and the exact behaviour of each condition. They need a dedicated AI pass.

---

## 9. State machine summary (soldier)

```
 stack found empty at tick start (new soldier, Stop, external clear; 0x45abd1):
   no house -> setBase(Soldier_Guard 13)   house -> Guard_House 47 / Goto_Workhouse 33
                 task popped, stack now empty (0x45a52e/0x45a5b9) -> setBase(Waiting 1)
   +--------------------------------------------------------------+
   v                                                              |
 [Waiting 1]  s0 -> s1 (spread to free cell) -> s2 wait anim 72t  |
   |   (frame event 140 every 8-12 ticks: enemy in AttackRange?)  |
   |   yes -> clear stack, push --+                               |
   |                              v                               |
   |                    [Soldier_Guard 13]                        |
   |      s0: enemy in AttackRange -> face -> s2 strike(anim2000) -> s3 pop ok
   |          else stance==1 & enemy in ObservationRadius(12)     |
   |               -> walk near it (intent 4) -> s1 -> in range? strike : pop fail
   |                                                              |
   | call-for-help (rings 7..29 of attacker/hit cell, own soldiers in 1 or 13)
   | player cmd 14 / AI order                                     |
   v                                                              |
 [Soldier_Attack_Creature 43] (stack cleared first)               |
   s0 validate (alive, human, adult, hostile) -> s1               |
   s1 target within AttackRange? -> face -> s2 : follow (mode 2, intent 2) -> s0
   s2 strike anim 2000 (hit = captured cell + 6 nbrs, first hostile)
   s3 revalidate -> s1        any failure -> pop (target dead / not hostile /
                                              unreachable) ------------------+
 Damage taken: victim tribe -> hostile to striker; civilians -> Civilian_Flight
 (and own civilians within 3); soldiers: only woken if asleep, never flee.
```

---

## 10. Open questions (static reading cannot settle these)

1. **Does an idle soldier ever pursue an enemy within the observation radius (12)?** The code says only after a stack clear (§4.0, §4.1), which conflicts with [M p.49]. To settle it: give a swordsman a fight so that he idles in Waiting, then walk an enemy soldier to 5 cells away and see whether he charges. Repeat with a freshly trained swordsman, and again after "Stop!".
2. **Stance button mapping (command 20 = Aggressive/1, 21 = Defensive/2).** Switch a freshly trained swordsman to each mode with an enemy about 8 cells away and see which mode walks to it.
3. **Turn time** (creature request 7, `TurnSpeed 64`) adds to each swing cycle. Measure the time between swings of two swordsmen fighting.
4. **Idle self-defence gap.** By code, an idle swordsman shot by an archer 10 cells away does not react unless a fellow soldier 7-29 cells away is called. Observe a lone swordsman under archer fire.
5. **Call for help skips rings 0..6** (§4.4). Observe two idle swordsmen 3 cells apart, with an enemy archer hitting one: does the other move?
6. **Units with no event 140 in their wait animations**: eskimo spearman, eskimo archer, and indian spearman while playing wait_Pikeman_Indianer_1. By code they never auto-engage from idle. Leave one idle next to an enemy soldier.
7. **Can hunger or sleep needs interrupt Soldier_Attack_Creature (43)?** Not examined. The brain checks a pending order (brain+0x11c) and the needs only when the stack is empty, so a chase probably runs to the end, but other paths that clear the stack (0x455973 callers such as 0x4118d6, 0x412441, 0x41312e) were not traced.
8. **Player-slot types** (1 = human, 2 = computer) and whether the human↔computer default of 30 applies before `SetDiplomacy`. A mission with no SetDiplomacy line would settle it.
9. **AI task fields a, b and the `cond` value 100000.** Needs a deeper read of 0x45f313/0x46103f users and of the AI scheduler.
10. **Starting life of a soldier**, and whether life regenerates. These belong to the life/needs dimension and decide the hits-to-kill in §5.2.

---

## 11. Constants (decimal / hex)

| Constant | Dec | Hex | Where |
|---|---|---|---|
| tick length | 83 ms | 0x53 | 0x41b7b4 |
| ticks per second (time display) | 12 | 0xc | 0x41b7f2 |
| life maximum | 200 | 0xc8 | 0x45a2ad |
| attitude: hostile if ≤ / friendly if ≥ | 30 / 70 | 0x1e / 0x46 | 0x41c0fa |
| attitude change when struck | -100 | -0x64 | 0x45bd2e, 0x41a72d |
| initial attitude: self / other / human↔computer | 100 / 50 / 30 | 0x64 / 0x32 / 0x1e | 0x41be95.. |
| Attack 0 is read as | 10 | 0xa | 0x412133 |
| building damage divisor | 10 | 0xa | §5.2 |
| hit-flash timer | 12 ticks | 0xc | 0x4130ea |
| Waiting wait animation | 6 units = 72 ticks | 6 / 0x48 | 0x452c64 |
| wait(n) | 12n ticks + n | n×0xc | 0x411adb, 0x45293e |
| Civil_defense / Guard_House idle wait | 4 → 48 + 4 ticks | 4 / 0x30 | §4.7, §4.8 |
| call-for-help rings | 7..29 | 0x7..0x1d (loop ends at 0x1e) | 0x416018, 0x416142 |
| alarm-bell rings | 1..29 | 0x1..0x1d | 0x417b51, 0x417c77 |
| civilian flight trigger rings | 1..3 | loop ends at 0x4 | 0x41624d |
| flight enemy search radius | 20 | 0x14 | 0x459ec5 |
| flight run length (max) | 10 cells | 0xa | 0x455d2d |
| house ExplorationRadius default / tower_house | 25 / 20 | 0x19 / 0x14 | 0x4039a5, CIF |
| Guard_House leave threshold (needs) | 2500 | 0x9c4 | §4.8 |
| Civil_defense leave threshold | 50 | 0x32 | §4.7 |
| AI soldier self-search radius | 18 | 0x12 | 0x460bb6 |
| AI defend return distance | > 10 | 0xa | 0x460b88 |
| AI priority clamp | 0..100 | 0x64 | 0x461214 |
| hunter freeze | 20 → 240 ticks | 0x14 / 0xf0 | 0x4130ce |
| arrow flight steps | 2d/3 + 1, min 3 | | 0x43180b |
| hunting spear flight steps | 2d + 3, min 3 | | 0x43180b |
| Soldier_Guard relocation chance | 1/4 (`rand & 3 == 0`) | | 0x45917e |
| sim RNG multiplier / modulus | 16807 / 2^31-1 | 0x41a7 / 0x7fffffff | 0x48d600 |

---

## 12. Cross-dimension leads

- **Damage formula** (for whoever owns damage and life): `Attack*(100-Defence)/100`, then a no-op `*100/100` (both immediates). There is no randomness, life is 0..200, and death removes the creature at once (0x411203(id, 1)). Buildings take `Attack/10` per hit through 0x41a723. Their hit points and ruin logic (0x41833a) are in the buildings dimension.
- **Hit cell rule:** damage goes to a cell captured when the swing starts, plus its 6 neighbours, not to a target id (§5.2). A recreation that tracks a target id will play differently: no whiffs on a target that moves, and no bystander hits.
- **Projectiles:** kind 2 (combat) takes `2d/3+1` ticks and kind 0 (hunting) `2d+3`, both at least 3. A dead shooter voids the arrow. The arc height `0.15d+0.3` or `0.6d+0.3` is visual only. If no projectile slot is free, the hit resolves at once.
- **Tick rate:** the original runs 83 ms ticks, about 12 per second, and every combat animation is 1 frame per tick. The repo steps at 1/60 s (`src/cultures/sim_clock.odin`, `SIM_STEP`), so combat timings should be converted with 1 original tick = 5 repo steps (83 ms is about 4.98 steps at 1/60 s).
- **Life and needs:** brain+0x12a life, the needs +0x126/+0x128 (0..10000) and the bytes from +0x130. Guard_House leaves below 2500 and Civil_defense below 50 on +0x126. Regeneration and the starting values belong to the needs dimension.
- **AI conditions:** `AI_SetCondition_OnDiplomacyChange` is fed by 0x45de1f from the diplomacy setter 0x41c14e, so every hit that turns a tribe hostile can fire an AI condition. The condition evaluator (72-byte slots at aiobj+0x8ac) and the task scheduler need their own pass.
- **Messages and UI:** message 0x19 on a local unit's death and 0x1a on a diplomacy change; 0x4353a2 when a local unit is hit; feedback text 50 "is attacking an enemy" and 51 "... enemy building". These belong to the UI dimension.
- **Hunting** is a job action with no combat stats (§7); the job/economy dimension owns it.
