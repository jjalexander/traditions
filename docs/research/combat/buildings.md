# Buildings under attack: which cells hold a house, task 44's exit, the fire overlays

A follow-up read of Cultures.exe (static disassembly only; the game was not run) and of the installed
`houses.cif` and `landscapedefs.cif`, done to build house damage (docs/COMBAT.md). It settles three
details SPEC §2.3, §3.9, §4.5 and §4.6 left open. Addresses are virtual addresses in the GOG
Cultures.exe; scratch scripts were used and are not kept.

## 1. Which cells the blow's house test finds [V]

The blow (melee 0x45b101, arrow 0x43192e) asks two lookups for a house on a cell: 0x41e78d, then
0x41e7c0 (the arrow asks them the other way round). Both read the per-cell object map at
`[0x4bd034]` (one u16 per cell, read by 0x41d0a7 / 0x41d163, written only by 0x41d103):

| Lookup | Accepts a cell value with | Returns |
|---|---|---|
| 0x41e78d (via 0x41d377) | bit 15 set **and** bit 14 set (`test ah, 0x40`) | value & 0x1fff, the house id; else 0xffff |
| 0x41e7c0 (via 0x41d39b) | bit 15 set **and** bits 13 and 14 clear (`test ah, 0x60` zero) | same |
| 0x41e7f3 (via 0x41d35c), not used by the blow | bit 15 set | same |

The house constructor's stamp 0x41e41d(position, id, flag), called from 0x418476, writes:

- the house's **position cell** (house +0xc, the placement cell) with `id | 0xC000` (0x41e4b0..0x41e4bf);
- each `AdditionalBasePoint` cell (type +0x674 count, +0x678 offsets, added by 0x42421a) with
  `id | 0xA000` (0x41e4dd..0x41e522);
- the **entry cell** (0x418a7a = position + `EntryPoint`, type +0x64/+0x68) with `id | 0x8000`
  (0x41e556..0x41e560).

Before each write it removes a landscape object standing there (0x41e89b, 0x41e25a).

So the blow's house test finds a house on exactly two cells: its **position cell** (0x41e78d) and its
**entry cell** (0x41e7c0). AdditionalBasePoint cells (`0xA000`) match neither, and the rest of the
BaseArea footprint carries no house id in this map at all (it is blocked through the landscape
layers instead). This also confirms the occupant rule of ranged.md §9.1: entering (0x4126d6) needs
0x41e7c0 on the creature's own cell, so an occupant stands on the entry cell, a house cell.

Consequences:
- Task 44 swings at the house position (§2), which is a house cell, so its blow always finds the house
  on the centre cell. An arrow from task 44 is aimed at the same cell.
- A blow aimed at a creature finds a house only when the house's position or entry cell is one of the
  seven cells, and the per-cell order (house, creature, milestone) only matters on that cell.

## 2. Soldier_Attack_House (task 44) exits by a failure pop [V]

The task dispatcher sets `ecx = 0xff`, `eax = 0` before jumping through the table 0x459f68
(0x4568cf..0x4568dd). Every state of task 44 first stores `ecx` as its state (`mov [esi+8], ecx`:
0x459687 state 0, 0x459630 state 1, 0x4595ab state 2), then validates: the house slot is in use
(byte +0 != 0), the serial at task +0x18 equals house +8, and (states 0 and 2, not 1) the owner is
hostile (0x41c270). Any failure jumps to 0x459f46 with the state still 0xff, which pops the task as a
**failure** (0x459f4f..0x459f5e, behaviour.md table: "if state == 0xff → pop failure"). For a soldier a
failure pop pushes Waiting (findings 0 in remaining_mechanics.md).

- State 0 stores the house id at T+0x110, the serial at slot +0x18, checks a path to the entry cell
  (0x45344b, failure: pop) and walks there (0x452d4f); the attack cell (slot +0x12/+0x14) becomes the
  house position (house +0xc). Ranged units continue at 0x45956c with the stop-in-range intent.
- State 2 sets the state to 1 after requesting the attack animation 2000 at the attack cell
  (0x459db1); the finished animation advances it to 2 again (0x452908), so swings repeat with a
  re-validation before each, and state 1 (the face) runs only after the walk.
- After the blow that destroys the house, the next state 2 finds the slot freed or the serial changed
  and pops: the attacker starts Waiting.

## 3. Destruction details [V]

0x4184f4 (called by 0x41833a(house, 1)):

1. Dust (0x431ef6) only while the projectile manager `[0x4bd074]` exists: animation.md §7.2.
2. 0x41a7d0 unlinks the house from its map sector list; 0x41e5bd clears its cells in `[0x4bd034]`.
3. With the "by damage or demolition" argument set: if the house is finished (byte +0 & 8) and its
   type has a `Ruin` (type +0xfc != 0xffff), the landscape at the position cell is removed (0x41e25a)
   and the Ruin landscape placed there (0x41e190). Then 0x417c89(house id), the BuildingDown sound
   (string 0x4ab290, 0x463c86) played at the position (0x435c79).
4. A finished storage house (0x419dff) drops its stock record (0x45d688; house +0x68 = 0xffff).
5. Each of the twelve occupant slots (house +0x1e, creature id per 4-byte slot) calls 0x412328(house id,
   0xff) on its creature: the house link is cleared for every role (mask 0xff).
6. 0x41a033 ejects the inside list (house +0x50) with cleared stacks.
7. 0x42f976(owner, entry cell) posts the owner's message.

### The Ruin data [D]

`Ruin` names a landscape element: `ruin_01` (36 house types), `ruin_02` (34) or `ruin_03` (3: barracks,
temple, the ship headquarters). These elements have no BaseArea, `FlagSet 1`, one frame each in
`ruins_packed`, and an `AddNextLandscape 1 <next> 3` chain: ruin_03 → ruin_02 → ruin_01 → ruin_00 →
`remove`, so a ruin crumbles in steps and finally disappears. The step timing of `AddNextLandscape`
for these elements is not traced here.

## 4. The fire overlays [V code, D data]

`Overlay` (houses.cif, parser 0x403e0c, type +0x1c0 count, 20-byte entries from +0x1c4; the record
holds at most 60) reads:

| Entry offset | Argument | Meaning |
|---|---|---|
| +0x00 dword | 1st | flag bits matched against house +0x64 |
| +0x04 byte | 2nd | draw mode: 0 always drawn, 1 drawn only while a flag bit matches |
| +0x06 word | 3rd | landscape element (name looked up by 0x405152) |
| +0x08 dword | 4th | x offset in pixels |
| +0x0c dword | 5th | y offset in pixels |
| +0x10 dword | 6th and later | ORed together (meaning not traced) |

The house draw 0x418aa3 loops over the entries after the body (0x419070..0x419112): active =
`(house+0x64 & flags) != 0`; mode 1 entries are skipped while inactive; each drawn entry is the
landscape element drawn by 0x405a99 at the house's anchor plus (x, y), where the anchor is the body's
draw position plus the house element's landscape fields +0x3a/+0x3c (0x418ac7..0x418ad8). Those two
fields are written only by the landscape keyword handler at 0x4047e1 (chunk value 0x706f6666, 'poff'),
which no element of the installed landscapedefs.cif uses, so the offsets are relative to the body's
own draw position [I: the fields' default of 0 is inferred from no element setting them].

The data [D]: every house type has fire rows with flags 16, 32, 64, 128 and 256, mode 1, elements
`fire`, `fire2`, `fire3` and `fire_big` (24-frame looping landscape animations, `house_smoke_packed`,
SoundName `Fire` / `Fire_big`), 1488 Overlay lines in all. Flags 2 (incense `weihrauch_*`, mode 0, and
`fire_blue`, mode 1) and 4 (`Particle_Hearts`, mode 1) belong to other house states. With SPEC §4.6
(bits 4..4+stage-1 set after each condition change), stage n draws every mode-1 row whose flags are
one of 16 .. 16 << (n - 1).
