package cultures

// The animal trades and the farmer's sowing (research/production/
// animal_trades.md 3-5, wells_growth_planting.md 6.1). Each search's radius is
// the trade's JobWalkRange over its search kind's divisor (table 0x4b5730).
//
// - **Huntsman** (jobs 56/12, task 11 Work_GoHunting): from his working area's
//   centre (his door [I]) the nearest cell, within JobWalkRange, holding a
//   cadaver piece (Mode 31), else a huntable animal (a piece first: the user's
//   rule, hunt_find); nothing reserves it. A piece:
//   he walks there, picks it up (1002) and carries it home. An animal: he walks
//   to it; once it is on his cell or a neighbour, or within hex distance 16, he
//   stops it for 240 ticks (0x4130ce) and plays Prick (2000) when it is that
//   close, else SpearThrow (2002); Prick's event 127 kills it, the spear kills
//   it when it lands, max(3, 2d + 3) ticks after the release (event 126). The
//   kill is certain and leaves the animal's `Corpse` (economy_animals.odin); he
//   walks to it, picks one piece up and carries it home. Re-walks and lost
//   targets share 4 retries a hunt, then the hunt fails. A Cadaver delivered
//   adds rate/10 tenths to both Pelt and Food (0x4572a3, 0x457324).
// - **Fisherman** (54/13, task 9): the nearest shore cell (one of the first two
//   at random) within JobWalkRange / 3 whose coarse neighbours (the
//   half-resolution grid, ring walk steps 0, 2, 4 and 5) include a water region
//   that still holds fish; he walks there, faces the water and plays Angle
//   (2000); at its event (frame 462) the first fish of that water in row order
//   gives one catch (economy_animals.odin) and he carries 1 Food home; with no
//   fish left he goes home empty.
// - **Shepherd** (63/20, task 12): from his house's cell one of the two nearest
//   woolly sheep (185) within JobWalkRange; it is stopped for 240 ticks and he
//   walks onto its cell; if it is still there both play their work (Shear_N
//   2000, Sheep_Work), and at the shear event (frame 230) it becomes a
//   `sheepnude` and he carries 1 Wool home; if it has moved the try fails.
// - **Farmer** (58/15): when no ripe grain is in reach (the gatherer's search),
//   one random `grain` seedling, then the nearest cell within JobWalkRange whose
//   ground suits it (free or holding a FlagSet 2 element, not a road, nobody on
//   it, water and nutrition in the seedling's ranges); he plays ThrowOut (2002)
//   there and at its last pass (frame 24) places a fresh random grain seedling
//   if the cell is not blocked, and gains experience (0x45b360, 0x45b6f8).
//
// After a failed try, and after sowing, he goes home and decides again [I: the
// original restarts the Work task where he stands].

// Good Types [D goods.cif]: what the trades carry and deposit.
GOOD_WOOD :: 1
GOOD_PELT :: 4
GOOD_GRAIN :: 6
GOOD_FLOUR :: 7
GOOD_WATER :: 8
GOOD_WOOL :: 9
GOOD_CADAVER :: 27
// The grain group the farmer sows (0x454f42: group lookup "grain").
GRAIN_GROUP :: "grain"

Hunt_Task :: struct {
	// The animal hunted or sheared (-1), the target cell, the retries used.
	animal:  int,
	x, y:    int,
	retries: int,
	// Seconds into the animation when its event fires, and whether it has.
	event_at: f64,
	fired:    bool,
	// The fisher's water cell and its region; the seedling the farmer sows.
	water_x, water_y: int,
	region:  u8,
}

job_is_hunter :: proc(job: int) -> bool { return job == 56 || job == 12 }
job_is_fisher :: proc(job: int) -> bool { return job == 54 || job == 13 }
job_is_shepherd :: proc(job: int) -> bool { return job == 63 || job == 20 }
job_is_farmer :: proc(job: int) -> bool { return job == 58 || job == 15 }

// task_trade_phase: a phase the animal trades and sowing run themselves.
task_trade_phase :: proc(phase: Task_Phase) -> bool {
	#partial switch phase {
	case .Hunt_Walk, .Hunt_Act, .Fish_Walk, .Fish_Act, .Shear_Walk, .Shear_Act, .Sow_Walk, .Sow_Act: return true
	}
	return false
}

// economy_place_element puts a landscape element on a cell (a corpse, a sown or
// spread seedling) and lists the placement among the resources.
economy_place_element :: proc(economy: ^Economy, x, y, element: int) -> int {
	placement := resource_place(&economy.resources, x, y, element)
	economy_list_resource(economy, placement)
	return placement
}

// economy_list_resource adds a placement to the resources gatherers, hunters
// and meals look through, once it shows something that gives a good or grows.
economy_list_resource :: proc(economy: ^Economy, placement: int) {
	field := &economy.resources
	if placement < 0 || placement >= len(field.element) || field.listed[placement] { return }
	element := field.element[placement]
	if element < 0 { return }
	if field.lies_as[element] >= 0 || field.yields[element] >= 0 || field.next_grow[element] != -1 {
		field.listed[placement] = true
		append(&economy.resource_list, placement)
	}
}

Hunt_Target :: struct {
	animal, cadaver: int,
	x, y:            int,
}

// hunt_find is the hunter's search (0x455f48 from the centre, count 1): the
// nearest cadaver piece within `range` steps, else the nearest huntable animal;
// animals in water are left out [I: the walk-flag search never offers water
// cells]. A piece comes before any animal, however much nearer the animal (the
// user's rule; the original takes the nearer of the two [I]) [O: the user saw
// a huntsman go after a living animal while a carcass lay nearby].
hunt_find :: proc(economy: ^Economy, centre_x, centre_y, range: int, player := -1) -> (target: Hunt_Target, found: bool) {
	best := max(int)
	target = Hunt_Target{animal = -1, cadaver = -1}
	area := work_area_build(economy, centre_x, centre_y, range)
	field := &economy.resources
	for placement in economy.resource_list {
		element := field.element[placement]
		if element < 0 || int(field.lies_as[element]) != GOOD_CADAVER { continue }
		x, y := int(field.x[placement]), int(field.y[placement])
		if !work_area_has(&area, x, y) || economy_near_enemy(economy, player, x, y) { continue }
		if d := cell_distance(centre_x, centre_y, x, y); d < best {
			best = d
			target = Hunt_Target{animal = -1, cadaver = placement, x = x, y = y}
			found = true
		}
	}
	if found { return }
	world := &economy.animals
	for &animal, i in world.animals {
		if animal.state == .Gone || !animal_huntable(world, &animal) || animal_hunt_kept(economy, &animal) { continue }
		x, y := animal_cell(&animal)
		if walk_grid_inside(&economy.grid, x, y) && economy.grid.flags[y * economy.grid.width + x] & WALK_WATER != 0 { continue }
		if !work_area_has(&area, x, y) || economy_near_enemy(economy, player, x, y) { continue }
		if d := cell_distance(centre_x, centre_y, x, y); d < best {
			best = d
			target = Hunt_Target{animal = i, cadaver = -1, x = x, y = y}
			found = true
		}
	}
	return
}

// fish_shore_water tests a shore cell (0x456083): one of the coarse cells after
// ring-walk steps 0, 2, 4 and 5 round its coarse cell lies in a water region
// with fish; returns that water cell.
fish_shore_water :: proc(economy: ^Economy, x, y: int) -> (water_x, water_y: int, region: u8, ok: bool) {
	if walk_grid_blocked(&economy.grid, x, y) { return }
	hx, hy, _, _ := ground_cell_point(x, y)
	cx, cy := hex_step(hx, hy, 4)
	for step in 0 ..< 6 {
		cx, cy = hex_step(cx, cy, step)
		if step == 1 || step == 3 { continue }
		px, py := ground_point_cell(cx, cy)
		r := region_at(&economy.regions, px, py)
		if region_is_water(&economy.regions, r) && region_huntable(&economy.regions, r) > 0 {
			return px, py, r, true
		}
	}
	return
}

// fish_find is the fisher's search: of the shore cells nearest the centre
// (ring by ring) the first `candidates`, one at random.
fish_find :: proc(economy: ^Economy, centre_x, centre_y, range, candidates: int, player := -1) -> (shore_x, shore_y, water_x, water_y: int, region: u8, found: bool) {
	Hit :: struct { x, y, wx, wy: int, region: u8 }
	hits: [8]Hit
	count := 0
	want := clamp(candidates, 1, len(hits))
	area := work_area_build(economy, centre_x, centre_y, range)
	search: for r in 0 ..= range {
		for i in 0 ..< max(6 * r, 1) {
			x, y := hex_ring_cell(centre_x, centre_y, r, i)
			if !work_area_has(&area, x, y) { continue }
			wx, wy, reg, ok := fish_shore_water(economy, x, y)
			if !ok || economy_near_enemy(economy, player, x, y) { continue }
			hits[count] = Hit{x, y, wx, wy, reg}
			count += 1
			if count >= want { break search }
		}
	}
	if count == 0 { return }
	hit := hits[animal_random(&economy.animals) % count]
	return hit.x, hit.y, hit.wx, hit.wy, hit.region, true
}

// sheep_find is the shepherd's search (0x4561de): of the woolly sheep nearest
// the house's placement cell (centre) within his working area, the first
// `candidates`, one at random. The area is flooded from the door, as every
// working area is (economy_work_area.odin): from the placement cell the
// house's own cells wall it in [O: autoplay f_001 seed 1, 7 cells and none of
// the 4 sheep from the placement cell, 2140 cells and all 4 from the door].
sheep_find :: proc(economy: ^Economy, centre_x, centre_y, door_x, door_y, range, candidates: int, player := -1) -> int {
	Hit :: struct { animal, distance: int }
	hits: [8]Hit
	count := 0
	want := clamp(candidates, 1, len(hits))
	area := work_area_build(economy, door_x, door_y, range)
	for &animal, i in economy.animals.animals {
		if animal.state == .Gone || animal.job != ANIMAL_SHEEP { continue }
		x, y := animal_cell(&animal)
		if !work_area_has(&area, x, y) || economy_near_enemy(economy, player, x, y) { continue }
		hit := Hit{i, cell_distance(centre_x, centre_y, x, y)}
		// Keep the nearest `want`, in order.
		slot := count
		for slot > 0 && hits[slot - 1].distance > hit.distance { slot -= 1 }
		if slot >= want { continue }
		for j := min(count, want - 1); j > slot; j -= 1 { hits[j] = hits[j - 1] }
		hits[slot] = hit
		count = min(count + 1, want)
	}
	if count == 0 { return -1 }
	return hits[animal_random(&economy.animals) % count].animal
}

// sow_cell_fits is the farmer's cell test (0x455ff4) for a seedling.
sow_cell_fits :: proc(economy: ^Economy, landscape: ^Landscape_Set, seed: ^Landscape_Element, x, y: int) -> bool {
	grid := &economy.grid
	if !walk_grid_inside(grid, x, y) { return false }
	live, _ := resource_at(&economy.resources, x, y)
	if live >= 0 {
		element := int(economy.resources.element[live])
		if element >= len(landscape.elements) || landscape.elements[element].flag_set & LANDSCAPE_FLAG_REPLACEABLE == 0 { return false }
		// Grass under another object's ExtendedArea passes the original's search
		// but not ThrowOut's own test (0x45b360), so he would walk back to it
		// forever; the search leaves it out [A].
		if walk_grid_extended(grid, x, y) { return false }
	} else if walk_grid_extended(grid, x, y) || walk_grid_blocked(grid, x, y) {
		return false
	}
	if grid.flags[y * grid.width + x] & (WALK_ROAD | WALK_HOUSE) != 0 { return false }
	return ground_fits(&economy.ground, seed, x, y)
}

// sow_find picks a random grain seedling and the nearest cell within `range`
// that suits it and has nobody on it (0x454005 → 0x454f42).
sow_find :: proc(economy: ^Economy, landscape: ^Landscape_Set, centre_x, centre_y, range: int, player := -1) -> (x, y: int, found: bool) {
	seeds := economy.grain_seeds[:]
	if len(seeds) == 0 || landscape == nil { return }
	seed := &landscape.elements[seeds[animal_random(&economy.animals) % len(seeds)]]
	// Who stands round the centre now (walkers and animals): no seed goes there.
	taken := make(map[[2]int]bool, 64, context.temp_allocator)
	for &walker in economy.pool.walkers {
		if walker.dead || walker.hidden { continue }
		cx, cy := walker_nearest_cell(&walker)
		if cell_steps(centre_x, centre_y, cx, cy) <= range { taken[{cx, cy}] = true }
	}
	for &animal in economy.animals.animals {
		if animal.state == .Gone { continue }
		cx, cy := animal_cell(&animal)
		if cell_steps(centre_x, centre_y, cx, cy) <= range { taken[{cx, cy}] = true }
	}
	area := work_area_build(economy, centre_x, centre_y, range)
	for r in 0 ..= range {
		for i in 0 ..< max(6 * r, 1) {
			cx, cy := hex_ring_cell(centre_x, centre_y, r, i)
			if !work_area_has(&area, cx, cy) || taken[{cx, cy}] || economy_near_enemy(economy, player, cx, cy) { continue }
			if sow_cell_fits(economy, landscape, seed, cx, cy) { return cx, cy, true }
		}
	}
	return
}

@(private = "file")
hunt_reset :: proc(task: ^Walker_Task) {
	task.hunt = Hunt_Task{animal = -1}
}

// task_trade_decide starts the next try of a hunter, fisher or shepherd in his
// house; false when there is nothing to do (he waits and looks again).
task_trade_decide :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, index: int, timing: Walker_Timing) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	workplace := task.workplace
	door := economy.doors[workplace]
	config := &economy.config.trades
	player := economy_workplace_player(economy, workplace)
	hunt_reset(task)
	#partial switch task.role {
	case .Hunter:
		return hunt_search(economy, index, timing)
	case .Fisher:
		sx, sy, wx, wy, region, found := fish_find(economy, door[0], door[1], job_search_steps(timing, config.fish_search_divisor), config.fish_candidates, player)
		if !found { return false }
		task.hunt.x, task.hunt.y = sx, sy
		task.hunt.water_x, task.hunt.water_y, task.hunt.region = wx, wy, region
		task_go_out(economy, index, .Fish_Walk, Path_Goal{x = sx, y = sy})
		return true
	case .Shepherd:
		place := &session.workplaces[workplace]
		sheep := sheep_find(economy, place.x, place.y, door[0], door[1], job_search_steps(timing, config.shear_search_divisor), config.shear_candidates, player)
		if c := economy_shear_counts(economy, workplace); c != nil {
			c.searches += 1
			if sheep < 0 { c.none += 1 }
		}
		if sheep < 0 { return false }
		animal_freeze(economy, sheep, config.shear_freeze_ticks)
		x, y := animal_cell(&economy.animals.animals[sheep])
		task.hunt.animal, task.hunt.x, task.hunt.y = sheep, x, y
		task_go_out(economy, index, .Shear_Walk, Path_Goal{x = x, y = y})
		return true
	}
	return false
}

// hunt_search runs the hunter's search (state 1): a cadaver piece goes the
// gatherer's way (walk, pick up, home), an animal is walked to.
@(private = "file")
hunt_search :: proc(economy: ^Economy, index: int, timing: Walker_Timing) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	door := economy.doors[task.workplace]
	target, found := hunt_find(economy, door[0], door[1], job_search_steps(timing, economy.config.trades.hunt_search_divisor), economy_workplace_player(economy, task.workplace))
	if !found { return false }
	if target.cadaver >= 0 {
		task.resource = target.cadaver
		task_go_out(economy, index, .To_Resource, Path_Goal{x = target.x, y = target.y, accept_adjacent = true})
		return true
	}
	task.hunt.animal, task.hunt.x, task.hunt.y = target.animal, target.x, target.y
	task_go_out(economy, index, .Hunt_Walk, Path_Goal{x = target.x, y = target.y, accept_adjacent = true})
	return true
}

// task_go_out sends him out of his house on a trade's walk.
task_go_out :: proc(economy: ^Economy, index: int, phase: Task_Phase, goal: Path_Goal) {
	walker := &economy.pool.walkers[index]
	walker_go_outside(walker)
	walker.task.phase = phase
	walker.task.action = 0
	walker.task.timer = 0
	walker_send(&economy.pool, index, goal)
}

// hunt_retry uses one of the hunt's retries (+0x10): false when they are used
// up and the hunt fails.
@(private = "file")
hunt_retry :: proc(economy: ^Economy, task: ^Walker_Task) -> bool {
	task.hunt.retries += 1
	return task.hunt.retries <= economy.config.trades.hunt_retries
}

// task_trade_update runs the trades' own phases for one step.
task_trade_update :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, landscape: ^Landscape_Set, index: int, seconds: f64, timing: Walker_Timing) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.config.trades
	world := &economy.animals
	#partial switch task.phase {
	case .Hunt_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			if !hunt_retry(economy, task) || !hunt_rewalk(economy, index, timing) { task_send_home(economy, session, index) }
			return
		}
		a := task.hunt.animal
		if a < 0 || a >= len(world.animals) || world.animals[a].state == .Gone || animal_hunt_kept(economy, &world.animals[a]) {
			// The target is gone (or now one of its species' last, kept:
			// animal_hunt_kept): search again (state 3 → 1).
			if !hunt_retry(economy, task) || !hunt_search(economy, index, timing) { task_send_home(economy, session, index) }
			return
		}
		ax, ay := animal_cell(&world.animals[a])
		d := cell_steps(walker.x, walker.y, ax, ay)
		if d > 1 && d >= config.hunt_throw_below {
			if !hunt_retry(economy, task) || !hunt_rewalk(economy, index, timing) { task_send_home(economy, session, index) }
			return
		}
		// State 3: stop it and strike (Prick) or throw (SpearThrow).
		animal_freeze(economy, a, config.hunt_freeze_ticks)
		ax, ay = animal_cell(&world.animals[a])
		d = cell_steps(walker.x, walker.y, ax, ay)
		task.hunt.x, task.hunt.y = ax, ay
		task.hunt.fired = false
		task.phase = .Hunt_Act
		if d <= 1 {
			task_play(task, SLOT_WORK, timing.work_seconds)
			task.hunt.event_at = timing.work_event_seconds
		} else {
			task_play(task, SLOT_WORK_ALT, timing.alt_seconds)
			flight := max(config.spear_flight_min_ticks, config.spear_flight_ticks_per_cell * d + config.spear_flight_add_ticks)
			task.hunt.event_at = timing.alt_event_seconds + original_ticks_to_seconds(f64(flight))
		}
	case .Hunt_Act:
		task.timer -= seconds
		if !task.hunt.fired && task.action_seconds - task.timer >= task.hunt.event_at - 1e-9 {
			task.hunt.fired = true
			// The first huntable animal on the target cell dies (0x45b0d9).
			// Of those, the first not one of its species' last (animal_hunt_kept).
			for &animal, i in world.animals {
				if animal.state == .Gone || !animal_huntable(world, &animal) || animal_hunt_kept(economy, &animal) { continue }
				if x, y := animal_cell(&animal); x != task.hunt.x || y != task.hunt.y { continue }
				animal_kill(economy, landscape, i)
				break
			}
		}
		if task.timer > 0 { return }
		// State 4: walk to the target cell and pick up a piece, if one lies there.
		if corpse := hunt_cadaver_at(economy, task.hunt.x, task.hunt.y); corpse >= 0 {
			task.resource = corpse
			task.phase = .To_Resource
			task.action = 0
			walker_send(&economy.pool, index, Path_Goal{x = task.hunt.x, y = task.hunt.y, accept_adjacent = true})
			return
		}
		task_send_home(economy, session, index)
	case .Fish_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived { economy.counts.path_failures += 1; task_send_home(economy, session, index); return }
		task.phase = .Fish_Act
		task.hunt.fired = false
		task.hunt.event_at = timing.work_event_seconds
		task_play(task, SLOT_WORK, timing.work_seconds)
	case .Fish_Act:
		task.timer -= seconds
		if !task.hunt.fired && task.action_seconds - task.timer >= task.hunt.event_at - 1e-9 {
			task.hunt.fired = true
			if animals_catch_fish(economy, task.hunt.region) {
				task.carry = GOOD_FOOD
				economy.counts.gathered[GOOD_FOOD] += 1
				economy.counts.trips += 1
			}
		}
		if task.timer > 0 { return }
		task_send_home(economy, session, index)
	case .Shear_Walk:
		if walker.motion != .Standing { return }
		counts := economy_shear_counts(economy, task.workplace)
		if !walker.arrived {
			economy.counts.path_failures += 1
			if counts != nil { counts.path_failures += 1 }
			task_send_home(economy, session, index)
			return
		}
		// A woolly sheep on his own cell, or the try fails.
		sheep := animal_at(economy, walker.x, walker.y, false, ANIMAL_SHEEP)
		if sheep < 0 {
			if counts != nil { counts.gone += 1 }
			task_send_home(economy, session, index)
			return
		}
		sheep_timing := job_timing(economy, ANIMAL_SHEEP)
		animal_work(economy, sheep, sheep_timing.work_seconds)
		task.hunt.animal = sheep
		task.hunt.fired = false
		task.hunt.event_at = timing.work_event_seconds
		task.phase = .Shear_Act
		task_play(task, SLOT_WORK, timing.work_seconds)
	case .Shear_Act:
		task.timer -= seconds
		if !task.hunt.fired && task.action_seconds - task.timer >= task.hunt.event_at - 1e-9 {
			task.hunt.fired = true
			// The woolly sheep on his cell is shorn (0x45b39a).
			if sheep := animal_at(economy, walker.x, walker.y, false, ANIMAL_SHEEP); sheep >= 0 {
				animal_set_job(economy, sheep, ANIMAL_SHEEP_NUDE)
				// It is set to its stand animation: its request ends.
				world.animals[sheep].state = .Deciding
				world.animals[sheep].timer = 0
				world.counts.shorn += 1
				if c := economy_shear_counts(economy, task.workplace); c != nil { c.shorn += 1 }
				task.carry = GOOD_WOOL
				economy.counts.gathered[GOOD_WOOL] += 1
				economy.counts.trips += 1
			}
		}
		if task.timer > 0 { return }
		task_send_home(economy, session, index)
	case .Sow_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived { economy.counts.path_failures += 1; task_send_home(economy, session, index); return }
		task.phase = .Sow_Act
		task.hunt.fired = false
		task.hunt.event_at = timing.alt_event_seconds
		task_play(task, SLOT_WORK_ALT, timing.alt_seconds)
	case .Sow_Act:
		task.timer -= seconds
		if !task.hunt.fired && task.action_seconds - task.timer >= task.hunt.event_at - 1e-9 {
			task.hunt.fired = true
			// A fresh random grain seedling, if the cell is not blocked (0x45b360).
			seeds := economy.grain_seeds[:]
			if len(seeds) > 0 && !walk_grid_extended(&economy.grid, task.hunt.x, task.hunt.y) {
				seed := int(seeds[animal_random(world) % len(seeds)])
				economy_place_element(economy, task.hunt.x, task.hunt.y, seed)
				economy.counts.sown += 1
				task_credit_work(economy, session, index)
			}
		}
		if task.timer > 0 { return }
		task_send_home(economy, session, index)
	}
}

// hunt_rewalk sends the hunter after his animal again (state 2's re-walk).
@(private = "file")
hunt_rewalk :: proc(economy: ^Economy, index: int, timing: Walker_Timing) -> bool {
	task := &economy.pool.walkers[index].task
	a := task.hunt.animal
	if a < 0 || a >= len(economy.animals.animals) || economy.animals.animals[a].state == .Gone {
		return hunt_search(economy, index, timing)
	}
	x, y := animal_cell(&economy.animals.animals[a])
	task.hunt.x, task.hunt.y = x, y
	walker_send(&economy.pool, index, Path_Goal{x = x, y = y, accept_adjacent = true})
	return true
}

// task_sow_begin starts the farmer's sowing when no ripe grain is in reach.
task_sow_begin :: proc(economy: ^Economy, landscape: ^Landscape_Set, index: int, timing: Walker_Timing) -> bool {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	door := economy.doors[task.workplace]
	x, y, found := sow_find(economy, landscape, door[0], door[1], job_search_steps(timing, economy.config.trades.sow_search_divisor), economy_workplace_player(economy, task.workplace))
	if !found { return false }
	hunt_reset(task)
	task.hunt.x, task.hunt.y = x, y
	task_go_out(economy, index, .Sow_Walk, Path_Goal{x = x, y = y, accept_adjacent = true})
	return true
}

// trade_deposit is what a delivered good adds at an animal trade's house: a
// Cadaver adds rate/10 tenths to both Pelt and Food (0x4572a3, 0x457324); the
// house's own product rate/10 tenths. false when the good is neither.
trade_deposit :: proc(economy: ^Economy, stock: ^House_Stock, good, tenths: int) -> bool {
	if good == GOOD_CADAVER {
		deposited := false
		for target in ([2]int{GOOD_PELT, GOOD_FOOD}) {
			if stock.capacity[target] <= 0 { continue }
			stock_add_tenths(stock, target, tenths)
			economy.counts.produced[target] += tenths
			stock.made[target] += tenths
			deposited = true
		}
		return deposited
	}
	if good == house_product(stock) {
		stock_add_tenths(stock, good, tenths)
		economy.counts.produced[good] += tenths
		stock.made[good] += tenths
		return true
	}
	return false
}
