package cultures

// Spots reserved for a house while woodcutters clear their trees.
//
// A computer player picks the best spot for a house as if no trees stood
// (construction_check_place with clear_trees), reserves it with
// Command_Plan_Site and places the site once the ground is free; meanwhile
// his woodcutters fell the trees and take the logs on it before any other
// [O: the user: "the bot should decide the best position for a building while
// ignoring trees and if that position is blocked by trees, woodcutter should
// prioritize clearing it before construction can begin"]. The original has no
// such order (its scout's "Clear forest" burns trees round a spot instead,
// research/production/wells_growth_planting.md §6.5); the human cannot give
// it.

// Site_Clearing: a reserved spot, the player's, for a house of type `house`
// anchored at x, y, since `since` seconds.
Site_Clearing :: struct {
	player, house, x, y: int,
	since:               f64,
}

// CLEARING_NEAR: two anchors farther apart than this many steps cannot touch
// (no house or tree reaches that far from its anchor). Policy.
CLEARING_NEAR :: 16

// clearing_area_cells lists an element's BaseArea (base) or ExtendedArea
// cells placed at x, y.
clearing_area_cells :: proc(set: ^Landscape_Set, element, x, y: int, base: bool, out: ^[dynamic][2]int) {
	if element < 0 || element >= len(set.elements) { return }
	entry := &set.elements[element]
	for run in landscape_area(set, base ? entry.base_area : entry.extended_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			append(out, [2]int{cx, cy})
		}
	}
}

// clearing_touch: one element's BaseArea meets the other's ExtendedArea, or
// the other way round: the test construction_check_place makes between a
// house and what covers its ground.
clearing_touch :: proc(set: ^Landscape_Set, a, ax, ay, b, bx, by: int) -> bool {
	if cell_steps(ax, ay, bx, by) > CLEARING_NEAR { return false }
	a_base := make([dynamic][2]int, context.temp_allocator)
	a_ext := make([dynamic][2]int, context.temp_allocator)
	b_base := make([dynamic][2]int, context.temp_allocator)
	b_ext := make([dynamic][2]int, context.temp_allocator)
	clearing_area_cells(set, a, ax, ay, true, &a_base)
	clearing_area_cells(set, a, ax, ay, false, &a_ext)
	clearing_area_cells(set, b, bx, by, true, &b_base)
	clearing_area_cells(set, b, bx, by, false, &b_ext)
	for p in a_base { for q in b_ext { if p == q { return true } } }
	for p in a_ext { for q in b_base { if p == q { return true } } }
	return false
}

// clearing_overlaps: a house of type `house` at x, y would take ground of a
// reserved spot, other than the player's own reservation of that very house
// there (which the site replaces).
clearing_overlaps :: proc(economy: ^Economy, houses: ^House_Set, player, house, x, y: int) -> bool {
	if len(economy.clearings) == 0 || economy.landscape == nil { return false }
	element, found := construction_footprint(economy, houses, house)
	if !found { return false }
	for &c in economy.clearings {
		if c.player == player && c.house == house && c.x == x && c.y == y { continue }
		if cell_steps(c.x, c.y, x, y) > CLEARING_NEAR { continue }
		other, ok := construction_footprint(economy, houses, c.house)
		if ok && clearing_touch(economy.landscape, element, x, y, other, c.x, c.y) { return true }
	}
	return false
}

// clearing_find: the player's reservation at x, y, -1 for none.
clearing_find :: proc(economy: ^Economy, player, x, y: int) -> int {
	for &c, i in economy.clearings {
		if c.player == player && c.x == x && c.y == y { return i }
	}
	return -1
}

// clearing_mark_all sets WALK_PLANNED on every reserved spot's ExtendedArea
// and nowhere else.
clearing_mark_all :: proc(economy: ^Economy, houses: ^House_Set) {
	grid := &economy.grid
	for &f in grid.flags { f &~= WALK_PLANNED }
	if economy.landscape == nil { return }
	cells := make([dynamic][2]int, context.temp_allocator)
	for &c in economy.clearings {
		element, found := construction_footprint(economy, houses, c.house)
		if !found { continue }
		clear(&cells)
		clearing_area_cells(economy.landscape, element, c.x, c.y, false, &cells)
		for p in cells {
			if walk_grid_inside(grid, p[0], p[1]) { grid.flags[p[1] * grid.width + p[0]] |= WALK_PLANNED }
		}
	}
}

// clearing_add carries out a checked Command_Plan_Site.
clearing_add :: proc(economy: ^Economy, houses: ^House_Set, player, house, x, y: int) {
	append(&economy.clearings, Site_Clearing{player = player, house = house, x = x, y = y, since = economy.seconds})
	clearing_mark_all(economy, houses)
}

// clearing_remove drops the player's reservation at x, y, if any.
clearing_remove :: proc(economy: ^Economy, houses: ^House_Set, player, x, y: int) {
	i := clearing_find(economy, player, x, y)
	if i < 0 { return }
	ordered_remove(&economy.clearings, i)
	clearing_mark_all(economy, houses)
}

// clearing_target is, for a woodcutter of the player working from `door`
// within `range` steps, what to take first: the nearest tree or log on one of
// his player's reserved spots (or, for a well, on the cells its water holes
// would be dug) that he can reach; where none on a spot can be reached yet,
// or the spot is free but still waits (its door walled in by trees), the
// reachable one nearest to that spot, so he cuts his way in. -1 when no
// reserved spot of his lies within his reach. `on_spot` tells which.
clearing_target :: proc(economy: ^Economy, houses: ^House_Set, task: ^Walker_Task, player, door_x, door_y, range: int) -> (target: int, on_spot: bool) {
	if len(economy.clearings) == 0 || economy.landscape == nil || houses == nil { return -1, false }
	field := &economy.resources
	set := economy.landscape
	area: Work_Area
	built := false
	best, best_distance := -1, max(int)
	best_on := false
	cells := make([dynamic][2]int, context.temp_allocator)
	for &c in economy.clearings {
		if c.player != player || cell_steps(door_x, door_y, c.x, c.y) > range + CLEARING_NEAR { continue }
		element, found := construction_footprint(economy, houses, c.house)
		if !found { continue }
		if !built { area = work_area_build(economy, door_x, door_y, range); built = true }
		// A well's holes need ground no object covers (well_hole_fits).
		holes: Well_Dig_Plan
		if house_is_well(houses, c.house) { holes, _ = well_dig_plan(economy, element, c.x, c.y, true) }
		// On the spot first, then the nearest to it.
		spot, spot_distance := -1, max(int)
		toward, toward_distance := -1, max(int)
		for i in economy.resource_list {
			e := int(field.element[i])
			if e < 0 || e >= len(economy.clearable) || !economy.clearable[e] { continue }
			x, y := int(field.x[i]), int(field.y[i])
			if cell_steps(x, y, c.x, c.y) > CLEARING_NEAR { continue }
			touches := clearing_touch(set, e, x, y, element, c.x, c.y)
			if !touches && holes.count > 0 {
				clear(&cells)
				clearing_area_cells(set, e, x, y, true, &cells)
				hit: for p in cells {
					for h in holes.holes[:holes.count] { if p == h { touches = true; break hit } }
				}
			}
			if !touches { continue }
			if field.claimed[i] >= 0 || field.timer[i] > 0 || !work_area_has(&area, x, y) { continue }
			if clearing_unreachable(task, i) || economy_near_enemy(economy, player, x, y) { continue }
			if d := cell_distance(door_x, door_y, x, y); d < spot_distance { spot, spot_distance = i, d }
		}
		if spot < 0 {
			for i in economy.resource_list {
				e := int(field.element[i])
				if e < 0 || e >= len(economy.clearable) || !economy.clearable[e] { continue }
				if field.claimed[i] >= 0 || field.timer[i] > 0 { continue }
				x, y := int(field.x[i]), int(field.y[i])
				if !work_area_has(&area, x, y) || clearing_unreachable(task, i) || economy_near_enemy(economy, player, x, y) { continue }
				if d := cell_distance(c.x, c.y, x, y); d < toward_distance { toward, toward_distance = i, d }
			}
			if toward >= 0 {
				if d := cell_distance(door_x, door_y, int(field.x[toward]), int(field.y[toward])); d < best_distance && !best_on { best, best_distance = toward, d }
			}
			continue
		}
		// What lies on a spot beats cutting toward another.
		if !best_on || spot_distance < best_distance { best, best_distance, best_on = spot, spot_distance, true }
	}
	return best, best_on
}

@(private = "file")
clearing_unreachable :: proc(task: ^Walker_Task, placement: int) -> bool {
	for u in task.unreachable { if u == placement { return true } }
	return false
}
