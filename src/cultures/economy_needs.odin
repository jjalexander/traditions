package cultures

// The walkers' need errands and housekeeping (docs/NEEDS.md), run from
// economy_tasks.odin once Economy.needs.active is set (the game sets it; a bare
// economy, as in the economy tests, keeps its walkers working as before).
//
// - At a task boundary (task_decide; after every successful errand; at the
//   end of a Waiting) needs_decide picks, in the original's order (0x45a4e4):
//   eat below 2500, sleep below 2500, a woman's housework, a man's urgent
//   talk or prayer, the equipment step, else work. A running errand is never
//   broken off (SPEC R11).
// - When an errand fails, the failed-root-task handler runs at once
//   (needs_failed_errand, task_need_fail): the other social need, stepping
//   out of a house (task 34), a woman's 1-in-4 talk, or Waiting (task 1, 72
//   ticks). This is the only place the below-60 social check runs.
// - Eat (task 21): home first (task 23: walk home, one pantry unit +5000, then
//   the whole home visit of task 35; no eat animation); if he has no home, its
//   pantry is empty or the way fails, the nearest source within his WalkRange:
//   a house holding food (one good, +2000) or a ripe berry bush or food pile
//   (Mode 35: the pick-up, the bush steps down a stage, +2000); then the eat
//   animation (53 ticks). Nothing found: the meal fails.
// - Sleep (task 24): a controlled type (WalkOn 256) naps on a free spot near
//   him (his own cell if free; +10000, a scout +5000). Anyone else walks home
//   (task 32: conversation full on arrival if married, 0x416732; then task 35
//   inside); homeless, or when the way home fails, a nap on a free spot near
//   him (+1000) for his own sleep animation's length (men 325 ticks, women
//   440, children 477 [D]).
// - Pray (task 29 param 1): the nearest house whose element has
//   MotivateReligion > 0; the prayer animation (309 ticks), +3 x its value.
// - Talk (task 29 param 0): the partner (0x454cf6): an unmarried adult's
//   favourite acquaintance within a third of his JobWalkRange if a free cell
//   stands next to him, else the nearest settler of his player out of doors
//   within his JobWalkRange. The talk plays his social_speak; at each of its
//   event-130 frames the talk ends (fails) if the partner left his cell, else
//   +20 to each and the courtship (needs_settler_talk_event). No partner or no
//   prayer site: Waiting, then the errand fails (state 5's idle child).
// - Equip (task 20): the nearest house holding the tool or shoes, take one,
//   equip it there (slot 200).
// - Afterwards a worker or carrier goes back to his workplace and decides
//   afresh; anyone else (a housekeeper too) decides where he is.
// - A soldier in combat's idle cycle (walker.combat_idle) takes these
//   decisions from combat's selector instead (beer, the hungry message, Sleep;
//   combat.odin); the economy only runs the Sleep errand it starts.

// Where an errand is once its walk is over (task.need_stage).
Need_Stage :: enum u8 {
	None,
	// Waiting (task 1) after a failed errand: its end is a success.
	Waiting,
	// Waiting before an errand fails: no talk partner or prayer site.
	Wait_Fail,
	// Picking a berry or a lying food (slot 1002).
	Pick_Up,
	// Taking a tool or shoes at a door.
	Taking,
	Eating,
	// Inside the home (task 35's stay).
	Home_Stay,
	Napping,
	Talking,
	Praying,
	// The player's orders (economy_orders.odin): task 50 on a spouse being
	// sought; task 46 at home, waiting for the spouse, then both waiting; task
	// 51 inside the barracks.
	Frozen_Wait,
	Birth_Home,
	Birth_Together,
	In_Barracks,
}

// task_need_check runs the needs decision at a boundary; true when it started
// an errand or a wait, so the walker does not work now. A housekeeper's
// housework (false with Housekeep) is the caller's.
task_need_check :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	needs := &economy.needs
	if !needs.active { return false }
	walker := &economy.pool.walkers[index]
	settler := walker.settler
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.dead || !entry.needs.tracked { return false }
	// A pending order comes first (the selector's +0x11c test): the husband's
	// task 46, which his wife's task 36 gave him (economy_orders.odin).
	if entry.birth_call {
		entry.birth_call = false
		// While her pantry is short he brings food too (task_birth_help).
		if !task_birth_help(economy, session, index) { task_birth_start(economy, session, index) }
		return true
	}
	p := needs_profile(session, settler)
	// A merchant with both posts has work: his trips (task 5, 0x45ab9d). So has
	// a builder paving a road order (task 7): without it the no-work wait came
	// at every boundary of his task and he never fetched his stone [O: no bot
	// road was ever paved]. A repairer is not listed: his errand is not a
	// need-checked task, and a change there is a gameplay change of its own.
	has_work := entry.workplace >= 0 || walker.task.role == .Merchant || walker.task.role == .Paver
	d := needs_decide(&needs.config, &entry.needs, p, has_work, task_gear_offer(economy, session, settler, p))
	if d.hungry { needs_note_hungry(needs, settler, &entry.needs) }
	if d.wants_marry { needs_note(needs, .Wants_Marry, settler, entry.needs.acquaintances[0].settler) }
	#partial switch d.errand {
	case .Eat:
		// A workshop worker who can work now (every input in stock, room for
		// the product) works instead of waiting when no food is in reach, and
		// tries to eat again at his next boundary (the user's rule; the original
		// waits, 0x45a52e, so a hungry baker stands beside his flour and water
		// and a hungry miller never earns his certificate). A baker's own bread
		// is then food in reach. Anyone else keeps the original's Waiting:
		// carriers and gatherers who work on hungry walk themselves to death.
		if task_can_produce_now(economy, walker) {
			task_need_release(economy, index)
			task_need_clear(&walker.task)
			if task_eat_start(economy, session, index) { return true }
			if entry.needs.food < needs.config.hungry_below { needs_note_hungry(needs, settler, &entry.needs) }
			return false
		}
		task_need_start(economy, session, index, d.errand)
		return true
	case .Sleep, .Talk, .Pray:
		task_need_start(economy, session, index, d.errand)
		return true
	case .Equip:
		task_need_start(economy, session, index, .Equip, d.gear)
		return true
	case .Housekeep:
		if walker.task.role == .Housekeeper { return false }
		// A homeless woman's task 36 fails at once (0x457bc8).
		task_need_fail(economy, session, index, .Housekeep)
		return true
	case .Idle:
		task_need_wait(economy, session, index)
		return true
	}
	return false
}

// task_gear_offer is what the equipment step may fetch: the items his
// Equipment mask allows (shoes always) of which his tribe holds any (the
// tribe statistic 0x42bdad, read as the sum of his player's house stocks [I]).
task_gear_offer :: proc(economy: ^Economy, session: ^Job_Session, settler: int, p: Needs_Profile) -> bit_set[Gear; u8] {
	offer: bit_set[Gear; u8]
	player := session.settlers[settler].player
	items := NEEDS_SHOPPING_ITEMS
	for gear in items {
		if !needs_gear_allowed(p, gear) { continue }
		good := needs_gear_good(gear)
		for &place, i in session.workplaces {
			if place.player == player && i < len(economy.stocks) && stock_units(&economy.stocks[i], good) > 0 { offer += {gear}; break }
		}
	}
	return offer
}

// task_need_clear forgets the errand's fields.
@(private = "file")
task_need_clear :: proc(task: ^Walker_Task) {
	task.need = .None
	task.need_stage = .None
	task.need_home = false
	task.need_partner = -1
	task.need_resource = -1
	task.need_event = 0
	task.need_ordered = false
	task.action = 0
}

// task_need_act_stage starts a timed stage of an errand where he stands,
// with no animation (economy_orders.odin's waits).
task_need_act_stage :: proc(walker: ^Walker, stage: Need_Stage, seconds: f64) {
	task_need_act(walker, stage, 0, seconds)
}

// task_need_begin_walk sends him to a cell for an errand.
@(private = "file")
task_need_begin_walk :: proc(economy: ^Economy, index: int, errand: Need_Errand, goal: Path_Goal) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	task.need = errand
	task.need_stage = .None
	walker_go_outside(walker)
	task.phase = .Need_Walk
	task.action = 0
	task.timer = 0
	walker_send(&economy.pool, index, goal)
}

// task_need_act starts an errand's timed stage where he is.
@(private = "file")
task_need_act :: proc(walker: ^Walker, stage: Need_Stage, slot: int, seconds: f64) {
	task := &walker.task
	task.phase = .Need_Act
	task.need_stage = stage
	task.timer = 0
	if slot != 0 { task_play(task, slot, seconds) } else { task.action = 0; task_wait(task, seconds) }
}

// task_need_wait is Waiting (task 1) where he is, inside a house or out.
task_need_wait :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	walker_stop(&economy.pool, index)
	task_need_clear(&walker.task)
	walker.task.need = .Idle
	task_need_act(walker, .Waiting, 0, economy.needs.config.wait_seconds)
}

// task_need_start sends the walker on an errand. One that finds no target
// fails (task_need_fail) or, for a talk or a prayer, waits and then fails.
task_need_start :: proc(economy: ^Economy, session: ^Job_Session, index: int, errand: Need_Errand, gear := Gear.Wooden_Tool) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	settler := walker.settler
	entry := &session.settlers[settler]
	task_need_release(economy, index)
	task_need_clear(task)
	switch errand {
	case .Eat:
		if !task_eat_start(economy, session, index) { task_need_fail(economy, session, index, .Eat) }
	case .Sleep:
		p := needs_profile(session, settler)
		// A closed home: the nap, as when the way home fails.
		if !p.controlled && entry.has_home && entry.home >= 0 && entry.home < len(economy.doors) && !economy_house_closed(economy, entry.home) {
			task.need_home = true
			task.need_house = entry.home
			door := economy.doors[entry.home]
			task_need_begin_walk(economy, index, .Sleep, Path_Goal{x = door[0], y = door[1]})
			return
		}
		task_nap(economy, session, index)
	case .Pray:
		target := nearest_prayer_site(economy, walker.x, walker.y)
		if target < 0 {
			task.need = .Pray
			task_need_act(walker, .Wait_Fail, 0, economy.needs.config.wait_seconds)
			return
		}
		task.need_house = target
		door := economy.doors[target]
		task_need_begin_walk(economy, index, .Pray, Path_Goal{x = door[0], y = door[1]})
	case .Talk:
		partner, cell, found := task_find_talk_partner(economy, session, index)
		if !found {
			task.need = .Talk
			task_need_act(walker, .Wait_Fail, 0, economy.needs.config.wait_seconds)
			return
		}
		task.need_partner = partner
		task.need_cell = cell
		task_need_begin_walk(economy, index, .Talk, Path_Goal{x = cell[0], y = cell[1], accept_adjacent = true})
	case .Equip:
		good := needs_gear_good(gear)
		anim := needs_animation(&economy.needs, session, settler)
		// Tools are searched within WalkRange, shoes within JobWalkRange (0x453ddf) [A].
		reach := gear == .Shoes ? anim.job_range_steps : anim.walk_range_steps
		source := nearest_supply_within(economy, session, entry.player, good, -1, walker.x, walker.y, reach)
		if source < 0 { task_need_fail(economy, session, index, .Equip); return }
		economy.stocks[source].promised_out[good] += 1
		task.need_house = source
		task.need_gear = gear
		door := economy.doors[source]
		task_need_begin_walk(economy, index, .Equip, Path_Goal{x = door[0], y = door[1]})
	case .Step_Out:
		x, y, ok := economy_free_cell(economy, index, walker.x, walker.y, economy.needs.config.nap_spot_rings, false)
		if !ok { task_need_fail(economy, session, index, .Step_Out); return }
		task_need_begin_walk(economy, index, .Step_Out, Path_Goal{x = x, y = y})
	case .Idle:
		task_need_wait(economy, session, index)
	case .None, .Housekeep, .Work, .Search_Partner, .Birth, .Barracks, .Frozen:
	}
}

// task_can_produce_now: a workshop worker with every input in stock and room
// for the product (task_decide's producer test), so his work needs no walk.
@(private = "file")
task_can_produce_now :: proc(economy: ^Economy, walker: ^Walker) -> bool {
	if walker.task.role != .Producer { return false }
	workplace := walker.task.workplace
	if workplace < 0 || workplace >= len(economy.stocks) { return false }
	stock := &economy.stocks[workplace]
	product := house_product(stock)
	if product < 0 || stock_full(stock, product) { return false }
	for good in 0 ..< GOOD_TYPES {
		if good in stock.incoming && stock_units(stock, good) < 1 { return false }
	}
	return true
}

// task_eat_start sends him to eat: home when his pantry has a unit, else to
// the nearest food from where he stands; false when there is none.
task_eat_start :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	settler := walker.settler
	entry := &session.settlers[settler]
	// A closed home (fallen, or below the forced exit) takes nobody in: the
	// search for food instead, as when the way home fails.
	if pantry, ok := needs_home_pantry(session, economy.stocks[:], settler); ok && entry.home < len(economy.doors) && stock_units(pantry, GOOD_FOOD) > 0 && !economy_house_closed(economy, entry.home) {
		task.need_home = true
		task.need_house = entry.home
		door := economy.doors[entry.home]
		task_need_begin_walk(economy, index, .Eat, Path_Goal{x = door[0], y = door[1]})
		return true
	}
	return task_eat_search(economy, session, index)
}

// task_eat_away is task 21's search (0x453da6, good 2): the nearest house
// holding food or ripe bush or food pile within his WalkRange; none fails the
// meal.
@(private = "file")
task_eat_away :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	if !task_eat_search(economy, session, index) { task_need_fail(economy, session, index, .Eat) }
}

// task_eat_search sends him to the nearest food from where he stands (the
// search of task_eat_away); false when there is none.
task_eat_search :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	house, placement := task_food_source(economy, session, index)
	if house >= 0 {
		economy.stocks[house].promised_out[GOOD_FOOD] += 1
		task.need_house = house
		task.need_home = false
		door := economy.doors[house]
		task_need_begin_walk(economy, index, .Eat, Path_Goal{x = door[0], y = door[1]})
		return true
	}
	if placement >= 0 {
		economy.resources.claimed[placement] = i32(index)
		task.need_resource = placement
		task.need_house = -1
		task.need_home = false
		task_need_begin_walk(economy, index, .Eat, Path_Goal{x = int(economy.resources.x[placement]), y = int(economy.resources.y[placement]), accept_adjacent = true})
		return true
	}
	return false
}

// task_food_source is the nearest food within his WalkRange: a house of his
// player holding food (a store or a producer's outgoing row), or an unclaimed
// landscape element lying as food (Mode 35: a ripe berry bush, a food pile).
task_food_source :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> (house, placement: int) {
	walker := &economy.pool.walkers[index]
	entry := &session.settlers[walker.settler]
	reach := needs_animation(&economy.needs, session, walker.settler).walk_range_steps
	house, placement = -1, -1
	best := max(int)
	house = nearest_supply_within(economy, session, entry.player, GOOD_FOOD, -1, walker.x, walker.y, reach)
	if house >= 0 {
		door := economy.doors[house]
		best = cell_distance(walker.x, walker.y, door[0], door[1])
	}
	field := &economy.resources
	for i in economy.resource_list {
		if field.claimed[i] >= 0 || field.timer[i] > 0 { continue }
		element := field.element[i]
		if element < 0 || int(field.lies_as[element]) != GOOD_FOOD { continue }
		x, y := int(field.x[i]), int(field.y[i])
		if cell_steps(walker.x, walker.y, x, y) > reach { continue }
		distance := cell_distance(walker.x, walker.y, x, y)
		if distance < best { best, placement, house = distance, i, -1 }
	}
	return
}

// task_nap is task 24 state 4: a nap on a free spot near him (0x45312b), his
// own cell if it is free.
@(private = "file")
task_nap :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	task.need = .Sleep
	task.need_home = false
	task.need_house = -1
	x, y, ok := economy_free_cell(economy, index, walker.x, walker.y, economy.needs.config.nap_spot_rings, true)
	if !ok || (x == walker.x && y == walker.y && walker.motion == .Standing) {
		task_nap_here(economy, session, index)
		return
	}
	task_need_begin_walk(economy, index, .Sleep, Path_Goal{x = x, y = y})
}

@(private = "file")
task_nap_here :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	walker_stop(&economy.pool, index)
	walker_go_outside(walker)
	walker.task.need = .Sleep
	walker.task.need_home = false
	task_need_act(walker, .Napping, SLOT_NAP, needs_animation(&economy.needs, session, walker.settler).nap_seconds)
}

// economy_free_cell is the nearest free standing cell within `rings` steps of
// a cell (0x4563d3: not blocked, nobody else standing there), his own cell
// only with allow_own; false for none.
economy_free_cell :: proc(economy: ^Economy, index, from_x, from_y, rings: int, allow_own: bool) -> (x, y: int, ok: bool) {
	grid := &economy.grid
	occupied := make(map[[2]int]bool, context.temp_allocator)
	for &other, i in economy.pool.walkers {
		if i == index || other.hidden || other.dead { continue }
		cx, cy := walker_nearest_cell(&other)
		occupied[{cx, cy}] = true
	}
	free :: proc(grid: ^Walk_Grid, occupied: ^map[[2]int]bool, x, y: int) -> bool {
		return !walk_grid_blocked(grid, x, y) && !occupied[{x, y}]
	}
	if allow_own && free(grid, &occupied, from_x, from_y) { return from_x, from_y, true }
	best := max(int)
	for dy in -rings ..= rings {
		cy := from_y + dy
		if cy < 0 || cy >= grid.height { continue }
		for dx in -rings ..= rings {
			cx := from_x + dx
			if cx < 0 || cx >= grid.width || (cx == from_x && cy == from_y) { continue }
			if cell_steps(from_x, from_y, cx, cy) > rings || !free(grid, &occupied, cx, cy) { continue }
			distance := cell_distance(from_x, from_y, cx, cy)
			if distance < best { best, x, y, ok = distance, cx, cy, true }
		}
	}
	return
}

// nearest_supply_within is nearest_supply limited to houses whose door is
// within `reach` cell steps. It is the goods search that may take from stores
// (0x453da6 with flags 0x23: meals, tools and shoes, housekeeping), so when it
// finds nothing the own stores in reach without the good want one more
// (economy_demand_failed_search).
nearest_supply_within :: proc(economy: ^Economy, session: ^Job_Session, player, good, except, from_x, from_y, reach: int) -> int {
	best := nearest_supply_within_search(economy, session, player, good, except, from_x, from_y, reach)
	if best < 0 { economy_demand_failed_search(economy, session, player, good, from_x, from_y, reach) }
	return best
}

// nearest_supply_quiet is nearest_supply_within without the failed-search
// demand note: a look, not an errand (a couple weighing who fetches).
nearest_supply_quiet :: proc(economy: ^Economy, session: ^Job_Session, player, good, except, from_x, from_y, reach: int) -> int {
	return nearest_supply_within_search(economy, session, player, good, except, from_x, from_y, reach)
}

@(private = "file")
nearest_supply_within_search :: proc(economy: ^Economy, session: ^Job_Session, player, good, except, from_x, from_y, reach: int) -> int {
	best, best_distance := -1, max(int)
	for &place, i in session.workplaces {
		if i == except || place.player != player || i >= len(economy.stocks) || i >= len(economy.doors) { continue }
		if stock_fetchable(&economy.stocks[i], good) <= 0 { continue }
		door := economy.doors[i]
		if cell_steps(from_x, from_y, door[0], door[1]) > reach { continue }
		distance := cell_distance(from_x, from_y, door[0], door[1])
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// nearest_prayer_site is the nearest house whose element has MotivateReligion
// (any player's), -1 for none.
// TRIBE_TEMPLE_RELIGION: the prayer value of a tribe's temple, the Viking
// temple's [D: landscapedefs.cif `temple` MotivateReligion 50].
TRIBE_TEMPLE_RELIGION :: 50

// house_prayer_value: a house's value as a prayer site (needs.site_value): its
// element's MotivateReligion; a temple whose element carries none, the Viking
// temple's. The tribes' temples are drawn with their own buildings (`maya_cult`,
// `eskimoes_Cult`, `indians_temple`), none of which carries the key, so a tribe
// without a headquarters had nowhere to pray and its level 4-5 workers never
// worked (the user's rule) [O: the user's game on f_005, the Mayan spearmaker
// praying in his workshop for 25 minutes; research/needs/tribe_prayer_sites.md].
house_prayer_value :: proc(houses: ^House_Set, house, motivate_religion: int) -> int {
	if motivate_religion > 0 || houses == nil || house < 0 || house >= len(houses.houses) { return motivate_religion }
	for name in ([]string{house_logic_name(houses, house), houses.houses[house].name}) {
		switch name {
		case "temple", "maya_temple", "eskimoes_temple", "indians_temple": return TRIBE_TEMPLE_RELIGION
		}
	}
	return motivate_religion
}

nearest_prayer_site :: proc(economy: ^Economy, from_x, from_y: int) -> int {
	best, best_distance := -1, max(int)
	for value, i in economy.needs.site_value {
		if value <= 0 || i >= len(economy.doors) { continue }
		door := economy.doors[i]
		distance := cell_distance(from_x, from_y, door[0], door[1])
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// task_talk_candidate: a walker he may talk to (0x45627a): alive, of his
// player, out of doors, not himself.
@(private = "file")
task_talk_candidate :: proc(economy: ^Economy, session: ^Job_Session, index, other_index, player: int) -> bool {
	if other_index < 0 || other_index >= len(economy.pool.walkers) || other_index == index { return false }
	other := &economy.pool.walkers[other_index]
	if other.hidden || other.dead || other.settler < 0 || other.settler >= len(session.settlers) { return false }
	entry := &session.settlers[other.settler]
	return !entry.dead && entry.player == player && entry.needs.tracked
}

// task_find_talk_partner is 0x454cf6 param 0: an unmarried adult's favourite
// acquaintance (0x416cca) within his talk reach / favourite_reach_divisor (3)
// when a free cell stands next to him; else the nearest settler of his player
// out of doors within his talk reach (a busy worker counts). The talk reach
// (CT+0x168) is read as his JobWalkRange [A]. Signposts are not modelled. It returns
// the partner's walker and the cell he stands on.
task_find_talk_partner :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> (partner: int, cell: [2]int, ok: bool) {
	walker := &economy.pool.walkers[index]
	entry := &session.settlers[walker.settler]
	reach := needs_animation(&economy.needs, session, walker.settler).job_range_steps
	p := needs_profile(session, walker.settler)
	if !entry.has_partner && !profile_child(p) && !profile_baby(p) {
		if favourite, has := needs_favourite(&entry.needs); has && favourite < len(economy.walker_of_settler) {
			other_index := economy.walker_of_settler[favourite]
			if task_talk_candidate(economy, session, index, other_index, entry.player) {
				other := &economy.pool.walkers[other_index]
				ox, oy := walker_nearest_cell(other)
				if cell_steps(walker.x, walker.y, ox, oy) <= reach / max(economy.needs.config.favourite_reach_divisor, 1) {
					for n in cell_neighbours(ox, oy) {
						if n[0] == walker.x && n[1] == walker.y || !walk_grid_blocked(&economy.grid, n[0], n[1]) { return other_index, {ox, oy}, true }
					}
				}
			}
		}
	}
	best, best_distance := -1, max(int)
	best_cell: [2]int
	for _, i in economy.pool.walkers {
		if !task_talk_candidate(economy, session, index, i, entry.player) { continue }
		ox, oy := walker_nearest_cell(&economy.pool.walkers[i])
		if cell_steps(walker.x, walker.y, ox, oy) > reach { continue }
		distance := cell_distance(walker.x, walker.y, ox, oy)
		if distance < best_distance { best, best_distance, best_cell = i, distance, {ox, oy} }
	}
	return best, best_cell, best >= 0
}

// task_need_update runs an errand's walk and its timed stages.
task_need_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.needs.config
	entry := &session.settlers[walker.settler]
	settler := walker.settler
	// Look for spouse follows its target while walking (economy_orders.odin).
	if task.phase == .Need_Walk && task.need == .Search_Partner {
		task_search_partner_update(economy, session, index)
		return
	}
	#partial switch task.phase {
	case .Need_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			switch {
			case task.need == .Eat && task.need_ordered:
				// Eat!'s walk ended short: the search runs from where he stands [I].
				order_eat_arrived(economy, session, index)
			case task.need == .Eat && task.need_home:
				// The way home failed (task 23): the search for food (task 21 state 3).
				task_eat_away(economy, session, index)
			case task.need == .Sleep:
				// Task 32 failed: the nap where he is (task 24 state 4).
				task_nap_here(economy, session, index)
			case:
				task_need_fail(economy, session, index, task.need)
			}
			return
		}
		#partial switch task.need {
		case .Eat:
			if task.need_ordered {
				// Eat! reached the picked cell: the food search from there.
				order_eat_arrived(economy, session, index)
			} else if task.need_home {
				// Closed while he walked home: he does not go in (the search).
				if economy_house_closed(economy, task.need_house) {
					task_eat_away(economy, session, index)
					return
				}
				needs_arrive_home(config, &entry.needs, entry.has_partner)
				walker_go_inside(walker, task.need_house)
				// Task 23: one pantry unit, then the home visit; an empty pantry
				// sends him on to the search.
				if !needs_settler_eat(&economy.needs, session, economy.stocks[:], settler, true) {
					walker_go_outside(walker)
					task_eat_away(economy, session, index)
					return
				}
				task_need_act(walker, .Home_Stay, 0, config.home_stay_seconds)
			} else if task.need_resource >= 0 {
				task_need_act(walker, .Pick_Up, SLOT_PICK_UP, job_timing(economy, entry.jobs.job).pick_up_seconds)
			} else {
				// One good taken at the house's door (+2000), then the eat animation.
				stock := &economy.stocks[task.need_house]
				stock.promised_out[GOOD_FOOD] = max(stock.promised_out[GOOD_FOOD] - 1, 0)
				taken := stock_take(stock, GOOD_FOOD, 1)
				task.need_house = -1
				if taken != 1 { task_need_fail(economy, session, index, .Eat); return }
				needs_settler_eat(&economy.needs, session, economy.stocks[:], settler, false)
				task_need_act(walker, .Eating, SLOT_EAT, config.eat_seconds)
			}
		case .Sleep:
			if task.need_home && economy_house_closed(economy, task.need_house) {
				// Closed while he walked home: the nap where he is.
				task_nap_here(economy, session, index)
			} else if task.need_home {
				needs_arrive_home(config, &entry.needs, entry.has_partner)
				walker_go_inside(walker, task.need_house)
				task_need_act(walker, .Home_Stay, 0, config.home_stay_seconds)
			} else {
				task_nap_here(economy, session, index)
			}
		case .Pray:
			task_need_act(walker, .Praying, SLOT_PRAY, config.pray_seconds)
		case .Talk:
			cx, cy := task.need_cell[0], task.need_cell[1]
			task.need_direction = heading_direction(f32(map_cell_half_steps(cx, cy) - map_cell_half_steps(walker.x, walker.y)), f32(cy - walker.y))
			task.need_event = 0
			task_need_act(walker, .Talking, SLOT_SPEAK, needs_animation(&economy.needs, session, settler).talk_seconds)
		case .Equip:
			task_need_act(walker, .Taking, 0, config.housework_take_seconds)
		case .Step_Out:
			task_need_end(economy, session, index)
		case .Birth:
			// Task 46 state 2: inside the home, waiting for the spouse.
			if task.need_house < 0 || economy_house_closed(economy, task.need_house) {
				task_need_fail(economy, session, index, .Birth)
				return
			}
			walker_go_inside(walker, task.need_house)
			task_need_act(walker, .Birth_Home, 0, 0)
		case .Barracks:
			// Task 51: in through the door (a fallen or closed barracks takes
			// nobody).
			barracks := task.need_house
			if barracks < 0 || barracks >= len(session.workplaces) || session.workplaces[barracks].destroyed || economy_house_closed(economy, barracks) {
				task_need_fail(economy, session, index, .Barracks)
				return
			}
			walker_go_inside(walker, barracks)
			task_need_act(walker, .In_Barracks, 0, 0)
		case:
			task_need_end(economy, session, index)
		}
	case .Need_Act:
		task.timer -= seconds
		if task.need_stage == .Talking {
			if !task_talk_events(economy, session, index) { return }
		}
		if task.timer > 0 { return }
		#partial switch task.need_stage {
		case .Waiting:
			task_need_end(economy, session, index)
		case .Wait_Fail:
			task_need_fail(economy, session, index, task.need)
		case .Pick_Up:
			placement := task.need_resource
			good := -1
			if placement >= 0 && placement < len(economy.resources.claimed) {
				if economy.resources.claimed[placement] == i32(index) { economy.resources.claimed[placement] = -1 }
				// The bush steps down a stage (its event 2 successor).
				if taken, ok := resource_take(&economy.resources, placement); ok { good = taken }
			}
			task.need_resource = -1
			if good != GOOD_FOOD { task_need_fail(economy, session, index, .Eat); return }
			needs_settler_eat(&economy.needs, session, economy.stocks[:], settler, false)
			task_need_act(walker, .Eating, SLOT_EAT, config.eat_seconds)
		case .Taking:
			stock := &economy.stocks[task.need_house]
			good := needs_gear_good(task.need_gear)
			stock.promised_out[good] = max(stock.promised_out[good] - 1, 0)
			task.need_house = -1
			if stock_take(stock, good, 1) != 1 { task_need_fail(economy, session, index, .Equip); return }
			needs_gear_pickup(config, &entry.needs, task.need_gear)
			task_need_end(economy, session, index)
		case .Eating:
			task_need_end(economy, session, index)
		case .Home_Stay:
			needs_settler_home_visit(&economy.needs, session, economy.stocks[:], settler)
			task_need_end(economy, session, index)
		case .Napping:
			needs_sleep_outdoors(config, &entry.needs, needs_profile(session, settler))
			task_need_end(economy, session, index)
		case .Praying:
			if task.need_house >= 0 && task.need_house < len(economy.needs.site_value) {
				needs_pray(config, &entry.needs, economy.needs.site_value[task.need_house])
			}
			task_need_end(economy, session, index)
		case .Talking:
			task_need_end(economy, session, index)
		case .Frozen_Wait:
			task_need_end(economy, session, index)
		case .Birth_Home:
			task_birth_home(economy, session, index)
		case .Birth_Together:
			task_birth_done(economy, session, index)
		case .In_Barracks:
			task_barracks_stay(economy, session, index)
		case:
			task_need_end(economy, session, index)
		}
	}
}

// task_talk_events fires the talk's event-130 frames that the animation has
// reached; false when the partner had left his cell, which failed the talk.
@(private = "file")
task_talk_events :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	anim := needs_animation(&economy.needs, session, walker.settler)
	direction := clamp(task.need_direction, 0, 5)
	elapsed := task.action_seconds - task.timer
	for task.need_event < anim.talk_event_count[direction] && anim.talk_events[direction][task.need_event] <= elapsed + 1e-9 {
		task.need_event += 1
		partner := task.need_partner
		gone := partner < 0 || partner >= len(economy.pool.walkers)
		if !gone {
			other := &economy.pool.walkers[partner]
			ox, oy := walker_nearest_cell(other)
			gone = other.dead || session.settlers[other.settler].dead || ox != task.need_cell[0] || oy != task.need_cell[1]
		}
		// 0x452ce8: the partner is not on the target cell, the talk is broken off.
		if gone { task_need_fail(economy, session, index, .Talk); return false }
		needs_settler_talk_event(&economy.needs, session, walker.settler, economy.pool.walkers[partner].settler)
	}
	return true
}

// task_need_end closes an errand that succeeded. A worker or carrier goes back
// to his workplace and decides there; anyone else decides where he is, at
// the next step (inside a house: from the house).
task_need_end :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	task_need_release(economy, index)
	walker := &economy.pool.walkers[index]
	task := &walker.task
	task_need_clear(task)
	if task.workplace >= 0 && task.role != .Housekeeper {
		task_send_home(economy, session, index)
		return
	}
	if task.role == .Housekeeper && walker.hidden {
		task_wait_inside(walker, 0)
		return
	}
	walker_go_outside(walker)
	task.phase = .Idle
	task.timer = 0
}

// task_need_stop ends an errand without its gain or a failure (combat's Wake,
// a role change): he decides afresh.
task_need_stop :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	task_need_end(economy, session, index)
}

// task_need_fail is the failed-root-task handler (needs_failed_errand) for
// an errand that failed: message 0 after a failed meal, then the other social
// need, stepping out, a woman's random talk, or Waiting. A soldier in combat's
// idle cycle goes back to its selector instead.
task_need_fail :: proc(economy: ^Economy, session: ^Job_Session, index: int, failed: Need_Errand) {
	task_need_release(economy, index)
	walker := &economy.pool.walkers[index]
	task := &walker.task
	task_need_clear(task)
	settler := walker.settler
	entry := &session.settlers[settler]
	if walker.combat_idle || entry.dead || !entry.needs.tracked {
		walker_go_outside(walker)
		task.phase = .Idle
		task.timer = 0
		return
	}
	config := &economy.needs.config
	action := needs_failed_errand(config, &entry.needs, needs_profile(session, settler), failed, walker.hidden, needs_random(&task.rolls))
	if action.hungry { needs_note_hungry(&economy.needs, settler, &entry.needs) }
	#partial switch action.errand {
	case .Talk, .Pray, .Step_Out:
		task_need_start(economy, session, index, action.errand)
	case:
		task_need_wait(economy, session, index)
	}
}

// task_need_release gives back food promised at a store for an errand not yet
// there, a claimed bush, a tool's promise, and drops a housekeeper's errand.
task_need_release :: proc(economy: ^Economy, index: int) {
	task := &economy.pool.walkers[index].task
	if task.need_house >= 0 && task.need_house < len(economy.stocks) {
		stock := &economy.stocks[task.need_house]
		if task.need == .Eat && !task.need_home && task.phase == .Need_Walk {
			stock.promised_out[GOOD_FOOD] = max(stock.promised_out[GOOD_FOOD] - 1, 0)
		}
		if task.need == .Equip && (task.phase == .Need_Walk || task.need_stage == .Taking) {
			good := needs_gear_good(task.need_gear)
			stock.promised_out[good] = max(stock.promised_out[good] - 1, 0)
		}
	}
	if task.need_resource >= 0 && task.need_resource < len(economy.resources.claimed) && economy.resources.claimed[task.need_resource] == i32(index) {
		economy.resources.claimed[task.need_resource] = -1
	}
	task.need_resource = -1
	task.need_house = -1
	if task.housework.kind != .None { housework_cancel(economy, &task.housework) }
}

// task_need_idle drives a walker without a role (the unemployed, children,
// homeless women): his errands, and a needs decision when he has none.
task_need_idle :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	if !economy.needs.active { return }
	walker := &economy.pool.walkers[index]
	task := &walker.task
	if task.phase == .Need_Walk || task.phase == .Need_Act {
		task_need_update(economy, session, index, seconds)
		return
	}
	// A soldier in combat's idle cycle: its selector decides (combat.odin).
	if walker.combat_idle { return }
	task.timer -= seconds
	if task.timer > 0 { return }
	if !task_need_check(economy, session, index) { task_wait(task, TASK_RETRY_SECONDS) }
}

// task_housekeeper_decide is a housekeeper's boundary, inside her home or
// out: her own needs first, then housekeeping (task 36). A task 36 that
// fails (nothing to install, a full pantry, no source) runs the failed
// handler: inside she steps out; outdoors the social check, a 1-in-4 talk or
// Waiting.
task_housekeeper_decide :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	if task_need_check(economy, session, index) { return }
	settler := walker.settler
	if !economy.needs.active { task_wait_inside(walker, economy.needs.config.housework_retry_seconds); return }
	// A birth order comes before the random choice (task 36, economy_orders.odin).
	if task_birth_decide(economy, session, index) { return }
	work, ok := housework_begin(economy, session, settler, needs_random(&task.rolls), walker.x, walker.y, walker.hidden)
	if !ok {
		task_need_fail(economy, session, index, .Housekeep)
		return
	}
	task.housework = work
	if work.phase == .Home_First {
		task_send_to_house(economy, index, work.home, .Housework_Walk)
		return
	}
	task_send_to_house(economy, index, work.source, .Housework_Walk)
}

// task_housework_update walks her home first (task 37), to the source and
// home again.
task_housework_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.needs.config
	entry := &session.settlers[walker.settler]
	if walker.motion != .Standing { return }
	// A husband's food run for a birth ends in the birth, not in housework.
	birth_run_over :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
		task := &economy.pool.walkers[index].task
		housework_cancel(economy, &task.housework)
		task.carry = -1
		if !task_birth_help(economy, session, index) { task_birth_start(economy, session, index) }
	}
	for_birth := task.housework.for_birth
	if !walker.arrived {
		economy.counts.path_failures += 1
		if for_birth { birth_run_over(economy, session, index); return }
		housework_cancel(economy, &task.housework)
		task.carry = -1
		task_need_fail(economy, session, index, .Housekeep)
		return
	}
	switch task.housework.phase {
	case .Idle:
		if economy_house_closed(economy, task.workplace) { task_house_refused(economy, session, index); return }
		task_wait_inside(walker, 0)
	case .Home_First:
		// Task 32's arrival, then task 9's room check: a full pantry fails.
		// A closed home takes her not in: task 36 fails.
		if economy_house_closed(economy, task.housework.home) {
			task_need_fail(economy, session, index, .Housekeep)
			return
		}
		needs_arrive_home(config, &entry.needs, entry.has_partner)
		walker_go_inside(walker, task.housework.home)
		if !housework_find_source(economy, session, walker.settler, &task.housework, walker.x, walker.y) {
			task_need_fail(economy, session, index, .Housekeep)
			return
		}
		task_send_to_house(economy, index, task.housework.source, .Housework_Walk)
	case .To_Source:
		if !task_at_door(task, seconds, housework_take_seconds(config)) { return }
		if !housework_take(economy, &task.housework) {
			if for_birth { birth_run_over(economy, session, index); return }
			task_need_fail(economy, session, index, .Housekeep)
			return
		}
		task.carry = task.housework.good
		task_send_to_house(economy, index, task.housework.home, .Housework_Walk)
	case .To_Home:
		if task.action != TASK_ACTION_DOOR { needs_arrive_home(config, &entry.needs, entry.has_partner) }
		if !task_at_door(task, seconds, housework_put_seconds(config, &task.housework)) { return }
		housework_deliver(economy, &task.housework)
		task.carry = -1
		if for_birth { birth_run_over(economy, session, index); return }
		if economy_house_closed(economy, task.workplace) { task_house_refused(economy, session, index); return }
		task_wait_inside(walker, 0)
	}
}
