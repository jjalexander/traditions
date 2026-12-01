# The Mayans' unpaid mill and the missing clay worker's tent

Our engine, not the original [O][V]. In the user's game on f_005 (127.0.0.1:8765, all computer
players) the user saw the Mayans (player 2) stuck because they built no clay worker's tent. The
game had ended at 168:19 with the Mayans the winners, so the state below is final.

## What the API showed (/player/2, /player/2/settlers, 168 minutes)

- Goods: stone 10, wood 89, pelt 57, grain 176, no clay [O].
- Houses: a woodworker's tent at 0/3 workers, a farm, the barracks, three towers and others; no
  clay worker's tent and no stone collector's tent [O].
- Sites: the mill (miller_house) at 24 of 30 steps, and the shoemaker's house at 0 of 30 [O].
- Both of the Mayans' builders (construction worker trainees) had the mill as their workplace; the
  shoemaker's site had none [O].
- Two woodworker masters stood idle beside the empty woodworker's tent [O].

## Why

- The mill's site was placed before it could be paid for. `ai_first_mill` let the first mill,
  bakery and well skip the affordability check in `ai_place`, after the user saw the mill wait once
  it was unlocked (docs/AI.md, "The first mill when it is unlocked") [V: computer_script_ai.odin
  before this fix].
- Its last materials were clay: config/ai/default.per's clay rule names clay for the mill [I: the
  API does not show a site's owed goods]. No house of theirs made clay.
- A builder keeps his site as his workplace until it is done. `ai_builders` sends only builders
  without a workplace to a site, so both builders waited at the mill and the shoemaker's site got
  none [V: `ai_builders`].
- `ai_place` refuses every new site once `max-sites` sites stand (default 2: `Site_Limit`, checked
  before affordability), so with the mill and the shoemaker's sites the clay worker's tent could
  not be placed. Had it been placed, it would have had no builder either [V: `ai_place`,
  `ai_may_place`].
- Unknown: why no clay worker's tent was placed earlier, while one site place was still free. The
  API does not show the script's refusals per house. Candidates [U]: no clay in reach of the search
  (`No_Site`; in an earlier game on f_005 the Mayans' clay worker's tent stood dead with no clay in
  reach, research/ai/mayan_idle_men.md), or a reserved spot past a wood that no woodcutter cleared
  (the woodworker's tent was empty).

## The fix

The user: "starting to build a building for which you don't have the resources for is stupid".
`ai_may_pay` replaces `ai_first_mill`. Only the first woodcutter's hut (its builders bring fallen
logs) and a store when he has none are placed unpaid. A huntsman's site whose pelt a salvage pays
also still goes up (`ai_pelt_salvage_site`). The mill, bakery and well wait like every other house.
`ai_tend_plans` checks `ai_may_pay` again before a reserved spot becomes a site. Test:
`script_the_first_mill_waits_for_its_materials` (not run: the user asked for no test runs). Not
checked in a game.
