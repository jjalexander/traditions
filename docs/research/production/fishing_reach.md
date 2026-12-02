# Is fishing local? One tent and a whole lake (Dec 2026)

The user remembered having to move fisher's tents round the shore of a lake to keep fishing, and
asked whether the original had such locality or whether one tent on the edge of a lake catches
every fish in it, however large the lake. Read from Cultures.exe (the GOG install), building on
animal_trades.md 1.4 and 4.

## Answer

**No locality inside a water body.** One fisher's tent within its men's search radius of any shore
of a lake catches every fish in that lake, wherever they swim, until none is left. What limits a
tent is only:

- **reach**: its fishermen must find a shore cell within their search radius (JobWalkRange 100 / 3,
  unit [U]; animal_trades.md 1.2) next to water of a region that still holds a fish;
- **the water body**: the stock is per region, and a lake can be several regions (below).

Moving a tent along the same region's shore changes nothing. Moving it to water of another region
(another lake, or a part of the "same" lake the region flood split off) gives it a fresh stock.

## Evidence

1. **Every catch takes the first fish of the whole region, not a near one** [V]. The Angle event
   (0x45b405) calls 0x42274a (its only caller, 0x45b424) with the region of the water cell. It
   scans the whole map, rows outer (count `[0x4bcfe0]`), columns inner (`[0x4bcfdc]`), for the
   first cell of that region holding a creature of type 186..190 (`fish 01`..`05`; compare
   0x4227ca..0x4227db). The fisherman's position is not an input. That fish steps down one level,
   or is removed when it is `fish 01` (animal_trades.md 4.2).
2. **The shore test looks at the region's count, not at fish near the shore** [V]. The fisher's
   handler 0x456083 accepts a cell next to water whose region record has a non-zero huntable
   count (+0xc) (animal_trades.md 4.1). One fish anywhere in the lake makes every shore cell of
   it a target.
3. **A region is a whole connected water body, with no size or distance limit** [V]. The builder
   0x42210b runs once at mission start (its only caller 0x4363c5, right after the ground recompute
   0x41d6be). It fills the region byte map `[0x4bd050]` with 0xfe and visits every cell:
   - It reads the six triangles round the cell (0x41ed57, the helper the buildable test 0x41db0b
     uses) and their pattern flags (`GroundFlagSet`, pattern record +0x70, construction.md 3.3):
     any triangle with flag 4 makes the cell **land** (kind 0); all six with flag 2 make it
     **water** (kind 1); anything else is in **no region** (0xff), the black border among them.
   - A new region's record gets its kind, its seed cell and a huntable count of 0. The water
     flood 0x422572 is a depth-first fill over the six neighbours (0x423eda) through cells whose
     six triangles all carry flag 2, with an explicit stack as large as the map's cell count
     (`[0x4bcff8]`); its only stop is a stack overflow, which reports an error. Land floods the
     same way (0x422367).
   - A region under 10 cells is erased (its cells set to 0xff) and its record reused; at 250
     (0xfa) regions the build stops with an error (0x42234f).
4. **Nothing restocks it**: fish are never created during play (animal_trades.md 2.4).

## Can he fish and catch nothing?

Yes, but only for the last fish of a water body [I, from the reads in animal_trades.md 4.1-4.2]:

- He sets out only while his water's region counts a fish (+0xc > 0), and the counter falls only
  when a `fish 01` is removed; a larger fish steps down a level and still counts.
- Nothing reserves the catch. The fish is chosen at frame 462 of Angle, not when he sets out, so
  several fishermen can walk out for one last `fish 01`. The first to reach frame 462 takes it,
  and the others play the whole Angle animation for nothing.
- An empty catch sends him home with nothing (animal_trades.md 4.2, step 6); the "nothing
  carried" branch at 0x457444 can never be taken [V].
- A fisherman alone on his water always catches: nothing else removes fish [I; the creature
  deletion flag 0x20 has an unread writer, animal_trades.md 2.4].
- With no water holding fish in reach, his search fails and he does not go out; the house raises
  the "nothing to gather" notice (animal_trades.md 1.2).

## Where the memory may come from

- **A lake of several regions** [I]. Water cells join only through cells whose six triangles all
  carry water flag 2. A neck of water a cell wide, or one whose triangles include a land pattern
  (land patterns carry flag 4, and so do a few `sand trans` triangles; map_border_water.md), cuts
  the flood. A lake that looks whole can then be two stocks, and a tent moved across the neck
  catches again. How often maps have such necks is not measured [U].
- **The order fish vanish in** [I]. Catches take the fish of the topmost map row first, one level
  at a time, whatever the tent's place. A tent on the northern shore sees the fish beside it go
  first; one on the southern shore sees the far end empty first.
- **The "nothing to gather" notice** (0x17, raised when the fisherman's search fails;
  animal_trades.md 1.2) comes once the whole region is empty or no fished water is in reach.
- Only Cultures (2000) was read. The later games in the series were not checked.

## Our engine

The engine's catch and shore test follow the original (one stock per region). Its region rule
differs: a cell off buildable ground is water when either triangle of its point (`apem`, `bpem`)
is a water pattern (map_border_water.md, `build_region_map` in economy_ground.odin), not when all
six triangles round it are. So the engine may join water the original splits, or split it
differently. The row in docs/TO_MEASURE.md stays until the engine takes the original's rule.
