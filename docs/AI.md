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
  it, so a computer player gets the preview's verdict and nothing else. The source test forbids
  `place_world`, `Player_Place_World` and `construction_` in the script player's files.
- Every faction's economy, needs, growth and combat run under the same simulation. The engine has
  no per-player bonus, and the original's top-ups (free stock, soldiers, certificates, spawns) are
  not built.
- A computer player cannot break this rule. It is a `Computer_Think` proc, `proc(memory,
  ^Player_View) -> []Player_Command`. It is given its own memory and the view, and nothing else. The
  harness gives the returned orders through `viewer_player_command` → `player_command_apply`. A unit
  test (`script_player_source_reads_only_the_view`) fails if `computer_script.odin` or
  `computer_script_ai.odin` names the session, the economy, the viewer, the combat state, the
  command world, the placement borrow or the procs that change them.
- Two view procs read `place_world`, and a computer player gets only their answers:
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
    not in the Player_View, and the script player sets no people limit (No people limit, below).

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
state, so the hidden-window harness can give them. The script player's armies march with them
(`ai_war_step`); the per-creature walk's unit test is at the viewer level.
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
| `Command_Plan_Road{x0, y0, x1, y1}` | the build window's Build road row or R, then a click on the start and one on the end (viewer_road_tool.odin) | economy running (`No_Economy`); both cells on the map (`Off_Map`); at least one order laid along the walking path (`No_Road_Cell`: every cell already ordered or paved, unpavable, or he holds 100 orders). |
| `Command_Cancel_Road{x, y}` | a click on one of his road markers, then Remove marker in its window | economy running (`No_Economy`); an order of his on the cell (`No_Road_Order`). |

`Command_Assign_Workplace` on a site is accepted for a builder, and answers `Full` when the site
already holds 12 builders. Any other man is refused (`Under_Construction`), and so is every other
order that names a site as a house, except Demolish.

`player_view_check_place(view, house, x, y)` runs the same check against the view's world borrow
(`place_world`). It is the answer the human's preview shows, so a computer player can test anchors without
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
- **The technology chart** (`unlocks`): the tribe's `JobsAllowsHouse` rows (master job, house name),
  the unlock lines the human reads in the manual and the game's chart window
  (docs/tech_trees/vikings.svg), with what each house takes in and makes and the jobs that work it,
  as its building help shows.
- **The other players' settlers and houses**: cell, owner, class, and whether they are hostile to
  him. People inside houses are left out because the map does not draw them. The engine has no fog
  of war, so a player sees the whole map, as the human does; the view still gives only what a figure
  shows (no needs, stocks or trades).

## Computer players (`src/cultures/computer_player.odin`)

A `Computer_Player` runs once per game second (`COMPUTER_THINK_SECONDS`, matching the original's
once-per-second schedule). It holds:
- its memory;
- `think: Computer_Think`, which is `proc(memory: rawptr, view: ^Player_View) -> []Player_Command`;
- `destroy`.

`computer_player_turn` puts the previous turn's orders and results into the view, calls `think`,
gives each returned order through the `apply` hook (`viewer_player_command` in the game), and keeps
the results for the next turn.

| Name (`--ai`) | Proc | What it does |
|---|---|---|
| `noop` | `computer_player_noop` | No orders: the baseline. |
| `refuse` | `computer_player_refuse` | Each turn, orders that the checks refuse. One of every kind fails the ownership check (another player's settler or house, indices that name nothing). Orders on his own people fail later checks: a woman sent to work, a soldier given a trade, a bonus point he lacks, a detach with no workplace, a trade not on the list, a post for a non-merchant, an attack by a non-soldier, a store button with a bad step, Eat! for a woman, a birth for a woman who is not fertile, Detach a home without one, Look for spouse for a soldier, a home in a house with no family places, a barracks row in a workshop or dwelling. Construction orders that are refused: demolishing another player's house, placing a type that names nothing, placing a menu house off the lattice and off the map, a repair by another player's settler, and a repair of a house at full condition. Its run must equal the no-op run. |
| `script`, `script:PATH`, `script+NAME=VALUE` | `computer_player_script` (`computer_script.odin`) | The rule script (Scripted computer players, below): `config/ai/default.per`, or the file PATH; `+NAME=VALUE` sets strategic numbers at the start (ablations, for example `script+fish-teardown=0`). |

## Watching the computer play: the lobby (`src/cultures/lobby.odin`, `viewer_lobby.odin`)

The lobby (CULTURES_UI_FORMAT.md, "Lobby") runs the computer players in the live, drawn game:

1. Start the game normally: `bin/traditions.exe --game "D:/GOG Games/Cultures"`.
2. Singleplayer, then the beginner scenarios (or New scenario for the free games).
3. Double-click a map, for example Bone Valley. The lobby opens with one row per player slot.
4. Click the helmet icon of the first row: it becomes a computer, so every slot is Computer.
   Clicking any computer icon makes that slot the human again (at most one human).
5. Click the crossed swords (or press Enter).

Every Computer slot gets `LOBBY_COMPUTER_PLAYER` (`script`: `config/ai/default.per`) with seed 1 once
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
    [--ai noop|refuse|script|script:PATH|script+NAME=VALUE] [--out file.csv] [--expect ref.csv] [--expect-hash H]
    [--capture-roads DIR]
```

`--capture-roads DIR` prints each player's road orders, builders (at a site, free, paving), road
wait and stone every 10 game minutes. At the end it pictures, in up to 4 `DIR/roadsN.png` shots,
the spots that show the most cells paved during the run (research/ai/road_planning.md). It also
prints the 50 cells gatherer workers walked most, which of them are roads or road orders, how far
those lie from a gatherer's door and how much other people walk them, and pictures the hottest in
`DIR/gatherpath.png`. The same for woodcutters alone: how many of the cells only woodcutters
walked (the way from a hut to its trees) are roads or road orders, and the hottest of them in
`DIR/woodpath.png`.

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
  - each faction's houses (workers/places, carriers, food) and its goods over all houses by the
    script's names (`end goods`);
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
cells (see Why the Mayans on Heirs of Vinland stop building). It also prints each dwelling site a
script player places, with its walk from the nearest store and the search that found it, and for
one found past the rings why every nearer spot failed (research/ai/dwelling_sites.md).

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
  random stream, so no later number shifts. Re-checked after adding names: no-op and the earlier
  brains v0 and v1 (removed), seed 1, 180 minutes, all still matched.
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
  Under the earlier brain v0 (removed) nobody was killed, and exactly 27 soldiers starved.]
- The first deaths come at minutes 90 (player 0), 97 (3), 99 (2), 110 (4) and 163 (1).
- The stores run out of food, and shoes wear out.

Use **Bone Valley, 180 minutes, seed 1** as the reference run for comparing computer player
versions (about 2 min 15 s with loading).

### Other maps (optional)

Minute 60, run when brain v0 was written [I: with no-op players, as the idle men show].

| Map | Factions | Notes, minute 60 |
|---|---|---|
| m_003 | 5 x Vikings (tribe 0), 14 settlers and 1 house each | 3.4-3.7 game min/s. All alive, no trades above level 0, 9 idle men each, food stored 43-50 each. Total score 848. |
| m_013 (30 min) | 4 slots: 0 and 1 Vikings, 2 Mayans [I], 3 Eskimos; 11-13 settlers and 7 houses each | 4.68 game min/s. All alive at minute 30, food stored 99-110 each, 6-9 idle men each. Total score 972. |

## Earlier computer players: brains v0-v4 (removed)

Before the rule script there were five hand-coded computer players, `--ai brain0` to `brain4`
(`computer_brain.odin` to `computer_brain4.odin`), each adding rules to the one before. The user
retired them on 2026-11-26 for a rule script like the non-cheating Age of Empires II and StarCraft
AIs, and their code and tests were removed on 2026-12-01. Their rule tables, tests and full
measurements are in this file at commit `c00f0d1` (sections "Brain v0" to "Brain v4"). The script
ports their rules (Scripted computer players, below), and `SCRIPT_SN_DEFAULTS` keeps their policy
values: 2 builders, 2 sites at once and one a pass, 120 s before a failed site search is tried
again, 15 fed per staffed food house, a 35 % food bar and 4 pantry units for a birth, the original's
marriage and birth rolls, the bread chain at 40 settlers, 180 s of ground memory, a 20-cell defence
range.

| Brain | What it added | Bone Valley, 180 minutes, total score (seed 1 / seed 2) |
|---|---|---|
| v0 | staffing through Change Trade and school, bonus points, merchant posts | 750 (no-op 457) |
| v1 | homes, marriage, births behind a food gate, Eat! and Sleep! for soldiers, barracks beer | 1620 / 1324 |
| v2 | building: food houses first, births only within the estimated food production, fuller dwellings, reserved builders | 2600 / 3252 |
| v3 | filled workshop places, the technology chart's unlock path, pioneers, a school for certificates, live ground at the food houses, defence, the bread chain | 3799 / 3212 |
| v4 | food-first staffing; no pioneer taken out of a food house | mean 4053 over seeds 1, 2, 4 and 6 (v3 on the same engine: 3791) |

What their runs showed, and the script keeps [O: autoplay, Bone Valley (f_010), 180 and 360 minutes]:

- **Soldiers must be sent to eat.** A soldier never fetches food (docs/NEEDS.md, R5): with no
  orders 27 of the 33 dead were soldiers. Eat! ended it wherever a store held food (brain v1).
- **Homes make food last.** At home one food a woman carries becomes 2 pantry units of +5000, against
  +2000 for a meal at a store. With homes (brain v1) the food averages of the four tribes that had
  food rose from about 2400 to 2900-5600.
- **Births follow food production, not stock.** Brain v1's player 0 bred on the mission's starting
  food and starved (score -86); brain v2 counted each staffed food house as 15 fed, and player 0
  grew from 22 to 74-80 with nobody starved.
- **A 50 % food bar holds every birth of a working tribe.** Settlers eat only below 25 %, so a
  tribe with every man at work settles near 40-45 %; with no bar test at all player 0 starved 17 at
  360 minutes. The bar is 35 %.
- **Food houses keep their men.** Brain v3's first version filled the material tents with men who
  had the hunter and fisher trades, so no food house could be staffed: player 0 fell from 74 alive
  to 20.
- **Food houses run out of ground.** Full hunters' and fishers' tents exhaust the game and fish;
  one whose door has not seen it for 180 s counts for nothing. The look is from the door, since the
  house's own cell lies inside its footprint.
- **Food tents stay in the near rings.** Tents in rings 21-40 cells grew the tribe but lost men
  killed at the far tents: player 0 at 360 minutes 17 alive / 77 dead (seed 1) and 13 / 65 (seed 2),
  28-30 of the dead killed at or near those tents. Since the user's no-limit rule ("Where sites
  go"), a food tent that finds no site in the near rings takes one farther out after all
  (`ai_search_beyond`); the near rings still come first. That reverses this measurement for
  those tents and is not measured.
- **Change Trade and its Assign go out in the same turn.** Change Trade frees the man at once, and
  the staffing pass sent him back to the house he had just left: 47-119 moves a player (brain v4's
  first food-first rule).
- **A failed site search waits before it is tried again.** Without the 120 s wait brain v3 ran at
  0.17-0.34 game minutes a second.

## Scripted computer players (`config/ai/default.per`, `src/cultures/computer_script*.odin`)

Selected with `--ai script` (or `script:PATH`). Like an AoE2 AI script: `(defconst ...)` and
`(defrule facts => actions)`, evaluated every game second in file order, with goals 1-32, timers 1-16,
strategic numbers (`set-sn`) and `disable-self`. A script that does not parse is refused with its
line. The engine side keeps the always-on services that need no rule: staffing, builders, homes,
soldiers' meals and sleep, beer, bonus points, merchant posts. It also gives each man one owner a
turn. The rules port those of the earlier brain players (above): food first, two build passes, the
bread chain, the technology path, barracks, defence and births; not their schools (below).

**No school: Change Trade (the user's rule).** The computer players build no school and send nobody
to one; higher level houses are staffed with the Change Trade order [O: the user: the bots should not
build schools, they should use the change job order to staff higher level buildings, i.e. a master
farmer is ordered to become a miller]. The `build-school` and `enroll-certificate` rules left
`default.per` and the staffing pass enrols nobody (the actions stay in the script language; a
school already on the map stands unused). The staffing pass (`ai_staff_house`) sends a man who
already works the house's trade first, a master before a trainee, then anyone whose Change Trade
list has it, nearest first within each; the men of a house whose good is gone (`ai_land_dead`,
`ai_dead_food`) count as free for a house of their trade, but not its last man while it still holds
goods to carry out (`ai_dying_house_man`) [O: the user saw the Mayans build a new woodcutter's tent
and hire rookies while the old tent's master, the tent about to be torn down, stood by; at 500:39
four master woodcutters and two trainees stood without work beside the new tent]. `pioneer` staffs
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
then a stone collector's hut if it has none (`default.per`). The brains and the script alike had relied on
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
while he has none (`default.per`). Where trees stand on its best spot it is reserved first and the
site follows once they are cleared.

Its site was at first placed before it could be paid for, like the first woodcutter's hut, and so
were the first bakery and well. In the user's game on Bone Valley (f_010) that froze the Mayans' building
[O: the user, the live game API at 168 minutes; research/ai/mayan_unpaid_mill.md]. Their mill stood
at 24 of 30 steps, waiting for clay they had no clay worker's tent for. Both their builders stayed
at it, since a builder keeps his site until it is done. The shoemaker's site beside it never got a
builder, and the two sites filled the `max-sites` limit.
The user: "starting to build a building for which you don't have the resources for is stupid".
Now only these sites are placed unpaid: the first woodcutter's hut, whose builders bring fallen
logs, and a store when he has none (`ai_may_pay`), and a huntsman's site whose pelt a salvage pays
(`ai_pelt_salvage_site`). Every other site waits until the store holds its materials, the mill
included. A reserved spot (`ai_tend_plans`) is checked again when its trees are
gone, since the materials held when it was reserved may have gone to other sites.

In the next game the Mayans had no mill and no site, and still no clay worker's tent [O: the user].
Its site search fails all game: on Bone Valley no clay lies within reach of their base. Their
nearest walkable clay is 104 steps away, beside the Vikings' store; the two nearer clay pits can't
be walked to [O: autoplay f_010 seed 1 and a probe; research/ai/mayan_unpaid_mill.md]. The user saw
clay rocks inside the Mayans' base: those are the two nearer pits, 41 and 50 cells from the store
and 2 clay each. A gatherer's site wanted 3 placements together, so the search never took them. The
land search's last fallback now takes them (below).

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
and once every house of his row is full and none is being built, another goes up, but a gatherer's
house only to replace one whose good is gone. No rule places a site of a row that gathers from the
land (woodcutter, stone collector, clay worker, miners; not shepherds, farms or food houses) while
a site of it is being built or a house of it still has its good within its men's reach
(`ai_gatherer_live`, refusal `Gatherer_Live`); build-workshop skips such a row [O: the user saw
the Vikings add a second woodcutter's tent beside a full one with trees in reach and staff it with
three trainees; docs/research/ai/second_woodcutter.md]. A tribal building that keeps its own logic
and employs only a gatherer's trades counts as that gatherer's house (`ai_house_row`): in
house-count, `ai_gatherer_live`, the first wood hut and the land memory. The Native Americans have
two woodcutter's tents in the data; the second, `indians_worker`, keeps its own logic and picture
(the user: leave it out of the tree), and the AI had put an empty variant tent beside it [O: the
user, Bone Valley P4]. A reserved building spot no woodcutter
reaches needs no tent either: the nearest tent's men walk out to it (Spots reserved while their
trees are cleared, below). Shoes are no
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

**Peace treaty and attacks (the user's rule).** The original's computer player attacks only where
the mission gives it AI Attack tasks (research/ai/computer_player.md §5.3); the user asked instead for
a 30-minute peace treaty after which the computer players attack each other when they believe they
are strong enough. The treaty is the game's, for every player (docs/COMBAT.md "Peace treaty"); the
`attack` action (every 3 s, `default.per`) does nothing while it holds (`view.peace`). After it, every 10 s, his fit free soldiers on the map (not in a
house, no errand, food and rest at least half) except the `defend-keep` (2) nearest home form an army
if there are `attack-min` (4) of them. Nobody stays home while nobody could strike back: no player
who is not his friend (his attitude below 70) has an army's worth of soldiers on the map by his own
measure (`attack-min`, two at least), and none had for 60 s, as soldiers eating or asleep in a
house are not seen (`ai_watch_threat`, `SCRIPT_THREAT_HOLD`) [A]. Before, in the user's game on
f_005 at 854:37, the Mayans held 15 soldiers to the Vikings' none, 11 of them archers stationed in
towers (never in an army); the 4 free spearmen were the whole field, 2 stayed home, 2 were too few,
and no army set out though the Mayans and their Inuit allies would have won [O: the user; the
game-state API]. The end report's `none_kept` counts the armies formed keeping nobody home. A
human with 1-3 soldiers can still raid a home left empty. verify43 against verify41 (9 games of
300 minutes; the runs repeat exactly) [O: autoplay]: 5 armies kept nobody home, in 4 games, and
only those 4 played out differently. On f_005 seed 2 the Mayans did so twice and killed 28 more
Native Americans (77 alive → 53; Mayans 155 → 150). Over all games killed 2066 → 2099, houses lost
823 → 841, armies 67 → 69, alive 1098 → 1070, score −49868 → −51367 (the attacked lose score). Letting each stationed archer stand in
for one of the men kept home instead (verify42, against verify41) made every army of a player with
towers bigger, not only the ones that would not have formed (18 of those): the f_001 garrison, 12
archers in its towers, wiped player 0 on seeds 2 and 3 (108 and 156 alive → 0), and on f_005
seed 2 the Mayans, home emptied, fell to the Native Americans (155 → 3); alive 1098 → 787, score
−49868 → −54698. A soldier in no army is sent to eat, then to sleep, until both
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
only for the closest such player, measured from his base to the house it would go for (or, with no
house left, to the nearest of his people), and only if it is `attack-ratio` (150) percent as strong
as the defence there; when it is not, there is no attack, and no farther player is picked instead
[O: the user: "the bots should always only attack the closest enemy base and should be better with
clearing out remaining buildings of defeated foes"] (`ai_war_target`). Before, it went for the
weakest player, then the one with more houses, then the nearer, so armies crossed the map past a
nearer enemy.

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
of the kind near the house it would go for has no defence: the army finds no defender there and
tears his base down (below). Earlier still, such a player was not attacked at all unless
an army had already beaten his defenders: in the user's game on f_005 the Mayans, with 38 soldiers
after the treaty, sent armies only to the two Native tribes, never to the Vikings, who had no
soldier near the house an army would go for [O: the game-state API; how the Mayans came to count
the second Native tribe as beaten was not seen, U]. The march follows the walking way to the goal, the nearest such target within 25
cells of that house (a house's door, `ai_house_goal`): the walking distances are flooded from the
open cell nearest the goal (again for a new goal or every 60 s). The army first gathers at the soldier nearest its middle; once two thirds of it stand within
4 cells of the rally point, or after 60 s for the slowest, the next rally point is the cell within 12
cells of that soldier that is fewest steps from the goal [A] (`ai_war_march`). Each soldier walks to
his own cell round the rally point, the open cell within 3 rings of it [A] nearest him that no other
soldier of the army took (`ai_war_slots`), as the original's computer player scatters each
soldier's goal from the task cell [V 0x460d5a, 0x461ed3]; sent all to the rally point itself, the
army walked one path as one stack and stood on one cell [O: the user; research/combat/stacking.md].
When no soldier can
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
them). One with houses and nobody on the map (all dead) is a target too, so the houses a defeated
foe leaves standing are torn down by the nearest army and free the land [O: the user, as above];
before, he was none, and his houses stood for the rest of the game. A player is eliminated once nobody
of his is left (needs_world.odin, 0x41b92d); his children grow up before they can be killed.
A player with no house left fights on: his soldiers' middle stands for his base (`ai_soldiers_middle`),
so his army's war goes on from where it stands and "home" is there. Before, the attack rule stopped
as soon as he had no base, and a war under way was never stepped again [O: the user's game on
f_005 at 218:38, Player 1 (Native Americans) with 18 spearmen, no house and no civilian left, its war
on Player 0 under way, stood idle in Player 0's base, which had no soldier]. And his army does not
stop (the user's rule, `ai_houseless`): every free soldier on the map may join, however hungry or
tired; nobody stays home; the food rule does not hold an army back; it sets out with no sleep or
meal first; hunger or tiredness takes nobody out of it, and nobody in it is sent to eat or sleep;
and the next army is formed without `SCRIPT_WAR_REST`. A soldier in no army is still sent to eat or
sleep below the low lines (30 food, 25 sleep), not topped up to war fitness.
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
  goes for that player with no defence; the nearer player goes first, though a farther one has more
  houses; one with a house and nobody on the map is still a target, and so is one with a woman left
  and no house. `script_attack_waits_out_the_treaty_and_goes_for_the_closest_enemy`: the closest
  player, too strong, gives no attack, though a farther one is weaker. `script_an_army_walks_to_a_door_and_passes_over_a_house_out_of_reach`: on a map, the army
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
- The first mill, bakery and well are placed as soon as the build window offers them and the store
  holds their materials (`ai_may_pay`). Placing them unpaid was tried and dropped: see "The first
  mill when it is unlocked".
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
- No bakery or mill beside one that waits (`ai_copy_waits`, as build-workshop: still being built,
  a place open, not measured for a whole window yet, or short of flour or grain most of last
  window). Flour and grain piled in the stores while the houses lacked them (fetched too slowly,
  not made too slowly), so the stock tests stayed quiet, food did not rise, and bakery after
  bakery went up [O: the user saw the Vikings build far too many bakeries in an 874-minute f_005
  game; verify39 f_001 seed 2: the Vikings' 6 bakeries by 4 mills and 2 farms, mills mostly
  without grain, bakeries without flour, the first bakery baking 355 and the last two 37 and 29].
  verify40 against verify39, 9 games of 300 minutes [O: autoplay]: bakeries standing at the end
  46 → 15, those that baked under 50 17 → 2, the most one player had 6 → 4; starved 2 → 2, the
  average food bar 63 % → 61 %. Per surviving player half the bakeries baked 70-90 % of the bread
  (f_001 seed 2's Vikings 1018 with 6 → 687 with 3; seed 3's 1198 with 6 → 995 with 3): the extra
  bakers' own fetching had carried some flour. Fewer players survived the war (22 wiped out against
  18), so the run totals (people 1330 → 1098, bread 5247 → 2903) are not the chain's.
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
another 1200 s (`no_clear`, whose lapsed entries are dropped), since the same search would find the same spot. A well's reservation
counts the trees on the cells its water holes would be dug as on the spot too. While a spot
waits (`clearing-waiting`) every woodcutter's tent takes 3 men instead of 2. A gatherer clears a
spot `CLEARING_REACH_FACTOR` (2 [A]) times as far from his door as he searches for other work
(`clearing_reach`) [O: the user: the Vikings' barracks spot at 268,248 waited in uncut trees from
minute 46; their only woodcutter's tent, 249,214, was full (3/3), no man was free for a second tent,
and the spot lay beyond its ground]. A spot beyond that reach is cleared by the woodcutters of his
staffed woodcutter's tent nearest it, however far (`clearing_far_woodcutter`); they take the trees on
it, or cut their way in from the reachable tree nearest it within 32 cells, and a tree they cannot
walk to is left out once tried [O: the user: "woodcutters should be able to go outside their work
ranges to clear trees blocking a building site"]. Before, `build-clearing woodworker_tent` put a
new woodcutter's tent by such a spot; that action is gone, since a second tent of the row while one
has trees is not built (`ai_gatherer_live`, the user's rule). This is an order the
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

**Repair.** The script repairs his damaged houses, as the original's AI does: a finished house below
full condition wants 2 builders (`SCRIPT_REPAIRERS`) [V: research/ai/computer_player.md §3.3]. A
house counts the builders repairing it, which the view shows as the map does (`repairing`,
`repair_house`), and those sent to it that turn. An idle crew builder repairs the nearest damaged
house that still wants one (`Command_Repair`), before he goes to a site. A house whose door lies in
a known enemy's keep (`economy_near_enemy`, the gatherers' rule: 12 cells of a hostile soldier, 15
of a hostile house) waits: in verify45 builders went to houses the f_001 garrison was hitting, its
attack orders rose from 216 to 1987, and player 0 was dead by minute 41 in every seed. With the
hold (verify46) player 0 on f_001 still falls in seeds 1 and 2 of 3: the garrison's war ends
earlier and its next attack comes before he has soldiers (research/ai/repair_verify45.md). The
user chose to keep repair as it is. While a house wants
repairers and no site stands, the crew's carriers change back to builder, only as many as the idle
crew builders leave wanted. The crew carries at a store only when nothing is to be built or repaired.
A builder at a repair is not free: no other rule takes him, and he stays in the reserved crew.
Before this the script never repaired, and the user asked for it [O: the user]. `repaired` counts
the orders (end script line, game API).

### Where sites go

- **No limit on how far** (the user's rule). The rings round his doors (3-20 cells, 21-40 for a
  gatherer or `build-far`) come first, round every door in turn. When none has a site, the search
  goes on in the rings past them, round the first door only (`ai_search_beyond`), so the base grows
  into free land instead of stopping when its rings are full [O: the user: "the bots do not expand
  into free land"; asked whether to found stores at the edge or turn the outposts on, "remove the
  limit"]. Those sites keep `SCRIPT_HOSTILE_KEEP` off hostile houses and soldiers and off his farms'
  fields, and a gatherer's still needs its good. The game's own placement rule still holds for him
  as for the human: one of his people must stand within 40 cells of the site (`Too_Far`,
  `construction_check_place`), so the base spreads outward as his people go there, not in one jump
  across the map. The rings stop there too: past his farthest person's ring plus the vicinity, at
  the map's size at most (`ai_people_reach`). No new store is founded for it, so a house beyond
  every store carrier's reach has its own men carry its goods to a store.
  - A rule that tries several rows (a dwelling, the largest first; a school; a barracks) tries
    every row's near rings before any row's far ones (`ai_place_rows`), so a smaller dwelling by
    the base beats a larger one far off.
  - A ring is now walked along its own cells only, in the order the square's scan took them, so
    the far rings cost O(reach^2) rather than O(reach^3); the walk test runs before the house
    and hostile tests. Results within 40 cells are unchanged.
  - Unit test `a_shepherd_s_site_goes_beside_the_flock`: a flock in the map's far corner, beyond
    the near rings' reach, now gets a shepherd's site beside it (before: none).
- **Dwellings where their families walk least, off other tribes** [O: the user: "The bot is
  expanding too aggressively. It sort of looks forced. He builds residences close to the enemy
  bases. Far away from food storehouses."]. Two causes in the code:
  - The keep-off counted hostile houses and soldiers only, and nobody is hostile during the
    30-minute peace treaty (`combat_hostile`), nor is a neutral tribe after it. Most homes go up
    in that time, so nothing kept them off another tribe's base. A dwelling now keeps
    `SCRIPT_HOSTILE_KEEP` (25 cells) off every other tribe's houses, friend or foe
    (`ai_near_foreign` in `ai_find_site`). Other rows keep the hostile-only rule.
  - `build-dwelling` searched round an important worker's workplace only (below), and the
    highest-ranked are food workers, whose tents stand farthest out, by their game and fish. The
    search past the rings ran round that tent too, and the store never counted.
  - A first fix capped the search round the workplace at 20 steps' walk from a store. The user
    turned it down: "I did say one time that the bot should optimize walking distances. Try
    again." [O: the user]. Now a dwelling's site is the one with the least walking for its
    families (`ai_home_cost`). Per meal of a husband [I, from the rules in docs/NEEDS.md]:
    - he walks from his work home and back twice (`SCRIPT_HOME_WORK_TRIPS`): sleep falls twice as
      fast as food (food loss is halved), and he eats on a home visit only below 7000, so on one
      visit in two;
    - his wife makes one food run from the nearest store and back (`SCRIPT_HOME_STORE_TRIPS`): a
      carried food is 2 pantry units, his meal and hers;
    - every other family a larger dwelling holds counts both from the stores, since whose
      husband moves in, and where he works, is not known yet, and most work stands round them.
    So a site costs 2 × the walk from the workplace's door plus (3 × families − 2) × the walk
    from the nearest store's door. With no workplace named, only the stores count. The search
    runs round the workplace's door and round every store's door, off the green land first and
    then on it, and past the rings round the first store's door with no limit
    (`ai_search_beyond`). Every site any of them finds is scored the same way and the least
    costly wins, so a site just past the rings round the store beats one by a far fisher's tent.
    The rings of each search stop once no site in them can beat the best found
    (`ai_home_bound`: a walk is never shorter than the cells between its ends). Before, the first
    search to find any site won, and the search past the rings ran only when no ring round any
    door had one: the Mayans put three-family homes by their fishers' tents at the lake, 72-86
    steps from their only store [O: the user, live f_010; autoplay f_010 seeds 2-5,
    research/ai/dwelling_sites.md].
  - **A workplace that runs dry** (`ai_runs_dry`: a fisher's or huntsman's tent, or a gatherer of
    stone, clay, ore or gold, whose good does not grow back) stands for only part of the
    dwelling's life, and the family then works elsewhere [O: the user: count that food tents run
    dry]. One of his two trips (`SCRIPT_HOME_DRY_WORK_TRIPS` [A]: about half the dwelling's life)
    counts from the workplace, the other from the stores.
  - What it gives, for a worker 32 steps out: a one-family tent goes by his workplace when it
    lasts (a workshop: 2 × 0 + 32 against 2 × 32 + 0), and by the store when it runs dry (1 × 32 +
    2 × 0 against 1 × 0 + 2 × 32; any share below 3/4 does the same). A house of two or more
    families goes by the store either way.
  - Unit test `a_dwelling_goes_where_its_families_walk_least`.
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

### Rules that pick a row agree with `ai_place`

A review of the site placement code found rules that tested less than `ai_place` does, so a row
could pass the rule and still be refused [I: read from the code, not seen in a run; untested in a
game]. They now agree:

- **Picking one row.** `build-workshop`, `build-food` and `build-path` test `ai_row_payable`: paid as
  `ai_place` pays (`ai_may_pay`, so the first woodcutter's hut counts as paid there too), no spot of
  the row reserved (`Planned`) and not held back by the pelts kept for a huntsman's tent
  (`Pelt_Reserve`; a first store is exempt). Before, a row `ai_place` refused left the pass
  placing nothing while another row could have gone up. `build-path` counts the two new refusals in
  its own tally.
- **The pelt reserve holds every site.** An outpost gatherer's site, an outpost store and a spot
  reserved while its trees are cleared (`ai_tend_plans`) are placed outside `ai_place`; they now
  wait for the pelt reserve too. A reservation made before the hold waits for it, and is dropped
  after `SCRIPT_PLAN_PATIENCE` as any other.
- **The staffing test for a new food house** (`ai_detachable_for`) counts only a worker the staffing
  pass would send (`ai_food_staffer`): not named this turn, and not from a kept house.
- **The first wood site** in the kit reach check (`ai_first_wood_site`) counts a tribal woodcutter
  house through `ai_house_row`, as `ai_first_wood_hut` does, so a tribe whose only woodcutter is
  `indians_worker` no longer counts as without wood there.
- **The far land fallback** near the base counts the trees as gone for a reserved spot, as every
  other fallback and the same search past the rings did.
- **pursue-kit's step.** A kit house whose site `ai_place` refused shows `Retrying` only when its
  search failed now or lately; any other refusal (the site limit, a reserved spot, the pelt
  reserve, room left in a food house) shows `Refused`, and the autoplay trace adds `refusal=`.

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

Bakeries still multiplied (up to 7) through `scale-bread`, which this check did not cover; it now
does (the bread chain, above).

**Carriers for every workshop short of an input.** Every workshop with an input store takes one
carrier besides its worker [M 16.3: "max. 1"; `house_takes_carrier`]; gatherers' huts, mines and the
shepherd, fruit and mushroom huts take none. `staff-chain-carriers` filled that place only at
bakeries, mills and the houses feeding them. After them it now gives a free man as carrier to any
other staffed workshop that was short of an input most of the last window, while food is not
wanted; no worker leaves another house for it. 240 minutes, f_005, all players, before this rule:

| Seed | Carriers before/after | Total score before/after | Examples (player 0, made) |
|---|---|---|---|
| 2 | 22 / 27 | 5134 / 4979 | potter 50 / 100, breweries 20 / 88 |
| 3 | 23 / 42 | 5569 / 6089 | joiner 134 / 203, shoemaker 37 / 59, brewery 0 / 67 |
| 4 | 23 / 32 | 5425 / 5155 | iron smelter 38 / 59 |

Goods made rise; the score, which counts people and stores too, moves either way.

A workshop rests while his houses hold `enough_stock` (10) of its product and its every worker is a
master (`ai_resting_workshop`, the engine's `workshop_has_enough`: tools, shoes, military goods,
beer). Its carrier has nothing to carry, so `staff-chain-carriers` takes him before anyone else
for either kind of workshop above. When neither wants one, he goes to the nearest store with a free
place. A resting workshop gets no carrier [O: the user: a carrier should leave a spearmaker's
workshop while the faction holds 10 spears].

**Free places are filled.** `fill-places` gives each workshop with a free place the nearest free man
with its trade on his list, one per house and pass. It runs whenever no empty food house waits for
`staff-empty-food` (`food-staffing-open`), no longer only while a house is still locked
(`unlock-lines > 0`). A man who could work a food row goes into a non-food house only while more
such men stay free than `food-reserve` (2) and, while food is wanted, than the men his food houses
and food sites can still take (`ai_food_takes`: a food house's free places where a free man has its
trade, and each food site's places). Every civilian may learn hunting, so before, while food was
wanted (most of a game on Heirs of Vinland), every civilian was held for food places that did not
exist [O: the user saw the Mayans keep 81 civilians idle beside free places;
docs/research/ai/mayan_idle_men.md]. Places that need a certificate a civilian cannot get (gold
miner, stonemason, berry collector, priest) stay empty: only a school teaches those, and the
computer players use none.

**Enough tools, shoes and military goods: the master rests.** A staffed workshop works on while
it has inputs, and a store takes any amount (docs/PRODUCTION.md, Storage: no limit), so a weapon
workshop piled up goods no recruit came for [O: the user saw 139 spears and 43 bows in the
Vikings' stock and 66 bows in player 1's, and called it wasteful], and player 2's Native Americans
held 93 wooden tools for 19 men at minute 57, made by one joiner master [O: the user's game, API].
Tools, shoes and military equipment are made only in limited numbers, so as not to waste finite
goods like iron [O: the user]. The first answer was the script's: at 10 held the workshop gave its
men back, and below 5 it took them again. A busy workshop never let its man go, since he refilled
the output row as the carriers emptied it (f_001's player 0 made 230 tunics, 19 always in the
house [O: verify37]). The user keeps such buildings staffed instead: the worker becomes a master,
then sits in the house while his faction's stock of his good over all its buildings is high enough
[O: the user]. That is now the engine's rule for every player (docs/PRODUCTION.md, Workshop
cycle): the script keeps these workshops staffed like any other, and a master rests while his
player holds `workshops.enough_stock` (10 [A]) of the product.

verify39 (the rule) against verify37 (the script's cap) and verify36 (no cap), 9 games of 300
minutes [O: autoplay]:
- At the end every player held 12 or fewer of each tool, shoe and military good, apart from one
  player's 22 spears and 18 bows (f_010 seed 3). Over all games: tunics 240 → 48, leather armour
  64 → 39, iron 54 → 129 and wood 746 → 939 left unworked; wooden tools 69 → 106, with more players
  alive near the 10 each.
- Men armed 452 / 393 → 466; killed 1997 / 1892 → 2206; people alive 1509 / 1693 → 1330. The war
  decides who survives, so these totals swing from run to run.
- Men wearing shoes at the end 188 / 199 → 80 and shoes made (houses standing at the end)
  1106 / 1028 → 453; wooden tools made 2053 / 988 → 1332, men with a tool 194 / 154 → 170. Only 2
  shoes were held over all games at the end, so the shoemakers were working, not resting. With no
  stock built while a tribe is small, one shoemaker does not keep up once it passes about 150
  people [I]. Asked whether the threshold should grow with the people, the user kept 10 [O: the
  user].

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
ground-memory seconds (180) is salvaged (Salvage, below; `demolish-exhausted` in `default.per`,
`ai_demolish_exhausted`; `ai_land_house` decides which houses are watched; a shepherd's is known by
its own jobs). A good that grows back counts as long as anything in reach will grow into it
(`Land_Growing`). Sheep wander like game, but a shepherd's house far from any sheep never shears
again, and nothing else of the AI's uses it [O: the user saw useless shepherd's huts]. The whole
search, not the 15 steps a new site needs, so that a flock wandering off for a while does not bring
down a hut that shears [O: a flock swung 5-22 steps from its hut, verify16]. The user saw a
stonemason's tent left with no stone in reach [O: the user]. 40 cells is
the default trade's search radius (JobWalkRange 100 × 0.4 [A]). The rule is the computer players'
only; a human player tears down his own houses. Hunters and fishers are left out: their food comes
from animals, and release-dead-ground looks after them. In the first 30-minute run on Heirs of
Vinland (seed 1) the rule counted them in, found no food lying on the land, and the Inuit tore down
their hunter's tent and a fisher's tent (3 demolitions, 1 birth against 9 before) [O: autoplay].

**Salvage, then a new site.** Every dead house the computer player takes down goes the same way:
a land gatherer's or shepherd's house here (`demolish-exhausted`), and a fished-out tent or a
huntsman's tent with no game (`release-dead-ground`, below) [O: the user: "buildings whose
gatherable resources don't regenerate should be salvaged once it has no more gatherable resources
in its range"; "spent gatherers keep their workers until its storage is emptied. then it gets
salvaged. Only after this, a suitable location for a new gatherer of that type is determined and a
new building should be queued"; "buildings targeted for salvage should not be salvaged until their
storage is emptied. carriers should prioritize emptying buildings that are targeted by salvage
operations and the resulting construction materials. only after the building is emptied and
salvaged, should a new spot be searched."; asked whether a house that waited for a replacement
should also search only after the salvage: "Yes, search after"]:
1. It is targeted for salvage (`ai_target_salvage`, `Command_Salvage`) and takes nobody new (but
   the one man of step 2 when it has none left). It
   keeps its men: none leaves it for another house while it holds goods (`ai_salvage_holds` in
   `ai_may_leave`, `ai_spare`, `ai_dying_house_man` and the movers that take a dead food house's
   man). They stop working and carry its goods out, whatever row they lie in, and his store
   carriers fetch from it before anything else, then pick up the refund piles of a salvaged house
   before anything else (docs/PRODUCTION.md, Salvage first). Store carriers do so only within
   their store's range, as every fetch; a targeted house farther out is emptied by its own men.
2. It comes down only once it is empty: no whole good a store takes in any row and none of its men
   carrying one (`ai_house_empty`). No time limit tears it down with goods in it: a fished-out
   tent once went after three ground-memories and a huntsman's tent after twice game-teardown,
   goods or not. A pelt in a refund lay on the ground where builders did not count it [O:
   verification autoplays, f_005], so a tent never came down with pelts in it either.
   One holding goods with no man of its own left gets a free man (`ai_salvage_man`, through
   `ai_staff_house`; `ai_staffing_held` lets him in), who carries them out like its own men, to
   the nearest store with room however far (`nearest_storage_with_room` has no range):
   otherwise it took nobody new, and out of every store carrier's range it stood full for good,
   and a dead land gatherer's house of that kind barred a new one of its row (`ai_gatherer_live`)
   [I, from the code; not seen]. Still left: with no free man who has or may learn its trade, or
   no store with room (research/ai/hunters_without_store.md), it stands until there is one, and a
   man in it waits inside meanwhile. Unit test `an_unmanned_salvage_house_gets_a_man_to_empty_it`
   (compiled, not run) covers demolish-exhausted; release-dead-ground's fisher's and huntsman's
   tents take the same step (`ai_salvage_food`), read, not tested.
3. Once it is gone, a site for a new house of its type is searched for where that row's sites go
   (by its good, sheep, game or fish, in the wider rings too) and placed (`ai_rebuild_salvaged`).
   A failed search tries again after Site-Retry seconds; at the site limit, the next turn. It is
   dropped once a site of the type, or a house of it with its good, sheep, game or fish in reach,
   stands (`ai_type_live`). Nothing else places a gatherer's house before: while a dead one of its
   row stands it counts as live (`ai_gatherer_live`), so the new one goes up only after.

A house whose good, game or fish comes back in reach before it is down loses its target
(`ai_salvage_sync`) and works again. A good grows back when some landscape element that does not
give it grows into one that does, as a sapling into a tree or a picked bush into a ripe one
(`player_view_land_regrows`, read from the loaded resource elements [I]); with `Land_Growing` a
woodcutter's or fruit farm's area is dead only when nothing in it will grow into its good. The pelt
salvage (supply-pelts, below) still tears down a house holding no pelt and no whole product at once.
Unit tests `a_dead_house_is_salvaged_before_a_new_site` and
`script_no_second_gatherer_while_one_has_its_good` (compiled, not run); not checked in autoplay or
a game.

Before (verify20-25, research/ai/teardown_replacement.md), a dead house came down only once a
replacement had been found (`ai_replaced`, the user's earlier rule), searched for from the moment it
was dead, and stood otherwise, its last man sent away once it was empty; a dead house whose refund a
site needed came down anyway (`ai_salvage_wanted`), and from verify25 one whose good never grows
back. On f_010 the Inuit (player 3), who start without wood, built their first woodcutter's tent
from their fished-out tents' refund; with the dead tents standing they had no wood all game
(verify22-24). With salvage (verify25) the totals came back to base20's: 708 warriors armed against
697, people 4583 against 4577; 66 of 134 dead houses came down for their refund, and 40 empty
shells stood at minute 300. The new order salvages every dead house, so none of these stands; it is
unmeasured.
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
- **`build-dwelling`**: the new dwelling is meant for the workplace of such a married worker who
  needs a home (no longer a single one's: a new home goes to a homeless couple or woman, so he
  would not live in it), and goes where its families walk least, his walk to that workplace and his wife's to the
  store counted ("Where sites go", Dwellings where their families walk least). It is the largest dwelling he can pay for (the user's rule): the window's dwellings by families,
  most first (`ai_dwelling_rows`), the first one `ai_place` can afford and place. On f_005 (seed 1,
  240 minutes) player 1 ended with 4 big houses, 2 houses and 2 tents instead of 4 houses and 9
  tents; f_009 was unchanged [O: autoplay].

Bone Valley (f_010), 180 minutes, totals of the five players' scores:

| Seed | Brain v4 (removed) | Script, women look | Script, important men court |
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
(`ai_chain_partners`). Partners are his workshops and sites that make what the new house takes in, or
take in what it makes: the farm and the bakery for a mill, the mill and the well for a bakery.
A house that takes nothing in (a well) also counts the workshops making its customers' other
goods (the mill, for the bakery's flour), so wells go by the mills. Of the sites found round every
centre in a search pass, the one nearest its partners wins (`ai_chain_cost`: per partner good,
the cell steps to the nearest partner's door, summed), not the first found. Before, wells and
bakeries anchored on each other and crept away from the mill [O: the user, Heirs of Vinland;
research/ai/bread_chain_sites.md].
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
  `release-dead-ground` salvages the tent (`ai_salvage_food`; Exhausted houses are torn down,
  Salvage, then a new site): targeted for salvage, it keeps its fishers, who carry its goods out
  while his store carriers empty it first; it comes down once empty; only then is a site for a new
  fisher's tent searched for where fish are, in the wider rings too (`ai_rebuild_salvaged`).

  Before, a fished-out tent came down only with a replacement (`ai_replaced`), so with no water
  with fish left in reach it stood empty for good. The user saw two unmanned fisher's tents of the
  Vikings on Bone Valley, about 150 cells from their headquarters, at 0 of 3 men each, while four
  idle fishers stood 15 to 40 cells from them; no fisher's site went up in the next 20 game minutes
  [O: the user, game API, minutes 801-919]; "those 2 useless tents should have been salvaged" [O:
  the user]. Idle men of the trade not sent to an open tent point to dead ground
  (`ai_open_places` 0; the other staffing gates do not hold a fisher's tent), so they were fished
  out with no replacement found [I]. Far sites, like near ones, need fish within
  `SCRIPT_FISH_RANGE`, so they had fish when placed [V: `ai_search_beyond` passes the row's
  resource to `ai_find_site`]. Typechecked only; not run in autoplay or a game.
- **Huntsman's tents with no game (`game-teardown`, seconds, default 600 [A]).** The user saw an
  Inuit huntsman's tent stand for a long time with no huntable animal in its range [O: the user].
  A huntsman's tent whose game is out of view keeps one man, since animals walk back in, but once
  no huntable animal or cadaver has been within its huntsmen's reach (40 steps from the door,
  `SCRIPT_HUNT_REACH`) for game-teardown seconds, `release-dead-ground` salvages it
  (`ai_salvage_food`; Exhausted houses are torn down, Salvage, then a new site): targeted, emptied,
  torn down, and only then a new tent searched for where game is. `build-food` also puts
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
  - **No tent comes down with pelts in it**: the demolish refund drops them on the ground, 8 to 16
    at a time [O]. The store carriers empty it first. Now no salvaged house holds any good
    (`ai_salvage_food`; Exhausted houses are torn down, Salvage, then a new site).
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
site. Its last fallback is for stone or clay that nothing of his makes, no house of his but a store
and no site (`ai_material_unmade`): a site with a single placement of it in its men's reach, in
the rings out to `SCRIPT_FAR_REACH`, rather than none. On Bone Valley the Mayans' only clay within
80 cells is two rocks of 2 clay each inside their base, 41 and 50 cells from their store; with 3
placements wanted, their clay worker's tent never found a site, and they never had a mill, which
costs 1 clay [O: the user; autoplay f_010 seed 1 and a probe; research/ai/mayan_unpaid_mill.md].
The four clay pay for the mill; the bakery costs stone, of which they start with 10. Not yet
checked in autoplay or a game.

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

### Roads

The original's computer player plans no roads (research/ai/road_planning.md). Ours plans them
(`ai_roads`, every `SCRIPT_ROAD_PERIOD`, 30 s [A]), one road at a time. The user set how he
weighs stone against walking (research/ai/road_planning.md has the rule and its reasons):

- **Footsteps.** Every `SCRIPT_ROAD_SAMPLE` (5 s [A]) he counts one footstep on the cell of each
  of his settlers on the map who has moved since the last sample (`ai_road_heat`). Workers who
  work the land count none (`ai_landwork_places`):
  - a gatherer's (woodcutter, stone or clay collector, hunter, fisher, berry collector): their
    walks to the trees, stones or game move as the land is cleared and serve no other house, so a
    woodcutter's path into the forest is never paved however hot (the user);
  - a farm's: the farmer's steps over his fields made a road across the field from the farm's door
    to a tower's, all of whose heat was the farmer's [O: the user saw it live on f_010; the
    autoplay road trace, research/ai/road_planning.md].

  Their carriers count. The counts
  halve every `SCRIPT_ROAD_HALF_LIFE` (30 min, the user's choice). A cell's count times 5 s is
  about the seconds his people walked over it; times the share of a step a road saves (1 − den/num
  of the needs config's `road_speed`, a third by default; `player_view_road_step_time`) it is the
  walking a road there would have saved.
- **Stone's price.** Stone above his sites' needs (`spare`) and a reserve pays for roads. The
  reserve is twice the mean stone of his build window's rows that need stone, at least
  `SCRIPT_ROAD_RESERVE_MIN` (4 [A]). A stone costs `SCRIPT_ROAD_STONE_SECONDS` (30 walking
  seconds [A], tuned in autoplay to the user's "pave more") × reserve / the stone left above the sites' needs after the road. A road takes
  one stone per two new cells [O: 1.9 to 2.1 cells per stone over four 270-minute autoplays,
  research/ai/road_planning.md].
- **Which road.** Only while he has no road orders left and every site of his has a builder.
  Every pair of his doors at most `SCRIPT_ROAD_MAX` (40 [A]) cell steps apart is scored: one
  search from each door, kept within `SCRIPT_ROAD_DETOUR` (8 [A]) more cells, finds the route
  whose new cells' stone at the price before the road, less their walking saved, is least. A new
  cell costs the search at least `SCRIPT_ROAD_PULL` (half [A]) of its half stone, however busy.
  Cells that are roads already, cannot be paved, or hold another player's marker cost no stone,
  so routes follow and join the roads he has rather than pave beside them (the user: existing
  roads should pull new ones more). Both doors are on the road whenever a road may go on them
  (the user: roads occupy the door hexes). The search itself ends beside a door that stands on
  the house's ground, or where that is cheaper, so the doors are added to the route. Builders pave
  a cell from beside it, so a door on the house's ground is paved too. The pair whose route saves the most walking above its stone's
  price wins, if its stone fits the stone above the reserve.
- **Orders.** One single-cell `Command_Plan_Road` on each new cell of the route (a line between
  its ends would follow the walking path instead). His idle builders pave them as the human's
  would (docs/PRODUCTION.md, Construction, Roads).
- **A road ordered is paved to the end.** While his markers stand he plans no road. Their stone
  (one per two unpaved cells) is owed like a site's: `ai_slot_spare` takes it off his stone, so
  neither a new road nor a new building counts on it (the user: "stones should also be owed to
  roads, so once the bot decides to lay a stretch of road, it does complete it"). The markers
  are withdrawn (`Command_Cancel_Road`) only when the building at either end is gone or marked
  for salvage (the user's one exception); paved cells stay. A building marked for salvage is no
  end for a new road. Before, standing markers were
  weighed again by the walking they would save and withdrawn half paved
  (research/ai/road_planning.md, "Roads owe their stone").
- The autoplay road trace (`--capture-roads`) prints each script player's last look: hottest
  cell, spare, reserve, pairs scored, the best road whose stone fits (price, walking saved,
  cells, stones; ordered only if it pays) and markers withdrawn, and how many cells all players
  paved with how many stones. For every player it also prints
  how many of his standing houses' doors are roads, how many more have a road beside them, and
  how many doors he has. Each road a script player orders is printed once: the houses whose
  doors lie nearest its ends, its cells, and its heat split by walker (builders, carriers,
  workers, soldiers, everyone else; `autoplay_road_walkers_trace`).
- Road orders are building work for the builder crew (ai_builders): while any stand, an idle crew
  builder is not sent to carry at a store. Before this, the crew carried whenever no site stood,
  so no builder was ever idle to take a road order [O: the user saw no road built].
- Buildings and repairs come before roads (the user: "builders should prioritize actual
  buildings and repairs before roads"). A crew builder who is paving is free to be sent to a
  damaged building or a site, as an idle one is; he paves only while no site or repair wants
  him. The engine's idle builder takes the nearest order, road or site, as in the original
  (`construction_idle_builder`), so a road beside him used to win over a site farther off.
  Human players' builders still choose that way.
- A builder who is paving counts as having work in the needs check, as a merchant does; without
  it he went on the no-work wait at every task boundary and never fetched his stone [O].
- A paving builder is busy to the script, as a repairing one is (`ai_building_errand`): he is not
  free for a workplace or trade (`ai_free`), counts with the builders at work in the crew, and is
  not sent to carry. Before, only repairing was checked, so a staffing rule could take a paver
  and end his paving (read from the code; not seen in a run).

On f_010, seed 1, the script players paved 265 cells in 60 minutes under the rule before this
one (busiest house to its nearest store) [O: `--capture-roads`].

## Player actions the engine does not have yet

These actions exist in the original but not in the engine, so neither the human nor a computer
player can take them:

- **Fences, water holes.** Roads are commands (above): the human plans them with the road tool, the
  script player with its own rule (Scripted computer players, Roads). Fences and water-hole orders
  are not modelled. The original's build window tree order and art are not captured
  (docs/PRODUCTION.md, Construction).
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
