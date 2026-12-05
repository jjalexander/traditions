# Combat (first slice)

A soldier of player 0, selected, attacks another player's creature on a
right-click. He walks next to the target, turns to face him, and swings his
attack set until the target dies. Idle soldiers run the original's idle cycle
(Waiting with its wait animation, then one Soldier_Guard pass), so they strike
enemies in reach, charge enemies within 12 cells and answer attackers. Life,
damage and death follow the original as read in the combat research
([research/combat/SPEC.md](research/combat/SPEC.md), cited below as SPEC, and
its corrections [research/combat/remaining_mechanics.md](research/combat/remaining_mechanics.md),
cited as findings). A soldier ordered onto a hostile house hits it until it
falls (see Buildings below; [research/combat/buildings.md](research/combat/buildings.md)
is cited as buildings). Every value is in `config/combat.yaml`, which the game
re-reads while it runs.

| File | Contents |
|---|---|
| `src/cultures/combat.odin` | Pure rules and per-creature state: damage, hostility, targeting, facing and turning, the attack state machine, the idle cycle (Waiting, the selector, Soldier_Guard), Stop, the right-click decision, blows, arrows, death; houses' condition, the house attack (task 44), fire stages and the forced exit predicate. |
| `src/cultures/economy.odin` | `economy_eject_house`, `economy_destroy_house`, `economy_house_closed`: occupants out, links and errands dropped, entry refused. |
| `src/cultures/combat_config.odin` | `Combat_Config`, its built-in defaults, the YAML loader with inheritance, the attack resolved against the animation data, and the exporter. |
| `src/cultures/yaml.odin` | A strict reader for our config YAML subset and the typed `Config_Reader` getters (reusable for other configs). |
| `src/cultures/viewer_combat.odin` | Session glue: bodies from walkers, wait animations from the walk data, orders to walkers, the selector's needs (beer, hungry message, Sleep), attack, turn and wait poses, death, hearts, reload, the smoke case. |
| `config/combat.yaml` | Every combat value, commented. |

## Timing: the coordinator's choices

The original swings in ticks of 83 ms; the engine counts seconds in its 60 Hz
step and keeps remainders (docs/ODIN_FOUNDATION.md). For this slice the
coordinator fixed:

| Constant (combat_config.odin) | Value | Meaning |
|---|---|---|
| `ATTACK_FRAME_SECONDS` | 0.083 [A] | One attack frame per original tick, as everywhere else in the engine. |
| `ATTACK_IMPACT_FRAME` | 9 [A] | Attack_Infantry's frame with Event 134: the sword fully extended, entered at 9 x 0.083 = 0.747 s. Used only when a set has no blow Event; the shipped sets' Event lines are [D]. |
| `ATTACK_RECOVER_SECONDS` | 0.33 [A] | The last frame is held this long before the next swing. |

All three are [A: coordinator's choice; original swing period unknown], listed
in docs/TO_MEASURE.md with the probe recipe that settles them. Every other
guessed value is tagged [A] in config/combat.yaml and listed there too.

A swordsman's swing plays the set's 11 frames in its own order (sprites
8 9 10 11 12 13 14 0 2 4 6 within each direction block), lands the blow at
0.747 s, ends at 0.913 s and holds until 1.243 s, when the next swing starts if
the target is still in reach. In the config these become `swing_seconds`
(0.913, the frames spread evenly over it), `impact_frame` (9) and
`pause_seconds` (0.33). The original's own period is about 13 ticks (1.08 s)
including brain ticks and turns, unmeasured (SPEC 3.4, 7 Q1).

Reload log line, per load: `COMBAT config reloaded from config/combat.yaml: 14
units, 0 warnings; soldier_a: swing 0.913 s, impact at 0.747 s, pause 0.33 s,
cycle 1.243 s`.

## What follows the original

- **Life** 0..200, starting full (CreatureData+0x12a, 0x45a0f3; SPEC 1.2). It
  lives in one field, `Job_Settler.life` (job_session.odin), which combat and
  the needs both read and write: combat sets it to the unit's `max_life` when
  the mission starts, a blow subtracts the damage (`combat_hit`), the needs'
  `needs_tick` heals and starves it (+2 / -5 per 180 ticks, SPEC 2.4), and
  any rule that brings it to 0 (a blow, starvation) is a death. Both run the
  same release (0x411203): `job_session_kill` (home, partner, gear,
  acquaintances) and `economy_release_dead_walker`, both idempotent; the needs
  call them in the needs tick, combat on its next step (`combat_step`).
  Combat writes the unit's `max_life` into `Settler_Needs.life_max` each step,
  so a hero with more life also heals up to it.
- **Damage** = attack x (100 - defence) / 100, integer division, no randomness;
  an attack of 0 counts as 10 (SPEC 2.1, 0x45b2e2, 0x412133). Swordsman I
  against swordsman I: 25 a blow, dead after 8.
- **Stats** from creatures.cif `AttackDefense` and `AttackRange`, now parsed
  into `Creature_Type` (SPEC 1.1): swordsman 50/50, 60/55, 70/60, reach 1;
  spearman 20/30, 25/30, 30/30, reach 2; archer 15/20, 25/20, 35/20, reach
  8/12/18; guard radius 12 for all.
- **The blow lands on the captured cell**, the cell the target stood on when
  the swing started (0x452ccc), and its six neighbours, in the order centre, E,
  SE, SW, W, NW, NE (0x45b101; SPEC 2.3). On each cell a hostile house is
  tested first (its position or entry cell, buildings 1), then the first
  creature in settler order that the target rules accept; the first hit ends
  the blow. So the target is hit if he is still on one of the seven cells,
  another enemy there can take the blow instead, and nobody there is a miss.
  The original has no reach test at the impact (`miss_out_of_reach: false`).
  An arrow tests the house only on the centre cell and creatures on all seven
  (0x43192e).
- **Targets**: adult humans of a hostile player only. No friendly fire,
  children, babies or animals (0x415b8c); critters (player 255) are not
  settlers and never targets.
- **Hostility**: the mission's `SetDiplomacy a b v` lines are read; a player is
  an enemy when the attacker's attitude is at most 30 (0x41c0fa). Before them,
  attitudes start at 100 to oneself, 50 between other players, and 30 [A]
  between player 0 and everyone else (0x41be60, the kind-1 vs kind-2 rule,
  which is [P] in SPEC 1.3). Every hit lowers the victim's attitude toward the attacker
  by 100 (0x45bd38), so a struck neutral answers.
- **Attack task** (Soldier_Attack_Creature, task 43, SPEC 3.4): in reach,
  face, swing, repeat; out of reach, follow through the walker pool and
  pathfinding, with a per-cell "stop within reach" intent in walkers.odin. No
  time or distance limit. A started swing always plays to its last frame: the
  brain does not run during the animation (SPEC 3.4), so the target's death or
  flight is noticed only when the swing ends. The target gone is a failure
  pop, so he starts Waiting where he stands (findings 0). Standing on the
  target's own cell he is not in reach (0x455799) and the follow skips the
  centre cell: he stands and tests again, no swing, no step aside (findings 3).
  A sleeper (Sleep on his stack) refuses the order (0x455208).
- **Facing** by the 0x423d6c sector formula. A turn (0x423c7b: the
  accumulator gains TurnSpeed 64 a tick and steps at 256) holds the old pose
  for 3 ticks, then steps 60 degrees every 4 ticks (ticks 4, 8, 12 for 180
  degrees), each step showing walk frame 0 of the new direction, restarted;
  already facing, no delay (SPEC 6.2, findings 2). The ticks are per unit
  (`turn_hold_ticks`, `turn_ticks_per_step`), from each walk type's TurnSpeed:
  the Eskimo archer walks as a civilian (BaseCharacter_Walk, TurnSpeed 128):
  1 and 2.
- **The idle cycle** (findings 1) of a soldier without a workplace. The brain
  runs one task state per tick: a success pop runs the selector the next tick
  and the task it pushes the tick after; a failure pop pushes Waiting in the
  same tick.
  - *Waiting*: state 0, then state 1 the next tick: on a shared or blocked
    cell (not a free standing cell, 0x4563d3) he walks to the nearest free
    one; then state 2 starts the wait: 72 ticks with a wait animation picked
    by sim rand % the walk type's `WaitAnimation` count. The walk type is his
    job type's, read when his job changes, not his draw's: the draw takes the
    new walk style later in the step, and a recruit whose sets were read from
    it kept the civilian's (a Spearman I juggling) [O: autoplay f_005 seed 1,
    the game smoke test's barracks case]. A set with a
    `StartDirection` other than his facing turns him first; then it plays one
    frame per tick (frame f at turn end + f - 1 after a turn). The Viking sets
    have no `Mode` line, so they play once and hold the last frame (the
    animation reader now defaults Mode to 1, 0x4019c5), and the facing snaps
    to `EndDirection` when they end; the Indian and Eskimo sets are `Mode 0`
    and loop, a looping set chosen again carrying on. The 72-tick counter runs
    through the turn and the animation. Entering a frame with Event 140 looks
    for an enemy within AttackRange (action 21, 0x45b614): one found ends the
    wait and Soldier_Guard runs next tick. The wait's end is a success pop.
    The sets, frames, Speed, Mode, directions and events are read from the
    game's walk and animation data at run time.
  - *Selector* (0x45a4e4, soldier part): food below 2500: he drinks his beer
    (needs_beer), still below it, the hungry message at most once per 3 s
    (`hungry_message_seconds`); soldiers never fetch food. A blocked cell:
    Search_Free_Position, a walk to the nearest free standing cell. Rest below
    2500: the needs' Sleep (task 24; a soldier, a controlled type, never goes
    home but naps where he stands, +10000). Else
    Soldier_Guard.
  - *Soldier_Guard* state 0 (0x4590f2): first the relocation roll, rand & 3 ==
    0 on a cell that is not free standing: a walk to the nearest free standing
    cell, a success on arrival. Else an enemy within AttackRange: store his
    cell, face him, and strike the tick after the face (state 2). Else, stance
    1 (every soldier; no interface changes it): the nearest hostile soldier
    within the guard radius (12), else the nearest hostile adult, and a walk to
    the nearest free standing cell next to him that stops as soon as any enemy
    is within AttackRange (intent 4, checked at each cell); after it (state 1)
    an enemy in reach is struck, else a failure. Else a failure: Waiting. A
    failed walk retries state 0 (0xff -> 0). A strike or a relocation is a
    success pop, so Guard runs again 2 ticks later: no wait animation between
    strikes; a Guard swing repeats every swing + 3 ticks.
  - The search (0x4555ab) takes the nearest hostile soldier, else the nearest
    hostile adult; archers (AttackRange above 2) also take one on their own
    cell. Ties keep settler order.
  - *Entry points*: a new soldier (empty stack: the selector at once); every
    Waiting end; after a strike or a relocation; the arrival of a Go to
    (Goto_Position's success: the selector, so he charges anything within 12
    on arrival, and answered nothing on the way); after Stop! (below); a struck
    sleeper (his stack is cleared: the selector puts him back to sleep below
    2500 rest, else he gets up into Soldier_Guard).
  - A struck soldier is not made to answer directly (0x45bd1c only wakes a
    sleeper): the hit lowers his side's attitude, so his next Event 140 frame
    or Guard pass finds the attacker.
- **Stop!** (0x455428): refused for a non-soldier and a sleeper. He stops where
  he is; next tick Soldier_Guard runs its state 1 only (AttackRange), so the
  12-cell chase is skipped once (`combat_stop`).
- **Right-clicks** (findings 3, 0x4324b5 -> 0x4328b9): a creature under the
  cursor never turns the click into a walk. One of his own settlers is
  selected (and his ring opens); with a soldier of his selected, a hostile
  adult is attacked; an enemy baby is accepted and the attack ends at once at
  task 43's adult test; a neutral, a friend, an animal, a critter, an enemy
  child, or any creature with no soldier selected: nothing. A house under the
  cursor never takes the walk either (0x43300b, `combat_right_click_house`): a
  foreign house his side is hostile to is attacked by the selected soldier; a
  foreign house that is not hostile, or no soldier selected: nothing. Only the
  ground or a landscape object takes the walk (`combat_right_click`).
- **Death** at life 0, at once (0x45a2ad, 0x411203): the settler is marked dead
  in the job session, his workplace place is freed, his walker releases what it
  had claimed and stops for good, his draw is hidden, and the selection, ring
  and window close if he was selected. Indices never move.
- **Order of resolution**: creatures act in settler order within a step (the
  original's table order, SPEC 8.2), so a soldier killed earlier in the step
  lands no blow.
- **Hearts**: the selection heart and the settler window's heart show the real
  life (`selection_heart_sprite`, SPEC 5.4).
- **Drawing**: the attack frame is the direction block's BobOffset plus the
  frame's sprite index, drawn by the creature renderer with head and cap
  overlays, player colours and per-frame hotspots.

## Buildings

Every placed house of the session is a `Combat_House` (combat.odin), with its
owner, position cell, entry cell (the economy's door) and condition. What
follows the original:

- **Condition**: full = 100 x the goods count of the house type's
  `ConstructionSet` (0x40427b; SPEC 4.4): sets 0..5 are 4, 5, 6, 7, 10 and 4
  goods, so tents 400, the tower and the warehouse 500, homes and workshops
  600, barracks, temple and headquarters 1000. Placed houses start finished
  and full. `houses.cif`'s `ConstructionSet` is now parsed.
- **Damage**: attack / 10, integer division, attack 0 read as 10 (0x45b134,
  0x43198c; SPEC 2.2); defence plays no part. Swordsmen 5/6/7, spearmen 2/2/3,
  archers 1/2/3, so a tower takes 72 blows of a swordsman III or 167 arrows of
  an archer III. Each hit also drops the owner's attitude toward the attacker
  (as for creatures), even a hit of 0.
- **Which cells hold a house**: its position cell and its entry cell only
  (buildings 1). The rest of the footprint and the AdditionalBasePoint cells
  do not stop a blow.
- **The house order** (Soldier_Attack_House, task 44, SPEC 3.9, buildings 2):
  a melee soldier walks to the entry cell, a ranged one only until the house
  position is within reach; he faces the house position and swings at it, so
  every blow finds the house on its centre cell. Not the original, the user's
  rule: a melee soldier need not reach the door. He strikes from any cell
  beside the house's footprint (its element's BaseArea, `Combat_House.base`,
  `combat_beside_house`), and on his walk to the door he stops at the first
  such cell, finishing the step he is in; his blow lands on the position cell
  wherever he stands [O: the user: melee attackers should not need to go to
  the building's door to attack it]. A house without a footprint is struck
  from the door only. Before each swing the order
  is checked again (the house standing, still hostile); a failed check, a
  failed walk, or the house fallen is a failure pop, so he starts Waiting. The
  fall is noticed when the swing in progress and its pause end.
- **Damage stage and fire**: stage = min(5, (full - condition) x 6 / full)
  (0x41a5d6; SPEC 4.6). Stage n draws every mode-1 `Overlay` row of the house
  type whose flags are one of 16 .. 16 << (n - 1), the row's landscape
  animation (`fire`, `fire2`, `fire3`, `fire_big`) at its pixel offset from
  the body's draw position (0x419070, buildings 4). `houses.cif`'s `Overlay`
  rows are now parsed (up to 60 per type, as the original's record).
- **Destruction** at condition 0 (0x4184f4, buildings 3): everyone inside comes
  out alive with an empty task (`economy_eject_house`); every home, workplace
  and school place in it is given up (`job_session_lose_house`); walkers whose
  errand, housework, fetch or delivery named it give it up; its stock is
  dropped; its footprint leaves the walk grid; it is no longer drawn or
  pickable; the selection and its window close; the owner's houses-destroyed
  counter (`houses_destroyed[owner][attacker]`) goes up; and the local owner
  gets a notice (the original's message 0x42f976; its wording is not
  researched, so the text is ours). Session indices never move, so nothing
  dangles: `economy_house_references` counts every remaining reference and is
  0 afterwards (tests and smoke).
- **Occupants**: a melee blow on a house cell hits the house, never the people
  inside, because the house is tested first on every cell.

### Forced exit: the user's rule, not the original

`buildings.forced_exit_below` (0.10 shipped) is a **deliberate departure the
user asked for**, not an [A] guess at the original. While a house's condition
is below that fraction of its full condition (`combat_house_closed`), everyone
inside is put out alive the same way as on destruction (but the house keeps
its workers, homes and stock), and nobody may enter: going home, to work, to
eat or sleep at home, housework at home and entering a workplace all take
their failure path (`task_house_refused`: with the needs on, the need's
failure, else a retry after `TASK_RETRY_SECONDS`). The check runs every sim
step after combat, so the result is the same at any frame rate. `0` gives the
original's behaviour: only destruction ejects.

A house that drops below the threshold stays closed until it falls, or until
a builder's repair (`Command_Repair`, +20 HP a BuildHouse cycle;
docs/PRODUCTION.md, Construction) lifts it back over the threshold.

Building sites are combat houses too. A site starts at 0 HP, its condition
grows with its steps, and it can be struck and destroyed. A site gets no
forced exit, since nobody is inside, and draws no fire. A destroyed house or
site drops its construction refund as ground piles: everything a site was
given, or half a finished house's set plus its stock.

## Barracks kit-out

Built in phase 3 as player commands (docs/AI.md; mechanics in docs/NEEDS.md "Families and
orders"). Assign workplace on a barracks recruits a soldier or a non-carrier man: his workplace is
cleared and he stays inside (Stay_in_barracks, task 51) until food or sleep falls below 2500 or
he is told to leave. `Command_Barracks` gives the window's rows (table 0x4ab0c8, combat/data.md §7,
ranged_verify.md C24): 0..8 arm and promote (rank I: weapon and armour, any non-soldier; ranks II
and III: 2 gold, from the rank below), 9 beer (the beer bit and 200 units, offered under 100),
10 Release (returns the rank-I kit, makes him a civilian), 11 Leave. An Inuit or Native American
recruit becomes his tribe's warrior (43, or 40/41/42), not the Viking one, so his heads fit his body.
Such a warrior has rank I only, and his Release returns no kit (docs/JOB_SYSTEM.md, the tribes'
barracks). An order puts the fighter's
idle cycle on `.Errand` (`combat_begin_errand`), so the combat wake does not cancel it. The house
window draws a minimal barracks section (`viewer_barracks_gui.odin`): the recruits inside, the rows
offered to the chosen one and the kit in stock, at [A] positions. Eat! and Sleep! for soldiers and
scouts are commands too (the ring's 108 and 115).

## Peace treaty (the user's rule, not the original)

For the first `hostility.peace_minutes` (30) minutes of combat time from the mission's start nobody is
hostile to anybody (`combat_peace`, `combat_hostile`), whatever the attitudes say, for human and
computer players alike. No order, idle-cycle search, tower scan or blow finds an enemy, so nothing
is attacked. Attack, Attack house and Declare war are refused with `Peace_Treaty`. The human sees the
time left at the top of the screen, and a notice when his right-click attack is refused. Hunting
(animals, no player) is not affected. It holds on every map, campaign missions included: a mission
whose enemies strike at once waits 30 minutes too. `peace_minutes: 0` turns it off. The game smoke
checks it at c1_10's start (at peace, not hostile, the attack refused) and then lifts it for its
fights; the tests that fight at once set it to 0.

`hostility.peace_soldiers` above 0 replaces the minutes: the treaty then holds until some player first
has that many living soldiers (every settler with a soldier job, not dead; counted each combat step
by `combat_count_soldiers`), and stays over once it ends (`peace_over`, even if he loses men later).
The screen shows the count and the most soldiers any player has. `--truce-soldiers N` sets it for
every game the program starts, over the file (and again after the file is reloaded); autoplay
also prints when the treaty ends and who ended it.

## Sparing the harmless (the user's rule, not the original)

With `targets.spare_harmless: true` (the default) soldiers leave alone what cannot hurt them unless
ordered at it. Their own search (idle cycle, guard, tower archers; `combat_find_enemy`) finds only
hostile soldiers, where the original takes the nearest hostile adult when no soldier is in range. A
blow or arrow that lands on the captured cell or a neighbour hits a hostile house only when it is
the striker's Attack-house target, and a civilian only when he is the striker's target, where the
original hits the first hostile house, then the first hostile adult on the cells
(`combat_scan_cells`). An explicit attack order on a civilian or a house still works: the script
AI's armies give them once a target's defenders are gone (docs/AI.md, Then the whole base). `false`
gives the original's targeting; the combat tests that check it set it so.

## Neutral players' soldiers fight (the user's rule, not the original)

A player is an enemy at attitude 30 or below (`hostility.enemy_at_most`), a friend from 70
(`hostility.friend_at_least`, ChangeDiplomacy's friend line), and neutral between. The original
fights only enemies. With `targets.neutral_soldiers: true` (the default) a soldier also may attack,
seek out and hit a neutral player's soldier (`combat_neutral_soldiers` in `combat_side_ok`): so
neutral warriors fight each other while their civilians and houses are left alone (those stay for
enemies). A tower's archers shoot only enemies, so a neutral soldier is never shot where he cannot
strike back. Every hit still lowers the victim's attitude (`drop_per_hit`), but a hit between neutral
players' soldiers stops at 31, one above the enemy line: only a declared war (`Command_Declare_War`)
makes them enemies. Nothing of this during the peace treaty.

## Soldiers keep to their own cells

In the original no walker waits for, steps round or paths round another creature: soldiers sent to
one cell walk on top of each other. They spread before a walk, each with his own goal (the group
move's scatter; the computer player's go-to scatters each goal up to 8 cells from the task cell),
and after it, through the idle cycle (Waiting and Soldier_Guard's relocation to the nearest free
standing cell) [V, research/combat/stacking.md]. The engine's walkers ignore one another the same
way. On top of that, so that soldiers do not stand and fight as one stack (the user saw armies of up
to 16 on one cell):

- **An attacker makes room** (`combat_make_room`; the user's rule): within reach of his target on a
  cell another settler stands on, he first walks to the nearest open cell within 2 steps
  (`COMBAT_ROOM_STEPS` [A]) from which he still reaches it (within his reach of the creature; beside
  the house for melee, strictly within reach of its position for an archer), at most 2 times
  (`COMBAT_ROOM_TRIES` [A]) until the target next leaves his reach; with none he strikes from where
  he stands. A melee house attacker's walk stops at the first cell beside the house nobody else
  stands on.
- **A free cell someone is walking to is taken** (`combat_cell_open`; the user's rule): the nearest
  free cell search passes over a cell another soldier is walking to as the end of an idle walk
  (spreading, Search_Free_Position, relocation, Guard's chase) or of making room. The original's
  test (0x4563d3) counts only who stands there, so two soldiers leaving one cell in the same tick
  took the same cell.
- The script AI gives each marching soldier his own cell round the rally point (docs/AI.md).

The autoplay prints `soldier stacks` every 10 game minutes and at the end: soldier-seconds on a
shared cell by what the soldiers do. On f_010, 150 minutes, seeds 1-3, 23-28 % of soldier-seconds
were on a shared cell before and 6-8 % after; the biggest stack went from 15-16 to 9-10. Attackers
walking toward one target still share on the way, as in the original.

## Towers and stationed archers

Assign workplace on a finished defended house (State 128) that is no barracks, such as a tower or
a headquarters, stations an archer-class soldier there (jobs 40, 44, 79..81; stationing 0x415d09,
[research/combat/SPEC.md](research/combat/SPEC.md) §3.8). He takes one of its NumberOfWorkers
worker places, which a store shares with its carriers; a melee soldier, a full house or a building
site is refused (`command_stations`). A barracks that is also defended (the tribes' war tents)
recruits instead. Detach takes him out again.

Inside, his task role is `.Guard` (`walker_role`, `task_guard_leaves`): he waits in the house and
comes out when food or rest falls below 2500, eats (beer first when he is hungry and the house has
some) or sleeps, then walks back in. Guard_House scans before it checks his needs, so one who
comes back still hungry stays inside `TASK_GUARD_SECONDS` (5 s [A]) before he may leave again;
message 0x12 goes out once per hunger (`guard_noted`). While he is inside, his fighter is a garrison body
(`combat_garrison`, Guard_House): it stands at the entry cell and every scan looks for the nearest
hostile within the house's ExplorationRadius (tower 20, headquarters 15). It shoots with his own
attack, the arrow leaving on the impact frame; the next scan comes two states later. When the scan
finds nobody he waits `garrison_wait_ticks` (52 [P]). Arrows fly the original's
flight time (§4.1) and are drawn (`viewer_arrows.odin`): bobs 56..87 of `particles_packed`, the
facing `int(angle * 0.159155 * 32 + 47.5) % 32`, and an arc of `((2t-1)^2-1) * (0.15d+0.3)`
scaled by `ARROW_ARC_PIXELS` [A], from 24 pixels above the shooter's feet [A]; the Eskimos'
archers throw snowballs.

**Any archer inside shoots (the user's rule, not the original).** An archer-class soldier inside a
store (State 8, the supply tent included, which takes no stationed archers), a tower or a
headquarters (State 128), not a barracks, shoots from it in the same way, whatever brought him
in: stationed, eating or asleep (`house_shelters_archers`; the garrison body is built in
`viewer_combat.odin`). The radius is the house's ExplorationRadius (supply tent 20, warehouse and
headquarters 15, tower 20). The original shoots from a house only in Guard_House (stationed
archers) and Civil_defense (civilians sheltering after the alarm) [research/combat/behaviour.md
§4.7, §4.8]; a soldier who walked in to eat or sleep did not shoot [O: the user: archers in the
warehouse should be able to shoot arrows]. The verification matrix (verify41, 9 games of 300
minutes) played out exactly as before the rule (verify40): kills, houses lost and score all equal
[O]. So no computer player's archer was likely ever inside a store or headquarters with a hostile
in reach [I]; why not is unseen [U]. The rule is untested in play; it matters where a player sends
archers into a store by hand.

## config/combat.yaml

The file mirrors the original's data, so each value maps to where it comes
from. Units are keyed by their creatures.cif `Name` (`soldier_a`,
`spearman_b`, `"indian soldier"`); `attack`/`defence` are `AttackDefense`,
`reach`/`guard_radius` are `AttackRange`, `animation` is the `AnimationX ...
2000` set (the six names are it plus `_E _SE _SW _W _NW _NE`), `frames` is the
set's `Bobs`, `direction_blocks` its six `BobOffset`s and `impact_frame` the
frame of its `Event 134/136` (arrow `135`). Each block opens with the two
values most often tuned:

```yaml
units:
  soldier_a:
    swing_seconds: 0.913    # how long one swing takes: 11 frames x 0.083 s
    pause_seconds: 0.330    # rest after a swing before the next
    animation: BaseCharacter_attack_infantry
    frames: [8, 9, 10, 11, 12, 13, 14, 0, 2, 4, 6]
    impact_frame: 9         # at 9 x 0.913 / 11 = 0.747 s
    ...
```

Global sections: `damage` (divisor 100, missing attack 10), `life` (200 for
creatures without a unit), `hostility` (threshold 30, starting attitudes, drop
per hit, clamp), `targets` (children, babies, animals, own side, non-hostile),
`blow` (`captured_cell` or `target`, miss out of reach), `buildings` (condition
per good, the six construction sets' goods counts, the damage divisor, the
fire stage formula, and the user's `forced_exit_below`), `engage` (the idle
cycle on or off, `state_ticks` per task state, `free_cell_rings`,
`hungry_message_seconds`), `chase` (follow, give up after, repath period),
`facing` (turn on or off), `death` (corpse seconds), `arrows` (flight
formula), `defaults` (keys every unit inherits). The idle cycle's per-unit
keys are `wait_ticks` (72), `relocate_one_in` (4), `stance` (1),
`guard_radius` (12), `turn_hold_ticks` (3) and `turn_ticks_per_step` (4); a
hero block with `inherits` takes them from its parent. Every key is commented
in the file with its unit and source.

Rules of the file:

- A missing file or key keeps the built-in value (`combat_default_config`); a
  bad value or an unknown key logs `COMBAT warning: config/combat.yaml:<line>:
  ...` and keeps it. A frame index outside the direction block, or an
  impact frame outside the list, falls back to the animation's own Bobs or
  Event.
- `frames: from_animation`, `impact_frame: from_event`,
  `direction_blocks: from_animation`, `block_sprites: from_animation` and
  `attack/defence/reach/guard_radius: from_cif` read the value from the game
  data instead.
- `impact_frame: [3, 9]` lands two blows per swing.
- `regen_life` / `regen_seconds` add extra healing on top of the needs; keep
  0, because the needs own the original's +2 per 180 ticks when fed.
- The file is read at mission start and re-read when its modification time
  changes, checked about once a second from the frame loop, outside the sim
  step. A reload re-binds every unit and settler; running swings continue with
  the new timings.

### Export

`traditions --game <Cultures> --export-combat-config <out.yaml>` reads
creatures.cif and z_animation_descriptions.cif through the engine's readers and
writes a unit for every creature type with `AttackDefense`/`AttackRange` and a
six-direction attack set (14 types), with swing = frames x ticks per frame
(max(1, 12 / Speed)) x 0.083 s and pause 0.33 s, and the turn ticks from its
walk type's TurnSpeed (z_walkdata_descriptions.cif). It writes only the path
given.
The shipped `config/combat.yaml` is exactly that export of the GOG
installation, and it equals the built-in defaults (test
`combat_shipped_config_equals_the_built_in_defaults`).

### Heroes and special units

A unit block may take another's values with `inherits` and override any key.
A unit whose key is not a creatures.cif Name names the type it applies to with
`creature`. A mission individual is targeted by `named`, the mission text row
his `SetCreatureName <x> <y> <row>` gives him (that is how the campaign names
its characters; no hero creature type exists in creatures.cif), and `mission`,
the map's file stem, scopes the row to one mission. Inheritance resolves at
load time; cycles and unknown parents are warned and fall back to the built-in
values. A named unit wins over the type's unit.

```yaml
units:
  hero_example:
    inherits: soldier_c
    named: 20             # SetCreatureName <x> <y> 20
    mission: c1_10
    swing_seconds: 0.700
    max_life: 400
    impact_frame: [5, 9]  # two blows per swing
```

## Smoke

`--smoke-test game` loads c1_10, which has swordsmen I of player 0 and of
player 2 (`SetDiplomacy 0 2 30`; player 2 rates player 0 at 50 until struck).
It forces a config reload, places player 0's first swordsman a few cells east
of player 2's first through the walker pool, selects him and right-clicks the
target's sprite. The order goes to whichever hostile swordsman I the pick finds
on top there (in c1_10 settler 34 stands over 33), and it runs sim steps until
one dies. It checks each blow's time against the config (first swing +
0.747 s + k x 1.243 s, within one step), the target's life falling
200 -> 175 -> 150 ..., the answer blows (player 2 answers through his idle
cycle once the first hit has made player 0 his enemy), the death and release,
and that the hearts change. It also checks that the swordsman's two wait sets
resolved from the game's data (wait_Infantry_1 and _2: play once, StartDirection
SE, Event 140 on frames 6, 14, 23 and 6, 14). `test-tmp/game-combat.png` is
captured on frame 5 of the second swing.

With the idle cycle the fight ends the other way round than in the first
slice. Every soldier's cycle starts at mission start, so player 2's soldiers
run their Guard passes in step. At the first hit (0.75 s after the first
swing) the target's wait had already passed its Event 140 frames, so he
answers only at his next Guard pass, 4.40 s, landing his first blow at
5.57 s (a one-step turn, the face tick, frame 9) and then every swing + 3
ticks (1.162 s). The same Guard pass sends two more player-2 swordsmen near
him (settlers 33 and 35) charging, since the first hit made all of player 2
hostile to player 0; they join in from 6.23 s. Player 0's swordsman lands 7
blows and dies at 8.57 s (target 3 blows, settler 33 three, settler 35 two;
the smoke prints each). The attacker's blow times are unchanged. With the
seven-cell blow the duel's results are the same: every blow still lands on its
target.

Then the house attack: player 0's next idle melee soldier (settler 12) is
placed a few cells from the entry cell of the hostile house farthest from
player 2's soldiers (house 6, a 500 house of player 2), the house's condition
is set three blows above 10% (64 of 500), and a right-click on the house's
sprite gives the order. He walks to the door, hits for 5 a blow, the third
blow (9.98 s) brings it to 49 < 50: the forced exit closes it in the economy
and `test-tmp/game-house-fire.png` shows stage 5's fire (14 overlay rows).
The 13th blow (22.4 s) brings it down: drawn no more, no references left, the
counter at 1, and he goes back to his idle cycle. Nobody was inside c1_10's
hostile houses when the run looked, so occupants are checked on f_010 instead
(after its workshop window, with the needs on): the first of player 0's houses
with somebody inside (the farm, one inside) is set below 10%; the next step
puts the occupant out alive, nobody enters for 60 s while its worker link is
kept; then it is brought down through `combat_hit_house`, and after 60 s more
nothing names it and it is no longer drawn.

After the combat cases, the barracks smoke places a barracks for player 0 (c1_10 has none) with a
sword, an iron armour and 2 gold. A man is recruited, armed as Swordsman I, promoted to II and sent
out; the smoke checks the job and the drawn unit (`soldier_b`). A second man is made Spearman I
and left standing 20 s (`test-tmp/game-spearman.png`). Both must be drawn with their new type's walk
style and idle waits, and every rank 79..87 must have a drawable type. The tower smoke stations an
archer of player 0 (made Archer I if he has none) in the nearest defended house and places a hostile
soldier 6 or more cells away: a soldier, since with `spare_harmless` the tower's search passes
civilians by (a hostile adult will do only without it). It expects
arrows in flight, hits and the target's life falling, and captures `test-tmp/game-tower-arrow.png`
with an arrow drawn. Last, the military HUD's counts (`viewer_military.odin`, `M` in the game) must
match every player's living soldiers, each under one weapon and one rank (the panel's ten columns:
archers, swordsmen and spearmen by rank I-III, and the total), and
`test-tmp/game-military-hud.png` shows the panel over the mission.

## Differences from the original

- Timing: the frames spread evenly over `swing_seconds`, and the pause is the
  coordinator's 0.33 s, not the original's brain ticks (about 2 ticks plus
  turns, unmeasured).
- Milestones are not tested by the blow (SPEC 2.3: house, creature, milestone
  on each cell); the engine has no milestones yet.
- Occupants inside a house are not hit. In the original they stay on the map
  at the entry cell and the searches do not skip them, so an arrow landing next
  to an entry cell could wound one (ranged.md 9.1; [P], not proven in a run).
  The engine hides them and never targets them; melee is unaffected, since the
  house is tested first on every cell.
- Forced exit below `forced_exit_below` (10%): the user's rule, see Buildings.
- An attacker on a shared cell steps to one of his own before he strikes, and the free cell search
  passes over cells other soldiers are walking to: the user's rules, see Soldiers keep to their own
  cells.
- Any archer inside a store, tower or headquarters shoots, not only a stationed one: the user's
  rule, see Towers and stationed archers.
- No ruin, dust or BuildingDown sound when a house falls. The ruin needs
  landscape elements placed at run time with their `AddNextLandscape` decay
  chain (ruin_03 -> ruin_02 -> ruin_01 -> ruin_00 -> removed; its step timing
  is not traced, buildings 3); the engine places landscape only from the map.
  The dust needs the projectile manager's animation; the engine plays no
  sounds yet.
- A fallen house's stock comes back as ground piles with its construction
  refund (construction.md §8, the one destruction path), whether it is a store
  or a workshop.
- While a house is closed by the forced exit, transfers at its door still
  happen: carriers deliver and fetch, and goods are handed over without
  anyone entering. Only going inside is refused.
- Repair is an order (`Command_Repair` with a builder), from the player or a
  computer player's script (AI.md, Repair); no builder repairs on his own.
- No skeleton: the original places `human_skeleton_NN`, a one-shot landscape
  animation; the engine's landscape drawer loops every element, so the creature
  is removed without one (`corpse_seconds` can keep him drawn).
- No hit dip, blood splat, minimap marker, sounds (Infantry swing, ManHit,
  Jingle_Horn) or death message.
- The idle cycle's tick offsets (one tick per task state: the selector 1 tick
  after a pop, Guard 1 more, the next wait 3 ticks after a failed Guard, a
  Guard strike 1 tick after its face) are inferred from the transitions, which
  are read from the code; findings 1 lists the exact offsets as unknown
  (`state_ticks` [A]).
- The free-standing-cell search looks outward ring by ring up to 60 rings (the
  0x3c passed to 0x455067, read as rings [A]); among cells of one ring it
  takes the first in row order, not the original's scan order. The test
  counts the settlers the engine knows (not critters) and the walk grid's
  blocked cells.
- Among enemies in a search he takes soldiers first, then the nearest; the
  original's ring-scan order for ties is not modelled.
- A wait animation without a `StartDirection`, or a soldier whose facing is
  not known yet (he has not walked), takes no turn [A: the facing of placed
  soldiers is not read]; the first wait snaps him to its StartDirection.
- The Search_Free_Position walk (task 34) and the Waiting spread end like the
  other walks: arrival goes on, a failed walk starts Waiting again; what task
  34 and Waiting do on a failed walk is not researched beyond the generic
  failure pop.
- The selector's hungry message reuses the needs' notice text; the original's
  message 0 sound and wording are not modelled.
- Left out as not researched or not yet built (mechanics, not guessed): the
  turn-draw variant without head and cap (findings 2 leaves it unknown);
  `WaitAnimationX` (directional waits) and `TurnFrames` in the walk data,
  which no researched mechanic uses; the generic click sound and the "ok" /
  "no" voices of the click and order paths (the engine plays no sounds yet).
- Stop! exists as `combat_stop` with its test, but the settler ring has no Stop
  command yet, so nothing in the interface calls it.
- A right-click on one of his own houses does nothing. The original sends the
  selection in (order 0x1e: home, workplace, archer post, shelter, with the
  barracks and stationing orders below), which is not built.
- Stationing refuses a building site; the original accepts an unfinished
  defended house and the archer walks in once it is finished (below).
- A stationed archer's guard body shoots from the entry cell but cannot be
  targeted (occupants stay hidden); the original leaves him on the map there.
- One selected soldier at a time; no groups, double-click class selection or
  box selection.
- Facing after a walk comes from his last step, after a wait from its
  EndDirection; a soldier who has done neither has no known facing [A], so his
  first swing is not delayed by a turn.

## Left for later stages

The alarm bell and Civil_defense, milestones, ruins, the missions' AI Attack
and Defend tasks (the scripted computer players attack by the user's peace
treaty rule instead; docs/AI.md),
groups and group moves, the help call (rings 7..29), civilian flight, the stat
block and life text in the settler window, and the skeleton's one-shot
animation.

Researched mechanics waiting for those parts (findings 1, 4, 5):

- **Selector for soldiers with a house**: a built barracks sends him there
  (Goto_Workhouse, task 33), any other house to Guard_House (47); while
  assigned he gets no Soldier_Guard, only Event 140. Barracks recruits:
  assignment clears the workplace and pushes Stay_in_barracks (51): he walks
  in, never searches enemies, and leaves when food or rest falls below 2500
  (message 0x12 for food). Kitting (options 0..8, 0x415e03) leaves his stack
  alone. He leaves by a Go to (arrival: Guard), Leave barracks (option 11:
  stack cleared; a blocked door cell gives task 34, else Guard; [U] whether
  the entry cells carry map bit 0), or hunger and fatigue. Ejected from a
  house with no workplace: Guard.
- **Unfinished defensible houses**: stationing (0x415d09) checks the house's
  State 0x80, an archer-class job (40, 44, 79-81) and a free slot, not the
  finished flag; Guard_House pushes Goto_Workhouse, whose 0x412277 fails for a
  flag-4 house before any walk, so he cycles Waiting and walks in on the
  first cycle after completion. Entering needs flag 8.
- **Occupants**: they stay on the map at the entry cell (0x4126d6 sets 0x48
  and links the list; only 0x411f1d, on removal, unlinks), the searches do not
  skip them, so they can be targeted. Melee (0x45b101) tests a hostile house
  before creatures on all 7 cells, so it never hurts an occupant; an arrow
  (0x43192e) tests the house on the centre cell only, so on a neighbour cell
  it hits the first hostile adult, and an entry cell next to the aimed cell
  can wound an occupant. The engine keeps occupants hidden and untargeted (see
  the differences); the destruction ejecting everyone alive is built.
- **Right-clicks on own houses** (foreign houses are built): order 0x1e per
  creature, an "ok" voice per success and a "no"
  voice per failure (m1no..m4no by id & 3, f1no/f2no); a barracks gives
  Stay_in_barracks, a State-128 house with a free slot gives an archer-class
  soldier Guard_House, a melee soldier into a tower is refused. No refusal
  cursor; click_fail is not used for these.
- **Where life is shown** (person+0x170+0x12a, 0..200): the heart over the
  selected creature (0x413ab3, draw flags bit 0; the mini views 0x10/0x14 draw
  none; 0x448572 and 0x44ff13 unresolved); the settler window modes 1 and 2,
  heart at (101,35) with a "%d%%" tooltip over (94,28,14x14); the selection
  rows (mode 3) at (+0x7b,+0x1f) and the grid (mode 4) at (x+2,y-40); the
  minimised settler window (0x444198, 188x66, at most 5, y = 0x19 + i x 0x37)
  heart at (0x3f,0x2d); the F7 List of Characters (0x442211, 646x556) heart at
  (+0x55,+0x1e); the barracks window's 50x8 life bar with a "%d%%" tooltip.
  Never for enemies, house tooltips or occupant lists. The minimised window,
  F7 and the barracks bar do not exist in the engine yet.
