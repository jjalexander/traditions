package cultures

// The walkers' need errands and housekeeping (docs/NEEDS.md), run from
// economy_tasks.odin once Economy.needs.active is set (the game sets it; a bare
// economy, as in the economy tests, keeps its walkers working as before).
//
// - At a task boundary (task_decide; every TASK_RETRY_SECONDS for a walker
//   without a role) needs_decide picks, in the original's order (0x45a4e4):
//   eat below 2500, sleep below 2500, an urgent talk or prayer, else work; at
//   work boundaries the below-60 social check follows (needs_after_task). A
//   running errand is never broken off (SPEC R11).
// - Eat (task 21): the home pantry if it holds a unit (+5000, task 23), else
//   the nearest store or producer's outgoing row holding food (+2000, task
//   22); the eat animation (53 ticks) at the door. Berry bushes are not used
//   yet. With no food anywhere he does not work: he tries again after a pause
//   (the original retries at each decision).
// - Sleep (task 24): home if he has one (walk home, conversation full if
//   married, 0x416732; then task 35 inside), else a nap where he stands
//   (+1000, 325 ticks; soldiers +10000, scouts +5000).
// - Pray (task 29 param 1): the nearest house whose element has
//   MotivateReligion > 0 (temple, headquarters, graveyard); the prayer
//   animation (309 ticks), +3 x its value. A lit home fire is not a prayer
//   site: it gives religion on each visit home (0x457f42).
// - Talk (task 29 param 0): the nearest settler of his player out of doors;
//   social_speak, +20 to each (0x45b441, 0x45b6b3).
// - Afterwards he goes back to his workplace (or home) and decides afresh: the
//   original restarts from the decision, not mid-trip.

// task_need_check runs the needs decision at a boundary; true when it started
// an errand or a wait, so the walker does not work now.
task_need_check :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	needs := &economy.needs
	if !needs.active { return false }
	walker := &economy.pool.walkers[index]
	settler := walker.settler
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.dead || !entry.needs.tracked { return false }
	p := needs_profile(session, settler)
	d := needs_decide(&needs.config, &entry.needs, p, entry.workplace >= 0)
	#partial switch d.errand {
	case .Eat, .Sleep, .Talk, .Pray:
		if task_need_start(economy, session, index, d.errand) { return true }
		gate, _ := needs_work_gate(&needs.config, &entry.needs, p)
		// Hungry with no food, or below the urgent social line with nowhere to
		// go: he does not work (0x45ac43), and tries again later.
		if d.errand == .Eat || gate == .Blocked {
			task_need_pause(economy, index)
			return true
		}
	case .Work, .Housekeep:
		if after := needs_after_task(&needs.config, &entry.needs, p); after != .None {
			return task_need_start(economy, session, index, after)
		}
	}
	return false
}

// task_need_pause waits before the next decision: inside his house, or where
// he stands without one.
@(private = "file")
task_need_pause :: proc(economy: ^Economy, index: int) {
	walker := &economy.pool.walkers[index]
	if walker.task.workplace >= 0 {
		task_wait_inside(walker, TASK_RETRY_SECONDS)
		return
	}
	walker.task.phase = .Idle
	walker.task.action = 0
	task_wait(&walker.task, TASK_RETRY_SECONDS)
}

// task_need_start sends the walker on an errand; false when it has no target.
task_need_start :: proc(economy: ^Economy, session: ^Job_Session, index: int, errand: Need_Errand) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	settler := walker.settler
	entry := &session.settlers[settler]
	config := &economy.needs.config
	target := -1
	home := false
	#partial switch errand {
	case .Eat:
		if pantry, ok := needs_home_pantry(session, economy.stocks[:], settler); ok && entry.home < len(economy.doors) && stock_units(pantry, GOOD_FOOD) > 0 {
			target, home = entry.home, true
		} else {
			target = nearest_supply(economy, session, entry.player, GOOD_FOOD, -1, walker.x, walker.y)
			if target < 0 { return false }
			economy.stocks[target].promised_out[GOOD_FOOD] += 1
		}
	case .Sleep:
		if entry.has_home && entry.home >= 0 && entry.home < len(economy.doors) {
			target, home = entry.home, true
		} else {
			// No home: a nap where he stands (task 24 state 4).
			task.need, task.need_house, task.need_home = .Sleep, -1, false
			walker_stop(&economy.pool, index)
			walker.hidden = false
			task.phase = .Need_Act
			task.timer = 0
			task_play(task, SLOT_NAP, config.nap_seconds)
			return true
		}
	case .Pray:
		target = nearest_prayer_site(economy, walker.x, walker.y)
		if target < 0 { return false }
	case .Talk:
		partner := nearest_talk_partner(economy, session, index)
		if partner < 0 { return false }
		other := &economy.pool.walkers[partner]
		task.need, task.need_house, task.need_partner, task.need_home = .Talk, -1, partner, false
		walker.hidden = false
		task.phase = .Need_Walk
		task.action = 0
		task.timer = 0
		walker_send(&economy.pool, index, Path_Goal{x = other.x, y = other.y, accept_adjacent = true})
		return true
	case:
		return false
	}
	task.need, task.need_house, task.need_home = errand, target, home
	task_send_to_house(economy, index, target, .Need_Walk)
	return true
}

// nearest_prayer_site is the nearest house whose element has MotivateReligion
// (any player's), -1 for none.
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

// nearest_talk_partner is the nearest walker of his player who is out of
// doors, alive and not fighting (0x45627a), -1 for none.
nearest_talk_partner :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> int {
	walker := &economy.pool.walkers[index]
	player := session.settlers[walker.settler].player
	best, best_distance := -1, max(int)
	for &other, i in economy.pool.walkers {
		if i == index || other.hidden || other.dead || other.fighting { continue }
		if other.settler < 0 || other.settler >= len(session.settlers) { continue }
		entry := &session.settlers[other.settler]
		if entry.dead || entry.player != player || !entry.needs.tracked { continue }
		distance := cell_distance(walker.x, walker.y, other.x, other.y)
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// task_need_update runs an errand's walk and its timed action.
task_need_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.needs.config
	entry := &session.settlers[walker.settler]
	switch task.phase {
	case .Need_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_need_end(economy, index)
			return
		}
		#partial switch task.need {
		case .Eat:
			if !task.need_home {
				// One good taken at the store's or producer's door.
				stock := &economy.stocks[task.need_house]
				stock.promised_out[GOOD_FOOD] = max(stock.promised_out[GOOD_FOOD] - 1, 0)
				taken := stock_take(stock, GOOD_FOOD, 1)
				task.need_house = -1
				if taken != 1 { task_need_end(economy, index); return }
			}
			task_play(task, SLOT_EAT, config.eat_seconds)
		case .Sleep:
			needs_arrive_home(config, &entry.needs, entry.has_partner)
			walker.hidden = true
			task.action = 0
			task_wait(task, config.home_stay_seconds)
		case .Pray:
			task_play(task, SLOT_PRAY, config.pray_seconds)
		case .Talk:
			task_play(task, SLOT_SPEAK, config.talk_seconds)
		case:
			task_need_end(economy, index)
			return
		}
		task.phase = .Need_Act
	case .Need_Act:
		task.timer -= seconds
		if task.timer > 0 { return }
		#partial switch task.need {
		case .Eat:
			needs_settler_eat(&economy.needs, session, economy.stocks[:], walker.settler, task.need_home)
		case .Sleep:
			if task.need_home {
				needs_settler_home_visit(&economy.needs, session, economy.stocks[:], walker.settler, task_spouse_home(economy, session, walker.settler))
			} else {
				needs_sleep_outdoors(config, &entry.needs, needs_profile(session, walker.settler))
			}
		case .Pray:
			if task.need_house >= 0 && task.need_house < len(economy.needs.site_value) {
				needs_pray(config, &entry.needs, economy.needs.site_value[task.need_house])
			}
		case .Talk:
			needs_talk(config, &entry.needs)
			if task.need_partner >= 0 && task.need_partner < len(economy.pool.walkers) {
				partner := &session.settlers[economy.pool.walkers[task.need_partner].settler]
				if !partner.dead && partner.needs.tracked { needs_talk(config, &partner.needs) }
			}
		}
		task_need_end(economy, index)
	case .Idle, .Going_Home, .Unloading, .Inside, .Producing, .To_Resource, .At_Resource, .To_Source, .To_Delivery, .Housework_Walk:
	}
}

// task_spouse_home: his partner is inside their home now.
@(private = "file")
task_spouse_home :: proc(economy: ^Economy, session: ^Job_Session, settler: int) -> bool {
	entry := &session.settlers[settler]
	if !entry.has_partner || entry.partner < 0 || entry.partner >= len(economy.walker_of_settler) { return false }
	partner := economy.walker_of_settler[entry.partner]
	if partner < 0 { return false }
	other := &economy.pool.walkers[partner]
	if !other.hidden || other.dead || !entry.has_home { return false }
	door := economy.doors[entry.home]
	return other.x == door[0] && other.y == door[1]
}

// task_need_end closes an errand and sends him back to his workplace (or
// home), or leaves him where he is without one.
task_need_end :: proc(economy: ^Economy, index: int) {
	task_need_release(economy, index)
	walker := &economy.pool.walkers[index]
	task := &walker.task
	task.need = .None
	task.need_home = false
	task.need_partner = -1
	task.action = 0
	if task.workplace >= 0 {
		task_send_home(economy, index)
		return
	}
	walker.hidden = false
	task.phase = .Idle
	task.timer = 0
}

// task_need_release gives back food promised at a store for an errand not yet
// there, and drops a housekeeper's errand.
task_need_release :: proc(economy: ^Economy, index: int) {
	task := &economy.pool.walkers[index].task
	if task.need == .Eat && !task.need_home && task.phase == .Need_Walk && task.need_house >= 0 && task.need_house < len(economy.stocks) {
		stock := &economy.stocks[task.need_house]
		stock.promised_out[GOOD_FOOD] = max(stock.promised_out[GOOD_FOOD] - 1, 0)
	}
	task.need_house = -1
	if task.housework.kind != .None { housework_cancel(economy, &task.housework) }
}

// task_need_idle drives a walker without a role (the unemployed, children):
// his errands, and a needs decision every TASK_RETRY_SECONDS.
task_need_idle :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	if !economy.needs.active { return }
	task := &economy.pool.walkers[index].task
	if task.phase == .Need_Walk || task.phase == .Need_Act {
		task_need_update(economy, session, index, seconds)
		return
	}
	task.timer -= seconds
	if task.timer > 0 { return }
	if !task_need_check(economy, session, index) { task_wait(task, TASK_RETRY_SECONDS) }
}

// task_housekeeper_decide is a housekeeper's boundary in her home: her own
// needs first, then housekeeping (task 36).
task_housekeeper_decide :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.needs.config
	if task_need_check(economy, session, index) { return }
	settler := walker.settler
	entry := &session.settlers[settler]
	if needs_decide(config, &entry.needs, needs_profile(session, settler), false).errand != .Housekeep {
		task_wait_inside(walker, config.housework_retry_seconds)
		return
	}
	work, ok := housework_begin(economy, session, settler, needs_random(&task.rolls), walker.x, walker.y)
	if !ok {
		task_wait_inside(walker, config.housework_retry_seconds)
		return
	}
	task.housework = work
	task_send_to_house(economy, index, work.source, .Housework_Walk)
}

// task_housework_update walks her to the source and home again.
task_housework_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.needs.config
	if walker.motion != .Standing { return }
	if !walker.arrived {
		economy.counts.path_failures += 1
		housework_cancel(economy, &task.housework)
		task.carry = -1
		task_send_home(economy, index)
		return
	}
	if task.housework.phase == .To_Source {
		if !task_at_door(task, seconds, housework_take_seconds(config)) { return }
		if !housework_take(economy, &task.housework) {
			task_send_home(economy, index)
			return
		}
		task.carry = task.housework.good
		task_send_to_house(economy, index, task.housework.home, .Housework_Walk)
		return
	}
	if !task_at_door(task, seconds, housework_put_seconds(config, &task.housework)) { return }
	housework_deliver(economy, &task.housework)
	task.carry = -1
	task_wait_inside(walker, 0)
}
