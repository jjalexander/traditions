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
