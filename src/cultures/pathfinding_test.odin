package cultures

import "core:testing"

@(test)
cell_neighbours_are_symmetric_and_half_a_cell_apart :: proc(t: ^testing.T) {
	// From an even row the rows above and below offer x-1 and x; from an odd
	// row, x and x+1.
	even := cell_neighbours(10, 4)
	testing.expect_value(t, even[2], [2]int{9, 5})
	testing.expect_value(t, even[3], [2]int{10, 5})
	odd := cell_neighbours(10, 5)
	testing.expect_value(t, odd[2], [2]int{10, 6})
	testing.expect_value(t, odd[5], [2]int{11, 4})
	for y in 2 ..< 6 {
		for x in 2 ..< 6 {
			u := map_cell_half_steps(x, y)
			for n in cell_neighbours(x, y) {
				testing.expect(t, cells_adjacent(n[0], n[1], x, y))
				// Every neighbour is one half-step across and one row down, or two
				// half-steps along the row.
				du := abs(map_cell_half_steps(n[0], n[1]) - u)
				dv := abs(n[1] - y)
				testing.expect(t, (dv == 1 && du == 1) || (dv == 0 && du == 2))
				testing.expect_value(t, cell_steps(x, y, n[0], n[1]), 1)
			}
		}
	}
	testing.expect(t, !cells_adjacent(10, 4, 11, 5))
	testing.expect_value(t, cell_distance(0, 0, 4, 0), 4 * PATH_COST_ROW)
	testing.expect_value(t, cell_distance(0, 0, 0, 4), 4 * PATH_COST_DIAGONAL)
	testing.expect_value(t, cell_steps(0, 0, 3, 2), 4)
}

@(test)
paths_walk_around_blocked_cells_on_the_shortest_route :: proc(t: ^testing.T) {
	grid := make_walk_grid(20, 20)
	defer destroy_walk_grid(&grid)
	search := make_path_search(20, 20)
	defer destroy_path_search(&search)
	path := make([dynamic]Path_Cell)
	defer delete(path)

	// An open grid: a straight row walk, each step to a neighbour.
	testing.expect(t, find_path(&search, &grid, 2, 10, Path_Goal{x = 8, y = 10}, &path))
	testing.expect_value(t, len(path), 6)
	testing.expect_value(t, path[len(path) - 1], Path_Cell{8, 10})

	// A wall across column 5 with a gap at row 3: the walk goes through the gap.
	for y in 0 ..< 20 {
		if y != 3 { grid.flags[y * 20 + 5] = WALK_BLOCKED }
	}
	testing.expect(t, find_path(&search, &grid, 2, 10, Path_Goal{x = 8, y = 10}, &path))
	through_gap := false
	px, py := 2, 10
	for cell in path {
		testing.expect(t, cells_adjacent(px, py, int(cell.x), int(cell.y)))
		testing.expect(t, !walk_grid_blocked(&grid, int(cell.x), int(cell.y)))
		if cell == (Path_Cell{5, 3}) { through_gap = true }
		px, py = int(cell.x), int(cell.y)
	}
	testing.expect(t, through_gap)

	// Close the gap: no path, and the search says so.
	grid.flags[3 * 20 + 5] = WALK_BLOCKED
	testing.expect(t, !find_path(&search, &grid, 2, 10, Path_Goal{x = 8, y = 10}, &path))
	testing.expect_value(t, search.state, Path_State.No_Path)
	testing.expect_value(t, len(path), 0)
}

@(test)
paths_start_inside_blocked_ground_and_stop_beside_a_blocked_target :: proc(t: ^testing.T) {
	grid := make_walk_grid(12, 12)
	defer destroy_walk_grid(&grid)
	search := make_path_search(12, 12)
	defer destroy_path_search(&search)
	path := make([dynamic]Path_Cell)
	defer delete(path)
	// The walker stands on a covered cell (his house); the tree covers its cell.
	walk_grid_cover(&grid, 2, 2, true)
	walk_grid_cover(&grid, 8, 6, true)
	testing.expect(t, find_path(&search, &grid, 2, 2, Path_Goal{x = 8, y = 6, accept_adjacent = true}, &path))
	last := path[len(path) - 1]
	testing.expect(t, cells_adjacent(int(last.x), int(last.y), 8, 6))
	for cell in path { testing.expect(t, cell != (Path_Cell{8, 6})) }
	// The target cell itself may be entered when it is the goal.
	testing.expect(t, find_path(&search, &grid, 2, 2, Path_Goal{x = 8, y = 6}, &path))
	testing.expect_value(t, path[len(path) - 1], Path_Cell{8, 6})
	// Covers count: two objects on a cell need two lifts.
	walk_grid_cover(&grid, 8, 6, true)
	walk_grid_cover(&grid, 8, 6, false)
	testing.expect(t, walk_grid_blocked(&grid, 8, 6))
	walk_grid_cover(&grid, 8, 6, false)
	testing.expect(t, !walk_grid_blocked(&grid, 8, 6))
	// A walker already beside the target needs no step.
	testing.expect(t, find_path(&search, &grid, 9, 6, Path_Goal{x = 8, y = 6, accept_adjacent = true}, &path))
	testing.expect_value(t, len(path), 0)
}

// test_house_set is one landscape element with a house-sized BaseArea (four
// rows, 21 vertices), stamped as begin_economy_world stamps a house's
// TempLandscape.
@(private = "file")
test_house_set :: proc() -> Landscape_Set {
	set := Landscape_Set{
		elements = make([dynamic]Landscape_Element),
		area_runs = make([dynamic]Area_Run),
	}
	append(&set.area_runs, Area_Run{x = -2, row = -3, count = 5}, Area_Run{x = -2, row = -2, count = 5}, Area_Run{x = -3, row = -1, count = 6}, Area_Run{x = -2, row = 0, count = 5})
	append(&set.elements, Landscape_Element{base_area = Area_Range{first = 0, count = 4}})
	return set
}

@(private = "file")
destroy_test_house_set :: proc(set: ^Landscape_Set) {
	delete(set.elements)
	delete(set.area_runs)
}

// test_in_footprint: the cell is on the BaseArea of the house at hx, hy.
@(private = "file")
test_in_footprint :: proc(set: ^Landscape_Set, hx, hy, x, y: int) -> bool {
	for run in landscape_area(set, set.elements[0].base_area) {
		for ox in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(hx, hy, ox, run.row)
			if cx == x && cy == y { return true }
		}
	}
	return false
}

@(test)
paths_round_a_house_never_enter_its_footprint :: proc(t: ^testing.T) {
	set := test_house_set()
	defer destroy_test_house_set(&set)
	search := make_path_search(40, 40)
	defer destroy_path_search(&search)
	path := make([dynamic]Path_Cell)
	defer delete(path)
	// On an even and on an odd anchor row (footprint_cell shifts odd offset rows
	// differently from each).
	for anchor in ([2][2]int{{20, 20}, {20, 21}}) {
		hx, hy := anchor[0], anchor[1]
		grid := make_walk_grid(40, 40)
		defer destroy_walk_grid(&grid)
		stamp_element(&grid, &set, 0, hx, hy, true)
		covered := 0
		for y in 0 ..< 40 {
			for x in 0 ..< 40 {
				in_house := test_in_footprint(&set, hx, hy, x, y)
				testing.expect_value(t, walk_grid_blocked(&grid, x, y), in_house)
				if in_house { covered += 1 }
			}
		}
		testing.expect_value(t, covered, 21)
		// Straight across the house's middle row, and across each of its rows:
		// the walk goes round, every step to a neighbour, none on the footprint.
		for row in -3 ..= 0 {
			y := hy + row
			testing.expect(t, find_path(&search, &grid, hx - 8, y, Path_Goal{x = hx + 8, y = y}, &path))
			testing.expect_value(t, path[len(path) - 1], Path_Cell{i32(hx + 8), i32(y)})
			px, py := hx - 8, y
			for cell in path {
				testing.expect(t, cells_adjacent(px, py, int(cell.x), int(cell.y)))
				testing.expect(t, !test_in_footprint(&set, hx, hy, int(cell.x), int(cell.y)))
				px, py = int(cell.x), int(cell.y)
			}
			// Longer than the straight line through the house.
			testing.expect(t, len(path) > 16)
		}
		// The walker's own economy walk does the same, cell by cell.
		pool := make_walker_pool(40, 40)
		defer destroy_walker_pool(&pool)
		a := add_walker(&pool, 0, hx - 8, hy - 1, 0.5)
		walker_send(&pool, a, Path_Goal{x = hx + 8, y = hy - 1})
		for _ in 0 ..< 60 * 30 {
			update_walkers(&pool, &grid, f32(SIM_STEP))
			w := &pool.walkers[a]
			testing.expect(t, !test_in_footprint(&set, hx, hy, w.x, w.y))
			testing.expect(t, !test_in_footprint(&set, hx, hy, w.to_x, w.to_y))
			if w.arrived { break }
		}
		testing.expect(t, pool.walkers[a].arrived)
	}
}

@(test)
walkers_on_a_footprint_take_the_shortest_way_off_it :: proc(t: ^testing.T) {
	set := test_house_set()
	defer destroy_test_house_set(&set)
	grid := make_walk_grid(40, 40)
	defer destroy_walk_grid(&grid)
	search := make_path_search(40, 40)
	defer destroy_path_search(&search)
	path := make([dynamic]Path_Cell)
	defer delete(path)
	hx, hy := 20, 20
	stamp_element(&grid, &set, 0, hx, hy, true)
	// A site placed over him: he stands on the footprint's west edge and walks
	// to a cell far east. He leaves westward in one step (the fewest blocked
	// cells) and goes round, never back across the house.
	testing.expect(t, find_path(&search, &grid, hx - 3, hy - 1, Path_Goal{x = hx + 8, y = hy - 1}, &path))
	testing.expect(t, !walk_grid_blocked(&grid, int(path[0].x), int(path[0].y)))
	for cell in path { testing.expect(t, !test_in_footprint(&set, hx, hy, int(cell.x), int(cell.y))) }
	// From the middle of the footprint every way off crosses blocked cells; he
	// still gets out, and once off it stays off.
	testing.expect(t, find_path(&search, &grid, hx, hy - 2, Path_Goal{x = hx + 8, y = hy - 1}, &path))
	off := false
	for cell in path {
		blocked := walk_grid_blocked(&grid, int(cell.x), int(cell.y))
		if !blocked { off = true }
		testing.expect(t, !(off && blocked))
	}
	testing.expect(t, off)
	// The walker follows it step by step.
	pool := make_walker_pool(40, 40)
	defer destroy_walker_pool(&pool)
	a := add_walker(&pool, 0, hx, hy - 2, 0.5)
	walker_send(&pool, a, Path_Goal{x = hx + 8, y = hy - 1})
	walkers_run(&pool, &grid, 60 * 30)
	testing.expect(t, pool.walkers[a].arrived)

	// The way off does not tunnel on through blocked ground joined to the house:
	// a water strip touching the footprint's east edge splits the map, and
	// from the footprint the far side stays out of reach.
	for y in 0 ..< 40 {
		for x in 23 ..< 26 { grid.flags[y * 40 + x] |= WALK_BLOCKED | WALK_WATER }
	}
	testing.expect(t, !find_path(&search, &grid, hx + 2, hy - 1, Path_Goal{x = hx + 12, y = hy - 1}, &path))
	testing.expect(t, !find_path(&search, &grid, hx, hy - 2, Path_Goal{x = hx + 12, y = hy - 1}, &path))
	// The near side is still reached, off the footprint first.
	testing.expect(t, find_path(&search, &grid, hx + 2, hy - 1, Path_Goal{x = hx - 8, y = hy - 1}, &path))
	for cell in path[1:] { testing.expect(t, !walk_grid_blocked(&grid, int(cell.x), int(cell.y))) }
}

@(test)
go_to_orders_walk_round_a_house :: proc(t: ^testing.T) {
	set := test_house_set()
	defer destroy_test_house_set(&set)
	grid := make_walk_grid(64, 64)
	defer destroy_walk_grid(&grid)
	hx, hy := 30, 30
	stamp_element(&grid, &set, 0, hx, hy, true)
	viewer := Viewer{}
	defer viewer_destroy_moves(&viewer)
	viewer.map_view.parsed.width, viewer.map_view.parsed.depth = 64, 64
	viewer.map_view.walks.types = make([dynamic]Walk_Type)
	defer delete(viewer.map_view.walks.types)
	append(&viewer.map_view.walks.types, Walk_Type{name = "w", walk_speed = 24, has_walk_speed = true})
	viewer.map_view.mission_creature_draws = make([dynamic]Mission_Creature_Draw)
	defer delete(viewer.map_view.mission_creature_draws)
	append(&viewer.map_view.mission_creature_draws, Mission_Creature_Draw{x = hx - 8, y = hy - 1, walk_type = "w"})
	draw := &viewer.map_view.mission_creature_draws[0]

	// Across the house: the order follows a path round it.
	testing.expect(t, order_move_draw(&viewer, 0, hx + 8, hy - 1, &grid))
	move := viewer_move_of(&viewer, 0)
	testing.expect(t, len(move.waypoints) > 17)
	for i in 1 ..< len(move.waypoints) {
		a, b := move.waypoints[i - 1], move.waypoints[i]
		testing.expect(t, cells_adjacent(a.cell_x, a.cell_y, b.cell_x, b.cell_y))
	}
	// Frame by frame, the cell he is drawn on is never on the footprint, and his
	// drawn position runs along the route.
	frames := 0
	for move.active && frames < 60 * 120 {
		viewer_update_moves(&viewer, 1.0 / 60)
		frames += 1
		cx, cy := mission_move_cell(move)
		testing.expect(t, !test_in_footprint(&set, hx, hy, cx, cy))
		wx, wy := mission_move_position(move)
		segment, along := mission_move_segment(move)
		a, b := move.waypoints[segment], move.waypoints[segment + 1]
		testing.expect(t, abs(wx - (a.x + (b.x - a.x) * along)) < 0.01 && abs(wy - (a.y + (b.y - a.y) * along)) < 0.01)
	}
	testing.expect(t, move.arrived)
	testing.expect(t, draw.x == hx + 8 && draw.y == hy - 1)

	// An order onto the house itself ends beside it, off the footprint, and
	// still names the clicked cell.
	testing.expect(t, order_move_draw(&viewer, 0, hx, hy - 1, &grid))
	move = viewer_move_of(&viewer, 0)
	testing.expect(t, move.target_cell_x == hx && move.target_cell_y == hy - 1)
	testing.expect(t, !test_in_footprint(&set, hx, hy, move.to_cell_x, move.to_cell_y))
	near_x, near_y, near_steps, near_ok := walk_grid_nearest_open(&grid, hx, hy - 1)
	testing.expect(t, near_ok && move.to_cell_x == near_x && move.to_cell_y == near_y)
	// The house's south edge is one row below the clicked row: two steps.
	testing.expect_value(t, near_steps, 2)
	testing.expect_value(t, cell_steps(near_x, near_y, hx, hy - 1), 2)
	for move.active { viewer_update_moves(&viewer, 1.0 / 60) }
	testing.expect(t, !test_in_footprint(&set, hx, hy, draw.x, draw.y))

	// A house placed on his way: he turns onto a new path at the next cell.
	testing.expect(t, order_move_draw(&viewer, 0, draw.x - 16, draw.y, &grid))
	move = viewer_move_of(&viewer, 0)
	target_x, target_y := move.target_cell_x, move.target_cell_y
	mid := move.waypoints[len(move.waypoints) / 2]
	stamp_element(&grid, &set, 0, mid.cell_x + 1, mid.cell_y + 2, true)
	testing.expect(t, walk_grid_blocked(&grid, mid.cell_x, mid.cell_y))
	for _ in 0 ..< 60 * 120 {
		move = viewer_move_of(&viewer, 0)
		if !move.active { break }
		viewer_update_moves(&viewer, 1.0 / 60)
		move = viewer_move_of(&viewer, 0)
		cx, cy := mission_move_cell(move)
		testing.expect(t, !walk_grid_blocked(&grid, cx, cy))
	}
	testing.expect(t, move.arrived && draw.x == target_x && draw.y == target_y)

	// No path: the order is refused. Without a walk grid: the straight walk.
	for n in cell_neighbours(5, 5) { grid.flags[n[1] * 64 + n[0]] = WALK_BLOCKED }
	testing.expect(t, !order_move_draw(&viewer, 0, 5, 5, &grid))
	testing.expect(t, order_move_draw(&viewer, 0, 10, 10, nil))
	testing.expect_value(t, len(viewer_move_of(&viewer, 0).waypoints), 0)
}

@(test)
path_search_resumes_within_a_node_budget :: proc(t: ^testing.T) {
	grid := make_walk_grid(64, 64)
	defer destroy_walk_grid(&grid)
	search := make_path_search(64, 64)
	defer destroy_path_search(&search)
	path := make([dynamic]Path_Cell)
	defer delete(path)
	// A wall with its gap at the far end forces a long search.
	for y in 0 ..< 63 { grid.flags[y * 64 + 32] = WALK_BLOCKED }
	path_search_begin(&search, 2, 2, Path_Goal{x = 60, y = 2})
	runs := 0
	for search.state == .Searching {
		used := path_search_run(&search, &grid, 50)
		testing.expect(t, used <= 50)
		runs += 1
	}
	testing.expect(t, runs > 1)
	testing.expect(t, path_search_result(&search, &path))
	whole := make([dynamic]Path_Cell)
	defer delete(whole)
	testing.expect(t, find_path(&search, &grid, 2, 2, Path_Goal{x = 60, y = 2}, &whole))
	// Resuming finds the same length as one run.
	testing.expect_value(t, len(path), len(whole))
	testing.expect_value(t, path[len(path) - 1], Path_Cell{60, 2})
}
