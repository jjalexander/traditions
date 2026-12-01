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

- **13 of the 27 shepherds' houses had no sheep in their working area** at minute 300. Their
  nearest sheep stood 43-259 steps away. Most of their trainees searched thousands of times; 11
  of the houses made no wool and the other two made 2 and 3.
- **Houses were stacked on the same flock.** f_005 seed 2 player 1 built three, all on the same
  few sheep; wool made 118, 6 and 3.
- Cause [V]: the site search had no sheep resource (`kit_chains_verify9.md` already noted this),
  and the exhausted-house teardown left out every house whose work comes from animals.

## How far a trip can go

- The shepherd searches 40 steps from his door, but a sheep picked for him stands still for only
  240 ticks, about 20 s [V: economy_hunting.odin; original 0x4130ce]. He shears only if it is
  still on its cell when he arrives.
- **A flock wanders**, so one reading of its distance says little. Minute by minute, the 4 sheep
  by f_010 player 1's hut at 144,40 stood 5-22 steps from its door (seed 2: 265 wool made, 32
  trips of 270 found the sheep gone; seed 1: 55 wool, 76 gone of 124).
- The huts that made no wool or a few had their nearest sheep 23 steps or more away; the dry ones
  43-259.
- So a house has to stand by its flock's range, not merely within 40 steps of it. An earlier
  draft binned the gone share by the minute-300 distance alone; that figure moves too much from
  minute to minute to set a threshold, and was dropped.

## The fix

- **Placement.** A shepherd's site needs a sheep, woolly or shorn, within 15 steps of its
  placement cell (`SCRIPT_SHEEP_RANGE` [A]). Sheep within 20 steps of a door of the player's
  shepherds' houses or sites do not count (`SCRIPT_SHEEP_REACH` [A]), so a second house goes to
  another flock. With no sheep on the map outside an enemy's keep, no site is searched for, and
  the kit reach test counts the shepherd's house out of reach (`No_Sheep`).
- **Teardown.** A shepherd's house with no sheep within his own search (40 steps from the door,
  `SCRIPT_GATHER_SEARCH`) for ground-memory seconds (180) gives its men back like an exhausted
  gatherer's hut. Shorn sheep count: they regrow. The whole search rather than the placement
  range, so a flock that wanders off for a while does not bring down a hut that shears.
- Both values are guesses with rows in docs/TO_MEASURE.md.
- Unit test: `a_shepherd_s_house_stands_by_sheep_and_comes_down_without_them`
  (computer_script_place_test.odin).

## verify17: the first version (8 steps, teardown at 20)

Shepherd lines at minute 300, all 36 player-games (`shep.js`-style count: houses ever seen,
standing, with no sheep in their area, wool made, trips that found the sheep gone):

| Run | Houses ever / standing | No sheep in area | Wool made | Gone, of trips |
|---|---|---|---|---|
| verify16 | 27 / 27 | 13 | 1642 | 618 of 2040 (30 %) |
| verify17 | 12 / 12 | 0 | 1740 | 221 of 1715 (13 %) |

- No sheepless hut, no stacking, more wool from fewer huts. No hut was torn down in a game
  (ever = standing for every player), so the teardown was only unit-tested.
- **A regression:** f_010 player 1 built no shepherd's house in seeds 1 and 2. His kit sat in
  `Retrying shepherd_house` from minute 57 and 62 to the end; in verify16 his huts there made 55
  and 265 wool. Seed 3 found a site at 134,32 at about minute 105. His flock of 4 wanders (5-22
  steps from the old hut), and at 8 steps it seldom stood near a free cell when the search ran.
  Hence 15 steps and the teardown at the shepherd's whole search (above).
- People (4591 to 4501) and men armed (664 to 632) fell, but verify17 also carries main's stop of
  weapon workshops at ten of each military good (2b04319), so those totals do not measure this
  change.

## verify18: 15 steps, teardown at the shepherd's 40-step search

| Run | Houses ever / standing | No sheep in area | Wool made | Gone, of trips |
|---|---|---|---|---|
| verify18 | 14 / 14 | 0 | 1667 | 608 of 2045 (30 %) |

- f_010 player 1 now has a hut in all three seeds (135,30: 44 / 47 / 68 wool). In seed 1 it went
  up at about minute 130. The search at minute 57 failed even at 15 steps; the kit then went on
  to the swordsman and tried the shepherd's house again only later.
- Still no sheepless hut, no stacking (f_005 seed 2 player 1: one hut), and no hut torn down in a
  game.
- **But trips lost rose from 13 to 30 %.** The nearest qualifying cell to the store won, now up to
  15 steps from the flock. f_010 player 0's huts made 66 / 67 / 67 wool against 107 / 64 / 130 in
  verify17, and f_005 seed 2 player 0's hut stood 21 steps off its flock (26 wool, 90 of 114
  trips lost).
- Hence the score: as a gatherer's, a shepherd's site adds 2 (`SCRIPT_GATHER_WEIGHT`) times its
  walk to the nearest sheep (docs/AI.md, Where sites go). Unit test
  `a_shepherd_s_site_goes_beside_the_flock`: without the score the site went 11 steps from the
  flock, with it beside it.
- People 4553 and men armed 645, against 4501 and 632 in verify17 (same main merge, so these are
  comparable between the two).

## verify19: the site scored by its walk to the nearest sheep

| Run | Houses ever / standing | No sheep in area | Wool made | Gone, of trips |
|---|---|---|---|---|
| verify16 | 27 / 27 | 13 | 1642 | 618 of 2040 (30 %) |
| verify17 | 12 / 12 | 0 | 1740 | 221 of 1715 (13 %) |
| verify18 | 14 / 14 | 0 | 1667 | 608 of 2045 (30 %) |
| verify19 | 12 / 12 | 0 | 1495 | 220 of 1513 (15 %) |

- Huts stand by their flocks again: nearest sheep 3-13 steps at minute 300, trips lost back to
  15 %. No sheepless hut, no stacking, no teardown in a game.
- **Wool per hut does not measure placement here.** f_005 seed 1 player 1's hut stands at 80,252
  and goes up at minute 69 in verify17, 18 and 19, yet made 109, 109 and 74. Most of verify19's
  lower total is that noise and f_010 player 1's missing huts (44 and 68 wool in verify18).
- **f_010 player 1 has no hut in seeds 1 and 3** [O]. The cause is the same in all three runs, and
  it is not the site score (a score changes which site wins, never whether one is found):
  - his only search, at minute 57, finds no cell within 15 steps of his wandering flock;
  - his kit then moves on (swordsman in seed 1, spearman in seed 3) and seldom comes back to the
    shepherd's house.
  - In verify18 a later pass found 135,30 in both seeds (minutes 132 and 120); in verify19 none
    came. Left open (docs/AI.md does not change for it).
- People 4535, men armed 615 (verify18: 4553, 645).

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
