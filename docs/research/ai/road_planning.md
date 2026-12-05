# Computer players plan roads (Dec 2026)

Our engine, not the original. The user asked for roads like the original's and then for the
computer players to build them ("Yes, build roads").

## The original

The original's computer player issues no road orders. Its passes (research/ai/computer_player.md)
staff houses, find builders, roll births, rebuild the houses it started with (§4.3) and fight. None
of them calls the road command (command 47, research/production/construction.md §9) [I: no call
found in the passes read; the AI's code was not swept for every call of 0x42d60e]. In the
original, roads come from the mission's map (`rtsm`, research/production/roads_drawing.md) and from
the human.

## Our rule (`ai_roads`, computer_script_ai.odin)

Built from the design the user agreed (the last section below). The script player reads only his
Player_View and sends the road tool's commands: `Command_Plan_Road` and `Command_Cancel_Road`.
The engine facts come from `player_view_road_ground` (road, may be paved, or neither),
`player_view_road_markers` (his unpaved orders and other players') and
`player_view_road_step_time` (player_view.odin).

1. **Footsteps** (`ai_road_heat`). Every `SCRIPT_ROAD_SAMPLE` [A] he adds one to the cell of each
   of his settlers on the map who stands elsewhere than at the last sample, so walking counts and
   standing at work does not. A gatherer's workers (`ai_gatherer_row`: woodcutter, stone or clay
   collector, hunter, fisher, berry collector) count none, their carriers do: the user asked that
   a very hot path between a woodcutter's hut and the forest not be paved. Those walks follow the
   trees as they fall, out to land no other house uses. On f_010 seed 1 the bots then paved 97
   cells in 60 minutes instead of 134 [O]. A farm's workers (`ai_sows`) count none either: their
   steps over the fields made a road across a field from the farm to a tower ("The farm to the
   tower" below). Both are `ai_landwork_places`. The whole map halves every `SCRIPT_ROAD_HALF_LIFE` (30 min, the
   user's value). A sample stands for `SCRIPT_ROAD_SAMPLE` seconds of a walker's time, so a cell's
   heat × 5 s is about the seconds his people walked over it, the older the less [I].
2. **Walking saved.** The step speed onto a road is WalkSpeed × num / den (needs config
   `road_speed_num` / `road_speed_den`, 6 / 4; viewer_family.odin), so a road step takes den / num
   of the time and saves 1 − den / num, a third. A road cell is worth heat × 5 s × that.
3. **Stone's price** (the user's "inverse to surplus"). `spare` is his stone (less what lies in
   workshops' input rows) less what his sites still need. The reserve is two rows' worth: twice
   the mean stone need over his build window's rows that need stone, at least
   `SCRIPT_ROAD_RESERVE_MIN` [A]. A stone costs `SCRIPT_ROAD_STONE_SECONDS` × reserve / the stone
   left above the sites' needs once the road's stones are counted out, so `base` when what is left
   equals the reserve and half at twice it; infinite when nothing would be left. Pricing what is
   left after the road keeps a road's price from rising while it is paved, since each stone laid
   leaves one fewer in store and one fewer to lay [I]. Both the walking saved and the price are
   over the heat's memory.
4. **Stone per road.** One stone paves up to 7 cells (construction.md §9.3). Along a line, a
   builder's claim keeps the next order free for him, so each stone paves his cell and the next:
   about one stone per two cells, (n + 1) / 2 for n new cells [I; measured 1.9 to 2.1 cells per
   stone, see "Roads owe their stone"].
5. **One road at a time.** Nothing is planned while he has road orders standing or a site of his
   has no builder, so roads never take builders a site needs. A road is planned only when its
   stones fit the stone above the sites' needs and the reserve (the user's "only true surplus" and
   "whole lines only").
6. **Every pair of doors** (the user's "every building pair"). For each of his houses' doors one
   Dijkstra search runs within `SCRIPT_ROAD_MAX` + `SCRIPT_ROAD_DETOUR` cells [A] of it and scores
   every later door at most `SCRIPT_ROAD_MAX` cell steps away, so N searches score all pairs.
   Entering a cell that may be paved costs half a stone at the price before the road less the
   walking it saves, never below `SCRIPT_ROAD_PULL` of that half stone, plus `SCRIPT_ROAD_STEP`.
   A walkable cell no road goes on (a road already, ground that cannot be paved, another player's
   marker) costs only the step: it needs no stone and saves nothing new, so routes join the roads
   he has. The floor came after the user asked that existing roads pull new ones more. Before
   it, a busy cell cost the search no more than a road cell (both fell to the step), so a route
   paved its own line beside a road as readily as it followed the road. The search starts on the
   door or a cell beside it and ends on the other door or the cell beside it that it reached most
   cheaply (a door may stand on the house's ground, which the search does not enter).
   **Both doors join the route** whenever a road may go on them (the user: roads occupy the door
   hexes). Before, the search's end was the road's end, so a road stopped beside a door on the
   house's ground, and beside a walkable door too, since that was a cell cheaper. A door on the
   house's ground can still be paved: the paving check (`economy_can_pave`) reads the walk grid's
   flags, not the house's cover, and a builder paves a cell from beside it [V
   economy_roads.odin].
7. **The best road.** For each pair the route's new cells give n, their walking saved and their
   stones. The pair whose walking saved less stones × price (at the stone left after them) is
   largest and above 0 wins, among those whose stones fit and whose n is within the 100 orders a
   player may hold.
8. **Orders.** One single-cell `Command_Plan_Road` on each new cell, door to door. A line from one
   end to the other would follow the engine's walking path, not the route.
9. **Standing markers are paved to the end** (replaced the cold-marker rule, see "Roads owe
   their stone" below). While his markers stand no road is planned, so they are one road's.
   Their stone is owed like a site's (`ai_slot_spare`), and they are withdrawn only when the
   building at either end (`Script_Roads.ends`, the two doors) is gone or marked for salvage.

The autoplay road trace (`--capture-roads`) prints each script player's last look (hottest cell,
spare, reserve, pairs, price, walking saved, cells, stones, withdrawn), so `base` can be tuned.

## Values

| Name | Value | Tag |
|---|---|---|
| `SCRIPT_ROAD_PERIOD` | 30 s between looks | [A] |
| `SCRIPT_ROAD_SAMPLE` | 5 s between footstep samples | [A] |
| `SCRIPT_ROAD_HALF_LIFE` | 1800 s | the user's choice |
| `SCRIPT_ROAD_STONE_SECONDS` (`base`) | 30 walking seconds per stone when the stone left equals the reserve | [A], tuned in autoplay (below) |
| `SCRIPT_ROAD_RESERVE_MIN` | 4 stones | [A], tuned with `base` |
| `SCRIPT_ROAD_MAX` / `SCRIPT_ROAD_DETOUR` | 40 cell steps between doors / 8 cells more for the search | [A] |
| `SCRIPT_ROAD_STEP` | 0.01 s per cell, a tie-break toward shorter routes | [A] |
| `SCRIPT_ROAD_PULL` | a new cell costs the search at least half its half stone | [A] |
| Stone per road | one per two new cells | [O] (1.9 to 2.1 cells per stone, "Roads owe their stone") |
| Road step time | den / num of a step off a road (2/3) | [V viewer_family.odin, needs config] |
| `ROAD_NO_STONE_SECONDS` (engine) | 20 s a player's builders leave roads after no stone was found | [A] |

The guessed values are in docs/TO_MEASURE.md.

### Measured: tuning `base` (Dec 2026)

f_010, seed 1, all script players, `--capture-roads` [O]:

- **`base` 120 s, 60 minutes: no road.** The trace's best fitting road per look reached 20-80 %
  of its price. Example: p0 at minute 30, 8 cells, 4 stones, 117 s saved against 37 s a stone.
  The hottest cell held 20-75 footsteps.
- **Stone is what limits it on this map.** p2 and p4 never held more than 2 stones above the
  reserve of 8, too few for any door pair. By minute 40 every player's spare stone was 0-6, all of
  it going to sites.
- **`base` 60 s, 60 minutes: 15 cells paved**, 11 for p0 and 4 for p1. At minute 20 p0 withdrew a
  10-marker road it had ordered: sites took stone (spare 39 to 27), so the price rose to 21.8 s
  and the road's 87 s saved no longer paid its 5 stones. That is the cold-marker rule working as
  the user chose (no margin).
- The user found 15 cells too few ("Pave more"). **`base` 30 s and `SCRIPT_ROAD_RESERVE_MIN` 4,
  60 minutes: 159 cells paved**. The 10-minute traces show orders standing for p0, p1 and p2
  (p2 after minute 40), none for p3 (no spare stone) or p4. The reserve came out at 5-7: the
  build window's rows' mean need, doubled, now stands above the floor, which had held it at 8.
  The best roads were 3-16 cells. No markers were withdrawn. One picture shows a road winding
  past a field and goods piles.
- **With `SCRIPT_ROAD_PULL` 0.5, 60 minutes: 224 cells paved.** The busiest picture shows one
  trunk with branches off it to the doors, and no two lines side by side. The run is not the same
  game as the one before (other routes change what follows), so the counts do not compare one to
  one.
- **With the doors on the route, 60 minutes: 134 cells paved.** The trace's door count (doors that
  are roads / with a road only beside them / all, standing houses) at minutes 30 and 60: p0
  6/0/23, then no house left; p1 4/0/23 and 10/0/27; p4 2/0/20 and 1/0/14; p2 and p3 none. Every
  house a road reached had its door paved.
- The rule before (busiest house to store) paved 265 cells in the same run. It kept no reserve and
  put no price on stone, so it spent stone this rule keeps for sites [I].

The rule before this one (Dec 2026) ordered one line from the door of the house with the most
people to its nearest store's door, 6-40 walking steps away, once per house.

## Why no bot paved (Dec 2026)

The user saw no road built by the computer players [O: the user]. Read from the code [V]: when
no site stood and no house wanted repair, `ai_builders` sent every idle crew builder to carry at a
store. While sites stood, it sent every idle builder to a site. The engine gives a road order only
to an idle builder without a workplace (`construction_idle_builder`), so none ever took one. Road
orders now count as building work for the crew, and a builder who is paving is left to finish.

A second cause showed once builders took orders [O: `--capture-roads` trace, every paver stuck
in the same errand]. A paver has no workplace, so the needs check (`task_needs_check`) found
him without work. At every boundary of his task it sent him on the no-work wait, so he never
fetched his stone. A paving builder now counts as having work, as a merchant does.

Measured after both fixes, f_010, seed 1, 60 game minutes, all script players [O]: 110 cells
paved by minute 10 and 265 by minute 60.

## Why the paved roads looked black (Dec 2026)

The road patterns (set 255) are the only ground with `Gouraud 1` [D patterndefs_normal.cif], so
their corners take the map's light (`gilm`, 0 to 192 on f_010 [D]). Our light maps 127 to
brightness 1 and higher values above 1 [A: map_gouraud_light_value]. rlgl turns the vertex colour
into bytes without clamping, so 1.25 × 255 wrapped round to 62 and the roads drew near-black
[O: the `--capture-roads` pictures]. The vertex colour is now clamped to 0..1. Lit corners lose
their highlight above 1. How the original brightens past neutral was not read [U].

## Stone against directness: the design agreed with the user (Dec 2026, built)

The user asked that the bots balance the stone a stretch of road costs against how directly it
joins two buildings, and settled the rule in four rounds of questions. It replaced "busiest house
to its nearest store"; "Our rule" above is how it was built.

- **Directness is walking time saved.** A road is worth its walking time saved: the trips over it
  times the seconds each step saves (a road step is faster, `road_speed`, needs.odin), not its
  length against a straight line.
- **Traffic is measured, not modelled.** Each bot keeps a heat map of the cells his own people walk
  over, sampled every few seconds from the player view (his settlers' positions), with a half-life
  of 30 minutes [A: the user's choice of value].
- **Which buildings.** Any two of his buildings, door to door, are candidates; the footsteps along
  a pair's walking path rank it, and the route is pulled toward hot cells, so roads follow where
  people already walk. Houses to stores, chain partners and store to store are not special cases:
  the heat decides.
- **Stone has a price in walking.** The planner weighs walking seconds saved against stone at a
  price `base × reserve / surplus`: a stone costs `base` when his surplus equals the reserve, half
  that at twice the reserve, and so on. Reusing an existing road instead of paving a direct line
  follows from the same sum (fewer stones, maybe less time saved). `base` is a guessed value to be
  tuned from autoplay runs (docs/TO_MEASURE.md once built).
- **Only true surplus.** Roads take only the stone above what standing sites still need plus a
  reserve of about two houses' worth.
- **Whole lines only.** A road is ordered only when that surplus pays for all of it, as now.
- **Cold markers go.** An unpaved marker is withdrawn once its cell's measured saving no longer pays
  its stone at the current price (the same rule that orders roads; the user chose no margin
  against flicker). Paved cells stay. (Later replaced: a road ordered is paved to the end, see
  "Roads owe their stone".)

Settled in the build: one search per door scores every pair (N searches, not N²), all in one
look; the stone a line costs stays about one per two cells [I, above]; markers are weighed as one
stretch (rule 9 above).

## Checked: the gatherers' paths stay unpaved (Dec 2026)

The user asked that a very hot path between a woodcutter's hut and the forest not be paved.
`--capture-roads` now also samples, every 5 game minutes, the cells where gatherer workers walk
(the same test as rule 1, `autoplay_gather_sample`), and at the end prints the 50 hottest of
those cells, which of them are roads or road orders, each such cell's steps to the nearest
gatherer's door and the bots' own heat there ("others", footsteps of everyone else), and pictures
the hottest cell in `DIR/gatherpath.png` (`autoplay_gather_report`, autoplay.odin).

f_010, seed 1, 60 minutes [O]:

| Build | Gatherer cells walked | Top 50 paved or ordered | Where |
|---|---|---|---|
| Before the change (a348bed) | — | 6 | 4 at a door, one 3 steps out, one 14 |
| After (gatherers count no heat) | 2935 | 4 roads, 1 order | 1 at a door, 3 at 10–11 steps, 1 at 14 |

- The hottest cell, 18,37 (heat 90) beside a woodcutter's hut, is not paved; nor are the next
  three (127,21; 94,289; 249,186).
- Every paved hot cell after the change also carries other people's heat (9 to 40), so it was
  paved for their walks: one is a door shared with the village, the others lie on the paths
  between houses 10 to 14 steps from the hut.

So a woodcutter's walks add no value to any road [V: `ai_road_heat`]; a gatherer's cell is paved
only where other people's walks pay for it, or as the door at the end of such a road.

## The farm to the tower (Dec 2026)

The user saw player 0 (Vikings, f_010, live game at about 17 minutes) order a road between his
farm (231,158) and a tower (230,148), which links nothing anyone walks between [O]. The live game's
API showed little traffic there in 3 minutes of samples besides the hunter and the woodcutter, who
count no heat already, and the farmer.

`--capture-roads` now prints each road a script player orders once: the houses whose doors lie
nearest its ends, its cells, and its heat split by walker, counted as `ai_road_heat` counts it
(`autoplay_road_walkers_sample` / `_trace`, autoplay.odin).

f_010, seed 1, before the change [O]:

| Minute | Player | Ends | Heat by walker |
|---|---|---|---|
| 12 | 0 | tower's door, farm's door | farmer 100% |
| 13 | 0 | farm's door, a home's | farmer 93%, builders 7% |
| 26 | 0 | tower's door, farm's door (again) | farmer 100% |
| 10 | 1 | store, farm's door | farmer 38% |
| 14 | 1 | farm's door, a home | farmer 36% |

The cause [V, computer_script_ai.odin]: a road's value is the heat on its cells, and any two doors
may be its ends. The farmer's steps over his fields heat the field, so a route across it between
the farm's and the tower's doors scored well, though no one walks from one to the other.

The change: a farm's workers (`ai_sows`) count no heat, as gatherers' don't
(`ai_landwork_places`). Their carriers still count.

After, same run [O]: no road ends at a farm's door; the 14 roads ordered link stores, homes and
workshops (most of their heat from settlers in no workplace slot, then workers). 94 cells paved in 60 minutes.
Of the 414 cells only woodcutters walked, none is a road or road order.

Not checked in the live game: it runs the build it was started with.

### The woodcutters' own paths

The check above lumps all gatherers together and takes "others" from the bots' halved heat at the
end. A stricter one (`autoplay_wood_report`) counts over the whole run, the same way, the steps of
woodcutters' workers alone (gatherers of wood) and of everyone who is no gatherer's worker. A cell
woodcutters walk and nobody else does is the path from a hut to its trees.

f_010, seed 1, 60 minutes [O] (another run of the same seed: it paved 101 cells, not 97, so
autoplay runs of one seed are not identical):

- Woodcutters walked 918 cells; 464 of them nobody else walked. **None of those 464 is a road or
  holds a road order.**
- The five hottest woodcutter cells (127,21; 18,37; 302,229; 94,289; 235,153; 33 to 42
  footsteps) are all unpaved.
- Of the 50 hottest woodcutter cells two are paved: 86,293 (12 woodcutter steps, 30 by others)
  and 237,176 (9 against 66), 10 and 23 steps from the nearest woodcutter's door: village paths
  that woodcutters cross, where others walk more than they do.
- `DIR/woodpath.png` pictures the hottest woodcutter-only cell, 17,38, beside a woodcutter's hut:
  no road.

## Roads owe their stone (Dec 2026)

The user: "A piece of road should only be built if all the resources necessary for the build are
over the reserve stone." Asked when the reserve should be checked: "i keep seeing road markers
disappear after some road hexes are laid". Asked what should happen to standing markers when stone
runs low: "stones should also be owed to roads, so once the bot decides to lay a stretch of road,
it does complete it. the only exception should be if the building at the end of the road is
destroyed or salvaged". The reserve stays on top of what sites still need, and the rule is for
the computer players only [O: the user].

Why the markers went. The rule [V, `ai_roads` before the change]: while markers stood, each look
weighed their walking saved against their stone at the day's price and withdrew all of them when
it failed. What made it fail [O: the before runs below]: at each withdrawal the trace caught, the
stone left after the road had fallen, because new sites had taken stone, and the price had risen
with it. Seed 5 at minute 220: 7 stones spare for a road of 5, so 2 left and a price of 60 s a
stone. The road saved 230 s against 300. Seed 4 at minute 20: 14 spare for 8, price 25, 160 s
saved against 200.

The rule now:

- **Ordering** is unchanged: a road is ordered only when all its stone (one per two new cells)
  fits above the sites' needs and the reserve.
- **Owed.** The stone of his unpaved markers, `ai_road_stones(player_view_road_orders)`, comes
  off `ai_slot_spare`, as a site's unmet need does. A new road or building counts only on the
  stone left after it.
- **Paved to the end.** Standing markers are no longer weighed. They are withdrawn only when the
  building at either end is gone or marked for salvage: `Script_Roads.ends` holds the two doors,
  and `ai_road_end_stands` looks for a building of his, not marked for salvage, with its door on
  each.
- Builders still fetch stone for an order whatever is left: the stone is owed to it.

The stone a road takes, checked [O]: a counter of stones laid into roads
(`economy.counts.roads_stones`, one per BuildStreet that paved a cell) now shows on the autoplay
road line. f_010, 270 minutes, seeds 2-5: 186 cells for 91 stones, 242 for 126, 173 for 83, 272
for 136. That is 1.9 to 2.1 cells per stone, so one stone per two cells holds.

Same runs, before and after [O]. Before, the trace showed only one look of each player every 10
minutes, so it undercounts withdrawals. After, the road line counts every road ordered and
withdrawn (`Script_Roads.ordered`, `withdrawals`).

| Seed | Before: withdrawals seen (cells) | After: roads ordered, withdrawn | Cells paved before / after |
|---|---|---|---|
| 2 | none | 14, none | 228 / 186 |
| 3 | 1 (6) | 22, none | 230 / 242 |
| 4 | 1 (15) | 19, 1: P0's, as his buildings fell | 132 / 176 |
| 5 | 3 (9, 3, 10) | 20, 2: P0's as his buildings fell, P2's when a huntsman's tent at its end was marked for salvage | 291 / 272 |

Every withdrawal before was of half-paved markers in a standing base. After, a temporary print
at each withdrawal (seeds 4 and 5, removed) named the end that no longer stood.

A building marked for salvage is no end for a new road either (`ai_roads` leaves its door out of
the pairs). Otherwise the road would be ordered and withdrawn again every 30 s until it went.

Seen in seed 4: P2's last road, 11 cells, stood from minute 220 to the end of the run (minute
270) with 11 to 27 stones in stock. Both his builders were at sites, and a builder at a site does
not pave (construction_idle_builder takes road orders only for an idle builder). Under the old
rule such markers could be withdrawn; now they hold their stone and block every new road until a
builder comes free. Asked whether the bot should hold off new sites while a road waits, the user
answered "builders should prioritize actual buildings and repairs before roads" [O: the user].

## Buildings and repairs before roads (Dec 2026)

Before, a builder of the bot's who was paving was left to finish (`ai_builders` skipped any
builder on an errand), and the engine's idle builder takes the nearest order, road or site, as
the original does (`construction_idle_builder`, 0x42f870). So a road beside him won over a site
farther off. Now `ai_builders` treats a paving builder as free: a damaged building first, then
the site with the fewest builders (a site holds 12). He paves only while no site or repair wants
him. Human players' builders still choose the original's way. Both orders stop the paving
(`construction_join_site` and `construction_order_repair` call `roads_stop`) [V].

f_010, 270 minutes, seeds 2-8, before (6d6cb39) and after [O]. P2 is the one tribe alive at the
end in every game:

| Seed | Houses built, all players | Cells paved | Goods past a site's need | P2 alive | Pavers sent to sites / repairs |
|---|---|---|---|---|---|
| 2 | 69 / 66 | 186 / 84 | 6 / 7 | 165 / 136 | 2 / 0 |
| 3 | 71 / 67 | 242 / 230 | 4 / 12 | 179 / 170 | 28 / 1 |
| 4 | 68 / 69 | 176 / 214 | 4 / 17 | 137 / 157 | 62 / 0 |
| 5 | 56 / 55 | 272 / 261 | 7 / 12 | 147 / 56 | 27 / 2 |
| 6 | 67 / 54 | 256 / 198 | 6 / 5 | 155 / 95 | 12 / 1 |
| 7 | 68 / 70 | 216 / 254 | 7 / 10 | 187 / 125 | 18 / 0 |
| 8 | 72 / 67 | 199 / 176 | 7 / 11 | 157 / 131 | 15 / 0 |

- Builders sent from roads: 12 to 62 a game, all accepted. A paver carrying his stone takes it
  to the site; what it does not need is dropped there (the goods column: 33 more over the seven
  games).
- Houses built did not rise: 471 before, 448 after.
- P2's people fell in 6 of 7 seeds. That is not conclusive: going from 7ef0e20 to 6d6cb39 moved
  P2 by +40, +53, -33 and -37 on seeds 2-5. A variant that pulled a paver only to a site with no
  builder paved as much as before and still showed the same drop.

Kept as the user asked. Not checked in a live game.
