package cultures

import "core:fmt"
import "core:math"
import "core:strings"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

MAP_TERRAIN_PATH :: "data_v/ve_graphics/pattern1/patterndefs_normal.cif"
MAP_HOUSES_PATH :: "data_v/ve_graphics/houses/houses.cif"
MAP_CREATURES_PATH :: "data_v/ve_graphics/creatures/z_creature_descriptions.cif"
MAP_ANIMATIONS_PATH :: "data_v/ve_graphics/creatures/z_animation_descriptions.cif"
MAP_WALK_DATA_PATH :: "data_v/ve_graphics/creatures/z_walkdata_descriptions.cif"
CREATURE_TEXTURE_BASE :: 1 << 20
MAP_LANDSCAPE_PATH :: "data_v/ve_graphics/landscape/landscapedefs.cif"
MAP_HALF_WIDTH :: f32(TERRAIN_HALF_WIDTH)
MAP_HALF_HEIGHT :: f32(TERRAIN_HALF_HEIGHT)

// Texture cache key: one sprite per element, frame and shadow variant. Creature
// frames take CREATURE_TEXTURE_BASE plus their library's index as the element:
// every person and animal shares them, and the draw's colours come from its
// palette (creature_sprites.odin).
Map_Texture_Key :: struct {
	element: int,
	frame:   int,
	shadow:  bool,
}

// A person's layers (person_overlays.odin): the body (and its shadow), the head
// and the cap, drawn in that order.
MAP_LAYER_BODY :: 0
MAP_LAYER_HEAD :: 1
MAP_LAYER_CAP :: 2

Map_Texture :: struct {
	element: int,
	frame: int,
	shadow: bool,
	texture: rl.Texture,
	hotspot: Terrain_Point,
	width, height: int,
	// Packed sprites share one page texture and carry their own rect: a texture per
	// sprite made raylib flush its batch on nearly every sprite in the world pass.
	packed: bool,
	page: int,
	rect: rl.Rectangle,
	// A creature frame in an index page (creature_sprites.odin): drawn through the
	// world shader's palette lookup; `page` then indexes the creature pages.
	// uses_palette: some texel takes the draw's palette, so the frame cannot be
	// drawn for a draw whose palette did not resolve.
	indexed:      bool,
	uses_palette: bool,
}

// Sprite pages group many sprites into one texture so consecutive world draws keep the
// same binding. Pages are fixed-size shelves with a transparent pad between sprites.
MAP_SPRITE_PAGE_SIZE :: 2048
MAP_SPRITE_PAGE_PAD :: 1

// Sprite_Shelf places sprites on a page in rows (shelves), left to right, with
// a transparent pad around each.
Sprite_Shelf :: struct {
	width, height: int,
	cursor_x, cursor_y, shelf_height: int,
}

sprite_shelf_new :: proc(width, height: int) -> Sprite_Shelf {
	return Sprite_Shelf{width = width, height = height, cursor_x = MAP_SPRITE_PAGE_PAD, cursor_y = MAP_SPRITE_PAGE_PAD}
}

// sprite_shelf_page_size is the side of the page a sprite goes to: the common
// size, or a page of its own for a sprite larger than that.
sprite_shelf_page_size :: proc(width, height: int) -> int {
	return max(max(width, height) + 2 * MAP_SPRITE_PAGE_PAD, MAP_SPRITE_PAGE_SIZE)
}

// sprite_shelf_place takes the next spot for a width x height sprite, opening a
// new shelf when the current one is full; false when the page is full.
sprite_shelf_place :: proc(shelf: ^Sprite_Shelf, width, height: int) -> (x, y: int, ok: bool) {
	pad := MAP_SPRITE_PAGE_PAD
	if shelf.cursor_x + width + pad > shelf.width {
		shelf.cursor_x = pad
		shelf.cursor_y += shelf.shelf_height + pad
		shelf.shelf_height = 0
	}
	if shelf.cursor_y + height + pad > shelf.height { return 0, 0, false }
	x, y = shelf.cursor_x, shelf.cursor_y
	shelf.cursor_x += width + pad
	shelf.shelf_height = max(shelf.shelf_height, height)
	return x, y, true
}

Map_Sprite_Page :: struct {
	texture: rl.Texture,
	using shelf: Sprite_Shelf,
	pixels: []rl.Color,
	dirty: bool,
	// Sealed pages have their CPU copy freed after upload: the load pass fills them, and
	// only sprites created later need a writable page.
	sealed: bool,
}

map_sprite_page_new :: proc(view: ^Map_View, width, height: int) -> int {
	pixels := make([]rl.Color, width * height)
	page := Map_Sprite_Page{shelf = sprite_shelf_new(width, height), pixels = pixels}
	page.texture = upload_rgba(width, height, pixels)
	rl.SetTextureFilter(page.texture, .POINT)
	append(&view.sprite_pages, page)
	return len(view.sprite_pages) - 1
}

// map_sprite_pack copies one decoded sprite into a page and returns its rect. Sprites
// larger than a page get pages of their own instead of being rejected.
map_sprite_pack :: proc(view: ^Map_View, width, height: int, pixels: []rl.Color) -> (page: int, rect: rl.Rectangle, ok: bool) {
	if width <= 0 || height <= 0 || len(pixels) != width * height { return 0, {}, false }
	needed := sprite_shelf_page_size(width, height)
	page = -1
	x, y: int
	for &candidate, index in view.sprite_pages {
		if candidate.sealed || candidate.width != needed { continue }
		placed: bool
		x, y, placed = sprite_shelf_place(&candidate.shelf, width, height)
		if placed { page = index; break }
	}
	if page < 0 {
		page = map_sprite_page_new(view, needed, needed)
		x, y, _ = sprite_shelf_place(&view.sprite_pages[page].shelf, width, height)
	}
	target := &view.sprite_pages[page]
	for row in 0 ..< height {
		source := pixels[row * width:(row + 1) * width]
		destination := (y + row) * target.width + x
		copy(target.pixels[destination:destination + width], source)
	}
	target.dirty = true
	return page, rl.Rectangle{f32(x), f32(y), f32(width), f32(height)}, true
}

map_sprite_pages_flush :: proc(view: ^Map_View) {
	for &page in view.sprite_pages {
		if !page.dirty || page.texture.id == 0 { continue }
		rl.UpdateTexture(page.texture, raw_data(page.pixels))
		page.dirty = false
	}
}

// map_sprite_pages_seal uploads everything the load pass packed and frees the CPU copy,
// which is what the pages need while they are still being filled.
map_sprite_pages_seal :: proc(view: ^Map_View) {
	map_sprite_pages_flush(view)
	for &page in view.sprite_pages {
		if page.sealed { continue }
		delete(page.pixels)
		page.pixels = nil
		page.sealed = true
	}
	view.sprite_pages_sealed = true
}

map_sprite_pages_destroy :: proc(view: ^Map_View) {
	for &page in view.sprite_pages {
		unload_texture(&page.texture)
		delete(page.pixels)
	}
	delete(view.sprite_pages)
}

Map_Atlas :: struct {
	set_id: int,
	texture: rl.Texture,
	width, height: int,
	// Where the atlas sits in Map_View.terrain_page; -1 when it is not in the page.
	page_x, page_y: int,
	// The decoded texels, kept only until build_terrain_page copies them into the page.
	pixels: []rl.Color,
}

// The terrain page holds every terrain and transition atlas in one texture, so the
// terrain pass never switches texture and raylib only flushes at the vertex limit (it
// switched, and so flushed, about 4,800 times a frame zoomed out). Each atlas is framed
// by copies of its edge texels: a fragment on a shared triangle edge can interpolate a
// hair outside its UV triangle, and the frame keeps it on the atlas. The page is the
// smallest of these sides that holds every atlas; the installation's 27 atlases of
// 256x256 fit 2048 (7x7 framed slots).
TERRAIN_PAGE_SIZES :: [2]int{2048, 4096}
TERRAIN_PAGE_GUTTER :: 2

Map_View :: struct {
	path: string,
	parsed: Cultures_Map,
	terrain: Terrain_Definitions,
	transition_lookup: Terrain_Transition_Lookup,
	terrain_page: rl.Texture,
	// Per animation: -1 not yet known, 0 no shadow sprites, 1 shadow sprites shipped.
	shadow_available: []i8,
	landscape: Landscape_Set,
	placements: Landscape_Data,
	heights: []u8,
	lights: []u8,
	patterns_a: []u8,
	patterns_b: []u8,
	pattern_indices: []int,
	// Roads, water holes and snow are drawn over the ground from the cells'
	// `rtsm` marks (draw_map_roads): the running economy's layer, borrowed and
	// nil outside a game, and road.cif's patterns per kind, triangle (A down,
	// B up) and corner mask - 1, as indices into terrain.patterns (-1 none).
	roads: []u8,
	road_patterns: [MAP_ROAD_KINDS][2][MAP_ROAD_SHAPES]int,
	atlases: [dynamic]Map_Atlas,
	textures: [dynamic]Map_Texture,
	sprite_pages: [dynamic]Map_Sprite_Page,
	sprite_pages_sealed: bool,
	// People's and animals' frames as palette indices, and their palettes.
	creature_sprites: Creature_Sprites,
	batch_vertices: int,
	// Sprite draws and the texture switches among them: a switch is what makes raylib
	// flush its batch, so this is the honest draw-call count for the world pass.
	unsupported_frames: int,
	unsupported_creatures: int,
	report_absent_art: bool,
	sprite_draws: int,
	sprite_texture_switches: int,
	last_sprite_texture: u32,
	texture_index: map[Map_Texture_Key]int,
	// Names of visual libraries that are not installed, so a missing library is not
	// re-searched in the archive for every sprite that references it.
	missing_libraries: [dynamic]string,
	// Per-name landscape element lookup and per-element shadow sprite counts, both
	// built once: the drawing loop used to re-scan the landscape set and the visual
	// archive for every placement.
	element_for_name: []int,
	// Landscape elements this map actually places, so the load uploads only those.
	used_elements: []int,
	shadow_counts:    []int,
	// Each placement's fence rail links (build_fence_links), the rail colour and the
	// texture entry of the solid texel the rails are drawn from (-1 until packed).
	fence_links:       []Fence_Links,
	fence_rail_color:  rl.Color,
	fence_rail_texel:  int,
	order: [dynamic]int,
	world_draws: [dynamic]World_Draw,
	// world_draws is sorted by row then column; row_offsets[r] is the first draw of row
	// r, so a frame only walks the rows and columns inside the camera view.
	row_offsets: []int,
	// Draw indices inside the last camera view, rebuilt only when the camera or the cull
	// rect changes.
	visible_draws:  [dynamic]int,
	visible_camera: Map_Camera,
	visible_cull:   rl.Rectangle,
	visible_valid:  bool,
	// Mission script placements (`data_m/<map>_a.cif`). Houses are drawn from
	// the landscape element named by houses.cif's TempLandscape; creatures are
	// counted but not drawn yet.
	mission: Mission_Definition,
	has_mission: bool,
	house_set: House_Set,
	has_house_set: bool,
	// Our own pictures of tribe variants (house_art.odin), and per house type
	// which one draws it (-1 none), filled as types are first drawn.
	house_art:    [dynamic]House_Art,
	house_art_of: map[int]int,
	mission_houses: [dynamic]Mission_House_Draw,
	// House signs (house_signs.odin): the sign01-05 and signresident01-03
	// elements, -1 when missing, one sign per occupant and the dwellings' family
	// banners, rebuilt from the job session.
	sign_elements: [5]int,
	banner_elements: [3]int,
	house_signs: [dynamic]House_Sign_Draw,
	house_banners: [dynamic]House_Banner_Draw,
	creature_set: Creature_Set,
	has_creature_set: bool,
	animations: Animation_Set,
	has_animations: bool,
	walks: Walk_Set,
	has_walks: bool,
	mission_creature_draws: [dynamic]Mission_Creature_Draw,
	// x_random_remaps.cif and each placed person's own colour table.
	remap_groups: Remap_Random_Groups,
	has_remap_groups: bool,
	person_colors: [dynamic][256]Rgb,
	// Each player's colour 0-9 from the script's PlayerColor commands.
	player_colors: [MAX_JOB_PLAYERS]int,
	// Each player's tribe OverlayRange table, copied from tribes.cif; a player
	// without a tribe wears no overlays.
	player_overlay_ranges: [MAX_JOB_PLAYERS][OVERLAY_CATEGORIES]Overlay_Range,
	player_has_tribe:      [MAX_JOB_PLAYERS]bool,
	// The selected creature's heart and light pulse (selection.odin), and the
	// light levels from gouraud.dat they are measured in.
	selection_heart: Selection_Heart,
	gouraud:         Gouraud_Header,
	// How far the clock is into the next step, for the economy's walkers; 1 (their
	// latest position) unless the live frame sets it.
	walker_alpha:    f32,
	// People whose table names a Remap16 the remap tables lack.
	unresolved_person_rows: int,
	unresolved_creatures: int,
	mission_creatures: int,
	unmodelled_mission_commands: int,
	unresolved_houses: int,
	unresolved_names: int,
	unresolved_frames: int,
	transition_matches: int,
	transitions_drawn: int,
	transition_unmatched: int,
	transition_ambiguous: int,
	transition_unsupported: int,
	error: Render_Error,
}

map_decode_layer :: proc(view: ^Map_View, tag: string) -> ([]u8, Render_Error) {
	for chunk in view.parsed.chunks {
		if chunk.tag != tag { continue }
		if !is_compressed_map_layer(chunk.payload) { return nil, .Invalid_Map }
		layer, error := decode_map_layer(chunk.payload)
		if error != .None { return nil, .Invalid_Map }
		return layer, .None
	}
	return nil, .None
}

load_map_view :: proc(assets: ^Render_Assets, path: string, allocator := context.allocator) -> Map_View {
	view := Map_View{path = path, error = .None}
	view.pattern_indices = make([]int, 65536, allocator)
	for &index in view.pattern_indices { index = -1 }
	bytes, found := archive_read(&assets.maps, path)
	if !found {
		view.error = .Missing_Asset
		return view
	}
	parsed, map_error := parse_map(bytes, allocator)
	if map_error != .None {
		view.error = .Invalid_Map
		return view
	}
	view.parsed = parsed
	_, validation_error := validate_map(&view.parsed, context.temp_allocator)
	if validation_error != .None {
		view.error = .Invalid_Map
		return view
	}
	error: Render_Error
	view.heights, error = map_decode_layer(&view, "iehm")
	view.lights, error = map_decode_layer(&view, "gilm")
	view.patterns_a, error = map_decode_layer(&view, "apem")
	view.patterns_b, error = map_decode_layer(&view, "bpem")
	if error != .None || len(view.heights) == 0 || len(view.lights) == 0 || len(view.patterns_a) == 0 || len(view.patterns_b) == 0 {
		view.error = .Invalid_Map
		return view
	}
	// A missing or malformed gouraud.dat falls back to the installation's values.
	view.gouraud, _ = load_gouraud_header(assets)
	terrain_bytes, terrain_found := render_asset_bytes(assets, MAP_TERRAIN_PATH)
	if !terrain_found { view.error = .Missing_Asset; return view }
	terrain, terrain_error := parse_terrain(terrain_bytes, allocator)
	if terrain_error != .None { view.error = .Invalid_Definition; return view }
	view.terrain = terrain
	if validate_terrain_references(&view.terrain) != .None {
		view.error = .Invalid_Definition
		return view
	}
	for pattern, i in terrain.patterns {
		key := (pattern.set_id << 8) | pattern.id
		if key >= 0 && key < len(view.pattern_indices) { view.pattern_indices[key] = i }
	}
	map_load_road_patterns(&view, assets)
	landscape_bytes, landscape_found := render_asset_bytes(assets, MAP_LANDSCAPE_PATH)
	if !landscape_found { view.error = .Missing_Asset; return view }
	landscape, landscape_error := parse_landscape(landscape_bytes, allocator)
	if landscape_error != .None { fmt.eprintfln("MAP: landscape parse error %v", landscape_error); view.error = .Invalid_Definition; return view }
	view.landscape = landscape
	view.sign_elements = find_house_sign_elements(&view.landscape)
	view.banner_elements = find_house_banner_elements(&view.landscape)
	for chunk in view.parsed.chunks {
		if chunk.tag == "nall" {
			placements, placement_error := parse_nall(chunk.payload, allocator)
			if placement_error != .None { view.error = .Invalid_Map; return view }
			view.placements = placements
			break
		}
	}
	view.atlases = make([dynamic]Map_Atlas, allocator)
	// Never create a GPU texture between rlgl.Begin/End: texture creation
	// changes native renderer state and invalidates an active terrain batch.
	for pattern in view.terrain.patterns {
		map_atlas(&view, assets, pattern.set_id)
	}
	for definition in view.terrain.transition_definitions {
		map_atlas(&view, assets, definition.set_id)
	}
	build_terrain_page(&view)
	view.transition_lookup = build_terrain_transition_lookup(&view.terrain, allocator)
	view.textures = make([dynamic]Map_Texture, allocator)
	view.sprite_pages = make([dynamic]Map_Sprite_Page, allocator)
	view.order = make([dynamic]int, len(view.placements.placements), allocator)
	for _, i in view.order { view.order[i] = i }
	// Placement order is by depth first, then horizontal coordinate and original
	// record index.
	prepare_landscape_order(&view)
	view.mission_houses = make([dynamic]Mission_House_Draw, allocator)
	view.mission_creature_draws = make([dynamic]Mission_Creature_Draw, allocator)
	load_map_mission(&view, assets, allocator)
	load_map_creatures(&view, assets, allocator)
	view.element_for_name = make([]int, len(view.placements.names), allocator)
	for name, i in view.placements.names {
		view.element_for_name[i] = -1
		for &element, index in view.landscape.elements {
			if entry_name_equal(element.name, name) {
				view.element_for_name[i] = index
				break
			}
		}
	}
	used := make([dynamic]int, 0, len(view.landscape.elements), allocator)
	seen := make([]bool, len(view.landscape.elements), allocator)
	for element in view.element_for_name {
		if element < 0 || element >= len(seen) || seen[element] { continue }
		seen[element] = true
		append(&used, element)
	}
	view.used_elements = used[:]
	view.shadow_counts = make([]int, len(view.landscape.elements), allocator)
	for &count in view.shadow_counts { count = -1 }
	is_fence := make([]bool, len(view.element_for_name), context.temp_allocator)
	for element, i in view.element_for_name {
		is_fence[i] = element >= 0 && view.landscape.elements[element].mode == LANDSCAPE_MODE_FENCE
	}
	view.fence_links = build_fence_links(view.placements.placements[:], is_fence, allocator)
	// The rail colour is the palette entry nearest (70, 70, 70) (0x4632d6-0x4632ed,
	// read through 0x4638fa); the original then shades it by the cell's light, which
	// the engine does not do for landscape sprites either.
	rail := assets.identity_palette[palette_nearest(&assets.identity_palette, 70, 70, 70)]
	view.fence_rail_color = rl.Color{rail.r, rail.g, rail.b, 255}
	view.fence_rail_texel = -1
	prepare_world_order(&view)
	view.visible_valid = false
	// Every map row gets an offset, not only rows something starts on, so a creature
	// that walks to an empty row still has a slot.
	rows := int(view.parsed.depth)
	for draw in view.world_draws { rows = max(rows, int(draw.y) + 1) }
	view.row_offsets = make([]int, rows + 1, allocator)
	rebuild_world_row_offsets(&view)
	return view
}

// rebuild_world_row_offsets recomputes where each row starts in the sorted world order.
rebuild_world_row_offsets :: proc(view: ^Map_View) {
	rows := len(view.row_offsets) - 1
	position := 0
	for row in 0 ..< rows {
		view.row_offsets[row] = position
		for position < len(view.world_draws) && int(view.world_draws[position].y) == row { position += 1 }
	}
	if rows >= 0 { view.row_offsets[rows] = position }
}

// map_world_creature_cell is the cell a creature is sorted at in the world order.
map_world_creature_cell :: proc(view: ^Map_View, draw_index: int) -> (x, y: int, ok: bool) {
	for draw in view.world_draws {
		if draw.kind == .Creature && draw.index == draw_index { return int(draw.x), int(draw.y), true }
	}
	return 0, 0, false
}

// map_view_move_world_creature re-sorts one creature into the world order at another cell,
// after everything already standing on that cell (the order a load gives a creature).
// Called when a walker crosses into a new cell, so depth order follows him.
map_view_move_world_creature :: proc(view: ^Map_View, draw_index, cell_x, cell_y: int) -> bool {
	if !map_view_move_world_creature_deferred(view, draw_index, cell_x, cell_y) { return false }
	finish_world_creature_moves(view)
	return true
}

// finish_world_creature_moves marks the visible set stale once after a step's
// deferred moves (many economy walkers and animals can cross cells in one
// step); the moves keep the row offsets right themselves.
finish_world_creature_moves :: proc(view: ^Map_View) {
	view.visible_valid = false
}

// map_view_move_world_creature_deferred is map_view_move_world_creature without
// rebuilding the row offsets; finish_world_creature_moves must follow.
map_view_move_world_creature_deferred :: proc(view: ^Map_View, draw_index, cell_x, cell_y: int, from_x := -1, from_y := -1) -> bool {
	if cell_x < 0 || cell_y < 0 || cell_y >= len(view.row_offsets) - 1 || cell_x > int(max(u16)) { return false }
	from := -1
	// With the cell it is sorted at, look only among that cell's draws (the
	// order is sorted by row, then column).
	if from_x >= 0 && from_y >= 0 {
		low, high := 0, len(view.world_draws)
		for low < high {
			mid := (low + high) / 2
			draw := view.world_draws[mid]
			if int(draw.y) < from_y || (int(draw.y) == from_y && int(draw.x) < from_x) { low = mid + 1 } else { high = mid }
		}
		for i := low; i < len(view.world_draws); i += 1 {
			draw := view.world_draws[i]
			if int(draw.y) != from_y || int(draw.x) != from_x { break }
			if draw.kind == .Creature && draw.index == draw_index { from = i; break }
		}
	}
	if from < 0 {
		for draw, i in view.world_draws {
			if draw.kind == .Creature && draw.index == draw_index { from = i; break }
		}
	}
	if from < 0 { return false }
	moved := view.world_draws[from]
	if int(moved.x) == cell_x && int(moved.y) == cell_y { return true }
	moved.x, moved.y = u16(cell_x), u16(cell_y)
	// After everything already on the new cell; the draws between the old and
	// the new place shift by one (a step to a neighbour moves it about a row).
	low, high := 0, len(view.world_draws)
	for low < high {
		mid := (low + high) / 2
		draw := view.world_draws[mid]
		if int(draw.y) < cell_y || (int(draw.y) == cell_y && int(draw.x) <= cell_x) { low = mid + 1 } else { high = mid }
	}
	draws := view.world_draws[:]
	old_row := int(view.world_draws[from].y)
	if low > from {
		target := low - 1
		copy(draws[from:target], draws[from + 1:target + 1])
		draws[target] = moved
	} else {
		copy(draws[low + 1:from + 1], draws[low:from])
		draws[low] = moved
	}
	// The rows between the old and the new start one draw earlier (moved down
	// the map) or later (moved up), so the offsets stay right without a rebuild.
	for row in old_row + 1 ..= cell_y { view.row_offsets[row] -= 1 }
	for row in cell_y + 1 ..= old_row { view.row_offsets[row] += 1 }
	return true
}

prepare_landscape_order :: proc(view: ^Map_View) {
	// Insertion sort is fast for the original already nearly depth-sorted NALL
	// records and avoids global renderer state in a sorting callback.
	for i in 1 ..< len(view.order) {
		value := view.order[i]
		j := i
		for j > 0 {
			a := view.placements.placements[view.order[j - 1]]
			b := view.placements.placements[value]
			if a.y < b.y || (a.y == b.y && a.x <= b.x) { break }
			view.order[j] = view.order[j - 1]
			j -= 1
		}
		view.order[j] = value
	}
}

// Landscape placements, scripted houses and scripted creatures share one world
// depth order. The original draws world objects back to front by cell depth, so
// a house cannot be hidden behind a tree that stands in front of it.
World_Draw_Kind :: enum u8 {
	Landscape,
	House,
	Creature,
}

World_Draw :: struct {
	kind:  World_Draw_Kind,
	index: int,
	x:     u16,
	y:     u16,
}

prepare_world_order :: proc(view: ^Map_View) {
	total := len(view.placements.placements) + len(view.mission_houses) + len(view.mission_creature_draws)
	view.world_draws = make([dynamic]World_Draw, 0, total, context.allocator)
	for placement, i in view.placements.placements {
		append(&view.world_draws, World_Draw{kind = .Landscape, index = i, x = placement.x, y = placement.y})
	}
	for house, i in view.mission_houses {
		append(&view.world_draws, World_Draw{kind = .House, index = i, x = u16(house.x), y = u16(house.y)})
	}
	for draw, i in view.mission_creature_draws {
		append(&view.world_draws, World_Draw{kind = .Creature, index = i, x = u16(draw.x), y = u16(draw.y)})
	}
	sort_world_draws(view.world_draws[:])
}

// sort_world_draws is the same depth-first comparator as the landscape order;
// records that tie keep the landscape-before-house-before-creature order they
// were appended in.
sort_world_draws :: proc(draws: []World_Draw) {
	for i in 1 ..< len(draws) {
		value := draws[i]
		j := i
		for j > 0 {
			a := draws[j - 1]
			if a.y < value.y || (a.y == value.y && a.x <= value.x) { break }
			draws[j] = draws[j - 1]
			j -= 1
		}
		draws[j] = value
	}
}

destroy_map_view :: proc(view: ^Map_View) {
	if view.has_creature_set { destroy_creature_set(&view.creature_set) }
	if view.has_remap_groups { destroy_remap_random_groups(&view.remap_groups) }
	delete(view.person_colors)
	if view.has_walks { destroy_walk_set(&view.walks) }
	if view.has_animations { destroy_animations(&view.animations) }
	delete(view.world_draws)
	delete(view.fence_links)
	delete(view.mission_creature_draws)
	if view.has_house_set { destroy_house_set(&view.house_set) }
	if view.has_mission { destroy_mission(&view.mission) }
	delete(view.mission_houses)
	delete(view.house_signs)
	delete(view.house_banners)
	destroy_house_art(view)
	for &entry in view.textures {
		// Packed entries share a page texture, which is unloaded once with the page.
		if !entry.packed { unload_texture(&entry.texture) }
	}
	delete(view.textures)
	map_sprite_pages_destroy(view)
	destroy_creature_sprites(&view.creature_sprites)
	delete(view.texture_index)
	for &atlas in view.atlases {
		unload_texture(&atlas.texture)
		delete(atlas.pixels)
	}
	delete(view.atlases)
	unload_texture(&view.terrain_page)
	destroy_terrain_transition_lookup(&view.transition_lookup)
	delete(view.shadow_available)
	delete(view.order)
	delete(view.pattern_indices)
	destroy_landscape(&view.placements)
	destroy_landscape_set(&view.landscape)
	destroy_terrain(&view.terrain)
	delete(view.heights)
	delete(view.lights)
	delete(view.patterns_a)
	delete(view.patterns_b)
	destroy_map(&view.parsed)
	view^ = Map_View{}
}

Mission_House_Draw :: struct {
	element: int,
	x, y:    int,
	player:  int,
	// The house type's index in house_set, for its door.
	house:   int,
	// Combat's damage stage (combat_house_fire_stage, 0..5): stage n draws the
	// type's fire Overlay rows of flags 16 .. 16 << (n - 1).
	fire_stage: int,
	// It fell: neither drawn nor picked.
	destroyed:  bool,
	// A building site (viewer_construction.odin): drawn by its progress
	// (steps / build time) instead of whole.
	site:       bool,
	progress:   f32,
	// Whole goods held per Stock row of its type (the economy's, kept current
	// by viewer_economy_sync_stock): what its piles show.
	stock:      [MAX_HOUSE_STOCK_ROWS]int,
}

Mission_Creature_Draw :: struct {
	animation: int,
	frame:     int,
	x, y:      int,
	// Sub-cell world offset, used while a creature walks between cells. Zero means the
	// creature stands in the middle of its cell.
	offset_x:  f32,
	offset_y:  f32,
	walk_type: string,
	remap:     string,
	// A person draws with view.person_colors[colors] instead of the remap.
	colors:     int,
	has_colors: bool,
	// Overlay_Head and Overlay_Cap numbers, OVERLAY_NONE (255) for none. The cap
	// drawn is the job hat when there is one (0x41369b). Every draw sets all
	// three explicitly: the zero value would be head 0.
	head:      u8,
	cap:       u8,
	job_hat:   u8,
	// source indexes mission.creatures: unresolved placements are skipped, so the
	// draw index alone does not name the script entry.
	source:    int,
	// Inside a house (viewer_economy.odin): not drawn and not clickable.
	hidden:      bool,
	// A walker's (economy or walk order) world position before the latest
	// simulation step; the live frame draws him between it and his position
	// (creature_draw_position).
	prev_x, prev_y: f32,
	interpolate:    bool,
}

// Move_Waypoint is one corner of a routed walk order: a cell and its world point.
Move_Waypoint :: struct {
	x, y:           f32,
	cell_x, cell_y: int,
}

// Mission_Move is one creature's walk order (Viewer.moves). A settler's order follows a
// path over the economy's walk grid (waypoints: his start, then every cell of the path),
// so he walks round houses, water and landscape objects; a creature with no walk grid
// (an animal, a map without an economy) walks a straight line from its start to the
// target. It keeps the stand animation so the creature returns to it on arrival.
Mission_Move :: struct {
	active:          bool,
	draw_index:      int,
	from_x, from_y:  f32,
	to_x, to_y:      f32,
	elapsed:         f32,
	duration:        f32,
	speed:           f32,
	walk_animation:   int,
	walk_bob_offset:  int,
	walk_frames:      int,
	stand_animation:  int,
	stand_frame:      int,
	to_cell_x:        int,
	to_cell_y:        int,
	// The cell the walk starts from and the cell the walker is sorted at in the world
	// order right now.
	from_cell_x:      int,
	from_cell_y:      int,
	world_cell_x:     int,
	world_cell_y:     int,
	ticks:            int,
	arrived:          bool,
	// The latest simulation step moved him, so his draw interpolates
	// (Mission_Creature_Draw.prev_x/interpolate, set by viewer_sim_step); clear
	// after a new order or a load, so a jump is not drawn as a walk.
	interpolate:      bool,
	// The routed walk (empty for a straight one): owned by the move, freed by
	// mission_move_destroy. to_x/to_y and to_cell are its last waypoint.
	waypoints:        [dynamic]Move_Waypoint,
	// The waypoint he walks from now, for the walk direction and the re-route.
	segment:          int,
	// The walk grid the route was found on (the economy's), borrowed; nil for a
	// straight walk. Moves are cleared with the economy on a map change.
	grid:             ^Walk_Grid,
	// The cell the order named; a blocked one is reached beside it (to_cell).
	target_cell_x:    int,
	target_cell_y:    int,
}

// mission_move_destroy frees a move's route.
mission_move_destroy :: proc(move: ^Mission_Move) {
	delete(move.waypoints)
	move.waypoints = nil
}

// mission_move_segment is the waypoint he walks from and how far along the segment
// to the next one he is (0..1); for a straight walk, segment 0 and the whole fraction.
mission_move_segment :: proc(move: ^Mission_Move) -> (segment: int, along: f32) {
	fraction: f32 = 1
	if move.duration > 0 { fraction = clamp(move.elapsed / move.duration, 0, 1) }
	if len(move.waypoints) < 2 { return 0, fraction }
	distance := fraction * move.duration * move.speed
	last := len(move.waypoints) - 2
	for i in 0 ..= last {
		a, b := move.waypoints[i], move.waypoints[i + 1]
		length := math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y))
		if distance <= length || i == last {
			if length <= 0 { return i, 1 }
			return i, clamp(distance / length, 0, 1)
		}
		distance -= length
	}
	return last, 1
}

// mission_move_route_length is the routed walk's length in world pixels.
mission_move_route_length :: proc(waypoints: []Move_Waypoint) -> f32 {
	total: f32 = 0
	for i in 1 ..< len(waypoints) {
		a, b := waypoints[i - 1], waypoints[i]
		total += math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y))
	}
	return total
}

// mission_move_cell is the cell nearest the walker's progress, interpolated in cell space
// (row, and column in half-cell steps, which runs straight across the odd-row shift), so
// it starts on the from cell and ends on the target without reading terrain height.
mission_move_cell :: proc(move: ^Mission_Move) -> (x, y: int) {
	if len(move.waypoints) >= 2 {
		// A routed walk: the nearer end of the segment he is on.
		segment, along := mission_move_segment(move)
		point := move.waypoints[along >= 0.5 ? segment + 1 : segment]
		return point.cell_x, point.cell_y
	}
	fraction: f32 = 1
	if move.duration > 0 { fraction = clamp(move.elapsed / move.duration, 0, 1) }
	from_u := f32(map_cell_half_steps(move.from_cell_x, move.from_cell_y))
	to_u := f32(map_cell_half_steps(move.to_cell_x, move.to_cell_y))
	y = int(math.round(f32(move.from_cell_y) + f32(move.to_cell_y - move.from_cell_y) * fraction))
	u := from_u + (to_u - from_u) * fraction
	x = max(int(math.round((u - f32((y % 2 + 2) % 2)) / 2)), 0)
	return
}

// creature_world_position resolves a draw to world space, including a walk offset.
creature_world_position :: proc(view: ^Map_View, draw: Mission_Creature_Draw) -> (x, y: f32) {
	cell := map_cell_world(view, draw.x, draw.y)
	return f32(cell.x) + draw.offset_x, f32(cell.y) + draw.offset_y
}

// creature_draw_position is where a creature is drawn this frame: the interpolated
// walker position for the walker, the simulation position for everyone else.
creature_draw_position :: proc(view: ^Map_View, index: int) -> (x, y: f32) {
	draw := view.mission_creature_draws[index]
	x, y = creature_world_position(view, draw)
	// An economy walker (viewer_economy.odin) and a walk order (viewer_sim_step)
	// are drawn between their last two steps.
	if draw.interpolate {
		x = sim_lerp(draw.prev_x, x, view.walker_alpha)
		y = sim_lerp(draw.prev_y, y, view.walker_alpha)
	}
	return
}

// mission_move_position is the straight-line position at the move's current progress.
mission_move_position :: proc(move: ^Mission_Move) -> (x, y: f32) {
	if move.duration <= 0 { return move.to_x, move.to_y }
	if len(move.waypoints) >= 2 {
		segment, along := mission_move_segment(move)
		a, b := move.waypoints[segment], move.waypoints[segment + 1]
		return a.x + (b.x - a.x) * along, a.y + (b.y - a.y) * along
	}
	fraction := clamp(move.elapsed / move.duration, 0, 1)
	return move.from_x + (move.to_x - move.from_x) * fraction, move.from_y + (move.to_y - move.from_y) * fraction
}

// mission_move_ticks converts a distance and speed into animation ticks, so a deterministic
// run can report arrival in the same unit the walk animation uses.
mission_move_ticks :: proc(distance, speed: f32) -> int {
	if speed <= 0 { return 0 }
	return int(math.ceil(distance / speed / f32(ANIMATION_FRAME_SECONDS)))
}

// A mission script sits beside its map: data_m/c1_01.map -> data_m/c1_01_a.cif.
mission_path_for_map :: proc(path: string) -> (string, bool) {
	if !extension_is(path, ".map") || len(path) <= 4 { return "", false }
	return fmt.aprintf("%s_a.cif", path[:len(path) - 4]), true
}

load_map_mission :: proc(view: ^Map_View, assets: ^Render_Assets, allocator := context.allocator) {
	mission_path, path_ok := mission_path_for_map(view.path)
	if !path_ok { return }
	bytes, found := render_asset_bytes(assets, mission_path)
	if !found {
		// Tutorial missions ship beside their map without the _a suffix
		// (data_m/i_001.map -> data_m/i_001.cif).
		plain_path := fmt.aprintf("%s.cif", view.path[:len(view.path) - 4])
		bytes, found = render_asset_bytes(assets, plain_path)
		if !found { return }
		mission_path = plain_path
	}
	mission, mission_error := parse_mission(bytes, allocator)
	if mission_error != .None {
		destroy_mission(&mission)
		fmt.eprintfln("MAP: mission script %s rejected (%v)", mission_path, mission_error)
		return
	}
	view.mission = mission
	view.has_mission = true
	view.mission_creatures = len(mission.creatures)
	view.unmodelled_mission_commands = mission.unmodelled_commands
	if len(mission.houses) == 0 { return }
	houses_bytes, houses_found := render_asset_bytes(assets, MAP_HOUSES_PATH)
	if !houses_found {
		view.unresolved_houses += len(mission.houses)
		return
	}
	house_set, house_error := parse_houses(houses_bytes, allocator)
	if house_error != .None {
		destroy_house_set(&house_set)
		fmt.eprintfln("MAP: house definitions rejected (%v)", house_error)
		view.unresolved_houses += len(mission.houses)
		return
	}
	// The other tribes' variants of the Viking houses (engine design, tribe_houses.odin).
	add_tribe_house_variants(&house_set, allocator)
	view.house_set = house_set
	view.has_house_set = true
	for house in mission.houses {
		house_index, house_found := find_house(&view.house_set, house.house_type)
		if !house_found || !view.house_set.houses[house_index].has_temp_landscape {
			view.unresolved_houses += 1
			continue
		}
		element_index, element_found := find_landscape(&view.landscape, view.house_set.houses[house_index].temp_landscape)
		if !element_found {
			view.unresolved_houses += 1
			continue
		}
		append(&view.mission_houses, Mission_House_Draw{
			element = element_index,
			x = house.x,
			y = house.y,
			player = house.player,
			// A tribal building that joined its tribe's tree runs as that variant;
			// it draws the same element (tribe_houses.odin).
			house = placed_house_type(&view.house_set, house_index),
		})
	}
}

// footprint_cell is the map cell a footprint offset of a house (or any placement) at house_x,
// house_y falls on. Offsets count their odd rows half a cell right of the house's row, as the
// map's odd rows stand right of its even rows; so from an even row an offset adds straight on,
// and from an odd row its odd offset rows land one cell further right. Every tile of every house
// then sits on the one map grid, and each footprint keeps its shape on either row
// (CULTURES_HOUSE_FORMAT.md; tools/probes/placement_flags.odin checks it against the maps).
footprint_cell :: proc(house_x, house_y, offset_x, offset_y: int) -> (x, y: int) {
	return house_x + offset_x + ((house_y & 1) & (offset_y & 1)), house_y + offset_y
}

// A map cell's tile (map_ground_tile) is a regular hexagon on the ground, seen with the map's
// vertical foreshortening. Regular pointy-top hexagons of radius r tile rows r√3 wide and 1.5r
// apart, with corners r and r/2 above the centre; squeezed to rows h = MAP_HALF_HEIGHT apart and
// w = MAP_HALF_WIDTH wide, the tip is 2h/3 and the side corners h/3 above and below, at ±w/2.
// Neighbouring tiles share edges.
FOOTPRINT_HEX_TIP :: MAP_HALF_HEIGHT * 2 / 3
FOOTPRINT_HEX_SIDE :: MAP_HALF_HEIGHT / 3

HOUSE_BASE_FILL :: rl.Color{220, 60, 40, 110}
HOUSE_BASE_EDGE :: rl.Color{255, 90, 60, 230}
HOUSE_RING_FILL :: rl.Color{250, 215, 70, 80}
HOUSE_RING_EDGE :: rl.Color{255, 230, 110, 200}
HOUSE_DOOR_FILL :: rl.Color{60, 220, 100, 170}
HOUSE_DOOR_EDGE :: rl.Color{120, 255, 150, 255}

// map_ground_tile returns the screen corners of a map cell's hexagonal tile, round from the top,
// each lifted by the terrain under it (map_ground_offset). A corner is computed from its flat
// world point alone, so the tiles of neighbouring cells, whoever draws them, share it exactly.
map_ground_tile :: proc(view: ^Map_View, camera: ^Map_Camera, x, y: int) -> (centre: rl.Vector2, corners: [6]rl.Vector2) {
	project :: proc(view: ^Map_View, camera: ^Map_Camera, wx, wy: f32) -> rl.Vector2 {
		lifted := wy + map_ground_offset(view, wx, wy)
		return rl.Vector2{wx * camera.zoom + camera.x, lifted * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y}
	}
	// Corners are counted in half-cell steps across and thirds of a row down, whole numbers,
	// so the same corner reached from two cells is the same float.
	STEPS :: [6][2]int{{0, -2}, {-1, -1}, {-1, 1}, {0, 2}, {1, 1}, {1, -1}}
	half_steps := map_cell_half_steps(x, y)
	centre = project(view, camera, f32(half_steps) * MAP_HALF_WIDTH / 2, f32(3 * y) * MAP_HALF_HEIGHT / 3)
	for step, i in STEPS {
		corners[i] = project(view, camera, f32(half_steps + step[0]) * MAP_HALF_WIDTH / 2, f32(3 * y + step[1]) * MAP_HALF_HEIGHT / 3)
	}
	return
}

draw_ground_tile :: proc(view: ^Map_View, camera: ^Map_Camera, x, y: int, fill, edge: rl.Color) {
	centre, corners := map_ground_tile(view, camera, x, y)
	points: [8]rl.Vector2
	points[0] = centre
	for corner, i in corners { points[i + 1] = corner }
	points[7] = points[1]
	rl.DrawTriangleFan(&points[0], 8, fill)
	for i in 1 ..< 7 { rl.DrawLineV(points[i], points[i + 1], edge) }
}

// draw_house_ground draws every mission house's ground in the mission layer as hexagonal tiles
// of the map grid: red for the ground it covers (BaseArea), yellow for the ring it keeps clear
// (the rest of its ExtendedArea), green for its door (EntryPoint). Each tile is placed by its own
// map cell (footprint_cell) and lies on the terrain there, so all houses share one grid. A
// fallen house (destroyed in a fight or torn down) has given its ground back
// (economy_destroy_house) and shows none [O: the user saw destroyed and salvaged houses
// leave their footprint on the ground].
draw_house_ground :: proc(view: ^Map_View, camera: ^Map_Camera, view_width, view_height: int) {
	zoom := camera.zoom
	for house in view.mission_houses {
		if house.destroyed || house.element < 0 || house.element >= len(view.landscape.elements) { continue }
		anchor := map_screen_point(map_cell_world(view, house.x, house.y), camera)
		if anchor.x < -400 * zoom || anchor.x > f32(view_width) + 400 * zoom ||
		   anchor.y < -400 * zoom || anchor.y > f32(view_height) + 400 * zoom {
			continue
		}
		element := &view.landscape.elements[house.element]
		base := landscape_area(&view.landscape, element.base_area)
		extended := landscape_area(&view.landscape, element.extended_area)
		for run in extended {
			for offset_x in run.x ..< run.x + run.count {
				if area_contains(base, offset_x, run.row) { continue }
				x, y := footprint_cell(house.x, house.y, offset_x, run.row)
				draw_ground_tile(view, camera, x, y, HOUSE_RING_FILL, HOUSE_RING_EDGE)
			}
		}
		for run in base {
			for offset_x in run.x ..< run.x + run.count {
				x, y := footprint_cell(house.x, house.y, offset_x, run.row)
				draw_ground_tile(view, camera, x, y, HOUSE_BASE_FILL, HOUSE_BASE_EDGE)
			}
		}
		if view.has_house_set && house.house >= 0 && house.house < len(view.house_set.houses) {
			definition := &view.house_set.houses[house.house]
			if definition.has_entry {
				x, y := footprint_cell(house.x, house.y, definition.entry_x, definition.entry_y)
				draw_ground_tile(view, camera, x, y, HOUSE_DOOR_FILL, HOUSE_DOOR_EDGE)
			}
		}
	}
}

load_map_creatures :: proc(view: ^Map_View, assets: ^Render_Assets, allocator := context.allocator) {
	if !view.has_mission || len(view.mission.creatures) == 0 { return }
	creature_bytes, creature_found := render_asset_bytes(assets, MAP_CREATURES_PATH)
	if !creature_found { view.unresolved_creatures += len(view.mission.creatures); return }
	creature_set, creature_error := parse_creatures(creature_bytes, allocator)
	if creature_error != .None {
		destroy_creature_set(&creature_set)
		view.unresolved_creatures += len(view.mission.creatures)
		return
	}
	view.creature_set = creature_set
	view.has_creature_set = true
	if group_bytes, group_found := render_asset_bytes(assets, X_RANDOM_REMAPS_PATH); group_found {
		groups, group_error := parse_remap_random_groups(group_bytes, allocator)
		if group_error == .None {
			view.remap_groups, view.has_remap_groups = groups, true
		} else {
			destroy_remap_random_groups(&groups)
			fmt.eprintfln("PEOPLE: %s rejected (%v); people keep their job remap", X_RANDOM_REMAPS_PATH, group_error)
		}
	} else {
		fmt.eprintfln("PEOPLE: %s not found; people keep their job remap", X_RANDOM_REMAPS_PATH)
	}
	if view.person_colors == nil { view.person_colors = make([dynamic][256]Rgb, allocator) }
	view.player_colors = mission_player_colors(&view.mission)
	// Each player's tribe colours come from the script's Tribe commands. The
	// names slice tribes.cif's text, so the set lives until the people are built.
	tribe_set: Tribe_Set
	defer destroy_tribe_set(&tribe_set)
	tribe_colors: [MAX_JOB_PLAYERS]string
	if tribe_bytes, tribe_found := render_asset_bytes(assets, TRIBES_PATH); tribe_found {
		tribe_error: Definition_Error
		tribe_set, tribe_error = parse_tribes(tribe_bytes)
		if tribe_error == .None {
			// The draws below and the job session read the swapped jobs.
			mission_apply_tribe_jobs(&view.mission, &tribe_set)
			tribe_colors = mission_tribe_colors(&view.mission, &tribe_set)
			view.player_overlay_ranges, view.player_has_tribe = mission_overlay_ranges(&view.mission, &tribe_set)
		} else {
			fmt.eprintfln("PEOPLE: %s rejected (%v); people keep their base colours", TRIBES_PATH, tribe_error)
		}
	}
	animation_bytes, animation_found := render_asset_bytes(assets, MAP_ANIMATIONS_PATH)
	if !animation_found { view.unresolved_creatures += len(view.mission.creatures); return }
	animations, animation_error := parse_animations(animation_bytes, allocator)
	if animation_error != .None {
		destroy_animations(&animations)
		view.unresolved_creatures += len(view.mission.creatures)
		return
	}
	view.animations = animations
	view.has_animations = true
	walk_bytes, walk_found := render_asset_bytes(assets, MAP_WALK_DATA_PATH)
	if !walk_found { view.unresolved_creatures += len(view.mission.creatures); return }
	walks, walk_error := parse_walk_data(walk_bytes, allocator)
	if walk_error != .None {
		destroy_walk_set(&walks)
		view.unresolved_creatures += len(view.mission.creatures)
		return
	}
	view.walks = walks
	view.has_walks = true
	// Absent art is rare and always a data gap worth naming, so it is reported on stderr
	// rather than silently dropped.
	view.report_absent_art = true
	for creature, source in view.mission.creatures {
		type_index, type_ok := mission_creature_type_index(&view.creature_set, creature.creature_type)
		creature_type: ^Creature_Type
		if type_ok { creature_type, type_ok = find_creature_type(&view.creature_set, type_index) }
		if !type_ok || !creature_type.has_walk_type { view.unresolved_creatures += 1; continue }
		animation_index, animation_ok := creature_stand_animation(&view.animations, &view.walks, creature_type.walk_type)
		if !animation_ok { view.unresolved_creatures += 1; continue }
		// A declared animation whose frames lie outside its library means this installation
		// does not ship that creature's art. Records start at the library's first bob
		// (Base_Charakter_2_packed: 2800), so the Indianer variants' frame 7144 is record 4344.
		// Such a creature is unsupported, named on stderr, and left out instead of being added
		// as a draw that can never resolve.
		if !creature_animation_frames_available(view, assets, animation_index) ||
		   !creature_walk_animations_available(view, assets, creature_type.walk_type) {
			view.unsupported_creatures += 1
			fmt.eprintfln(
				"UNSUPPORTED CREATURE type=%s animation=%s: frames beyond the installed library",
				creature_type.name, view.animations.animations[animation_index].name,
			)
			continue
		}
		animation := &view.animations.animations[animation_index]
		draw := Mission_Creature_Draw{
			animation = animation_index,
			frame = animation.bob_offset + animation.bobs[0],
			x = creature.x,
			y = creature.y,
			walk_type = creature_type.walk_type,
			remap = creature_type.remap_name,
			source = source,
			head = OVERLAY_NONE,
			cap = OVERLAY_NONE,
			job_hat = OVERLAY_NONE,
		}
		if creature_type.master_type & MASTER_TYPE_HUMAN != 0 {
			// Head and cap are rolled once, at creation (0x411727), from a stream apart
			// from the colour draws.
			ranges := map_player_overlay_ranges(view, creature.player)
			overlay_rng := person_rng_seed(person_overlays_seed(source))
			draw.head, draw.cap = roll_person_overlays(creature_type.master_type, ranges, &overlay_rng)
			if PLACED_PEOPLE_WEAR_JOB_HAT {
				draw.job_hat = job_hat_overlay(creature_type.master_type, creature_type.master_job, ranges)
			}
		}
		if creature_type.master_type & MASTER_TYPE_HUMAN != 0 && view.has_remap_groups {
			tribe := creature.player >= 0 && creature.player < MAX_JOB_PLAYERS ? tribe_colors[creature.player] : ""
			colors: [256]Rgb
			colour := player_colour(view.player_colors, creature.player)
			error := build_person_colors(&colors, &assets.remaps, &view.creature_set, &view.remap_groups, creature_type.master_type, colour, tribe, person_colors_seed(source), factions = true)
			switch error {
			case .None, .Missing_Remap16:
				// Rows naming an absent Remap16 keep their earlier colours.
				if error == .Missing_Remap16 { view.unresolved_person_rows += 1 }
				append(&view.person_colors, colors)
				draw.colors, draw.has_colors = len(view.person_colors) - 1, true
			case .No_Base_Type, .No_Base_Table, .No_Player_Group, .No_Tribe_Group:
				fmt.eprintfln("PEOPLE: no colour table for %s player=%d tribe=%q (%v)", creature_type.name, creature.player, tribe, error)
			}
		}
		append(&view.mission_creature_draws, draw)
	}
}

// map_player_overlay_ranges is a player's tribe OverlayRange table, or nil for a
// player without a tribe (players 6 and up, the neutral owner, or no tribes.cif).
map_player_overlay_ranges :: proc(view: ^Map_View, player: int) -> ^[OVERLAY_CATEGORIES]Overlay_Range {
	if player < 0 || player >= MAX_JOB_PLAYERS || !view.player_has_tribe[player] { return nil }
	return &view.player_overlay_ranges[player]
}

// map_cell_world mirrors landscape_position for a single cell coordinate, so
// mission placements and landscape placements share one projection.
// map_find_animation_library wraps the shared lookup with a negative cache: the
// search walks every archive entry when a library is absent, which used to happen
// once per drawn creature.
map_find_animation_library :: proc(view: ^Map_View, assets: ^Render_Assets, reference: string) -> (int, bool, Graphics_Error) {
	for named, i in assets.animation_libraries {
		if animation_library_name_equal(named.name, reference) { return i, true, .None }
	}
	for missing in view.missing_libraries {
		if animation_library_name_equal(missing, reference) { return 0, false, .None }
	}
	for entry in assets.visuals.entries {
		if !extension_is(entry.name, ".bmd") || !animation_library_name_equal(entry.name, reference) { continue }
		bytes := assets.visuals.data[int(entry.offset):int(entry.offset) + int(entry.size)]
		// The extracted copy is used when it exists; otherwise the library is decoded
		// once and written into the installation's cache directory for later runs.
		if cached, ok := cache_read_library(assets.cache_root, entry.name, bytes); ok {
			append(&assets.animation_libraries, Named_Bmd{name = entry.name, library = cached})
			return len(assets.animation_libraries) - 1, true, .None
		}
		library, decode_error := parse_bmd(bytes)
		if decode_error != .None { return 0, false, decode_error }
		_ = cache_write_library(assets.cache_root, entry.name, bytes, &library)
		append(&assets.animation_libraries, Named_Bmd{name = entry.name, library = library})
		return len(assets.animation_libraries) - 1, true, .None
	}
	append(&view.missing_libraries, strings.clone(reference))
	return 0, false, .None
}

map_cell_world :: proc(view: ^Map_View, x, y: int) -> Terrain_Point {
	columns := int(view.parsed.width) / 2
	vertex := (y / 2) * columns + x / 2
	height := 0
	if vertex >= 0 && vertex < len(view.heights) { height = int(view.heights[vertex]) }
	return Terrain_Point{
		x = map_cell_half_steps(x, y) * (TERRAIN_HALF_WIDTH / 2),
		y = y * TERRAIN_HALF_HEIGHT + terrain_elevation_offset(height),
	}
}

// map_cell_half_steps is a placement cell's column in half-cell steps (TERRAIN_HALF_WIDTH / 2).
// Placement cells subdivide the terrain triangle lattice twice: even rows hold the terrain
// vertices and the midpoints between them, odd rows the midpoints of the slanted edges, half a
// cell right. Every installed map's per-cell ground flags agree only with this grid
// (tools/probes/placement_flags.odin, CULTURES_HOUSE_FORMAT.md).
map_cell_half_steps :: proc(x, y: int) -> int {
	return 2 * x + (y % 2 + 2) % 2
}

// map_ground_offset is the terrain's elevation offset under a flat world point, interpolated
// over the terrain triangle that holds it, so shapes laid on the ground follow its surface the
// way the terrain mesh does and neighbouring shapes meet wherever they share a point.
map_ground_offset :: proc(view: ^Map_View, wx, wy: f32) -> f32 {
	columns := int(view.parsed.width) / 2
	if columns <= 0 || len(view.heights) < columns { return 0 }
	rows := len(view.heights) / columns
	// In units of one terrain half-width across and one terrain row down, vertex (c, r) sits at
	// (2c + r%2, r): along the strip between rows r0 and r0 + 1 the vertices alternate rows, one
	// every unit, and each three in a row make a triangle.
	u := wx / MAP_HALF_WIDTH
	v := wy / (2 * MAP_HALF_HEIGHT)
	r0 := int(math.floor(v))
	k0 := int(math.floor(u))
	s := u - f32(k0)
	t := v - f32(r0)
	Strip_Vertex :: struct { u, v, offset: f32 }
	vertex :: proc(view: ^Map_View, columns, rows, r0, k: int) -> Strip_Vertex {
		r := r0 + ((k - r0) % 2 + 2) % 2
		c := (k - (r % 2 + 2) % 2) / 2
		height := 0
		cr, cc := clamp(r, 0, rows - 1), clamp(c, 0, columns - 1)
		height = int(view.heights[cr * columns + cc])
		return Strip_Vertex{f32(k), f32(r), f32(terrain_elevation_offset(height))}
	}
	a, b, c: Strip_Vertex
	if ((k0 - r0) % 2 + 2) % 2 == 0 {
		// k0 on the upper row, k0 + 1 on the lower: the diagonal runs down to the right.
		if t < s {
			a, b, c = vertex(view, columns, rows, r0, k0), vertex(view, columns, rows, r0, k0 + 1), vertex(view, columns, rows, r0, k0 + 2)
		} else {
			a, b, c = vertex(view, columns, rows, r0, k0 - 1), vertex(view, columns, rows, r0, k0), vertex(view, columns, rows, r0, k0 + 1)
		}
	} else {
		// k0 on the lower row, k0 + 1 on the upper: the diagonal runs up to the right.
		if t < 1 - s {
			a, b, c = vertex(view, columns, rows, r0, k0 - 1), vertex(view, columns, rows, r0, k0), vertex(view, columns, rows, r0, k0 + 1)
		} else {
			a, b, c = vertex(view, columns, rows, r0, k0), vertex(view, columns, rows, r0, k0 + 1), vertex(view, columns, rows, r0, k0 + 2)
		}
	}
	denominator := (b.v - c.v) * (a.u - c.u) + (c.u - b.u) * (a.v - c.v)
	if denominator == 0 { return a.offset }
	wa := ((b.v - c.v) * (u - c.u) + (c.u - b.u) * (v - c.v)) / denominator
	wb := ((c.v - a.v) * (u - c.u) + (a.u - c.u) * (v - c.v)) / denominator
	return wa * a.offset + wb * b.offset + (1 - wa - wb) * c.offset
}

map_atlas_exists :: proc(view: ^Map_View, set_id: int) -> bool {
	for atlas in view.atlases {
		if atlas.set_id == set_id { return true }
	}
	return false
}

map_atlas :: proc(view: ^Map_View, assets: ^Render_Assets, set_id: int) -> (int, bool) {
	for atlas, i in view.atlases {
		if atlas.set_id == set_id { return i, atlas.texture.id != 0 }
	}
	atlas := Map_Atlas{set_id = set_id, page_x = -1, page_y = -1}
	if pixels, width, height, ok := map_atlas_pixels(assets, set_id); ok {
		atlas.texture = upload_rgba(width, height, pixels)
		atlas.width, atlas.height = int(atlas.texture.width), int(atlas.texture.height)
		// The texels wait for build_terrain_page; an atlas loaded after the page is
		// drawn from its own texture and needs no copy.
		if view.terrain_page.id == 0 && atlas.texture.id != 0 { atlas.pixels = pixels } else { delete(pixels) }
	}
	append(&view.atlases, atlas)
	return len(view.atlases) - 1, atlas.texture.id != 0
}

// map_atlas_pixels decodes the atlas text_<set>.pcx into RGBA texels. Terrain and
// transition atlases both reserve palette index zero for their transparent
// magenta-like margin; authored triangles never sample it as art.
map_atlas_pixels :: proc(assets: ^Render_Assets, set_id: int) -> (pixels: []rl.Color, width, height: int, ok: bool) {
	bytes, found := render_asset_bytes(assets, fmt.tprintf("data_v/ve_graphics/textures1/free/text_%03d.pcx", set_id))
	if !found { return }
	image, error := parse_pcx(bytes, context.temp_allocator)
	if error != .None { return }
	defer destroy_pcx(&image, context.temp_allocator)
	if image.width <= 0 || image.height <= 0 || len(image.pixels) != image.width * image.height { return }
	pixels = make([]rl.Color, image.width * image.height)
	for index, i in image.pixels { pixels[i] = pcx_color(&image, index, true) }
	return pixels, image.width, image.height, true
}

// terrain_page_layout shelf-packs atlases of the given sizes, in order, into a square page
// of side page_size, each framed by `gutter` texels. slots[i] is where atlas i's own
// texels start, {-1, -1} when it is empty or does not fit; all_fit reports that every
// non-empty atlas found a place.
terrain_page_layout :: proc(sizes: [][2]int, page_size, gutter: int, allocator := context.allocator) -> (slots: [][2]int, all_fit: bool) {
	slots = make([][2]int, len(sizes), allocator)
	all_fit = true
	x, y, shelf := 0, 0, 0
	for size, i in sizes {
		slots[i] = {-1, -1}
		if size.x <= 0 || size.y <= 0 { continue }
		slot_width, slot_height := size.x + 2 * gutter, size.y + 2 * gutter
		if x + slot_width > page_size { x = 0; y += shelf; shelf = 0 }
		if slot_width > page_size || y + slot_height > page_size { all_fit = false; continue }
		slots[i] = {x + gutter, y + gutter}
		x += slot_width
		shelf = max(shelf, slot_height)
	}
	return
}

// build_terrain_page copies the loaded atlases' texels into view.terrain_page, with a
// TERRAIN_PAGE_GUTTER frame of clamped edge texels round each, then frees the texels.
// An atlas that does not fit keeps page_x = -1 and is drawn from its own texture.
build_terrain_page :: proc(view: ^Map_View) {
	defer for &atlas in view.atlases {
		delete(atlas.pixels)
		atlas.pixels = nil
	}
	if view.terrain_page.id != 0 { return }
	sizes := make([][2]int, len(view.atlases), context.temp_allocator)
	for atlas, i in view.atlases {
		if len(atlas.pixels) == atlas.width * atlas.height { sizes[i] = {atlas.width, atlas.height} }
	}
	page_size := 0
	slots: [][2]int
	for size in TERRAIN_PAGE_SIZES {
		all_fit: bool
		slots, all_fit = terrain_page_layout(sizes, size, TERRAIN_PAGE_GUTTER, context.temp_allocator)
		page_size = size
		if all_fit { break }
	}
	placed := 0
	for slot in slots { if slot.x >= 0 { placed += 1 } }
	if placed == 0 { return }
	page := make([]rl.Color, page_size * page_size)
	defer delete(page)
	g := TERRAIN_PAGE_GUTTER
	for &atlas, i in view.atlases {
		slot := slots[i]
		if slot.x < 0 { continue }
		width, height := atlas.width, atlas.height
		for row in -g ..< height + g {
			source_row := clamp(row, 0, height - 1) * width
			target_row := (slot.y + row) * page_size + slot.x
			for column in -g ..< width + g {
				page[target_row + column] = atlas.pixels[source_row + clamp(column, 0, width - 1)]
			}
		}
	}
	view.terrain_page = upload_rgba(page_size, page_size, page)
	if view.terrain_page.id == 0 { return }
	rl.SetTextureFilter(view.terrain_page, .POINT)
	for &atlas, i in view.atlases {
		if slots[i].x >= 0 { atlas.page_x, atlas.page_y = slots[i].x, slots[i].y }
	}
}

// Terrain_Binding is the texture a terrain triangle samples and where its atlas sits in it.
Terrain_Binding :: struct {
	texture: u32,
	width, height: f32,
	offset_x, offset_y: int,
}

terrain_binding :: proc(view: ^Map_View, atlas: ^Map_Atlas) -> Terrain_Binding {
	if view.terrain_page.id != 0 && atlas.page_x >= 0 {
		return Terrain_Binding{view.terrain_page.id, f32(view.terrain_page.width), f32(view.terrain_page.height), atlas.page_x, atlas.page_y}
	}
	return Terrain_Binding{atlas.texture.id, f32(atlas.texture.width), f32(atlas.texture.height), 0, 0}
}

Map_Camera :: struct {
	x, y: f32,
	zoom: f32,
}

// Map_Focus asks the viewer to frame one world point; used by --map-center and
// --map-zoom so parity captures can target a mission's base instead of the
// whole-map default view.
Map_Focus :: struct {
	has: bool,
	world: Terrain_Point,
	zoom: f32,
}

map_vertex_world :: proc(view: ^Map_View, vertex: int, x, y: int) -> Terrain_Point {
	height := 0
	if vertex >= 0 && vertex < len(view.heights) { height = int(view.heights[vertex]) }
	return terrain_vertex_position(x, y, height)
}

map_screen_point :: proc(point: Terrain_Point, camera: ^Map_Camera) -> rl.Vector2 {
	return rl.Vector2{f32(point.x) * camera.zoom + camera.x, f32(point.y) * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y}
}

// mission_layer_to_world inverts map_screen_point: it turns a point in the mission layer
// back into world space so picking can name a cell or a creature.
mission_layer_to_world :: proc(layer: rl.Vector2, camera: ^Map_Camera) -> rl.Vector2 {
	if camera.zoom <= 0 { return layer }
	return rl.Vector2{
		(layer.x - camera.x) / camera.zoom,
		(layer.y - f32(MAP_VIEW_OFFSET_Y) - camera.y) / camera.zoom,
	}
}

// map_cell_at_layer names the map cell under a layer point. Cell rows are half the terrain
// vertex height and every second row stands half a cell right, so the row decides the
// horizontal phase (the inverse of map_cell_half_steps).
map_cell_at_layer :: proc(layer: rl.Vector2, camera: ^Map_Camera) -> (x, y: int) {
	world := mission_layer_to_world(layer, camera)
	y = int(math.round(world.y / MAP_HALF_HEIGHT))
	x = int(math.round((world.x / (MAP_HALF_WIDTH / 2) - f32((y % 2 + 2) % 2)) / 2))
	return
}

// Terrain height lifts a cell by up to 306 world px (terrain_elevation_offset of 255),
// about 22 rows, so the cell under a point may be that far below the flat guess.
MAP_PICK_LIFT_ROWS :: (255 * TERRAIN_ELEVATION_FIXED + 127) / 256 / TERRAIN_HALF_HEIGHT + 2

// map_view_cell_at_layer names the cell drawn under a layer point, terrain height
// included: cells stand lifted by their height (map_cell_world), so the flat
// inverse lands rows too far south on raised ground. Among the rows a lift can
// reach, it takes the frontmost cell whose drawn point lies within half a cell of
// the pointer, as the nearer hill hides what lies behind it; with none that
// close, the nearest drawn cell.
map_view_cell_at_layer :: proc(view: ^Map_View, layer: rl.Vector2, camera: ^Map_Camera) -> (x, y: int) {
	world := mission_layer_to_world(layer, camera)
	flat_x, flat_y := map_cell_at_layer(layer, camera)
	x, y = flat_x, flat_y
	if len(view.heights) == 0 { return }
	best_distance := max(f32)
	found_front := false
	for row in flat_y - 1 ..= flat_y + MAP_PICK_LIFT_ROWS {
		if row < 0 || row >= int(view.parsed.depth) { continue }
		column := int(math.round((world.x / (MAP_HALF_WIDTH / 2) - f32(row % 2)) / 2))
		column = clamp(column, 0, max(int(view.parsed.width) - 1, 0))
		point := map_cell_world(view, column, row)
		dx := f32(point.x) - world.x
		dy := f32(point.y) - world.y
		if abs(dx) <= MAP_HALF_WIDTH / 2 && abs(dy) <= MAP_HALF_HEIGHT / 2 {
			// Rows run front to back with y, so a later match is nearer the viewer.
			x, y, found_front = column, row, true
			continue
		}
		if found_front { continue }
		if distance := dx * dx + dy * dy; distance < best_distance {
			best_distance = distance
			x, y = column, row
		}
	}
	return
}

// mission_first_drawable_creature returns the first creature whose frame resolves to a
// texture, so deterministic runs can select something that will actually be drawn.
mission_first_drawable_creature :: proc(view: ^Map_View, assets: ^Render_Assets) -> int {
	for draw, index in view.mission_creature_draws {
		if _, ok := creature_texture(view, assets, index, draw.frame, false); ok { return index }
	}
	return -1
}

// mission_drawable_creature_in_view returns the first drawable creature whose sprite lies
// inside the mission layer, so a deterministic run can capture a selection that is actually
// on screen.
mission_drawable_creature_in_view :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, view_width, view_height: int) -> int {
	for draw, index in view.mission_creature_draws {
		if _, ok := creature_texture(view, assets, index, draw.frame, false); !ok { continue }
		world_x, world_y := creature_world_position(view, draw)
		position := rl.Vector2{world_x * camera.zoom + camera.x, world_y * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y}
		if position.x < 0 || position.x > f32(view_width) || position.y < 0 || position.y > f32(view_height) { continue }
		return index
	}
	return -1
}

// mission_creature_rect is the screen-space footprint of one creature sprite: the sprite is
// drawn from its hotspot, so the rect starts at position + hotspot and covers the sprite.
mission_creature_rect :: proc(entry: ^Map_Texture, position: rl.Vector2, zoom: f32) -> rl.Rectangle {
	origin := rl.Vector2{position.x + f32(entry.hotspot.x) * zoom, position.y + f32(entry.hotspot.y) * zoom}
	return rl.Rectangle{origin.x, origin.y, f32(entry.width) * zoom, f32(entry.height) * zoom}
}

// mission_creature_at picks the front-most creature under a layer point. Draws are ordered
// back to front, so the search runs backwards: the last creature drawn is the one on top.
mission_creature_at :: proc(view: ^Map_View, layer: rl.Vector2, camera: ^Map_Camera) -> (index: int, ok: bool) {
	index = -1
	for draw_index := len(view.mission_creature_draws) - 1; draw_index >= 0; draw_index -= 1 {
		draw := view.mission_creature_draws[draw_index]
		// Someone inside a house is not drawn and cannot be clicked.
		if draw.hidden { continue }
		world_x, world_y := creature_world_position(view, draw)
		position := rl.Vector2{
			world_x * camera.zoom + camera.x,
			world_y * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y,
		}
		// Body, then head, then cap, at the same point and bob (0x408fb7-0x408fe9).
		// Only cached frames are tested: a frame never drawn cannot be clicked.
		for layer_index in ([3]u8{MAP_LAYER_BODY, MAP_LAYER_HEAD, MAP_LAYER_CAP}) {
			entry, cached := creature_cached_layer(view, &draw, layer_index)
			if !cached || entry.width <= 0 || entry.height <= 0 { continue }
			if rl.CheckCollisionPointRec(layer, mission_creature_rect(entry, position, camera.zoom)) {
				return draw_index, true
			}
		}
	}
	return -1, false
}

// sprite_covers_layer_point reports whether a sprite drawn from its hotspot at
// `position` puts a visible pixel under a layer point: index 0 is transparent,
// and encoding three keeps its own coverage (as sprite_rgba draws them).
sprite_covers_layer_point :: proc(sprite: ^Sprite, position: rl.Vector2, zoom: f32, point: rl.Vector2) -> bool {
	if zoom <= 0 || sprite.width <= 0 || sprite.height <= 0 || len(sprite.pixels) != sprite.width * sprite.height { return false }
	x := int(math.floor((point.x - position.x) / zoom - f32(sprite.hotspot_x)))
	y := int(math.floor((point.y - position.y) / zoom - f32(sprite.hotspot_y)))
	if x < 0 || y < 0 || x >= sprite.width || y >= sprite.height { return false }
	i := y * sprite.width + x
	if sprite.encoding == 3 { return i < len(sprite.coverage) && sprite.coverage[i] != 0 }
	return sprite.pixels[i] != 0
}

// mission_house_at_layer picks the front-most house whose body sprite has a
// visible pixel under a layer point. The world order is the draw order, so the search
// runs backwards over it and a house drawn in front of another wins. Only a body
// already drawn (cached) can be clicked; its pixels come from the decoded
// library, as sealed sprite pages keep no CPU copy. The shadow and the signs do
// not take clicks.
mission_house_at_layer :: proc(view: ^Map_View, assets: ^Render_Assets, layer: rl.Vector2, camera: ^Map_Camera) -> (index: int, ok: bool) {
	for draw_index := len(view.world_draws) - 1; draw_index >= 0; draw_index -= 1 {
		draw := view.world_draws[draw_index]
		if draw.kind != .House || draw.index < 0 || draw.index >= len(view.mission_houses) { continue }
		house := view.mission_houses[draw.index]
		if house.destroyed || house.element < 0 || house.element >= len(view.landscape.elements) { continue }
		if art, has_art := house_art_entry(view, house.house); has_art {
			cell := Landscape_Placement{x = u16(house.x), y = u16(house.y)}
			position := landscape_position(view, &cell, camera)
			entry := &view.textures[art.texture]
			if camera.zoom <= 0 || !rl.CheckCollisionPointRec(layer, mission_creature_rect(entry, position, camera.zoom)) { continue }
			px := int(math.floor((layer.x - position.x) / camera.zoom)) - entry.hotspot.x
			py := int(math.floor((layer.y - position.y) / camera.zoom)) - entry.hotspot.y
			if house_art_covers(art, px, py) { return draw.index, true }
			continue
		}
		element := &view.landscape.elements[house.element]
		if !element.has_graphics { continue }
		key := Map_Texture_Key{element = house.element, frame = element.first_bob}
		texture_index, cached := view.texture_index[key]
		if !cached || texture_index < 0 || texture_index >= len(view.textures) { continue }
		entry := &view.textures[texture_index]
		if entry.width <= 0 || entry.height <= 0 { continue }
		cell := Landscape_Placement{x = u16(house.x), y = u16(house.y)}
		position := landscape_position(view, &cell, camera)
		if !rl.CheckCollisionPointRec(layer, mission_creature_rect(entry, position, camera.zoom)) { continue }
		library_index, found, decode_error := map_find_animation_library(view, assets, element.packed_library)
		if decode_error != .None || !found { return draw.index, true }
		sprites := &assets.animation_libraries[library_index].library.sprites
		if element.first_bob < 0 || element.first_bob >= len(sprites) { return draw.index, true }
		if sprite_covers_layer_point(&sprites[element.first_bob], position, camera.zoom, layer) { return draw.index, true }
	}
	return -1, false
}

// map_world_size reports the world extent the terrain grid covers, so the camera can be
// kept inside the map instead of showing empty space past its edges.
map_world_size :: proc(view: ^Map_View) -> (width, height: f32) {
	columns := f32(int(view.parsed.width) / 2)
	rows := f32(int(view.parsed.depth) / 2)
	return columns * 2 * f32(TERRAIN_HALF_WIDTH), rows * 2 * f32(TERRAIN_HALF_HEIGHT)
}

// map_clamp_camera keeps the view inside the map. Without it a pan or a zoom-out past the
// edge leaves a strip of empty background at the top (or any other side) that reads as
// missing terrain. A map smaller than the view is centred instead of jammed to one edge.
map_clamp_camera :: proc(camera: ^Map_Camera, view_width, view_height: int, map_width, map_height: f32) {
	map_clamp_camera_to(camera, rl.Rectangle{0, 0, f32(view_width), f32(view_height)}, map_width, map_height)
}

// map_clamp_camera_to keeps the map inside `visible`, the part of the view the
// player actually sees, in the same coordinates as map_screen_point. In the game
// session that is less than the whole mission layer: the layer covers the window,
// so a window wider or taller than 4:3 cuts a strip off two of its sides.
map_clamp_camera_to :: proc(camera: ^Map_Camera, visible: rl.Rectangle, map_width, map_height: f32) {
	if camera.zoom <= 0 || map_width <= 0 || map_height <= 0 || visible.width <= 0 || visible.height <= 0 { return }
	scaled_width := map_width * camera.zoom
	scaled_height := map_height * camera.zoom
	if scaled_width >= visible.width {
		camera.x = clamp(camera.x, visible.x + visible.width - scaled_width, visible.x)
	} else {
		camera.x = visible.x + (visible.width - scaled_width) * 0.5
	}
	// map_screen_point adds MAP_VIEW_OFFSET_Y after the camera transform, so world zero
	// sits at camera.y + offset and the map ends at that plus the scaled height.
	top_limit := visible.y - f32(MAP_VIEW_OFFSET_Y)
	bottom_limit := visible.y + visible.height - f32(MAP_VIEW_OFFSET_Y) - scaled_height
	if scaled_height >= visible.height {
		camera.y = clamp(camera.y, bottom_limit, top_limit)
	} else {
		camera.y = visible.y + (visible.height - scaled_height) * 0.5 - f32(MAP_VIEW_OFFSET_Y)
	}
}

// map_focus_camera centres one world point in the viewport at the given zoom.
// The vertical viewport offset belongs to map_screen_point, so it is subtracted here
// to keep the requested point exactly at the screen centre.
map_focus_camera :: proc(world: Terrain_Point, zoom: f32, screen_width, screen_height: int) -> Map_Camera {
	camera := Map_Camera{zoom = zoom}
	camera.x = f32(screen_width) / 2 - f32(world.x) * zoom
	camera.y = f32(screen_height) / 2 - f32(world.y) * zoom - MAP_VIEW_OFFSET_Y
	return camera
}

map_screen_triangle :: proc(points: [3]Terrain_Point, camera: ^Map_Camera) -> [3]rl.Vector2 {
	return [3]rl.Vector2{map_screen_point(points[0], camera), map_screen_point(points[1], camera), map_screen_point(points[2], camera)}
}

map_vertex :: proc(view: ^Map_View, vertex: int, x, y: int, camera: ^Map_Camera, screen_height := 0) -> rl.Vector2 {
	return map_screen_point(map_vertex_world(view, vertex, x, y), camera)
}

map_gouraud_light_value :: proc(value: int, enabled: bool) -> f32 {
	if !enabled { return 1 }
	brightness := (f32(value) - 127) / 256 + 1
	if brightness < 0 { return 0 }
	if brightness > 2 { return 2 }
	return brightness
}

map_gouraud_light :: proc(view: ^Map_View, vertex: int, enabled: bool) -> f32 {
	if !enabled { return 1 }
	if vertex < 0 || vertex >= len(view.lights) { return 1 }
	return map_gouraud_light_value(int(view.lights[vertex]), true)
}

map_light :: proc(view: ^Map_View, vertex: int, pattern: ^Pattern_Definition) -> f32 {
	return map_gouraud_light(view, vertex, pattern.has_gouraud && pattern.gouraud != 0)
}

emit_map_vertex :: proc(position: rl.Vector2, point: Terrain_Point, binding: Terrain_Binding, brightness: f32) {
	// rlgl turns the colour into bytes without clamping: a Gouraud light above 1
	// (lights over 127, the road patterns') wrapped round to near black. The
	// vertex colour only multiplies the texel, so it cannot brighten past 1.
	shade := clamp(brightness, 0, 1)
	rlgl.Color4f(shade, shade, shade, 1)
	rlgl.TexCoord2f(f32(binding.offset_x + point.x) / binding.width, f32(binding.offset_y + point.y) / binding.height)
	rlgl.Vertex2f(position.x, position.y)
}

map_triangle_visible :: proc(points: [3]rl.Vector2) -> bool {
	min_x, max_x := points[0].x, points[0].x
	min_y, max_y := points[0].y, points[0].y
	for i in 1 ..< 3 {
		point := points[i]
		if point.x < min_x { min_x = point.x }
		if point.x > max_x { max_x = point.x }
		if point.y < min_y { min_y = point.y }
		if point.y > max_y { max_y = point.y }
	}
	// Visibility is about the viewport, not the map's placement offset: a mission layer has
	// no HUD strip, so terrain and sprites in the top rows must still be drawn (the
	// inspector's own chrome simply covers them).
	left, top, right, bottom := map_cull_bounds()
	return max_x >= left && min_x <= right && max_y >= top && min_y <= bottom
}

// map_cull_rect is the part of the target the map is drawn into that is seen, in the
// coordinates of map_screen_point; a zero size means the window. The game session sets
// it to the visible part of its 800x600 mission layer (culling to the 1920x1080 window
// instead drew up to 5.8 times the visible area), the settler window's live view to its
// own small target. Captures of the whole layer leave it zero.
map_cull_rect: rl.Rectangle

map_cull_bounds :: proc() -> (left, top, right, bottom: f32) {
	if map_cull_rect.width > 0 && map_cull_rect.height > 0 {
		return map_cull_rect.x, map_cull_rect.y, map_cull_rect.x + map_cull_rect.width, map_cull_rect.y + map_cull_rect.height
	}
	return 0, 0, f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())
}

// terrain_batch_begin/end separate our direct rlgl geometry from raylib's own queued
// batch. Mixing both without a flush lets raylib append our vertices to a batch that is
// bound to another texture, which is what painted strips of foreign art into the world.
terrain_batch_begin :: proc(texture_id: u32) {
	rlgl.DrawRenderBatchActive()
	rlgl.Begin(rlgl.TRIANGLES)
	rlgl.SetTexture(texture_id)
}

terrain_batch_end :: proc() {
	rlgl.End()
	rlgl.DrawRenderBatchActive()
}

draw_terrain_triangle :: proc(view: ^Map_View, assets: ^Render_Assets, pattern: ^Pattern_Definition, triangle: Terrain_Triangle, positions: [3]rl.Vector2, vertices: [3]int, current_texture: ^u32, batch_open: ^bool) {
	if !map_triangle_visible(positions) { return }
	brightness: [3]f32
	for i in 0 ..< 3 { brightness[i] = map_light(view, vertices[i], pattern) }
	draw_pattern_triangle(view, assets, pattern, triangle, positions, brightness, current_texture, batch_open)
}

// draw_pattern_triangle draws one triangle of a pattern's atlas art at the
// given screen corners and brightness, inside the terrain's open batch.
draw_pattern_triangle :: proc(view: ^Map_View, assets: ^Render_Assets, pattern: ^Pattern_Definition, triangle: Terrain_Triangle, positions: [3]rl.Vector2, brightness: [3]f32, current_texture: ^u32, batch_open: ^bool) {
	if !map_triangle_visible(positions) { return }
	// Uploading an atlas texture must never happen between rlgl.Begin/End: it loses the
	// batch state, which showed up as bands of foreign art on large windows.
	if batch_open^ && !map_atlas_exists(view, pattern.set_id) {
		terrain_batch_end()
		batch_open^ = false
		current_texture^ = 0
	}
	atlas_index, ok := map_atlas(view, assets, pattern.set_id)
	if !ok { return }
	binding := terrain_binding(view, &view.atlases[atlas_index])
	if !batch_open^ || current_texture^ != binding.texture {
		if batch_open^ { terrain_batch_end() }
		terrain_batch_begin(binding.texture)
		current_texture^ = binding.texture
		batch_open^ = true
	}
	// Keep every primitive inside one batch and never let raylib flush on its own: an
	// internal flush while our manual batch is open loses the texture binding, which
	// showed up as bands of foreign atlas art on large windows.
	if view.batch_vertices + 3 > TERRAIN_BATCH_VERTICES {
		if batch_open^ { terrain_batch_end(); batch_open^ = false }
		view.batch_vertices = 0
		if !batch_open^ || current_texture^ != binding.texture {
			terrain_batch_begin(binding.texture)
			current_texture^ = binding.texture
			batch_open^ = true
		}
	}
	view.batch_vertices += 3
	for i in 0 ..< 3 { emit_map_vertex(positions[i], triangle.points[i], binding, brightness[i]) }
}

map_pattern :: proc(view: ^Map_View, layer: []u8, cell: int) -> (^Pattern_Definition, bool) {
	index := map_pattern_index(view, layer, cell)
	if index < 0 { return nil, false }
	return &view.terrain.patterns[index], true
}

// map_pattern_index is the index into view.terrain.patterns of a cell's pattern, or -1.
map_pattern_index :: proc(view: ^Map_View, layer: []u8, cell: int) -> int {
	if cell < 0 || cell * 2 + 1 >= len(layer) { return -1 }
	key := int(read_u16(layer, cell * 2))
	if key < 0 || key >= len(view.pattern_indices) { return -1 }
	return view.pattern_indices[key]
}

// map_neighbour_cell resolves a neighbour that must be physically adjacent; it
// reports false at the map border instead of wrapping to the opposite edge.
map_neighbour_cell :: proc(columns, rows, column, row: int) -> (int, bool) {
	if column < 0 || column >= columns || row < 0 || row >= rows { return -1, false }
	return row * columns + column, true
}

map_wrapped_cell :: proc(columns, rows, column, row: int) -> int {
	if columns <= 0 || rows <= 0 { return -1 }
	wrapped_column := (column % columns + columns) % columns
	wrapped_row := (row % rows + rows) % rows
	return wrapped_row * columns + wrapped_column
}

draw_terrain_transition_fan :: proc(view: ^Map_View, assets: ^Render_Assets, definition: ^Transition_Definition, side: Terrain_Triangle_Side, partition: int, outer: [3]Terrain_Point, vertices: [3]int, camera: ^Map_Camera, current_texture: ^u32, batch_open: ^bool) -> bool {
	triangle, fan, sources, ok := terrain_transition_fan(definition, side, partition, outer)
	if !ok { return false }
	positions := map_screen_triangle(fan, camera)
	if !map_triangle_visible(positions) { return false }
	if batch_open^ && !map_atlas_exists(view, definition.set_id) {
		terrain_batch_end()
		batch_open^ = false
		current_texture^ = 0
	}
	atlas_index, atlas_ok := map_atlas(view, assets, definition.set_id)
	if !atlas_ok { return false }
	binding := terrain_binding(view, &view.atlases[atlas_index])
	if !batch_open^ || current_texture^ != binding.texture {
		if batch_open^ { terrain_batch_end() }
		terrain_batch_begin(binding.texture)
		current_texture^ = binding.texture
		batch_open^ = true
	}
	center_value := 127
	if definition.gouraud != 0 {
		sum := 0
		for vertex in vertices {
			if vertex >= 0 && vertex < len(view.lights) { sum += int(view.lights[vertex]) } else { sum += 127 }
		}
		center_value = sum / 3
	}
	if view.batch_vertices + 3 > TERRAIN_BATCH_VERTICES {
		if batch_open^ { terrain_batch_end(); batch_open^ = false }
		view.batch_vertices = 0
		if !batch_open^ || current_texture^ != binding.texture {
			terrain_batch_begin(binding.texture)
			current_texture^ = binding.texture
			batch_open^ = true
		}
	}
	view.batch_vertices += 3
	for i in 0 ..< 3 {
		source := sources[i]
		brightness := map_gouraud_light_value(center_value, definition.gouraud != 0)
		if source >= 0 { brightness = map_gouraud_light(view, vertices[source], definition.gouraud != 0) }
		emit_map_vertex(positions[i], triangle.points[i], binding, brightness)
	}
	return true
}

draw_directed_terrain_transition :: proc(view: ^Map_View, assets: ^Render_Assets, source_layer: []u8, source_cell: int, destination_layer: []u8, destination_cell: int, side: Terrain_Triangle_Side, partition: int, outer: [3]Terrain_Point, vertices: [3]int, camera: ^Map_Camera, current_texture: ^u32, batch_open: ^bool) {
	source := map_pattern_index(view, source_layer, source_cell)
	destination := map_pattern_index(view, destination_layer, destination_cell)
	if source < 0 || destination < 0 {
		view.transition_unmatched += 1
		return
	}
	definition_index, status := lookup_terrain_transition(&view.terrain, &view.transition_lookup, source, destination)
	switch status {
	case .Unmatched:
		view.transition_unmatched += 1
	case .Ambiguous:
		view.transition_ambiguous += 1
	case .Unsupported:
		view.transition_unsupported += 1
	case .Matched:
		view.transition_matches += 1
		if draw_terrain_transition_fan(view, assets, &view.terrain.transition_definitions[definition_index], side, partition, outer, vertices, camera, current_texture, batch_open) {
			view.transitions_drawn += 1
		}
	}
}

draw_map_terrain :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera) {
	// Both A and B source triangles use the original winding. This is a 2D
	// surface, so neither side may be hidden by native backface culling.
	rlgl.DisableBackfaceCulling()
	// Transition atlases draw a boundary strip inside a mostly transparent
	// 48x48 cell (33-48% index-zero pixels inside the declared triangles), so
	// the raw batch needs explicit source-alpha blending; otherwise those texels
	// write opaque black wedges over the terrain.
	rlgl.EnableColorBlend()
	columns, rows := int(view.parsed.width) / 2, int(view.parsed.depth) / 2
	if columns <= 0 || rows < 2 { return }
	view.transition_matches = 0
	view.transitions_drawn = 0
	view.transition_unmatched = 0
	view.transition_ambiguous = 0
	view.transition_unsupported = 0
	current_texture: u32
	batch_open := false
	// Only the cells inside the camera view are drawn: the projection is linear in the
	// cell grid, so the visible rows and columns are a small range with a margin for
	// elevation offsets and transition strips.
	row_min, row_max, column_min, column_max := visible_cell_range(camera, columns, rows)
	// Every pattern and transition atlas was loaded (and copied into the terrain page) by
	// load_map_view, so nothing is uploaded while a batch is open.
	view.batch_vertices = 0
	for row in row_min ..< row_max {
		offset := row % 2
		for column in column_min ..< column_max {
			cell := row * columns + column
			a0 := cell
			a1 := cell + columns + offset
			a2 := a1 - 1
			b1 := cell + 1
			vertices_a := [3]int{a0, a1, a2}
			vertices_b := [3]int{a0, b1, a1}
			outer_a := [3]Terrain_Point{
				map_vertex_world(view, a0, column, row),
				map_vertex_world(view, a1, column + offset, row + 1),
				map_vertex_world(view, a2, column + offset - 1, row + 1),
			}
			outer_b := [3]Terrain_Point{
				map_vertex_world(view, a0, column, row),
				map_vertex_world(view, b1, column + 1, row),
				map_vertex_world(view, a1, column + offset, row + 1),
			}
			screen_a := map_screen_triangle(outer_a, camera)
			screen_b := map_screen_triangle(outer_b, camera)
			// Every fan lies inside its outer triangle (its interior point moves one world
			// unit at most), so a side whose outer triangle is off screen draws nothing and
			// needs none of its three transition lookups.
			visible_a := map_triangle_visible(screen_a)
			visible_b := map_triangle_visible(screen_b)
			if !visible_a && !visible_b { continue }
			pattern_a, a_ok := map_pattern(view, view.patterns_a, cell)
			pattern_b, b_ok := map_pattern(view, view.patterns_b, cell)
			if a_ok && visible_a {
				draw_terrain_triangle(view, assets, pattern_a, pattern_a.a, screen_a, vertices_a, &current_texture, &batch_open)
			}
			if b_ok && visible_b {
				draw_terrain_triangle(view, assets, pattern_b, pattern_b.b, screen_b, vertices_b, &current_texture, &batch_open)
			}
			// The executable's six directed lookups are not interchangeable:
			// A blends same-cell/below/left B; B blends above/right/same-cell A.
			// Neighbours are only taken when they are actually adjacent: wrapping a
			// lookup at the map border builds a fan between opposite edges, which was
			// drawing stretched bands of atlas art across the whole view.
			below_b, has_below := map_neighbour_cell(columns, rows, column + offset - 1, row + 1)
			left_b, has_left := map_neighbour_cell(columns, rows, column - 1, row)
			above_a, has_above := map_neighbour_cell(columns, rows, column + offset, row - 1)
			right_a, has_right := map_neighbour_cell(columns, rows, column + 1, row)
			if visible_a {
				draw_directed_terrain_transition(view, assets, view.patterns_a, cell, view.patterns_b, cell, .A, 0, outer_a, vertices_a, camera, &current_texture, &batch_open)
				if has_below { draw_directed_terrain_transition(view, assets, view.patterns_a, cell, view.patterns_b, below_b, .A, 1, outer_a, vertices_a, camera, &current_texture, &batch_open) }
				if has_left { draw_directed_terrain_transition(view, assets, view.patterns_a, cell, view.patterns_b, left_b, .A, 2, outer_a, vertices_a, camera, &current_texture, &batch_open) }
			}
			if visible_b {
				if has_above { draw_directed_terrain_transition(view, assets, view.patterns_b, cell, view.patterns_a, above_a, .B, 0, outer_b, vertices_b, camera, &current_texture, &batch_open) }
				if has_right { draw_directed_terrain_transition(view, assets, view.patterns_b, cell, view.patterns_a, right_a, .B, 1, outer_b, vertices_b, camera, &current_texture, &batch_open) }
				draw_directed_terrain_transition(view, assets, view.patterns_b, cell, view.patterns_a, cell, .B, 2, outer_b, vertices_b, camera, &current_texture, &batch_open)
			}
		}
	}
	draw_map_roads(view, assets, camera, row_min, row_max, column_min, column_max, &current_texture, &batch_open)
	if batch_open {
		terrain_batch_end()
		rlgl.SetTexture(0)
	}
}

// element_takes_palette_words reports whether the original's 16-bit drawer
// colours an element of this Mode from its remap table's palette words rather
// than the table's 8-bit remap (0x40609d: Mode 2, 29 and 90 go to 0x4060f1).
// Mode 2 is every house and its goods overlays, 29 the house signs.
element_takes_palette_words :: proc(mode: int) -> bool {
	return mode == 2 || mode == 29 || mode == 90
}

// landscape_sprite_rgba decodes one frame of an element with the colours the
// original's 16-bit draw gives it: the palette words of its RemapName for the
// modes above, otherwise the remap into the system palette.
landscape_sprite_rgba :: proc(element: ^Landscape_Element, sprite: ^Sprite, assets: ^Render_Assets, shadow: bool) -> ([]rl.Color, bool) {
	if element.remap_name != "" && element_takes_palette_words(element.mode) {
		colours, found := remap_table_rgb(&assets.remaps, element.remap_name)
		if !found { return nil, false }
		return sprite_rgba(sprite, &assets.remaps, &assets.identity_palette, "", shadow, context.temp_allocator, &colours)
	}
	return sprite_rgba(sprite, &assets.remaps, &assets.identity_palette, element.remap_name, shadow, context.temp_allocator)
}

landscape_texture :: proc(view: ^Map_View, assets: ^Render_Assets, element_index, frame: int, shadow: bool) -> (int, bool) {
	key := Map_Texture_Key{element = element_index, frame = frame, shadow = shadow}
	if cached, found := view.texture_index[key]; found {
		return cached, view.textures[cached].texture.id != 0
	}
	element := &view.landscape.elements[element_index]
	reference := element.packed_library
	if shadow { reference = element.masked_library }
	library_index, found, decode_error := map_find_animation_library(view, assets, reference)
	if decode_error != .None || !found {
		append(&view.textures, Map_Texture{element = element_index, frame = frame, shadow = shadow})
		view.texture_index[key] = len(view.textures) - 1
		view.unresolved_frames += 1
		return len(view.textures) - 1, false
	}
	if frame < 0 || frame >= len(assets.animation_libraries[library_index].library.sprites) {
		append(&view.textures, Map_Texture{element = element_index, frame = frame, shadow = shadow})
		view.texture_index[key] = len(view.textures) - 1
		view.unsupported_frames += 1
		if view.report_absent_art {
			fmt.eprintfln(
				"ABSENT ART element=%s frame=%d library=%s sprites=%d shadow=%v",
				element.name, frame, reference, len(assets.animation_libraries[library_index].library.sprites), shadow,
			)
		}
		return len(view.textures) - 1, false
	}
	sprite := &assets.animation_libraries[library_index].library.sprites[frame]
	if sprite.width <= 0 || sprite.height <= 0 {
		// The library ships an empty placeholder for this frame: the element has no sprite (or no
		// shadow) there by authoring, so it is cached as absent and drawn as nothing. Counting it
		// would label authored emptiness as a failure.
		append(&view.textures, Map_Texture{element = element_index, frame = frame, shadow = shadow})
		view.texture_index[key] = len(view.textures) - 1
		return len(view.textures) - 1, false
	}
	pixels, pixels_ok := landscape_sprite_rgba(element, sprite, assets, shadow)
	if !pixels_ok {
		if view.report_absent_art {
			fmt.eprintfln(
				"UNRESOLVED SPRITE element=%s frame=%d remap=%q shadow=%v encoding=%d",
				element.name, frame, element.remap_name, shadow, sprite.encoding,
			)
		}
		append(&view.textures, Map_Texture{element = element_index, frame = frame, shadow = shadow})
		view.texture_index[key] = len(view.textures) - 1
		view.unresolved_frames += 1
		return len(view.textures) - 1, false
	}
	defer delete(pixels, context.temp_allocator)
	// Once the load pass has sealed the pages, a sprite that was not predicted there
	// gets its own texture: extending a page would re-upload megabytes every frame.
	if view.sprite_pages_sealed {
		texture := upload_rgba(sprite.width, sprite.height, pixels)
		entry := Map_Texture{
			element = element_index, frame = frame, shadow = shadow, texture = texture,
			hotspot = Terrain_Point{int(sprite.hotspot_x), int(sprite.hotspot_y)},
			width = sprite.width, height = sprite.height,
		}
		append(&view.textures, entry)
		view.texture_index[key] = len(view.textures) - 1
		return len(view.textures) - 1, texture.id != 0
	}
	page, rect, packed := map_sprite_pack(view, sprite.width, sprite.height, pixels)
	texture := view.sprite_pages[page].texture
	entry := Map_Texture{
		element = element_index, frame = frame, shadow = shadow, texture = texture,
		hotspot = Terrain_Point{int(sprite.hotspot_x), int(sprite.hotspot_y)},
		width = sprite.width, height = sprite.height,
		packed = packed, page = page, rect = rect,
	}
	append(&view.textures, entry)
	view.texture_index[key] = len(view.textures) - 1
	return len(view.textures) - 1, texture.id != 0
}

// A shadow is drawn only when the masked library actually holds sprites. An
// empty masked library means the element has no shadow artwork, while a small
// non-empty library keeps its declared range so overflows stay diagnostic.
landscape_shadow_sprites :: proc(view: ^Map_View, assets: ^Render_Assets, element_index: int) -> int {
	if element_index < 0 || element_index >= len(view.landscape.elements) { return 0 }
	element := &view.landscape.elements[element_index]
	if element.masked_library == "" { return 0 }
	// Cache per element: a missing library would otherwise re-scan the visual archive
	// for every placement that uses the element.
	if element_index < len(view.shadow_counts) && view.shadow_counts[element_index] >= 0 {
		return view.shadow_counts[element_index]
	}
	count := 0
	library_index, found, decode_error := map_find_animation_library(view, assets, element.masked_library)
	if decode_error == .None && found && library_index >= 0 && library_index < len(assets.animation_libraries) {
		count = len(assets.animation_libraries[library_index].library.sprites)
	}
	if element_index < len(view.shadow_counts) { view.shadow_counts[element_index] = count }
	return count
}

landscape_position :: proc(view: ^Map_View, placement: ^Landscape_Placement, camera: ^Map_Camera) -> rl.Vector2 {
	columns := int(view.parsed.width) / 2
	vertex := int(placement.y / 2) * columns + int(placement.x / 2)
	height := 0
	if vertex >= 0 && vertex < len(view.heights) { height = int(view.heights[vertex]) }
	wx := f32(map_cell_half_steps(int(placement.x), int(placement.y))) * MAP_HALF_WIDTH / 2
	wy := f32(int(placement.y) * TERRAIN_HALF_HEIGHT + terrain_elevation_offset(height))
	return rl.Vector2{wx * camera.zoom + camera.x, wy * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y}
}

// landscape_animation_frame converts elapsed seconds to the landscape animation
// frame counter. Frames advance on the original 71 ms animation clock.
landscape_animation_frame :: proc(time: f64) -> int {
	if time <= 0 { return 0 }
	return int(time / ANIMATION_FRAME_SECONDS)
}

// landscape_instance_phase gives every placement its own animation phase. Driving all
// instances from the world clock alone made every copy of an element animate in lockstep,
// which no authored landscape does: each object starts at its own point in the cycle. The
// phase comes from the placement's own data, so it is stable across frames and sessions.
landscape_instance_phase :: proc(placement: ^Landscape_Placement, elements: int) -> int {
	if elements <= 1 { return 0 }
	mixed := (int(placement.x) * 73856093) ~ (int(placement.y) * 19349663) ~ (int(placement.name_id) * 83492791)
	return ((mixed % elements) + elements) % elements
}

// landscape_frame selects the sprite for one element, wrapping modulo the
// element's declared frame count. Elements without frames keep their first bob.
landscape_frame :: proc(animation_frame, first_bob, elements: int) -> int {
	if elements <= 0 { return first_bob }
	return first_bob + animation_frame % elements
}

// Slack around the visible band: sprite heights plus the elevation offset.
WORLD_BAND_MARGIN_ROWS :: 10
WORLD_BAND_MARGIN_COLUMNS :: 10

// The most a cell's elevation lifts what stands on it, in world px:
// -terrain_elevation_offset(255) is 306.
WORLD_ELEVATION_LIFT :: 310

// Slack cells around the visible grid: elevation offsets and transition strips.
TERRAIN_CELL_MARGIN :: 8

// MAP_VIEW_OFFSET_Y is the vertical offset map_screen_point adds after the camera
// transform (the original viewport leaves that strip above the terrain). Anything that
// reasons about screen positions has to account for it.
MAP_VIEW_OFFSET_Y :: 74

// (temporary probe flag removed below) = true

// Vertices per terrain batch: comfortably below raylib's internal batch size so the
// renderer never flushes while our manual batch is open.
TERRAIN_BATCH_VERTICES :: 4096

// visible_cell_range is the half-open cell range the camera can see, clipped to the
// map grid.
visible_cell_range :: proc(camera: ^Map_Camera, columns, rows: int) -> (row_min, row_max, column_min, column_max: int) {
	if camera.zoom <= 0 {
		return 0, max(0, rows - 1), 0, columns
	}
	// Terrain vertex rows advance two half-heights per row
	// (y = row * 2 * TERRAIN_HALF_HEIGHT), so the row unit is twice the placement unit.
	cull_left, cull_top, cull_right, cull_bottom := map_cull_bounds()
	row_unit := 2 * f32(TERRAIN_HALF_HEIGHT) * camera.zoom
	top := (cull_top - 260 * camera.zoom - camera.y - MAP_VIEW_OFFSET_Y) / row_unit
	bottom := (cull_bottom + 300 * camera.zoom - camera.y - MAP_VIEW_OFFSET_Y) / row_unit
	// Terrain vertex columns advance two half-widths per column (x = (2*column + row%2)
	// * TERRAIN_HALF_WIDTH), so the column unit is twice the placement unit.
	column_unit := 2 * f32(TERRAIN_HALF_WIDTH) * camera.zoom
	left := (cull_left - 260 * camera.zoom - camera.x) / column_unit
	right := (cull_right + 300 * camera.zoom - camera.x) / column_unit
	row_min = max(0, int(top) - TERRAIN_CELL_MARGIN)
	row_max = min(max(0, rows - 1), int(bottom) + TERRAIN_CELL_MARGIN)
	column_min = max(0, int(left) - TERRAIN_CELL_MARGIN)
	column_max = min(columns, int(right) + TERRAIN_CELL_MARGIN)
	return
}

// visible_row_band converts the camera view into a conservative map-row range. The
// margin covers sprite heights and the elevation offset.
visible_row_band :: proc(camera: ^Map_Camera) -> (row_min, row_max: int) {
	if camera.zoom <= 0 { return -1 << 30, 1 << 30 }
	_, cull_top, _, cull_bottom := map_cull_bounds()
	top := (cull_top - 420 * camera.zoom - camera.y - MAP_VIEW_OFFSET_Y) / (f32(TERRAIN_HALF_HEIGHT) * camera.zoom)
	bottom := (cull_bottom + 520 * camera.zoom - camera.y - MAP_VIEW_OFFSET_Y) / (f32(TERRAIN_HALF_HEIGHT) * camera.zoom)
	row_min = int(top) - WORLD_BAND_MARGIN_ROWS
	row_max = int(bottom) + WORLD_BAND_MARGIN_ROWS
	return
}

// world_draw_lower_row is the first index whose row is not below `row`.
world_draw_lower_row :: proc(draws: []World_Draw, row: int) -> int {
	low, high := 0, len(draws)
	for low < high {
		mid := (low + high) / 2
		if int(draws[mid].y) < row { low = mid + 1 } else { high = mid }
	}
	return low
}

draw_map_world :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, time: f64) {
	view.unresolved_names = 0
	view.unresolved_frames = 0
	frame_clock := landscape_animation_frame(time)
	view.sprite_draws = 0
	view.sprite_texture_switches = 0
	view.last_sprite_texture = 0
	map_sprite_pages_flush(view)
	// Only the rows and columns inside the camera view are walked; the sorted world
	// order and its row offsets make both bands a binary search.
	rebuild_count := 0
	if !view.visible_valid || view.visible_camera != camera^ || view.visible_cull != map_cull_rect {
		clear(&view.visible_draws)
		cull_left, cull_top, cull_right, cull_bottom := map_cull_bounds()
		row_min, row_max := visible_row_band(camera)
		column_min, column_max := visible_column_band(camera)
		for row in max(row_min, 0) ..< min(row_max + 1, len(view.row_offsets) - 1) {
			start := view.row_offsets[row]
			end := view.row_offsets[row + 1]
			first := world_draw_lower_column(view.world_draws[:], start, end, column_min)
			for index in first ..< end {
				draw := view.world_draws[index]
				rebuild_count += 1
				if int(draw.x) > column_max { break }
				cell_x := f32(map_cell_half_steps(int(draw.x), int(draw.y))) * MAP_HALF_WIDTH / 2 * camera.zoom + camera.x
				cell_y := f32(int(draw.y) * TERRAIN_HALF_HEIGHT) * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y
				// cell_y is the cell before elevation, and full height (255) draws a sprite
				// 306 world px higher: the tallest sprite reaches 239 above its anchor (signs
				// 120, a creature 104, the heart 54), so a cell up to 545 below the view can
				// still show its top. The other sides have no elevation to allow for.
				if cell_x < cull_left - 360 * camera.zoom || cell_x > cull_right + 360 * camera.zoom ||
				   cell_y < cull_top - 420 * camera.zoom || cell_y > cull_bottom + (420 + WORLD_ELEVATION_LIFT) * camera.zoom {
					continue
				}
				append(&view.visible_draws, index)
			}
		}
		view.visible_camera = camera^
		view.visible_cull = map_cull_rect
		view.visible_valid = true
		rebuild_iterations = rebuild_count
		profile_visible = len(view.visible_draws)
	}
	for index in view.visible_draws {
		draw := view.world_draws[index]
		switch draw.kind {
		case .Landscape:
			draw_map_landscape_item(view, assets, camera, draw.index, frame_clock)
		case .House:
			draw_map_house_item(view, assets, camera, draw.index, frame_clock)
		case .Creature:
			if !view.mission_creature_draws[draw.index].hidden { draw_map_creature_item(view, assets, camera, draw.index) }
		}
	}
	// Outside the game layer's filter shader, creatures begin the palette shader;
	// whatever is drawn after the world goes back to raylib's.
	indexed_sprites_end()
}

// visible_column_band converts the camera view into a map-column range.
visible_column_band :: proc(camera: ^Map_Camera) -> (column_min, column_max: int) {
	if camera.zoom <= 0 { return -1 << 30, 1 << 30 }
	cull_left, _, cull_right, _ := map_cull_bounds()
	unit := f32(TERRAIN_HALF_WIDTH) * camera.zoom
	left := (cull_left - 420 * camera.zoom - camera.x) / unit
	right := (cull_right + 520 * camera.zoom - camera.x) / unit
	return int(left) - WORLD_BAND_MARGIN_COLUMNS, int(right) + WORLD_BAND_MARGIN_COLUMNS
}

// world_draw_lower_column is the first draw in [start, end) whose column is not below
// `column`.
world_draw_lower_column :: proc(draws: []World_Draw, start, end, column: int) -> int {
	low, high := start, end
	for low < high {
		mid := (low + high) / 2
		if int(draws[mid].x) < column { low = mid + 1 } else { high = mid }
	}
	return low
}

draw_map_landscape_item :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, index, frame_clock: int) {
	placement := &view.placements.placements[index]
	if int(placement.name_id) >= len(view.element_for_name) { return }
	element_index := view.element_for_name[placement.name_id]
	if element_index < 0 {
		view.unresolved_names += 1
		return
	}
	element := &view.landscape.elements[element_index]
	if !element.has_graphics { return }
	position := landscape_position(view, placement, camera)
	cull_left, cull_top, cull_right, cull_bottom := map_cull_bounds()
	if position.x < cull_left - 300 * camera.zoom || position.x > cull_right + 300 * camera.zoom ||
	   position.y < cull_top - 350 * camera.zoom || position.y > cull_bottom + 350 * camera.zoom {
		return
	}
	// Fence rails go down before the post's shadow and sprite, as in 0x405a99, so the
	// next post along covers the rail's far end.
	if index < len(view.fence_links) && view.fence_links[index] != {} {
		draw_fence_rails(view, camera, placement, position, view.fence_links[index])
	}
	phase := landscape_instance_phase(placement, element.elements)
	frame := landscape_frame(frame_clock + phase, element.first_bob, element.elements)
	// Shadows use the element's declared shadow frame range. When that range does not fit the
	// masked library the element ships no shadow art for those frames, so the shadow is skipped
	// rather than borrowing a sprite from another element (which painted large misplaced shapes).
	shadow_frame := landscape_frame(frame_clock + phase, element.first_shadow_bob, element.elements)
	if landscape_shadow_fits(element, landscape_shadow_sprites(view, assets, element_index)) {
		cached_shadow, shadow_ok := landscape_texture(view, assets, element_index, shadow_frame, true)
		if shadow_ok {
			entry := &view.textures[cached_shadow]
			// Completed landscape sprites use the original 32-bit masked path:
			// covered RGB channels are halved. ShadingFactor belongs to other
			// declaration/rendering paths and is not an extra opacity multiplier.
			draw_sprite_entry(view, entry, position, camera.zoom, rl.WHITE)
		}
	}
	cached, ok := landscape_texture(view, assets, element_index, frame, false)
	if !ok { return }
	entry := &view.textures[cached]
	if position.x + f32(entry.hotspot.x + entry.width) * camera.zoom < cull_left ||
	   position.x + f32(entry.hotspot.x) * camera.zoom > cull_right ||
	   position.y + f32(entry.hotspot.y + entry.height) * camera.zoom < cull_top ||
	   position.y + f32(entry.hotspot.y) * camera.zoom > cull_bottom {
		return
	}
	profile_visible += 1
	draw_sprite_entry(view, entry, position, camera.zoom, rl.WHITE)
}

// The six 1 px lines of one fence rail link, as lifts above the two posts' anchors
// (from, to): a rail 2 px thick 6 px up, another 14 px up, and a cross brace between
// them (0x405b36 sets y - 6; lines at 0x405bc0-0x405c42).
FENCE_RAIL_LINES :: [6][2]f32{{6, 6}, {7, 7}, {14, 6}, {6, 14}, {14, 14}, {15, 15}}

// fence_rail_line is one rail line in screen space, between the pixel centres of
// the original's endpoints at the given zoom.
fence_rail_line :: proc(a, b: rl.Vector2, lift_a, lift_b, zoom: f32) -> (rl.Vector2, rl.Vector2) {
	return rl.Vector2{a.x + 0.5 * zoom, a.y + (0.5 - lift_a) * zoom}, rl.Vector2{b.x + 0.5 * zoom, b.y + (0.5 - lift_b) * zoom}
}

// fence_rail_texture packs a solid white texel block next to the posts' sprites, so
// rails are drawn as thin quads without switching texture.
fence_rail_texture :: proc(view: ^Map_View) -> (int, bool) {
	if view.fence_rail_texel >= 0 && view.fence_rail_texel < len(view.textures) {
		return view.fence_rail_texel, view.textures[view.fence_rail_texel].texture.id != 0
	}
	pixels: [9]rl.Color
	for &pixel in pixels { pixel = rl.WHITE }
	entry := Map_Texture{element = -1, width = 3, height = 3}
	if view.sprite_pages_sealed {
		entry.texture = upload_rgba(3, 3, pixels[:])
		entry.rect = rl.Rectangle{1, 1, 1, 1}
	} else {
		page, rect, packed := map_sprite_pack(view, 3, 3, pixels[:])
		if !packed { return -1, false }
		entry.texture = view.sprite_pages[page].texture
		entry.packed = true
		entry.page = page
		entry.rect = rl.Rectangle{rect.x + 1, rect.y + 1, 1, 1}
	}
	append(&view.textures, entry)
	view.fence_rail_texel = len(view.textures) - 1
	return view.fence_rail_texel, entry.texture.id != 0
}

// draw_fence_rails draws a post's links to its east, south-east and south-west
// neighbours, ending at the neighbour post's own anchor.
draw_fence_rails :: proc(view: ^Map_View, camera: ^Map_Camera, placement: ^Landscape_Placement, position: rl.Vector2, links: Fence_Links) {
	texel, ok := fence_rail_texture(view)
	if !ok { return }
	entry := &view.textures[texel]
	if view.last_sprite_texture != entry.texture.id {
		view.sprite_texture_switches += 1
		view.last_sprite_texture = entry.texture.id
	}
	thickness := max(camera.zoom, 1)
	for link in links {
		nx, ny := fence_neighbour(int(placement.x), int(placement.y), link)
		if nx < 0 || nx > int(max(u16)) || ny > int(max(u16)) { continue }
		neighbour := Landscape_Placement{x = u16(nx), y = u16(ny)}
		far := landscape_position(view, &neighbour, camera)
		for line in FENCE_RAIL_LINES {
			from, to := fence_rail_line(position, far, line[0], line[1], camera.zoom)
			delta := to - from
			length := math.sqrt(delta.x * delta.x + delta.y * delta.y)
			if length <= 0 { continue }
			angle := math.atan2(delta.y, delta.x) * math.DEG_PER_RAD
			// Half a pixel past each endpoint, as the original's line includes both.
			destination := rl.Rectangle{from.x, from.y, length + thickness, thickness}
			rl.DrawTexturePro(entry.texture, entry.rect, destination, rl.Vector2{thickness / 2, thickness / 2}, angle, view.fence_rail_color)
			view.sprite_draws += 1
		}
	}
}

profile_visible: int
rebuild_iterations: int
profile_iterations: int

// Mission scripts place the starting settlement. Each house type resolves
// through houses.cif's TempLandscape to a landscape element, so houses are drawn
// with exactly the same sprite, shadow and hotspot rules as landscape
// placements.
draw_map_house_item :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, index: int, frame_clock := 0) {
	house := view.mission_houses[index]
	if house.destroyed { return }
	if house.element < 0 || house.element >= len(view.landscape.elements) { return }
	element := &view.landscape.elements[house.element]
	if !element.has_graphics { return }
	cell := Landscape_Placement{x = u16(house.x), y = u16(house.y)}
	position := landscape_position(view, &cell, camera)
	cull_left, cull_top, cull_right, cull_bottom := map_cull_bounds()
	if position.x < cull_left - 400 * camera.zoom || position.x > cull_right + 400 * camera.zoom ||
	   position.y < cull_top - 500 * camera.zoom || position.y > cull_bottom + 500 * camera.zoom {
		return
	}
	// A tribe variant we painted a picture for draws it in place of the donor's
	// body and shadow (house_art.odin); its piles, fire and signs follow as for
	// any house.
	art, has_art := house_art_entry(view, house.house)
	if house.site {
		// A building site: the original reveals the type's BuildLayer entries
		// by steps (0x418af2, construction.md §5.3); those are not read yet, so
		// the body is drawn faint and grows solid with the steps [A].
		site_index, site_ok := 0, has_art
		if has_art { site_index = art.texture } else { site_index, site_ok = landscape_texture(view, assets, house.element, element.first_bob, false) }
		if !site_ok { return }
		alpha := u8(60 + 195 * clamp(house.progress, 0, 1))
		draw_sprite_entry(view, &view.textures[site_index], position, camera.zoom, rl.Color{200, 190, 170, alpha})
		return
	}
	if has_art {
		selected := view.selection_heart.house_active && view.selection_heart.house == index
		brightness := selected ? selection_house_brightness(view) : 1
		draw_lit_sprite(view, &view.textures[art.texture], position, camera.zoom, brightness)
		draw_house_stock(view, assets, camera, house, position, brightness)
		draw_house_fire(view, assets, camera, house, position, frame_clock)
		draw_house_signs(view, assets, camera, index, position, frame_clock)
		return
	}
	// The shadow is the element's own first shadow frame. Several houses share one masked
	// library (the stone, ship and tent headquarters use frames 0, 1 and 2 of
	// house_Headquarter_masked), so frame 0 would give them the stone house's shadow.
	if landscape_shadow_fits(element, landscape_shadow_sprites(view, assets, house.element)) {
		shadow_index, shadow_ok := landscape_texture(view, assets, house.element, element.first_shadow_bob, true)
		if shadow_ok {
			draw_sprite_entry(view, &view.textures[shadow_index], position, camera.zoom, rl.WHITE)
		}
	}
	packed_index, packed_ok := landscape_texture(view, assets, house.element, element.first_bob, false)
	if !packed_ok { return }
	// A selected house (byte [house] & 2, set at 0x4186f6) takes the global pulse
	// as its light level, unblended (0x418bc4); its shadow does not, and neither
	// do its signs, which pulse only for a selected worker.
	selected := view.selection_heart.house_active && view.selection_heart.house == index
	brightness := selected ? selection_house_brightness(view) : 1
	draw_lit_sprite(view, &view.textures[packed_index], position, camera.zoom, brightness)
	// The goods piles follow the body, before the Overlay rows (0x418e4b).
	draw_house_stock(view, assets, camera, house, position, brightness)
	draw_house_fire(view, assets, camera, house, position, frame_clock)
	// The signs and banners follow the body inside the house's draw (0x418d1d).
	draw_house_signs(view, assets, camera, index, position, frame_clock)
}

// draw_house_ghost draws a house type's body at anchor x, y in one tint, with
// no shadow, piles or signs: a site that waits for its ground to be cleared
// (draw_clearings).
draw_house_ghost :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, house, x, y: int, tint: rl.Color) {
	if !view.has_house_set || house < 0 || house >= len(view.house_set.houses) { return }
	definition := &view.house_set.houses[house]
	if !definition.has_temp_landscape { return }
	element_index, found := find_landscape(&view.landscape, definition.temp_landscape)
	if !found { return }
	element := &view.landscape.elements[element_index]
	if !element.has_graphics { return }
	cell := Landscape_Placement{x = u16(x), y = u16(y)}
	position := landscape_position(view, &cell, camera)
	texture, ok := 0, false
	if art, has_art := house_art_entry(view, house); has_art {
		texture, ok = art.texture, true
	} else {
		texture, ok = landscape_texture(view, assets, element_index, element.first_bob, false)
	}
	if ok { draw_sprite_entry(view, &view.textures[texture], position, camera.zoom, tint) }
}

// house_pile_frame is the bob a pile element shows for `units` goods: FirstBob
// plus units - 1, held at the element's last frame (0x405ec2); none at 0.
house_pile_frame :: proc(first_bob, elements, units: int) -> (frame: int, ok: bool) {
	if units <= 0 || elements <= 0 { return 0, false }
	return first_bob + min(units - 1, elements - 1), true
}

// draw_house_stock draws a house's goods piles (0x418e4b-0x418faa,
// house_stock_display.md 2): a storage house none; otherwise every Stock row
// whose flag is set and that holds goods, as its good's StockGFX element at the
// body's draw position, frame by house_pile_frame, with the body's selection
// pulse (the same flag argument, 0x418ec7). A flag-1 row without a StockGFX
// entry takes the original's generic goods pile; the installed houses have
// none, and it is not drawn here.
draw_house_stock :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, house: Mission_House_Draw, position: rl.Vector2, brightness: f32) {
	if !view.has_house_set || house.house < 0 || house.house >= len(view.house_set.houses) { return }
	definition := &view.house_set.houses[house.house]
	if definition.state & HOUSE_STATE_STORAGE != 0 { return }
	for row, r in definition.stocks[:definition.stock_count] {
		if row.flag == 0 || house.stock[r] <= 0 { continue }
		gfx: ^House_Stock_Gfx
		for &entry in definition.stock_gfx[:definition.stock_gfx_count] {
			if entry.good == row.good { gfx = &entry; break }
		}
		if gfx == nil { continue }
		if gfx.landscape == -1 {
			// Resolved once, on first use.
			index, found := find_landscape(&view.landscape, gfx.element)
			gfx.landscape = found ? index : -2
		}
		if gfx.landscape < 0 || gfx.landscape >= len(view.landscape.elements) { continue }
		element := &view.landscape.elements[gfx.landscape]
		if !element.has_graphics { continue }
		frame, shown := house_pile_frame(element.first_bob, element.elements, house.stock[r])
		if !shown { continue }
		cached, ok := landscape_texture(view, assets, gfx.landscape, frame, false)
		if !ok { continue }
		draw_lit_sprite(view, &view.textures[cached], position, camera.zoom, brightness)
	}
}

// draw_house_fire draws a damaged house's fire (0x419070, buildings.md 4):
// every mode-1 Overlay row of its type whose flags match the bits its damage
// stage sets, the row's landscape animation at its pixel offset from the body's
// draw position. Rows of other states (incense, hearts) are not drawn.
draw_house_fire :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, house: Mission_House_Draw, position: rl.Vector2, frame_clock: int) {
	if house.fire_stage <= 0 || !view.has_house_set || house.house < 0 || house.house >= len(view.house_set.houses) { return }
	bits := combat_house_fire_bits(house.fire_stage)
	definition := &view.house_set.houses[house.house]
	for &row in definition.overlays[:definition.overlay_count] {
		if row.mode != 1 || row.flags & bits == 0 { continue }
		if row.landscape < 0 {
			// Resolved once, on first use.
			index, found := find_landscape(&view.landscape, row.element)
			row.landscape = found ? index : -2
		}
		if row.landscape < 0 || row.landscape >= len(view.landscape.elements) { continue }
		element := &view.landscape.elements[row.landscape]
		if !element.has_graphics { continue }
		frame := landscape_frame(frame_clock, element.first_bob, element.elements)
		cached, ok := landscape_texture(view, assets, row.landscape, frame, false)
		if !ok { continue }
		at := rl.Vector2{position.x + f32(row.x) * camera.zoom, position.y + f32(row.y) * camera.zoom}
		draw_sprite_entry(view, &view.textures[cached], at, camera.zoom, rl.WHITE)
	}
}

draw_map_creature_item :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, index: int) {
	draw := view.mission_creature_draws[index]
	cell := map_cell_world(view, draw.x, draw.y)
	world_x, world_y := creature_draw_position(view, index)
	position := rl.Vector2{world_x * camera.zoom + camera.x, world_y * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y}
	cull_left, cull_top, cull_right, cull_bottom := map_cull_bounds()
	if position.x < cull_left - 200 * camera.zoom || position.x > cull_right + 200 * camera.zoom ||
	   position.y < cull_top - 200 * camera.zoom || position.y > cull_bottom + 200 * camera.zoom {
		return
	}
	palette, _ := creature_palette(view, assets, index)
	if creature_shadow_available(view, assets, index) {
		if shadow_index, shadow_ok := creature_texture(view, assets, index, draw.frame, true); shadow_ok {
			draw_sprite_entry(view, &view.textures[shadow_index], position, camera.zoom, rl.WHITE, palette)
		}
	}
	// A selected creature's body, head and cap share the pulsing light level
	// (0x4136e6); the shadow takes none (0x41377f).
	selected := view.selection_heart.active && view.selection_heart.creature == index
	brightness := selected ? selection_body_brightness(view) : 1
	if packed_index, packed_ok := creature_texture(view, assets, index, draw.frame, false); packed_ok {
		draw_lit_sprite(view, &view.textures[packed_index], position, camera.zoom, brightness, palette)
	}
	// Head, then cap, at the body's position and bob, each from its own hotspot
	// (0x41357d-0x413b95). The original's extra head offset [0x4bcb3c] is a debug
	// value, zero in play.
	if draw.head != OVERLAY_NONE || draw.cap != OVERLAY_NONE || draw.job_hat != OVERLAY_NONE {
		if head_index, head_ok := creature_overlay_texture(view, assets, index, draw.frame, MAP_LAYER_HEAD); head_ok {
			draw_lit_sprite(view, &view.textures[head_index], position, camera.zoom, brightness, palette)
		}
		if cap_index, cap_ok := creature_overlay_texture(view, assets, index, draw.frame, MAP_LAYER_CAP); cap_ok {
			draw_lit_sprite(view, &view.textures[cap_index], position, camera.zoom, brightness, palette)
		}
	}
	// The heart follows the layers inside the creature's own draw, so whatever is
	// sorted in front of him covers it as well (0x413aa5).
	if selected {
		indexed_sprites_end()
		draw_selection_heart(view, position, camera.zoom)
	}
}

// creature_overlay_index is the Overlay_Head or Overlay_Cap number a draw wears
// for a layer: the job hat replaces the cap (0x41369b, 0x413cdf).
creature_overlay_index :: proc(draw: ^Mission_Creature_Draw, layer: u8) -> (index: int, head: bool, ok: bool) {
	switch layer {
	case MAP_LAYER_HEAD:
		if draw.head == OVERLAY_NONE || int(draw.head) >= OVERLAY_HEADS { return 0, true, false }
		return int(draw.head), true, true
	case MAP_LAYER_CAP:
		cap := draw.job_hat != OVERLAY_NONE ? draw.job_hat : draw.cap
		if cap == OVERLAY_NONE || int(cap) >= OVERLAY_CAPS { return 0, false, false }
		return int(cap), false, true
	}
	return 0, false, false
}

// Mission creatures are drawn as one static frame of their declared walk
// animation, with the creature type's default remap. This is presentation only:
// positions, facing and animation state are not simulated.
// creature_animation_frames_available reports whether every frame the animation declares
// exists in its packed library, i.e. whether this installation ships the creature's art.
creature_animation_frames_available :: proc(view: ^Map_View, assets: ^Render_Assets, animation_index: int) -> bool {
	if animation_index < 0 || animation_index >= len(view.animations.animations) { return false }
	animation := &view.animations.animations[animation_index]
	library_index, found, decode_error := map_find_animation_library(view, assets, animation.bob_library)
	if decode_error != .None || !found { return false }
	return animation_bobs_in_library(animation, &assets.animation_libraries[library_index].library)
}

// creature_walk_animations_available validates every direction animation the walk type
// declares, not just the one a camera happens to ask for: a mission is either fully supported
// by the installed art or its creature is reported unsupported.
creature_walk_animations_available :: proc(view: ^Map_View, assets: ^Render_Assets, walk_type: string) -> bool {
	walk, walk_found := find_walk_type(&view.walks, walk_type)
	if !walk_found { return false }
	for name in walk.horizontal {
		if name == "" { continue }
		if !animation_by_name_available(view, assets, name) { return false }
	}
	for name in walk.vertical {
		if name == "" { continue }
		if !animation_by_name_available(view, assets, name) { return false }
	}
	return true
}

animation_by_name_available :: proc(view: ^Map_View, assets: ^Render_Assets, name: string) -> bool {
	for &animation, index in view.animations.animations {
		if !strings.equal_fold(animation.name, name) { continue }
		return creature_animation_frames_available(view, assets, index)
	}
	return false
}

// landscape_shadow_fits reports whether the element's declared shadow frames exist in the masked
// library. 666 of 766 elements fit directly; 53 would only fit if frames were element-relative and
// 34 not at all, and drawing those borrowed a sprite authored for another element, so a range that
// does not fit means the installation ships no shadow art for that element.
landscape_shadow_fits :: proc(element: ^Landscape_Element, masked_sprites: int) -> bool {
	if element == nil || masked_sprites <= 0 || element.elements <= 0 { return false }
	return landscape_frame_range_valid(element.first_shadow_bob, element.elements, masked_sprites)
}

// creature_shadow_available reports whether the creature's shadow library ships sprites at
// all. Several masked libraries are stubs in this installation, and asking for a shadow
// frame there would report unresolved art that was never authored.
creature_shadow_available :: proc(view: ^Map_View, assets: ^Render_Assets, draw_index: int) -> bool {
	if draw_index < 0 || draw_index >= len(view.mission_creature_draws) { return false }
	draw := &view.mission_creature_draws[draw_index]
	if draw.animation < 0 || draw.animation >= len(view.animations.animations) { return false }
	// Answered once per animation: the library search compares the name with every loaded
	// library, which cost about 90 microseconds per creature on screen, every frame.
	if len(view.shadow_available) != len(view.animations.animations) {
		delete(view.shadow_available)
		view.shadow_available = make([]i8, len(view.animations.animations))
		for &state in view.shadow_available { state = -1 }
	}
	if state := view.shadow_available[draw.animation]; state >= 0 { return state == 1 }
	animation := &view.animations.animations[draw.animation]
	available := false
	if animation.shadow_bob_library != "" {
		library_index, found, decode_error := map_find_animation_library(view, assets, animation.shadow_bob_library)
		available = decode_error == .None && found && len(assets.animation_libraries[library_index].library.sprites) > 0
	}
	view.shadow_available[draw.animation] = available ? 1 : 0
	return available
}

// draw_sprite_entry draws a cached sprite from its hotspot. An indexed creature
// frame takes the draw's palette, and only the tint's red channel, as its
// brightness (render_sharp.odin); creature tints are grey and opaque.
draw_sprite_entry :: proc(view: ^Map_View, entry: ^Map_Texture, position: rl.Vector2, zoom: f32, tint: rl.Color, palette := Sprite_Palette{}) {
	if entry.texture.id == 0 { return }
	if entry.indexed {
		if !indexed_sprites_begin(view.creature_sprites.palettes.texture.id) { return }
	} else {
		indexed_sprites_end()
	}
	view.sprite_draws += 1
	if view.last_sprite_texture != entry.texture.id {
		view.sprite_texture_switches += 1
		view.last_sprite_texture = entry.texture.id
	}
	// The original common BMD drawer copies the signed directory hotspot into
	// its destination rectangle, then adds the supplied draw origin before
	// dispatching to packed or masked encodings (0x48479b, 0x4847b0, 0x48d180).
	// Whole target pixels: a sprite at a fractional position is sampled between
	// texels, so it shimmers as the camera or the walker moves (engine presentation).
	p := rl.Vector2{math.round(position.x + f32(entry.hotspot.x) * zoom), math.round(position.y + f32(entry.hotspot.y) * zoom)}
	if entry.indexed {
		source := entry.rect
		source.x += f32(INDEXED_SPRITE_U_OFFSET * int(entry.texture.width))
		destination := rl.Rectangle{p.x, p.y, f32(entry.width) * zoom, f32(entry.height) * zoom}
		colour := rl.Color{tint.r, u8(palette.palette & 0xff), u8(palette.palette >> 8), u8(palette.carry)}
		rl.DrawTexturePro(entry.texture, source, destination, rl.Vector2{}, 0, colour)
		return
	}
	if entry.packed {
		destination := rl.Rectangle{p.x, p.y, f32(entry.width) * zoom, f32(entry.height) * zoom}
		rl.DrawTexturePro(entry.texture, entry.rect, destination, rl.Vector2{}, 0, tint)
		return
	}
	rl.DrawTextureEx(entry.texture, p, 0, zoom, tint)
}
