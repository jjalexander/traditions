# Dwellings near enemy bases, far from the stores (Dec 2026)

Our engine, not the original. The user, watching a live all-computer game on Bone Valley
(`data_m/f_010.map`): "The bot is expanding too aggressively. It sort of looks forced. He builds
residences close to the enemy bases. Far away from food storehouses." [O: the user]

## The original

The original's computer player never chooses a new building. It rebuilds the houses it started
with, within 30 cells of each remembered spot, skipping a spot with a hostile soldier within 20
(research/ai/computer_player.md §4.3) [V]. Where dwellings go is our rule, not the original's.

## Why ours did it

Read from the code (computer_script_ai.odin); the game was not running, so nothing here was
observed or measured [I].

1. **Nothing kept a home off another tribe's base.** Every site search keeps off hostile houses
   and soldiers (`ai_near_hostile`). The view marks a player hostile only through
   `combat_hostile`, which is false for everyone during the peace treaty (combat.yaml
   `peace_minutes`, 30) and for a neutral tribe after it. Most dwellings go up in the first half
   hour, so the keep-off saw nobody.
2. **Homes went where the food workers work.** `build-dwelling` searches round
   `ai_dwelling_anchor`: the workplace of the highest-ranked worker who needs a home. Food houses
   rank highest (3). The hunters' and fishers' tents stand out by their game and fish, and since
   the no-limit rule they can stand far out (`ai_search_beyond`). With that anchor the search
   used no other centre, and the search past the rings ran round the tent as well. So a home went
   up beside a far tent, away from every store. There a wife walks the whole way for each unit of
   food she brings to the pantry.

## The rule now

- A dwelling keeps `SCRIPT_HOSTILE_KEEP` (25 cells) off every other tribe's houses, friend or foe.
  Other rows are unchanged; whether gatherers should too is open, since their keep-off with their
  roam is 40 cells and could cost food tents their sites.
- A first fix capped the search round the workplace at 20 steps' walk from a store (c14c64c).
  The user turned it down: "I did say one time that the bot should optimize walking distances.
  Try again." [O: the user].
- A dwelling's site is now the one with the least walking for its families (`ai_home_cost`). The
  trip counts per meal of a husband are read off the needs rules in docs/NEEDS.md [I]:
  - **He walks home and back twice.** He walks home to sleep below 2500, a visit adding +5000.
    He eats on a home visit when his food is below 7000 and the pantry holds a unit, +5000. Food
    loss is halved (the user's rule) and sleep loss is not, so sleep falls about twice as fast:
    about two visits per meal. Assumes strength and stamina alike.
  - **His wife makes one food run.** A carried food is 2 pantry units (4 with crockery, not
    counted), and a home meal eats 1. With her own meals about as frequent as his [A], one run
    covers his meal and hers. Children's meals and births are left out.
  - **The other families of a larger dwelling** count both their trips from the stores: whose
    husband moves in (`ai_home_candidate`) and where he works is not known when the site is
    chosen, and most work stands round the stores [I].
  - A site costs 2 × the walk from the workplace's door plus (3 × families − 2) × the walk from
    the nearest store's door.
  - The workplace counts only for a married man (`ai_dwelling_anchor`). A single man with no home
    was an anchor too, but a new home goes to a homeless couple's husband or a homeless woman
    (`ai_home_candidate`), so he would not live in it.
- **A workplace that runs dry.** Fish never come back (production/fishing_reach.md); our game
  breeds back across the map (docs/PRODUCTION.md, the user's rule), yet a huntsman's tent still
  goes dead and is salvaged; stone, clay, ore and gold do not grow back
  (`player_view_land_regrows`). Such a house stands for only part of the dwelling's life, and the
  family then works elsewhere [O: the user, asked whether to count that food tents run dry:
  "Yes, count that"]. One of the husband's two trips counts from the workplace and the other
  from the stores (`SCRIPT_HOME_DRY_WORK_TRIPS` [A]: the house lasts about half the dwelling's
  life; no tent lifetime has been measured). The workplace is marked by `ai_runs_dry` in
  `ai_dwelling_anchor`.
- What it gives, for a worker 32 steps out:
  - a one-family tent for a lasting workplace (a workshop) goes by it: 2 × 0 + 32 against
    2 × 32 + 0, and any spot between costs 32 plus its distance from him;
  - a one-family tent for one that runs dry goes by the store: 1 × 32 + 2 × 0 against
    1 × 0 + 2 × 32. With a share f of his trips counted from the workplace, the store wins
    whenever f < 3/4;
  - a house of two or more families goes by the store either way (two families, lasting
    workplace: 2 × 32 against 4 × 32).
- Left out of the walking: the wife takes food from the nearest house holding any, which may be
  the food tent itself (`nearest_supply_within`), so the tent side is if anything cheaper.
- The search past the rings still has no limit ("Where sites go" in docs/AI.md) and runs from the
  first store's door, nearest walk first.

The trip counts are listed in docs/TO_MEASURE.md. Not checked in a game yet.
