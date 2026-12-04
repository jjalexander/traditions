package cultures

// Paths over the placement-cell grid: the map's fine cells, whose odd rows stand
// half a cell right (map_cell_half_steps). Each cell has six neighbours: one left
// and one right on its row, and two on each neighbouring row, which from an even
// row are x-1 and x and from an odd row x and x+1 (CULTURES_HOUSE_FORMAT.md, One
// map grid). The relation is symmetric.
//
// A cell is walkable unless the walk grid blocks it: water, and the ground a
// house or landscape object covers (its BaseArea, ground flag bit 0, 0x4bd044).
// The search starts from the walker's own cell even when that is blocked (people
// stand inside houses and next to trees), and a goal may accept the cells next to
// a blocked target, which is how a woodcutter reaches his tree.
//
// A walker who stands on blocked ground (a door on the BaseArea, a site placed
// over him, a tree grown on his cell) may step from blocked cell to blocked
// cell on his way off it, each such step costing PATH_COST_ESCAPE on top and no
// more of them than the nearest open cell needs, so the search takes the way
// out with the fewest blocked cells and never cuts through a house, or the
// water or forest joined to it, when open ground leads round. Once on open
// ground he never steps back onto blocked ground, the target cell aside [A: how
// the original treats a blocked start is not known, docs/research/movement/].
//
// The search is A* with integer costs in world pixels at the in-game projection:
// 32 along a row and 21 to a neighbouring row (16 across, 14 down) [A: the
// original's own walk timing per direction is not known]. One shared search runs
// at a time and resumes across simulation steps within a node budget per step,
// so a long search never costs a frame more than the budget; a search that
// expands PATH_SEARCH_LIMIT nodes gives up.

PATH_COST_ROW :: 32
PATH_COST_DIAGONAL :: 21
// Added to a step from blocked ground onto blocked ground (the way out for a
// walker who stands on it): more than any detour over open ground costs.
PATH_COST_ESCAPE :: 1 << 16
// Nodes one search may expand in all before it gives up.
PATH_SEARCH_LIMIT :: 120_000

WALK_BLOCKED :: u8(1)
// A road cell (map layer `rtsm`: bit 0 set and bits 0x30 clear, 0x41f5b2):
// cheaper and faster to step onto (needs.odin, walkers.odin), and a step
// between two of them costs half in the search (path_step_cost).
WALK_ROAD :: u8(2)
// Water (a cell off buildable ground whose terrain is a water pattern,
// GroundFlagSet 2; Economy_World.ground_kind): blocked to walkers, the ground
// fish swim in (economy_animals.odin).
WALK_WATER :: u8(4)
// A house's door or own cell (the runtime layer [0x4bd034] is not 0xffff
// there, CULTURES_HOUSE_FORMAT.md): no seedling is placed on it.
WALK_HOUSE :: u8(8)
// Off buildable ground (the map's `sfgm` bit 1 clear: water, the map's black
// border, cliffs and the cells touching them): blocked, and no building's
// ExtendedArea or well hole goes there.
WALK_UNBUILDABLE :: u8(16)

// map_road_cell reads one `rtsm` value: a finished road (0x10 is a water
// channel, 0x20 a snow path) [V 0x41f5b2].
map_road_cell :: proc(value: u16) -> bool {
	return value & ROAD_MARK != 0 && value & ROAD_KIND_BITS == 0
}

walk_grid_road :: proc(grid: ^Walk_Grid, x, y: int) -> bool {
	if !walk_grid_inside(grid, x, y) { return false }
	return grid.flags[y * grid.width + x] & WALK_ROAD != 0
}

Walk_Grid :: struct {
	width, height: int,
	// Per cell: WALK_BLOCKED, and how many objects cover it (so a felled tree can
	// be lifted without uncovering a house's ground beneath it).
	flags:  []u8,
	covers: []u8,
	// Per cell: how many objects' ExtendedArea covers it (the cell flag bit 2,
	// 0x41dbe3): no seedling grows there and the farmer sows nothing there.
	extended: []u8,
	// How many cells are roads (WALK_ROAD, walk_grid_set_road). While any are,
	// a step between two road cells costs half (path_step_cost) and the
	// search's estimate is halved to stay a lower bound.
	roads: int,
}

// walk_grid_set_road marks a road cell; false when it already is one or lies
// off the grid.
walk_grid_set_road :: proc(grid: ^Walk_Grid, x, y: int) -> bool {
	if !walk_grid_inside(grid, x, y) { return false }
	i := y * grid.width + x
	if grid.flags[i] & WALK_ROAD != 0 { return false }
	grid.flags[i] |= WALK_ROAD
	grid.roads += 1
	return true
}

// path_step_cost is one step's cost in the search: the per-direction cost
// (cell_step_cost), half of it from a road cell onto a road cell. The
// original's search costs a road-to-road step 1 and any other step the
// terrain's value, 2 on every land pattern bar stone and a few variants (3)
// [V 0x4259c4 structure; D patterndefs_normal.cif `Resistance`;
// research/production/roads_drawing.md §3]. The engine models no terrain
// costs, so off a road every land step stays at the full cost.
path_step_cost :: proc(grid: ^Walk_Grid, x, y, nx, ny: int) -> int {
	cost := cell_step_cost(y, ny)
	if grid.roads > 0 && walk_grid_road(grid, x, y) && walk_grid_road(grid, nx, ny) { cost /= 2 }
	return cost
}

Path_Cell :: struct {
	x, y: i32,
}

make_walk_grid :: proc(width, height: int, allocator := context.allocator) -> Walk_Grid {
	return Walk_Grid{
		width = width,
		height = height,
		flags = make([]u8, width * height, allocator),
		covers = make([]u8, width * height, allocator),
		extended = make([]u8, width * height, allocator),
	}
}

// walk_grid_extend marks one more ExtendedArea on a cell (or one fewer).
walk_grid_extend :: proc(grid: ^Walk_Grid, x, y: int, cover: bool) {
	if !walk_grid_inside(grid, x, y) || len(grid.extended) != len(grid.flags) { return }
	i := y * grid.width + x
	if cover {
		if grid.extended[i] < 255 { grid.extended[i] += 1 }
	} else if grid.extended[i] > 0 {
		grid.extended[i] -= 1
	}
}

// walk_grid_extended: some object's ExtendedArea covers the cell.
walk_grid_extended :: proc(grid: ^Walk_Grid, x, y: int) -> bool {
	if !walk_grid_inside(grid, x, y) || len(grid.extended) != len(grid.flags) { return false }
	return grid.extended[y * grid.width + x] > 0
}

destroy_walk_grid :: proc(grid: ^Walk_Grid) {
	delete(grid.flags)
	delete(grid.covers)
	delete(grid.extended)
	grid^ = Walk_Grid{}
}

walk_grid_inside :: proc(grid: ^Walk_Grid, x, y: int) -> bool {
	return x >= 0 && y >= 0 && x < grid.width && y < grid.height
}

walk_grid_blocked :: proc(grid: ^Walk_Grid, x, y: int) -> bool {
	if !walk_grid_inside(grid, x, y) { return true }
	i := y * grid.width + x
	return grid.flags[i] & WALK_BLOCKED != 0 || grid.covers[i] > 0
}

// walk_grid_cover marks one more object on a cell (or, with cover false, one
// fewer). A cell is blocked while any object covers it.
walk_grid_cover :: proc(grid: ^Walk_Grid, x, y: int, cover: bool) {
	if !walk_grid_inside(grid, x, y) { return }
	i := y * grid.width + x
	if cover {
		if grid.covers[i] < 255 { grid.covers[i] += 1 }
	} else if grid.covers[i] > 0 {
		grid.covers[i] -= 1
	}
}

// WALK_NEAREST_OPEN_LIMIT bounds walk_grid_nearest_open: cells it may visit.
WALK_NEAREST_OPEN_LIMIT :: 4096

// walk_grid_nearest_open is the open cell fewest steps from x, y over the
// blocked ground round it (x, y itself when open, 0 steps), the first in
// neighbour order on a tie; false when none is within WALK_NEAREST_OPEN_LIMIT
// cells.
walk_grid_nearest_open :: proc(grid: ^Walk_Grid, x, y: int) -> (open_x, open_y, steps: int, ok: bool) {
	if !walk_grid_inside(grid, x, y) { return }
	if !walk_grid_blocked(grid, x, y) { return x, y, 0, true }
	seen := make(map[int]bool, 64, context.temp_allocator)
	// Each entry: x, y and its steps from the start.
	queue := make([dynamic][3]int, 0, 64, context.temp_allocator)
	append(&queue, [3]int{x, y, 0})
	seen[y * grid.width + x] = true
	for head := 0; head < len(queue) && head < WALK_NEAREST_OPEN_LIMIT; head += 1 {
		cell := queue[head]
		for n in cell_neighbours(cell[0], cell[1]) {
			if !walk_grid_inside(grid, n[0], n[1]) { continue }
			i := n[1] * grid.width + n[0]
			if i in seen { continue }
			seen[i] = true
			if !walk_grid_blocked(grid, n[0], n[1]) { return n[0], n[1], cell[2] + 1, true }
			append(&queue, [3]int{n[0], n[1], cell[2] + 1})
		}
	}
	return
}

// cell_neighbours lists a cell's six neighbours: right, left, the two on the row
// below, the two on the row above.
cell_neighbours :: proc(x, y: int) -> [6][2]int {
	shift := y & 1 // 0 on even rows: x-1 and x; 1 on odd rows: x and x+1
	return [6][2]int{
		{x + 1, y}, {x - 1, y},
		{x - 1 + shift, y + 1}, {x + shift, y + 1},
		{x - 1 + shift, y - 1}, {x + shift, y - 1},
	}
}

// cell_and_neighbours: the cell, then its six neighbours in cell_neighbours'
// order.
cell_and_neighbours :: proc(x, y: int) -> [7][2]int {
	n := cell_neighbours(x, y)
	return [7][2]int{{x, y}, n[0], n[1], n[2], n[3], n[4], n[5]}
}

cells_adjacent :: proc(ax, ay, bx, by: int) -> bool {
	for n in cell_neighbours(ax, ay) {
		if n[0] == bx && n[1] == by { return true }
	}
	return false
}

// cell_step_cost is the cost of one step to a neighbour.
cell_step_cost :: proc(from_y, to_y: int) -> int {
	return from_y == to_y ? PATH_COST_ROW : PATH_COST_DIAGONAL
}

// cell_distance is the cost of the cheapest walk between two cells on an empty
// grid: as many diagonal steps as rows apart, then row steps for the rest of the
// way across, two half-cells each. Half-step columns and rows share parity, so
// the rest is always even.
cell_distance :: proc(ax, ay, bx, by: int) -> int {
	du := abs(map_cell_half_steps(ax, ay) - map_cell_half_steps(bx, by))
	dv := abs(ay - by)
	if du <= dv { return dv * PATH_COST_DIAGONAL }
	return dv * PATH_COST_DIAGONAL + (du - dv) / 2 * PATH_COST_ROW
}

// cell_steps is how many steps apart two cells are on an empty grid.
cell_steps :: proc(ax, ay, bx, by: int) -> int {
	du := abs(map_cell_half_steps(ax, ay) - map_cell_half_steps(bx, by))
	dv := abs(ay - by)
	if du <= dv { return dv }
	return dv + (du - dv) / 2
}

Path_Goal :: struct {
	x, y:            int,
	// Accept the cells next to the target as well (a tree, a stone, a field).
	accept_adjacent: bool,
}

Path_State :: enum u8 {
	Idle,
	Searching,
	Found,
	No_Path,
}

Path_Heap_Node :: struct {
	f:    i32,
	cell: i32,
}

// Path_Search is the one shared search. Its arrays cover the grid and are reused,
// with a generation number marking which entries belong to the running search.
Path_Search :: struct {
	width, height: int,
	g:          []i32,
	parent:     []i32,
	seen:       []u32,
	closed:     []u32,
	generation: u32,
	heap:       [dynamic]Path_Heap_Node,
	state:      Path_State,
	start:      i32,
	goal:       Path_Goal,
	expanded:   int,
	found_cell: i32,
	// Blocked-to-blocked steps a start on blocked ground may take on its way
	// off it (the nearest open cell's steps less one); -1 until the start is
	// expanded.
	escape_steps: int,
}

make_path_search :: proc(width, height: int, allocator := context.allocator) -> Path_Search {
	n := width * height
	return Path_Search{
		width = width,
		height = height,
		g = make([]i32, n, allocator),
		parent = make([]i32, n, allocator),
		seen = make([]u32, n, allocator),
		closed = make([]u32, n, allocator),
		heap = make([dynamic]Path_Heap_Node, 0, 1024, allocator),
	}
}

destroy_path_search :: proc(search: ^Path_Search) {
	delete(search.g)
	delete(search.parent)
	delete(search.seen)
	delete(search.closed)
	delete(search.heap)
	search^ = Path_Search{}
}

@(private = "file")
heap_push :: proc(heap: ^[dynamic]Path_Heap_Node, node: Path_Heap_Node) {
	append(heap, node)
	i := len(heap) - 1
	for i > 0 {
		p := (i - 1) / 2
		if heap[p].f <= heap[i].f { break }
		heap[p], heap[i] = heap[i], heap[p]
		i = p
	}
}

@(private = "file")
heap_pop :: proc(heap: ^[dynamic]Path_Heap_Node) -> Path_Heap_Node {
	top := heap[0]
	last := pop(heap)
	if len(heap) == 0 { return top }
	heap[0] = last
	i := 0
	for {
		l, r := 2 * i + 1, 2 * i + 2
		smallest := i
		if l < len(heap) && heap[l].f < heap[smallest].f { smallest = l }
		if r < len(heap) && heap[r].f < heap[smallest].f { smallest = r }
		if smallest == i { break }
		heap[i], heap[smallest] = heap[smallest], heap[i]
		i = smallest
	}
	return top
}

@(private = "file")
goal_reached :: proc(goal: Path_Goal, x, y: int) -> bool {
	if x == goal.x && y == goal.y { return true }
	return goal.accept_adjacent && cells_adjacent(x, y, goal.x, goal.y)
}

// goal_estimate is A*'s lower bound on the cost left: the empty-grid cost, all
// of it at road prices on a map with roads (`halve`). A road step costs the
// whole cost halved and rounded down (16 and 10), so the bound scales by
// 10/21, the smaller of the two ratios.
@(private = "file")
goal_estimate :: proc(goal: Path_Goal, x, y: int, halve := false) -> i32 {
	d := cell_distance(x, y, goal.x, goal.y)
	if goal.accept_adjacent { d = max(d - PATH_COST_ROW, 0) }
	if halve { d = d * (PATH_COST_DIAGONAL / 2) / PATH_COST_DIAGONAL }
	return i32(d)
}

// path_search_begin starts a search; a running one is dropped.
path_search_begin :: proc(search: ^Path_Search, from_x, from_y: int, goal: Path_Goal) {
	clear(&search.heap)
	search.generation += 1
	if search.generation == 0 {
		// The counter wrapped: forget every old mark.
		for &s in search.seen { s = 0 }
		for &c in search.closed { c = 0 }
		search.generation = 1
	}
	search.goal = goal
	search.expanded = 0
	search.found_cell = -1
	search.escape_steps = -1
	if from_x < 0 || from_y < 0 || from_x >= search.width || from_y >= search.height {
		search.state = .No_Path
		return
	}
	start := i32(from_y * search.width + from_x)
	search.start = start
	search.g[start] = 0
	search.parent[start] = -1
	search.seen[start] = search.generation
	heap_push(&search.heap, Path_Heap_Node{f = goal_estimate(goal, from_x, from_y), cell = start})
	search.state = .Searching
}

// path_search_run expands up to `budget` nodes and returns how many it used.
// The target cell itself is always enterable, so a walker can be sent onto a
// house's door or into a blocked cell he was asked to reach.
path_search_run :: proc(search: ^Path_Search, grid: ^Walk_Grid, budget: int) -> (used: int) {
	if search.state != .Searching { return 0 }
	gen := search.generation
	width := search.width
	for used < budget {
		if len(search.heap) == 0 { search.state = .No_Path; return }
		node := heap_pop(&search.heap)
		cell := int(node.cell)
		if search.closed[cell] == gen { continue }
		search.closed[cell] = gen
		used += 1
		search.expanded += 1
		x, y := cell % width, cell / width
		if goal_reached(search.goal, x, y) {
			search.found_cell = node.cell
			search.state = .Found
			return
		}
		if search.expanded >= PATH_SEARCH_LIMIT { search.state = .No_Path; return }
		g := search.g[cell]
		// Only the start's own blocked ground is ever expanded (open ground
		// never steps onto blocked ground), so this is the way out of it: no
		// more blocked steps than the nearest open cell needs, so it cannot
		// run on through water or a forest joined to the house.
		on_blocked := walk_grid_blocked(grid, x, y)
		if on_blocked && search.escape_steps < 0 {
			_, _, steps, open := walk_grid_nearest_open(grid, x, y)
			search.escape_steps = open ? steps - 1 : 0
		}
		blocked_steps := int(g / PATH_COST_ESCAPE)
		for n in cell_neighbours(x, y) {
			nx, ny := n[0], n[1]
			if !walk_grid_inside(grid, nx, ny) { continue }
			is_target := nx == search.goal.x && ny == search.goal.y
			escape := false
			if !is_target && walk_grid_blocked(grid, nx, ny) {
				if !on_blocked || blocked_steps >= search.escape_steps { continue }
				escape = true
			}
			next := ny * width + nx
			if search.closed[next] == gen { continue }
			cost := g + i32(path_step_cost(grid, x, y, nx, ny))
			if escape { cost += PATH_COST_ESCAPE }
			if search.seen[next] == gen && search.g[next] <= cost { continue }
			search.seen[next] = gen
			search.g[next] = cost
			search.parent[next] = i32(cell)
			heap_push(&search.heap, Path_Heap_Node{f = cost + goal_estimate(search.goal, nx, ny, grid.roads > 0), cell = i32(next)})
		}
	}
	return
}

// path_search_result writes the found path, start excluded, into `path`.
path_search_result :: proc(search: ^Path_Search, path: ^[dynamic]Path_Cell) -> bool {
	clear(path)
	if search.state != .Found { return false }
	cell := search.found_cell
	for cell >= 0 && cell != search.start {
		append(path, Path_Cell{i32(int(cell) % search.width), i32(int(cell) / search.width)})
		cell = search.parent[cell]
	}
	// Collected goal first; reverse into walking order.
	for i in 0 ..< len(path) / 2 {
		j := len(path) - 1 - i
		path[i], path[j] = path[j], path[i]
	}
	return true
}

// find_path runs a whole search at once, for tests and tools.
find_path :: proc(search: ^Path_Search, grid: ^Walk_Grid, from_x, from_y: int, goal: Path_Goal, path: ^[dynamic]Path_Cell) -> bool {
	path_search_begin(search, from_x, from_y, goal)
	for search.state == .Searching { path_search_run(search, grid, PATH_SEARCH_LIMIT) }
	return path_search_result(search, path)
}
