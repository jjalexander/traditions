package cultures

import rl "vendor:raylib"

// Roads, water holes and snow over the ground (research/production/roads_drawing.md).
// The original does not put them into the terrain patterns: the terrain draw lays a
// second mesh of small triangles at cell resolution over the ground. Each cell owns
// two of them, the one pointing down (the cell, its down-right and down-left
// neighbours) and the one pointing up (the cell, east, down-right), drawn when any
// corner has a mark (0x40b470, 0x40b5f2). The corners' marks give the shape (Road2,
// Road1, ... Road_full), the kind (`rtsm` & 0x30: road, water hole, snow) the
// pattern set, both from road.cif. The original keeps the neighbours' marks in the
// cell's low byte (0x41f26c); here they are read from the neighbours at draw time,
// which gives the same bits (checked on every shipped map).

MAP_ROAD_PATH :: "data_v/ve_graphics/roads/road.cif"
// road.cif's sections in order: road (set 255), river (210, the water holes),
// snow (211, the 0x20 kind).
MAP_ROAD_KINDS :: 3
// One pattern per corner mask 1..7.
MAP_ROAD_SHAPES :: 7

// map_load_road_patterns reads road.cif's `patterna` / `patternb` (set, id pairs
// for masks 1..7) into the view's pattern indices; a kind, triangle or shape the
// file lacks stays -1 and is not drawn.
map_load_road_patterns :: proc(view: ^Map_View, assets: ^Render_Assets) {
	for &kind in view.road_patterns { for &side in kind { for &shape in side { shape = -1 } } }
	bytes, found := render_asset_bytes(assets, MAP_ROAD_PATH)
	if !found { return }
	definition, error := parse_definition(bytes)
	defer destroy_definition(&definition)
	if error != .None { return }
	kind := 0
	for &section in definition.sections {
		if kind >= MAP_ROAD_KINDS { break }
		for field in section.fields {
			side := -1
			if field.key == "patterna" { side = 0 } else if field.key == "patternb" { side = 1 }
			if side < 0 { continue }
			for shape in 0 ..< MAP_ROAD_SHAPES {
				if 2 * shape + 1 >= len(field.args) { break }
				set, set_ok := definition_integer(field.args[2 * shape])
				id, id_ok := definition_integer(field.args[2 * shape + 1])
				if !set_ok || !id_ok { continue }
				key := set << 8 | id
				if key >= 0 && key < len(view.pattern_indices) { view.road_patterns[kind][side][shape] = view.pattern_indices[key] }
			}
		}
		kind += 1
	}
}

// map_road_mark: the cell's own mark (bit 0) and its kind (0x30) as 0..3; false
// off the map or without the layer.
map_road_mark :: proc(view: ^Map_View, x, y: int) -> (kind: int, marked: bool) {
	width, height := int(view.parsed.width), int(view.parsed.depth)
	if x < 0 || y < 0 || x >= width || y >= height || len(view.roads) < width * height * 2 { return 0, false }
	i := 2 * (y * width + x)
	value := u16(view.roads[i]) | u16(view.roads[i + 1]) << 8
	if value & 1 == 0 { return 0, false }
	return int(value >> 4) & 3, true
}

// map_cell_corner is a cell's place on the terrain: its point, or the midpoint
// of the two terrain points it lies between (the original passes (a + b) / 2 for
// x, y and light), with the light of the pattern drawn there.
@(private = "file")
map_cell_corner :: proc(view: ^Map_View, x, y: int, pattern: ^Pattern_Definition, camera: ^Map_Camera) -> (position: rl.Vector2, brightness: f32) {
	columns := int(view.parsed.width) / 2
	rows := int(view.parsed.depth) / 2
	half := map_cell_half_steps(x, y)
	// Terrain point (c, r) sits at half step 4c + 2 (r % 2).
	point_of :: proc(half, row: int) -> (int, bool) {
		rest := half - 2 * (row % 2)
		if rest % 4 != 0 { return 0, false }
		return rest / 4, true
	}
	a, b: [2]int
	if y % 2 == 0 {
		row := y / 2
		if c, ok := point_of(half, row); ok {
			a, b = {c, row}, {c, row}
		} else {
			c0, _ := point_of(half - 2, row)
			a, b = {c0, row}, {c0 + 1, row}
		}
	} else {
		r0, r1 := y / 2, y / 2 + 1
		if c, ok := point_of(half - 1, r0); ok {
			c1, _ := point_of(half + 1, r1)
			a, b = {c, r0}, {c1, r1}
		} else {
			c0, _ := point_of(half + 1, r0)
			c1, _ := point_of(half - 1, r1)
			a, b = {c0, r0}, {c1, r1}
		}
	}
	vertex :: proc(columns, rows: int, p: [2]int) -> int {
		return clamp(p[1], 0, rows - 1) * columns + clamp(p[0], 0, columns - 1)
	}
	va, vb := vertex(columns, rows, a), vertex(columns, rows, b)
	offset := 0
	for v in ([2]int{va, vb}) {
		height := 0
		if v >= 0 && v < len(view.heights) { height = int(view.heights[v]) }
		offset += terrain_elevation_offset(height)
	}
	world := Terrain_Point{x = half * (TERRAIN_HALF_WIDTH / 2), y = y * TERRAIN_HALF_HEIGHT + offset / 2}
	brightness = (map_light(view, va, pattern) + map_light(view, vb, pattern)) / 2
	return map_screen_point(world, camera), brightness
}

// draw_map_roads draws the cells' road triangles over the terrain in view (the
// terrain point rows and columns given), inside the terrain's batch.
draw_map_roads :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, row_min, row_max, column_min, column_max: int, current_texture: ^u32, batch_open: ^bool) {
	width, height := int(view.parsed.width), int(view.parsed.depth)
	if len(view.roads) < width * height * 2 || width <= 0 || height <= 0 { return }
	y0, y1 := max(2 * row_min - 1, 0), min(2 * row_max + 1, height)
	x0, x1 := max(2 * column_min - 2, 0), min(2 * column_max + 2, width)
	for y in y0 ..< y1 {
		shift := y & 1
		for x in x0 ..< x1 {
			own_kind, own := map_road_mark(view, x, y)
			e_kind, e := map_road_mark(view, x + 1, y)
			dl_kind, dl := map_road_mark(view, x - 1 + shift, y + 1)
			dr_kind, dr := map_road_mark(view, x + shift, y + 1)
			if !own && !e && !dl && !dr { continue }
			// Down: the cell, down-right, down-left; mask own 1, down-left 2,
			// down-right 4; the kind the cell's, else its two neighbours' ORed.
			down := (own ? 1 : 0) | (dl ? 2 : 0) | (dr ? 4 : 0)
			if down != 0 {
				kind := own ? own_kind : (dl ? dl_kind : 0) | (dr ? dr_kind : 0)
				draw_road_triangle(view, assets, camera, kind, 0, down, [3][2]int{{x, y}, {x + shift, y + 1}, {x - 1 + shift, y + 1}}, current_texture, batch_open)
			}
			// Up: the cell, east, down-right; mask own 1, east 2, down-right 4.
			up := (own ? 1 : 0) | (e ? 2 : 0) | (dr ? 4 : 0)
			if up != 0 {
				kind := own ? own_kind : (e ? e_kind : 0) | (dr ? dr_kind : 0)
				draw_road_triangle(view, assets, camera, kind, 1, up, [3][2]int{{x, y}, {x + 1, y}, {x + shift, y + 1}}, current_texture, batch_open)
			}
		}
	}
}

@(private = "file")
draw_road_triangle :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, kind, side, mask: int, cells: [3][2]int, current_texture: ^u32, batch_open: ^bool) {
	if kind < 0 || kind >= MAP_ROAD_KINDS || mask < 1 || mask > MAP_ROAD_SHAPES { return }
	index := view.road_patterns[kind][side][mask - 1]
	if index < 0 || index >= len(view.terrain.patterns) { return }
	pattern := &view.terrain.patterns[index]
	positions: [3]rl.Vector2
	brightness: [3]f32
	for cell, i in cells { positions[i], brightness[i] = map_cell_corner(view, cell[0], cell[1], pattern, camera) }
	draw_pattern_triangle(view, assets, pattern, side == 0 ? pattern.a : pattern.b, positions, brightness, current_texture, batch_open)
}
