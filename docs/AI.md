# Computer players

## Goal

The computer opponents play the game the human plays. They feed, train and equip their people under
the same rules and with the same tools: the orders a human gives through the windows, and what his
windows show about his own tribe. We measure progress by giving the computer every faction on a map
and recording how the tribes do.

Research into the original's computer player (its schedule, staffing, construction and soldier
logic, and every place it cheats) is in [research/ai/computer_player.md](research/ai/computer_player.md).

## The no-cheat rule

- A computer player acts **only** by `Player_Command` values given through `player_command_apply`.
  This is the same function and the same checks the human's windows use. It never writes settlers,
  stocks, needs, combat or anything else directly.
- A computer player reads **only** its `Player_View`. This holds copies of what the player's own
  windows show, plus the other players' figures and houses as the map draws them. It never holds
  `^Job_Session`, `^Economy` or the combat state. The one exception is `place_world`, which borrows
  the economy, session and house set for the placement test. Only `player_view_check_place` reads
  it, so a brain gets the preview's verdict and nothing else. The source test forbids
  `place_world`, `Player_Place_World` and `construction_` in a brain.
- Every faction's economy, needs, growth and combat run under the same simulation. The engine has
  no per-player bonus, and the original's top-ups (free stock, soldiers, certificates, spawns) are
  not built.
- The brain cannot break this rule. A brain is a `Computer_Think` proc, `proc(memory, ^Player_View)
  -> []Player_Command`. It is given its own memory and the view, and nothing else. The harness gives
  the returned orders through `viewer_player_command` → `player_command_apply`. A unit test
  (`brain0_source_reads_only_the_view`) fails if `computer_brain.odin` or `computer_brain1.odin`
  names the session, the economy, the viewer, the combat state, the command world, the placement
  borrow or the procs that change them. It scans `computer_brain2.odin` too.
- Two view procs read `place_world`, and a brain gets only their answers:
  - `player_view_check_place`: the build preview's verdict.
  - `player_view_resource_near`: what the map draws round a cell. That is a shore facing water that
    still holds fish (the fisherman's shore test), or game on land (the huntsman's search). Neither
    draws a random number, so asking changes nothing.
- `Player_View.menu` describes each build window row as the window and the building help show
  it: kind, trades and places, the goods it takes and makes, a dwelling's families, and the
  materials per site slot.

### Fair start (no player is special in an all-computer game)

The simulation was searched for every place that treats one player differently. The search covered
`LOCAL_PLAYER`, `player == 0` and similar tests, and `local_player` parameters, in combat, needs,
economy, the job session and the notices. Findings:

- **Combat's starting attitudes** were the only sim asymmetry. `begin_combat_state` gave the local
  player 30 toward everyone, and everyone 30 toward him, instead of the computer-to-computer 50.
  - The viewer now passes `viewer_local_player(viewer)`, which is `NO_LOCAL_PLAYER` (-1) when
    `Viewer.no_local_player` is set. The autoplay harness sets it.
  - With no local player, every pair starts at `attitude_default`.
  - On Bone Valley this changes nothing: the script's 20 `SetDiplomacy` lines replace every
    starting attitude. The no-op run is byte-identical to phase 1's.
- **Notices** (education, needs, starvation, elimination, idle workplace, house destroyed, hungry
  soldier) went to player 0. They now go to `viewer_local_player`, so an all-computer game shows
  none. They never changed the simulation.
- **The windows and mouse orders** give their orders as `viewer_local_player(viewer)`: player 0
  for a start without the lobby, the lobby's Human slot otherwise, and `NO_LOCAL_PLAYER` in a
  spectator game, where the command layer refuses every one of them. Every order goes through the
  same command layer.
- **House windows in a spectator game** (`viewer_sees_all`) show every house's goods:
  - any player's storage opens as an own storage, with its stock list (its - / + orders are
    refused);
  - a dwelling, school or barracks lists each good it holds (this view is ours [A]);
  - workshops show their goods rows as in any game.
- **The smoke cases** pick player 0's houses and soldiers to test. They are not part of a game.
- **Seeding** is the same for every player:
  - needs start values are seeded by each settler's script source (`needs_seed_settlers`);
  - characteristics are rolled per settler;
  - stocks come from `AddHouseStock` alone.
- **Certificates at load:** a settler gets one only when the script places him as a master
  (`begin_job_session`). No path gives a computer-owned settler extra certificates, education, bonus
  points or goods. The original's free-certificate cheat (C2) is not built.
- **Script asymmetries are kept, not removed.** They are what the mission states (details in
  [research/ai/bone_valley_start.md](research/ai/bone_valley_start.md)):
  - player 0 has no `Tribe` line and gets the default tribe 0, the same as player 1's explicit
    tribe 0;
  - `SetDiplomacy 2 0 30`: the Mayans start hostile to player 0;
  - the number of `AddHouseStock` lines per player (6, 6, 17, 11, 17);
  - `AI_UnitLimit`, the original computer player's birth cap. The engine does not read it: it is
    not in the Player_View, and brain v1 uses the original's default of 80 instead.

Test: `fair_start_gives_no_player_the_local_attitudes`.

## The player command layer (`src/cultures/player_commands.odin`)

`player_command_apply(world: ^Player_World, player, command) -> (ok, Command_Refusal)` first checks
the order the way the window that issues it does, then carries it out. A refused order changes
nothing. `Player_World` borrows the session, the economy, the combat state, config and bodies, and a
walk hook. It holds no viewer state, so the tests drive it with a bare session.
`viewer_player_command` (`viewer_player.odin`) builds the world from the running mission and adds the
viewer's side effects: it halts a walk order when an attack replaces it.

**Walk orders are per creature.** `Command_Go_To` drives `viewer_order_move_draw`, which keeps one
`Mission_Move` per creature draw in `Viewer.moves`. A new order replaces only that creature's own
walk. So several settlers, of one player or of several, walk at once. The orders keep no window
state, so the hidden-window harness can give them. No autoplay run has given a Go to yet: brain v0
does not use it, and the per-creature walk is tested at the viewer level only.
- Entries stay after a walk ends (`arrived`) and are reused by that creature's next order.
- A map load clears them.
- A walking draw is drawn between its last two steps through the draw's own `prev_x`/`interpolate`,
  as economy walkers are. The single `Walk_Render` slot is gone.
- The UI behaves as before: right-click or ring Go to, a second order replacing the first, an attack
  halting the walk, and a load dropping it.
- Test: `walk_orders_belong_to_each_creature`.

The other single-slot UI state (selection, the open windows, the picking mode) is not behind any
command. Every command names its settler and house explicitly, so computer players never touch it.

The human UI goes through this layer for every order:

- choosing a trade row;
- the course list;
- Assign / Detach workplace;
- the merchant's posts;
- the bonus keys and buttons;
- Go to, both the right-click walk and the ring;
- attacks on settlers and houses;
- the storage window's buttons;
- the school window's course rows;
- the ring's Sleep!, Eat! (then a click on the ground), Assign a home (then a click on a dwelling),
  Detach a home, Look for spouse and Get a boy / girl (phase 3);
- the house window's barracks section rows (phase 3).

The job session's order procs take the ordering player (default `LOCAL_PLAYER`) instead of assuming
player 0.

| Command | Human path | Checks (refusal) |
|---|---|---|
| `Command_Change_Trade{settler, job}` | B key / ring 103, then a row of Change Trade | own living settler (`Not_Yours`, `Dead`, `No_Settler`); trade takes trades (`Takes_No_Trade`: women, children, soldiers); job is on his list (`Not_Offered`); the current trade is a no-op |
| `Command_Assign_Workplace{settler, workplace}` | E key / ring 101, then a click on a house | man who takes a workplace (`Takes_No_Workplace`); own standing house (`No_House`, `Not_Yours`); a school answers `Is_A_School` (the UI opens the course list) or `Full`; `Wrong_Trade`, `Full` from the session |
| `Command_Detach_Workplace{settler}` | ring 105 | as above; has one (`No_Workplace`) |
| `Command_Enroll{settler, school, trainee}` | course list after picking a school; school window course row | man who takes a workplace, or already a pupil of that school (the school window's path); own school (`Not_A_School`); seat (`Full`); tribe has the master (`Cannot_Study`) |
| `Command_Spend_Bonus{settler, characteristic}` | keys 1-4 / window + buttons | own living settler; a point left (`No_Bonus_Point`) |
| `Command_Go_To{settler, x, y}` | ring 110 / right-click on the ground | own living settler, not a child (`Child`); walk possible (`Cannot_Walk`) |
| `Command_Assign_Post{settler, slot, workplace}` | ring 158/159, then a click on a store | merchant (`Not_A_Merchant`); slot 0/1 (`Bad_Slot`); slot empty (`Post_Set`: the ring then offers Clear); own store (`Not_Yours`, `Not_A_Store`, `Already_A_Post`) |
| `Command_Clear_Post{settler, slot}` | ring 160/161 | merchant; slot set (`No_Post`) |
| `Command_Attack{settler, target}` | right-click on a creature with a soldier selected | combat running (`No_Combat`); `combat_right_click` with the ordering player must answer Attack (`Attack_Refused`) |
| `Command_Attack_House{settler, workplace}` | right-click on a house with a soldier selected | `combat_right_click_house` must answer Attack |
| `Command_Declare_War{target}` | none for the human yet; the original's computer player before an attack (0x45f640) | combat present and he is player 0..5 (`No_Combat`); another player 0..5 (`Attack_Refused`); not during the peace treaty (`Peace_Treaty`, also for the two attack orders); not already hostile to him (`No_Change`). Sets only his own attitude toward the target to the enemy line (30) |
| `Command_Store_Policy{workplace, good, command, step}` | storage window buttons (limit, required, minimum; Shift = 10) | own standing store (`Not_A_Store`; a foreign store's window has no buttons); step 1 or 10 (`Bad_Step`); `No_Change` at a limit |
| `Command_Eat{settler, x, y}` | ring 108 (Eat!), then a click on the ground (picking hint 412) | own living settler of a directly controlled type, WalkOn 256: soldiers and scouts (`Not_Controlled`); a walker (`No_Economy`); the cell on the map and passable (`Cannot_Walk`) |
| `Command_Sleep{settler}` | ring 115 (Sleep!) | controlled type (`Not_Controlled`); not asleep already (`Asleep`) |
| `Command_Assign_Home{settler, home}` | ring 100, then a click on a dwelling (hint 397) | own adult (`Child`); own standing house (`Not_Yours`, `No_House`); a dwelling, State bit 1 (`Not_A_Dwelling`); room by 0x418820 (`No_Room`) |
| `Command_Detach_Home{settler}` | ring 104 (shown only while he has a home) | own adult; a home (`No_Home`) |
| `Command_Search_Spouse{settler}` | ring 112 | own adult (`Child`), single (`Married`), not a soldier (`Is_Soldier`); someone eligible within the radius (`Nobody_Found`: task 26 fails at once) |
| `Command_Give_Birth{settler, boy}` | ring 107 (boy) / 109 (girl) | fertile by 0x412adf: alive adult woman, married, with a home, no child (`Not_Fertile`) |
| `Command_Barracks{settler, workplace, option}` | barracks section of the house window (rows for the chosen recruit) | own settler and barracks (`Not_A_Barracks`); he stays inside it (`Not_Inside`); option 0..11 (`Bad_Option`); the window offers the row (`Not_Offered`); the row's new job exists in the book (`Bad_Option`); the goods are in the barracks' stock (`Missing_Goods`) |

### Construction commands (docs/PRODUCTION.md, Construction)

| Command | Human path | Checks (refusal) |
|---|---|---|
| `Command_Place_Site{house, x, y}` | C, then a row of the build window, then a left click where the preview is green | economy running (`No_Economy`); a valid house type (`No_House`); in his build menu (`Not_In_Menu`); then `construction_check_place`, in order: anchor on the map (`Off_Map`); on the terrain-point lattice (`Bad_Anchor`); the type has a footprint (`No_Footprint`); a well's water (`No_Water`); ExtendedArea on buildable free ground (`Ground_Blocked`); BaseArea free (`Area_Blocked`) and level within BuildGroundDeltaHeight (`Too_Steep`); an own creature within 40 cells (`Too_Far`). There is no fog rule because the engine has no fog. |
| `Command_Demolish{workplace}` | house window, Burn (sprite 144) | own standing house or site (`Not_Yours`, `No_House`). It refunds as piles; the house falls the way combat's destruction does. |
| `Command_Repair{settler, workplace}` | E / ring Assign workplace, then a click on a damaged own house, with a builder selected | own living builder, job 55 or 11 (`Not_A_Builder`); own standing finished house (`Under_Construction` for a site); below full condition (`Not_Damaged`). |

`Command_Assign_Workplace` on a site is accepted for a builder, and answers `Full` when the site
already holds 12 builders. Any other man is refused (`Under_Construction`), and so is every other
order that names a site as a house, except Demolish.

`player_view_check_place(view, house, x, y)` runs the same check against the view's world borrow
(`place_world`). It is the answer the human's preview shows, so a brain can test anchors without
giving orders.

`Command_Assign_Workplace` on a barracks **recruits** (0x419c75 cases 2 and 3): a soldier, or a man
who takes a workplace and is not a carrier, leaves his workplace and walks in to stay
(Stay_in_barracks, task 51). Soldiers get Assign workplace on their ring. On a finished defended
house that is no barracks (a tower, a headquarters) it **stations** an archer-class soldier in a
free worker place (`command_stations`; docs/COMBAT.md "Towers and stationed archers"); any other
house, or a melee soldier on a tower, is refused (`Takes_No_Workplace`, `Full`). The barracks options are the table at
0x4ab0c8: 0..8 arm and promote (archer, swordsman, spearman I..III; rank I takes weapon and armour
from any non-soldier, ranks II and III take 2 gold from the rank below), 9 beer (sets the beer bit
and 200 units, offered while he has fewer than 100), 10 Release (returns the rank-I weapon and armour,
makes him a civilian), 11 Leave barracks. The mechanics are in docs/NEEDS.md "Families and orders"
and docs/COMBAT.md "Barracks kit-out".

Selecting, closing windows, jumping the camera and following a settler are UI state, not orders.

## The player view (`src/cultures/player_view.odin`)

`player_view_build(view, player, session, economy, houses, combat, rules)` fills a `Player_View`
with copies:

- **His living settlers.** For each: trade, class, job level and master flag, cell, and whether he
  is inside a house. Workplace and place, home and partner. Study course and progress, education
  bar, bonus points and characteristics. The four needs bars in percent as the settler window draws
  them (`need_percent`, shared with `settler_need_percent`), plus raw food and sleep. Gear (tools,
  shoes, beer), life, and the merchant's posts.
- **What his windows offer him:**
  - whether the ring has Change Trade (`takes_trade`) and Assign workplace (`takes_workplace`);
  - the rows of his Change Trade list (`trades`), with the mastered rows apart (`trades_mastered`);
  - the courses a school's list would offer him (`courses`): trainee jobs whose master his tribe has
    and he lacks;
  - the family and rest rows of his ring (phase 3): Sleep! and Eat! (`controlled`, a WalkOn 256
    type), Assign a home (`takes_home`), Look for spouse (`seeks_spouse`), Get a boy / girl
    (`fertile`).
- **What the map and his window show of what he does and who he is with** (phase 3): the house he
  is in (`in_house`), his errand (eating, asleep, in the barracks, looking for a spouse, at home for
  a birth; `errand`), adult and female, the mother/child links, a woman's birth order, and the beer
  units he carries.

  These are the lists the human sees. The trade tree is made once per build
  (`trade_options_in_order`).
- **His standing houses.** Kind (dwelling, workshop, storage, school or barracks, from the type's
  state bits as the house window picks its panel; a `school_house` by its name, as the orders know
  it). Workers and carriers. The trades that work there (`jobs`, its `Inhabitant` lines), its worker
  places (`places`) and whether it takes a carrier, as the house window and building help show
  them. The stock the window shows (limits and policy included), and a dwelling's comfort, its
  families, how many it holds and its residents (the house window's family banners and people).
- **Construction** (what the build window and house window show):
  - `build_menu`: the house types his build window offers, in its order.
  - `sites`: his building sites. Each gives the type, anchor, goods delivered and used per
    material slot, steps done of BuildTime, the builders, and the condition. Sites are left out of
    `houses`.
  - Each house's `condition` and `max_condition`, as the house window's damage line shows them.
- **His previous turn's orders and their results** (`last_orders`, `last_results`), which the
  windows' notices tell the human.
- **His goods totals** over all his houses, his tribe's mastered trades, the game time, and whether
  he is eliminated.
- **The other players' settlers and houses**: cell, owner, class, and whether they are hostile to
  him. People inside houses are left out because the map does not draw them. The engine has no fog
  of war, so a player sees the whole map, as the human does; the view still gives only what a figure
  shows (no needs, stocks or trades).

## Computer players (`src/cultures/computer_player.odin`)

A `Computer_Player` runs once per game second (`COMPUTER_THINK_SECONDS`, matching the original's
once-per-second schedule). It holds:
- its brain's memory;
- `think: Computer_Think`, which is `proc(memory: rawptr, view: ^Player_View) -> []Player_Command`;
- `destroy`.

`computer_player_turn` puts the previous turn's orders and results into the view, calls `think`,
gives each returned order through the `apply` hook (`viewer_player_command` in the game), and keeps
the results for the next turn.

| Name (`--ai`) | Proc | What it does |
|---|---|---|
| `noop` | `computer_player_noop` | No orders: the baseline. |
| `refuse` | `computer_player_refuse` | Each turn, orders that the checks refuse. One of every kind fails the ownership check (another player's settler or house, indices that name nothing). Orders on his own people fail later checks: a woman sent to work, a soldier given a trade, a bonus point he lacks, a detach with no workplace, a trade not on the list, a post for a non-merchant, an attack by a non-soldier, a store button with a bad step, Eat! for a woman, a birth for a woman who is not fertile, Detach a home without one, Look for spouse for a soldier, a home in a house with no family places, a barracks row in a workshop or dwelling. Construction orders that are refused: demolishing another player's house, placing a type that names nothing, placing a menu house off the lattice and off the map, a repair by another player's settler, and a repair of a house at full condition. Its run must equal the no-op run. |
| `brain0` | `computer_player_brain0` (`computer_brain.odin`) | Brain v0, below. |
| `brain1` | `computer_player_brain1` (`computer_brain1.odin`) | Brain v1, below: brain v0 plus homes, families, Eat!/Sleep! and beer. |
| `brain2` | `computer_player_brain2` (`computer_brain2.odin`) | Brain v2, below: brain v1 plus building (food first), a births gate on food production, fuller dwellings, school and barracks rules, reserved builders. |
| `brain3` | `computer_player_brain3` (`computer_brain3.odin`) | Brain v3, below: brain v2 plus filled workshop places, the unlock path of the technology chart, pioneers, a school for certificates, idle-men workshops and barracks kit. |

## Watching the computer play: the lobby (`src/cultures/lobby.odin`, `viewer_lobby.odin`)

The lobby (CULTURES_UI_FORMAT.md, "Lobby") runs the computer players in the live, drawn game:

1. Start the game normally: `bin/traditions.exe --game "D:/GOG Games/Cultures"`.
2. Singleplayer, then the beginner scenarios (or New scenario for the free games).
3. Double-click a map, for example Bone Valley. The lobby opens with one row per player slot.
4. Click the helmet icon of the first row: it becomes a computer, so every slot is Computer.
   Clicking any computer icon makes that slot the human again (at most one human).
5. Click the crossed swords (or press Enter).

Every Computer slot gets `LOBBY_COMPUTER_BRAIN` (`script`: `config/ai/default.per`) with seed 1 once
the mission has loaded.
`viewer_computers_step` runs after each simulation step and, every `COMPUTER_THINK_SECONDS` of game
time (60 steps), builds each computer's `Player_View` and runs `computer_player_turn` with
`viewer_player_command`, exactly as the harness does. The speed keys (+, -, Backspace) speed the
game up. With no Human slot nobody is the local player: no notices, the camera is free, windows
open read-only (the foreign player's buttons) and every mouse or window order is refused.

With a Human slot the human plays that player (his windows, orders and notices) and the computer
plays the rest. A mission started without the lobby (the tutorials, or code calling
`viewer_start_selected_map`) keeps the old setup: player 0 is the human and no computer plays.

The smoke test checks the spectator game: it opens the lobby on Bone Valley, makes every slot
Computer, presses Start and runs 60 game seconds. Every one of the five players must have had
orders applied (the script's autoplay at minute 1, seed 1: 12, 16, 17, 12 and 15 applied, 1
refused for player 0; the lobby run itself is not yet measured with the script). The threshold
depends on the computer player giving an order within the first game minute. It then checks the spectator: a walk order and a right-click on
one of player 0's settlers do nothing, the build menu is empty, and player 0's storage opens with
its stock (as the player's own storage) while its policy order is refused. Last, it starts the lobby again with player 2 Human: he is the local player and
has no computer player, his walk order is taken and one for player 0's settler is refused.

## The autoplay harness (`src/cultures/autoplay.odin`, `autoplay_metrics.odin`)

```
bin/traditions.exe --game "D:/GOG Games/Cultures" --autoplay data_m/f_010.map --minutes 60 [--seed S]
    [--ai noop|refuse|brain0|brain1|brain2|brain3|brain4] [--out file.csv] [--expect ref.csv] [--expect-hash H]
```

The harness works as follows:

- It opens a hidden 640x480 window, because the mission's tables load together with its sprites, as
  in the smoke tests.
- It sets `Viewer.no_local_player`, so no player is the human.
- It loads the map the way the game does (`viewer_start_map`, `viewer_finish_loading`; Bone Valley
  takes about 14 s).
- It gives every player that has people the `--ai` computer player (default `noop`).
- It prints each faction (slot, tribe, settlers, houses) and its inventory from its Player_View:
  - houses by kind (food producers apart) and by name;
  - men, women, children and soldiers, the homeless, idle men, and the trades;
  - the build window's rows (`build menu`: kind, trades, food, materials) and the goods totals.
- It prints the starting attitude matrix and the script's player-specific lines.
- It runs `viewer_sim_step` in a loop with no drawing.
- It writes one CSV row per player per game minute, minute 0 included.
- At the end it prints:
  - a summary per player and a total `score=` line;
  - each faction's houses (workers/places, carriers, food);
  - for brain v0, v1 and v2, their order counters (`end brain2`: sites placed and finished, by
    rule, births held, builders made and sent, men detached, homes filled);
  - each faction's families (`end families`: dwellings with residents of all dwellings, families
    of the dwellings' capacity, homed adults, married couples, the session's marriage and birth
    counters, living children and babies, barracks-kind houses and the beer in them, all beer).
    These are summary lines only: the CSV columns, and so `csv_hash`, are unchanged;
  - for the script, each faction's sites with steps and goods used, and `end materials`: each
    building material held and fetchable by builders, and why placements were refused;
  - `csv_hash=`.

`--minutes` defaults to 30. `--trace-sites` also prints, each game minute, every site with what
its builders are doing, and each player's materials and the build rows that fail a test, with the
reason, and for a row whose site search failed what the preview says on the anchors within 40
cells (see Why the Mayans on Heirs of Vinland stop building).

**Regression checks.** `csv_hash` is FNV-1a 64 over the CSV with the two order-count columns at 0.
A run whose orders are all refused therefore hashes the same as a no-op run.
- `--expect-hash H` exits with code 3 when the hash differs.
- `--expect ref.csv` exits with code 3 when a row differs from the reference's row at the same line.
  The order counts are ignored, and a shorter run checks against a longer reference.
- The frozen no-op reference for Bone Valley, 180 minutes, seed 1, is
  **`csv_hash=08c4a93bb0418cdf`**:

  ```
  bin/traditions.exe --game "D:/GOG Games/Cultures" --autoplay data_m/f_010.map --minutes 180 --seed 1 --expect-hash 08c4a93bb0418cdf
  bin/traditions.exe --game "D:/GOG Games/Cultures" --autoplay data_m/f_010.map --minutes 180 --seed 1 --ai refuse --expect-hash 08c4a93bb0418cdf
  ```

  Both pass. A 20-minute no-op run with `--expect` against the 180-minute CSV matches its 105 rows.
- Settler names (JOB_SYSTEM.md, "Settler names") did not change any frozen hash: the name draw
  continues each settler's own characteristic roll (a hash of his source number) and no other
  random stream, so no later number shifts. Re-checked after adding names: no-op, brain v0 and
  brain v1, seed 1, 180 minutes, all still match.
- Unit tests: `refused_orders_change_nothing` (on the fixture, every refused order leaves the
  settlers, houses, tribe and stock byte-identical and never walks anyone) and
  `autoplay_csv_compare_ignores_order_counts_and_takes_a_prefix`.

**Speed:** 1.5-1.6 game minutes per real second on Bone Valley (about 90-96x real time) and 3.4-3.7
on m_003. This is the default build, Windows 11. Loading adds 13-14 s per run. The large m_009
(500x500) is much slower: a 60-minute run had not finished after more than ten minutes and was
stopped.

**Determinism:** the simulation's random numbers come from fixed constants and the settlers' sources,
so a map always plays the same. `--seed` only reaches the computer players (`Computer_Player.seed`).
Two 10-minute Bone Valley runs with the same seed gave byte-identical CSVs.

### Metrics (per player per game minute)

| Column | Meaning |
|---|---|
| alive, adults, men, women, soldiers, children, babies | living settlers, by their trade's MasterType bits |
| dead, starved, killed | settlers marked dead; starved = the needs' death counter; killed = the rest |
| food_avg, sleep_avg | raw needs (0..10000) averaged over living tracked settlers |
| starving | living settlers with food < 1000 |
| masters, trained, level0..level9 | master trades; men (not soldiers) at job level >= 1; men by their trade's JobLevel (carriers and scouts carry 6 and 8, so a level is a row of jobdescription.cif, not a rank) |
| soldiers_top_rank, soldier_trades | every soldier type shares one job level, so soldiers are counted per trade (`job:count;...`; a soldier's trade is his weapon and rank at once); top rank = his trade educates to nothing further [I] |
| with_tool, with_shoes | a wooden or iron tool; shoes |
| food_stored, goods_stored | GOOD_FOOD and all goods over his houses |
| houses, houses_lost | standing houses; houses that fell |
| idle | living men who take a workplace (`settler_takes_workplaces`) and have none |
| commands_ok, commands_refused | the computer player's orders so far |
| score | `alive*10 + trained*3 + masters*5 + tool*2 + shoes*2 + soldiers*3 + soldiers_top_rank*2 + food_stored - starving*5 - dead*20 - houses_lost*30 - idle*2` |

The score's weights are a fixed convention of the harness, not a game rule. Use it to compare
computer player versions on the same map, seed and length.

## Baselines (no-op computer players, seed 1)

### Bone Valley (`data_m/f_010.map`), the primary test map

"Bone Valley (for beginners)" (`mvp/scenarios/01 - bone valley`) and the free-play "Bone Valley"
(`mvp/freeplay/10 - bone-valley`) both start this map. It has five player slots and all four
peoples:

| Slot | Tribe | Settlers | Houses |
|---|---|---|---|
| 0 | Vikings (no `Tribe` line: the human's default) | 22 | 12 |
| 1 | Vikings (tribe 0) | 22 | 11 |
| 2 | Mayans (tribe 2) [I: tribe 2 by elimination; its colour group is Maya_Colors] | 31 | 16 |
| 3 | Eskimos (tribe 3) | 24 | 9 |
| 4 | Native Americans (tribe 4) | 22 | 12 |

At minute 60 (37.5 s real):

| Player | Alive (adults/children/babies) | Dead (starved/killed) | Food avg | Sleep avg | Starving | Masters | Trained | Tool | Shoes | Soldiers (top rank) | Food stored | Houses lost | Idle | Score |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 22 (22/0/0) | 0 (0/0) | 3933 | 4958 | 1 | 5 | 5 | 0 | 0 | 8 (0) | 0 | 0 | 5 | 269 |
| 1 | 22 (22/0/0) | 0 (0/0) | 5217 | 6492 | 0 | 0 | 2 | 0 | 0 | 8 (0) | 47 | 0 | 10 | 277 |
| 2 | 31 (31/0/0) | 0 (0/0) | 5116 | 6314 | 0 | 7 | 7 | 5 | 4 | 19 (3) | 8 | 0 | 7 | 441 |
| 3 | 24 (24/0/0) | 0 (0/0) | 4134 | 6559 | 0 | 5 | 5 | 3 | 5 | 16 (16) | 8 | 0 | 5 | 374 |
| 4 | 22 (22/0/0) | 0 (0/0) | 5005 | 6463 | 0 | 6 | 6 | 4 | 4 | 13 (13) | 7 | 0 | 6 | 344 |

Total score 1705. At minute 0 the food averages were 6114-7287 and sleep about 8800, so with no
orders the tribes slowly lose food and sleep. Nobody dies in the first hour.

### Inventory per faction at minute 0

As the harness prints it from each Player_View. Details (house names, trades, script lines) are in
[research/ai/bone_valley_start.md](research/ai/bone_valley_start.md).

| Player | Dwellings | Workshops (food) | Stores | Schools | Barracks | Men | Women | Children | Soldiers | Homeless | Idle men | Trades |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 Vikings | 4 | 7 (0) | 1 | 0 | 0 | 10 | 4 | 0 | 8 | 22 | 5 | 5 construction worker trainees; woodworker, stone collector, farmer, clayworker, iron miner trainees |
| 1 Vikings | 2 | 7 (0) | 1 | 0 | 1 | 10 | 4 | 0 | 8 | 22 | 10 | carrier trainee, 4 construction worker trainees; the same five trainees |
| 2 Mayans | 4 | 11 (3) | 1 | 0 | 0 | 7 | 5 | 0 | 19 | 31 | 7 | masters: carrier, woodworker, hunter, farmer, fisher, goldminer, goldsmith |
| 3 Eskimos | 3 | 5 (3) | 1 | 0 | 0 | 5 | 3 | 0 | 16 | 24 | 5 | masters: 2 carriers, hunter, 2 fishers |
| 4 Native Americans | 3 | 8 (3) | 1 | 0 | 0 | 6 | 3 | 0 | 13 | 22 | 6 | masters: 2 carriers, berry collector, woodworker, hunter, fisher |

- Nobody has a home: the script has no `SetCreatureHome` line.
- No faction has a school, so no course can be taken on this map.
- No Viking house has food in its output. [I: the Viking farmer's tent makes grain, and no Viking
  house turns grain into food.]
- Towers, and the tribal barracks and war tent, count as workshops by their state bits.

### Frozen baseline: no-op computer players, 180 minutes, seed 1

`csv_hash=08c4a93bb0418cdf`. The run took 120.1 s real (1.50 game min/s) plus 13 s loading. It is
identical to phase 1's 180-minute run: the fair-start change does not show on this map, because the
script sets every attitude.

| Player | Alive | Dead (starved/killed) | Soldiers lost | Food avg | Sleep avg | Starving | Masters | Trained | Tool | Shoes | Soldiers (top rank) | Food stored | Goods stored | Idle | Score |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 13 | 9 (6/3) | 4 of 8 | 2334 | 3997 | 3 | 3 | 3 | 0 | 0 | 4 (0) | 0 | 236 | 4 | -37 |
| 1 | 19 | 3 (3/0) | 3 of 8 | 2596 | 4285 | 3 | 0 | 2 | 0 | 0 | 5 (0) | 31 | 111 | 10 | 147 |
| 2 | 23 | 8 (7/1) | 7 of 19 | 2445 | 5492 | 3 | 6 | 6 | 4 | 0 | 12 (3) | 0 | 130 | 6 | 141 |
| 3 | 17 | 7 (7/0) | 7 of 16 | 2548 | 5337 | 1 | 5 | 5 | 1 | 0 | 9 (9) | 0 | 80 | 5 | 102 |
| 4 | 16 | 6 (6/0) | 6 of 13 | 2502 | 5676 | 3 | 6 | 6 | 4 | 0 | 7 (7) | 0 | 132 | 6 | 104 |

Total score 457. Of 121 settlers, 29 starve and 4 are killed in three hours.
- 27 of the 33 dead are soldiers. [I: the metrics do not say whether the 4 killed were soldiers.
  Under brain v0 nobody is killed, and exactly 27 soldiers starve.]
- The first deaths come at minutes 90 (player 0), 97 (3), 99 (2), 110 (4) and 163 (1).
- The stores run out of food, and shoes wear out.

Use **Bone Valley, 180 minutes, seed 1** as the reference run for comparing computer player
versions (about 2 min 15 s with loading).

## Brain v0 (`src/cultures/computer_brain.odin`)

A rule-based computer player that uses only the existing orders. Each rule is commented in the
file. The original's staffing rule (research §3.2) is kept without its certificate cheat: a man
learns a trade only from his Change Trade list or at school.

| Rule | What it does |
|---|---|
| R1 pending | A man given Change Trade (or sent to school) for a workplace is remembered. Once he holds a trade the house employs, he gets Assign workplace. A pending order is dropped when the man or the house is gone, or after 30 s (trade) or 300 s (school). The original waits without a timeout. |
| R2 refusals | A man whose order was refused (seen in `last_results`) rests 30 s before he is chosen again, and any pending order for him is dropped. |
| R3 staffing | Runs every 5 s, with a start offset by player (the original runs every 30 s). Wanted workers: 2 for a store, 1 for any other workplace that lists trades. Schools, dwellings and barracks are skipped. Towers list a soldier trade, which no Change Trade list offers, so they never find a man. Food houses (food in their output) come first, then the others by index. A house takes at most one new man per pass, and men sent in this turn count as there. |
| R4 the man | The nearest own man who takes a workplace, has none (or only a scripted visitor's place, where he does no work), and is not studying, pending, resting or already ordered this turn. His trade: (a) his current trade works there: Assign at once; (b) a trade of the house is on his list: Change Trade, mastered rows first, then the lowest job number, with Assign following under R1; (c) a trade of the house is one of his school courses (it needs a certificate his tribe has a master of) and a school has a seat: Enroll at the nearest such school, with Assign following once he holds the master's trade; (d) otherwise the next nearest man. |
| R5 bonus | One point per man per turn: strength (a work cycle costs less food) up to 10, then stamina (less sleep), then rhetoric, then piety. |
| R6 merchant | A merchant with both posts empty gets the two stores nearest to him, when the player has two or more. Bone Valley has no merchant, and no unit test covers this rule yet. R4c (school) has not run on Bone Valley either, which has no school; its unit test covers it. |
| R7 store limits | Left at their defaults (no cap): nothing measured says a cap helps yet. |

Tests:
- `brain0_staffs_a_workplace_through_the_trade_list`: the nearest constructors cannot learn the
  joiner trade, so the master woodworker is given Change Trade, then Assign; afterwards no orders.
- `brain0_sends_a_man_to_school_for_a_certificate`: Enroll, nothing while he studies, then Assign
  as a master joiner.
- `brain0_rests_a_refused_man_and_spends_bonus_points`.
- `brain0_source_reads_only_the_view`.

### Brain v0 against the baseline (Bone Valley, 180 minutes, seed 1)

`--ai brain0`, `csv_hash=d8bf0fc0c70920ea`; three runs gave the same hash. The run took 123.8 s real
(1.45 game min/s). Every order was carried out (0 refused).

| Player | Run | Alive | Dead (starved/killed) | Soldiers lost | Food avg | Sleep avg | Starving | Masters | Trained | Tool | Food stored | Goods stored | Idle | Orders | Score |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 Vikings | no-op | 13 | 9 (6/3) | 4 | 2334 | 3997 | 3 | 3 | 3 | 0 | 0 | 236 | 4 | 0 | -37 |
| | brain0 | 15 | 7 (7/0) | 4 | 1644 | 3452 | 6 | 4 | 4 | 0 | 0 | 254 | 1 | 23 | **22** |
| 1 Vikings | no-op | 19 | 3 (3/0) | 3 | 2596 | 4285 | 3 | 0 | 2 | 0 | 31 | 111 | 10 | 0 | 147 |
| | brain0 | 18 | 4 (4/0) | 3 | 2066 | 3277 | 4 | 6 | 6 | 0 | 0 | 308 | 2 | 31 | **139** |
| 2 Mayans | no-op | 23 | 8 (7/1) | 7 | 2445 | 5492 | 3 | 6 | 6 | 4 | 0 | 130 | 6 | 0 | 141 |
| | brain0 | 24 | 7 (7/0) | 7 | 2393 | 5347 | 3 | 7 | 7 | 5 | 19 | 327 | 0 | 29 | **212** |
| 3 Eskimos | no-op | 17 | 7 (7/0) | 7 | 2548 | 5337 | 1 | 5 | 5 | 1 | 0 | 80 | 5 | 0 | 102 |
| | brain0 | 17 | 7 (7/0) | 7 | 2476 | 5266 | 1 | 5 | 5 | 1 | 92 | 215 | 0 | 16 | **204** |
| 4 Native Americans | no-op | 16 | 6 (6/0) | 6 | 2502 | 5676 | 3 | 6 | 6 | 4 | 0 | 132 | 6 | 0 | 104 |
| | brain0 | 16 | 6 (6/0) | 6 | 2398 | 5697 | 3 | 6 | 6 | 4 | 57 | 322 | 0 | 17 | **173** |

Total score: **457 → 750**.

What the brain ordered (assigned / trade changes / bonus points spent; no enrolments, since there is
no school, and no posts, since there is no merchant):

| Player | Assigned | Trade changes | Bonus points |
|---|---|---|---|
| 0 | 4 | 4 | 15 |
| 1 | 8 | 2 | 21 |
| 2 | 7 | 0 | 22 |
| 3 | 5 | 0 | 11 |
| 4 | 6 | 0 | 11 |

Effects:
- Idle men fall from 31 to 3.
- Goods stored more than double (689 → 1426).
- The tribal stores fill with food (Eskimo stock 76 food at the end, Native American stock 13,
  Mayan fisher 19).
- Player 1's trainees earn 6 master certificates by work.
- Every workplace the brain can staff is staffed. Left empty:
  - towers and barracks (soldier trades);
  - temples [I: no free man's list offers the priest trade];
  - player 0's miner house: its last free man, a construction worker trainee, has no iron miner
    row on his list (rows 0, 50, 54-58, 60, 73). The trade needs a certificate, and the Vikings
    have no school to teach it;
  - the Mayan stock's second place: no free man is left.

  Player 1's two remaining idle construction workers have no staffable house left.

The score rises mostly from stored food and fewer idle men. Deaths hardly change: 31 against 33.

### Next bottleneck (from the data)

1. **Soldiers have no food source.** 27 of the 31 dead under brain v0 are soldiers, the same
   number and the same minutes (90-110) as with no orders. The brain cannot change it.
   - A soldier never fetches food: he only drinks the beer he carries (NEEDS.md R5).
   - Beer comes only from the barracks kit-out, which the engine does not have.
   - The original's computer player hides this with its soldier top-up cheat (C4).
   - So the next step is the barracks kit-out (beer, weapons) as a mechanic and a command,
     followed by a brain rule to keep soldiers supplied.
   - Garrisoning soldiers in towers is a second lead, if a garrison eats from the house's stock.
     This is [U]: research it first.
2. **Nobody has a home.** All 121 settlers are homeless, and the 16 dwellings stand empty.
   - A homeless settler eats at a store for +2000 per food.
   - At home, one food carried by a woman becomes 2 pantry units of +5000 each, so food goes about
     five times as far.
   - Home sleep gives +5000 against +1000 for a nap.
   - The Viking civilians who starve (3 under brain v0) and the falling food and sleep averages of
     working men point here.
   - This needs the assign-dwelling command (the original's §3.4 rule: the nearest homeless woman
     gets each empty dwelling, and her family follows), then marriage and births.
3. **The Vikings make no food.** Their farmer's grain has no mill or bakery, and there is no
   construction. Working men spend food faster, so player 0's food average drops from 2334 to 1644
   and its first death comes at minute 76 instead of 90. Construction (building sites, builders)
   is needed before a Viking tribe can feed itself.

In that order: soldiers' supply covers most of the deaths; homes make the existing food last; and
construction opens the food chains.

Phase 3 addressed items 1 and 2 with commands (Eat!, Sleep!, the barracks kit-out, homes, marriage
and births) and brain v1, below.

### Other maps (optional)

| Map | Factions | Notes, minute 60 |
|---|---|---|
| m_003 | 5 x Vikings (tribe 0), 14 settlers and 1 house each | 3.4-3.7 game min/s. All alive, no trades above level 0, 9 idle men each, food stored 43-50 each. Total score 848. |
| m_013 (30 min) | 4 slots: 0 and 1 Vikings, 2 Mayans [I], 3 Eskimos; 11-13 settlers and 7 houses each | 4.68 game min/s. All alive at minute 30, food stored 99-110 each, 6-9 idle men each. Total score 972. |

## Brain v1 (`src/cultures/computer_brain1.odin`)

Brain v0's staffing plus the phase 3 orders, reading only its Player_View. Each rule is commented in
the file. The family cadences and rolls are the original computer player's (research §3.4, §4.1);
the birth gate on food is this project's (the brief), in place of none.

| Rule | What it does |
|---|---|
| V0 staffing | Brain v0 runs first, unchanged (R1..R7); its orders lead the turn. |
| F1 homes | Every 30 s (the original's pass): each own dwelling with **no residents** gets the nearest own adult woman without a home within 100 cells: Assign a home. Her husband and child follow (set_home). One family per empty dwelling; a dwelling with a family is not filled further (the original's rule, even where the Level allows more families). |
| F2 marriage | Every 60 s: each own adult woman with a home and no husband, `rand % 100 <= 15` → Look for spouse. Homeless women are skipped (the original's rule). One already searching is skipped (the original does not check). A refused order (`Nobody_Found`) rests her 30 s. |
| F3 births | In the same 60 s pass: each woman the ring offers Get a boy / girl (fertile), with no birth order yet, whose home pantry holds **at least 4** food units (the birth takes 4; the original asks for 3), while the tribe's food is healthy (food in its houses at least 1 per living settler **and** the average food bar at least 50 %) and the population is below 80 (the original's UnitLimit default; the mission's `AI_UnitLimit` is not in the view, so it is not read): `rand % 100` 0..5 a girl, 6..40 a boy, else nothing (the original's roll). |
| S1 Eat! | Every turn: an own soldier or scout (controlled type) standing outside, on no errand, with a food bar under 30 % and an own house holding food within 50 cells, gets Eat! on his own cell (he eats the nearest food from there). Not again for 30 s. |
| S2 Sleep! | Every turn: such a settler, not hungry by S1, with a sleep bar under 25 %: Sleep!. Not again for 30 s. |
| S3 beer | Every turn: for each own barracks holding beer with no recruit on the way, the nearest own soldier outside, on no errand, fed and rested (both bars at least 50 %), carrying under 100 beer units, is recruited (Assign workplace). Once he is inside: Support with beer, then Leave barracks, in the same turn. A recruit not inside after 120 s is forgotten. |

The thresholds of S1..S3 (30 %, 25 %, 50 cells, 30 s, 120 s, 50 %) and the food gate of F3 are the
brain's own policy, not game values. The rolls use the brain's own xorshift generator seeded from
`--seed` and the player.

Tests (`family_test.odin`): `brain1_fills_empty_dwellings_with_the_nearest_homeless_woman`,
`brain1_marriage_and_birth_rolls_follow_their_gates`, `brain1_soldiers_eat_sleep_and_take_beer`;
`brain0_source_reads_only_the_view` now scans `computer_brain1.odin` too.

### Brain v1 against no-op and brain v0 (Bone Valley, 180 minutes, seed 1)

`--ai brain1`, `csv_hash=158c2cda61c90f24` (three runs, the same hash); 143.5 s real (1.25 game min/s)
alone, slower with four runs in parallel. Every order was carried out (0 refused). With the final
build, `--expect-hash` passes for no-op and refuse (`08c4a93bb0418cdf`), brain v0
(`d8bf0fc0c70920ea`) and brain v1 (`158c2cda61c90f24`).

Construction (sites, builders, refunds, repair and the new refused orders) left all four hashes
unchanged. No brain places a site, an idle builder acts only while his player has a site order,
and the refuse brain's construction orders are all refused.

| Player | Run | Alive | Dead (starved/killed) | Soldiers lost | Food avg | Masters | Food stored | Dwellings filled | Marriages | Births | Score |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 Vikings | no-op | 13 | 9 (6/3) | 4 of 8 | 2334 | 3 | 0 | 0/4 | 0 | 0 | -37 |
| | brain0 | 15 | 7 (7/0) | 4 | 1644 | 4 | 0 | 0/4 | 0 | 0 | 22 |
| | brain1 | 14 | 12 (8/4) | 4 | 1598 | 5 | 0 | 4/4 | 5 | 4 | **-86** |
| 1 Vikings | no-op | 19 | 3 (3/0) | 3 of 8 | 2596 | 0 | 31 | 0/2 | 0 | 0 | 147 |
| | brain0 | 18 | 4 (4/0) | 3 | 2066 | 6 | 0 | 0/2 | 0 | 0 | 139 |
| | brain1 | 25 | 1 (1/0) | 0 | 2941 | 6 | 4 | 2/2 | 2 | 4 | **276** |
| 2 Mayans | no-op | 23 | 8 (7/1) | 7 of 19 | 2445 | 6 | 0 | 0/4 | 0 | 0 | 141 |
| | brain0 | 24 | 7 (7/0) | 7 | 2393 | 7 | 19 | 0/4 | 0 | 0 | 212 |
| | brain1 | 24 | 7 (6/1) | 4 | 2983 | 6 | 33 | 4/4 | 2 | 0 | **240** |
| 3 Eskimos | no-op | 17 | 7 (7/0) | 7 of 16 | 2548 | 5 | 0 | 0/3 | 0 | 0 | 102 |
| | brain0 | 17 | 7 (7/0) | 7 | 2476 | 5 | 92 | 0/3 | 0 | 0 | 204 |
| | brain1 | 42 | 1 (1/0) | 0 | 5269 | 5 | 95 | 3/3 | 3 | 19 | **585** |
| 4 Native Americans | no-op | 16 | 6 (6/0) | 6 of 13 | 2502 | 6 | 0 | 0/3 | 0 | 0 | 104 |
| | brain0 | 16 | 6 (6/0) | 6 | 2398 | 6 | 57 | 0/3 | 0 | 0 | 173 |
| | brain1 | 43 | 0 (0/0) | 0 | 5565 | 6 | 82 | 3/3 | 3 | 21 | **605** |

Total score: no-op **457**, brain0 **750**, brain1 **1620**. Deaths: 33, 31, 21.

What brain v1 ordered (homes / spouse searches / boys / girls / Eat! / Sleep!; no recruits, since no
barracks on the map holds beer):

| Player | Homes | Searches | Boys | Girls | Eat! | Sleep! |
|---|---|---|---|---|---|---|
| 0 | 4 | 7 | 5 | 0 | 10 | 5 |
| 1 | 2 | 2 | 3 | 1 | 117 | 7 |
| 2 | 5 | 9 | 0 | 0 | 48 | 17 |
| 3 | 3 | 3 | 17 | 2 | 37 | 14 |
| 4 | 3 | 5 | 16 | 5 | 27 | 13 |

Effects:
- **Eat! ends the soldiers' starvation** wherever a store holds food: players 1, 3 and 4 lose no
  soldier (brain0: 3, 7 and 6), the Mayans 4 instead of 7. Player 0's store is empty, so S1 rarely
  fires and its 4 soldiers still die.
- **Homes and births grow the tribes that have food.** 49 birth orders gave 48 babies (player 0:
  5 orders, 4 babies).
  The Eskimos and Native Americans pass 40 settlers; their babies grow up within the run (the
  existing growth rule: an adult after 43 needs ticks).
- **Food averages rise** for the four tribes with food (home meals and pantries), from about 2400 to
  2900-5600.
- **Player 0 gets worse** (-86 against 22): the Vikings make no food, the store is empty, and the
  4 births and 5 weddings use pantry food and working time a starving tribe does not have. Four are
  killed (brain0: none, no-op: 3) [I: the Mayans start hostile to player 0; the run does not log who
  killed whom]. The birth gate passed early, while the script's starting food still lasted (50 food at minute
  0, 0 by minute 60; three of the four babies were born by minute 15).
- The Mayans have no birth, and the run does not show why. F3's food gate passes in the first
  hour (food stored 37-47 for 31 settlers, average food bar above 50 % until about minute 55) and
  closes after it (about 30 % at the end). [I: the likely blockers are a pantry under 4 units
  while the gate was open, or weddings that came after it closed; the run logs neither the
  wedding minutes nor the pantries over time.]
- The beer rule (S3) never fires: only player 1 has a house of barracks kind (the Mayan, Eskimo
  and Native American barracks and war tent have workshop state bits), and it holds no beer. The
  only beer on the map is 10 units in a Native American house that is no barracks. S3 has run on a
  hand-built view only (its unit test), not in a mission.

### Next bottleneck (from the data)

1. **Construction.** Every dwelling on the map is filled (16 of 16), so new adults (grown children)
   and unmarried women stay homeless, and a homeless woman neither marries nor gives birth. The
   Vikings cannot feed themselves without new houses (no grain-to-food chain is placed), which is
   now the largest loss on the map (player 0: 12 dead). Both need building sites, builders and
   roads: the one player action from the list below that the engine still lacks for growth.
2. A small lever inside the existing orders: **fill dwellings to their Level's capacity**. The
   original's computer player stops at one family per dwelling, but the human's Assign a home
   allows more. On Bone Valley that adds only 5 family places (the 16 dwellings hold 21 families:
   player 1's two hold 4, player 3's three hold 6, every other dwelling 1), so it does not replace
   construction.
3. **A starving tribe should not marry or breed.** F3's food gate looks at the tribe's food at the
   moment of the roll; player 0 shows it needs to look ahead (food production, not stock alone).

## Brain v2 (`src/cultures/computer_brain2.odin`)

Brain v1 plus building, reading only its Player_View: the build window's rows (`menu`), the
preview's verdict (`player_view_check_place`) and the map's fish and game
(`player_view_resource_near`). It acts only by Player_Commands. Each rule is commented in the file.
Its values (15 per producer, margin 2, 15 s, 2 sites, 2 builders, the ranges, 120 s) are this
brain's policy, not game values, as brain v1's thresholds are.

**Only the Vikings can build on Bone Valley.** The build menu is the Viking list filtered by the
tribe's AllowedHouses (docs/PRODUCTION.md, Construction), so the Mayan, Eskimo and Native American
menus are empty. For those three tribes brain v2 differs from brain v1 only by B1 and H1. The
Viking menu at minute 0 has:

| Row | Kind | Trades | Makes | Materials (wood, stone, clay, pelt, grain) |
|---|---|---|---|---|
| residence_tent | Dwelling | — | — | 3, 0, 0, 1, 0 |
| woodworker, farmer, clayworker tents | Workshop | their trades | wood, grain, clay | 3, 0, 0, 1, 0 |
| hunter_tent | Workshop | 12, 56 | food | 3, 0, 0, 1, 0 |
| fisher_tent | Workshop | 13, 54 | food | 3, 0, 0, 1, 0 |
| stock_tent | Storage | carriers | — | 3, 0, 0, 1, 0 |
| school_house | School | — | — | 3, 2, 0, 0, 1 |
| barracks_house | Barracks | carriers | — | 3, 7, 0, 0, 0 |

There is no berry collector, brewery, weapon or tool maker in it. The Vikings start with 20 wood,
20 stone, 10 clay, 20 pelt, 10 grain and 50 food, and no beer or weapons.

| Rule | What it does |
|---|---|
| V1 | Brain v1 runs first, unchanged, with brain v0 inside it. Two changes: brain v0's R4 never picks a man in `Brain0_Memory.reserved` (K1), and B1 removes the births it may not order. The reserved list is empty for brain v0 and v1, so their runs and hashes are unchanged. |
| K1 builders | When the build menu offers anything, up to 2 own men holding a builder trade (55, 11) are reserved: builders at a site first, then idle ones. While a site stands and fewer than 2 builders exist, a free man whose Change Trade list has row 55 gets it. A reserved builder with no workplace is sent to the site with the fewest builders (Assign workplace). |
| E1 food estimate | Each own staffed house that makes food (food in its output) feeds 15 settlers (policy). The value is calibrated on brain v1: three such houses fed 42-43 Eskimos and Native Americans with their stores still rising. |
| B1 births look ahead | Brain v1's Get a boy / girl is kept only when E1's capacity is at least the living settlers, plus the births already ordered, plus one. Stock alone never opens it (brain v1's player 0 had births from the script's starting food). |
| F1 feed first | In the build pass (every 15 s): when the planned capacity is below the population + 2 (policy), a food row of the menu is placed. Planned capacity counts the staffed, empty and building food houses. The row is the one with the fewest own houses and sites, at the first anchor whose resource the map shows: fish within 6 steps for a fisher, game within 15 for a hunter (policy). |
| F2 an empty food house | When a food house stands empty and no free man has its trade on his list, one man is detached (Detach workplace). He comes from a workshop that makes neither food nor building material (wood, stone, clay, pelt) and has that trade on his list. Brain v0's food-first pass then sends him. |
| H1 homes | Each dwelling holding fewer families than its Level allows gets the nearest homeless adult woman (Assign a home), one per turn; brain v1 fills only empty dwellings. In the build pass, a dwelling of the menu is placed near the store when homeless women are left with no room anywhere, E1's capacity covers the population, and no dwelling site stands. |
| T1 train | When the menu has a school, he has none (house or site), and an empty workshop employs a trade that a free man can study (a school course) but not take from his list, a school is placed. Brain v0's R4c then enrols men in that trade. |
| Q1 equip | Tool and shoe makers are workshops, and brain v0's R3 already staffs every workshop. A barracks is placed only when the menu has one, he has none, and his stock holds beer, or a weapon and an armour, to kit a soldier with. Brain v1's S3 then gives soldiers beer, and S1 and S2 keep Eat! and Sleep!. |
| L1 build limits | At most 2 sites at once, and one placement per pass, in the order F1, H1, T1, Q1. A row is placed only when: its materials are in the stock beyond what the standing sites still need; for a workshop, a free or detachable man (not a reserved builder) has one of its trades on his list; and a site is found. A row that found no anchor is not searched again for 120 s. |
| Site search | Square rings round his store (else his first house), 3 to 20 cells out. It tries terrain-point lattice cells only (one cell in four, `ground_cell_point`), and takes the nearest one in the first ring that the preview accepts and, for a food row, that has its resource near. |

Tests:
- `computer_brain2_test.odin`:
  - `brain2_food_estimate_and_birth_look_ahead`;
  - `brain2_build_limits_materials_staff_and_sites` (materials owed to standing sites, staffable,
    reserved builders, the 2-site limit, the retry after a failed search, the builder row);
  - `brain2_school_is_needed_only_for_a_course_nobody_can_take` (and the barracks kit test).
- In `construction_test.odin`, on the construction world fixture,
  `brain2_site_search_uses_the_preview_check`: the chosen anchors pass `construction_check_place`, a
  placed site moves the next choice, and a hunter's site is not found on a map with no game. It also
  checks `view.menu`'s materials.
- `brain0_source_reads_only_the_view` scans `computer_brain2.odin`.

### Brain v2 against no-op, brain v0 and brain v1 (Bone Valley, 180 minutes)

`--ai brain2` gives seed 1 `csv_hash=40f4e434248bdd06` and seed 2 `csv_hash=8b161b374bb9375a`.
Brain v1 was run with seed 2 too (`c367e4eda88747ae`) to compare like with like. No-op and brain v0
draw no random number, so their seed 2 runs equal seed 1. With the final view and build, the three
frozen hashes still pass: no-op `08c4a93bb0418cdf`, brain v0 `d8bf0fc0c70920ea`, brain v1
`158c2cda61c90f24`.

Column notes:
- Homes are dwellings with residents of all dwellings.
- Births are the session's counter.
- Soldiers kitted counts brain v1's Support with beer orders.

| Player | Run | Alive | Dead (starved/killed) | Food avg | Masters/trained | Sites placed/finished | Homes | Births | Soldiers kitted | Score |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 Vikings | no-op | 13 | 9 (6/3) | 2334 | 3/3 | 0/0 | 0/4 | 0 | 0 | -37 |
| | brain0 | 15 | 7 (7/0) | 1644 | 4/4 | 0/0 | 0/4 | 0 | 0 | 22 |
| | brain1 s1 | 14 | 12 (8/4) | 1598 | 5/5 | 0/0 | 4/4 | 4 | 0 | -86 |
| | brain2 s1 | 74 | 0 (0/0) | 5927 | 11/11 | 12/11 | 10/10 | 52 | 0 | **857** |
| | brain1 s2 | 12 | 13 (4/9) | 1418 | 5/5 | 0/0 | 2/3 | 3 | 0 | -149 |
| | brain2 s2 | 80 | 0 (0/0) | 6333 | 12/12 | 12/12 | 10/10 | 58 | 0 | **949** |
| 1 Vikings | no-op | 19 | 3 (3/0) | 2596 | 0/2 | 0/0 | 0/2 | 0 | 0 | 147 |
| | brain0 | 18 | 4 (4/0) | 2066 | 6/6 | 0/0 | 0/2 | 0 | 0 | 139 |
| | brain1 s1 | 25 | 1 (1/0) | 2941 | 6/6 | 0/0 | 2/2 | 4 | 0 | 276 |
| | brain2 s1 | 25 | 2 (2/0) | 3828 | 8/8 | 3/3 | 3/3 | 5 | 0 | **344** |
| | brain1 s2 | 19 | 4 (4/0) | 2155 | 7/7 | 0/0 | 2/2 | 1 | 0 | 153 |
| | brain2 s2 | 62 | 1 (1/0) | 5735 | 10/10 | 10/10 | 8/8 | 41 | 0 | **771** |
| 2 Mayans | no-op | 23 | 8 (7/1) | 2445 | 6/6 | — | 0/4 | 0 | 0 | 141 |
| | brain0 | 24 | 7 (7/0) | 2393 | 7/7 | — | 0/4 | 0 | 0 | 212 |
| | brain1 s1 | 24 | 7 (6/1) | 2983 | 6/6 | — | 4/4 | 0 | 0 | 240 |
| | brain2 s1 | 28 | 3 (3/0) | 3449 | 7/7 | — | 4/4 | 0 | 0 | **358** |
| | brain1 s2 | 31 | 5 (4/1) | 3667 | 7/7 | — | 4/4 | 5 | 0 | 330 |
| | brain2 s2 | 32 | 3 (3/0) | 2937 | 8/8 | — | 4/4 | 4 | 0 | **365** |
| 3 Eskimos | no-op | 17 | 7 (7/0) | 2548 | 5/5 | — | 0/3 | 0 | 0 | 102 |
| | brain0 | 17 | 7 (7/0) | 2476 | 5/5 | — | 0/3 | 0 | 0 | 204 |
| | brain1 s1 | 42 | 1 (1/0) | 5269 | 5/5 | — | 3/3 | 19 | 0 | 585 |
| | brain2 s1 | 45 | 0 (0/0) | 4673 | 5/5 | — | 3/3 | 21 | 0 | **664** |
| | brain1 s2 | 43 | 0 (0/0) | 5144 | 5/5 | — | 3/3 | 19 | 0 | 632 |
| | brain2 s2 | 45 | 0 (0/0) | 5229 | 5/5 | — | 3/3 | 21 | 0 | **663** |
| 4 Native Americans | no-op | 16 | 6 (6/0) | 2502 | 6/6 | — | 0/3 | 0 | 0 | 104 |
| | brain0 | 16 | 6 (6/0) | 2398 | 6/6 | — | 0/3 | 0 | 0 | 173 |
| | brain1 s1 | 43 | 0 (0/0) | 5565 | 6/6 | — | 3/3 | 21 | 0 | 605 |
| | brain2 s1 | 23 | 2 (2/0) | 4190 | 6/6 | — | 3/3 | 3 | 0 | **377** |
| | brain1 s2 | 21 | 1 (1/0) | 4556 | 6/6 | — | 2/3 | 0 | 0 | 358 |
| | brain2 s2 | 37 | 1 (1/0) | 4984 | 6/6 | — | 3/3 | 16 | 0 | **504** |

Total score: no-op **457**, brain0 **750**, brain1 **1620** (seed 1) / **1324** (seed 2), brain2
**2600** (seed 1) / **3252** (seed 2). Deaths: 33, 31, 21 / 23, 7 / 5.

What brain v2 built (sites placed: food / dwellings / schools / barracks), and the births B1 held:

| Player | Seed 1 | Seed 2 |
|---|---|---|
| 0 Vikings | 12 (6 / 6 / 0 / 0), 11 finished; 1 held | 12 (6 / 6 / 0 / 0), 12 finished; 4 held |
| 1 Vikings | 3 (2 / 1 / 0 / 0), 3 finished; 28 held | 10 (4 / 6 / 0 / 0), 10 finished; 208 held |
| 3 Eskimos | none (empty menu); 96 held | none; 81 held |

Effects:
- **The Vikings feed themselves.** Player 0's first sites are two hunter tents and a fisher tent,
  staffed by brain v0 from the constructors' lists (rows 54 and 56). Nobody dies, against 12 under
  brain v1. The tribe grows from 22 to 74-80 on 6 food houses, and its food average ends near 6000.
  Of player 0's orders under seed 1, 11 were refused. The run does not say which.
- **B1 stops births a tribe cannot feed.** It closes for player 0 until its food houses are staffed.
  It holds most of the Eskimos' rolls once they reach about 44 people (3 producers x 15), and they
  end at 45 instead of 42-43.
- **Homes:** player 0 fills its 10 dwellings (4 old, 6 built), and seed 2's player 1 its 8. H1's
  extra families fill the Eskimos' and player 1's second family places (5 of 6 and 5 of 5).

### Where brain v2 is worse, and what it does not do

- **Native Americans, seed 1: 377 against brain v1's 605.** Brain v2 gives them the same orders as
  brain v1, apart from B1, which held none of their births, and H1, which filled no home. Their
  rolls and wedding timing differ because the other tribes play differently on the shared map.
  The run shows 3 marriages but 1 couple at the end, and 4 birth rolls. Brain v1's own seed 2 run
  gives them 21 alive and 0 births (358). So the brain v1 seed 1 result of 605 was the lucky one,
  not a level brain v2 lost [I: the run does not log the partners' deaths]. Seed 2 gives 504.
- **Player 1, seed 1, builds only 3 sites** (seed 2: 10), so it stalls at 25 people while B1 holds
  28 birth rolls. Its two food houses give a capacity of 30. F1 builds only below the population
  + 2, while B1 needs the population, the births already ordered and one more. With a few births
  ordered, the two gates can wait for each other. [I: the run does not log the gates over time or
  refused placements. A third food house may also have failed L1's staffing test (no free man
  with the fisher or hunter row) or its wood test.] A margin that counts the births already ordered
  would break the tie.
- **Other cells below brain v1 on the same seed:**
  - player 1, seed 1: 2 dead against 1;
  - Native Americans, seed 1: 2 dead against 0;
  - Eskimos, seed 1: food average 4673 against 5269 [I: B1 holds them near E1's ceiling of 45, so
    there are more mouths per producer];
  - Mayans, seed 2: food average 2937 against 3667 [I: brain v2 gives the Mayans brain v1's orders,
    so this comes from the shared map, not from a rule].
- **Idle men.** The grown boys of a growing Viking tribe have no workplace: 37 idle at the end of
  seed 1 for player 0 (50 in seed 2). They cost 2 points each and eat without producing. Brain v2
  builds only food houses, homes, a school and a barracks, not other workshops for them.
- **No school, no barracks, no kit.** T1 never fired: no free man had a school course for an empty
  workshop. Player 0's miner house needs iron miner, which no Viking has mastered. Q1 never fired:
  the Vikings have no beer, weapons or armour, and their menu has no brewery or weapon maker.
  Soldiers kitted: 0 in every run, and Bone Valley's soldiers live on Eat! (brain v1 S1).
  So T1's and Q1's placement branches have run in no mission and no test. Only their conditions
  (`brain2_school_needed`, `brain2_kit_in_stock`) are tested on hand-built views.
- **B1's filter** inside the turn is tested only through `brain2_birth_allowed`. The evidence that
  it works in a mission is the `births_held` counters.
- **The food estimate is a constant** (15 per staffed producer), not a measured rate. It is
  generous for a hunter that runs out of game, and it does not see food bought by the stock alone.

### Next bottleneck (from the data)

1. **Work for the grown boys:** build the workshops the menu offers (wood, clay, stone) and a
   stock tent once idle men pile up, as long as materials allow.
2. **Break F1/B1's tie:** let F1's margin include the births already ordered.
3. **Measure food production** from the view over time (the stock's change per minute), in place of
   the constant 15.

## Brain v3 (`src/cultures/computer_brain3.odin`)

Brain v2 plus training, work for idle men and equipment. It reads only its Player_View and acts only
by Player_Commands; `brain0_source_reads_only_the_view` scans the file. Its values (5 s, 30 s, 3 idle
men, the goal list) are this brain's policy, not game values.

**The technology chart in the view.** `Player_View.unlocks` lists the tribe's `JobsAllowsHouse`
rows (master job, house name): the unlock lines of the technology chart the human reads in the manual
and the game's chart window (docs/tech_trees/vikings.svg). It is empty for the Mayans, Eskimos and
Native Americans, who have every house from the start. Nothing else was added to the view.

| Rule | What it does |
|---|---|
| V2 | Brain v2 runs first, unchanged apart from F1'. |
| F1' | F1's threshold counts the births already ordered (`brain2_food_target(view, true)`), so F1 builds for the mouths B1 let in. It is a flag in `Brain2_Memory` (`margin_counts_births`) that only brain v3 sets, so brain v2's hash is unchanged. |
| W1 fill places | Every 5 s, each own workshop with a free place (`places`) takes one more free man (not a reserved builder, not studying): his own trade works there → Assign workplace; a trade it employs is on his list → Change Trade (mastered rows first) and Assign once he holds it (own pending list, 30 s). Brain v0 wants one worker per workshop; a Viking tent has 3 places. More workers mean more goods and more experience, so trainees reach the certificate whose first master opens the chart's next houses. **Food guard** (from the ablation below): W1 runs only for a tribe with unlock lines (`view.unlocks`), and not while an own food house stands empty or a food site stands (`brain3_food_staffing_open`). A man with a trade of a food row of the menu on his list goes into a non-food workshop only while F1 wants no food and more than 2 such men stay free (`brain3_w1_may_take`, `BRAIN3_FOOD_RESERVE`). |
| W1 release | When F1 wants food and no free man can staff a food row, one man with such a trade leaves a non-food workshop that keeps another worker (Detach workplace). It never fired in the measured runs (`released=0`). |
| Ablation | `--ai brain3-w1-p1` (any of `f1`, `b3`, `w1`, `p1`, `t3`, `w2`, `q3`) runs brain v3 with those rules off (`Brain3_Memory.off`). The name the harness logs stays `brain3`. |
| B3 births | Brain v1's F3 b (births only while the tribe's food is "healthy") keeps its stock test (food in the houses ≥ 1 per head) and lowers its food-bar test from an average food bar ≥ 50 % to ≥ 35 % (`BRAIN3_BIRTH_FOOD_BAR`, policy; a first version with no bar test at all starved player 0 at 360 minutes): `Brain1_Memory.births_ignore_bar`, set only by brain v3, so brain v1's and v2's hashes are unchanged. B1 (food capacity), the pantry test and brain v1's roll still apply. Why: see "Growth" below. |
| P1 pioneer | A path house (U1 list) standing without workers, whose trades no free man has on his list, takes an employed man who has one on his list (a master of the prerequisite trade) from a house that keeps another worker, or that a free man can refill (`brain3_may_leave`): Change Trade, then Assign. The second case is new: the woodcutter master working alone in his tent could never open the joiner's tent. |
| U1 unlock path | `BRAIN3_GOALS`, in order: joiner, shoemaker, leather workshop (`coatcutter_house`), spearmaker, iron mine, iron smelter, toolsmith, mill, bakery, brewery, armourer, swordmaker, bowmaker, potter, shepherd. The spearman's kit (spear + leather armour) needs no iron, so its two houses come before the iron chain. The first one he neither has nor builds: if the build window offers it, build it (for W2 only when it is affordable, supplied and staffable now, else the next goal: an unstaffable joiner's tent no longer holds back the shoemaker); else the chart gives the master job that opens it, and if his tribe lacks that master, build a menu workshop that employs that trade (its trainee earns the certificate there), unless he has one. |
| T3 school for a certificate | When a path house stands empty, no man of his has its trade on his list, and his tribe has the master that opens it, one free man (one student at a time) is enrolled in the course that makes that master (the course a house or menu row employs beside the master job). He graduates a master and then has the path trade on his list. A school is placed when he has none. **T3'**: the same for a path house the build window offers but that nobody can staff (no free man has its trade, and no employed man who has it may leave his house, `brain3_anyone_for`), in goal order. This is the leather workshop's case: tanner is on the list of the master that opens it (huntsman → shoemaker → tanner on the chart), and that master works alone in the shoemaker's house, so U1 passed the house over for ever. |
| W2 work for idle men | In the build pass (every 15 s): when at least 3 free men have no open place they could take, one workshop is placed: the U1 house when it is affordable, supplied and staffable (free man or pioneer), else the menu workshop with the fewest own copies that a free man can staff and whose input goods are in stock or made by an own house. The U1 house is placed even with fewer idle men. |
| Q3 equip | When an own workshop makes beer, a weapon or an armour, or his stock holds a kit, a barracks is placed if he has none. When a barracks' own stock holds a kit (`brain3_kit_option`: sword + iron armour, spear + leather armour, bow + tunic), a free civilian is sent in (Assign workplace) and a civilian inside (not the barracks' own carrier) is armed (Command_Barracks). The barracks' carrier fetches the soldiers' goods [M 11.10.5.3.3] and brain v0 staffs only workshops, so once he makes or holds a kit and no food house waits for staff, a free man with the barracks' trade (carrier) is sent to an empty barracks (a first version without that gate took player 1's fisher into his starting barracks and stopped his births). The barracks is placed before F1's gate (brain v2's F1 has had the pass already), and a recruit is sent at most every 30 s (`next_recruit`). Brain v1's S3 gives soldiers beer. |
| L3 build limits | Brain v3 places at most one site per pass, within brain v2's 2-site limit (counting this turn's placements), and only while F1 wants no food. Materials and the site search are brain v2's (L1). **L3'**: a row whose site search found nothing is not searched again for 120 s (brain v3's own retry list, like L1's); without it seed 1 ran at 0.17-0.34 game minutes per second. |
| G1 live ground | Each build pass brain v3 looks at the map round the door of each own hunter's and fisher's house (game within 15, fish within 6, brain v2's ranges; the house's own cell lies inside its footprint, so a look from there saw nothing and computer-built huntsman's tents went dead while their doors saw game, f_010 seed 1 [O: autoplay]) and remembers when it last saw it (`Brain3_Memory.ground`). A house whose resource has not been seen for 180 s (`BRAIN3_GROUND_MEMORY`; one look flickers as animals move) is dead: it no longer counts in the food capacity (`brain3_live_capacity`, which replaces brain v2's planned capacity in brain v3's own F1 and gate, W1's food guard and F3), W1 does not refill it, and its extra workers are detached one per pass (one stays, so the ground can recover). When the live capacity is below F1's target, brain v3 places a food row itself (`brain3_place_food`: fewest live copies, staffable) in brain v2's rings. Food tents in rings 21-40 were measured and taken out (player 0, 360 minutes: 17 / 77 dead seed 1, 13 / 65 seed 2; 28-30 of the dead were killed at or near the far tents, and the larger tribe then starved). Ablation `g1`. |
| Q3' and Q4 | Q3' gives the barracks the same wider rings: on Bone Valley every lattice anchor within brain v2's 20 cells of player 0's store refused the Viking barracks (Ground_Blocked) after the first minutes, so he never placed one; rings 21-40 (`brain3_find_far`, which also keeps 25 cells off hostile houses and soldiers in the view's foreign lists, `brain3_near_hostile`) find one at once. Q4 sends a man with the stone trade to a quarry with a free place while a barracks is wanted and the stone (beyond what sites still need) is below its 7; traced, it never fires: player 0 held 39-48 stone the whole game, so stone was never the barracks' limit. |
| D1 defence | Every 10 s (`BRAIN3_DEFEND_PERIOD`) each own soldier on the map who is not eating, asleep or given an order this turn (brain v1's Eat!/Sleep!, Q3's kit) attacks the nearest hostile soldier standing within 20 cells (`BRAIN3_DEFEND_RANGE`) of one of his houses or sites (`brain3_intruder`, Command_Attack: the human's right-click). Traced: the "killed" waves are single Mayan soldiers (the Mayans' script makes them hostile to player 0) walking into player 0's village; seed 2, one soldier killed 24 between minutes 176 and 186, most of them children at one dwelling, while player 0's 8 soldiers stood idle [O, autoplay trace]. Ablation `d1`. |
| F4 bread chain | In the build pass: once he has 40 settlers (`BRAIN3_BREAD_POPULATION`), or a food house's ground is dead (G1), or G1 wants food and no tent fits where the map shows game or fish, the first of farmer's tent, mill, well (`fountain_tent`) and bakery he neither has nor builds is placed, one per pass; a house his build window does not offer yet holds the chain. The well's site must have ground water (the preview's No_Water: water >= 10 on rings 1-3). The bakery takes flour and water, which W2's supply test (`brain3_supplied`) then finds in the mill's and well's output. Mill and bakery moved ahead of the iron chain in `BRAIN3_GOALS`, so P1 and T3 open the bakery sooner. Letting hunters and fishers into the chain's houses through W1 was measured and stalled player 0 at 28 settlers (seed 1), so W1's food guard is unchanged. Ablation `f4`. |
| F3 food stock guard | In the build pass, after F1: when the food stored is below 3 per settler (`BRAIN3_FOOD_STOCK_PER_HEAD`, policy) and no food house waits for staff (`brain3_food_stock_low`), one more food row is placed (fewest own copies, staffable, where the map shows its resource). E1's fixed 15 per producer does not see production fall. Measured: it fires (2 sites in 180 minutes) but did not stop the 360-minute starvation (below). |

Tests (`computer_brain3_test.odin`): `brain3_unlock_path_follows_the_chart`,
`brain3_idle_men_get_a_staffable_supplied_workshop`, `brain3_barracks_kit_trigger`,
`brain3_fill_places_leaves_food_men_to_f1` (the food guard and the ablation names),
`brain3_food_margin_counts_ordered_births`, `brain3_births_use_a_softer_food_bar` (B3, its
ablation and that brain v2 keeps the 50 % test),
`brain3_unstaffable_goal_is_passed_over_and_a_sole_master_may_leave` (U1's skip, P1's source),
`brain3_barracks_gets_a_carrier_and_arms_only_recruits` (Q3),
`brain3_unstaffable_unlocked_house_wants_a_certificate` (T3'), `brain3_failed_site_search_is_retried_later` (L3'),
`brain3_food_stock_guard_trigger` (F3), `brain3_live_capacity_drops_dead_ground` (G1),
`brain3_wide_search_keeps_off_hostile_ground` (Q3'),
`brain3_defence_picks_the_nearest_hostile_soldier_near_home` (D1),
`brain3_bread_chain_trigger_and_order` (F4); `brain2_site_search_uses_the_preview_check` in
`construction_test.odin` also checks `brain3_find_far`;
the source scan covers `computer_brain3.odin`.

### Why the first brain v3 collapsed: ablation (seed 1, 180 minutes)

Each run switches rules off with `--ai brain3-<rules>`. Player 0 (Vikings) and the total score:

| Run | P0 alive / dead | P0 masters / tools | P1 alive | Eskimos alive | Brain v2 sites (p0) | Total |
|---|---|---|---|---|---|---|
| brain2 | 74 / 0 | 11 / 0 | 25 | 45 | 12 | 2600 |
| brain3 (first) | 20 / 7 | 11 / 9 | 26 | 45 | 3 | 2055 |
| brain3 without F1' | identical to brain3 (same hash): F1' changed nothing | | | | | 2055 |
| brain3 without P1 | 13 / 9 | 6 / 0 | 20 | 45 | 3 | 1829 |
| brain3 without W2/U1 sites | 14 / 8 | 5 / 0 | 18 | 35 | 3 | 1701 |
| brain3 without W1 | 80 / 0 | 12 / 0 | 50 | 45 | 12 | 3082 |
| brain3 without W1 and P1 | same as without W1 (P1 never fires without W1's trainees) | | | | | 3082 |

Seed 2 without W1: total 3178 (brain2 3252), player 0 80 alive, 0 tools.

**W1 is the cause.** Two mechanisms, read from the end-of-run house lists:
1. W1 put free men with the hunter and fisher rows on their lists into the woodworker, farmer and
   clay tents. Brain v2's L1 places a food house only while a free or detachable man has its trade,
   and a man in a building-material tent is not detachable (F2's rule). So F1 found no staff and
   placed 2 food sites instead of 6, and H1 (which waits for food capacity) no dwellings.
2. With a first guard (no food men into non-food tents while F1 wants food, 2 kept free), player 0
   still starved: W1 put a second hunter into the hunter's tent while the new fisher's tent stood
   empty, and it stayed 0/3 to the end (the 2 men left free were reserved builders). No birth
   happened in 180 minutes.

The fix is the food guard in the W1 row above. Without W1 the tribes grow but nobody earns a
certificate (no tools), so W1 stays, behind the guard.

### Brain v3 with the food guard against brain v2 (180 minutes)

`--ai brain3`: seed 1 `csv_hash=fd5d8f522cacc617`, seed 2 `a1e5b180520503e7`. The frozen hashes still
pass (no-op, brain0, brain1, brain2 seeds 1 and 2). "guard, all tribes" is the intermediate version
that still ran W1 for the tribes without unlock lines (`fcc3d9ab95f288a2` / `bd1f50299ec23086`).

| Player | Run | Alive s1 / s2 | Dead s1 / s2 | Food avg s1 / s2 | Masters s1 / s2 | Tools s1 / s2 | Shoes s1 / s2 | Idle s1 / s2 | Score s1 / s2 |
|---|---|---|---|---|---|---|---|---|---|
| 0 Vikings | brain2 | 74 / 80 | 0 / 0 | 5927 / 6333 | 11 / 12 | 0 / 0 | 0 / 0 | 37 / 50 | 857 / 949 |
| | brain3 first | 20 / 31 | 7 / 0 | 2686 / 3653 | 11 / 17 | 9 / 14 | 0 / 0 | 1 / 2 | 177 / 554 |
| | guard, all tribes | 33 / 60 | 0 / 1 | 4179 / 4581 | 16 / 32 | 15 / 31 | 17 / 30 | 3 / 11 | 583 / 1050 |
| | brain3 guard | 30 / 32 | 0 / 0 | 4198 / 4151 | 15 / 15 | 0 / 0 | 0 / 0 | 2 / 4 | 554 / 574 |
| 1 Vikings | brain2 | 25 / 62 | 2 / 1 | 3828 / 5735 | 8 / 10 | 0 / 0 | 0 / 0 | 6 / 33 | 344 / 771 |
| | brain3 first | 26 / 22 | 1 / 2 | 3704 / 4463 | 13 / 9 | 10 / 0 | 0 / 0 | 2 / 2 | 412 / 339 |
| | guard, all tribes | 27 / 45 | 1 / 0 | 3882 / 4714 | 13 / 20 | 0 / 18 | 0 / 26 | 2 / 9 | 474 / 798 |
| | brain3 guard | 27 / 59 | 2 / 0 | 4074 / 5082 | 14 / 25 | 0 / 26 | 0 / 37 | 2 / 13 | 447 / 1071 |
| 2 Mayans | brain2 | 28 / 32 | 3 / 3 | 3449 / 2937 | 7 / 8 | 5 / 4 | 0 / 0 | 0 / 2 | 358 / 365 |
| | brain3 guard | 27 / 30 | 4 / 5 | 2615 / 3131 | 7 / 8 | 5 / 4 | 0 / 0 | 0 / 2 | 321 / 313 |
| 3 Eskimos | brain2 | 45 / 45 | 0 / 0 | 4673 / 5229 | 5 / 5 | 1 / 1 | 0 / 0 | 19 / 19 | 664 / 663 |
| | guard, all tribes | 27 / 31 | 2 / 0 | 4313 / 3892 | 8 / 7 | 0 / 0 | 0 / 0 | 0 / 0 | 491 / 586 |
| | brain3 guard | 45 / 45 | 0 / 0 | 4657 / 5448 | 5 / 5 | 1 / 1 | 0 / 0 | 19 / 15 | 661 / 664 |
| 4 Native Am. | brain2 | 23 / 37 | 2 / 1 | 4190 / 4984 | 6 / 6 | 4 / 4 | 0 / 0 | 2 / 14 | 377 / 504 |
| | brain3 guard | 23 / 43 | 2 / 0 | 3838 / 4998 | 6 / 6 | 4 / 4 | 0 / 0 | 3 / 17 | 378 / 579 |

Total score (seed 1 / seed 2): brain2 **2600 / 3252**, brain3 first **2055 / 2234**, guard for all
tribes **2572 / 3326**, brain3 guard **2361 / 3201**. Deaths: brain2 7 / 5, brain3 guard 8 / 5.
Unlocks gained (build window rows from the chart) by player 0: 12 in both seeds; player 1 seed 2: 17.

What the guard fixed and what it did not:
- **No Viking starves** any more (player 0: 0 dead in both seeds, against 7), and the Eskimos keep
  their 45 (W1 is off for tribes without a chart). Their seed 2 fall to 23 was W1's.
- **Viking growth is still well below brain v2** in 3 of 4 Viking cells: player 0 ends at 30-33
  (brain v2: 74-80). The cause was brain v1's food-bar test, not dwellings: see "Growth" below (B3
  fixes it). Player 1 seed 2 is the exception (59, 0 dead, against 62).
- **The chain is chaotic.** Tools and shoes now appear (player 1 seed 2: 26 tools, 37 shoes; the
  all-tribes variant gave player 0 15-31 tools and 17-30 shoes), but the same rules give 0 in other
  cells: whether P1 finds a woodcutter / hunter master in a tent with a second worker at the moment
  the joiner's or shoemaker's house stands empty depends on the other tribes' play on the shared map.
- **Never happened in any guarded run:** an iron miner master (the miner house stays 0/3), so no
  smelter, toolsmith or weapon maker; no bakery or brewery built; T3 enrolled nobody; Q3 placed no
  barracks, recruited and kitted nobody (no beer, weapon or armour is made); W1's release never fired.

### Growth: brain v1's food-bar test held every birth (B3)

The guarded brain v3's Vikings stopped at 30 although food was not short (player 0, seed 1: 3 staffed
food houses = E1 capacity 45, stock rising 64 → 114, B1 held no birth). Traced from the end lines and
the CSV:
- Dwellings were not the limit: 5 women, 5 dwellings, 5 families, all homed; H1 had nothing to do.
- Brain v1 stopped *ordering* births: 8 births (7 boys, 1 girl), all before minute 36, `births_held=0`.
- Its F3 b needs an average food bar ≥ 50 %. Player 0's `food_avg` crossed below 5000 at minute 34-35,
  the last baby is at minute 35, and it never came back (4000-4800 to the end).
- Why the bar sits low: settlers eat only below 25 % and gain 20 points at a store or producer
  (50 with a pantry unit at home; docs/NEEDS.md, R4). W1 puts every man to work, so the working tribe
  settles near 40-45 %. Brain v2's tribes kept 37-50 idle men and their bar near 59 %.
- The table agrees: every Viking cell below 5000 food avg was stuck (brain v2's own player 1 seed 1 at
  25 too), every one above grew.
No girls are born, so no homeless women appear, so H1 builds no dwelling: dwellings were the symptom.

The fix is B3 (rule table): brain v3 keeps F3's stock test and drops the bar test. Measured alone
(seed 1 / 2): player 0 66 / 61 alive (was 30 / 32), 10 / 9 families, 45 / 40 births, 27-28 tools,
31-34 shoes; total 2975 / 3627 against brain v2's 2600 / 3252. The frozen brain v1 and brain v2 hashes
still match (the flag is off for them). That first B3 had no bar test at all; at 360 minutes (seed 2)
player 0 then starved 17, so the bar test is now 35 % instead of none. That did not cure the 360-minute
starvation (below): births had already stopped at minute 140 there, with the population flat at 44-46,
and the stock fell from 200 to 6 between minutes 180 and 360. Food production fails, not births.

### Brain v3 against brain v2 (final, Bone Valley, 180 minutes)

`--ai brain3` with B3 (35 % bar), U1's skip, P1's refill source, T3', Q3's barracks carrier, F3 and
L3', Q3's barracks before F1's gate and its 30 s recruit throttle, G1, Q3', Q4, D1 and F4 (round 5;
round-4 numbers, before D1 and F4, in brackets in the text below): seed 1 `csv_hash=c62db77860cb9c79`,
seed 2 `a37d7450bad01bbb`. Masters, tools and shoes are the CSV's end columns;
unlocks gained are the chart houses the build window offers at the end (the start menu offers none);
idle is the CSV's idle column. Brain v2 has no unlock counter (—).

| Player | Run | Alive s1 / s2 | Dead s1 / s2 | Food avg s1 / s2 | Masters s1 / s2 | Unlocks s1 / s2 | Tools s1 / s2 | Shoes s1 / s2 | Soldiers kitted | Idle s1 / s2 | Score s1 / s2 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 Vikings | brain2 | 74 / 80 | 0 / 0 | 5927 / 6333 | 11 / 12 | — | 0 / 0 | 0 / 0 | 0 / 0 | 37 / 50 | 857 / 949 |
| | brain3 | 81 / 60 | 1 / 1 | 4890 / 5353 | 36 / 16 | 18 / 17 | 34 / 14 | 47 / 30 | **7** / 0 | 16 / 27 | 1450 / 860 |
| 1 Vikings | brain2 | 25 / 62 | 2 / 1 | 3828 / 5735 | 8 / 10 | — | 0 / 0 | 0 / 0 | 0 / 0 | 6 / 33 | 344 / 771 |
| | brain3 | 44 / 60 | 1 / 1 | 5056 / 4720 | 12 / 25 | 15 / 16 | 0 / 28 | 24 / 0 | 0 / 0 | 8 / 16 | 638 / 913 |
| 2 Mayans | brain2 | 28 / 32 | 3 / 3 | 3449 / 2937 | 7 / 8 | — | 5 / 4 | 0 / 0 | 0 / 0 | 0 / 2 | 358 / 365 |
| | brain3 | 35 / 32 | 3 / 4 | 4105 / 2719 | 7 / 8 | — | 5 / 5 | 0 / 0 | 0 / 0 | 5 / 2 | 430 / 337 |
| 3 Eskimos | brain2 | 45 / 45 | 0 / 0 | 4673 / 5229 | 5 / 5 | — | 1 / 1 | 0 / 0 | 0 / 0 | 19 / 19 | 664 / 663 |
| | brain3 | 46 / 38 | 0 / 1 | 4808 / 5290 | 5 / 5 | — | 1 / 1 | 0 / 0 | 0 / 0 | 20 / 14 | 663 / 543 |
| 4 Native Am. | brain2 | 23 / 37 | 2 / 1 | 4190 / 4984 | 6 / 6 | — | 4 / 4 | 0 / 0 | 0 / 0 | 2 / 14 | 377 / 504 |
| | brain3 | 45 / 41 | 0 / 0 | 5634 / 5518 | 6 / 6 | — | 4 / 4 | 0 / 0 | 0 / 0 | 17 / 17 | 618 / 559 |

Total score (seed 1 / seed 2): brain2 **2600 / 3252**, brain3 **3799 / 3212** (round 4: 3666 / 3235).
**Player 0 kits 7 spearmen in his own barracks** (seed 1; Q3' placed it in the wider rings, 15
recruit orders). Player 1 seed 1 falls from 61 to 44 alive with no extra deaths [U: not traced]. Which
Viking kits varies run to run: before G1 and Q3' it was player 1 seed 1 (8, in his starting barracks),
in this run he builds no leather workshop. Intermediate versions on the way (seed 1 / 2): B3 alone
without a bar test 2975 / 3627; plus U1, P1 and Q3 3261 / 3198; plus T3' and the 35 % bar
3637 / 3085; plus Q3 before F1's gate and the throttle 3713 / 3170.

**Soldiers kitted.** Player 1 kits 8 spearmen in 180 minutes (seed 1) and 13-17 in 360 minutes
(seed 1, with and without F3): T3' put students through the shoemaker's course, a graduate opened the
leather workshop, a second one the spearmaker's workshop that the wooden toolmaker master (alone in
the joiner's tent) could not leave; the starting barracks got its carrier, which fetched spears and
leather armour, and Q3 armed the civilians it sent in (soldiers 7 → 15). Player 1 seed 2 builds
neither house (its U1 placed 1 path site). Since then Q3 places its barracks before F1's gate
(brain v2's F1 has already had the pass), and sends the next recruit only 30 s after the last
(`next_recruit`; it was every 5 s, 78 orders for 8 kitted). Player 0's missing barracks was traced
(debug print, since removed): stone was never short (39-48 all game) [O]; every anchor in brain v2's
rings 3-20 failed `player_view_check_place`. Q3' now searches rings 21-40 (`brain3_find_far`) when
the near rings fail: player 0 seed 1 places it and kits 6 (13 recruits). Q4 (a man with the stone
trade to the quarry) is in but never fired, since stone was never short.

Feed, train, equip per tribe (final brain v3, 180 minutes):
- **Vikings (players 0 and 1).** Feed: brain v2's F1 food houses, B3's births and F3; player 0
  ends at 60 / 60 (brain v2 74 / 80), player 1 at 59 / 46 (brain v2 25 / 62); 0-3 dead. Train: W1
  fills the tents, P1 and U1 open the chart, T3' sends students to the school (6-7 enrolled); 29-33
  masters for player 0 (brain v2: 11-12) and 15-21 unlocked houses (joiner, shoemaker, leather
  workshop, spearmaker, mill, potter, shepherd, smelter, cabinetmaker...). Equip: joiner's tent and
  shoemaker's house built and staffed in all four Viking cells (P1 may take a sole master when a free
  man refills his tent): 18-32 tools in all four, 28-38 shoes in three (player 1 seed 2: 0, its
  shoemaker's house is not built). Spearmen: player 1 seed 1 (above).
- **Mayans, Eskimos, Native Americans.** No build menu on Bone Valley and no chart lines, so brain v3
  is brain v2 for them apart from B3 (W1 is off without unlock lines). Feed and train are brain
  v0-v2's; equipment is only the start stock's tools.

Still wrong or never happens:
- **Player 0 starves at 360 minutes.** 360 minutes, alive / dead (seed 1; seed 2):

  | Player | brain2 | brain3 before G1 | brain3 round 4 (G1, Q3') | brain3 final (+ D1, F4) |
  |---|---|---|---|---|
  | 0 Vikings | 85 / 1; 80 / 0 | 31 / 31; 42 / 21 | 26 / 44 (6 kitted); 39 / 37 | 62 / 24 (15 kitted); 60 / 4 |
  | 1 Vikings | 23 / 4; 77 / 2 | 57 / 5 (13 kitted); 45 / 3 | 58 / 4; 63 / 2 | 45 / 3; 60 / 4 |
  | 2 Mayans | 18 / 13; 18 / 17 | 5 / 27; 23 / 15 | 13 / 27; 11 / 26 | 7 / 33; 11 / 25 |
  | 3 Eskimos | 45 / 0; 45 / 0 | 46 / 0; 46 / 1 | 46 / 0; 45 / 1 | 46 / 0; 44 / 2 |
  | 4 Native Am. | 23 / 2; 37 / 1 | 45 / 0; 45 / 0 | 45 / 0; 40 / 1 | 45 / 0; 45 / 0 |
  | Total score | 2313; 2781 | 1112; 1798 | 814; 1091 | 1386; 2021 |

  Round-4 player 0 dead by cause: seed 1 38 starved, 6 killed; seed 2 12 starved, 25 killed. Final:
  seed 1 21 starved, 3 killed (from minute 300; D1 gave 160 attack orders, and the Mayans lost 21
  killed); seed 2 4 starved, 0 killed (no Mayan soldier came near, D1 never fired; the Mayans
  starved instead, 25). Seed 2 built the bakery (`baker_house` 1/1 at the end); seed 1 placed the
  well's site (F4 placed 1 site) but no well or bakery stands at the end [U: not traced]. Ablations
  of D1 and F4 at 360 were not run, so how much of the change each gives is not measured.
  **The goal (brain v3 ≥ brain v2 on deaths at 360 minutes) is still not met** (24 and 4 dead
  against 1 and 0), though the gap shrank from 44 / 37.

  What was tried and measured on seed 2:
  - the 35 % bar: 40 / 11 (no bar test: 44 / 17);
  - F3 (one more food house when stock < 3 per head; it placed 2): 42 / 21, no better;
  - W1 leaving food tents at one worker (as under brain v2): worse already at 180 minutes (player 0
    57 alive, 17 dead), so it was taken out again.
  **Traced** (a temporary per-20-minute log of player 0's food houses: workers, food in stock, and
  whether the view still shows game within 15 / fish within 6 of each; removed after the trace), seed 2:
  - brain v3 builds 4 food tents (2 hunters, 2 fishers) and W1 fills them to 3/3 by minute 100. The
    hunters' game is gone from minute 40-100 (both hunters hold 0 food from then on); both fishers'
    fish is gone at minute 240; at 280 all four tents are 3/3 with nothing near and the stock falls
    from 88 (minute 220) to 6 (340).
  - From minute 100 on no site stands (sites=0): F1's planned capacity still counts the 4 dead tents
    (60 for 60 people), and every man works, so nobody free has a hunter's or fisher's trade for a new
    tent (brain v2's L1 staffing test).
  - brain v2 has 6 tents at 1/3 (new ones at 246,188, 246,152, 220,176), its hunters keep game near
    and every tent holds about 20 food at minute 260; stock 173 for 80 people.
  - A fix was tried and measured, and taken out: **F4**, detach the extra workers of a tent whose
    ground the view no longer shows, keep W1 out of it, and let F3 (moved before F1's gate) place a
    new tent where game or fish remain. It made things much worse: 360 minutes, player 0 15 / 45 dead
    (seed 1) and 21 / 42 (seed 2). The ground test flickers as animals move, W1 and brain v0 re-hire
    the detached men elsewhere (detached 115-235 times, filled 135-241), and F3 still placed only 2
    tents (no free man with a food trade when it looked) [I].
  So the cause is known: W1's 3/3 food tents exhaust the game and fish, and no new tent can be staffed
  because W1 has employed every man. The Mayans starve at 360 under brain v2 too (17 dead, seed 2).
  - **G1 built** (rule table): live capacity over tents with ground seen in the last 180 s, its own
    food placement, extra workers released from dead tents. W1's existing reserve (2 free men with a
    food trade while F1 wants no food, none taken while it does) now runs on the live count. Measured
    (360 minutes, player 0): 43 / 33 and 39 / 37 with G1 alone; the population at 180 minutes rose
    (75 / 60), but from minute 120 every anchor in brain v2's rings failed the resource test (houses
    stayed at 28 while idle men with the hunter trade waited), so G1 had nowhere to put a tent.
  - Tents in the wider rings (21-40, where game remained) gave the growth (player 0 67-82 at 180,
    no starvation then) but 12-30 men killed and a larger tribe that starved later: 17 / 77 and
    13 / 65 at 360. Keeping 25 cells off hostile houses and soldiers changed nothing (same seed 1
    hash), so the killers are not those [I]. Taken out. (Round 5 traced the killers: single Mayan
    soldiers inside player 0's village, D1's row in the rule table.)
  - **Round 5: F4, the bread chain** (rule table). The placement preview already refuses a well
    without ground water (No_Water), so F4 uses the normal site search; W2's supply test finds the
    bakery's flour and water once the mill and well stand.
- No iron miner master works the miner house to make ore, so no toolsmith, swordmaker or armourer;
  no brewery; W1's release never fired.
- Player 0's barracks: placed in seed 1 (Q3'), not in seed 2 (no kit house reached there; not traced
  [U]).
- Seed 1 runs ran at 0.17-0.34 game min/s under load before L3'; with L3' they run at 0.6-0.75
  (seed 2: 0.8-0.95).

## Brain v4 (`src/cultures/computer_brain4.odin`)

Brain v3 plus food-first staffing. It reads only its Player_View and acts only by Player_Commands
(the source scan covers `computer_brain4.odin`). Its values (30 s, 10 fed per food worker, 15 goods
of surplus) are policy, not game values.

**Re-measured brain v3 first.** On the current main (tribe trees, births, x16) brain v3 scores
3728 / 3925 (seed 1 / 2, `csv_hash` 9aaeb2e84fd4a6ad / dc4a7306ce2627e4), against 3799 / 3212 in
the table above. Since the tribe trees, the Mayans, Eskimos and Native Americans have menus and chart
lines on Bone Valley, so W1 now runs for them too (`filled` 46-88 for players 3 and 4); the "no
build menu" note in brain v3's section described the older engine.

**The bottleneck (player 1, seed 1, traced from the end print and the CSV).** Growth stops at 26
people from minute 40; the food stock is 0 from minute 80 and 3 starve by minute 180 (score 208).
11 men: 2 idle ones are brain v2's reserved builders (job 55, K1), 9 work: one hunter, one fisher,
one miller (no bakery, so no food from him), and one man each in the woodworker's, quarry, miner's,
joiner's tents and two in the HQ store, while the store holds 384 goods. The farmer's tent stands
0/3: P1 took its farmer to the mill (a goal house; `brain3_may_leave` let him go because the tent
had a second worker then). No man is ever free, so W1 (`filled=0`), F1 and brain v0 never add a
food worker, and births stop (4 in 180 minutes). Brain v3 without P1 (`--ai brain3-p1`) lifts
player 1 to 984 (total 4057), which confirmed the trace.

| Rule | What it does |
|---|---|
| V3 | Brain v3 runs first, unchanged apart from K4. |
| S4 food first | Every 30 s (`BRAIN4_FEED_PERIOD`) while food is short (stock under 3 a head, `BRAIN3_FOOD_STOCK_PER_HEAD`, and the workers of food houses with live ground, G1, at 10 settlers each, `BRAIN4_FED_PER_WORKER`, feed fewer than the settlers: `brain4_food_short`), the food house with live ground and a free place with the fewest workers gets one man: the nearest free man (not a reserved builder) with one of its trades on his list, else the nearest worker of a non-food workshop whose every output the store holds 15 of (`BRAIN4_SURPLUS`, `brain4_surplus_house`). Change Trade and Assign Workplace go out in the same turn. Ablation `s4`. |
| K4 | P1 never takes a man out of a food house (`Brain3_Memory.keep_food_men`, set only by brain v4, so brain v3's hash is unchanged). Ablation `k4`. |
| Ablation | `--ai brain4-s4` (any of `s4`, `k4`) runs brain v4 with those rules off. |

**First S4 churned.** The first version sent Change Trade and kept the Assign for a later turn (as
brain v3's W1 and P1 do). Change Trade takes effect at once and frees the man, so brain v0 (which
wants one worker in every workshop) sent him back to the workshop he had just left: 47-119 moves
and 1-59 arrivals per player, and the total fell to 3020 / 3373 (player 0 seed 1: 17 dead). With the
Assign in the same turn moves and arrivals match.

**K4 alone** (`brain4-s4`): 3551 / 3512, player 1 seed 1 still 253. P1 was one cause; the missing
food worker is the other.

### Brain v4 against brain v3 (Bone Valley, 180 minutes)

The brain's random generator takes `--seed` ORed with 1 (`computer_player_seed(seed, player) | 1`
in brain v1), so seeds 2 and 3, and 4 and 5, give the same game (same `csv_hash`). The distinct seeds
used are 1, 2, 4 and 6. Score / alive / dead at minute 180:

| Player | v3 s1 | v4 s1 | v3 s2 | v4 s2 | v3 s4 | v4 s4 | v3 s6 | v4 s6 |
|---|---|---|---|---|---|---|---|---|
| 0 Vikings | 1124 / 68 / 1 | 950 / 78 / 3 | 717 / 46 / 1 | 1163 / 75 / 2 | 1104 / 72 / 0 | 1018 / 56 / 3 | 962 / 59 / 1 | 1312 / 76 / 1 |
| 1 Vikings | 208 / 23 / 3 | 796 / 46 / 2 | 1034 / 78 / 2 | 800 / 47 / 1 | 726 / 45 / 2 | 679 / 42 / 2 | 680 / 45 / 2 | 672 / 39 / 2 |
| 2 Mayans | 373 / 29 / 5 | 430 / 31 / 2 | 439 / 30 / 2 | 367 / 28 / 5 | 390 / 28 / 3 | 457 / 30 / 2 | 415 / 30 / 3 | 414 / 30 / 3 |
| 3 Eskimos | 693 / 45 / 0 | 690 / 45 / 0 | 716 / 46 / 0 | 722 / 45 / 0 | 706 / 45 / 0 | 717 / 45 / 0 | 701 / 45 / 1 | 715 / 45 / 0 |
| 4 Native Am. | 1330 / 83 / 0 | 1333 / 81 / 0 | 1019 / 55 / 2 | 1081 / 59 / 1 | 687 / 33 / 2 | 632 / 32 / 2 | 1139 / 75 / 1 | 1263 / 70 / 0 |
| **Total** | **3728** | **4199** | **3925** | **4133** | **3613** | **3503** | **3897** | **4376** |

Mean total: brain v3 3791, brain v4 4053 (+7 %); brain v4 wins on seeds 1, 2 and 6 and loses on
seed 4 (−3 %). Brain v4 `csv_hash`: seed 1 da439b76d47b382f, seed 2 24182dc4544eec54, seed 4
7b1240f486f52141, seed 6 48245504d630612d. Single-player changes swing by hundreds between seeds
(player 1: +588 on seed 1, −234 on seed 2), so per-player differences under about 200 are noise.

**360 minutes** (seed 1 / seed 2), score / alive / dead:

| Player | brain v3 | brain v4 |
|---|---|---|
| 0 Vikings | −82 / 42 / 31; −258 / 20 / 27 | −461 / 36 / 45; 124 / 49 / 28 |
| 1 Vikings | 18 / 17 / 13; 901 / 77 / 3 | 664 / 45 / 5; 668 / 45 / 3 |
| 2 Mayans | −149 / 19 / 21; 136 / 30 / 15 | 72 / 26 / 13; −118 / 21 / 20 |
| 3 Eskimos | 569 / 45 / 0; 630 / 46 / 0 | 580 / 45 / 0; 648 / 45 / 0 |
| 4 Native Am. | 1151 / 83 / 0; 1065 / 78 / 6 | 825 / 74 / 7; 859 / 70 / 5 |
| **Total** | **1507; 2474** | **1680; 2181** |

At 360 minutes neither brain wins: player 0 starves under both (27-45 dead), because S4 can only
move men into food houses that still have game or fish, and G1 sees the ground run out. Brain v3's
360-minute totals on the older main were 1386 / 2021.

### Next bottleneck (from the data)

1. **Late starvation (player 0, 360 minutes).** The ground round brain v2's rings runs out; the bread
   chain (F4) is the food that does not need game or fish, but it starts late. Starting the farmer,
   mill, well and bakery while food is still plentiful, and staffing them through S4, is the next
   rule to try.
2. **Mayans: 19 soldiers, 7 men, 5 women.** Soldiers neither work nor marry, so the Mayans cannot
   grow or feed themselves; S4 moved 21-66 men there with only 3 food workers at the end (G1 releases
   them from dead tents again).
3. **Reserved builders while no site stands** (player 1: 2 of 11 men idle all game).

## Scripted computer players (`config/ai/default.per`, `src/cultures/computer_script*.odin`)

Selected with `--ai script` (or `script:PATH`). Like an AoE2 AI script: `(defconst ...)` and
`(defrule facts => actions)`, evaluated every game second in file order, with goals 1-32, timers 1-16,
strategic numbers (`set-sn`) and `disable-self`. A script that does not parse is refused with its
line. The engine side keeps the always-on services that need no rule: staffing, builders, homes,
soldiers' meals and sleep, beer, bonus points, merchant posts. It also gives each man one owner a
turn. The rules port brains v0-v4: food first, two build passes, the bread chain, the technology
path, barracks, defence and births; not their schools (below).

**No school: Change Trade (the user's rule).** The computer players build no school and send nobody
to one; higher level houses are staffed with the Change Trade order [O: the user: the bots should not
build schools, they should use the change job order to staff higher level buildings, i.e. a master
farmer is ordered to become a miller]. The `build-school` and `enroll-certificate` rules left
`default.per` and the staffing pass enrols nobody (the actions stay in the script language; the
brains v0-v3 keep their school rules; a school already on the map stands unused). `pioneer` staffs
every workshop that stands without workers and whose trades no free man has, not only the unlock
path's: an employed man with one of its trades on his Change Trade list (a master of the trade
below) gets Change Trade and Assign, from a house he may leave (`ai_may_leave`: it keeps another
worker, or another man can take his place). A house off the path takes nobody while it takes no one
now (dead ground) or none of its inputs is to be had outside the kit's chain, as `fill-places`. A
food house's man may climb too, and counts as the replacement of a lone master, when the house can
spare him (`ai_spare`; `keep-food-men` now 0): a free man can take his place, or it keeps as many men
as `feed` and `build-food` fill it to (its open places); a hunter's house lets one go only once it
has had more men than game for a while (`ai_crew_over`, the game in reach flickers as animals move).
The hunter master then becomes the shoemaker while the lone shoemaker master becomes the tanner, the
step a school's certificate once skipped. A man from a house that needs nobody after him goes first
(`ai_spare`: it keeps another worker, or a free man takes his place); a lone man goes only when
pioneer has such a man to send to the house he leaves (`ai_pioneer_man`). A kept house's man goes
when keep-staffed holds more men there than it wants. Masters now come only from work, so the
unlock path climbs as fast as men master their trades.

The first version moved men round in circles, 10836 pioneer orders in the nine verify33 games
against 844 [O: verify33, research/ai/verification_autoplay.md]. A lone man left for an empty house
on the strength of a man who could take either place, and pioneer then sent the lone man back to
the house he had left, not that man, every 5 seconds, while that man stayed in his full tent. And a
food house left one place short got a workshop's lone man from `feed` or `build-food`, often the one
pioneer had just taken out, and pioneer took him back [O: probe at 0344dbb, f_005 seed 1, f_010
seed 2, f_001 seed 1]. With the spare man first and the food rule, two lone men still went round
while the man counted on was a kept house's spare woodworker, whom pioneer did not take then [O:
probe, f_001 seed 1].

**Building materials.** In the build pass, a tribe without a woodcutter's hut builds one first,
then a stone collector's hut if it has none (`default.per`). Brains and script alike had relied on
the mission starting each tribe with them; the Inuit on Heirs of Vinland start with neither and with
no wood, and never set up a lumber trade [O: the user]. A tribe with no woodcutter's hut or site
places that site even before it can pay for it (`ai_first_wood_hut`): its builder brings fallen logs
from within 50 cells. On Heirs of Vinland their carriers' 40-cell reach holds one fallen tree (about
2 wood); the three trunks lie 41-47 cells from their store, and in a 30-minute run without this rule
the Inuit placed no site at all [O: autoplay, seed 1].

**The first mill when it is unlocked.** The user saw the computer players not queue their first mill
when the build window offered it [O: the user]. Three things held it back: every site waited until
the store held its materials (the Mayans on f_005 have the mill from the start and waited 31 minutes
for clay, wood and stone), the bread rules wanted it only once `bread-goal` was set, and the
technology path skipped it while food was wanted. Now a rule early in the build pass builds the mill
while he has none (`default.per`), and like the first woodcutter's hut its site is placed before it
can be paid for (`ai_first_mill`): its builders wait for the materials. Where trees stand on its best
spot it is reserved first and the site follows once they are cleared. On f_005 (seed 1, 90 minutes)
each tribe reserved or placed its mill within a minute of the window offering it; before, the Mayans
waited 35 minutes and the Inuit 8 [O: autoplay]. Untested in a real game.

**The next warrior** (`pursue-kit`, `ai_pursue_kit`) [O: the user: "the bot should decide what
warrior it wants to recruit next and focus on producing the required goods"]. While food is not
short, he decides which rank-I warrior he trains next, barracks or not (build-barracks waits for a
kit workshop, which this rule builds; the Vikings and the Inuit on Heirs of Vinland start without
a barracks). His army mixes the three kinds without an even split [O: the user: "i didn't want the
bot to create only one type of fighter", "i don't want perfect balance either", and chose a
weighted random draw]: the warrior is drawn from his own generator (`ai_roll`, seeded per player),
each kit weighted by `SCRIPT_KIT_SHARES` (spearman 40, archer 25, swordsman 35 [A]), among the kits
within reach (spearman: spear and leather armour; archer: bow and tunic; swordsman: sword and iron
armour; out of reach: a good of it at 9 steps by `ai_kit_good_steps`: held 0, made by a staffed
house 1, a house without workers or a site 2, in the build window 3, unlocked by a master 4, else
9; or a good whose chain breaks further back, `ai_kit_reachable`: followed back as pursue-kit
would, every house of it must stand, be built (the materials its sites lack held or within reach)
or be offered (the materials it cannot be paid for within reach), or be locked with the first
master not yet made learning at a trade house itself within reach, and every good it takes in, food
and water aside, must be held or within reach the same way [O: in the user's game every player drew the swordsman again and again
while his sword workshop's master had no trade house to learn in, step Blocked]; a master's trade
house may itself be locked, and then its own master's is followed, as deep as `SCRIPT_KIT_DEPTH`:
the leather workshop behind the shoemaker master, his workshop behind the hunter master [O:
verification runs f_005, the Vikings' kits all sat two locks deep and counted as out of reach all
game]; a good met again on its own way back holds none of it and is a loop, out of reach: the
hunter's tent costs the pelt it would bring, the f_001 garrison drew every kit through that loop
[O: verify9, 127 draws, `docs/research/ai/kit_chains_verify9.md`]; a good already found within
reach on another branch stays within reach, wood for both the smelter and the sword workshop; the
first wood gatherer's site needs no wood, its builders bring fallen logs) and not set aside; kits
already in stock (`SCRIPT_KIT_BUFFER`, 3 full kits held [A], `ai_kit_stocked`; only while a
barracks has its carrier, since without one the kits held arm nobody) are drawn only
when every kit within reach is, since their barracks waits for recruits, not goods [O: verify9,
barracks ended with 13-25 full kits of the warrior pursue-kit still chased, freeing workshops' men
for it]; with all of those set aside, among those within reach; with none within reach, none (see
below). While the warrior decided on is in stock, nothing is made for him and pursue-kit keeps no
house (step `Stocked`); he stays decided on, so arm-recruits arms with his kit, and the wait is no
stall. He keeps
that choice until a recruit is armed with it; arm-recruits arms with it whenever the barracks holds
it. A kit that does not move on for `SCRIPT_KIT_STUCK` (300 s [A]) is set aside for
`SCRIPT_KIT_ASIDE` (900 s [A]) and another drawn [O: the Vikings chased leather armour for hours
with no huntsman left, the rabbit spawner off, while 89 iron ore waited]. It moves on with an order
toward it, more of its scarcer good than ever since it was drawn (a good a carrier takes out of one
house and sets down in another is no more), or a pass that ends at a staffed house of the chain
that takes goods in, food and water aside, and holds one of them (it works them, or its man learns
the trade whose master unlocks a house of the chain); a pass that ends at a gatherer (huntsman,
miner: no goods in) does not, since it stops there only while none of his good is left anywhere,
nor one at a house holding none of its inputs (`ai_kit_moving`) [O: autoplay f_005 seed 1, 240
min, with the scarcer good alone counting: 12 to 25 warriors set aside a player while their
workshops worked]. Time the rule does not run (food short: a gap of more than `SCRIPT_KIT_PAUSE`,
30 s, between its passes, which come every 5 s) is no stall. Every staff tick he takes one step for the scarcer good of the
kit, else the other: the house that makes it gets a man (`keep-staffed` under a ladder of its own;
where it finds none, the man with the trade from a workshop that makes no food, no building
material and no good of the kit, `ai_kit_worker`: the shoemaker master for the leather workshop),
or is built (searched for out to the far rings), or, while the window does not offer it, the house
where the master who unlocks it works is pursued the same way (a shoemaker for the leather
workshop). A standing house's missing inputs (pelts for the leather workshop and the shoemaker,
iron and wood for the armourer) are followed back, up to `SCRIPT_KIT_DEPTH` (5) links, and so are
the building materials a house of the chain cannot be paid for: their gatherer takes his full crew,
and once every house of his row is full and none is being built, another goes up. Shoes are no
kit [O: the user: "shoes are not required for warriors"]: the shoemaker's workshop is worked only
while its master still has to unlock the leather workshop; after that pursue-kit keeps it no longer
(`ai_kit_release`: a kept house that makes nothing the kit's chain needs, `ai_kit_chain`, is
released), and while a kit workshop has none of an input, a workshop outside the chain that uses
the same good (the shoemaker's pelts) gives up its worker, then its carrier, who would go on
fetching the good into the empty house (`ai_kit_free_input`, step `Freed`).
`fill-places` and the script's own staffing pass (`ai_staff`) leave a workshop none of whose inputs
is to be had (`ai_inputs_gone`), so the man is not sent back [O: verification runs, f_005 and
f_010: `ai_staff` refilled the freed house every pass, one to one with pursue-kit's frees]; and a
pass whose only order was such a free is no step toward the kit for the stall clock. With no kit
within reach he decides none and waits (`target=none`, step `Blocked`), drawing again each pass.
When every man he has is a soldier, no kit is within reach (a rank-I kit goes to a man who is no
soldier) [O: verification runs, f_001 player 1, a garrison with no civilians, drew every kit about
42 times a game until the loop rule and this test].

The man of a food house whose ground is dead (no game or fish seen for the ground memory,
`ai_dead_food`) may go where a workshop's man may: `ai_may_leave` lets him leave and counts him as
a replacement, keep-staffed and `ai_kit_worker` take him, and `ai_anyone_for` counts a live food
house's man as able only where `pioneer` takes him (above; with `keep-food-men` 1 not at all, as
when `certificate-wanted` trained another master instead) [O: verification runs, f_001/f_005/f_010 seeds 1-3, 300 min: before 104 of 126 stalls at
an unstaffed chain house a hunter's tent with dead ground held one man for hours, often the only
one with the trade; f_010 seed 1, the Vikings' only hunter master kept the shoemaker's and
shepherd's houses empty for three hours while 29 men stood free]. `ai_kit_worker` takes no man from
a house the kit's chain needs (its goods or a master's trade) [O: one man went back and forth
between the joiner's tent and the shoemaker's workshop]. A row's affordability counts only the
materials it takes: a material the sites owe that the row does not take was a shortfall before,
and one site owing clay that could not be had froze every build [O: f_010 seeds 1-3, player 2 from
minute 9]. The rule runs
while food is wanted (`food-wanted` stayed true for whole games on Heirs of Vinland and held the
unlock path back [O: autoplay f_005 seed 1]); only `food-short` stops it. It replaces the rule that
kept one man in every weapon and armour workshop. `--trace-sites` prints each player's `kit:` line
(target, step, house) and the API's `/player/N` its `kit` object. What it cannot fix: a trade
nobody can take (the Native Americans' iron miner needs a clay-worker master), pelts once every
huntsman's ground is dead (tents cost a pelt too), and a forest cut out.

**Soldiers: recruits, ranks and towers.** The original's computer player never trains soldiers;
ours does, by the human's commands. Only a joiner master may become a spearmaker, so
the spear workshop tops the wood ladder (woodcutter, joiner, spearmaker). arm-recruits arms a
civilian inside with the first full rank-I kit and puts him on the kit list. It sends recruits one
at a time (`ai_recruit_for`): a free civilian (job 0), else a free man, no builder, with a trade that
no house of his wants a man for and no site of his is being built for and, while food is wanted, no
food trade; the barracks takes any man who is no
soldier and no carrier [O: verify9, idle huntsmen and smiths stood beside 20-40 full kits;
docs/research/ai/kit_chains_verify9.md]. A recruit on his way or inside waiting is no longer free
(`ai_recruit`, the barracks errand), so no staffing rule takes him and he is not ordered again; no
second recruit goes while one walks; one inside a barracks with no full kit left is sent out [O:
verify10, 894 recruit orders went to 457 men, 43 taken on the way]. A recruit, drafted ones too,
is on no errand and fed and rested to `SCRIPT_RECRUIT_FIT` (30 % [A]) (`ai_recruit_fit`). Below the
needs lines (25 %) a man walks out of the barracks as he arrives (`task_barracks_stay`), and an order
breaks off his meal or his sleep [O: autoplay f_010 seed 2 and f_005 seed 1, 252 recruit orders:
110 sent a man already below a line, 84 broke off a meal, a sleep or fetching gear; one man got
63 orders, every 30 s as he set out to eat, until his food and sleep reached 0]. The bar is low on
purpose: at 50 % (verify14) one who sleeps outdoors, waking at about 35 %, was never sent, and
f_010 seed 2 player 1 armed 1 man instead of 9. Each turn `ai_beer`
gives a soldier on the list beer if he is short, raises him a rank when the barracks holds two gold
(`ai_promotion`), and sends him out. It sends the nearest idle soldier in for beer, or for a rank when
the gold is there. A soldier left inside with no kit is sent out. The barracks gets its carrier also
when gold is made and a soldier could rise (`ai_gold_for_ranks`). Food holds the carrier, and the
draft, back only while the food places waiting would take every free man (`ai_food_holds_free_men`):
an empty food house counts only when `staff-empty-food` can send a man to it (`ai_food_staffer`),
and `staff-empty-food` now sends the nearest free man with the trade itself instead of leaving him
to `fill-places`, which waits while a food house stands empty [O: the user: "a carrier is not being
assigned to the vikings' barracks"; their berry collector's house stood empty beside 6-14 free men,
and a bakery site whose builders waited for materials counted too]. `ai_station` sends each idle, fed
archer into the nearest finished tower or headquarters whose trades list his job and that has room.
On f_005 (seed 1, 180 minutes) against the run before: score 4748 → 5028, alive 40/80/40/46/64 →
44/80/53/46/70, no one starved. The spear workshops were staffed (36-53 spears made where there
were none). Player 4 armed 6 recruits. Player 1's barracks holds 34 spears but no leather armour.
13 archers went into towers and headquarters. No promotion happened at first: the Mayans hold 10-15
gold, but every man worked and a food house always waited, so their barracks never got a carrier
[O: autoplay, debug print]. Now when the barracks has no free man and gold is there for a rank, it
takes the worker of a non-food workshop he may leave (`ai_barracks_carrier_from_work`). Only for gold:
also doing it for a kit carrier cost players 0 and 4 about a fifth of their people on seeds 2 and 3.
With it the Mayans promoted 4-6 soldiers per run (seeds 1-3), and their soldiers at rank III (the
highest) went from 2 to 4.

Still their barracks' gold grew to 59 by minute 240 with 14 soldiers at rank I. The trace
(`--trace-sites`, `promote:`) showed why: 7 were rank-I archers stationed in towers, which the
promotion skipped, and the other 7 stayed between 30 and 49 % food, under the 50 % kit fitness, since
they eat below 30 % and a meal brings them to about 50 % [O: autoplay f_005 seed 1]. Now a barracks
sends for as many soldiers at once as its gold raises a rank (each on his way counts for 2 gold),
one for beer alone; a soldier goes when he would not stop at once to eat or sleep (`ai_rank_fit`:
food 30 %, sleep 25 %), the free ones first, then a stationed archer, who leaves his tower for the
barracks and is stationed again after. `ai_station` keeps a promotable archer out of the towers
while a barracks holds gold for him. On the same run the gold stays at 0-3, the Mayans promote 34
times instead of 6, and all 19 of their soldiers end at rank III (5 before) [O: autoplay].

**New adults to the army (the user's rule).** A boy who grows up (a civilian, job 0) while the
staffed food houses feed one more than the people and births ordered (`ai_feeds_more`, the
birth-capacity fact) and no food house waits for staff is sent to a barracks with a carrier that
holds more full kits than recruits inside or on their way (`ai_draft`, at the top of each turn,
before any staffing rule sees him), once he is fit (`ai_recruit_fit`, as for arm-recruits).
Otherwise, or after 60 s (`SCRIPT_DRAFT_WAIT` [A]), he is left
to the staffing rules. Autoplay prints `drafted`. On f_005, f_009 and f_010 (seed 1, 240 minutes) it
drafted only on f_010 player 4 (9 men), who armed 10 recruits as before: the kits, not the men,
were short. The births trace (`--trace-sites`, `births:`) shows why the rule rarely fires: births
stop because the staffed capacity (15 for a food house's first worker, 5 for each other) is at or
below the people while the food stock keeps rising (f_010 player 2, the one with about 19 kits:
capacity 25 for 40 people, food stored 98 → 200 over the game), and at the population limit of 80
(f_005 player 1, f_010 player 4) [O: autoplay].

So, the user's rule, the food also feeds one more person while his food stock is rising (the bread
chain's measured trend, `ai_bread_sample`), holds 2 food a head (`SCRIPT_TREND_RESERVE` [A]) and no
birth is ordered yet (`ai_feeds_more`, used by birth-capacity and the draft). Without the reserve,
f_009 player 2 grew from 29 to 60 on a stock of 10-64 that then fell, and 11 starved. With it (seed
1, 240 minutes, truce until 30 soldiers), against the estimate alone: f_005 score 5241 → 6916, every
player at the population limit (80-84), none starved; f_009 2429 → 3534, alive 142 → 269, starved 7
→ 2 (player 2 ends with 8 starving); f_010: player 2 drafted and armed enough to reach 30 soldiers
at 73:42, the truce ended and the war killed 90 (player 0 lost 30) [O: autoplay]. Soldiers still
come mostly from the maps' start: kits stay short elsewhere (armour, stone, the barracks' carrier).

**No people limit (the user's decision).** give-births no longer asks `population <
population-limit` (80 in `config/ai/default.per`, the original's UnitLimit default,
docs/research/ai/computer_player.md); only the food holds births back (food-healthy,
birth-capacity). At 80 the kit-heavy players had full kits in their barracks and no man to arm, and
a death was the only way to a birth (docs/research/ai/kit_chains_verify9.md). verify16 against
verify15 (9 games, 300 minutes) [O: autoplay]:
- People 2642 → 4609; grown players ended at 104-225 (up to 84 before).
- Warriors armed 409 → 664 (spear / archer / sword 277 / 91 / 41 → 390 / 182 / 92). Full kits
  left in barracks 337 → 25: goods, not men, are now the limit.
- Starved 8 → 6. Starving at the end 12 → 11. Average food bar of the grown players 52 % → 66 %;
  food stored 13266 → 10207.
- Killed 164 → 391: more soldiers on every side. f_010's player 2, which the mission arms from
  nothing, lost the most (f_010 seed 1: 68 → 55 alive).
- Score 43096 → 53651. The f_005 games ran at 0.87-1.04 game minutes a second (about 1.0 before).
Brain v1 keeps its own copy of the limit (`BRAIN1_POPULATION_LIMIT`), as the original's rule.

**Peace treaty and attacks (the user's rule).** The original's computer player attacks only where
the mission gives it AI Attack tasks (research/ai/computer_player.md §5.3); the user asked instead for
a 30-minute peace treaty after which the computer players attack each other when they believe they
are strong enough. The treaty is the game's, for every player (docs/COMBAT.md "Peace treaty"); the
`attack` action (every 3 s, `default.per`) does nothing while it holds (`view.peace`). After it, every 10 s, his fit free soldiers on the map (not in a
house, no errand, food and rest at least half) except the `defend-keep` (2) nearest home form an army
if there are `attack-min` (4) of them. A soldier in no army is sent to eat, then to sleep, until both
are at half (`ai_soldier_needs`, `SCRIPT_KIT_FIT`); the more urgent need first (food under 30 %,
sleep under 25 %). Sent only below those lower lines, a soldier, who has no home and eats at a store
(+20 % a meal, docs/NEEDS.md), never reached half, and no army formed [O: the user saw the Mayans,
24 soldiers to the others' 1-16, never attack; at 655:07 none of their 17 soldiers on the map had
half their food, all stood at 31-48 %]. Its strength is their ranks summed (I = 1, II = 2, III = 3;
the tribes' warriors 1) [A]. For each other player who is not a friend (his own attitude below 70, so
the mission's alliances hold) and has a house he can see, the defence he can see is that player's
soldiers by rank (their look shows it) within 25 cells of the house the army would go for, plus the
archers stationed in his towers and headquarters there, by rank at `guard-bonus` (200) percent:
a tower does no harm by itself, but its archers shoot from where they cannot be hit (the user's
rule; the original leaves them on the map at the door, so they are seen) [A]. Counting a player's
whole army instead left every army on f_010 too weak to set out (7 against 13-30). The army goes
for the weakest player it is
`attack-ratio` (150) percent as strong as, nearer first on a tie.

**Getting ready (the user's rule).** The army does not set out at once [O: the user: the bot sends
every warrior it is going to send on an attack to sleep; once they wake up at 100 % sleep, they go to
eat; once everyone has been over 85 % food, the attack can be launched; they only have to reach
those one after the other, not stay there] (`ai_war_prepare`). Every soldier of the army is sent to
sleep, however rested. Once he has been seen asleep and is awake again with full sleep (a soldier's
nap on the ground fills it, docs/NEEDS.md; full counts from 99 %, as one needs tick of 15 s takes
100 % to 99 % [A]), he goes to eat, meal after meal (+20 % each), each meal ordered at the door of
the nearest store or food house holding food (the food search from where he stands reaches only so
far: on f_010 player 2 held 62-74 food for 15-22 meals, but 2-4 of its soldiers stood 54-55 cells
from it [O: probe]), until his food is over
85 %; one already over 85 % after his nap eats nothing. He then counts as ready though his bars fall
while the others finish. A nap or meal that has not begun 6 s after it was ordered is ordered again
[A]. The idle soldiers' needs rule leaves the army's men alone meanwhile. No attack the food cannot
feed [O: the user: if there is not enough food to feed the army, they should not go on the attack]:
the army is not formed when the store meals (+20 % each) that take each of its soldiers over 85 %
come to more than the food in his stores and food houses (homes' pantries are the families'); an
army getting ready is called off when that comes true, and when not all are ready after 240 s [A]. After a call-off the next army waits 2
minutes. Once every soldier is ready, the army picks its target again and declares war; with fewer
than `attack-min` (two at least) or no player it is strong enough for, it breaks up where it stands.
The next army sends its soldiers to sleep again.
Picking soldiers at 90 % instead and keeping idle soldiers there (verify28) formed fewer armies and
lost score against setting out at 50 %; eating to 100 % (verify29) sent soldiers at 93-98 % to eat,
2-7 points a meal, while 20-30 of them waited on one store holding 8-14 food, and the f_001
garrison ate its whole stock and starved. With the 85 % line (verify30, against verify27 with no
getting ready): score 43086 → 45424, warriors armed 605 → 647, houses lost 364 → 286, the
garrison starved no one; an army took 56 s on average to get ready. With the food rule (verify32),
the f_001 garrison stopped attacking once its food ran out; elsewhere armies were held back 5 times
(research/ai/verification_autoplay.md).

Before attacking a player he is not
already hostile to, he declares war (`Command_Declare_War`: his own attitude falls to 30, as the
original does at 0x45f640). The army moves as one, and goes first only for what can hurt it (the
user's rule): the target's soldiers (or any hostile one) and his houses with archers in them, never
his other people; his other houses only once his defenders are gone (below). A player with nothing
of the kind near the house it would go for is the weakest target of all: the army finds no defender
there and tears his base down (below). On equal defence the player with more houses standing goes
first, then the nearer [A] (`ai_war_target`). Before, such a player was not attacked at all unless
an army had already beaten his defenders: in the user's game on f_005 the Mayans, with 38 soldiers
after the treaty, sent armies only to the two Native tribes, never to the Vikings, who had no
soldier near the house an army would go for [O: the game-state API; how the Mayans came to count
the second Native tribe as beaten was not seen, U]. The march follows the walking way to the goal, the nearest such target within 25
cells of that house (a house's door, `ai_house_goal`): the walking distances are flooded from the
open cell nearest the goal (again for a new goal or every 60 s). The army first gathers at the soldier nearest its middle; once two thirds of it stand within
4 cells of the rally point, or after 60 s for the slowest, the next rally point is the cell within 12
cells of that soldier that is fewest steps from the goal [A] (`ai_war_march`). When no soldier can
walk to the goal, the army goes home and that player is left alone for 10 minutes [A]. When one is
within 18 cells of the army's middle (the Attack task's reach), each soldier attacks the nearest of
the target's soldiers there, else the nearest house with archers (`ai_war_fight`), and afterwards it
gathers again. An order is given again only when its target changes, it was refused, or it ended on
its own (the view shows whether a soldier is still on an attack, `fighting`; a walk counts as ended
when he was found not moving on two looks, 6 s). A soldier who goes hungry or tired, enters a house,
takes another order, or whose order ended or was refused more than 5 times for the same target or
rally point [A] leaves the army. At half its starting strength, or with one man, the army falls back
home and the next waits 2 minutes [A]. When nothing that can hurt it is left there, it tears the
base down (below), and goes home once none of the target's houses is left.
The first version aimed its rally points along a straight line and counted a refused order as new,
so a soldier whose walk was refused was sent again every 3 s for ever, each time with a path search
over the whole map: in the user's game on f_005 an army of 16 stood gathered at its base from minute
33 to past minute 138 without an attack while the game slowed [O: the game-state API]; in autoplay
f_010 an Inuit army's walks were refused 264 times of 280. On f_005 (seed 1, 140 minutes) the army of
17 now marches from its base to the Inuit by minute 36 with 2 walks refused, and attacks [O: autoplay].

**Then the whole base (the user's rule).** Once an army has destroyed the defenders, it tears down
the enemy's whole base [O: the user: if an attack destroys all the defending soldiers, the attackers
should start destroying the whole enemy base]. When nothing that can hurt it is left near the army or
near the house it went for, it kills his people and goes for every house of the target, sites too
(`ai_war_raze`): each soldier attacks the nearest of the target's adults within 18 cells of the
army's middle (children cannot be struck, combat.yaml `targets.children`, 0x415b8c), else the
target's house nearest him there; with none there the army marches to the door of the house nearest
its middle, passing over a house none of it can walk to for the next (`no_way`, for that army), and
with no house left to the nearest of his people [O: the user, asked whether armies should kill
civilians so a faction can be eliminated: yes]. While his defenders stand his people are left alone,
as before. A soldier of his who comes near, or a manned tower, is fought first. The army goes home
once nothing of his is left, or none of it can be walked to (that player is then left alone 10
minutes), or when it falls back as before: soldiers who go hungry or tired leave it. A player with
people on the map and no house left is still a target (the defence counted round the nearest of
them); one with houses and nobody on the map (all dead) is none. A player is eliminated once nobody
of his is left (needs_world.odin, 0x41b92d); his children grow up before they can be killed.
- verify36 against verify35: players wiped out 0 → 17 of 36, killed 520 → 1997, people 3649 →
  1509, houses lost 1501 → 707 (fewer were rebuilt), soldiers 496 → 341, score -6717 → -38730. On
  f_005 seed 1 the Mayans were the only tribe left at minute 300; on f_010 seeds 1 and 3 the Mayans
  and at most one Viking [O: research/ai/verification_autoplay.md]. The original's Attack task hits a
hostile house at its task cell before creatures [V 0x4608b9, research/ai/computer_player.md §5.4].
- **The march to a house.** Its walking distances were flooded from the house's own cell, which no
  one stands on, and the flood never left it: every army whose defenders were gone and that had to
  walk to the next house went home at once, and that player was left alone 10 minutes. In probe runs
  of f_005 and f_010 (seeds 1-3, 300 minutes) that ended 123 armies, the goal a blocked cell each
  time and the house's door open in 121; 38 marches to a defender or a manned house failed the same
  way; 15 armies were beaten. In the user's game the Mayans sent 35 armies by minute 597; of those
  watched each second, 5 (armies 18, 19, 32, 33 and 34) went home within a few seconds of setting out,
  with no attack order given [O: probe and the game-state API,
  research/ai/verification_autoplay.md, verify35]. The flood now starts at the open cell nearest
  the goal, and a house's goal is its door.
- verify35 against verify33 (both with this and the defenceless rule above): houses lost 295 →
  1501, attack orders 7593 → 23524, armies 209 → 76 (each stays out tearing houses down), killed
  536 → 520, people 4065 → 3649, warriors armed 528 → 512, score 38270 → -6717. Nobody was wiped
  out: his people were still spared then, so a player who lost his base rebuilt it, and 13 of 36 player-games
  lost 60-167 houses [O: research/ai/verification_autoplay.md].
- verify27 against verify26 (f_001/f_005/f_010 x seeds 1-3, 300 minutes): houses lost (demolitions
  included) 163 → 364,
  attack orders 3548 → 9810, armies 232 → 331, killed 541 → 493, people 4583 → 4313, warriors
  armed 708 → 605, score 53364 → 43086. No player was wiped out: the armies left as their soldiers
  went hungry or tired.
  - f_010 seed 3: player 2's two armies (minutes 124-157) took 37 of player 0's houses and his
    store twice. He rebuilt it both times ("A lost store is rebuilt"); his people fell 194 → 98,
    his warriors 48 → 9. Player 2 sent no army after minute 157.
  - f_001 seed 1: player 1, the garrison with no civilians, took 44 of player 0's houses and 3
    of his 4 stores; player 0's people 102 → 52, warriors 58 → 11.
  - f_005: player 0 lost 47 houses in seed 2 and 20 in seed 3 (4-6 before).
  [O: research/ai/verification_autoplay.md]
- Unit test `script_an_army_that_beat_the_defenders_tears_the_base_down`: the man and the child by
  the army are left alone while the defender stands; he falls, the army kills the man (never the
  child), then attacks the nearest house, then the next, goes home with none left, and the next army
  goes for that player with no defence; a player with no defence and more houses, though farther,
  goes first; one with a woman left and no house is still a target, one with a house and nobody on
  the map is none. `script_an_army_walks_to_a_door_and_passes_over_a_house_out_of_reach`: on a map, the army
  passes over a house rock closes in and walks to the other's door.

**Every defender, those in towers too (the user's rule).** An attack is meant to kill all the
defenders, the archers inside towers included. A soldier who leaves the army on the enemy's ground
(not inside, eating or sleeping) is sent home at once; before, he stayed there with no order. And
each turn, any soldier of his on the map who is not in the army or given an order, with a hostile
house manned by archers within 18 cells (`SCRIPT_STORM_REACH` [A], the rank-III archer's reach) and
no hostile soldier within it, attacks the nearest such house (`ai_storm_towers`, not again for 10 s
if refused, `SCRIPT_STORM_RETRY` [A]); a falling house puts its archers out, where they can be fought.
His own search finds only soldiers and archers inside cannot be struck, so before this they stood and
were shot: in the user's game on f_005 the Native Americans' army won its war on the Inuit, was sent
home, and on the way killed the Mayan soldiers outside, then stood by a Mayan tower with 2 archers
until all were dead [O: the game-state API, a watch of soldiers within 12 cells of manned towers].
Autoplay prints `stormed`, the API `script.stormed`.
The engine's own targeting spares the harmless as well (docs/COMBAT.md, `spare_harmless`). Defend,
beer, promotion and stationing leave an army's soldiers alone. On f_010 (seed 1, 240 minutes, truce
until 30 soldiers, ended at 77:37) against the armies before: killed 90 → 37, the killed now the
soldiers the losers had (player 0: 8 of his 8, player 1: 7 of 8); houses lost by players 0 and 1
31 and 21 → 4 and 6 (demolitions included); player 0 alive 36 → 83; score 1449 → 4776. Player 2
sent 15 armies, 13 of which fell back [O: autoplay].
`script_attack_waits_out_the_treaty_and_picks_a_weaker_enemy` covers the treaty, a friend left
alone, the weaker target, the war declaration, no repeated orders and the retreat. On f_005 (180
minutes, seeds 1-3) nobody is killed before minute 30; the first kill comes at minute 38 every time.
The Indians (2-4 armies) and the Mayans (1) go for the Vikings of player 0, who are hostile to them by
the mission's diplomacy and never have a soldier. By minute 180 player 0 has lost 24-36 houses and
1-3 people killed, and keeps 20-22 alive (40-61 without war). Player 1 declares war once in seeds 1
and 2 and sends a small army. The total score falls from 4748-5604 to 3303-3806, almost all of it
player 0's loss [O: autoplay].

### The bread chain from the start, scaled to what the tribe eats

The user wants the bread chain first: "Since the bakery is the only unlimited food source, the bot
should prioritize getting this production chain up and running as fast as possible", with as many
bakeries, mills and farms as the tribe eats [O: the user].

**Where the time went** (f_005, seeds 1 and 2, before the change) [O: autoplay timeline]: the
`bread-goal` waited for 40 settlers or dead hunting ground, so most tribes built and staffed their
farm late (the Vikings' farm stood empty 10 minutes; one Native American tribe placed its farm after
60 minutes). Each step then waits for a master of the step below: a farmer master about 2-5 minutes
after the farm is staffed, a miller master 8-12 minutes after the mill. One Native American tribe
placed its bakery 31 minutes after it was offered. Most tribes had their first bread after 50
minutes or more.

**Now:**
- `bread-goal` is set at the start (`default.per`), so the farm is built and kept staffed (3 men)
  at once, and the farm, mill, bakery and well rules come before the food tents in the build pass.
- The first mill, bakery and well are placed as soon as the build window offers them, before they
  can be paid for (`ai_first_mill`).
- `scale-bread` (`ai_scale_bread`) grows the chain from the trend of the tribe's total stocks of
  food, flour and grain (all its houses, pantries included) [O: the user: "use the trend in the total
  stock of a grain/flour/food to decide if a new building of a certain type needs to be built"].
  Every 120 s (`SCRIPT_BREAD_WINDOW`) it takes each stock's change per minute, averaged with the trend
  before, and which inputs each workshop lacked a whole unit of in at least half its samples
  (`SCRIPT_BREAD_SHORT_PERCENT`). Grain runs low (with a mill standing) and flour runs low when the
  stock falls and would be gone within 30 minutes (`SCRIPT_BREAD_RUNOUT`), or when it is under one a
  house and most houses taking it lacked it (a stock held at 0 has no trend). Food runs low while its
  stock does not rise. One house a pass, highest step first: a farm for grain (once every farm has
  its men), a mill for flour, then for food a well when most bakeries lack water and there are fewer
  wells than bakeries, else a bakery. Nothing while a chain house stands unstaffed, a chain site or
  reservation stands, or within 360 s of the last one (`SCRIPT_BREAD_SETTLE`). All these values are
  guesses (docs/TO_MEASURE.md).
- Before 2026-11-29 the trigger was the food baked against the food eaten (food made minus the
  stock's change). A first trend version built a bakery only when the food stock would run out
  within 30 minutes: births wait for a healthy stock, so the tribe grows only as fast as food
  allows, the stock hardly falls, and each tribe kept one bakery. 240 minutes, f_005, all tribes
  (eating against baking / food falling / food not rising):

  | Seed | Score | Alive | Food made | Bakeries | Mills | Farms | Starved |
  |---|---|---|---|---|---|---|---|
  | 2 | 4995 / 4345 / 5045 | 271 / 249 / 270 | 1822 / 1321 / 2030 | 16 / 5 / 15 | 6 / 6 / 7 | 5 / 7 / 7 | 1 / 1 / 3 |
  | 3 | 6069 / 4978 / 5136 | 321 / 269 / 264 | 2206 / 1706 / 1941 | 17 / 5 / 13 | 8 / 6 / 8 | 7 / 8 / 9 | 0 / 0 / 1 |
  | 4 | 5155 / 4420 / 5770 | 261 / 238 / 290 | 2017 / 1526 / 2393 | 15 / 5 / 19 | 6 / 6 / 10 | 5 / 11 / 10 | 1 / 1 / 1 |

  "Not rising" is kept: over the three seeds 5 % more food made, 2 % less score and 3 % fewer
  alive than eating against baking, with wide swings per seed; more mills and farms.
- Flour or grain lying in a store does not count as lacking: in autoplay the Native Americans' four
  bakeries baked 0.4 food a minute with 40 flour in stock, and the Vikings' mill lacked grain with
  99 in stock. The inputs are fetched too slowly, not made too slowly, and another bakery or mill
  brings its own carrier. A well holds no water (the baker or his carrier draws it when he needs
  it), so a bakery's water row reads empty most of the time; the first version put up four wells by
  one Inuit bakery, so wells now go one a bakery.

**Measured** [O: autoplay]. Bread baked over 120 minutes, all 20 tribe runs below (f_005 and f_010,
seeds 1 and 2): 797 before, 1635 after. Births are a weaker measure: every staffed food house,
bakeries included, raises the birth capacity (`fed-per-producer`), whether it bakes much or not.
Births per tribe at 120 minutes, before → after:

| Map, seed | Vikings | Native Am. | Native Am. | Mayans | Inuit |
|---|---|---|---|---|---|
| f_005, 1 | 22 → 42 | 36 → 38 | 6 → 12 | 15 → 15 | 27 → 43 |
| f_005, 2 | 18 → 31 | 38 → 43 | 5 → 6 | 14 → 14 | 30 → 38 |

| Map, seed | Vikings | Native Am. | Mayans | Inuit | Native Am. |
|---|---|---|---|---|---|
| f_010, 1 | 22 → 43 | 8 → 8 | 9 → 9 | 6 → 6 | 43 → 50 |
| f_010, 2 | 18 → 44 | 8 → 21 | 9 → 9 | 5 → 5 | 42 → 49 |

381 births before, 542 after; no tribe fewer. The Vikings run three or four bakeries. On f_005
seed 1 at 180 minutes the tribes had 326 settlers alive against 225, none starved in either run,
the average food bar was about the same, and the score was higher for four tribes and level for
one. The cost: shoes and tools come later, as the chain takes the materials and men first (the
Vikings made shoes for 1 man against 26, the Native Americans of player 1 for 0 against 27).

Not yet right:
- In f_005 seed 2 the Inuit had no bakery at 120 minutes (67 bread before). Their miller ground one
  flour, then `court-workers` sent him to look for a wife and he stood waiting for a path for the
  rest of the game, so he never became a master and the bakery never opened. The cause was a walker
  bug, not the spouse search or the bread rules: a new goal given while his old path waited for his
  step to end left him out of the search queue. Fixed on 2026-11-29
  ([pathing.md](research/movement/pathing.md) §3); in a 90-minute rerun no walker was left
  waiting outside the queue and he kept walking. Whether the Inuit now open the bakery is not
  rechecked.
- On f_010 the Mayans and Inuit never get past the farm; on f_005 one Native American tribe places
  its farm late.
- Of `scale-bread`'s steps, the bakery and the well fired often, the mill twice (the f_005 Native
  Americans at 167 minutes and the f_010 Vikings at 95, each time with almost no flour left), and
  the farm not at all in the traced runs since flour and grain in stock count: grain piled up
  (up to 141) while the mills waited for it. Untested in a real game.

**Spots reserved while their trees are cleared** (`ai_room_row`, `ai_tend_plans`,
economy_clearing.odin) [O: the user: "the bot should decide the best position for a building while
ignoring trees and if that position is blocked by trees, woodcutter should prioritize clearing it
before construction can begin"]. A house that needs only room (any house but a gatherer, huntsman,
fisher or farm, which go where their land is) searches as if no trees or logs stood anywhere: the
preview with `clear_trees` and the walk flood through cells only trees cover
(`player_view_walk_flood`'s `through_trees`, used for the score only). When the best spot is free
already and his men can walk to its door, the site goes down at once. Otherwise he reserves it
(`Command_Plan_Site`): his woodcutters clear it before any other work, seedlings that root there
included (docs/PRODUCTION.md), and every second `ai_tend_plans` places the site once the preview takes the spot with
the trees as they stand and the normal walk reaches its door. Reserved spots have their own cap,
`SCRIPT_MAX_PLANS` (2), not max-sites: a reservation takes no builder or material, and counted among
the sites it held the Mayans' bakery back (Site_Limit refusals 165 → 276). A reserved spot stops its
row from planning a second one (`Planned` refusal); after `SCRIPT_PLAN_PATIENCE` (1200 s [A]) it is
dropped, the row waits out its site-retry and then searches without counting the trees as gone for
another 1200 s (`no_clear`), since the same search would find the same spot. A well's reservation
counts the trees on the cells its water holes would be dug as on the spot too. While a spot
waits (`clearing-waiting`) every woodcutter's tent takes 3 men instead of 2, and
`build-clearing woodworker_tent` puts a woodcutter's tent by a spot no woodcutter of his reaches (no
door of the row within its reach of the spot), one site of the row at a time. A gatherer clears a
spot `CLEARING_REACH_FACTOR` (2 [A]) times as far from his door as he searches for other work
(`clearing_reach`), and that wider reach is the one build-clearing tests [O: the user: the Vikings'
barracks spot at 268,248 waited in uncut trees from minute 46; their only woodcutter's tent, 249,214,
was full (3/3), no man was free for a second tent, and the spot lay beyond its ground]. This is an order the
original's human cannot give; the original clears forest with the scout's "Clear forest" instead
(research/production/wells_growth_planting.md §6.5), which the engine does not have.

Heirs of Vinland, seed 1, 80 minutes [O: autoplay `--trace-sites`]. Before (only the staffing rule
and a woodcutter's tent by the stuck house's search centre), the Mayans' well waited from minute 41
or 45: within 40 cells of their store only 11-18 legal anchors, all 35-57 steps out. Counted with the
trees gone, only 2 anchors within 20 cells of the store take a well (39,62 and 39,66): most of the
1080 cells refused for blocked ground round their bakery are refused for the ground itself (or
objects that are not trees), not for trees. With reserved spots the Mayans reserved their mill
(23,18, from minute 29, a site at 36) and their school (39,66, a site at 39). Their bakery went to
12,52 and the well's site went straight onto free ground at 20,64 (minute 57, the bakery's minute
too), 8 cells from the bakery, without a reservation. The mill's clearing put the bakery later
(a site at 57; at 40 before), and births fell. Their woodcutters went 14 times to a tree or log on
a reserved spot and 4 times toward one (`AUTOPLAY end clearing`). At minute 80, against the version
before (reservations counted as sites, then capped): Mayans bread 17 (3; 23 when counted as sites),
food made 60 (42), births 9 (13); Vikings bread 27 (0), food 66 (42); Native Americans (1) bread 0
(3), food 193 (189); Native Americans (2) food 192 (199); Inuit bread 17 (13), food 73 (69), their
mill reserved at 334,56. One map, one seed.

**Builders.** The script keeps a builder crew of up to `builders` (sn, 2) men, as the user played
the original: a few men reserved for building carry at a store while nothing is being built [O: the
user]. With no site, an idle crew builder changes trade to carrier (the master's job when he holds
it) and takes a free place at a store; when a site stands, the crew's carriers change back to
builder (which releases their place) and go to the site with fewest builders. No other rule takes
a crew member. While a site stands and fewer than `builders` men are builders, a free man
with the builder row changes trade. When he has no builder at all and no man is free, the man
whose work counts least (lowest worker rank, then the house with most workers) changes trade
instead. On Heirs of Vinland (`f_005`) the Mayans start without a builder, and staffing places all
their men before the first site, so they never built [O: the user].

### Where sites go

- **By the walk, not the straight line.** The site search floods the walking distance from the
  store's door, or from the door of the workplace a dwelling is meant for
  (`player_view_walk_flood`, over the cells the walkers' search may enter). The site whose door is
  the shortest walk wins.
  - A spot nobody can walk to (across water, inside a forest) is never chosen.
  - Neither is one whose walk is more than twice its ring plus 4 steps: close in a straight line,
    but the long way round a mountain or a lake (`SCRIPT_DETOUR_FACTOR`, `SCRIPT_DETOUR_SLACK`).
  - The distances are flooded again every 15 s.
- **By the resource.** Fishers and hunters need fish or game within their search range, as before.
  A house that gathers from the land (trees, stone, clay, ore, gold, berries) needs 3 placements of
  its good within 10 cells of the site. When no such site lies in the near rings, it searches the
  wider rings (21-40 cells), and failing that only a farm takes a plain near site, since the farmer
  sows. Any other gatherer is not built without its resource (a fruit farm went up with no berry
  bush near [O: the user]); the row waits site-retry seconds.
  - The good counts only within the trade's own search reach from the door (JobWalkRange × 0.4,
    `Player_Menu_House.reach`): the far fallback's 30 steps passed bushes 25-30 steps off, beyond
    the fruit collector's 24 (JobWalkRange 60 [D job data]).
  - A pile of the good set down (a carried load, a refund) is no source and does not count
    (`player_view_land_spots`).
  - **Fruit farms.** The user saw the Inuit on Heirs of Vinland build two fruit farms on the east
    side of their base that stood at 0 of 20 food, with no berry bush anywhere near the base [O:
    the user]. Only two kinds of landscape object lie as food: the ripe bushes (`berry 0Na 03`,
    Mode 35) and the food piles (`good_berries01`-`05`, the same Mode) [D: landscapedefs.cif and
    goods.cif, read with a probe], so the farms were sited on food set down near the store, which
    the pile rule above now leaves out. A picked berry bush takes about 72
    minutes to ripen again ([growth](research/production/spec_production.md) [V]), and hungry
    settlers eat from ripe bushes too, so 3 bushes kept a man for a few berries an hour. A fruit
    farm now needs 10 ripe bushes within its collector's reach (`SCRIPT_FRUIT_ENOUGH` [A]), and
    bushes within reach of another of his fruit farms or fruit farm sites do not count, so a second
    farm does not go up beside the first. Unit test only
    (`a_fruit_farm_needs_bushes_no_other_fruit_farm_reaches`), not measured in a game.
  - **Shepherds' houses.** The user saw useless shepherd's huts. In verify16, 13 of 27 stood with
    no sheep in their working area (the nearest 43-259 steps off); 11 of them made no wool and
    the other two 2 and 3. f_005 seed 2 player 1 put three huts on the same
    few sheep (wool made 118 / 6 / 3) [O: autoplay `shepherds` lines]. The shepherd searches 40
    steps from his door, but a sheep stands still for only 20 s once picked (240 ticks), so trips
    to far sheep often find it gone.
    - A flock wanders. Minute by minute, the same 4 sheep stood 5-22 steps from one hut's door,
      and that hut made 265 wool. The huts that made none or a few stood 23 or more steps from
      the nearest sheep [O: verify16].
    - A shepherd's site (`ai_site_resource`, `Sheep`) needs a sheep, woolly or shorn, within 15
      steps of its placement cell (`SCRIPT_SHEEP_RANGE` [A]): a site may stand within the
      flock's swing, and with the score below it loses no more trips than at 8 steps (15 %
      against 13 %) [O: verify17, verify19, research/ai/shepherd_sites_verify16.md].
    - f_010's player 1 still finds no site in most games: his base is boxed in, and no free
      cell lies within 15 steps of his flock until one frees later, for a reason not traced [O:
      verify19, the retry preview]. Open.
    - Among those, the site goes by the flock: as a gatherer's, its score adds
      `SCRIPT_GATHER_WEIGHT` (2) times the walk to the nearest sheep. Without that, 15 steps let a
      cell by the store win, and f_010's player 0's huts made about half the wool [O: verify18].
      Unit test `a_shepherd_s_site_goes_beside_the_flock`, through the whole search.
    - Sheep within 20 steps of a door of his shepherds' houses or sites do not count
      (`SCRIPT_SHEEP_REACH` [A]), as for fruit farms.
    - With no sheep left on the map outside an enemy's keep, no site is searched for. The kit
      reach test counts the shepherd's house, and with it the weaving mill whose master it trains,
      out of reach (`No_Sheep`).
    - Unit test `a_shepherd_s_house_stands_by_sheep_and_comes_down_without_them`; the site test is
      checked directly, since the test world's window does not offer the house.
- **Off the enemy.** Every site keeps 15 cells off hostile houses and soldiers
  (`SCRIPT_SITE_KEEP`); a gatherer, whose men walk out, keeps 40 (`SCRIPT_HOSTILE_KEEP` plus
  `SCRIPT_GATHER_ROAM`). This is what lets gatherers use the wider rings again: searching them
  without the keep put houses and men in the neighbours' reach, and player 0 lost 33-63 settlers to
  attacks on every seed (totals 2374-3299).
- **Off the farms' green land.** A house other than a farm avoids the green land (the ground a
  grain seedling fits) within 10 cells of his farms' and farm sites' doors, where the farmer sows
  first (`SCRIPT_FIELD_RANGE`, `ai_on_field`): the user saw a house built on a farm's field [O: the
  user]. Within 6 cells of a farm door (`SCRIPT_FIELD_CORE`) it never stands on it: the user saw a
  mill built right in front of a farm [O: the user]. Between 6 and 10 it is a preference: when no
  near site is off the field, a near site there beats a far one. (Until then the distance was
  measured from the farm's anchor and the whole reserve gave way when no other near site existed.) As a hard rule it stopped player
  1, whose base is ringed by green land, at about 35 people on three of four seeds (score 232-527
  against about 1250).
- **A farm keeps its field in front of it, both ways.** The user saw a Viking farm with a tent
  standing where its field should be, not knowing which came first [O: the user]. Two gaps let it
  happen. The field test measured the house's anchor from the farm door, so a house anchored just
  past the range could still cover cells right in front of the door. A farm's own site never looked
  at the ground round its door ("a farm may stand anywhere, as the farmer sows"). Now:
  - every cell of another house's outline is measured from the farm doors (`ai_on_field`);
  - a farm's site needs 12 free cells a farmer could sow (`player_view_sowable`, the farmer's own
    test) within his reach of its door (12 steps, JobWalkRange 30), its own outline left out
    (`SCRIPT_FARM_ROOM` [A]), in every farm search;
  - among such sites the one with the least walking per 12 grain wins, as the user's guiding
    principle is to minimise trips between buildings [O: the user]. The walking is the farmer's
    trips to the 12 nearest free cells and back, to sow and to reap (4 × each distance), plus
    each grain's trip from the farm to the door the search starts from (the mill, else the store)
    and back (2 × the walk) (`ai_farm_field_cost` [I: one unit a trip]). So a field round the door
    costs least, but a farm beside a field that lies behind it beats one with a perfect field far
    off. The user's case: the south-western Native Americans on Heirs of Vinland have a small
    alcove of farmable land closed in by unbuildable ground to the north, west and east, and a farm
    south of it is acceptable [O: the user]. The near rings (3-20 cells) are still searched before
    the far ones (21-40), which only count when the near rings have no farm site at all.

  Not measured in a game. On winter maps, where little ground suits grain, this may stop farms
  that went up before.
- **Off all green land first, round every centre.** The user saw two mills on the Native
  Americans' fields on Heirs of Vinland [O: the user]. A mill's first centre is its farm's door (a
  production chain stands together), and the search round it accepted green land just past 10
  cells, where the field-range test no longer applies, or fell back to the 6-10 band, before the
  store's centre was tried at all. The test also looked only at the anchor and the cells next to
  it, while a mill's outline reaches 2-3 cells past its anchor. Now, while he has a farm and green
  land is not scarce, a house other than a farm first takes a near site with no cell of its
  outline, nor a cell next to one, on green land, trying each centre in turn
  (`ai_search_off_green`). Only when no centre has one do the rules above apply, and those now test
  the outline too (`ai_on_field`). In the unit test (`a_mill_is_not_placed_on_its_farm_s_green_land`:
  farm on green land, store on dry ground) the old search put the mill on the field 10 cells from
  the farm's door [O: unit test]. Not yet measured in a game: this may slow player 1 again, whose
  base is ringed by green land, if near sites off green are few.
- **Where green land is scarce, off all of it.** When under 25% of the walkable terrain points within
  30 steps of the base suit grain (`SCRIPT_GREEN_SCARCE`, `SCRIPT_GREEN_RANGE`, `ai_green_scarce`,
  worked out once a game), a house other than a farm first looks for a site off any green land,
  near rings, then far ones for a gatherer or a far build. Off means no cell of the house's
  outline (its ground and the ring it keeps clear, `player_view_footprint_green`) nor a cell next
  to one is green; its anchor also keeps 8 cells off it (`SCRIPT_GREEN_KEEP`), leaving the ground
  beside it to the farms. A farm stands off the green land with at least 10 green cells within 10
  cells of its door (`SCRIPT_FARM_GREEN`), so the farmer has it all to sow; with no such site it is
  not built (the row waits site-retry seconds). The user saw the Inuit on Heirs of Vinland put
  their farm on the mud by a lake 30 cells south of their store [O: the user]: its shore holds 4
  cells grain fits, which the first version (one green cell within 6 cells of the door) accepted.
  The ground there is as the map stores it (the computed water and nutrition match its `oibm`
  layer on all 40000 points): the wide green-looking patch and the mud beside it have no
  nutrition, and only the strip beside the store suits grain. Only when no site exists do the
  rules above apply (except to farms). The
  user saw houses built on the little green land of winter maps, which left the farms no room
  [O: the user]. The first version tested only the anchor and the cells next to it, and the Inuit
  on Heirs of Vinland still built on the strip of green beside their store (1% of the walkable
  ground within 30 cells of it) [O: the user]: of the 99 sites a woodcutter's hut could take
  within 20 cells, the anchor test passed 3 that lie on green and the outline test catches 7.
  Untested in an autoplay run; both values are guesses.

### No workshop copies without men and goods

`build-workshop` gives idle men work: with 3 or more free men no open place can take, it places the
staffable, supplied, affordable workshop he has fewest of. "Supplied" means an input is in stock or
made by some house of his, so late in a long game it kept adding copies beside workshops that had
no worker or no goods [O: the user saw the Vikings put up many armourers and swordsmiths, unstaffed
and without iron]. In autoplay f_005 seed 3 (240 minutes) it added second and third iron smelters,
toolsmiths, swordsmiths and breweries, and mills beside mills.

Now a row gets no further copy while one of its houses or sites still waits (`ai_copy_waits`): a
site, a worker place open, not yet measured for a whole window, or short of an input most of the
last window. Every workshop that takes goods in is sampled like the bread chain's houses
(`ai_bread_sample`, `SCRIPT_BREAD_WINDOW`, `SCRIPT_BREAD_SHORT_PERCENT`). Goods piled in his stores do
not count as supply: a trace of seed 3 showed every copy placed beside houses short of ore, iron or
grain while the stores held 26 ore, 11-20 iron and about 100 grain. The smith fetches each bar
himself, so the goods arrive too slowly; another copy waits on the same deliveries. A test of the
moment (house empty and stores empty) let 15-16 copies through, since some ore or iron usually lay
in a store.

Measured, 240 minutes, f_005, Vikings (player 0), duplicate workshops besides bakeries, wells and
woodcutters:

| Seed | Before | After | Vikings' score before/after |
|---|---|---|---|
| 2 | none | 2 mills | 840 / 908 |
| 3 | 3 smelters, 3 breweries, 3 mills, 2 toolsmiths, 2 swordsmiths | none | 988 / 936 |
| 4 | 2 smelters, 2 mills | 2 smelters, 2 mills, 2 swordsmiths | 972 / 1066 |

Bakeries still multiply (up to 7) through `scale-bread`, which this check does not cover.

**Carriers for every workshop short of an input.** Every workshop with an input store takes one
carrier besides its worker [M 16.3: "max. 1"; `house_takes_carrier`]; gatherers' huts, mines and the
shepherd, fruit and mushroom huts take none. `staff-chain-carriers` filled that place only at
bakeries, mills and the houses feeding them. After them it now gives a free man as carrier to any
other staffed workshop that was short of an input most of the last window, while food is not
wanted; no worker leaves another house for it. 240 minutes, f_005, all players:

| Seed | Carriers before/after | Total score before/after | Examples (player 0, made) |
|---|---|---|---|
| 2 | 22 / 27 | 5134 / 4979 | potter 50 / 100, breweries 20 / 88 |
| 3 | 23 / 42 | 5569 / 6089 | joiner 134 / 203, shoemaker 37 / 59, brewery 0 / 67 |
| 4 | 23 / 32 | 5425 / 5155 | iron smelter 38 / 59 |

Goods made rise; the score, which counts people and stores too, moves either way.

**A cap on military goods held.** A staffed workshop works on while it has inputs, so a weapon
workshop piled up goods no recruit came for [O: the user saw 139 spears and 43 bows in the Vikings'
stock and 66 bows in player 1's, and called it wasteful]. A workshop whose every product is a
military good (`SCRIPT_MILITARY_GOODS`) gives its men back, the worker first, then the carrier, one
a staffing pass, once `SCRIPT_KIT_GOODS_MAX` (10 [A]) of each of its goods is held and no finished
piece is left in it or in a man's hands (`ai_kit_glut_release`). No rule sends a man back
(`ai_staffing_held`, checked in `ai_send`, `ai_staff`, fill-places and the pending trade changes)
until the stock is below `SCRIPT_KIT_GOODS_RESUME` (5 [A]); the gap keeps one armed recruit from
bringing the man back for a single piece.

**One workshop per military good.** Spears, bows, swords, iron armour, leather armour and tunics go
only into a soldier's kit at the barracks [V 0x4ab0c8, research/combat/data.md], and beer only into
his provisions ("Support with beer"; only soldiers drink it, `needs_beer`). A computer player keeps
at most one house or site of each row that makes one (`SCRIPT_MILITARY_GOODS`, `ai_one_only`,
checked in `ai_place` for every rule; refusal `One_Only`) [O: the user: "the buildings creating these
should be limited to only one instance"]. The brewery counts too: it takes the grain and water the
bakeries need, so several breweries could starve the tribe [O: the user]; seed 2 above had four.
Gold is not counted. With workshop carriers, 240 minutes, seeds 2-4: before the cap two tribes had
2 and 3 breweries, after it no tribe has two of any military workshop; total score 4979 / 4995,
6089 / 6069, 5155 / 5155, food made within 3 % per tribe.

### Exhausted houses are torn down

A house that gathers from the land (not a farm) whose good has been gone from within 40 cells of
its door, or a shepherd's with no sheep, woolly or shorn, within his own 40-step search, for
ground-memory seconds (180) gives its men back, one a turn, but its last (`ai_land_house` decides
which houses are watched and torn down; a shepherd's is known by its own jobs). Sheep wander like
game, and hunters' tents are deliberately not torn down (below), but a shepherd's house far from
any sheep never shears again, and nothing else of the AI's uses it [O: the user saw useless
shepherd's huts]. The whole search, not the 15 steps a new site needs, so that a flock wandering
off for a while does not bring down a hut that shears [O: a flock swung 5-22 steps from its hut,
verify16]. He carries
the house's goods to a store (docs/PRODUCTION.md, nothing to work), and once it holds no whole good
of its products it is demolished, one a turn (`demolish-exhausted` in `default.per`,
`ai_demolish_exhausted`), and he is free for other work [O: the user wants the last worker to
empty the house before it comes down]. The user saw a stonemason's tent left with no stone in reach [O: the user]. 40 cells is
the default trade's search radius (JobWalkRange 100 × 0.4 [A]). The rule is the computer players'
only; a human player tears down his own houses. Hunters and fishers are left out: their food comes
from animals, and release-dead-ground looks after them. In the first 30-minute run on Heirs of
Vinland (seed 1) the rule counted them in, found no food lying on the land, and the Inuit tore down
their hunter's tent and a fisher's tent (3 demolitions, 1 birth against 9 before) [O: autoplay].

**Only with a replacement.** The user: a building should only be torn down if a suitable
replacement has been found [O: the user]. This holds for both teardown paths, `demolish-exhausted`
here and `release-dead-ground` (fished-out water, huntsman's tents with no game, below).
- A dead house's replacement (`ai_replaced`) is another house of its kind whose ground is live,
  or a site of its kind. Failing both, one is placed now, in the wider rings too, where that
  row's sites go: by its good, sheep, game or fish.
- The search runs from the moment the house is dead, while its goods are still being carried
  out. A site placed then keeps counting as the replacement, and so does the house it becomes.
- A search that finds no site waits Site-Retry seconds (120) for that house alone
  (`a.replacing`). It does not start the row's retry wait, which would keep every rule of the
  row from building: in verify20 the miner's row waited out 636 of its samples against 239
  before, and supply-pelts acted 68 times against 98 [O: research/ai/teardown_replacement.md].
- With a replacement, the house comes down as before, once its goods are out.
- Without one it stands. Once its goods are out its last man goes to other work too, so no man
  waits in a house with nothing to do. It comes down once a later search finds a replacement,
  or once its refund is wanted (salvage, below).
  This also keeps a shepherd's house standing on a map with no sheep left, and a fished-out tent
  where no water with fish is left.
- **Salvage: down for its refund** (`ai_salvage_wanted`). A dead house without a replacement
  still comes down, once emptied, when its demolition refund (half each of its building
  materials) holds a material a site of his still owes and his stock cannot cover [O: the user
  allowed it]. On f_010 the Inuit (player 3) start without wood. Their first woodcutter's site
  waited at 0 of 32 until their fished-out tents were torn down, and the refund built it
  (base20, about minute 48, all three seeds). With the dead tents standing the site stayed at
  0 of 32 all game, in all three seeds [O: verify22-24, research/ai/teardown_replacement.md].
  With salvage (verify25) they went 47-136 minutes without wood, and the totals came back to
  base20's: 708 warriors armed against 697, people 4583 against 4577; 66 of 134 dead houses
  came down for their refund, and 40 empty shells stood at minute 300. The house's row cost
  stands for its own; a house the window no longer offers is not salvaged.
- **A dead land house takes nobody new** (`ai_staffing_held`, the gate every rule's sending
  passes, and `ai_land_dead`). `keep-staffed woodworker_tent 3`, which runs while a clearing spot
  waits, sent men back into a dead woodcutter's tent as fast as `demolish-exhausted` gave them
  back. The tent stood at 2-3 of 3 men [O: autoplay after verify19, f_005 seed 3]. Hunters' and
  fishers' tents keep their own rules (`ai_open_places`, release-dead-ground, below): a hunter's
  keeps a man because game walks back in; a fished-out tent goes by the fish teardown, since
  fish never come back.
- **A dead land house has no free places** (`ai_open_places` gives 0). Its places had counted as
  room for its trade, and recruiting skips a man while a house of his trade has room
  (`ai_recruit_for`) [V: the code]. The same holds for the room checks of pursue-kit, school,
  certificates, copies, pioneers, quarries, idle men and staffing empty food houses. In verify23
  this changed one game of nine. f_010 seed 3's player 0, who drafted nobody and looked like
  this case, held spears, bows and swords but no armour, so had no whole kit [O].
- **A kit chain looks past a dead house.** pursue-kit counted a dead house of the trade it
  needed as standing, so the kit waited on a house that made nothing [O: verify20 kit traces;
  verify21, with this fix alone, armed the same 464 men].
- **A dead wood hut is no wood hut.** A tribe with no woodcutter's house or site may place one it
  cannot pay for (`ai_first_wood_hut`); a dead one no longer counts. Counting it, a tribe whose
  last woodcutter's tent went dead with its wood spent could never place a new one: in verify23,
  f_005's players 1 and 4 spent 161-200 minutes with no wood to fetch in five of six games,
  against 3-33 in base20; with the fix (verify24) players 1 were back at 16-31 [O:
  research/ai/teardown_replacement.md]. The kit reach check still counts it.
- Unit test `a_dead_house_comes_down_only_with_a_replacement`: a fruit farm and a shepherd's
  house, each with and without a replacement.
- Before this rule, a dead gatherer's hut came down 1-84 minutes after its good was gone (median
  about 20), while its last man carried its goods out; in verify19, 130 of 188 dead houses that
  came down had no live house or site of their kind [O: research/ai/teardown_replacement.md].

Bone Valley, 180 minutes, totals with the placement rules (near rings, walking distance):

| Seed | Before (courting only) | Placement |
|---|---|---|
| 1 | 4528 | 4281 |
| 2 | 3903 | 4190 |
| 4 | 3840 | 4127 |
| 6 | 3507 | 2820 |
| mean | 3944 | 3855 |

On seed 6, player 0 lost 41 settlers to an attack in the last 20 minutes. The script's defence is
still the weak spot: it arms no soldiers at the barracks. The Mayans (player 2) gained the most,
501-661 against 410-493.

With the enemy keep, the berry rule and the green land (the builds also have the wells drawn by
hand; the last two have the huntsman's pelt row too):

| Seed | Green land as a ban | No green land rule | Green land preferred |
|---|---|---|---|
| 1 | 3554 | 2300 | 2998 |
| 2 | 4337 | 2713 | 4414 |
| 4 | 2498 | 3091 | 2784 |
| 6 | 4041 | 4308 | 4408 |
| mean | 3607 | 3103 | 3651 |

The swings are mostly player 0, killed by soldiers on seeds 1 and 4 (score about -800).

### A lost store is rebuilt

A computer player with no store, standing or a site, places one first in every build pass
(`build-store`, on `store-count == 0`, at the head of the building rules in `default.per`). It
takes the cheapest store row the build window offers and places it paid for or not, past the
pelt reserve (`ai_storeless_store`); its builders wait for the materials [O: the user wants a
lost store rebuilt]. Every player starts with a store; the rule acts only once his last one
falls. The site goes up where his people stand: the search starts at the cell of his settler (no
soldier, on the map) nearest the median of them all (`ai_people_middle`, through `ai_centre`), as
does every site he places while he has no store. Before, it started at the house listed first [O:
the user saw the Native Americans' new store put up in a forest by a hunter's tent at the edge of
their land, 55 cells from where their 134 people stood after the Mayans tore their base down; in
a probe run (f_010 seed 1) player 0's new store stood with 8 of his 76 people within 15 cells].
With it, in probe runs of f_005 and f_010 (seeds 1-3, 300 minutes, 9a429e5) a store site went up
504 times while its player had none: 503 at once (no tree on the spot), with 7-71 % of his people
within 15 cells of it (median 38 %). Most of those were the same site placed again every 15-30 s
while an enemy army tore the base down, e.g. f_005 seed 2 player 0 from minute 223 to 248 [O:
probe].

- Before, nothing built a store but the outpost rule, off by default. A player whose only store
  fell to an attack stayed without one: no hunter, gatherer or workshop could put goods away,
  his hunters sat in dead tents with pelts, and he never got the wood for a store together
  [O: verify24, f_010 player 0, seeds 2 and 3, store lost at minutes 88 and 81 and armed 6
  and 0, against 44 and 47 in base20; research/ai/hunters_without_store.md].
- verify24's code with this rule, the same two games: the store fell at the same minutes, a new
  store tent's site went up that minute or the next and stood 3-5 minutes later, and player 0
  armed 37 and 29 [O: research/ai/hunters_without_store.md].
- Unit test `a_player_without_a_store_builds_one`: without a store, a store tent's site goes up
  by his people, not by the farm he has left, though he holds none of its wood or pelt; with one,
  nothing.

### Why the Mayans on Heirs of Vinland stop building

The user saw the Mayans on Heirs of Vinland (f_005, player 3) build nothing new [O: the user].
Traced with `--trace-sites` (seed 1) [O: autoplay]:
- **Minutes 0-30.** Their first two sites, a hunter's tent and a joiner's tent, were done by
  minute 6. Then no site stood until minute 24. The site limit was not the cause: no site stood at
  all.
- **Men.** They have 7 men and 19 soldiers, and every man is placed from minute 1. Every workshop
  row was unstaffable. The only house with more than one man is a fisher's tent with 3.
- **Clay.** They start with no clay and no clay pit. Every house in their window that needs clay
  (mill, sheep farm, berry hut, herb hut, the big store) stayed unaffordable. Their clay lies in a
  forest inside the base. The nearest free site is 17 steps from it, under their farm's outer
  fields, so the clay pit's site search (3 placements within 10 steps) finds nothing.
- **After minute 30: food.** By minute 60 their hunters and fishers have used up the game and fish
  in reach (`food_wanted` true, hunter and fisher searches failing). No anchor within 80 cells of
  their store has the ground water a well needs (`No_Water`), so the bread chain can never start.
  The school finds no site within 40 cells either (`Ground_Blocked`). In the old build they stay at
  45-46 people and 19 houses from minute 30 to 180, on seeds 1 and 2.

Tried and taken out (none of them adds an action the human doesn't have, except the first):
- **Releasing soldiers** at the barracks to get more men. Taken out at the user's request. The
  barracks window's Release row (`barracks_offers`) stays for the human.
- **`build-material`**: build the cheapest workshop for a building material that a window row needs
  more of than he holds and that nobody of his makes. Alone it changed nothing: the clay pit found
  no site.
- **Farther land**: a gatherer with no site near its good takes one with 3 placements within 20
  steps, keeping only the farms' cores free. With it the Mayans got a clay pit.
- **Pioneer for material workshops**: an empty material workshop takes a man from a food house
  that keeps another worker, while food is not short.

Measured (180 minutes, totals; old build against the change):

| Run | Old | All three | Material and farther land |
|---|---|---|---|
| f_005 seed 1 | 3338 | 2083 | 3469 |
| f_005 seed 2 | 3655 | 3006 | 3175 |
| f_010 seed 1 | 4536 | 3024 | 3248 |
| f_010 seed 2 | 3643 | 5074 | 3692 |

With all three the Mayans built 22 houses instead of 19 and then stopped. On f_005 seed 1 their
food fell from 142 to 16 and 5 starved, and players 0, 1 and 4 also lost. Without the pioneer change
the Mayans kept less food than before (80 against 142 on seed 1, 28 against 63 on seed 2) and
gained nothing. Their ceiling on this map is food, not buildings.

The diagnostics used here stay in the harness:
- **`end materials`**: per player, each material held and fetchable, and why placements were
  refused (`Script_Ai.refused`, `path_refused`).
- **`--trace-sites`**: each game minute, every site with its builders' task phase, and every build
  row that fails a test, with the reason.

### Important workers marry and live near their work

This follows the user's way of playing the original: get the important workers married and housed,
as close to their workplace as possible, so less of their day goes on errands [O: the user].
- **Rank** (`ai_worker_rank`): 3 for a food house, 2 for a workshop that makes no building
  material, 1 for any other place, 0 for none.
- **`court-workers`**: single men of rank 2 or more are told to look for a wife, one per single
  woman not already sought, the highest rank and masters first. The women are not sent to look
  (the script has no `seek-spouses` rule).
- **Homes**: a free dwelling goes first to a homeless couple, the husband with the highest rank,
  then the one whose workplace is nearest. Only then does it go to a homeless single woman.
- **`house-workers`**: a married worker of rank 2 or more moves with his family when a dwelling
  with room lies 12 or more cells nearer his work (`SCRIPT_REHOME_GAIN`). He doesn't move while his
  wife has a birth order, because the pantry stays behind.
- **`build-dwelling`**: the new dwelling goes by the workplace of such a worker who needs a home.
  It is the largest dwelling he can pay for (the user's rule): the window's dwellings by families,
  most first (`ai_dwelling_rows`), the first one `ai_place` can afford and place. On f_005 (seed 1,
  240 minutes) player 1 ended with 4 big houses, 2 houses and 2 tents instead of 4 houses and 9
  tents; f_009 was unchanged [O: autoplay].

Bone Valley (f_010), 180 minutes, totals of the five players' scores:

| Seed | Brain v4 | Script, women look | Script, important men court |
|---|---|---|---|
| 1 | 3822 | 3364 | 4528 |
| 2 | 4031 | 3634 | 3917 |
| 4 | 3034 | 3218 | 3840 |
| 6 | 4068 | 3512 | 3507 |
| mean | 3739 | 3432 | 3948 |

- **Native Americans (player 4):** 1100-1339 against brain v4's 602-1086. Brain v4 married them
  slowly; see [the spouse freeze](research/needs/spouse_freeze.md).
- **Seed 6:** player 0 lost 20 dead to an attack.
- **Soldiers:** the script still arms none at the barracks.

### The bread ladder is staffed first

The user saw the game and fish run out before the bread chain worked: mills queued as soon as they
were offered, but stood without a miller; farms stood empty after they were finished. Settlers need
a master's trade for the next step up: a miller must be a farmer master, a baker a miller master
([job data](research/survey/job-data.md)). A farmer trainee masters in about 3 minutes [O].

What the autoplay trace (`--trace-sites`, the `bread` line: who can take trades 15, 61, 18 and 62,
where they work, the farm, mill, well and bakery) showed on Bone Valley, seed 1 [O]:
- **Player 0:** the mill stood 0/1 from minute 6 to 51. The only farmer master was the farm's only
  worker, and nothing let him leave.
- **Player 1:** the berry collectors' trade also needs a farmer master. Berry houses make food, so
  `staff-empty-food` took millers out of the mill three times. The miller never mastered, so no
  bakery was ever built.
- **Player 4:** the farm, built as the mill's stepping stone, stood 0/3 from minute 5 to 48. It is
  not a path house, so `pioneer` did not staff it, and no man was free.
- **The bakery:** its build-path row was refused as unstaffed while the only miller could not leave
  the mill.

The fix has three parts:
- **`keep-staffed <house>`:** each finished workshop of that name takes men up to its places, one per
  call: the nearest free man with its trade on his list, else a worker of a non-food house he may
  leave. An empty kept house may also take the only worker of a workshop that makes neither food nor
  a building material, but never of one that makes what the kept house takes in: on f_001 the only
  shepherd was sent into the webmill and no wool came again [O: autoplay f_001, every seed;
  docs/research/ai/kit_chains_verify9.md]. The other staffing rules (`staff-empty-food`, `feed`, `release-for-food`, `pioneer`,
  `quarry`, the surplus test) leave a kept house's men where they are. Out of a kept house a man
  only goes to one named after it, so men climb the ladder and never fall back.
- **`ai_may_leave`:** a lone worker may also leave when an employed man with his trade works in a
  non-food house that keeps another worker. The farmer master in a full farm can follow the miller
  master who goes to the bakery.
- **The script:** `keep-staffed` runs for farm, mill and bakery once the bread goal is set or a mill
  stands.

Measured on Bone Valley (f_010) and f_005, 180 minutes, all five players. Bread is what the
bakeries made, food is all food made:

| Run | Bread before | Bread after | Food before | Food after | Starved before / after |
|---|---|---|---|---|---|
| f_010 seed 1 | 97 | 257 | 2276 | 2406 | 9 / 6 |
| f_010 seed 2 | 26 | 265 | 2131 | 2406 | 6 / 7 |
| f_010 seed 4 | 37 | 302 | 2286 | 2507 | 6 / 5 |
| f_010 seed 6 | 0 | 220 | 2317 | 2302 | 6 / 5 |
| f_005 seed 1 | 1 | 65 | 1593 | 1659 | 9 / 14 |
| f_005 seed 2 | 25 | 125 | 1433 | 1569 | 5 / 13 |

- **Ladder timing:** on seed 1, players 0 and 1 staff the mill at minute 4 and the bakery at minute
  24-25. Before, player 0 staffed them at minutes 51 and 91, and player 1 never had a baker.
- **What is left:** bread is still about a tenth of the food. One bakery makes about 0.6 food a
  minute; the script builds one farm, one mill and one bakery. On f_005 only player 0 builds a mill.
- **Measured and left out:**
  - **Food alarm:** making `food-wanted` also hold under 1 food a head and a 45 % average food bar
    halted the unlock path just as the game ran out (scores 2654 and 2979 against 4246 and 4619 on
    seeds 4 and 6).
  - **Carriers:** before the ladder fix, `staff-chain-carriers` (a carrier for the mill and the
    bakery) changed nothing measurable (starved 41 against 39 over the six runs). It stays, since it
    feeds bakeries that now work.

### A production chain stands together

The user wants the houses of a production chain built close to one another [O: the user]. A
workshop's site is now searched round its partners' doors before the stores' doors
(`ai_chain_anchors`). Partners are his workshops and sites that make what the new house takes in, or
take in what it makes: the farm and the bakery for a mill, the mill and the well for a bakery.
Stores, homes, schools and barracks never count as partners, because every chain passes through
them. Neither do gatherers' huts (woodcutter, stone and clay collectors, hunters, fishers, berry
collectors): each stands by its wood, stone or game, out from the base, and its goods go to the
stores. Of the houses that take nothing in, only the farm and the well anchor (`ai_anchors`). The
user saw a Native American carpenter's workshop put up by a woodcutter's tent at the forest's edge,
far from the village [O: the user]. On f_005 seed 1 (90 minutes) the Native Americans' carpenter's
workshop now stands 7 steps from their store's door instead of 24, their shoemaker 19 instead of 45
and their potter 25 instead of 49; mills and bakeries stand where they did, and births were about
the same [O: autoplay]. Untested in a real game.

Measured against the commit before (farmer sowing included in both), 180 minutes, all five players.
The distances are the mean cell distance from each mill to its nearest farm and from each bakery to
its nearest mill, from the end of the run:

| Run | Mill to farm | Bakery to mill | Bread | Score |
|---|---|---|---|---|
| f_010 seed 1 | 19.5 → 13.1 | 26.0 → 12.0 | 206 → 348 | 3887 → 4583 |
| f_010 seed 2 | 19.5 → 11.1 | 23.8 → 19.4 | 226 → 328 | 3880 → 3935 |
| f_010 seed 4 | 11.9 → 11.7 | 18.7 → 19.5 | 310 → 260 | 4236 → 4319 |
| f_010 seed 6 | 19.5 → 11.1 | 32.6 → 19.3 | 207 → 271 | 3790 → 4181 |
| f_005 seed 1 | 28.5 → 10.5 | 35.8 → 7.3 | 37 → 105 | 3394 → 3566 |

The bakery still stands about 30 cells from its well. The well is usually built before the bakery,
so it has no partner to stand by yet. Then the bakery's search tries round the mill first and finds
a site there [I].

### Fished-out water, growing trees, a second food tent, clay and wood

Five things the user saw, each with its strategic number (all default 1) so it can be switched off
for a measurement (`--ai script+fish-teardown=0+clay-ladder=0`, see the autoplay harness):

- **Fished-out water (`fish-teardown`).** Every faction kept fishers in a tent with no fish left
  [O: the user]. The ground check now looks for fish within the fisher's own reach, 13 steps from
  the door (`SCRIPT_FISH_REACH`, JobWalkRange 100/3 × 0.4 [A]), not 6 from the tent. Fish never come
  back ([animal trades](research/production/animal_trades.md)), so when it fails
  `release-dead-ground` sends the fishers away, one a call, but the last, who carries the tent's
  food to a store, and tears the tent down once it holds no whole good and none of its men carries
  one, or after three ground-memories with goods left. Only with a replacement (Exhausted houses
  are torn down, Only with a replacement).
- **Huntsman's tents with no game (`game-teardown`, seconds, default 600 [A]).** The user saw an
  Inuit huntsman's tent stand for a long time with no huntable animal in its range [O: the user].
  A huntsman's tent whose game is out of view keeps one man, since animals walk back in, but once
  no huntable animal or cadaver has been within its huntsmen's reach (40 steps from the door,
  `SCRIPT_HUNT_REACH`) for game-teardown seconds, `release-dead-ground` takes it down the way it
  takes down a fished-out tent: the other men go first, the last carries its goods out, and it
  comes down once it holds none (or after twice game-teardown with goods left), and only with a
  replacement (Exhausted houses are torn down, Only with a replacement). `build-food` also puts
  new tents where game is. 0 switches it off. On f_005 (seed 1, 90 minutes) every tribe tore
  down at least one huntsman's tent, and the Vikings and the Inuit built a new one elsewhere. With
  the rule off, the four tents that went 600 s without game made 0, 0, 1 and 0 food after that
  until the end [O: autoplay].
- **Huntsman's tents with free places.** `build-food` builds no second house of a food row while
  one of that row has a free place, but it skipped houses whose ground was dead. Game walks out of
  a huntsman's view for minutes at a time, so the Vikings on Heirs of Vinland put up a second
  tent beside their first [O: the user]; in autoplay (seed 2) they stood four within 25 cells, each
  at 1 or 2 men of 3 [O]. A huntsman's tent with a free place now blocks another whether its game
  is in view or not (`ai_food_room`); fisher's tents keep the dead-ground rule, since fish never
  come back. That holds only while the game has been out of view for less than 3 ground-memories
  (`SCRIPT_ROOM_DEAD` [A], `ai_ground_long_dead`): in the verification autoplays a 0/3 tent with
  no game seen for 7139 s barred every new tent while 12-35 animals grazed 41-80 steps from the
  store (f_005 seed 2, minute 120) [O]. See "Pelts are kept for a huntsman's tent" below. On Bone Valley seed 1
  a tent had kept 3 fishers 140 minutes at dead water while it waited for its last food to be
  fetched [O]. No staffing pass (`staff-empty-food`, `fill-places`, the always-on staffing) sends a
  man into a food house whose ground is dead. The `bread` trace line prints each fisher's tent with
  fish seen from the tent and from the door; on f_005 seed 1 the fish really ran out at minutes
  89-131 [O].
- **A huntsman's crew goes by its game** (no strategic number of its own). The user saw 6 hunters of two tents stand idle a long
  time, then all chase the one rabbit the spawner put down, then stand idle again [O: the user].
  The spawner gives each of the first 3 manned huntsman's tents with no game round them one rabbit
  every 3600 ticks ([animal trades](research/production/animal_trades.md), [V]; since switched
  off in `config/economy.yaml` at the user's wish, docs/PRODUCTION.md), and nothing
  reserves an animal, so every hunter can pick the same one [V]. A tent whose ground had gone
  dead gave its men back, but the new rabbit made it live again and the staffing passes filled it
  back up to 3. Now a huntsman's tent takes no more men than the huntable animals and cadavers
  within its hunters' reach of its door, one at least (`ai_open_places`, `player_view_game_count`,
  40 steps, `SCRIPT_HUNT_REACH`), in every staffing pass (the always-on staffing, `fill-places`,
  `feed`, `build-food`'s fill-first). Once it has held more men than that for 30 s
  (`SCRIPT_CREW_MEMORY` [A]), `release-dead-ground` gives the extra men back, one a call. The tent
  itself stays, with its last man. Unit test only
  (`a_huntsman_s_tent_takes_no_more_hunters_than_its_game`), not measured in a game.
- **Pelts are kept for a huntsman's tent (`supply-pelts`).** Every house costs a pelt and only
  hunting brings pelts in. In the verification autoplays (f_001/f_005/f_010, seeds 1-3, 300
  minutes) 20 of 36 players ended with no pelt: their tents' game was gone, no tent was
  affordable, and nothing could be built, while the herds stood full (breeding keeps them,
  docs/PRODUCTION.md) [O]. The rules now:
  - **A huntsman's ground lives by his huntsmen's reach.** It counts as seen while any huntable
    animal or cadaver outside an enemy's keep is within 40 steps of the door (`g.game`,
    `player_view_game_count`, `SCRIPT_HUNT_REACH`, as `hunt_search` and `hunt_find` search), no
    longer 15 steps from the anchor. A huntsman's site counts as hunting only once it has its pelts
    (`ai_site_owes_pelts`): counted before, it turned the brake off while the workshops took the
    pelts it waited for. Judged at 15, about 50 tents on
    f_005 went dead 3 minutes after they were finished while their crews still brought pelts in,
    and release-dead-ground cut them to one man [O]. Fishers keep their range.
  - `supply-pelts` (every build pass, food wanted or not): while he hunts nowhere
    (`ai_hunting_live`: no huntsman's site, and every huntsman's house's game out of view for
    3 ground-memories), a huntsman's house by the nearest huntable animal within 80 steps of his
    first store by the walk (`SCRIPT_PELT_REACH` [A], `ai_pelt_target`) that has 3 within 15 steps
    of it (`SCRIPT_PELT_HERD` [A]; else the one with most), if he can pay for it and staff it. A
    lone animal walked off while the tent was built [O]. It goes through `ai_place` with that
    animal as the search centre and the far reach, so the usual tests (game within 15 of the
    site, his own people within 40) apply. Meanwhile `build-food` leaves the huntsman's row alone:
    its search round the store failed and the row's retry kept supply-pelts off for hours [O]. A
    huntsman's site counts as room for a hunter (`ai_food_room`), so no second site goes beside it.
    Where no herd is in reach, `build-food` tries round the store as before.
  - The reserve: while he hunts nowhere, the tent row is not waiting out a failed search, a man
    could work the tent, and game is in reach, two levels by his spare pelts (those builders can
    fetch, less what his sites owe, `ai_pelts_spare`):
    - at a tent's cost plus 4 or fewer (`SCRIPT_PELT_BUFFER` [A], `ai_pelt_brake`) nobody is sent
      into a workshop making no food that takes pelts in (`ai_send` and the pending trades refuse,
      so every rule keeps it), and once the brake has been on for a ground-memory its men leave,
      the worker first, one a build pass (`ai_pelt_release`, `ai_pelt_settled`: a tent's ground
      flickering at the long-dead line sent a bowmaker out and back every 10 minutes [O]).
      Holding only the last pelt came too late: the workshops had drawn the rest into their
      input rows [O]. With no pelt left a builder could fetch, a workshop holding pelts in its
      input row keeps working them: holding it back keeps nothing for the tent;
    - at a tent's cost or fewer (`ai_pelt_hold`) no other row that costs pelts is placed
      (`ai_place` refusal `Pelt_Reserve`), except while his own huntsman's site waits for its
      pelt: its pelt is kept already and no second tent may go up, so holding more froze every
      house for nothing. supply-pelts places one tent at a time.
    Without game in reach, or after a failed tent search, he spends them as before, so the
    reserve never freezes building on its own.
  - **Builders' goods only.** `ai_affordable` (and `ai_pelts_spare`) count what he holds less what
    lies in houses' input rows (`ai_material_held`): no builder fetches a workshop's pelts, and two
    tent sites placed on such pelts stood at 24/32 to the end, counting as hunting [O].
  - **No tent comes down with pelts in it** (`ai_tear_down_food`): the demolish refund drops them on
    the ground, 8 to 16 at a time [O]. The store carriers empty it first.
  - **A house is torn down for a tent's pelt (`ai_pelt_salvage`, within `supply-pelts`).** On Heirs
    of Vinland the Vikings' tent site stood at 24/32 for good with no pelt held anywhere, in the
    user's game and in autoplay (seed 1, from minute 159). The shoemaker's carrier had taken the last
    pelt out of the dead tent while the site was placed on it [O: research/ai/pelt_salvage.md]. Salvage of
    dead houses could not help, because every other house that cost a pelt was in use. The user chose to
    have a working house salvaged [O: the user]. Now:
    - while his huntsman's site owes pelts his spare pelts cannot pay (`ai_pelts_spare` below 0),
      no pelt is carried by his people, and none lies within 12 steps of the last house torn down
      for one (that wait ends after 600 s), at least 60 s back (`SCRIPT_SALVAGE_REACH`,
      `SCRIPT_SALVAGE_PATIENCE`, `SCRIPT_SALVAGE_WAIT` [A]), one house is torn down. Its refund
      (half its materials, rounded up, so one pelt) is picked up where it lies by the site's
      builders, who take a good no house holds within `pickup_cells` (50) of their site;
    - the house (`ai_pelt_salvage_house`) is one whose row costs a pelt and whose door is within
      40 cells of the site's door (`SCRIPT_SALVAGE_NEAR` [A]: before the store carriers took a
      site's lacking material first, pelts farther out lay uncollected for 30 minutes [O]; a wider
      reach by the store carriers' range helped in no measured game).
      Never a store, barracks, school, defended house, huntsman's house, kept workshop, or one
      holding pelts or a whole product. The least useful goes first: a spare empty well, an empty
      dwelling, an empty workshop, then any house of a type of which another stands, fewest
      people first. The only house of its type in use is never taken;
    - with no huntsman's site and no pelt, supply-pelts may place a tent site unpaid where he
      holds its other materials and such a house stands within 40 cells of the herd it searches
      round (`ai_pelt_salvage_site`, in `ai_place`), so salvage can pay it;
    - neither where a pelt has no ground pile element (`player_view_good_piles`): its refund
      would be lost.
  - **The pelt is kept for the waiting site (`ai_pelt_release`).** While his huntsman's site owes
    pelts and the brake is on, the pelt workshops' men leave at once, without the ground-memory
    settling wait that let the shoemaker's carrier take the site's pelt.
  The `AUTOPLAY end pelts` line prints spare pelts, the hold, the tents placed, the rows held
  back, the men released and the houses salvaged. Unit tests (`script_a_long_dead_tent_lets_a_new_one_go_up`,
  `script_a_tent_site_without_a_pelt_salvages_a_house`); measured in the verification
  matrix ([verification autoplays](research/ai/verification_autoplay.md)) and on Heirs of
  Vinland ([pelt salvage](research/ai/pelt_salvage.md)).
- **Young trees (`land-growing`).** A woodcutter's ground counts as live while a tree in any stage of
  growth stands in reach, not only a full-grown one [O: the user]. `player_view_land_growing` follows
  each landscape's `next_grow` chain.
- **A second huntsman's tent (`feed-before-build`).** On Heirs of Vinland the Mayans built a second
  huntsman's tent while the first had game round it and empty places [O: the user]; on Bone Valley
  the Native Americans stood four at 1 man of 3 [O]. No site of a food row is placed while an own
  house of that row with live ground has a free place (`ai_food_room`, checked in `ai_place`, so
  `build-food`, `build-workshop` and `build` all keep it). `build-food` first sends to the free
  place the man who would have staffed the new house: a free man with the trade, else the only
  worker of a workshop that makes neither food nor building material and is not kept. It builds
  only gatherers (no house that takes goods in): with the tents held back it had put up three
  bakeries a player beside one mill [O]. A debug print at every food site on Bone Valley seeds 1-2
  showed the other houses of the row full or dead each time [O]; two houses with room seen later
  come from a man leaving a full one.
  - **Births count men.** `birth-capacity` (and `food-covers-population`) counted 15 per staffed
    food house. With the tents held back that deadlocked the Mayans on f_005 seed 1: a fisher's
    tent with 2 and a hunter's with 1 counted 30 against 31 people (19 of them soldiers), and no
    child was born all game (31 people at minute 180 against 57 before). Each worker after a
    house's first now adds `fed-per-extra-worker` (5) [A].
  - **Dropped:** running `feed` first, which also takes workshop men, cost bread.
- **Clay and wood (`clay-ladder`, script rules).** The Native Americans had no stone, because a
  stonemason must be a clay-worker master. The Mayans had no clay, then lost their only woodcutter
  to the joiner's tent, and built no mill [O: autoplay traces]. The script now builds a clay-worker's
  tent after the woodcutter's. It keeps 2 woodcutters and 1 joiner, and 1 clay worker and 1
  stonemason while clay or stone is under 10. Filling both houses to 3 halved bread.
- **The empty farm.** The Mayans' only farmer climbed to the mill and left the farm empty the rest
  of the game. `ai_may_leave` had counted a store-keeper as his replacement, and keep-staffed only
  takes workshop men [O: f_005 seed 1]. The replacement must now be a man keep-staffed would send: a
  workshop's worker, not named this turn, and not from a kept house unless it holds more men than
  kept there (`ai_kept_spare`) or stands lower on the same ladder (the farmer master in a full farm
  still follows the miller master to the bakery). A man already sent to his house this turn counts
  as staying, so the farm's new trainee frees the master for the mill. An empty kept house may also take the only
  worker of a workshop that makes neither food nor building material, as `staff-empty-food` does.

The land search also has a far fallback: a gatherer that is not a farm, with no site near its good,
tries 30 steps out (`SCRIPT_LAND_RANGE_FAR`). The Mayans' nearest clay lay 21 steps from any free
site.

**A gatherer by its good** [O: the user: the Mayans' clay-worker's tent was "nowhere near the perfect
location"]. Their 38 clay pits lie in one cluster 15-28 steps east of their store; the search, which
ranked sites by the walk from the store alone, put the tent at 14,60, west of the store, 7 steps from
it and a mean 22 from the nearest three clay pits, by the far fallback. No anchor within 6 cells of 3
clay pits is legal even with the trees gone (the pits stand on unbuildable or covered ground); the
legal anchor nearest the clay is 39,62 (22 from the store, a mean 6 from the clay, trees on it)
[O: autoplay probe, f_005 seed 1, minute 1]. A gatherer's site now scores its walk from the store
plus `SCRIPT_GATHER_WEIGHT` (2 [A]) times its men's mean walk (in its walked working area) to the
nearest `SCRIPT_LAND_ENOUGH` of its good: he walks there and back for every good, the carrier once
to the store. A gatherer of stone, clay, ore, gold or berries also reserves a spot among trees
(`ai_room_row`). Not a woodcutter: trees stand all round him anyway, and with the weight the Inuit's
first hut moved deeper into the trees, its builders got no logs from the trunks they fetch, and the
Inuit had no wood until minute 40.

Heirs of Vinland, seed 1, 80 minutes, against the version before: the Mayans' clay tent stood at
39,62 from minute 3 (reserved). That is one of the two anchors within 20 cells of their store a well
can take with the trees gone, and their school, placed differently in turn, took 16,64 by the free
well spot at 20,64, so their well found no place: bread 0 (17), food made 49 (60), births 9 (9).
Vikings bread 29 (27); Native Americans (1) 4 (0); Native Americans (2) 0 (0); Inuit bread 6 (17),
births 29 (31), their clay tent at minute 13. Where good ground is this scarce the well needs its
spots kept free (not done).

**The well by the bakery.** The user saw the Inuit's well stand far from their bakery [O: the user].
The script built the well before the bakery, so the well had no chain partner yet and its search
went round the store. Now the bakery comes first (it stands by the mill) and the well after it, by
the bakery. On Bone Valley seeds 1-2 the mean bakery-to-well distance fell from 35-38 cells to 13-15
[O].

The changes are judged by whether the computer players do what the user asked, traced with
`--trace-sites` (the `ground` line: each gatherer house's workers and seconds since its ground was
seen live), not by the score: over 8 games the scores fell (32724 to 26190) before the last fixes
above, and were not measured again.

## Player actions the engine does not have yet

These actions exist in the original but not in the engine, so neither the human nor a computer
player can take them:

- **Roads.** Building sites, demolition and repair are commands (above). Roads are not modelled,
  and the original's build window tree order and art are not captured (docs/PRODUCTION.md,
  Construction). Brain v2 places sites (below).
- **Family, the rest.** Assign / Detach a home, Look for spouse and Get a boy / girl are commands
  (phase 3). Left out: the newly-weds' Goto_Partner walk and the homeless woman's message 8 and its
  answer (docs/NEEDS.md "Left out").
- **Barracks, the rest.** Recruiting and the twelve rows are commands (phase 3). The original's
  barracks window layout is not captured (the section's positions are [A]), and the barracks life
  bar is not drawn.
- **Soldier Stop.** `combat_stop` exists in the combat code, but no UI control issues it, so it is
  not a command.
- **Go to through the economy's walker.** Go to is one walk order per settler and follows an A*
  path round houses, water and objects (docs/research/movement/pathing.md), but it is still a
  presentation walk at the walk type's pixel speed, not the economy's walker with its step
  timing, road speed and per-step needs cost.
- **Own-house right-click.** Order 0x1e (send the selection into a home, workplace or shelter) is
  not built.
- **Trading and diplomacy.** There are no trade agreements, no foreign store offers, no diplomacy
  changes, and no work-range orders.
- **Scouts.** Scouts have no exploring orders.
