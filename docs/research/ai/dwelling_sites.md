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
- Round the workplace, only a spot whose door lies within `SCRIPT_HOME_STORE_REACH` (20) steps'
  walk of the store whose door is nearest the workplace. Failing that, the stores' doors are the
  centres, and the search past the rings runs from the first store's door. That search has no
  limit, as before ("Where sites go" in docs/AI.md), so growth does not stop when the ground round
  the store is full.
- "Live near their work" (the user's rule, docs/AI.md) still holds within that reach.

Both values are policy, listed in docs/TO_MEASURE.md. Not checked in a game yet.
