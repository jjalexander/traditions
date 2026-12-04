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
2. **Spare stone only.** His stone, less what his sites still need (a site's stone slot:
   needed − delivered − used), must be at least `SCRIPT_ROAD_STONE_KEEP` [A]. One stone paves up
   to 7 cells (construction.md §9.3), so a road of 40 steps costs 6 to 40 stones.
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
| `SCRIPT_ROAD_STONE_KEEP` | 10 stones kept over what sites need | [A] |
| `SCRIPT_ROAD_MIN` / `SCRIPT_ROAD_MAX` | 6 / 40 walking steps door to store | [A] |
| `ROAD_NO_STONE_SECONDS` (engine) | 20 s a player's builders leave roads after no stone was found | [A] |

All four are in docs/TO_MEASURE.md. Nothing here has been watched in a game yet.
