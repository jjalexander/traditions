# The Mayans' idle men on Heirs of Vinland

Our engine, not the original [O]. In the user's game on f_005 (minute 391, game-state API) and in
autoplay f_005 seeds 1-3 (verify46, minute 299), the Mayans (player 3) keep most of their men idle
while houses show free places.

## What the API showed (user's game, minute 391)

- 192 people, 143 men, 13 soldiers; 89 adult men without a workplace, 81 of them civilians [O].
- Free places: clayworker's tent 0/3, gold miner 0/3, fisher's tent 0/3, berry collector 0/1,
  temple 0/1, stonemason 1/3, woodcutter 2/3, four wells 0/1, tower 2/3, barracks 1/5 [O].
- Goods: food 361, flour 341, grain 87, stone 111, wood 122, clay 166, pelt 47, spear 11, bow 11;
  no tunic, no leather armour [O].
- Script counters: recruits 0, drafted 0, kitted 0 all game; kit Archer_1, step Retrying at the
  shepherd's house, 9 picks, 8 stalls [O]. Autoplay seed 1 ends in the same kit state, and all
  three seeds recruit nobody.

## Why the places stay empty

- A man may change to a trade the civilian job opens, or one opened by a certificate he holds
  himself (`settler_may_learn`) [V: job_rules.odin]. The gold miner (opened by the stonemason
  master), the stonemason (by the clay-worker master), the berry collector and the priest are
  closed to a civilian. The AI's menu trace lists those rows as unstaffed: no free man has the
  trade [O: menu line, `ai_can_staff`]. Only a school teaches them, and by the user's rule the
  computer players build none and send nobody to one.
- The clay-worker's and fisher's tents are dead (no clay, no fish in reach) and take nobody
  [O: ground line].
- A well needs no worker: the baker or his carrier draws the water (docs/AI.md, bread chain).
- Stone, clay and wood are kept at one worker while the stock is high (`keep-staffed ... 1` in
  config/ai/default.per, goods under 10).
- `fill-places` held back every man who could work a food row while food was wanted
  (`ai_food_wanted`, the food houses feeding fewer than the people plus the margin), and every
  civilian may learn hunting, so it sent no civilian anywhere [V: ai_fill_places before this fix].
  Food was wanted most of the game. The rule also ran only while a house was still locked
  (`unlock-lines > 0`) [V: config/ai/default.per].

## The fix

`fill-places` runs whenever no empty food house waits, and while food is wanted it keeps only as
many food-capable men free as his food houses and food sites can still take (`ai_food_takes`),
at least `food-reserve` (2) [V: ai_fill_places, ai_food_takes; unit test
`script_fill_places_sends_a_hunting_man_where_no_food_place_waits`, not yet run]. The
certificate-only places still stay empty (the user chose to fill free places, not to allow
schools). Not yet measured in an autoplay or the live game [U].

## Why nobody becomes a soldier

- Every rank-I kit takes armour: Spearman_1 a spear and leather armour, Archer_1 a bow and a tunic,
  Swordsman_1 a sword and iron armour [V: BARRACKS_ROWS, the original's table 0x4ab0c8]. The
  Mayans hold spears and bows but no armour, so arm-recruits has nothing to give.
- pursue-kit runs only while not food-short (config/ai/default.per). Food-short holds while food
  is under 3 a head (576 for 192 people) and food workers feed fewer than everyone at 10 each
  (`ai_food_short`) [V]. With the rule off, the kit stays where it stopped, and the gap is added
  to its stall clock (`SCRIPT_KIT_PAUSE`), so Archer_1 is never set aside [V, I: food-short being
  on most of the time is inferred from the counts, not sampled].
- Archer_1's tunic needs the webmill, whose master (shepherd master, 20) comes from a shepherd's
  house the AI finds no site for (Retrying) [O: kit trace].
