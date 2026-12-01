# Cultures (2000): ranged combat and buildings, from Cultures.exe

Read-only research for traditions. All addresses are Cultures.exe virtual addresses (image base
0x400000). Disassembly: (scratch analysis, not kept); data reads with (scratch analysis, not kept).
"Verified" means I read the instructions; "inferred" means a reading of verified code whose
meaning or wiring I did not fully trace. Manual citations are by section number; the printed table
of contents pages are 13.1 Soldiers p.39, 13.3 Defence Tower p.41, 14.6.6.6 Change Defence Mode
p.63, 14.6.8 Barracks p.64, 15.15 Defence p.68, 16.2 Soldiers' Values p.70 (the page footers in the
manual text dump (scratch analysis, not kept) are numbered differently; 15.15 starts at manual.txt line 2567, 16.2 at line 2656,
13.1-13.3 around lines 1464-1550, 11.11.3.2 around lines 1260-1300).
CIF line numbers refer to (scratch analysis, not kept)
(animations), (scratch analysis, not kept) (soldier types, lines about 1069-1230) and
(scratch analysis, not kept).

## 0. Units, structures and helpers used throughout

### 0.1 Time

- **Logic tick = 83 ms at normal speed.** `0x41b7b4`: `timeGetTime() (0x492fb0 -> [0x4a5338], import WINMM.dll!timeGetTime, milliseconds) - last >= 0x53` then `last += 0x53`, tick counter `[esi+4]++`. Verified.
- **Game speed = sim steps per tick (inferred).** After a tick, `0x41b181` adds `[esi+0xc]` to a pending counter at `[esi+0x180]` and proceeds into the simulation step only if the sum is non-zero; reading `[esi+0xc]` as "steps per tick" (the game-speed setting) is inferred, the loop itself was not traced; each step updates every creature (`0x41b1ca -> 0x41b518 -> 0x4118dd`), every projectile (`0x41b252 -> 0x430dfb`) and, on step%12 == 0, every house (`0x41b1d7`). All "ticks" below are simulation steps (83 ms each at speed 1). The value of `[esi+0xc]` per speed setting is not traced here.
- **12 ticks = one game second.** `0x41b7f2` formats a tick count as h:m:s by dividing by 12, then 60, then 60. The main tick `0x41b13b` runs house updates every 12 ticks (`0x41b1d7 div 0xc` -> `0x41b771`), something every 120 and every 3600 ticks.
- **Animation speed.** AnimationType `Speed` is stored at type+0x34 and `ticks_per_frame = max(1, 12 / Speed)` at type+0x36 (`0x401c77`..`0x401c8d`, helper `0x401000`). The per-tick stepper `0x414b5d` advances one frame every `ticks_per_frame` calls. So **Speed 12 = one frame per tick**, and an animation lasts `Frames * ticks_per_frame` ticks (`0x401014`).
- **Conflict to flag:** the repo's `ANIMATION_FRAME_SECONDS :: 0.071` (src/cultures/animation.odin) is 71 ms per frame; the exe's logic tick is 83 ms. All timings below are in ticks; convert with whichever real-time rate traditions settles on.
- **Waits.** A creature "wait N" command (`0x414564`, pending-command type 6) is executed by `0x411adb`: `0x413f89(N * 12, anim)`, i.e. **N units of 12 ticks** (verified multiply `0x411ae6 imul ax, ax, 0xc`; `0x413f89` stores the count at creature+0x34 and sets creature+1 bit 8; the per-creature step `0x413d74`, called once per sim step from `0x4118dd`, does `dec word [esi+0x34]` at `0x413ea4` and ends the wait at 0). So "wait 4" = 48 steps, verified.

### 0.2 Map geometry

- Hex grid in offset rows: odd rows are shifted half a cell east. World position of a cell (`0x43234e`): `wx = x + 0.5 + (y odd ? 0.5 : 0)`, `wy = y`.
- Neighbour step `0x423eda(dir)`, dirs 0..5 (inferred from a partial read; the even-row offsets were read, the odd-row ones and the compass names are inferred) = E, SE, SW, W, NW, NE (the AnimationX order). Odd row: E (x+1), SE (x+1,y+1), SW (y+1), W (x-1), NW (y-1), NE (x+1,y-1). Even row: E (x+1), SE (y+1), SW (x-1,y+1), W (x-1), NW (x-1,y-1), NE (y-1). Coordinates wrap at the map edges.
- **Distance `0x423e23(x0,y0,x1,y1)`** (hex cells): `dx=|x1-x0|`, `dy=|y1-y0|`; if dy is odd and (y1 odd and x1<x0, or y1 even and x1>x0) then `dx -= 1`; `d = dy + max(0, dx - dy/2)` (integer `dy/2` truncating).
- Ring scans (`0x4555ab`, `0x455799`, `0x417a42`, `0x415fe9`) walk hex rings: step once in dir 4 to reach ring r, then 6 sides of r steps.

### 0.3 Structures (offsets verified at the cited instructions)

- **Creature** (pool `[[0x4bcb38]+0x1c]`): +0 alive byte, +3 player byte, +4 creature-type index (word), +0x38 serial (dword, re-used slots get a new one), +0x42 next creature inside the same house, +0x46 house it is inside, +0x4c walk-interrupt flags (word), +0x50 walk-interrupt data (dword). Flags byte +0: 8 = inside a house, 0x40 = hidden in a house (`0x412710 or byte [esi], 0x48`).
- **Human extension** `X = 0x412170(creature)`: X+0x24 soldier mode byte (commands 20/21 set 1/2: `0x42d569`, `0x42d579`), X+0x29 beer-ration icon count (drawn in the settler window `0x44e17a`..`0x44e1fc`), **CD = X+0x170** (creature data: life byte +0x12a range 0..200, need words +0x126/+0x128, equipment bits +0x138, own creature id +0x118), **T = X+0x174** (task object).
- **Task object T**: +0 creature id; +0x1c eight task slots of 0x1c bytes (top = last non-zero, `0x452bcb`): slot+0 task id, +8 state, +0x12/+0x14 target cell (0x8ad0 = none, `0x452a28`), +0x18 dword argument (target creature id, house id, or a serial). T+0x100 mode (0 none, 1 path moving, 2 follow, 3 animation, 4 waiting; names at 0x4b54ec), T+0x106 animation id or wait units, T+0x10a/+0x10c animation target cell (`0x452c10`), T+0x110 saved target serial / house id.
- **Creature type** (array `[0x4bcf80]`, stride 0x1d4): +0x16e MasterJob, +0x18e MasterType bits (1 animal, 2 human, 4 male, 8 female, 16 child, 32 baby, 64 master, 128 soldier; CIF `MasterType`, parser `0x40295f`), +0x1c2 attack, +0x1c3 defence (`AttackDefense`, parser `0x40288e`), +0x1c4 attack radius, +0x1c5 observation radius (`AttackRange`, parser `0x402867`). For animal types the same area +0x1c0/+0x1c4 holds the AnimalFoodList pointer and count (`0x4026a0`..`0x4026b3`); the attack getters are only meaningful for humans.
- **House** (pool `[[0x4bcb54]]`): +0 flags (4 = under construction, 8 = finished, 0x20 = defence mode on), +1 owner player, +2 house type, +6 id, +8 serial, +0xc position (x,y words), +0x1c twelve occupant slots of 4 bytes (role byte, ?, creature id word), +0x50 head of the inside list, +0x52 condition (hit points), +0x64 overlay flags (bits 4..8 = fire stages), +0x74 civilian shot budget.
- **House type** (array `[0x4bcf84]`, stride 0x6b8; parser base `esi = type+0xe0`): +0x48 `State` bits (`0x403eb8`), +0x64/+0x68 `EntryPoint`, +0xb8 build steps, +0xfc `Ruin`, +0x1ba `ConstructionSet` (`0x403ad1`), **+0x1bc `ExplorationRadius`, default 25** (`0x403c85`, default `0x4039a5 mov word [esi+0xdc], 0x19`).

### 0.4 Getters

| Getter | Returns | Address |
|---|---|---|
| attack | type+0x1c2, **or 10 if that is 0** | `0x412133` (`0x412151 add ax, 0xa`) |
| defence | type+0x1c3 (0 if absent) | `0x412156` |
| attack radius | type+0x1c4 | `0x4120ff` |
| observation radius | type+0x1c5 | `0x412119` |
| is human | MasterType & 2 | `0x41201b` |
| is animal | MasterType & 1 | `0x41203b` |
| is adult | (MasterType & 0x30) == 0 (not child, not baby) | `0x412099` |
| is ranged | soldier and MasterJob in {40, 44, 79..81} | `0x402fb1` |
| player's tribe | word [0x4bce17 + player*0x33] (0 Viking .. 3 Eskimo, 4 Indian) | `0x412cf0` |

### 0.5 Hostility

- Attitude table: diplomacy manager `[0x4bcb60]`, record of player a at `[mgr + 4 + a*4]`, attitude of a toward b at `rec(a)+0x194+b*4`, range 0..100, -1 = none.
- `0x41c0fa(a,b)`: a==b -> 3; -1 -> -1; att >= 70 -> 2 friendly; att > 30 -> 1 neutral; else 0 hostile.
- **`0x41c270(a,b)` "a is hostile to b"** = a != b and category 0 (att <= 30).
- `0x41c1f9(a,b,delta)` adds delta to att(a->b), clamped 0..100 (`0x41c22c`..`0x41c23b`).
- Canonical values `0x41c251`: hostile 30, neutral 50, friendly 70.

### 0.6 Randomness

- Simulation RNG `0x41be55` -> `0x48d600`, state at `[[0x4bcb58]+0x14]`: Park-Miller minimal standard, `state = state * 16807 mod (2^31 - 1)` (the shifts/adds build 16807, verified), returns the new state.
- Visual RNG `0x464246(n)` -> `0x48d680`, state at 0x4bdfa8 (same generator).
- **No RNG call anywhere on the fire -> fly -> impact -> damage path** (0x431646, 0x431808, 0x43192e, 0x45b101, 0x45bd1c, 0x41a723, 0x41a569 contain none). The only combat-adjacent RNG is the idle soldier's 1-in-4 "spread out from a shared cell" check (`0x45917e call 0x41be55; test al, 3`). (Creature-data init also rolls the starting need values, `0x45a0cb`..`0x45a0e8`: +0x126 = 3000 + rand, +0x128 = rand mod 2000 + base; life always starts at 200.)

## 1. Data

### 1.1 Soldier values (CIF `creatures.cif` / `z_creature_descriptions.cif`, identical; manual 16.2 agrees for the nine Viking types)

| Type | MasterJob | Attack | Defence | Attack radius | Observation radius |
|---|---|---|---|---|---|
| archer_a (Archer I) | 79 | 15 | 20 | 8 | 12 |
| archer_b (Archer II) | 80 | 25 | 20 | 12 | 12 |
| archer_c (Archer III) | 81 | 35 | 20 | 18 | 12 |
| soldier_a (Swordsman I) | 82 | 50 | 50 | 1 | 12 |
| soldier_b | 83 | 60 | 55 | 1 | 12 |
| soldier_c | 84 | 70 | 60 | 1 | 12 |
| spearman_a | 85 | 20 | 30 | 2 | 12 |
| spearman_b | 86 | 25 | 30 | 2 | 12 |
| spearman_c | 87 | 30 | 30 | 2 | 12 |
| indian archer | 40 | 20 | 15 | 12 | 12 |
| indian soldier | 41 | 60 | 30 | 1 | 12 |
| indian spearman | 42 | 20 | 20 | 2 | 12 |
| escimo spearman | 43 | 25 | 30 | 2 | 12 |
| escimo archer | 44 | 1 | 20 | 8 | 12 |

- The "28 entries" of AttackDefense/AttackRange are these 14 human types x 2 lines. **No animal has them.** Animals and civilians therefore have attack 10 (getter default) and defence 0.
- The first AttackRange number is the attack radius, the second the observation radius (manual 14.6.8.4.3-4 "Attack radius" / "Observation radius"; GUI text `ongame_misc_eng.sal` rows 315 "Attack radius", 316 "Guard range"). **Archer reach 8 / 12 / 18 is confirmed** (CIF, manual 16.2, and the code reads +0x1c4 as the engagement radius, section 3).

### 1.2 Attack animations (`z_animation_descriptions.cif`; all Speed 12 = 1 tick per frame)

| Animation (E variant) | Frames | Event frame -> id | Effect |
|---|---|---|---|
| BaseCharacter_Attack_Archer | 26 | 8 -> 135 | fire arrow |
| BaseCharacter_Attack_Archer_Indianer | 41 | 14 -> 135 | fire arrow |
| BaseCharacter_Attack_SnowBall_Eskimo | 39 | 23 -> 135 | fire (harmless, 2.3) |
| BaseCharacter_Attack_Infantry | 11 | 9 -> 134 | melee hit |
| BaseCharacter_Attack_Infantry_Indianer | 16 | 11 -> 134 | melee hit |
| BaseCharacter_Attack_Pikeman (and _Eskimo/_Indianer) | 9 / 17 | 2 -> 136 | melee hit |
| BaseCharacter_Work_SpearThrow (hunter) | 57 | 12 -> 126 | throw spear |

CIF lines (animation descriptions file): Attack_Archer 6593, Attack_Infantry 5921, Attack_Pikeman 6079, Work_SpearThrow 1606, Attack_Archer_Indianer 7760, Attack_SnowBall_Eskimo 10749.

- Event 101 = play EventSound. Ids 120..140 go through `0x41418b`: index table `0x414317` / jump table `0x4142bf` maps **126 -> case 7, 134 -> 15, 135 -> 16, 136 -> 17** of the event handler `0x45ae9e` (jump table `0x45b65b`). The handler runs only while T's mode is 3 (animation) (`0x45aeb8`).
- So an archer's shot cycle is the 26-tick attack animation with the arrow leaving at tick 8 (verified data + stepper; the few ticks of task bookkeeping between cycles are inferred).

## 2. Projectiles

### 2.1 They are particles

- Particle manager: global `[0x4bd074]`, built at `0x430c7f`; pool of 0x1f4 = **500 slots of 0x60 bytes** (`0x430cb8`/`0x430cba`). Libraries: `particles_packed` (+0x20), `particles_birds_packed` (+0x24).
- `0x43158b(type)` allocates: **type 0 (projectile) is refused when 100 are alive** (`0x431598 cmp dword [esi+4], 0x64`), type 200 has its own cap of 200. Counts per type at manager+4+type*4.
- Type 0 = projectile, type 1 = the love-heart stream (`0x431bc1`, used by Have_Sex_At_Home `0x459cbb`), types 2..5 = birds/fish (updated with millisecond deltas in `0x430e4e`). **Projectiles update once per logic tick**: main tick `0x41b252 call 0x430dfb` -> type 0 -> `0x431808`.

### 2.2 Firing: `0x431646(shooter_id, tx, ty, kind)`

Callers: **only** `0x45b356` (animation event 135, kind 2 = arrow, and event 126 with kind 0 = hunter spear via `0x45b0d4 push 0 / jmp 0x45b342`) and `0x4598e8` (Civil_defense, kind 2).

1. Allocate a type-0 particle. **If none is free: apply the impact immediately** (`0x43166a call 0x43192e`) and return false; such a shot cannot miss through flight time.
2. Record shooter id (+0xc), shooter serial (+0xe = creature+0x38), target cell (+4,+6), kind (+0x10).
3. Start = world position of the shooter's cell, end = world position of the target cell (`0x43234e`).
4. Heights: `z0 = (-H(shooter cell) - 24) / view[0x70]`, `z1 = -H(target cell) / view[0x70]` where H = `0x40befb(terrain height byte 0x41ce00(x,y))` and view = `[[0x4bd834]]` (verified arithmetic; reading 24 as "24 screen pixels above the ground" is inferred).
5. `d = 0x423e23(shooter cell, target cell)` (hex cells).
6. Flight time in ticks and arc height:

| kind | ticks `+0xa` | arc `+0x48` | sprite frames |
|---|---|---|---|
| 2 (arrow) | `floor(2*d/3) + 1` | `0.15*d + 0.3` | particles 56..87 |
| other (0 = hunter spear) | `2*d + 3` | `0.6*d + 0.3` | particles 0..31 |

   Then `ticks = max(ticks, 3)` (`0x4317e9`). Constants: 0.15 at 0x4a56f8, 0.6 at 0x4a56f0, 0.3 at 0x4a56e8, 24.0 at 0x4a56d8. Examples for arrows: d=8 -> 6 ticks, d=12 -> 9, d=18 -> 13, d=20 -> 14.

### 2.3 Flight: `0x431808` per tick

- `n += 1`; `t = n / ticks`; `x = x0 + (x1-x0)t`, `y = y0 + (y1-y0)t`, `z = z0 + (z1-z0)t + ((2t-1)^2 - 1) * arc` (0.5 at 0x4a53f0, 1.0 at 0x4a53d8). The parabola term is 0 at both ends and `-arc` at mid-flight; z is added to the screen-y of the drawn sprite (`0x43127f`..`0x431285`).
- Facing: angle of the last step (`0x432387`, atan2-style, wrapped to [-pi, pi]); drawn frame `= int(angle * 0.159155 * 32 + 47.5) mod 32`, **+56 if kind == 2** (`0x431533`..`0x43155c`). 32 directions.
- When `n >= ticks`: **if the shooter still exists with the same serial**, call the impact `0x43192e`; otherwise the projectile vanishes harmlessly (`0x4318d3`..`0x431903`). Then the particle is freed.
- **Eskimo arrows are harmless and look different:** the impact dispatches on kind first (`0x431946`: kind 0 -> hunter-spear branch `0x431b9a`; kind 2 -> arrow branch; any other kind -> nothing), and only inside the kind-2 branch `0x43197a`..`0x431984` returns if the shooter's tribe is 3. Eskimo hunters' spears (kind 0) still kill animals; the drawer `0x4314fd`..`0x43152c` draws such a projectile with `0x48ace0` instead of the arrow sprite. `0x412cf0` reads the tribe of the shooter's **owning player** (word `[0x4bce17 + player*0x33]`, valid 0..4), and `tribes.cif` TribeId 3 is the Eskimo tribe (eskimoes_* houses). So the rule is "arrows (kind 2, including refuge shots) of any unit owned by an Eskimo-tribe player do no damage", not a per-creature-type rule. (Eskimo AllowedJobs in tribes.cif include 43, the escimo spearman, but not 44, the escimo archer.)

### 2.4 Impact of an arrow (kind 2): `0x43192e`

Inputs: shooter, target cell. No randomness. Verified.

```
base_house_damage = attack(shooter) / 10            (integer)
for i in 0..6:                                       # 0x4319a1 .. 0x431af5
    p = target cell if i == 0 else neighbour(target cell, dir i-1)
    if i == 0:
        h = house at p (0x41e7c0, else 0x41e78d)
        if h and hostile(shooter.player, h.owner):    # 0x41c270
            alert(p, h.owner, shooter)                # 0x415fe9
            if not h.take_damage(shooter.player, base_house_damage):   # 0x41a723
                destroy house h (0x41833a(h, 1))
            return
    c = first creature at p that is human, adult, not shooter's player,
        and hostile(shooter.player, c.player)         # 0x415b8c
    if c and not animal(c):
        dmg = attack(shooter) * (100 - defence(c)) / 100
        if hostile(shooter.player, c.player):
            alert(p, c.player, shooter)
            c.take_damage(dmg, shooter.player)        # 0x45bd1c
            return
    if i == 0 and cell p holds a landscape object of Mode 90 ("milestone" = signpost,
       landscapedefs.cif) whose owner (bits 10..14 of the map word, 0x41eab1) is hostile:
        att(shooter.player -> owner) -= 100           # 0x41c1f9
        remove the signpost (0x41e25a)
        return
```

Consequences:
- **Aim point is a cell, not a creature.** The cell is the target's cell at the moment the attack was scheduled (section 3). If the target moved, the arrow can hit **any other hostile adult human** in that cell or the 6 around it (first found, cells in order: target, then directions 0..5, inferred E, SE, SW, W, NW, NE; within a cell, first in the occupant list). If none is there, **the arrow misses** and does nothing.
- **No friendly fire, no damage to children, babies or animals** (0x415b8c filters).
- Houses and signposts are only hit in the exact target cell.

Hunter spear (kind 0): impact -> `shooter.CD.0x45ae9e(8)` -> event case 8 -> `0x45b0d9`: the animal found at the target (`0x454ec7`) is killed outright (`0x411203(id, 1)`).

### 2.5 Damage to a creature: `0x45bd1c(amount, attacker_player)` on the victim's CD

1. **The victim's owner turns hostile to the attacker**: `att(victim.player -> attacker) -= 100` (`0x45bd40`).
2. amount 0 -> stop. If the victim's cell is on screen: minimap/screen marker `0x4406e8(x,y,2)` and a hit particle `0x431f55(x,y,0,-4,player)`.
3. `creature+0x40 = 12` (`0x4130ea`, a 12-tick hit timer; use not traced). Local player: `0x4353a2` (under-attack notice).
4. If `0x45a4c4()` and amount > 6: "ManHit" sound (`0x45bdd5`..`0x45bdee`).
5. **Life byte CD+0x12a -= amount, clamped 0..200** (`0x45a2ad`).
6. Life 0: death message 0x19 for the local player, kill counter `0x41c0c0(victim.player, attacker)`, `0x411203(id, 1)` removes the creature.
7. Survived and not a directly controlled unit (0x455147 false = a civilian): the victim gets **Civilian_Flight** (task 49, `0x413106`), and same-player civilians within rings 1..3 of it also flee (`0x416152`). Survived soldier asleep (task 24 on the stack): woken (`0x455973`, `0x414756`).

Every creature starts at full life 200 (creature-data init `0x45a0f3 mov byte [esi+0x12a], 0xc8`). Arrow damage examples: Archer I vs civilian 15/hit (14 hits); Archer III vs Swordsman I `35*50/100 = 17` (12 hits); civilian refuge shot (attack 10) vs Swordsman III `10*40/100 = 4`.

### 2.6 Call for help on every hit

`0x415fe9(cell, victim_player, attacker_id)`: rings 7..29 around the hit cell (`0x41600d` moves 6 cells out, then rings 7 to 29). Every creature of the victim's player there that is human, a soldier (MasterType 128), has Soldier_Guard (13) or Waiting (1) on its task stack and is not busy (`0x4130f1`) is ordered to attack the attacker (`0x455208` -> task 43). Rings 1..6 are not scanned by this routine (verified loop bounds; whether nearer soldiers are covered elsewhere is a melee-dimension question).

## 3. Archers in the field

All task names from the table at 0x4b4000 (stride 0x65); handlers from jump table `0x459f68` (dispatcher `0x456883`, `ebx` = T, `esi` = top slot, `edi` = creature).

- **Default task** for a soldier (`0x45abe3`..`0x45ac3c`): no workplace -> **Soldier_Guard (13)**; workplace that is a barracks -> Goto_Workhouse (33) and Stay_in_barracks (51); any other workplace -> **Guard_House (47)**.
- **Engagement radius = attack radius (type+0x1c4).** Soldier_Guard state 0 (`0x45916d`): `r = 0x4120ff()`; `0x4555ab(&cell, r)` finds a target; if found, stores the target cell in slot+0x12/+0x14, turns toward it (`0x45321e`) and moves to the attack state, which plays animation 2000 (the AnimationX attack set) at that cell (`0x458d41 push 0x7d0`). So Archer III engages at 18 cells even though its observation radius is 12.
- **Target choice `0x4555ab(&out, r)`** (verified):
  - r > 2 (all archers): `0x436ba5` pass 1 = **nearest hostile soldier** within hex distance <= r, else pass 2 = **nearest hostile adult** (women included, children and babies never). Candidates come from sector lists of the players the searcher is hostile to.
  - r <= 2 (swordsmen, spearmen): ring scan of rings 1..r; the first hostile soldier found wins immediately, otherwise the first hostile adult found.
- **Chasing.** If nothing is within attack radius and X+0x24 == 1, Soldier_Guard looks within the observation radius (`0x459218`) and walks toward the target. Soldier_Attack_Creature (43, ordered attacks) state 1 checks the specific target within rings 1..attack radius (`0x455799`); if out of range it follows the target with walk-interrupt flag 2 (`0x45943c`), which stops the walk as soon as the target is within attack radius (`0x412d4c`..`0x412da9`). "Goto position aggressive" (52) walks with flag 4: stop when any enemy is within attack radius (`0x412dae`..`0x412e05`).
- **Ordered attack target must be an adult human of a hostile player** (`0x45946f`..`0x4594ae`); animals cannot be attacked by soldiers, and neither can children.
- **Archer shot = attack animation; the arrow is aimed at the cell stored when the shot was decided** (slot+0x12/+0x14 copied into T+0x10a by `0x452c10`; the event handler reads it with `0x452ccc` and fires only if slot+0x12 != 0x8ad0, `0x45b32d`..`0x45b356`). With 8 ticks of draw before release plus `floor(2d/3)+1` ticks of flight, a target that walks away is missed unless another enemy stands in the 7-cell cluster.
- State ordering inside the attack tasks (validate -> in range? -> face -> animate -> re-validate) is read from the handlers; the exact state-advance mechanism after an animation ends is inferred.

## 4. Buildings as defensive positions

### 4.1 Which buildings

House `State` bits (house type +0x48): 8 storage, 16 well, 32 school, 64 barracks, 128 **defensible**. Defence code tests 0x80 (`0x41a11f`, `0x415d24`, `0x415ddd`, ...).

| House | State | ExplorationRadius (= shooting radius) | Archer inhabitants |
|---|---|---|---|
| stock_tent (supply tent) | 2 4 8 | 20 | 79 80 81 listed, but **not defensible** |
| stock_house (warehouse) | 2 4 8 128 | 15 | 79 80 81 |
| headquarter_house / _ship / _tent (main warehouse) | 2 4 8 128 | 15 | 79 80 81 |
| tower_house (defence tower) | 2 4 128 | 20 | 79 80 81 |
| barracks_house | 2 4 64 | 15 | none (not defensible) |
| maya_stock / eskimoes_stock / indians_stock | ... 8 128 ... | 15 | none |
| maya_tower / indians_tower / indians_war_tent | ... 128 ... | 20 | 79-81 (Maya) / 40 (Indian) |

### 4.2 Stationing archers (Guard_House, task 47)

- **Only ranged soldiers can be stationed, only in a State-128 house** (`0x415d09`..`0x415d56`: soldier -> house & 0x80 -> `0x402fb1` -> `0x419c75` accepts -> set workplace). Swordsmen and spearmen cannot.
- **Capacity = the house's worker slots.** `0x419c75(creature)` for an archer and a tower/warehouse (not school, not barracks, job not 17/60 and not 55/11) takes the last branch: `0x40412d` = house type State&2 and the job is in its `Inhabitant` list (type+0x4c, up to 10 words), then `0x418907` = number of occupant slots with role bit 8 (workers), excluding this creature, compared with house type +0x60 (`0x418926`); accepted only while `count < type+0x60`. The set-workplace routine `0x41334c` then gives the archer occupant role 8 (`0x413474 mov byte [ebp-4], 8`, after the same `0x418907` check; carriers in a storage house take the same branch, `0x413426`..`0x41342f` -> `0x413460`), so the cap binds. type+0x60 is written by the parser branch at `0x403f00` (default 1 at `0x4039c0`), whose keyword chunk decodes as "work", i.e. `NumberOfWorkers`. So **a defence tower holds 3 archers, a warehouse or main warehouse 5 workers in total, shared between carriers (jobs 60/17) and archers** (houses.cif). Verified code; the keyword-to-field link is medium confidence.
- Guard_House (`0x45925e`): state 0 -> Goto_Workhouse (`0x456ca0 push 0x21`), the archer enters the building.
- State 1 (`0x4592e0`): `r = house type +0x1bc` = the house's **ExplorationRadius** (`0x45931b`); `0x4555ab(&cell, r)` from the archer's own cell; found -> play attack animation 2000 at the target cell (`0x459504` -> `0x458d41`); the normal event 135 fires the arrow with the archer's own attack. None -> wait 4 units = **48 ticks** (`0x459347 push 4` -> `0x452dbb`) and scan again.
- **The archer's own AttackRange is not used inside a building**: Archer I reaches 20 cells from a tower, 15 from a warehouse; Archer III too (not 18).
- State 2 (`0x459273`): if need word CD+0x128 < 2500 or CD+0x126 < 2500 (0x9c4), the archer drops the post (`0x452b1a`); if +0x126 is the low one he sends message 0x12. Otherwise back to state 1. (Which needs these are belongs to the needs dimension.)

### 4.3 Defence mode, the alarm bell

- GUI button "Toggle defence mode" (`ongame_misc_eng.sal` row 322; manual 14.6.6.6) sends command 0x23 (`0x44a894`) and plays `Jingle_CivilDefense` (`0x44a8a2`). Command executor `0x42ceb2` case 35 -> `0x41a10c`.
- `0x41a10c`: only for **finished State-128 houses**. If house flag 0x20 is set: all-clear (below), else alarm `0x417a42(house, 1)`; then flag 0x20 is toggled. (Set-only and clear-only variants `0x41a14e`, `0x41a180` exist for other callers.)
- **Alarm `0x417a42(house, on=1)`**: centre = the house's entry cell (`0x418a7a` = house position + EntryPoint). Scans the centre cell and **rings 1..29**, only cells whose `0x41c911` value equals the centre's. `0x41c911(cell)` = byte `[0x4bd050][y*map_width + x]`, a connected-area map built by `0x42210b`: cleared to 0xfe, then each unlabelled cell is classed from the terrain flags of its 6 surrounding triangles (any flag 4 -> class 0, all flag 2 -> class 1, otherwise 0xff), flood-filled with a new area number, and areas under 10 cells are erased to 0xff (`0x4222ae cmp ..., 0xa`). So **only civilians standing on the same connected area (in effect the same land mass) as the door hear the bell**; a river or sea between them blocks it even within 29 rings. (Terrain flag meanings 2/4 are inferred.) Every creature there that is human, of the house owner's player, **not a directly controlled unit** (0x455147 false: civilians of any age and sex; soldiers and scouts are skipped) and not already in Civil_defense gets `0x455854(house)`: tasks cleared, T+0x110 = house id, push **Civil_defense (14)** with the house serial.
- The refuge is **the building whose bell was rung**, not the nearest refuge.
- Right-clicking a civilian onto a State-128 house whose defence mode is on also sends it in (`0x415dd6`..`0x415df4`).
- Barracks never ring (`0x417a83 call 0x419e3d` aborts for a barracks).

### 4.4 Civilians shooting from a refuge (Civil_defense, task 14, `0x459852`)

- State 1 (`0x459909`): walk to the refuge's entry cell (T+0x104 = 1, inferred "enter on arrival").
- State 2 (`0x459885`), inside: if `house+0x74 > 0` and `0x4555ab(&cell, house type +0x1bc)` finds a target, **fire an arrow directly** (`0x431646(self, cell, kind 2)`, no animation) and `house+0x74 -= 1` (`0x41a84d`). Then wait 4 units = 48 ticks (`0x4598f4`) and repeat.
- **Budget:** every finished house's update sets `+0x74 = 2` (`0x4197bf`), and house updates run every 12 ticks (`0x41b1d7`). So **a refuge fires at most 2 civilian arrows per 12 ticks, however many civilians are inside**; each civilian tries at most once per 48 ticks.
- Damage of a civilian arrow uses the civilian's attack, i.e. the default **10**: `10 * (100 - def) / 100`.
- State 3 (`0x45986a`): compares CD+0x126 with 50 and can leave (path into the shared Follow code; needs dimension).
- This is the whole of "the more villagers inside, the stronger": more shooters, capped at 2 shots per 12 ticks per house. Range does not grow.

### 4.5 All-clear

- `0x41a10c` with flag 0x20 set calls `0x41a033`: every creature on the house's inside list leaves (`0x4118ab`: clear inside/hidden flags, +0x42/+0x46 = 0xffff, **task stack cleared**), so they resume normal life through the default task selection. Then `0x417a42(house, 0)` re-scans the area, but because the inside list was just emptied its reset branch (`0x41a066`) finds no one; civilians still walking toward the refuge keep their Civil_defense task. Neither the walk state (`0x459909`..`0x45995d`: checks only that the house exists and its serial matches slot+0x18) nor the shooting state (`0x459885`..`0x459904`) tests house flag 0x20, so **late arrivals enter and keep shooting with defence mode off** until something else clears their task (inferred from the absence of a test; needs an in-game check).
- Manual 14.6.6.6: "Sound the bells again to turn defence mode off again. The Vikings then go back to their normal tasks."

### 4.6 No building shoots by itself

- The only creators of projectiles are the occupant paths above (`0x431646` callers `0x45b356`, `0x4598e8`); no house code spawns one. A tower with nobody inside does nothing.

## 5. Attacking buildings

### 5.1 Ordering an attack on a house (Soldier_Attack_House, task 44, `0x459592`)

- Command case 15 (`0x42d4aa`) -> `0x4552ae(house)` pushes task 44 with the house id (refused while the unit sleeps).
- State 0 (`0x45967a`): house exists and its owner is hostile to the attacker; save the house serial; walk to the house's **entry cell** (`0x418a7a`, `0x45344b` path check, `0x452d4f`); the attack cell becomes the house position (house+0xc). **Ranged units walk with interrupt flag 0x10 and stop as soon as `distance(current cell, house position) < attack radius`** (`0x45956c`..`0x45958d`, check `0x412e93`..`0x412ef7`). Melee units walk to the door.
- State 1: face the house (`0x459050`). State 2 (`0x4595ab`): re-validate (exists, same serial, still hostile) and play animation 2000 at the house position (`0x459621 push 0x7d0`); loop.
- Any soldier type can attack a house; the manual's "swordsmen do plenty of damage to enemy buildings" (13.1.3) follows from attack/10.

### 5.2 Damage per hit

- **Melee hit (event 134/136, `0x45b101`)**: scans the attack cell then its 6 neighbours (offset table 0x4b582c = 100, 0, 1, 2, 3, 4, 5, where 100 = no step). In **each** cell, in order: hostile house (`0x41e78d` then `0x41e7c0`) -> house damage; else hostile adult human -> `attack*(100-def)/100`; else hostile signpost -> destroy it and continue with the next cell. First house or creature hit ends the swing.
- **Arrow**: section 2.4 (house only in the exact target cell).
- **House damage = `attack(attacker) / 10`** per hit (integer; computed before the loop, `0x45b136`..`0x45b144` and `0x43198a`..`0x43199e`): Archer I 1, Archer II 2, Archer III 3, Spearman 2/2/3, Swordsman 5/6/7, a civilian 1.
- `0x41a723(attacker_player, amount)`: **owner turns hostile** (`att(owner -> attacker) -= 100`), condition change `-amount`; on destruction the attacker's "houses destroyed" counter (`0x41c0dd`); statistics `0x45df84`. Return false = destroyed -> caller `0x41833a(house, 1)`.

### 5.3 Condition (house hit points)

- `0x41a569(delta)` on house+0x52: `new = cond + delta`; **`new <= 0` -> condition 0 and "destroyed"**; else clamp to `max`.
- **`max = 100 * word[0x4aa628 + 12 * ConstructionSet]`** (`0x40427b`). Table (12-byte records, first word): set 0 -> 4, 1 -> 5, 2 -> 6, 3 -> 7, 4 -> 10, 5 -> 4.

| ConstructionSet | Max condition | Houses (houses.cif) |
|---|---|---|
| 0 | 400 | tents incl. stock_tent, all Indian houses, maya_tower, maya_barrack |
| 1 | 500 | **tower_house, stock_house**, mines, smelter, mill, merchant ... |
| 2 | 600 | bakery, homes, school, weapon workshops, maya_stock ... |
| 3 | 700 | (none in houses.cif) |
| 4 | 1000 | **barracks_house, headquarter_* (main warehouse), temple** |
| 5 | 400 | Eskimo houses |

- Construction raises the condition: each build step adds `max / build_steps` (house type +0xb8) (`0x419428`..`0x419451`). Repair (Repair_house, task 8, constructors) adds **+20 per repair step** until `cond >= max` (`0x458243 push 0x14`).
- Example: a defence tower (500) needs 72 hits of a Swordsman III (7) or 167 Archer III arrows (3).

### 5.4 Visual damage: fire

- After every change to a finished house, `stage = min(5, (max - cond) * 6 / max)` and house+0x64 bits 4 .. 4+stage-1 are set (`0x41a5d6`..`0x41a63e`). houses.cif `Overlay 16|32|64|128|256 1 "fire"/"fire2"/"fire3"/"fire_big" x y 0` lines draw flames for each bit, so a building burns in up to 5 stages as it loses condition (16 at < 5/6 of max ... all 5 at < 1/6).
- **Fire is cosmetic**: no code found that lowers the condition over time or spreads it (the only negative callers of `0x41a569` are `0x41a723`).

### 5.5 Destruction: `0x41833a(house, 1)` -> `0x4184f4(1)`

1. Dust particles over the house sprite: `count = min(120, w * h / 200)` (`0x41858a`..`0x4185d3`).
2. Footprint removed from the map (`0x41a7d0`, `0x41e5bd`).
3. If the house was finished and has a `Ruin` (house type +0xfc): a ruin landscape object is placed at the house position (`0x418610`..`0x418621`); sound "BuildingDown" (0x4ab290).
4. Storage: its stock is deleted (`0x45d688`), **goods lost**.
5. **Occupants survive**: each of the 12 occupant slots loses this house as home/workplace (`0x412328(house, 0xff)`), and everyone inside is ejected with an empty task stack (`0x41a033`).
6. Message to the owner `0x45cf2b(owner, house, 0xff)`.

- **No capture.** The only write to a house's owner byte is in the constructor (`0x4183f5`); no code transfers a building.
- "Burn house" (`ongame_misc_eng.sal` row 321) is the owner's own demolish: command 46 (`0x42cf64`) -> `0x41833a(house, 1)`.

### 5.6 Signposts (Soldier_Attack_Milestone, task 45, `0x4594c5`)

- Target = a cell holding a landscape object of Mode 90 ("milestone", `Wegweiser` bobs). Walk there (archers with flag 0x10, stop within attack radius), attack animation at the cell; **one hostile hit removes it** (section 2.4 / 5.2). The attacker's own attitude toward the owner drops by 100 (`0x41c1f9(attacker, owner, -100)`; note the argument order differs from houses and creatures).

## 6. Barracks recruitment and kit

- Assigning a civilian man (not a carrier or scout) to a barracks (`0x415c1f`): his job and tasks are cleared and he gets **Stay_in_barracks (51)** with the barracks. Carriers and scouts become barracks workers instead, as the manual warns (13.2.2 note).
- Barracks command `0x415e03(house, creature, option)` (command cases 33/34 -> `0x42cf94`): requires the barracks and the creature inside it. Option table at 0x4ab0c8, 8 bytes: good1, good2, count1, count2, new MasterJob, required MasterJob (read by the GUI):

| Option (GUI row) | Cost from barracks stock | New job |
|---|---|---|
| 0 Archer I (339) | bow (21) x1 + tunic / Clothing B (15) x1 | 79 |
| 1 Archer II | Gold (11) x2 | 80 (from 79) |
| 2 Archer III | Gold x2 | 81 (from 80) |
| 3 Swordsman I | sword (22) x1 + iron armour (23) x1 | 82 |
| 4, 5 Swordsman II, III | Gold x2 | 83, 84 |
| 6 Spearsman I | spear (20) x1 + leather armour / Clothing A (14) x1 | 85 |
| 7, 8 Spearsman II, III | Gold x2 | 86, 87 |
| 9 Support with beer (348) | beer (26) x1 | none; sets equipment bit 8 (CD+0x138, `0x45b9fd(8,1)`) |
| 10 Release to civilian life (338) | none; returns bow+tunic / sword+iron armour / spear+leather armour to the stock (`0x415ecd`..`0x415f23`) and resets the job (`0x412945`) | civilian |
| 11 Leave barracks (349) | none; tasks cleared | unchanged |

- Stock check then consume: `0x419ae3(good) >= count` for both goods, else the command fails; `0x419990(good, count)` removes them (`0x415f57`..`0x415f9e`). Gold and beer are not returned on discharge (manual 14.6.8.5 note agrees).
- New job written to creature +6 and +8, then `0x412909`, `0x45c09d` (type change to the job's creature type, inferred).
- **No tribe swap at the barracks (2026-12-01) [V].** The new job is the table's +4 word as it stands: read at 0x415e88-0x415ea0 and written to +6 and +8 at 0x415fc3/0x415fc7. `0x412909` then sets the creature type from it through `0x402d1e(job)`. The tribe swap of every creation (`0x41102b`, jobs 79-87 to Inuit 43 or Native American 40/41/42; `docs/research/rendering/spec_heads.md` section 3) is not called here. In the original only the Vikings have a barracks, so no other tribe reaches this code. This engine gives the Inuit and Native Americans a barracks variant (`docs/JOB_SYSTEM.md`) and applies the creation swap to their recruits (`command_barracks`): in a Viking body they drew headless.
- Barracks stock (houses.cif): `Stock 0 <good> 100` for spear, leather armour, bow, tunic, sword, iron armour, Gold, beer; NumberOfWorkers 5 carriers; condition 1000; State 64 (cannot be defended, no archers, no alarm).

## 7. Contradictions with docs/GAME_RULES.md and the manual

| Claim | Source | What the exe does |
|---|---|---|
| "A defence tower shoots at enemies by itself" | GAME_RULES "Army and defence" (survival-test summary) | No building spawns projectiles; only occupants shoot (4.6). Manual 13.3 only says archers stationed there protect the area. |
| "farther and harder for each archer or villager inside" | GAME_RULES | Range is fixed at the house's ExplorationRadius (tower 20, warehouse/main warehouse 15). Strength = sum of individual shooters; civilians capped at 2 arrows per 12 ticks per house. |
| "sends every villager within earshot ... into the nearest one" | GAME_RULES | Into the building whose bell was rung; earshot = 29 hex rings from its entry cell, same area id; civilians only. |
| Supply tent as refuge | (none; manual 11.11.3.2 says it cannot be defended) | Agrees: stock_tent lacks State 128 although its Inhabitant list names archers. |
| "28 entries ... some animal types also carry AttackDefense" | task brief | 14 human types x 2 lines; no animals. |
| Manual 14.6.6.6 "only available for warehouses and main warehouses" | manual | The command handler `0x41a10c` accepts any finished State-128 house, which includes the defence tower. Whether the tower's building window shows the bell button was not checked (GUI side). |
| Archer reach 8/12/18 | survival-test | Confirmed in the field; inside buildings the house radius replaces it. |
| "Snowballs" as Eskimo ranged attack | (implied by the Eskimo archer type) | Projectiles from units of an Eskimo-tribe player do no damage at all (2.3). |

## 8. Implementation summary (what traditions needs)

- Projectile entity: shooter id+serial, target cell, kind, start/end world positions and heights, tick counter, `ticks = max(3, floor(2d/3)+1)` (arrow) or `max(3, 2d+3)` (spear), arc `0.15d+0.3` / `0.6d+0.3`, parabola `((2t-1)^2-1)*arc`, 32-direction sprite from particles 56..87 / 0..31; cap 100 alive, instant impact when full; no damage if the shooter died; impact as in 2.4.
- Damage: creature `attack*(100-def)/100` on a 0..200 life byte; house `attack/10` on condition `100*ConstructionSetBase`; signpost one hit. Attack defaults to 10.
- Targeting: radius from AttackRange[0] in the field, ExplorationRadius in buildings; nearest hostile soldier first, then nearest hostile adult.
- Refuges: State-128 finished houses; alarm 29 rings on the same connected area; civilian shots 2 per 12 ticks per house, each civilian once per 48 ticks; all-clear ejects occupants.
- Stationed archers: up to NumberOfWorkers per house (tower 3, warehouse 5 shared with carriers); scan every 48 ticks within the house's ExplorationRadius.
- Buildings: fire overlay stages, destruction with ruin, stock loss, occupants ejected; repair +20 per step.

## 9. Open questions, checks and in-game observations

### 9.1 Checks done after the first draft

- **Only occupants create projectiles; only projectiles and melee swings damage creatures.** Callers of `0x431646` (fire): `0x45b356` (animation events 135 and 126) and `0x4598e8` (Civil_defense). Callers of `0x45bd1c` (creature damage): `0x431b71` (arrow impact) and `0x45b323` (melee swing). All four call sites are in creature code (the arrow impact, the creature-task dispatcher and the animation event handler), so no house code calls them directly. Verified for direct calls; calls through function pointers cannot be excluded by a grep.
- **Clock:** `[0x4a5338]` is the import slot of WINMM.dll!timeGetTime. Verified.
- **Wait countdown:** decremented once per sim step at `0x413ea4`. Verified (section 0.1).
- **Alarm area id:** connected-area map, section 4.3. Verified structure; terrain-flag meaning inferred.
- **Stationing capacity:** NumberOfWorkers slots, section 4.2.
- **Occupants as targets:** entering (`0x4126d6` -> `0x412710 or byte [esi], 0x48`, then `0x419f73` links the creature into house+0x50) does **not** unlink its map object from the cell or sector lists, and neither target search (`0x436ba5` sector scan, the ring scan inside `0x4555ab`, nor the impact search `0x415b8c`) tests creature flag 0x40. So **occupants can be selected as targets**. But `0x4126d6` only lets a creature enter when `0x41e7c0` on its own cell returns a finished house, so an occupant stands on a house cell, and:
  - an arrow aimed at that cell checks the house first (i == 0) and, the house being hostile to the shooter, **damages the building and stops**;
  - a melee swing checks for a house first in every one of its 7 cells, so it also **hits the building**;
  - only an arrow aimed at a neighbouring non-house cell can reach an occupant through the neighbour spill (i >= 1 has no house check).
  Inferred conclusion: occupants are shielded in practice, and enemies that pick them as targets batter the building instead. Not settled: whether the map object is moved elsewhere during the walk in (`0x41452a` path). Medium-low confidence.

### 9.2 Open questions and the observation that would settle each

| Question | Why it matters | Observation |
|---|---|---|
| Are archers and civilians inside a building hittable? (9.1) | Whether refuges protect their occupants | Ring a warehouse bell with civilians inside, attack the door area with an enemy archer, watch the civilians' condition bars / deaths. |
| Real-time length of a step at each game speed (`[esi+0xc]`) | Converting tick timings to seconds | Time a 26-frame archer volley cycle at speeds 1 and max with a stopwatch: expect about 26 x 83 ms = 2.2 s plus bookkeeping at speed 1. |
| Exact steps between two archer shots (task bookkeeping after the animation) | Rate of fire | Count shots of one Archer I against a stationary target over 60 s. |
| Meaning of soldier mode X+0x24 (commands 20/21, "Toggle ..." in the soldier window) and its default | Whether idle soldiers chase within the observation radius | Toggle the soldier mode button and watch whether a guard walks toward an enemy at 10 cells. |
| What need words CD+0x126 / +0x128 are (guard post left below 2500, refuge left below 50) | When archers abandon towers and civilians leave refuges | Let a stationed archer starve/tire and watch when he leaves; compare with the need bars. |
| Whether the hit particle `0x431f55` is the "splat" frames 140..156 | Visual fidelity only | Watch a hit. |
| Civilians still walking to a refuge when the all-clear sounds (code suggests they enter and keep shooting, 4.5) | Edge case | Ring and immediately un-ring; watch the late arrivals. |
| `0x423eda` direction order for odd rows is from a partial read | Arrow cluster order only (which of two equally placed enemies is hit) | Low priority; re-read `0x423eda`. |
| Use of the beer ration (X+0x29, equipment bit 8) in combat | Possibly a heal or morale effect | Belongs to the needs/melee dimensions; compare a beer-supported and an unsupported soldier's life after equal hits. |

## 10. Cross-dimension leads

- Melee: the event handler cases 15/17 (`0x45b101`) are the swordsman/spearman hits, same damage formula and 7-cell scan; Soldier_Guard/Attack_Creature handlers at `0x4590f2`/`0x45934e`; help call `0x415fe9` (rings 7..29) and civilian panic `0x416152` (rings 1..3).
- Life/needs: CD+0x12a life 0..200, CD+0x126/+0x128 needs with the 2500 guard-post threshold and 50 in Civil_defense; beer bit 8 in CD+0x138 and X+0x29.
- AI/diplomacy: attitude table `rec(a)+0x194+b*4`, thresholds 30/70, every hit sets the victim's owner hostile.
- Hunting: hunter spear = projectile kind 0 (`2d+3` ticks) and kills the animal on landing.
