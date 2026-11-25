# Production

How goods are stored, made, gathered and carried, and what the engine models.
Evidence: [D] installed data, [V] verified in Cultures.exe (address), [M] manual
section, [I] inferred, [A] our assumption. Nothing from the installation is
copied into the repository; every table is read at runtime.

## Clock

The original runs a world tick every 83 ms, 12 to the game second (0x41b7b4,
0x41b7f2) [V]. The engine matches the original's results, not its steps: each
original duration is converted to seconds in one place
(`ORIGINAL_TICK_SECONDS`, `original_ticks_to_seconds`, production.odin) and
counted down every 60 Hz sim step. An action that follows another starts with
the remainder of the step the last one ended in, so twenty back-to-back cycles
end 19 x 52 ticks apart to within one step. Creature animation frames, walking
included, show for `CREATURE_FRAME_SECONDS`, one original tick.

Measured on the original with `tools/original_probe` (Ice Age, f_009, the
human's mill and miller, 2447 ticks) [V-measured]:

| What | Original | Engine |
|---|---|---|
| World tick | 83.00 ms (timeGetTime and QPC agree) | `ORIGINAL_TICK_SECONDS` |
| Animation frame | one per tick | `CREATURE_FRAME_SECONDS` |
| Mill: grain consumed → flour (no work animation) | 52 ticks, 4.316 s, all 4 cycles | 50 + `WORKSHOP_CYCLE_OVERHEAD_TICKS` 2 |
| Take a good out of a house at its door | 3 ticks, no animation | `HOUSE_PICK_UP_TICKS` |
| Put a good into a house | 5 ticks, no animation | `HOUSE_PUT_DOWN_TICKS` |
| One cell step, any direction | ceil(256 / WalkSpeed) ticks: 11 at 24, 10 at 26, 12 at 22 | `walk_step_seconds` |
| Miller's loop (fetch from HQ, mill, back) | 514 ticks, 42.7 s | not compared yet |

The original's walker also pauses a few ticks when turning or starting, and the
miller steps out after each cycle for 65 ticks of short animations (639-643);
neither is modelled.

## Goods and stock (economy.odin, goods.odin)

- `goods.cif`: 28 goods by `Type`, each with pile elements (`Gfx`) [D].
- A workshop or gatherer's hut stores what its `Stock` rows name: `Stock 0`
  incoming, `Stock 1` outgoing, capacity per row; the fourth number is the
  draw-the-pile flag (0x418e86) [D, V].
- Stock is kept in tenths (0x41a24c reads tenths/10). Windows and decisions use
  whole goods (`stock_units`, also `economy_house_units` for the house window).
- A storage building has `State` flag 8 and holds `Level` x 100 of each good
  0-26; Cadaver (27) is never stored; additions clamp (0x45d625, 0x41a1b9) [V].
- Workshops add whole goods unclamped and production tenths unclamped up to
  0xffff (0x41a27f); a row is full at stock >= capacity (0x419b44) [V].
- `AddHouseStock x y good n` (StartUp): good by name (any case) or Type number;
  a store clamps to capacity; a house with no row for the good drops the
  command; the misspelt `AddHousStock` is not a command (0x428599, 0x4abe18) [V].

## Quantity (production.odin)

`rate = base + bonus x n` from `Production base bonus` (default 100 25), n
counting a master (MasterType 64), wooden tools, iron tools. One cycle or one
good a gatherer brings home adds `rate x 10 / 100` tenths, truncated, to the
first outgoing row (0x454adf, 0x4572d4) [V]. A carrier's or a worker's fetched
raw material adds exactly one good.

## Workshop cycle

With one whole good in every incoming row: take one of each, play animation
2007 (2001 without it), count 50 ticks plus 2 of state changes (52 ticks,
4.316 s, measured on the mill), play 2008 if any, deposit, gain experience
(0x456fb5, 0x45473f, 0x4570ce, 0x45b6f8) [V steps; how the work animations add
to the 52 ticks is not yet measured].
`cycle_seconds` holds the duration. A cycle does not start while the product's
row is full [I: the original's gate is not traced]. Nothing scales time by
experience or tools [M 11.10.3.1.1].

## Gathering (resources.odin)

- A good lies where an element has its piles' Mode (13 stone, 11 wood, 35 food,
  34 clay, 38 iron ore, 54 gold ore, 33 grain...) [D, table 0x4aa9a8].
- `AddNextLandscape` event 4 works an element (a tree falls, then lands as
  logs), event 2 takes one good, event 1 grows; "remove" deletes [V 0x41e34f].
  The chains give pine 4 wood, birch 2, rock 6 stones, mud 6 clay, ore 4 [D].
- A gatherer searches from his hut for the nearest unclaimed resource within his
  `JobWalkRange` (x 0.4 cell steps [A: unit unknown]), walks there on the path
  grid, works it (slot 2000 animation), waits for a fall to land, picks one good
  up (1002), carries it home (carry walk), puts it down (1003), adds rate/10
  tenths and gains experience. With his hut full and no carrier he carries
  products to the nearest store [M 11.10.4.2.3].
- Growth sweep: the original visits width x height / 2000 cells every 2 ticks
  (0x42397b); the engine visits the same cells per second, so the map in 332 s.
  An event 1 entry advances on a visit when p <= 1, else with chance 1/p
  (seeded generator) [V].

## Transport (economy_tasks.odin)

One good per trip, carriers included. A workshop carrier fetches missing raw
materials from the nearest store or producer and takes products to the nearest
store; a store's carrier collects products round his store (within his
JobWalkRange); the barracks carrier fetches its kit [M 11.10.5.3]. Goods and
room on their way are promised at both ends [A: the original does not
coordinate]. Taking a good out of a house takes 3 ticks and putting one in 5,
with no animation [measured]; an idle walker looks again after 2 s [A].

## Walking (pathfinding.odin, walkers.odin)

A* on the placement grid (odd rows offset half a cell), blocked by water (map
`sfgm` bit 1 clear), houses' and landscape objects' BaseArea; a felled tree
frees its cells. Searches are resumable with a node budget per sim step
(`PATH_BUDGET_PER_STEP`). Every economy walker moves every step and is drawn
interpolated between steps; a player's right-click order owns its creature
until it ends, then the walker continues from there.

## Not modelled

Huntsmen, fishermen, shepherds (animals); wells and the 30 s gates (demand
decay, idle counter); store required/minimum stock and merchants; consumption
(food, furniture); construction; repair of damaged houses; reproduction of
trees and planting; signpost hops of the search; production quantity limits.
The experience credit for carriers is ours [A].

## Damaged and fallen houses (docs/COMBAT.md, Buildings)

- **Fallen** (`economy_destroy_house`): everyone inside comes out alive at the
  door with an empty task; the workers, carriers, homes and school places in
  it are given up (`job_session_lose_house`, the workplace marked
  `destroyed`: it takes no new assignment and leaves the workplace lists); a
  walker fetching from it or delivering to it drops the trip and goes home;
  its stock and promises are dropped (a workshop's goods are lost, not
  researched); its footprint leaves the walk grid. Indices never move, and
  `economy_house_references` is 0 afterwards.
- **Closed** by the user's forced exit (`buildings.forced_exit_below` in
  config/combat.yaml, below 10% condition; not the original): the occupants
  come out the same way, but the house keeps its people and stock. Going in
  is refused (`task_house_refused`): a worker stands idle and tries again
  after `TASK_RETRY_SECONDS` (with the needs on, the needs' failed handler
  runs instead). Carriers still deliver to and fetch from its door, since
  that needs no entry.

## Checks

- Unit tests: production_test.odin (rates and truncation, timings from creature
  slots, sweep period, cycle durations and drift), economy_test.odin,
  economy_world_test.odin (felling, delivery tenths, certificate after five,
  conservation of goods), pathfinding_test.odin, walkers_test.odin.
- Game smoke: f_010's woodcutter trainee earns his certificate after exactly
  5 deliveries; later his wood reaches the main store.
