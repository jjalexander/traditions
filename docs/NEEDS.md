# Needs, life and consumption

Settlers get hungry and tired, men of the higher trades need conversation and religion, and food
at or near zero drains life until the settler dies. The rules follow the original as read in the
needs research (`r_needs/spec_needs.md`, cited as SPEC with its rule numbers R1-R17; the raw
evidence log is `r_needs/notes.md`). Every value is in `config/needs.yaml`.

Evidence tags: **[V]** read in Cultures.exe (GOG Build 227, addresses as 0x...), **[D]** read from
the installed data, **[M]** the manual, **[I]** inferred from the code's structure, **[A]** an
educated guess, listed with how to settle it in `docs/TO_MEASURE.md`. Values are guessed where the
original does not settle them; mechanics are never guessed (the policy at the top of
TO_MEASURE.md): a mechanic the evidence does not show is left out and listed under "Left out".

| File | Contents |
|---|---|
| `src/cultures/needs.odin` | Pure rules: `Needs_Config` and its defaults, `Settler_Needs`, the needs tick, costs, gains, the decision order, the religion gate, gear and house wear, the pantry, the three clocks. |
| `src/cultures/needs_config.odin` | `load_needs_config` over the defaults with the shared YAML reader (`yaml.odin`); `read_needs_config_file` for the game. |
| `src/cultures/needs_world.odin` | Session glue: `Needs_World` (in `Economy.needs`), seeding, `needs_step`, walking and work charges, meals, home visits, restocking. |
| `src/cultures/needs_housekeeping.odin` | A woman's housekeeping (tasks 36-38): the choice, the source, taking, delivering, installing. |
| `src/cultures/economy_needs.odin` | The walkers' need errands and housekeeping steps, called from economy_tasks.odin. |
| `src/cultures/viewer_needs.odin` | Notices and the needs smoke case. |
| `src/cultures/needs_test.odin` | Installation-independent tests of every rule. |
| `config/needs.yaml` | Every needs value, commented with unit and source. |

## State

- **Per settler** (`Job_Settler.needs`, `Settler_Needs`): food and sleep 0..10000, conversation
  and religion 0..250 (0x45a241, 0x45a277, 0x45a1fb), age in needs ticks (P+0x154), gear bits and
  slots (P+0x138, P+0x13b..), the four characteristics 0..10 (H+0x25..). `tracked` is false for a
  zero value, which the needs leave alone. `Job_Settler.home` / `.partner` come from the script's
  `SetCreatureHome x y hx hy` and `SetCreaturePartner x y px py` [D]; a cell must name exactly one
  person (the report counts resolved, unmatched and ambiguous lines).
- **Life** is the one value `Job_Settler.life`, 0..200 (person+0x12a, 0x45a2ad), shared with
  combat: combat's blows lower it and its `combat_step` treats 0 as death, whatever caused it. The
  needs regenerate it and starve it. Regeneration stops at `Settler_Needs.life_max` (0 = 200),
  which a hero's unit max can raise; it never lowers a higher life.
- **Per house** (`Needs_World.comfort`, `House_Comfort`): crockery, furniture and oil wear
  (house+0x6a..0x6c) and the Sacred Fire (house+0x64 bit 2). The pantry is the dwelling's food
  row of its `House_Stock` (`Stock 0 2 N`, N = 5 / 10 / 15), in whole units.
- **Starting values** (0x45a058) [V]: a baby food 1500, sleep 4000; anyone else food 3000 +
  random(8000), sleep 8000 + random(2000), clamped to 10000; conversation and religion 250; life
  200. The roll is a deterministic generator seeded per settler, so a mission always starts the
  same.

## Clock

The original gates the needs on its tick counter: t % 180 for the needs tick (0x41b536), t % 360
for personal gear (0x45bc44) and t % 720 for house gear (0x4198fe). The engine runs these as three
timers in seconds (`Needs_Clocks`, 14.94 s, 29.88 s, 59.76 s), counted every 60 Hz step with the
remainder kept, so long runs do not drift (docs/ODIN_FOUNDATION.md). Within one step every elapsed
tick runs in turn. The first tick fires one full period after the mission starts [A].

## Rules

| Rule | What it does | Source |
|---|---|---|
| Needs tick (R1) | Everyone but babies: food and sleep -10. Humans: life +2 while food > 50, else -5 (death at 0); age +1. Adults: conversation and religion -1, except a man's need his level has no Motivate for ("frozen"; women decay both). | 0x45a3a7, 0x45a3f4, 0x45a465 [V] |
| Only hunger kills | Sleep, conversation and religion at 0 cost no life. Regen 0 → 200: 100 ticks = 1,494 s = 24.9 min. Starvation 200 → 0: 40 ticks = 597.6 s. | 0x45a2ad callers [V] |
| Walking (R2) | Per completed cell step, food and sleep -20 off road, -10 on a road, halved for soldiers, merchants and anyone with shoes. Full food to 25% walking continuously off road: 375 steps. | 0x4122e6, 0x41d3bf, 0x45baab [V] |
| Work (R3) | Per work cycle: food -(Energy - strength), sleep -(Condition - stamina), conversation -(Motivate[1] - rhetoric) at levels 2-5, religion -(Motivate[0] - piety) at levels 4-5, each at least 0. Energy and Condition are 20 at every level [D]. | 0x45b872 [V] |
| Eating (R4) | Below 2500 at a task boundary he eats one unit: +5000 from the home pantry, +2000 at a store, producer or berry bush. Below 1000 he sends message 0. Babies never eat. | 0x45a92b, 0x45796e, 0x457b6a [V] |
| Beer (R5) | A directly controlled type (WalkOn 256: soldiers, scouts, foreign warriors) below 2500 drinks n = min((10000 - food) / 400, units) and reports hunger if still below; he never looks for food himself. | 0x45a950 [V] |
| Sleeping (R7) | Below 2500: a visit home adds +5000 (+5000 more with furniture); a nap outdoors (26.98 s) +1000, a soldier +10000, a scout +5000. Additive, not "to a level". | 0x457a8f, 0x457f13 [V] |
| Home visit (task 35) | A meal if food < 7000 and the pantry has a unit; the sleep above; conversation full when the spouse is home; religion full when the home fire burns. Walking home gives a married man full conversation on arrival. | 0x457e48, 0x4124b5, 0x457f42, 0x416732 [V] |
| Conversation and religion (R6) | Urgent below the level's Motivate (20): a man does not start work but goes to talk or pray. Below 60 at any task boundary he first goes, then resumes. One talk +20 to each; one prayer three events of the site's MotivateReligion (temple, headquarters 50, graveyard 100) = +150. Women never pray (Motivate 0 0). | 0x45b845, 0x45b941, 0x45ac43, 0x45b441, 0x45b578 [V] |
| Religion gate | `needs_work_gate`: Blocked below Motivate, Social_First below 60, else Work. The pairing is crosswise: conversation reads Motivate[1], religion Motivate[0], so a level 2/3 man (Motivate 0 20) is gated by conversation only. No rate, certificate or experience penalty: he just stops working. | 0x45b845, 0x45a475 [V] |
| Decision order (section 3) | `needs_decide`: food (eat, or beer then on), baby stops, sleep, child stops, woman: housekeeping or social; man: urgent social, work, else social or idle. `needs_after_task`: the social check after a task, excluding a need whose task just failed; soldiers skip it. | 0x45a4e4 [V structure] |
| Gear wear (R10) | Every 29.88 s: wooden tools and shoes -2 (gone at <= 1), iron tools -1 (gone at 0), beer none. Pickup 200. | 0x45bc44, 0x45ba91 [V] |
| House wear (R10) | Every 59.76 s, non-store houses: crockery, furniture and oil -1 each. An installed item starts at 40, so one lasts 40 x 59.76 s = 2,390 s = 39.8 min; oil at 0 puts the fire out. | 0x4198fe, 0x41993a, 0x41a551 [V] |
| Pantry (R8) | One carried food becomes 2 units, 4 with crockery; deposits do not clamp to the row's capacity. A birth needs >= 4 units. | 0x457d48, 0x41a1b9, 0x457c0a [V] |
| Growth (R12) | A baby older than 18 needs ticks becomes a boy or girl (jobs 2, 3); a child older than 42 a civilian or woman (0, 1). Age is never reset, so a scripted child grows up 642 s into the mission. | 0x45a662, 0x45a702 [V] |
| Row bonus (R17) | `needs_row_bonus`: the window's per-row bonus value (shoes, home, crockery/furniture, spouse, fire, characteristics); the conversation row reads stamina as the original does. | 0x45beec, 0x45bfd5 [V] |

## Housekeeping (needs_housekeeping.odin)

An adult woman with a home and no urgent need keeps house (task 36, 0x457bb2; SPEC R8). The procs
make the decisions and the stock changes; the walker's walking and waiting run in
`economy_needs.odin` (`task_housekeeper_decide`, `task_housework_update`).

- **Choice** (0x457c78) [V]: r = rand % 3; r = 0 or 1 equips the home (task 38), r = 2 brings
  food (task 37). `housework_choose(world, session, settler, roll)`.
- **Equip** (task 38, 0x458b8d) [V]: from a random start into (furniture 17, crockery 18, oil 25),
  the first item the home lacks. Nothing missing: the task fails at once. The source is the
  nearest house stocking it, a store or a producer's outgoing row (0x453da6; the temple's oil).
  At home the item's wear is set to 40, and oil lights the Sacred Fire (0x41a551). Only this
  task installs oil; no druid delivery was found.
- **Bring food** (task 37, 0x457c86) [V]: one food from the nearest source becomes 2 pantry units,
  4 with crockery (0x457d48), unclamped (0x41a1b9).
- **Steps**: `housework_begin` (choose, find the source, promise the good) → walk to the source →
  `housework_take` after `housework_take_seconds` (3 ticks, measured) → walk home →
  `housework_deliver` after `housework_put_seconds` (5 ticks, measured) or
  `housework_install_seconds` [A] → the next decision. `housework_cancel` releases a promise.
  With nothing to do she waits `housework_retry_seconds` [A] before trying again.
- **Left out**: births (the birth branch of task 36, which needs >= 4 pantry units), whether her
  food search stops at a full pantry (SPEC open question 7, probe P6), berry gathering for the
  pantry, the player-specific flag at [0x4bce17 + player*0x33] that forces food runs, and homeless
  women asking for a home (message 8).

## Corrections to earlier docs

Applied to `docs/GAME_RULES.md`:

1. Sleep adds a fixed amount (outdoors +1000, home +5000, +5000 more with furniture); it does not
   restore to a level, and the settler does not "wake at that level".
2. Only food at zero kills; sleep, conversation and religion at zero cost no life.
3. Characteristics lower only the per-work-cycle cost, one point off a cost of 20; not walking or
   the passive decay. At 10 the work cost halves.
4. The per-level rates are flat (Energy 20, Condition 20 everywhere); only Motivate differs.
5. The house's woman, not the druid, brings oil home and lights the Sacred Fire; the druid makes
   the oil at the temple.
6. Home food is pantry units: one food becomes 2 (4 with crockery), one home meal eats 1 unit for
   +5000; a meal at a store gives +2000.
7. A birth needs at least 4 pantry units (the manual says 5).

## Guesses [A]

Each is tagged where it is defined and has a row in `docs/TO_MEASURE.md` under "Needs".

| Value | Guess | Where |
|---|---|---|
| Home stay inside (task 35's wait(10)) | 10 world ticks = 0.83 s | `home_stay_seconds`, needs.yaml `durations` |
| Talk length (social_speak, 247 frames, Speed 6) | 247 ticks = 20.5 s | `talk_seconds`, needs.yaml `durations` |
| Beer units per kit-out | 200 | `beer_units`, needs.yaml `eating` |
| Phase of the three clocks | first tick one full period after the start | `Needs_Clocks`, needs.odin |
| Growth applied at the needs tick that crosses the age, not at the next idle decision | same tick | `needs_step`, needs_world.odin |
| Every step off road (roads not modelled) | cost 20 | `needs_charge_walk`, needs_world.odin |
| Installing an item at home | 0.415 s (the put-down) | `housework_install_seconds`, needs.yaml `housekeeping` |
| Housekeeper's retry pause with nothing to do | 2 s | `housework_retry_seconds`, needs.yaml `housekeeping` |
| A carried good when her errand is cancelled | lost | `housework_cancel` |

## Left out (mechanics the evidence does not settle)

- **Characteristic roll for scripted settlers**: new human records roll 6 random points (0x416450),
  but which creation paths call it is unknown (SPEC 1.2, open question 12). Scripted settlers
  start with no points, so they pay the full work cost.
- **The decision cooldown P+0x124**: only its init and decrement were found; not modelled.
- **Druid oil delivery to homes**: no code found; only the woman's task 38 installs oil (0x458b8d,
  0x41a562). The druid makes oil at the temple and nothing more is modelled for him.
- **Corpse or grave after death**, widowed spouses and orphans (SPEC R14 open): the dead settler is
  removed by combat's death path; his home and partner links stay unread.
- **Whether a soldier at his post ever reaches the idle decision** (auto-sleep, SPEC R15): not
  modelled.
- **"MotivateCulture" sites** (`bigrock01`, Olmec heads) for talking: not used (SPEC R6 open).
- **Message texts** (ids 0, 7, 8, 0x19): the notices carry the id only.

## In the game

- **Clock and costs**: `begin_viewer_economy` loads `config/needs.yaml` (`read_needs_config_file`,
  one `NEEDS config` log line) and sets `Economy.needs.active`. `economy_step` then charges every
  walker's completed cell steps (`Walker.steps_done`, counted at the two step-completion sites of
  `walker_advance`) and runs `needs_step`. `task_credit_work` charges the work cost with the
  settler's characteristics from the job system (`Settler_Jobs.characteristics`). A bare economy
  (the economy tests) keeps `active` off and behaves as before.
- **Errands** (`economy_needs.odin`), at every task boundary of a worker or carrier (top of
  `task_decide`), every 2 s for a walker without a role (the unemployed, children), and before
  housework: eat (home pantry if it holds a unit, else the nearest store or producer holding food;
  53-tick eat animation), sleep (home: hidden for the stay, then task 35; homeless: a 325-tick nap
  where he stands), pray (the nearest house whose element has `MotivateReligion`, now read into
  `Landscape_Element.motivate_religion`; 309-tick prayer, +3 x its value), talk (the nearest
  settler of his player out of doors; +20 to each). A hungry man with no food anywhere, or a man
  below his urgent social line with nowhere to go, does not work and tries again every 2 s; one
  between 20 and 60 whose prayer finds no site works on. Afterwards he goes back to his house and
  decides afresh. Fighting, ordered and dead walkers run no errands (update_walker_task returns
  first).
- **Housekeepers**: a woman with a home (and no worker's or carrier's place) gets the
  `.Housekeeper` role, her home as her house, and runs task 36 through `Walker_Task.housework`.
- **Window**: the man's four need bars and the woman's or child's food and sleep bars show the
  values (value x 100 / max); the status icons light for gear, home, partner and the home's
  crockery, furniture and burning oil; the heart is combat's (`Job_Settler.life`).
- **Notices**: hungry, starved and grown up for player 0's settlers (`announce_needs_events`).
- **Smoke** (case 9, after the c1_01 captures): `SMOKE GAME needs map=data_m/c1_01.map settler=0
  food=4809->4799 over one needs tick (14.95 s) hungry_forced=2400 ate settler=7 food=4340
  after_s=8.2 meals=1 housekeepers=0 workers=0 idle=32`. The f_010 job and production smoke runs
  with the needs on. Its woodcutter is homeless, so he naps outdoors (+1000 a nap), and he walks
  44 steps to the main stock house for each meal (+2000), which costs 880 food and sleep. He
  therefore fills his hut about 2.6 times slower: his first wood reaches the store after 1,379 s
  instead of 456 s, and the case allows 40 game minutes. The certificate part is unchanged (5
  deliveries, 131 s).

## Left for later stages

- Berry bushes as a food source (task 22 at a bush, +2000) and women gathering berries.
- Equipment shopping (R9: tools and shoes from stores) and beer kit-out at the barracks; gear wear
  already runs on whatever a settler holds.
- Births (task 46, >= 4 pantry units), the homeless woman's message 8 and a player command to
  assign a dwelling.
- Soldiers' own rest and the "Eat" / "Sleep" commands (R15).
- The minimised window's bars and the row-bonus tooltips (`needs_row_bonus` is ready).
- The player-elimination check every 720 ticks (R14).
- Roads (walking cost 10 instead of 20).
