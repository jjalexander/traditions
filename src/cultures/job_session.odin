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
//   scripted assignments are kept as written; only a fitting one earns
//   experience. A cell holding two people is ambiguous and left unassigned.
//
// The human plays player 0 [A: every ForbidJob and ForbidHouse in the
// installed scripts names player 0]. Only player 0's settlers take orders.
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
	// SetCreatureName <x> <y> <id> names the person by a row of the mission's
	// text file.
	name_text: int,
	has_name:  bool,
}

Job_Workplace :: struct {
	source:  int,
	player:  int,
	house:   int,
	name:    string,
	x, y:    int,
	workers: int,
}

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
	last_event: Job_Event,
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
	for &tribe in session.tribes { destroy_tribe_jobs(&tribe) }
	destroy_job_book(&session.book)
	session^ = Job_Session{}
}

// begin_job_session builds the book and seeds the session from the mission.
begin_job_session :: proc(session: ^Job_Session, mission: ^Mission_Definition, creatures: ^Creature_Set, houses: ^House_Set, levels_data, tribes_data: []u8, allocator := context.allocator) -> Definition_Error {
	session^ = Job_Session{}
	book, book_error := build_job_book(creatures, houses, levels_data, tribes_data, allocator)
	if book_error != .None { return book_error }
	session.book = book
	session.settlers = make([dynamic]Job_Settler, allocator)
	session.workplaces = make([dynamic]Job_Workplace, allocator)
	for &tribe in session.tribes {
		tribe.forbidden_houses = make([dynamic]string, allocator)
		tribe.allowed_houses = make([dynamic]string, allocator)
	}
	read_job_commands(session, mission)
	for creature, source in mission.creatures {
		if creature.player < 0 || creature.player >= MAX_JOB_PLAYERS { continue }
		job_type, known := job_type_for(&session.book, creature.creature_type)
		if !known || job_type.flags & MASTER_TYPE_HUMAN == 0 { continue }
		settler := Job_Settler{source = source, player = creature.player, x = creature.x, y = creature.y, workplace = -1}
		settler.jobs.job = creature.creature_type
		if job_is_master(&session.book, creature.creature_type) {
			grant_certificate(&session.tribes[creature.player], &settler.jobs, creature.creature_type)
			session.report.masters += 1
		}
		append(&session.settlers, settler)
	}
	session.report.settlers = len(session.settlers)
	for house, source in mission.houses {
		if house.player < 0 || house.player >= MAX_JOB_PLAYERS { continue }
		index, found := find_house(houses, house.house_type)
		if !found { continue }
		append(&session.workplaces, Job_Workplace{source = source, player = house.player, house = index, name = houses.houses[index].name, x = house.x, y = house.y})
	}
	read_scripted_work(session, mission)
	return .None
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
		settler_index, settlers_here := -1, 0
		for settler, i in session.settlers {
			if settler.x == cells[0] && settler.y == cells[1] { settler_index = i; settlers_here += 1 }
		}
		workplace_index := -1
		for workplace, i in session.workplaces {
			if workplace.x == cells[2] && workplace.y == cells[3] { workplace_index = i; break }
		}
		if settlers_here > 1 { session.report.ambiguous_cells += 1; return }
		if settler_index < 0 || workplace_index < 0 { session.report.unmatched_cells += 1; return }
		settler := &session.settlers[settler_index]
		release_workplace(session, settler)
		settler.workplace = workplace_index
		session.workplaces[workplace_index].workers += 1
		if settler_fits_workplace(&settler.jobs, &session.book.houses[session.workplaces[workplace_index].house]) {
			session.report.scripted_fitting += 1
		}
	}, session)
}

@(private = "file")
release_workplace :: proc(session: ^Job_Session, settler: ^Job_Settler) {
	if settler.workplace >= 0 && settler.workplace < len(session.workplaces) {
		session.workplaces[settler.workplace].workers -= 1
	}
	settler.workplace = -1
	settler.jobs.studying = false
}

// job_session_update advances every settler by `seconds`: students study, and
// people at a workplace that employs their job work.
job_session_update :: proc(session: ^Job_Session, seconds: f32) {
	if seconds <= 0 { return }
	for &settler, i in session.settlers {
		tribe := &session.tribes[settler.player]
		event := Education_Event.None
		if settler.jobs.studying {
			event = settler_study(&session.book, tribe, &settler.jobs, seconds)
		} else if settler.workplace >= 0 {
			house := &session.book.houses[session.workplaces[settler.workplace].house]
			if settler_fits_workplace(&settler.jobs, house) {
				event = settler_work(&session.book, tribe, &settler.jobs, seconds)
			}
		}
		if event != .None {
			session.last_event = Job_Event{settler = i, kind = event, job = settler.jobs.job, serial = session.last_event.serial + 1}
		}
	}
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

job_session_trade_options :: proc(session: ^Job_Session, settler: int, options: ^[dynamic]Trade_Option) {
	clear(options)
	if settler < 0 || settler >= len(session.settlers) || session.settlers[settler].player != LOCAL_PLAYER { return }
	trade_options(&session.book, job_session_tribe(session, settler), &session.settlers[settler].jobs, options)
}

// job_session_change_trade gives a player 0 settler a new trade and takes away
// his workplace, which no longer fits [M 14.4.7.6].
job_session_change_trade :: proc(session: ^Job_Session, settler: int, job: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.player != LOCAL_PLAYER { return false }
	if job == entry.jobs.job { return true }
	if !change_trade(&session.book, job_session_tribe(session, settler), &entry.jobs, job) { return false }
	release_workplace(session, entry)
	return true
}

job_session_release :: proc(session: ^Job_Session, settler: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) || session.settlers[settler].player != LOCAL_PLAYER { return false }
	release_workplace(session, &session.settlers[settler])
	return true
}

// job_session_assign sends a player 0 settler to one of player 0's houses that
// employs his job and has room [M 11.10.2, 11.11.2].
job_session_assign :: proc(session: ^Job_Session, settler: int, workplace: int) -> Assign_Result {
	if settler < 0 || settler >= len(session.settlers) || workplace < 0 || workplace >= len(session.workplaces) { return .Not_Yours }
	entry := &session.settlers[settler]
	place := &session.workplaces[workplace]
	if entry.player != LOCAL_PLAYER || place.player != entry.player { return .Not_Yours }
	if entry.workplace == workplace && !entry.jobs.studying { return .Assigned }
	house := &session.book.houses[place.house]
	if !settler_fits_workplace(&entry.jobs, house) { return .Wrong_Trade }
	if place.workers >= house_workers(house) { return .Full }
	release_workplace(session, entry)
	entry.workplace = workplace
	place.workers += 1
	return .Assigned
}

// job_session_enroll sends a player 0 settler to one of player 0's schools to
// learn a trade the tribe has mastered [M 11.10.3.2, 11.11.4].
job_session_enroll :: proc(session: ^Job_Session, settler: int, workplace: int, trainee: int) -> Assign_Result {
	if settler < 0 || settler >= len(session.settlers) || workplace < 0 || workplace >= len(session.workplaces) { return .Not_Yours }
	entry := &session.settlers[settler]
	place := &session.workplaces[workplace]
	if entry.player != LOCAL_PLAYER || place.player != entry.player { return .Not_Yours }
	if !entry_name_equal(place.name, SCHOOL_HOUSE) { return .Not_A_School }
	tribe := job_session_tribe(session, settler)
	if !school_teaches(&session.book, tribe, &entry.jobs, trainee) { return .Cannot_Study }
	if entry.workplace != workplace && place.workers >= house_workers(&session.book.houses[place.house]) { return .Full }
	if entry.workplace != workplace {
		release_workplace(session, entry)
		entry.workplace = workplace
		place.workers += 1
	}
	start_study(&session.book, tribe, &entry.jobs, trainee)
	return .Assigned
}

// job_session_fitting_workplaces lists the settler's player's houses that
// employ his job and have room, nearest first.
job_session_fitting_workplaces :: proc(session: ^Job_Session, settler: int, list: ^[dynamic]int) {
	clear(list)
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	for &place, i in session.workplaces {
		if place.player != entry.player { continue }
		house := &session.book.houses[place.house]
		if !settler_fits_workplace(&entry.jobs, house) { continue }
		if place.workers >= house_workers(house) && entry.workplace != i { continue }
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
