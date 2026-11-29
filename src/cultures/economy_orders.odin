package cultures

// The walking part of the player's family, rest and barracks orders
// (player_commands.odin gives them; docs/NEEDS.md "Families" and "Orders"):
//
// - Eat! (order 0x12, task 31, left_out_mechanics.md Q4): he walks to the
//   picked cell, runs the food search from there (task 21's finder, his
//   WalkRange), walks to the source, takes one food (+2000) and eats (53
//   ticks). Nothing found: the player's counter rises, he waits 10 ticks and
//   the task fails.
// - Sleep! (order 0x13): his stack is cleared, he leaves any building and
//   naps (task 24) whatever his sleep value: a soldier on a free spot near
//   him, his own cell if free (+10000, a scout +5000).
// - Look for spouse (task 26, fork_a.md): the nearest eligible single within
//   the search radius (same player, adult, single, opposite sex, not inside a
//   building; a woman skips soldiers; affection is not consulted). The
//   target's stack is reset and he waits 50 ticks (task 50); the searcher
//   walks onto his cell, re-pathing while he moves, and they marry there
//   (family_marry). The searcher, man or woman, follows the target wherever
//   it goes: into a house, the searcher waits at its door (the user's
//   observation). None found, the target taken, dead or (for a woman) a
//   soldier, or no way: the task fails.
// - The birth (task 36 with an order, task 46): with fewer than 4 pantry
//   units she brings food (task 37); with no spouse the order is cleared;
//   otherwise she walks home and her husband gets the pending order 46,
//   which he starts at his next task boundary. Once both are inside, both
//   wait 50 ticks; she takes 4 pantry units and the baby is born at the home
//   (family.odin), the order cleared. He ends when she ends.
// - Stay_in_barracks (task 51, remaining_mechanics.md §1): a recruit walks
//   into the barracks and stays inside until his food or sleep falls below
//   2500 (food: message 0x12) or he is told to leave (option 11).

Pending_Birth :: struct {
	mother: int,
	job:    int,
	x, y:   int,
}

// economy_add_settler gives a settler who joined the session (a newborn) a
// walker on a cell, and the needs' per-settler counters.
economy_add_settler :: proc(economy: ^Economy, session: ^Job_Session, settler, x, y: int, speed, road_speed: f32) -> int {
	for len(economy.walker_of_settler) < len(session.settlers) { append(&economy.walker_of_settler, -1) }
	for len(economy.needs.charged_steps) < len(session.settlers) { append(&economy.needs.charged_steps, 0) }
	for len(economy.needs.charged_road_steps) < len(session.settlers) { append(&economy.needs.charged_road_steps, 0) }
	index := add_walker(&economy.pool, settler, x, y, speed)
	walker := &economy.pool.walkers[index]
	walker.road_speed = road_speed
	walker.task = Walker_Task{carry = -1, good = -1, source = -1, delivery = -1, resource = -1, workplace = -1, need_house = -1, need_partner = -1, need_resource = -1, rolls = u32(index) + 1, hunt = {animal = -1}}
	for &u in walker.task.unreachable { u = -1 }
	economy.walker_of_settler[settler] = index
	return index
}

// economy_make_births makes this step's babies (0x415506): the settler, his
// needs (a baby's start values), his walker at the home's door with his
// mother's walking speed (the viewer sets his own once it knows his walk
// style), and the Born event.
economy_make_births :: proc(economy: ^Economy, session: ^Job_Session) {
	if len(economy.births) == 0 { return }
	for birth in economy.births {
		speed, road_speed := f32(0), f32(0)
		if birth.mother < len(economy.walker_of_settler) {
			if mw := economy.walker_of_settler[birth.mother]; mw >= 0 && mw < len(economy.pool.walkers) {
				speed, road_speed = economy.pool.walkers[mw].speed, economy.pool.walkers[mw].road_speed
			}
		}
		baby := job_session_add_baby(session, birth.mother, birth.job, birth.x, birth.y)
		if baby < 0 { continue }
		entry := &session.settlers[baby]
		seed := u32(entry.source + 1) * 2654435761 + u32(baby)
		entry.needs = needs_init(&economy.needs.config, needs_profile(session, baby), &seed)
		economy_add_settler(economy, session, baby, birth.x, birth.y, speed, road_speed)
		needs_note(&economy.needs, .Born, baby, birth.mother)
	}
	clear(&economy.births)
}

// task_take_role brings his task in line with his place now (as the start of
// update_walker_task does), so an order given after a change of place is not
// wiped by the next step's role change.
task_take_role :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	role, workplace := walker_role(economy, session, nil, walker.settler)
	if role == task.role && workplace == task.workplace { return }
	task_release(economy, index)
	walker_stop(&economy.pool, index)
	walker_go_outside(walker)
	carry := task.carry
	task^ = Walker_Task{role = role, workplace = workplace, carry = carry, good = -1, source = -1, delivery = -1, resource = -1, need_house = -1, need_partner = -1, need_resource = -1, rolls = u32(index) + 1, hunt = {animal = -1}}
	for &u in task.unreachable { u = -1 }
	task.phase = .Idle
}

// task_order_clear drops what he is doing for an order: his errand (and what
// it promised), his role task's claims, his walk; he keeps his place and
// what he carries.
@(private = "file")
task_order_clear :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	walker.fighting = false
	task_take_role(economy, session, index)
	task_need_release(economy, index)
	task_release(economy, index)
	walker_stop(&economy.pool, index)
	task := &walker.task
	task.need = .None
	task.need_stage = .None
	task.need_home = false
	task.need_partner = -1
	task.need_resource = -1
	task.need_ordered = false
	task.action = 0
	task.timer = 0
	task.phase = .Idle
}

// order_eat is Eat!: the walk to the picked cell, where the food search runs.
order_eat :: proc(economy: ^Economy, session: ^Job_Session, index, x, y: int) {
	task_order_clear(economy, session, index)
	walker := &economy.pool.walkers[index]
	walker_go_outside(walker)
	task := &walker.task
	task.need = .Eat
	task.need_ordered = true
	task.need_cell = {x, y}
	task.phase = .Need_Walk
	walker_send(&economy.pool, index, Path_Goal{x = x, y = y})
}

// order_eat_arrived runs the food search from where he stands (the picked
// cell, or where his walk ended). Nothing found: the counter, the 10-tick
// wait, then the task fails.
order_eat_arrived :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	walker.task.need_ordered = false
	if task_eat_search(economy, session, index) { return }
	player := session.settlers[walker.settler].player
	if player >= 0 && player < MAX_JOB_PLAYERS { economy.food_not_found[player] += 1 }
	needs_note(&economy.needs, .No_Food_Found, walker.settler, player)
	walker.task.need = .Eat
	task_need_act_stage(walker, .Wait_Fail, economy.needs.config.eat_order_fail_seconds)
}

// order_sleep is Sleep!: the stack cleared, out of any building, the nap.
order_sleep :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	task_order_clear(economy, session, index)
	walker_go_outside(&economy.pool.walkers[index])
	task_need_start(economy, session, index, .Sleep)
}

// order_barracks is Stay_in_barracks (task 51): the walk to the barracks.
order_barracks :: proc(economy: ^Economy, session: ^Job_Session, index, barracks: int) {
	task_order_clear(economy, session, index)
	walker := &economy.pool.walkers[index]
	walker_go_outside(walker)
	walker.task.need = .Barracks
	walker.task.need_house = barracks
	walker.task.phase = .Need_Walk
	door := economy.doors[barracks]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
}

// order_leave_barracks is option 11: his stack cleared, out at the door.
order_leave_barracks :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	task_order_clear(economy, session, index)
	walker_go_outside(&economy.pool.walkers[index])
}

// settler_in_barracks: he stays inside that barracks (task 51, inside).
settler_in_barracks :: proc(economy: ^Economy, settler, barracks: int) -> bool {
	if economy == nil || !economy.has_world || settler < 0 || settler >= len(economy.walker_of_settler) { return false }
	index := economy.walker_of_settler[settler]
	if index < 0 || index >= len(economy.pool.walkers) { return false }
	walker := &economy.pool.walkers[index]
	return walker.hidden && walker.inside == barracks && walker.task.need == .Barracks && walker.task.need_stage == .In_Barracks
}

// spouse_candidate is task 26's filter (0x456733, 0x4567cd): alive, his
// player, adult, single, the other sex, not inside a building, not himself;
// a woman takes no soldier. A walker another searcher froze, or one moved by
// a player's walk or by combat, is passed over [I].
@(private = "file")
spouse_candidate :: proc(economy: ^Economy, session: ^Job_Session, searcher, other_index: int) -> bool {
	other := &economy.pool.walkers[other_index]
	if other.hidden || other.dead || other.ordered || other.fighting || other.task.need == .Frozen { return false }
	candidate := other.settler
	if candidate < 0 || candidate >= len(session.settlers) || candidate == searcher { return false }
	if !family_can_marry(session, searcher, candidate) { return false }
	if settler_is_female(session, searcher) && settler_is_soldier(session, candidate) { return false }
	return true
}

// spouse_find is task 26's search (0x4558d3): the nearest candidate's walker
// within spouse_search_range cell steps of the searcher's cell, -1 for none.
spouse_find :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> int {
	walker := &economy.pool.walkers[index]
	mx, my := walker_nearest_cell(walker)
	best, best_distance := -1, max(int)
	for _, i in economy.pool.walkers {
		if i == index || !spouse_candidate(economy, session, walker.settler, i) { continue }
		ox, oy := walker_nearest_cell(&economy.pool.walkers[i])
		if cell_steps(mx, my, ox, oy) > economy.needs.config.spouse_search_range { continue }
		distance := cell_distance(mx, my, ox, oy)
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// spouse_in_reach: task 26 would find someone.
spouse_in_reach :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	return spouse_find(economy, session, index) >= 0
}

// order_search_spouse is Look for spouse (task 26). False: nobody eligible
// within the radius, and the task failed.
order_search_spouse :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	best := spouse_find(economy, session, index)
	task_order_clear(economy, session, index)
	walker := &economy.pool.walkers[index]
	walker_go_outside(walker)
	if best < 0 {
		task_need_fail(economy, session, index, .Search_Partner)
		return false
	}
	// The target's stack is reset and he waits (task 50).
	target := &economy.pool.walkers[best]
	task_order_clear(economy, session, best)
	target.task.need = .Frozen
	task_need_act_stage(target, .Frozen_Wait, economy.needs.config.spouse_freeze_seconds)
	tx, ty := walker_nearest_cell(target)
	task := &walker.task
	task.need = .Search_Partner
	task.need_partner = best
	task.need_cell = {tx, ty}
	task.phase = .Need_Walk
	walker_send(&economy.pool, index, Path_Goal{x = tx, y = ty})
	return true
}

// task_search_partner_update follows the target while the searcher walks:
// marry on his cell; re-path when he moved; fail when he is no longer
// eligible or the way fails.
task_search_partner_update :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	target_index := task.need_partner
	if target_index < 0 || target_index >= len(economy.pool.walkers) {
		task_need_fail(economy, session, index, .Search_Partner)
		return
	}
	target := &economy.pool.walkers[target_index]
	if target.dead || !family_can_marry(session, walker.settler, target.settler) {
		task_need_fail(economy, session, index, .Search_Partner)
		return
	}
	// A woman takes no soldier: one who joined the army meanwhile is lost.
	if settler_is_female(session, walker.settler) && settler_is_soldier(session, target.settler) {
		task_need_fail(economy, session, index, .Search_Partner)
		return
	}
	// The searcher, man or woman, follows the target wherever it goes until
	// reaching it [O: the user]: when the target goes into a house the searcher
	// walks to its door and waits there (docs/research/needs/spouse_follow.md).
	mx, my := walker_nearest_cell(walker)
	tx, ty := walker_nearest_cell(target)
	if target.hidden {
		if target.inside < 0 || target.inside >= len(economy.doors) {
			task_need_fail(economy, session, index, .Search_Partner)
			return
		}
		door := economy.doors[target.inside]
		tx, ty = door[0], door[1]
	}
	if !target.hidden && mx == tx && my == ty && walker.motion != .Walking {
		spouse := target.settler
		family_marry(session, walker.settler, spouse)
		needs_note(&economy.needs, .Married, walker.settler, spouse)
		// The target's task 50 runs its 50 ticks out.
		task_need_end(economy, session, index)
		return
	}
	if tx != task.need_cell[0] || ty != task.need_cell[1] {
		task.need_cell = {tx, ty}
		walker_send(&economy.pool, index, Path_Goal{x = tx, y = ty})
		return
	}
	if walker.motion == .Standing {
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_need_fail(economy, session, index, .Search_Partner)
			return
		}
		// At the door of the house he is in: wait for him.
		if target.hidden { return }
		// Arrived while he stepped off: follow.
		walker_send(&economy.pool, index, Path_Goal{x = tx, y = ty})
	}
}

// task_birth_decide is task 36's birth branch (0x457bd5..0x457c51), run
// before her housework when she has a birth order: true when it chose what
// she does now. Fewer than birth_pantry units: she brings food (task 37);
// no spouse: the order is cleared (false: her housework goes on); else task
// 46 at home, and the husband's pending order 46.
task_birth_decide :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	entry := &session.settlers[walker.settler]
	if entry.birth_order == 0 || !entry.has_home { return false }
	pantry, ok := needs_home_pantry(session, economy.stocks[:], walker.settler)
	if !ok { return false }
	// Short of food: she fetches unless her husband brings what is missing
	// (birth_should_fetch); then she goes home and waits for him.
	if stock_units(pantry, GOOD_FOOD) < economy.needs.config.birth_pantry && birth_should_fetch(economy, session, walker.settler) {
		work, found := housework_begin(economy, session, walker.settler, needs_random(&walker.task.rolls), walker.x, walker.y, walker.hidden, true)
		if !found {
			task_need_fail(economy, session, index, .Housekeep)
			return true
		}
		walker.task.housework = work
		task_send_to_house(economy, index, work.phase == .Home_First ? work.home : work.source, .Housework_Walk)
		return true
	}
	if !entry.has_partner || entry.partner < 0 || entry.partner >= len(session.settlers) {
		entry.birth_order = 0
		return false
	}
	session.settlers[entry.partner].birth_call = true
	task_birth_start(economy, session, index)
	return true
}

// The couple works together on a birth order [O: the user; docs/research/
// needs/birth_order_husband.md]: each counts the food the other is already
// carrying home, and when one unit is missing the one with the shorter run
// (to the nearest food in reach, then home) fetches it while the other waits
// at home; when more is missing both fetch.

// birth_fetching: his or her walker is on a food run to this home.
birth_fetching :: proc(economy: ^Economy, settler, home: int) -> bool {
	if settler < 0 || settler >= len(economy.walker_of_settler) { return false }
	w := economy.walker_of_settler[settler]
	if w < 0 { return false }
	task := &economy.pool.walkers[w].task
	work := task.housework
	return task.phase == .Housework_Walk && work.kind == .Bring_Food && work.home == home && (work.phase == .Home_First || work.phase == .To_Source || work.phase == .To_Home)
}

// birth_food_needed: the pantry's units still missing for the birth, less the
// units the couple is carrying home now.
birth_food_needed :: proc(economy: ^Economy, session: ^Job_Session, settler: int) -> int {
	entry := &session.settlers[settler]
	pantry, ok := needs_home_pantry(session, economy.stocks[:], settler)
	if !ok { return 0 }
	need := economy.needs.config.birth_pantry - stock_units(pantry, GOOD_FOOD)
	if birth_fetching(economy, settler, entry.home) { need -= 1 }
	if entry.has_partner && birth_fetching(economy, entry.partner, entry.home) { need -= 1 }
	return need
}

// birth_run_cost: cells from where he stands to the nearest food within his
// walk range and on to the home; max(int) when there is none.
birth_run_cost :: proc(economy: ^Economy, session: ^Job_Session, settler, home: int) -> int {
	if settler < 0 || settler >= len(economy.walker_of_settler) || home < 0 || home >= len(economy.doors) { return max(int) }
	w := economy.walker_of_settler[settler]
	if w < 0 { return max(int) }
	walker := &economy.pool.walkers[w]
	anim := needs_animation(&economy.needs, session, settler)
	source := nearest_supply_quiet(economy, session, session.settlers[settler].player, GOOD_FOOD, home, walker.x, walker.y, anim.walk_range_steps)
	if source < 0 { return max(int) }
	door, back := economy.doors[source], economy.doors[home]
	return cell_steps(walker.x, walker.y, door[0], door[1]) + cell_steps(door[0], door[1], back[0], back[1])
}

// birth_should_fetch: he or she goes for food now: some is still missing and
// nobody brings it; with more than one unit missing, or the spouse already on
// a run, both go; with one, the shorter run goes (the wife on a tie). When
// neither has food in reach the wife tries (her housework then fails as
// before) and he waits.
birth_should_fetch :: proc(economy: ^Economy, session: ^Job_Session, settler: int) -> bool {
	entry := &session.settlers[settler]
	if !entry.has_home { return false }
	need := birth_food_needed(economy, session, settler)
	if need <= 0 { return false }
	female := settler_is_female(session, settler)
	if !entry.has_partner || entry.partner < 0 || entry.partner >= len(session.settlers) { return female }
	if birth_fetching(economy, entry.partner, entry.home) || need >= 2 { return birth_run_cost(economy, session, settler, entry.home) < max(int) || female }
	mine := birth_run_cost(economy, session, settler, entry.home)
	theirs := birth_run_cost(economy, session, entry.partner, entry.home)
	if mine == max(int) && theirs == max(int) { return female }
	return female ? mine <= theirs : mine < theirs
}

// task_birth_wife_fetch: she leaves her wait at home for a food run (task 37,
// forced); her housekeeping brings her back to the birth.
task_birth_wife_fetch :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	work, found := housework_begin(economy, session, walker.settler, needs_random(&walker.task.rolls), walker.x, walker.y, walker.hidden, true)
	if !found { return false }
	task_need_release(economy, index)
	task := &walker.task
	task.need = .None
	task.need_stage = .None
	task.housework = work
	task_send_to_house(economy, index, work.phase == .Home_First ? work.home : work.source, .Housework_Walk)
	return true
}

// task_birth_help: a husband whose wife has a birth order while their pantry
// holds fewer than birth_pantry units brings food too, one unit a run, from
// the nearest house holding it within his walk range (as her task 37), and
// goes back to the birth after each run. Both work to fulfil the order [O:
// the user, in the original; docs/research/needs/birth_order_husband.md].
// True when he set off; false when the pantry is full enough, there is no
// order or no source in reach (then he goes home and waits).
task_birth_help :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	settler := walker.settler
	entry := &session.settlers[settler]
	if settler_is_female(session, settler) || !entry.has_home || !entry.has_partner || entry.partner < 0 || entry.partner >= len(session.settlers) { return false }
	if session.settlers[entry.partner].birth_order == 0 || !birth_should_fetch(economy, session, settler) { return false }
	work := Housework{kind = .Bring_Food, phase = .Home_First, good = GOOD_FOOD, source = -1, home = entry.home, for_birth = true}
	if !housework_find_source(economy, session, settler, &work, walker.x, walker.y) { return false }
	task_need_release(economy, index)
	task := &walker.task
	task.need = .None
	task.need_stage = .None
	task.carry = -1
	walker_stop(&economy.pool, index)
	task.housework = work
	task_send_to_house(economy, index, work.source, .Housework_Walk)
	return true
}

// task_birth_start is task 46's states 0 and 1: drop the good (lost [I]) and
// go home.
task_birth_start :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	entry := &session.settlers[walker.settler]
	task_need_release(economy, index)
	task := &walker.task
	task.need = .None
	task.need_stage = .None
	task.carry = -1
	if !entry.has_home || entry.home < 0 || entry.home >= len(economy.doors) || economy_house_closed(economy, entry.home) {
		task_need_fail(economy, session, index, .Birth)
		return
	}
	task.need = .Birth
	task.need_house = entry.home
	task.need_home = true
	walker_stop(&economy.pool, index)
	if walker.hidden && walker.inside == entry.home {
		task_need_act_stage(walker, .Birth_Home, 0)
		return
	}
	walker_go_outside(walker)
	task.phase = .Need_Walk
	door := economy.doors[entry.home]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
}

// task_birth_home is task 46 state 2, every step while he or she waits at
// home: once the spouse is inside both wait birth_wait_seconds; until then
// she re-issues his pending order when he is not on his way.
task_birth_home :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	settler := walker.settler
	entry := &session.settlers[settler]
	if !entry.has_home || !entry.has_partner || entry.partner < 0 || entry.partner >= len(session.settlers) || economy_house_closed(economy, entry.home) {
		task_need_fail(economy, session, index, .Birth)
		return
	}
	female := settler_is_female(session, settler)
	spouse := entry.partner
	spouse_walker := spouse < len(economy.walker_of_settler) ? economy.walker_of_settler[spouse] : -1
	if female && entry.birth_order == 0 { task_need_end(economy, session, index); return }
	if !female {
		wife := &session.settlers[spouse]
		on_it := spouse_walker >= 0 && economy.pool.walkers[spouse_walker].task.need == .Birth
		// She gave up (the order cleared, not on her task 46): he goes back [I].
		if wife.birth_order == 0 && !on_it { task_need_end(economy, session, index); return }
	}
	inside := spouse_walker >= 0 && economy.pool.walkers[spouse_walker].hidden && economy.pool.walkers[spouse_walker].inside == entry.home
	// They begin once both are in and the pantry holds the birth's food: one
	// may be home before the last unit is (the other brings it).
	pantry_ready := stock_units(&economy.stocks[entry.home], GOOD_FOOD) >= economy.needs.config.birth_pantry
	if inside && pantry_ready {
		task_need_act_stage(walker, .Birth_Together, economy.needs.config.birth_wait_seconds)
		return
	}
	if female && (spouse_walker < 0 || (economy.pool.walkers[spouse_walker].task.need != .Birth && !birth_fetching(economy, spouse, entry.home))) {
		session.settlers[spouse].birth_call = true
	}
	// Whoever waits while food is still missing and nobody better placed
	// brings it goes for it (birth_should_fetch).
	if pantry_ready { return }
	if !female && task_birth_help(economy, session, index) { return }
	if female && birth_should_fetch(economy, session, settler) { task_birth_wife_fetch(economy, session, index) }
}

// task_birth_done is task 46 state 3: the woman, still with her home and no
// child link, takes birth_pantry units and the baby is born at the home's
// door; her order is cleared either way. The man's task just ends.
task_birth_done :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	settler := walker.settler
	entry := &session.settlers[settler]
	if settler_is_female(session, settler) {
		order := entry.birth_order
		entry.birth_order = 0
		// A call to her husband still pending is spent with the order.
		if entry.has_partner && entry.partner >= 0 && entry.partner < len(session.settlers) { session.settlers[entry.partner].birth_call = false }
		if entry.has_home && !entry.has_child && (order == BIRTH_ORDER_BOY || order == BIRTH_ORDER_GIRL) && entry.home < len(economy.stocks) {
			stock_take(&economy.stocks[entry.home], GOOD_FOOD, economy.needs.config.birth_pantry)
			door := economy.doors[entry.home]
			append(&economy.births, Pending_Birth{mother = settler, job = order, x = door[0], y = door[1]})
		}
	}
	task_need_end(economy, session, index)
}

// task_guard_leaves is Guard_House's state 2 (task 47, SPEC 3.8) at a
// boundary inside his house: food or rest below the line takes him out
// (message 0x12 when food is the low one). Out, the soldier's selector part
// runs as for a soldier with a house (findings 1): his beer first; low rest
// starts Sleep (a nap near the door); still hungry, he waits outside and goes
// in again, to leave again, as the original's selector sends him back to
// Guard_House. True when he left.
task_guard_leaves :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	entry := &session.settlers[walker.settler]
	config := &economy.needs.config
	if !economy.needs.active || entry.dead || !entry.needs.tracked { return false }
	hungry := entry.needs.food < config.eat_below
	tired := entry.needs.sleep < config.sleep_below
	if !hungry && !tired { return false }
	// Message 0x12 once per hunger, not at every walk back in (its own latch:
	// task_need_check's message 0 has already set hungry_noted by now).
	if hungry && !entry.needs.guard_noted {
		entry.needs.guard_noted = true
		needs_note(&economy.needs, .Barracks_Hungry, walker.settler, entry.needs.food)
	}
	walker_go_outside(walker)
	if hungry { needs_beer(config, &entry.needs) }
	if tired {
		task_need_start(economy, session, index, .Sleep)
		if walker.task.need == .Sleep { return true }
	}
	walker.task.phase = .Idle
	walker.task.action = 0
	walker.task.timer = TASK_RETRY_SECONDS
	return true
}

// task_barracks_stay is task 51 inside: out when the barracks fell or is
// closed, or his food or sleep fell below the line (food: message 0x12).
task_barracks_stay :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	entry := &session.settlers[walker.settler]
	barracks := walker.task.need_house
	config := &economy.needs.config
	leave := barracks < 0 || barracks >= len(session.workplaces) || session.workplaces[barracks].destroyed || economy_house_closed(economy, barracks)
	if entry.needs.tracked && entry.needs.food < config.eat_below {
		needs_note(&economy.needs, .Barracks_Hungry, walker.settler, entry.needs.food)
		leave = true
	}
	if entry.needs.tracked && entry.needs.sleep < config.sleep_below { leave = true }
	if !leave { return }
	walker_go_outside(walker)
	task_need_end(economy, session, index)
}
