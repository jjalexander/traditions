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
  never stored (0x41a2d9) [V]. It has no limit, by the user's design, not the
  original's (next section).
- Workshops add whole goods unclamped and production tenths unclamped up to
  0xffff (0x41a27f); a row is full at stock >= capacity (0x419b44) [V].
- `AddHouseStock x y good n` (StartUp): good by name (any case) or Type number;
  a store takes the whole amount; a house with no row for the good drops the command; the
  misspelt `AddHousStock` is not a command (0x428599, 0x4abe18) [V].

## Storage: no limit (economy_storage.odin)

**A deliberate departure from the original, by the user's design.** The original
gives every store `Level` x 100 of EACH good (0x45d625) and destroys what passes
that clamp (merchants_and_stores.md §5.1). traditions gives storage buildings
no limit at all: no total, no per-good limit, and no 0xffff tenths ceiling per
good (that ceiling stays for workshop rows).

- Every store takes any amount of every good 0-26 (`store_make`,
  `STORE_ROOM`): `stock_full` is never true and `stock_room` is never short for
  a store, so the original's three capacity reads (R1 the carrier, worker and
  merchant delivery choice, R2 the store-add clamp, R3 the window's capacity
  line) never turn a good away. Deposits, `AddHouseStock` and the merchant's
  unload put in the whole amount; nothing is clamped or destroyed.
- There is nothing to configure: `config/economy.yaml` has no storage section
  (an old file's `storage:` block is warned about as an unknown key and
  ignored).
- The window (`viewer_house_gui.odin`): "Capacity n" (text 329 with the goods
  held, no total), the goods list, and for the selected good its count; the
  only buttons are the store policy's below. The list (and the HUD's goods
  panel) shows the goods in groups under headings, by use: building, food,
  raw materials, settler goods, each rank-I kit as a group of its own (archer:
  bow and tunic; spearman: spear and leather armour; swordsman: sword and iron
  armour), and military (gold, beer) (`Good_Group`, `goods.odin`; the user's
  design, not taken from the original). Goods are shown by their
  `ongame_goods` names, not their goods.cif section names ("Tools A"), which
  scripts use, with the first letter upper case ("Wooden tool"; the user's
  choice, the table has "wooden tool").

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
  1. unload every cart slot tagged for this post into its store, which takes
     all of it (the original destroys what passes its per-good clamp);
  2. fill the empty slots (10, **mixed goods**) one unit at a time with the good
     of largest shortfall at the other post, `need - count` (ties to the lowest
     good id), while this store holds more than its minimum (and the goods
     promised to carriers); ours: the shortfall counts what the cart already
     holds for that post (the original does not);
  3. one `JobEducationValue` of experience (0x45b6f8; no work-cycle needs
     cost), the other post becomes current, the next trip starts at once.
- Nothing wanted: he walks back and forth with an empty cart. A failed walk or a
  closed post: he waits 2 s and tries again [A, `TASK_RETRY_SECONDS`]. A post
  that falls is cleared (0x45c382); with a post missing he idles (needs only).
- A merchant who changes profession keeps his record, cart included, untouched
  (nothing empties it).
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

**Enough is enough (the user's rule, for every player; the original has none).**
A master (his job has a trainee job, `job_is_master`) whose workshop makes a
tool, shoes or a military good (`ENOUGH_STOCK_GOODS`: wooden and iron tools,
shoes, spear, bow, sword, iron and leather armour, tunic, beer) starts no
cycle and fetches no input while his player's standing houses hold
`workshops.enough_stock` (economy.yaml, 10 [A]; 0 turns it off) of the product
(`workshop_has_enough`, `player_goods_held`). He stays in the house, carries a
full output row out as before, and works again once the stock is below it. A
trainee works on to his certificate. The house's carrier still tops up its
input rows, which hold only their capacity. The rule keeps a staffed workshop
from turning finite wood, pelts and iron into goods nobody uses [O: the user].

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
- **Fruit trees** (`resource_picks`): the fruit collector also picks full fruit trees. A standing
  tree (Mode 10) with an event 2 entry gives 1 food where it stands: he plays slot 2002 (apples;
  pick-up time without it), carries 1 food home, and the tree follows event 2 to `fruit tree empty`,
  which grows back through `bloom` to a full tree. The work search takes ripe berries or such a tree
  (0x455e68), the work test offers 2000 (berries) and 2002 (apples) to job 52/9, and PickupApples
  carries 1 Food and applies event 2 (0x45af10) [V; research/production/wells_growth_planting.md
  §5, §6.3]. A full fruit tree counts as ready like a ripe bush, so he takes the nearer of the two.
  The computer player's count of food in a site's reach includes them (`player_view_land_spots`).
- **Woodcutters spare far fruit trees** (the user's rule; the original's woodcutter fells any tree
  in his reach [I]; `fruit_tree_spared`). Measured in cell steps from the ground of his player's
  buildings, sites included (`player_building_ground`; a house with no known ground counts its
  cell and door), with `woodcutters.fruit_tree_steps` (economy.yaml, 10; -1 turns the rules off)
  and `woodcutters.settlement_steps` (5):
  - within 5 of a building other than a woodcutter's house (fruit farms included) he fells it;
  - otherwise, within 10 of a fruit farm (a house that gathers food with no hunter or fisher in
    it: `house_type_picks_fruit`) it
    stands: the farm's orchard is the ring more than 5 and at most 10 steps out. A woodcutter's
    tent beside the orchard does not open it;
  - otherwise he fells it only within 10 of any building of his, his own hut included, so the
    fruit trees close to it still fall. His search reaches about 40 steps
    (`JOB_WALK_RANGE_STEPS` [A]), so most of the fruit trees he could reach stand.

  Every stage counts: the full tree, the picked `fruit tree empty`, `bloom` and the young trees,
  whose growth chain leads to a full one (`resource_fruit_tree`). Clearing a reserved building
  spot (`clearing_target`) still takes any tree on it or in the way. Logs already lying are
  picked up as before.
- **Fallen logs** (the user's rule, not the original's): wood lying on the map (the `trunk`
  elements, felled trees, wood piles: Mode 11) is picked up without a hut. A store carrier brings
  one in from within his range when his store holds no wood (before the houses' goods), or when he
  has nothing to collect from houses; a builder whose wood no house
  holds takes one from within 50 cells of his site (`construction.pickup_cells` [A]) to the site.
  The woodcutter already takes lying wood as well as felling. Both leave alone any log within reach
  of one of the player's staffed woodcutters' huts (`nearest_lying`), which take their own felled
  logs. On Heirs of Vinland this lets the Inuit, who start with no wood, build a first hut.
- **Goods on the ground go first, slightly** (the user's rule), by `ground_goods.bonus_steps`
  (3 [A]):
  - A gatherer takes his good lying ready (a felled log, a pile) over the nearest one still to be
    worked (a standing tree, a whole stone, a farm-field tree included) unless it lies more than
    that many steps farther: a woodcutter gathers logs on the ground before he fells a tree.
  - A store carrier, besides the empty-store wood rule above, compares the nearest good lying on
    the ground that his store has room for (any felled log or wood lying, or a goods pile such as a
    refund or surplus; not a ripe bush or a cracked stone, which are gatherers' work;
    `nearest_ground_good`) with the nearest house to collect from, and takes the ground good unless
    it lies more than that many steps farther. With no house to collect from he takes it whatever
    its distance within his range.
  - **What a site lacks first** (the user's rule). After the empty-store wood rule, a store
    carrier takes the nearest good lying within his range that his player's sites need beyond what
    his houses hold for builders (`site_short_goods`: needed less delivered and built in, summed
    over his sites, against the goods in his stores and the products in his houses not yet
    promised), before the houses' goods and the nearest other ground good. A torn-down house's
    refunded pelt lay for 30 minutes while carriers took logs nearer the store [O:
    research/ai/pelt_salvage.md].
  - **Nearly full houses first** (the user's rule; the original's store carriers go nearest first
    [M 11.10.5.3.2]). A house whose output row has at most `store_carriers.near_full_room` (1 [A])
    goods of room left, after the goods carriers already come for (`store_output_room`), is
    collected from before any nearer house and before goods on the ground, the one with the least
    room first, then the nearest. A full row stops its house's work. -1 turns the rule off.
  - The carrier of a house without inputs (a woodcutter's hut) only takes its output to a store; he
    never picks up goods on the ground.
- **Salvage first** (the user's rule: "carriers should prioritize emptying buildings that are
  targeted by salvage operations and the resulting construction materials"). A computer player
  targets a house for salvage before it tears it down (`Command_Salvage`, `economy_salvage`;
  docs/AI.md, Exhausted houses are torn down). While it is targeted:
  - its workers, whatever their trade, carry its goods out, whatever row they lie in, to the
    nearest store with room, and do no other work (`task_carry_out_salvage`);
  - a store carrier of that player, before every rule above, fetches a good from the nearest such
    house whose door lies in his range, whatever its row (`salvage_supply`);
  - the house comes down only once it is empty (the computer player's check).
  Where it came down its spot is kept (`economy.salvage_spots`), and next a store carrier picks up
  the nearest refund pile within `construction.refund_reach` + 1 of such a spot, in his range,
  whatever its good (`nearest_salvage_pile`), before the empty-store wood and the sites' short
  goods. A spot with no pile left by it is dropped. Typechecked and test-compiled only; not run.
- **Unwalkable cells limit the working area** (the user's rule; the original's radius is a plain
  distance [I]): a house's working area is the cells its men reach from the door within the search
  radius walking round what blocks the way (water, cliffs, the map's border, houses, trees),
  flooded over the walk grid (`work_area_build`, economy_work_area.odin). A blocked cell next to a
  reached one belongs to it (a tree is felled from beside it) but is not walked through. Every work
  search keeps to it: gatherers (logs and sources), huntsmen, fishermen's shore cells, shepherds,
  the farmer's sowing, store carriers (houses to collect from and goods on the ground, and the huts
  whose logs they leave alone), and builders' log pickup. The computer player's counts of what lies
  in a site's or house's reach use it too (`player_view_work_area`). On open ground it is the
  same circle as before.
- **A woodcutter's area takes in the settlement it touches** (the user's rule, not the original's):
  the cells within `woodcutters.settlement_steps` (economy.yaml, 5; 0 turns it off) cell steps of
  the ground of one of his player's buildings, sites included, form parts where they meet; each
  part his walked area touches (one of its open cells lies in the area or next to an open cell of
  it) is his work area too (`house_work_area`, `work_area_join_zone`). Woodcutters' houses make no
  such cells (the user's rule; `Building_Ground.settled`, `house_type_gathers` wood: a
  woodcutter's tent, the Native Americans' woodcutter's lodge, their sites), so a woodcutter alone
  in the forest gets nothing more. A part joins up by walking from
  cell to cell within it, so it stops at water or a cliff, and a blocked cell beside a walked one
  (a tree) is in it. A building group whose cells do not meet his area stays out. His standing-tree and
  log searches use the area, and so does the selected house's overlay (its shaded cells and the
  trees it marks, which also leave out the fruit trees he spares). Clearing reserved spots, the
  store carriers' "huts whose logs they leave alone" and the computer player's reach counts keep
  the plain walked area.
- **Woodcutters clear reserved spots before anything** (the user's rule, not the original's): a
  computer player reserves the spot for a house where only trees and logs stand in its way
  (`Command_Plan_Site`, economy_clearing.odin; see docs/AI.md), and any player's site placed on
  what can be gathered waits the same way (Placement below). Every gatherer of that player whose
  reach takes in such a spot first takes what gives his good on it (a stone collector the rock, a
  fruit gatherer the ripe bush); for a woodcutter: every tree or log whose
  BaseArea meets the house's ExtendedArea, or whose ExtendedArea meets its BaseArea (the test the
  placement check makes), nearest his door first. While none on the spot is within his reach (deep
  in a forest), he fells the reachable one nearest the spot, so he cuts his way in. A spot beyond
  every woodcutter's reach (twice his search range, `clearing_reach`) is cleared by the woodcutters
  of the player's staffed woodcutter's tent nearest it, however far they must walk
  (`clearing_far_woodcutter`) [O: the user: "woodcutters should be able to go outside their work
  ranges to clear trees blocking a building site"]. Seedlings still
  take root on a reserved spot (trees do not keep to people's plans, the user's rule); the
  woodcutter cuts them as he clears it. The walk grid counts per cell how many of its
  covers and ExtendedAreas are trees' or logs' (`tree_covers`, `tree_extended`), so the placement
  check can leave them out (`construction_check_place`, `Clear_Mode`). A grown tree, a falling one
  and a log count, and so do saplings: on a reserved spot a woodcutter also cuts down seedlings and
  young trees (any element whose growth leads to a tree, `Economy.sapling`; 31 kinds on f_005), with
  a felling's work time and no wood, and goes home empty-handed (the user's rule) [O: autoplay f_005
  seed 1: a Mayan residence tent placed over a sapling at minute 1 had 2 saplings cut and its site
  placed by minute 3].
- **Woodcutters clear farm fields first** (the user's rule, not the original's): a woodcutter
  looks first for wood within `farming.field_radius` cells (6 [A]) of the door of one of his
  player's farms, standing or being built, inside his own reach, and fells the nearest such
  tree before any other. Trees seed saplings round themselves (the growth sweep), so without this a
  forest next to a farm spreads over its field. 0 turns it off.
- **A full row: the worker carries it himself** (the user's rule): every worker whose product row
  is full (gatherer, huntsman, fisherman, shepherd, workshop worker) takes one good to the nearest
  store with room, carrier or not, instead of standing idle until a carrier comes. He waits only
  when no store has room for it. A workshop worker also fetches a missing input himself when nobody
  is bringing it (none of that good promised to the house), carrier or not. Every missing input
  counts, not only the first: a bakery with no flour and no water whose carrier is bringing flour
  has its baker fetch the water (the user's rule). He runs no other errands.
- **Nothing to work: he carries the house's goods out** (the user's rule): a gatherer, huntsman,
  fisherman or shepherd who has found nothing to work for 180 s in a row (no good in reach, no
  animal; a farmer first sows; `TASK_CARRY_OUT_AFTER_SECONDS`, a design value) takes one whole
  good of his house's products to the nearest store instead of standing idle
  (`task_carry_out_idle`). Carrying out at the first empty search moved food from tents near the
  homes to far stores and cost births (f_005, 150 minutes, two seeds: 322 and 329 alive against
  355 and 368) [O]. So the last worker of a house whose ground is spent empties it
  before a computer player tears it down (docs/AI.md, exhausted houses).
- **Known enemies** (the user's rule, not the original's): gatherers, huntsmen, fishermen,
  shepherds and the farmer's sowing pass over any target within 12 cells of a hostile soldier or
  15 cells of a hostile house that the player knows of (`economy_near_enemy`; the spots are written
  once a game second from combat's attitudes, `economy_note_enemies`).
  See [research/movement/enemy_keep.md](research/movement/enemy_keep.md).
- Growth sweep: see "Growth and spreading" below.

## Transport (economy_tasks.odin)

One good per trip, carriers included (merchants carry 10, above). A workshop carrier fetches missing raw
materials from the nearest store or producer and takes products to the nearest
store: an empty input first, then the products, then topping up. Among the
inputs he always fetches the one the house has least of, in stock plus on its
way (ties to the lowest good id), so a bakery with 9 flour and 1 water gets
water [the user's rule; the original's order is untraced]; a store's carrier collects products round his store (within his
JobWalkRange); the barracks carrier fetches its kit [M 11.10.5.3]. Goods and
room on their way are promised at both ends [A: the original does not
coordinate]. Taking a good out of a house takes 3 ticks and putting one in 5,
with no animation [measured]; an idle walker looks again after 2 s [A].

## Walking (pathfinding.odin, walkers.odin)

Research: [movement/pathing.md](research/movement/pathing.md).

A* on the placement grid (odd rows offset half a cell), blocked off buildable
ground (map `sfgm` bit 1 clear: water, the map's border, cliffs), houses' and landscape objects' BaseArea (a site's from
the moment it is placed); a felled tree frees its cells. Searches are
resumable with a node budget per sim step (`PATH_BUDGET_PER_STEP`). Every
walk the economy, the needs, the family orders and combat make goes through
this search, and each next cell is checked again as the walker steps onto it
(a site placed on his way makes him search again). Every economy walker moves
every step and is drawn interpolated between steps.

- A walker standing on blocked ground (a door on the BaseArea, a site placed
  over him) walks off it by the fewest blocked cells (`PATH_COST_ESCAPE`), never
  more than the nearest open cell needs, and once on open ground never steps
  back onto it, the target aside [A]. Before this, people a site was placed on
  stood inside it for good.
- A player's Go to (right-click) owns its creature until it ends, then the
  walker continues from there. It runs the same A* at once on its own arrays
  and the drawn walk follows the path at the walk type's speed; a blocked
  target sends him to the open cell nearest it, and no way refuses the order
  [A]. Animals ordered by the player still walk straight.
- Roads in the search: a step between two road cells costs half (the original's
  road-to-road 1 against land's `Resistance` 2, research/production/roads_drawing.md
  §3); on a map with roads the A* estimate is scaled by 10/21 to stay a lower
  bound, so such searches expand more cells (`path_step_cost`).
- Not modelled: other terrain step costs (stone 3; 1000 blocks), blocked
  terrain other than water, `WalkRange` as a search limit.

## Ground water, nutrition and regions (economy_ground.odin)

Research: [wells_growth_planting.md](research/production/wells_growth_planting.md) §2,
[animal_trades.md](research/production/animal_trades.md) §1.4.

- Every terrain point (half resolution) gets a water and a nutrition value
  0..15, recomputed from the terrain patterns' `MaxWater` / `MaxNutritional`
  as the original does: (own two triangles + ring of six / 6) / 4, plus 10 per
  dug water hole (road layer bit 0 with `& 0x30 == 0x10`), kept to 4 bits [V].
  The result equals the map's stored `oibm` layer on f_010 at all 25600 points
  (the smoke prints `ground_match`). A cell between two points reads their mean.
- Land and water are flooded into regions; a region under 10 cells is dropped,
  at most 0xfa [I]. Every region counts its huntable animals (a water region's
  count is its fish). A cell is water when it is off buildable ground and its
  point's terrain is a water pattern (GroundFlagSet 2); the black border round
  every map (`Border 1`, flag 1) is in no region, and cliffs are land [D; the
  user: there is no water round the map]. Before, every cell off buildable
  ground was water, the border joined the sea, and fishermen fished it
  ([map_border_water.md](research/production/map_border_water.md)).

## Animals (economy_animals.odin, viewer_animals.odin)

Research: animal_trades.md §2.

- `SetCreature p id x y n` places n animals [V]. Fish off water are dropped.
- An idle animal decides: on one decision in 3 it stands ((r & 15) + 1) x 12
  ticks, and a shorn sheep regrows its wool on 1 in 12 of those; otherwise it
  wanders up to 8 steps in one direction, staying in its region, on open cells,
  within 10 steps of where it was placed. With no step anywhere it is deleted,
  without a corpse [V]. The direction is drawn evenly [A]; a step takes the
  type's walk step time [I]. Park-Miller random numbers, one generator per world.
- In the original animals do not breed, eat or age [V by absence:
  [animal_trades.md §2.4-2.5](research/production/animal_trades.md)]. Ours
  breed (below); they still do not eat or age. Rabbits come back: every
  3600 ticks each player's first 3 manned hunter tents with no game on a
  9-round probe get one rabbit 5..8 steps north-west where nothing stands [V].
  **Off in this game:** `rabbit_respawn_tents` is 0 (built in and in
  `config/economy.yaml`), since the user does not want rabbits appearing out of
  nowhere [O: the user]; 3 restores the original.
- **Wild animals breed (our rule, economy_animal_breeding.odin)** [O: the user:
  "create a system of wild animal reproduction"], so that hunted game, and the
  pelts for leather armour, does not run out over a long game. The original has
  nothing like it (above). Every `breed_ticks` (7200 ticks, 597.6 s [A]; 0 turns
  it off) one pass goes over the animals in order. An animal breeds when:
  - it is land game: its type has `AnimalHuntable` and does not swim. That is
    the rabbits, snow rabbits, boar, both bears and bison. Fish do not breed,
    since a fish creature is a stock level (`fish 05` is five catches, a catch
    takes one level), not a head; sheep and the mule are herded animals, not
    game; butterflies and mosquitoes are scenery;
  - its species (same MasterJob) has fewer alive on the map than
    `breed_map_percent` (100 % [A]) of what the mission placed: breeding
    replaces hunted game and does not grow a species past its start;
  - another of its species in its region, not yet paired in the pass, stands
    within `breed_mate_range` (12 [A]; it was 4, too short for a thinned herd
    whose animals wander up to 10 steps from their anchors: verification runs
    on f_010) steps;
  - fewer than `breed_density_cap` (6 [A]) of its species, itself included,
    stand within `breed_density_range` (8 [A]) steps;
  - a cell next to it is free (its region, open land, no animal on it).

  The pair has one young on one of the free neighbouring cells, drawn evenly
  with the animals' generator, created as the rabbit spawner creates its rabbit
  and with its parent's anchor, so it wanders the same home range. Both parents
  are done for the pass; the young counts toward the caps at once and breeds from
  the next pass. A species down to one animal on the map, or with its last two
  in different regions, does not come back. So hunters spare a species' last
  `breed_keep` (2 [A]; 0 turns it off; off too while breeding is off) animals
  (`animal_hunt_kept`): they are no hunter's target, a hunter on his way to one
  searches again, a blow at one kills nothing, and the computer players do not
  count them as game when they place or keep a hunter's tent [O: verification
  runs on f_001 and f_010, seeds 1-3, 300 min: with breeding on, snow rabbits
  went 15 to 0 and 11 to 0, ice bears 7 to 1 and 3 to 0, hunted out between
  two passes]. Nor is one of them deleted when it has no free step (0x411a5e
  deletes such an animal without a corpse): it moves to the nearest open cell of
  its region with no animal on it, within 12 steps (`ANIMAL_REFUGE_RANGE` [A]),
  which becomes its anchor; with none it is deleted as before [O: f_001 seed 1, the
  last two snow rabbits went at once with no kill, boxed in beside a building]. A species the mission placed with 2 or fewer is never hunted. The keys are in `config/economy.yaml`
  under `animals:`; the values are guessed (TO_MEASURE.md).
- Animals are drawn from the map's creature draws (one per animal; a line with
  n > 1 gets copies) and re-sorted into the world order as they cross cells.

## Huntsman, fisherman, shepherd (economy_hunting.odin)

Research: animal_trades.md §3-5 and §8. Each try starts in his house with his
product's row not full; with nothing found he waits there and looks again.

- **Huntsman** (hunter_tent): the nearest cadaver piece within JobWalkRange of
  his door, else the nearest huntable land animal there. A piece comes first
  however much nearer an animal stands (the user's rule; the original takes the
  nearer of the two [I]) [O: the user saw a huntsman go after a living animal
  while a carcass lay nearby]. verify44 against verify43 (9 games of 300
  minutes; nothing else in the game logic changed between them) [O: autoplay]:
  pelts held at the end 577 → 898, alive 1070 → 2086, warriors armed 369 →
  541, players wiped out 22 → 7, houses lost 841 → 558, score −51367 →
  −20091. A piece is fetched like a gatherer's good. An animal is walked to; within 1 step he plays Prick (event at frame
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
  becomes `sheepnude` (193) and he carries 1 Wool home [V]. "Nearest" counts
  from the placement cell; the working area is flooded from the door like every
  other. Flooded from the placement cell, the house's own cells walled it in:
  f_001's area was 7 cells with none of its 4 sheep, and no shepherd in the
  verify autoplays made wool until this was fixed [O: autoplay f_001 seed 1;
  docs/research/ai/kit_chains_verify9.md].
- After a failed try he goes home before the next [I]. Experience is credited
  per good brought home, as for gatherers.

## Wells and the house gate (economy_wells.odin)

Research: wells_growth_planting.md §3 and §7.

- Every 360 ticks (30 s) the house gate runs: each workplace without a worker
  counts one more gate (a store, barracks, school, well or dwelling never
  counts; a worker resets it) and raises
  the idle notice 0x16 once, at 40 (20 minutes) [V; the notice's wording is
  ours, A]; then every store's demand falls (Storage, above) [V].
- **Wells** (the user's rule, in place of the original's): the original's gate
  fills each well on wet ground with 1 Water, up to 5 [V]. The engine fills
  nothing. A well (`State 16`) whose wettest point on rings 1..3 has water
  >= 10 is a supply of Water to anyone. A bakery's or brewery's carrier walks
  there, works `wells.draw_seconds` (10 s [A]) at its door and carries one
  bucket away. One draws at a well at a time; anyone else waits at the door
  for his turn. A draw brings up two buckets: one is carried away, the other
  stays in the well (up to its 5) and the next who comes takes it without
  drawing. Research: [well_drawing.md](research/production/well_drawing.md).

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
- **Trees ignore reserved spots (a departure, at the user's request: "trees
  do not conform to human rules").** As in the original, every ExtendedArea
  blocks a seedling: plants', houses' and construction sites' alike [V
  0x41dbe3, flag bit 0x04 set by 0x41f8c8, research/production/construction.md].
  A spot a player has only reserved for a house while it is cleared does not
  (`Command_Plan_Site`, economy_clearing.odin); the woodcutter clearing it cuts
  any seedling that roots there. As in the original, only the seedling's own
  cell is tested and growth has no footprint test [V 0x41e34f], so a tree
  seeded just outside a house's ExtendedArea can grow over it. (A rule keeping
  every growth form off houses' ground was tried and dropped at the user's
  word.)
- **Farmer**: with no ripe grain in reach he sows: a random `grain` Seedling
  on the nearest cell within JobWalkRange of his door that fits its ranges and
  holds nothing but a replaceable element; ThrowOut plays and the seedling
  appears at its event [V]. Sowing earns experience. When his tent's grain
  row is full and no store has room for grain, he sows instead of waiting, so
  the fields are grown when grain is taken again (the user's rule; the
  original's farmer presumably waits like every gatherer [I]).

## Construction (economy_construction.odin, viewer_build_gui.odin, viewer_construction.odin)

Research: construction.md. Values: `construction:` in config/economy.yaml.
Everything is reached through player commands (docs/AI.md), so the human's
windows and the computer players use the same checks.

- **Build menu** (§2): the Viking list, which is tribe 0's AllowedHouses
  without merchant_house and tailor_house [I]. It is filtered by:
  - the player's tribe AllowedHouses, and not ForbidHouse;
  - unlocked: StartHouses, AllowHouse, JobsAllowsHouse for every job one of
    his settlers has held, and the HouseNeedsHouses closure;
  - State bit 4 [I].

  The list keeps houses.cif order; the original draws a tree whose order was
  not read [A]. `Player_View.build_menu` holds it.
- **Placement** (§3, `construction_check_place`; `Command_Place_Site`). The
  checks run in this order, after the type check (`No_House`) and the menu
  check (`Not_In_Menu`):
  1. The anchor is on the map (`Off_Map`).
  2. Any cell may be the anchor. The original allows only the terrain-point
     lattice, one cell in four (research §3.2, [V]); the user wants every cell
     [O: the user], so that test and its `Bad_Anchor` refusal are left out. The
     computer players' site searches still try lattice cells only (a subset).
     While placing, the build preview shades every cell within 16 of the
     pointer: red where an object's or house's ground lies, green where the
     house may be anchored (`draw_build_grid`). A selected house whose men go
     out for their work (no inputs, something to make: gatherers, hunters,
     fishers, farmers, shepherds) shows its working area: the cells its men
     reach from the door within its first trade's search radius walking round
     what blocks the way, shaded blue, the edge rimmed
     (`draw_selected_work_area`, `house_work_reach`, `work_area_build`) [O: the
     user]. What its men work at in that area is marked in gold, by the first
     trade as the searches pick it (`house_work_targets`) [O: the user wants
     the resources in range highlighted]:
     - a huntsman: carcass pieces and huntable animals on land;
     - a shepherd: sheep;
     - a fisher: the fish water off the shore;
     - a gatherer (stonemason, woodcutter, collector, farmer): every placement
       that gives his good, standing, lying or picked where it stands. Those
       growing back are left out.

     Claimed targets and those near an enemy stay marked.
  3. The type has a footprint element (`No_Footprint`).
  4. A well needs water >= 10 on hex rings 1..3, or ground where its site can
     dig water holes to reach it (`No_Water` when it cannot). By the user's rule
     there are no "Dig for water" orders. Instead the site's BuildTime grows by
     one BuildRiver (115 ticks [D], 10 build steps) per hole needed: 1 on water
     0..5, 2 on 6..9. The holes are dug when the well is finished
     (`economy_digging.odin`). Research:
     [well_digging_rule.md](research/production/well_digging_rule.md).
  5. Every ExtendedArea cell is on the map, on buildable ground and in no
     BaseArea (`Ground_Blocked`).
  6. Every BaseArea cell is in no BaseArea or ExtendedArea (`Area_Blocked`),
     and within BuildGroundDeltaHeight (default 20) of the anchor's height
     (`Too_Steep`); every house's BuildGroundDeltaHeight is 20 [D].
  7. One of the player's own creatures is within 40 cells (`Too_Far`) [I].
  8. No spot reserved for another house touches it (`Area_Blocked`;
     economy_clearing.odin).

  **The ground overlay (G)** (`draw_unbuildable_ground`) marks in grey every
  tile the map marks not buildable (`WALK_UNBUILDABLE`: `sfgm` bit 1 clear,
  water, cliffs and the border; the ground check 5 refuses), the same for
  every viewer [O: the user]. Slope is no property of a tile, only of a house
  against its anchor (check 6), so the overlay does not show it. Over it each
  house shows its ground (`draw_house_ground`): red the cells it covers, yellow
  the ring it keeps clear, green its door. A house destroyed in a fight or torn
  down shows none: it gave its ground back (`economy_destroy_house` leaves the
  walk grid as it was before the house) [O: the user saw destroyed and salvaged
  houses leave their footprint on the ground]. The ground its site levelled
  stays level, as in the original (0x41e56d).

  **Sites on what can be gathered** (the user's rule, not the original's, which
  refuses such a spot) [O: the user]. When checks 4-6 refuse only because of
  what a gatherer can take at that moment, the spot is taken anyway: grown
  trees, falling trees, logs, ripe bushes, rocks, clay, goods piles and ripe
  grain (an element that lies as a good, or that working turns into one), and
  seedlings and young trees, which a woodcutter cuts down there for nothing;
  not an unripe bush (`Clear_Mode.Gatherable`, the walk
  grid's `gather_covers` and `gather_extended`). The click reserves the spot
  (an `auto` Site_Clearing): the player's gatherers whose good stands on it
  take that first (a woodcutter the trees and logs, a stone collector the rock;
  see "Woodcutters clear reserved spots before anything"; seedlings may still
  root there and are cut too), and once a second the engine places the site as soon as the plain
  check passes (`clearing_update`). While placing, such anchors are shaded
  yellow and the pointer reads "build here once cleared". A waiting site shows
  its BaseArea shaded yellow and the house's ghost, its picture faint, over it
  (`draw_clearings`, `draw_house_ghost`) [O: the user]. A click on it (its
  ground, or up to 6 rows above, where the ghost rises) selects it and opens a
  small window at the bottom right: its name, "Waiting for the ground to be
  cleared", the close box and Burn house (144), which cancels it
  (`Command_Cancel_Plan`) before any of the ground is cleared [O: the user].
  The window's look is ours; the original has no such site. Not built: goods
  piles on a spot are cleared only when a store carrier happens to fetch them. Whether rocks and clay pits are always worked down to nothing is not
  checked [U]; one that is not would hold its site back for good.
  [O: autoplay f_005 seed 1: a Mayan residence tent placed at 14,62 on such
  ground at minute 1 became its site at minute 3 and was nearly built at 5.]

  **No fog rule:** the original also refuses unexplored ground, but the
  engine has no fog of war, so that check is left out.
  `player_view_check_place` gives the computer the same answer the preview
  shows.
- **Site** (§4, §5): a house with flag 4 that starts at 0 HP.
  - Goods are used strictly in ConstructionSet order. Each one used adds
    BuildTime / n steps to the budget, with BuildTime rounded up to a
    multiple of n.
  - Every 12 ticks a site with budget takes one step (HP += maxHP / BT),
    whether builders are there or not [I].
  - The first step flattens the ExtendedArea to the anchor's height and
    clears the BaseArea's landscape.
  - At steps == BT it completes: two more HP steps, the order is dropped,
    the builders are released, a House_Finished event fires, and it becomes
    a workplace like any other.
  - A site is drawn faintly: alpha 60..255 by progress, tinted
    {200,190,170} [A]. The original's BuildLayers are not drawn.
- **Builders** (§6): jobs 55 and 11.
  - An idle builder with no workplace takes the nearest site order (distance
    plus steps done). A site holds up to 12 builders.
  - He fetches one good per trip from a store. It is the next good in set
    order that the site's other builders are not already carrying or
    fetching.
  - He deposits it at the site (TASK_UNLOAD_SECONDS [A]) and plays
    BuildHouse (210 ticks), using the next good at the start.
  - With nothing left to fetch he leaves the site.
  - `Command_Assign_Workplace` sends a chosen builder to a site.
  - In the site's window his hover text names his role "Constructor" (place role 0x10, text
    390, the people control's role list at 0x448738-0x44893d), as a worker's names "Worker"
    [O: the user checked it in the original; research/interface/house_window_hover_labels.md].
  - Carriers never deliver to sites. Other trades are refused a site
    (`Under_Construction` from the command; `Wrong_Trade` from the session).
- **Surplus — a deliberate deviation** (§6.3, the research's
  recommendation): a delivery the site no longer needs is dropped as a ground
  pile at the builder's cell. The original destroys it.
  `surplus_to_ground: 0` restores the original.
- **Demolition and destruction** (§8; `Command_Demolish`, the house window's
  Burn button). Both refund the same way, as ground piles near the anchor
  (up to 5 a pile within 10 cells):
  - a site returns everything delivered and built in;
  - a finished house returns ceil(c / 2) of each good of its set, plus its
    stock.

  Combat's destruction refunds too. Two limits apply:
  - a good with no ground pile element whose take chain gives it back (pelt
    on maps without a pelt pile) refunds nothing;
  - goods that find no free cell within 10 rings are lost.

  `counts.refunded` counts what was dropped.
- **Repair** (§10; `Command_Repair`, the settler window's Workplace pick on a
  damaged own house). A builder walks to the house, loses his workplace, and
  plays BuildHouse, adding 20 HP a cycle with no goods until the house is
  full. Computer players send 2 idle crew builders to each damaged house
  (AI.md, Repair).
- **Human UI.**
  - C opens the build window [A]. It reuses the Change Trade list's frame,
    listbox and close button, because the original build window's art and
    positions were not read [A].
  - A row starts placing. The preview paints the footprint's ExtendedArea and
    BaseArea cells green or red under the pointer, with the verdict ("build
    here" or the refusal) below it.
  - A left click places the site. Escape or a right click gives up.
- **Roads** (§9; economy_roads.odin, viewer_roads.odin; research/production/roads_drawing.md).
  - `Command_Plan_Road` lays one order on each cell of the walking path between two cells. A cell
    that already has an order or a road is skipped, and so is a cell a road cannot go on. Each
    player has at most 100 orders (0x42fc1f). `Command_Cancel_Road` takes one order off.
  - An idle builder without a workplace weighs the road orders against the sites, nearest first.
    Taking an order claims it and the player's orders on its six neighbours for 60 s, so two
    builders do not pave the same stretch. The claim is renewed while he works on it [A].
  - He fetches one stone, walks to the cell and plays BuildStreet (120 ticks; a master takes 48).
    The cell, and every neighbour holding an order of his, becomes a road. One stone paves up to
    7 cells.
  - A road goes only on land that is not blocked and has no mark of its own. Paving writes the
    `rtsm` value and marks the walk grid's road cell. A step between two road cells costs half in
    the path search (Walking).
  - When no stone is found, his idle builders leave the road orders for
    `ROAD_NO_STONE_SECONDS` (20 s [A]).
  - Roads, water holes and snow are drawn over the ground with `road.cif`'s patterns, as in the
    original.
  - **Road tool** (viewer_road_tool.odin; research/interface/road_tool.md). The build window's
    last row, Build road, or R [A] starts it. Click the start, then the end. Once the start is
    set, grey markers show the cells the order would mark. Each order shows a marker stone
    (`build_road_player01`) in its player's colour. Clicking one of his markers opens a window
    with Remove marker.
  - Paving removes everything on the cell: grass, flowers and goods lying there
    (0x41e6c6 → 0x41e25a; research/production/roads_drawing.md §4).
  - The computer players plan roads (docs/AI.md, Roads).

## Not modelled

Merchants' trading with other tribes and store trade offers; consumption
(food, furniture); fences (Construction, above); the contractor digging water
holes; the scout burning trees (no scout task); PlantTree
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
  its promises are dropped; its stock and construction refund are dropped
  as ground piles near it (Construction, above); its footprint leaves the
  walk grid. Indices never move, and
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
  conservation of goods, store carriers' ground goods and a site's lacking material), pathfinding_test.odin, walkers_test.odin,
  economy_storage_test.odin (a store takes any amount, script stock goes in
  whole, window buttons and Shift, demand from searches and its decay, no
  storage config keys, reload) and economy_merchant_test.odin (fill by
  shortfall, minimum, mixed cart, a full cart and a whole unload at a store
  with no limit, posts and ring, the shuttle in a world) and
  economy_trades_test.odin (ground formula and water holes, hex rings,
  regions, animal wander bounds and deletion, fish step-down, the fisher's
  shore test and empty water, the hunt and its pieces, the four retries,
  rabbit respawn, shearing, regrowth odds, wells, the idle notice, growth and
  spreading, sowing, the trade config sections), construction_test.odin
  (menu and unlocks, each placement rule, site steps and order, builders
  sharing and one-good trips, surplus pile, completion, refunds, repair,
  refusals, config) and mission_test.odin (`StockGFX` parsing, the pile
  frame by units).
- Game smoke: f_010's woodcutter trainee earns his certificate after exactly
  5 deliveries; later his wood reaches the main store. The main stock house's
  window's capacity line shows the goods held with no total, a click selects a
  good, its required amount steps by 10 (Shift), and a forced
  config/economy.yaml reload keeps the store's goods. `SMOKE GAME animals` lines give
  f_010's and f_001's animals and regions and the ground layer's match with
  `oibm`; f_001's shepherd must shear a sheep and bring the Wool home, and on
  tutorial i_003 the huntsman must kill and bring Pelt home and the well must
  draw Water, each within ten game minutes; the tent must then hold goods in
  piled rows, and its window and piles are captured to
  `test-tmp/game-house-hunter.png`. A `SMOKE GAME trades f_010` line
  gives what sowing, growth, spreading and the idle counter did.
- `SMOKE GAME construction` (f_010): C opens the build window, a click on the
  cheapest house's row starts placing, and a map click places the site where
  the preview accepts it. f_010's builders must then deliver every good and
  finish it: it stops being a site, is drawn plain, and is counted built.
  test-tmp/game-build-window.png and game-build-placing.png show the window
  and the preview.
