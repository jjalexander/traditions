# The Vikings' second woodcutter's tent on Heirs of Vinland

Our engine, not the original [O]. In the user's game on f_005 (all five players computers, built
from 311125c), the Vikings (player 0) put up a second woodcutter's tent while the first was full
and still had trees in reach, and filled it with three trainees.

## What the API showed (minute 138, game-state API)

- Woodcutter's tent workplace 46 at 250,216: 3 of 3 men, all woodcutter masters [O].
- Woodcutter's tent workplace 153 at 235,206, 15 cells away: 3 of 3 men, all woodcutter trainees
  [O].
- Wood held 29 (100 by minute 165); no sites [O].
- Script kit: target Archer_1, step Making, house woodworker_tent, good wood, 12 picks, 11 stalls,
  unchanged at minute 165 [O]. With wood held, a pass that stops at the woodcutter's tent comes
  through the building-material path (a house of the kit's chain cannot be paid for in wood) [V:
  ai_kit_build, ai_pursue_house]; the note may also be left from passes before food-short stopped
  the rule [I].

## Which rule built it

The API keeps no site history, and no autoplay was run (the user's wish), so which rule placed the
second tent is [U]. Two rules can, and both then fill it with free men who have the trade on their
list, trainees:
- pursue-kit: wood as a building material of the kit's chain, every woodcutter's tent full, none
  being built and no wood held: another tent of the row, staffed to its places
  (`ai_pursue_house`, `material`) [V].
- build-workshop (`idle-without-place >= 3`, food not wanted): the affordable, staffable workshop
  row with the fewest copies, none of which still waits (`ai_copy_waits`); a full woodcutter's tent
  does not wait, and the wood held is not looked at [V]; fill-places then fills its places [V].

build-clearing (a tent by a reserved spot no woodcutter reaches) and `ai_replaced` (a dead
house's replacement) are unlikely: the only house placed just before it, the iron smelter at
242,216, lies 8 cells from the first tent's door, and the first tent still has trees in reach [O,
I].

## The rule now

The user chose: another house of a gatherer's row goes up only as a replacement. `ai_place`
refuses a site of a row that gathers from the land while a site of it stands or a house of it is
not `ai_land_dead`; build-workshop skips such a row and pursue-kit no longer asks for one
[V: ai_gatherer_live; unit test `script_no_second_gatherer_while_one_has_its_good`, not yet run].
Not yet measured in an autoplay or the live game [U].

build-clearing, which put a woodcutter's tent by a reserved spot no woodcutter reached, was first
kept exempt, then removed at the user's word: "woodcutters should be able to go outside their work
ranges to clear trees blocking a building site". The men of the player's staffed woodcutter's tent
nearest such a spot now walk out to it however far (`clearing_far_woodcutter`,
economy_clearing.odin) [V; unit test `the_nearest_woodcutters_tent_clears_a_far_spot`, not yet run].

## The Native Americans' workhouse (Bone Valley, P4)

The user saw two buildings in the Native Americans' base, with different pictures, both named
"Woodcutter's tent" [O: the user's game, 90 minutes]. The game API listed one `woodworker_tent`
for P4 (83,294, 0 of 3 workers) and an `indians_worker` (95,286, 1 of 1) with their woodcutter
master working in it [O]. In the installed data the Native workhouse, like their woodworker's hut,
employs woodcutters (research/survey/tribe_tech_trees.md) [D].

- The workhouse keeps its own logic: the woodcutter's tent variant is drawn as the woodworker's
  hut, and `record_tribe_house_switches` only switches the building a variant is drawn as
  [V: tribe_houses.odin].
- So the AI saw no woodcutter's tent. house-count goes by name (`indians_worker`).
  `ai_gatherer_live` and `ai_first_wood_hut` went by the house's type or its menu row, which the
  workhouse lacks [V]. `(house-count woodworker_tent == 0) => (build woodworker_tent)` placed the
  tent: in autoplay f_010 seed 1 its site stood at minute 1 [O: trace], and the master stayed in
  the workhouse.

Fix: `ai_house_row` is the row a standing house counts as: its own type's, or, for a house of a type
no row offers, a land gatherer's row (not a farm or food house) whose trades include every trade
the house employs. house-count (`ai_count_name`), `ai_gatherer_live`, `ai_first_wood_hut` and
`ai_land_house` (the land memory, so the workhouse is watched and counts as spent once its trees
are gone) use it. fill-places refills the workhouse's place, since it staffs by the house's own
trades [V]. Unit test `script_a_tribal_woodcutter_house_counts_as_the_tent` (compiled, not run).

Left as it is: P4 keeps one woodcutter's place (the workhouse has 1); `keep-staffed
woodworker_tent 2` names a house they no longer get [I]. Letting the workhouse join the tree as a
woodcutter's tent with its own picture would need a new variant type, which the AI's type checks
would not know.
