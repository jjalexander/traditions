# A huntsman's site that lost its pelt, and salvage for it (Dec 2026)

Our engine, not the original: every figure is **[O]** (observed in the user's game through the
game-state API, or in headless autoplay) unless tagged. The rules are in docs/AI.md ("A house is
torn down for a tent's pelt", "The pelt is kept for the waiting site").

## What the user saw

On Heirs of Vinland (`data_m/f_005.map`, `--truce-soldiers 30`) the Vikings (player 0, computer)
stopped building. The API at 288:00 showed:

- 0 pelts in any house;
- no huntsman's tent standing;
- one huntsman's site at 207,206, 24 of 32 steps, its 3 wood built in, waiting for its 1 pelt;
- the shoemaker's and coatcutter's houses empty.

A tent costs set_0 (3 wood, 1 pelt; `config/economy.yaml`). Only hunting brings pelts in, so the
site could never finish, and every other house that costs a pelt was frozen with it.

## Reproduction

The same build, headless, seed 1, 300 minutes, `--ai script --truce-soldiers 30 --trace-sites`
(trace folder `test-tmp/pelts`, not tracked) gave the same site at 207,206: placed at minute 151,
24/32 from minute 159 to the end.

- The Vikings held 54 pelts at minute 73 and 0 at minute 134. The shoemaker had made 57 pairs of
  shoes by minute 150. This spending came while a tent was hunting, as the rules allow.
- Their second tent (295,270) was finished about minute 131 and its game was out of view from
  about minute 141. It counted as hunting until it had been dead for 3 ground-memories (540 s,
  `SCRIPT_ROOM_DEAD`), so the pelt brake stayed off until about minute 150.
- Minutes 146-151: the shoemaker's carrier fetched pelts out of the dead tent (`src=151`,
  `good=4`). At minute 150 the last whole pelt was promised to him (held 1, fetchable 0).
- Minute 151: supply-pelts placed the site, counting that pelt as one his builders could fetch
  (`ai_material_held` counts promised goods). The carrier took it, and nothing could bring another.
- The existing salvage (a dead house torn down when a site owes a material it refunds,
  `teardown_replacement.md`) did not apply: no dead house that cost a pelt was left, and every
  other house that cost one was in use.

Players ending the three seeds with a huntsman's site that could never be paid: the Vikings in
seed 1. Seed 1's Mayans and seed 3's Native Americans (player 1) ended with spare pelts at -1 as
well. The Native Americans were hunting, and their debt was a woodcutter's site that hunting would pay.

## Fix: salvage a house for the pelt

The user chose to have a working house torn down for its pelt, and to keep the waiting site's
pelt from the workshops [O: the user].

1. **Salvage** (`ai_pelt_salvage`, in supply-pelts): while a huntsman's site owes pelts its
   spare pelts cannot pay, no pelt is carried by his people, and none lies by the last salvaged
   house (for up to 600 s), one house is torn down. Its refund (half its materials, rounded up)
   gives one pelt.
2. **Which house** (`ai_pelt_salvage_house`): one that costs a pelt, whose door is within 40
   cells of the site's door; the least useful first (a spare empty well, an empty dwelling, an
   empty workshop, any house of a type of which another stands). Never the only house of its type
   in use, nor a store, barracks, school, defended house, huntsman's house, kept workshop, or one
   holding pelts or a whole product.
3. **Unpaid tent site** (`ai_pelt_salvage_site`): with no huntsman's site and no pelt, the tent
   site may be placed without its pelt when such a house stands within 40 cells of the herd it
   is searched round.
4. **Keeping the pelt** (`ai_pelt_release`): while the site waits and the brake is on, the pelt
   workshops' men leave at once, without the ground-memory wait.

### Why near the site: refund piles are not carried in

The first version took any house. In seed 1 it tore down a fountain tent and then residence
tents east of the store; their pelts were laid (the economy's refunded count rose by one each) but
lay where they fell for 30 minutes. A trace of every pelt pile at minute 245 found about 35 lying
on the map, none claimed, none with a timer, none near an enemy. That count covers every
player; about 20 lay in player 1's area.

- A store carrier took the **nearest** good lying within his reach (`nearest_ground_good`), and
  only when no house's output was nearly full (changed since, see below). With woodcutters felling all day, a log nearly
  always lies nearer than a pelt [I: from the code; the pick per carrier is not traced].
- A builder whose good no house holds picks it up where it lies within `pickup_cells` (50) of
  his site. The fourth salvaged house's pelt, at 249,230, 48 cells from the tent site, was
  fetched that way within 6 minutes; the three at 55-60 cells never were.

So the salvaged house must stand within 40 cells of the site (50 less the refund's reach of 10).
A version that required the house within the store carriers' 30-step walk was tried in between.
Its first form measured the walk at the house's anchor, which the building blocks, so it never
fired. That gave a further lesson: a house's walk distance must be read at its door.

## Result

Heirs of Vinland, seeds 1-3, 300 minutes, the final code (`test-tmp/pelts8`) against the code
before (`test-tmp/pelts`):

| | Before | After |
|---|---|---|
| Huntsman's sites waiting for a pelt at minute 300 | 1 (seed 1 Vikings) | 0 |
| Houses salvaged | 0 | 3 (seed 1 Vikings 1, seed 3 player 0 2) |

- Seed 1, Vikings: the tent site at 237,278 waited from minute 190. A spare fountain tent at
  256,252 was torn down at minute 229, and the site was finished at minute 230. The tent
  hunted until its game ran out at about minute 275. No other house came down for it.
- Games diverge from the first minutes, so single players differ run to run.

## Store carriers take what a site lacks first

The user chose to have store carriers prefer ground goods a building site is waiting for [O:
the user]. A store carrier now takes, after the empty-store wood rule, the nearest good lying
within his reach that his player's sites need beyond what his houses hold for builders
(`site_short_goods`), before the houses' goods and the nearest other ground good
(docs/PRODUCTION.md, "What a site lacks first"). Unit test:
`a_store_carrier_brings_a_material_a_site_lacks_before_a_nearer_log`.

Same three games (`test-tmp/carry`):

| | Before (`pelts`) | Salvage (`pelts8`) | Salvage and carriers (`carry`) |
|---|---|---|---|
| Huntsman's sites waiting for a pelt at minute 300 | 1 | 0 | 1 |
| Houses salvaged | 0 | 3 | 2 |
| Player-games ending with no spare pelt (spare ≤ 0) | 9 of 15 | 9 | 5 |
| Player-games hunting at minute 300 | 7 | 4 | 5 |

- The one waiting site (seed 2, player 1, Native Americans, 104,272) waited from minute 267: no
  house he may take stood within 40 cells of it, so salvage could not act.
- A further try also let salvage take a house within the store carriers' reach (door within 30
  walk steps of the store; `test-tmp/carry2`). It did not help that player, and in seed 1 it
  tore down two houses a minute apart. Reverted.

## Left as intended

- Players can still end with no pelt, no tent site and nothing hunting (seed 2 players 0 and 4 in
  `carry`), and a tent site with no house it may take within 40 cells still waits (seed 2
  player 1 above). The user's decision: a faction that cannot get the goods it needs is finished;
  no further rule is wanted [O: the user]. Not traced further.
- `SCRIPT_SALVAGE_WAIT` (60 s), `SCRIPT_SALVAGE_REACH` (12), `SCRIPT_SALVAGE_NEAR` (40) and
  `SCRIPT_SALVAGE_PATIENCE` (600 s) are guessed (docs/TO_MEASURE.md).
- Unit test: `script_a_tent_site_without_a_pelt_salvages_a_house` (computer_script_test.odin).
  The pile check (`player_view_good_piles`) needs a world, so it is covered only by autoplay.
