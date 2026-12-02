package cultures

// A house's working area (the user's rule: unwalkable cells limit it): the
// cells its men reach from the centre (the door) within `range` steps walking
// round what blocks the way (water, cliffs, the map's border, houses, trees),
// not the straight-line circle of `range` cell steps the searches used before.
// On open ground the two are the same, since one step is one cell step. A
// blocked cell next to a reached one is in the area too (a tree is felled, a
// shore fished, an animal speared from beside it) but is not walked through.
// The original's search radius is a plain distance (animal_trades.md 3) [I:
// whether it also walks is not read]; this is the user's rule.
// A woodcutter's area also takes in the parts of his player's settlement it
// touches (house_work_area, work_area_join_zone; the user's rule).
Work_Area :: struct {
	cx, cy, range: int,
	side:          int,
	// Steps from the centre per cell of the (2 range + 1)^2 box round it, -1
	// for a cell outside the area.
	dist:          []i16,
	// Past WORK_AREA_MAX_RANGE (a whole-map search) nothing is flooded and the
	// plain distance stands.
	open:          bool,
	// Cells joined beyond the flood (work_area_join_zone), true per cell of the
	// join_w x join_h box from (join_x, join_y); nil for none.
	joined:         []bool,
	join_x, join_y: int,
	join_w, join_h: int,
}

WORK_AREA_MAX_RANGE :: 255

// work_area_build floods the area from (cx, cy) over the walk grid.
work_area_build :: proc(economy: ^Economy, cx, cy, range: int, allocator := context.temp_allocator) -> Work_Area {
	area := Work_Area{cx = cx, cy = cy, range = max(range, 0)}
	if area.range > WORK_AREA_MAX_RANGE { area.open = true; return area }
	area.side = 2 * area.range + 1
	area.dist = make([]i16, area.side * area.side, allocator)
	for &d in area.dist { d = -1 }
	grid := &economy.grid
	if !walk_grid_inside(grid, cx, cy) { return area }
	queue := make([dynamic][2]int, 0, 256, allocator)
	area.dist[work_area_index(&area, cx, cy)] = 0
	append(&queue, [2]int{cx, cy})
	for head := 0; head < len(queue); head += 1 {
		c := queue[head]
		d := int(area.dist[work_area_index(&area, c[0], c[1])])
		if d >= area.range { continue }
		for direction in 0 ..< 6 {
			nx, ny := hex_step(c[0], c[1], direction)
			i := work_area_index(&area, nx, ny)
			if i < 0 || area.dist[i] >= 0 || !walk_grid_inside(grid, nx, ny) { continue }
			area.dist[i] = i16(d + 1)
			if !walk_grid_blocked(grid, nx, ny) { append(&queue, [2]int{nx, ny}) }
		}
	}
	return area
}

work_area_index :: proc(area: ^Work_Area, x, y: int) -> int {
	lx, ly := x - area.cx + area.range, y - area.cy + area.range
	if lx < 0 || ly < 0 || lx >= area.side || ly >= area.side { return -1 }
	return ly * area.side + lx
}

// work_area_has: the cell lies in the area, flooded or joined.
work_area_has :: proc(area: ^Work_Area, x, y: int) -> bool {
	if work_area_reached(area, x, y) { return true }
	if area.joined == nil { return false }
	lx, ly := x - area.join_x, y - area.join_y
	return lx >= 0 && ly >= 0 && lx < area.join_w && ly < area.join_h && area.joined[ly * area.join_w + lx]
}

// work_area_reached: the flood from the centre reached the cell.
work_area_reached :: proc(area: ^Work_Area, x, y: int) -> bool {
	if area.open { return cell_steps(area.cx, area.cy, x, y) <= area.range }
	i := work_area_index(area, x, y)
	return i >= 0 && area.dist[i] >= 0
}

// work_area_join_zone joins to the area the parts of a zone that touch it.
// The zone is the cells within `steps` cell steps of one of `cells` (a
// player's buildings' ground, Building_Ground.settled), by plain distance;
// its parts are what joins up walking from cell to cell within it, so a part
// stops at ground nobody can walk (water, a cliff), and a blocked cell next
// to a walked one is in it, as in the flood. A part touches the area where
// one of its open cells lies in the area or next to an open cell of it.
work_area_join_zone :: proc(economy: ^Economy, area: ^Work_Area, cells: [][2]int, steps: int, allocator := context.temp_allocator) {
	grid := &economy.grid
	if len(cells) == 0 || steps <= 0 || grid.width <= 0 || grid.height <= 0 { return }
	open :: proc(grid: ^Walk_Grid, x, y: int) -> bool { return !walk_grid_blocked(grid, x, y) }
	// The zone's box: the cells' bounds and `steps` round them, on the map.
	pad := steps + 1
	x0, y0, x1, y1 := max(int), max(int), min(int), min(int)
	for c in cells { x0, y0, x1, y1 = min(x0, c[0]), min(y0, c[1]), max(x1, c[0]), max(y1, c[1]) }
	x0, y0 = max(x0 - pad, 0), max(y0 - pad, 0)
	x1, y1 = min(x1 + pad, grid.width - 1), min(y1 + pad, grid.height - 1)
	if x0 > x1 || y0 > y1 { return }
	w, h := x1 - x0 + 1, y1 - y0 + 1
	zone := make([]bool, w * h, allocator)
	for c in cells {
		for y in max(c[1] - steps, y0) ..= min(c[1] + steps, y1) {
			for x in max(c[0] - pad, x0) ..= min(c[0] + pad, x1) {
				if cell_steps(c[0], c[1], x, y) <= steps { zone[(y - y0) * w + x - x0] = true }
			}
		}
	}
	// Seeds: the zone's open cells in the area or next to an open cell of it;
	// they lie within one step of the flood's box.
	sx0, sy0, sx1, sy1 := x0, y0, x1, y1
	if !area.open {
		sx0, sy0 = max(sx0, area.cx - area.range - 1), max(sy0, area.cy - area.range - 1)
		sx1, sy1 = min(sx1, area.cx + area.range + 1), min(sy1, area.cy + area.range + 1)
	}
	joined := make([]bool, w * h, allocator)
	queue := make([dynamic][2]int, 0, 256, allocator)
	for y in sy0 ..= sy1 {
		for x in sx0 ..= sx1 {
			i := (y - y0) * w + x - x0
			if !zone[i] || joined[i] || !open(grid, x, y) { continue }
			touches := work_area_reached(area, x, y)
			for direction in 0 ..< 6 {
				if touches { break }
				nx, ny := hex_step(x, y, direction)
				touches = walk_grid_inside(grid, nx, ny) && open(grid, nx, ny) && work_area_reached(area, nx, ny)
			}
			if !touches { continue }
			joined[i] = true
			append(&queue, [2]int{x, y})
		}
	}
	if len(queue) == 0 { return }
	for head := 0; head < len(queue); head += 1 {
		c := queue[head]
		for direction in 0 ..< 6 {
			nx, ny := hex_step(c[0], c[1], direction)
			if nx < x0 || ny < y0 || nx > x1 || ny > y1 { continue }
			i := (ny - y0) * w + nx - x0
			if !zone[i] || joined[i] { continue }
			joined[i] = true
			if open(grid, nx, ny) { append(&queue, [2]int{nx, ny}) }
		}
	}
	area.joined, area.join_x, area.join_y, area.join_w, area.join_h = joined, x0, y0, w, h
}

// house_work_area is the working area of a house's men round (cx, cy), its
// door: the walked area of `range` steps, and for a woodcutter's house the
// parts of his player's settlement it touches: the cells within
// woodcutters.settlement_steps of his buildings' ground, sites included,
// woodcutters' houses not (Building_Ground.settled, work_area_join_zone; the
// user's rules). `ground` gives that ground when the caller has read it
// (player_building_ground); without `houses` there is none.
house_work_area :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, workplace, cx, cy, range: int, ground: ^Building_Ground = nil) -> Work_Area {
	area := work_area_build(economy, cx, cy, range)
	steps := economy.config.trades.settlement_steps
	if steps <= 0 || houses == nil || workplace < 0 || workplace >= len(session.workplaces) { return area }
	if good, gathers := house_gathers_from_land(economy, workplace); !gathers || good != GOOD_WOOD { return area }
	settled: [][2]int
	if ground != nil && len(ground.all) > 0 {
		settled = ground.settled
	} else {
		settled = player_building_ground(economy, session, houses, session.workplaces[workplace].player).settled
	}
	work_area_join_zone(economy, &area, settled, steps)
	return area
}

// house_work_targets lists the cells of what a house's men work at within
// the area of `range` steps round its door, for the selected house's highlight
// [O: the user wants the resources in range shown when a building is
// selected]. By its first trade, as the searches pick them:
//   - a hunter: carcass pieces and huntable animals on land (hunt_find);
//   - a shepherd: sheep (sheep_find);
//   - a fisher: the fish water off the shore cells (fish_find);
//   - a gatherer (stonemason, woodcutter, collector, farmer): the placements
//     that give his good, standing, lying or picked where they stand, not
//     those growing back (nearest_resource); with `houses`, a woodcutter's
//     area takes in the settlement it touches, and the fruit trees he spares
//     (fruit_tree_spared) are left out.
// What others claimed and what lies near an enemy stay in: they are in range.
house_work_targets :: proc(economy: ^Economy, session: ^Job_Session, workplace, range: int, houses: ^House_Set = nil, allocator := context.temp_allocator) -> [][2]int {
	targets := make([dynamic][2]int, allocator)
	if range <= 0 || workplace < 0 || workplace >= len(session.workplaces) || workplace >= len(economy.stocks) { return targets[:] }
	place := &session.workplaces[workplace]
	if place.building || place.destroyed || place.house < 0 || place.house >= len(session.book.houses) { return targets[:] }
	job := -1
	for j in session.book.houses[place.house].inhabitants { job = j; break }
	door := workplace < len(economy.doors) ? economy.doors[workplace] : [2]int{place.x, place.y}
	ground: Building_Ground
	if houses != nil { ground = player_building_ground(economy, session, houses, place.player) }
	area := house_work_area(economy, session, houses, workplace, door[0], door[1], range, &ground)
	field := &economy.resources
	world := &economy.animals
	switch {
	case job_is_hunter(job):
		for i in economy.resource_list {
			element := field.element[i]
			if element < 0 || int(field.lies_as[element]) != GOOD_CADAVER { continue }
			if x, y := int(field.x[i]), int(field.y[i]); work_area_has(&area, x, y) { append(&targets, [2]int{x, y}) }
		}
		for &animal in world.animals {
			if animal.state == .Gone || !animal_huntable(world, &animal) || animal_hunt_kept(economy, &animal) { continue }
			x, y := animal_cell(&animal)
			if walk_grid_inside(&economy.grid, x, y) && economy.grid.flags[y * economy.grid.width + x] & WALK_WATER != 0 { continue }
			if work_area_has(&area, x, y) { append(&targets, [2]int{x, y}) }
		}
	case job_is_shepherd(job):
		for &animal in world.animals {
			if animal.state == .Gone || animal.job != ANIMAL_SHEEP { continue }
			if x, y := animal_cell(&animal); work_area_has(&area, x, y) { append(&targets, [2]int{x, y}) }
		}
	case job_is_fisher(job):
		seen := make(map[[2]int]bool, 64, context.temp_allocator)
		for r in 0 ..= range {
			for i in 0 ..< max(6 * r, 1) {
				x, y := hex_ring_cell(door[0], door[1], r, i)
				if !work_area_has(&area, x, y) { continue }
				wx, wy, _, ok := fish_shore_water(economy, x, y)
				if !ok || seen[{wx, wy}] { continue }
				seen[{wx, wy}] = true
				append(&targets, [2]int{wx, wy})
			}
		}
	case:
		good, gathers := house_gathers_from_land(economy, workplace)
		if !gathers { break }
		spare := good == GOOD_WOOD && houses != nil
		for i in economy.resource_list {
			element := field.element[i]
			if element < 0 || field.timer[i] > 0 { continue }
			lies := int(field.lies_as[element]) == good
			gives := lies || int(field.yields[element]) == good
			if int(element) < len(field.picks) && int(field.picks[element]) == good { gives = true }
			if !gives { continue }
			x, y := int(field.x[i]), int(field.y[i])
			if !work_area_has(&area, x, y) { continue }
			if spare && !lies && resource_fruit_tree(field, int(element)) && fruit_tree_spared(economy, &ground, x, y) { continue }
			append(&targets, [2]int{x, y})
		}
	}
	return targets[:]
}
