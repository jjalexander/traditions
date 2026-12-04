package cultures

import "core:fmt"
import rl "vendor:raylib"

// The human's road tool (manual p.33, 14.2.2.1; construction.md §9).
//
// - The build window's last row, "Build road", starts it, and so does R [A:
//   the manual's S scrolls the camera here; the original's row order is not
//   read]. A left click sets the start, a second the end, and the tool sends
//   Command_Plan_Road between them (command 47). Escape or a right click gives
//   up. The manual's "lit area" is not tested: the engine has no fog.
// - With the start set, the cells the order would mark (economy_road_line, the
//   command's own rule) show grey markers (`build_road_grey`) under the
//   pointer's path [I: the grey elements' use was not traced].
// - Every road order shows its marker (`build_road_player01`, the manual's
//   "blue marker stones") in its player's faction colour, as the house signs
//   do (research/rendering/sign_colours.md); the local player's alone when
//   there is one, every player's for a spectator. They are drawn over the
//   map, not sorted with the creatures [A].
// - A click on one of his markers selects it; its window (bottom right, like
//   a waiting site's) offers Remove marker (Command_Cancel_Road, command 48)
//   [A: the original's window was not read; the button reuses Burn house's
//   sprite 144].

ROAD_MENU_ROW_NAME :: "Build road"
ROAD_MARKER_ELEMENT :: "build_road_player01"
ROAD_PREVIEW_ELEMENT :: "build_road_grey"
// The texture cache's key range for markers in a faction colour.
ROAD_MARKER_TEXTURE_BASE :: 4 << 20

Road_Tool :: struct {
	active:    bool,
	has_start: bool,
	start:     [2]int,
	// The preview: the cells the order would mark, for the end cell `hover`
	// with `orders` of his orders standing (searched again when either changes).
	has_preview: bool,
	hover:       [2]int,
	orders:      int,
	preview:     [dynamic][2]int,
	search:      Path_Search,
	path:        [dynamic]Path_Cell,
	// The selected marker's cell (a click on one of his markers).
	has_marker: bool,
	marker:     [2]int,
}

destroy_road_tool :: proc(tool: ^Road_Tool) {
	delete(tool.preview)
	delete(tool.path)
	destroy_path_search(&tool.search)
	tool^ = Road_Tool{}
}

// road_tool_economy is the running economy and the local player; false for a
// spectator or without one.
road_tool_economy :: proc(viewer: ^Viewer) -> (economy: ^Economy, player: int, ok: bool) {
	jobs := &viewer.jobs
	player = viewer_local_player(viewer)
	if !jobs.economy.active || !jobs.economy.economy.has_world || player < 0 || player >= MAX_JOB_PLAYERS { return nil, player, false }
	return &jobs.economy.economy, player, true
}

// road_tool_start begins planning a road.
road_tool_start :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	if _, _, ok := road_tool_economy(viewer); !ok { job_notice(jobs, "Nothing can be built now"); return }
	tool := &jobs.road
	tool.active, tool.has_start, tool.has_preview, tool.has_marker = true, false, false, false
	jobs.build.open, jobs.build.placing, jobs.build.has_waiting = false, false, false
	jobs.picking = .None
	job_notice(jobs, "Build road: click where it starts")
}

road_tool_stop :: proc(jobs: ^Job_View) {
	jobs.road.active, jobs.road.has_start, jobs.road.has_preview = false, false, false
}

// road_tool_click is the left click while planning: the start, then the end,
// which sends the order.
road_tool_click :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) {
	jobs := &viewer.jobs
	tool := &jobs.road
	economy, player, ok := road_tool_economy(viewer)
	if !ok { road_tool_stop(jobs); return }
	x, y := build_cell_at(viewer, pointer, window_width, window_height)
	if !walk_grid_inside(&economy.grid, x, y) { job_notice(jobs, "Build road: %v", Command_Refusal.Off_Map); return }
	if !tool.has_start {
		tool.has_start, tool.start, tool.has_preview = true, {x, y}, false
		job_notice(jobs, "Build road: click where it ends")
		return
	}
	before := economy.road_counts[player]
	done, reason := viewer_player_command(viewer, player, Command_Plan_Road{x0 = tool.start[0], y0 = tool.start[1], x1 = x, y1 = y})
	if done {
		road_tool_stop(jobs)
		job_notice(jobs, "Road: %d markers", economy.road_counts[player] - before)
		return
	}
	if reason == .No_Road_Cell && economy.road_counts[player] >= ROAD_ORDER_CAP {
		// The manual's "the number of markers is limited".
		job_notice(jobs, "Too many markers: wait until part of the road is built")
	} else {
		job_notice(jobs, "Cannot build a road here: %v", reason)
	}
}

// road_tool_update_preview searches the preview again when the end cell under
// the pointer or his order count changed.
road_tool_update_preview :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	tool := &jobs.road
	if !tool.active || !tool.has_start { tool.has_preview = false; return }
	economy, player, ok := road_tool_economy(viewer)
	if !ok { tool.has_preview = false; return }
	x, y := build_cell_at(viewer, jobs.last_pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
	if !walk_grid_inside(&economy.grid, x, y) { x, y = tool.start[0], tool.start[1] }
	orders := economy.road_counts[player]
	if tool.has_preview && tool.hover == {x, y} && tool.orders == orders { return }
	economy_road_line(economy, &tool.search, &tool.path, player, tool.start[0], tool.start[1], x, y, &tool.preview)
	tool.has_preview, tool.hover, tool.orders = true, {x, y}, orders
}

// road_marker_draw draws a marker element at a cell; colour -2 draws the
// element in its own remap (the grey preview).
@(private = "file")
road_marker_draw :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, element, x, y, colour: int) {
	entry := &view.landscape.elements[element]
	texture, ok := 0, false
	if colour == -2 {
		texture, ok = landscape_texture(view, assets, element, entry.first_bob, false)
	} else {
		texture, ok = house_sign_texture(view, assets, element, entry.first_bob, colour, ROAD_MARKER_TEXTURE_BASE)
	}
	if !ok { return }
	centre, _ := map_ground_tile(view, camera, x, y)
	draw_sprite_entry(view, &view.textures[texture], centre, camera.zoom, rl.WHITE)
}

// draw_road_markers draws the road orders' markers and, while planning, the
// grey preview, in the mission layer.
draw_road_markers :: proc(viewer: ^Viewer, camera: ^Map_Camera) {
	jobs := &viewer.jobs
	view := &viewer.map_view
	if !jobs.economy.active { return }
	economy := &jobs.economy.economy
	local := viewer_local_player(viewer)
	if marker, found := find_landscape(&view.landscape, ROAD_MARKER_ELEMENT); found && view.landscape.elements[marker].has_graphics {
		for order in economy.road_orders {
			if local >= 0 && local < MAX_JOB_PLAYERS && order.player != local { continue }
			road_marker_draw(view, &viewer.assets, camera, marker, order.x, order.y, player_colour(view.player_colors, order.player))
		}
	}
	road_tool_update_preview(viewer)
	if !jobs.road.has_preview { return }
	if grey, found := find_landscape(&view.landscape, ROAD_PREVIEW_ELEMENT); found && view.landscape.elements[grey].has_graphics {
		for c in jobs.road.preview { road_marker_draw(view, &viewer.assets, camera, grey, c[0], c[1], -2) }
	}
	if jobs.road.has_marker {
		draw_build_grid_tile(view, camera, jobs.road.marker[0], jobs.road.marker[1], rl.Color{0, 0, 0, 0}, BUILD_WAIT_SELECTED_EDGE)
	}
}

// road_marker_select_at selects the local player's marker on the cell under
// the window pointer, or clears that selection; true when one was selected.
road_marker_select_at :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) -> bool {
	tool := &viewer.jobs.road
	tool.has_marker = false
	economy, player, ok := road_tool_economy(viewer)
	if !ok { return false }
	x, y := build_cell_at(viewer, pointer, window_width, window_height)
	order := economy_road_order(economy, x, y)
	if order < 0 || economy.road_orders[order].player != player { return false }
	tool.has_marker, tool.marker = true, {x, y}
	return true
}

// road_marker_selected: the selected marker, if it still stands.
road_marker_selected :: proc(viewer: ^Viewer) -> bool {
	tool := &viewer.jobs.road
	if !tool.has_marker { return false }
	economy, player, ok := road_tool_economy(viewer)
	order := ok ? economy_road_order(economy, tool.marker[0], tool.marker[1]) : -1
	if order < 0 || economy.road_orders[order].player != player { tool.has_marker = false }
	return tool.has_marker
}

// The marker window shares the waiting site's frame and places.
road_marker_window_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, screen_width, screen_height: i32) -> bool {
	jobs := &viewer.jobs
	if !road_marker_selected(viewer) { return false }
	scale := ingame_gui_scale(screen_height)
	origin := waiting_window_origin(screen_width, screen_height, scale)
	position := pointer.position
	if !panel_hit(origin, scale, 0, 0, WAITING_WINDOW_W, WAITING_WINDOW_H, position) { return false }
	if !pointer.left_pressed { return true }
	b := WAITING_CLOSE
	if panel_hit(origin, scale, b[0], b[1], b[2], b[3], position) { jobs.road.has_marker = false; return true }
	b = WAITING_BURN
	if panel_hit(origin, scale, b[0], b[1], b[2], b[3], position) {
		m := jobs.road.marker
		done, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Cancel_Road{x = m[0], y = m[1]})
		if done {
			jobs.road.has_marker = false
			job_notice(jobs, "Marker removed")
		} else {
			job_notice(jobs, "Cannot remove the marker: %v", reason)
		}
	}
	return true
}

draw_road_marker_window :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	if !road_marker_selected(viewer) { return }
	gui := &jobs.gui
	assets := &viewer.assets
	scale := ingame_gui_scale(screen_height)
	origin := waiting_window_origin(screen_width, screen_height, scale)
	pointer := jobs.last_pointer
	draw_ingame_rect(origin, 0, 0, WAITING_WINDOW_W, WAITING_WINDOW_H, scale, rl.Color{20, 16, 10, 220})
	draw_ingame_outline(origin, 0, 0, WAITING_WINDOW_W, WAITING_WINDOW_H, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX])
	_ = draw_ingame_text(gui, .Medium, .White, origin, 10, 10, "Road marker", scale)
	_ = draw_ingame_text(gui, .Small, .Gold, origin, 10, 26, "A builder paves it with stone", scale)
	b := WAITING_CLOSE
	draw_ingame_button(gui, assets, 122, origin, b[0], b[1], b[2], b[3], scale, .Small, button_state(jobs, panel_hit(origin, scale, b[0], b[1], b[2], b[3], pointer)))
	b = WAITING_BURN
	draw_ingame_button(gui, assets, 144, origin, b[0], b[1], b[2], b[3], scale, .Small, button_state(jobs, panel_hit(origin, scale, b[0], b[1], b[2], b[3], pointer)))
	_ = draw_ingame_text(gui, .Small, .White, origin, b[0] + b[2] + 6, b[1] + 5, "Remove marker", scale)
}

// draw_road_tool_hint is the line under the pointer while planning.
draw_road_tool_hint :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	tool := &jobs.road
	if !tool.active { return }
	gui := &jobs.gui
	scale := ingame_gui_scale(screen_height)
	pointer := jobs.last_pointer
	text := "Build road: click where it starts"
	if tool.has_start {
		count := tool.has_preview ? len(tool.preview) : 0
		text = count > 0 ? fmt.tprintf("Build road: %d markers", count) : "Build road: no marker can go here"
		if economy, player, ok := road_tool_economy(viewer); ok && economy.road_counts[player] >= ROAD_ORDER_CAP {
			text = "Build road: too many markers"
		}
	}
	width := ingame_text_width(gui, .Medium, text)
	s := f32(scale)
	origin := rl.Vector2{pointer.x - f32(3 + width / 2) * s, pointer.y + 25 * s}
	origin.x = clamp(origin.x, 0, max(f32(screen_width) - f32(width + 6) * s, 0))
	origin.y = clamp(origin.y, -18 * s, max(f32(screen_height) - 34 * s, -18 * s))
	draw_ingame_rect(origin, 0, 18, width + 6, 16, scale, rl.Color{0, 0, 0, 160})
	_ = draw_ingame_text(gui, .Medium, .White, origin, 3, 20, text, scale)
}
