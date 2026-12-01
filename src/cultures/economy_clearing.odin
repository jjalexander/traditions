package cultures

// Spots reserved for a house while woodcutters clear their trees.
//
// A computer player picks the best spot for a house as if no trees stood
// (construction_check_place with Clear_Mode.Trees), reserves it with
// Command_Plan_Site and places the site once the ground is free; meanwhile
// his woodcutters fell the trees and take the logs on it before any other
// [O: the user: "the bot should decide the best position for a building while
// ignoring trees and if that position is blocked by trees, woodcutter should
// prioritize clearing it before construction can begin"]. The original has no
// such order (its scout's "Clear forest" burns trees round a spot instead,
// research/production/wells_growth_planting.md §6.5); the human cannot give
// it.

//
// A player (the human too) may also place a site where only what can be
// gathered at that moment stands in the way: grown trees, logs, ripe bushes,
// stone, clay, goods piles; not a seedling or an unripe bush [O: the user:
// "the player should also be able to set the construction site on resources
// that can be gathered at that moment"]. The spot is reserved the same way
// (`auto`), his gatherers of those goods clear it first, and the engine
// places the site as soon as the ground is free (clearing_update). The
// original refuses such a spot.

// Clear_Mode: what the placement check counts as gone. Trees: the trees and
// logs a woodcutter takes away (a computer player's reservation). Gatherable:
// everything a gatherer can take at that moment (Command_Place_Site).
Clear_Mode :: enum u8 { None, Trees, Gatherable }

// Site_Clearing: a reserved spot, the player's, for a house of type `house`
// anchored at x, y, since `since` seconds. `auto`: placed by Command_Place_Site,
// so the engine places the site once the spot is free; otherwise a computer
// player's Command_Plan_Site, which it places itself.
Site_Clearing :: struct {
	player, house, x, y: int,
	since:               f64,
	auto:                bool,
}

// clearing_update, once a game second: every `auto` reservation whose ground
// is free now (the placement check with nothing counted as gone) becomes its
// site.
clearing_update :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set) {
	for i := 0; i < len(economy.clearings); {
		c := economy.clearings[i]
		if !c.auto || construction_check_place(economy, session, houses, c.player, c.house, c.x, c.y) != .None { i += 1; continue }
		ordered_remove(&economy.clearings, i)
		economy_add_house(economy, session, houses, c.player, c.house, c.x, c.y, true)
		economy.clearings_placed += 1
	}
}

// CLEARING_NEAR: two anchors farther apart than this many steps cannot touch
// (no house or tree reaches that far from its anchor). Policy.
CLEARING_NEAR :: 16

// CLEARING_REACH_FACTOR: a gatherer clears a reserved spot this many times
// as far from his door as he searches for other work, so a spot beyond his
// tent's own ground still gets cleared when no new tent can go up beside it
// [O: the user: the Vikings' barracks spot waited in uncut trees while their
// only woodcutters, 3/3 and no free men for a second tent, worked closer to
// home]. Policy [A].
CLEARING_REACH_FACTOR :: 2

// clearing_reach: how far from his door a gatherer whose search reaches
// `range` steps clears reserved spots.
clearing_reach :: proc(range: int) -> int {
	return range * CLEARING_REACH_FACTOR
}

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

// clearing_add carries out a checked Command_Plan_Site. Seedlings may still
// take the spot (trees do not keep to people's plans, the user's rule); a
// woodcutter cuts them as he clears it.
clearing_add :: proc(economy: ^Economy, houses: ^House_Set, player, house, x, y: int, auto := false) {
	append(&economy.clearings, Site_Clearing{player = player, house = house, x = x, y = y, since = economy.seconds, auto = auto})
}

// clearing_remove drops the player's reservation at x, y, if any.
clearing_remove :: proc(economy: ^Economy, houses: ^House_Set, player, x, y: int) {
	i := clearing_find(economy, player, x, y)
	if i < 0 { return }
	ordered_remove(&economy.clearings, i)
}

// clearing_far_woodcutter: the player's woodcutter's house with a worker
// whose door lies nearest (x, y), the lowest workplace on a tie; -1 for none.
clearing_far_woodcutter :: proc(economy: ^Economy, session: ^Job_Session, player, x, y: int) -> int {
	best, best_distance := -1, max(int)
	for &place, w in session.workplaces {
		if place.player != player || place.destroyed || place.building || place.workers <= 0 || w >= len(economy.stocks) { continue }
		if good, gathers := house_gathers_from_land(economy, w); !gathers || good != GOOD_WOOD { continue }
		door := w < len(economy.doors) ? economy.doors[w] : [2]int{place.x, place.y}
		if d := cell_steps(door[0], door[1], x, y); d < best_distance { best, best_distance = w, d }
	}
	return best
}

// clearing_target is, for a gatherer of the player working at `workplace`
// from `door` whose search reaches `range` steps (clearing_reach of it for
// spots), what to take first: the nearest tree or log on one of his player's
// reserved spots (or, for a well, on the cells its water holes would be dug)
// that he can reach; where none on a spot can be reached yet, or the spot is
// free but still waits (its door walled in by trees), the reachable one
// nearest to that spot, so he cuts his way in. -1 when no reserved spot of
// his lies within his reach. `on_spot` tells which. Any gatherer takes what
// gives his good on a spot (a stone collector the stone, a fruit gatherer the
// ripe bush); only a woodcutter cuts his way in. A spot beyond the reach of
// his door is cleared by the woodcutters of the player's woodcutter's house
// nearest it (clearing_far_woodcutter), however far that is [O: the user:
// "woodcutters should be able to go outside their work ranges to clear trees
// blocking a building site"]; what they take there is looked for within
// 2 CLEARING_NEAR of the spot by plain distance, and a tree they cannot walk
// to is left out once tried (task.unreachable).
clearing_target :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, task: ^Walker_Task, player, workplace, good, door_x, door_y, range: int) -> (target: int, on_spot: bool) {
	if len(economy.clearings) == 0 || economy.landscape == nil || houses == nil { return -1, false }
	reach := clearing_reach(range)
	field := &economy.resources
	set := economy.landscape
	area: Work_Area
	built := false
	best, best_distance := -1, max(int)
	best_on := false
	cells := make([dynamic][2]int, context.temp_allocator)
	for &c in economy.clearings {
		if c.player != player { continue }
		near := cell_steps(door_x, door_y, c.x, c.y) <= reach + CLEARING_NEAR
		if !near && (good != GOOD_WOOD || session == nil || clearing_far_woodcutter(economy, session, player, c.x, c.y) != workplace) { continue }
		element, found := construction_footprint(economy, houses, c.house)
		if !found { continue }
		if near && !built { area = work_area_build(economy, door_x, door_y, reach); built = true }
		// A well's holes need ground no object covers (well_hole_fits).
		holes: Well_Dig_Plan
		if house_is_well(houses, c.house) { holes, _ = well_dig_plan(economy, element, c.x, c.y, c.auto ? .Gatherable : .Trees) }
		// On the spot first, then the nearest to it.
		spot, spot_distance := -1, max(int)
		toward, toward_distance := -1, max(int)
		for i in economy.resource_list {
			e := int(field.element[i])
			// A woodcutter also cuts the saplings on a spot, for nothing.
			if !clearing_gives(economy, e, good) && !(good == GOOD_WOOD && clearing_sapling(economy, e)) { continue }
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
			if field.claimed[i] >= 0 || field.timer[i] > 0 || (near && !work_area_has(&area, x, y)) { continue }
			if clearing_unreachable(task, i) || economy_near_enemy(economy, player, x, y) { continue }
			if d := cell_distance(door_x, door_y, x, y); d < spot_distance { spot, spot_distance = i, d }
		}
		if spot < 0 {
			if good != GOOD_WOOD { continue }
			for i in economy.resource_list {
				e := int(field.element[i])
				if !clearing_gives(economy, e, GOOD_WOOD) { continue }
				if field.claimed[i] >= 0 || field.timer[i] > 0 { continue }
				x, y := int(field.x[i]), int(field.y[i])
				if near ? !work_area_has(&area, x, y) : cell_steps(x, y, c.x, c.y) > 2 * CLEARING_NEAR { continue }
				if clearing_unreachable(task, i) || economy_near_enemy(economy, player, x, y) { continue }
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

// clearing_gives: element e gives the good to a gatherer now, lying (a log, a
// pile) or worked (a grown tree, a rock, a ripe bush).
clearing_gives :: proc(economy: ^Economy, e, good: int) -> bool {
	field := &economy.resources
	if e < 0 || e >= len(field.lies_as) || good < 0 { return false }
	return int(field.lies_as[e]) == good || int(field.yields[e]) == good
}

// clearing_sapling: element e is a seedling or young tree (Economy.sapling).
clearing_sapling :: proc(economy: ^Economy, e: int) -> bool {
	return e >= 0 && e < len(economy.sapling) && economy.sapling[e]
}

@(private = "file")
clearing_unreachable :: proc(task: ^Walker_Task, placement: int) -> bool {
	for u in task.unreachable { if u == placement { return true } }
	return false
}
