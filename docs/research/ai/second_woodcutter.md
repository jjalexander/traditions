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

## The Native Americans' second woodcutter's tent (Bone Valley, P4)

The user saw two buildings in the Native Americans' base, with different pictures, both named
"Woodcutter's tent" [O: the user's game, 90 minutes]. The game API listed one `woodworker_tent`
for P4 (83,294, 0 of 3 workers) and an `indians_worker` (95,286, 1 of 1) with their woodcutter
master working in it [O]. The installed data has two Native woodcutter's tents,
`indians_woodworker` and `indians_worker`, both named "Woodcutter's tent" and both employing
woodcutters; nothing marks one as the main one (docs/tech_trees/README.md,
research/survey/tribe_tech_trees.md) [D]. (Our code had called `indians_worker` a "workhouse";
that was wrong.)

- `indians_worker` keeps its own logic: the woodcutter's tent variant is drawn as
  `indians_woodworker`, and `record_tribe_house_switches` only switches the building a variant is
  drawn as [V: tribe_houses.odin]. The user chose to leave both pictures as they are and to keep
  `indians_worker` out of the tree.
- So the AI saw no woodcutter's tent. house-count goes by name (`indians_worker`).
  `ai_gatherer_live` and `ai_first_wood_hut` went by the house's type or its menu row, which
  `indians_worker` lacks [V]. `(house-count woodworker_tent == 0) => (build woodworker_tent)` placed
  the variant: in autoplay f_010 seed 1 its site stood at minute 1 [O: trace], and the master
  stayed in `indians_worker`.

Fix: `ai_house_row` is the row a standing house counts as: its own type's, or, for a house of a type
no row offers, a land gatherer's row (not a farm or food house) whose trades include every trade
the house employs. house-count (`ai_count_name`), `ai_gatherer_live`, `ai_first_wood_hut` and
`ai_land_house` (the land memory, so `indians_worker` is watched and counts as spent once its
trees are gone) use it. fill-places refills its place, since it staffs by the house's own trades
[V]. Unit test `script_a_tribal_woodcutter_house_counts_as_the_tent` (compiled, not run).

Names: the user asked only for the names to be fixed. `indians_worker` is shown as the
"Woodcutter's lodge" (`TRIBE_VARIANT_NAMES`, applied to houses.cif houses in `build_job_book`);
the variant keeps "Woodcutter's tent". Both pictures stay.

Left as it is: P4 keeps one woodcutter's place (`indians_worker` has 1); `keep-staffed
woodworker_tent 2` names a house they no longer get [I]. A replacement built once its trees are
gone is a variant tent, drawn as `indians_woodworker`.
