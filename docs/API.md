# Game-state API

`--api PORT` makes the game answer HTTP requests on `127.0.0.1:PORT` (this machine only) with JSON
about the running mission. It works in the game window and in autoplay:

```
traditions --game "D:/GOG Games/Cultures" --api 8765
traditions --game "D:/GOG Games/Cultures" --autoplay data_m/f_010.map --minutes 240 --ai script --api 8765
curl http://127.0.0.1:8765/state
```

It only reads. Requests are answered on the main thread between simulation steps: once a frame in
the game window (also in the menus and while paused), once a game second in autoplay. An autoplay
run gives the same CSV hash with and without a client polling it. Only `GET` is accepted; a request
must arrive whole within 2 seconds. The code is `src/cultures/game_api.odin`.

## Endpoints

| Path | Answer |
|---|---|
| `/` | the list of endpoints |
| `/state` | the mission overall and one line per player |
| `/player/N` | player N's goods, houses and building sites, and the script AI's counters |
| `/player/N/settlers` | player N's settlers one by one |

Without a mission running (the menus, a map loading) every endpoint but `/` answers 503
`{"error":"no game running"}`. A player number outside 0..5 is 400, an unknown path 404, another
method 405.

### `/state`

- `seconds`, `clock` (m:ss): game time since the mission started; `running`: the clock is running;
  `paused`: no game time passes (the win pauses the game window; Space or Pause toggles it).
- `truce` (null without combat): `active` (combat_peace), `rule` (`minutes` or `soldiers`),
  `peace_minutes`, `peace_soldiers`, `most_soldiers` (the most living soldiers any player has, for the
  soldier rule), `leader` (who has them, -1 none), `over`, `ended_at` (seconds).
- `over`, `winners`, `won_at`: the game is decided (victory.odin, the user's rule): a player was
  eliminated and every player left is a friend of every other, both ways (attitude 70 or more);
  `winners` are those players, `won_at` the game seconds. The game window pauses then and runs on
  after Space; the win stays decided. Autoplay runs on.
- `players`: every player with a living settler or a standing house:
  - `player`, `tribe`, `computer` (the computer player playing him: `script`; empty for none or
    the human), `eliminated`;
  - `alive`, `men`, `women`, `children`, `soldiers`, `soldiers_top_rank` (rank III), `soldiers_by_job`
    (job number: count; 79-81 archers, 82-84 swordsmen, 85-87 spearmen, other numbers the tribes'
    own warriors);
  - `idle` (men who could take a workplace and have none), `food` (food in his stores), `houses`,
    `sites`;
  - `attitude` (his attitude toward each player 0..5; 30 or less is an enemy) and `hostile_to`.

### `/player/N`

- `goods`: his goods over all houses, by name (the script AI's good names: `wood`, `stone`, `food`,
  `spear`, `leather-armour`, ...), zero ones left out.
- `houses`: `workplace`, `name`, `kind` (Dwelling, Workshop, Storage, School, Barracks, Other), `x`,
  `y`, `workers`, `places`, `stock` (non-zero goods by name).
- `sites`: `workplace`, `name`, `x`, `y`, `steps`, `build_time`.
- `script` (only when the script AI plays him): `births`, `recruits`, `drafted`, `kitted`,
  `promoted`, `stationed`, `armies`, `wars`, `attacks`, `retreats`, `stormed`, `disbanded` (armies
  that broke up getting ready), `called_off` (and for want of food), `food_short` (armies not formed
  for want of food), `war_active`, `war_preparing` (the army is getting ready: sleep, then eat),
  `war_target`, `army` (soldiers in the army now), and `kit`: the warrior he decided to train
  next (`target`, e.g. `Spearman_1`, empty before the first decision), the latest step toward its
  kit (`step`: `Staff`, `Build`, `Unstaffed`, `Material`, `Retrying`, `Blocked` or `None`), the
  `house` and `good` it concerned, `picks` (decisions made) and `stalls` (warriors set aside after
  their kit stalled). See docs/AI.md, The next warrior.

### `/player/N/settlers`

One object per living settler: `settler` (index), `job`, `job_name`, `class` (Man, Soldier, Woman,
...), `adult`, `female`, `x`, `y`, `inside`, `in_house` (the house he is in, -1 none), `workplace`
(-1 none), `errand` (None, Eat, Sleep, Barracks, ...), `food` and `sleep` (bars in percent), `life`,
`fighting`.
