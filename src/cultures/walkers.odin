package cultures

import "core:math"

// Walkers: every settler the economy moves, each with his own cell, path and
// step. A walker stands on a cell or steps from it to a neighbour. As in the
// original, every step takes the same time whatever its direction,
// walk_step_seconds of his declared WalkSpeed (11 ticks, 0.91 s, at 24;
// measured on the Ice Age miller), so a step along a row (32 world pixels) is
// drawn faster than one to the next row (21.3 px). Turning and starting add a
// few ticks in the original that are not modelled.
//
// Paths come from the one shared search (pathfinding.odin). Walkers that need
// one wait in a queue, and each simulation step spends at most
// PATH_BUDGET_PER_STEP node expansions on it, so many walkers asking at once
// spread their searches over several steps instead of one long frame.
//
// Everything here is plain data; viewer_economy.odin copies positions and walk
// frames into the creature draws.

PATH_BUDGET_PER_STEP :: 6000

Walker_Motion :: enum u8 {
	Standing,
	// Queued for a path or searching.
	Waiting_Path,
	Walking,
}

Walker :: struct {
	settler:    int,
	// The cell he stands on, or the one he is stepping from.
	x, y:       int,
	// The cell he is stepping into; equal to x, y while he stands.
	to_x, to_y: int,
	step:       f32,
	step_time:  f32,
	// Seconds to cross one cell (walk_step_seconds); 0 means he cannot walk.
	speed:      f32,
	// Seconds for a step onto a road cell (WalkSpeed x 6/4, 0x4172f1); 0 uses
	// speed.
	road_speed: f32,
	motion:     Walker_Motion,
	path:       [dynamic]Path_Cell,
	path_next:  int,
	goal:       Path_Goal,
	// Set when the last search found no way; the task decides what to do.
	path_failed: bool,
	arrived:     bool,
	// Seconds spent walking since he last stood still, for the walk frames.
	walk_clock:  f32,
	// Inside a house: not drawn (a worker at his bench, a carrier unloading).
	hidden:      bool,
	// The house (a workplace index) he is inside while hidden, -1 outside;
	// set by walker_go_inside (economy_tasks.odin). A house's forced exit and
	// its destruction put out everyone whose `inside` names it.
	inside:      int,
	// Set by the viewer while a player's walk order moves him; the economy
	// leaves him alone and reads his cell back afterwards.
	ordered:     bool,
	// Set while combat moves him (combat.odin): the economy gives him no task.
	fighting:    bool,
	// A soldier whose idle decisions combat's selector makes (the idle cycle):
	// the economy runs only the errands it starts (Sleep), not its own needs
	// decision.
	combat_idle: bool,
	// Dead (combat.odin): never moves or works again; his index stays.
	dead:        bool,
	// Stop on arriving at a cell within this many steps of stop_x, stop_y
	// (1..n, not the cell itself); 0 for none. Combat's "stop when the target
	// is within reach" intent (SPEC 3.4, intent 2), checked at each cell.
	stop_within: int,
	stop_x:      int,
	stop_y:      int,
	// Cell steps completed since he was added: each costs food and sleep
	// (0x4122e6 at a completed step; needs_charge_walk).
	steps_done:  int,
	// How many of them ended on a road cell (cheaper, 0x41d3bf).
	road_steps_done: int,
	// What he does (economy_tasks.odin).
	task:        Walker_Task,
}

Walker_Pool :: struct {
	walkers: [dynamic]Walker,
	queue:   [dynamic]int,
	search:  Path_Search,
	// The walker whose search is running, -1 for none.
	searching: int,
	// Node expansions in the latest step, for the budget check.
	expanded_last_step: int,
}

make_walker_pool :: proc(width, height: int, allocator := context.allocator) -> Walker_Pool {
	return Walker_Pool{
		walkers = make([dynamic]Walker, allocator),
		queue = make([dynamic]int, allocator),
		search = make_path_search(width, height, allocator),
		searching = -1,
	}
}

destroy_walker_pool :: proc(pool: ^Walker_Pool) {
	for &walker in pool.walkers { delete(walker.path) }
	delete(pool.walkers)
	delete(pool.queue)
	destroy_path_search(&pool.search)
	pool^ = Walker_Pool{}
}

add_walker :: proc(pool: ^Walker_Pool, settler, x, y: int, speed: f32) -> int {
	append(&pool.walkers, Walker{settler = settler, x = x, y = y, to_x = x, to_y = y, speed = speed, inside = -1})
	return len(pool.walkers) - 1
}

// walker_send asks for a path to the goal. A walker already standing at the goal
// arrives at once.
walker_send :: proc(pool: ^Walker_Pool, index: int, goal: Path_Goal) {
	walker := &pool.walkers[index]
	walker.goal = goal
	walker.stop_within = 0
	walker.path_failed = false
	walker.arrived = false
	clear(&walker.path)
	walker.path_next = 0
	if walker.x == goal.x && walker.y == goal.y || goal.accept_adjacent && cells_adjacent(walker.x, walker.y, goal.x, goal.y) {
		if walker.motion != .Walking {
			walker.motion = .Standing
			walker.arrived = true
			return
		}
	}
	if walker.motion == .Waiting_Path {
		// The path cleared above may have been one already found for the old
		// goal, waiting for him to finish his step: he is then in neither the
		// queue nor the search, and returning here left him waiting for ever [O:
		// autoplay f_005 seed 2, the Inuit miller sent on a spouse search stood
		// an hour]. A search still running is for the old goal: drop it.
		if pool.searching == index { pool.searching = -1; pool.search.state = .Idle }
		for queued in pool.queue { if queued == index { return } }
		append(&pool.queue, index)
		return
	}
	if walker.motion == .Walking {
		// He finishes the step he is in; the new path starts from there.
		walker.motion = .Waiting_Path
		append(&pool.queue, index)
		return
	}
	walker.motion = .Waiting_Path
	append(&pool.queue, index)
}

// walker_stop ends any walk at the next cell boundary: a standing walker stays,
// a stepping one is placed on the cell he was stepping from or into, whichever
// is nearer.
walker_stop :: proc(pool: ^Walker_Pool, index: int) {
	walker := &pool.walkers[index]
	if walker.motion == .Walking && walker.step_time > 0 && walker.step >= walker.step_time / 2 {
		walker.x, walker.y = walker.to_x, walker.to_y
	}
	walker.to_x, walker.to_y = walker.x, walker.y
	walker.step = 0
	walker.motion = .Standing
	clear(&walker.path)
	walker.path_next = 0
	if pool.searching == index { pool.searching = -1; pool.search.state = .Idle }
	for i := len(pool.queue) - 1; i >= 0; i -= 1 {
		if pool.queue[i] == index { ordered_remove(&pool.queue, i) }
	}
}

// walker_place puts a walker on a cell at once (a load, or a player's order that
// moved him).
walker_place :: proc(pool: ^Walker_Pool, index, x, y: int) {
	walker_stop(pool, index)
	walker := &pool.walkers[index]
	walker.x, walker.y = x, y
	walker.to_x, walker.to_y = x, y
}

// walker_fraction is how far into his current step he is, 0 while standing.
walker_fraction :: proc(walker: ^Walker) -> f32 {
	if walker.motion != .Walking || walker.step_time <= 0 { return 0 }
	return clamp(walker.step / walker.step_time, 0, 1)
}

// walker_nearest_cell is the cell nearer his position: the from cell for the
// first half of a step, the next cell after it.
walker_nearest_cell :: proc(walker: ^Walker) -> (x, y: int) {
	if walker_fraction(walker) >= 0.5 { return walker.to_x, walker.to_y }
	return walker.x, walker.y
}

@(private = "file")
walker_begin_step :: proc(walker: ^Walker, grid: ^Walk_Grid) -> bool {
	for walker.path_next < len(walker.path) {
		next := walker.path[walker.path_next]
		nx, ny := int(next.x), int(next.y)
		// The ground may have closed since the path was found (a house built);
		// the goal cell itself is always enterable, and so is blocked ground
		// next to the blocked ground he stands on (his way out of it,
		// pathfinding.odin).
		is_goal := nx == walker.goal.x && ny == walker.goal.y
		if !is_goal && walk_grid_blocked(grid, nx, ny) && !walk_grid_blocked(grid, walker.x, walker.y) { return false }
		walker.to_x, walker.to_y = nx, ny
		walker.step = 0
		walker.step_time = walker.speed
		// A step onto a road is faster (0x4172f1).
		if walker.road_speed > 0 && walk_grid_road(grid, nx, ny) { walker.step_time = walker.road_speed }
		walker.path_next += 1
		return true
	}
	return false
}

// update_walkers runs the path queue within its budget and moves every walker
// by `seconds`, times `speed_factor` (walking.speed_factor, a testing aid:
// his steps and walk frames run that much faster).
update_walkers :: proc(pool: ^Walker_Pool, grid: ^Walk_Grid, seconds: f32, speed_factor: f32 = 1) {
	budget := PATH_BUDGET_PER_STEP
	pool.expanded_last_step = 0
	for budget > 0 {
		if pool.searching < 0 {
			if len(pool.queue) == 0 { break }
			index := pool.queue[0]
			ordered_remove(&pool.queue, 0)
			walker := &pool.walkers[index]
			if walker.motion != .Waiting_Path { continue }
			// A walker in mid-step searches from the cell he is stepping into.
			path_search_begin(&pool.search, walker.to_x, walker.to_y, walker.goal)
			pool.searching = index
		}
		used := path_search_run(&pool.search, grid, budget)
		budget -= used
		pool.expanded_last_step += used
		if pool.search.state == .Searching { break }
		walker := &pool.walkers[pool.searching]
		pool.searching = -1
		if path_search_result(&pool.search, &walker.path) {
			walker.path_next = 0
			walker.path_failed = false
		} else {
			walker.path_failed = true
		}
		if used == 0 && budget > 0 { budget -= 1 }
	}
	for &walker in pool.walkers {
		if walker.ordered || walker.dead { continue }
		walker_advance(&walker, grid, seconds * max(speed_factor, 0))
	}
}

// walker_send_within sends him toward a cell and stops him at the first cell he
// reaches within `within` steps of it.
walker_send_within :: proc(pool: ^Walker_Pool, index: int, x, y, within: int) {
	walker_send(pool, index, Path_Goal{x = x, y = y, accept_adjacent = true})
	walker := &pool.walkers[index]
	walker.stop_within, walker.stop_x, walker.stop_y = within, x, y
}

// walker_reach_stop ends his walk on the cell he just reached when it is within
// his stop distance.
@(private = "file")
walker_reach_stop :: proc(walker: ^Walker) -> bool {
	if walker.stop_within <= 0 { return false }
	d := cell_steps(walker.x, walker.y, walker.stop_x, walker.stop_y)
	if d < 1 || d > walker.stop_within { return false }
	walker.motion = .Standing
	walker.arrived = true
	walker.to_x, walker.to_y = walker.x, walker.y
	walker.step = 0
	clear(&walker.path)
	walker.path_next = 0
	return true
}

@(private = "file")
walker_advance :: proc(walker: ^Walker, grid: ^Walk_Grid, seconds: f32) {
	remaining := seconds
	for remaining > 0 {
		switch walker.motion {
		case .Standing:
			walker.walk_clock = 0
			return
		case .Waiting_Path:
			// A path that arrived while he stood (or finished a step) starts now.
			if walker.to_x != walker.x || walker.to_y != walker.y {
				// Finish the step he was in before turning onto the new path.
				walker.step += remaining
				walker.walk_clock += remaining
				if walker.step < walker.step_time { return }
				remaining = walker.step - walker.step_time
				walker.x, walker.y = walker.to_x, walker.to_y
				walker.step = 0
				walker.steps_done += 1
				if walk_grid_road(grid, walker.x, walker.y) { walker.road_steps_done += 1 }
			}
			if walker_reach_stop(walker) { return }
			if walker.path_failed {
				walker.motion = .Standing
				return
			}
			if len(walker.path) == 0 && !walker_at_goal(walker) { return }
			if walker_at_goal(walker) && walker.path_next >= len(walker.path) {
				walker.motion = .Standing
				walker.arrived = true
				clear(&walker.path)
				return
			}
			if walker.speed <= 0 || !walker_begin_step(walker, grid) {
				walker.path_failed = true
				walker.motion = .Standing
				return
			}
			walker.motion = .Walking
		case .Walking:
			walker.step += remaining
			walker.walk_clock += remaining
			if walker.step < walker.step_time { return }
			remaining = walker.step - walker.step_time
			walker.x, walker.y = walker.to_x, walker.to_y
			walker.step = 0
			walker.steps_done += 1
			if walk_grid_road(grid, walker.x, walker.y) { walker.road_steps_done += 1 }
			if walker_reach_stop(walker) { return }
			if walker.path_next >= len(walker.path) {
				walker.motion = .Standing
				walker.arrived = walker_at_goal(walker)
				walker.path_failed = !walker.arrived
				clear(&walker.path)
				return
			}
			if !walker_begin_step(walker, grid) {
				// The way closed: ask again from here.
				walker.motion = .Standing
				walker.path_failed = true
				clear(&walker.path)
				return
			}
		}
	}
}

walker_at_goal :: proc(walker: ^Walker) -> bool {
	if walker.x == walker.goal.x && walker.y == walker.goal.y { return true }
	return walker.goal.accept_adjacent && cells_adjacent(walker.x, walker.y, walker.goal.x, walker.goal.y)
}

// walker_heading is his direction of travel in flat world pixels, for the walk
// animation.
walker_heading :: proc(walker: ^Walker) -> (dx, dy: f32) {
	from_u := f32(map_cell_half_steps(walker.x, walker.y))
	to_u := f32(map_cell_half_steps(walker.to_x, walker.to_y))
	return (to_u - from_u) * f32(TERRAIN_HALF_WIDTH) / 2, f32(walker.to_y - walker.y) * f32(TERRAIN_HALF_HEIGHT)
}

// walker_frame is his walk animation frame after `clock` seconds of walking.
walker_frame :: proc(clock: f32, frames: int) -> int {
	if frames <= 0 { return 0 }
	return int(math.floor(clock / f32(CREATURE_FRAME_SECONDS))) % frames
}
