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

Every `SCRIPT_ROAD_PERIOD` [A] the script player may plan one road. It reads only its Player_View
and sends `Command_Plan_Road`, the command the human's road tool would send.

1. **One road at a time.** Nothing is planned while he still has road orders
   (`Player_View.road_orders`). Nothing is planned while any of his sites has no builder either,
   so roads never take builders a site needs.
2. **The stone for the whole road** (the user's rule). His stone, less what his sites still need
   (a site's stone slot: needed − delivered − used), must pay for the road. One stone paves up to
   7 cells (construction.md §9.3). Along a line, a builder's claim keeps the next order free for
   him, so each stone paves his cell and the next: about one stone per two cells [I]. A house
   n steps from the store costs (n + 2) / 2 stones.
3. **Which house.** For every house that is not a store and has no road from him yet, find the
   walking distance from its door to the nearest store's door. The distance comes from the
   store-door floods the site search already keeps (`ai_walk_from`). A door on the house's own
   ground, which the flood does not enter, is read from its nearest reached neighbour plus one
   step. The house's distance must lie between `SCRIPT_ROAD_MIN` and `SCRIPT_ROAD_MAX` steps [A].
   Nearer houses gain little, and farther ones cost too much stone. The house with the most
   people (workers, carriers and residents) wins; on a tie, the nearer one.
4. **The road.** He orders a road from the house's door to that store's door. The engine lays one
   order on each cell of the walking path (economy_roads.odin). His idle builders then pave it as
   the human's would.
5. Each house is tried once (`Script_Ai.roaded`), whether or not every cell was ordered. A refused
   or partly laid road is not planned again.

## Values

| Name | Value | Tag |
|---|---|---|
| `SCRIPT_ROAD_PERIOD` | 30 s between looks | [A] |
| Stone per road | one per two cells of the line | [I] |
| `SCRIPT_ROAD_MIN` / `SCRIPT_ROAD_MAX` | 6 / 40 walking steps door to store | [A] |
| `ROAD_NO_STONE_SECONDS` (engine) | 20 s a player's builders leave roads after no stone was found | [A] |

The guessed values are in docs/TO_MEASURE.md.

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
