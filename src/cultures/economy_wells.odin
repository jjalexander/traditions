package cultures

// The 30 s house gate (research/production/wells_growth_planting.md 3, 7;
// 0x419826..0x41995e): every 360 ticks, for every standing house, in this order:
//
// - **Idle counter** (house+0x6e): reset to 0 when the house has a worker, or is
//   a store (State 8), barracks (64), school (32), well (16) or residence (1);
//   otherwise it counts up and, on reaching exactly 40 (20 min), raises
//   notification 0x16 for the house once. It counts on without firing again
//   until a worker comes. Nothing else reads it.
// - **Stores**: every good's demand falls by one (economy_storage.odin).
//
// The original's gate also fills each well whose ground is wet, one Water a
// gate up to 5, with no worker [V 0x419826..0x4198f1]. The engine does not:
// by the user's rule, whoever needs water (a bakery's or brewery's carrier)
// walks to a well whose ground is wet, works there `well_draw_seconds` and
// leaves with one bucket (well_supplies; the To_Source phase in
// economy_tasks.odin). One draws at a well at a time; another who comes
// waits his turn at the door (well_busy). A draw brings up two buckets: one
// is carried away, the other stays in the well's Water row (up to its
// capacity) for the next who comes, who takes it without drawing.
// docs/research/production/well_drawing.md.
//
// The well's placement test (the same ring test, 0x436880) is part of
// construction_check_place (economy_construction.odin).

HOUSE_STATE_FOUNTAIN :: 16

Economy_Event_Kind :: enum u8 {
	// Notification 0x16: a workplace has had no worker for 40 gates.
	Idle_Workplace,
	// Message 0x15: a building site is finished (construction).
	House_Finished,
}

Economy_Event :: struct {
	kind:      Economy_Event_Kind,
	workplace: int,
	player:    int,
}

// house_idle_exempt: the house type never counts idle (a store, barracks,
// school, well or residence, 0x419dff, 0x419e3d, 0x419e1a).
house_idle_exempt :: proc(houses: ^House_Set, house: int) -> bool {
	if house < 0 || house >= len(houses.houses) { return true }
	state := houses.houses[house].state
	return state & (HOUSE_STATE_STORAGE | HOUSE_STATE_BARRACKS | HOUSE_STATE_SCHOOL | HOUSE_STATE_FOUNTAIN | HOUSE_STATE_DWELLING) != 0
}

// house_is_well: the house type draws water (State 16).
house_is_well :: proc(houses: ^House_Set, house: int) -> bool {
	return house >= 0 && house < len(houses.houses) && houses.houses[house].state & HOUSE_STATE_FOUNTAIN != 0
}

// well_has_water: the ground round the well holds enough water (0x41c4df).
well_has_water :: proc(economy: ^Economy, x, y: int) -> bool {
	config := &economy.config.trades
	return ground_ring_water(&economy.ground, x, y, config.well_rings) >= config.well_water_needed
}

// well_supplies: workplace w is a finished well whose ground is wet, so one
// can draw `good` there whatever its stock holds.
well_supplies :: proc(economy: ^Economy, session: ^Job_Session, w, good: int) -> bool {
	if w < 0 || w >= len(economy.stocks) || w >= len(session.workplaces) { return false }
	stock := &economy.stocks[w]
	place := &session.workplaces[w]
	if !stock.well || good not_in stock.outgoing || place.building || place.destroyed { return false }
	return well_has_water(economy, place.x, place.y)
}

// well_busy: someone other than walker `index` is drawing at well w (the
// user's rule: one at a time). A drawer who left, died or was called away
// frees it.
well_busy :: proc(economy: ^Economy, w, index: int) -> bool {
	if w < 0 || w >= len(economy.stocks) { return false }
	stock := &economy.stocks[w]
	d := stock.drawer - 1
	if d < 0 || d == index { return false }
	if d < len(economy.pool.walkers) {
		walker := &economy.pool.walkers[d]
		if !walker.dead && walker.task.phase == .To_Source && walker.task.source == w && walker.task.action == TASK_ACTION_DOOR { return true }
	}
	stock.drawer = 0
	return false
}

// economy_house_gate runs one 360-tick gate over every house.
economy_house_gate :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set) {
	config := &economy.config.trades
	if len(economy.idle_gates) < len(session.workplaces) { resize(&economy.idle_gates, len(session.workplaces)) }
	for &place, i in session.workplaces {
		// A building site has no house functions until finished (no gates).
		if place.destroyed || place.building || i >= len(economy.stocks) { continue }
		// The idle counter: only workplaces with nobody at work count.
		if place.workers > 0 || house_idle_exempt(houses, place.house) {
			economy.idle_gates[i] = 0
		} else {
			economy.idle_gates[i] += 1
			if economy.idle_gates[i] == config.idle_notice_gates {
				append(&economy.events, Economy_Event{kind = .Idle_Workplace, workplace = i, player = place.player})
				economy.counts.idle_notices += 1
			}
		}
	}
	for &stock in economy.stocks { store_demand_decay(&stock) }
}
