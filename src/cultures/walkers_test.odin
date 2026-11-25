package cultures

import "core:testing"

walkers_run :: proc(pool: ^Walker_Pool, grid: ^Walk_Grid, steps: int) {
	for _ in 0 ..< steps { update_walkers(pool, grid, f32(SIM_STEP)) }
}

@(test)
walkers_sent_within_reach_stop_on_the_first_cell_in_reach :: proc(t: ^testing.T) {
	grid := make_walk_grid(30, 30)
	defer destroy_walk_grid(&grid)
	pool := make_walker_pool(30, 30)
	defer destroy_walker_pool(&pool)
	a := add_walker(&pool, 0, 2, 10, 1)
	walker_send_within(&pool, a, 10, 10, 2)
	walkers_run(&pool, &grid, 60 * 12)
	w := &pool.walkers[a]
	testing.expect_value(t, w.motion, Walker_Motion.Standing)
	testing.expect(t, w.arrived)
	testing.expect_value(t, cell_steps(w.x, w.y, 10, 10), 2)
	testing.expect_value(t, w.x, 8)
}

@(test)
walkers_follow_their_paths_at_their_walk_speed :: proc(t: ^testing.T) {
	grid := make_walk_grid(30, 30)
	defer destroy_walk_grid(&grid)
	pool := make_walker_pool(30, 30)
	defer destroy_walker_pool(&pool)
	// One cell step a second.
	a := add_walker(&pool, 0, 2, 10, 1)
	walker_send(&pool, a, Path_Goal{x = 6, y = 10})
	testing.expect_value(t, pool.walkers[a].motion, Walker_Motion.Waiting_Path)
	walkers_run(&pool, &grid, 1)
	testing.expect_value(t, pool.walkers[a].motion, Walker_Motion.Walking)
	testing.expect_value(t, pool.walkers[a].to_x, 3)
	// Halfway into the first step he is drawn nearer the cell he left.
	walkers_run(&pool, &grid, 25)
	x, _ := walker_nearest_cell(&pool.walkers[a])
	testing.expect_value(t, x, 2)
	walkers_run(&pool, &grid, 10)
	x, _ = walker_nearest_cell(&pool.walkers[a])
	testing.expect_value(t, x, 3)
	// Four row steps take four seconds.
	walkers_run(&pool, &grid, 60 * 4)
	testing.expect_value(t, pool.walkers[a].motion, Walker_Motion.Standing)
	testing.expect(t, pool.walkers[a].arrived)
	testing.expect_value(t, pool.walkers[a].x, 6)
	dx, dy := walker_heading(&pool.walkers[a])
	testing.expect_value(t, dx, 0)
	testing.expect_value(t, dy, 0)
	// Walk frames step once per original tick (83 ms).
	testing.expect_value(t, walker_frame(0.17, 12), 2)
}

@(test)
walkers_already_there_arrive_and_blocked_goals_fail :: proc(t: ^testing.T) {
	grid := make_walk_grid(20, 20)
	defer destroy_walk_grid(&grid)
	pool := make_walker_pool(20, 20)
	defer destroy_walker_pool(&pool)
	a := add_walker(&pool, 0, 5, 5, 0.8)
	walker_send(&pool, a, Path_Goal{x = 6, y = 5, accept_adjacent = true})
	testing.expect(t, pool.walkers[a].arrived)
	testing.expect_value(t, pool.walkers[a].motion, Walker_Motion.Standing)
	// A goal walled in on every side cannot be reached.
	for n in cell_neighbours(12, 12) { grid.flags[n[1] * 20 + n[0]] = WALK_BLOCKED }
	walker_send(&pool, a, Path_Goal{x = 12, y = 12})
	walkers_run(&pool, &grid, 30)
	testing.expect(t, pool.walkers[a].path_failed)
	testing.expect(t, !pool.walkers[a].arrived)
	testing.expect_value(t, pool.walkers[a].motion, Walker_Motion.Standing)
}

@(test)
walkers_turn_onto_a_new_path_after_their_current_step :: proc(t: ^testing.T) {
	grid := make_walk_grid(30, 30)
	defer destroy_walk_grid(&grid)
	pool := make_walker_pool(30, 30)
	defer destroy_walker_pool(&pool)
	a := add_walker(&pool, 0, 10, 10, 1)
	walker_send(&pool, a, Path_Goal{x = 20, y = 10})
	walkers_run(&pool, &grid, 30)
	testing.expect_value(t, pool.walkers[a].to_x, 11)
	// Sent back mid-step: he finishes stepping onto 11, then walks to 5.
	walker_send(&pool, a, Path_Goal{x = 5, y = 10})
	walkers_run(&pool, &grid, 31)
	testing.expect_value(t, pool.walkers[a].x, 11)
	walkers_run(&pool, &grid, 60 * 7)
	testing.expect(t, pool.walkers[a].arrived)
	testing.expect_value(t, pool.walkers[a].x, 5)
	// Stopping in mid-step keeps him on the nearer cell.
	walker_send(&pool, a, Path_Goal{x = 9, y = 10})
	walkers_run(&pool, &grid, 45)
	walker_stop(&pool, a)
	testing.expect_value(t, pool.walkers[a].x, 6)
	testing.expect_value(t, pool.walkers[a].motion, Walker_Motion.Standing)
}

@(test)
many_walkers_share_the_search_budget :: proc(t: ^testing.T) {
	grid := make_walk_grid(80, 80)
	defer destroy_walk_grid(&grid)
	pool := make_walker_pool(80, 80)
	defer destroy_walker_pool(&pool)
	// A long wall makes every search expensive.
	for y in 0 ..< 79 { grid.flags[y * 80 + 40] = WALK_BLOCKED }
	for i in 0 ..< 20 {
		index := add_walker(&pool, i, 2, i * 3, 0.5)
		walker_send(&pool, index, Path_Goal{x = 70, y = i * 3})
	}
	steps := 0
	for steps < 600 {
		update_walkers(&pool, &grid, f32(SIM_STEP))
		testing.expect(t, pool.expanded_last_step <= PATH_BUDGET_PER_STEP)
		steps += 1
		waiting := 0
		for walker in pool.walkers { if walker.motion == .Waiting_Path { waiting += 1 } }
		if waiting == 0 { break }
	}
	testing.expect(t, steps > 1)
	for walker in pool.walkers { testing.expect(t, walker.motion == .Walking || walker.arrived) }
}
