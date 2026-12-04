# Walking round obstacles: the original's path finder, and an audit of the engine's walks

Question: do people in the engine walk round houses, water and landscape objects as in the
original, and where do they walk straight through them? Written 2026-11-26 after a report that
people walk straight through buildings. Sources: the existing research (cited per line), the
engine's code, and a capture check of the engine's own autoplay (described below). No new
disassembly was read for this note.

## 1. What is known about the original

| Claim | Tag | Source |
|---|---|---|
| A cell is closed to walking while an object's `BaseArea` covers it (ground flag bit 0 of the per-cell layer at 0x4bd044) | [V] | pathfinding.odin header; CULTURES_HOUSE_FORMAT.md "One map grid" |
| The covered cells follow `footprint_cell`: bit 0 is set on every `BaseArea` cell of placed houses in the maps and in the running game (The Last Stand's headquarters 39/39, a hand-placed dwelling 17/17) | [D] [O] | CULTURES_HOUSE_FORMAT.md; tools/probes/placement_flags.odin |
| Ground off buildable ground (the map's `sfgm` bit 1 clear: water, the map's border, cliffs) is not walkable for people | [D] | docs/PRODUCTION.md "Walking"; research/production/map_border_water.md |
| The path finder object lives at [0x4bcb80]; its searches are 0x4259c4 / 0x42605d (creature walks), 0x425dc3 (road and fence lines, called with 30), 0x42656b (the builder's good search) | [V] | research/needs/fork_b.md 4; research/production/construction.md 9.2, 13 |
| A creature type's `WalkOn` mask is passed to the path finder as its flags (0x45307e-0x45309c) | [V] | research/combat/data.md (WalkOn) |
| With `WalkOn` bit 4 (every walking human), a step between two road cells costs 1, any other step the terrain value of the region records (+0x72 at [0x4bcf70]) kept to 1..4, and 1000 means blocked | [V] structure, [I] meaning | research/needs/fork_b.md 4; research/needs/left_out_mechanics.md (roads) |
| `WalkRange` is the 4th argument of 0x4259c4, a search limit | [V] argument, [I] meaning (depth in cells, not traced) | research/combat/data.md |
| Placing a site does not test for creatures on its `BaseArea`: 0x41828f checks the areas and the slope only | [V] | research/production/construction.md 3.1 |

### Unknown

- **The search itself** [U]: whether 0x42605d is A*, a flood fill or something else, its node or
  depth limit, and how it breaks ties between equal paths. Settles which of two equal routes a
  walker takes, not whether he goes round an obstacle.
- **A walker on blocked ground** [U]: what the path finder does when the start cell is covered (a
  door on the `BaseArea`, a site placed over a standing person, a tree grown on his cell).
- **People on a new site's ground** [U]: whether they are pushed off when a site is placed on them,
  or walk off when they next move. 0x41828f has no creature test (above), so the site is placed.
- **Which terrains are blocked** [U]: which patterns carry the cost 1000 in the region records
  besides water. The engine blocks only water.
- **A Go to onto blocked ground or with no way there** [U]: where the walker stops, or whether the
  order is dropped.
- **What 30 means in 0x425dc3** [U]: a step limit or a node budget.

## 2. The engine's walks, as audited on 2026-11-26

Every walk the economy makes goes through `walker_send` (walkers.odin), which queues an A*
search over the walk grid (pathfinding.odin) and steps the walker cell by cell, re-checking each
next cell: carriers, workers to and from their houses, gatherers, builders, merchants, the
needs errands (eat, sleep, talk, prayer, equip), the family orders (Look for spouse, the walk
home for a birth), the barracks, the hunter, fisher and shepherd, and combat's walks
(viewer_combat.odin turns every combat `Walk` order into `walker_send` or
`walker_send_within`). The walk grid holds water, every map placement's `BaseArea`, every house's
`TempLandscape` `BaseArea` and every site's from the moment it is placed
(economy_construction.odin).

Two gaps were found:

1. **Go to** (`Command_Go_To`, a right-click on the ground) was a straight line in world space
   from the creature to the clicked cell (`Mission_Move`, viewer.odin), through houses, water and
   trees alike (docs/AI.md listed this as open).
2. **People on a new site's ground stayed trapped.** A walker standing where a site was placed
   was left on blocked cells; the search started from his cell but could only step onto open
   neighbours, so from inside a footprint every search failed and he stood inside the house
   for good.

### Capture check

A throwaway build of the autoplay harness (not kept) built its own mask of every standing
house's `BaseArea` from `session.workplaces` through `footprint_cell`, independent of the walk
grid, and counted each sim step the visible walkers whose cell or next cell lay in it, other than
the house's door, its anchor and the walker's goal. f_010, 30 game minutes, brain3, seed 1 (a
measurement of the engine, not of the original):

| Build | Walker-steps in a footprint | Of them while walking | Walkers involved |
|---|---|---|---|
| Before | 210855 of 13.7 million | 54 | 3, each standing inside a site placed over him (two of them for the whole run) |
| After (blocked start may walk out) | 811 of 13.5 million | 327 | 6, each on a site placed over him, walking off it at his next walk |

No walker walked across a house on open ground before or after: the economy's walks already
went round. The remaining steps are people a site was placed on, between the placement and their
next walk, and the steps of their walk off the footprint. Autoplay gives no Go to orders, so the
Go to change is checked by unit tests (pathfinding_test.odin) and by the game smoke test, which
orders a settler of c1_01 onto the nearest house's anchor cell and checks every drawn frame's
cell is open on the walk grid (headquarters at 258,216 from 10 steps: 12 waypoints, 89 frames,
0 on blocked ground, stopped on the open cell beside it).

## 3. What the engine does now (engine choices, not the original's)

- **Go to follows a path** ([I] the original's Go to is pathed, as its other walks are; [U] its
  search): the order runs the economy's A* over the walk grid at once (its own search arrays)
  from the cell the settler is sorted at, and the drawn walk follows the path's cells at the walk
  type's speed, turning to face each leg. A blocked target (a house, a tree, water) sends him to
  the open cell fewest steps from it [A]; no way there refuses the order (`Cannot_Walk`) [A]. If a
  site closes the next cell of his route, he takes a new path from where he is [A]. Animals and
  creatures of a map without an economy still walk straight.
- **A walker on blocked ground walks off it** [A]: the search may step from blocked cell to
  blocked cell while it is still on the start's blocked ground, each such step costing
  `PATH_COST_ESCAPE` (65536) on top, and no more such steps than the nearest open cell needs
  (`walk_grid_nearest_open`), so the way out crosses the fewest blocked cells, never cuts
  through a house when open ground leads round, and cannot run on through water or a forest
  joined to the house. Once on open ground it never steps back onto blocked ground, the target
  aside. If every open cell that near is cut off from the goal, the walk fails.
- **A new goal while a path waits is searched again** (engine bug, fixed 2026-11-29): a walker
  still mid-step keeps a path that has already arrived until his step ends. If a task sent him
  elsewhere in that moment, `walker_send` cleared the path but returned early because he was
  still marked waiting, so he was in neither the search queue nor the running search and stood
  waiting for ever [O: autoplay f_005 seed 2, the Inuit miller sent on a spouse search stood
  from about minute 55 to the end]. `walker_send` now queues him again (and drops a search still
  running for the old goal).
- **Still not covered**: animals the player orders walk straight; an economy or combat walk
  whose goal is itself a blocked cell (Eat! onto a picked cell, a combat walk onto a cell) still
  steps onto that one cell at the end, and the capture check exempted goal cells, so it does not
  measure that.
- **Terrain costs** are not modelled: every open step costs the same per direction
  (32 along a row, 21 to the next row, docs/TO_MEASURE.md), and only water blocks. Roads are
  (Dec 2026): a step between two road cells costs half, as the original's 1 against land's
  `Resistance` 2 (production/roads_drawing.md §3).
