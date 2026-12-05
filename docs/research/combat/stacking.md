# Soldiers on one cell: the "stack of doom"

The user, watching all-computer games: warriors end up on the same hex and move together as one
stack. This note records what the original does about creatures sharing a cell, why our engine
stacked soldiers, and the measurements before and after the fix (2026-12-05).

## 1. The original

Read in Cultures.exe by a disassembly pass (scratch scripts, not kept).

- **Walkers never avoid one another** [V]. The walk step (walk mode 1 at 0x411d7a..0x411e58, follow
  mode 2 at 0x411c0a..0x411d6b) takes the next direction from the path (0x4255c2), runs the walk
  intents (0x412d41) and tests only bit 0 of the cell flag byte [0x4bd044] (0x41cce2). That bit is
  a static obstacle bit, written only by the footprint stamper (0x41f8f2 → 0x41f95f → 0x41cd03),
  never by creature movement. A set bit on a cell that is not the goal repaths from where he
  stands (0x425596). The step itself (0x413ef3, 0x41723f) moves his cell-list entry and has no
  occupancy test. No creature waits, sidesteps or repaths because of another, standing or walking.
- **The path searches ignore creatures** [V]. 0x4259c4, 0x42605d and 0x42656b with their callees
  (to 0x4277b0) read cell flags, the scratch array, regions, landscape, height and houses, never
  the cell creature lists ([0x4bd038]) or the creature pools. Creatures count only through a
  caller's callback: 0x455067 runs 0x42656b with the free standing cell test 0x4563d3 (limit 0x3c)
  to find the nearest free cell; the path to it still ignores creatures.
- **Go to ends on the exact cell** [V]. Goto_Position (task 27, 0x458d4c) walks to the given cell
  (0x452da6 → 0x452d4f, walk request 0x414580) and pops with success; a failed walk pushes
  Heading_Position (28, 0x458db3), which follows the waypoint graph and also ignores creatures.
- **Soldiers spread before and after a walk, never during it** [V]:
  - *Before*: each soldier gets his own goal. The player's group move scatters every member after
    the first up to 2-3 cells from the target (0x434afb, orders.md 3.4). The computer player's
    go-to (0x460d5a) scatters each soldier's goal from the shared task cell by `rand % 12 + 3`
    random steps (0x461ed3: direction `rand % 6`, taken where 0x436a01 allows), stopping once 8
    cells from the task cell; two soldiers may draw the same goal [V]. Every idle record gets the
    same task cell and radius (0x460852..0x4608a4); the loop (0x4608b9) sends a soldier only when
    he is farther than radius/2 (attack) or 10 (other modes) and no enemy was found. [I] An order
    counts as done within that distance (0x46095c → 0x461fdb, not read in detail), so an arrived
    soldier is not sent again.
  - *After*: the idle cycle moves a soldier off a shared cell: Waiting state 1 walks to the nearest
    free standing cell (0x45690e → 0x455067), Soldier_Guard state 0 does so 1 time in 4
    (0x45917e), and the selector pushes Search_Free_Position (34) for a blocked cell
    (behaviour.md 4.1, 4.2; remaining_mechanics.md).
- **Intent flag 8 is a greeting walk, not avoidance** [V; D]. 0x412e07..0x412e91: while the walk
  slot is 1000, it probes 1, 2 and 3 cells ahead along a slight curve (directions d-1, d, d+1,
  advancing from each probe) with 0x45627a (a human of the same player, not self, not inside a
  house, not walking a path); a hit switches the walk to slot 1003, and on a slot-1003 step a
  random bit of 0 switches back. It always returns 0. Slot 1003 is `BaseCharacter_Walk_greet`,
  declared only for the "civilian" creature type in `z_creature_descriptions.cif`. Set by Eat
  (task 21, 0x45781f) and by Sleep's walk to a free cell (task 24, 0x457a58) for types without
  WalkOn 0x100. This corrects behaviour.md 4.9, which called it "step-blocked avoidance".
- [U] 0x4533fb..0x453444 also tests the cell ahead with 0x45627a and returns animation 1007 or
  1005: probably an idle talk animation, not traced. The path object's +0x1c "free steps" counter
  (map-blocked cells are walked through while it is nonzero, [I] for leaving buildings) is not
  settled.

## 2. Why our soldiers stacked

Measured with the autoplay's soldier-stack count (autoplay.odin `Soldier_Stacks`: once a game
second, each soldier on the map, whether another soldier shares his cell, by what he does).
f_010, script AI, 150 minutes, seeds 1-3 [O]:

| What he does | Soldier-seconds on a shared cell, before |
|---|---|
| Walking under a march order (script AI's Go to) | 81-89 % |
| Walking to attack a creature | 84-89 % |
| Standing, attacking a creature | 85-91 % |
| Walking to attack a house | 92-97 % |
| Standing, attacking a house | 97-99 % |
| Idle, standing | 2.6-2.9 % |

The biggest stack was 15-16 soldiers on one cell. Idle soldiers kept apart (the idle cycle spreads
them as in the original); everything ordered stacked:

- **The march** [O, code]: `ai_war_march` sent every soldier of an army to the same rally cell, leg
  by leg. From cells side by side the paths to one cell run together, our walkers ignore one
  another as the original's do, and they walk at one speed, so the army walked as one stack and
  stood on the rally cell. Unlike the original's computer player, the goal was not scattered per
  soldier.
- **Attacks** [O, code]: every attacker walked toward the same target (the creature's cell, the
  house's door) and stopped at the first cell in reach on that path, the same cell for all who came
  from one side; then he struck from there until the target fell, so the idle cycle never spread
  him. Melee house attackers all stopped on the first cell beside the footprint.

## 3. The fix

- **Each marching soldier gets his own cell** (`ai_war_slots`, computer_script_ai.odin): the open
  cells within 3 rings of the rally point (`SCRIPT_WAR_SLOT_RINGS` [A]) from which the goal can be
  walked to, each soldier in turn taking the free one nearest him. Like the original's go-to
  scatter, but distinct cells within 3 rather than random ones within 8.
- **An attacker makes room** (`combat_make_room`, combat.odin; the user's rule, the original lets
  attackers share): in reach of his target on a cell another settler stands on, he first walks to
  the nearest open cell within 2 steps (`COMBAT_ROOM_STEPS` [A]) from which he still reaches it (in
  reach of the creature; beside the house for melee, within reach of its position for an archer),
  at most 2 times per approach (`COMBAT_ROOM_TRIES` [A]); with no such cell he strikes from where he
  stands. A melee house attacker's walk now stops at the first cell beside the house that no one
  else stands on.
- **Free cells already chosen are passed over** (`combat_cell_open`; the user's rule): the nearest
  free cell search (spreading, Search_Free_Position, Guard's relocation and chase, making room)
  skips a cell another soldier is walking to for one of those reasons. Two soldiers leaving one
  cell in the same tick took the same free cell and shared again.
- Walking itself is unchanged: soldiers whose paths cross or run together still share a cell for
  as long as they do, as in the original.

## 4. After

Same runs [O]:

| | Before (s1 / s2 / s3) | After (s1 / s2 / s3) |
|---|---|---|
| All soldier-seconds on a shared cell | 25.2 / 27.7 / 23.4 % | 8.3 / 6.3 / 7.3 % |
| Samples on a cell of 3 or more | 52323 / 53771 / 45714 | 9440 / 6399 / 9302 |
| Walking on together (shared now and a second before, on another cell) | 21769 / 21388 / 18252 | 9240 / 8006 / 9451 |
| Biggest stack | 15 / 16 / 16 | 9 / 9 / 10 |
| March order | 84 / 89 / 81 % | 7 / 7 / 12 % |
| Attack, standing | 87 / 91 / 85 % | 35 / 27 / 34 % |
| House attack, standing | 98 / 99 / 98 % | 17 / 12 / 16 % |
| Attack, walking | 84 / 85 / 89 % | 53 / 50 / 52 % |
| House attack, walking | 92 / 97 / 93 % | 52 / 50 / 54 % |

Armies and attack orders stayed in the same range (players 2-4, armies before 3/3/1 on every seed,
after 3/3/1, 4/3/1 and 3/2/1; attack orders per seed 2474 / 2490 / 2224 before, 2230 / 1921 /
2352 after). What still shares a cell is mostly attackers walking toward one target: their
paths still run together on the way, which the original does too.
