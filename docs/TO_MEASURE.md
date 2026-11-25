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

## Interface

| Value | Guess | Where | Settle by |
|---|---|---|---|
| Escape closes chart, trade list, waiting command, ring, in that order | that order | viewer_jobs.odin | Watch the original |
| A short press is a click, a drag pans | threshold in viewer.odin | viewer.odin | Watch the original |
| Settler-window trade list scrolls by whole rows | `TRADE_SCROLL_ROWS` | viewer_settler_gui.odin | Disassembly of the trade list's scroll (as was done for the school list, 0x4493bd) |
