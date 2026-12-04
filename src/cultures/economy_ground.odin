package cultures

// The ground under the economy: water and nutrition, and the map's regions.
//
// **Water and nutrition** (research/production/wells_growth_planting.md 2). The
// original keeps one byte per terrain point (the half-resolution grid, width/2
// x height/2): water in the high nibble, nutrition in the low one (the map's
// `oibm` chunk, map +0x80, [0x4bd04c]). It recomputes the whole layer at mission
// start from the terrain patterns (0x41d6be), so the stored chunk is not used:
//
// - nutrition = (sum_own + sum_ring1 / 6) / 4 (0x41d3d0), sum_own the pattern
//   `MaxNutritional` of the point's two triangles, sum_ring1 the same for the
//   six neighbouring points (12 values);
// - water = ((same with `MaxWater`) + 10 x holes) & 15 (0x41d4b7, 0x41f666): the
//   dug-water bonus counts the water holes (`rtsm` bit 0 set, & 0x30 == 0x10) on
//   the point's cell and its six neighbours, and the sum wraps.
//
// The triangle patterns are taken from the map's authored `apem`/`bpem`, as the
// original's are (0x41f0ff looks each pair up with 0x407102, a plain table search;
// roads and water holes are drawn over the ground from `rtsm`,
// research/production/roads_drawing.md). A cell reads its point,
// or the mean of two points between them (0x41c3ce, 0x41c2c0).
//
// **Regions** (animal_trades.md 1.4; combat/SPEC.md alarm). The original floods
// the map into connected regions (byte map [0x4bd050], 0x41c911) and erases
// those under 10 cells. Record +0 == 1 marks a water body; record +0xc counts the
// huntable animals standing in it. Here a region is a connected run of land
// cells or of water cells [I: what the original floods over beyond land and
// water is not read]; regions under REGION_MIN_CELLS cells and those past the
// 250th are none (REGION_NONE). A cell is water when it is off buildable
// ground (the map's `sfgm` bit 1 clear) and its point's terrain is a water
// pattern; the map's black border (`Border 1`, GroundFlagSet 1) is in no
// region [D patterndefs_normal.cif; the user: there is no water round the
// map]. Before, every cell off buildable ground was water, so the border
// joined the sea and fishermen fished it.

// The dug-water bonus per water hole (0x41f666) and the nibble mask (0x41d4b7).
GROUND_HOLE_BONUS :: 10
GROUND_NIBBLE :: 15
// Regions with fewer cells are erased [I: SPEC.md "under 10 cells erased"]; the
// byte map holds valid regions below 0xfa (0x41c911).
REGION_MIN_CELLS :: 10
REGION_MAX :: 0xfa
REGION_NONE :: u8(0xff)
// Region kinds (record +0): 1 is a water body (the fish and the fisherman).
REGION_LAND :: u8(0)
REGION_WATER :: u8(1)

Ground_Layer :: struct {
	// The cell grid, and the terrain points (width / 2 x height / 2).
	width, height:   int,
	points_w, points_h: int,
	water:     []u8,
	nutrition: []u8,
}

Region_Map :: struct {
	width, height: int,
	// Per cell its region, REGION_NONE for none.
	cells:    []u8,
	// Per region its kind, its cell count and the huntable animals standing in it.
	kind:     [dynamic]u8,
	size:     [dynamic]int,
	huntable: [dynamic]int,
}

destroy_ground_layer :: proc(layer: ^Ground_Layer) {
	delete(layer.water)
	delete(layer.nutrition)
	layer^ = Ground_Layer{}
}

destroy_region_map :: proc(regions: ^Region_Map) {
	delete(regions.cells)
	delete(regions.kind)
	delete(regions.size)
	delete(regions.huntable)
	regions^ = Region_Map{}
}

// hex_step is the neighbour in direction 0..5 (E, SE, SW, W, NW, NE) on the
// odd-row-shifted grid (0x423eda); directions 6.. are no step.
hex_step :: proc(x, y, direction: int) -> (int, int) {
	return combat_cell_step(x, y, direction)
}

// hex_ring_cell is the i-th cell (0 ..< 6 r) of the hex ring at distance r: the
// walk starts r steps in direction 4 (NW) and goes round in directions 0..5, r
// steps each, stepping before each cell (0x423ae3, 0x424250). r 0 is the cell.
hex_ring_cell :: proc(x, y, r, i: int) -> (int, int) {
	if r <= 0 { return x, y }
	cx, cy := x, y
	for _ in 0 ..< r { cx, cy = hex_step(cx, cy, 4) }
	side, along := i / r, i % r
	for s in 0 ..< side { for _ in 0 ..< r { cx, cy = hex_step(cx, cy, s) } }
	for _ in 0 ..= along { cx, cy = hex_step(cx, cy, side) }
	return cx, cy
}

@(private = "file")
wrap_index :: proc(value, size: int) -> int {
	if size <= 0 { return 0 }
	return (value % size + size) % size
}

// ground_point_cell is the cell a terrain point stands on, (2 hx + (hy & 1),
// 2 hy) (0x422839).
ground_point_cell :: proc(hx, hy: int) -> (int, int) {
	return 2 * hx + (hy & 1), 2 * hy
}

// ground_cell_point is the terrain point a cell belongs to and where in it the
// cell lies (0x42285a, 0x42289b).
ground_cell_point :: proc(x, y: int) -> (hx, hy, sx, sy: int) {
	hy, sy = y >> 1, y & 1
	switch y & 3 {
	case 1:
		hx, sx = (x + 1) >> 1, (x - 1) & 1
	case 2:
		hx, sx = (x - 1) >> 1, (x - 1) & 1
	case:
		hx, sx = x >> 1, x & 1
	}
	return
}

// ground_water_hole: an `rtsm` value marks a dug water hole (0x41f5d4).
ground_water_hole :: proc(value: u16) -> bool {
	return value & ROAD_MARK != 0 && value & ROAD_KIND_BITS == ROAD_KIND_WATER
}

// Ground_Patterns is what the layer is computed from, per terrain point: the
// MaxWater and MaxNutritional of its two triangles' patterns.
Ground_Patterns :: struct {
	water_a, water_b: []u8,
	nutrition_a, nutrition_b: []u8,
}

// build_ground_layer computes every point's water and nutrition (0x41d6be).
// roads is the map's `rtsm` layer, u16 per cell (empty: no holes).
build_ground_layer :: proc(layer: ^Ground_Layer, width, height: int, patterns: Ground_Patterns, roads: []u8, allocator := context.allocator) {
	layer.width, layer.height = width, height
	layer.points_w, layer.points_h = width / 2, height / 2
	n := layer.points_w * layer.points_h
	layer.water = make([]u8, n, allocator)
	layer.nutrition = make([]u8, n, allocator)
	if n == 0 || len(patterns.water_a) < n || len(patterns.water_b) < n || len(patterns.nutrition_a) < n || len(patterns.nutrition_b) < n { return }
	for hy in 0 ..< layer.points_h {
		for hx in 0 ..< layer.points_w {
			ground_update_point(layer, patterns, roads, hx, hy)
		}
	}
}

// ground_update_point recomputes one point (0x41d5c2).
ground_update_point :: proc(layer: ^Ground_Layer, patterns: Ground_Patterns, roads: []u8, hx, hy: int) {
	pw, ph := layer.points_w, layer.points_h
	at :: proc(pw, ph, x, y: int) -> int { return wrap_index(y, ph) * pw + wrap_index(x, pw) }
	own := at(pw, ph, hx, hy)
	water_own := int(patterns.water_a[own]) + int(patterns.water_b[own])
	food_own := int(patterns.nutrition_a[own]) + int(patterns.nutrition_b[own])
	water_ring, food_ring := 0, 0
	for d in 0 ..< 6 {
		nx, ny := hex_step(hx, hy, d)
		i := at(pw, ph, nx, ny)
		water_ring += int(patterns.water_a[i]) + int(patterns.water_b[i])
		food_ring += int(patterns.nutrition_a[i]) + int(patterns.nutrition_b[i])
	}
	holes := 0
	if len(roads) >= layer.width * layer.height * 2 && layer.width > 0 && layer.height > 0 {
		cx, cy := ground_point_cell(wrap_index(hx, pw), wrap_index(hy, ph))
		for d in -1 ..< 6 {
			x, y := cx, cy
			if d >= 0 { x, y = hex_step(cx, cy, d) }
			if x < 0 || y < 0 || x >= layer.width || y >= layer.height { continue }
			i := y * layer.width + x
			if ground_water_hole(u16(roads[2 * i]) | u16(roads[2 * i + 1]) << 8) { holes += 1 }
		}
	}
	// The bonus is added in 8 bits and masked, so it wraps (0x41d4b7).
	water := u8((water_own + water_ring / 6) / 4 + GROUND_HOLE_BONUS * holes) & GROUND_NIBBLE
	layer.water[own] = water
	layer.nutrition[own] = u8((food_own + food_ring / 6) / 4) & GROUND_NIBBLE
}

@(private = "file")
ground_cell_value :: proc(layer: ^Ground_Layer, values: []u8, x, y: int) -> int {
	if layer.points_w <= 0 || layer.points_h <= 0 || len(values) < layer.points_w * layer.points_h { return 0 }
	hx, hy, sx, sy := ground_cell_point(x, y)
	pw, ph := layer.points_w, layer.points_h
	own := int(values[wrap_index(hy, ph) * pw + wrap_index(hx, pw)])
	if sx == 0 && sy == 0 { return own }
	nx, ny := hx + 1, hy
	if sy == 1 { nx, ny = hx + (hy & 1), hy + 1 }
	other := int(values[wrap_index(ny, ph) * pw + wrap_index(nx, pw)])
	return (own + other) >> 1
}

// ground_water / ground_nutrition read a cell's value (0x41c3ce, 0x41c2c0).
ground_water :: proc(layer: ^Ground_Layer, x, y: int) -> int {
	return ground_cell_value(layer, layer.water, x, y)
}

ground_nutrition :: proc(layer: ^Ground_Layer, x, y: int) -> int {
	return ground_cell_value(layer, layer.nutrition, x, y)
}

// ground_ring_water is the most water over hex rings 1..rings round a cell; the
// cell itself is not read (0x41c4df, the well's test with 4).
ground_ring_water :: proc(layer: ^Ground_Layer, x, y, rings: int) -> int {
	best := 0
	for r in 1 ..= rings {
		for i in 0 ..< 6 * r {
			cx, cy := hex_ring_cell(x, y, r, i)
			best = max(best, ground_water(layer, cx, cy))
		}
	}
	return best
}

// ground_fits: the cell's water and nutrition lie in an element's ranges (the
// seedling's, 0x423b50.., 0x455ff4).
ground_fits :: proc(layer: ^Ground_Layer, element: ^Landscape_Element, x, y: int) -> bool {
	water := ground_water(layer, x, y)
	if water < element.water_necessity || water > element.water_limit { return false }
	food := ground_nutrition(layer, x, y)
	return food >= element.nutritional_necessity && food <= element.nutritional_limit
}

// ground_compare_stored counts the points whose computed byte (water << 4 |
// nutrition) equals the map's stored `oibm` byte.
ground_compare_stored :: proc(layer: ^Ground_Layer, stored: []u8) -> (same, total: int) {
	total = min(len(stored), len(layer.water))
	for i in 0 ..< total {
		if stored[i] == layer.water[i] << 4 | layer.nutrition[i] { same += 1 }
	}
	return
}

// build_region_map floods land and water into regions. With `terrain` (one
// GROUND_KIND_* per cell) water is its water and the map's border is in no
// region; without it water is every cell off the map's buildable ground
// (ground flags bit 1 clear; empty: all land).
build_region_map :: proc(regions: ^Region_Map, width, height: int, ground: []u8, allocator := context.allocator, terrain: []u8 = nil) {
	regions.width, regions.height = width, height
	n := width * height
	regions.cells = make([]u8, n, allocator)
	regions.kind = make([dynamic]u8, allocator)
	regions.size = make([dynamic]int, allocator)
	regions.huntable = make([dynamic]int, allocator)
	for &c in regions.cells { c = REGION_NONE }
	if n == 0 { return }
	use_terrain := len(terrain) == n
	is_water :: proc(ground, terrain: []u8, use_terrain: bool, i: int) -> bool {
		if use_terrain { return terrain[i] == GROUND_KIND_WATER }
		return len(ground) > i && ground[i] & GROUND_LAND == 0
	}
	label := make([]i32, n, context.temp_allocator)
	for &l in label { l = -1 }
	stack := make([dynamic]i32, context.temp_allocator)
	sizes := make([dynamic]int, context.temp_allocator)
	kinds := make([dynamic]u8, context.temp_allocator)
	for start in 0 ..< n {
		if label[start] >= 0 || use_terrain && terrain[start] == GROUND_KIND_BORDER { continue }
		water := is_water(ground, terrain, use_terrain, start)
		id := i32(len(sizes))
		append(&sizes, 0)
		append(&kinds, water ? REGION_WATER : REGION_LAND)
		label[start] = id
		append(&stack, i32(start))
		for len(stack) > 0 {
			cell := int(pop(&stack))
			sizes[id] += 1
			x, y := cell % width, cell / width
			for d in 0 ..< 6 {
				nx, ny := hex_step(x, y, d)
				if nx < 0 || ny < 0 || nx >= width || ny >= height { continue }
				next := ny * width + nx
				if label[next] >= 0 || use_terrain && terrain[next] == GROUND_KIND_BORDER || is_water(ground, terrain, use_terrain, next) != water { continue }
				label[next] = id
				append(&stack, i32(next))
			}
		}
	}
	// Keep the regions with at least REGION_MIN_CELLS cells, numbered in the
	// order the flood found them, up to the byte map's limit.
	remap := make([]u8, len(sizes), context.temp_allocator)
	for size, i in sizes {
		remap[i] = REGION_NONE
		if size < REGION_MIN_CELLS || len(regions.kind) >= REGION_MAX { continue }
		remap[i] = u8(len(regions.kind))
		append(&regions.kind, kinds[i])
		append(&regions.size, size)
		append(&regions.huntable, 0)
	}
	for i in 0 ..< n { regions.cells[i] = label[i] >= 0 ? remap[label[i]] : REGION_NONE }
}

// region_at is a cell's region, REGION_NONE outside the map or in none.
region_at :: proc(regions: ^Region_Map, x, y: int) -> u8 {
	if x < 0 || y < 0 || x >= regions.width || y >= regions.height || len(regions.cells) == 0 { return REGION_NONE }
	return regions.cells[y * regions.width + x]
}

// region_is_water: the region is a water body (kind 1).
region_is_water :: proc(regions: ^Region_Map, region: u8) -> bool {
	return int(region) < len(regions.kind) && regions.kind[region] == REGION_WATER
}

// region_huntable is how many huntable animals stand in the region (+0xc).
region_huntable :: proc(regions: ^Region_Map, region: u8) -> int {
	if int(region) >= len(regions.huntable) { return 0 }
	return regions.huntable[region]
}

region_count_huntable :: proc(regions: ^Region_Map, region: u8, delta: int) {
	if int(region) >= len(regions.huntable) { return }
	regions.huntable[region] = max(regions.huntable[region] + delta, 0)
}
