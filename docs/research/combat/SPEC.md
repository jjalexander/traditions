# Cultures (2000) combat system: implementation spec for traditions

This is the authoritative synthesis of six research reports and six skeptic verifications, all in this
directory: data.md, damage.md, behaviour.md, ranged.md, orders.md, animation.md and their `*_verify.md`
files. The sources are Cultures.exe Build 227 (GOG) read statically, the installed CIF data and the
manual. Nothing here was run, and nothing from the installation belongs in the repository.

**Corrections:** [remaining_mechanics.md](remaining_mechanics.md) overturns parts of sections 3.1-3.3,
3.12, 4, 5.1 and 6.2 (success pops lead to the idle selector, the idle cycle, right-clicks, buildings).
Where they differ, it wins. `ring.md`, `status.md`, `mode2.md` are in `../interface/` (prefixed
`settler_window_`), `spec_heart.md` in `../rendering/`.

## Evidence tags

| Tag | Meaning |
|---|---|
| **[V]** | Read in Cultures.exe at the cited address and confirmed by a skeptic. |
| **[V1]** | Read by one researcher with no skeptic verdict. Treat it as probably right, not proven. |
| **[D]** | Installed CIF data. |
| **[M p.N]** | Manual. Page numbers are the printed **footers**, so the soldier table is p.54, not p.53. GAME_RULES.md's "p.70-71" for that table is wrong. |
| **[I]** | Inferred from code structure. |
| **[P]** | **Provisional.** Section 7 says what settles it. |
| **[R→]** | A refuted claim, with its correction applied. |

## Timing convention

- **Tick.** One original world tick lasts 83 ms: 0x53 at 0x41b7b4 [V], and the probe measured 83.00 ms.
  - The engine keeps `ORIGINAL_TICK_SECONDS = 0.083` and `original_ticks_to_seconds` (production.odin).
  - Every duration below is given as original ticks and real seconds at x1.
  - The engine does not emulate the tick. Durations count down in 1/60 s steps and carry the remainder,
    and periodic gates become timers with the same period (docs/ODIN_FOUNDATION.md).
- **Game second.** One "game second" is 12 ticks = 0.996 s (time display 0x41b7f2 [V]). An AI "minute"
  in a mission script is 720 ticks = 59.76 s (imul 0x2d0 at 0x42979e/0x429939 [V]).
- **Speed.** The game speed is the number of ticks per 83 ms window ([game+0xc]; values
  0/1/2/5/10/20/50/100/250/500/1000, 0x41b3f8 [V]). The engine's speed multiplier already covers it.
- **Phase order inside one tick** [V, 0x41b13b loop; ranged verify C1]:
  1. Creatures, in table order. Each creature runs its needs (every 180 ticks), then its animation step
     (0x413d74), then its brain or task interpreter (0x45a4e4).
  2. Houses, on tick % 12 == 0 (0x41b1d7 → 0x41b771).
  3. The landscape one-shot animator (0x41b200).
  4. Projectiles (0x41b252 → 0x430dfb).

  The engine should keep this order inside the step in which these timers fire, because the results
  depend on it. For example, an arrow fired in tick L is first advanced in tick L and lands in tick
  L + flight − 1.

---

## 1. Data model

### 1.1 Creature-type combat fields

The creature-type record is 0x1d4 bytes, in a table at `[0x4bcf80]`. CIF sources are
`data_v/ve_graphics/creatures/z_creature_descriptions.cif` and creatures.cif, which are identical [D].

| CIF line | Offset | Getter | Meaning | Default |
|---|---|---|---|---|
| `AttackDefense A D` | +0x1c2 byte A, +0x1c3 byte D | 0x412133 (A), 0x412156 (D) | Attack and defence (percent damage reduction) | **A = 0 reads as 10** (0x412133 adds 10 when the byte is 0); D = 0 [V] |
| `AttackRange R G` | +0x1c4 byte R, +0x1c5 byte G | 0x4120ff (R), 0x412119 (G) | R = attack radius, G = guard (observation) radius, in hex cells (`cell_steps`). GUI texts 315 "Attack radius" and 316 "Guard range" | 0 [V] |
| `MasterType` | +0x18e | | bit 1 (2) human, bit 2 (4) male, bit 4 (16) child, bit 5 (32) baby, bit 7 (128) soldier; bit 0 (1) animal, tested by 0x41203b; it voids a cell for hits (0x415b8c) | [V] |
| `WalkOn` | +0x164 | 0x455147 | Bit 0x100 marks a "directly controlled unit" (soldiers and scout_trainee). It decides between flee and wake, the bell filter, attack-order eligibility and group-move eligibility | [V] |
| `MasterJob` | | 0x402fb1 / 0x402fdf / 0x403003 / 0x40303e | Soldier class and rank are hard-coded on the job number (table below) | [V] |
| `AnimationX ... 2000` | slot 2000 | 0x452c10(0x7d0) | The type's primary action. For soldiers this is the attack set, one animation per direction E SE SW W NW NE | [V][D] |
| `Corpse` | +0x1d0 | | Body landscape left on death. Animals only; humans leave `human_skeleton_NN` | [V] |

- **Animal union.** For animals, +0x1c0..+0x1c5 hold the AnimalFoodList pointer and count (0x402695).
  Their "attack and defence" bytes are garbage, and no combat path ever reads them, because every target
  filter requires a human [V].
- **Combat types.** Exactly **14 types carry combat values, all soldiers** (MasterType 2|4|128) [D, V]:

| Type | MasterJob | Attack/Def | R / G | Class, rank |
|---|---|---|---|---|
| Archer I / II / III | 79 / 80 / 81 | 15/20, 25/20, 35/20 | 8/12, 12/12, 18/12 | archer 0 / 1 / 2 |
| Swordsman I / II / III | 82 / 83 / 84 | 50/50, 60/55, 70/60 | 1/12 | swordsman 0 / 1 / 2 |
| Spearman I / II / III | 85 / 86 / 87 | 20/30, 25/30, 30/30 | 2/12 | spearman 0 / 1 / 2 |
| Indian archer | 40 | 20/15 | 12/12 | archer, rank 0 |
| Indian soldier | 41 | 60/30 | 1/12 | no class (double-click ignores it), rank 0 |
| Indian spearman | 42 | 20/20 | 2/12 | no class, rank 0 |
| Eskimo spearman | 43 | 25/30 | 2/12 | not in the spearman class; rank 1 (0x40303e) |
| Eskimo archer | 44 | 1/20 | 8/12 | archer, rank 0 |

- **Classes** [V]:
  - archer = soldier bit set and job in {40, 44, 79..81};
  - swordsman = 82..84;
  - spearman = 85..87.
- **Rank sign.** The rank sign overlay is the tribe's `OverlayRange` entry rank + 9 (0x45c0d9).
- **Everyone else attacks with 10 and defends with 0.** This covers civilians, women and scouts.

### 1.2 Per-creature combat state

| State | Original | Type and range | Notes |
|---|---|---|---|
| **life** | byte CreatureData+0x12a; CreatureData = humanrec+0x170 via 0x412f1f | 0..200, starts at 200 (0x45a0f3) | Humans only (0x412170 returns 0 for non-humans). Only writer: 0x45a2ad(delta) = clamp(life+delta, 0, 200), which returns death at 0. Its four callers are regen (+2), starvation (−1), a blow (−dmg) and the AI top-up (+10) [V] |
| food, rest | words +0x126, +0x128 | 0..10000 | Gate regeneration and garrison duty. Eat +5000, sleep +5000 [V] |
| stance | ext byte +0x24 | 1 or 2, set to 1 at creation (0x416500) | Commands 20/21 write 1/2, but **no UI button or key reaches them** (orders C4 [V]), so in practice it is always 1 |
| hit dip timer | word creature+0x40 | set to 12 on a damaging hit, −1 per tick | Visual only (§6.4) |
| serial | dword creature+0x38 | | Lets an arrow or chase notice that its target slot was reused |
| task stack | 8 slots; brain+0x100 holds the last popped code; runner+0x104 is the task mode (3 = playing a task animation) | | §3 |
| captured hit cell | taskobj+0x10a/+0x10c, from task slot +0x12/+0x14 | cell | Copied when the attack animation is requested (0x452ccc). **The blow resolves against this cell, not the target id** [V] |
| equipment bit 8 | CD+0x138 | | "Supported with beer" (barracks option 9). Combat effect unknown [P] |

### 1.3 Relations (diplomacy)

- **Storage** [V]. `rel[a][b]` = dword `[P(a)+0x194+4b]`, a's attitude toward b, for players 0..5 only.
  The valid range is 0..100, with −1 for an empty slot.
- **Category** 0x41c0fa(a, b) [V]:

  | Value | Result |
  |---|---|
  | a == b | 3 |
  | b invalid (≥ 6 or inactive) | −1 |
  | ≥ 70 (0x46) | 2, friend |
  | 31..69 | 1, neutral |
  | ≤ 30 (0x1e) | 0, enemy |

- **isHostile(a, b)** = a ≠ b and category(a, b) == 0 (0x41c270) [V]. Combat always asks the attacker's own
  view. Player 255 (critters) is never hostile and never hostile-to: its category is −1.
- **Initial values** (0x41be60, run before SetDiplomacy) [V]:
  - self 100;
  - active player 50;
  - empty slot −1;
  - **30 between a kind-1 and a kind-2 player**. Kind 1 is written for the single-player human, and kind 2
    for lobby AI. Who writes the kind for single-player AI is unknown, and kinds 3 and 4 exist **[P]**.
- **SetDiplomacy a b v** sets rel[a][b] = v, one direction only, with no clamp (0x42884c → 0x41c14e) [V].
  Missions use only 30, 50 and 70 (238 lines in 34 files) [D].
- **Adjust** 0x41c1f9(a, b, delta) clamps the result to 0..100 [V].
  - Every hit on a creature or house runs `rel[victim_owner][attacker_owner] −= 100`. This makes the struck
    side hostile, and it happens **even for 0 damage** (0x45bd38, 0x41a737) [V; M p.34].
  - Nothing ever drifts relations back up except tribute, AI ChangeDiplomacy, goal results and the
    player's own buttons.
- **Set** 0x41c14e: when the category changes, it notifies the AI (0x45de1f, which feeds
  `AI_SetCondition_OnDiplomacyChange`) and may post message 26 (lib0 170, 3000 ms) [V].
- **Player buttons** post order 0x36 with value 30, 50 or 70 (0x4383a1) [V].
- **Tribute payment** (0x436145) [V]:
  - rel[arg2][arg1] is set to 50 (level 1) or 70 (level 2) unconditionally, which can lower an existing 70+;
  - rel[arg1][arg2] is raised to 50 (level 1, if enemy) or 70 (level 2, if enemy or neutral).
  - Which argument is the payer is unresolved **[P]**.

### 1.4 House combat fields

The house-type record is 0x6b8 bytes at `[0x4bcf84]`. houses.cif has **no** attack, range or garrison
field (keyword table 0x4aa678) [V].

| Field | Offset | Combat use |
|---|---|---|
| `State` bit 128 | type+0x48 & 0x80 | Defensible: may station archers, ring the alarm bell, and shelter and shoot. Houses with it: tower_house, stock_house, the 3 HQs, maya_stock, maya_barrack, maya_tower, eskimoes_stock, eskimoes_barracks, indians_stock, indians_war_tent, indians_tower. **stock_tent and the Viking barracks_house lack it** [V][D] |
| `State` bit 64 | barracks | The alarm aborts (0x419e3d tests built and type bit 0x40); its occupants never fight |
| `ExplorationRadius` | type+0x1bc (parser 'expr' 0x403c85; default 25 at 0x4039a5) | **Shooting radius for every occupant**, archers included: tower 20, stock_tent 20, indians_war_tent and towers 20, stock_house/HQ/barracks 15 [V][D] |
| `NumberOfWorkers` | type+0x60 (default 1) | Archer capacity, counted as role-8 slots and shared with carriers in storage houses: tower 3, warehouse/HQ 5 [V1 code; keyword link medium] |
| `ConstructionSet` | → max condition | max = 100 × word[0x4aa628 + 12·set], giving sets 0..5 = 400/500/600/700/1000/400 (0x40427b) [V] |
| `Ruin` | type+0xfc | Ruin landscape placed on destruction |
| `Overlay 16..256 ... "fire*"` | | Damage-stage flames (§4.6) |

**Per-house instance state:**

| Field | Contents |
|---|---|
| word +0x52 | condition (hit points) |
| byte +0x74 | civilian shot budget |
| flag +0x20 | defence mode (alarm on) |
| flag 8 | finished |
| +0x64 bits 4..8 | damage stage |
| 12 occupant slots | occupants |

### 1.5 Goods for the soldier kit

These are barracks table rows at 0x4ab0c8, 8 bytes each: [g1, g2, n1, n2, job_out, job_in] [V]. Goods ids
are from goods.cif `Type`.

| Option | GUI text | Cost | Result |
|---|---|---|---|
| 0 | 339 Archer I | bow 21 + tunic (Clothing B) 15 | job 79 |
| 1 / 2 | Archer II / III | Gold 11 ×2 | 80 / 81 |
| 3 | Swordsman I | sword 22 + iron armour 23 | 82 |
| 4 / 5 | Swordsman II / III | Gold ×2 | 83 / 84 |
| 6 | Spearman I | spear 20 + leather armour (Clothing A) 14 | 85 |
| 7 / 8 | Spearman II / III | Gold ×2 | 86 / 87 |
| 9 | 348 Support with beer | beer 26 ×1 | sets equipment bit 8 |
| 10 | 338 Release | free | returns the rank-I weapon and armour for any of 79..87 (no gold, no beer); job reset |
| 11 | 349 Leave barracks | free | task stack cleared |

- **Preconditions.** The barracks must be finished and the creature inside it.
- **Rank order.** The executor never checks job_in, so the I → II → III order is enforced by the GUI only
  [V].

---

## 2. Rules

### 2.1 Damage to a creature [V]

```
dmg = attack(attacker) * (100 - defence(victim)) / 100     // signed integer division; then an identity *100/100
```

- **Same formula everywhere.** Melee (0x45b2e2..0x45b323) and arrows (0x431a59..0x431b71) use it, and
  civilian refuge arrows do too.
- **No randomness and no modifiers.** There is no RNG call anywhere in fire → flight → impact → damage.
  There is no rank bonus, no distance falloff, no facing or flank modifier, no experience and no wound
  effect.
- **Which attack counts.** An arrow reads the shooter's attack **at impact time**.
- **Worked table.** Damage per hit and hits to kill from full life 200 (regeneration ignored):

| Attacker \ Defence | 0 (civilian) | 15 | 20 (archer) | 30 (spear) | 50 (Sw I) | 55 (Sw II) | 60 (Sw III) |
|---|---|---|---|---|---|---|---|
| civilian 10 | 10/20 | 8/25 | 8/25 | 7/29 | 5/40 | 4/50 | 4/50 |
| Archer I 15 | 15/14 | 12/17 | 12/17 | 10/20 | 7/29 | 6/34 | 6/34 |
| Archer II 25 / Spear II 25 | 25/8 | 21/10 | 20/10 | 17/12 | 12/17 | 11/19 | 10/20 |
| Archer III 35 | 35/6 | 29/7 | 28/8 | 24/9 | 17/12 | 15/14 | 14/15 |
| Spear I 20 / Indian archer, spear | 20/10 | 17/12 | 16/13 | 14/15 | 10/20 | 9/23 | 8/25 |
| Spear III 30 | 30/7 | 25/8 | 24/9 | 21/10 | 15/14 | 13/16 | 12/17 |
| Sword I 50 | 50/4 | 42/5 | 40/5 | 35/6 | 25/8 | 22/10 | 20/10 |
| Sword II 60 / Indian soldier | 60/4 | 51/4 | 48/5 | 42/5 | 30/7 | 27/8 | 24/9 |
| Sword III 70 | 70/3 | 59/4 | 56/4 | 49/5 | 35/6 | 31/7 | 28/8 |
| Eskimo archer 1 | 1/200 | 0 | 0 | 0 | 0 | 0 | 0 |

- **Eskimo-tribe shooters.** A projectile shot by any unit whose **owner player's tribe is 3 (Eskimo)**
  returns before anything is scanned (0x43197a, 0x412cf0 = word [0x4bce17 + 0x33·player]) [V]. It does no
  damage, no attitude change, no help call and no flight.
- **Eskimo archer owned by another player.** Its attack of 1 still does 1 to defence 0 and 0 to anything
  else.
- **Zero damage.** A 0-damage hit from a non-Eskimo shooter still makes the victim's owner hostile, and
  still triggers the help call, which runs before damage. Everything else stops (0x45bd45) [V].

### 2.2 Damage to a building [V]

- **Damage.** `dmg = attack / 10`, an integer computed once per blow (0x45b134, 0x43198c).
  - Per hit: Archer 1/2/3, Spearman 2/2/3, Swordsman 5/6/7, civilian 1, Eskimo archer 0.
- **Apply** (0x41a723):
  1. rel[owner][attacker] −= 100, even at 0 damage.
  2. The condition changes by −dmg (0x41a569).
  3. ≤ 0 means condition 0 and destroyed: 0x41833a(house, 1).
  4. An AI notify follows.
  5. The attacker's houses-destroyed counter rises (0x41c0dd), but only on destruction by damage, not by
     "Burn house".
- **Construction sites.** The hit test reads map-cell house flags, not "finished", so construction sites
  take damage too [V].
- **Worked example.** A defence tower (500) takes 72 hits from a Swordsman III or 167 arrows from an
  Archer III.

### 2.3 Which cells a blow touches [R→ data C7, damage C6]

A blow starts from the **captured cell** P, the target's cell when the attack animation was requested. It
then visits up to 7 cells in a fixed order: P, then P stepped one cell in direction 0..5 (table 0x4b582c =
{100, 0, 1, 2, 3, 4, 5}, where 100 means no step). Directions are 0 E, 1 SE, 2 SW, 3 W, 4 NW, 5 NE, on the
odd-row-shifted grid (0x423eda [V]).

The step offsets are below. They are the same cells as the repo's `cell_neighbours`, whose odd rows also
shift right, but the repo **lists them in a different order** (E, W, SW, SE, NW, NE). Combat needs a
direction-indexed `cell_step(x, y, dir)` in the original's order, because that order decides which of two
bystanders is hit.

| Row | E (0) | SE (1) | SW (2) | W (3) | NW (4) | NE (5) |
|---|---|---|---|---|---|---|
| odd | x+1 | x+1, y+1 | x, y+1 | x−1 | x, y−1 | x+1, y−1 |
| even | x+1 | x, y+1 | x−1, y+1 | x−1 | x−1, y−1 | x, y−1 |

**Melee (events 134 and 136; 0x45b101).** For **each** of the 7 cells:

1. **Hostile house** on the cell (map-cell flags, owner hostile to the attacker): damage it, then **stop**.
2. **Otherwise, the first creature** on the cell that is human, not a child or baby, of another player
   and hostile to the attacker (0x415b8c): damage it, then **stop**.
   - If that first matching creature has MasterType bit 0 (animal), the whole cell is skipped.
3. **Otherwise, a milestone**: a landscape object with Mode 90 (def byte +0x28 == 90) on a cell whose
   territory owner (0x41eab1 bits 10..14; unowned land reads as player 0) is hostile to the attacker.
   - It is removed (0x41e25a), and rel[attacker][owner] −= 100. Because the attacker is already hostile,
     this has no practical effect.
   - The scan **continues** with the next cell.

**Arrow impact (kind 2; 0x43192e).**

| Cell | What is tested | Effect |
|---|---|---|
| i = 0, the aimed cell | house | hit ends the impact |
| i = 0 | creature | hit ends the impact |
| i = 0 | milestone | removal ends the impact |
| i = 1..6 | creatures only | hit ends the impact |

- A non-hostile house on cell 0 falls through to the creature test on the same cell.

**What follows from this:**
- A miss is purely positional. A target that steps out of P and its ring is missed, and another hostile
  creature in the cluster can be hit instead.
- There is no friendly fire.
- Animals, children and babies are never hit.
- Occupants inside a house cannot normally be hit: their cell is the house cell, which tests the house
  first. **[P]**, see §7.

### 2.4 Life over time [V]

- **Needs tick.** Every 180 ticks (14.94 s), for each human (0x45a3a7 via the tick % 180 flag at 0x41b544):
  1. Non-babies lose 10 food (+0x126) and 10 rest (+0x128), clamped at 0.
  2. Then, if food > 50, life += 2.
  3. Otherwise life −= 1 up to 5 times. This stops early at death, which is a **starvation death**.
- **Net effect.** A fed human heals 2 life per 14.94 s, so from 0 to 200 takes about 25 minutes. A starving
  one loses 5 per 14.94 s.
- **AI top-up** (0x460ed2) [V]:
  - When: once per 720 ticks (59.76 s), on ticks ≡ player (mod 720).
  - Who: each active AI player whose flag [ai+0x3218] ≠ 0.
  - Effect: every soldier (MasterType 128) of that player gets food +5000, rest +5000 and **life +10**.
  - The writer of +0x3218 is unknown **[P]**.
- **No other healing.** Life does not affect speed, damage or anything else. Every other reader of life is
  GUI [V].
- **Rest does not drain life.** Rest at 0 has no effect on life; only food ≤ 50 does [V1, damage §9].
  - This corrects GAME_RULES.md's "a lethal need at zero ... drain[s] it" to food only.
  - The manual's life force section is [M p.19].

### 2.5 Death [V]

Death happens at life 0 (0x45a2ad returns 1). The steps run in this order:

1. **Notify.** For a local victim: a graveyard entry and message 25 ("%s, %s, has died", 3000 ms).
2. **Count.** If victim player < 6, add 1 to stats[attacker].killed[victim_player] (+0x1cc + 4·victim).
3. **Remove.** 0x411203(id, 1) removes the creature **at once**: no dying animation and no delay.
4. **Clear links.** The links at human record +4 and +6 (home and workplace) are cleared and the slot is
   freed.
5. **Body.** The corpse is the Corpse landscape, or for humans `human_skeleton_%02d` with NN =
   sim_rand() % 10 + 1. **Death draws one sim RNG value.** Placement:
   - A removable landscape object (FlagSet bit 2, skeletons included) already on the cell is removed first.
   - The skeleton is placed only if the cell then accepts it (0x41e17d).
   - Mission special case: no corpse when [0x4bcdc7] == 2, [0x4bcdcb] == 6 and the victim's player is 4.
6. **Sound.** None. Jingle_Death is used only by starvation death (0x45c1aa).

- **No experience.** Combat grants no experience and no rank.
- **Carried goods.** No drop call is seen for a carrier's load **[P]**.
- **Kit.** A soldier's kit is part of his creature type, so it is lost with him [I].

### 2.6 Side effects of a creature hit (0x45bd1c) [V; R→ ranged C7, orders C23]

The help call runs from the **impact routines, before** 0x45bd1c. It also runs before house hits (§3.5).

1. **Attitude.** rel[victim][attacker] −= 100.
2. **Stop at zero damage.** If dmg == 0, nothing else happens.
3. **Visible effects.** If the local player can see the cell (fog test 0x4367c6), post a red minimap
   marker (kind 2, 1500 ms) and a blood splat particle.
4. **Hit dip.** The dip timer is set to 12.
5. **Alert.** If the victim is local, play Jingle_Horn, at most once per 10000 ms of real time (0x4353a2).
   This is the only "under attack" signal; message 24 is never posted.
6. **AI notify** (0x45df57).
7. **Sound.** ManHit if the victim is male (MasterType bit 4) and dmg > 6.
8. **Damage.** life −= dmg. At 0, death (§2.5).
9. **Survivor without WalkOn 0x100** (a civilian or woman): Civilian_Flight (§3.6) unless it is already
   fleeing.
   - Then every same-player human without WalkOn 0x100 within hex rings 1..3 of the victim flees too,
     skipping creatures whose byte +2 is in {1, 2, 3, 7} (probably inside a house or dying).
10. **Survivor with WalkOn 0x100** (a soldier): if Sleep (24) is anywhere on its stack, the whole stack is
    cleared and it stops. **Soldiers never flee or retreat** [V; M p.31].

### 2.7 Randomness [V]

- **Sim RNG.** Park–Miller minimal standard, s = 16807·s mod (2³¹−1) (0x48d600). The state is
  [[0x4bcb58]+0x14] and the accessor is 0x41be55. A new game seeds it with 0xCDEF369C [V1]. The repo's
  `Person_Rng` already implements this generator.
- **Sim RNG uses that touch combat:**
  - the Soldier_Guard 1-in-4 relocation (rand & 3 == 0, 0x45917e);
  - wait-animation choice (rand % count, 0x408968);
  - skeleton choice (rand % 10 + 1).
- **UI RNG** (same routine, separate state at 0x4bdfa8, seed 0x5432ACE0), used for:
  - group-move scatter;
  - speech-clip choice;
  - sound-group entry and volume;
  - blood lifetime (rand_incl(0), always 0, but it still consumes a draw).
- **Not random:** damage, hit or miss, flight and targeting are fully deterministic.

### 2.8 Distance and search [V]

- **Distance.** The hex distance 0x423e23 equals the repo's `cell_steps` (pathfinding.odin) for every pair
  tested (12⁴ pairs, 0 mismatches).
- **Ring scan.** A scan of rings 1..R starts at centre + r·NW and walks r steps in each direction 0..5.
  - The centre cell is **not** included.
  - A step that wraps at the map edge abandons the rest of that side.
- **Enemy search 0x4555ab(&cell, R)** returns a cell:
  - **R ≤ 2:** ring scan of rings 1..R. Accept a creature that is not self, human, adult, of another player
    and hostile. Return at once on a soldier; otherwise return the first civilian found.
  - **R > 2:** bucket search over hostile players 0..5 (0x436ba5).
    1. Pass 1 takes soldiers only: the **nearest** by hex distance with d ≤ R; the first wins ties.
    2. If pass 1 finds nothing, pass 2 takes any adult.
  - Priority: **hostile soldiers first, then the nearest hostile adult civilian (women included).**
    Children, babies, animals and non-hostile players never qualify.
- **Target-in-range test 0x455799(&cell, R, id).** Is creature `id` on rings 1..R? A target on the same
  cell (distance 0) is *not* in range.
- **Bucket pass gap.** The bucket pass tests adult but not human. Animals never sit in player buckets
  0..5, so this does not matter.

---

## 3. Behaviour state machines

These run on the task-stack engine [V, behaviour §3.2, extra findings]:
- When a walk, follow, animation or wait mode completes, the task state auto-increments (0x452980).
- A failed mode sets state 0xFF.
- A child's failure pop sets the parent to 0xFF; a success pop increments the parent.
- **While an animation or a timed wait runs, the brain is frozen**: the animation step runs, the task
  interpreter does not.

### 3.1 Base task selection for soldiers (0x45a4e4) [V]

There are two cases:

1. **A task popped and left the stack empty this tick.** A soldier (MasterType 0x80) gets **Waiting (1)**.
   This is the case after every combat task (13, 43, 44, 45) and after Waiting itself.
2. **The stack is already empty at the start of a tick.** This happens for a new soldier, and after Stop
   or another clear that pushes nothing. The selection for a WalkOn-0x100 creature:

   | Condition | Base task |
   |---|---|
   | not MasterType 0x80 | Waiting |
   | soldier with no house | **Soldier_Guard (13)** |
   | soldier with a house, which is a barracks | Goto_Workhouse (33), then Stay_in_barracks (51) |
   | soldier with any other house | **Guard_House (47)** |

### 3.2 Waiting (1): the idle loop [V; R→ behaviour C9, animation c9]

| State | Action |
|---|---|
| 0 | → 1 |
| 1 | If not inside a house and the cell is not a free standing cell, walk to the nearest free cell (soldiers spread out). Otherwise → 2 |
| 2 | Play a wait animation via 0x452c10(0xffff) for **72 ticks** (5.98 s), as below |
| 3 | Pop success, which restarts Waiting |

**The state-2 wait animation:**
- It picks a random `WaitAnimation` of the walk type (sim rand % count).
- It first turns to the set's StartDirection: infantry 1 = SE, pikeman and archer 2 = SW.
- It plays the animation **once and holds its last frame**. Viking wait sets have no Mode line, and the
  default is Mode 1.
- At the end it snaps the facing to EndDirection.

**Idle auto-engagement.** This is event **140** in the wait animation → action 21 (0x45b614). It requires:
- task mode 3;
- creature flag 0x40 clear (not inside a house);
- no Soldier_Guard already on the stack.

The action searches 0x4555ab(R = **AttackRange**). If it finds an enemy, it stops the creature, clears the
stack and pushes **Soldier_Guard**.

- **Event-140 frames** [D]:

  | Wait set | Frames with event 140 |
  |---|---|
  | wait_Infantry_1 | 6, 14, 23 |
  | wait_Infantry_2 | 6, 14 |
  | Viking pikeman | 5, 10, 15, 20, 25 |
  | Viking archer | 6, 14, 23 |
  | Indian pikeman | 6, 14, 20, 25, 30 |

- **Timing.** Each fires once per roughly 72-tick cycle. It falls at T + f when no turn is needed, or at
  turn_end + f − 1 after a StartDirection turn.
  - Indian and Eskimo waits are Mode 0 and loop, so for them the events repeat at those frame gaps **[P]**.
  - The play-once reading for Viking sets is **[P]**, though Mode default 1 is [V].
- **No event 140** in the waits of the Eskimo spearman, the Eskimo archer and wait_Pikeman_Indianer_1.
  **These never auto-engage from idle** [D].
- **Idle engage radius = AttackRange**: 1 for swordsmen, 2 for spearmen, 8/12/18 for archers. It is **not**
  the guard range of 12 [V].

### 3.3 Soldier_Guard (13): one engagement [V]

| State | Action |
|---|---|
| entry | State 0xFF, then reset to 0 |
| 0 | (1) With sim rand & 3 == 0, if the soldier's cell is not free, walk to a free cell; state 2 then auto → 3, which is a success pop. (2) Else, if an enemy is within AttackRange: store its cell, face it (§6.2), → 2. (3) Else, if stance == 1 and an enemy is within **guard range G (12)** with a free cell near it: walk there with intent 4 ("stop as soon as any enemy is within AttackRange", checked every step), → 1. (4) Else pop failure |
| 1 | After the walk: enemy within AttackRange → face, → 2. Else pop failure |
| 2 | Play attack animation 2000 at the stored cell (blow on its event) |
| 3 | Pop success. **Exactly one strike**, then Waiting resumes and event 140 decides whether to strike again |
| 0xFF on re-entry | A failed walk restarts at state 0 |

- **Guard range is reached only in Soldier_Guard state 0** (the only reader of +0x1c5 is 0x45921a [V]).
  Soldier_Guard state 0 is reached in two ways:
  - (a) the empty-stack selector (§3.1 case 2): a fresh soldier, or after Stop;
  - (b) action 21, which only fires when an enemy is already inside AttackRange.
- **Consequence.** A soldier that has fought once and idles in Waiting never pursues within 12 again until
  its stack is cleared. This **contradicts [M p.49]** ("spot and pursue" within the observation radius).
  Medium confidence **[P]**, §7 Q1.

### 3.4 Soldier_Attack_Creature (43): ordered or called-in attack [V]

**Entry.** 0x455208(target):
- Refused unless the soldier has WalkOn 0x100 and has no Sleep (24) on its stack.
- It clears the stack, stops, leaves any building and pushes 43.
- Callers: a player right-click (order 0xE), the help call, and AI soldiers.

| State | Action |
|---|---|
| 0 | Target alive, human, **adult**, isHostile(me, target), else pop. Store its serial, → 1 |
| 1 | Target alive with the same serial, else pop. If the target id is on rings 1..AttackRange: store its cell, face it, → 2. Else **follow** it (follow mode 2) with intent 2 ("stop when the target is within AttackRange"), → 0. The follow ends at adjacency, on the intent stop, or on failure |
| 2 | Play attack animation 2000 at the stored cell. On animation end, auto → 3 |
| 3 | Target alive, same serial, still hostile → 1, and the swing repeats. Else pop |
| 0xFF | Pop failure |

- **No distance or time limit.** The task exits only when:
  - the target dies or is removed;
  - the serial changes;
  - the target stops being hostile;
  - the target is not adult or not human;
  - the follow fails (no path, or another land region);
  - a new order clears the stack.
- **AI soldiers.** The AI layer drops a target that leaves its task radius (§3.10).
- **No reservation.** Nothing reserves a target, so any number of attackers may pick the same one and
  their damage adds up.
- **Babies.** A baby passes the right-click filter but fails state 0, so the order pops at once.
- **Afterwards.** The task pops and the soldier gets Waiting at its current position. **It never returns
  to a post.**
- **Swing period, provisional** [P]. Animation length + 2 brain ticks + turn time:
  - swordsman ≈ 13 ticks (1.08 s);
  - spearman ≈ 11 (0.91 s);
  - archer ≈ 28 (2.32 s);
  - no turn is needed when the target stands still and is already faced.
  - §7 Q2 gives the probe measurement that settles it.

### 3.5 Call for help (0x415fe9) [V; R→ behaviour C17, ranged C7]

**When.** Before every resolved hit on a hostile creature **or house**. The scan is centred as follows:

| Hit | Centre |
|---|---|
| melee | the **attacker's** cell |
| arrow | the struck cell |

**Scan.** Hex rings **7..29**. The centre steps 6 times NW, then the rings run with a counter that starts
at 7 and stops before 0x1e. **Rings 0..6 are not scanned.**

**Who is called.** Creatures of the victim's player that meet all of these:
- human soldiers (MasterType 0x80) with WalkOn 0x100;
- stack contains Waiting (1) or Soldier_Guard (13);
- creature byte +2 not in {1, 2, 3, 7};
- no Sleep (24) on the stack.

**Effect.** 0x455208(attacker): the called soldiers start an unlimited chase of the attacker (§3.4).

**Consequences:**
- A victim, and his comrades within 6 cells, react only through their own event-140 check, which has
  radius AttackRange.
- A lone idle swordsman shot from 10 cells away does not react at all **[P]**, §7.

### 3.6 Civilian_Flight (49) [V]

| State | Action |
|---|---|
| 0 | Find the nearest enemy within 20 cells (0x4555ab(R=20): soldiers first). Let d = direction(enemy → me) by the §6.2 formula. For each of d, d+1, ... (mod 6), count walkable steps up to 10 (same region, not blocked) and take the first direction with at least 1. Walk that many steps. No enemy or no exit → 0xFF, which ends the task |
| 1 | Pop success. Normal life resumes, and a new hit starts a new leg |

- **Trigger.** Only a hit with **dmg > 0** that the victim survives (§2.6). Snowballs and 0-damage hits never
  cause flight.

### 3.7 Civil_defense (14): alarm-bell shelter and civilian fire [V; R→ behaviour C21]

**The alarm** (house order 0x23 → 0x41a10c):
- Requirements: a finished State-128 house. It toggles flag 0x20. The GUI plays Jingle_CivilDefense on
  every click.
- **On** (0x417a42(house, 1)):
  - Unless the house is a built barracks (0x419e3d), it scans the door (entry) cell **plus rings 1..29**.
  - Only cells whose connected-area byte (0x41c911; flood-filled land regions, those under 10 cells
    erased) equals the door's count, so in effect the same land mass.
  - Every human of the house's owner **without WalkOn 0x100** (civilians of any age or sex; soldiers and
    scouts excluded) that does not already have task 14 gets setBase(14) toward **this** house, not the
    nearest refuge.
- **Off.** Everyone on the house's inside list is ejected with a cleared stack (0x41a033 → 0x4118ab).
- **Late arrivals.** Civilians still walking keep task 14, and the walk and shoot states never test flag
  0x20. The code suggests they enter and shoot with defence mode off **[P]**.
- **Direct entry.** Right-clicking a civilian onto a State-128 house in defence mode also gives task 14.

**The task:**

| State | Action |
|---|---|
| 1 | Walk into the house's entry cell and go inside |
| 2 | If house byte +0x74 > 0 and 0x4555ab(R = house ExplorationRadius) finds an enemy: **launch a kind-2 arrow directly from the occupant**, with no animation and the occupant's attack (10). Then +0x74 −= 1. Wait 4 units (0x452dbb(4)), → 2 |
| 3 | Leave if food < 50 |

- **Budget.** Byte +0x74 is reset to 2 on every finished-house update, every 12 ticks (0.996 s) (0x4197bf).
  **A refuge fires at most 2 civilian arrows per 12 ticks, however many are inside** [V].
- **The 4-unit wait is about 52 ticks (4.3 s).** The skeptics disagreed (4 ticks, 48, or 48+4), so I
  re-read the code:
  - 0x452dbb(n) sets task mode 4 with counter n at runner+0x106, **and** calls the creature wait
    0x414564(n, 0xffff), which lasts 12·n ticks. Waiting's 72-tick wait uses the same call.
  - The brain is frozen during the creature wait. After it, the mode-4 branch at 0x45293e decrements
    +0x106 once per brain tick and advances the state at 0.
  - The total is 12n + n (+1 for the zero test) = **52-53 ticks for n = 4**.
  - This is my own read of 0x452dbb, 0x414564 and 0x45293e; its exact off-by-one is **[P]**, §7 Q4.

### 3.8 Guard_House (47): archers stationed in a defensible house [V; R→ data C19]

**Stationing** (0x415d09):
- Only ranged soldiers (archer class: 40, 44, 79..81).
- Only in a State-128 house.
- While role-8 count < NumberOfWorkers.
- Entering requires a finished house; stationing itself does not check that.

| State | Action |
|---|---|
| 0 | Push Goto_Workhouse (33) and enter |
| 1 | 0x4555ab(R = **house ExplorationRadius**) from the archer's cell: found → store the cell and **play the archer's own attack animation 2000**. The arrow leaves on event 135 with the archer's attack, so the 2-per-12-ticks budget does **not** apply. None → wait 4 units (≈ 52 ticks, §3.7) |
| 2 | If food or rest < 2500, leave (message 0x12 when food is the low one). Else → 1 |

- **Range.** The archer's own AttackRange is ignored inside: Archer I to III all reach 20 from a tower and
  15 from a warehouse.
- **Melee soldiers** cannot be stationed through 0x415d09, which checks the archer class. However:
  - the empty-stack selector gives task 47 to **any** soldier with a non-barracks house (§3.1);
  - the ring offers Assign workplace to soldiers.

  So a melee soldier may reach task 47 by another path. There, its 134/136 event would hit the 7-cell
  cluster at a **distant** cell. Whether this happens is **[P]**, §7 Q19. Until settled, do not let
  melee soldiers take a defensible house as workplace.
- **Stay_in_barracks (51)** never searches for enemies. **The barracks does not defend itself.**
- **No building shoots by itself.** Projectiles come only from 0x45b356 (an animation event) and
  0x4598e8 (Civil_defense) [V].

### 3.9 Soldier_Attack_House (44) and Soldier_Attack_Milestone (45) [V]

**Task 44** (param = house id; order 0xF; same WalkOn 0x100 and no-Sleep entry rules as 43):

| State | Action |
|---|---|
| 0 | House valid and isHostile(me, owner), else pop. Store the serial. Walk to the house entry cell. **Ranged units** walk with intent 0x10 and stop when hexdist(me, house position) **<** AttackRange (strict; search elsewhere uses ≤). Melee units walk to the door |
| 1 | Face the house position |
| 2 | Revalidate (exists, same serial), then attack animation 2000 at the house position. Loop to 1 → 2 |

- State 1 does not recheck hostility.

**Task 45** (param = cell; order 0x10 from a right-click on a hostile `guar` landscape object):

| State | Action |
|---|---|
| 0 | A Mode-90 milestone must be at the cell. Walk there (archers use intent 0x10) |
| 1 | Face |
| 2 | Still present → swing. Gone → pop success |

- One hostile hit removes the milestone.

### 3.10 Computer player (AI) [V parse and storage; V1 executor; P where marked]

**Script commands** (table 0x4abf00). Each validates the player and calls the per-player AI object.
- **MainTask slots** are 40 bytes: type +8, priority clamp 0..100 at +0x1c, condition id +0x20 (100000 =
  none [I]), creation tick +0x24.
- **AI_MainTask_Defend** (type 1) and **AI_MainTask_Attack** (type 2): `p x y r a4 a5 prio cond`.
  - x → +0xc, y → +0xe, r → +0x10, a4 → +0x14, a5 → +0x18.
  - a4 = target player and a5 = soldier count or threshold is **[P]** (low confidence; mission ranges
    a4 0..5, a5 0..8).
- **AI_SoldiersDefaultPosition** `p x y r` → AI+0x579c..0x57a4. Idle AI soldiers get defend mode at that
  point.
- **AI_MainTask_ChangeDiplomacy** `p cat target prio cond`: applies 30/50/70 via 0x41c251.
- **AI_MainTask_CreateCreatures** `p job x y count prio cond bool`: spawns soldiers (jobs 40..44, 79..87).
- **AI_AddTribute** `p level (good count)×≤5`. Level 1 is the price of neutral, level 2 of friend; at most 50
  entries per list.
- **AI_UnitLimit** `p n`.
- **AI_Disable** `p`.
- **Condition commands:**

  | Command | Arguments |
  |---|---|
  | AI_SetCondition_OnTime | p cond minutes (×720 ticks) |
  | OnConditions | p cond bool mode ids...; modes 3/4 mean 1 or 2 met; modes 1/2 **[P]** |
  | OnConditionChangeDelayed | |
  | OnDiplomacyChange | |
  | OnCreatureInRange | p cond bool x y r a6 bool bool |
  | OnHouseInRange | ... name |
  | OnPlayerSeen | |
  | OnPlayerDead | |
  | OnNumberOfSoldiers | p cond bool n other |
  | OnExternal | |
  | True | |

  Argument layouts and mission usage histograms are in data.md §11.
- **PureAIPlayer** is not parsed by the game loader at all [V1, data C29].

**AI player update.** On ticks with tick % 12 == player, for active AI players. Per-minute work runs when
(tick/12) % 60 == 0 [V].

**Per-soldier loop** (0x4608b9) [V1]. Each soldier has a mode: 0 none, 1 defend, 2 attack.

| Mode | Behaviour |
|---|---|
| 0 | An enemy within **18** of the soldier → attack it |
| 2 (attack) | 1. An enemy house near the task cell → attack the house (order 44). 2. Else, if within the task radius: an enemy within 18 of the soldier, else an enemy near the task cell → attack (43). 3. Else, if dist > r/2, Goto_Position (27, non-aggressive) to the task cell |
| 1 (defend) | An enemy within 18, or within r of the task cell → attack. Else return to the task cell when dist > 10 |

- **Dropping orders.** A creature order is dropped when the target dies, its serial changes, or
  hexdist(target, task cell) > task radius. A house order is dropped when the house is gone. While an
  order stands and the stack still holds that task, the soldier is left alone.
- **Hostility gates everything.** An AI soldier attacks only players its owner rates hostile.

### 3.11 Animals and critters [V]

- No animal attacks, has life, or can be damaged by soldiers.
- Neutral critters (SetCreature player 255) are never targets: category −1.
- Bears, ice bears and bison listing `rabbits` in AnimalFoodList is diet, not combat.
- **Hunting** is a job action outside combat [V1]:
  - The hunter freezes the animal for 20 units (240 ticks, 19.9 s).
  - He then thrusts (animation 2000, event 127) or throws a spear (animation 2002, event 126, projectile
    kind 0, flight 2d+3, min 3).
  - The first huntable animal on the captured cell is killed outright (0x411203), leaving its Corpse.

### 3.12 Combat state machine (soldier, summary)

```
 stack empty at tick start ──► no house: Soldier_Guard(13) | house: Guard_House(47) / barracks 51
 task popped, stack empty ───► Waiting(1)
 Waiting: spread to free cell → wait anim 72t (event 140: enemy within AttackRange? → clear, push 13)
 Soldier_Guard: [1/4 relocate] | enemy in R → face → strike once → pop → Waiting
                | stance 1 & enemy in G=12 → walk (stop when any enemy in R) → strike or pop
 Order 0xE / help call / AI ──► Soldier_Attack_Creature(43): validate → in R? face, strike, revalidate, loop
                                                             : follow (stop when target in R) → validate...
 Order 0xF / AI ─────────────► Soldier_Attack_House(44)   Order 0x10 ► Soldier_Attack_Milestone(45)
 Hit (dmg>0, survives): civilian → Civilian_Flight(49) (+ own civilians rings 1..3); soldier → wake only
 Alarm: civilians rings 0..29 same area → Civil_defense(14) → shoot (budget 2 per 12 ticks per house)
```

---

## 4. Ranged combat and buildings

### 4.1 Projectiles [V]

- **Pool.** Projectiles are particles: a pool of 500 (0x1f4 × 0x60).
  - At most **100** category-0 projectiles (arrows and hunter spears together) are alive at once
    (0x431598).
  - If none can be allocated, the impact runs **immediately** and skips the serial check.
- **Launch** 0x431646(shooter, tx, ty, kind):
  - Aimed at the fixed cell (tx, ty), the captured cell.
  - Stores the shooter's id and its serial **as a word** (0x4316db).
  - Kind 2 is a combat arrow or snowball; kind 0 is a hunter spear.
- **Flight in ticks** (d = hex distance at launch):

  | Kind | Ticks |
  |---|---|
  | 2 | `max(3, floor(2d/3) + 1)` |
  | other | `max(3, 2d + 3)` |

  The projectile advances once per tick, in the projectile phase. It lands when its counter reaches the
  duration.

  | d (cells) | 1-3 | 8 | 12 | 15 | 18 | 20 | 25 |
  |---|---|---|---|---|---|---|---|
  | arrow ticks | 3 | 6 | 9 | 11 | 13 | 14 | 17 |
  | arrow seconds | 0.25 | 0.50 | 0.75 | 0.91 | 1.08 | 1.16 | 1.41 |

- **Arc (visual only).** Height z = lerp(z0, z1, t) + ((2t − 1)² − 1)·arc, with z0 = (−H − 24)/scale and
  z1 = −H/scale.
  - arc = 0.15d + 0.3 for kind 2;
  - arc = 0.6d + 0.3 for spears.
- **On landing** (0x43192e):
  - **Shooter check.** The shooter's slot must be alive with a serial equal to the stored word. Otherwise
    nothing happens.
    - Latent bug: a shooter serial ≥ 65536 never lands. Do not replicate; note it.
  - **Kind 0** sends the hunter sub-event 8 (the kill). **Kind 1** does nothing.
  - **Kind 2:** if the shooter's player is tribe 3, nothing happens. Otherwise:
    1. Run the help call (centred on the struck cell).
    2. Resolve the 7-cell test (§2.3).
    3. Damage = the shooter's current attack (§2.1 / §2.2).
- **Arrow-launch sentinel.** The launch is skipped when the task slot word +0x12 == 0x8ad0 (0x45b334).
  Meaning unknown **[P]**.

### 4.2 Archers in the field [V]

- **Engagement.** Archers engage within attack radius R: 8/12/18 for Archer I/II/III, 12 for the Indian
  archer, 8 for the Eskimo archer. The target is the nearest hostile soldier, else the nearest hostile
  adult (§2.8).
- **Release.** The arrow leaves on animation frame 8 of 26 (event 135), aimed at the cell captured when the
  shot was decided.
- **Leading targets.** None. A target walking away during 8 ticks of draw plus the flight is missed unless
  another enemy stands in the cluster.

### 4.3 Defensible buildings

These are covered in §1.4, §3.7 and §3.8.
- **Shooting radius.** The house's ExplorationRadius, for every occupant.
- **Strength** is the sum of the individual shooters:
  - stationed archers: each runs its own animation cycle, uncapped;
  - sheltering civilians: 2 arrows per 12 ticks per house, attack 10.
- **Range** does not grow with occupants. GAME_RULES.md's "farther and harder for each archer or villager
  inside" and "a tower shoots by itself" are **wrong** [V].

### 4.4 House condition, construction and repair [V]

- **Condition** is house word +0x52, with max = 100 × ConstructionSet base:

  | Max | Houses |
  |---|---|
  | 400 | tents (stock_tent included), all Indian houses, maya_tower, maya_barrack, Eskimo houses (set 5) |
  | 500 | tower_house, stock_house, mill, mines, ... |
  | 600 | homes, school, bakery, weapon workshops, ... |
  | 1000 | barracks_house, headquarter_* (headquarter_tent_house too), temple |

- **Construction** adds max / build_steps per build step (integer).
- **Repair** (Repair_house, task 8) adds **+20 per repair step** up to max.

### 4.5 Destruction (0x41833a(house, 1) → 0x4184f4) [V]

1. Dust particles: min(120, w·h/200).
2. The footprint is cleared from the map.
3. If the house was finished and has a `Ruin`, the ruin landscape is placed. "BuildingDown" plays on every
   destruction.
4. A finished storage house loses all its stock.
5. All 12 occupant slots lose the house link, and everyone inside is ejected **alive** with an empty stack.
6. A message goes to the owner.

- **No capture.** The only owner write is in the constructor.
- **"Burn house"** (house command 46) is the owner's own demolition through the same path.

### 4.6 Visual damage [V]

- After each condition change on a finished house, stage = min(5, (max − cond)·6/max).
- Bits 4..4+stage−1 of house +0x64 are set, and the houses.cif `Overlay 16|32|64|128|256 ... "fire"/"fire2"/
  "fire3"/"fire_big"` lines draw one flame per bit.
- **Fire is cosmetic only.** It does not burn the house down over time and does not spread [V1, ranged C20:
  the only negative caller of 0x41a569 is 0x41a723].

---

## 5. Player orders and UI

### 5.1 Attack orders: right-click only [V]

There is no Attack ring entry, no attack key and no attack cursor.

- **Enemy creature** (0x434eb2):
  - Refused if the target is a child (MasterType 16; babies pass, then pop in task 43).
  - Refused if isHostile(local player, target player) is false. Critters (player 255) and neutral or
    friendly tribes are therefore refused.
  - Otherwise **every selected creature with MasterType 0x80** gets order 0xE (task 43).
  - Speech feedback plays n/2+1 random clips, `data_v\ve_soundfx\speechfeedback\m1ok%02d.mp3`, with
    NN = UI_rand % 10 + 1.
  - A **left** click on a foreign creature does nothing: enemies are never selectable, so they show no heart
    and no hover.
- **Foreign house** (0x434f77): needs at least one own soldier selected and a hostile owner. Each soldier
  gets order 0xF (task 44).
  - A right-click on an **own** house sends every selected creature in instead (order 0x1e: home,
    workplace, archer post, or shelter if the house is in defence mode).
- **Hostile `guar` landscape object** (list [0x4bd068]) gives order 0x10 (task 45) [V1]. That `guar` means
  milestone is [I].
- **Eligibility.** Orders 0xE and 0xF are dropped for creatures without WalkOn 0x100 or with Sleep (24) on
  the stack, and when the target slot is empty [V].

### 5.2 Other soldier orders [V]

| Order | Command | Effect |
|---|---|---|
| 0xD | Go to (ring 11014, key g, picking hint lib0 411) | Goto_Position (27). **Non-aggressive**: it never reacts to enemies on the way. Task 52 "aggressive goto" is dead code |
| 0x11 | Stop! (11017, key y) | Clear the stack and walk to its own cell. Next tick the empty-stack selector gives Soldier_Guard (§3.1) |
| 0x12 | Eat! (11016, picking hint 412) | Find food near a point |
| 0x13 | Sleep! (11015) | Sleep |
| 0x14 / 0x15 | Aggressive / Defensive (11027 / 11028, texts 289/290, sprites 132/133) | Stance 1 / 2. **Never offered in any ring and bound to no key** |
| 0x1e | Into building | As in §5.1 |

**Soldier ring** (button table 0x4b2f30) [V1 ring.md; records re-read]:

| Command | Text | Sprite | Colour | Key |
|---|---|---|---|---|
| Go to 11014 | lib0 291 | 110 | red | g |
| Sleep! 11015 | 292 | 115 | red | none |
| Eat! 11016 | 293 | 108 | red | none |
| Stop! 11017 | 294 | 116 | red | y |
| Assign workplace 11007 | 283 | 101 | yellow | a |
| Detach workplace 11008 | 284 | 105 | yellow | none |
| Assign a home 11003 | 302 | 100 | green | w |
| Detach a home 11004 | 303 | 104 | green | none |

- A group whose members all pass WalkOn 0x100 gets Go to, Sleep!, Eat! and Stop!.
- There is no Guard, Patrol or Stand order.

### 5.3 Selection of soldiers

- **Modifiers** [V]. A plain click replaces the selection, Shift adds and Ctrl toggles; Ctrl wins when both
  are held.
- **Double click** [V]. A left click on an already selected own soldier within 500 ms of its selection
  time:
  - selects every own live soldier **of the same class**, at any rank, within hex distance ≤ 20;
  - clears the selection first unless Shift is held;
  - always ends with click_fail;
  - the Indian soldier (41) and Indian spearman (42) belong to no class.
- **Groups** [V]. Six groups of 50 each:
  - Ctrl+1..6 forms a group (soldiers only, removed from other groups);
  - Shift+1..6 adds;
  - 1..6 selects and posts white minimap markers.
  - There is no group 0 or 7..9; the manual's 0-9 is wrong.
- **Box select** [V1]. Needs a drag of at least 3 px and takes at most 50. Civilians are dropped if any
  soldier is in the box. The window mode is 1 single, 2..5 rows, more than 5 grid.
- **Group move** [V]. On ground or the minimap:
  - The first member goes exactly to the target.
  - Each later member k starts at the target and takes up to 2 + (k ≥ 5) steps in direction UI_rand % 6
    (where allowed), stopping once the hex distance from the target is ≥ 3.
  - Members in another land area are skipped with click_fail.
  - Members without WalkOn 0x100 are skipped silently.
  - A white minimap marker is posted.

### 5.4 Life display [V; R→ orders C15]

- **Heart sprite** = vg_gui_icons `256 + (100 − life·100/200)/10`, from 256 (full) to 266 (empty).
  - It is remapped with the owner's `sign_player%02d`. The repo's `selection_heart_sprite` and
    `heart_colour` already do this.
  - It is drawn 46 px above each **selected own** creature.
  - Both repo call sites pass a hard-coded 200 today: `selection.odin:148` and `viewer.odin:1657`.
- **Other display sites.** Life also appears as a heart and as text `"%d%%"` = life·100/200:
  - the single settler window, heart at (101, 35) with a %d%% tooltip;
  - mode-3 rows and mode-4 grid cells;
  - the barracks list, with a **50×8 life bar**.
  - There are at least 9 UI readers (0x443002, 0x444466, 0x44d620/68f, 0x44e274/2dd, 0x44ea6d, 0x44ec02,
    0x450181).
  - Whether enemy life can appear anywhere is unverified. Enemies cannot be selected, so in practice it
    cannot.
- **Stat block** (0x44eced) [V1 layout]:
  - row 1: sprite 233 attack `%d`, sprite 234 defence;
  - row 2, at y + 15: sprite 236 attack radius, sprite 235 guard range;
  - 50×14 tooltips with lib0 313 "Attack strength", 314 "Defence ability", 315 "Attack radius" and
    316 "Guard range";
  - in the settler window it replaces info line 110.

### 5.5 Feedback on hits, deaths and alarms [V]

| Event | Feedback |
|---|---|
| Creature hit, cell visible to the local player | Red minimap marker (kind 2, palette [+0x28c]), lifetime 1500 ms real time, radius shrinking 10 → 0 px. **Only creature hits post red markers.** Plus the blood splat (§6.5) |
| Local creature hit, dmg > 0 | **Jingle_Horn** (SFXFAF, volume 80), at most once per 10000 ms real time. Building damage never sounds it. Message 24 "<point attacked>" exists but is **never posted** |
| Male victim, dmg > 6 | ManHit00..04, volume 30 + UI_rand(19), played when the cell is inside the view rectangle (not attenuated or panned) |
| Local death | Message 25 "%s, %s, has died" (lib1 3, sprite 194), 3000 ms. No sound (Jingle_Death is starvation only) |
| Attitude category change | Message 26 (lib0 170), when enabled for that player pair |
| Building destroyed | BuildingDown (volume 80 + 20); a message to the owner |
| Alarm bell click | Jingle_CivilDefense every time. Info line lib0 324 (on) / 325 (off). Sprite 237 drawn while on. House button 11046 (sprite 153, lib0 322), offered for own finished State-128 houses |
| Attack and group-move orders | m1ok speech clips (§5.1) |
| Activity line | lib5 50 "is attacking an enemy", 51 "... an enemy building". Where these are shown is unverified |

- **Sound groups** are skipped when the game speed (ticks per 83 ms) is > 10, or while the group's
  cooldown runs.
  - Factor 0 means always play; otherwise the sound plays only if UI_rand(100) ≤ factor.
  - The volume is (vol + UI_rand(var − 1))·master/100 [R→ orders C25].

---

## 6. Animations, sprites and when the blow lands

### 6.1 Animation engine rules [V]

- **Frame length.** Ticks per frame = max(1, 12/Speed). Every combat set has Speed 12, so one frame lasts
  one tick (83 ms).
- **Mode.** Mode defaults to **1** when the line is absent (0x4019c5):
  - Mode 0 loops.
  - Any other value plays once, **holds the last frame**, and reports finished.
  - Every attack set and every Viking soldier wait set has no Mode line, so they play once.
  - All 548 explicit Mode lines in the data are 0.
- **Event timing.** An animation requested in tick T shows frame 0 from T and **enters frame f in tick
  T + f**. Events of frame f fire on entry.
  - Frame-0 events never fire on a fresh start; they fire only when a Mode-0 animation wraps.
  - Last-frame events of play-once sets fire twice, which does not affect attack sets.
- **Finish.** A play-once animation of n frames finishes in tick T + n, and the brain runs in that same
  tick.
- **EventSound** attaches to the Event line immediately before it. Event 101 plays it.
- **Event codes** (switch 0x4141c1, valid only in task mode 3):

  | Code | Effect |
  |---|---|
  | 134 | melee hit |
  | 136 | pike hit (the same handler) |
  | 135 | launch a kind-2 projectile |
  | 140 | idle enemy check |
  | 126 | hunter spear throw |
  | 127 | hunter thrust |
  | 138 | fire_tree (only with anim Mode 1) |
  | 101 | sound |

- **Drawn bob** = BobOffset + Bobs[f]. The shadow is the same bob + ShadowBobOffset. Head and cap use the
  same bob index.

### 6.2 Facing and turning [V]

- **Direction to a target** (0x423d6c, sector 60):
  - X = 2x + (y & 1), Y = 2y;
  - deg = (90 + trunc(atan2(dY, dX)·180/π)) mod 360, where dY == 0 gives 90 or 270;
  - dir = ((deg − 60 + 360) mod 360) / 60, giving 0..5 = E, SE, SW, W, NW, NE.
  - Because of truncation toward zero, E covers atan2 in (−31°, 30°).
  - Facing 10 (N) maps to the NE animation and 11 (S) to SW.
- **Turning:**
  - Each tick the accumulator gains the walk type's TurnSpeed (64). At 256 it rotates one 60° step and
    resets.
  - So it takes **4 ticks (0.33 s) per step and at most 12 ticks (1.0 s) for 180°**.
  - While turning, frame 0 of the new direction's walk animation is shown, unadvanced.
  - It returns at once if the creature already faces the target.
  - The turn-draw variant uses the walk type's own libraries and **draws no head or cap** while the
    accumulator is ≥ 0x80 [V1].
- **StartDirection turns.** On the tick such a turn completes, the animation starts and steps at once, so
  frame f enters at turn_end + f − 1.

### 6.3 Attack sets (slot 2000) [D, V]

All run at Speed 12, play once and use no StartDirection.

| Set | Frames | Ticks to blow | Blow (s) | Length (s) | Sound | Bobs (relative) |
|---|---|---|---|---|---|---|
| Attack_Infantry (Viking swordsman) | 11 | 9, event 134 | 0.75 | 0.91 | "Infantry" at frame 8 | 8 9 10 11 12 13 14 0 2 4 6 |
| Attack_Pikeman (Viking spearman) | 9 | 2, event 136 | 0.17 | 0.75 | **none** (silent) | 9 10 11 12 13 15 0 2 4 |
| Attack_Archer (Viking archer) | 26 | 8, event 135 (release) | 0.66 | 2.16 | "Archer" at frame 9 | 12 14 16 18 19 19 19 20..29 0 0 0 1 3 5 7 9 11 |
| Infantry_Indianer (Indian soldier) | 16 | 11 | 0.91 | 1.33 | at frame 10 | |
| Pikeman_Indianer / _Eskimo | 17 | 2 | 0.17 | 1.41 | none | |
| Archer_Indianer | 41 | 14 | 1.16 | 3.40 | at frame 15 | |
| SnowBall_Eskimo (Eskimo archer) | 39 | 23 | 1.91 | 3.24 | | bobs ≥ 7948: head art only in Overlay_Head_09, no caps |

- **Art** [V1, animation c19]. Head and cap art exists for all Viking attack frames. Indian sets have heads
  but no caps. A missing record is skipped silently, which the repo already does.
- **No hit, fall or death animation exists**, for humans or animals [V].

### 6.4 Timeline of one sustained melee exchange (swordsman)

| Tick | Seconds | What happens |
|---|---|---|
| T | 0 | Attack frame 0. The target cell P is captured |
| T+8 | 0.66 | Sound "Infantry" |
| T+9 | 0.75 | **Blow.** The help call runs, then the 7-cell test (§2.3), then damage and side effects (§2.6) |
| T+11 | 0.91 | Animation finished. Task 43 goes 3 → 1 (revalidate, range test) → face → 2 → a new animation **[P]**, about 2 brain ticks plus any turn |

- **Victim side.** Head and cap dip for 12 ticks (§6.4.1), the blood splat runs for 2000 ms, and ManHit
  plays if dmg > 6.
- **Spearman.** Blow at T+2 (0.17 s), animation 9 ticks.
- **Archer.** Release at T+8, impact at T + 8 + flight − 1 or so, by phase order; the animation runs to
  T+26.

#### 6.4.1 Hit dip [V]

- The victim's creature+0x40 is set to 12 and decremented once per tick.
- While t > 0, **head and cap only** (not body or shadow) are drawn lower by ((6 − |t − 6|)·2)/3 px. Over
  the 12 ticks that gives 0, 0, 1, 2, 2, 3, 4, 3, 2, 2, 1, 0.
- That positive means down on screen is [I].
- It applies only when dmg > 0.

### 6.5 Blood splat [V]

- **Spawn.** Particle type 3 at the victim's cell, offset (0, −4) px, when the local player can see the
  cell (fog test).
- **Lifetime.** 2000 ms of render-loop real time, with dt clamped to 200 per frame. It is not tied to sim
  ticks [P whether pause stops it].
- **Frame.** particles_packed bob 140 + min(23, trunc((1 − remaining/total)·24)). The art covers 140..159;
  160 and up are empty.
- **Colour.** Remapped with the victim player's colour table, with alpha 0x80 in draw modes 2 and 4.

### 6.6 Death presentation [V; R→ animation c13]

- **Order.** The creature vanishes in the same tick and the skeleton `human_skeleton_NN` is placed (§2.5).
- **Animation.** Skeletons are FlagSet bit 8 one-shot landscape elements with 13 elements. Frame 0 shows
  at placement, then one frame every 2 ticks:

  | Death | Frame f shows from | Last frame (12) at |
  |---|---|---|
  | in the creature phase (melee) | T + 2f − 1 | T + 23 (1.91 s) |
  | in the projectile phase (arrow) | T + 2f | T + 24 (1.99 s) |

- **Hold.** The last frame is held forever: there is no kind-4 successor, and FlagSet 4 makes the drawer
  read the cell frame.
- **Other FlagSet-8 elements.** The same one-shot animator drives every one of them: falling trees,
  fire_tree and 10 skeletons, 31 in all.
- **Repo gap.** The repo loops every landscape element at 71 ms and triggers falling trees on Mode 0. That
  is wrong for these elements.

### 6.7 Projectile and effect sprites [V1, animation c14/c15; the frame constants were read by ranged and animation independently]

- **Projectile sprites:**
  - arrows: particles_packed bobs 56..87;
  - spears: bobs 0..31;
  - 32 facings, frame = int(angle·0.159155·32 + 47.5) mod 32 (+56 for kind 2).
- **Eskimo tribe.** Projectiles from a shooter whose player is tribe 3 are drawn as a Bresenham circle of
  radius 2 in palette colour [0x4bdd1d] while the shooter lives (the snowball). Hunter spears are included
  in this.
- **House destroyed.** min(120, w·h/200) dust puffs:
  - type-2 particles using the `particle_stars` animation (bobs 32..47, 16 frames, Mode 0);
  - lifetime 1000 + UI_rand(2000) ms, random start frame;
  - stepped per render frame.
- **House damage** shows as the fire overlays (§4.6).

### 6.8 Repo gaps for combat visuals [V against HEAD afbe131 plus the working tree]

| File and line | Gap |
|---|---|
| `animation.odin:133` | `animation.mode = 0` default; it must be 1. Changing it affects every set without a Mode line, for example housework. Audit production animations that rely on looping |
| `animation.odin:181-185` | EventSound is kept unassociated |
| `viewer_economy.odin:250` | `set_animation_frame` uses `frame % len(bobs)`: no hold, no per-creature animation state, no event dispatch |
| `creatures.odin:193` | TurnSpeed is unmodelled. WaitAnimation lists, StartDirection and EndDirection are not kept |
| Facing | Uses a sign quantiser, not the 0x423d6c sector formula |
| Missing entirely | Particles, the hit dip, skeleton placement and the one-shot landscape animator |

---

## 7. Open questions, ranked by impact

**Probe.** `tools/original_probe`'s creature log (`creature_row` in probe/probe.odin) writes one row per
tick per watched creature. Each row holds:
- creature bytes, including +0x34 (the creature wait countdown) and **+0x40 (the hit-dip timer: 12 on
  the tick a damaging blow lands)**;
- the figure's cell, direction, speed, **turn accumulator (+0x1e)** and step progress;
- the task runner's mode (+0x100), argument or countdown (+0x106) and **captured cell (+0x10a/+0x10c)**;
- the **top task slot's code** (1 Waiting, 13 Soldier_Guard, 14 Civil_defense, 43, 44, 47, 49, ...), its
  state, its saved state and its counter;
- the carried good.

Life is not logged: `peek` person+0x12a (person = human element + 0x170). The probe also supports `poke`,
`speed` and `shot`. It needs the original running with a combat scene: a campaign mission with an AI
enemy, or a mission whose enemy units are near. Each row below says whether the probe settles the
question.

| # | Question | Impact | Settles it | Probe? |
|---|---|---|---|---|
| 1 | **Swing period and turn time.** Frames + ~2 brain ticks + turn ticks (swordsman ≈ 13, spearman ≈ 11, archer ≈ 28) | DPS of every fight | Watch two fighting soldiers and log per-tick animation and frame; count ticks between consecutive entries of the event frame (swordsman frame 9). Log a turn (facing change) for the 4-ticks-per-step rule | **Yes**: creature log |
| 2 | **Does an idle soldier in Waiting ever pursue within guard range (12)?** Code says only after a stack clear, which conflicts with [M p.49] | Whether battles pull distant soldiers in | Walk an enemy to 5 cells from an idle swordsman, then from a freshly trained one, then after Stop!. Log the job command (1 = Waiting, 13 = Soldier_Guard, a walk). `poke` ext+0x24 = 2 on one to compare stances | **Yes**: job command log plus poke |
| 3 | **Idle event-140 cadence.** Do Viking waits play once and freeze for the rest of 72 ticks? | Reaction delay to enemies entering AttackRange | Log animation and frame of an idle swordsman for 30 s: one fidget, frames held, a new wait about every 72 + few ticks | **Yes** |
| 4 | **Exact length of wait(4)** after a garrison or civilian shot or an empty scan: 52 or 53 ticks (§3.7)? | Tower and refuge fire rate | Log a Guard_House archer with no target: creature +0x34 counts 48, then runner +0x106 counts 4..0; count the ticks until the next scan | **Yes**: countdown columns |
| 5 | **Default hostility of single-player AI** (player kinds 1/2, kinds 3/4) | Whether unscripted AIs attack at start | `peek` the player table kinds at 0x4bcdf0 + i·0x33 and rel[a][b] at [P(a)+0x194+4b] at mission start, in a mission with an AI lacking SetDiplomacy | **Yes**: peek |
| 6 | **Regeneration gate and needs.** Food > 50 → +2 per 180 ticks; does beer (equipment bit 8) keep soldiers fed? | Healing between fights | `peek` life (+0x12a) and food (+0x126) of a wounded soldier every 180 ticks; compare beer-supported and not | **Yes**: peek over time |
| 7 | **Help-call gap (rings 0..6)** and the lone-archer-victim case | Group fights | Two idle swordsmen 3 cells apart, one shot by an archer from 10 cells: log both job commands | **Yes** |
| 8 | **Can occupants inside a house be hit?** | Garrison durability | Shoot a manned tower's door area and `peek` an occupant's life | **Yes**: peek |
| 9 | **Do late arrivals after the all-clear still shelter and shoot?** | Bell UX | Ring the bell, ring again at once, and log the job command (14) of civilians still walking | **Yes** |
| 10 | **Tribute direction** (which rel becomes 50/70) | Diplomacy | `peek` both rel entries before and after paying a level-1 tribute | **Yes** |
| 11 | **AI Attack/Defend a4 and a5**, condition modes 1/2, and AI flag +0x3218 | AI behaviour | Static: read the type-1/2 executors near 0x45efd6 and 0x461130. Probe: log AI soldiers' job commands and targets while an AI_MainTask_Attack fires | Partly |
| 12 | **Blood lifetime** (2000 ms real time): does pause stop it, and does speed change it? | Visual | `shot` captures at fixed intervals after a hit, paused and at speed 1 vs 10 | `shot` only |
| 13 | **Skeleton timing and permanence** | Visual | `shot` every tick after a kill, and again after 30 game minutes | `shot` |
| 14 | **What 0x8ad0 means** (an arrow launch suppressed) | Rare missing arrows | Watch archers for shot animations with no arrow; `peek` task slot +0x12 | Partly |
| 15 | **A killed carrier's load** (dropped or lost?) | Economy | Kill a loaded carrier and inspect the cell | No: observation |
| 16 | **Whether unit sounds stop above speed 10** | Audio | Listen at `speed 20` | No: listening |
| 17 | **Whether the tower's building window shows the bell button** (the handler accepts it) | UI | Open a finished tower's window | `shot` |
| 18 | **What the 1-in-4 Soldier_Guard relocation looks like** | Minor | Several soldiers stacked on one cell: log positions | **Yes** |
| 19 | **Can a melee soldier reach Guard_House (47)** through Assign workplace on a tower, and then hit distant cells? | Exploit or bug parity | Assign a swordsman to a tower's workplace and log task code and captured cell while an enemy is within 20 | **Yes** |

---

## 8. Staged implementation plan for traditions

### 8.1 Engine facts this plan builds on

These were read in the working tree:
- **Clock.** `viewer_sim_step` (viewer.odin:1064) → `viewer_jobs_sim_step` (viewer_jobs.odin:372) →
  `job_session_update`, then `viewer_economy_sim_step` → `economy_step` (economy.odin:337). `economy_step`
  runs every walker's task, then `update_walkers`, at 1/60 s.
  - Original durations convert through `original_ticks_to_seconds` and `ORIGINAL_TICK_SECONDS`
    (production.odin:29-77).
  - Timers carry their remainder (`task_wait` in economy_tasks.odin).
- **Settlers.** `Job_Session.settlers` holds every **human** of players 0..7 (job_session.odin:136-150), so
  soldiers of all players are settlers. Critters (player 255) are not.
  - Each settler has a walker (`economy.walker_of_settler`) with its own cell, path, step and `Walker_Task`
    (walkers.odin, economy_tasks.odin).
  - A player's walk order marks a walker `ordered` so the economy leaves him alone. This is the model for
    a combat-controlled walker.
  - Soldiers have no workplace, so their `Walker_Task.role` stays `.None` (economy_tasks.odin:52,
    `Walker_Role`).
  - Combat can own them either through a new `Walker_Role.Soldier` that `update_walker_task` skips, or
    through a `combat` flag next to `ordered`.
- **Settler UI hooks** (viewer_settler_gui.odin):
  - `settler_ring_commands` (line 148) builds the ring; `run_ring_command` (512) runs it.
  - `draw_settler_window` (818) draws the window; the heart and stat block go here.
  - `settler_window_buttons` (253).
- **Paths.** `pathfinding.odin`: A* on `Walk_Grid` with `Path_Goal{x, y, accept_adjacent}` and a per-step
  node budget (`PATH_BUDGET_PER_STEP`). `cell_steps` equals the original's 0x423e23. `cell_neighbours`
  has the right cells but in a different order (§2.3).
  - There is no "stop within range R" goal and no follow-a-moving-target mode yet.
- **Houses.** `House_Definition` (mission.odin:214) parses `State`, `Stock`, `Production` and `Level`, but
  not `ExplorationRadius`, `ConstructionSet`, `Ruin` or the fire `Overlay` lines. `Job_Workplace` is the
  per-placed-house record. No house condition exists yet.
- **Creatures.** `creatures.odin` counts `AttackDefense` and `AttackRange` as unmodelled. Slot 2000 is
  already resolvable (`creature_slot`).
- **RNG.** `Person_Rng` (person_colors.odin:162) is Park–Miller 16807. Reuse it as the sim RNG, with a
  separate instance for UI randomness.
- **Hearts.** `selection_heart_sprite(hp)` and `heart_colour` exist (selection.odin, person_colors.odin).
  Both call sites pass 200.

### 8.2 Timing rule for every stage

- Express each original duration as `original_ticks_to_seconds(n)` and count it down per 1/60 s step with
  remainder carry.
- Express each periodic gate as a timer with the same period:

  | Original gate | Period |
  |---|---|
  | needs | 180 ticks |
  | house update and budget refill | 12 ticks |
  | AI soldier top-up | 720 ticks |

- **Phase.** Inside one step, keep the original's order:
  1. For **each creature in table order**: its needs timer, then its animation (events fire here), then
     its brain.
  2. House timers.
  3. The landscape one-shot animator.
  4. Projectiles.

  When several creatures' events fall in the same 1/60 s step, resolve them in creature table order: the
  settler index, which follows the mission's creature order. This decides who lands a blow first when two
  soldiers would kill each other in the same tick.
- **Animation frame** f of a combat set is entered when elapsed ≥ f·0.083 s. Events fire on that crossing,
  and play-once sets hold the last frame.

### 8.3 Stages

Each stage is testable on its own. New files go in `src/cultures/`, with tests beside them as
`*_test.odin`, following the project's convention.

#### Stage 1: pure combat math

- **New** `combat_rules.odin` and `combat_rules_test.odin`:
  - `creature_damage(attack, defence)`;
  - `effective_attack(raw)` (0 → 10);
  - `house_damage(attack)`;
  - `house_max_condition(set)`;
  - `fire_stage(cond, max)`;
  - `arrow_flight_ticks(d)` and `spear_flight_ticks(d)`;
  - `attitude_category(v)`, `is_hostile`, `adjust_attitude` (clamp 0..100);
  - `cell_step(x, y, dir)` in the original's direction order;
  - `facing_toward(x1, y1, x2, y2)` (the 0x423d6c formula);
  - `turn_ticks(from, to, turn_speed)`;
  - `ring_cells(cx, cy, r)` (rings 1..r, the original walk order);
  - `blow_cells(P)` (P, then dirs 0..5);
  - `soldier_class(job)` and `soldier_rank(job)`.
- **Tests:** the §2.1 table, flight times for d = 1..25, the house examples (72 / 167 hits), the facing
  sector boundaries, the ring order, and Eskimo attack 1 against defence 0/20.
- **Data parsing:**
  - `creatures.odin` parses `AttackDefense` and `AttackRange` into the creature type (14 types).
  - `mission.odin` `House_Definition` gains `exploration_radius` (default 25), `construction_set`, `ruin`
    and the fire overlay bits.
  - Corpus checks: 14 combat types; State-128 house list; ExplorationRadius values.
- **No viewer change.**

#### Stage 2: diplomacy, life model and its display

- **New** `diplomacy.odin`:
  - a `[6][6]int` relation table with the §1.3 initialiser (player kinds: human = 1 for the local player,
    others as computer, marked [P] in the code comment);
  - `SetDiplomacy` read from StartUp. `mission.odin` currently counts it as unmodelled; use the
    `startup_commands` visitor pattern in job_session.odin.
- **New** `combat_life.odin`:
  - per-settler `life` (u8, 200) and `food`/`rest` if the needs model does not already own them;
  - the 180-tick needs timer (−10 food and rest; +2 if food > 50, else −1 ×5 with death);
  - `apply_creature_damage(victim, dmg, attacker_player)` with the full §2.6 order, and `kill_creature`
    (§2.5).
  - The flee and help-call hooks are stubs until stage 3; their absence is noted in the code comment.
- **Hearts:** pass real life into `selection_heart_sprite` at selection.odin:148 and viewer.odin:1657, and
  into the settler window (viewer_settler_gui.odin): heart plus `%d%%` text, and the stat block with
  sprites 233-236 and texts 313-316.
- **Tests:** regen and starvation over N timer periods; death at 0; relation init and SetDiplomacy parsing
  on synthetic scripts; the heart frame for life 0..200.

#### Stage 3: per-creature animation, targeting, chase and melee

- **Fix** `animation.odin`: Mode default 1, and attach EventSound to its Event. First audit housework and
  production sets that lack a Mode line, since they will now play once, which matches the original.
- **New** `creature_anim.odin`:
  - a per-creature animation player: set, start time, frame, finished;
  - events fired on frame entry;
  - the turn state (4 ticks per 60° step at TurnSpeed 64, showing walk frame 0 of each direction);
  - WaitAnimation choice with StartDirection and EndDirection.
  - This replaces `frame % len` for creatures that run it (viewer_economy.odin `set_animation_frame`).
- **New** `combat.odin`:
  - a `Combat_Soldier` per soldier settler: task (Waiting, Guard, Attack_Creature, Attack_House,
    Attack_Milestone), state, target and serial, captured cell P, stance (always 1);
  - the §3 state machines, driven from a new `combat_step` called from `viewer_jobs_sim_step` next to
    `viewer_economy_sim_step`;
  - combat claims a soldier's walker the way `ordered` does today.
- **Walker extensions** (walkers.odin, pathfinding.odin):
  - a per-step **stop intent** (stop as soon as the target, or any enemy, is within R, or within d < R for
    houses), checked in `walker_begin_step`;
  - a **follow** mode that re-paths toward the target's current cell when it moves, failing on no path
    or another region.
  - Do this after the other agent's per-creature movement lands, reusing its path queue and budget.
- **Enemy search:** `find_enemy(cell, R)` (ring rule for R ≤ 2, nearest-soldier-then-adult for R > 2) over
  the settlers. Add a spatial bucket index if the scan cost needs it.
- **The blow:** on event 134/136, run the help call, `blow_cells(P)` with house → creature → milestone,
  then damage.
- **Hit feedback:** civilian flight (`Civilian_Flight`, rings 1..3); the hit dip in the creature draw
  (head and cap only); skeleton placement on death.
- **Tests:**
  - deterministic duels (swordsman I vs spearman I: hits to kill, blow times at 9 + k·period ticks);
  - a target that steps away is missed;
  - a bystander in the cluster gets hit;
  - idle engage only within AttackRange;
  - the help call reaches ring 7 but not ring 6.

#### Stage 4: ranged combat and projectiles

- **New** `projectiles.odin`:
  - a pool with the 100-alive cap and immediate impact when full;
  - projectile fields: shooter and serial (a full-width serial; note the original's 16-bit bug but do not
    reproduce it), target cell, kind, flight ticks, arc;
  - stepped in the projectile phase;
  - the impact rule of §4.1 (tribe-3 no-op, centre-only house and milestone).
- **Draw:** particles_packed arrows 56..87 and spears 0..31 at 32 facings, the arc height, and the
  snowball circle.
- Archers engage within R and release on frame 8.
- **New** `particles.odin` for render-time particles (blood type 3, dust type 2) with real-ms lifetimes.
- **Tests:** flight landing step; an arrow voided by shooter death; the 7-cell spill hitting creatures only
  off-centre; no damage from an Eskimo-tribe player.

#### Stage 5: towers and buildings

- **New** `house_combat.odin`:
  - per placed house: condition (initialised to max for finished houses), damage-stage bits, defence
    flag, shot budget;
  - a 12-tick refill timer;
  - destruction (ruin landscape, stock loss via economy.odin, occupants ejected, BuildingDown);
  - repair +20 per step if constructors exist by then.
- **Tasks:** Guard_House (archer stationing within NumberOfWorkers role-8 slots, scans with the house's
  ExplorationRadius, the ~52-tick idle wait [P]); the alarm bell (rings 0..29 on the same connected area —
  the engine needs a region map, possibly from `Walk_Grid` connectivity); Civil_defense shooting.
- **Draw:** the fire overlay stages (house draw in viewer_map.odin / house_signs.odin) and dust.
- **Tests:** tower fire rates (civilians capped at 2 per 12 ticks; archers not capped); destruction ejects
  occupants alive; construction sites are damageable.

#### Stage 6: orders and UI

| File | Change |
|---|---|
| viewer.odin `viewer_right_click` | Attack an enemy creature or house (hostility gate, children refused, critters refused), with m1ok speech if audio exists |
| viewer_settler_gui.odin `settler_ring_commands` / `run_ring_command` | Sleep!, Eat! and Stop! for soldiers. Stop! clears to Soldier_Guard |
| selection.odin | Multi-selection with Shift/Ctrl, double-click by class within 20, groups 1..6, box select, group-move scatter (UI RNG). Today's selection holds one creature |
| viewer_house_gui.odin barracks window | The kit, rank, beer, release and leave options with the §1.5 costs and checks against the house stock; the 50×8 life bar |
| Defensible house window | The alarm-bell button (11046), info text 324/325, sprite 237 |
| Feedback | Red minimap markers on visible hits, Jingle_Horn throttle, messages 25/26 if a message window exists |

- **Tests:** the order gates as pure functions; the barracks transactions against stock; the double-click
  candidate set.

#### Stage 7: animals and critters

- Mostly negative work: guarantee critters (player 255, not settlers) are never targets and never hit.
- Keep hunting in the economy's job actions (instant kill, kind-0 spear). It is not part of combat.
- Bear and bison food lists are not combat.
- **Test:** an archer next to a bear and an enemy woman targets the woman; a bear on the blow cell is
  skipped.

#### Stage 8: computer AI

- **New** `ai.odin`:
  - parse the `[AI]` commands (data.md §11 layouts) into per-player AI state: tasks with priority and
    condition, conditions, default position, tribute lists, unit limit;
  - an update gate at tick % 12 == player (once per 12 ticks per player);
  - the per-soldier loop of §3.10 (search radius 18, defend return beyond 10, attack walk beyond r/2,
    drop targets outside r);
  - the 720-tick top-up when enabled.
- Mark a4/a5 and condition modes 1/2 [P] until §7 Q11 is settled.
- **Tests:** synthetic scripts produce the expected task records; condition triggers; an AI soldier drops a
  target that leaves the radius.

### 8.4 Cross-dimension leads

| Dimension | Lead |
|---|---|
| Needs | Food and rest (+0x126, +0x128) and starvation death belong with combat life |
| Production | The Mode default change makes play-once housework sets hold their last frame |
| Landscape | The FlagSet-8 one-shot animator (2 ticks per frame) fixes falling trees too |
| Missions | AddGoal 1 means player eliminated, and AddResult sets rel 71/50/0 (0x4309a3) |

---

## Appendix A. Refuted and uncertain claims, with the corrections applied

| Claim | Verdict | Correction used in this spec |
|---|---|---|
| data C7 / damage C6: the milestone is checked only on the centre cell, or a milestone hit ends the blow | Refuted | Melee checks milestones on all 7 cells and **continues** after removing one. Arrows check house and milestone only on cell 0, and a milestone ends the impact (§2.3) |
| data C19: garrisoned occupants all fire arrows directly, and the 2-per-second cap covers them | Refuted | Task 14 (civilians) launches directly, capped by the +0x74 budget. Task 47 (archers) plays its own attack animation and is uncapped (§3.7, §3.8) |
| data C10: player kind 1 is human, kind 2 is computer, so they start at 30 | Uncertain | Kinds 3 and 4 exist and the single-player AI writer is unknown. Marked [P], §7 Q5 |
| data mislabel: 0x412cf0 is a dying state | Corrected | It is the shooter's **player tribe**. A tribe-3 shooter's kind-2 projectile is a total no-op |
| behaviour C9 / animation c9: idle checks every 8-12 ticks, or one per roughly 78-tick cycle | Refuted (both) | Waiting uses 0x452c10 (mode 3), 72 ticks with no extra countdown. Viking waits play once, so each event-140 frame fires once per ~72-tick cycle. The pikeman's events are every 5 frames [P] |
| behaviour C18 / orders C23 / ranged C7: every hit victim that is not a soldier flees, with the help call inside 0x45bd1c | Refuted | Flight needs dmg > 0 and survival. The filter is WalkOn 0x100, not the soldier bit. Ring panic skips creatures with byte +2 in {1, 2, 3, 7}. The help call is in the impact routines, centred on the attacker for melee and the cell for arrows, and also fires on house hits |
| behaviour C21: the alarm covers rings 1..29 of non-soldiers | Refuted | Entrance cell **plus** rings 1..29, same area. The filter is WalkOn 0x100; the creature must have no task 14 and the house must not be a barracks |
| behaviour C25: swing ≈ 13 ticks | Uncertain | [P], §7 Q1 |
| ranged C14: stationing requires a finished house | Uncertain | Only entering requires flag 8. Capacity is NumberOfWorkers role-8 slots |
| ranged C26: occupants cannot be hit | Uncertain | [P], §7 Q8 |
| orders C15: the heart is shown only in 4 places and enemy life never | Uncertain | At least 9 UI readers, with %d%% text too. Enemy display unverified but unreachable through selection |
| orders C25: a sound plays only if rand ≤ factor | Refuted | Factor 0 means always play. Variance is added only if var ≠ 0 |
| animation c13: skeleton last frame at +24 ticks | Refuted | +23 for creature-phase (melee) deaths, +24 for projectile-phase deaths |
| data C21 / behaviour C22: which button is which stance | Confirmed code, but moot | Stance commands are unreachable from the UI, so stance is always 1 |
| Task-brief lead: 28 AttackDefense entries, some on animals | Wrong | 14 AttackDefense + 14 AttackRange lines, all soldiers |
| GAME_RULES.md: towers shoot by themselves, range and strength grow per occupant, villagers go to the nearest refuge, soldier table p.70-71 | Wrong | §4.3, §3.7. Soldier table [M p.54] |
| data verify / behaviour verify: wait(4) after a garrison shot is 4 ticks; ranged verify: 48 ticks | Conflict resolved by re-reading 0x452dbb | A creature wait of 12n plus an n-brain-tick countdown gives ≈ 52 ticks for n = 4 [P off-by-one] |
| behaviour.md: 1 tick = 5 repo steps | Superseded | Convert by real time (`original_ticks_to_seconds`); never step at 12 Hz |
