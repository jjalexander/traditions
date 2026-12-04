package cultures

// Roads (research/production/construction.md §9; roads_drawing.md for the
// `rtsm` value and the drawing).
//
// - **Orders** (§9.1, §9.2): a player plans a road line from one cell to another
//   (command 47): one order on every cell of the walking path between them,
//   start and end included, skipping a cell that already has an order or a
//   road and any cell once he has 100 road orders (0x42fc1f). A cell a road
//   cannot go on is skipped too (the original lets the order stand and the
//   paving fails there, 0x41f490). Command 48 takes one order of his off.
// - **Builders** (§9.3): an idle builder without a workplace weighs the road
//   orders with the sites, nearest first (construction_idle_builder). Taking an
//   order claims it and his orders on its six neighbours for 60 s (0x42fcf8,
//   lowered once a second), so two builders do not pave the same stretch. He
//   fetches one stone (Work_GetResourceForPosition, 0x454c21), walks to the
//   cell and plays BuildStreet (120 ticks, a master's BuildStreetFast 48 [D]).
//   At its end the cell becomes a road and so does every neighbour holding an
//   order of his, all those orders gone: one stone paves up to 7 cells
//   (0x45af68). While he works on it his claim is renewed, so it lasts as long
//   as he does [A: the original's 60 s run out under a long fetch].
// - **A road cell** (0x41f490 → 0x41f3b0): only on ground every triangle round
//   which is land (0x41f5f8, GroundFlagSet 16; here the map's buildable-ground
//   bit, which tests flag 8 on the same six triangles, and every land pattern
//   carries both), not blocked, and without a mark of its own (a water hole
//   stays). The `rtsm` value becomes (old & 0xff01) | 1 and the neighbours'
//   0x20 marks are cleared (0x41f55a); the walk grid marks it WALK_ROAD.
//   Every landscape element on the cell is removed, decoration and lying goods
//   alike (0x41e6c6 → 0x41e25a; research/production/roads_drawing.md §4).
// - **No stone**: when a builder finds none in a house of his and none lying
//   near the cell, his player's idle builders leave the road orders alone for
//   ROAD_NO_STONE_SECONDS [A], so they do not search again every step.

GOOD_STONE :: 0
// Road orders per player (0x42fc1f).
ROAD_ORDER_CAP :: 100
// A builder's claim on an order and its neighbours' (0x42fcf8: 60, lowered by
// one every 12 ticks).
ROAD_RESERVE_SECONDS :: 60.0
// BuildStreet: 24 frames x 1 x Replays 5 (trainee), BuildStreetFast Replays 2
// (master) [D].
ROAD_PAVE_TICKS_TRAINEE :: 120
ROAD_PAVE_TICKS_MASTER :: 48
// How long a player's idle builders leave his road orders after no stone was
// found [A].
ROAD_NO_STONE_SECONDS :: 20.0
// The `rtsm` mark bit, its kind bits and the 0x20 kind (snow).
ROAD_MARK :: u16(1)
ROAD_KIND_BITS :: u16(0x30)
ROAD_KIND_SNOW :: u16(0x20)

Road_Order :: struct {
	player, x, y: int,
	// Seconds left of a builder's claim; 0: free.
	reserved:     f64,
}

// economy_road_order is the order on the cell, any player's; -1 for none (the
// original keeps one order type per cell, 0x41d703).
economy_road_order :: proc(economy: ^Economy, x, y: int) -> int {
	for &order, i in economy.road_orders { if order.x == x && order.y == y { return i } }
	return -1
}

// economy_road_cell: the cell is a finished road.
economy_road_cell :: proc(economy: ^Economy, x, y: int) -> bool {
	return map_road_cell(economy_road_value(economy, x, y))
}

// economy_can_pave: a road may go on the cell (see the file comment).
economy_can_pave :: proc(economy: ^Economy, x, y: int) -> bool {
	grid := &economy.grid
	if !walk_grid_inside(grid, x, y) || len(economy.roads) < grid.width * grid.height * 2 { return false }
	if grid.flags[y * grid.width + x] & (WALK_BLOCKED | WALK_WATER | WALK_UNBUILDABLE) != 0 { return false }
	return economy_road_value(economy, x, y) & ROAD_MARK == 0
}

// roads_open: the player has road orders and his builders may take them now.
roads_open :: proc(economy: ^Economy, player: int) -> bool {
	if player < 0 || player >= MAX_JOB_PLAYERS { return false }
	return economy.road_counts[player] > 0 && economy.seconds >= economy.road_wait[player]
}

// economy_paving_cell is the cell (y * width + x) a builder paves, -1 for none.
economy_paving_cell :: proc(economy: ^Economy, settler: int) -> int {
	if settler < 0 || settler >= len(economy.pavings) { return -1 }
	return economy.pavings[settler]
}

// economy_road_free: a road order may go on the cell (no order there, not yet
// a road, and a road may go on it).
economy_road_free :: proc(economy: ^Economy, x, y: int) -> bool {
	return economy_road_order(economy, x, y) < 0 && !economy_road_cell(economy, x, y) && economy_can_pave(economy, x, y)
}

@(private = "file")
roads_add :: proc(economy: ^Economy, player, x, y: int) -> bool {
	if player < 0 || player >= MAX_JOB_PLAYERS || economy.road_counts[player] >= ROAD_ORDER_CAP { return false }
	if !economy_road_free(economy, x, y) { return false }
	append(&economy.road_orders, Road_Order{player = player, x = x, y = y})
	economy.road_counts[player] += 1
	economy.counts.road_orders += 1
	return true
}

@(private = "file")
roads_remove :: proc(economy: ^Economy, order: int) {
	player := economy.road_orders[order].player
	if player >= 0 && player < MAX_JOB_PLAYERS { economy.road_counts[player] = max(economy.road_counts[player] - 1, 0) }
	ordered_remove(&economy.road_orders, order)
}

// economy_plan_road lays the player's orders along the walking path from one
// cell to the other (command 47); how many were added. Without a path, only
// the start's order.
economy_plan_road :: proc(economy: ^Economy, player, x0, y0, x1, y1: int) -> int {
	cells := make([dynamic][2]int, context.temp_allocator)
	economy_road_line(economy, &economy.road_search, &economy.road_path, player, x0, y0, x1, y1, &cells)
	added := 0
	for c in cells { if roads_add(economy, player, c[0], c[1]) { added += 1 } }
	return added
}

// economy_road_line lists, in order, the cells a road line from (x0, y0) to
// (x1, y1) would give the player orders on (command 47): the start, then
// every cell of the walking path, each only when economy_road_free, and no
// more than his orders left under ROAD_ORDER_CAP. Without a path, only the
// start. `search` and `path` are the caller's scratch (the road tool's
// preview keeps its own).
economy_road_line :: proc(economy: ^Economy, search: ^Path_Search, path: ^[dynamic]Path_Cell, player, x0, y0, x1, y1: int, out: ^[dynamic][2]int) {
	clear(out)
	if player < 0 || player >= MAX_JOB_PLAYERS { return }
	room := ROAD_ORDER_CAP - economy.road_counts[player]
	if room <= 0 { return }
	if economy_road_free(economy, x0, y0) { append(out, [2]int{x0, y0}) }
	if x0 == x1 && y0 == y1 { return }
	grid := &economy.grid
	if search.width != grid.width || search.height != grid.height {
		destroy_path_search(search)
		search^ = make_path_search(grid.width, grid.height)
	}
	if !find_path(search, grid, x0, y0, Path_Goal{x = x1, y = y1}, path) { return }
	for cell in path {
		if len(out) >= room { break }
		c := [2]int{int(cell.x), int(cell.y)}
		if c == {x0, y0} || !economy_road_free(economy, c[0], c[1]) { continue }
		append(out, c)
	}
}

// economy_cancel_road takes the player's order off the cell (command 48);
// false when he has none there.
economy_cancel_road :: proc(economy: ^Economy, player, x, y: int) -> bool {
	order := economy_road_order(economy, x, y)
	if order < 0 || economy.road_orders[order].player != player { return false }
	roads_remove(economy, order)
	return true
}

// roads_update runs the claims down (0x42fcb5).
roads_update :: proc(economy: ^Economy, seconds: f64) {
	for &order in economy.road_orders { if order.reserved > 0 { order.reserved = max(order.reserved - seconds, 0) } }
}

// roads_claim claims the order and the same player's orders on its six
// neighbours (0x42fcf8).
@(private = "file")
roads_claim :: proc(economy: ^Economy, order: int) {
	o := economy.road_orders[order]
	economy.road_orders[order].reserved = ROAD_RESERVE_SECONDS
	for n in cell_neighbours(o.x, o.y) {
		if near := economy_road_order(economy, n[0], n[1]); near >= 0 && economy.road_orders[near].player == o.player {
			economy.road_orders[near].reserved = ROAD_RESERVE_SECONDS
		}
	}
}

// roads_take gives the builder the order: Construct_On_Position (task 7).
roads_take :: proc(economy: ^Economy, settler, order: int) -> bool {
	if order < 0 || order >= len(economy.road_orders) { return false }
	roads_claim(economy, order)
	for len(economy.pavings) <= settler { append(&economy.pavings, -1) }
	o := economy.road_orders[order]
	economy.pavings[settler] = o.y * economy.grid.width + o.x
	if settler < len(economy.repairs) { economy.repairs[settler] = -1 }
	return true
}

// economy_pave makes the cell a road (0x41f490); false when it cannot be one.
economy_pave :: proc(economy: ^Economy, x, y: int) -> bool {
	if !economy_can_pave(economy, x, y) { return false }
	set :: proc(economy: ^Economy, x, y: int, value: u16) {
		i := 2 * (y * economy.grid.width + x)
		economy.roads[i] = u8(value & 0xff)
		economy.roads[i + 1] = u8(value >> 8)
	}
	for n in cell_neighbours(x, y) {
		value := economy_road_value(economy, n[0], n[1])
		if value & ROAD_MARK != 0 && value & ROAD_KIND_BITS == ROAD_KIND_SNOW { set(economy, n[0], n[1], value & 0xff00) }
	}
	set(economy, x, y, (economy_road_value(economy, x, y) & 0xff01) | ROAD_MARK)
	if walk_grid_set_road(&economy.grid, x, y) { economy.road_cells += 1 }
	// What stands or lies on the cell goes: grass, flowers, a pile (0x43664b →
	// 0x41e6c6 → 0x41e25a, the cell's landscape element removed when no house
	// holds the cell; a road cell is never blocked, so no house does). The walk
	// grid and the view follow the changes.
	field := &economy.resources
	if x < field.width && y < field.height && len(field.cell_head) == field.width * field.height {
		for p := field.cell_head[y * field.width + x]; p >= 0; p = field.cell_next[p] {
			if field.element[p] >= 0 { resource_set_element(field, int(p), RESOURCE_REMOVED) }
		}
	}
	economy.counts.roads_paved += 1
	return true
}

// roads_stop ends the builder's paving: he is idle again with whatever he
// carries.
@(private = "file")
roads_stop :: proc(economy: ^Economy, settler: int) {
	if settler >= 0 && settler < len(economy.pavings) { economy.pavings[settler] = -1 }
}

// roads_pave_seconds is one BuildStreet play for this builder.
@(private = "file")
roads_pave_seconds :: proc(session: ^Job_Session, settler: int) -> f64 {
	ticks := ROAD_PAVE_TICKS_TRAINEE
	if session.settlers[settler].jobs.job == JOB_BUILDER_MASTER { ticks = ROAD_PAVE_TICKS_MASTER }
	return f64(ticks) * ORIGINAL_TICK_SECONDS
}

// task_paver_update runs Construct_On_Position for a road order (task 7): one
// stone fetched (Build_Fetch from a house, Build_Pick from the ground), the walk
// to the cell (Pave_Walk), BuildStreet (Pave_Act), then the cell and his
// ordered neighbours are paved.
task_paver_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	settler := walker.settler
	player := session.settlers[settler].player
	cell := economy_paving_cell(economy, settler)
	width := economy.grid.width
	if cell < 0 || width <= 0 { return }
	x, y := cell % width, cell / width
	order := economy_road_order(economy, x, y)
	if order < 0 || economy.road_orders[order].player != player || economy_road_cell(economy, x, y) {
		// Paved by another builder or taken off: he is free again.
		task_release(economy, index)
		roads_stop(economy, settler)
		return
	}
	economy.road_orders[order].reserved = max(economy.road_orders[order].reserved, ROAD_RESERVE_SECONDS / 2)
	send_to_cell :: proc(economy: ^Economy, index, x, y: int) {
		walker := &economy.pool.walkers[index]
		walker.task.phase = .Pave_Walk
		walker.task.action = 0
		walker.task.timer = 0
		walker_send(&economy.pool, index, Path_Goal{x = x, y = y, accept_adjacent = true})
	}
	#partial switch task.phase {
	case .Build_Fetch:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_release(economy, index)
			roads_stop(economy, settler)
			return
		}
		if !task_at_door(task, seconds, TASK_TAKE_OUT_SECONDS) { return }
		source := &economy.stocks[task.source]
		source.promised_out[task.good] = max(source.promised_out[task.good] - 1, 0)
		if stock_take(source, task.good, 1) == 1 { task.carry = task.good }
		task.good, task.source = -1, -1
		task.action = 0
		if task.carry != GOOD_STONE { task.phase, task.timer = .Idle, TASK_RETRY_SECONDS; return }
		send_to_cell(economy, index, x, y)
		return
	case .Build_Pick:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_remember_unreachable(task, task.resource)
			task_release(economy, index)
			task.phase, task.timer = .Idle, TASK_RETRY_SECONDS
			return
		}
		if !task_at_door(task, seconds, TASK_TAKE_OUT_SECONDS) { return }
		if taken, ok := resource_take(&economy.resources, task.resource); ok {
			task.carry = taken
			economy.counts.gathered[taken] += 1
		}
		task_release(economy, index)
		task.action = 0
		if task.carry != GOOD_STONE { task.phase, task.timer = .Idle, 0; return }
		send_to_cell(economy, index, x, y)
		return
	case .Pave_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			roads_stop(economy, settler)
			return
		}
		// State 1: he must carry stone and the cell must not be a road yet.
		if task.carry != GOOD_STONE { task.phase, task.timer = .Idle, 0; return }
		task.phase = .Pave_Act
		task.timer = 0
		task_play(task, SLOT_WORK_ALT, roads_pave_seconds(session, settler))
		return
	case .Pave_Act:
		task.timer -= seconds
		if task.timer > 0 { return }
		task.action = 0
		// The cell, then every neighbour holding an order of his (0x45af68).
		cells := make([dynamic][2]int, 0, 7, context.temp_allocator)
		append(&cells, [2]int{x, y})
		for n in cell_neighbours(x, y) { append(&cells, n) }
		paved := false
		for c, k in cells {
			o := economy_road_order(economy, c[0], c[1])
			if o < 0 || economy.road_orders[o].player != player { continue }
			roads_remove(economy, o)
			if economy_pave(economy, c[0], c[1]) { paved = true } else if k == 0 { break }
		}
		if paved {
			task.carry = -1
			economy.counts.road_stones += 1
			// Experience and the work cycle's needs (0x45b6f8).
			task_credit_work(economy, session, index)
		}
		task.phase = .Idle
		roads_stop(economy, settler)
		return
	}
	// Idle: state 0, the boundary.
	task.timer -= seconds
	if task.timer > 0 { return }
	if task_need_check(economy, session, index) { return }
	walker_go_outside(walker)
	if task.carry == GOOD_STONE {
		send_to_cell(economy, index, x, y)
		return
	}
	if task.carry >= 0 {
		// Something else in his hands: put down where he stands.
		construction_drop_goods(economy, walker.x, walker.y, task.carry, 1)
		task.carry = -1
	}
	// Work_GetResourceForPosition: a house of his holding stone, else stone
	// lying near the cell (as a site's builder may, the user's rule).
	if source := nearest_supply(economy, session, player, GOOD_STONE, -1, walker.x, walker.y); source >= 0 {
		task.good = GOOD_STONE
		task.source = source
		economy.stocks[source].promised_out[GOOD_STONE] += 1
		task.phase = .Build_Fetch
		task.action = 0
		task.timer = 0
		door := economy.doors[source]
		walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
		return
	}
	if placement := nearest_lying(economy, session, task, GOOD_STONE, x, y, economy.config.construction.pickup_cells, player); placement >= 0 {
		task_begin_pickup(economy, index, placement, .Build_Pick)
		return
	}
	// No stone: the task fails; his builders leave the roads a while.
	if player >= 0 && player < MAX_JOB_PLAYERS { economy.road_wait[player] = economy.seconds + ROAD_NO_STONE_SECONDS }
	roads_stop(economy, settler)
}
