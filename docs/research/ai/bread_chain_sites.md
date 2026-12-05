# Bakeries and wells far from the mills (Dec 2026)

Our engine, not the original: the computer players' site placement (`ai_place`,
computer_script_ai.odin).

## The observation

The user saw a Native American player's two bakeries and a well standing far from the
mills, on the dry ground below the village [O: the user's screenshot, live game on
f_005, Heirs of Vinland]. The game's API (`/player/1`, 125 game minutes) gave player 1's
houses: mill at 65,250, bakeries at 59,270 and 80,284, well at 73,278.

## Why (read from the code, then traced)

The autoplay site trace (`--trace-sites`) now prints, for each bakery and well, the cell
steps from its door to the nearest mill's door and how `ai_place` found its site: the pass
(0 off the green land, 1 the rings, 2 beyond them) and the centre it searched round
(`Script_Place_Note`, `autoplay_trace_bread_sites`).

f_005, seed 1, 90 minutes, before the change [O]:

| Player | House | Steps to mill | Pass | Centre |
|---|---|---|---|---|
| 2 | bakery | 23 | 1 | mill |
| 2 | well | 33 | 1 | bakery's site |
| 3 | bakery | 31 | 2 | mill |
| 3 | well | 39 | 0 | bakery |
| 3 | second bakery | 45 | 0 | well |
| 3 | second well | 41 | 0 | bakery |

Two causes [V, computer_script_ai.odin]:

1. **A well's only partner was the bakery.** A well takes nothing in, and only bakeries
   take water, so it searched round the bakery (or a store before any bakery).
2. **The first centre with a site won.** A bakery searched round its mill, then round its
   wells, then the stores. The off-green pass runs over every centre before the ring pass,
   so a second bakery took a spot by the well whenever the mill had no off-green spot
   near it. Each new bakery and well then anchored on the last one, and the cluster crept
   away from the mill.

The first bakery's distance is the land: the rings round a mill lie on the farm's green
land, which other houses keep off (Native Americans 23 steps, Mayans 31 with nothing free
until the search past the rings).

## The change

- **Partners' partners** (`ai_chain_partners`). A row that takes nothing in (a well) also
  has as partners the workshops making its customers' other goods: the mill, whose flour
  the bakery takes with the water. So a well searches round the mill too.
- **Nearest the partners, not first found** (`ai_chain_cost`). Of the sites found round
  every centre in a pass, a workshop with partners takes the one whose door has the least
  sum, over each partner good, of cell steps to the nearest partner's door. The pass order
  (off the green land first) stays, so houses still keep off the fields.

Houses already standing do not move.

## Measured after

f_005, seed 1, 90 minutes [O]:

- Player 2's well: 23 steps from the mill, found round the mill (was 33, round the bakery).
- Player 4's second bakery: placed between the mill and the well by their summed distance.
- Player 3 (Mayans): unchanged. The bakery had no site near the mill in any pass, and the
  well found none off the green land round the mill.

Not measured in a live game.
