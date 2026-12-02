# The Mayans' unpaid mill and the missing clay worker's tent

Our engine, not the original [O][V]. In the user's games on Bone Valley (`data_m/f_010.map`,
127.0.0.1:8765, all computer players) the user saw the Mayans (player 2) stuck because they built
no clay worker's tent. (This note first said f_005. Bone Valley is the map: the user named it, and
the Mayans' store stood at 306,236 in both games, as in the f_010 autoplay.)

## First game (/player/2, /player/2/settlers, 168 minutes, game over)

- Goods: stone 10, wood 89, pelt 57, grain 176, no clay [O].
- Houses: a woodworker's tent at 0/3 workers, a farm, the barracks, three towers and others; no
  clay worker's tent and no stone collector's tent [O].
- Sites: the mill (miller_house) at 24 of 30 steps, and the shoemaker's house at 0 of 30 [O].
- Both of the Mayans' builders (construction worker trainees) had the mill as their workplace; the
  shoemaker's site had none [O].
- Two woodworker masters stood idle beside the empty woodworker's tent [O].

Why:
- The mill's site was placed before it could be paid for. `ai_first_mill` let the first mill,
  bakery and well skip the affordability check in `ai_place`, after the user saw the mill wait once
  it was unlocked (docs/AI.md, "The first mill when it is unlocked") [V: computer_script_ai.odin
  before 9e6a604].
- The mill costs 3 wood, 1 clay and 1 of good 6 (the build window's cost line in autoplay)
  [O]. No house of theirs made clay.
- A builder keeps his site as his workplace until it is done. `ai_builders` sends only builders
  without a workplace to a site, so both builders waited at the mill and the shoemaker's site got
  none [V: `ai_builders`].
- `ai_place` refuses every new site once `max-sites` sites stand (default 2: `Site_Limit`, checked
  before affordability). Here that kept out every new site; it was not why the clay worker's tent
  was missing (second game, below) [V: `ai_place`, `ai_may_place`].

Fix (9e6a604): the user: "starting to build a building for which you don't have the resources for
is stupid". `ai_may_pay` replaces `ai_first_mill`. Only the first woodcutter's hut (its builders
bring fallen logs) and a store when he has none are placed unpaid. A huntsman's site whose pelt a
salvage pays also still goes up (`ai_pelt_salvage_site`). The mill, bakery and well wait like every
other house. `ai_tend_plans` checks `ai_may_pay` again before a reserved spot becomes a site. Test:
`script_the_first_mill_waits_for_its_materials` (compiled, not run).

## Second game, with 9e6a604 (169 minutes, game over)

The user restarted on Bone Valley: still no clay worker's tent [O: the user]. /player/2 showed no
clay, no clay worker's tent, no mill and no site at all; the farm held grain 186 [O]. So nothing
held a site place: the clay worker's tent itself was refused.

## Autoplay trace (f_010, seed 1, 40 minutes, `--trace-sites`; the user allowed one run)

- The Mayans' clay worker's tent search fails from minute 1 to the end: the kit line reads
  `step=Retrying house=clayworker_tent` at minute 1; refusals at minute 40 include No_Site 28 and
  Retrying 140; no spot of it is ever reserved; 0 clay held all run [O].
- A temporary probe (taken out again) listed the map's clay placements from each player's store door
  at minute 1 [O]:

| Player | Clay within 30 cells | Within 31-80 | Nearest by walk |
|---|---|---|---|
| 0 Vikings | 53 | 18 | 9 steps |
| 1 Vikings | 36 | 22 | 17 steps |
| 2 Mayans | 0 | 2 | 104 steps, 9 cells from player 0's store |
| 3 Inuit | 0 | 0 | 163 steps |
| 4 | 3 | 16 | 38 steps |

- The Mayans' two nearer placements lie 41 and 50 cells from their store (by their towers at the
  base's west edge). Each gives 2 clay, and neither can be walked to, even with the trees counted as
  cut [O]. A gatherer's site wants 3 placements within 10 cells (`SCRIPT_LAND_ENOUGH`,
  `SCRIPT_LAND_RANGE`); its far fallback looks 30 cells round a site at most 20 out
  (`SCRIPT_LAND_RANGE_FAR`) [V: `ai_search_from`]. So no search can succeed.
- The Mayans start with no clay (their starting goods list no good 3) [O]. In their build window the
  shepherd's, berry collector's, herb and goldsmith's houses, the mill and the stock house each cost
  1 clay. The stone collector's tent, the miner's and the potter's houses are locked until a
  clay-worker master exists [O: the menu trace]. Without a clay worker's tent they cannot get past
  their tents and the farm.
- The game's outpost rule (strategic number `outposts`, off by default; it sends a man to the nearest
  safe cluster of a resource beyond every store's reach and places the gatherer and a store there)
  could reach clay this far. It keeps far sites 40 cells off every foreign house, so the clay by the
  Vikings' store is out while they stand [V: `ai_outpost_target`, `ai_outpost_anchor`]. Whether any
  cluster on Bone Valley passes that rule was not checked [U].

## The clay rocks in the Mayans' base

The user: "i saw some clay rocks inside the mayan base" [O]. Those are the two placements above (41
and 50 cells from the store, by the towers on the base's west side) [I: the probe found no other
clay within 80 cells]. The probe's "cannot be walked to" tested the rock's own cell, which the rock
blocks. A gatherer works a rock from a cell beside it, and the work area counts a blocked cell next
to a reached one (`work_area_build`) [V]. So the rocks can be worked. The search failed only on the
count: `ai_find_site` returns at once when fewer than `SCRIPT_LAND_ENOUGH` (3) placements lie
within its reach [V].

Fix: a last fallback in `ai_search_from` for stone or clay that no house of his but a store and no
site of his puts out (`ai_material_unmade`). It takes a site with one placement of the good in its
men's work area, in the rings out to `SCRIPT_FAR_REACH` (40), the good within `SCRIPT_LAND_RANGE_FAR`
capped by the row's reach. The 4 clay pay for the mill (1 clay); the bakery costs 2 stone, and they
start with 10. Not checked: a second probe run was refused (the user had allowed one trace), so
whether the tent goes up, and whether the clay reaches the mill before another clay row spends it,
is untested [U].
