package cultures

// The needs applied to a mission (docs/NEEDS.md): every settler's needs and
// life, every dwelling's crockery, furniture, oil and Sacred Fire, and the
// three periodic gates as timers. The economy owns this state
// (Economy.needs); needs_step runs once per 60 Hz sim step.

Needs_Event_Kind :: enum u8 {
	// Food fell below the hungry line (message 0).
	Hungry,
	// Life reached 0 by starvation (0x45c114); combat removes him (life 0 is
	// death, combat_step).
	Starved,
	// A baby became a child, or a child an adult (message 7).
	Grew,
	// A home's oil ran out and its Sacred Fire went out (0x41993a).
	Fire_Out,
	// One unit eaten (needs_settler_eat).
	Ate,
}

Needs_Event :: struct {
	kind:    Needs_Event_Kind,
	// A settler index, or a workplace for Fire_Out.
	index:   int,
	value:   int,
	seconds: f64,
}

Needs_World :: struct {
	config:  Needs_Config,
	clocks:  Needs_Clocks,
	// Per workplace (the job session's order).
	comfort: [dynamic]House_Comfort,
	// Per workplace: its element's MotivateReligion, > 0 for a prayer site
	// (begin_economy_world fills it).
	site_value: [dynamic]int,
	// The walkers act on their needs (errands, walking and work costs). Off in
	// a bare economy (the economy tests); the game turns it on.
	active:  bool,
	// Per settler: the walker's completed steps already charged.
	charged_steps: [dynamic]int,
	// This step's events; economy_step clears them as the step starts.
	events:  [dynamic]Needs_Event,
	seconds: f64,
	// Totals since the start, for the smoke and the tests.
	needs_ticks: int,
	meals:       int,
}

destroy_needs_world :: proc(world: ^Needs_World) {
	delete(world.comfort)
	delete(world.site_value)
	delete(world.charged_steps)
	delete(world.events)
	world^ = Needs_World{}
}

// begin_needs_world gives every workplace an empty comfort record and every
// settler his starting needs, from the built-in values (needs_set_config
// replaces them with config/needs.yaml's).
begin_needs_world :: proc(world: ^Needs_World, session: ^Job_Session, allocator := context.allocator) {
	destroy_needs_world(world)
	world.config = needs_default_config()
	world.comfort = make([dynamic]House_Comfort, len(session.workplaces), allocator)
	world.site_value = make([dynamic]int, len(session.workplaces), allocator)
	world.charged_steps = make([dynamic]int, len(session.settlers), allocator)
	world.events = make([dynamic]Needs_Event, allocator)
	needs_seed_settlers(world, session)
}

// needs_set_config takes a loaded config; with reseed the settlers' starting
// values are rolled again from it (only before the first step).
needs_set_config :: proc(world: ^Needs_World, session: ^Job_Session, config: Needs_Config, reseed: bool) {
	world.config = config
	if reseed { needs_seed_settlers(world, session) }
}

// needs_seed_settlers rolls every settler's starting needs (0x45a058), each
// from his own seed, so a mission always starts the same.
needs_seed_settlers :: proc(world: ^Needs_World, session: ^Job_Session) {
	for &settler, i in session.settlers {
		seed := u32(settler.source + 1) * 2654435761 + u32(i)
		settler.needs = needs_init(&world.config, needs_profile(session, i), &seed)
	}
}

// needs_profile reads what a settler's creature type and job level say.
needs_profile :: proc(session: ^Job_Session, settler: int) -> Needs_Profile {
	p: Needs_Profile
	if settler < 0 || settler >= len(session.settlers) { return p }
	job := session.settlers[settler].jobs.job
	if index, ok := job_type_index(&session.book, job); ok {
		job_type := &session.book.types[index]
		p.flags = job_type.flags
		if level, level_ok := find_job_level(&session.book, job_type.level); level_ok { p.level, p.has_level = level^, true }
		if index < len(session.type_walk_on) { p.controlled = session.type_walk_on[index] & WALK_ON_CONTROLLED != 0 }
	}
	p.merchant = job == JOB_MERCHANT
	p.scout = job == JOB_SCOUT || job == JOB_SCOUT_OTHER
	return p
}

@(private = "file")
needs_note :: proc(world: ^Needs_World, kind: Needs_Event_Kind, index, value: int) {
	append(&world.events, Needs_Event{kind = kind, index = index, value = value, seconds = world.seconds})
}

// needs_step advances the three gates by `seconds` and runs every elapsed
// tick: the needs tick on each living tracked settler (with growth and the
// hungry and starvation notices), the gear wear, and the house wear of every
// house that is not a store (0x4198fe skips storage buildings).
needs_step :: proc(world: ^Needs_World, session: ^Job_Session, stocks: []House_Stock, seconds: f64) {
	world.seconds += seconds
	ticks := needs_clocks_advance(&world.clocks, &world.config, seconds)
	config := &world.config
	for _ in 0 ..< ticks.needs {
		world.needs_ticks += 1
		for &settler, i in session.settlers {
			if settler.dead || !settler.needs.tracked { continue }
			p := needs_profile(session, i)
			n := &settler.needs
			if needs_tick(config, n, p, &settler.life) { needs_note(world, .Starved, i, 0); continue }
			needs_check_hungry(world, i, n)
			// Growth is applied at the tick that crosses the age; the original
			// applies it at his next idle decision (0x45a662), within a tick [A].
			if growth := needs_growth(config, n, p); growth != .None {
				if job_session_grow(session, i, growth_job(growth, p)) { needs_note(world, .Grew, i, int(growth)) }
			}
		}
	}
	for _ in 0 ..< ticks.gear {
		for &settler in session.settlers {
			if settler.dead || !settler.needs.tracked { continue }
			needs_gear_tick(config, &settler.needs)
		}
	}
	for _ in 0 ..< ticks.house {
		for &comfort, i in world.comfort {
			if i < len(stocks) && stocks[i].storage { continue }
			was_lit := comfort.fire_lit
			home_wear_tick(config, &comfort)
			if was_lit && !comfort.fire_lit { needs_note(world, .Fire_Out, i, 0) }
		}
	}
}

// needs_check_hungry notes food crossing below the hungry line, once per
// crossing.
@(private = "file")
needs_check_hungry :: proc(world: ^Needs_World, settler: int, n: ^Settler_Needs) {
	if n.food < world.config.hungry_below {
		if !n.hungry_noted { n.hungry_noted = true; needs_note(world, .Hungry, settler, n.food) }
	} else {
		n.hungry_noted = false
	}
}

// needs_charge_walk charges a settler's newly completed cell steps (R2):
// `steps_total` is his walker's count of completed steps; the difference since
// the last call is charged, each step off road [A: roads are not modelled;
// the original charges 10 on a road, probe P2].
needs_charge_walk :: proc(world: ^Needs_World, session: ^Job_Session, settler, steps_total: int) {
	if settler < 0 || settler >= len(session.settlers) || settler >= len(world.charged_steps) { return }
	entry := &session.settlers[settler]
	steps := steps_total - world.charged_steps[settler]
	world.charged_steps[settler] = steps_total
	if steps <= 0 || !world.active || entry.dead || !entry.needs.tracked { return }
	p := needs_profile(session, settler)
	for _ in 0 ..< steps { needs_walk_cost(&world.config, &entry.needs, p, false) }
	needs_check_hungry(world, settler, &entry.needs)
}

// needs_charge_work charges one finished work cycle or delivery (R3; the
// engine's task_credit_work stands for the original's task 3 state 2 [I]).
needs_charge_work :: proc(world: ^Needs_World, session: ^Job_Session, settler: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	if !world.active || entry.dead || !entry.needs.tracked { return }
	needs_work_cost(&world.config, &entry.needs, needs_profile(session, settler), entry.jobs.characteristics)
	needs_check_hungry(world, settler, &entry.needs)
}

// needs_decide_for is the needs decision for a settler at a task boundary
// (needs_decide), with his workplace.
needs_decide_for :: proc(world: ^Needs_World, session: ^Job_Session, settler: int) -> Need_Decision {
	if settler < 0 || settler >= len(session.settlers) { return {} }
	entry := &session.settlers[settler]
	if entry.dead || !entry.needs.tracked { return {errand = .Work} }
	return needs_decide(&world.config, &entry.needs, needs_profile(session, settler), entry.workplace >= 0)
}

// needs_home_pantry is the settler's home's pantry: the food row of its stock.
needs_home_pantry :: proc(session: ^Job_Session, stocks: []House_Stock, settler: int) -> (^House_Stock, bool) {
	entry := &session.settlers[settler]
	if !entry.has_home || entry.home < 0 || entry.home >= len(stocks) { return nil, false }
	return &stocks[entry.home], true
}

// needs_settler_eat is one meal: from the home pantry (one unit, +5000) when
// at_home, else one good taken at a store, producer or bush by the caller
// (+2000). It returns false when the home pantry is empty.
needs_settler_eat :: proc(world: ^Needs_World, session: ^Job_Session, stocks: []House_Stock, settler: int, at_home: bool) -> bool {
	entry := &session.settlers[settler]
	if at_home {
		pantry, ok := needs_home_pantry(session, stocks, settler)
		if !ok || stock_take(pantry, GOOD_FOOD, 1) < 1 { return false }
	}
	needs_eat(&world.config, &entry.needs, at_home)
	world.meals += 1
	needs_note(world, .Ate, settler, entry.needs.food)
	needs_check_hungry(world, settler, &entry.needs)
	return true
}

// needs_settler_home_visit is task 35 for a settler in his home: the meal
// from the pantry, the sleep, and conversation and religion from the spouse
// and the fire.
needs_settler_home_visit :: proc(world: ^Needs_World, session: ^Job_Session, stocks: []House_Stock, settler: int, spouse_home: bool) {
	entry := &session.settlers[settler]
	pantry, has_pantry := needs_home_pantry(session, stocks, settler)
	if !has_pantry { return }
	comfort := &world.comfort[entry.home]
	visit := Home_Visit{furniture = comfort.items[.Furniture] > 0, fire_lit = comfort.fire_lit, spouse_home = spouse_home}
	if needs_home_visit(&world.config, &entry.needs, visit, stock_units(pantry, GOOD_FOOD)) {
		stock_take(pantry, GOOD_FOOD, 1)
		world.meals += 1
		needs_note(world, .Ate, settler, entry.needs.food)
	}
	needs_check_hungry(world, settler, &entry.needs)
}

// needs_restock_home is a woman's delivery at home (tasks 37 and 38): food
// becomes pantry units (2 each, 4 with crockery; unclamped, 0x41a1b9), an item
// is installed (wear 40, oil lights the fire). It returns the units or items
// put in.
needs_restock_home :: proc(world: ^Needs_World, stocks: []House_Stock, home, good, count: int) -> int {
	if home < 0 || home >= len(world.comfort) || home >= len(stocks) || count <= 0 { return 0 }
	comfort := &world.comfort[home]
	if good == GOOD_FOOD {
		units := pantry_units_for(&world.config, comfort, count)
		return stock_add(&stocks[home], GOOD_FOOD, units)
	}
	if item, ok := home_item_for_good(good); ok {
		home_install(&world.config, comfort, item)
		return 1
	}
	return 0
}
