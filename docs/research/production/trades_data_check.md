# Animal trades and wells: checks against the installation

Checks made while implementing [animal_trades.md](animal_trades.md) and
[wells_growth_planting.md](wells_growth_planting.md) (economy_ground.odin,
economy_animals.odin, economy_hunting.odin, economy_wells.odin, resources.odin).
Everything here was read from the installed data files with a throwaway dump
tool or from the engine's own smoke run; the original executable was not run.
Tags: [D] installed data, [V] verified against the data or the original's
stored state, [I] inferred.

## 1. The recomputed ground layer equals the stored `oibm` [V]

The engine rebuilds water and nutrition per terrain point from the terrain
patterns and dug water holes (wells_growth_planting.md §2), then compares each
point's byte (water << 4 | nutrition) with the map's stored `oibm` layer.

| Map | Points | Equal |
|---|---|---|
| f_010 | 25600 | 25600 |
| f_001 | 10000 | 10000 |

The game smoke prints this as `ground_match` on its `SMOKE GAME animals` lines.
The formula, the cell → point mapping (rows with y & 3 = 1 shift right, 2 left)
and the hole rule are therefore confirmed on two maps.

## 2. Installation facts the implementation relies on [D]

Trades (houses.cif, creatures.cif):

| Trade | Jobs | House | Output rows | Notes |
|---|---|---|---|---|
| Huntsman | 56 / 12 | hunter_tent | Pelt (4), Food (2) | `Production 100 25` |
| Fisherman | 54 / 13 | fisher_tent | Food (2) | |
| Shepherd | 63 / 20 | shepherd_house | Wool (9) | |
| Farmer | 58 / 15 | farmer_tent | Grain (6) | `JobWalkRange 30` |
| Well | — | fountain_tent | Water (8), capacity 5 | `State 16`, no workers |

baker_house and brewery_house take Water (8) as a raw material.

Animals:

- Rabbit: `Corpse good_cadaver_02`, `AnimalHuntable`, `WalkOn 128 8`.
- Fish (186-190): `WalkOn 16 2` (water walkers).
- Sheep (185) carries its own work animation in slot 2000 (`Sheep_Work`, 235
  frames), played while it is shorn.
- Cadaver landscape elements have Mode 31; the Cadaver good (27) is drawn with
  `good_cadaver_01` piles.

Animation event frames (animation event, frame, length):

| Animation | Event | Frame | Frames |
|---|---|---|---|
| Prick | 127 | 16 | 27 |
| SpearThrow | 126 | 12 | 57 |
| Angle | 129 | 462 | 471 |
| Shear | 132 | 230 | 232 |
| PickUp | 120 | 10 | — |

The farmer's slot 2002 is ThrowOut (sowing), slot 2000 Harvest.

Landscape groups:

- `grain` has two Seedlings, `grain 01a` and `grain 01b`, both water 5..8 and
  nutrition 2..6.
- Berries: `03` → `01` on event 2, `01` → `02` at p = 8, `02` → `03` at p = 5.
- Mushrooms have `Reproduce` but no `ReproduceData`, so they never spread.

## 3. Missions that exercise the trades [D]

| Mission | What it has |
|---|---|
| f_010 | a player-0 farmer, no hunters; 477 animals placed (39 fish off water dropped), 11 regions of which 7 water |
| f_001 | a shepherd at 41,145 (house 42,140) and 4 sheep |
| i_003 | a hunter (job 12 at 51,118, hunter_tent 76,132), a fountain_tent at 58,132, a baker and a farmer |

The engine's game smoke checks the shepherd on f_001 and the huntsman and the
well on i_003. On i_003 the ground round the well passes the water ring test
(rings 1..3 >= 10): it fills its 5 Water, and the huntsman takes pieces of a
cadaver already lying on the map besides his first kill (5 pieces brought
after 1 kill in 178 s) [I].
