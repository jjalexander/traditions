# Needs, life and consumption

Settlers get hungry and tired, men of the higher trades need conversation and religion, and food
at or near zero drains life until the settler dies. The rules follow the original as read in the
needs research ([research/needs/spec_needs.md](research/needs/spec_needs.md), cited as SPEC with
its rule numbers R1-R17; the raw evidence log is [research/needs/notes.md](research/needs/notes.md);
its verification is [research/needs/spec_needs_verify.md](research/needs/spec_needs_verify.md) and
the left-out mechanics are in [research/needs/left_out_mechanics.md](research/needs/left_out_mechanics.md)). Every value is in `config/needs.yaml`.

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
| Food loss halved | **The user's design, not the original's:** every food loss (the needs tick, walking, work) is taken at `food_loss_percent` (50) of its amount, the fraction kept per settler for the next loss (`needs_lose_food`), so food falls half as fast. Sleep is unchanged. Gains (meals, beer) are unchanged. | the user [O] |
| Only hunger kills | Sleep, conversation and religion at 0 cost no life. Regen 0 → 200: 100 ticks = 1,494 s = 24.9 min. Starvation 200 → 0: 40 ticks = 597.6 s. | 0x45a2ad callers [V] |
| Walking (R2) | Per completed cell step, food and sleep -10 off road, -5 on a road, halved (rounded down) for soldiers, merchants and anyone with shoes; babies pay it too. Full food to 25% walking continuously off road: 750 steps. **The user's design: half the original's -20 / -10** (walking was 84% of all food spent, research/needs/food_drain_measured.md). | 0x4122e6, 0x41d3bf, 0x45baab [V; amounts the user's] |
| Work (R3) | Per work cycle: food -(Energy - strength), sleep -(Condition - stamina), conversation -(Motivate[1] - rhetoric) at levels 2-5, religion -(Motivate[0] - piety) at levels 4-5, each at least 0. Energy and Condition are 20 at every level [D]. | 0x45b872 [V] |
| Eating (R4) | Below 2500 at a task boundary he eats one unit. With a unit in his home pantry he walks home and the meal is a full home visit (task 35: +5000, plus the visit's sleep, conversation and religion, no eat animation). Otherwise +2000 at the nearest store, producer or ripe berry bush within his WalkRange (53-tick eat animation). Message 0 below 1000 only for an adult at the idle decision, or after a failed meal (not a baby). Babies never eat but pay the walking cost. | 0x45a92b, 0x45796e, 0x457b6a, 0x45319e, 0x45aa2a [V] |
| Beer (R5) | A directly controlled type (WalkOn 256: soldiers, scouts, foreign warriors) below 2500 drinks n = min((10000 - food) / 400, units) and reports hunger if still below; he never looks for food himself. | 0x45a950 [V] |
| Sleeping (R7) | Below 2500: a visit home adds +5000 (+5000 more with furniture); a nap outdoors +1000, a soldier +10000, a scout +5000. Additive, not "to a level". The nap is the creature's own Work_Sleep animation (slot 1001): man 325 frames, woman 440, child 477 [D]. A controlled type (WalkOn 256) or a homeless settler naps: where he stands outdoors, or on the nearest free cell after stepping out of a house. | 0x457a8f, 0x457f13, 0x45312b [V] |
| Home visit (task 35) | A meal if food < 7000 and the pantry has a unit; the sleep above; conversation full when he is married (has a partner and a home); religion full when the home fire burns. Walking home gives a married man full conversation on arrival. | 0x457e48, 0x4124b5, 0x457f42, 0x416732 [V] |
| Conversation and religion (R6) | Urgent below the level's Motivate (20): a man does not start work but goes to talk or pray. The below-60 check runs only at the idle decision when he has no workplace, and after a failed errand (the failed handler below). One prayer: three events of the site's MotivateReligion (temple, headquarters 50, graveyard 100) = +150. Women never pray (Motivate 0 0). | 0x45b845, 0x45b941, 0x45ac43, 0x45b578 [V] |
| Talk (task 29) | The partner: an unmarried adult's favourite acquaintance if within a third of his talk reach with a free cell beside him, else the nearest settler of his player out of doors within the reach (read as JobWalkRange [A]). He walks next to him and plays his own social_speak (slot 1007; 247 frames at Speed 6 = 494 ticks [D, O]). At each frame with event 130 (7 for a woman, 10 for a man, 12 facing E [D]) he gains +20 and the partner too unless a child or baby. An event that finds the partner gone from his cell ends the talk as failed. No partner: Waiting (72 ticks), then the talk fails. | 0x45b441, 0x45b6b3, 0x413d74 [V] |
| Courtship | At a talk event with an unmarried partner of the other sex, an unmarried talker gains +300 affection (a new acquaintance takes a free slot of 4 at 300; all full: nothing). At 9000 he wants to marry: the partner moves to slot 0 and message 5 goes out at each of his decisions. Every needs tick each acquaintance below 9000 loses 1 and is forgotten at 0; a dead settler is forgotten by all. | 0x416c12, 0x416bca, 0x416cca, 0x411203 [V] |
| Religion gate | `needs_work_gate`: Blocked below Motivate, else Work. The pairing is crosswise: conversation reads Motivate[1], religion Motivate[0], so a level 2/3 man (Motivate 0 20) is gated by conversation only. No rate, certificate or experience penalty: he just stops working. | 0x45b845, 0x45a475 [V] |
| Decision order (section 3) | `needs_decide`, the idle decision after every successful errand: food (eat; a controlled type drinks beer and goes on), baby stops, sleep, child stops, controlled type: work or Waiting; woman: always housekeeping (task 36); man: message 5 if he wants to marry, urgent social, the equipment step, work, else the social check or Waiting. | 0x45a4e4 [V structure] |
| A hungry workshop worker (the user's rule) | A workshop worker who can work now (every input in stock, room for the product, so no walk) works when his meal finds no food in reach, instead of Waiting, gets message 0 below 1000, and tries to eat again at his next boundary. A baker's own bread is then food in reach; a hungry miller still earns his certificate. The original runs the failed handler (eat: Waiting). Everyone else keeps the original's Waiting. Measured on f_005, 150 minutes, seeds 1 and 2 (walking at the halved cost) [O]: this rule matched the food-makers-only rule (starved 1 and 0) with a little more bread (129 against 125); letting every worker work on (carriers, gatherers, builders) starved 3 more Vikings on seed 1 and left 5 fewer alive, since they walk off food they cannot replace. | `task_can_produce_now`, `task_need_check`, economy_needs.odin; departs from 0x45a52e |
| Failed handler | `needs_failed_errand`, in the same tick a root errand fails, by the failed command: work inside a house: step out (task 34); sleep: Waiting; eat: message 0 below 1000 (not a baby), Waiting; talk or pray: the social check without that need, else Waiting; housework inside: step out, outdoors the social check, else a talk 1 in 4 (rand & 3 == 0), else Waiting; anything else: the social check (not a soldier), else Waiting. Waiting is 72 ticks. | 0x45a52e..0x45a632 [V] |
| Equipment (R9) | The idle decision's equipment step P+0x13a mod 6 (seeded at random, +1 each decision): steps 0, 2, 4 look at a wooden tool (good 12), an iron tool (13), shoes (16). He fetches it if he lacks it, his type's `Equipment` mask allows it (1 wooden, 2 iron, 4 shoes; shoes always) and his tribe holds one; tools come from a house within his WalkRange, shoes within his JobWalkRange [A]. | 0x45acd1, 0x45ba91, 0x453ddf [V] |
| Characteristics | Every human gets 6 random points (six times rand & 3, each +1 up to 10) when he is created, scripted settlers too. | 0x416450, 0x416eaa [V; O: Bone Valley's scripted settlers sum to 6] |
| Death | A settler who starves or is killed frees his home (a married partner keeps it), loses his partner link and gear, and is forgotten by every acquaintance; the starved count of his player rises. | 0x411203, 0x45c129 [V] |
| Elimination | Every house tick from the second (tick > 720), a player who had people and has none left is eliminated (message 0x1b). | 0x41b92d [V] |
| Victory (the user's rule) | Once a player has been eliminated and every player left is a friend of every other both ways (attitude `friend_at_least`, 70), those players have won: the game window shows "... have won" for good and pauses (Space resumes it, and the game runs on; the user's rule); the API's `/state` reports `over`, `winners`, `won_at` (`victory.odin`). The original's mission goals and loss screen are not built. | [O: the user saw the allied Mayans and Inuit left alone on f_005 while the game ran on] |
| Roads | A map cell is a road when its `rtsm` value has bit 0 set and bits 0x30 clear. A step onto a road costs half an off-road step (5 instead of 10; the original's 10 instead of 20) and is walked at WalkSpeed x 6/4. | 0x4122e6, 0x4172f1 [V] |
| Gear wear (R10) | Every 29.88 s: wooden tools and shoes -2 (gone at <= 1), iron tools -1 (gone at 0), beer none. Pickup 200. | 0x45bc44, 0x45ba91 [V] |
| House wear (R10) | Every 59.76 s, non-store houses: crockery, furniture and oil -1 each. An installed item starts at 40, so one lasts 40 x 59.76 s = 2,390 s = 39.8 min; oil at 0 puts the fire out. | 0x4198fe, 0x41993a, 0x41a551 [V] |
| Pantry (R8) | One carried food becomes 2 units, 4 with crockery; deposits do not clamp to the row's capacity. A birth needs >= 4 units. | 0x457d48, 0x41a1b9, 0x457c0a [V] |
| Growth (R12) | A baby older than 18 needs ticks becomes a boy or girl (jobs 2, 3); a child older than 42 a civilian or woman (0, 1). Age is never reset, so a scripted child grows up 642 s into the mission. | 0x45a662, 0x45a702 [V] |
| Row bonus (R17) | `needs_row_bonus`: the window's per-row bonus value (shoes, home, crockery/furniture, married with a home, fire, characteristics); the conversation row reads stamina as the original does. | 0x45beec, 0x45bfd5 [V] |

## Housekeeping (needs_housekeeping.odin)

An adult woman with no food or sleep need always keeps house (task 36, 0x457bb2; SPEC R8); she
talks only when task 36 fails (the failed handler above). A homeless woman's task 36 fails at once
(0x457bc8). The procs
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
- **Full pantry** (Q2) [V]: a food run fails when the pantry row is full.
- **Reach**: food is searched within her WalkRange, items within her JobWalkRange [A].
- **Steps**: `housework_begin` (choose, find the source, promise the good). Started outdoors, she
  first walks home (`Home_First`, which gives the walk-home bonus and re-checks the room) → walk to
  the source → `housework_take` after `housework_take_seconds` (3 ticks, measured) → walk home →
  `housework_deliver` after `housework_put_seconds` (5 ticks, measured) or
  `housework_install_seconds` [A] → the next decision. `housework_cancel` releases a promise.
  Nothing to do, no source, a full pantry or a failed path: the failed handler (inside she steps
  out, outdoors the social check, a 1-in-4 talk or Waiting). `housework_retry_seconds` [A] is only
  the pause when the needs are off.
- **Births**: with a birth order she runs task 36's birth branch first (`task_birth_decide`, below).
- **Left out**: berry gathering for the pantry (the engine has no gathering of bush food into a
  carried good [I]), the player-specific flag at [0x4bce17 + player*0x33] that forces food runs,
  and homeless women asking for a home (message 8).

## Families and orders (family.odin, economy_orders.odin)

The player's family, rest and barracks orders (docs/AI.md, the command table). Sources:
research/needs/fork_a.md ("Homes", "Who starts courtship", "Marriage itself", "Birth"),
left_out_mechanics.md Q4, Q10, Q11, combat/data.md §7 and combat/ranged_verify.md C24.

- **Dwellings** [V]: a house type with State bit 1 holds 1, 2, 3 or 5 families for its Level 0..3
  (0x418a3f). A family is a resident woman with her resident husband and her linked child; any other
  resident counts alone (0x418931). The room test (0x418820): he already lives there, his spouse
  does, he is a child, or there are fewer families than places. `Command_Assign_Home` is set_home
  (0x413214): he moves in and his spouse and linked child follow. Detach is leave_home (0x41233f):
  the spouse and the child leave with him when they lived in the same home.
- **Look for spouse** (task 26) [V]: the nearest eligible creature within `spouse_search_range`
  (50, [A] unit: cell steps here): same player, adult, single, the other sex, not inside a building;
  a woman takes no soldier; affection is not consulted. The target's stack is reset and he waits
  `spouse_freeze_seconds` (task 50, 50 ticks). The searcher walks to his cell, re-pathing while he
  moves, and they marry on the same cell. Nobody in reach: the task fails at once and the order
  is refused (`Nobody_Found`). The engine also skips a walker another searcher froze, one moved by a
  player's walk, and one fighting [I]. The searcher, man or woman, follows the target wherever the
  target goes until the searcher reaches them. When the target goes into a house, the searcher
  walks to its door and waits there [O: the user; research/needs/spouse_follow.md]. The search fails
  when the target dies or marries someone else, when a woman's target becomes a soldier, or when
  there is no way to the target.
- **Marry** (0x415163) [V]: both become spouses; when both have a home the couple moves into the
  one nearer the man's workplace (the searcher's home when he has none), else into the one home
  there is; each forgets the other as an acquaintance; the player's marriage counter rises
  (`Job_Session.marriages`).
- **Birth** (task 36 → 46, 0x457bd5) [V]: `Command_Give_Birth` sets her order (H+0x22: 4 boy,
  5 girl) and gives her husband the pending order 46 at once [O: the user;
  docs/research/needs/birth_order_husband.md]. Both work to fulfil it [O: the user]: at his next
  decision, and while he waits at home, he brings food to their pantry while it holds fewer than
  `birth_pantry` units (one unit a run from the nearest house holding food within his walk range,
  `task_birth_help`), then goes home and waits for her. They coordinate (`birth_should_fetch`):
  food either is carrying home counts; with one unit missing only the one with the shorter run to
  food and home goes (the wife on a tie) while the other waits at home; with more missing both go;
  the birth's wait starts only once both are in and the pantry holds its units. At her next
  housekeeping decision: with fewer than `birth_pantry` (4) pantry units she
  brings food (task 37, forced); with no spouse the order is cleared; otherwise she walks home and
  her husband gets the pending order 46 again (if he is not already on it). Once both are
  inside, both wait `birth_wait_seconds` (50 ticks, [A]); she takes 4 pantry units and the baby is
  born at the home's door, her order cleared. The baby (0x415506): job 4 or 5, linked to the mother,
  living in her home, with the six random characteristic points and a baby's start values; he
  grows by the existing growth rule (a child after 19 needs ticks, an adult after 43, who then
  leaves the home and the mother link, 0x45a712).
- **Babies as creatures**: a newborn is appended to `Job_Session.settlers` (source =
  `next_source`, after the mission's creatures); the economy gives him a walker and the needs'
  counters (`economy_make_births`, after the step's walker loop); the viewer appends a mission
  creature and draw with the mother's colours, his walk data and look, and grows the combat arrays
  (`viewer_sync_new_settlers`). Every per-settler array stays the length of the settler list.
- **Eat!** (order 0x12, task 31, Q4) [V]: for a directly controlled type (WalkOn 256: soldiers,
  scouts). He walks to the picked cell, runs the food search from there (task 21's finder, his
  WalkRange), walks to the source and eats one food (+2000). Nothing found: the player's counter
  rises (`Economy.food_not_found`), he waits `eat_order_fail_seconds` (10 ticks) and the task fails.
- **Sleep!** (order 0x13) [V]: his stack is cleared, he leaves any building and naps at once,
  whatever his sleep (the controlled types' nap: +10000, a scout +5000).
- **Barracks** (task 51, options 0..11) [V]: Assign workplace on a barracks recruits a soldier or a
  non-carrier man: his workplace is cleared, he walks in and stays until his food or sleep falls
  below 2500 (food: the Barracks_Hungry event, message 0x12), or option 11. Options 0..8 take the
  row's goods from the barracks' stock and give the new job; 9 sets the beer bit and
  `beer_units` (slot 200, not added); 10 returns the rank-I weapon and armour and makes him a
  civilian (0x412945); the window offers a row by its required job, beer below `beer_offer_below`
  (100) units, Release to soldiers, Leave to anyone (0x4159c3..0x415a8c).
- **The ring** (settler_window_ring.md rows A, H, I, K, L): Sleep! (115) and Eat! (108) for a
  controlled type; Assign a home (100, green) for an adult, Detach a home (104) while he has one;
  Look for spouse (112, green) for an unmarried adult who is no soldier; Get a boy / girl (107 /
  109) for a fertile woman. Eat! and Assign a home pick a cell or a house (hints 412, 397).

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
| Beer units per kit-out | 200 | `beer_units`, needs.yaml `eating` |
| Phase of the three clocks | first tick one full period after the start | `Needs_Clocks`, needs.odin |
| Growth applied at the needs tick that crosses the age, not at the next idle decision | same tick | `needs_step`, needs_world.odin |
| Installing an item at home | 0.415 s (the put-down) | `housework_install_seconds`, needs.yaml `housekeeping` |
| Housekeeper's pause when the needs are off | 2 s | `housework_retry_seconds`, needs.yaml `housekeeping` |
| A carried good when her errand is cancelled | lost | `housework_cancel` |
| How far a nap, or stepping out of a house, looks for a free cell | 60 rings | `nap_spot_rings`, needs.yaml `sleeping` |
| Message 5 ("wants to marry") as a notice | shown once per chosen partner, though the original sends it at each decision | `announce_needs_events`, viewer_needs.odin |
| Which creature value the two search radii hold (CT+0x166 for food and tools, CT+0x168 for talk partners, shoes and a woman's items) | 0x166 = WalkRange, 0x168 = JobWalkRange (left_out_mechanics.md "Guessed values") | `Needs_Animation.walk_range_steps` / `job_range_steps`, needs_world.odin |
| When in its frame an animation event fires | at the frame's start: frame f fires f x ticks-per-frame ticks in | `build_needs_animations`, needs_world.odin |
| Unit of Look for spouse's radius 50 | cell steps | `spouse_search_range`, needs.yaml `family` |
| The birth's wait with both at home | 50 ticks (4.15 s) | `birth_wait_seconds`, needs.yaml `family` |
| A newborn's colours and walk speed until the viewer knows his walk style | the mother's | `viewer_sync_new_settlers`, `economy_make_births` |

Inference [I]: the tribe holds a tool when any house of his player stocks it (the statistic
0x42bdad, not read further). The radii come from the creature's data (150 and 100 when it has
none) and are converted to steps as the job system converts JobWalkRange.

Structural constants, not configurable: the 6 characteristic points and their rand & 3 (rolled by
the job session before the needs config loads; [V] like the cap 10), the equipment cycle of 6 over
3 items, and the elimination starting at the second house tick (tick > 720).

## Left out (mechanics the evidence does not settle)

- **The decision cooldown P+0x124** (Q6): nothing but its init writes it, so it is always 0; not
  modelled.
- **Druid oil delivery to homes** (Q1): no code found; only the woman's task 38 installs oil (0x458b8d,
  0x41a562). The druid makes oil at the temple and nothing more is modelled for him.
- **The skeleton after death** (Q3): the original leaves a 13-frame skeleton played once; the
  engine's landscape drawer loops every element, so it is not drawn (as docs/COMBAT.md notes).
  Orphans are not handled: no birth or child link exists.
- **Soldier rest** (Q4): a soldier without a workplace takes his food and rest decisions from
  combat's selector, once per idle cycle (docs/COMBAT.md, "The idle cycle"): beer or the hungry
  message, then Sleep below 2500, a nap where he stands (+10000). The player's "Sleep!" and
  "Eat!" are built ("Families and orders").
- **Families, the rest** (Q11): homes, Look for spouse, marriage and births are built. Left out:
  the newly-weds' Goto_Partner (task 25) after the wedding, whose walk the evidence does not
  describe; the homeless woman's message 8 and its answer (0x43adcf, open in
  research/ai/computer_player.md); the wedding celebration's animation.
- **Barracks, the rest** (Q10): recruiting, kitting, beer, Release and Leave are built. The
  original's barracks window layout is not captured (the house window's barracks section uses [A]
  positions), the barracks life bar is not drawn, and the "required job" column is checked as the
  window offers rows (the executor itself does not read it, C24).
- **Tools at work** (Q9): men fetch tools and shoes, and shoes halve the walking cost, but the
  production tool bonus is not wired to the fetched tools: production rates already take tool
  flags and the economy passes none.
- **Women gathering berries** for the pantry (Q8): the engine has bush food only as a place to eat
  [I], so this is left out; a hungry settler does eat at a ripe bush within his WalkRange.
- **Roads, the rest** (Q13): a step between two road cells costs half in the path search, as the
  original's 1 against land's 2 (`path_step_cost`, research/production/roads_drawing.md §3); other
  terrain costs (stone 3) are not modelled; slopes (+-2) and signposts are not modelled.
- **Elimination, the rest** (Q12): it counts the living settlers, not a statistics sample; the
  contact condition on message 0x1b, switching the AI off and the loss screen are not modelled.
  A notice is all.
- **Waiting** is not drawn: a civilian waiting stands still without the original's wait animation.
- **Work failures**: no work errand fails in the engine, so the handler's work branch (step out of
  the house) runs only from tests.
- **"MotivateCulture" sites** (`bigrock01`, Olmec heads) for talking: not used (SPEC R6 open).
- **Message texts** (ids 0, 5, 7, 8, 0x19, 0x1b): the notices carry their own short text.

## In the game

- **Clock and costs**: `begin_viewer_economy` loads `config/needs.yaml` (`read_needs_config_file`,
  one `NEEDS config` log line) and sets `Economy.needs.active`. `economy_step` then charges every
  walker's completed cell steps (`Walker.steps_done`, counted at the two step-completion sites of
  `walker_advance`) and runs `needs_step`. `task_credit_work` charges the work cost with the
  settler's characteristics from the job system (`Settler_Jobs.characteristics`). A bare economy
  (the economy tests) keeps `active` off and behaves as before.
- **Errands** (`economy_needs.odin`): `task_need_check` runs `needs_decide` at every task boundary
  of a worker or carrier (top of `task_decide`), for a walker without a role (the unemployed,
  children, homeless women) whenever he has nothing to do, and at a housekeeper's every decision.
  Eat (home: walk home, then the home visit; else the nearest store, producer or ripe bush within
  reach: take, eat), sleep (home: hidden for the stay, then task 35; controlled or homeless: a nap),
  pray (the nearest house whose element has `MotivateReligion`, read into
  `Landscape_Element.motivate_religion`; a tribe's temple, whose element has none, counts as 50, the
  Viking temple's: `house_prayer_value`, the user's rule [O: the Mayan spearmaker never worked
  with nowhere to pray; research/needs/tribe_prayer_sites.md]; 309-tick prayer, +3 x its value),
  talk (the events above),
  equip (walk to the source, take, equip on the spot), Waiting (72 ticks where he is). An errand
  that fails (no source, a failed path, the partner gone) runs `task_need_fail`, the failed handler.
  A finished errand sends a worker back to his house; a housekeeper inside her home decides there.
  Fighting, ordered and dead walkers run no errands (update_walker_task returns first). The
  animation lengths and talk events come from each creature's own data
  (`build_needs_animations`, `Needs_World.animations`).
- **Roads**: `begin_viewer_economy` reads the map's `rtsm` layer into `WALK_ROAD` cells; the
  walker steps onto a road at the road speed and counts it in `Walker.road_steps_done`, which
  `needs_charge_walk` charges at 10.
- **Death**: a starved settler goes through `job_session_kill` (home, partner, gear,
  acquaintances), as combat's kills now do, and the economy releases his walker
  (`economy_release_dead_walker`).
- **Inside a house**: a walker inside is hidden and names the house (`Walker.inside`, set only
  through `walker_go_inside` / `walker_go_outside`). A fallen house (docs/COMBAT.md, Buildings)
  puts everyone inside out alive with no errand (`economy_eject_house`); homes in it are given up,
  so its people become homeless (they nap and eat away), and an errand or housework that named it
  fails through `task_need_fail`. The user's forced exit (`buildings.forced_exit_below` in
  config/combat.yaml, below 10% condition; not the original) puts the occupants out the same way
  and keeps the house closed (`economy_house_closed`): eating and sleeping at home fall back to a
  meal away and a nap, a housekeeper's housework at home fails (`.Housekeep`), and going home or
  in to work takes `task_house_refused` (the needs check, else the failed handler). Errands at the
  door (meals at a store or producer, prayer, equipment) still go on, as nobody enters.
- **Housekeepers**: a woman with a home (and no worker's or carrier's place) gets the
  `.Housekeeper` role, her home as her house, and runs task 36 through `Walker_Task.housework`.
- **Window**: the man's four need bars and the woman's or child's food and sleep bars show the
  values (value x 100 / max); the status icons light for gear, home, partner and the home's
  crockery, furniture and burning oil; the heart is combat's (`Job_Settler.life`). A dwelling's
  house window shows its residents family by family [O: the user]: `home_family_order` lists each
  family as `home_families` counts it (husband, wife, linked child; the families in the women's
  settler order), then those who live alone (a single man or woman, a child whose mother lives
  elsewhere) in settler order. The people box (`house_figures`, viewer_house_gui.odin) keeps an
  empty place between a family and its neighbours, inside the original's spreading rule (the box's
  width less 40, at most 30 apart), and draws each family of two or more on a light block of its
  own. Not the original's: its box lists the house's places, residents and visitors in one row.
  A resident's hover text ends "( lives in home number N)", the original's role text 393, after
  his place's role when he holds one in that house [O: the user checked it in the original;
  research/interface/house_window_hover_labels.md]. N counts the
  dwelling's homes in the box's order, one per family and one per resident living alone
  (`house_home_number`), as the original numbers them [O: the user]. A married resident's number
  is followed by the rings glyph ('$', font slot 0x04) [O: the user].
- **Notices**: hungry, starved, grown up and wants to marry for player 0's settlers, and a
  player's elimination (`announce_needs_events`).
- **Smoke** (case 9, after the c1_01 captures): `SMOKE GAME needs map=data_m/c1_01.map settler=0
  food=4809->4799 over one needs tick (14.95 s) hungry_forced=2400 ate settler=7 food=4340
  after_s=5.8 meals=1 housekeepers=0 workers=0 idle=32`. The f_010 job and production smoke runs
  with the needs on. Its woodcutter is homeless, so he naps outdoors (+1000 a nap) and walks to
  the main stock house for each meal (+2000). His first wood reaches the store after 1,288 s
  (84 deliveries) instead of 456 s without needs, and the case allows 40 game minutes. The
  certificate part is unchanged (5 deliveries, 131 s).

## Left for later stages

- Women gathering berries for the pantry.
- Beer kit-out at the barracks, and the tool bonus at work.
- Marriage, births (task 46, >= 4 pantry units), the homeless woman's message 8 and a player
  command to assign a dwelling.
- The "Eat" / "Sleep" commands (R15).
- The minimised window's bars and the row-bonus tooltips (`needs_row_bonus` is ready).
- The skeleton after death, and the loss screen.
