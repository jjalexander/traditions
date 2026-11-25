package cultures

// How much a workplace makes and how long it takes.
//
// - **Clock.** The original's world runs in ticks of 83 ms, 12 to the game
//   second (0x41b7b4 waits 0x53 ms per tick; 0x41b7f2 divides the tick counter
//   by 12 for the clock). The engine matches its results, not its steps: every
//   original duration is converted to seconds here (original_ticks_to_seconds)
//   and counted down every 60 Hz sim step, carrying the remainder from one timed
//   action into the next so long runs do not drift.
// - **Quantity.** One cycle, or one good a gatherer brings home, adds `rate`
//   tenths x 10 / 100 to the house's first outgoing row, truncated (0x454adf,
//   0x4572d4): `rate = base + bonus x n` from the house's `Production base bonus`
//   (100 25 when the line is absent), n counting a master (MasterType 64,
//   0x454a9d), wooden tools and iron tools (0x454ab5, 0x454ac9). A farmer
//   trainee (75 17) makes 7 tenths a sheaf, a joiner master (100 50) 15.
// - **Workshop cycle** (state machine 0x456fb5): with at least one whole good in
//   every incoming row, take one of each (0x45473f), play work animation 2007
//   (2001 without one), count 50 ticks (0x4570ce, 4.15 s), play 2008 if the
//   trade has it, then deposit and gain experience (0x45b6f8). The duration is
//   in cycle_seconds so measured values can correct it [I: the 50 counts and
//   the animation lengths are read from the code and data; the frame rate is
//   not settled].
// - Nothing scales the time by experience or tools; they only raise the
//   quantity [M 11.10.3.1.1].

// One original world tick (0x41b7b4: 0x53 ms; measured 83.00 ms over 2447
// ticks in Ice Age, tools/original_probe).
ORIGINAL_TICK_SECONDS :: 0.083
// A creature animation, walking included, shows one frame per world tick
// (measured: the frame index steps once a tick).
CREATURE_FRAME_SECONDS :: ORIGINAL_TICK_SECONDS
// The workshop countdown between the work animations (0x4570ce), and the ticks
// the job state machine adds round it. Measured on the Ice Age mill (no work
// animation): grain leaves the input row and flour appears 52 ticks later, in
// all four cycles timed.
WORKSHOP_COUNTDOWN_TICKS :: 50
WORKSHOP_CYCLE_OVERHEAD_TICKS :: 2
// Taking a good out of a house or putting one in at its door plays no
// animation; measured on the Ice Age miller: 3 ticks to take grain from the
// headquarters, 5 to put it into the mill.
HOUSE_PICK_UP_TICKS :: 3
HOUSE_PUT_DOWN_TICKS :: 5
// A walker crosses one cell, along a row or to the next row alike, in
// ceil(256 / WalkSpeed) ticks: his step progress grows by WalkSpeed a tick and
// the step ends at 256 (measured: speed 24 → 11 ticks, 26 → 10, 22 → 12).
WALK_STEP_PROGRESS :: 256
// Production line defaults when a house declares none [D houses.cif reader].
PRODUCTION_DEFAULT_BASE :: 100
PRODUCTION_DEFAULT_BONUS :: 25
// Creature animation and walk slots (creatures.cif `Animation`, `AnimationX`,
// `WalkType`).
SLOT_WALK :: 1000
SLOT_PICK_UP :: 1002
SLOT_PUT_DOWN :: 1003
SLOT_WORK :: 2000
SLOT_WORKSHOP :: 2001
// The second work animation: the hunter's SpearThrow, the farmer's ThrowOut.
SLOT_WORK_ALT :: 2002
SLOT_HOUSEWORK :: 2007
SLOT_HOUSEWORK_END :: 2008
// JobWalkRange when a creature declares none, and how many cell steps one unit
// of it is [A: the unit is not known (spec open item); 100 gives the 40 steps
// a woodcutter searches round his hut].
DEFAULT_JOB_WALK_RANGE :: 100
JOB_WALK_RANGE_STEPS :: f32(0.4)
// Seconds for an action whose animation the creature lacks [A: a missing
// animation (0x452c10 lookup fails) presumably costs no time; a short pause
// keeps the walker visibly there].
DEFAULT_ACTION_SECONDS :: 0.5

// original_ticks_to_seconds converts an original duration to real time.
original_ticks_to_seconds :: proc(ticks: f64) -> f64 {
	return ticks * ORIGINAL_TICK_SECONDS
}

// original_ticks_to_steps is the same duration in 60 Hz sim steps, unrounded.
original_ticks_to_steps :: proc(ticks: f64) -> f64 {
	return original_ticks_to_seconds(ticks) / SIM_STEP
}

// Walker_Timing is what a trade's creature data says about its work, by job.
Walker_Timing :: struct {
	known:            bool,
	// Seconds to work a resource (slot 2000), pick a good up (1002), put it
	// down (1003), and one workshop cycle (cycle_seconds).
	work_seconds:     f64,
	pick_up_seconds:  f64,
	put_down_seconds: f64,
	cycle_seconds:    f64,
	// How far the trade searches for work, in cell steps.
	search_steps:     int,
	// The trade's JobWalkRange as declared (the hunter, fisher, shepherd and
	// farmer divide it, search table 0x4b5730).
	job_walk_range:   int,
	// When the work animation's (slot 2000) work event fires (codes 120..140:
	// the hunter's Prick 127, the fisher's catch 129, the shepherd's shear 132),
	// and the second work animation (slot 2002: the hunter's SpearThrow 126, the
	// farmer's ThrowOut 128): its length and its event. 0 for none.
	work_event_seconds: f64,
	alt_seconds:        f64,
	alt_event_seconds:  f64,
	has_alt:            bool,
}

// Work event codes (0x4141c1 → 0x45ae9e). A gated code fires only on the last
// play of a replayed animation (creature +0x32 == 1, 0x4141fa): PickUp's 120,
// ThrowOut's 128 and Shear's 132 (animal_trades.md 1.3, wells_growth_planting.md 5).
WORK_EVENT_FIRST :: 120
WORK_EVENT_LAST :: 140
WORK_EVENT_PICK_UP :: 120
WORK_EVENT_SOW :: 128
WORK_EVENT_SHEAR :: 132

// animation_event_seconds is when an animation's first work event fires: at
// its frame (one frame a tick, at the frame's start [A, as the talk event]),
// on the last play when the code is gated. 0 and false without one.
animation_event_seconds :: proc(animation: ^Animation) -> (f64, bool) {
	plays := 0
	for replay in animation.replays { plays += replay }
	plays = max(plays, 1)
	for event in animation.events {
		if event.value < WORK_EVENT_FIRST || event.value > WORK_EVENT_LAST { continue }
		gated := event.value == WORK_EVENT_PICK_UP || event.value == WORK_EVENT_SOW || event.value == WORK_EVENT_SHEAR
		frame := event.frame
		if gated { frame += (plays - 1) * animation.frames }
		return f64(frame) * CREATURE_FRAME_SECONDS, true
	}
	return 0, false
}

// production_rate is a worker's rate: base + bonus for each of master, wooden
// tools and iron tools (0x454a9d..0x454ac9). The economy has no equipment yet,
// so only the master counts.
production_rate :: proc(definition: ^House_Definition, master: bool, wood_tools := false, iron_tools := false) -> int {
	base, bonus := PRODUCTION_DEFAULT_BASE, PRODUCTION_DEFAULT_BONUS
	if definition != nil && definition.has_production { base, bonus = definition.production[0], definition.production[1] }
	n := 0
	if master { n += 1 }
	if wood_tools { n += 1 }
	if iron_tools { n += 1 }
	return base + bonus * n
}

// production_tenths is what a rate adds to the first outgoing row: rate x 10 /
// 100 tenths, truncated (0x454adf).
production_tenths :: proc(rate: int) -> int {
	return max(rate, 0) * 10 / 100
}

// animation_seconds is how long an animation plays: its frames, times its
// `Replays` when it declares any [U: whether Replays counts extra plays].
animation_seconds :: proc(animation: ^Animation) -> f64 {
	plays := 0
	for replay in animation.replays { plays += replay }
	return f64(animation.frames * max(plays, 1)) * CREATURE_FRAME_SECONDS
}

// cycle_seconds is one workshop cycle: animation 2007 (2001 without it), the
// 50-tick countdown and the state machine's 2 ticks, then 2008 if any
// (0x457066, 0x457015). Without animations it is the measured 52 ticks; how
// the animations add to it is not yet measured [I].
cycle_seconds :: proc(housework, housework_end: f64) -> f64 {
	return housework + original_ticks_to_seconds(WORKSHOP_COUNTDOWN_TICKS + WORKSHOP_CYCLE_OVERHEAD_TICKS) + housework_end
}

// walk_step_seconds is how long a creature with this walk speed takes to cross
// one cell, in any direction: ceil(256 / speed) world ticks. 0 when he cannot
// walk.
walk_step_seconds :: proc(walk_speed: int) -> f32 {
	if walk_speed <= 0 { return 0 }
	ticks := (WALK_STEP_PROGRESS + walk_speed - 1) / walk_speed
	return f32(original_ticks_to_seconds(f64(ticks)))
}

@(private = "file")
slot_seconds :: proc(creatures: ^Creature_Set, animations: ^Animation_Set, creature: ^Creature_Type, slot: int) -> (f64, bool) {
	seconds, _, found := slot_seconds_and_event(creatures, animations, creature, slot)
	return seconds, found
}

// slot_seconds_and_event is a slot animation's length and its work event's time.
@(private = "file")
slot_seconds_and_event :: proc(creatures: ^Creature_Set, animations: ^Animation_Set, creature: ^Creature_Type, slot: int) -> (seconds, event: f64, found: bool) {
	entry, has_slot := creature_slot(creatures, creature, slot, false)
	if !has_slot { return 0, 0, false }
	for &animation in animations.animations {
		if entry_name_equal(animation.name, entry.names[0]) {
			event, _ = animation_event_seconds(&animation)
			return animation_seconds(&animation), event, true
		}
	}
	return 0, 0, false
}

// walker_timing reads one creature type's timing.
walker_timing :: proc(creatures: ^Creature_Set, animations: ^Animation_Set, creature: ^Creature_Type) -> Walker_Timing {
	timing := default_walker_timing()
	timing.known = true
	if seconds, event, ok := slot_seconds_and_event(creatures, animations, creature, SLOT_WORK); ok { timing.work_seconds, timing.work_event_seconds = seconds, event }
	if seconds, event, ok := slot_seconds_and_event(creatures, animations, creature, SLOT_WORK_ALT); ok { timing.alt_seconds, timing.alt_event_seconds, timing.has_alt = seconds, event, true }
	if seconds, ok := slot_seconds(creatures, animations, creature, SLOT_PICK_UP); ok { timing.pick_up_seconds = seconds }
	if seconds, ok := slot_seconds(creatures, animations, creature, SLOT_PUT_DOWN); ok { timing.put_down_seconds = seconds }
	work, has_work := slot_seconds(creatures, animations, creature, SLOT_HOUSEWORK)
	if !has_work { work, _ = slot_seconds(creatures, animations, creature, SLOT_WORKSHOP) }
	end, _ := slot_seconds(creatures, animations, creature, SLOT_HOUSEWORK_END)
	timing.cycle_seconds = cycle_seconds(work, end)
	range := creature.job_walk_range > 0 ? creature.job_walk_range : DEFAULT_JOB_WALK_RANGE
	timing.job_walk_range = range
	timing.search_steps = max(int(f32(range) * JOB_WALK_RANGE_STEPS), 1)
	return timing
}

// job_search_steps is a trade's search radius in cell steps with its search
// kind's divisor (table 0x4b5730: JobWalkRange / divisor; the unit is
// JOB_WALK_RANGE_STEPS [A]).
job_search_steps :: proc(timing: Walker_Timing, divisor: int) -> int {
	range := timing.job_walk_range > 0 ? timing.job_walk_range : DEFAULT_JOB_WALK_RANGE
	return max(int(f32(range / max(divisor, 1)) * JOB_WALK_RANGE_STEPS), 1)
}

default_walker_timing :: proc() -> Walker_Timing {
	return Walker_Timing{
		work_seconds = DEFAULT_ACTION_SECONDS,
		pick_up_seconds = DEFAULT_ACTION_SECONDS,
		put_down_seconds = DEFAULT_ACTION_SECONDS,
		cycle_seconds = cycle_seconds(0, 0),
		search_steps = int(f32(DEFAULT_JOB_WALK_RANGE) * JOB_WALK_RANGE_STEPS),
		job_walk_range = DEFAULT_JOB_WALK_RANGE,
		work_event_seconds = DEFAULT_ACTION_SECONDS,
		alt_seconds = DEFAULT_ACTION_SECONDS,
		alt_event_seconds = DEFAULT_ACTION_SECONDS,
	}
}

// build_job_timings gives every job number its creature type's timing; jobs
// with no creature type keep the defaults.
build_job_timings :: proc(creatures: ^Creature_Set, animations: ^Animation_Set, allocator := context.allocator) -> []Walker_Timing {
	timings := make([]Walker_Timing, MAX_JOB_NUMBER + 1, allocator)
	for &timing in timings { timing = default_walker_timing() }
	for &creature in creatures.types {
		if !creature.has_master_job || creature.master_job < 0 || creature.master_job > MAX_JOB_NUMBER { continue }
		timings[creature.master_job] = walker_timing(creatures, animations, &creature)
	}
	return timings
}

// job_timing is a job's timing, the defaults when the economy has none.
job_timing :: proc(economy: ^Economy, job: int) -> Walker_Timing {
	if job >= 0 && job < len(economy.timings) { return economy.timings[job] }
	return default_walker_timing()
}

// job_has_master_bonus: the job's type carries MasterType 64 (MASTER_TYPE_MASTER,
// person_overlays.odin), whose work counts as one bonus (0x454a9d). The job book
// keeps each type's MasterType as its flags.
job_has_master_bonus :: proc(book: ^Job_Book, job: int) -> bool {
	job_type, ok := job_type_for(book, job)
	return ok && job_type.flags & MASTER_TYPE_MASTER != 0
}
