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
	// Message 5, "wants to marry": affection reached 9000, or a man who wants to
	// marry reached an idle decision (he re-sends it there).
	Wants_Marry,
	// A player with nobody left was eliminated (0x41b92d); index is the player.
	Eliminated,
	// A wedding (marry, 0x415163): index the searcher, value the spouse.
	Married,
	// A baby was born (0x415506): index the baby, value the mother. The viewer
	// gives him a draw and a combat body.
	Born,
	// A recruit left the barracks hungry (message 0x12, task 51's stay loop).
	Barracks_Hungry,
	// Eat! found no food from the picked cell (the player counter, Q4).
	No_Food_Found,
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
	// Per settler: the completed steps onto a road already charged.
	charged_road_steps: [dynamic]int,
	// Per job number: the talk and nap animations and the search reaches from
	// the creature data (needs_set_animations); empty: the config's fallbacks.
	animations: []Needs_Animation,
	// Per player: deaths by starvation (the death counter, player+0x24).
	starved: [MAX_JOB_PLAYERS]int,
	// Per player: in the game at the start (had people), and eliminated
	// (0x41b92d: state 1 -> 3, 2 -> 4).
	in_play:    [MAX_JOB_PLAYERS]bool,
	eliminated: [MAX_JOB_PLAYERS]bool,
	// House ticks run (720 original ticks each); the elimination check runs
	// from the second (tick > 720).
	house_ticks: int,
	// Totals since the start, for the smoke and the tests.
	needs_ticks: int,
	meals:       int,
	talk_events: int,
	// Food spent since the start, by cause, and the cell steps charged.
	food_spent:    [Food_Spend]int,
	steps_charged: int,
	// The same steps by what he walked for: a need errand by its kind, any
	// other walk by his role (economy_step attributes them).
	steps_by_errand: [Need_Errand]int,
	steps_by_role:   [Walker_Role]int,
}

Food_Spend :: enum u8 {
	Tick,
	Walk,
	Work,
}

destroy_needs_world :: proc(world: ^Needs_World) {
	delete(world.comfort)
	delete(world.site_value)
	delete(world.charged_steps)
	delete(world.charged_road_steps)
	delete(world.events)
	delete(world.animations)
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
	world.charged_road_steps = make([dynamic]int, len(session.settlers), allocator)
	world.events = make([dynamic]Needs_Event, allocator)
	for settler in session.settlers {
		if settler.player >= 0 && settler.player < MAX_JOB_PLAYERS { world.in_play[settler.player] = true }
	}
	needs_seed_settlers(world, session)
}

// The event value of the talk animation's gain frames (event 130, handler
// 0x45b441) [V].
ANIMATION_EVENT_TALK :: 130
NEEDS_TALK_MAX_EVENTS :: 16
// The man's social_speak, used when a creature's data lacks slot 1007: 247
// frames at Speed 6 and its event-130 frames [D].
NEEDS_FALLBACK_TALK_FRAMES :: 247
NEEDS_FALLBACK_TALK_TICKS_PER_FRAME :: 2
NEEDS_FALLBACK_TALK_EVENTS :: [?]int{2, 75, 85, 101, 126, 146, 165, 196, 217, 235}
// Every creature type declares WalkRange 150 and most JobWalkRange 100 [D].
DEFAULT_WALK_RANGE :: 150

// Needs_Animation is what a job's creature data says for the needs: the nap
// (slot 1001) and talk (slot 1007) lengths, the talk's event-130 times per
// facing (E SE SW W NW NE; a plain Animation gives all six alike), and the
// search reaches in cell steps: WalkRange for food and tools, JobWalkRange for
// a talk partner and shoes (0x453ddf; which field is which offset is [A];
// event times at the frame's start [A]).
Needs_Animation :: struct {
	nap_seconds:      f64,
	talk_seconds:     f64,
	talk_events:      [6][NEEDS_TALK_MAX_EVENTS]f64,
	talk_event_count: [6]int,
	walk_range_steps: int,
	job_range_steps:  int,
}

// needs_fallback_animation is the config's nap and talk with the man's talk
// events, for a job without creature data.
needs_fallback_animation :: proc(config: ^Needs_Config) -> Needs_Animation {
	a := Needs_Animation{nap_seconds = config.nap_seconds, talk_seconds = config.talk_seconds}
	frames := NEEDS_FALLBACK_TALK_EVENTS
	for d in 0 ..< 6 {
		for f, i in frames { a.talk_events[d][i] = original_ticks_to_seconds(f64(f * NEEDS_FALLBACK_TALK_TICKS_PER_FRAME)) }
		a.talk_event_count[d] = len(frames)
	}
	a.walk_range_steps = max(int(f32(DEFAULT_WALK_RANGE) * JOB_WALK_RANGE_STEPS), 1)
	a.job_range_steps = max(int(f32(DEFAULT_JOB_WALK_RANGE) * JOB_WALK_RANGE_STEPS), 1)
	return a
}

// animation_ticks_per_frame: one frame every 12 / Speed ticks (0x413d74).
animation_ticks_per_frame :: proc(animation: ^Animation) -> int {
	return max(1, 12 / max(animation.speed, 1))
}

// build_needs_animations reads every job's nap and talk animations and its
// reaches from the creature and animation data; a slot the creature lacks
// keeps the config's fallback. Event frame f is entered f x (12 / Speed) ticks
// into the animation [I: frames counted from 0].
build_needs_animations :: proc(creatures: ^Creature_Set, animations: ^Animation_Set, config: ^Needs_Config, allocator := context.allocator) -> []Needs_Animation {
	result := make([]Needs_Animation, MAX_JOB_NUMBER + 1, allocator)
	for &a in result { a = needs_fallback_animation(config) }
	find :: proc(animations: ^Animation_Set, name: string) -> ^Animation {
		for &animation in animations.animations {
			if entry_name_equal(animation.name, name) { return &animation }
		}
		return nil
	}
	for &creature in creatures.types {
		if !creature.has_master_job || creature.master_job < 0 || creature.master_job > MAX_JOB_NUMBER { continue }
		a := &result[creature.master_job]
		walk := creature.walk_range > 0 ? creature.walk_range : DEFAULT_WALK_RANGE
		job := creature.job_walk_range > 0 ? creature.job_walk_range : DEFAULT_JOB_WALK_RANGE
		a.walk_range_steps = max(int(f32(walk) * JOB_WALK_RANGE_STEPS), 1)
		a.job_range_steps = max(int(f32(job) * JOB_WALK_RANGE_STEPS), 1)
		if entry, ok := creature_slot(creatures, &creature, SLOT_NAP, false); ok {
			if animation := find(animations, entry.names[0]); animation != nil {
				a.nap_seconds = original_ticks_to_seconds(f64(animation.frames * animation_ticks_per_frame(animation)))
			}
		}
		if entry, ok := creature_slot(creatures, &creature, SLOT_SPEAK, false); ok {
			for d in 0 ..< 6 {
				animation := find(animations, entry.names[entry.count == 6 ? d : 0])
				if animation == nil { continue }
				tpf := animation_ticks_per_frame(animation)
				a.talk_seconds = original_ticks_to_seconds(f64(animation.frames * tpf))
				a.talk_event_count[d] = 0
				for event in animation.events {
					if event.value != ANIMATION_EVENT_TALK || event.frame < 0 || event.frame >= animation.frames { continue }
					if a.talk_event_count[d] >= NEEDS_TALK_MAX_EVENTS { break }
					a.talk_events[d][a.talk_event_count[d]] = original_ticks_to_seconds(f64(event.frame * tpf))
					a.talk_event_count[d] += 1
				}
			}
		}
	}
	return result
}

// needs_set_animations hands the world its per-job animations (it owns them).
needs_set_animations :: proc(world: ^Needs_World, animations: []Needs_Animation) {
	delete(world.animations)
	world.animations = animations
}

// needs_animation is a settler's job's Needs_Animation, or the fallback.
needs_animation :: proc(world: ^Needs_World, session: ^Job_Session, settler: int) -> Needs_Animation {
	if settler >= 0 && settler < len(session.settlers) {
		job := session.settlers[settler].jobs.job
		if job >= 0 && job < len(world.animations) { return world.animations[job] }
	}
	return needs_fallback_animation(&world.config)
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
		if index < len(session.type_equipment) { p.equipment = session.type_equipment[index] }
	}
	p.merchant = job == JOB_MERCHANT
	p.scout = job == JOB_SCOUT || job == JOB_SCOUT_OTHER
	return p
}

needs_note :: proc(world: ^Needs_World, kind: Needs_Event_Kind, index, value: int) {
	append(&world.events, Needs_Event{kind = kind, index = index, value = value, seconds = world.seconds})
}

// needs_step advances the three gates by `seconds` and runs every elapsed
// tick: the needs tick on each living tracked settler (with growth, the
// courtship decay of the unmarried, and starvation, which kills him through
// job_session_kill and counts a death for his player), the gear wear, the
// house wear of every house that is not a store (0x4198fe skips storage
// buildings), and from the second house tick the elimination check
// (needs_check_elimination).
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
			food_before := n.food
			died := needs_tick(config, n, p, &settler.life)
			world.food_spent[.Tick] += food_before - n.food
			if died {
				// The death counter counts starvation only (0x45c136).
				if settler.player >= 0 && settler.player < MAX_JOB_PLAYERS { world.starved[settler.player] += 1 }
				needs_note(world, .Starved, i, 0)
				job_session_kill(session, i)
				continue
			}
			if profile_human(p) && !settler.has_partner { needs_affection_tick(config, n) }
			needs_check_hungry(world, i, n)
			// Growth is applied at the tick that crosses the age; the original
			// applies it at his next idle decision (0x45a662), within a tick [A].
			if growth := needs_growth(config, n, p); growth != .None {
				if job_session_grow(session, i, growth_job(growth, p)) {
					// A grown child leaves the home and the mother link (0x45a712:
					// 0x416777, 0x45a779 / 0x45a787).
					if growth == .To_Adult { family_grown_up(session, i) }
					needs_note(world, .Grew, i, int(growth))
				}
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
		world.house_ticks += 1
		if world.house_ticks >= 2 { needs_check_elimination(world, session) }
	}
}

// needs_check_elimination is 0x41b92d, every 720 ticks once the tick count
// passes 720 (the house clock's period): a player in the game whose
// population (every living creature he owns; the session holds his humans) is
// 0 is eliminated, once. Houses and goods stay. The engine notes the event for
// every such player; the original's message 0x1b also needs "contact" [U], and
// its loss screen for the local player does not exist in the engine.
needs_check_elimination :: proc(world: ^Needs_World, session: ^Job_Session) {
	population: [MAX_JOB_PLAYERS]int
	for settler in session.settlers {
		if !settler.dead && settler.player >= 0 && settler.player < MAX_JOB_PLAYERS { population[settler.player] += 1 }
	}
	for player in 0 ..< MAX_JOB_PLAYERS {
		if !world.in_play[player] || world.eliminated[player] || population[player] > 0 { continue }
		world.eliminated[player] = true
		needs_note(world, .Eliminated, player, 0)
	}
}

// needs_check_hungry clears the hungry notice once food is back at or above
// the line, so the next drop below it is noticed again.
@(private = "file")
needs_check_hungry :: proc(world: ^Needs_World, settler: int, n: ^Settler_Needs) {
	if n.food >= world.config.hungry_below { n.hungry_noted = false }
	if n.food >= world.config.eat_below { n.guard_noted = false }
}

// needs_note_hungry is message 0 from a decision: an adult in the idle
// decision (0x45aa2a), anyone but a baby after a failed meal (0x45a568), a
// controlled type after his beer. The engine notes it once per drop below the
// line (the original repeats it at each decision; whether the game shows the
// repeats is [U]).
needs_note_hungry :: proc(world: ^Needs_World, settler: int, n: ^Settler_Needs) {
	if n.hungry_noted { return }
	n.hungry_noted = true
	needs_note(world, .Hungry, settler, n.food)
}

// needs_charge_walk charges a settler's newly completed cell steps (R2):
// `steps_total` is his walker's count of completed steps and `road_total` how
// many of them ended on a road; the differences since the last call are
// charged, 10 a step onto a road and 20 off it (0x41d3bf).
needs_charge_walk :: proc(world: ^Needs_World, session: ^Job_Session, settler, steps_total: int, road_total := 0) {
	if settler < 0 || settler >= len(session.settlers) || settler >= len(world.charged_steps) { return }
	entry := &session.settlers[settler]
	steps := steps_total - world.charged_steps[settler]
	world.charged_steps[settler] = steps_total
	road := 0
	if settler < len(world.charged_road_steps) {
		road = road_total - world.charged_road_steps[settler]
		world.charged_road_steps[settler] = road_total
	}
	if steps <= 0 || !world.active || entry.dead || !entry.needs.tracked { return }
	road = clamp(road, 0, steps)
	p := needs_profile(session, settler)
	food_before := entry.needs.food
	for _ in 0 ..< steps - road { needs_walk_cost(&world.config, &entry.needs, p, false) }
	for _ in 0 ..< road { needs_walk_cost(&world.config, &entry.needs, p, true) }
	world.food_spent[.Walk] += food_before - entry.needs.food
	world.steps_charged += steps
	needs_check_hungry(world, settler, &entry.needs)
}

// needs_charge_work charges one finished work cycle or delivery (R3; the
// engine's task_credit_work stands for the original's task 3 state 2 [I]).
needs_charge_work :: proc(world: ^Needs_World, session: ^Job_Session, settler: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	if !world.active || entry.dead || !entry.needs.tracked { return }
	food_before := entry.needs.food
	needs_work_cost(&world.config, &entry.needs, needs_profile(session, settler), entry.jobs.characteristics)
	world.food_spent[.Work] += food_before - entry.needs.food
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
// from the pantry, the sleep, conversation when married and religion from the
// fire.
needs_settler_home_visit :: proc(world: ^Needs_World, session: ^Job_Session, stocks: []House_Stock, settler: int) {
	entry := &session.settlers[settler]
	pantry, has_pantry := needs_home_pantry(session, stocks, settler)
	if !has_pantry || entry.home >= len(world.comfort) { return }
	comfort := &world.comfort[entry.home]
	visit := Home_Visit{furniture = comfort.items[.Furniture] > 0, fire_lit = comfort.fire_lit, married = entry.has_partner}
	if needs_home_visit(&world.config, &entry.needs, visit, stock_units(pantry, GOOD_FOOD)) {
		stock_take(pantry, GOOD_FOOD, 1)
		world.meals += 1
		needs_note(world, .Ate, settler, entry.needs.food)
	}
	needs_check_hungry(world, settler, &entry.needs)
}

// needs_settler_talk_event is one event 130 of a talk (0x45b441): +20 to the
// talker, +20 to the partner unless a child or baby (0x45b6b3), and, when
// they are of the other sex and the partner is unmarried, the talker's
// courtship (needs_court), which may make him want to marry (message 5).
needs_settler_talk_event :: proc(world: ^Needs_World, session: ^Job_Session, talker, partner: int) {
	if talker < 0 || talker >= len(session.settlers) || partner < 0 || partner >= len(session.settlers) { return }
	config := &world.config
	a, b := &session.settlers[talker], &session.settlers[partner]
	world.talk_events += 1
	needs_talk(config, &a.needs)
	pa, pb := needs_profile(session, talker), needs_profile(session, partner)
	if !b.dead && b.needs.tracked && needs_talk_partner_gains(pb) { needs_talk(config, &b.needs) }
	opposite := profile_male(pa) && profile_female(pb) || profile_female(pa) && profile_male(pb)
	if opposite && !b.has_partner && needs_court(config, &a.needs, a.has_partner, partner) {
		needs_note(world, .Wants_Marry, talker, partner)
	}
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
