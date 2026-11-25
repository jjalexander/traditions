# Cultures (2000) combat: life and damage core

Dimension: life storage, how a blow resolves, attack cadence, wounds, regeneration, death, experience,
life versus needs. Sources: `Cultures.exe` (GOG), disassembly (scratch analysis, not kept)
(addresses are VAs, hex), CIF dumps ((scratch analysis, not kept),
(scratch analysis, not kept),
`..._landscape__landscapedefs.cif.txt`), manual (scratch analysis, not kept)
(printed page numbers; the dump has two printed pages per spread).

Legend: **[V]** = read in code (addresses given). **[I]** = inferred from code shape or from data, not
traced instruction by instruction. **[O]** = open; needs an in-game observation.

---

## 0. Summary for an implementer

Each row is backed by code read in sections 1-9; rows or parts that rest on callees not opened are
marked [I] there.

| Rule | Value |
|---|---|
| Life | one byte per **human**, 0..200, starts at 200 (0xC8). Animals have no life. |
| Damage per blow | `dmg = attack * (100 - defence_of_target) / 100`, integer (truncating) division. No randomness, no rank bonus, no distance falloff. |
| Attack value | `AttackDefense` first number. A type without it (civilians) has attack 0, read as **10**. Defence without the field is 0. |
| Who can be hit by a soldier's blow | the first creature on the struck cell that is human, not a child or baby, of another player, and to whom the striker is hostile (attitude value <= 30). |
| Struck cells | the aimed cell first, then its 6 neighbours (direction 0..5). Melee: a hostile building or milestone on any of the 7 cells is also hit, in per-cell order house, creature, milestone. Arrow: houses and milestones only on the aimed cell, creatures on all 7. |
| Miss | only positional: nothing hostile on the 7 cells when the blow lands. |
| When the blow lands | on the animation frame carrying event 134/136 (melee) or 135 (launch arrow). Swordsman frame 9 of 11, spearman frame 2 of 9, archer frame 8 of 26 (Speed 12, one sim step per frame). |
| Sim step | 83 ms (0x53) of `timeGetTime` at normal speed; 1 step per 83 ms window at speed x1. |
| Swing period | about frames + 2 steps: swordsman ~13, spearman ~11, archer ~28 steps **[I]**. |
| Arrow flight | `max(3, floor(2*d/3) + 1)` steps, d = hex distance at launch. Lands only if the archer is still alive. Projectiles of a tribe-3 (Eskimo) shooter never do anything (snowballs). |
| Regeneration | +2 life every 180 steps (~15 s) while food > 50 (of 10000). |
| Starvation | food <= 50: -5 life every 180 steps (five -1 steps, each can kill). |
| Healing otherwise | none for player settlers. Computer players: each soldier gets +10 life, +5000 food, +5000 rest every 720 steps (~60 s). |
| Wounds | none beyond the life number; no gameplay code reads life except "is it 0". |
| Death | life 0 -> creature removed at once; a `human_skeleton_NN` landscape object (NN = rand%10+1) is placed on the cell; home and workplace links cleared; kill counted for the striker's player. |
| Experience from fighting | none. Rank changes only by retyping at the barracks. |
| Being struck | victim's player turns hostile to the striker (attitude 0). Types without WalkOn 256 (everyone but soldiers and scout_trainee) flee (task 49) together with same-player such people within 3 rings. Soldiers of the victim's player that are guarding or waiting within rings 7..29 of the striker are told to engage [I: callee 0x455208 not opened]. A sleeping soldier or scout wakes. |

---

## 1. Data: the creature type and the soldier fields

### 1.1 Parser [V]
The CreatureType section keywords map to FourCC tags in a table at `.data 0x4ad0f0..0x4ad1e8`
(pairs `ptr name, fourcc`): `AttackDefense` -> `'atde'` 0x61746465, `AttackRange` -> `'atra'`
0x61747261, `JobLevel` 'jolv', `Energy` 'ener', `Corpse` 'crps', `ExplorationRadius` 'expr', `Size`
'size'. The section loop is 0x4024b0..0x402c01 over an array of **0x1D4-byte** type records
(`[ebx+0xb8]`; at run time the array is `[0x4bcf80]`).

| Field | Store | Address |
|---|---|---|
| AttackDefense a d | byte +0x1C2 = a (attack), byte +0x1C3 = d (defence) | 0x40288e..0x4028aa |
| AttackRange r o | byte +0x1C4 = r (attack radius), byte +0x1C5 = o (observation radius) | 0x402867..0x402883 |
| MasterType bits (OR of the numbers) | word +0x18E | 0x402940..0x40295f |
| Energy | word +0x16C | 0x402806 |
| Size (default 0xAA = 170) | word +0x16A | 0x402ae4, default 0x402506 |
| Corpse (landscape type, default -1) | word +0x1D0 | 0x402842, default 0x4024eb |
| ExplorationRadius (human default 15 if 0) | word +0x1C0 | 0x4028b5; default fix-up 0x402c12..0x402c27 |
| WalkOn bits | word +0x164 | 0x402abc |
| AnimationX/Animation table | count +0xAE, 18-byte entries from +0xB0 (flag, 6 anim ids, id +0xE, param +0x10) | 0x4025ea / 0x402657 |

+0x1C0..+0x1C9 is a **union**: animals store `AnimalFoodList` (pointer +0x1C0, count +0x1C4),
`AnimalHuntable` +0x1C6, `AnimalNoNecessityToEat` +0x1C7, `AnimalSimpleMovement` +0x1C8,
`AnimalChildInterest` +0x1C9 there (0x402689..0x40273f, 0x402695). The free routine 0x402c56 frees
+0x1C0 only when MasterType bit 1 (animal) is set.

MasterType bits, from accessors 0x41201b..0x4120de and creatures.txt: **1 animal, 2 human, 4 male,
8 female, 16 child, 32 baby, 64 trainee, 128 soldier**.

### 1.2 Who has combat values [V, CIF]
Exactly **14** types carry `AttackDefense` (the "28 entries" lead counts 14 AttackDefense plus 14
AttackRange lines; no animal has either). All are `MasterType 2 4 128` (human, male, soldier).
`z_creature_descriptions` holds the same 14.

| Type | Attack | Defence | Attack radius | Observation radius | Attack anim (id 2000) |
|---|---|---|---|---|---|
| soldier_a (swordsman I) | 50 | 50 | 1 | 12 | BaseCharacter_attack_infantry_* |
| soldier_b (II) | 60 | 55 | 1 | 12 | infantry |
| soldier_c (III) | 70 | 60 | 1 | 12 | infantry |
| spearman_a | 20 | 30 | 2 | 12 | pikeman |
| spearman_b | 25 | 30 | 2 | 12 | pikeman |
| spearman_c | 30 | 30 | 2 | 12 | pikeman |
| archer_a | 15 | 20 | 8 | 12 | Attack_Archer |
| archer_b | 25 | 20 | 12 | 12 | Attack_Archer |
| archer_c | 35 | 20 | 18 | 12 | Attack_Archer |
| indian archer | 20 | 15 | 12 | 12 | archer_indianer |
| indian spearman | 20 | 20 | 2 | 12 | pikeman_indianer |
| indian soldier | 60 | 30 | 1 | 12 | infantry_indianer |
| escimo spearman | 25 | 30 | 2 | 12 | pikeman_eskimo |
| escimo archer | 1 | 20 | 8 | 12 | SnowBall_Eskimo |

The manual's table [M p.54, §16.2] gives the same Viking numbers and names the second AttackRange
number "observation radius" (§14.6.8.4.3-4 [M p.49]).

### 1.3 Accessors [V]
All take the creature object in ecx; `[creature+4]` is the type index.

| Address | Returns |
|---|---|
| 0x412133 | attack = byte +0x1C2; **if 0, returns 10** (0x41214c..0x412151) |
| 0x412156 | defence = byte +0x1C3 (no default) |
| 0x4120ff | attack radius = byte +0x1C4 |
| 0x412119 | observation radius = byte +0x1C5 |
| 0x41201b / 0x41203b | is human (bit 2) / is animal (bit 1) |
| 0x412099 | not child and not baby: (MasterType & 0x30) == 0 |

Callers of 0x412133 (5): 0x43198c and 0x45b136 (house damage = attack/10), 0x431a6a and 0x45b2f3
(creature damage), 0x44ed2a (GUI, text 0xE9, "%d"). Callers of 0x412156 (3): 0x431a5b, 0x45b2e4,
0x44edac (GUI, text 0xEA). So nothing else modifies attack or defence: no rank multiplier, no terrain,
no facing, no health scaling.

---

## 2. Where life lives [V]

- Humans have a second record in the pool `[0x4bcb4c]`, found by `0x412170` (returns 0 for
  non-humans; index = creature word +0x48, stride from the pool header, 0x424f65).
- `0x412f1f` returns `humanrec + 0x170`: the **CreatureData** block, 0x158 bytes, initialised by
  0x45a058 (memset 0xCD then fields). `0x412f2a` returns +0x174 = CreatureData+4, the task runner.
- **Life = byte CreatureData+0x12A**, set to **200 (0xC8)** at 0x45a0f3.

CreatureData fields seen in this work:

| Offset | Meaning | Evidence |
|---|---|---|
| +0x002 | type index | 0x45a092 |
| +0x004 | task runner (0x114 bytes): action kind +0x100 (1 goto, 2 follow creature, 3 animate, 4 wait), target cell +0x10A/+0x10C, target serial +0x110, task stack 8 x 0x1C from +0x1C | 0x452879, 0x452908, 0x4568a4 |
| +0x118 | creature id | 0x45a078, 0x45a1d4 |
| +0x11C | queued task type (0x35 = none) | 0x45a0fa, 0x45a383 |
| +0x126 | **food** 0..10000; start 1500 (baby) or 3000 + rand%8000 | 0x45a0a7, 0x45a0bb..0x45a0d1; clamp 0x45a241 |
| +0x128 | **rest** 0..10000; start 4000 (baby) or 8000 + rand%2000 | 0x45a0b0, 0x45a0d8..0x45a0e8; clamp 0x45a277 |
| +0x12A | **life** 0..200 | 0x45a0f3; change 0x45a2ad |
| +0x130, +0x131 | two need bytes 0..250, start 250 | 0x45a11b, 0x45a1fb |

Food and rest labels: +0x126 gets +5000 in `Eat_At_Home` (0x457960) and +2000 in `Eat_Picking`
(0x457b5c); +0x128 gets +5000 in `Sleep` (0x457ad9). (Task names: table at 0x4b4000, 0x65-byte
stride; dispatch 0x4568dd through table 0x459f68, index = type - 1.)

### 2.1 The only life writer [V]
`0x45a2ad(short delta)` (thiscall on CreatureData):
```
v = life + delta
life = v < 0 ? 0 : v > 200 ? 200 : v
return life == 0
```
Writes to +0x12A exist only at 0x45a0f3 (init) and inside 0x45a2ad. 0x45a2ad has exactly four
callers: 0x45a402 (regeneration), 0x45c129 (starvation), 0x45bdf8 (blow), 0x460f6c (AI top-up).

### 2.2 Readers of life [V]
Besides 0x45a2ad, every reader is GUI: 0x413ab3 (selection heart), 0x443002, 0x444466, 0x44d620,
0x44e274, 0x44ea6d, 0x44ec02 (heart icon with player remap 0x42a3a5), 0x44d68f and 0x44e2dd
(`life*100/200` printed with "%d%%" at 0x4b3850), 0x450181 (`life*100/200` bar). So low life has no
effect on speed, work or fighting. **There are no wound effects.**

GUI mapping (from the heart work, 0x413a9f..0x413b05): frame `0x100 + (100 - life*100/200) / 10`
in `vg_gui_icons`, integer division; percentage `life*100/200`.

---

## 3. How one blow resolves

### 3.1 Trigger: animation events [V]
Animation definitions (`z_animation_descriptions.cif`) carry `Event <frame> <code>`. The creature's
animation step (0x41418b) fires the events of the frame it has just entered. Codes 101..140 dispatch
through byte table 0x414317 and jump table 0x4142bf:

| Event code | Effect | Address |
|---|---|---|
| 101 | play the animation's EventSound | 0x4141df |
| 134 | action 15 = melee blow | 0x414276 -> 0x45ae9e(15) |
| 136 | action 17 = melee blow (same code as 15) | 0x41427a -> 0x45ae9e(17) |
| 135 | action 16 = launch arrow | 0x41427e -> 0x45ae9e(16) |

The events 134/135/136 fire on every repeat of the animation. The events guarded by
`[creature+0x32] == 1` (120, 121, 123..125, 128, 132, 137..139) fire only on the last repeat.
`0x45ae9e` does nothing unless the task runner is in action 3 (animate): `cmp [cd+0x104], 3` at
0x45aeb8. It takes the aimed cell from the task runner (+0x10A/+0x10C) via 0x452ccc.

Attack animations (all `Speed 12`, no `Mode` line so they play once, no `Replays`):

| Animation | Frames | Hit / launch event | Sound event |
|---|---|---|---|
| BaseCharacter_Attack_Infantry_* | 11 | frame 9, code 134 | frame 8 |
| BaseCharacter_Attack_Infantry_Indianer_* | 16 | frame 11, 134 | frame 10 |
| BaseCharacter_Attack_Pikeman_* | 9 | frame 2, 136 | - |
| ..._Pikeman_Indianer_* / _Eskimo_* | 17 | frame 2, 136 | - |
| BaseCharacter_Attack_Archer_* | 26 | frame 8, 135 | frame 9 |
| ..._Archer_Indianer_* | 41 | frame 14, 135 | frame 15 |
| ..._SnowBall_Eskimo_* | 39 | frame 23, 135 | - |

### 3.2 Melee blow: action 15/17 at 0x45b101..0x45b263 [V]
```
house_damage = attack(striker) / 10                       ; 0x45b134..0x45b144
for i in 0..6:                                            ; loop 0x45b113, end 0x45b255..0x45b25d
    cell = aimed cell
    if table_0x4b582c[i] != 100: cell = step(cell, table[i])   ; table = {100,0,1,2,3,4,5}
    h = house_at(cell) (0x41e78d, else 0x41e7c0)
    if h and hostile(striker.player, h.owner):            ; 0x41c270
        alert(...) 0x415fe9; if !house_hit(h, striker.player, house_damage) (0x41a723): destroy (0x41833a)
        return
    c = enemy_creature_at(cell, striker.player)           ; 0x415b8c
    if c and not animal(c) and hostile(striker.player, c.player):
        alert 0x415fe9(striker cell, c.player, striker id)
        dmg = attack(striker) * (100 - defence(c)) / 100  ; 0x45b2e2..0x45b302 (signed idiv)
        dmg = (u16)dmg * 100 / 100                        ; 0x45b310..0x45b317, no-op
        c.data.take_hit(dmg, striker.player)              ; 0x45b323 -> 0x45bd1c
        return
    if milestone_at(cell, radius 90) (0x45621f) and hostile(striker, owner):
        striker's attitude to owner -= 100 (0x41c1f9); remove milestone (0x41e25a)
```
`enemy_creature_at` (0x415b8c) walks the cell's object list and returns the first creature that is
human (0x41201b), not child or baby (0x412099), of another player, and hostile (0x41c270). So
animals, children and babies are never hit by soldiers, and the blow can land on a different enemy
than the one targeted if that enemy stands on the aimed cell or next to it first in the order above.

`hostile(a, b)` (0x41c270) = `a != b and attitude(a -> b) == 0`; `attitude` (0x41c0fa) maps the
stored value 0..100 at player record +0x194 + 4*b to 0 (value <= 30, hostile; `cmp 30, v; sbb; neg`
at 0x41c140..0x41c147), 1 (31..69, neutral), 2 (>= 70, friendly, 0x41c136), 3 for the same player,
-1 when unset.

### 3.3 Arrow: launch 0x45b32d, flight 0x431808, impact 0x43192e [V]
- Launch (event 135, action 16): unless the current task's target x is the sentinel 0x8AD0, call
  `0x431646(shooter id, aimed x, aimed y, type 2)` on the projectile manager `[0x4bd074]`. If no free
  projectile slot (0x43158b returns 0), the impact is resolved at once.
- Flight length (0x4317a0..0x4317ca): `d = hexdist(shooter cell, aimed cell)` (0x423e23);
  type 2: `steps = floor(2*d/3) + 1`; type 0 (hunter's spear): `2*d + 3`; then `steps = max(steps, 3)`
  (0x4317e9). Arc height (visual only) 0.15*d + 0.3 (type 2) or 0.6*d + 0.3 (type 0); both branches
  join at the `fadd 0.3` at 0x4317e3.
- The manager steps every projectile once per sim step (0x41b252 -> 0x430dfb -> 0x431808). On the
  step where the counter reaches `steps`, the arrow lands **only if the shooter's slot is still in use
  with the same serial** (0x4318d3..0x431903); otherwise it does nothing.
- Impact (0x43192e type 2): first, **if the shooter's tribe is 3 (Eskimo), nothing happens**
  (0x43197a..0x431984: `0x412cf0` returns the tribe id from the player table word at
  0x4bce17 + 0x33*player, the field the heads work calls the tribe; tribes.txt TribeId 3 = eskimoes).
  So snowballs never hurt. Otherwise same as melee but houses and milestones are tested only on the
  aimed cell (i == 0); creatures on all 7 cells; same formula `attack*(100-defence)/100`
  (0x431a59..0x431a79), house damage `attack/10` (0x43198c..0x43199e). It reads the shooter's attack
  at impact time.
- Type 2 projectiles are launched from exactly two places: the archer event (0x45b356) and
  `Civil_defense` (task 14, 0x4598e8), where a civilian inside a building with arrows left
  (`house+0x74 > 0`, decremented by 0x41a84d per shot) shoots at an enemy found within the house type's
  radius (`word housetype+0x1BC`, 0x4598bf). The civilian's attack is the default **10**, so such arrows
  do `10*(100-def)/100` (5 to a swordsman I). 0x45bd1c has only the two callers 0x45b323 (melee) and
  0x431b71 (arrow impact), so these are all the ways a creature loses life to an enemy.

Hex distance 0x423e23(x1, y1, x2, y2), offset-row grid, 16-bit:
```
dx = x2 - x1; dy = y2 - y1
adx = |dx|; ady = |dy|
if ady is odd:
    if y2 is odd:  if dx < 0: adx -= 1
    else:          if dx > 0: adx -= 1
half = ady / 2
return ady + max(0, adx - half)
```

### 3.4 Randomness [V]
None of the combat code calls the RNG: no call to 0x41be55 inside 0x45ae9e..0x45b65b,
0x431646..0x431bc1, 0x45bd1c..0x45beec, 0x415b8c, 0x455799, 0x45a2ad, 0x45c114. There is no
hit roll, no damage spread and no critical hit.

For reference, the sim RNG: `0x41be55` -> `[0x4bcb58]+0x14` -> 0x48d600, the Park-Miller
"minimal standard" generator `s = 16807 * s mod (2^31 - 1)`, returning 1..2^31-2. The multiplier was
reduced by hand from the lea chain (7, *5, *5, <<4, +1, *3, *2+1 = 16807, applied to the high and
low 16-bit halves and folded with the Carta method); it was not emulated. The constructor seeds
0x5432ACE0 (0x41a861); a new game then reseeds with 0xCDEF369C (0x41a8ff, seed routine 0x48d570
masks to 31 bits); a saved game restores the state instead (0x41a8ea). Callers take `rand % N`
with `div` or test low bits (`test al, 3`).
A second instance at 0x4bdfa8 (0x46423c) and the CRT `rand` (0x499fe5, used in 0x468xxx..0x472xxx
GUI code) are not used by the simulation code read here.

### 3.5 Damage table (attack row vs defence column), with blows to kill from full life (200)

| att \ def | Sword I | Sword II | Sword III | Spear I-III | Archer I-III | Civilian |
|---|---|---|---|---|---|---|
| Sword I (50) | 25 (8) | 22 (10) | 20 (10) | 35 (6) | 40 (5) | 50 (4) |
| Sword II (60) | 30 (7) | 27 (8) | 24 (9) | 42 (5) | 48 (5) | 60 (4) |
| Sword III (70) | 35 (6) | 31 (7) | 28 (8) | 49 (5) | 56 (4) | 70 (3) |
| Spear I (20) | 10 (20) | 9 (23) | 8 (25) | 14 (15) | 16 (13) | 20 (10) |
| Spear II (25) | 12 (17) | 11 (19) | 10 (20) | 17 (12) | 20 (10) | 25 (8) |
| Spear III (30) | 15 (14) | 13 (16) | 12 (17) | 21 (10) | 24 (9) | 30 (7) |
| Archer I (15) | 7 (29) | 6 (34) | 6 (34) | 10 (20) | 12 (17) | 15 (14) |
| Archer II (25) | 12 (17) | 11 (19) | 10 (20) | 17 (12) | 20 (10) | 25 (8) |
| Archer III (35) | 17 (12) | 15 (14) | 14 (15) | 24 (9) | 28 (8) | 35 (6) |
| civilian (0 -> 10) | 5 | 4 | 4 | 7 | 8 | 10 |

(Civilians never strike in the code read here; the last row only matters if another dimension finds a
civilian attack, e.g. defending a building.)

---

## 4. Timing

### 4.1 Sim step [V]
`0x41b7b4`: `if timeGetTime() - last >= 0x53 (83 ms)` advance; the main loop 0x41b13c runs
`[time+0xC]` sim steps per 83 ms window (inner loop 0x41b198..0x41b3dc, `inc [esi+8]` = step
counter). `[time+0xC]` starts at 1 for a new game: `push 1 / pop ebx` at 0x41a88e..0x41a896, ebx
not rewritten before `mov [esi+0xC], ebx` at 0x41a8fc (the saved-game branch jumps past it to
0x41a912 and restores the value). The speed command 0x41b3f8 cycles it through
0, 1, 2, 5, 10, 20, 50, 100, 250, 500, 1000. So at normal speed **1 step = 83 ms, ~12.05 steps/s**.

### 4.2 Animation playback [V]
- `Speed` -> anim +0x34; ticks per frame anim +0x36 = `12 / Speed` (min 1) (0x401c77..0x401c8d,
  0x401000). Speed 12 -> 1 step per frame. `Mode` -> +0x32 (default 1 = play once; 0 = loop,
  0x4019c5, 0x414b97). `Replays` -> +0x3A (0 -> 1 repeat, 0x41405d..0x414075).
- Start (0x414b2a): frame 0, sub 0. Each update (0x414b5d): sub += 1; when sub == ticks per frame,
  sub = 0 and frame += 1; when frame reaches Frames, a play-once animation ends.
- Events fire after the advance, only when sub == 0 (0x414bb2), so the event of frame f fires on
  update f (Speed 12). Frame-0 events never fire.
- One update per sim step: 0x4118dd (per creature, every step, 0x41b73a) -> 0x413d74 -> 0x41418b.

So a swordsman's blow lands **9 steps (747 ms)** after the swing starts and the swing lasts 11 steps
(913 ms); spearman 2 / 9 steps; archer launches at 8 of 26 steps.

### 4.3 Swing loop: task `Soldier_Attack_Creature` (type 43, handler 0x45934e) [V, period I]
- State 0 (0x45944a): target exists, is human, not child or baby, hostile; remember its serial
  (`[runner+0x110]`); state 1.
- State 1 (0x4593c1): `0x455799(radius = attack radius, target)` searches hex rings 1..radius around
  the soldier for the target's cell. Found: store the cell, face it (0x45321e issues turn command 7),
  state 2. Not found: follow the target (0x452df3, creature command 2) with combat flag 2
  (`0x412cac(2, target)`); while walking, every move checks the same ring search and stops when in
  range (0x412d41); state 0.
- State 2 (0x45911a -> 0x458d41 -> 0x459994): `0x452c10(2000, cell)` = play AnimationX 2000 toward
  the cell, runner action 3.
- Animation end (0x452908 action 3): state += 1 -> state 3 (0x45936a): re-check target and serial,
  state 1. If the target is gone or no longer hostile, state 0xFF and the task is popped (0x459f4f).

Step accounting: the animation ends on step N and states 2 -> 3 -> 1 run the same step; step N+1
state 1 issues the turn; step N+2 state 2 starts the next swing (frame 0), first frame advance on
N+3. Period = Frames + 2 steps **if the turn completes in one update** (that part is [I]):
swordsman ~13 steps (~1.08 s), spearman ~11 (~0.91 s), archer ~28 (~2.3 s) plus arrow flight.
**[O]** Count frames between two blows of one swordsman against a static target in a capture.

Range is the exact hex ring distance 1..AttackRange (a target on the soldier's own cell, distance 0,
is not found by 0x455799).

---

## 5. What a hit does to the victim: `0x45bd1c(dmg, striker_player)` [V]

In order:
1. `0x41c1f9(victim.player, striker.player, -100)`: the victim's player's attitude toward the striker
   drops by 100, clamped to 0 = hostile (0x45bd2e..0x45bd40). Applied even when dmg is 0.
2. If dmg == 0, return.
3. Visual: when the cell is on screen (0x4367c6), a hit effect at the victim's cell (0x4406e8,
   0x431f55 with -4).
4. `creature+0x40 = 12` (0x4130ea), a 12-step "recently hit" counter decremented each step
   (0x41195d). Its reader was not found **[O]**.
5. If the victim belongs to the local player: call 0x4353a2 (not opened; presumably the "under
   attack" alert) [I]. Notify 0x45df57 [I].
6. If the victim is male (MasterType & 4) and dmg > 6: play sound `ManHit` (0x4b5858) at the victim.
7. `life -= dmg` (0x45a2ad). If life reached 0: death (section 7) and return 0.
8. Survived. The test is `WalkOn & 0x100` of the victim's type (0x455147), not MasterType. In
   creatures.txt `WalkOn ... 256` is carried by the 14 soldier types and `scout_trainee` only.
   - Without 256 (civilians, women, children, workers): unless task 49 is already on the stack, reset
     the task stack, stop and push `Civilian_Flight` (task 49) (0x413106, push via 0x452e94 [I]);
     then `0x416152(victim cell, player)` does the same for every same-player human without 256 within
     hex rings 1..3 that is not walking (0x4130f1).
   - With 256 (soldiers, scouts): if a `Sleep` task (24) is on the stack, reset and stop (he wakes).

Before the damage, the striker side calls `0x415fe9(striker cell, victim.player, striker id)`: every
soldier (MasterType 128) of the victim's player on hex rings **7..29** around the striker (start 6
steps out at 0x41600d, rings 7..29 at 0x416018..0x416147) whose stack holds `Soldier_Guard` (13) or
`Waiting` (1) and who is not walking gets `0x455208(striker id)` (not opened; by name and use, an
order to engage the striker [I]). Rings 1..6 are skipped here; presumably the guard scan covers them
(cross-dimension).

---

## 6. Regeneration, starvation and other life changes

### 6.1 Needs tick `0x45a3a7` [V]
Called from 0x411908 for humans when `step % 180 == 0` (flag computed at 0x41b544..0x41b555,
passed as the 2nd argument of 0x4118dd). 180 steps = 14.94 s at x1.
```
if not baby: food -= 10; rest -= 10                      ; 0x45a3c6..0x45a3df
if human:
    if food > 50: life += 2                              ; 0x45a3f4..0x45a402
    else: repeat 5: if lose_one_life(): return           ; 0x45a409..0x45a41f, 0x45c114
    ... (need bytes, counter +0x154: needs dimension)
```
- Full regeneration 0 -> 200 takes 100 ticks = 18000 steps (~25 min). It needs nothing but food > 50:
  not rest, not home, not a building.
- Starvation: -5 per tick, so 200 -> 0 in 40 ticks = 7200 steps (~10 min) once food <= 50.
  Food is 0..10000, so "starving" means food <= 0.5% of full.
- Babies (MasterType 32) never lose food or rest (start 1500 / 4000), so they always regenerate.

`0x45c114` (starvation step): `life -= 1`; at 0: count the death in the player's starvation
counter `[ [0x4bcb58] + 0x24 + player*0x1C ]`, message 25 (0x19, 3000) and jingle `Jingle_Death`
(0x4b5860) if local player, then `0x411203(id, 1)`.

### 6.2 Computer-player top-up `0x460ed2` [V]
The AI update runs per player when `step % 12 == player` (0x45dff0) with counter n = step/12; at
`n % 60 == 0` (0x45f5c5..0x45f5d4), i.e. every **720 steps (~60 s)**, and only if the AI's list at
+0x3218 is non-empty, every creature of that player whose type is a soldier (MasterType & 0x80) gets
food +5000, rest +5000, **life +10**. Player settlers get nothing of the kind.

### 6.3 No other healing [V]
There are no other callers of 0x45a2ad, so there is no healing by sleep, home, druid, food item or
building. GAME_RULES "it comes back slowly" = the +2/15 s rule.

---

## 7. Death [V]

From `0x45bd1c` (blow) or `0x45c114` (starvation), when 0x45a2ad returns 1:
1. Local-player victim: an obituary is allocated in the death pool `[0x4bcb44]` (100 entries of 0x5C:
   name, partner, colours, position, home and workplace, 0x414e51) and message 25 (0x19) is posted
   for 3000 (0xBB8). The jingle plays only for starvation.
2. Blow only: if victim.player < 6, `stats[striker.player].killed[victim.player] += 1`
   (0x41c0c0 -> `[rec + victim*4 + 0x1CC]`; "People killed" string 0x4ae3df).
3. `0x411203(id, 1)` removes the creature **immediately** (no dying animation, no delay):
   - body [V for the name and the calls, I for what 0x41e89b/0x41e25a/0x41e17d/0x41e190 mean]:
     landscape type = type.Corpse; humans have none, so `"human_skeleton_%2.2d"` (string 0x4aaf68)
     with NN = rand % 10 + 1 (0x4112ed..0x411316). If 0x41e89b(cell) is true, 0x41e25a(cell) runs (the
     same routine that removes a destroyed milestone, so presumably it clears the cell's object); then
     if 0x41e17d(cell) is true, 0x41e190(cell, type) places the skeleton. In landscapedefs
     `human_skeleton_01..10` (group "skeletons", 13 elements, no `AddNextLandscape`), so it is
     presumably never replaced **[I]**. Animals use their Corpse (e.g. `good_cadaver_01`, which turns
     into `good_cadaver_02` by `AddNextLandscape`).
   - links: 0x4117f0 releases the object at creature+0x4A, resets the task runner (0x4118ab), and
     unlinks from both houses in the human record (+4 with mask 7, +6 with mask 0x78, 0x41681d [V];
     that these are home and workplace is [I]); then 0x4163ac (presumably frees the human record [I]),
     0x424eaa frees the creature slot, and 0x41146c(player) for players < 6 (presumably the population
     count [I]).
   - No code in this path drops a carried good or the soldier's kit **[I]**: the kit is part of the
     creature type (soldier_a etc.), so it is lost with the man. **[O]** check that a killed carrier's
     load disappears.
4. An exception in one multiplayer mode (`[0x4bcdc7]==2 && [0x4bcdcb]==6`, player 4) skips the body.

Hunted animals are not damaged: actions 6/8 (0x45b0d9) and the spear projectile (type 0, landing ->
action 8) call `0x411203(animal, 1)` on the first huntable animal on the cell (0x454ec7, type +0x1C6).
One hit kills.

---

## 8. Experience and rank [V]
No combat path touches experience, characteristics or type: the blow (0x45b101..0x45b328), the
arrow (0x43192e), take_hit (0x45bd1c) and death (0x411203) were read in full. The eight callers of the
need-byte adjuster 0x45a1fb are talk/prayer/need code (0x457690..0x457f5b, 0x45b46c..0x45b8db).
Rank I/II/III are different creature types; promotion is a barracks action costing 2 gold a rank
[M p.31, §13.2.3] (barracks code is another dimension).

---

## 9. Life and needs (GAME_RULES check)
- GAME_RULES "a lethal need at zero, and wounds, drain it": only **food** drains life (food <= 50 of
  10000, -5/15 s). Rest at 0 does not drain life in 0x45a3a7. Wounds are the blow damage.
- "it comes back slowly": +2 per 180 steps while food > 50. The manual: life force "can be drained by
  hunger or injuries in battle" and "regenerates slowly by itself" [M p.19, §11.5.3; GAME_RULES cites
  p.21 from the contents page, whose numbers do not match the printed page markers].
- Soldiers follow the same rules (0x45a3a7 is type-agnostic for humans); the manual's "his life force
  is slowly ebbing away due to hunger" [M p.31, §13.1] matches.

---

## 10. Cross-dimension leads
- Targeting / AI: `Soldier_Guard` (type 13, 0x4590f2) uses attack radius (0x459131, 0x459176) and the
  observation radius (0x45921a, only when `humanrec+0x24 == 1`), with a 1-in-4 random branch
  (`test al,3`, 0x45917e). Enemy search in radius 0x4555ab; target-in-range 0x455799.
- Houses: `0x41a723(striker player, attack/10)` damages a building, `0x41833a(id,1)` destroys;
  `Soldier_Attack_House` type 44 (0x459592) plays anim 2000 via 0x459626.
- Milestones: `Soldier_Attack_Milestone` type 45 (0x4594c5); 0x45621f search radius 90; 0x41e25a.
- Diplomacy: 0x41c0fa thresholds 30/70; 0x41c14e setter posts a message on level change.
- Civil defence (type 14, 0x459852): shoots type-2 arrows with the civilian's default attack 10,
  limited by the building's arrow count `house+0x74` (decremented per shot by 0x41a84d) and radius
  `housetype+0x1BC`; how the count refills and whether towers add anything else is for the defence
  dimension. No other code path damages creatures (section 3.3).
- Hunting: actions 6/7/8 and projectile type 0 kill the first huntable animal on a cell outright.
- Projectile/particle manager `[0x4bd074]`: kinds 0 (projectile, 0x431808) and 1 (0x431cdc).
- Needs drains (walking, work, shoes halving at 0x45bae0) belong to the needs dimension.

## 11. Open questions (static analysis could not settle)
1. Exact swing period (turn after each blow taken as 1 update). Settle: frame-count one swordsman
   hitting a still target.
2. Who reads `creature+0x40` (12-step "hit" counter)? Settle: search draw code; watch for a hit flash.
3. Whether a carried good is dropped on death. Settle: kill a loaded carrier and look at the cell.
4. Whether `human_skeleton` objects ever disappear. Settle: watch a skeleton for 30+ minutes.
