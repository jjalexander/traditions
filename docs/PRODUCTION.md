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
- Showing the stock (research/production/house_stock_display.md):
  - In the world, every house but a store draws, after its body, a pile for each
    `Stock` row whose flag is set and that holds goods. The pile is the row good's
    `StockGFX` element, at the body's position, frame `FirstBob + min(units - 1,
    Elements - 1)` (0x418e4b, 0x405ec2) [V]. The economy copies each house's
    whole goods per row into its draw every step (`viewer_economy_sync_stock`,
    `draw_house_stock`).
  - A flag-1 row without a `StockGFX` entry would take the generic `goods.cif`
    pile at an offset from the row's last two numbers [V]. No installed house has
    one, so that path is not drawn.
  - The workshop window lists every `Stock` row under the condition bar's row
    (0x44efe5) [V]: the good's icon (GUI sprite 40 + Type), its name, units/capacity
    and `<` for incoming or `>` for outgoing. Names come from `goods.cif` rather
    than the original's count-dependent goods text [A].
- A storage building has `State` flag 8 and takes goods 0-26; Cadaver (27) is
  never stored (0x41a2d9) [V]. Its room is the user's design, not the
  original's (next section).
- Workshops add whole goods unclamped and production tenths unclamped up to
  0xffff (0x41a27f); a row is full at stock >= capacity (0x419b44) [V].
- `AddHouseStock x y good n` (StartUp): good by name (any case) or Type number;
  a store clamps to the room left, so the script's order decides which good
  fills it first; a house with no row for the good drops the command; the
  misspelt `AddHousStock` is not a command (0x428599, 0x4abe18) [V].

## Storage: shared room and per-good limits (economy_storage.odin)

**A deliberate departure from the original, by the user's design.** The original
gives every store `Level` x 100 of EACH good (0x45d625), so a warehouse holds
200 wood and 200 stone and 200 of everything else at once: room that cannot be
used for anything else. traditions gives each store ONE room for all goods
together, and lets the player cap single goods:

- Total room = `Level` x `storage.total_capacity_per_level` (config
  `config/economy.yaml`, **200**, a design value, not [A]); a house type may have
  its own total (`storage.house_types: { <houses.cif Name>: <total> }`). Supply
  tent and tribal stores (Level 1) 200, warehouse and headquarters (Level 2) 400.
  With 200, `--check` reports 56 of the installed scripts' 932 `AddHouseStock`
  commands clamped by a store's room (the script's order decides which goods
  fit); the original's per-good room loses fewer (its count under the old rule
  was not recorded).
- Per store and per good the player sets a limit, 0..total. **Default: no
  limit of its own** (the good may use any free room).
- `has_room(g, n)` = total stock + n <= total AND count[g] + n <= limit[g]. It
  replaces the original's three capacity reads
  (`research/production/merchants_and_stores.md` §5.1): R1 `has_room` (the
  carrier and worker delivery choice, `stock_full` / `stock_room`, and the
  merchant), R2 the store-add clamp (`stock_add`: deposits, `AddHouseStock`,
  the merchant's unload) and R3 the window's capacity line. Room promised to a
  carrier on his way counts against every good's shared room [A, as all our
  promises].
- **A limit lowered below the stock destroys nothing**: no more of that good
  comes in until the stock is below the limit. No flow is added to move the
  excess out: carriers never take from stores; consumers (meals, tools, shoes,
  housekeeping) and merchants (above the minimum) take from it as always.
  A carrier whose store stops taking the good he brings (limit or total lowered
  while he walks) keeps it and tries every 2 s [A, `TASK_RETRY_SECONDS`] to put
  it away at his house or another store with room, rather than dropping it for
  a new errand.
- Live reload: the running game checks the file once a second; a change gives
  every store its new total at once. A store left over a smaller total keeps
  its goods and takes no more.
- The window (`viewer_house_gui.odin`): "Capacity used/total" (text 329 with
  the goods held, then "/total"), the goods list, and for the selected good its
  count, limit and the - / + buttons (1, 10 with Shift). The `-` sets a limit of
  total - step the first time; a `+` that reaches the total clears it again.

The original's store policy is kept as researched (§3, §4 there):

- `required` and `minimum` per good, 0..255, changed by - / + (1, 10 with
  Shift [I: the input bit is taken as Shift]), commands 37-40; no relation to
  the room. Only merchants read them: they fill a store up to `need = max(demand,
  required)` and never take it below `minimum`. Carriers and consumers ignore
  both (0x419ae3 raw count) [V].
- `demand` per good, 0..20: +1 at every own store (up to 10, nearest first)
  that a store-allowed goods search scanned within its reach without finding the
  good (`nearest_supply_within`: meals, tools and shoes, housekeeping;
  0x42605d), -1 for every good every 360 ticks (29.88 s, 0x419943) [V]. The
  storage carrier's collection raises none. How fast it climbs depends on how
  often a failing walker searches again (`TASK_RETRY_SECONDS`, [A]).
- The window shows up to 5 goods by descending demand with max(1, demand/4)
  "!" (demand only, never a required amount alone, 0x44f7cd), a green marker
  (icon 0x89) on a good with required > 0 and a red one (0x8a) with minimum > 0.
  Where the list, the rows and the buttons sit was not read from the original;
  their places are ours [A].

## Merchants (economy_merchant.odin; research/production/merchants_and_stores.md §2)

- The merchant (job 72) has no workplace. His ring offers, per post, Assign
  first / second trading post (coins 158 / 159, hint text 399 "Choose a
  stock"; command 23) or, once set, Clear (160 / 161; command 24) [V ring row D].
- **Valid posts: the player's own storage buildings, not already one of his
  posts.** The original's picking accepts a friendly store (same player or
  attitude >= 70; settler_window_ring.md §5); posts at another tribe's store
  are left out with trading, so which foreign houses qualify stays the open
  question of merchants_and_stores.md §2.1.
- With both posts set he works (task 5): needs first at each trip boundary,
  then a walk into the current post (walk style slot 1002 "Walk_Merchant_Full"
  with goods in the cart, 1000 "Walk_Merchant_Empty" without), then at once,
  with no animation:
  1. unload the cart slots tagged for this post into its store, under
     `has_room`; **what does not fit stays in the cart** and is tried again on
     the next visit (the original destroys it at its per-good clamp, which the
     shared room rules out);
  2. fill the empty slots (10, **mixed goods**) one unit at a time with the good
     of largest shortfall at the other post, `need - count` (ties to the lowest
     good id), while this store holds more than its minimum (and the goods
     promised to carriers); ours: the shortfall counts what the cart already
     holds for that post and stops at the other store's room (limit and shared
     room), so nothing is loaded that could not be unloaded (the original loads
     blind);
  3. one `JobEducationValue` of experience (0x45b6f8; no work-cycle needs
     cost), the other post becomes current, the next trip starts at once.
- Nothing wanted: he walks back and forth with an empty cart. A failed walk or a
  closed post: he waits 2 s and tries again [A, `TASK_RETRY_SECONDS`]. A post
  that falls is cleared (0x45c382); with a post missing he idles (needs only).
- Consequences of keeping what does not fit: goods for a post that stops taking
  them (limit lowered, total shrunk) stay in the cart until it has room, and a
  cart full of them leaves him shuttling without moving anything; a merchant who
  changes profession keeps his record, cart included, untouched (nothing empties
  it). The original has neither case, since it destroys at unload.
- He keeps the walk speed his creature had at session start; whether the two
  merchant walk styles differ in WalkSpeed was not checked.
- **Left out: trading with other tribes** (agreements, store offers, foreign
  exchange, demand 20 for the payment good at home, messages 0x13/0x14, the
  Change trade agreement window). `SetTradeOffer` would be trivial to parse
  (`<slot> <goodA> <nA> <goodB> <nB>`, §9), but trade mode needs foreign posts,
  which the own-store rule above excludes, and the agreement window; nothing
  could reach it.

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
- Growth sweep: see "Growth and spreading" below.

## Transport (economy_tasks.odin)

One good per trip, carriers included (merchants carry 10, above). A workshop carrier fetches missing raw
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

## Ground water, nutrition and regions (economy_ground.odin)

Research: [wells_growth_planting.md](research/production/wells_growth_planting.md) §2,
[animal_trades.md](research/production/animal_trades.md) §1.4.

- Every terrain point (half resolution) gets a water and a nutrition value
  0..15, recomputed from the terrain patterns' `MaxWater` / `MaxNutritional`
  as the original does: (own two triangles + ring of six / 6) / 4, plus 10 per
  dug water hole (road layer bit 0 with `& 0x30 == 0x10`), kept to 4 bits [V].
  The result equals the map's stored `oibm` layer on f_010 at all 25600 points
  (the smoke prints `ground_match`). A cell between two points reads their mean.
- Land and water are flooded into regions from `sfgm` bit 1; a region under 10
  cells is dropped, at most 0xfa [I]. Every region counts its huntable animals
  (a water region's count is its fish).

## Animals (economy_animals.odin, viewer_animals.odin)

Research: animal_trades.md §2.

- `SetCreature p id x y n` places n animals [V]. Fish off water are dropped.
- An idle animal decides: on one decision in 3 it stands ((r & 15) + 1) x 12
  ticks, and a shorn sheep regrows its wool on 1 in 12 of those; otherwise it
  wanders up to 8 steps in one direction, staying in its region, on open cells,
  within 10 steps of where it was placed. With no step anywhere it is deleted,
  without a corpse [V]. The direction is drawn evenly [A]; a step takes the
  type's walk step time [I]. Park-Miller random numbers, one generator per world.
- Animals do not breed, eat or age [V by absence]. Rabbits come back: every
  3600 ticks each player's first 3 manned hunter tents with no game on a
  9-round probe get one rabbit 5..8 steps north-west where nothing stands [V].
- Animals are drawn from the map's creature draws (one per animal; a line with
  n > 1 gets copies) and re-sorted into the world order as they cross cells.

## Huntsman, fisherman, shepherd (economy_hunting.odin)

Research: animal_trades.md §3-5 and §8. Each try starts in his house with his
product's row not full; with nothing found he waits there and looks again.

- **Huntsman** (hunter_tent): the nearest cadaver piece or huntable land
  animal within JobWalkRange of his door. A piece is fetched like a gatherer's
  good. An animal is walked to; within 1 step he plays Prick (event at frame
  16), within 16 he throws (SpearThrow, event at 12, flight max(3, 2d + 3)
  ticks); farther he walks again, up to 4 retries per hunt. The target stands
  still 240 ticks. The kill leaves the type's `Corpse` element (rabbit 2
  pieces, boar 3, bear/bison 4) and lowers the region's count; he picks the
  pieces up one by one and each Cadaver adds rate/10 tenths to Pelt and to
  Food at home [V].
- **Fisherman** (fisher_tent): a shore cell within JobWalkRange / 3 of his door
  whose coarse ring (half resolution, steps 0, 2, 4, 5) touches water with
  fish; one of the first 2 found. Angle plays; at frame 462 the region's first
  fish (row order) steps down a level (`fish 0n` → `0(n-1)`, `fish 01`
  removed) and he carries 1 Food home. Empty water offers no shore cell [V].
- **Shepherd** (shepherd_house): one of the 2 nearest woolly sheep within
  JobWalkRange, stopped 240 ticks; on its cell Shear plays and at frame 230 it
  becomes `sheepnude` (193) and he carries 1 Wool home [V].
- After a failed try he goes home before the next [I]. Experience is credited
  per good brought home, as for gatherers.

## Wells and the house gate (economy_wells.odin)

Research: wells_growth_planting.md §3 and §7.

- Every 360 ticks (30 s) the house gate runs: each workplace without a worker
  counts one more gate (a store, barracks, school, well or dwelling never
  counts; a worker resets it) and raises
  the idle notice 0x16 once, at 40 (20 minutes) [V; the notice's wording is
  ours, A]; each well (`State 16`) whose wettest point on rings 1..3 round it
  has water >= 10 adds 1 Water, up to its row's 5; then every store's demand
  falls (Storage, above) [V].

## Growth and spreading (resources.odin)

Research: wells_growth_planting.md §4.

- Every 2 ticks the sweep visits the next width x height / 2000 cells
  (integer division: a small map may visit none), with three random numbers
  shared by the run [V]. A cell's first event-1 entry with p > 0 applies when
  p == 1 or (x + r1) % p == 0; it replaces the element and the visit ends.
- Otherwise an element with `Reproduce` and `ReproduceData a b c`, c != 0,
  spreads when (x + r1) % c == 0: its group's Seedling r2 % n goes on the
  first cell of hex ring R = a + (x + r3) % (b - a) that is no road, house or
  ExtendedArea and whose water and nutrition fit the seedling's ranges [V].
  Mushrooms (no ReproduceData) never spread. Berries regrow through their
  event-1 chain.
- **Farmer**: with no ripe grain in reach he sows: a random `grain` Seedling
  on the nearest cell within JobWalkRange of his door that fits its ranges and
  holds nothing but a replaceable element; ThrowOut plays and the seedling
  appears at its event [V]. Sowing earns experience.

## Not modelled

Merchants' trading with other tribes and store trade offers; consumption
(food, furniture); construction, including placing wells and their build
preview (the water ring test is there) and the contractor digging water holes;
repair of damaged houses; the scout burning trees (no scout task); PlantTree
(no code that starts it was found); the fisherman's notification 0x17 (the
research disagrees on when it is sent, animal_trades.md §1.2 against §8.8);
signpost hops of the search; production quantity limits. The experience credit
for carriers is ours [A].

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
  conservation of goods), pathfinding_test.odin, walkers_test.odin,
  economy_storage_test.odin (shared room, per-good limits, a limit lowered below
  the stock or under a carrier on his way, script stock, window buttons and
  Shift, demand from searches and its decay, config keys and reload) and
  economy_merchant_test.odin (fill by shortfall, minimum, mixed cart, unload
  under the shared room, posts and ring, the shuttle in a world) and
  economy_trades_test.odin (ground formula and water holes, hex rings,
  regions, animal wander bounds and deletion, fish step-down, the fisher's
  shore test and empty water, the hunt and its pieces, the four retries,
  rabbit respawn, shearing, regrowth odds, wells, the idle notice, growth and
  spreading, sowing, the trade config sections) and mission_test.odin
  (`StockGFX` parsing, the pile frame by units).
- Game smoke: f_010's woodcutter trainee earns his certificate after exactly
  5 deliveries; later his wood reaches the main store. The main stock house's
  window reads "Capacity 130/400", a click selects a good, its limit steps by 1
  and 10 (Shift) and clears at the total, required steps by 10, and a forced
  config/economy.yaml reload keeps the total. `SMOKE GAME animals` lines give
  f_010's and f_001's animals and regions and the ground layer's match with
  `oibm`; f_001's shepherd must shear a sheep and bring the Wool home, and on
  tutorial i_003 the huntsman must kill and bring Pelt home and the well must
  draw Water, each within ten game minutes; the tent must then hold goods in
  piled rows, and its window and piles are captured to
  `test-tmp/game-house-hunter.png`. A `SMOKE GAME trades f_010` line
  gives what sowing, growth, spreading and the idle counter did.
