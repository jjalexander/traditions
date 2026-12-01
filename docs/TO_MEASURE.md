# Values still to extract from the original

Every value the engine uses that is an educated guess rather than read from the original's data,
code or a measurement on the running game. Each is tagged **[A]** where it is defined (code comment,
config key, system doc) and listed here, so that once the engine is complete the remaining
original-game measurements are one list.

**Policy.** Guess *values*, never *mechanics*. A number the original's data, code or a quick
measurement doesn't settle (a duration, rate, threshold, amount, radius) gets a sensible guess at
once, tagged [A] and listed here; work never waits on a probe run for it. A *mechanic* (what
happens, in what order, who does what, what triggers what, what stops what) must follow the
original: research it from the data, the disassembly or the manual before building it, and
leave it out, documented, rather than invent it.

How to settle them: `tools/original_probe` (README there) logs the original's creatures, houses,
animations and clock on every world tick; `docs/PRODUCTION.md` shows the first results. A recipe says
which mission, what to watch and what to log.

Columns: **Value** what is guessed; **Guess** what the engine uses now; **Where** the constant, config
key or doc that holds it; **Settle by** the measurement or source that would replace it.

When a value is settled: put the measured number in its place, change its tag to [measured] (or
[V] with the address), note the measurement in the system doc, and delete its row here.

## Production and walking (docs/PRODUCTION.md)

| Value | Guess | Where | Settle by |
|---|---|---|---|
| JobWalkRange unit (gatherer search radius) | 1 unit = 0.4 cell steps (100 → 40 cells) | `JOB_WALK_RANGE_STEPS`, production.odin | Probe: woodcutter with trees at known cell distances; find the farthest tree he takes |
| How work animations add to a workshop cycle | 2007 (or 2001) + 52 ticks + 2008, frames x Replays at one frame a tick | `cycle_seconds`, production.odin | Probe: time 3 cycles of a trade with a work animation (toolsmith, baker), as was done for the mill |
| Whether `Replays` counts extra plays | plays = Replays (at least 1) | `animation_seconds`, production.odin | Probe: count frames of CutTree (34 x 5) on a woodcutter |
| Time for an action whose animation the creature lacks | 0.5 s | `DEFAULT_ACTION_SECONDS`, production.odin | Probe: a gatherer whose pick-up slot is missing |
| Where a full output row stops a workshop | checked at the start of a cycle | economy_tasks.odin (Producer) | Probe: fill a workshop's output row and watch the worker's job state |
| Turning and start-up pauses of a walker | not modelled (0) | walkers.odin | Probe: the miller log already shows 13-16 tick steps at turns; fit a rule |
| The miller's 65-tick trip outside after each cycle (animations 639-643) | not modelled | economy_tasks.odin | Probe: check whether every workshop worker does it and what triggers it |
| Idle retry delay | 2 s | `TASK_RETRY_SECONDS`, economy_tasks.odin | Probe: a gatherer with no resource in reach |
| Carriers gaining experience per delivery | yes | economy_tasks.odin | Probe: a carrier trainee's progress byte (person+0x148) across deliveries |
| Two carriers chasing the same good (the original does not coordinate) | goods are promised at both ends, no double trips | economy.odin | Probe: two carriers, one good |
| Ground layout of a house's door offset | `EntryPoint` read as an offset from the placement cell | mission.odin, landscape.odin | Probe: door cells are already visible with tools/original_grid |
| Step lengths used by the path search cost | 32 along a row, 21 to the next row | pathfinding.odin | Probe: which of two equal-step paths the original takes (affects path choice only, not time) |
| How a walker standing on blocked ground gets off it (a door on the BaseArea, a site placed over him) | he may cross the start's blocked cells, each at +65536 and no more than the nearest open cell needs, so he leaves by the fewest blocked cells | `PATH_COST_ESCAPE`, pathfinding.odin; research/movement/pathing.md | Probe: place a site over a standing settler, log his cells until he moves; disassembly of 0x42605d's start handling |
| Where a Go to onto blocked ground ends | the open cell fewest steps from the clicked cell | `walk_grid_nearest_open`, `order_route`, viewer.odin | Probe: right-click a settler onto a house and onto water, log where he stops |
| A Go to with no way there | refused (`Cannot_Walk`), he does not move | `order_move_draw`, viewer.odin | Probe: right-click a settler onto an island he cannot reach |
| Go to's walking speed | the walk type's `WalkSpeed` as pixels per second along the route (the presentation walk), not the economy's per-step time | `walk_speed_pixels_per_second`, viewer.odin | Probe: time a Go to of known steps against an economy walk of the same steps |
| How fast store demand climbs: one +1 per failed store-allowed search, and a failing walker searches again after `TASK_RETRY_SECONDS` | follows the 2 s retry | `economy_demand_failed_search`, economy_storage.odin; PRODUCTION.md Storage | Probe: a store's demand bytes (record +0x3c) while settlers fail to find food in reach |
| A merchant's pause after a failed walk or a closed post (message 0x11) | 2 s (`TASK_RETRY_SECONDS`) | `task_merchant_update`, economy_tasks.odin | Disassembly: the parent task's push of task 5 after a failure (0x45ab9d..0x45abb4) |

## Animal trades, wells and growth (docs/PRODUCTION.md; research/production/animal_trades.md, wells_growth_planting.md)

| Value | Guess | Where | Settle by |
|---|---|---|---|
| One water hole's digging time when the data has no BuildRiver animation (the installed data gives 115 ticks [D]) | 120 ticks (BuildStreet's) | `dig_ticks`, economy_construction.odin; research/production/well_digging_rule.md | Only needed for data without slot 2003 on the trainee builder; time a BuildRiver in the original |
| How long a carrier works at a well for one bucket (the user's rule: water is drawn by whoever fetches it) | 10 s | `well_draw_seconds`, economy_trades_config.odin; economy.yaml `wells.draw_seconds`; research/production/well_drawing.md | Watch a bakery's carrier at the well in the original and time his stay |
| A wandering animal's direction | each of the 6 equally likely (the original's draw was not traced to its bias) | `animal_decide`, economy_animals.odin | Disassemble the direction draw in the wander branch of 0x411a08 |
| How long one wander step takes | the animal type's `walk_step_seconds` (ceil(256 / WalkSpeed) ticks), as for settlers | `Animal_Type.step_seconds`, viewer_animals.odin | Probe: a rabbit's cell changes over 200 ticks |
| Spots a computer player reserves at once (own cap, not max-sites) | 2 | `SCRIPT_MAX_PLANS`, computer_script_ai.odin; docs/AI.md | A design value: on a forested map, watch whether rows wait on the cap (`Planned`/`Site_Limit` refusals) |
| How long a computer player's chosen warrior may stall before it is set aside, and for how long, and what gap between passes counts as the rule being off (our rule after the user's) | 300 s; 900 s; 30 s | `SCRIPT_KIT_STUCK`, `SCRIPT_KIT_ASIDE`, `SCRIPT_KIT_PAUSE`, computer_script_ai.odin; docs/AI.md, The next warrior | Autoplay `--trace-sites` `kit:` lines: stalls against kits armed |
| The weights a computer player draws his next warrior by (the user chose a weighted draw; the mix is ours) | spearman 40, archer 25, swordsman 35 | `SCRIPT_KIT_SHARES`, computer_script_ai.odin; docs/AI.md, The next warrior | A design value: ask the user, or compare with the original AI's army mix in its .per scripts |
| Full kits of a warrior held (stores and barracks) at which a computer player stops making that kit and draws it only when every kit within reach is in stock (our rule) | 3 | `SCRIPT_KIT_BUFFER`, computer_script_ai.odin; docs/AI.md, The next warrior | Autoplay `--trace-sites` `barracks` lines: kits held against recruits armed |
| Food and sleep (percent of the bar) a man needs before a computer player sends him to a barracks as a recruit, so he does not walk out again (our rule; the walk-out lines are 25 %) | 30 % | `SCRIPT_RECRUIT_FIT`, `ai_recruit_fit`, computer_script_ai.odin; docs/AI.md, Soldiers | Autoplay `--trace-sites` `recruit order` lines: food and sleep at the order against men who reach the barracks and are armed |
| Units of a military good held at which a computer player's workshop making only such goods gives its men back, and below which it takes men again (our rule after the user's) | 10; 5 | `SCRIPT_KIT_GOODS_MAX`, `SCRIPT_KIT_GOODS_RESUME`, computer_script_ai.odin; docs/AI.md, A cap on military goods held | Autoplay: military goods held against recruits armed and soldiers lost; a barracks waiting on a kit good means the cap is too low |
| How many times his search range a gatherer walks to clear a reserved spot (our rule after the user's) | 2 | `CLEARING_REACH_FACTOR`, economy_clearing.odin; docs/AI.md | Autoplay with `--trace-sites`: reserved spots cleared against wood made |
| How long a computer player's reserved spot waits for its trees before it is given up | 1200 s | `SCRIPT_PLAN_PATIENCE`, computer_script_ai.odin; docs/AI.md | A design value: watch reserved spots on a forested map (`--trace-sites` prints them) for how long clearing takes |
| How little room a house's output row may have left before store carriers collect from it ahead of nearer houses and ground goods (the user's rule) | 1 good | `near_full_room`, economy_trades_config.odin; economy.yaml `store_carriers.near_full_room` | A design value: watch workshops stopped by a full output row in autoplay |
| How much nearer a good lying on the ground counts than one still to be worked (gatherers) or a house's goods (store carriers) (the user's rule: slightly prioritized) | 3 steps | `ground_bonus_steps`, economy_trades_config.odin; economy.yaml `ground_goods.bonus_steps` | A design value: tune by watching woodcutters and carriers beside logs and refund piles in autoplay |
| How often wild game breeds (the user's rule; the original has no breeding) | one pass every 7200 ticks (597.6 s) | `animal_breed_ticks`, economy_trades_config.odin; economy.yaml `animals.breed_ticks`; economy_animal_breeding.odin | A design value: tune with the user against how fast hunters empty a map in autoplay |
| How many of a breeding species' last animals hunters spare (our rule, so a hunted species can breed back) | 2 | `animal_breed_keep`, economy_trades_config.odin; economy.yaml `animals.breed_keep`; `animal_hunt_kept`, economy_animal_breeding.odin | A design value: verification autoplays (f_001/f_010) for species kept alive against pelts lost |
| How long a huntsman's house's game may stay out of view before the house no longer counts as live or as room for a hunter (our rule) | 3 ground-memories | `SCRIPT_ROOM_DEAD`, computer_script_ai.odin; docs/AI.md, Pelts are kept for a huntsman's tent | Autoplay `ground` trace lines: how long game stays out of view of tents that later see it again |
| How far, by the walk from his store, a computer player who hunts nowhere looks for game to put a huntsman's house by (our rule) | 80 steps | `SCRIPT_PELT_REACH`, computer_script_ai.odin; docs/AI.md, Pelts are kept for a huntsman's tent | Verification autoplays: `AUTOPLAY end pelts` tents placed and spare pelts against carry walks |
| How many huntable animals within 15 steps of one make a herd a computer player puts a huntsman's house by, and how many pelts beyond a tent's cost he stops staffing pelt workshops at while he hunts nowhere (our rules) | 3 animals; 4 pelts | `SCRIPT_PELT_HERD`, `SCRIPT_PELT_BUFFER`, computer_script_ai.odin; docs/AI.md, Pelts are kept for a huntsman's tent | Verification autoplays: tents placed against tents dead within minutes; pelts held at the end |
| How far one of a breeding species' last animals, boxed in, looks for an open cell to move to instead of being deleted (our rule) | 12 steps | `ANIMAL_REFUGE_RANGE`, economy_animals.odin; docs/PRODUCTION.md | A design value: count boxed-in deletions and moves in autoplay |
| How near a mate of its species must stand for an animal to breed (the user's rule) | 12 steps (was 4) | `animal_breed_mate_range`, economy_trades_config.odin; economy.yaml `animals.breed_mate_range` | A design value: it is checked once a pass against animals that wander up to 10 steps from their anchor, so a thinned herd pairs on only some passes; watch births per pass in autoplay |
| The local crowding that stops breeding (the user's rule) | 6 or more of its species within 8 steps | `animal_breed_density_cap`, `animal_breed_density_range`, economy_trades_config.odin; economy.yaml `animals.breed_density_cap`, `animals.breed_density_range` | A design value: compare with the herd sizes the missions place (`SetCreature` counts) |
| The most of a species breeding can bring back on the map (the user's rule) | 100 % of the count the mission placed (it replaces hunted game, no growth beyond the start) | `animal_breed_map_percent`, economy_trades_config.odin; economy.yaml `animals.breed_map_percent` | A design value: ask the user whether game should grow past the mission's count |
| Which animals breed (the user's rule) | land types with `AnimalHuntable` (rabbits, snow rabbits, boar, bears, bison); not fish, sheep, the mule or the butterflies and mosquitoes | `animal_breeds`, economy_animal_breeding.odin | A design value: ask the user about fish (a fish level regrowing) and the shepherd's flock |
| A farm's field that woodcutters clear first (the user's rule; the original has no such rule) | the cells within 6 of the farm's door | `farm_field_radius`, economy_trades_config.odin; economy.yaml `farming.field_radius`; `farm_field_doors`, economy_tasks.odin | A design value: tune by watching farms beside forests in autoplay |
| Region flood fill: water is a cell off buildable ground (`sfgm` bit 1 clear) whose point has a water triangle (GroundFlagSet 2), the border pattern (flag 1) is in no region, the rest is land; 6-neighbour flood, regions under 10 cells dropped | as stated | `build_region_map`, economy_ground.odin; `viewer_economy_ground_kind`, viewer_animals.odin; research/production/map_border_water.md | Compare with the original's region map (map record table) on f_010 and f_005's edge |
| An animation event fires at its frame's start (f ticks into the play; gated codes on the last play) | frame start | `animation_event_seconds`, production.odin | Probe: the tick of a hunter's kill against the Prick start |
| After a failed hunt, fishing or shearing try, or after sowing one cell, he goes home before the next try | goes home | `task_send_home` in `task_trade_update`, economy_hunting.odin | Probe: a farmer sowing several cells in a row; does he return to the tent between them? |
| The centre of a trade's search: the house's door (hunter, fisher, farmer) and the placement cell (shepherd; its working area is still flooded from the door, `sheep_find`) | door / placement cell | `task_trade_decide`, `hunt_search`, `sow_find`, economy_hunting.odin | Disassemble the centre passed to the job search (0x452d.. kind 7, 9, 11). Lead: the 240-tick freeze with the own-cell test implies a shepherd reach of about 20 cells, so a JobWalkRange unit of about 0.2 would fit (docs/research/ai/kit_chains_verify9.md) |
| A killed animal on a cell holding a non-replaceable landscape element leaves no corpse | no corpse | `animal_kill`, economy_animals.odin | Probe: kill a rabbit standing on a tree's cell |
| The sowing search leaves out grass (FlagSet 2) lying under another object's ExtendedArea, which ThrowOut's own test (0x45b360) would refuse; otherwise he walks back to that cell forever | left out | `sow_cell_fits`, economy_hunting.odin | Disassemble 0x41dbe3 (which flag bits it tests) and watch a farmer next to a bush in the original |
| The farmer walks to an adjacent cell of the one he sows, not onto it | adjacent accepted (path goal) | `task_sow_begin`, economy_hunting.odin | Probe: a farmer's cell while ThrowOut plays |
| Wording of the idle workplace notice 0x16 | "%s has had no worker for 20 minutes" | `announce_economy_events`, viewer_animals.odin | Read message 0x16's text from the installation's message tables |

## Construction (docs/PRODUCTION.md, Construction; research/production/construction.md)

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Build menu order | houses.cif order of the Viking list (the original draws a tree) | `construction_menu`, economy_construction.odin | Read the tree built by the build window (0x444b79) or capture the original's build window |
| How long a builder takes to put a good down at the site | `TASK_UNLOAD_SECONDS` | `task_builder_update`, economy_construction.odin | Probe: a builder's arrival at a site to the start of BuildHouse |
| Whether the vicinity rule (own creature within 40) counts people inside houses | they count | `construction_own_creature_near`, economy_construction.odin | Disassemble 0x436abd's creature walk (hidden flag test) |
| A site's look | the house's body, alpha 60..255 by progress, tint {200,190,170}; no BuildLayers | `draw_map_house_item`, viewer_map.odin | Read the BuildLayers drawing and capture a site in the original |
| Row label of a builder in a site's window | "(builder)" | `house_person_label`, viewer_house_gui.odin | Capture a site's window (mode 11) in the original |
| A site's window | its type's window with a progress line; a damaged house's condition line | `house_construction_text`, viewer_house_gui.odin | Capture a site's window (mode 11) and a damaged house's window |
| Build window key and art | C; the Change Trade list's frame (sprite 173), listbox and close button | viewer_build_gui.odin | Capture the original's build window and read its key binding |
| Placement verdict text | "<house>: build here" or the refusal's name, under the pointer | `draw_build_gui`, viewer_build_gui.odin | Capture the original's placement cursor over good and bad ground |

## Jobs and school (docs/JOB_SYSTEM.md)

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Study time | `STUDY_SECONDS` | job_rules.odin | Probe: a student's progress per tick in school |
| A graduate leaves school and frees his seat | yes | job_session.odin | Probe: watch a school with a waiting student |
| The human plays player 0; unassigned tribes are Vikings | yes | job_session.odin | Read the mission loader (player kind table at 0x4bcdf0) |

## Combat (docs/COMBAT.md)

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Rest between two swings of an ordered attack (the original's task 43 revalidation; findings 1 infers anim + 2 brain ticks plus a turn) | 0.33 s [A: coordinator's choice; original swing period unknown] | `ATTACK_RECOVER_SECONDS`, combat_config.odin; `pause_seconds` per unit, config/combat.yaml | Probe (SPEC 7 Q1): two swordsmen fighting; count ticks between consecutive entries of attack frame 9 in the creature log; pause = period - 11 ticks |
| Swing length: one frame per tick (Speed 12) | 11 x 0.083 = 0.913 s swordsman, 9 frames spearman, 26 archer [A: coordinator's choice] | `ATTACK_FRAME_SECONDS`; `swing_seconds` per unit | Same log: ticks from attack frame 0 to the animation's end (SPEC 6.1 reads it as one tick per frame) |
| Impact frame for a set without a blow Event | frame 9 | `ATTACK_IMPACT_FRAME` (the shipped sets all have their Event, read [D]) | None needed while every set has its Event |
| Ticks per task state in the idle cycle (findings 1 infers S+72 pop, S+73 selector, S+74 Guard, S+77 next wait; the Guard swing period anim + 3 ticks) | 1 tick per state: Guard 2 ticks after a wait or a strike ends, the next wait 3 ticks after a failed Guard, a Guard swing 1 tick after its face | `engage.state_ticks`, config/combat.yaml | Probe: log a lone idle swordsman's animation and frame per tick for 20 s (wait start to wait start = 77 ticks?), then a guard duel: ticks from the end of one Guard swing to the next frame 0 (3?) |
| Unit of the free-cell search limit 0x3c (0x455067) | 60 rings | `engage.free_cell_rings` | Disassembly of 0x455067's loop, or a probe: crowd soldiers on one cell and log how far the last one walks |
| Starting attitude between player 0 and players the mission gives no SetDiplomacy | 30 (hostile) | `hostility.local_vs_computer` | Probe (SPEC 7 Q5): `peek` rel[a][b] at [P(a)+0x194+4b] at mission start in a mission whose AI lacks SetDiplomacy |
| Facing of a soldier that has not walked or waited yet | unknown, so his first swing starts unturned and his first wait snaps to its StartDirection | `Combat_Fighter.facing` = -1, combat.odin | Probe: read the map object's direction nibble (+0x1c) of placed soldiers at mission start |
| Interval between new paths toward a moving target | 0.249 s | `chase.repath_seconds` | Probe: log a chasing soldier's path target each tick (follow mode 2) |

## Needs (docs/NEEDS.md)

Probe recipes P0-P16 are in `research/needs/spec_needs.md` section 6 (more in `research/needs/left_out_mechanics.md`); the combat recipes (SPEC 7 Qn) are in `research/combat/SPEC.md`; P0 (the probe's needs columns and
`pokep`/`pokeh`) comes first.

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Home stay inside (task 35's wait(10), executor ticks or world ticks) | 10 world ticks = 0.83 s | `home_stay_seconds`, needs.odin; needs.yaml `durations.home_stay_seconds`; NEEDS.md | P3: ticks from the husband turning hidden to visible, and the ai+0x106 counter |
| Beer units after a barracks kit-out (slot P+0x13e) | 200 | `beer_units`, needs.odin; needs.yaml `eating.beer_units`; NEEDS.md | P10: slot value after kit-out, and -n per refill |
| Phase of the needs, gear and house clocks (does t % 180 fire at tick 0?) | first tick one full period after the start | `Needs_Clocks`, needs.odin; NEEDS.md "Clock" | P1: food/age steps against the world tick from mission start |
| When growth applies (the tick that crosses the age, or the next idle decision) | the crossing tick | `needs_step`, needs_world.odin; NEEDS.md | P9: job change step against the age +1 step |
| Time to install furniture, crockery or oil at home (task 38 at the door) | the measured put-down, 5 ticks = 0.415 s | `housework_install_seconds`, needs.odin; needs.yaml `housekeeping.install_seconds`; NEEDS.md | P15: steps from the wife reaching her door to house+0x6c = 40 |
| Pause before a housekeeper retries while the needs are off (with them on, a failed task 36 runs the failed handler) | 2 s | `housework_retry_seconds`, needs.odin; needs.yaml `housekeeping.retry_seconds`; NEEDS.md | None needed while the game always runs the needs; remove the key if that stays so |
| What happens to a good a housekeeper carries when her errand is cancelled | lost | `housework_cancel`, needs_housekeeping.odin; NEEDS.md | P15: kill or reassign a wife carrying oil and watch the stocks |
| How far a nap, or stepping out of a house (task 34), looks for a free standing cell (0x45312b's limit) | 60 rings | `nap_spot_rings`, needs.odin; needs.yaml `sleeping.nap_spot_rings`; NEEDS.md | Disassemble 0x45312b's loop bound, or probe: fill the cells round a homeless napper and watch where he lies down |
| Which creature value the needs' two search radii hold (CT+0x166: food, tools; CT+0x168: talk partners, shoes, a woman's items) | 0x166 = WalkRange, 0x168 = JobWalkRange | `Needs_Animation`, needs_world.odin; NEEDS.md | Disassemble the creature-type loader's writes to +0x166 / +0x168, or probe: a talk partner just inside 100 against just inside 150 cells |
| When in its frame an animation event (talk event 130) fires | at the frame's start, f x 2 ticks into social_speak | `build_needs_animations`, needs_world.odin; NEEDS.md | Probe: the tick of each +20 conversation step against the talk's first tick |
| Message 5 ("wants to marry") shown as a notice once per chosen partner, though the original re-sends it at each of his decisions | once | `announce_needs_events`, viewer_needs.odin; NEEDS.md | Watch the original's message list while an unmarried man wants to marry: does it repeat or merge? |
| Unit of Look for spouse's search radius 0x32 (0x4558d3) | 50 cell steps | `spouse_search_range`, needs.odin; needs.yaml `family.spouse_search_range`; NEEDS.md "Families and orders" | Disassemble 0x4558d3's distance test, or probe: order Look for spouse with the only single man 40 against 60 cells away |
| Task 50 Wait_for_time(50) on the man a Look for spouse targets (world ticks or another unit) | 50 world ticks = 4.15 s | `spouse_freeze_seconds`, needs.odin; needs.yaml `family.spouse_freeze_seconds`; NEEDS.md; research/needs/spouse_freeze.md | Probe: how long the targeted man stands still after the woman sets out, against the walk she needs to reach him |
| Task 46's wait(50) with both spouses at home (world ticks or executor ticks) | 50 world ticks = 4.15 s | `birth_wait_seconds`, needs.odin; needs.yaml `family.birth_wait_seconds`; NEEDS.md | Probe: ticks from the husband turning hidden in the home to the baby appearing |
| A newborn's colours and walk speed before the viewer reads his own walk data | the mother's | `viewer_sync_new_settlers`, viewer_family.odin; `economy_make_births`; NEEDS.md | Probe: the baby creature's colour and speed fields right after a birth |

## Families and barracks interface (docs/AI.md, docs/COMBAT.md "Barracks kit-out")

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Barracks section positions in the house window: recruit list, offered rows, kit stock line | recruits (172, 48, 112x72); rows (172, 132, 112x144); stock line y 290 | `BARRACKS_RECRUIT_LIST`, `BARRACKS_OPTION_LIST`, `BARRACKS_STOCK_Y`, viewer_barracks_gui.odin | Disassembly of the barracks window (mode 10, 0x44ff38), or a capture of the original's barracks window |
| Barracks rows drawn as text labels, not the original's icons | labels | `BARRACKS_OPTION_LABELS`, viewer_barracks_gui.odin | The barracks window's art (mode 10 drawing) |
| Remap kind of the Sleep!, Eat!, Get a boy and Get a girl coins (115, 108, 107, 109), and of Detach a home (104, taken as green with the home coin) | yellow; Detach green | `RING_COMMAND_ART`, viewer_settler_gui.odin | Button table 0x4b2f30 entries for 11015, 11016, 11004 and the birth buttons, or a capture of a soldier's and a married woman's ring |

## Interface

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Escape closes chart, trade list, waiting command, ring, in that order | that order | viewer_jobs.odin | Watch the original |
| A short press is a click, a drag pans | threshold in viewer.odin | viewer.odin | Watch the original |
| Settler-window trade list scrolls by whole rows | `TRADE_SCROLL_ROWS` | viewer_settler_gui.odin | Disassembly of the trade list's scroll (as was done for the school list, 0x4493bd) |
| Storage window positions: items required, goods list, the selected good's rows and the - / + buttons (ids 50004-50007) | list (22, 152, 256x144); rows at y 300 / 316; buttons at x 106/122 and 236/252 | `STORAGE_LIST`, `STORAGE_BUTTONS`, viewer_house_gui.odin; CULTURES_UI_FORMAT.md | Disassembly of the mode 7 drawing (0x44f6f2) and the button table 0x44b7df, or a capture of the original's warehouse window |
| Storage window goods named by goods.cif name, not drawn as icons | names | viewer_house_gui.odin | Where the mode 7 list draws the icons; the mapping itself is GUI sprite 40 + Type (0x435be9, production/house_stock_display.md 3) |
| Workshop window goods names: goods.cif name instead of the original's goods text picked by count (0x4032f7, 0x40354d) | goods.cif `Name` | `draw_house_stock_rows`, viewer_house_gui.odin | Read 0x4032f7 and the goods text library it indexes |
| Remap kind of the trading post coins (158-161) | yellow | `RING_COMMAND_ART`, viewer_settler_gui.odin | Button table 0x4b2f30 entries for 11021-11024 |
| Family banner animation clock `tick[0x4bcfb8]` (0x405ea0) | the landscape animation clock | `house_banner_frame` via `frame_clock`, house_signs.odin; research/rendering/sign_colours.md | Probe: frames per second of a dwelling's banner in c1_03 against a tree's sway |
| Lobby player rows: positions and columns (gui.cif declares none) | rows 38 px apart from (222, 84), 426 wide; icon 40 px, names x 264 (328 wide, tribe name over chief and tribe kind), colour x 594, team x 620 | `LOBBY_ROW_*`, viewer_lobby.odin; CULTURES_UI_FORMAT.md, Lobby | The MP Lobby drawing code in Cultures.exe, or a capture of the original's lobby |
| Lobby human's name | the mission's NameChief (the original uses the name typed on MP Player Name) | `lobby_from_mission`, lobby.odin | The MP Player Name screen and the lobby row code |
| Lobby slot icons: helmet (67) for the human, computer (64) for a computer player | by eye | `LOBBY_SPRITE_*`, viewer_lobby.odin; docs/research/interface/lobby_screen.md | The lobby row drawing code in Cultures.exe |
| Lobby name of a player the mission gives no NameChief | "Player N" | `lobby_default_name`, lobby.odin | The original's lobby row code |
| Lobby chat back (sprite 54) drawn from (190,325) as its top-left corner | top-left, not centred by its hotspot | `LOBBY_CHAT_BACK`, viewer_gui.odin | A capture of the original's lobby |
| Lobby colour dot palette order = engine colour index | declaration order of the ten `Player Color` sets | `LOBBY_COLOUR_PALETTES`, lobby.odin | The lobby's colour button code in Cultures.exe |
| How far a builder looks round his site for a fallen log (the user's rule, not the original's) | 50 cells | `construction.pickup_cells`, config/economy.yaml | Play feel; the original's builders fetch only from houses |
| When green land counts as scarce for computer players' sites (our rule) | under 25% of walkable terrain points within 30 steps of the base | `SCRIPT_GREEN_SCARCE`, `SCRIPT_GREEN_RANGE`, computer_script_ai.odin; docs/AI.md, Where sites go | Autoplay on a winter map and a green one: farms' room and totals |
| Where green land is scarce: how far other houses keep their anchors from it, and how much of it a farm needs near its door (our rule) | 8 cells; 10 green cells within 10 of the door | `SCRIPT_GREEN_KEEP`, `SCRIPT_FARM_GREEN`, computer_script_ai.odin; docs/AI.md, Where sites go | Autoplay on winter maps: grain sown and food from farms |
| How far a computer player's gatherer house must be from its good before it is torn down | 40 cells (the default trade's search radius) for 180 s | `SCRIPT_GATHER_SEARCH`, computer_script_ai.odin; docs/AI.md, Exhausted houses | Per-trade JobWalkRange; autoplay counts of demolitions |
| How far a fisher looks for fish from his tent's door | 13 steps (JobWalkRange 100/3 x 0.4) | `SCRIPT_FISH_REACH`, computer_script_ai.odin; docs/AI.md, Fished-out water | The fisher's JobWalkRange in the job data; probe: fish at known distances from the door |
| Settlers each food worker after a house's first feeds, for a computer player's birth test (our rule) | 5 (the first worker 15) | `fed-per-extra-worker`, computer_script.odin; docs/AI.md, Fished-out water | Food made per worker against workers per house, from autoplay |
| A computer player's bread chain measuring window: how long its houses' input rows are sampled and its food eaten and baked are counted before scale-bread reads them | 120 s | `SCRIPT_BREAD_WINDOW`, computer_script_ai.odin; docs/AI.md, The bread chain | A design value: compare bread made and births over 180 minutes on f_005 and f_010 at 60, 120 and 300 s |
| Share of a window's samples a bakery or mill may lack a whole unit of an input before scale-bread counts the input short | 50 % | `SCRIPT_BREAD_SHORT_PERCENT`, computer_script_ai.odin; docs/AI.md, The bread chain | A design value: log each bakery's and mill's lacking share against its output per minute |
| Minutes within which a falling flour or grain stock would be gone before scale-bread adds the house that makes it | 30 min | `SCRIPT_BREAD_RUNOUT`, computer_script_ai.odin; docs/AI.md, The bread chain | A design value: compare starvation and chain houses over 240 minutes on f_005 at 15, 30 and 60 |
| Seconds scale-bread waits after placing a bread chain house before the next | 360 s | `SCRIPT_BREAD_SETTLE`, computer_script_ai.odin; docs/AI.md, The bread chain | A design value: time from site to first product for bakeries and mills in autoplay |
| Seconds a computer player's huntsman's tent may have no game in its huntsmen's reach before it is torn down | 600 | `game-teardown` strategic number, computer_script.odin; docs/AI.md, Fished-out water | A design value: compare food made over 90 minutes on f_005 and f_010 at a few values |
| Weight of a gatherer's walk to its good (a shepherd's: to the nearest sheep) against the walk from the store in a computer player's site score (not woodcutters) | 2 | `SCRIPT_GATHER_WEIGHT`, computer_script_ai.odin; docs/AI.md, A gatherer by its good | A design value: compare goods gathered per hour at a few weights on f_005 |
| How far a computer player's land gatherer looks for a site when none is near its good (our rule) | 30 steps | `SCRIPT_LAND_RANGE_FAR`, computer_script_ai.odin; docs/AI.md, Fished-out water | Autoplay: clay pits placed and clay made on f_005 |
| How far a huntsman searches from his door, for a computer player's crew count | 40 steps (JobWalkRange 100 x 0.4) | `SCRIPT_HUNT_REACH`, computer_script_ai.odin; docs/AI.md, A huntsman's crew goes by its game | The JobWalkRange unit (research/production/animal_trades.md); probe: a hunter and a rabbit at known distances |
| Free sowable cells a computer player's farm site needs within its farmer's reach, and the trip weights its site score uses (our rule) | 12 within 12 steps of the door, its own outline left out; 4 × field distance + 2 × walk to the mill or store, per grain | `SCRIPT_FARM_ROOM`, computer_script_ai.odin; docs/AI.md, Where sites go | Autoplay: grain sown per farm, and farms placed on winter maps |
| Ripe berry bushes a computer player's fruit farm needs within its collector's reach, none reached by another of his fruit farms (our rule) | 10 | `SCRIPT_FRUIT_ENOUGH`, computer_script_ai.odin; docs/AI.md, Where sites go | Autoplay: food a fruit farm makes per hour against the bushes in its reach |
| How near a sheep must stand to a computer player's shepherd's site (our rule; a flock swung 5-22 steps from a hut that made 265 wool; with the site scored by its walk to the nearest sheep, 15 lost 15 % of trips against 13 % at 8, research/ai/shepherd_sites_verify16.md) | 15 steps | `SCRIPT_SHEEP_RANGE`, computer_script_ai.odin; docs/AI.md, Where sites go | Autoplay `--trace-sites` `shepherds` lines: wool made and gone per search against where the flock stands, minute by minute; players with sheep who find no site |
| How far from a computer player's shepherd's house a sheep still counts as his when a new shepherd's site is chosen (our rule) | 20 steps | `SCRIPT_SHEEP_REACH`, computer_script_ai.odin; docs/AI.md, Where sites go | Autoplay `shepherds` lines: wool per hut where two huts share sheep |
| How long a computer player's huntsman's tent holds more men than game before one goes (our rule) | 30 s | `SCRIPT_CREW_MEMORY`, computer_script_ai.odin; docs/AI.md, A huntsman's crew goes by its game | Play feel; autoplay: idle hunter time against food from hunting |
| A stationed archer's wait after a scan that finds nobody (wait(4), read from the code but provisional) | 52 ticks | `engage.garrison_wait_ticks`, config/combat.yaml; docs/COMBAT.md, Towers and stationed archers | Probe: a Guard_House archer with no target, ticks between scans (research/combat/SPEC.md §7 row 4) |
| How long a stationed archer who walks back in hungry stays inside before his needs are checked again (the original scans once first) | 5 s | `TASK_GUARD_SECONDS`, economy_tasks.odin; docs/COMBAT.md, Towers and stationed archers | Probe: a hungry Guard_House archer, time inside per visit |
| What a computer player's army counts a soldier and a stationed archer for, how near the target it counts them, how much stronger it must be, its least size and the men kept home (our rule after the user's peace treaty) | rank I-III = 1-3; stationed archer 200 %; within 25 cells; 150 %; 4 soldiers; 2 kept | `attack-ratio`, `attack-min`, `defend-keep`, `guard-bonus` (computer_script.odin), `SCRIPT_WAR_LOCAL`, `ai_soldier_rank`; docs/AI.md, Peace treaty and attacks | Autoplay: armies that win against armies that fall back |
| The food a head a rising food stock must hold before a computer player counts it as feeding one more (births, new adults to the army; our rule after the user's) | 2 | `SCRIPT_TREND_RESERVE`, computer_script_ai.odin; docs/AI.md, New adults to the army | Autoplay: births against starving |
| How long a man who grew up may still be sent to the army before the staffing rules may take him (our rule after the user's) | 60 s | `SCRIPT_DRAFT_WAIT`, computer_script_ai.odin; docs/AI.md, New adults to the army | Autoplay: drafted men against men lost to other work |
| How a computer player's army keeps together (our rule after the user's): the cells round a rally point that count as there, the share that must be there, each leg's length, how long it waits for the slowest, the looks before a stalled walk is given again, and how long a player out of walking reach is left alone | 4 cells; two thirds; 12 cells; 60 s; 2 looks (6 s); 600 s | `SCRIPT_WAR_GROUP`, `SCRIPT_WAR_LEG`, `SCRIPT_WAR_LEG_WAIT`, `SCRIPT_WAR_STALL`, `SCRIPT_WAR_UNREACHABLE`, computer_script_ai.odin; docs/AI.md, Peace treaty and attacks | Autoplay pictures of armies on the march |
| How near a hostile manned tower a computer soldier with no enemy soldier near attacks it, and how long before he is sent again if refused (our rule after the user's) | 18 cells; 10 s | `SCRIPT_STORM_REACH`, `SCRIPT_STORM_RETRY`, computer_script_ai.odin; docs/AI.md, Every defender | Autoplay: towers taken against soldiers lost to them |
| How long a computer player waits after an army falls back before sending the next | 120 s | `SCRIPT_WAR_REST`, computer_script_ai.odin; docs/AI.md, Peace treaty and attacks | Play feel |
| How a computer player's army gets ready (our rule after the user's; his 85 % food line is not a guess): the sleep a soldier wakes with that counts as full, how long the army waits for its last soldier before it is called off, and how long before a nap or meal not begun is ordered again | 99 %; 240 s; 6 s | `SCRIPT_WAR_SLEPT`, `SCRIPT_WAR_PREPARE`, `SCRIPT_WAR_PREP_WAIT`, computer_script_ai.odin; docs/AI.md, Getting ready | Autoplay: prep seconds per army and soldiers left out |
| Which of two equally defended players a computer player's army goes for (our rule, not the original's) | the one with more houses he can see, then the nearer | `ai_war_target`, computer_script_ai.odin; docs/AI.md, Peace treaty and attacks | Disassembly of the original's attack target choice (research/ai/computer_player.md §5) |
| How high an arrow arcs on screen and how far above the shooter's feet it leaves | 8 px per arc unit; 24 px | `ARROW_ARC_PIXELS`, `ARROW_LAUNCH_LIFT`, viewer_arrows.odin; docs/COMBAT.md, Towers and stationed archers | Screenshots of the original: an arrow's path from a tower and from a standing archer |
