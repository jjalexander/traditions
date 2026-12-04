package cultures

import "core:fmt"
import rl "vendor:raylib"

// The build window and the placement preview (construction.md §1, §2, §3.1).
//
// - The window lists the house types the player's build window offers
//   (construction_menu: the Viking list filtered by tribe, ForbidHouse,
//   unlocks and State 4), by their houses.cif names in the game's language.
//   The original's build window (0x444b79) draws a tree of 37 entries; its art
//   and positions were not read, so it reuses the Change Trade list's frame
//   (sprite 173), listbox and buttons, and opens with the C key [A].
// - A row picks the house to place (UI mode 4). Over the map the preview
//   paints the footprint at the pointer's terrain point (the anchor lattice:
//   every cell shows its lattice point's marker, 0x433a64): the BaseArea and
//   ExtendedArea cells green when construction_check_place accepts it, red
//   with the reason otherwise. A left click sends Command_Place_Site for that
//   anchor; Escape or a right click gives up.
// - The last row, Build road, starts the road tool (viewer_road_tool.odin).

Build_Gui :: struct {
	open:    bool,
	origin:  rl.Vector2,
	first:   int,
	// Placing (mode 4) and the house type being placed.
	placing: bool,
	house:   int,
	menu:    [dynamic]int,
	// The selected site that waits for its ground to be cleared (a click on
	// its ghost): its anchor; its window offers Burn, which cancels it.
	has_waiting: bool,
	waiting:     [2]int,
}

// build_gui_refresh fills the window's rows from the local player's menu.
build_gui_refresh :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	economy: ^Economy = jobs.economy.active ? &jobs.economy.economy : nil
	houses: ^House_Set = viewer.map_view.has_house_set ? &viewer.map_view.house_set : nil
	// A spectator (no local player) has nothing to build.
	local := viewer_local_player(viewer)
	if local < 0 || local >= MAX_JOB_PLAYERS { clear(&jobs.build.menu); return }
	construction_menu(economy, &jobs.session, houses, local, &jobs.build.menu)
}

// build_gui_toggle opens the window at the pointer, or closes it.
build_gui_toggle :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	build := &viewer.jobs.build
	if build.open { build.open = false; return }
	build_gui_refresh(viewer)
	// The road row stays while he has an economy (viewer_road_tool.odin).
	if _, _, roads := road_tool_economy(viewer); len(build.menu) == 0 && !roads { job_notice(&viewer.jobs, "Nothing can be built now"); return }
	build.open = true
	build.first = 0
	build.origin = trade_window_place(viewer.jobs.last_pointer, screen_width, screen_height, ingame_gui_scale(screen_height))
}

// build_house_name is a house type's name in the game's language.
build_house_name :: proc(viewer: ^Viewer, house: int) -> string {
	jobs := &viewer.jobs
	book := &jobs.session.book
	if house < 0 || house >= len(book.houses) { return "?" }
	if name, found := house_jobs_display_name(jobs, house); found { return name }
	if viewer.map_view.has_house_set && house < len(viewer.map_view.house_set.houses) { return viewer.map_view.house_set.houses[house].name }
	return "?"
}

// build_gui_pointer lets the mouse use the window; it reports whether the
// pointer is over it.
build_gui_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, screen_width, screen_height: i32) -> bool {
	jobs := &viewer.jobs
	build := &jobs.build
	if waiting_window_pointer(viewer, pointer, screen_width, screen_height) { return true }
	if road_marker_window_pointer(viewer, pointer, screen_width, screen_height) { return true }
	if !build.open { return false }
	scale := ingame_gui_scale(screen_height)
	origin := build.origin
	position := pointer.position
	if !panel_hit(origin, scale, 0, 0, TRADE_WINDOW_WIDTH, TRADE_WINDOW_HEIGHT, position) { return false }
	count := build_gui_rows(build)
	if pointer.wheel != 0 {
		build.first = trade_list_clamp_first(build.first - int(pointer.wheel) * TRADE_SCROLL_ROWS, count)
		return true
	}
	if !pointer.left_pressed { return true }
	c := TRADE_CLOSE_BUTTON
	if panel_hit(origin, scale, c[0], c[1], c[2], c[3], position) { build.open = false; return true }
	if count > TRADE_VISIBLE_ROWS {
		up, down := TRADE_ARROW_UP, TRADE_ARROW_DOWN
		if panel_hit(origin, scale, up[0] - 8, up[1] - 8, 16, 16, position) { build.first = trade_list_clamp_first(build.first - TRADE_SCROLL_ROWS, count); return true }
		if panel_hit(origin, scale, down[0] - 8, down[1] - 8, 16, 16, position) { build.first = trade_list_clamp_first(build.first + TRADE_SCROLL_ROWS, count); return true }
	}
	if row, ok := trade_list_row_at(origin, scale, build.first, count, position); ok {
		if row >= len(build.menu) { road_tool_start(viewer); return true }
		build.house = build.menu[row]
		road_tool_stop(jobs)
		build.placing = true
		build.open = false
		jobs.picking = .None
		job_notice(jobs, "Place %s", build_house_name(viewer, build.house))
	}
	return true
}

// build_gui_rows: the window's rows, the houses and then Build road (the
// manual's menu has a Build road row, 14.2.2.1; its place in the original's
// tree was not read [A]).
build_gui_rows :: proc(build: ^Build_Gui) -> int {
	return len(build.menu) + 1
}

// build_cell_at is the anchor the pointer names: the cell under it (any cell,
// not only a terrain point's).
build_cell_at :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) -> (x, y: int) {
	view_width, view_height := game_view_size(viewer)
	layer := game_pointer_to_layer(pointer, int(window_width), int(window_height), view_width, view_height)
	return map_view_cell_at_layer(&viewer.map_view, layer, &viewer.camera)
}

// build_check is the preview's verdict for the local player.
build_check :: proc(viewer: ^Viewer, house, x, y: int) -> Command_Refusal {
	world := viewer_player_world(viewer)
	return player_command_check(&world, viewer_local_player(viewer), Command_Place_Site{house = house, x = x, y = y})
}

// build_place_click is the left click while placing: the site goes down where
// the preview shows it, or the reason is told and placing goes on.
build_place_click :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) {
	jobs := &viewer.jobs
	house := jobs.build.house
	x, y := build_cell_at(viewer, pointer, window_width, window_height)
	waits := len(jobs.economy.economy.clearings)
	ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Place_Site{house = house, x = x, y = y})
	if ok {
		jobs.build.placing = false
		if len(jobs.economy.economy.clearings) > waits {
			job_notice(jobs, "Building site: %s, once the ground is cleared", build_house_name(viewer, house))
		} else {
			job_notice(jobs, "Building site: %s", build_house_name(viewer, house))
		}
	} else {
		job_notice(jobs, "Cannot build here: %v", reason)
	}
}

BUILD_OK_FILL :: rl.Color{60, 200, 80, 110}
BUILD_OK_EDGE :: rl.Color{120, 255, 140, 220}
BUILD_BAD_FILL :: rl.Color{220, 50, 40, 110}
BUILD_BAD_EDGE :: rl.Color{255, 110, 90, 220}
// The placing grid round the pointer: anchors the house may take, and cells
// something stands on, BUILD_GRID_CELLS cells each way.
BUILD_GRID_CELLS :: 16
// Strong fills with dark rims, each hex shrunk toward its centre so the gaps
// between them show the grid on green land and snow alike [O: the user asked
// for better visibility].
BUILD_GRID_OK_FILL :: rl.Color{40, 230, 70, 125}
BUILD_GRID_OK_EDGE :: rl.Color{0, 70, 15, 230}
BUILD_GRID_TAKEN_FILL :: rl.Color{240, 40, 30, 120}
BUILD_GRID_TAKEN_EDGE :: rl.Color{90, 0, 0, 230}
BUILD_GRID_INSET :: 0.78

// draw_build_grid_tile draws one hex of the placing grid, shrunk to
// BUILD_GRID_INSET of its size, filled and rimmed.
draw_build_grid_tile :: proc(view: ^Map_View, camera: ^Map_Camera, x, y: int, fill, edge: rl.Color) {
	centre, corners := map_ground_tile(view, camera, x, y)
	points: [8]rl.Vector2
	points[0] = centre
	for corner, i in corners { points[i + 1] = centre + (corner - centre) * BUILD_GRID_INSET }
	points[7] = points[1]
	rl.DrawTriangleFan(&points[0], 8, fill)
	thick := max(camera.zoom * 1.2, 1)
	for i in 1 ..< 7 { rl.DrawLineEx(points[i], points[i + 1], thick, edge) }
}

// draw_build_grid paints, round the anchor (ax, ay), every cell an object's
// or a house's ground covers red, and every anchor where the house passes the
// placement test (construction_check_place, the click's own) green [O: the
// user wants the valid anchors and the occupied cells shown while placing].
draw_build_grid :: proc(viewer: ^Viewer, camera: ^Map_Camera, house, ax, ay: int) {
	jobs := &viewer.jobs
	view := &viewer.map_view
	economy := &jobs.economy.economy
	grid := &economy.grid
	player := viewer_local_player(viewer)
	r := BUILD_GRID_CELLS
	for y in ay - r ..= ay + r {
		for x in ax - r ..= ax + r {
			if !walk_grid_inside(grid, x, y) { continue }
			if grid.covers[y * grid.width + x] > 0 {
				draw_build_grid_tile(view, camera, x, y, BUILD_GRID_TAKEN_FILL, BUILD_GRID_TAKEN_EDGE)
			} else if construction_check_place(economy, &jobs.session, &view.house_set, player, house, x, y) == .None {
				draw_build_grid_tile(view, camera, x, y, BUILD_GRID_OK_FILL, BUILD_GRID_OK_EDGE)
			} else if construction_check_place(economy, &jobs.session, &view.house_set, player, house, x, y, .Gatherable) == .None {
				// Taken once what can be gathered there is cleared.
				draw_build_grid_tile(view, camera, x, y, BUILD_WAIT_FILL, BUILD_WAIT_EDGE)
			}
		}
	}
}

BUILD_WAIT_FILL :: rl.Color{240, 200, 40, 90}
BUILD_WAIT_EDGE :: rl.Color{255, 230, 90, 220}

BUILD_WAIT_SELECTED_EDGE :: rl.Color{255, 255, 255, 240}
// The waiting site's ghost: the house's picture, faint [O: the user: "the
// building ghost should appear"].
BUILD_GHOST_TINT :: rl.Color{235, 240, 255, 180}

// draw_clearings paints every site of the local player that waits for its
// ground to be cleared (Command_Place_Site on gatherable ground,
// economy_clearing.odin): its BaseArea shaded and the house's ghost over it,
// so he sees where it will stand; with no local player, every player's.
draw_clearings :: proc(viewer: ^Viewer, camera: ^Map_Camera) {
	jobs := &viewer.jobs
	view := &viewer.map_view
	if !jobs.economy.active || !view.has_house_set { return }
	economy := &jobs.economy.economy
	local := viewer_local_player(viewer)
	for c in economy.clearings {
		if local >= 0 && local < MAX_JOB_PLAYERS && c.player != local { continue }
		element, found := construction_footprint(economy, &view.house_set, c.house)
		if !found { continue }
		selected := jobs.build.has_waiting && jobs.build.waiting == {c.x, c.y}
		entry := &view.landscape.elements[element]
		for run in landscape_area(&view.landscape, entry.base_area) {
			for offset_x in run.x ..< run.x + run.count {
				cx, cy := footprint_cell(c.x, c.y, offset_x, run.row)
				draw_ground_tile(view, camera, cx, cy, BUILD_WAIT_FILL, selected ? BUILD_WAIT_SELECTED_EDGE : BUILD_WAIT_EDGE)
			}
		}
		draw_house_ghost(view, &viewer.assets, camera, c.house, c.x, c.y, BUILD_GHOST_TINT)
	}
}

BUILD_BLOCKED_FILL :: rl.Color{15, 15, 20, 150}
BUILD_BLOCKED_EDGE :: rl.Color{190, 190, 200, 140}

// draw_unbuildable_ground marks, with the houses' ground overlay (G), every
// visible cell the map marks not buildable (WALK_UNBUILDABLE: the map's sfgm
// bit 1 clear, water, cliffs and the border), the same for every viewer [O:
// the user: "the G overlay should show all unbuildable hexes"; "i care about
// the tiles themselves, not about which building anchor can be placed on
// it"]. Slope is no property of a tile: it is tested only against a house's
// anchor (construction_base_free).
draw_unbuildable_ground :: proc(viewer: ^Viewer, camera: ^Map_Camera, view_width, view_height: int) {
	jobs := &viewer.jobs
	if !jobs.economy.active { return }
	grid := &jobs.economy.economy.grid
	left, top := map_cell_at_layer(rl.Vector2{0, 0}, camera)
	right, bottom := map_cell_at_layer(rl.Vector2{f32(view_width), f32(view_height)}, camera)
	// Raised ground stands higher on the screen than its flat place: rows below
	// the bottom edge may show.
	bottom += MAP_PICK_LIFT_ROWS
	for y in max(top - 1, 0) ..= min(bottom, grid.height - 1) {
		for x in max(left - 1, 0) ..= min(right + 1, grid.width - 1) {
			if grid.flags[y * grid.width + x] & WALK_UNBUILDABLE != 0 {
				draw_ground_tile(&viewer.map_view, camera, x, y, BUILD_BLOCKED_FILL, BUILD_BLOCKED_EDGE)
			}
		}
	}
}

// WAITING_PICK_ROWS: a click this many rows above a waiting site's ground
// still hits it, since its ghost rises above the ground it stands on.
WAITING_PICK_ROWS :: 6

// waiting_site_at: the local player's waiting site whose ground takes the
// cell, or lies up to WAITING_PICK_ROWS rows below it (its ghost), as its
// index in economy.clearings; -1 for none.
waiting_site_at :: proc(viewer: ^Viewer, x, y: int) -> int {
	jobs := &viewer.jobs
	view := &viewer.map_view
	if !jobs.economy.active || !view.has_house_set { return -1 }
	economy := &jobs.economy.economy
	local := viewer_local_player(viewer)
	cells := make([dynamic][2]int, context.temp_allocator)
	for c, i in economy.clearings {
		if c.player != local { continue }
		element, found := construction_footprint(economy, &view.house_set, c.house)
		if !found { continue }
		clear(&cells)
		clearing_area_cells(&view.landscape, element, c.x, c.y, false, &cells)
		for p in cells { if p[0] == x && p[1] >= y && p[1] - y <= WAITING_PICK_ROWS { return i } }
	}
	return -1
}

// waiting_select_at selects the waiting site under the window pointer, or
// clears that selection; true when one was selected.
waiting_select_at :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) -> bool {
	build := &viewer.jobs.build
	x, y := build_cell_at(viewer, pointer, window_width, window_height)
	i := waiting_site_at(viewer, x, y)
	build.has_waiting = i >= 0
	if i >= 0 { build.waiting = {viewer.jobs.economy.economy.clearings[i].x, viewer.jobs.economy.economy.clearings[i].y} }
	return i >= 0
}

// The waiting site's window: bottom-right like the house window, its name,
// "Waiting for the ground to be cleared", the close box (122) and Burn house
// (144), which cancels the site (Command_Cancel_Plan).
WAITING_WINDOW_W :: 200
WAITING_WINDOW_H :: 70
WAITING_CLOSE :: [4]int{WAITING_WINDOW_W - 29, 10, 19, 19}
WAITING_BURN :: [4]int{15, WAITING_WINDOW_H - 30, 20, 20}

waiting_window_origin :: proc(screen_width, screen_height: i32, scale: i32) -> rl.Vector2 {
	return rl.Vector2{f32(screen_width - WAITING_WINDOW_W * scale), f32(screen_height - WAITING_WINDOW_H * scale)}
}

// waiting_clearing: the selected waiting site, if it still waits.
waiting_clearing :: proc(viewer: ^Viewer) -> (c: Site_Clearing, ok: bool) {
	build := &viewer.jobs.build
	if !build.has_waiting || !viewer.jobs.economy.active { return {}, false }
	economy := &viewer.jobs.economy.economy
	i := clearing_find(economy, viewer_local_player(viewer), build.waiting[0], build.waiting[1])
	if i < 0 { build.has_waiting = false; return {}, false }
	return economy.clearings[i], true
}

// Waiting_Click is where the pointer is on the waiting site's window and
// which of its buttons a left press hit.
Waiting_Click :: enum u8 {
	Outside,
	Inside,
	Close,
	Action,
}

// waiting_frame_click reads the pointer on the waiting site's window frame
// (shared with the road marker's window).
waiting_frame_click :: proc(pointer: Game_Pointer, screen_width, screen_height: i32) -> Waiting_Click {
	scale := ingame_gui_scale(screen_height)
	origin := waiting_window_origin(screen_width, screen_height, scale)
	position := pointer.position
	if !panel_hit(origin, scale, 0, 0, WAITING_WINDOW_W, WAITING_WINDOW_H, position) { return .Outside }
	if !pointer.left_pressed { return .Inside }
	b := WAITING_CLOSE
	if panel_hit(origin, scale, b[0], b[1], b[2], b[3], position) { return .Close }
	b = WAITING_BURN
	if panel_hit(origin, scale, b[0], b[1], b[2], b[3], position) { return .Action }
	return .Inside
}

// draw_waiting_frame draws the waiting site's window: its frame, title,
// subtitle, close button and action button (Burn's art); the origin and scale
// for anything the caller adds.
draw_waiting_frame :: proc(viewer: ^Viewer, screen_width, screen_height: i32, title, subtitle: string) -> (origin: rl.Vector2, scale: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	assets := &viewer.assets
	scale = ingame_gui_scale(screen_height)
	origin = waiting_window_origin(screen_width, screen_height, scale)
	pointer := jobs.last_pointer
	draw_ingame_rect(origin, 0, 0, WAITING_WINDOW_W, WAITING_WINDOW_H, scale, rl.Color{20, 16, 10, 220})
	draw_ingame_outline(origin, 0, 0, WAITING_WINDOW_W, WAITING_WINDOW_H, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX])
	_ = draw_ingame_text(gui, .Medium, .White, origin, 10, 10, title, scale)
	_ = draw_ingame_text(gui, .Small, .Gold, origin, 10, 26, subtitle, scale)
	b := WAITING_CLOSE
	draw_ingame_button(gui, assets, 122, origin, b[0], b[1], b[2], b[3], scale, .Small, button_state(jobs, panel_hit(origin, scale, b[0], b[1], b[2], b[3], pointer)))
	b = WAITING_BURN
	draw_ingame_button(gui, assets, 144, origin, b[0], b[1], b[2], b[3], scale, .Small, button_state(jobs, panel_hit(origin, scale, b[0], b[1], b[2], b[3], pointer)))
	return
}

waiting_window_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, screen_width, screen_height: i32) -> bool {
	jobs := &viewer.jobs
	c, ok := waiting_clearing(viewer)
	if !ok { return false }
	switch waiting_frame_click(pointer, screen_width, screen_height) {
	case .Outside: return false
	case .Inside:
	case .Close: jobs.build.has_waiting = false
	case .Action:
		name := build_house_name(viewer, c.house)
		done, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Cancel_Plan{x = c.x, y = c.y})
		if done {
			jobs.build.has_waiting = false
			job_notice(jobs, "Building site cancelled: %s", name)
		} else {
			job_notice(jobs, "Cannot cancel: %v", reason)
		}
	}
	return true
}

draw_waiting_window :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	c, ok := waiting_clearing(viewer)
	if !ok { return }
	draw_waiting_frame(viewer, screen_width, screen_height, build_house_name(viewer, c.house), "Waiting for the ground to be cleared")
}

// draw_build_preview paints the placing grid and the placing house's
// footprint at the pointer's anchor in the mission layer.
// `camera` draws: the viewer's camera scaled to the layer (scaled_map_camera);
// the pointer is still picked with the viewer's own camera.
draw_build_preview :: proc(viewer: ^Viewer, camera: ^Map_Camera) {
	jobs := &viewer.jobs
	house := jobs.build.house
	view := &viewer.map_view
	if !jobs.build.placing || house < 0 || !view.has_house_set || house >= len(view.house_set.houses) || !jobs.economy.active { return }
	element, found := construction_footprint(&jobs.economy.economy, &view.house_set, house)
	if !found { return }
	x, y := build_cell_at(viewer, jobs.last_pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
	draw_build_grid(viewer, camera, house, x, y)
	ok := build_check(viewer, house, x, y) == .None
	fill, edge := ok ? BUILD_OK_FILL : BUILD_BAD_FILL, ok ? BUILD_OK_EDGE : BUILD_BAD_EDGE
	entry := &view.landscape.elements[element]
	for area in ([2]Area_Range{entry.extended_area, entry.base_area}) {
		for run in landscape_area(&view.landscape, area) {
			for offset_x in run.x ..< run.x + run.count {
				cx, cy := footprint_cell(x, y, offset_x, run.row)
				draw_ground_tile(view, camera, cx, cy, fill, edge)
			}
		}
	}
}

// draw_build_gui draws the window and, while placing, the verdict under the
// pointer, in window space.
draw_build_gui :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	build := &jobs.build
	gui := &jobs.gui
	assets := &viewer.assets
	scale := ingame_gui_scale(screen_height)
	pointer := jobs.last_pointer
	if build.open {
		origin := build.origin
		draw_ingame_sprite(gui, assets, TRADE_WINDOW_SPRITE, origin, 0, 0, scale)
		c := TRADE_CLOSE_BUTTON
		draw_ingame_button(gui, assets, 122, origin, c[0], c[1], c[2], c[3], scale, .Small, button_state(jobs, panel_hit(origin, scale, c[0], c[1], c[2], c[3], pointer)))
		count := build_gui_rows(build)
		build.first = trade_list_clamp_first(build.first, count)
		width := trade_list_row_width(count)
		hovered, on_row := trade_list_row_at(origin, scale, build.first, count, pointer)
		for row in build.first ..< min(count, build.first + TRADE_VISIBLE_ROWS) {
			y := TRADE_LIST_Y + (row - build.first) * INGAME_ROW
			name := row < len(build.menu) ? build_house_name(viewer, build.menu[row]) : ROAD_MENU_ROW_NAME
			_ = draw_ingame_text(gui, .Small, .White, origin, TRADE_LIST_X + 3, y + 1, name, scale)
			if on_row && row == hovered { draw_ingame_outline(origin, TRADE_LIST_X, y, width, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
		}
		if count > TRADE_VISIBLE_ROWS {
			for arrow, i in ([2][2]int{TRADE_ARROW_UP, TRADE_ARROW_DOWN}) {
				sprite := i == 0 ? 170 : 171
				state := button_state(jobs, panel_hit(origin, scale, arrow[0] - 8, arrow[1] - 8, 16, 16, pointer))
				draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, "", true)
				draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, ingame_button_remap(.Yellow, state))
			}
		}
	}
	if build.placing {
		x, y := build_cell_at(viewer, pointer, screen_width, screen_height)
		reason := build_check(viewer, build.house, x, y)
		name := build_house_name(viewer, build.house)
		text := reason == .None ? fmt.tprintf("%s: build here", name) : fmt.tprintf("%s: %v", name, reason)
		// Accepted, but the ground is cleared first.
		if reason == .None && viewer.jobs.economy.active && viewer.map_view.has_house_set && construction_check_place(&viewer.jobs.economy.economy, &viewer.jobs.session, &viewer.map_view.house_set, viewer_local_player(viewer), build.house, x, y) != .None {
			text = fmt.tprintf("%s: build here once cleared", name)
		}
		width := ingame_text_width(gui, .Medium, text)
		s := f32(scale)
		origin := rl.Vector2{pointer.x - f32(3 + width / 2) * s, pointer.y + 25 * s}
		origin.x = clamp(origin.x, 0, max(f32(screen_width) - f32(width + 6) * s, 0))
		origin.y = clamp(origin.y, -18 * s, max(f32(screen_height) - 34 * s, -18 * s))
		draw_ingame_rect(origin, 0, 18, width + 6, 16, scale, rl.Color{0, 0, 0, 160})
		_ = draw_ingame_text(gui, .Medium, reason == .None ? .White : .Gold, origin, 3, 20, text, scale)
	}
}
