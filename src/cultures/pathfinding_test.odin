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
