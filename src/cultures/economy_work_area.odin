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
Work_Area :: struct {
	cx, cy, range: int,
	side:          int,
	// Steps from the centre per cell of the (2 range + 1)^2 box round it, -1
	// for a cell outside the area.
	dist:          []i16,
	// Past WORK_AREA_MAX_RANGE (a whole-map search) nothing is flooded and the
	// plain distance stands.
	open:          bool,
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

// work_area_has: the cell lies in the area.
work_area_has :: proc(area: ^Work_Area, x, y: int) -> bool {
	if area.open { return cell_steps(area.cx, area.cy, x, y) <= area.range }
	i := work_area_index(area, x, y)
	return i >= 0 && area.dist[i] >= 0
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
//     those growing back (nearest_resource).
// What others claimed and what lies near an enemy stay in: they are in range.
house_work_targets :: proc(economy: ^Economy, session: ^Job_Session, workplace, range: int, allocator := context.temp_allocator) -> [][2]int {
	targets := make([dynamic][2]int, allocator)
	if range <= 0 || workplace < 0 || workplace >= len(session.workplaces) || workplace >= len(economy.stocks) { return targets[:] }
	place := &session.workplaces[workplace]
	if place.building || place.destroyed || place.house < 0 || place.house >= len(session.book.houses) { return targets[:] }
	job := -1
	for j in session.book.houses[place.house].inhabitants { job = j; break }
	door := workplace < len(economy.doors) ? economy.doors[workplace] : [2]int{place.x, place.y}
	area := work_area_build(economy, door[0], door[1], range)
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
		for i in economy.resource_list {
			element := field.element[i]
			if element < 0 || field.timer[i] > 0 { continue }
			gives := int(field.lies_as[element]) == good || int(field.yields[element]) == good
			if int(element) < len(field.picks) && int(field.picks[element]) == good { gives = true }
			if !gives { continue }
			if x, y := int(field.x[i]), int(field.y[i]); work_area_has(&area, x, y) { append(&targets, [2]int{x, y}) }
		}
	}
	return targets[:]
}
