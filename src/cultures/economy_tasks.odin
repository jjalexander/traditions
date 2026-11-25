package cultures

// What the economy's walkers do, every sim step. Timed actions count down in
// seconds converted from the original's ticks (production.odin); an action that
// follows another starts with the remainder of the step, so a run of cycles
// takes exactly their summed duration. A settler's role follows from the place
// he holds in the job session:
//
// - **Gatherer**: a worker at a house whose product lies in the landscape (wood,
//   stone, clay, ore, gold, grain, berries; resources.odin). He looks for the
//   nearest resource within his trade's JobWalkRange of his house that gives
//   its product [M 11.10.4.4: outwards from the centre of his working area],
//   walks to it, works it (animation slot 2000; a tree falls, a stone cracks),
//   picks one good up (1002), carries it home, puts it down (1003) and adds
//   rate/10 tenths to the house (0x4572ac), then gains experience (0x4571af).
// - **Producer**: a worker at a workshop (a house with `Stock 0` raw-material
//   rows and a product). Inside, he runs the workshop cycle (production.odin):
//   one whole good of every raw material, cycle_seconds, then the rate's tenths
//   to the first outgoing row and experience (0x456fb5).
// - Neither starts while the product's row is full (stock >= capacity,
//   0x419b44) [I: where the original gates this is not traced]. Without a
//   carrier at his house, he carries products to the nearest storage building
//   himself, and a producer fetches missing raw materials himself
//   [M 11.10.4.2.1, 11.10.4.2.3]; a raw material he brings adds exactly one
//   good (0x457192).
// - **Workshop carrier**: fetches the raw materials the house lacks, from the
//   nearest storage building or workshop that has them, and takes its products
//   to the nearest storage building [M 11.10.5.3.1]. The barracks' carrier
//   fetches its soldiers' goods the same way [M 11.10.5.3.3].
// - **Storage carrier**: collects products from the workplaces round his
//   storage building, nearest first, and stores them there [M 11.10.5.3.2].
// - Carriers gain experience per delivery [A: the code read credits finished
//   cycles and gatherers' deliveries; nothing else was traced to 0x45b6f8].
//
// Everyone carries one good at a time, carriers included. Goods on their way
// are promised at both ends (economy.odin), so carriers never chase the same
// good [A]. Huntsmen and fishermen (animals and fish), the shepherd (sheep) and
// equipment are not modelled.

// How long a walker who found nothing to do waits before looking again [A],
// and how long anyone takes to put a good into a house or take one out at its
// door (measured, HOUSE_PUT_DOWN_TICKS and HOUSE_PICK_UP_TICKS).
TASK_RETRY_SECONDS :: 2.0
TASK_UNLOAD_SECONDS :: HOUSE_PUT_DOWN_TICKS * ORIGINAL_TICK_SECONDS
TASK_TAKE_OUT_SECONDS :: HOUSE_PICK_UP_TICKS * ORIGINAL_TICK_SECONDS
// task.action while a good passes through a house's door: no creature slot, so
// no animation plays, as in the original.
TASK_ACTION_DOOR :: 1
// Resources a gatherer could not reach, remembered so he looks elsewhere.
TASK_UNREACHABLE_MEMORY :: 4

Walker_Role :: enum u8 {
	None,
	Gatherer,
	Producer,
	Workshop_Carrier,
	Storage_Carrier,
	// A woman keeping her home (task 36; needs_housekeeping.odin).
	Housekeeper,
}

Task_Phase :: enum u8 {
	Idle,
	// Walking to his workplace's door.
	Going_Home,
	// Putting down at the door what he brought home (timer).
	Unloading,
	// In his workplace, deciding what to do next or waiting (timer).
	Inside,
	// One workshop cycle (timer).
	Producing,
	To_Resource,
	// Working a resource, waiting for it to land, or picking up its good (timer).
	At_Resource,
	// Walking to a house to fetch a good, then on to the delivery house.
	To_Source,
	To_Delivery,
	// A need errand (economy_needs.odin): walking to it, then doing it (timer).
	Need_Walk,
	Need_Act,
	// A housekeeper's fetch and return (Walker_Task.housework).
	Housework_Walk,
}

Walker_Task :: struct {
	role:      Walker_Role,
	workplace: int,
	phase:     Task_Phase,
	// Seconds left in the phase; at or below 0 it holds the remainder of the
	// step it ran out in.
	timer:     f64,
	// The creature slot the walker plays now (SLOT_WORK, SLOT_PICK_UP,
	// SLOT_PUT_DOWN, SLOT_HOUSEWORK; 0 for none) and its length.
	action:         int,
	action_seconds: f64,
	// The good in his hands, -1 for none.
	carry:     int,
	// The good being fetched, the house it comes from and the house it goes to.
	good:      int,
	source:    int,
	delivery:  int,
	resource:  int,
	unreachable: [TASK_UNREACHABLE_MEMORY]int,
	unreachable_next: int,
	// Pieces of work finished in this role (cycles, deliveries).
	work_done: int,
	// The need errand under way (economy_needs.odin): what, the house it goes to
	// (-1 for none), the walker he talks to, and whether it is his home.
	need:         Need_Errand,
	need_house:   int,
	need_partner: int,
	need_home:    bool,
	// Its stage once there; a talk's partner cell, facing and next event; the
	// item an Equip fetches; the bush or food pile a meal is picked from (-1).
	need_stage:     Need_Stage,
	need_cell:      [2]int,
	need_direction: int,
	need_event:     int,
	need_gear:      Gear,
	need_resource:  int,
	// A housekeeper's errand (needs_housekeeping.odin), and her rolls.
	housework:    Housework,
	rolls:        u32,
}

Economy_Counts :: struct {
	// Goods picked up in the landscape.
	gathered:  [GOOD_TYPES]int,
	// Tenths added to houses by gatherers' deliveries and workshop cycles.
	produced:  [GOOD_TYPES]int,
	// Goods put into storage buildings, and into workshops' incoming stores.
	stored:    [GOOD_TYPES]int,
	supplied:  [GOOD_TYPES]int,
	// Gatherers' deliveries home and finished workshop cycles.
	deliveries: int,
	cycles:     int,
	trips:      int,
	path_failures: int,
	certificates:  int,
}

// house_gathers_from_land: a house whose product a gatherer finds lying in the
// landscape or working a source there, and which takes no raw materials.
house_gathers_from_land :: proc(economy: ^Economy, workplace: int) -> (good: int, ok: bool) {
	stock := &economy.stocks[workplace]
	if stock.storage || stock.incoming != {} { return -1, false }
	good = house_product(stock)
	if good >= 0 && economy.gatherable[good] { return good, true }
	return -1, false
}

// house_product is the house's first outgoing row's good (0x419e60), -1 for
// none.
house_product :: proc(stock: ^House_Stock) -> int {
	for good in 0 ..< GOOD_TYPES { if good in stock.outgoing { return good } }
	return -1
}

// walker_role reads what the settler does from his place in the session.
walker_role :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, settler: int) -> (Walker_Role, int) {
	entry := &session.settlers[settler]
	// A woman with a home keeps it (0x457bb2), once the needs run.
	if economy.needs.active && entry.slot != .Worker && entry.slot != .Carrier && housework_keeper(session, settler) && entry.home < len(economy.stocks) {
		return .Housekeeper, entry.home
	}
	if entry.workplace < 0 || entry.workplace >= len(economy.stocks) { return .None, -1 }
	stock := &economy.stocks[entry.workplace]
	#partial switch entry.slot {
	case .Carrier:
		return .Workshop_Carrier, entry.workplace
	case .Worker:
		if stock.storage {
			if job_is_carrier(&session.book, entry.jobs.job) { return .Storage_Carrier, entry.workplace }
			return .None, -1
		}
		// The barracks lists the carrier as its own inhabitant.
		if job_is_carrier(&session.book, entry.jobs.job) && stock.incoming != {} { return .Workshop_Carrier, entry.workplace }
		if _, gathers := house_gathers_from_land(economy, entry.workplace); gathers {
			if job_gathers_by_hunting(entry.jobs.job) { return .None, -1 }
			return .Gatherer, entry.workplace
		}
		if stock.incoming != {} && stock.outgoing != {} { return .Producer, entry.workplace }
	}
	return .None, -1
}

// job_gathers_by_hunting: the huntsman and the fisherman, whose food and pelts
// come from animals and fish, which the economy does not model.
job_gathers_by_hunting :: proc(job: int) -> bool {
	switch job {
	case 56, 12, 54, 13: return true
	}
	return false
}

@(private = "file")
house_has_carrier :: proc(session: ^Job_Session, workplace: int) -> bool {
	return session.workplaces[workplace].carriers > 0
}

// walker_go_inside hides him in a house; walker_go_outside brings him out.
walker_go_inside :: proc(walker: ^Walker, house: int) {
	walker.hidden = true
	walker.inside = house
}

walker_go_outside :: proc(walker: ^Walker) {
	walker.hidden = false
	walker.inside = -1
}

task_send_to_house :: proc(economy: ^Economy, index, workplace: int, phase: Task_Phase) {
	walker := &economy.pool.walkers[index]
	walker_go_outside(walker)
	walker.task.phase = phase
	walker.task.action = 0
	walker.task.timer = 0
	door := economy.doors[workplace]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
}

// task_send_home sends him back to his workplace (a housekeeper to her home).
// A closed house (economy_house_closed: fallen, or below the forced exit) takes
// nobody in, so he does not go: task_house_refused.
task_send_home :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	workplace := economy.pool.walkers[index].task.workplace
	if economy_house_closed(economy, workplace) {
		task_house_refused(economy, session, index)
		return
	}
	task_send_to_house(economy, index, workplace, .Going_Home)
}

// task_house_refused: his workplace (or home) is closed. Outdoors, he takes
// the failure path of a task that could not go in: with the needs running the
// boundary decision first (eat, sleep, talk, pray), else the failed work's
// handler (needs_failed_errand: the social check, a woman's talk, or Waiting,
// after which he tries again); without the needs he waits and tries again.
task_house_refused :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	walker_stop(&economy.pool, index)
	walker_go_outside(walker)
	task.action = 0
	if economy.needs.active && session != nil && walker.settler >= 0 && walker.settler < len(session.settlers) {
		if task_need_check(economy, session, index) { return }
		task_need_fail(economy, session, index, task.role == .Housekeeper ? .Housekeep : .Work)
		return
	}
	task.phase = .Idle
	task.timer = TASK_RETRY_SECONDS
}

// task_at_door times a good passing through a house's door: the step he
// arrives in starts the wait, and it reports true once the wait is over.
task_at_door :: proc(task: ^Walker_Task, seconds, door_seconds: f64) -> bool {
	if task.action != TASK_ACTION_DOOR {
		task.action = TASK_ACTION_DOOR
		task.action_seconds = door_seconds
		task_wait(task, door_seconds)
		return false
	}
	task.timer -= seconds
	return task.timer <= 0
}

// task_wait sets the next timed phase, after the remainder of the last one.
task_wait :: proc(task: ^Walker_Task, seconds: f64) {
	task.timer = min(task.timer, 0) + seconds
}

task_wait_inside :: proc(walker: ^Walker, seconds: f64) {
	walker.task.phase = .Inside
	walker.task.action = 0
	task_wait(&walker.task, seconds)
	walker_go_inside(walker, walker.task.workplace)
}

task_play :: proc(task: ^Walker_Task, slot: int, seconds: f64) {
	task.action = slot
	task.action_seconds = seconds
	task_wait(task, seconds)
}

// task_release gives back whatever the walker had claimed or promised.
task_release :: proc(economy: ^Economy, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	if task.resource >= 0 && task.resource < len(economy.resources.claimed) && economy.resources.claimed[task.resource] == i32(index) {
		economy.resources.claimed[task.resource] = -1
	}
	task.resource = -1
	if task.good >= 0 {
		// A fetch not yet picked up holds the good at the source; one on its way
		// holds room at the delivery house.
		if task.phase == .To_Source && task.source >= 0 {
			economy.stocks[task.source].promised_out[task.good] = max(economy.stocks[task.source].promised_out[task.good] - 1, 0)
		}
		if task.delivery >= 0 && (task.phase == .To_Source || task.phase == .To_Delivery) {
			economy.stocks[task.delivery].promised_in[task.good] = max(economy.stocks[task.delivery].promised_in[task.good] - 1, 0)
		}
	}
	task.good = -1
	task.source = -1
	task.delivery = -1
	task_need_release(economy, index)
}

// nearest_storage_with_room is the player's nearest storage building that takes
// another good of this kind, -1 for none.
nearest_storage_with_room :: proc(economy: ^Economy, session: ^Job_Session, player, good, from_x, from_y: int) -> int {
	best, best_distance := -1, max(int)
	for &place, i in session.workplaces {
		if place.player != player || !economy.stocks[i].storage || stock_room(&economy.stocks[i], good) <= 0 { continue }
		door := economy.doors[i]
		distance := cell_distance(from_x, from_y, door[0], door[1])
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// nearest_supply is the player's nearest house other than `except` that can give
// a good: a storage building, or a workplace whose outgoing store holds it.
nearest_supply :: proc(economy: ^Economy, session: ^Job_Session, player, good, except, from_x, from_y: int) -> int {
	best, best_distance := -1, max(int)
	for &place, i in session.workplaces {
		if i == except || place.player != player { continue }
		stock := &economy.stocks[i]
		if !stock.storage && good not_in stock.outgoing { continue }
		if stock_available(stock, good) <= 0 { continue }
		door := economy.doors[i]
		distance := cell_distance(from_x, from_y, door[0], door[1])
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// task_begin_fetch promises a good at the source and room at the delivery house
// and sends the walker to the source.
@(private = "file")
task_begin_fetch :: proc(economy: ^Economy, index, good, source, delivery: int) {
	walker := &economy.pool.walkers[index]
	walker.task.good = good
	walker.task.source = source
	walker.task.delivery = delivery
	economy.stocks[source].promised_out[good] += 1
	economy.stocks[delivery].promised_in[good] += 1
	task_send_to_house(economy, index, source, .To_Source)
}

// task_begin_delivery takes a good out of the walker's own house and carries it
// to the delivery house.
@(private = "file")
task_begin_delivery :: proc(economy: ^Economy, index, good, delivery: int) {
	walker := &economy.pool.walkers[index]
	if stock_take(&economy.stocks[walker.task.workplace], good, 1) != 1 { return }
	walker.task.carry = good
	walker.task.good = good
	walker.task.source = -1
	walker.task.delivery = delivery
	economy.stocks[delivery].promised_in[good] += 1
	task_send_to_house(economy, index, delivery, .To_Delivery)
}

@(private = "file")
task_remember_unreachable :: proc(task: ^Walker_Task, placement: int) {
	task.unreachable[task.unreachable_next] = placement
	task.unreachable_next = (task.unreachable_next + 1) % TASK_UNREACHABLE_MEMORY
}

// nearest_resource is the nearest unclaimed placement within `range` cell steps
// of the centre that gives the good, -1 for none.
nearest_resource :: proc(economy: ^Economy, task: ^Walker_Task, good, centre_x, centre_y, range: int) -> int {
	field := &economy.resources
	best, best_distance := -1, max(int)
	for i in economy.resource_list {
		if field.claimed[i] >= 0 { continue }
		element := field.element[i]
		if element < 0 || field.timer[i] > 0 { continue }
		if int(field.lies_as[element]) != good && int(field.yields[element]) != good { continue }
		x, y := int(field.x[i]), int(field.y[i])
		if cell_steps(centre_x, centre_y, x, y) > range { continue }
		distance := cell_distance(centre_x, centre_y, x, y)
		if distance >= best_distance { continue }
		skip := false
		for u in task.unreachable { if u == i { skip = true } }
		if skip { continue }
		best, best_distance = i, distance
	}
	return best
}

// task_credit_work gives the settler a finished piece of work's experience
// (job_session_work_done, 0x45b6f8).
@(private = "file")
task_credit_work :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	walker.task.work_done += 1
	if job_session_work_done(session, walker.settler) == .Certificate { economy.counts.certificates += 1 }
	// The cycle's food, sleep, conversation and religion cost (0x45b872).
	needs_charge_work(&economy.needs, session, walker.settler)
}

// task_rate is the walker's production rate at his workplace (production.odin).
@(private = "file")
task_rate :: proc(session: ^Job_Session, houses: ^House_Set, settler, workplace: int) -> int {
	definition := &houses.houses[session.workplaces[workplace].house]
	return production_rate(definition, job_has_master_bonus(&session.book, session.settlers[settler].jobs.job))
}

// update_walker_task runs one walker's task for `seconds` (one sim step).
update_walker_task :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, landscape: ^Landscape_Set, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	if walker.ordered || walker.fighting || walker.dead { return }
	role, workplace := walker_role(economy, session, houses, walker.settler)
	if role != task.role || workplace != task.workplace {
		task_release(economy, index)
		walker_stop(&economy.pool, index)
		walker_go_outside(walker)
		carry := task.carry
		task^ = Walker_Task{role = role, workplace = workplace, carry = carry, good = -1, source = -1, delivery = -1, resource = -1, need_house = -1, need_partner = -1, need_resource = -1, rolls = u32(index) + 1}
		for &u in task.unreachable { u = -1 }
		if role == .None { task.phase = .Idle; return }
		task_send_home(economy, session, index)
		return
	}
	if role == .None {
		// Without a role he still eats, sleeps and talks (economy_needs.odin).
		task_need_idle(economy, session, index, seconds)
		return
	}
	if task.phase == .Need_Walk || task.phase == .Need_Act {
		task_need_update(economy, session, index, seconds)
		return
	}
	if task.phase == .Housework_Walk {
		task_housework_update(economy, session, index, seconds)
		return
	}
	settler := walker.settler
	player := session.settlers[settler].player
	timing := job_timing(economy, session.settlers[settler].jobs.job)
	switch task.phase {
	case .Idle:
		// Waiting outside after a failed walk home, then trying again; a
		// housekeeper decides where she is (task 36 starts from anywhere).
		task.timer -= seconds
		if task.timer > 0 { return }
		if task.role == .Housekeeper { task_housekeeper_decide(economy, session, index); return }
		task_send_home(economy, session, index)
	case .Going_Home:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task.phase = .Idle
			task.timer = TASK_RETRY_SECONDS
			return
		}
		// Closed while he walked there: he does not go in.
		if economy_house_closed(economy, workplace) {
			task_house_refused(economy, session, index)
			return
		}
		if task.carry < 0 {
			task_wait_inside(walker, 0)
			task_decide(economy, session, houses, index, player, timing)
			return
		}
		task.phase = .Unloading
		task_play(task, SLOT_PUT_DOWN, task.role == .Gatherer ? timing.put_down_seconds : TASK_UNLOAD_SECONDS)
	case .Unloading:
		task.timer -= seconds
		if task.timer > 0 { return }
		stock := &economy.stocks[workplace]
		good := task.carry
		if task.role == .Gatherer && good == house_product(stock) {
			// A gatherer's own product adds rate/10 tenths, unclamped (0x4572ac).
			tenths := production_tenths(task_rate(session, houses, settler, workplace))
			stock_add_tenths(stock, good, tenths)
			economy.counts.produced[good] += tenths
			economy.counts.deliveries += 1
			task.carry = -1
			task_credit_work(economy, session, index)
		} else if stock_add(stock, good, 1) == 1 {
			task.carry = -1
		} else if target := nearest_storage_with_room(economy, session, player, good, walker.x, walker.y); target >= 0 {
			// What does not fit goes on to a storage building.
			task.good = good
			task.delivery = target
			economy.stocks[target].promised_in[good] += 1
			task_send_to_house(economy, index, target, .To_Delivery)
			return
		}
		task_wait_inside(walker, 0)
		task_decide(economy, session, houses, index, player, timing)
	case .Inside:
		task.timer -= seconds
		if task.timer > 0 { return }
		task_decide(economy, session, houses, index, player, timing)
	case .Producing:
		task.timer -= seconds
		if task.timer > 0 { return }
		stock := &economy.stocks[workplace]
		if product := house_product(stock); product >= 0 {
			tenths := production_tenths(task_rate(session, houses, settler, workplace))
			stock_add_tenths(stock, product, tenths)
			economy.counts.produced[product] += tenths
		}
		economy.counts.cycles += 1
		task_credit_work(economy, session, index)
		// The next cycle starts in the same step, with this one's remainder.
		task_wait_inside(walker, 0)
		task_decide(economy, session, houses, index, player, timing)
	case .To_Resource:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_remember_unreachable(task, task.resource)
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		good, needs_work := resource_good(&economy.resources, task.resource)
		if good < 0 {
			// Someone else emptied it on the way.
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		task.phase = .At_Resource
		if needs_work { task_play(task, SLOT_WORK, timing.work_seconds) } else { task_play(task, SLOT_PICK_UP, timing.pick_up_seconds) }
	case .At_Resource:
		task.timer -= seconds
		if task.timer > 0 { return }
		field := &economy.resources
		placement := task.resource
		good, needs_work := resource_good(field, placement)
		if needs_work {
			// Worked: a tree falls and lands before its wood can be picked up; a
			// cracked stone lies at once.
			resource_work(field, landscape, placement)
			good, _ = resource_good(field, placement)
			if good < 0 && field.timer[placement] > 0 {
				task.action = 0
				task_wait(task, f64(field.timer[placement]))
				return
			}
		}
		if good < 0 {
			if field.timer[placement] > 0 { task.timer = f64(field.timer[placement]); return }
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		if task.action != SLOT_PICK_UP {
			task_play(task, SLOT_PICK_UP, timing.pick_up_seconds)
			if task.timer > 0 { return }
		}
		if taken, ok := resource_take(field, placement); ok {
			task.carry = taken
			economy.counts.gathered[taken] += 1
			economy.counts.trips += 1
		}
		task_release(economy, index)
		task_send_home(economy, session, index)
	case .To_Source:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		if !task_at_door(task, seconds, TASK_TAKE_OUT_SECONDS) { return }
		source := &economy.stocks[task.source]
		source.promised_out[task.good] = max(source.promised_out[task.good] - 1, 0)
		if stock_take(source, task.good, 1) != 1 {
			economy.stocks[task.delivery].promised_in[task.good] = max(economy.stocks[task.delivery].promised_in[task.good] - 1, 0)
			task.good = -1
			task_send_home(economy, session, index)
			return
		}
		task.carry = task.good
		task.source = -1
		task_send_to_house(economy, index, task.delivery, .To_Delivery)
	case .To_Delivery:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		if !task_at_door(task, seconds, TASK_UNLOAD_SECONDS) { return }
		target := &economy.stocks[task.delivery]
		target.promised_in[task.good] = max(target.promised_in[task.good] - 1, 0)
		if stock_add(target, task.carry, 1) == 1 {
			if target.storage { economy.counts.stored[task.carry] += 1 } else { economy.counts.supplied[task.carry] += 1 }
			task.carry = -1
			if task.role == .Workshop_Carrier || task.role == .Storage_Carrier { task_credit_work(economy, session, index) }
		}
		task.good = -1
		task.delivery = -1
		economy.counts.trips += 1
		// What did not fit goes home with him and on from there.
		task_send_home(economy, session, index)
	case .Need_Walk, .Need_Act, .Housework_Walk:
		// Handled above.
	}
}

// task_decide picks a walker's next errand while he is in his house.
@(private = "file")
task_decide :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, index, player: int, timing: Walker_Timing) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	workplace := task.workplace
	stock := &economy.stocks[workplace]
	door := economy.doors[workplace]
	// Between tasks his needs come first (0x45a4e4): eat, sleep, talk or pray,
	// and the religion gate on work.
	if task.role != .Housekeeper && task_need_check(economy, session, index) { return }
	switch task.role {
	case .Housekeeper:
		task_housekeeper_decide(economy, session, index)
	case .None:
	case .Gatherer:
		good, _ := house_gathers_from_land(economy, workplace)
		if stock_full(stock, good) {
			if !house_has_carrier(session, workplace) {
				if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
					task_begin_delivery(economy, index, good, target)
					return
				}
			}
			task_wait_inside(walker, TASK_RETRY_SECONDS)
			return
		}
		placement := nearest_resource(economy, task, good, door[0], door[1], timing.search_steps)
		if placement < 0 { task_wait_inside(walker, TASK_RETRY_SECONDS); return }
		economy.resources.claimed[placement] = i32(index)
		task.resource = placement
		task.phase = .To_Resource
		task.action = 0
		walker_go_outside(walker)
		walker_send(&economy.pool, index, Path_Goal{x = int(economy.resources.x[placement]), y = int(economy.resources.y[placement]), accept_adjacent = true})
	case .Producer:
		product := house_product(stock)
		missing := -1
		for good in 0 ..< GOOD_TYPES {
			if good in stock.incoming && stock_units(stock, good) < 1 { missing = good; break }
		}
		if product >= 0 && !stock_full(stock, product) && missing < 0 {
			// One whole good of every raw material (0x45473f).
			for good in 0 ..< GOOD_TYPES { if good in stock.incoming { stock_take(stock, good, 1) } }
			task.phase = .Producing
			task_play(task, SLOT_HOUSEWORK, timing.cycle_seconds)
			walker_go_inside(walker, workplace)
			return
		}
		if !house_has_carrier(session, workplace) {
			if product >= 0 && stock_full(stock, product) {
				if target := nearest_storage_with_room(economy, session, player, product, door[0], door[1]); target >= 0 {
					task_begin_delivery(economy, index, product, target)
					return
				}
			}
			if missing >= 0 && stock_room(stock, missing) > 0 {
				if source := nearest_supply(economy, session, player, missing, workplace, door[0], door[1]); source >= 0 {
					task_begin_fetch(economy, index, missing, source, workplace)
					return
				}
			}
		}
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	case .Workshop_Carrier:
		// An empty raw-material store first, then the products, then topping up.
		for pass in 0 ..< 2 {
			for good in 0 ..< GOOD_TYPES {
				if good not_in stock.incoming || stock_room(stock, good) <= 0 { continue }
				if pass == 0 && stock_units(stock, good) + stock.promised_in[good] > 0 { continue }
				if source := nearest_supply(economy, session, player, good, workplace, door[0], door[1]); source >= 0 {
					task_begin_fetch(economy, index, good, source, workplace)
					return
				}
			}
			if pass == 0 {
				for good in 0 ..< GOOD_TYPES {
					if good not_in stock.outgoing || stock_available(stock, good) <= 0 { continue }
					if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
						task_begin_delivery(economy, index, good, target)
						return
					}
				}
			}
		}
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	case .Storage_Carrier:
		best, best_good, best_distance := -1, -1, max(int)
		for &place, i in session.workplaces {
			if place.player != player || i == workplace { continue }
			other := &economy.stocks[i]
			if other.storage || other.outgoing == {} { continue }
			other_door := economy.doors[i]
			if cell_steps(door[0], door[1], other_door[0], other_door[1]) > timing.search_steps { continue }
			distance := cell_distance(door[0], door[1], other_door[0], other_door[1])
			if distance >= best_distance { continue }
			for good in 0 ..< GOOD_TYPES {
				if good not_in other.outgoing || stock_available(other, good) <= 0 || stock_room(stock, good) <= 0 { continue }
				best, best_good, best_distance = i, good, distance
				break
			}
		}
		if best >= 0 {
			task_begin_fetch(economy, index, best_good, best, workplace)
			return
		}
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	}
}
