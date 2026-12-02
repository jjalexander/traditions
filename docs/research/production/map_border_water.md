# The map's black border is not water

The user saw a southwest Native American fisherman on Heirs of Vinland (`data_m/f_005.map`)
standing on a cliff and fishing into the black edge of the map. The user's rule: **there is no
water round the map**.

## What the map data says

- Every map is framed by the terrain pattern `Border 1` (group `border 1`, main group `border`),
  drawn black. Its `GroundFlagSet` is `1` [D patterndefs_normal.cif, read through the engine's
  pattern table]. On f_005, 7803 of the non-buildable cells within 8 cells of the edge have it
  on their point's `apem` triangle; 3 lie further in [D, probe of 2026-11-28].
- Water patterns carry `GroundFlagSet 2`: `Water 01`..`07` and the `unterwasser` and
  `sand trans` transition sets (a few `sand trans` triangles carry `4`) [D]. Land patterns carry
  `4 8 16` (construction.md 3.1). So the pattern flags tell water (2), the border (1) and land
  (8) apart.
- The map's `sfgm` byte does not. Its bit 1 (0x02) is "all six triangles round the cell have
  pattern flag 8" (0x41db0b, construction.md 3.1 [V]): buildable ground. Border cells and open
  water both store 0x00. Row 370 of f_005 reads 0x00 on x = 0..4 (`Border 1`), then 0xe0 at
  x = 5 (`berg_lo 2`, a cliff whose triangles touch the border) and 0xe2 from x = 6 [D].
- Of f_005's cells with bit 1 clear, besides water and the border, about 1900 have a land
  pattern on their point (cliffs, mountain edges, beach cells touching water) [D].

## What the engine did

The walk grid and the region flood treated every cell with `sfgm` bit 1 clear as water. The border
ring touches the sea, so it joined the sea's water body (region 0, 110 fish at the start of
seed 1). A fisherman's shore test (0x456083: a coarse neighbour in a water region holding fish)
then passed next to the border. The tent at door 10,371 sent its men to 7,371 and 8,370 to fish
the cells 5,370, three cells into the black edge, and they caught fish from the sea elsewhere,
because a catch takes the first fish of the whole region in row order (animal_trades.md 4.2)
[O: autoplay `--trace-fish`, seed 1, 60 game minutes, 295 catches over all tents].

## The rule now

Per cell, from the two triangles of the cell's point (`apem`, `bpem`), for cells off buildable
ground only:

- either triangle is the border pattern (flag 1): **border**, no region at all;
- else either is a water pattern (flag 2): **water**;
- else **land** (a cliff): blocked like before, not water.

A cell on buildable ground is land. Walking is unchanged: every cell off buildable ground is
still blocked. Building and well holes still refuse every cell off buildable ground
(`WALK_UNBUILDABLE`). Only fish, fishermen and the regions read water.

The original's rule is now read (fishing_reach.md) [V]: it uses the six triangles round a cell,
not its point's two. A cell is land when any of them has flag 4, water when all six have flag 2,
and in no region otherwise (the border among them). The engine has not taken that rule yet, so
the region test stays in `docs/TO_MEASURE.md`.
