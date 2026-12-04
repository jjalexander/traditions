package cultures

// Water holes for wells. A well needs ground water of 10 on hex rings 1..3
// round it (research/production/wells_growth_planting.md §3). The original
// gets it there with the contractor's "Dig for water" orders: builders dig
// water holes, each adding 10 to the ground water of the terrain points
// round it (§2; observed in production/well_on_snow_probe.md).
//
// The engine has no water orders, by the user's rule
// (docs/research/production/well_digging_rule.md): a well may stand wherever
// enough holes could be dug round it, and its site takes the digging time on
// top of its BuildTime:
//
// - **Plan** (well_dig_plan): on ground already wet, none. Otherwise the
//   fewest holes that bring one terrain point, whose own cell lies on rings
//   1..3, to 10: 1 where its water is 0..5, 2 where it is 6..9 (each hole adds
//   10 and the sum wraps at 16, §2). Holes go on that point's cell or its 6
//   neighbours (the cells it counts holes on), on a cell a hole may go on
//   (0x41f407: unmarked, every neighbour unmarked or a hole), outside every
//   house and the well's own BaseArea, not in water, and not next to another
//   point already at 10, which a hole would wrap dry. No plan: `.No_Water`.
// - **Time** (construction_add_dig_time): one BuildRiver play (2003, 115
//   ticks in the builder's data [D]) a hole, in build steps, added to the
//   site's BuildTime (kept a multiple of its goods).
// - **Holes** (well_dig_holes): when the site is finished the plan is made
//   again from the ground as it is then and its holes are dug. They mark
//   `rtsm` and recompute the ground water round them (0x41f3b0, 0x41d606).

WELL_MAX_HOLES :: 2
SLOT_BUILD_RIVER :: 2003
// The `rtsm` marks: bit 0 a mark, & 0x30 the kind (0x10 a water hole).
DIG_HOLE_MARK :: ROAD_KIND_WATER | ROAD_MARK

Well_Dig_Plan :: struct {
	holes: [WELL_MAX_HOLES][2]int,
	count: int,
}

// road_layer_value: a cell's `rtsm` value in a road layer (two bytes per cell,
// little-endian); 0 off the map or without the layer. The map view reads the
// economy's layer through it too.
road_layer_value :: proc(roads: []u8, width, height, x, y: int) -> u16 {
	if x < 0 || y < 0 || x >= width || y >= height || len(roads) < width * height * 2 { return 0 }
	i := 2 * (y * width + x)
	return u16(roads[i]) | u16(roads[i + 1]) << 8
}

// road_kind: an `rtsm` value's kind (ROAD_KIND_BITS) as 0..3: road, water
// hole, snow.
road_kind :: proc(value: u16) -> int {
	return int(value & ROAD_KIND_BITS) >> 4
}

// economy_road_value: the cell's `rtsm` value; 0 off the map or without one.
economy_road_value :: proc(economy: ^Economy, x, y: int) -> u16 {
	return road_layer_value(economy.roads, economy.grid.width, economy.grid.height, x, y)
}

// economy_set_road_value writes the cell's `rtsm` value (the caller checked
// the cell is on the map and the layer is there).
economy_set_road_value :: proc(economy: ^Economy, x, y: int, value: u16) {
	i := 2 * (y * economy.grid.width + x)
	economy.roads[i] = u8(value & 0xff)
	economy.roads[i + 1] = u8(value >> 8)
}

// economy_water_hole: the cell is a dug water hole (0x41f5d4).
economy_water_hole :: proc(economy: ^Economy, x, y: int) -> bool {
	return ground_water_hole(economy_road_value(economy, x, y))
}

// economy_can_dig: a hole may go on the cell (0x41f407): the cell has no mark
// and every neighbour has none or is a hole.
economy_can_dig :: proc(economy: ^Economy, x, y: int) -> bool {
	if !walk_grid_inside(&economy.grid, x, y) || len(economy.roads) < economy.grid.width * economy.grid.height * 2 { return false }
	if economy_road_value(economy, x, y) & ROAD_MARK != 0 { return false }
	for nb in cell_neighbours(x, y) {
		value := economy_road_value(economy, nb[0], nb[1])
		if value & ROAD_MARK != 0 && !ground_water_hole(value) { return false }
	}
	return true
}

// economy_dig_hole marks the cell a water hole (0x41f3b0: (old & 0xff01) |
// 0x10 | 1) and recomputes the terrain points whose cell or its neighbours
// it is (0x41d606).
economy_dig_hole :: proc(economy: ^Economy, x, y: int) -> bool {
	if !economy_can_dig(economy, x, y) { return false }
	economy_set_road_value(economy, x, y, (economy_road_value(economy, x, y) & 0xff01) | DIG_HOLE_MARK)
	economy.counts.water_holes += 1
	layer := &economy.ground
	if layer.points_w == 0 || len(economy.ground_patterns.water_a) == 0 { return true }
	hx, hy, _, _ := ground_cell_point(x, y)
	for dy in -2 ..= 2 {
		for dx in -2 ..= 2 {
			ground_update_point(layer, economy.ground_patterns, economy.roads, hx + dx, hy + dy)
		}
	}
	return true
}

// well_holes_for: the holes a terrain point of this water needs to reach
// `needed`; WELL_MAX_HOLES + 1 when none get it there.
well_holes_for :: proc(water, needed: int) -> int {
	for k in 1 ..= WELL_MAX_HOLES {
		if (water + GROUND_HOLE_BONUS * k) & int(GROUND_NIBBLE) >= needed { return k }
	}
	return WELL_MAX_HOLES + 1
}

// well_hole_fits: a hole for the well at (ax, ay) may go on (x, y), raising
// the point on cell `target`.
@(private = "file")
well_hole_fits :: proc(economy: ^Economy, element, ax, ay, x, y: int, target: [2]int, clear := Clear_Mode.None) -> bool {
	grid := &economy.grid
	if !walk_grid_inside(grid, x, y) || !economy_can_dig(economy, x, y) { return false }
	i := y * grid.width + x
	if construction_covers(economy, i, clear) > 0 || grid.flags[i] & WALK_UNBUILDABLE != 0 { return false }
	if element >= 0 && economy.landscape != nil {
		for run in landscape_area(economy.landscape, economy.landscape.elements[element].base_area) {
			for offset_x in run.x ..< run.x + run.count {
				if cx, cy := footprint_cell(ax, ay, offset_x, run.row); cx == x && cy == y { return false }
			}
		}
	}
	// Every other point that counts this cell, wet already, would wrap.
	needed := economy.config.trades.well_water_needed
	for d in -1 ..< 6 {
		cx, cy := x, y
		if d >= 0 { cx, cy = hex_step(x, y, d) }
		if cx == target[0] && cy == target[1] { continue }
		if _, _, sx, sy := ground_cell_point(cx, cy); sx != 0 || sy != 0 { continue }
		if ground_water(&economy.ground, cx, cy) >= needed { return false }
	}
	return true
}

// well_dig_plan: the holes a well at (x, y) of footprint `element` needs
// (count 0 on wet ground); ok false when no holes get water there.
well_dig_plan :: proc(economy: ^Economy, element, x, y: int, clear := Clear_Mode.None) -> (plan: Well_Dig_Plan, ok: bool) {
	if well_has_water(economy, x, y) { return {}, true }
	config := &economy.config.trades
	best := WELL_MAX_HOLES + 1
	for r in 1 ..= config.well_rings {
		for i in 0 ..< 6 * r {
			rx, ry := hex_ring_cell(x, y, r, i)
			if !walk_grid_inside(&economy.grid, rx, ry) { continue }
			hx, hy, sx, sy := ground_cell_point(rx, ry)
			if sx != 0 || sy != 0 { continue }
			k := well_holes_for(ground_water(&economy.ground, rx, ry), config.well_water_needed)
			if k >= best { continue }
			// The point counts holes on its own cell and that cell's neighbours.
			cx, cy := ground_point_cell(hx, hy)
			candidate: Well_Dig_Plan
			for d in -1 ..< 6 {
				hole_x, hole_y := cx, cy
				if d >= 0 { hole_x, hole_y = hex_step(cx, cy, d) }
				if !well_hole_fits(economy, element, x, y, hole_x, hole_y, {cx, cy}, clear) { continue }
				candidate.holes[candidate.count] = {hole_x, hole_y}
				candidate.count += 1
				if candidate.count == k { break }
			}
			if candidate.count == k { plan, best = candidate, k }
		}
	}
	return plan, best <= WELL_MAX_HOLES
}

// well_dig_holes digs a finished well's holes, planned from the ground as it
// is now; false when no plan gets it water any more.
well_dig_holes :: proc(economy: ^Economy, houses: ^House_Set, workplace: int) -> bool {
	if !economy.has_world { return false }
	x, y := economy_house_anchor(economy, workplace)
	element, found := construction_footprint(economy, houses, economy_house_type(economy, workplace))
	plan, ok := well_dig_plan(economy, found ? element : -1, x, y)
	if !ok { return false }
	for i in 0 ..< plan.count { economy_dig_hole(economy, plan.holes[i][0], plan.holes[i][1]) }
	return true
}

// construction_dig_steps: build steps one water hole takes (one BuildRiver,
// rounded up to whole steps).
construction_dig_steps :: proc(config: ^Construction_Config) -> int {
	step := max(config.step_ticks, 1)
	return (config.dig_ticks + step - 1) / step
}

// construction_add_dig_time lengthens a well's new site by the holes its
// ground needs, keeping BuildTime a multiple of the site's goods (each good
// used adds BuildTime / n steps to the budget).
construction_add_dig_time :: proc(economy: ^Economy, houses: ^House_Set, house, x, y: int, build: ^House_Build) {
	if !build.building || !economy.has_world || !house_is_well(houses, house) { return }
	element, found := construction_footprint(economy, houses, house)
	plan, ok := well_dig_plan(economy, found ? element : -1, x, y)
	if !ok || plan.count == 0 { return }
	config := &economy.config.construction
	bt := build.build_time + plan.count * construction_dig_steps(config)
	if build.n > 0 && bt % build.n != 0 { bt += build.n - bt % build.n }
	build.build_time = bt
	build.dig_holes = plan.count
}

// construction_read_dig_ticks reads BuildRiver's length from the trainee
// builder's animation: frames x (12 / Speed) ticks x Replays, as BuildHouse's
// 21 x 1 x 10 = 210 [D]; false when the data lacks it (the config's guess
// stays).
construction_read_dig_ticks :: proc(economy: ^Economy, creatures: ^Creature_Set, animations: ^Animation_Set) -> bool {
	for &creature in creatures.types {
		if !creature.has_master_job || creature.master_job != JOB_BUILDER_TRAINEE { continue }
		entry, found := creature_slot(creatures, &creature, SLOT_BUILD_RIVER, false)
		if !found || entry.count == 0 { continue }
		for &animation in animations.animations {
			if !entry_name_equal(animation.name, entry.names[0]) || animation.frames <= 0 { continue }
			replays := len(animation.replays) > 0 ? max(animation.replays[0], 1) : 1
			economy.config.construction.dig_ticks = animation.frames * animation_ticks_per_frame(&animation) * replays
			return true
		}
	}
	return false
}
