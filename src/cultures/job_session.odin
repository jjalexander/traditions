package cultures

// A job session is one mission's job state: a settler for every person the
// script places, a workplace entry for every placed house, and each player's
// tribe-wide state. It is seeded from the script's StartUp section:
//
// - `SetCreature <player> <job> <x> <y>` places a person in the job it names
//   [D]. A person placed as a master holds that certificate, and his tribe
//   counts the job as mastered, so it opens what the first master would.
// - `Tribe <player> <tribe id>` (also written `TRIBE`) picks the player's tribe
//   description. Scripts never assign one to player 0; an unassigned player uses
//   tribe 0, the Vikings [A].
// - `ForbidJob <player> <job>`, `ForbidHouse <player> "<house>"` and
//   `AllowHouse <player> "<house>"` adjust what the player's tribe may use [D].
// - `SetCreatureWork <cx> <cy> <hx> <hy>` sends the person standing on one cell
//   to work in the house placed on another [D]. Scripts place people where
//   their job does not work (pupils at school, a woman at a fisher's tent), so
//   scripted assignments are kept as written: a fitting one works, the rest stay
//   as visitors, who take no worker's place and earn nothing. When two people
//   share the cell, the one whose job fits the house is meant [D: true of every
//   installed case]; otherwise the cell is ambiguous and left unassigned.
//
// The human plays player 0 [A: every ForbidJob and ForbidHouse in the
// installed scripts names player 0]. Every order names the player who gives
// it (LOCAL_PLAYER, the human, by default): a player orders only his own
// settlers to his own houses. Human and computer players give their orders
// through player_command_apply (player_commands.odin).
//
// The session owns its job book, which borrows strings from the creature and
// house sets, and its tribe state borrows house names from the mission CIF:
// destroy the session before those.

MAX_JOB_PLAYERS :: 8
LOCAL_PLAYER :: 0

Job_Settler :: struct {
	source:    int,
	player:    int,
	x, y:      int,
	jobs:      Settler_Jobs,
	workplace: int,
	// The place he takes there: a worker or carrier works, a student studies, a
	// visitor (a scripted assignment his job does not fit) only stays.
	slot:      Workplace_Slot,
	// Which of the house's places he holds: the first free one when he arrived
	// (0x41873e), so the house's signs keep the order people came in.
	place:     int,
	// SetCreatureName <x> <y> <id> names the person by a row of the mission's
	// text file.
	name_text: int,
	has_name:  bool,
	// The name drawn when the person was created (human_names.odin); it stays
	// until SetCreatureName replaces it, and through growing up. Zero length: none.
	name_buffer: [HUMAN_NAME_MAX]u8,
	name_length: int,
	// Life 0..SETTLER_FULL_LIFE (CreatureData+0x12a, starts full at 0x45a0f3):
	// the one life value combat (blows, regeneration) and the needs read and
	// write. Combat sets it to the unit's max_life when it starts (config/
	// combat.yaml) and treats 0 as death, whatever caused it.
	life:      int,
	// Killed (combat.odin): he keeps his index, holds no place and takes no
	// orders.
	dead:      bool,
	// Food, sleep, conversation, religion, age, gear (needs.odin); seeded by
	// begin_economy (needs_seed_settlers). A zero value is untracked.
	needs:       Settler_Needs,
	// SetCreatureHome: the dwelling (a workplace index) he lives in.
	home:        int,
	has_home:    bool,
	// SetCreaturePartner: his spouse (a settler index).
	partner:     int,
	has_partner: bool,
	// The mother/child link (human record H+0xe, family.odin): a mother's
	// baby or child, and the baby's or child's mother. One child per mother
	// until it grows up or dies.
	child:       int,
	has_child:   bool,
	mother:      int,
	has_mother:  bool,
	// The birth order (H+0x22): 4 a boy, 5 a girl, 0 none (the player's "Give
	// birth to a boy/girl"); housekeeping (task 36) carries it out.
	birth_order: int,
	// The husband's pending order 46 (Have_Sex_At_Home, 0x45a383(0x2e)), given
	// by his wife's task 36; he starts it at his next task boundary.
	birth_call:  bool,
}

SETTLER_FULL_LIFE :: 200

// A workplace counts its workers and students against NumberOfWorkers and its
// carrier against the workshop's single carrier place; visitors count for
// neither.
Job_Workplace :: struct {
	source:   int,
	player:   int,
	house:    int,
	name:     string,
	x, y:     int,
	workers:  int,
	carriers: int,
	// The original's house holds twelve places (house+0x1c); taken marks the
	// ones in use by workers, carriers and students.
	taken:    [JOB_WORKPLACE_PLACES]bool,
	// The house fell (job_session_lose_house): it takes nobody, and every list
	// of houses skips it; the entry keeps its index.
	destroyed: bool,
	// A building site (house flag 4, economy_construction.odin): only builders
	// take a place in it (slot .Builder); it is no workplace, dwelling, store
	// or school until it is finished.
	building:  bool,
}

JOB_WORKPLACE_PLACES :: 12

Job_Setup_Report :: struct {
	settlers:          int,
	masters:           int,
	scripted_work:     int,
	scripted_fitting:  int,
	unmatched_cells:   int,
	ambiguous_cells:   int,
	forbidden_jobs:    int,
	forbidden_houses:  int,
	allowed_houses:    int,
	tribe_commands:    int,
	ignored_commands:  int,
	// SetCreatureHome / SetCreaturePartner lines resolved, and those whose cells
	// named nobody (or no house), or more than one person.
	homes:             int,
	partners:          int,
	family_unmatched:  int,
	family_ambiguous:  int,
}

Job_Event :: struct {
	settler: int,
	kind:    Education_Event,
	job:     int,
	serial:  int,
}

Job_Session :: struct {
	book:       Job_Book,
	settlers:   [dynamic]Job_Settler,
	workplaces: [dynamic]Job_Workplace,
	tribes:     [MAX_JOB_PLAYERS]Tribe_Jobs,
	report:     Job_Setup_Report,
	// events holds every education event of the latest update; last_event is the
	// last of them, numbered across updates.
	events:     [dynamic]Job_Event,
	last_event: Job_Event,
	// Per job book type (the Creature_Set order): its WalkOn mask and its
	// Equipment mask (needs.odin).
	type_walk_on:   [dynamic]int,
	type_equipment: [dynamic]int,
	// Per player: weddings (the marriage counter, player+0x1c, 0x41542a) and
	// births (player+0x20, 0x415506) since the start (family.odin).
	marriages: [MAX_JOB_PLAYERS]int,
	births:    [MAX_JOB_PLAYERS]int,
	// The source index the next newborn takes: the mission's creature count at
	// the start, then one more per birth (the viewer gives each newborn the
	// mission creature of that index, so a source always names a creature).
	next_source: int,
	// The name lists new humans draw from (borrowed; nil: every name is the
	// "#<NO NAME>" placeholder).
	names: ^Human_Names,
}

Assign_Result :: enum {
	Assigned,
	Not_Yours,
	Wrong_Trade,
	Full,
	Not_A_School,
	Cannot_Study,
}

destroy_job_session :: proc(session: ^Job_Session) {
	if session == nil { return }
	delete(session.settlers)
	delete(session.workplaces)
	delete(session.events)
	delete(session.type_walk_on)
	delete(session.type_equipment)
	for &tribe in session.tribes { destroy_tribe_jobs(&tribe) }
	destroy_job_book(&session.book)
	session^ = Job_Session{}
}

// begin_job_session builds the book and seeds the session from the mission.
begin_job_session :: proc(session: ^Job_Session, mission: ^Mission_Definition, creatures: ^Creature_Set, houses: ^House_Set, levels_data, tribes_data: []u8, allocator := context.allocator, names: ^Human_Names = nil) -> Definition_Error {
	session^ = Job_Session{}
	session.names = names
	book, book_error := build_job_book(creatures, houses, levels_data, tribes_data, allocator)
	if book_error != .None { return book_error }
	session.book = book
	session.settlers = make([dynamic]Job_Settler, allocator)
	session.workplaces = make([dynamic]Job_Workplace, allocator)
	session.type_walk_on = make([dynamic]int, allocator)
	session.type_equipment = make([dynamic]int, allocator)
	for &creature in creatures.types {
		append(&session.type_walk_on, creature.walk_on)
		append(&session.type_equipment, creature.equipment)
	}
	for &tribe in session.tribes {
		tribe.forbidden_houses = make([dynamic]string, allocator)
		tribe.allowed_houses = make([dynamic]string, allocator)
	}
	read_job_commands(session, mission)
	for creature, source in mission.creatures {
		if creature.player < 0 || creature.player >= MAX_JOB_PLAYERS { continue }
		job_type, known := job_type_for(&session.book, creature.creature_type)
		if !known || job_type.flags & MASTER_TYPE_HUMAN == 0 { continue }
		settler := Job_Settler{source = source, player = creature.player, x = creature.x, y = creature.y, workplace = -1, place = JOB_WORKPLACE_PLACES, life = SETTLER_FULL_LIFE}
		settler.jobs.job = creature.creature_type
		// Every new human record rolls six random characteristic points, a
		// scripted settler as well as a newborn (0x416450, needs.odin).
		roll := u32(source + 1) * 2246822519 + 0x27d4eb2f
		settler.jobs.characteristics = needs_roll_characteristics(&roll)
		job_session_name_new_human(session, &settler, &roll)
		if job_is_master(&session.book, creature.creature_type) {
			grant_certificate(&session.tribes[creature.player], &settler.jobs, creature.creature_type)
			session.report.masters += 1
		}
		append(&session.settlers, settler)
	}
	session.report.settlers = len(session.settlers)
	session.next_source = len(mission.creatures)
	for house, source in mission.houses {
		if house.player < 0 || house.player >= MAX_JOB_PLAYERS { continue }
		index, found := find_house(houses, house.house_type)
		if !found { continue }
		index = placed_house_type(houses, index)
		append(&session.workplaces, Job_Workplace{source = source, player = house.player, house = index, name = house_logic_name(houses, index), x = house.x, y = house.y})
	}
	read_scripted_work(session, mission)
	read_family_commands(session, mission)
	return .None
}

// job_session_name_new_human draws the name of a person just created, right
// after his characteristic points (0x416851): from his owner's tribe and his
// sex, with one draw from `seed` when a list exists.
job_session_name_new_human :: proc(session: ^Job_Session, settler: ^Job_Settler, seed: ^u32) {
	flags := 0
	if job_type, known := job_type_for(&session.book, settler.jobs.job); known { flags = int(job_type.flags) }
	tribe := 0
	if settler.player >= 0 && settler.player < MAX_JOB_PLAYERS { tribe = session.tribes[settler.player].tribe }
	name := human_name_roll(session.names, settler.player, tribe, flags, seed)
	settler.name_length = copy(settler.name_buffer[:], human_name_text(name))
}

// job_session_generated_name is the name drawn at creation ("" for a record
// built without one).
job_session_generated_name :: proc(settler: ^Job_Settler) -> string {
	return string(settler.name_buffer[:settler.name_length])
}

// read_family_commands reads `SetCreatureHome <x> <y> <hx> <hy>` (the person
// on one cell lives in the house placed on another) and `SetCreaturePartner
// <x> <y> <px> <py>` (the two people are married) [D: 26 and 14 uses in the
// installed missions]. A cell must name exactly one person.
@(private = "file")
read_family_commands :: proc(session: ^Job_Session, mission: ^Mission_Definition) {
	startup_commands(mission, proc(session: ^Job_Session, tokens: []string) {
		is_home := entry_name_equal(tokens[0], "SetCreatureHome")
		is_partner := entry_name_equal(tokens[0], "SetCreaturePartner")
		if !is_home && !is_partner { return }
		cells: [4]int
		valid := len(tokens) == 5
		for i in 0 ..< 4 {
			if !valid { break }
			cells[i], valid = mission_int(tokens[i + 1])
		}
		if !valid { session.report.ignored_commands += 1; return }
		person, people := settler_on_cell(session, cells[0], cells[1])
		if people > 1 { session.report.family_ambiguous += 1; return }
		if people == 0 { session.report.family_unmatched += 1; return }
		if is_home {
			home := -1
			for workplace, i in session.workplaces {
				if workplace.x == cells[2] && workplace.y == cells[3] { home = i; break }
			}
			if home < 0 { session.report.family_unmatched += 1; return }
			session.settlers[person].home = home
			session.settlers[person].has_home = true
			session.report.homes += 1
			return
		}
		other, others := settler_on_cell(session, cells[2], cells[3])
		if others > 1 { session.report.family_ambiguous += 1; return }
		if others == 0 || other == person { session.report.family_unmatched += 1; return }
		session.settlers[person].partner, session.settlers[person].has_partner = other, true
		session.settlers[other].partner, session.settlers[other].has_partner = person, true
		session.report.partners += 1
	}, session)
}

@(private = "file")
settler_on_cell :: proc(session: ^Job_Session, x, y: int) -> (index, count: int) {
	index = -1
	for settler, i in session.settlers {
		if settler.x == x && settler.y == y { index = i; count += 1 }
	}
	return
}

// job_session_grow moves a baby or child to the job it grows into (0x45a662,
// 0x45a702): a new trade for any player, keeping no workplace.
job_session_grow :: proc(session: ^Job_Session, settler, job: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) { return false }
	if _, known := job_type_for(&session.book, job); !known { return false }
	entry := &session.settlers[settler]
	release_workplace(session, entry)
	entry.jobs.job = job
	return true
}

@(private = "file")
startup_commands :: proc(mission: ^Mission_Definition, visit: proc(session: ^Job_Session, tokens: []string), session: ^Job_Session) {
	in_startup := false
	for line in mission.cif.lines {
		if line.kind == 1 {
			in_startup = entry_name_equal(line.text, "StartUp")
			continue
		}
		if !in_startup || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count == 0 { continue }
		visit(session, tokens[:count])
	}
}

@(private = "file")
read_job_commands :: proc(session: ^Job_Session, mission: ^Mission_Definition) {
	startup_commands(mission, proc(session: ^Job_Session, tokens: []string) {
		command := tokens[0]
		is_tribe := entry_name_equal(command, "Tribe")
		is_forbid_job := entry_name_equal(command, "ForbidJob")
		is_forbid_house := entry_name_equal(command, "ForbidHouse")
		is_allow_house := entry_name_equal(command, "AllowHouse")
		if !is_tribe && !is_forbid_job && !is_forbid_house && !is_allow_house { return }
		player, player_ok := mission_int(len(tokens) > 1 ? tokens[1] : "")
		if len(tokens) != 3 || !player_ok || player < 0 || player >= MAX_JOB_PLAYERS || tokens[2] == "" {
			session.report.ignored_commands += 1
			return
		}
		tribe := &session.tribes[player]
		switch {
		case is_tribe:
			id, id_ok := mission_int(tokens[2])
			if _, known := find_tribe(&session.book, id); !id_ok || !known {
				session.report.ignored_commands += 1
				return
			}
			tribe.tribe = id
			session.report.tribe_commands += 1
		case is_forbid_job:
			job, job_ok := mission_int(tokens[2])
			if !job_ok || !job_set_insert(&tribe.forbidden_jobs, job) {
				session.report.ignored_commands += 1
				return
			}
			session.report.forbidden_jobs += 1
		case is_forbid_house:
			append(&tribe.forbidden_houses, tokens[2])
			session.report.forbidden_houses += 1
		case is_allow_house:
			append(&tribe.allowed_houses, tokens[2])
			session.report.allowed_houses += 1
		}
	}, session)
}

@(private = "file")
read_scripted_work :: proc(session: ^Job_Session, mission: ^Mission_Definition) {
	startup_commands(mission, proc(session: ^Job_Session, tokens: []string) {
		if entry_name_equal(tokens[0], "SetCreatureName") {
			if len(tokens) != 4 { return }
			x, x_ok := mission_int(tokens[1])
			y, y_ok := mission_int(tokens[2])
			id, id_ok := mission_int(tokens[3])
			if !x_ok || !y_ok || !id_ok || id < 0 { return }
			named, people := -1, 0
			for settler, i in session.settlers {
				if settler.x == x && settler.y == y { named = i; people += 1 }
			}
			if people == 1 {
				session.settlers[named].name_text = id
				session.settlers[named].has_name = true
			}
			return
		}
		if !entry_name_equal(tokens[0], "SetCreatureWork") { return }
		session.report.scripted_work += 1
		cells: [4]int
		valid := len(tokens) == 5
		for i in 0 ..< 4 {
			if !valid { break }
			cells[i], valid = mission_int(tokens[i + 1])
		}
		if !valid {
			session.report.ignored_commands += 1
			return
		}
		workplace_index := -1
		for workplace, i in session.workplaces {
			if workplace.x == cells[2] && workplace.y == cells[3] { workplace_index = i; break }
		}
		// Two people sometimes share the cell. In every installed case exactly one
		// of them works in the named house, so the one whose job fits is meant.
		settler_index, settlers_here, fitting_here, fitting_index := -1, 0, 0, -1
		for &settler, i in session.settlers {
			if settler.x != cells[0] || settler.y != cells[1] { continue }
			settler_index = i
			settlers_here += 1
			if workplace_index >= 0 && settler_fits_workplace(&session.book, &settler.jobs, &session.book.houses[session.workplaces[workplace_index].house]) {
				fitting_here += 1
				fitting_index = i
			}
		}
		if settlers_here > 1 {
			if fitting_here != 1 { session.report.ambiguous_cells += 1; return }
			settler_index = fitting_index
		}
		if settler_index < 0 || workplace_index < 0 { session.report.unmatched_cells += 1; return }
		settler := &session.settlers[settler_index]
		release_workplace(session, settler)
		place := &session.workplaces[workplace_index]
		slot := workplace_slot(&session.book, &settler.jobs, &session.book.houses[place.house])
		if slot == .None { slot = .Visitor } else { session.report.scripted_fitting += 1 }
		occupy_workplace(session, settler, workplace_index, slot)
	}, session)
}

// job_session_occupy_builder makes a building site a builder's workplace in
// its first free place (role 0x10; economy_construction.odin checks the
// site's room first).
job_session_occupy_builder :: proc(session: ^Job_Session, settler, workplace: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) || workplace < 0 || workplace >= len(session.workplaces) { return false }
	entry := &session.settlers[settler]
	free := false
	for taken in session.workplaces[workplace].taken { if !taken { free = true; break } }
	if !free { return false }
	release_workplace(session, entry)
	occupy_workplace(session, entry, workplace, .Builder)
	return true
}

@(private = "file")
occupy_workplace :: proc(session: ^Job_Session, settler: ^Job_Settler, workplace: int, slot: Workplace_Slot) {
	place := &session.workplaces[workplace]
	settler.workplace = workplace
	settler.slot = slot
	settler.place = JOB_WORKPLACE_PLACES
	#partial switch slot {
	case .Worker, .Student: place.workers += 1
	case .Carrier: place.carriers += 1
	}
	if slot == .Visitor { return }
	for &taken, i in place.taken {
		if !taken { taken, settler.place = true, i; break }
	}
}

@(private = "file")
release_workplace :: proc(session: ^Job_Session, settler: ^Job_Settler) {
	if settler.workplace >= 0 && settler.workplace < len(session.workplaces) {
		place := &session.workplaces[settler.workplace]
		#partial switch settler.slot {
		case .Worker, .Student: place.workers -= 1
		case .Carrier: place.carriers -= 1
		}
		if settler.place >= 0 && settler.place < JOB_WORKPLACE_PLACES { place.taken[settler.place] = false }
	}
	settler.place = JOB_WORKPLACE_PLACES
	settler.workplace = -1
	settler.slot = .None
	settler.jobs.studying = false
}

// workplace_has_room: the house has a free place of the kind the settler takes.
@(private = "file")
workplace_has_room :: proc(session: ^Job_Session, place: ^Job_Workplace, slot: Workplace_Slot) -> bool {
	house := &session.book.houses[place.house]
	#partial switch slot {
	case .Worker, .Student: return place.workers < house_workers(house)
	case .Carrier: return place.carriers < CARRIERS_PER_WORKSHOP
	}
	return false
}

// job_session_update advances every student by `seconds`. A student leaves
// school when his course ends, which frees his seat [A]. Workers and carriers
// learn from the work they finish instead (job_session_work_done). Each update
// starts the step's event list afresh.
job_session_update :: proc(session: ^Job_Session, seconds: f32) {
	clear(&session.events)
	if seconds <= 0 { return }
	for &settler, i in session.settlers {
		if !settler.jobs.studying { continue }
		event := settler_study(&session.book, &session.tribes[settler.player], &settler.jobs, seconds)
		if !settler.jobs.studying { release_workplace(session, &settler) }
		job_session_note_event(session, i, event)
	}
}

@(private = "file")
job_session_note_event :: proc(session: ^Job_Session, settler: int, event: Education_Event) {
	if event == .None { return }
	session.last_event = Job_Event{settler = settler, kind = event, job = session.settlers[settler].jobs.job, serial = session.last_event.serial + 1}
	append(&session.events, session.last_event)
}

// job_session_work_done credits a worker or carrier with one finished piece of
// work (production.odin: a workshop cycle, a good a gatherer brings home) and
// records what he learnt in this step's events.
job_session_work_done :: proc(session: ^Job_Session, settler: int) -> Education_Event {
	if settler < 0 || settler >= len(session.settlers) { return .None }
	entry := &session.settlers[settler]
	if entry.slot != .Worker && entry.slot != .Carrier { return .None }
	event := settler_work_done(&session.book, &session.tribes[entry.player], &entry.jobs)
	job_session_note_event(session, settler, event)
	return event
}

// job_session_merchant_visit credits a merchant's successful visit (0x45b6f8
// from task 5): he holds no place in a house, so job_session_work_done's place
// test does not apply.
job_session_merchant_visit :: proc(session: ^Job_Session, settler: int) -> Education_Event {
	if settler < 0 || settler >= len(session.settlers) || session.settlers[settler].jobs.job != JOB_MERCHANT { return .None }
	entry := &session.settlers[settler]
	event := settler_work_done(&session.book, &session.tribes[entry.player], &entry.jobs)
	job_session_note_event(session, settler, event)
	return event
}

job_session_settler_for_source :: proc(session: ^Job_Session, source: int) -> (int, bool) {
	for settler, i in session.settlers {
		if settler.source == source { return i, true }
	}
	return 0, false
}

job_session_tribe :: proc(session: ^Job_Session, settler: int) -> ^Tribe_Jobs {
	return &session.tribes[session.settlers[settler].player]
}

job_session_trade_options :: proc(session: ^Job_Session, settler: int, options: ^[dynamic]Trade_Option, player := LOCAL_PLAYER) {
	clear(options)
	if settler < 0 || settler >= len(session.settlers) || session.settlers[settler].player != player { return }
	trade_options(&session.book, job_session_tribe(session, settler), &session.settlers[settler].jobs, options)
}

// job_session_change_trade gives one of the player's settlers a new trade and
// takes away his workplace, which no longer fits [M 14.4.7.6].
job_session_change_trade :: proc(session: ^Job_Session, settler: int, job: int, player := LOCAL_PLAYER) -> bool {
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.player != player { return false }
	if job == entry.jobs.job { return true }
	if !change_trade(&session.book, job_session_tribe(session, settler), &entry.jobs, job) { return false }
	release_workplace(session, entry)
	return true
}

// job_session_kill removes a dead settler from the session, whatever killed
// him (wounds or starvation; 0x411203): his workplace place (and a school
// seat) and his home are freed at once; his spouse becomes single and keeps
// the home; everyone forgets him as an acquaintance and as the one they want
// to marry; his gear is lost; the child/mother link is cleared on both sides.
// He is marked dead rather than removed, so every index stays.
job_session_kill :: proc(session: ^Job_Session, settler: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	release_workplace(session, entry)
	entry.dead = true
	entry.home, entry.has_home = -1, false
	if entry.has_partner && entry.partner >= 0 && entry.partner < len(session.settlers) {
		spouse := &session.settlers[entry.partner]
		if spouse.has_partner && spouse.partner == settler { spouse.partner, spouse.has_partner = -1, false }
	}
	entry.partner, entry.has_partner = -1, false
	// The child/mother link is cleared on the other side (0x411203 step 7);
	// orphans keep their home.
	family_unlink_child(session, settler)
	entry.birth_order, entry.birth_call = 0, false
	entry.needs.gear = {}
	entry.needs.gear_slots = {}
	for &other in session.settlers { needs_forget(&other.needs, settler) }
}

// job_session_lose_house: the workplace's house fell (0x4184f4). Every place in
// it (workers, carriers, students, visitors: 0x412328 with mask 0xff) and every
// home in it is given up, and it takes nobody again; its index stays.
job_session_lose_house :: proc(session: ^Job_Session, workplace: int) {
	if workplace < 0 || workplace >= len(session.workplaces) { return }
	session.workplaces[workplace].destroyed = true
	for &entry in session.settlers {
		if entry.workplace == workplace { release_workplace(session, &entry) }
		if entry.has_home && entry.home == workplace { entry.home, entry.has_home = -1, false }
	}
}

job_session_release :: proc(session: ^Job_Session, settler: int, player := LOCAL_PLAYER) -> bool {
	if settler < 0 || settler >= len(session.settlers) || session.settlers[settler].player != player { return false }
	release_workplace(session, &session.settlers[settler])
	return true
}

// job_session_assign sends one of the player's settlers to one of his houses
// that employs his job, or takes him as its carrier, and has room [M 11.10.2,
// 11.11.2].
job_session_assign :: proc(session: ^Job_Session, settler: int, workplace: int, player := LOCAL_PLAYER) -> Assign_Result {
	if settler < 0 || settler >= len(session.settlers) || workplace < 0 || workplace >= len(session.workplaces) { return .Not_Yours }
	entry := &session.settlers[settler]
	place := &session.workplaces[workplace]
	if entry.player != player || place.player != entry.player || place.destroyed { return .Not_Yours }
	// A building site takes builders only (job_session_occupy_builder).
	if place.building { return .Wrong_Trade }
	slot := workplace_slot(&session.book, &entry.jobs, &session.book.houses[place.house])
	if slot == .None { return .Wrong_Trade }
	if entry.workplace == workplace && entry.slot == slot { return .Assigned }
	if !workplace_has_room(session, place, slot) { return .Full }
	release_workplace(session, entry)
	occupy_workplace(session, entry, workplace, slot)
	return .Assigned
}

// job_session_enroll sends one of the player's settlers to one of his schools
// to learn a trade the tribe has mastered [M 11.10.3.2, 11.11.4].
job_session_enroll :: proc(session: ^Job_Session, settler: int, workplace: int, trainee: int, player := LOCAL_PLAYER) -> Assign_Result {
	if settler < 0 || settler >= len(session.settlers) || workplace < 0 || workplace >= len(session.workplaces) { return .Not_Yours }
	entry := &session.settlers[settler]
	place := &session.workplaces[workplace]
	if entry.player != player || place.player != entry.player || place.destroyed { return .Not_Yours }
	if !entry_name_equal(place.name, SCHOOL_HOUSE) { return .Not_A_School }
	tribe := job_session_tribe(session, settler)
	if !school_teaches(&session.book, tribe, &entry.jobs, trainee) { return .Cannot_Study }
	seated := entry.workplace == workplace && entry.slot == .Student
	// Choosing the course he is already taking keeps his progress.
	if seated && entry.jobs.studying && entry.jobs.study_job == trainee { return .Assigned }
	if !seated && !workplace_has_room(session, place, .Student) { return .Full }
	if !seated {
		release_workplace(session, entry)
		occupy_workplace(session, entry, workplace, .Student)
	}
	start_study(&session.book, tribe, &entry.jobs, trainee)
	return .Assigned
}

// job_session_school_has_seat: the settler already studies at this school, or
// it has a free seat for him.
job_session_school_has_seat :: proc(session: ^Job_Session, settler: int, workplace: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) || workplace < 0 || workplace >= len(session.workplaces) { return false }
	entry := &session.settlers[settler]
	if entry.workplace == workplace && entry.slot == .Student { return true }
	return !session.workplaces[workplace].destroyed && workplace_has_room(session, &session.workplaces[workplace], .Student)
}

// job_session_fitting_workplaces lists the settler's player's houses that
// employ his job (or take him as their carrier) and have room, nearest first.
job_session_fitting_workplaces :: proc(session: ^Job_Session, settler: int, list: ^[dynamic]int) {
	clear(list)
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	for &place, i in session.workplaces {
		if place.player != entry.player || place.destroyed { continue }
		slot := workplace_slot(&session.book, &entry.jobs, &session.book.houses[place.house])
		if slot == .None { continue }
		if !(entry.workplace == i && entry.slot == slot) && !workplace_has_room(session, &place, slot) { continue }
		append(list, i)
	}
	// Insertion sort by squared cell distance; the list is a handful of houses.
	for i in 1 ..< len(list) {
		for j := i; j > 0; j -= 1 {
			if workplace_distance(session, list[j], entry.x, entry.y) >= workplace_distance(session, list[j - 1], entry.x, entry.y) { break }
			list[j], list[j - 1] = list[j - 1], list[j]
		}
	}
}

@(private = "file")
workplace_distance :: proc(session: ^Job_Session, workplace: int, x, y: int) -> int {
	place := session.workplaces[workplace]
	return (place.x - x) * (place.x - x) + (place.y - y) * (place.y - y)
}
