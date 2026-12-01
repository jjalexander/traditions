# Shepherds' houses without sheep, and other houses that stand idle (verify16, Dec 2026)

Our engine, not the original: every figure is **[O]** (observed in autoplay) unless tagged. The
user saw useless shepherd's huts. This note covers where the computer players put them, how far a
shepherd's trip can go before the sheep is gone, the fix, and a sweep of verify16 for other houses
that stood with nothing to do. The rules are in docs/AI.md ("Where sites go", "Exhausted houses
are torn down"). The method and run list are in `verification_autoplay.md`. Earlier sheep findings
are in `kit_chains_verify9.md` ("Sheep and wool").

## Shepherds' houses in verify16

Read from the `AUTOPLAY minute M shepherds P:` lines at minute 300 (area, woolly and nude sheep in
the house's working area, nearest sheep, searches, gone, made).

- **13 of the 27 shepherds' houses had no sheep in their men's reach.** Their nearest sheep stood
  43-259 steps away. Their trainees searched thousands of times between them and sheared nothing.
- **Houses were stacked on the same flock.** f_005 seed 2 player 1 built three, all on the same
  few sheep; wool made 118, 6 and 3.
- Cause [V]: the site search had no sheep resource (`kit_chains_verify9.md` already noted this),
  and the exhausted-house teardown left out every house whose work comes from animals.

## How far a trip can go

- The shepherd searches 40 steps from his door, but a sheep picked for him stands still for only
  240 ticks, about 20 s [V: economy_hunting.odin; original 0x4130ce]. He shears only if it is
  still on its cell when he arrives.
- Gone share (trips that found the sheep gone, of searches), by the house's nearest sheep, in
  verify15 and verify16:

| Nearest sheep | Gone share |
|---|---|
| 6 steps or less | 1-7 % |
| 7-13 steps | 12-61 % |
| 29 steps or more | 95-97 % |

- So a house has to stand by its sheep, not merely within 40 steps of them.

## The fix

- **Placement.** A shepherd's site needs a sheep, woolly or shorn, within 8 steps of its placement
  cell (`SCRIPT_SHEEP_RANGE` [A]). Sheep within 20 steps of a door of the player's shepherds'
  houses or sites do not count (`SCRIPT_SHEEP_REACH` [A]), so a second house goes to another
  flock. With no sheep on the map outside an enemy's keep, no site is searched for, and the kit
  reach test counts the shepherd's house out of reach (`No_Sheep`).
- **Teardown.** A shepherd's house with no sheep within 20 steps of its door for ground-memory
  seconds (180) gives its men back like an exhausted gatherer's hut. Shorn sheep count: they
  regrow.
- Both values are guesses with rows in docs/TO_MEASURE.md. 8 steps is past the 6 where trips stop
  being lost, so a flock that drifts a little still counts.
- Unit test: `a_shepherd_s_house_stands_by_sheep_and_comes_down_without_them`
  (computer_script_place_test.odin).

## Every other house that depends on its place

Checked in the code [V: computer_script_ai.odin `ai_find_site`, `ai_place`, `ai_food_room`]:

| House | Site needs | Torn down when its work is gone |
|---|---|---|
| Gatherer's huts (wood, stone, clay, ore, ...) | its land good within reach | yes, `demolish-exhausted` |
| Farm | free sowable cells | no (fields are made, not found) |
| Fruit farm | ripe bushes no other fruit farm reaches | yes: it gathers food from the land |
| Hunter's tent | game | no: `release-dead-ground` takes its men |
| Fisher's hut | fish | no: `release-dead-ground` |
| Shepherd's house | sheep (new) | yes (new) |

## Houses that stood idle at minute 300 in verify16

From the `AUTOPLAY minute 300 ground P:` lines (a house's good not seen for so many seconds,
`DEAD` past ground memory):

- **Hunters' tents:** 5 of 13 dead, the longest for 14954 s. They are left standing by design;
  their men are released.
- **Gatherers' huts dead and still staffed with one man:**
  - miner_house at 85,246 (f_005 seed 2, player 1): 1124 s
  - woodworker_tent at 58,60 (f_005 seed 3, player 3): 2219 s
  - stonecollector_tent at 150,44 (f_010 seed 1, player 1): 2654 s
  - stonecollector_tent at 102,256 (f_010 seed 3, player 4)
- `demolish-exhausted` should have torn these down. [I] They are probably held by its wait for
  the house's goods to be carried off (`ai_holds_goods`). Not checked; left as a follow-up.
