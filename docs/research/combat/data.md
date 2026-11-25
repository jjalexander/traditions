# Cultures (2000) combat: data and parsers

Dimension: the combat-relevant CIF data, where Cultures.exe parses and stores it, and what reads it.
Nothing in the repo was edited. Scratch helpers (scratch analysis, not kept) were used:
a keyword-table scanner, a mission-command histogram script,
a script that verifies every hand-decoded `sub`/`dec` dispatch chain against the fourcc tables,
a script that proves the exe's cell distance equals the repo's `cell_steps`, and a script
that decodes the animation Event-code switch.

Labels used throughout:
- **[V]**: verified in code (the address range is given).
- **[D]**: read directly from CIF data.
- **[M p.N]**: from the manual, using the page number printed in the manual text dump (scratch analysis, not kept). Each printed number is
  the **last line before a form feed**, so it is the footer of the page it ends. Proof: counting form
  feeds from the start of the file, PDF page block N ends with the printed number N throughout (block 4
  ends "4", block 31 ends "31", block 54 holds the soldier table). Block 3 contains only "3", which
  rules out reading the number as the header of the next page.
  - **Correction:** earlier notes (and possibly other researchers' notes) read the number as the top of
    the following page. Those citations are **one page too low**. Every citation below was recomputed
    by block count.
  - The manual's own table of contents uses yet another numbering (it puts Soldiers at 39). Do not mix
    the schemes.
- **[I]**: inferred, with the reason.

---

## 0. The facts an implementation depends on (summary)

| # | Fact | Evidence |
|---|---|---|
| 1 | `AttackDefense A D` gives byte A at type+0x1c2 and byte D at type+0x1c3. The attack getter returns **10 when A = 0**, so every creature without the field attacks with 10. | [V] parser 0x40288e-0x4028b0; getters 0x412133 (default 10) and 0x412156 |
| 2 | `AttackRange R G` gives byte R (attack radius) at +0x1c4 and byte G (guard or observation radius) at +0x1c5. Both are radii in map cells (hex steps). | [V] parser 0x402867-0x402883; getters 0x4120ff and 0x412119; radius use in 0x4555ab/0x436ba5; UI labels 315 "Attack radius" and 316 "Guard range" at 0x44ee33/0x44eea7; [M p.49, 54] |
| 3 | Damage to a creature = `A_attacker * (100 - D_victim) / 100` in integer division. There is **no random term**. | [V] melee 0x45b2e2-0x45b323; arrow impact 0x431a59-0x431b71 |
| 4 | Damage to a building = `A_attacker / 10` in integer division. | [V] 0x45b134-0x45b144 and 0x43198c-0x43199e; applied at 0x41a723 |
| 5 | Life is byte +0x12a of the creature's job/data object, clamped to 0..200. Every human **starts at 200**. The creature dies when it reaches 0. Every 180 ticks (15 s) a human with need +0x126 > 50 heals **+2**; otherwise it loses 5. | [V] 0x45a2ad-0x45a2e7 (clamp); 0x45a0f3 (init 0xc8); 0x45a3a7-0x45a421 (regeneration), called from 0x411908 only when tick % 180 == 0 (flag built at 0x41b536-0x41b555) |
| 6 | Building HP is word house+0x52. Maximum HP = 100 x (number of goods in its ConstructionSet). | [V] 0x40427b-0x40428d; 0x41a569 |
| 7 | One hit checks the target cell and then its 6 neighbours, in the order centre, dir 0..5. It damages only the first hostile house or hostile adult human it finds. Animals and children are never hit. | [V] 0x45b113-0x45b25d (direction table 0x4b582c = 100,0,1,2,3,4,5); 0x415b8c |
| 8 | Hostile is decided by a per-player attitude table, `rel[a][b]` (0..100). `rel <= 30` is enemy, 31..69 neutral, `>= 70` friend. Every hit sets the victim owner's attitude toward the attacker's owner down by 100, which makes the victim's side hostile. | [V] 0x41c0fa, 0x41c270, 0x41c1f9, 0x45bd38-0x45bd40, 0x41a737 |
| 9 | Simulation tick = 83 ms, so 12 ticks per second. An animation `Speed s` means `max(1, 12/s)` ticks per frame. Mission AI times are in **minutes** and are multiplied by 720 ticks. | [V] tick timer 0x41b7b4 (`cmp eax, 0x53` at 0x41b7c1, `add [esi], 0x53` at 0x41b7ea), 0x41b7f2 (/12 /60 formatting), 0x401000, 0x4297a5 and 0x429939 (`imul 0x2d0`) |
| 10 | The melee hit fires on animation event code 134 (swordsman, infantry) or 136 (spearman). The arrow or snowball launches on event code 135. | [V] switch 0x4141c1, dispatch table 0x45b65b; [D] z_animation_descriptions |
| 11 | Kit table at 0x4ab0c8: archer = bow (21) + tunic (15); swordsman = sword (22) + iron armour (23); spearman = spear (20) + leather armour (14). Each promotion costs 2 gold (11). Provisions cost 1 beer (26). Discharge returns only the weapon and armour. | [V] 0x4ab0c8 table; 0x4159b9; 0x415ecd-0x415f23 |
| 12 | A creature stationed in a building scans for enemies within the **house's** ExplorationRadius (type+0x1bc), not its own range. While the house has shots left (house byte +0x74, set to 2 once per second) it fires a kind-2 arrow with **its own** attack. | [V] 0x459885-0x459904 and 0x4592e0-0x459342; refill at 0x4197bf, decrement at 0x41a84d. Once per second: the tick % 12 test at 0x41b1cf-0x41b1db calls 0x41b771 (0x41b1df), which calls 0x419755 for every house (0x41b794) |

---

## 1. How Cultures.exe parses CIF files

Every CIF section is parsed the same way. A static table pairs each keyword string with a four-character
code (fourcc). A lookup routine maps each line's keyword to its fourcc, and the parser then branches on
the fourcc with `cmp`/`sub` chains. A field's name string therefore has **no direct code reference**; its
pointer appears only in the table. A scratch keyword-table scanner (scratch analysis, not kept) dumped every table.

| Routine | Role (inferred from use [I]) |
|---|---|
| 0x481210 | Opens a CIF by its ".ini" path (for example 0x4aa524 `ve_graphics\creatures\z_creature_descriptions.ini`). |
| 0x481b10(section) | Counts the sections with this name. |
| 0x481720(section) / 0x481840(section) | First section / next section with this name; returns 0 when there are none. |
| 0x481ac0 | Next line in the section; returns 0 at the section's end. |
| 0x482650(table, buf) | Reads the line's keyword and returns its fourcc from `table`; 0 when unknown. |
| 0x481de0 | Next integer argument; handles a leading '-' ([V] 0x481df1). |
| 0x481cd0 | Next string argument (pointer). |
| 0x481f20 | Type of the next token: 3 = number, 2 = string, anything else = end of line. |
| 0x481e70 | Next float. |
| 0x481d40(dst, n) | Copies the next string, up to n bytes. |

Keyword tables found in .data (table address, the code that pushes it, and what it parses):

| Table | Pushed at | Section / file | Keywords |
|---|---|---|---|
| 0x4ad0e8 (32) | 0x402322, 0x402565 | `[CreatureType]` in z_creature_descriptions | see §2 |
| 0x4ad040 (16) | 0x4019e3 | `[AnimationType]` in z_animation_descriptions | Name lib mode sped fram bobf bobs evnt evns sdir edir slib sos cgrt comm repl |
| 0x4ad200 (10) | 0x4082b2 | `[WalkData]` in z_walkdata_descriptions | name wa wva trnf wta wtax wscd wspd trns sfx |
| 0x4aa678 (29) | 0x4039dd | `[House]` in houses | see §6 |
| 0x4aa558 (4) | 0x403219 | `[Good]` in goods | name type gfx namt |
| 0x4aabb8 (8) | 0x407efa | `[TribeDescription]` in tribes | see §8 |
| 0x4aad20 (5) | 0x408833 | `[JobDescription]` in jobdescription | see §9 |
| 0x4abe18 (28) | 0x4281f4, 0x4282bf | mission `[StartUp]` | see §10 |
| 0x4abf00 (23) | 0x428f35 | mission `[AI]` | see §11 |
| stack table built at 0x42feb6 | 0x42ffec | mission `[Mission]` (goals) | AddGoal 'goal', AddResult 'resu', Name, Type, Text, Starttime 'time', StartText 'sttx', SetGoalText 'gotx' |

A scratch check script (scratch analysis, not kept) re-accumulated every `sub` constant in the chains decoded below; each one lands exactly
on a table fourcc.

---

## 2. `[CreatureType]`: the creature-type record

- **Location.** Record = `[0x4bcf80] + type*0x1d4` (0x1d4 = 468 bytes). It is allocated at 0x4022a3 and
  zeroed at 0x4022c5.
- **Parse passes.**
  - Pass 1 (0x402309-0x40235f) collects the distinct `Group` names into a list of 0x32-byte strings.
  - Pass 2 (0x4024b0-0x402bfc, `esi` = record) parses every field.
  - Fix-up (0x402c01-0x402c3b): for humans, ExplorationRadius 0 becomes **15**.
- **Defaults set per record before parsing** (0x4024b8-0x402506): RemapName 0xffff, ShadingFactor 0x80,
  AllowsJobType and ForbidsJobType lists 0xffff, EducatesJobType 0xffff, Corpse 0xffff, NameText 0,
  Size 0xaa (170).

| Keyword | fourcc | Handler | Offset and type | Notes [V unless marked] |
|---|---|---|---|---|
| Name | name | 0x402924 | +0x000 char[0x31] | strncpy, 0x31 bytes |
| Group | grp | pass 1 0x40232d; index at 0x40246e | +0x032 word, the group index | 0x402d57 looks the name up in the pass-1 list. Groups in the data: humans, animals, rabbits, fishes, sheeps, boars [D] |
| WalkType | wtyp | 0x402a6c | +0x034 count; entries at +0x036+i*4: walk-data index (0x408519(name)), then +0x038+i*4: id | lookup 0x402d9a(id) |
| Animation | anim | 0x402657 | entry +0x0b0+i*18: byte 0 | +0x0b2 = anim index (0x4020ab(name)), +0x0be = id, +0x0c0 = trailing number |
| AnimationX | anix | 0x4025ea | entry +0x0b0+i*18: byte 1 | +0x0b2..+0x0bc = 6 anim indices in the order E, SE, SW, W, NW, NE; +0x0be = id, +0x0c0 = trailing number. Count is the word at +0x0ae |
| WalkOn | wkon | 0x402abc | +0x164 word, OR of all arguments | getter 0x411fc2. It is passed as the pathfinder flags ([V] 0x45307e-0x45309c) |
| WalkRange | wran | 0x402aa5 | +0x166 word | getter 0x411fdb. It is the 4th argument of the pathfinder 0x4259c4, a search limit ([I] the depth in cells; not traced) |
| JobWalkRange | jwra | 0x40298e | +0x168 word | getter 0x411ff4. Used instead of WalkRange for job walks except task types 2 and 11..13 ([V] 0x453dd1-0x453df5) |
| Size | size | 0x402ae4 | +0x16a word | default 170 |
| Energy | ener | 0x402806 | +0x16c word | animals only in the data (rabbit 1200, sheep 1700, bears/bison 500). Its use is not traced |
| MasterJob | mjob | 0x402968 | +0x16e word | also fills job→type table `[mgr+0xc4+job*2]` = type, which 0x402d1e/0x402d2e read |
| AllowsJobType | ajob | 0x40274b | +0x170 word[10] | |
| ForbidsJobType | fjob | 0x4029bb | +0x184 word[2] | |
| EducatesJobType | ejob | 0x40281d | +0x188 word | |
| JobLevel | jolv | 0x4029a5 | +0x18a byte | |
| Equipment | equi | 0x4027de | +0x18c word, OR | **No soldier type has it** [D] |
| MasterType | mtyp | 0x402940 | +0x18e word, OR | 1 animal, 2 human, 4 male, 8 female, 16 child, 32 baby, 64 master, **128 soldier**. Predicates: 0x41203b (&1), 0x41201b (&2), 0x412059 (&4), 0x412079 (&8), 0x412099 (adult = (&0x30) == 0), 0x4120bd (&16), 0x4120de (&32). Bit 128 is tested inline (for example 0x415a3d and 0x45572d) |
| RemapName | rmap | 0x402bb6 | +0x190 word | 0x4078ac(name) |
| RemapRandom | rran | 0x402b12 | +0x1b4 count, +0x1b8 pointer to entries of 0x36 bytes | resolved with the RNG at 0x402ec4 |
| DisableShading | dshd | 0x402834 | +0x1bc word = 1 | |
| ShadingFactor | sfac | 0x402afb | +0x1be word | default 128 |
| ExplorationRadius | expr | 0x4028b5 | **+0x1c0 word (humans)** | fog-of-war reveal radius: 0x4127a9 calls 0x43672a(player, pos, r), human only. Default 15. Only the babies set it, to 1 [D] |
| AttackDefense | atde | 0x40288e | **+0x1c2 byte = attack, +0x1c3 byte = defence** | getters 0x412133 (returns 10 when 0) and 0x412156 |
| AttackRange | atra | 0x402867 | **+0x1c4 byte = attack radius, +0x1c5 byte = guard radius** | getters 0x4120ff and 0x412119 |
| AnimalFoodList | anfo | 0x402695 | **+0x1c0 dword pointer, +0x1c4 word count (animals)** | each 4-byte entry: byte kind (0 = creature group via 0x402d57, 1 = landscape group via 0x4051f2), word index |
| AnimalHuntable | anhu | 0x402689 | +0x1c6 byte = 1 | |
| AnimalNoNecessityToEat | anne | 0x4025de | +0x1c7 byte = 1 | |
| AnimalSimpleMovement | ansm | 0x402791 | +0x1c8 byte = 1 | |
| AnimalChildInterest | anci | 0x40273f | +0x1c9 byte = 1 | |
| NameText | namt | 0x402a11 | +0x1cc dword | text id; 0x402f96 returns the text |
| Corpse | crps | 0x402842 | +0x1d0 word | `[0x4bcac0]`→0x405152(name), a landscape/object index |
| ExternalAction | exta | 0x402a01 | (none) | logs "ExternalAction no more supported" (0x4aa500) |

### 2.1 The +0x1c0..+0x1c9 union [V]

- **Humans** use +0x1c0 = ExplorationRadius (word), +0x1c2/+0x1c3 = attack/defence, +0x1c4/+0x1c5 = the two ranges.
- **Animals** (MasterType bit 1) use the same bytes for the AnimalFoodList pointer (+0x1c0, 4 bytes) and its count (word +0x1c4).
- The free routine frees +0x1c0 only when `mtyp & 1` (0x402c7b-0x402cc8). Accessor 0x402f83 returns &+0x1c0 only for animals.
- **Consequence:** an animal's "attack" and "defence" bytes are the high bytes of a heap pointer. No combat code reads them for animals:
  - Targets must be human adults (0x4556e0-0x4556f3, 0x415bd2-0x415be5, 0x436cfc).
  - The hit paths skip animals explicitly (0x431a4f, 0x45b1cc).

### 2.2 The "28 AttackDefense entries, some on animals" lead is wrong [D]

- The two CIF dumps of the creature descriptions (scratch analysis, not kept) are the same
  file: 1994 lines each, and `diff` of their non-empty lines prints nothing.
- Each holds **14** AttackDefense and 14 AttackRange lines, every one on a human soldier type. So 28 is
  14 counted twice.
- **No animal has AttackDefense or AttackRange.** Bears, boars and bison have only AnimalHuntable,
  Energy and Corpse.

### 2.3 Every creature type that carries combat data [D]+[V]

The attack animation is the type's AnimationX with id 2000. Its event is "frame:code", from
z_animation_descriptions (§4). Frames are counted from 0; at Speed 12 each lasts one 83 ms tick.

| Name | MasterJob | mtyp | Attack / Def | Attack radius / Guard | Attack anim (frames, event) | Class predicate [V] | Rank 0x40303e [V] | NameText |
|---|---|---|---|---|---|---|---|---|
| soldier_a (Swordsman I) | 82 | 2 4 128 | 50 / 50 | 1 / 12 | Attack_Infantry (11, 9:134) | swordsman 0x402fdf | 0 | 64 |
| soldier_b (Swordsman II) | 83 | 2 4 128 | 60 / 55 | 1 / 12 | same | swordsman | 1 | 65 |
| soldier_c (Swordsman III) | 84 | 2 4 128 | 70 / 60 | 1 / 12 | same | swordsman | 2 | 66 |
| spearman_a | 85 | 2 4 128 | 20 / 30 | 2 / 12 | Attack_Pikeman (9, 2:136) | spearman 0x403003 | 0 | 67 |
| spearman_b | 86 | 2 4 128 | 25 / 30 | 2 / 12 | same | spearman | 1 | 68 |
| spearman_c | 87 | 2 4 128 | 30 / 30 | 2 / 12 | same; walks with `Walk_pikeman_fast` | spearman | 2 | 69 |
| archer_a | 79 | 2 4 128 | 15 / 20 | 8 / 12 | Attack_Archer (26, 8:135) | archer 0x402fb1 | 0 | 70 |
| archer_b | 80 | 2 4 128 | 25 / 20 | 12 / 12 | same | archer | 1 | 71 |
| archer_c | 81 | 2 4 128 | 35 / 20 | 18 / 12 | same | archer | 2 | 72 |
| indian archer | 40 | 2 4 128 | 20 / 15 | 12 / 12 | Attack_Archer_Indianer (41, 14:135) | archer | 0 | 70 |
| indian soldier | 41 | 2 4 128 | 60 / 30 | 1 / 12 | Attack_Infantry_Indianer (16, 11:134) | none | 0 | 64 |
| indian spearman | 42 | 2 4 128 | 20 / 20 | 2 / 12 | Attack_Pikeman_Indianer (17, 2:136) | none | 0 | 67 |
| escimo spearman | 43 | 2 4 128 | 25 / 30 | 2 / 12 | Attack_Pikeman_Eskimo (17, 2:136) | none | **1** | 67 |
| escimo archer | 44 | 2 4 128 | **1** / 20 | 8 / 12 | Attack_SnowBall_Eskimo (39, 23:135) | archer | 0 | none |

Notes on the table:
- **Manual.** It gives the nine Viking values identically and calls the second range "observation
  radius". In-game, text 316 calls it "Guard range" [M p.54 (16.2 soldier table), p.49 (14.6.8.4)].
- **Class predicates are hard-coded on MasterJob** [V].
  - 0x402fb1 is the archer test: soldier flag and job in {40, 44, 79..81}.
  - 0x402fdf is the swordsman test: job in 82..84. 0x403003 is the spearman test: job in 85..87.
  - The Indian soldier and spearman and the Eskimo spearman match no predicate. So the barracks
    discharge code (0x415ecd) returns no kit for them.
- **Rank 0x40303e** maps job to 0, 1 or 2 and is used at 0x45c0d9 to choose `OverlayRange` index rank+9
  (the rank sign, §8). The Eskimo spearman maps to rank 1.
- **Snowballs do no damage.** The Eskimo archer's attack of 1 gives 0 against any defence of 1 or more
  and 0 against buildings (1/10). It does 1 point to a creature with defence 0.
- **Every soldier** has `WalkOn 1 4 64 256 512`, `WalkRange 150` and `JobWalkRange 100`. Civilians have
  `WalkOn 1 4 64`. Bits 256 and 512 are soldier-only walk permissions. Lead for the pathing researcher.

### 2.4 Which creatures can fight [V]

- **Attacking.**
  - Any creature whose task reaches an attack animation (§4) can attack.
  - Soldier task types (13, 43, 44 and 45 in the 0x4568dd jump table 0x459f68) check targets against
    AttackRange or Guard range.
  - Creatures garrisoned in a building fire using the house's radius (§6.3).
  - A creature with no AttackDefense attacks with the default 10 (0x412133).
- **Being hit.** Only **human adults** that some attacker regards as enemy can be hit or targeted.
  - 0x415b8c returns the first creature on a cell that is human, adult and not of the attacker's player.
  - 0x436ba5 and 0x4555ab add the hostility test.
  - Children, babies and all animals are immune to combat damage. Hunting uses a separate projectile
    kind (§5) and the anim `Work_SpearThrow`.
- **Players.** Only players 0..5 have an attitude table (0x42a3d9 requires `player < 6` and an active
  slot). Creatures of player 255, the neutral critters placed by `SetCreature 255 ...`, are never hostile
  and never hostile toward anyone.

---

## 3. Damage, life and death: formulas and constants

### 3.1 Creature target (melee and arrow) [V]

```
dmg = attack(attacker) * (100 - defence(victim)) / 100     ; signed 32-bit, integer division
victim.life = clamp(victim.life - dmg, 0, 200)             ; 0x45a2ad; dies when it reaches 0
```

- **Melee** applies it at 0x45b2e2-0x45b323. The animation event fires at 0x45b101.
- **Arrows** apply it at impact, 0x431a59-0x431b71:
  - It reads **the shooter's current attack at impact time**.
  - It skips the hit if the shooter is gone. 0x4318e5 tests `byte [creature] != 0` and 0x4318fc
    compares the stored serial with `[creature+0x38]`.
  - It also skips the hit if 0x412cf0(shooter) == 3 (0x43197c; a state code, [I] dying or dead).
- 0x45bd1c(dmg, attacker_player) is the routine that applies damage:
  - It first applies the attitude penalty: `rel[victim_owner][attacker_owner] -= 100` via 0x41c1f9,
    clamped to 0..100.
  - If dmg == 0 it stops there (0x45bd45). Otherwise it spawns a hit particle near the victim when that
    spot is visible (0x4367c6 → 0x431f55, particle -4) and raises "under attack" feedback for the local
    player (0x4353a2, 0x45df57).
  - If dmg > 6 it plays sound "ManHit" (0x4b5858 at 0x45bdd5).
  - It then subtracts the life (0x45a2ad(-dmg)), and death handling follows from 0x45bdff.
- **Life** is `byte [obj+0x12a]`, where obj = 0x412f1f(creature) is the job/data object. Range 0..200
  (0xc8). The GUI at 0x450181-0x450193 shows it as `life * 100 / 200` percent.
- **Starting life is 200** for every human: the data-object initialiser sets `byte +0x12a = 0xc8` at
  0x45a0f3. The same initialiser sets the neighbouring words:
  - +0x126 starts at 1500 (0x5dc) for babies, otherwise `3000 + rnd % 8000`;
  - +0x128 starts at 4000 (0xfa0) for babies, otherwise `8000 + rnd % 2000` (0x45a0a7-0x45a0e8).
  - Both are clamped to 0..10000 (0x45a241, 0x45a277). [I] they are needs; +0x126 behaves like food.
- **Regeneration and starvation** [V]: 0x45a3a7 runs for each human from the creature update 0x4118dd
  (0x411908) only when its second flag is set. That flag is `tick % 180 == 0`, built at 0x41b536-0x41b555
  and passed at 0x41b734, so it runs **once every 15 s**. Each run:
  - for non-babies, +0x126 and +0x128 each drop by 10;
  - if +0x126 > 50 (0x45a3f4), **life += 2** (0x45a402);
  - otherwise life drops by 1 five times (0x45c114 at 0x45a40d, loop up to 5, stopping on death), so -5.
  - So a wounded but fed soldier regains 8 HP per minute; full recovery from 1 to 200 takes about 25 min.
- **AI soldier top-up** [V]: once a minute (0x45f5c5-0x45f5d4, seconds % 60 == 0; each AI player updates
  once per second on tick % 12 == player, 0x45dff0-0x45e02a), if `[AI+0x3218] != 0`, 0x460ed2 gives every
  soldier of that AI player +5000 to both needs and **+10 life**. Who sets +0x3218 is not traced.

### 3.2 Building target [V]

```
dmg_house = attack(attacker) / 10                          ; 0x45b134-0x45b144 (melee), 0x43198c-0x43199e (arrow)
house.hp  = house.hp - dmg_house                           ; 0x41a569; word house+0x52; <=0 → destroyed
house.maxhp = 100 * construction_set[type.ConstructionSet].count   ; 0x40427b
```

- 0x41a723 first sets `rel[house_owner][attacker] -= 100` (0x41a73b).
- When the house survives, 0x41a5d6-0x41a63e sets the damage-overlay bits: N = min(5, (max - hp) * 6 / max)
  bits at house+0x64, bits 4..8.
- When hp reaches 0 or below, 0x41a723 returns 0. The owner's counter at `[P(owner)+0x1b4+attacker*4]` is
  incremented (0x41c0dd), and the caller destroys the house (0x41833a(id, 1) at 0x45b2b3 and 0x431b37).
- **Construction-set table** at 0x4aa628, 12 bytes per set: a word count, then up to 10 goods-type bytes.

| Set | Goods | Count | Max HP | Houses using it [D] |
|---|---|---|---|---|
| 0 | wood x3, leather | 4 | 400 | tents, maya_tower, maya_barrack, indians_* (indians_war_tent and indians_tower included) |
| 1 | wood x3, grain, clay | 5 | 500 | stock_house (warehouse), **tower_house**, merchant_house, mines and others |
| 2 | wood x3, stone x2, grain | 6 | 600 | workshops and homes, maya_stock and others |
| 3 | wood x3, stone x4 | 7 | 700 | no house uses it |
| 4 | wood x3, stone x7 | 10 | 1000 | **barracks_house**, temple, the three headquarter houses |
| 5 | stone x4 | 4 | 400 | eskimoes_* |

  The manual's building costs agree with these sets. The warehouse (16.3.16) and the defence tower
  (16.3.32) each cost 3 wood, 1 wheat and 1 clay [M p.59, p.65]. The barracks (16.3.15) and the temple
  (16.3.30) each cost 3 wood and 7 stone [M p.60, p.65].
- BuildTime is rounded up to a multiple of the set's goods count when the house is loaded
  (0x404040-0x404073).

### 3.3 Worked numbers (from full life 200, verified at 0x45a0f3; damage per hit / hits to kill; ignores the +2 per 15 s regeneration)

| Attacker \ Defender (D) | Sw I 50 | Sw III 60 | Sp any 30 | Ar any 20 | Civ 0 | House |
|---|---|---|---|---|---|---|
| Sw I (50) | 25 / 8 | 20 / 10 | 35 / 6 | 40 / 5 | 50 / 4 | 5 |
| Sw III (70) | 35 / 6 | 28 / 8 | 49 / 5 | 56 / 4 | 70 / 3 | 7 |
| Sp I (20) | 10 / 20 | 8 / 25 | 14 / 15 | 16 / 13 | 20 / 10 | 2 |
| Sp III (30) | 15 / 14 | 12 / 17 | 21 / 10 | 24 / 9 | 30 / 7 | 3 |
| Ar I (15) | 7 / 29 | 6 / 34 | 10 / 20 | 12 / 17 | 15 / 14 | 1 |
| Ar III (35) | 17 / 12 | 14 / 15 | 24 / 9 | 28 / 8 | 35 / 6 | 3 |
| Civilian / any type with no AttackDefense (10) | 5 / 40 | 4 / 50 | 7 / 29 | 8 / 25 | 10 / 20 | 1 |
| Escimo archer (1) | 0 | 0 | 0 | 0 | 1 / 200 | 0 |

A tower (500 HP) needs 72 hits from a Swordsman III, or 500 from an Archer I.

### 3.4 Which cells a hit touches [V]

- **Melee** (0x45b101-0x45b25d): base cell = the job object's stored target cell (+0x10a/+0x10c, read by
  0x452ccc, set by 0x452da6 when the target is acquired). The loop then visits up to 7 cells:
  - Order: centre, then neighbour directions 0..5 (byte table 0x4b582c = `64 00 01 02 03 04 05`, where 100
    means "no step").
  - At each cell the house is checked first (0x41e78d/0x41e7c0 plus hostility), then the creature
    (0x415b8c plus hostility), then the border-stone case below.
  - The first hit ends the loop.
- **Arrow impact** (0x4319a1-0x431af5) makes the same 7-cell scan around the aimed cell, using
  0x423eda(i-1) for i = 1..6.
- **Border stones.** On the centre cell, if 0x45621f(cell, 90) holds ([I] a border-stone/milestone
  object, id 0x5a) and the territory owner of the cell (0x41eab1) is an enemy, two things happen:
  - `rel[attacker][owner] -= 100`;
  - the object is removed with 0x41e25a ([V] 0x45b1f7-0x45b254 and 0x431a9f-0x431b98).
- **Randomness.** No RNG call appears in either damage path.
  - The RNG is 0x41be55 → 0x48d600 on state `[[0x4bcb58]+0x14]`. It is a Park-Miller "minimal standard"
    Lehmer generator, `s = s*16807 mod (2^31-1)` (Carta's split, 0x48d600-0x48d671). Callers reduce the
    result with `div`.
  - One combat-adjacent call is at 0x45917e (`test al, 3` → a 1-in-4 branch in the soldier task).
    Mechanics lead.

---

## 4. Animations: ids, events and timing

### 4.1 Animation ids on creature types [D]

| Id | Meaning | Who has it |
|---|---|---|
| 1000 | eat (DoEat) | all |
| 1001 | sleep | all |
| 1002 | pick up | all |
| 1003 | drop | civilians |
| 1005 / 1007 / 1008 / 1009 | religion / speak / happy / snuggle | civilians, women |
| **2000** | **the type's primary action** | soldiers: their attack (AnimationX). Also berry pickers, the woman and children (`*_Walk_E`), sheep (`Sheep_Work`). **Not attack-specific** |
| 2001..2008 | further job actions | craftsmen |

- The trailing number after the id is always 0 in the data (305 lines). It is stored at +0x0c0 and its
  use is not traced.
- **Lookup** [V]: 0x402dcd(type, id, dir) returns the anim index. For an AnimationX entry it returns
  word +0x0b2+dir*2, with dir 0..5 = E, SE, SW, W, NW, NE; dir 10 is treated as 5 and dir 11 as 2.
- **Play-by-id** helper 0x452c10(id, &target_pos): it faces the target (0x41269f) and plays the anim.
  Soldier code passes it 2000 (`push 0x7d0`) at three sites:
  - 0x458923, with the call at 0x45892a;
  - 0x459621, with the call at 0x459626 (task 44, attacking a house);
  - 0x458d42, a shared tail whose call is at 0x459996. Task 47 state 1 reaches it on a hit
    (0x459342 → 0x459504 → 0x458d41), and so does task 45 (0x4594fe → 0x459504).
- **No hit, death or fall animation exists.**
  - No creature type defines an id for one.
  - No `[AnimationType]` name in z_animation_descriptions contains die, dead, death, hit, fall, hurt,
    wound or kill. The full list of name stems was checked.
  - Being hit shows only the particle at 0x431f55 (§3.1). What a death looks like (a corpse or a grave)
    is a lead for another researcher; the human types have no `Corpse` field.

### 4.2 `[AnimationType]` fields that matter [V]

- **Record.** `[0x4bcf78] + i*0x104`. The parser starts at 0x4019e3.
- **Speed** `sped` (0x401c77): word +0x34. Then +0x36 = `max(1, 12 / Speed)` ticks per frame (0x401000).
  Every attack anim has Speed 12, so 1 tick (83 ms) per frame.
- **Frames** `fram` (0x401cfb): word +0x38. Duration = Frames x ticks per frame (0x401014).
- **Replays** `repl` is stored at +0x32 and decides looping in 0x414b97.
- **Event** `evnt` (0x401bd7): 6-byte entries at `[+0x100]`, count +0x3c: word frame, word code, optional
  word parameter.
  - 0x414bef matches `entry.frame == current_frame`.
  - 0x414bb2 reports an event only on the first tick of that frame (sub-tick counter +4 == 0). So the
    first number is a 0-based frame index.
- **Event codes** → sub-events of 0x45ae9e. The switch is at 0x4141c1; code-101 indexes byte table
  0x414317 and then jump table 0x4142bf.

| Code | Sub-event → handler | Meaning |
|---|---|---|
| 101 | sound | plays `EventSound` (0x41289c) |
| **134** | 15 → 0x45b101 | melee hit (swordsmen and infantry) |
| **135** | 16 → 0x45b32d | launch projectile kind 2: `0x431646(shooter, target_x, target_y, 2)`. Skipped when the job object's word +0x12 is 0x8ad0 ([I]) |
| **136** | 17 → 0x45b101 | melee hit (spearmen); same handler as 134 |
| **140** | 21 → 0x45b614 | idle auto-scan: unless creature flag 0x40 is set, scan within **AttackRange[0]**; on a hit, push attack task 0xd (0x452a00) |
| 138 | 19 → 0x45b5da | sets a tree on fire ("fire_tree") |
| 800 | (projectile handler) | the stork landing (`animal_Storch`, 0x431dae); **not combat** |

- **Where code 140 appears** [D]: only in the soldiers' wait animations (`wait_Archer`,
  `wait_Infantry_1/2`, `wait_Pikeman_1/2` and the Indian variants), 2 to 5 times per loop.
  - Example: `wait_Pikeman_1` fires at frames 5, 10, 15, 20 and 25.
  - So an idle soldier re-checks its attack radius about every 5 to 9 ticks.
- **Hit-frame timing** at 12 fps [D]:

| Unit | Hit or release frame | Loop length |
|---|---|---|
| Swordsman | 9 (0.75 s) | 11 frames (0.92 s) |
| Spearman | 2 (0.17 s) | 9 frames (0.75 s) |
| Viking archer | 8 (0.67 s) | 26 frames (2.17 s) |
| Indian swordsman | 11 | 16 frames |
| Indian archer | 14 | 41 frames |
| Indian and Eskimo spearman | 2 | 17 frames |
| Eskimo snowball | 23 | 39 frames |

  Whether attacks chain back to back, so that the loop length is the attack period, belongs to the
  combat-mechanics researcher ([I] likely).

---

## 5. Projectiles [V]

- **Launch:** 0x431646(shooter_id, x, y, kind). It takes a slot from pool 0 (0x43158b(0)). With no free
  slot, the impact 0x43192e happens **immediately** (0x43165c-0x43166a).
- **Flight time** in ticks, with d = 0x423e23 cell distance from the shooter:
  - kind 2 (arrow or snowball): `2*d/3 + 1`, arc factor 0.15 (0x4a56f8);
  - other kinds: `2*d + 3`, factor 0.6 (0x4a56f0);
  - minimum 3 (0x4317a0-0x4317f8). Arc height = d x factor + 0.3 (0x4a56e8).
  - Example: an Archer III at d = 18 flies 13 ticks (about 1.08 s).
- **Each tick** 0x431808 advances the projectile. On arrival it calls 0x43192e(shooter, x, y, kind)
  provided the shooter still exists with the same serial.
- **Impact by kind:** kind 2 gives the damage in §3. Kind 0 sends the shooter sub-event 8 (0x431b9a; [I]
  the hunter's spear throw). Kind 1 does nothing.

---

## 6. `[House]`: the house-type record and the defence fields

### 6.1 Record [V]

- **Location.** `[0x4bcf84] + type*0x6b8`. Parsed at 0x4038a4-0x4040a8. The handlers address it as
  `esi = record+0xe0` (0x40397a); every offset below has had 0xe0 added back.
- **Defaults.** NumberOfWorkers 1, Production 100/25, **ExplorationRadius 25**, EntryPoint -1, Inhabitant
  0xffff, Ruin 0xffff.

| Keyword | fourcc | Handler | Offset and type | Notes |
|---|---|---|---|---|
| Name | name | 0x403c32 | +0x000 char[0x24] | |
| GroupName | gnam | 0x403c6d | +0x024 char[0x24] | |
| State | stat | 0x403e99 | **+0x048 word, OR** | bit getters: 8 store 0x419dff; 32 school 0x419e1a; 64 barracks 0x419e3d; **128 refuge/defensible** 0x41a10c/0x41a14e/0x41a180; 512 test at 0x41a520 |
| Level | leve | 0x403c3c | +0x04a word | |
| Inhabitant | inha | 0x403c53 | **+0x04c word[10]** | job ids allowed to live or work there |
| NumberOfWorkers | work | 0x403ef5 | +0x060 word | |
| EntryPoint | entp | 0x403bcb | +0x064 dword x, +0x068 dword y | |
| BuildGroundDeltaHeight | bgdh | 0x403b77 | +0x06c word | |
| TempLandscape | tlsc | 0x403f26 | +0x06e word | warns if that landscape has no base or extended area |
| TempSetMacroMap | tsmm | 0x403f09 | +0x070 char[0x24] | |
| TempRemoveMacroMap | trmm | 0x403f10 | +0x094 char[0x24] | |
| BuildTime | blti | 0x403ada | +0x0b8 word | rounded up (§3.2) |
| BuildLayer | blla | 0x403b25 | +0x0ba count, entries at +0x0bc+n*8 | |
| BuildShadowLayer | blsl | 0x403aee | +0x0dc, +0x0de (= -1), +0x0e0, +0x0e2 words | |
| SignOffset | sign | 0x403d49 | +0x0e4 flag, +0x0e8, +0x0ec | |
| Smoke | smok | 0x403d0c | +0x0f0 flag, +0x0f2, +0x0f4, +0x0f8 | |
| Ruin | ruin | 0x403d6e | +0x0fc word | |
| Door | door | 0x403a58 | +0x0fe flag, +0x100, +0x102, +0x104, +0x108, +0x10c | |
| Stock | stoc | 0x403fbd | +0x110 count, entries at +0x114+n*16: byte out, word good, word cap, word, dword, dword | |
| StockGFX | stog | 0x403f7d | +0x194 count, entries at +0x196+n*4 | |
| Production | prof | 0x403de3 | +0x1b6, +0x1b8 words | |
| ConstructionSet | cogo | 0x403ab2 | **+0x1ba word** (the last value wins) | max HP (§3.2) |
| ExplorationRadius | expr | 0x403c7a | **+0x1bc word** | the **garrison scan radius** (§6.3) |
| Overlay | over | 0x403e0c | +0x1c0 count, entries at +0x1c4+n*20 | |
| AdditionalBasePoint | abpo | 0x403b8b | +0x674 count, entries at +0x678+n*4 | |
| NameText | namt | 0x403c1c | +0x698 dword | |
| OnlineHelpJump | onlh | 0x403c91 | +0x69c flag, +0x6a0, +0x6a4 | |
| RandomRemap | ranr | 0x403d8b | +0x6a8 count (at most 5), +0x6ac word[5] | |
| Value | valu | (none) | (none) | in the table but no handler, and no house uses it |

**houses.cif has no attack, shoot-range, shoot-strength or capacity field for towers.** Defence comes
from State bit 128 together with ExplorationRadius, ConstructionSet (HP) and Inhabitant.

### 6.2 Defence-relevant houses [D]

| House | State | Inhabitant jobs | ExplorationRadius | Workers | Set → HP |
|---|---|---|---|---|---|
| tower_house | 2 4 **128** | 79 80 81 (archers I-III) | 20 | 3 | 1 → 500 |
| stock_house (warehouse) | 2 4 8 **128** | 60 17 79 80 81 | 15 | 5 | 1 → 500 |
| headquarter_house / _ship_ / _tent_ | 2 4 8 **128** | 60 17 79 80 81 | 15 | 5 | 4 → 1000 |
| stock_tent (supply tent) | 2 4 8 (**no 128**) | 60 17 79 80 81 | 20 | 3 | 0 → 400 |
| barracks_house | 2 4 **64** | 60 17 (carriers) | 15 | 5 | 4 → 1000 |
| maya_tower / maya_barrack | 2 4 128 512 1024 | 79 80 81 | 20 / 15 | 3 | 0 → 400 |
| maya_stock / eskimoes_stock / indians_stock | 2 4 8 128 512 1024 | 60 17 | 15 | 3 | |
| indians_war_tent / indians_tower | 2 4 128 512 1024 | 40 (indian archer) | 20 | 3 | 0 → 400 |
| eskimoes_barracks | 2 4 128 512 1024 | (none) | 15 | 1 | 5 → 400 |

- **Barracks stock** [D]: goods 20 spear, 14 leather armour, 21 bow, 15 tunic, 22 sword, 23 iron armour,
  11 gold and 26 beer, each with capacity 100 (`Stock 0 g 100 0 0 0`).
- **The supply tent is not defensible.** It lacks bit 128. This matches the manual, which says the
  Vikings can defend a warehouse but not a supply tent [M p.27, 11.11.3.1].
- **Bit 128 is the alarm and refuge flag.** 0x41a10c, 0x41a14e and 0x41a180 toggle, set and clear instance
  flag 0x20 only when the type has bit 128 and the instance has flag 8, and call 0x417a42(id, on/off).
  The manual says only warehouses and main warehouses have the defence-mode button [M p.47, 14.6.6.6],
  so a tower would differ only in its UI ([I]). Manual 13.3 [M p.32] describes towers as refuges too:
  after the alarm, every Viking inside, men, women and children alike, shoots arrows at approaching
  enemies. That fits the garrison code in §6.3, where each occupant fires with its own attack (10 for a
  civilian).

### 6.3 Garrison fire [V]

These are the task states for a creature attached to a house, in jump table 0x459f68:
- **Task 14, state 2** (0x459885-0x459904), the creature inside house `[obj+0x110]`:
  - if `house.byte+0x74 > 0`, it calls 0x4555ab(radius = **house type +0x1bc**);
  - on a hit it calls `0x431646(self, tx, ty, 2)`, a kind-2 arrow whose damage is **this occupant's own
    attack** (archer 15/25/35; civilian default 10), and decrements +0x74 (0x41a84d);
  - it then waits with 0x452dbb(4) and repeats.
- **Task 47, state 1** (0x4592e0-0x459342) makes the same scan using the creature's **workplace** house
  (0x4121ce) type +0x1bc. On a hit it stores the target (+0x12/+0x14) and plays anim 2000 at it
  (0x459342 → 0x459504 → 0x458d41, `push 0x7d0` at 0x458d42, call 0x452c10 at 0x459996). The damage then
  comes from that anim's event (§4.2): an archer's code 135 launches an arrow.
- **Shot budget.** House byte +0x74 is set to **2** in the per-house update 0x419755 (0x4197bf) for houses
  not under construction. That update runs for every house once per second: the `tick % 12 == 0` test is
  at 0x41b1cf-0x41b1db, the call 0x41b771 is at 0x41b1df, and 0x41b771 loops over all houses calling
  0x419755 (0x41b794).
  - So a garrisoned building fires at most 2 task-14 arrows per second in total. Only one writer of +0x74
    was found, so this cap is medium confidence.
  - The manual says a tower holding up to 3 archers gains range and defensive strength [M p.65, 16.3.32],
    and 13.3 says more archers defend it better [M p.32]. In code the range is fixed (the house radius),
    so "strength" can come only from the occupants' attack values. **Open:** an in-game test with 1
    archer against 3 would show whether some other writer raises the budget.
- **Radii.** Tower 20 cells; warehouse and headquarters 15. These are larger than any Viking archer's
  attack radius except an Archer III (18).

---

## 7. Goods and the soldier kit [V]

**Goods types** [D] (goods.cif `Type`, name from ongame_goods):

| Type | Good |
|---|---|
| 11 | gold |
| 14 | "Clothing A" = leather armour |
| 15 | "Clothing B" = tunic |
| 20 | spear |
| 21 | bow |
| 22 | sword |
| 23 | iron armour |
| 26 | beer |

**Barracks command table** at 0x4ab0c8, 8 bytes per row: byte good1, byte good2 (0xff = none),
byte count1, byte count2, word new MasterJob, word required MasterJob (0xffff = any non-soldier).

| Command | good1 x n | good2 x n | Result job | Requires job |
|---|---|---|---|---|
| 0 | bow (21) x 1 | tunic (15) x 1 | 79 archer I | any non-soldier |
| 1 | gold (11) x 2 | none | 80 archer II | 79 |
| 2 | gold x 2 | none | 81 archer III | 80 |
| 3 | sword (22) x 1 | iron armour (23) x 1 | 82 swordsman I | any non-soldier |
| 4 | gold x 2 | none | 83 | 82 |
| 5 | gold x 2 | none | 84 | 83 |
| 6 | spear (20) x 1 | leather armour (14) x 1 | 85 spearman I | any non-soldier |
| 7 | gold x 2 | none | 86 | 85 |
| 8 | gold x 2 | none | 87 | 86 |
| 9 | beer (26) x 1 | none | (no change) | any |

- **Which commands are offered** (0x4159c3-0x415a8c): a row whose required job equals the creature's job;
  or a 0xffff row for a non-soldier; plus command 10 (discharge) for soldiers.
- **Discharge** (command 10, 0x415ecd-0x415f2b) returns exactly one weapon and one armour to the barracks
  stock by job range: 79..81 → 21 + 15; 82..84 → 22 + 23; 85..87 → 20 + 14. **The promotion gold is not
  returned.** The creature then becomes a civilian (0x412945).
- **Command 11** sends the creature out of the barracks (0x455973).
- **Manual** [M p.31 (13.2.2 recruiting, 13.2.3 promotion), p.32 (13.2.4 provisions, 13.2.5
  discharging), p.48 (barracks window)]: the same kits, 2 gold per rank, and beer as provisions.
  Discharge leaves the weapons and uniform in the barracks.

---

## 8. `[TribeDescription]` [V]

- **Location.** Record = `[mgr+0x254] + id*0x2cc`; 5 tribes. Parsed at 0x407e60-0x408187.
- **Nothing combat-specific.** The tribe record has no combat values. A mission's `Tribe <player> <id>`
  only selects the house and job set (§10).

| Keyword | fourcc | Offset |
|---|---|---|
| TribeId | trid | selects the record (0x4080d1) |
| AllowedHouses | alho | byte [rec+house] = 1, for 100 houses |
| StartHouses | stho | byte [rec+0x64+house] = 1 |
| AllowedJobs a b | ajob | bytes [rec+0xc8+j] = 1 for j in a..b, j < 100 |
| JobsAllowsHouse job house | jaho | rec+0x130+i*4 (word job, word house); count +0x12c, at most 40 |
| HouseNeedsHouses | hnho | rec+0x1d4+n*12 (house, count, up to 4 needed); count +0x1d0, at most 10 |
| ColorReplacement | core | rec+0x24c char[0x64] |
| OverlayRange idx lo hi | ovra | rec+0x2b0+idx*2 (lo), +0x2b1 (hi); 13 slots, initialised to 0xff |

- **OverlayRange** is read by 0x4081b1(idx, rnd) = `lo + rnd % (hi - lo + 1)`. The soldier-rank sign uses
  idx = rank+9 (0x45c0d9). Scouts use 7 and masters 8 (0x45c0ef/0x45c102).
- Viking data [D]: `OverlayRange 9 3 3`, `10 4 4`, `11 5 5`, so ranks I-III show overlays 3, 4 and 5.
  Lead for the signs researcher.

---

## 9. `[JobDescription]` [V]

8 bytes per Job id (0x408819-0x408912):

| Keyword | Offset |
|---|---|
| Job n | selects the row |
| Energy | +0 word |
| Condition | +2 word |
| Motivate a b | +4 byte, +5 byte |
| JobEducationValue | +6 word |

Only jobs 0..9 are defined [D], so it covers no soldier job. Nothing here is combat data.

---

## 10. Mission `[StartUp]` commands, diplomacy and creature placement [V]

**Table 0x4abe18.**
- First pass (0x4281da-0x428290) reads only:
  - `Tribe p t` → dword `[0x4bce17 + p*0x33]`;
  - `PlayerColor p c` (c < 10, single-player only) → dword `[0x4bce13 + p*0x33]`.
- Second pass dispatches at 0x4282b8; every chain was checked by the scratch check script (scratch analysis, not kept).

| Command | fourcc | Handler | Behaviour | Uses in the 82 mission scripts [D] |
|---|---|---|---|---|
| SetDiplomacy a b v | dipl | 0x42884c | both players must be valid (0..5 and active); `0x41c14e(a, b, v)` sets **rel[a][b] = v** | 238 in 34 files; v is only ever **30, 50 or 70** (68/116/54) |
| SetCreature p job x y n | setc | 0x428e2e | p = 255 (no owner) or a valid player; creates n creatures of the type whose MasterJob = job at cell (x, y) via 0x435b91; water types check the cell first | 19,806; n = 1 in all but two (10 and 30) |
| PlayerColor p c [x] | pcol | first pass | colour slot | 101 |
| Tribe p t | trib | first pass | tribe id | 56 |
| ExploreMap p x y r | expl | 0x4287e9 | 0x43672a(p, (x, y), r): reveals radius r | 2 |
| ForbidHouse p name | fobh | 0x428789 | byte [P+0x68+house] = 1 | 211 |
| ForbidJob p job | fobj | 0x42873c | byte [P+0xcc+job] = 1 | 172 |
| MultiplayerTradingGoal | mlti | 0x4286f6 | 3 slots at 0x4bcdd8 / 0x4bcddb | 14 |
| MultiplayerPopulationGoal | mtl2 | 0x4288a2 | [0x4bcde7] | 8 |
| SetMilestone / ConnectMilestones | smil / cmil | 0x428cff / 0x428421 | border stones | 17 / 16 |
| PureAIPlayer p | pura | **not handled by this parser** | the game loader 0x4281c1 has no 'pura' branch: it is absent from both the first-pass compare (0x4281ff/0x428207) and the second-pass chain (0x4288ca-0x4288fd). It is read only by the mission-list header reader 0x42b9e4 (its own table 0x4ac998: Tribe, NameTribe, NameChief, PureAIPlayer; called from 0x468882 for list entries of type 4). That reader sets `byte [entry + p*0x6c + 0xa0] = 1` for p < 6 (0x42bb1a-0x42bb31). Beside it the same reader stores Tribe at +0xa4, NameChief at +0x3c and NameTribe at +0x6e. No reader of +0xa0 was found (a literal search finds only the write). [I] it is a lobby or preview flag marking slots a human may not take | 12, players 2..5 |

**Literal word search** (case-insensitive, all 82 scripts): "relation", "hostile", "friend", "enemy",
"alliance", "war" and "peace" never occur as command words. The only matches are SetDiplomacy (238),
AI_MainTask_ChangeDiplomacy (6), AI_SetCondition_OnDiplomacyChange (16), AI_MainTask_Attack (41),
AI_AddTribute (149) and AI_MainTask_ClearTributes (2).

### 10.1 The attitude model [V]

- **Storage.** `rel[a][b]` = dword `[P(a) + 0x194 + b*4]`, with P(a) = 0x41c0b5(a) = `[mgr+4+a*4]`. It is
  **a's attitude toward b**. Players 0..5 only (0x42a3d9).
- **Category** 0x41c0fa(a, b):
  - a == b → 3;
  - invalid → -1;
  - `v >= 70` → 2 (friend);
  - `31 <= v <= 69` → 1 (neutral);
  - `v <= 30` → 0 (enemy).
- **Predicates.** "a treats b as enemy" is 0x41c270(a, b): a ≠ b and category 0. "Allied" is 0x41c29e(a, b):
  a == b, or category(b, a) == 2. Soldiers attack whoever **their own owner** rates as enemy: 0x41c270(me,
  them) at 0x45570f, 0x436bc2 and 0x4594a7.
- **Setting a category.** 0x41c251(cat) = 30, 50 or 70. It is used by AI_MainTask_ChangeDiplomacy
  (0x45efd6-0x45efef).
- **Change rel by delta.** 0x41c1f9(a, b, delta) clamps to 0..100.
  - A strike uses delta = -100 on rel[victim_owner][attacker], so the struck side turns enemy.
  - The manual says the same: whoever is attacked turns hostile toward the attacker, whatever their view
    was before [M p.34, Diplomacy].
- **Set rel.** 0x41c14e(a, b, v). When the category changes it calls 0x45de1f to tell the AI. If
  `[P(b)+0x1ac+a]` is set, it posts message 0x1a to b for 3000 (0xbb8, [I] ms).
- **Initial values** (0x41be60-0x41bf09, run before SetDiplomacy):
  - rel[p][p] = 100;
  - rel[p][q] = 50 when q is an active player, otherwise -1;
  - **30 when one player's kind** (`[0x4bcdf0+i*0x33]`) **is 1 and the other's is 2**. So a human
    player and a computer player start hostile to each other unless the mission's SetDiplomacy says
    otherwise.
  - **Player kinds** [V for the writers found]:
    - Kind 1 is the human. Single-player start writes kind 1 for player 0 (0x471cff). The network game
      writes kind 1 for the local player slot together with `[0x4bcf22] = slot` and the player's name
      (0x470a1d-0x470a3b).
    - Kind 2 is a computer player. The multiplayer lobby writes kind 2 together with tribe 1, naming the
      player from the mission's per-player NameChief (+0x3c of the 0x6c-byte header record) at
      0x46acc8-0x46ad08.
    - [I] kind 0 is an empty slot: 0x46ac85 writes `edi`, which this path compares with as zero, and
      0x42a3d9 treats kind 0 as an invalid player. Kinds 3 and 4 are skipped by the start-condition checks
      (0x41b5f8-0x41b604); their meaning was not traced.
    - Not traced: who writes the kind of single-player computer players.
- **Other writers.**
  - Tribute payment, 0x436145-0x43619d: level 1 → 50 and level 2 → 70, in both directions; the exact
    direction was not resolved.
  - AI reset to 30 at 0x45f640.
  - A goal result at 0x4309a3-0x4309bd sets 71, 50 or 0 ([I] an `AddResult` diplomacy outcome).
  - The network or UI command at 0x42d7cb sets a raw v. [I] this is the player's own attitude buttons,
    which the manual says take effect immediately [M p.34].

---

## 11. Mission `[AI]` commands [V for parse and storage; argument names marked I]

- **Table and dispatch.** Table 0x4abf00. Every handler validates the player (0x42a3d9) and calls a
  wrapper on the AI manager `[0x4bd874]`; each wrapper uses the per-player AI object `[mgr+4+p*4]`.
- **MainTasks** take a free 40-byte task slot (0x45f313) and initialise it with 0x46103f(type, prio,
  cond):

| Task-slot offset | Contents |
|---|---|
| +8 | type |
| +0x1c | **priority** = clamp(arg, 0, 100), via 0x461214 |
| +0x20 | **condition id** (100000 = none, [I]) |
| +0x24 | creation tick (`[[0x4bcb58]+8]`) |

- **Time arguments are minutes** (x720 ticks).
- **The condition id is checked against the data.** "AI_MainTask_Defend 1 67 139 25 0 0 50 11" pairs with
  "AI_SetCondition_OnCreatureInRange 1 11 0 67 139 25 0 1 1": the same x, y and r, and condition 11.

| Command | fourcc / handler → wrapper → impl | Arguments as stored | n / files / argc [D] |
|---|---|---|---|
| AI_MainTask_Defend | aide 0x429697 → 0x45da8e → 0x45f0cd, task type 1 | p, x→+0xc, y→+0xe, r→+0x10, a4→+0x14, a5→+0x18, prio, cond | 95 / 25 / 8. r 10..75; a4 0..5 (72 zeros); a5 0..6; prio 3..50; cond mostly 100000 |
| AI_MainTask_Attack | aiat 0x4291ca → 0x45dac9 → 0x45f126, type 2 | the same layout as Defend | 41 / 15 / 8. r 20..500; a4 0..5 ([I] target player); a5 0..8 ([I] soldiers to keep back, or a minimum); prio 4..100 |
| AI_MainTask_BuildHouse | aibh 0x429137 → 0x45db04 → 0x45f17f, type 3 | mission order **p, house name, a, b, prio, cond** ([V] reads at 0x42913d-0x4291a9; house via 0x4040d8). The wrapper calls `0x45f17f(a, b, house, clamp(prio), cond)`, storing a→+0xc, b→+0xe, house→+0x10 | 0 |
| AI_MainTask_ChangeDiplomacy | aicy 0x4297c8 → 0x45db39 → 0x45f1ce, type 4 | p, **category**→+0xc (0 enemy, 1 neutral, 2 friend; executed through 0x41c251 at 0x45efd6), target player→+0x10 byte, prio, cond | 6 / 5 / 5; always category 0 |
| AI_MainTask_CreateCreatures | aicx 0x429846 → 0x45db6b → 0x45f211, type 5 | p, **job**→+0x10, x→+0xc, y→+0xe, **count**→+0x12, prio, cond, bool→+0x14 | 216 / 21 / 8. Jobs 40..44 and 79..87; count 1..10; prio always 1 |
| AI_MainTask_SelfDestroyPlayer | aidp 0x429959 → 0x45dba6 → 0x45f26e, type 6 | p, cond | 1 |
| AI_MainTask_ClearTributes | aicl 0x42946b → 0x45dbc2 → 0x45f29d, type 7 | p, cond | 2 |
| AI_MainTask_BuildMilestone | aibm 0x4290cd → 0x45dbde → 0x45f2cc, type 8 | p, a, b, prio, cond | 0 |
| AI_SetCondition_True | aico 0x42942b → 0x45dc10 → 0x45e45f | p, cond | 0 |
| AI_SetCondition_OnTime | aict 0x4298fc → 0x45dc2c → 0x45e4a4 | p, cond, **minutes x720** | 46 / 10 / 3; 5..240 min |
| AI_SetCondition_OnConditions | aicc 0x429018 → 0x45dc4c → 0x45e4f4 | p, cond, bool, mode (0x461130; mode 3 means 1 met, mode 4 means 2 met, 0x46114c), up to 10 condition ids | 71 / 13 / 5-7 |
| AI_SetCondition_OnConditionChangeDelayed | aicz 0x42972e → 0x45dc70 → 0x45e586 | p, cond, bool, watched cond, bool, **minutes x720** | 41 / 11 / 6 |
| AI_SetCondition_OnDiplomacyChange | aicd 0x428f92 → 0x45dc9a → 0x45e5eb | p, cond, bool, a3 ([I] other player), a4 ([I] category), a5 | 16 / 9 / 6 |
| AI_SetCondition_OnCreatureInRange | aicr 0x4292f7 → 0x45dcc4 → 0x45e664 | p, cond, bool, x, y, r, a6, bool, bool | 7 / 3 / 9 |
| AI_SetCondition_OnHouseInRange | aich 0x4294ab → 0x45dcf7 → 0x45e6d9 | p, cond, bool, x, y, r, a6, bool, house name (empty = any, 0xffff), bool | 13 / 5 / 10. Names maya_tower, indians_temple, eskimoes_barracks |
| AI_SetCondition_OnPlayerSeen | aics 0x4295af → 0x45dd2d → 0x45e756 | p, cond, bool, player a, player b | 9 / 5 / 5 |
| AI_SetCondition_OnPlayerDead | aicp 0x4293c5 → 0x45dd54 → 0x45e7af | p, cond, other player (1 is passed as the bool) | 1 |
| AI_SetCondition_OnNumberOfSoldiers | ains 0x429af8 → 0x45dd78 → 0x45e801 | p, cond, bool, n, other player | 13 / 7 / 5; n 1..30 |
| AI_SetCondition_OnExternal | aice 0x429267 → 0x45dd9f → 0x45e85a | p, cond, bool | 11 / 4 / 3 |
| AI_AddTribute | aitr 0x429a0c → 0x45dde3 → 0x45fd4f | p, **level** (1 → list at AI+0x6080; 2 → list at AI+0x6858; at most 50 each), up to 5 pairs (byte good, dword count) | 149 / 22 / 4-6-8. Text 228/229: level 1 buys peace, level 2 buys friendship |
| AI_UnitLimit | aiul 0x4299c1 → 0x45de03 → 0x45ff0b | p, n → [AI+0x7338] | 50 / 25 / 2; 25..80 |
| AI_SoldiersDefaultPosition | aisd 0x429a9c → 0x45ddbf → 0x460f7c | p, x→[AI+0x579e], y→[+0x57a0], r→[+0x57a4]; flag [+0x579c] = 1 | 49 / 24 / 4; r 8..50 |
| AI_Disable | aids 0x429b86 → 0x45da6c | p: clears byte [AI+4] | 1 |

**Goal system** (`[Mission]` sections; table built at 0x42feb6, handlers from 0x42fff2). It is outside
combat proper, but these commands mark combat outcomes:
- **AddGoal 1 \<player\>** (37 uses) sits in goals named "Destroyed", "EscimoAKilled" and
  "IndianADestroyed": [I] the player is eliminated.
- **AddGoal 7 "KilledThemAll"** appears.
- **AddResult 8/9** switch or start goals, and AddResult 3/5 take player arguments.
- Goal type semantics were not decoded. Lead for the missions researcher.

---

## 12. Units and the grid [V]

- **Positions.** 0x411f81(creature) returns the word cell pair (x, y), the same cells as mission `x y`.
  SetCreature passes them straight into 0x423e78/0x435b91.
- **Distance.** 0x423e23(x1, y1, x2, y2) is the hex step count on the odd-row-shifted grid.
  A scratch check script (scratch analysis, not kept) shows it equals the repo's `cell_steps` (src/cultures/pathfinding.odin) for every pair in
  12x12x12x12 (0 mismatches).
- **Search rings.** A radius of 2 or less walks hex rings with 0x423eda (0x455668-0x45577d) and prefers
  soldiers. A radius above 2 calls 0x436ba5:
  - it covers the bucket grid around (x ± r, y ± r) and keeps the **nearest** candidate with
    `d < best` (best starts at r+1);
  - it searches hostile players 0..5 and adult humans only, optionally soldiers only;
  - 0x4555ab tries it first with soldiers only and then with anyone.
- **So:**
  - AttackRange, Guard range, house ExplorationRadius and AI r are radii in **cells (hex steps)**.
  - Times: 1 tick = 83 ms; animations run at 12 frames per second at Speed 12; AI times are in minutes.

---

## 13. Open questions and cross-dimension leads

1. **The guard radius gate.** Guard range (AttackRange[1]) is searched only when the job object's byte
   +0x24 == 1 (0x459207-0x45922d); otherwise only AttackRange[0] is. [I] this byte is the "Aggressive /
   Defensive mode" toggle (texts 289/290); its writer was not tied to the button. To settle it in game,
   set a soldier to defensive and place an enemy 5 cells away (inside 12, outside 1): a soldier that
   still chases means the guess is wrong.
2. **The 1-in-4 roll** at 0x45917e (`0x41be55() & 3`) in soldier task 13, state 0. Mechanics researcher.
3. **Garrison shot budget.** Is +0x74 = 2 per second the only refill? (§6.3) Count arrows per second from
   a tower holding 1 archer against 3 archers.
4. **Task numbers in jump table 0x459f68** (type = index + 1): 13 attack/area (0x4590f2), 14 inside a
   building (0x459852), 43 attack a creature (0x45934e), 44 attack a house (0x459592), 45 attack an object
   or milestone (0x4594c5), 46 stork baby (0x459bf1), 47 workplace guard (0x45925e). The behaviour belongs
   to the combat-mechanics researcher.
5. **Pathing.** Soldiers' WalkOn bits 256 and 512; WalkRange as the pathfinder limit (0x4259c4, 4th
   argument). The walk speed of `Walk_pikeman_fast` (spearman III) is in z_walkdata_descriptions.
6. **Death presentation.** There is no death animation. What remains after a death (corpse or grave) and
   the Corpse field (+0x1d0) for animals are leads for the life/death researcher.
7. **Animals.** Bears, ice bears and bison list `AnimalFoodList ... 0 "rabbits"`, a creature group as food
   (predation). Separate from combat: rabbits are not hit by 0x45b101.
8. **Player kinds 1 and 2** decide the default 30 (enemy) relation (0x41bed2-0x41bef2). This is now mostly
   settled (§10.1): kind 1 is written for the human, kind 2 for lobby computer players. Still open: the
   writer for single-player computer players, and kinds 3/4. To settle in game, start a mission with no
   SetDiplomacy line for some AI player and check the diplomacy window: hostile means 30.
9. **The 0x8ad0 marker** (0x45b334) that suppresses an arrow launch. To settle in game, look for archers
   that play the shot animation without an arrow appearing.
10. **Wait unit of 0x452dbb(4)** after each garrison shot (task 14 state 2), and other uses such as
    `push 4` at 0x459347. [I] ticks or anim loops. To settle in game, time arrows from a tower holding one
    archer against a target standing still: about 2 per second points to the +0x74 cap, a slower rate
    points to the wait.
11. **AI_MainTask_Attack/Defend a4 and a5** (+0x14, +0x18). [I] a4 = target player (0..5), a5 = soldiers
    to hold back or a minimum. To settle, read the type-1/type-2 task executors (from the MainTask
    switch near 0x45efd6). In game, change a4 in a mission copy and watch which tribe is attacked; that
    is a test in a modded copy only, not in the repo.
12. **AI_SetCondition_OnConditions modes 1 and 2.** Modes 3/4 compare a met-count with 1/2 (0x46114c).
    [I] modes 1/2 are all-of and any-of. Settle by reading 0x461130 further.
13. **AddGoal / AddResult type semantics** (goal types 0..22; result types 0, 1, 2, 3, 5, 8, 9, 10, 11). Only
    "AddGoal 1 = player eliminated" and result 0x4309a3 (sets rel to 71/50/0) are partly tied to combat.
    Missions researcher.
14. **Tribute direction** at 0x436145-0x43619d: which of rel[AI][payer] or rel[payer][AI] is set to 50/70, and
    what the reverse adjustment does. To settle in game, pay a level-1 tribute and read both tribes'
    attitude icons in the diplomacy window [M p.34].
15. **Need +0x126 and the AI flag +0x3218.** +0x126 gates healing (>50 heals +2 per 15 s, otherwise -5). [I] it
    is food, refilled by eating. Life/needs researcher. To settle in game, a soldier given beer at the
    barracks should keep healing on a long march.
16. **PureAIPlayer** (§10): no reader of header byte +0xa0 was found. [I] the multiplayer lobby uses it to keep
    humans out of those slots.
