package cultures

import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

// raylib's built-in font is a 10-pixel bitmap font, so only multiples of ten
// keep its glyphs pixel-aligned. The viewer chrome uses exactly these sizes.
HUD_TEXT_SIZE :: 20
HUD_TITLE_SIZE :: 30

Viewer_Mode :: enum { Map, Sprites, GUI, Game }

// The declared game resolution; the window shows this 4:3 area scaled to fit.
GAME_VIEW_WIDTH :: 800
GAME_VIEW_HEIGHT :: 600
Viewer_Smoke_Mode :: enum { None, Map, Sprites, GUI, Menus, Game }

// ORDER_CLICK_SLOP is how far, in window pixels, the pointer may move between a
// right-button press and its release for the press to count as a click (a walk
// order) rather than a drag (a pan) [A].
ORDER_CLICK_SLOP :: f32(4)

Viewer :: struct {
	assets: Render_Assets,
	mode: Viewer_Mode,
	maps: [dynamic]string,
	map_index: int,
	map_view: Map_View,
	map_loaded: bool,
	camera: Map_Camera,
	sprites: Sprite_View,
	sprites_loaded: bool,
	gui: Gui_View,
	gui_loaded: bool,
	// Pointer-driven bitmap-button hover is presentation only; smoke captures
	// disable it so each screen stays in its recorded normal state.
	gui_hover_enabled: bool,
	// Fixed pointer position, forced artwork state and screen filter for
	// reproducible GUI parity captures (see Gui_Focus).
	gui_focus: Gui_Focus,
	// Minimal game session: the mission started from the menus, its declared map
	// path and the last notice shown over it.
	quit_requested: bool,
	// Startup extraction: every visual library is decoded into the installation cache
	// before the menus appear, so no mission has to pay for it later.
	extract_entries: []int,
	extracting:      bool,
	extract_index:   int,
	// A started mission parses its creature animations in small batches so the window
	// keeps drawing a progress line instead of freezing for the whole load.
	loading:       bool,
	loading_phase: int,
	loading_index: int,
	load_batch:    int,
	loading_frames: int,
	loading_element: int,
	pending_map:   string,
	game_layer: rl.RenderTexture,
	frame_layer: rl.RenderTexture,
	game_map: string,
	// selected_creature indexes mission_creature_draws, selected_house
	// map_view.mission_houses; -1 means none. At most one of them is set
	// (viewer_select_creature, viewer_select_house).
	selected_creature: int,
	selected_house:    int,
	// The started mission's job session and its panels (viewer_jobs.odin).
	jobs: Job_View,
	// Every running walk order, one per creature draw (viewer_order_move_draw).
	// An entry stays after its walk ends (active false, arrived set) and is
	// reused by the creature's next order.
	moves: [dynamic]Mission_Move,
	// No player is the human: the autoplay harness gives every faction to a
	// computer player, so no player gets the local player's starting attitudes
	// or notices (viewer_local_player).
	no_local_player: bool,
	// The player the human plays when there is one (viewer_local_player): the
	// lobby's Human slot, LOCAL_PLAYER (0) otherwise.
	local_player: int,
	// The player selection screen (viewer_lobby.odin) and what its Start gave
	// the running mission: the players a computer plays, their computer
	// players, live once the mission has loaded, and the steps since it began.
	lobby:          Lobby,
	computer_slots: [MAX_JOB_PLAYERS]bool,
	computers:      [MAX_JOB_PLAYERS]Computer_Player,
	computers_live: bool,
	computer_steps: int,
	computer_view:  Player_View,
	// The fixed-step clock of the running mission (sim_clock.odin); sim_running is
	// set while it runs, so entering a mission starts it empty.
	sim:         Sim_Clock,
	sim_running: bool,
	// The game-state API (--api PORT, game_api.odin); inactive without it.
	api:         Game_Api,
	// --truce-soldiers N: every game's truce lasts until a player has N
	// living soldiers, over combat.yaml's peace_soldiers; 0 keeps the file's.
	truce_soldiers: int,
	// A right-button press that may still become a walk order: it does when the
	// button comes up near order_press, and is dropped once the pointer drags.
	order_press:   rl.Vector2,
	order_pending: bool,
	// A right-button press on the settler window's live view: its release
	// there opens his command ring (the user's rule).
	view_ring_pending: bool,
	// A right-drag that started over the map pans it.
	pan_active:    bool,
	// G toggles the houses' ground overlay: footprint, clear ring and door.
	show_ground:   bool,
	// The HUD panels hidden by their toggles (viewer_hud.odin); all but
	// HUD_HIDDEN_AT_START shown by default.
	hud_hidden:    bit_set[Hud_Panel],
	hud_goods:     Hud_Goods_Scroll,
	people:        People_List,
	minimap:       Minimap,
	// Decided once the players left are all allies (victory.odin).
	victory:       Victory,
	// No game time passes: set by the win (victory.odin); Space or Pause
	// toggles it, so the game runs on after a win.
	paused:        bool,
	game_notice: string,
	game_notice_until: f64,
	screenshot_message_until: f64,
}

// viewer_select_gui_screen selects the first screen whose name contains the
// filter, case-insensitively, and reports whether it found one.
viewer_select_gui_screen :: proc(viewer: ^Viewer, filter: string) -> bool {
	if viewer == nil || !viewer.gui_loaded || filter == "" { return false }
	for screen, i in viewer.gui.screens {
		if screen < 0 || screen >= len(viewer.gui.gui.definition.sections) { continue }
		name, found := section_name(&viewer.gui.gui.definition.sections[screen])
		if !found { continue }
		if gui_name_matches(name, filter) {
			viewer.gui.selected = i
			return true
		}
	}
	// A screen outside the focused set is still reachable by name: switch to the
	// full inspector and select it there.
	if viewer.gui.focused {
		for screen, i in viewer.gui.all_screens {
			if screen < 0 || screen >= len(viewer.gui.gui.definition.sections) { continue }
			name, found := section_name(&viewer.gui.gui.definition.sections[screen])
			if !found { continue }
			if gui_name_matches(name, filter) {
				_ = gui_apply_screen_set(&viewer.gui, false)
				viewer.gui.selected = i
				return true
			}
		}
	}
	fmt.eprintfln("No GUI screen name contains %q", filter)
	return false
}

// gui_name_matches is a case-insensitive substring test used by --gui-screen.
// gui_name_matches compares a declared screen name with a user filter, ignoring
// case and the separators that differ between the menu labels and the declared
// names ("Single Player" selects "Singleplayer Screen").
gui_name_key :: proc(text: string, allocator := context.temp_allocator) -> string {
	buffer := make([dynamic]u8, 0, len(text), allocator)
	for index in 0 ..< len(text) {
		value := text[index]
		if value == u8(32) || value == u8(45) || value == u8(95) { continue }
		append(&buffer, value >= u8(65) && value <= u8(90) ? value + 32 : value)
	}
	return string(buffer[:])
}

gui_name_matches :: proc(name, filter: string) -> bool {
	if filter == "" { return false }
	return strings.contains(gui_name_key(name), gui_name_key(filter))
}

// aspect_fit_rect fits a content rectangle into a window, letterboxing only when the
// aspect ratios differ.
aspect_fit_rect :: proc(window_width, window_height, content_width, content_height: int) -> rl.Rectangle {
	if content_width <= 0 || content_height <= 0 { return {} }
	scale := min(f32(window_width) / f32(content_width), f32(window_height) / f32(content_height))
	width := f32(content_width) * scale
	height := f32(content_height) * scale
	return rl.Rectangle{(f32(window_width) - width) / 2, (f32(window_height) - height) / 2, width, height}
}

// center_window_on_second_monitor places the window in the middle of monitor 1, the display
// after the primary one, or of monitor 0 when there is only one.
center_window_on_second_monitor :: proc(width, height: i32) {
	monitor: i32 = rl.GetMonitorCount() > 1 ? 1 : 0
	monitor_width := rl.GetMonitorWidth(monitor)
	monitor_height := rl.GetMonitorHeight(monitor)
	if monitor_width <= 0 || monitor_height <= 0 { return }
	origin := rl.GetMonitorPosition(monitor)
	rl.SetWindowPosition(
		i32(origin.x) + (monitor_width - width) / 2,
		i32(origin.y) + (monitor_height - height) / 2,
	)
}

// aspect_cover_rect scales content so it fills the whole window, cropping the overflow
// instead of leaving bars. The mission presentation uses this: bars read as part of the
// game, and cropping keeps the authored pixel scale instead of stretching it.
aspect_cover_rect :: proc(window_width, window_height, content_width, content_height: int) -> rl.Rectangle {
	if content_width <= 0 || content_height <= 0 { return {} }
	scale := max(f32(window_width) / f32(content_width), f32(window_height) / f32(content_height))
	width := f32(content_width) * scale
	height := f32(content_height) * scale
	return rl.Rectangle{(f32(window_width) - width) / 2, (f32(window_height) - height) / 2, width, height}
}

// game_visible_layer is the part of the mission layer (content_width x
// content_height) that the window shows once aspect_cover_rect has scaled the
// layer to cover it, in layer coordinates.
game_visible_layer :: proc(window_width, window_height, content_width, content_height: int) -> rl.Rectangle {
	fit := aspect_cover_rect(window_width, window_height, content_width, content_height)
	if fit.width <= 0 || fit.height <= 0 { return rl.Rectangle{0, 0, f32(content_width), f32(content_height)} }
	scale := fit.width / f32(content_width)
	return rl.Rectangle{-fit.x / scale, -fit.y / scale, f32(window_width) / scale, f32(window_height) / scale}
}

// game_layer_scale is how many window pixels one pixel of the declared game view
// covers once the view is fitted to the window (aspect_cover_rect).
game_layer_scale :: proc(fit: rl.Rectangle, view_width: int) -> f32 {
	if fit.width <= 0 || view_width <= 0 { return 1 }
	return fit.width / f32(view_width)
}

// scaled_map_camera is the camera that draws the view `scale` times larger: a
// point the camera puts at p (map_screen_point) lands at p * scale. The view
// offset MAP_VIEW_OFFSET_Y is added after the zoom, so its growth goes into y.
scaled_map_camera :: proc(camera: Map_Camera, scale: f32) -> Map_Camera {
	return Map_Camera{
		x    = camera.x * scale,
		y    = camera.y * scale + f32(MAP_VIEW_OFFSET_Y) * (scale - 1),
		zoom = camera.zoom * scale,
	}
}

// draw_game_layer draws the session's world into viewer.game_layer and returns
// where the window shows it (`fit`) and the layer's source rectangle. The
// session frames the declared 800x600 view (camera, picking and culling work in
// its coordinates) but draws it at the size the window shows it, so the sprites
// are scaled once, by the camera zoom times the window's scale, instead of
// drawn at 800x600 and stretched again; sharp bilinear sampling keeps the art
// pixels even at any zoom (render_sharp.odin).
// draw_game_notices: the peace treaty's time left at the top of the screen
// while it holds (the user's rule), and the last notice under it for its
// three seconds.
draw_game_notices :: proc(viewer: ^Viewer) {
	width := rl.GetScreenWidth()
	y := i32(12)
	// A decided game (victory.odin): its winners, for good, above the rest.
	if viewer.victory.over {
		text := fmt.ctprintf("%s", victory_text(viewer))
		rl.DrawText(text, (width - rl.MeasureText(text, HUD_TEXT_SIZE)) / 2, y, HUD_TEXT_SIZE, rl.GOLD)
		y += HUD_TEXT_SIZE + 6
	}
	if viewer.paused {
		text := cstring("Paused - Space to continue")
		rl.DrawText(text, (width - rl.MeasureText(text, HUD_TEXT_SIZE)) / 2, y, HUD_TEXT_SIZE, rl.RAYWHITE)
		y += HUD_TEXT_SIZE + 6
	}
	combat := &viewer.jobs.combat
	if combat.active && combat_peace(&combat.state, &combat.config.rules) {
		text := viewer_peace_text(combat, "Peace treaty  ")
		rl.DrawText(text, (width - rl.MeasureText(text, HUD_TEXT_SIZE)) / 2, y, HUD_TEXT_SIZE, rl.RAYWHITE)
		y += HUD_TEXT_SIZE + 6
	}
	if viewer.game_notice != "" && rl.GetTime() < viewer.game_notice_until {
		text := fmt.ctprintf("%s", viewer.game_notice)
		rl.DrawText(text, (width - rl.MeasureText(text, HUD_TEXT_SIZE)) / 2, y, HUD_TEXT_SIZE, rl.ORANGE)
	}
}

draw_game_layer :: proc(viewer: ^Viewer, game_time: f64) -> (fit, source: rl.Rectangle) {
	view_width, view_height := game_view_size(viewer)
	fit = aspect_cover_rect(int(rl.GetScreenWidth()), int(rl.GetScreenHeight()), view_width, view_height)
	layer_scale := game_layer_scale(fit, view_width)
	layer_width, layer_height := int(math.round(f32(view_width) * layer_scale)), int(math.round(f32(view_height) * layer_scale))
	if viewer.game_layer.id == 0 || viewer.game_layer.texture.width != i32(layer_width) || viewer.game_layer.texture.height != i32(layer_height) {
		if viewer.game_layer.id != 0 { rl.UnloadRenderTexture(viewer.game_layer) }
		viewer.game_layer = rl.LoadRenderTexture(i32(layer_width), i32(layer_height))
		rl.SetTextureFilter(viewer.game_layer.texture, .BILINEAR)
	}
	draw_camera := scaled_map_camera(viewer.camera, layer_scale)
	rl.BeginTextureMode(viewer.game_layer)
	rl.ClearBackground(rl.Color{12, 16, 18, 255})
	// Cull to the part of the layer the window shows, with two layer pixels of
	// slack, not to the window: the window may cut off part of the layer.
	visible := viewer_camera_view(viewer)
	map_cull_rect = rl.Rectangle{visible.x * layer_scale - 2, visible.y * layer_scale - 2, visible.width * layer_scale + 4, visible.height * layer_scale + 4}
	sharp := pixel_art_begin()
	draw_map_terrain(&viewer.map_view, &viewer.assets, &draw_camera)
	draw_map_world(&viewer.map_view, &viewer.assets, &draw_camera, game_time)
	draw_arrows(viewer, &draw_camera)
	pixel_art_end(sharp)
	map_cull_rect = {}
	if viewer.show_ground {
		draw_unbuildable_ground(viewer, &draw_camera, layer_width, layer_height)
		draw_house_ground(&viewer.map_view, &draw_camera, layer_width, layer_height)
	}
	draw_selected_work_area(viewer, &draw_camera)
	draw_clearings(viewer, &draw_camera)
	draw_road_markers(viewer, &draw_camera)
	draw_build_preview(viewer, &draw_camera)
	// Flush raylib's queued sprite geometry into the mission layer before it is
	// unbound; otherwise those draws land on the window at the wrong scale.
	rlgl.DrawRenderBatchActive()
	rl.EndTextureMode()
	return fit, rl.Rectangle{0, 0, f32(layer_width), -f32(layer_height)}
}

// viewer_camera_view is the area the camera's view shows, in the coordinates of
// map_screen_point: the window in the inspector modes, and in the game session
// the part of the mission layer that the window does not cut off.
viewer_camera_view :: proc(viewer: ^Viewer) -> rl.Rectangle {
	width, height := int(rl.GetScreenWidth()), int(rl.GetScreenHeight())
	if viewer.mode != .Game { return rl.Rectangle{0, 0, f32(width), f32(height)} }
	view_width, view_height := game_view_size(viewer)
	return game_visible_layer(width, height, view_width, view_height)
}

// game_view_size is the declared game resolution from the GUI data, with the
// startup default only until the declaration is loaded.
game_view_size :: proc(viewer: ^Viewer) -> (width, height: int) {
	if viewer.gui_loaded && viewer.gui.screen_width > 0 && viewer.gui.screen_height > 0 {
		return int(viewer.gui.screen_width), int(viewer.gui.screen_height)
	}
	return GAME_VIEW_WIDTH, GAME_VIEW_HEIGHT
}

// viewer_center_map centres the camera for the current window, or in the game
// session for its mission layer, which the window shows centred.
viewer_center_map :: proc(viewer: ^Viewer) {
	if viewer.mode == .Game {
		view_width, view_height := game_view_size(viewer)
		viewer_center_map_viewport(viewer, view_width, view_height)
		return
	}
	viewer_center_map_viewport(viewer, int(rl.GetScreenWidth()), int(rl.GetScreenHeight()))
}


// viewer_center_map_viewport centres the camera for an explicit viewport, so the
// game session can render into its own 800x600 target regardless of window size.
viewer_center_map_viewport :: proc(viewer: ^Viewer, viewport_width, viewport_height: int) {
	viewer.camera.zoom = 0.75
	// A mission script's StartPos is the settlement the game opens on, so prefer
	// it over the geometric map centre.
	if viewer.map_view.has_mission && viewer.map_view.mission.has_start_position {
		start := map_cell_world(&viewer.map_view, viewer.map_view.mission.start_x, viewer.map_view.mission.start_y)
		viewer.camera.zoom = 1.0
		viewer.camera.x = f32(viewport_width) / 2 - f32(start.x) * viewer.camera.zoom
		viewer.camera.y = f32(viewport_height) / 2 - f32(start.y) * viewer.camera.zoom
		return
	}
	// The map has width/2 and depth/2 diamond cells. At the original's in-game
	// projection (TERRAIN_HALF_WIDTH/HEIGHT) cell vertices advance two
	// half-width/half-height units; raw map dimensions
	// therefore map to the same full extents used by terrain_vertex_position.
	center_x := f32(viewer.map_view.parsed.width) * MAP_HALF_WIDTH / 2
	center_y := f32(viewer.map_view.parsed.depth) * MAP_HALF_HEIGHT / 2
	viewer.camera.x = f32(rl.GetScreenWidth()) / 2 - center_x * viewer.camera.zoom
	viewer.camera.y = (f32(rl.GetScreenHeight()) + 120) / 2 - center_y * viewer.camera.zoom
}

// viewer_path_key lowercases a path and makes its separators uniform, so
// "data_m/i_001.map" and "data_m\i_001.map" compare equal.
viewer_path_key :: proc(path: string, allocator := context.temp_allocator) -> string {
	buffer := make([dynamic]u8, 0, len(path), allocator)
	for index in 0 ..< len(path) {
		value := path[index]
		if value == u8(47) { value = u8(92) }
		if value >= u8(65) && value <= u8(90) { value += 32 }
		append(&buffer, value)
	}
	return string(buffer[:])
}

// viewer_load_creature_batch parses a few creature animations and enters the session
// once every creature sprite is ready.
// viewer_loading_progress is the fraction of the mission load completed: the map
// parse, then the landscape sprites, then the creature animations.
viewer_loading_progress :: proc(viewer: ^Viewer) -> f32 {
	if !viewer.loading { return 1 }
	if viewer.loading_phase == 0 { return 0.02 }
	elements := max(1, len(viewer.map_view.used_elements))
	creatures := max(1, len(viewer.map_view.mission_creature_draws))
	element_fraction := min(f32(viewer.loading_element) / f32(elements), 1)
	creature_fraction := min(f32(viewer.loading_index) / f32(creatures), 1)
	return clamp(0.02 + 0.68 * element_fraction + 0.30 * creature_fraction, 0, 1)
}

// draw_loading_screen fills the window while a started mission is being prepared.
draw_loading_screen :: proc(viewer: ^Viewer) {
	width := f32(rl.GetScreenWidth())
	height := f32(rl.GetScreenHeight())
	rl.ClearBackground(rl.Color{12, 16, 18, 255})

	name := viewer.game_map
	if at := strings.last_index_byte(name, '/'); at >= 0 { name = name[at + 1:] }
	title := fmt.ctprintf("Loading %s", name)
	title_width := rl.MeasureText(title, HUD_TITLE_SIZE)
	rl.DrawText(title, i32((width - f32(title_width)) / 2), i32(height * 0.42), HUD_TITLE_SIZE, rl.RAYWHITE)

	progress := viewer_loading_progress(viewer)
	bar_width := f32(min(width * 0.5, 420))
	bar_x := (width - bar_width) / 2
	bar_y := height * 0.52
	rl.DrawRectangleRec(rl.Rectangle{bar_x - 2, bar_y - 2, bar_width + 4, 22}, rl.Color{60, 70, 80, 255})
	rl.DrawRectangleRec(rl.Rectangle{bar_x, bar_y, bar_width * progress, 18}, rl.Color{170, 130, 60, 255})
	percent := fmt.ctprintf("%d%%", int(progress * 100))
	percent_width := rl.MeasureText(percent, HUD_TEXT_SIZE)
	rl.DrawText(percent, i32((width - f32(percent_width)) / 2), i32(bar_y + 34), HUD_TEXT_SIZE, rl.LIGHTGRAY)
}

// viewer_begin_extraction lists the visual libraries that are not extracted yet.
viewer_begin_extraction :: proc(viewer: ^Viewer, allocator := context.allocator) {
	missing := make([dynamic]int, 0, 64, allocator)
	for entry, index in viewer.assets.visuals.entries {
		if !extension_is(entry.name, ".bmd") { continue }
		bytes := viewer.assets.visuals.data[int(entry.offset):int(entry.offset) + int(entry.size)]
		if cache_has_library(viewer.assets.cache_root, entry.name, bytes) { continue }
		append(&missing, index)
	}
	viewer.extract_entries = missing[:]
	viewer.extracting = len(missing) > 0
	viewer.extract_index = 0
}

// viewer_extract_batch decodes and writes a few libraries, staying inside a small time
// budget so the window keeps redrawing its progress line.
viewer_extract_batch :: proc(viewer: ^Viewer, budget_seconds: f64 = 0.05) {
	if !viewer.extracting { return }
	start := rl.GetTime()
	for viewer.extract_index < len(viewer.extract_entries) {
		index := viewer.extract_entries[viewer.extract_index]
		entry := viewer.assets.visuals.entries[index]
		bytes := viewer.assets.visuals.data[int(entry.offset):int(entry.offset) + int(entry.size)]
		if !cache_has_library(viewer.assets.cache_root, entry.name, bytes) {
			if library, decode_error := parse_bmd(bytes); decode_error == .None {
				_ = cache_write_library(viewer.assets.cache_root, entry.name, bytes, &library)
				destroy_bmd(&library)
			}
		}
		viewer.extract_index += 1
		if rl.GetTime() - start >= budget_seconds { break }
	}
	if viewer.extract_index >= len(viewer.extract_entries) { viewer.extracting = false }
}

viewer_load_creature_batch :: proc(viewer: ^Viewer, batch := 2) {
	viewer.loading_frames += 1
	if viewer.loading_phase == 0 {
		// Parse the map into the session view; this is the expensive decode, and it
		// happens while the loading line is already drawn.
		viewer_reload_map(viewer)
		view_width, view_height := game_view_size(viewer)
		viewer_center_map_viewport(viewer, view_width, view_height)
		viewer.loading_phase = 1
		return
	}
	// Landscape sprites are uploaded up front too: otherwise the first pan that reveals
	// a new element pays for its texture in the middle of a frame.
	if viewer.loading_element < len(viewer.map_view.used_elements) {
		start_element := rl.GetTime()
		for viewer.loading_element < len(viewer.map_view.used_elements) {
			index := viewer.map_view.used_elements[viewer.loading_element]
			element := &viewer.map_view.landscape.elements[index]
			if element.has_graphics {
				// Every animation frame is uploaded here: uploading them lazily made the
				// first frame after each 71 ms tick pay for dozens of textures at once,
				// which is what dropped the frame rate during play.
				frames := clamp(element.elements, 1, 32)
				for frame in 0 ..< frames {
					_, _ = landscape_texture(&viewer.map_view, &viewer.assets, index, element.first_bob + frame, false)
				}
				shadow_sprites := landscape_shadow_sprites(&viewer.map_view, &viewer.assets, index)
				if landscape_shadow_fits(element, shadow_sprites) {
					shadow_frames := clamp(element.elements, 1, 32)
					for frame in 0 ..< shadow_frames {
						_, _ = landscape_texture(&viewer.map_view, &viewer.assets, index, frame, true)
					}
				}
			}
			// Fence rails draw from a texel packed beside the posts.
			if element.mode == LANDSCAPE_MODE_FENCE { _, _ = fence_rail_texture(&viewer.map_view) }
			viewer.loading_element += 1
			if rl.GetTime() - start_element >= 0.03 { return }
		}
		return
	}
	start := rl.GetTime()
	total := len(viewer.map_view.mission_creature_draws)
	for _ in 0 ..< batch {
		if viewer.loading_index >= total {
			// Everything the session draws is packed by now, so the pages can drop their
			// CPU copies; later sprites open fresh pages as needed.
			map_sprite_pages_seal(&viewer.map_view)
			viewer.loading = false
			viewer.mode = .Game
			begin_viewer_jobs(viewer)
			// The lobby's Computer slots get their computer players now that the
			// session exists (none for a start without the lobby).
			viewer_begin_computers(viewer)
			return
		}
		index := viewer.loading_index
		draw := viewer.map_view.mission_creature_draws[index]
		// Only the first creature of an animation pays the library parse; the others
		// reuse the parsed library and its textures.
		already_loaded := false
		for earlier in 0 ..< index {
			if viewer.map_view.mission_creature_draws[earlier].animation == draw.animation {
				already_loaded = true
				break
			}
		}
		if !already_loaded {
			if creature_shadow_available(&viewer.map_view, &viewer.assets, index) {
				_, _ = creature_texture(&viewer.map_view, &viewer.assets, index, draw.frame, true)
			}
			_, _ = creature_texture(&viewer.map_view, &viewer.assets, index, draw.frame, false)
		}
		// Heads and caps differ per person, so each draw packs its own.
		_, _ = creature_overlay_texture(&viewer.map_view, &viewer.assets, index, draw.frame, MAP_LAYER_HEAD)
		_, _ = creature_overlay_texture(&viewer.map_view, &viewer.assets, index, draw.frame, MAP_LAYER_CAP)
		viewer.loading_index += 1
	}
	// Warm caches finish whole missions in one batch; a cold one stays responsive by
	// shrinking back to single libraries.
	elapsed := rl.GetTime() - start
	if elapsed < 0.008 {
		viewer.load_batch = min(viewer.load_batch * 2, 128)
	} else if elapsed > 0.04 {
		viewer.load_batch = 1
	}
}

// viewer_map_gpu_textures counts the textures a map view actually holds: the packer
// collapses thousands of sprites into a handful of pages, and creatures share index
// pages and one palette texture.
viewer_map_gpu_textures :: proc(view: ^Map_View) -> int {
	count := len(view.sprite_pages) + len(view.creature_sprites.pages)
	if view.creature_sprites.palettes.texture.id != 0 { count += 1 }
	for &entry in view.textures {
		if !entry.packed && entry.texture.id != 0 { count += 1 }
	}
	return count
}

// viewer_finish_loading drains the loading batches (used by deterministic runs).
viewer_finish_loading :: proc(viewer: ^Viewer) {
	for viewer.loading { viewer_load_creature_batch(viewer, 64) }
	map_sprite_pages_seal(&viewer.map_view)
}

// viewer_map_index resolves a declared map path to the loaded map list.
viewer_map_index :: proc(viewer: ^Viewer, map_name: string) -> int {
	wanted := viewer_path_key(map_name)
	for name, index in viewer.maps {
		if viewer_path_key(name) == wanted { return index }
	}
	return -1
}

// viewer_start_map loads a declared map and enters the game session.
viewer_start_map :: proc(viewer: ^Viewer, map_name: string) -> bool {
	index := viewer_map_index(viewer, map_name)
	if index < 0 {
		delete(viewer.game_notice)
		viewer.game_notice = fmt.aprintf("Map %s is not installed", map_name)
		viewer.game_notice_until = rl.GetTime() + 3
		return false
	}
	viewer.map_index = index
	// The map itself is parsed on the next frame, so the click returns immediately and
	// the loading line is already on screen while the parse and the animation batches
	// run.
	delete(viewer.game_map)
	viewer.game_map = strings.clone(map_name)
	viewer.selected_creature = -1
	viewer.selected_house = -1
	viewer.loading = true
	viewer.loading_phase = 0
	viewer.loading_index = 0
	viewer.load_batch = 1
	viewer.loading_frames = 0
	viewer.loading_element = 0
	return true
}

// viewer_start_selected_map starts the mission of the scenario row the menu
// shows at once, without the lobby: the human plays player 0 and no computer
// plays (viewer_reset_players).
viewer_start_selected_map :: proc(viewer: ^Viewer) -> bool {
	map_path, ok := viewer_selected_map_path(viewer)
	if !ok { return false }
	viewer_reset_players(viewer)
	return viewer_start_map(viewer, map_path)
}

viewer_reload_map :: proc(viewer: ^Viewer) {
	// The computer players' memory names the old mission's settlers and houses.
	viewer_end_computers(viewer)
	// The job session borrows the view's creature and house tables.
	end_viewer_jobs(viewer)
	// A walk order and a half-made right-click name draws of the old mission; left
	// alive, they would move a creature of the next one.
	viewer_clear_moves(viewer)
	viewer.order_pending = false
	// House indices belong to the old mission's house list.
	viewer.selected_house = -1
	if viewer.map_loaded {
		destroy_map_view(&viewer.map_view)
		viewer.map_loaded = false
	}
	if viewer.map_index < 0 || viewer.map_index >= len(viewer.maps) { return }
	viewer.map_view = load_map_view(&viewer.assets, viewer.maps[viewer.map_index])
	viewer.map_loaded = true
	viewer_center_map(viewer)
}

viewer_load_map_index :: proc(viewer: ^Viewer) -> int {
	preferred := "data_m/c1_01.map"
	fallback := -1
	for entry, i in viewer.assets.maps.entries {
		path := entry.name
		if !strings.has_suffix(strings.to_lower(path, context.temp_allocator), ".map") { continue }
		if entry.size < 4 { continue }
		bytes, found := archive_read(&viewer.assets.maps, path)
		if !found { continue }
		version := read_u16(bytes, 0)
		if version != 11 && version != 12 { continue }
		if fallback < 0 { fallback = len(viewer.maps) }
		append(&viewer.maps, path)
	}
	sort_campaign_maps(viewer.maps[:])
	for path, i in viewer.maps {
		if entry_name_equal(path, preferred) { return i }
	}
	return max(fallback, 0)
}

// Campaign missions (`c1_01` ... `c1_13`) come first in chapter/mission order,
// followed by the remaining map families in path order. The naming convention
// is the only ordering evidence available in the archive, so it is applied as
// an inspection convenience rather than as game data.
sort_campaign_maps :: proc(maps: []string) {
	for i in 1 ..< len(maps) {
		value := maps[i]
		value_rank, value_chapter, value_mission := campaign_map_key(value)
		j := i - 1
		for j >= 0 {
			rank, chapter, mission := campaign_map_key(maps[j])
			before := rank < value_rank ||
				(rank == value_rank && chapter < value_chapter) ||
				(rank == value_rank && chapter == value_chapter && mission <= value_mission)
			if before { break }
			maps[j + 1] = maps[j]
			j -= 1
		}
		maps[j + 1] = value
	}
}

campaign_map_key :: proc(path: string) -> (rank, chapter, mission: int) {
	name := path
	if index := strings.last_index_byte(name, '/'); index >= 0 { name = name[index + 1:] }
	if index := strings.last_index_byte(name, '\\'); index >= 0 { name = name[index + 1:] }
	// Only campaign naming carries an order worth honouring.
	if len(name) >= 5 && (name[0] == 'c' || name[0] == 'C') && name[2] == '_' {
		chapter, chapter_ok := map_number(name[1:2])
		mission, mission_ok := map_number(name[3:])
		if chapter_ok && mission_ok { return 0, chapter, mission }
	}
	return 1, 0, 0
}

map_number :: proc(text: string) -> (int, bool) {
	value := 0
	count := 0
	for i in 0 ..< len(text) {
		c := text[i]
		if c < '0' || c > '9' { break }
		if count >= 4 { return 0, false }
		value = value * 10 + int(c - '0')
		count += 1
	}
	return value, count > 0
}

// Filenames are the only mission labels the archive provides; no CIF carries a
// translated mission title for these maps. The caller supplies the buffer so
// the per-frame HUD does not allocate.
campaign_map_label :: proc(path: string, buffer: []u8) -> string {
	name := path
	if index := strings.last_index_byte(name, '/'); index >= 0 { name = name[index + 1:] }
	if index := strings.last_index_byte(name, '\\'); index >= 0 { name = name[index + 1:] }
	if len(name) >= 5 && (name[0] == 'c' || name[0] == 'C') && name[2] == '_' {
		chapter, chapter_ok := map_number(name[1:2])
		mission, mission_ok := map_number(name[3:])
		if chapter_ok && mission_ok {
			return fmt.bprintf(buffer, "Campaign %d - Mission %02d", chapter, mission)
		}
	}
	return name
}

viewer_set_mode :: proc(viewer: ^Viewer, mode: Viewer_Mode) {
	viewer.mode = mode
	switch mode {
	case .Map:
	case .Sprites:
		if !viewer.sprites_loaded {
			viewer.sprites = load_sprite_view(&viewer.assets)
			viewer.sprites_loaded = true
		}
	case .Game:
	case .GUI:
		if !viewer.gui_loaded {
			viewer.gui = load_gui_view(&viewer.assets)
			viewer.gui_loaded = true
			// Default presentation is the focused menus; --gui-all-screens keeps the
			// full inspector. A partially different installation falls back to every
			// screen with a diagnostic instead of showing an empty viewer.
			if !viewer.gui_focus.all_screens {
				if missing := gui_apply_screen_set(&viewer.gui, true); missing > 0 {
					fmt.eprintfln("FOCUSED MENUS: %d of %d screens missing; showing all GUI screens", missing, len(GUI_FOCUSED_SCREEN_NAMES))
					_ = gui_apply_screen_set(&viewer.gui, false)
				}
			}
			menu_flow_reset(&viewer.gui.menu_flow, MENU_MAIN_SCREEN)
		}
		// Deterministic smoke captures keep every control in its normal state
		// unless a fixed pointer position was requested.
		viewer.gui.pointer_enabled = viewer.gui_hover_enabled
		viewer.gui.pointer_down = viewer.gui_hover_enabled && rl.IsMouseButtonDown(.LEFT)
		if viewer.gui_focus.has_pointer {
			viewer.gui.pointer = viewer.gui_focus.pointer
			viewer.gui.pointer_enabled = true
			viewer.gui.pointer_down = false
			viewer.gui.pointer_fixed = true
		}
		if viewer.gui_focus.forced_state >= 0 {
			viewer.gui.control_state = viewer.gui_focus.forced_state
		}
	}
}

viewer_cycle_selection :: proc(viewer: ^Viewer, direction: int) {
	switch viewer.mode {
	case .Map:
		if len(viewer.maps) == 0 { return }
		viewer.map_index = (viewer.map_index + direction + len(viewer.maps)) % len(viewer.maps)
		viewer_reload_map(viewer)
	case .Sprites:
		sprite_change_animation(&viewer.sprites, &viewer.assets, direction)
	case .Game:
		// A running mission has no sibling sessions to cycle through yet.
	case .GUI:
		if len(viewer.gui.screens) == 0 { return }
		viewer.gui.selected = (viewer.gui.selected + direction + len(viewer.gui.screens)) % len(viewer.gui.screens)
	}
}

viewer_update :: proc(viewer: ^Viewer, delta: f32) {
	if rl.IsKeyPressed(.F1) { viewer_set_mode(viewer, .Map) }
	if rl.IsKeyPressed(.F2) { viewer_set_mode(viewer, .Sprites) }
	if rl.IsKeyPressed(.F3) { viewer_set_mode(viewer, .GUI) }
	if rl.IsKeyPressed(.RIGHT) { viewer_cycle_selection(viewer, 1) }
	if rl.IsKeyPressed(.LEFT) { viewer_cycle_selection(viewer, -1) }
	if rl.IsKeyPressed(.PAGE_DOWN) { viewer_cycle_selection(viewer, 10) }
	if rl.IsKeyPressed(.PAGE_UP) { viewer_cycle_selection(viewer, -10) }
	// Escape first closes an open job list or the technology chart. A press that
	// leaves the mission is used up: the menus below must not read it again as
	// Back in the same frame.
	left_game := false
	if viewer.mode == .Game && rl.IsKeyPressed(.ESCAPE) && !viewer_jobs_take_escape(viewer) {
		viewer_set_mode(viewer, viewer.gui_loaded ? .GUI : .Map)
		viewer.selected_house = -1
		// The map inspector draws without preparing the selection.
		viewer.map_view.selection_heart.house_active = false
		left_game = true
	}
	if (viewer.mode == .Map || viewer.mode == .Game) && viewer.map_loaded {
		speed := f32(420) * delta
		if rl.IsKeyDown(.A) { viewer.camera.x += speed }
		if rl.IsKeyDown(.D) { viewer.camera.x -= speed }
		if rl.IsKeyDown(.W) { viewer.camera.y += speed }
		if rl.IsKeyDown(.S) { viewer.camera.y -= speed }
		wheel := rl.GetMouseWheelMove()
		game_pointer := Game_Pointer{
			position     = rl.GetMousePosition(),
			left_pressed = rl.IsMouseButtonPressed(.LEFT),
			left_down    = rl.IsMouseButtonDown(.LEFT),
			wheel        = wheel,
			shift        = rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT),
		}
		over_jobs := viewer_game_pointer(viewer, game_pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
		// A right-drag pans only when it starts over the map, not over a job window
		// or the chart.
		if rl.IsMouseButtonPressed(.RIGHT) { viewer.pan_active = !over_jobs }
		if !rl.IsMouseButtonDown(.RIGHT) { viewer.pan_active = false }
		if viewer.pan_active {
			delta_mouse := rl.GetMouseDelta()
			viewer.camera.x += delta_mouse.x
			viewer.camera.y += delta_mouse.y
		}
		if wheel != 0 && !over_jobs {
			// Zoom stays centred on the view: the point in the middle of the screen is the
			// one that keeps its place, so the camera does not wander with the pointer.
			view := viewer_camera_view(viewer)
			centre := rl.Vector2{view.x + view.width / 2, view.y + view.height / 2 - f32(MAP_VIEW_OFFSET_Y)}
			screen_scale := f32(1)
			if viewer.mode == .Game {
				view_width, view_height := game_view_size(viewer)
				screen_scale = game_layer_scale(aspect_cover_rect(int(rl.GetScreenWidth()), int(rl.GetScreenHeight()), view_width, view_height), view_width)
			}
			map_zoom_about(&viewer.camera, wheel, centre, screen_scale)
			map_width, map_height := map_world_size(&viewer.map_view)
			map_clamp_camera_to(&viewer.camera, view, map_width, map_height)
		}
		// A right-click opens a settler's ring or sends the selection walking, and a
		// right-drag only pans: the click acts on release, and only if the pointer
		// stayed where it was pressed. A right-press while a command waits for its
		// target gives the command up; its release then acts as any right-click.
		if viewer.mode == .Game {
			pointer := rl.GetMousePosition()
			if rl.IsMouseButtonPressed(.RIGHT) {
				viewer.order_press = pointer
				viewer.order_pending = !over_jobs
				viewer.view_ring_pending = over_jobs && settler_window_view_settler(viewer, pointer, rl.GetScreenWidth(), rl.GetScreenHeight()) >= 0
				viewer.jobs.picking = .None
				viewer.jobs.build.placing = false
				road_tool_stop(&viewer.jobs)
			}
			travel := pointer - viewer.order_press
			if travel.x * travel.x + travel.y * travel.y > ORDER_CLICK_SLOP * ORDER_CLICK_SLOP {
				viewer.order_pending = false
				viewer.view_ring_pending = false
			}
			if viewer.order_pending && rl.IsMouseButtonReleased(.RIGHT) {
				viewer.order_pending = false
				viewer_right_click(viewer, pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
			}
			// A right-click on the settler window's live view opens the ring of
			// the settler it shows, at the pointer, as a right-click on him on the
			// map does for one of the player's own (the user's rule).
			if viewer.view_ring_pending && rl.IsMouseButtonReleased(.RIGHT) {
				viewer.view_ring_pending = false
				settler := settler_window_view_settler(viewer, pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
				if settler >= 0 && viewer.jobs.session.settlers[settler].player == viewer_local_player(viewer) {
					open_settler_ring(&viewer.jobs, settler, pointer)
				}
			}
		} else {
			viewer.order_pending = false
			viewer.view_ring_pending = false
		}
		if rl.IsKeyPressed(.HOME) { viewer_center_map(viewer) }
		if viewer.mode == .Game && rl.IsKeyPressed(.G) { viewer.show_ground = !viewer.show_ground }
		if viewer.mode == .Game { hud_toggle_keys(viewer) }
		// F9 switches the world's pixel art filter (render_sharp.odin).
		if viewer.mode == .Game && rl.IsKeyPressed(.F9) {
			pixel_art_filter = pixel_art_filter == .Sharp ? .Smooth : .Sharp
			job_notice(&viewer.jobs, "Pixel art: %s", pixel_art_filter_name(pixel_art_filter))
		}
		// + and - change the game speed (SIM_SPEEDS); Backspace returns to 1x.
		// Space or Pause pauses and resumes the game, after a win too.
		if viewer.mode == .Game {
			if rl.IsKeyPressed(.EQUAL) || rl.IsKeyPressed(.KP_ADD) { sim_clock_change_speed(&viewer.sim, 1) }
			if rl.IsKeyPressed(.MINUS) || rl.IsKeyPressed(.KP_SUBTRACT) { sim_clock_change_speed(&viewer.sim, -1) }
			if rl.IsKeyPressed(.BACKSPACE) { viewer.sim.speed_step = 0 }
			if rl.IsKeyPressed(.SPACE) || rl.IsKeyPressed(.PAUSE) { viewer.paused = !viewer.paused }
		}
		// Panning and zooming stop at the map edge instead of revealing empty background.
		map_width, map_height := map_world_size(&viewer.map_view)
		map_clamp_camera_to(&viewer.camera, viewer_camera_view(viewer), map_width, map_height)
	}
	if viewer.mode == .Sprites && viewer.sprites.loaded {
		if rl.IsKeyPressed(.R) { sprite_change_remap(&viewer.sprites, &viewer.assets, 1) }
		if rl.IsKeyPressed(.S) { sprite_change_remap(&viewer.sprites, &viewer.assets, -1) }
		if rl.IsKeyPressed(.EQUAL) || rl.IsKeyPressed(.KP_ADD) { viewer.sprites.scale = clamp(viewer.sprites.scale + 0.25, 0.5, 4) }
		if rl.IsKeyPressed(.MINUS) || rl.IsKeyPressed(.KP_SUBTRACT) { viewer.sprites.scale = clamp(viewer.sprites.scale - 0.25, 0.5, 4) }
	}
	if viewer.mode == .GUI && viewer.gui_loaded {
		// Live pointer state drives hover and pressed artwork; fixed captures keep
		// both pinned so the recorded frame does not depend on the mouse.
		if !viewer.gui.pointer_fixed {
			viewer.gui.pointer_down = viewer.gui.pointer_enabled && rl.IsMouseButtonDown(.LEFT)
		}
		if viewer.gui.focused && !left_game {
			// A click on a lobby slot's type icon cycles it (viewer_lobby.odin).
			if viewer_on_lobby(viewer) { _ = gui_lobby_click(&viewer.gui, rl.IsMouseButtonReleased(.LEFT)) }
			step, next := gui_menu_update(&viewer.gui)
			viewer_menu_step(viewer, step, next)
		}
	}
	if viewer.mode == .GUI && viewer.gui_loaded && viewer.gui.focused &&
	   (rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER) || viewer.gui.menu_start_requested) {
		viewer.gui.menu_start_requested = false
		// On the lobby, Enter is Start. On a beginner or free-game list a start
		// opens the lobby; any other listbox row (the tutorials) starts the mission
		// its text file points at at once. The notice is set by the starter when
		// the row has no map.
		screen, _ := gui_current_screen_name(&viewer.gui)
		switch {
		case viewer_on_lobby(viewer): _ = viewer_lobby_start(viewer)
		case viewer_list_opens_lobby(screen): _ = viewer_open_lobby(viewer)
		case: _ = viewer_start_selected_map(viewer)
		}
	}
	if viewer.mode == .GUI && viewer.gui_loaded && rl.IsKeyPressed(.V) {
		select_gui_viking_sequence(&viewer.gui, gui_next_viking_sequence(viewer.gui.viking_kind))
	}
	if viewer.mode == .GUI && viewer.gui_loaded && viewer.gui_focus.campaign_segment >= 0 && viewer.gui.campaign_button_count > 0 {
		// A requested segment pins the board for deterministic captures.
		viewer.gui.campaign_segment = min(viewer.gui_focus.campaign_segment, viewer.gui.campaign_button_count - 1)
	}
	if viewer.mode == .GUI && viewer.gui_loaded && viewer.gui_focus.scenario_row >= 0 && len(viewer.gui.scenarios) > 0 {
		gui_select_scenario_row(&viewer.gui, min(viewer.gui_focus.scenario_row, len(viewer.gui.scenarios) - 1))
	}
	if viewer.mode == .GUI && viewer.gui_loaded && rl.IsKeyPressed(.TAB) {
		// Inspection state: the board paints one declared campaign segment.
		if viewer.gui.campaign_button_count > 0 {
			viewer.gui.campaign_segment = (viewer.gui.campaign_segment + 1) % viewer.gui.campaign_button_count
		}
	}
	// The lobby keeps the row it was opened for: Up and Down do not change it.
	if viewer.mode == .GUI && viewer.gui_loaded && rl.IsKeyPressed(.DOWN) && !viewer_on_lobby(viewer) {
		if len(viewer.gui.scenarios) > 0 { gui_select_scenario_row(&viewer.gui, min(viewer.gui.scenario_selected + 1, len(viewer.gui.scenarios) - 1)) }
	}
	if viewer.mode == .GUI && viewer.gui_loaded && rl.IsKeyPressed(.UP) && !viewer_on_lobby(viewer) {
		if viewer.gui.scenario_selected > 0 { gui_select_scenario_row(&viewer.gui, viewer.gui.scenario_selected - 1) }
	}
	if viewer.mode == .GUI && viewer.gui_loaded && rl.IsKeyPressed(.S) {
		// Inspection-only: the original hover/press state comes from pointer
		// routing, which this asset viewer does not reproduce.
		viewer.gui.control_state = (viewer.gui.control_state + 1) % GUI_BITMAP_STATE_COUNT
	}
	if rl.IsKeyPressed(.F12) {
		directory_error := os.make_directory_all("test-tmp")
		name := fmt.ctprintf("test-tmp/viewer-%s.png", viewer.mode == .Map ? "map" : viewer.mode == .Sprites ? "sprites" : "gui")
		if directory_error == os.ERROR_NONE {
			rl.TakeScreenshot(name)
			viewer.screenshot_message_until = rl.GetTime() + 2
		}
	}
}

// draw_fps_hud shows the frame rate, and the simulation steps run in the last
// second, in the top-right corner of the window. It is drawn only in interactive
// runs so deterministic captures stay clean.
draw_fps_hud :: proc(sim_rate: int, speed: f64 = 0) {
	// The game speed shows in the mission only, where it applies.
	label := speed > 0 ? fmt.ctprintf("FPS %d  sim %d  speed x%v", rl.GetFPS(), sim_rate, speed) : fmt.ctprintf("FPS %d  sim %d", rl.GetFPS(), sim_rate)
	width := rl.MeasureText(label, HUD_TEXT_SIZE)
	padding: i32 = 8
	x := rl.GetScreenWidth() - width - padding * 3
	y: i32 = padding
	rl.DrawRectangle(x - padding, y - padding / 2, width + padding * 2, HUD_TEXT_SIZE + padding, rl.Color{0, 0, 0, 140})
	rl.DrawText(label, x, y, HUD_TEXT_SIZE, rl.RAYWHITE)
}

draw_viewer_chrome :: proc(viewer: ^Viewer) {
	rl.DrawRectangle(0, 0, rl.GetScreenWidth(), 76, rl.Color{25, 31, 37, 255})
	rl.DrawText("TRADITIONS - Cultures (2000) inspector", 24, 12, HUD_TITLE_SIZE, rl.RAYWHITE)
	rl.DrawText("F1 Map   F2 Sprites   F3 GUI     Left/Right select     F12 capture", 24, 45, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	if viewer.mode == .Map {
		rl.DrawText("WASD/right-drag pan   Mouse wheel zoom   Home center", rl.GetScreenWidth() - 440, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	} else if viewer.mode == .Sprites {
		rl.DrawText("R/S remap   +/- scale", rl.GetScreenWidth() - 290, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	} else if viewer.mode == .GUI {
		rl.DrawText("Tab segment   Up/Down row   V Viking   S state", rl.GetScreenWidth() - 470, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	}
	if rl.GetTime() < viewer.screenshot_message_until {
		rl.DrawText("Capture saved under test-tmp/", rl.GetScreenWidth() - 280, 45, HUD_TEXT_SIZE, rl.LIME)
	}
}

// initial_viewer_mode is the presentation the app opens with: the focused GUI
// menus by default, and the map or sprite inspector only for their smoke modes or
// when a map view was requested with --map-center/--map-zoom.
initial_viewer_mode :: proc(smoke: Viewer_Smoke_Mode, focus: Map_Focus) -> Viewer_Mode {
	switch smoke {
	case .Map: return .Map
	case .Sprites: return .Sprites
	case .GUI, .Menus, .Game: return .GUI
	case .None:
	}
	if focus.has { return .Map }
	return .GUI
}

// The scripted flow presses the declared controls the menu flow connects:
// Main "Single Player" -> Singleplayer "Tutorial" -> Back -> Back.
MENU_FLOW_SCRIPT :: [4]int{MENU_ID_MAIN_SINGLE, MENU_ID_SINGLE_TUTORIAL, MENU_ID_BACK, MENU_ID_BACK}
MENU_FLOW_EXPECTED :: [4]string{
	MENU_SINGLEPLAYER_SCREEN,
	MENU_TUTORIAL_SCREEN,
	MENU_SINGLEPLAYER_SCREEN,
	MENU_MAIN_SCREEN,
}

// run_menu_flow_step drives one frame of the scripted flow: an even frame releases
// the previous press and points at the next control, an odd frame presses it.
run_menu_flow_step :: proc(viewer: ^Viewer, frame: int) -> bool {
	expected := MENU_FLOW_EXPECTED
	script := MENU_FLOW_SCRIPT
	action := frame / 2
	if frame % 2 == 1 {
		// Mirror a held button so the pressed artwork is part of this frame.
		viewer.gui.pointer_down = true
		_, _ = gui_menu_input(&viewer.gui, true, false, false)
		return true
	}
	viewer.gui.pointer_down = false
	if action > 0 && action <= len(script) {
		step, next := gui_menu_input(&viewer.gui, false, true, false)
		if step != .Moved {
			fmt.eprintfln("MENU FLOW: step %d did not move (expected %s)", action, expected[action - 1])
			return false
		}
		if !menu_screen_is(next, expected[action - 1]) {
			fmt.eprintfln("MENU FLOW: step %d reached %s, expected %s", action, next, expected[action - 1])
			return false
		}
		if !gui_select_screen_name(&viewer.gui, next) {
			fmt.eprintfln("MENU FLOW: screen %s is not in the focused set", next)
			return false
		}
		fmt.printfln("MENU FLOW %d/%d -> %s", action, len(MENU_FLOW_SCRIPT), next)
	}
	if action < len(MENU_FLOW_SCRIPT) {
		if point, ok := gui_menu_control_center(&viewer.gui, script[action]); ok {
			viewer.gui.pointer = point
			viewer.gui.pointer_fixed = true
		} else {
			fmt.eprintfln("MENU FLOW: control id %d is not declared on this screen", script[action])
			return false
		}
	}
	return true
}

// render_vsync_enabled is set by --vsync, which presents in step with the display.
render_vsync_enabled: bool

// viewer_game_pointer gives the pointer to the job windows first, and nothing over
// a window reaches the map. A left-click they do not take is the target of a
// waiting command, or else selects in the mission layer. It reports whether the
// windows took the pointer, so the caller also keeps the wheel and right-clicks
// off the map.
viewer_game_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, window_width, window_height: i32) -> (over_jobs: bool) {
	over_jobs = viewer_jobs_pointer(viewer, pointer, window_width, window_height)
	// The HUD's toggle bar lies under the job windows and over the map.
	if !over_jobs && viewer.mode == .Game && hud_toggle_pointer(viewer, pointer) { return true }
	if viewer.mode != .Game || !pointer.left_pressed || over_jobs { return }
	if viewer.jobs.build.placing {
		build_place_click(viewer, pointer.position, window_width, window_height)
	} else if viewer.jobs.road.active {
		road_tool_click(viewer, pointer.position, window_width, window_height)
	} else if viewer.jobs.picking != .None {
		viewer_pick(viewer, pointer.position, window_width, window_height)
	} else {
		_, _ = viewer_mission_click(viewer, pointer.position, int(window_width), int(window_height))
	}
	return
}

// viewer_mission_click applies a left click at a window pointer: the creature under it is
// selected, else the house under it, and empty ground clears the selection
// (selection_after_click). It reports the creature picked; a picked house is
// viewer.selected_house. Input and the smoke share this path, so the
// deterministic run exercises the same wiring the player uses.
viewer_mission_click :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: int) -> (picked: int, ok: bool) {
	view_width, view_height := game_view_size(viewer)
	layer := game_pointer_to_layer(pointer, window_width, window_height, view_width, view_height)
	picked, ok = mission_creature_at(&viewer.map_view, layer, &viewer.camera)
	house := -1
	if !ok { house, _ = mission_house_at_layer(&viewer.map_view, &viewer.assets, layer, &viewer.camera) }
	viewer.selected_creature, viewer.selected_house = selection_after_click(ok ? picked : -1, house)
	// A click on empty ground may hit a site waiting for its ground to be
	// cleared (its ghost): it is selected, and its window offers Burn.
	viewer.jobs.build.has_waiting = false
	viewer.jobs.road.has_marker = false
	if !ok && house < 0 && !waiting_select_at(viewer, pointer, i32(window_width), i32(window_height)) {
		// Else one of his road markers there: its window offers Remove marker.
		road_marker_select_at(viewer, pointer, i32(window_width), i32(window_height))
	}
	return
}

// viewer_select_creature selects a creature draw (-1 for none); selecting one
// deselects the house, as the selection holds one or the other (0x4330a8).
viewer_select_creature :: proc(viewer: ^Viewer, index: int) {
	viewer.selected_creature = index
	if index >= 0 { viewer.selected_house = -1 }
}

// viewer_select_house selects a house (-1 for none) and deselects the creature.
viewer_select_house :: proc(viewer: ^Viewer, index: int) {
	// A new selection opens a fresh house window (0x450615).
	if index != viewer.selected_house { viewer.jobs.house.house = -1 }
	viewer.selected_house = index
	if index >= 0 { viewer.selected_creature = -1 }
}

// viewer_order_move sends the selected creature to a cell, using the declared walk speed
// and the declared animation for the travel direction. A settler of the session takes
// it as a player's Go to (Command_Go_To, viewer_walk_settler) and walks a path round
// what blocks the walk grid; other creatures walk at once, in a straight line.
viewer_order_move :: proc(viewer: ^Viewer, cell_x, cell_y: int) -> bool {
	if settler := viewer_selected_settler(viewer); settler >= 0 {
		ok, _ := viewer_player_command(viewer, viewer_local_player(viewer), Command_Go_To{settler = settler, x = cell_x, y = cell_y})
		return ok
	}
	// A spectator gives no orders, not even to the animals.
	if viewer_local_player(viewer) < 0 { return false }
	return viewer_order_move_draw(viewer, viewer.selected_creature, cell_x, cell_y)
}

// viewer_move_of is creature draw `index`'s walk order entry, nil when he has
// never had one; it may have ended (active false).
viewer_move_of :: proc(viewer: ^Viewer, index: int) -> ^Mission_Move {
	for &move in viewer.moves { if move.draw_index == index { return &move } }
	return nil
}

// viewer_walking: a walk order moves creature draw `index` now.
viewer_walking :: proc(viewer: ^Viewer, index: int) -> bool {
	move := viewer_move_of(viewer, index)
	return move != nil && move.active
}

// viewer_order_grid is the walk grid a walk order of creature draw `index` paths
// over: the economy's, for a settler of the session; nil (a straight walk) for
// any other creature or without a running economy.
viewer_order_grid :: proc(viewer: ^Viewer, index: int) -> ^Walk_Grid {
	if !viewer.jobs.economy.active || !viewer.jobs.economy.economy.has_world { return nil }
	if viewer_draw_settler(viewer, index) < 0 { return nil }
	return &viewer.jobs.economy.economy.grid
}

// viewer_order_move_draw sends creature draw `index` to a cell. Every creature
// has his own walk order (viewer.moves): a new one halts only his own last
// one, so several settlers, of one player or of several, walk at once.
viewer_order_move_draw :: proc(viewer: ^Viewer, index: int, cell_x, cell_y: int) -> bool {
	return order_move_draw(viewer, index, cell_x, cell_y, viewer_order_grid(viewer, index))
}

// order_route finds a walk order's path over `grid` from the cell he stands on
// to the target, or, when the target itself is blocked (a house, a tree, water),
// to the open cell nearest it [A]. The search is the economy's A*
// (pathfinding.odin) run whole, on its own arrays so a walker's resumable search
// is left alone.
order_route :: proc(grid: ^Walk_Grid, from_x, from_y, to_x, to_y: int, path: ^[dynamic]Path_Cell) -> bool {
	goal_x, goal_y, _, open := walk_grid_nearest_open(grid, to_x, to_y)
	if !open { return false }
	search := make_path_search(grid.width, grid.height, context.temp_allocator)
	return find_path(&search, grid, from_x, from_y, Path_Goal{x = goal_x, y = goal_y}, path)
}

// order_move_draw is viewer_order_move_draw over a given walk grid: with one,
// the walk follows its path (refused when there is none); with nil, a straight
// line.
order_move_draw :: proc(viewer: ^Viewer, index: int, cell_x, cell_y: int, grid: ^Walk_Grid) -> bool {
	if index < 0 || index >= len(viewer.map_view.mission_creature_draws) { return false }
	draw := &viewer.map_view.mission_creature_draws[index]
	// The target stays on the map, where the world order has a row for it.
	cell_x := clamp(cell_x, 0, max(int(viewer.map_view.parsed.width) - 1, 0))
	cell_y := clamp(cell_y, 0, max(int(viewer.map_view.parsed.depth) - 1, 0))
	from_x, from_y := creature_world_position(&viewer.map_view, draw^)
	target := map_cell_world(&viewer.map_view, cell_x, cell_y)
	to_x, to_y := f32(target.x), f32(target.y)
	land_x, land_y := cell_x, cell_y
	waypoints: [dynamic]Move_Waypoint
	distance: f32
	if grid != nil {
		// He starts from the cell he is sorted at (a running order's, else his own).
		start_x, start_y := draw.x, draw.y
		if running := viewer_move_of(viewer, index); running != nil && running.active {
			start_x, start_y = running.world_cell_x, running.world_cell_y
		}
		path := make([dynamic]Path_Cell, context.temp_allocator)
		if !order_route(grid, start_x, start_y, cell_x, cell_y, &path) { return false }
		// Already on the cell (an order onto his own cell mid-walk): back to its
		// middle, as a straight order does.
		if len(path) == 0 { append(&path, Path_Cell{i32(start_x), i32(start_y)}) }
		waypoints = make([dynamic]Move_Waypoint, 0, len(path) + 1)
		append(&waypoints, Move_Waypoint{x = from_x, y = from_y, cell_x = start_x, cell_y = start_y})
		for cell in path {
			point := map_cell_world(&viewer.map_view, int(cell.x), int(cell.y))
			append(&waypoints, Move_Waypoint{x = f32(point.x), y = f32(point.y), cell_x = int(cell.x), cell_y = int(cell.y)})
		}
		last := waypoints[len(waypoints) - 1]
		to_x, to_y, land_x, land_y = last.x, last.y, last.cell_x, last.cell_y
		distance = mission_move_route_length(waypoints[:])
	} else {
		distance = math.sqrt((to_x - from_x) * (to_x - from_x) + (to_y - from_y) * (to_y - from_y))
	}
	walk, has_walk := find_walk_type(&viewer.map_view.walks, draw.walk_type)
	speed := walk_speed_pixels_per_second(has_walk ? walk : nil)
	if distance < 1 || speed <= 0 {
		delete(waypoints)
		return false
	}
	// A new order replaces his running one. He stops where he is and takes back
	// his stand pose, which keeps the stand pose below from being a walk frame. His
	// anchor moves to the cell he is sorted at, keeping his position, so a creature
	// that is not walking always stands on the cell the world order has him at.
	viewer_halt_move(viewer, index)
	// A walk order replaces his attack (0x455208 clears the task stack).
	if settler := viewer_draw_settler(viewer, index); settler >= 0 { viewer_combat_cancel(viewer, settler) }
	// The walk faces his first leg: the whole line, or the route's first segment.
	head_x, head_y := to_x - from_x, to_y - from_y
	if len(waypoints) >= 2 { head_x, head_y = waypoints[1].x - waypoints[0].x, waypoints[1].y - waypoints[0].y }
	animation_index, animation_ok := creature_walk_animation(&viewer.map_view.animations, &viewer.map_view.walks, draw.walk_type, head_x, head_y)
	move := Mission_Move{
		active = true,
		draw_index = index,
		from_x = from_x, from_y = from_y,
		to_x = to_x, to_y = to_y,
		speed = speed,
		duration = distance / speed,
		ticks = mission_move_ticks(distance, speed),
		stand_animation = draw.animation,
		stand_frame = draw.frame,
		to_cell_x = land_x, to_cell_y = land_y,
		from_cell_x = draw.x, from_cell_y = draw.y,
		world_cell_x = draw.x, world_cell_y = draw.y,
		waypoints = waypoints,
		grid = grid,
		target_cell_x = cell_x, target_cell_y = cell_y,
	}
	if animation_ok {
		animation := &viewer.map_view.animations.animations[animation_index]
		move.walk_animation = animation_index
		move.walk_bob_offset = animation.bob_offset
		move.walk_frames = len(animation.bobs)
		draw.animation = animation_index
		draw.frame = animation.bob_offset + animation.bobs[0]
	}
	// The order starts from where he stands: no step to draw from yet.
	draw.interpolate = false
	if slot := viewer_move_of(viewer, index); slot != nil {
		mission_move_destroy(slot)
		slot^ = move
	} else {
		append(&viewer.moves, move)
	}
	return true
}

// smoke_order_onto_house orders the selected settler onto the anchor cell of the
// house nearest him and steps the walk: every cell he is drawn on must be open on
// the economy's walk grid, and he must stop on the open cell nearest the anchor.
smoke_order_onto_house :: proc(viewer: ^Viewer) -> bool {
	index := viewer.selected_creature
	grid := viewer_order_grid(viewer, index)
	if grid == nil { fmt.eprintln("SMOKE GAME house walk: no walk grid for the settler"); return false }
	draw := &viewer.map_view.mission_creature_draws[index]
	house, best := -1, max(int)
	for place, w in viewer.jobs.session.workplaces {
		if place.destroyed || !walk_grid_blocked(grid, place.x, place.y) { continue }
		if d := cell_steps(draw.x, draw.y, place.x, place.y); d < best { house, best = w, d }
	}
	if house < 0 { fmt.eprintln("SMOKE GAME house walk: no house on blocked ground"); return false }
	place := viewer.jobs.session.workplaces[house]
	if !viewer_order_move(viewer, place.x, place.y) { fmt.eprintfln("SMOKE GAME house walk: the order onto %d,%d was refused", place.x, place.y); return false }
	move := viewer_move_of(viewer, index)
	near_x, near_y, _, _ := walk_grid_nearest_open(grid, place.x, place.y)
	frames, blocked := 0, 0
	for move.active && frames < 20000 {
		viewer_update_moves(viewer, f32(ANIMATION_FRAME_SECONDS))
		frames += 1
		cx, cy := mission_move_cell(move)
		if walk_grid_blocked(grid, cx, cy) { blocked += 1 }
	}
	landed := move.arrived && draw.x == near_x && draw.y == near_y
	fmt.printfln("SMOKE GAME house walk house=%s at=%d,%d from_steps=%d waypoints=%d frames=%d blocked_frames=%d landed=%d,%d near=%d,%d",
		place.name, place.x, place.y, best, len(move.waypoints), frames, blocked, draw.x, draw.y, near_x, near_y)
	if blocked > 0 || !landed {
		fmt.eprintln("SMOKE GAME house walk: the walk crossed blocked ground or did not stop beside the house")
		return false
	}
	return true
}

// viewer_clear_moves drops every walk order and frees their routes.
viewer_clear_moves :: proc(viewer: ^Viewer) {
	for &move in viewer.moves { mission_move_destroy(&move) }
	clear(&viewer.moves)
}

// viewer_destroy_moves frees the walk orders.
viewer_destroy_moves :: proc(viewer: ^Viewer) {
	viewer_clear_moves(viewer)
	delete(viewer.moves)
}

// viewer_halt_move ends the running walk order where it is: the creature takes
// back his stand pose, and his anchor moves to the cell he is sorted at.
viewer_halt_move :: proc(viewer: ^Viewer, index: int) {
	move := viewer_move_of(viewer, index)
	if move == nil || !move.active { return }
	if index >= 0 && index < len(viewer.map_view.mission_creature_draws) {
		halted := &viewer.map_view.mission_creature_draws[index]
		halted.animation = move.stand_animation
		halted.frame = move.stand_frame
		world_x, world_y := creature_world_position(&viewer.map_view, halted^)
		halted.x, halted.y = move.world_cell_x, move.world_cell_y
		anchor := map_cell_world(&viewer.map_view, halted.x, halted.y)
		halted.offset_x = world_x - f32(anchor.x)
		halted.offset_y = world_y - f32(anchor.y)
	}
	move.active = false
}

// viewer_update_moves advances every running walk order by `delta`.
viewer_update_moves :: proc(viewer: ^Viewer, delta: f32) {
	for &move in viewer.moves { viewer_update_move(viewer, &move, delta) }
}

// viewer_update_move advances the order along its route (or its straight line) and lands
// the creature in its target cell, restoring the stand animation on arrival.
viewer_update_move :: proc(viewer: ^Viewer, move: ^Mission_Move, delta: f32) {
	if !move.active { return }
	index := move.draw_index
	if index < 0 || index >= len(viewer.map_view.mission_creature_draws) {
		move.active = false
		return
	}
	move.elapsed += delta
	draw := &viewer.map_view.mission_creature_draws[index]
	if len(move.waypoints) >= 2 && move.elapsed < move.duration {
		if segment, _ := mission_move_segment(move); segment != move.segment {
			move.segment = segment
			from, next := move.waypoints[segment], move.waypoints[segment + 1]
			// The ground may have closed on his way (a site placed on it): a new
			// path to the same target from the cell he has reached.
			if grid := move.grid; grid != nil {
				is_target := next.cell_x == move.target_cell_x && next.cell_y == move.target_cell_y
				if !is_target && walk_grid_blocked(grid, next.cell_x, next.cell_y) && !walk_grid_blocked(grid, from.cell_x, from.cell_y) {
					target_x, target_y := move.target_cell_x, move.target_cell_y
					viewer_halt_move(viewer, index)
					// The order may find no way now: he stands where he is.
					_ = order_move_draw(viewer, index, target_x, target_y, grid)
					return
				}
			}
			// He turns to face the new leg.
			if animation_index, ok := creature_walk_animation(&viewer.map_view.animations, &viewer.map_view.walks, draw.walk_type, next.x - from.x, next.y - from.y); ok {
				animation := &viewer.map_view.animations.animations[animation_index]
				move.walk_animation = animation_index
				move.walk_bob_offset = animation.bob_offset
				move.walk_frames = len(animation.bobs)
				draw.animation = animation_index
			}
		}
	}
	world_x, world_y := mission_move_position(move)
	anchor := map_cell_world(&viewer.map_view, draw.x, draw.y)
	draw.offset_x = world_x - f32(anchor.x)
	draw.offset_y = world_y - f32(anchor.y)
	if move.walk_frames > 0 {
		animation := &viewer.map_view.animations.animations[move.walk_animation]
		frame_index := int(move.elapsed / f32(ANIMATION_FRAME_SECONDS)) % move.walk_frames
		draw.frame = move.walk_bob_offset + animation.bobs[frame_index]
	}
	// Depth order follows the walker: he is re-sorted each time he crosses into a cell.
	cell_x, cell_y := mission_move_cell(move)
	if move.elapsed >= move.duration { cell_x, cell_y = move.to_cell_x, move.to_cell_y }
	if (cell_x != move.world_cell_x || cell_y != move.world_cell_y) &&
	   map_view_move_world_creature(&viewer.map_view, index, cell_x, cell_y) {
		move.world_cell_x, move.world_cell_y = cell_x, cell_y
	}
	if move.elapsed >= move.duration {
		draw.x = move.to_cell_x
		draw.y = move.to_cell_y
		draw.offset_x = 0
		draw.offset_y = 0
		draw.animation = move.stand_animation
		draw.frame = move.stand_frame
		move.active = false
		move.arrived = true
	}
}

// viewer_sim_frame runs the simulation steps due this frame; `frame_seconds` is the
// real time since the last call (one SIM_STEP in deterministic runs). Nothing runs
// outside a started mission or while it loads, and the clock starts empty on
// entering one, so the load and the menus are not caught up.
viewer_sim_frame :: proc(viewer: ^Viewer, frame_seconds: f64) {
	if viewer.mode != .Game || viewer.loading || !viewer.map_loaded {
		viewer.sim_running = false
		return
	}
	if !viewer.sim_running {
		sim_clock_reset(&viewer.sim)
		for &move in viewer.moves {
			if move.interpolate && move.draw_index >= 0 && move.draw_index < len(viewer.map_view.mission_creature_draws) {
				viewer.map_view.mission_creature_draws[move.draw_index].interpolate = false
			}
			move.interpolate = false
		}
		viewer.sim_running = true
		return
	}
	// Paused (by the win, victory.odin, or Space): no time passes.
	if viewer.paused { return }
	// The count is taken once: a range bound is evaluated on every iteration.
	steps := sim_clock_advance(&viewer.sim, frame_seconds)
	for _ in 0 ..< steps {
		viewer_sim_step(viewer)
		// The lobby's computer players think between steps, as in the harness.
		viewer_computers_step(viewer)
		// The win pauses the game at the step that decided it.
		if viewer.paused {
			sim_clock_reset(&viewer.sim)
			break
		}
	}
}

// viewer_sim_step advances the mission by one SIM_STEP: the walk orders, then the job
// session. Game time passes only here; input applies its commands at once, between
// steps.
viewer_sim_step :: proc(viewer: ^Viewer) {
	draws := viewer.map_view.mission_creature_draws[:]
	for &move in viewer.moves {
		if move.draw_index < 0 || move.draw_index >= len(draws) { continue }
		draw := &draws[move.draw_index]
		// A walker is drawn between his last two steps (creature_draw_position),
		// the step he arrives in included; the step after it draws him still.
		if move.active {
			draw.prev_x, draw.prev_y = creature_world_position(&viewer.map_view, draw^)
			draw.interpolate = true
		} else if move.interpolate {
			draw.interpolate = false
		}
		move.interpolate = move.active
	}
	viewer_update_moves(viewer, f32(SIM_STEP))
	viewer_jobs_sim_step(viewer)
}

// viewer_walk_render sets how far the live frame is between the last two
// steps; walk orders and economy walkers are drawn that fraction between them.
viewer_walk_render :: proc(viewer: ^Viewer, alpha: f32) {
	viewer.map_view.walker_alpha = alpha
}

// smoke_require_supported_content fails the run when a mission carries content this build
// cannot draw: an unresolved reference or art the installation does not ship. The mission
// smoke loads several maps, so each start is checked instead of only the measured one.
smoke_require_supported_content :: proc(view: ^Map_View, label: string) {
	if view.unresolved_creatures == 0 && view.unresolved_frames == 0 && view.unsupported_frames == 0 && view.unsupported_creatures == 0 {
		return
	}
	fmt.eprintfln(
		"SMOKE GAME %s content not fully supported: unresolved_creatures=%d unresolved_frames=%d unsupported_creatures=%d unsupported_frames=%d",
		label, view.unresolved_creatures, view.unresolved_frames, view.unsupported_creatures, view.unsupported_frames,
	)
	rl.CloseWindow()
	os.exit(2)
}

// smoke_require_known_absent_art accepts a mission whose only gap is creature art the
// installation does not ship, named on stderr while it loads: nothing may be unresolved, no
// frame may be unsupported, and exactly `expected` creatures may lack art, so a change in
// either direction fails the run.
smoke_require_known_absent_art :: proc(view: ^Map_View, label: string, expected: int) {
	fmt.printfln(
		"SMOKE GAME absent art %s unsupported_creatures=%d (expected %d) unresolved_creatures=%d unresolved_frames=%d unsupported_frames=%d",
		label, view.unsupported_creatures, expected, view.unresolved_creatures, view.unresolved_frames, view.unsupported_frames,
	)
	if view.unresolved_creatures == 0 && view.unresolved_frames == 0 && view.unsupported_frames == 0 && view.unsupported_creatures == expected {
		return
	}
	fmt.eprintfln("SMOKE GAME %s absent-art report changed", label)
	rl.CloseWindow()
	os.exit(2)
}

// capture_mission_layer renders the mission exactly as the game does and writes it to disk,
// so deterministic runs can inspect a frame without depending on window presentation.
// `pulse_seconds` sets the selection pulse clock; the world itself is drawn at time 0.
// `overlay`, when given, draws over the world (a HUD the window would show).
capture_mission_layer :: proc(viewer: ^Viewer, path: string, pulse_seconds: f64 = 0, overlay: proc(viewer: ^Viewer) = nil) {
	view_width, view_height := game_view_size(viewer)
	if viewer.game_layer.id == 0 || viewer.game_layer.texture.width != i32(view_width) || viewer.game_layer.texture.height != i32(view_height) {
		if viewer.game_layer.id != 0 { rl.UnloadRenderTexture(viewer.game_layer) }
		viewer.game_layer = rl.LoadRenderTexture(i32(view_width), i32(view_height))
	}
	// Before any target is bound: the heart may upload its texture.
	prepare_selection_heart(viewer, pulse_seconds)
	rl.BeginTextureMode(viewer.game_layer)
	rl.ClearBackground(rl.Color{12, 16, 18, 255})
	draw_map_terrain(&viewer.map_view, &viewer.assets, &viewer.camera)
	draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, 0)
	draw_arrows(viewer, &viewer.camera)
	if viewer.show_ground {
		draw_unbuildable_ground(viewer, &viewer.camera, view_width, view_height)
		draw_house_ground(&viewer.map_view, &viewer.camera, view_width, view_height)
	}
	draw_selected_work_area(viewer, &viewer.camera)
	draw_clearings(viewer, &viewer.camera)
	if overlay != nil { overlay(viewer) }
	// raylib keeps its geometry queued; reading or unbinding the target first would export an
	// empty layer and land the sprites on the window instead.
	rlgl.DrawRenderBatchActive()
	image := rl.LoadImageFromTexture(viewer.game_layer.texture)
	if image.data != nil {
		rl.ImageFlipVertical(&image)
		rl.ExportImage(image, strings.clone_to_cstring(path, context.temp_allocator))
		rl.UnloadImage(image)
	}
	rl.EndTextureMode()
	resume_frame_target()
}

// SMOKE_PULSE_PEAK_MS is a time at which the selection pulse is at its top (triangle 255).
SMOKE_PULSE_PEAK_MS :: 409

// smoke_house_selection selects one of player 0's houses, the one nearest the
// middle of the start view, with a left-click through the window pointer while a
// creature is selected: the house must be selected and the creature dropped. It
// captures the house unselected, selected at the pulse's trough (t = 0) and at its
// peak, then clicks empty ground, which must clear the selection. The camera and
// the creature selection are restored afterwards.
smoke_house_selection :: proc(viewer: ^Viewer) -> bool {
	view := &viewer.map_view
	creature_before := viewer.selected_creature
	camera_before := viewer.camera
	defer {
		viewer.camera = camera_before
		viewer_select_house(viewer, -1)
		viewer_select_creature(viewer, creature_before)
	}
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	view_width, view_height := game_view_size(viewer)
	centre := rl.Vector2{f32(view_width) / 2, f32(view_height) / 2}
	// A left-click at a layer point, through the cover transform and the job windows.
	fit := aspect_cover_rect(int(width), int(height), view_width, view_height)
	click :: proc(viewer: ^Viewer, layer: rl.Vector2, fit: rl.Rectangle, view_width: int, width, height: i32) -> (taken: bool) {
		scale := fit.width / f32(view_width)
		pointer := rl.Vector2{fit.x + layer.x * scale, fit.y + layer.y * scale}
		return viewer_game_pointer(viewer, Game_Pointer{position = pointer, left_pressed = true, left_down = true}, width, height)
	}
	chosen, chosen_distance := -1, max(f32)
	for house, i in view.mission_houses {
		if house.player != LOCAL_PLAYER || house.element < 0 || house.element >= len(view.landscape.elements) { continue }
		element := &view.landscape.elements[house.element]
		if !element.has_graphics { continue }
		if _, ok := landscape_texture(view, &viewer.assets, house.element, element.first_bob, false); !ok { continue }
		cell := Landscape_Placement{x = u16(house.x), y = u16(house.y)}
		delta := landscape_position(view, &cell, &viewer.camera) - centre
		if distance := delta.x * delta.x + delta.y * delta.y; distance < chosen_distance { chosen, chosen_distance = i, distance }
	}
	if chosen < 0 { fmt.eprintln("SMOKE GAME house select: player 0 has no drawable house"); return false }
	house := view.mission_houses[chosen]
	element := &view.landscape.elements[house.element]
	entry_index, _ := landscape_texture(view, &viewer.assets, house.element, element.first_bob, false)
	// Bring the whole sprite into view: centre on the middle of its rect.
	world := map_cell_world(view, house.x, house.y)
	body := view.textures[entry_index]
	viewer_centre_on_world(viewer, f32(world.x) + f32(body.hotspot.x + body.width / 2), f32(world.y) + f32(body.hotspot.y + body.height / 2))

	// Unselected, for the brightness comparison; it also draws at this camera.
	viewer_select_creature(viewer, -1)
	viewer_select_house(viewer, -1)
	capture_mission_layer(viewer, "test-tmp/game-house-unselected.png")
	cell := Landscape_Placement{x = u16(house.x), y = u16(house.y)}
	position := landscape_position(view, &cell, &viewer.camera)
	rect := mission_creature_rect(&view.textures[entry_index], position, viewer.camera.zoom)

	// The click point: a visible pixel of this house's body, no creature on it,
	// nearest the middle of the sprite.
	rect_centre := rl.Vector2{rect.x + rect.width / 2, rect.y + rect.height / 2}
	target, found := rl.Vector2{}, false
	best := max(f32)
	for y := rect.y + 1; y < rect.y + rect.height; y += 3 {
		for x := rect.x + 1; x < rect.x + rect.width; x += 3 {
			point := rl.Vector2{x, y}
			if x < 0 || y < 0 || x >= f32(view_width) || y >= f32(view_height) { continue }
			delta := point - rect_centre
			distance := delta.x * delta.x + delta.y * delta.y
			if distance >= best { continue }
			if picked, ok := mission_house_at_layer(view, &viewer.assets, point, &viewer.camera); !ok || picked != chosen { continue }
			if _, on_creature := mission_creature_at(view, point, &viewer.camera); on_creature { continue }
			target, found, best = point, true, distance
		}
	}
	if !found { fmt.eprintfln("SMOKE GAME house select: no clickable pixel on house %d", chosen); return false }

	// Click it through the window with a creature selected.
	if creature_before >= 0 { viewer_select_creature(viewer, creature_before) }
	had_creature := viewer.selected_creature >= 0
	taken := click(viewer, target, fit, view_width, width, height)
	selected := !taken && viewer.selected_house == chosen
	creature_cleared := viewer.selected_creature < 0
	capture_mission_layer(viewer, "test-tmp/game-house-select.png")
	capture_mission_layer(viewer, "test-tmp/game-house-select-peak.png", f64(SMOKE_PULSE_PEAK_MS) / 1000)
	trough := selection_brightness(0, view.gouraud, SELECTION_HOUSE_SHADING)
	peak := selection_brightness(SMOKE_PULSE_PEAK_MS, view.gouraud, SELECTION_HOUSE_SHADING)
	// Its window, closed by the close box and by Escape (viewer_house_gui.odin).
	window_ok := smoke_house_window(viewer, chosen, "test-tmp/game-house-window")

	// Empty ground: a point no creature or house takes, scanned from the top left,
	// and not under the HUD's toggle bar or goods panel (viewer_hud.odin), which
	// take the click.
	ground, ground_found := rl.Vector2{}, false
	scan: for y := f32(80); y < f32(view_height) - 80; y += 16 {
		for x := f32(80); x < f32(view_width) - 80; x += 16 {
			point := rl.Vector2{x, y}
			scale := fit.width / f32(view_width)
			if hud_takes_point(viewer, rl.Vector2{fit.x + x * scale, fit.y + y * scale}) { continue }
			if _, on_house := mission_house_at_layer(view, &viewer.assets, point, &viewer.camera); on_house { continue }
			if _, on_creature := mission_creature_at(view, point, &viewer.camera); on_creature { continue }
			ground, ground_found = point, true
			break scan
		}
	}
	ground_taken := ground_found && click(viewer, ground, fit, view_width, width, height)
	ground_cleared := ground_found && !ground_taken && viewer.selected_house < 0 && viewer.selected_creature < 0
	fmt.printfln(
		"SMOKE GAME house select house=%d name=%s player=%d cell=%d,%d click=%.0f,%.0f rect=%.0f,%.0f,%.0fx%.0f zoom=%.2f selected=%v had_creature=%v creature_cleared=%v brightness_t0=%.3f brightness_peak=%.3f ground=%.0f,%.0f ground_cleared=%v",
		chosen, element.name, house.player, house.x, house.y, target.x, target.y, rect.x, rect.y, rect.width, rect.height, viewer.camera.zoom,
		selected, had_creature, creature_cleared, trough, peak, ground.x, ground.y, ground_cleared,
	)
	if !selected || !creature_cleared || !ground_cleared {
		fmt.eprintln("SMOKE GAME a left-click did not select the house, drop the creature and clear on ground")
		return false
	}
	if !window_ok { fmt.eprintln("SMOKE GAME the house window did not open or close"); return false }
	return true
}

// map_zoom_about changes the zoom by one wheel notch while keeping the world point at
// `centre` where it is. `centre` is in camera space, i.e. a screen position with the
// map's vertical viewport offset already removed, because that offset is added after the
// camera transform and would otherwise be scaled by the zoom.
//
// A notch moves to the next of ZOOM_SCREEN_LEVELS, counted in screen pixels per art
// pixel: `screen_scale` is how many window pixels one pixel of the camera's view
// covers (game_layer_scale; 1 in the inspector modes). Fixed levels keep art pixels
// the same size across the screen (whole numbers, or halves that sharp bilinear
// evens out) instead of the 1.1-step zooms that left them uneven.
ZOOM_SCREEN_LEVELS :: [?]f32{0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6}
MAP_ZOOM_MIN :: 0.20
MAP_ZOOM_MAX :: 3.0

map_zoom_about :: proc(camera: ^Map_Camera, wheel: f32, centre: rl.Vector2, screen_scale: f32 = 1) {
	old := camera.zoom
	if old <= 0 || wheel == 0 || screen_scale <= 0 { return }
	next := map_zoom_next_level(old, wheel > 0, screen_scale)
	if next == old { return }
	camera.x = centre.x - (centre.x - camera.x) * next / old
	camera.y = centre.y - (centre.y - camera.y) * next / old
	camera.zoom = next
}

// map_zoom_next_level is the camera zoom of the next screen level above (or below)
// the current one, within the camera's zoom range; the current zoom when there is none.
map_zoom_next_level :: proc(zoom: f32, zoom_in: bool, screen_scale: f32) -> f32 {
	current := zoom * screen_scale
	levels := ZOOM_SCREEN_LEVELS
	EPSILON :: 0.001
	if zoom_in {
		for level in levels {
			candidate := level / screen_scale
			if level > current + EPSILON && candidate <= MAP_ZOOM_MAX + EPSILON { return candidate }
		}
	} else {
		#reverse for level in levels {
			candidate := level / screen_scale
			if level < current - EPSILON && candidate >= MAP_ZOOM_MIN - EPSILON { return candidate }
		}
	}
	return zoom
}

// game_pointer_to_layer maps a window pointer into the mission layer's own coordinates.
// The game renders at its declared size and that layer is aspect-fitted into the window,
// so pointer picking has to undo the fit before it can name a cell.
game_pointer_to_layer :: proc(pointer: rl.Vector2, window_width, window_height, view_width, view_height: int) -> rl.Vector2 {
	fit := aspect_cover_rect(window_width, window_height, view_width, view_height)
	if fit.width <= 0 || fit.height <= 0 { return pointer }
	scale := fit.width / f32(view_width)
	return rl.Vector2{
		clamp((pointer.x - fit.x) / scale, 0, f32(view_width)),
		clamp((pointer.y - fit.y) / scale, 0, f32(view_height)),
	}
}

// raylib's EndTextureMode always returns to the window, so nested targets need the frame
// layer bound again by hand: the GUI and the mission each compose in their own layer and
// must blit into the frame layer, not into the window.
frame_target: rl.RenderTexture
frame_target_active: bool

resume_frame_target :: proc() {
	if frame_target_active { rl.BeginTextureMode(frame_target) }
}

// frame_begin targets a window-sized layer so a finished frame reaches the display in a
// single blit instead of being paced by whatever the driver does with a long frame.
frame_begin :: proc(viewer: ^Viewer) {
	width := int(rl.GetScreenWidth())
	height := int(rl.GetScreenHeight())
	if viewer.frame_layer.id == 0 || viewer.frame_layer.texture.width != i32(width) || viewer.frame_layer.texture.height != i32(height) {
		if viewer.frame_layer.id != 0 { rl.UnloadRenderTexture(viewer.frame_layer) }
		viewer.frame_layer = rl.LoadRenderTexture(i32(width), i32(height))
		rl.SetTextureFilter(viewer.frame_layer.texture, .POINT)
	}
	rl.BeginTextureMode(viewer.frame_layer)
	frame_target = viewer.frame_layer
	frame_target_active = true
	rl.ClearBackground(rl.Color{17, 22, 27, 255})
}

// frame_present copies the finished frame to the window in one draw call and ends it.
frame_present :: proc(viewer: ^Viewer) {
	frame_target_active = false
	rl.EndTextureMode()
	width := f32(rl.GetScreenWidth())
	height := f32(rl.GetScreenHeight())
	source := rl.Rectangle{0, 0, width, -height}
	rl.DrawTexturePro(viewer.frame_layer.texture, source, rl.Rectangle{0, 0, width, height}, rl.Vector2{}, 0, rl.WHITE)
	rl.EndDrawing()
}

run_viewer :: proc(installation: ^Installation, smoke: Viewer_Smoke_Mode = .None, focus: Map_Focus = {}, gui_focus := Gui_Focus{forced_state = -1}, api_port := 0, truce_soldiers := 0) {
	start_mode := initial_viewer_mode(smoke, focus)
	// VSync stays off: the frame-rate HUD reports the real cost of a frame and the loop
	// is elapsed-time based, so running faster than the display changes nothing about
	// animation or input. --vsync opts into presentation in step with the display for
	// players who prefer it.
	flags := rl.ConfigFlags{.WINDOW_RESIZABLE}
	if render_vsync_enabled && smoke == .None { flags += {.VSYNC_HINT} }
	rl.SetConfigFlags(flags)
	// GUI smoke captures use a window whose derived scale is exactly 1.0, so the
	// recorded 800x600 viewport is pixel-exact instead of a 1.216x resample.
	// GUI presentation uses a window whose derived scale is exactly 1.0 so the
	// declared 800x600 menus appear at their authored size.
	game_presentation := start_mode == .GUI && !gui_focus.all_screens
	window_width: i32 = game_presentation ? GAME_VIEW_WIDTH : 1280
	window_height: i32 = game_presentation ? GAME_VIEW_HEIGHT : 900
	rl.InitWindow(window_width, window_height, "Traditions - Cultures (2000)")
	defer rl.CloseWindow()
	// Open centred on the second monitor: the window manager's default placement can land it
	// on any display, and the game reads its own position never again.
	center_window_on_second_monitor(window_width, window_height)
	if !rl.IsWindowReady() {
		fmt.eprintln("Could not initialize raylib window")
		return
	}
	rl.SetTargetFPS(0)
	// raylib closes the window on Escape by default; Escape belongs to the menu flow
	// (one screen back) and the window is closed with its own close control.
	rl.SetExitKey(.KEY_NULL)

	viewer := Viewer{mode = start_mode, maps = make([dynamic]string), gui_hover_enabled = smoke == .None || gui_focus.has_pointer, gui_focus = gui_focus, selected_creature = -1, selected_house = -1, hud_hidden = HUD_HIDDEN_AT_START}
	defer delete(viewer.maps)
	defer viewer_destroy_moves(&viewer)
	defer if viewer.sprites_loaded { destroy_sprite_view(&viewer.sprites) }
	defer if viewer.gui_loaded { destroy_gui_view(&viewer.gui) }
	defer if viewer.map_loaded { destroy_map_view(&viewer.map_view) }
	// Deferred after the map view, so it runs first: the session borrows the view.
	defer destroy_viewer_jobs(&viewer)
	defer viewer_end_computers(&viewer)
	defer destroy_lobby(&viewer.lobby)
	viewer.truce_soldiers = truce_soldiers
	if api_port > 0 { game_api_start(&viewer.api, api_port) }
	defer game_api_stop(&viewer.api)
	defer if viewer.game_layer.id != 0 { rl.UnloadRenderTexture(viewer.game_layer) }
	defer if viewer.frame_layer.id != 0 { rl.UnloadRenderTexture(viewer.frame_layer) }
	defer minimap_release(&viewer.minimap)
	defer {
		delete(viewer.game_map)
		delete(viewer.game_notice)
	}
	defer destroy_render_assets(&viewer.assets)
	defer if viewer.extract_entries != nil { delete(viewer.extract_entries) }

	render_assets, asset_error := load_render_assets(installation)
	viewer.assets = render_assets
	if asset_error != .None {
		fmt.eprintfln("Could not load rendering assets: %v", asset_error)
		return
	}
	viewer_begin_extraction(&viewer)
	viewer.map_index = viewer_load_map_index(&viewer)
	viewer_reload_map(&viewer)
	viewer_set_mode(&viewer, start_mode)
	if smoke == .Game {
		// The smoke session walks the real menu path: Tutorial screen, first row,
		// start request, then Escape back to the menus.
		if !gui_select_screen_name(&viewer.gui, MENU_TUTORIAL_SCREEN) {
			fmt.eprintfln("SMOKE GAME could not select the Tutorial screen")
			rl.CloseWindow()
			os.exit(2)
		}
		gui_select_scenario_row(&viewer.gui, 0)
	}
	gui_screen_focused := false
	if gui_focus.screen != "" {
		gui_screen_focused = viewer_select_gui_screen(&viewer, gui_focus.screen)
		if !gui_screen_focused {
			// A requested screen that does not exist is an input error, not a
			// reason to silently cycle every screen.
			rl.CloseWindow()
			os.exit(2)
		}
	}
	// A screen outside the focused set is inspector content: give it the inspector
	// window instead of the game-sized one chosen before the screen was resolved.
	if viewer.gui_loaded && !viewer.gui.focused && game_presentation {
		rl.SetWindowSize(1280, 900)
	}
	frame := 0
	initial_map := viewer.map_index
	initial_animation := viewer.sprites.selected
	initial_remap := viewer.sprites.remap_index
	// Real time is read once per frame at the simulation point; the rate readout
	// counts the steps run over each second.
	sim_last_time := rl.GetTime()
	sim_rate_since := sim_last_time
	sim_rate_steps, sim_rate := 0, 0

	for !rl.WindowShouldClose() && !viewer.quit_requested {
		// Formatted labels and remap names live for one frame; nothing keeps a
		// temp allocation across frames, so the arena is reset each frame.
		free_all(context.temp_allocator)
		// Deterministic smoke navigation exercises lazy loading and destruction.
		// Normal interactive behavior remains entirely input-driven.
		if smoke == .Map {
			if frame == 1 {
				rl.SetWindowSize(1152, 864)
				viewer_cycle_selection(&viewer, 1)
			} else if frame == 2 {
				viewer.map_index = initial_map
				viewer_reload_map(&viewer)
				rl.SetWindowSize(1280, 900)
				viewer_center_map(&viewer)
			}
		} else if smoke == .Sprites {
			if frame == 1 {
				sprite_change_animation(&viewer.sprites, &viewer.assets, 1)
				sprite_change_remap(&viewer.sprites, &viewer.assets, 1)
			} else if frame == 2 {
				viewer.sprites.selected = initial_animation
				viewer.sprites.remap_index = initial_remap
				reload_sprite_textures(&viewer.sprites, &viewer.assets)
			}
		} else if smoke == .Game {
			// The smoke walks the real game path: list rows from the MVP folders, a
			// menu start, list clicks (single vs double), both content families, the
			// exit control and the return to the Tutorial screen.
			switch frame {
			case 0:
				// Extraction runs before the menus in the app; the smoke drains it here
				// so its frame-driven script keeps its timing.
				for viewer.extracting { viewer_extract_batch(&viewer, 5.0) }
				// Resolve every row through the same path the panel uses.
				viewer.gui.filter = .Tutorial
				for index in 0 ..< 4 {
					gui_select_scenario_row(&viewer.gui, index)
					if row, has_row := gui_selected_scenario(&viewer.gui); has_row {
						fmt.printfln("SMOKE GAME row=%d label=%q map=%q preview=%q", index, gui_display_text(row.name), row.map_path, row.preview_path)
					}
				}
				viewer.gui.filter = .Beginner
				for index in 0 ..< 5 {
					gui_select_scenario_row(&viewer.gui, index)
					if row, has_row := gui_selected_scenario(&viewer.gui); has_row {
						fmt.printfln("SMOKE GAME beginner=%d label=%q map=%q preview=%q", index, gui_display_text(row.name), row.map_path, row.preview_path)
					}
				}
				viewer.gui.filter = .Freeplay
				for index in 0 ..< 12 {
					gui_select_scenario_row(&viewer.gui, index)
					if row, has_row := gui_selected_scenario(&viewer.gui); has_row && index < 2 {
						fmt.printfln("SMOKE GAME freeplay=%d label=%q map=%q preview=%q", index, gui_display_text(row.name), row.map_path, row.preview_path)
					}
				}
				viewer.gui.filter = .Tutorial
				gui_select_scenario_row(&viewer.gui, 0)
			case 1:
				start_time := rl.GetTime()
				viewer.gui.menu_start_requested = true
				viewer.gui.pending_start_timer = start_time
			case 2:
				// The first mission parses its creature animations in batches; report the
				// batch cost so the loading behaviour stays measurable.
				batch_start := rl.GetTime()
				batch_before := viewer.loading_index
				viewer_load_creature_batch(&viewer, 2)
				fmt.printfln("SMOKE GAME loading batch %d->%d of %d in %.2fs (still loading=%v)", batch_before, viewer.loading_index, len(viewer.map_view.mission_creature_draws), rl.GetTime() - batch_start, viewer.loading)
				viewer_finish_loading(&viewer)
				fmt.printfln("SMOKE GAME loading frames=%d", viewer.loading_frames)
				if viewer.mode != .Game {
					fmt.eprintfln("SMOKE GAME menu start did not enter the session")
					rl.CloseWindow()
					os.exit(2)
				}
				os.make_directory_all("test-tmp")
				rl.TakeScreenshot("test-tmp/game-start.png")
				fmt.printfln("SMOKE GAME map=%s houses=%d creatures=%d start_seconds=%.2f", viewer.game_map, len(viewer.map_view.mission_houses), len(viewer.map_view.mission_creature_draws), rl.GetTime() - viewer.gui.pending_start_timer)
				// Sven at (51,118) is captured as a contractor, made a huntsman, and captured
				// again, now drawn as the huntsman type.
				if !smoke_select_settler(&viewer, 51, 118) { rl.CloseWindow(); os.exit(2) }
				sven_width, sven_height := game_view_size(&viewer)
				viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, 51, 118), viewer.camera.zoom, sven_width, sven_height)
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-sven-before.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, false)
				if !smoke_tutorial_jobs(&viewer) { rl.CloseWindow(); os.exit(2) }
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-sven-after.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, false)
				// Picking finds a creature by the sprite it was last drawn with, so the ring
				// is played once the capture has drawn Sven as the huntsman.
				if !smoke_tutorial_ring(&viewer) { rl.CloseWindow(); os.exit(2) }
				// The tutorial forbids most trades and houses; its chart lists the rest.
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-tutorial-chart.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, true)
				viewer.selected_creature = -1
				// Back to the Tutorial list for the click checks.
				viewer_set_mode(&viewer, .GUI)
				if !gui_select_screen_name(&viewer.gui, MENU_TUTORIAL_SCREEN) { rl.CloseWindow(); os.exit(2) }
				viewer.gui.filter = .Tutorial
				gui_select_scenario_row(&viewer.gui, 3)
				viewer.gui.pointer = rl.Vector2{-1, -1}
				_ = 0
			case 3:
				// The listbox geometry is recorded while drawing, so the clicks happen a
				// frame after the screen was drawn.
				if point, has_point := gui_menu_control_center(&viewer.gui, 0); has_point { _ = point }
				// Tutorial 1 is the row the crash report used.
				viewer.gui.pointer = rl.Vector2{430, 140}
				viewer.gui.pointer_fixed = true
				// Smoke runs start with hover disabled; the click checks need the pointer.
				viewer.gui.pointer_enabled = true
				_, _ = gui_menu_input(&viewer.gui, true, false, false)
				_, _ = gui_menu_input(&viewer.gui, false, true, false)
				single := viewer.gui.menu_start_requested
				_, _ = gui_menu_input(&viewer.gui, true, false, false)
				_, _ = gui_menu_input(&viewer.gui, false, true, false)
				double := viewer.gui.menu_start_requested
				// Leave the request set: the next viewer_update must start the mission
				// exactly as a real double-click does.
				viewer.gui.pointer = rl.Vector2{-1, -1}
				fmt.printfln("SMOKE GAME single click start=%v double click start=%v (expected false true)", single, double)
				if single || !double { rl.CloseWindow(); os.exit(2) }
			case 4:
				fmt.printfln("SMOKE GAME double click start_seconds=%.2f", rl.GetTime() - viewer.gui.pending_start_timer)
				viewer_finish_loading(&viewer)
				if viewer.mode != .Game {
					fmt.eprintfln("SMOKE GAME double click did not start the mission")
					rl.CloseWindow()
					os.exit(2)
				}
				smoke_require_supported_content(&viewer.map_view, "tutorial")
				fmt.printfln("SMOKE GAME double click started map=%s", viewer.game_map)
				// Both other content families start from their declarations.
				viewer.gui.filter = .Beginner
				gui_select_scenario_row(&viewer.gui, 0)
				if !viewer_start_selected_map(&viewer) || !entry_name_equal(viewer.game_map, "data_m/f_010.map") {
					fmt.eprintfln("SMOKE GAME beginner start reached %q", viewer.game_map)
					rl.CloseWindow()
					os.exit(2)
				}
				viewer_finish_loading(&viewer)
				// Bone Valley's 13 Indian soldiers, spearmen and archers draw from
				// Base_Charakter_2_packed, whose records start at bob 2800; read that way their
				// art is installed and nothing may lack art.
				smoke_require_known_absent_art(&viewer.map_view, "beginner", 0)
				fmt.printfln("SMOKE GAME beginner start map=%s houses=%d creatures=%d", viewer.game_map, len(viewer.map_view.mission_houses), len(viewer.map_view.mission_creature_draws))
				smoke_animals_report(&viewer, "f_010")
				// Capture the scripted woodcutter trainee, run him to his certificate, then
				// capture the new master with his Change Trade list, and the technology
				// chart, at the window size.
				if !smoke_select_settler(&viewer, 235, 154) { rl.CloseWindow(); os.exit(2) }
				view_width, view_height := game_view_size(&viewer)
				viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, 235, 154), viewer.camera.zoom, view_width, view_height)
				os.make_directory_all("test-tmp")
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-trainee.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, false)
				if !smoke_beginner_jobs(&viewer) { rl.CloseWindow(); os.exit(2) }
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, false)
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-menu.png", rl.GetScreenWidth(), rl.GetScreenHeight(), true, false)
				// At 1920x1080 the windows are drawn 1:1, as the original draws them, for a
				// pixel comparison with its screenshots.
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-1080.png", 1920, 1080, true, false, ring = true)
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-picking.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, false, picking = .Workplace)
				smoke_capture_jobs(&viewer, "test-tmp/game-jobs-chart.png", rl.GetScreenWidth(), rl.GetScreenHeight(), false, true)
				// The busiest workshop's window, with its workers.
				if !smoke_house_window(&viewer, smoke_busy_house(&viewer, .Workshop), "test-tmp/game-house-workshop", 1) { rl.CloseWindow(); os.exit(2) }
				// A house built through the build window, the preview and the builders
				// (viewer_construction.odin).
				if !smoke_construction(&viewer, "test-tmp/game-build") { rl.CloseWindow(); os.exit(2) }
				// One of player 0's inhabited houses closed by the forced exit and then
				// brought down, with the needs running (viewer_combat.odin).
				if !smoke_combat_house_occupied(&viewer) {
					fmt.eprintln("SMOKE GAME occupied house was not emptied, kept closed and taken down cleanly")
					rl.CloseWindow()
					os.exit(2)
				}
				viewer.selected_creature = -1
				viewer_set_mode(&viewer, .GUI)
			case 5:
				viewer.gui.filter = .Freeplay
				gui_select_scenario_row(&viewer.gui, 0)
				if !viewer_start_selected_map(&viewer) || !entry_name_equal(viewer.game_map, "data_m/f_001.map") {
					fmt.eprintfln("SMOKE GAME freeplay start reached %q", viewer.game_map)
					rl.CloseWindow()
					os.exit(2)
				}
				viewer_finish_loading(&viewer)
				smoke_require_supported_content(&viewer.map_view, "freeplay")
				fmt.printfln("SMOKE GAME freeplay start map=%s houses=%d creatures=%d", viewer.game_map, len(viewer.map_view.mission_houses), len(viewer.map_view.mission_creature_draws))
				smoke_animals_report(&viewer, "f_001")
				// The school's window, with the trades it teaches.
				if !smoke_house_window(&viewer, smoke_busy_house(&viewer, .School), "test-tmp/game-house-school") { rl.CloseWindow(); os.exit(2) }
				// Its shepherd shears one of his four sheep.
				if !smoke_shepherd_shears(&viewer) {
					fmt.eprintln("SMOKE GAME shepherd: no sheep shorn on f_001 in 600 s")
					rl.CloseWindow()
					os.exit(2)
				}
				viewer_set_mode(&viewer, .GUI)
			case 6:
				// The Main Menu's exit control is a real action; press it without acting
				// on the result so the smoke proves the routing.
				if gui_select_screen_name(&viewer.gui, MENU_MAIN_SCREEN) {
					if point, has_point := gui_menu_control_center(&viewer.gui, MENU_ID_MAIN_EXIT); has_point {
						viewer.gui.pointer = point
						viewer.gui.pointer_fixed = true
						_, _ = gui_menu_input(&viewer.gui, true, false, false)
						exit_step, _ := gui_menu_input(&viewer.gui, false, true, false)
						fmt.printfln("SMOKE GAME exit action=%v (expected Quit)", exit_step)
						if exit_step != .Quit { rl.CloseWindow(); os.exit(2) }
					}
				}
				viewer.gui.pointer = rl.Vector2{-1, -1}
				if !gui_select_screen_name(&viewer.gui, MENU_TUTORIAL_SCREEN) { rl.CloseWindow(); os.exit(2) }
				viewer.gui.filter = .Tutorial
				gui_select_scenario_row(&viewer.gui, 0)
			case 7:
				// The heaviest beginner map times one world draw so its cost is visible.
				viewer.gui.filter = .Beginner
				gui_select_scenario_row(&viewer.gui, 2)
				if viewer_start_selected_map(&viewer) {
					load_start := rl.GetTime()
					viewer_finish_loading(&viewer)
					load_seconds := rl.GetTime() - load_start
					if viewer.mode == .Game && viewer.map_loaded {
						terrain_start := rl.GetTime()
						draw_map_terrain(&viewer.map_view, &viewer.assets, &viewer.camera)
						terrain_seconds := rl.GetTime() - terrain_start
						start := rl.GetTime()
						draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, 0)
						rebuild_seconds := rl.GetTime() - start
						camera := viewer.camera
						start = rl.GetTime()
						draw_map_world(&viewer.map_view, &viewer.assets, &camera, 0)
						steady_seconds := rl.GetTime() - start
						panned := camera
						panned.x += 240
						start = rl.GetTime()
						draw_map_world(&viewer.map_view, &viewer.assets, &panned, 0)
						pan_seconds := rl.GetTime() - start
						select_width, select_height := game_view_size(&viewer)
						viewer_select_creature(&viewer, mission_drawable_creature_in_view(&viewer.map_view, &viewer.assets, &viewer.camera, select_width, select_height))
						capture_mission_layer(&viewer, "test-tmp/game-select.png")
						fmt.printfln("SMOKE GAME select creature=%d of %d", viewer.selected_creature, len(viewer.map_view.mission_creature_draws))
						{
							// The heart's draw point in game-select.png, for a pixel check: the
							// sprite's top-left lands at point + hotspot - (0, 46) times zoom.
							heart := &viewer.map_view.selection_heart
							selected := viewer.map_view.mission_creature_draws[viewer.selected_creature]
							world_x, world_y := creature_world_position(&viewer.map_view, selected)
							player := viewer.map_view.mission.creatures[selected.source].player
							gouraud := viewer.map_view.gouraud
							fmt.printfln(
								"SMOKE GAME select heart active=%v point=%.2f,%.2f zoom=%.2f player=%d colour=%d sprite=%d hotspot=%d,%d size=%dx%d brightness=%.3f gouraud=%d,%.3f,%.3f",
								heart.active, world_x * viewer.camera.zoom + viewer.camera.x,
								world_y * viewer.camera.zoom + viewer.camera.y + MAP_VIEW_OFFSET_Y, viewer.camera.zoom,
								player, player_colour(viewer.map_view.player_colors, player), selection_heart_sprite(200),
								heart.entry.hotspot_x, heart.entry.hotspot_y, heart.entry.width, heart.entry.height,
								selection_body_brightness(&viewer.map_view), gouraud.neutral, gouraud.lo, gouraud.hi,
							)
							if !heart.active || heart.creature != viewer.selected_creature {
								fmt.eprintln("SMOKE GAME the selected creature has no heart")
								rl.CloseWindow()
								os.exit(2)
							}
						}
						{
							// Click the sprite through the cover transform, exactly as a player
							// would, then click empty ground and confirm the selection clears.
							clicked := viewer.map_view.mission_creature_draws[viewer.selected_creature]
							world_x, world_y := creature_world_position(&viewer.map_view, clicked)
							layer_x := world_x * viewer.camera.zoom + viewer.camera.x
							layer_y := world_y * viewer.camera.zoom + viewer.camera.y + MAP_VIEW_OFFSET_Y - 12
							cover := aspect_cover_rect(int(rl.GetScreenWidth()), int(rl.GetScreenHeight()), select_width, select_height)
							scale := cover.width / f32(select_width)
							window_pointer := rl.Vector2{layer_x * scale + cover.x, layer_y * scale + cover.y}
							picked, picked_ok := viewer_mission_click(&viewer, window_pointer, int(rl.GetScreenWidth()), int(rl.GetScreenHeight()))
							_, ground_ok := viewer_mission_click(&viewer, rl.Vector2{cover.x + 2, cover.y + 2}, int(rl.GetScreenWidth()), int(rl.GetScreenHeight()))
							// Keep the clicked creature selected for the order that follows.
							viewer_select_creature(&viewer, picked)
							fmt.printfln(
								"SMOKE GAME click picked=%d ok=%v ground_cleared=%v",
								picked, picked_ok, !ground_ok,
							)
							if !picked_ok || ground_ok {
								fmt.eprintln("SMOKE GAME click did not select the creature and clear on ground")
								rl.CloseWindow()
								os.exit(2)
							}
						}
						// A left-click on one of player 0's houses selects it in the creature's
						// place; the creature is selected again afterwards for the order.
						if !smoke_house_selection(&viewer) { rl.CloseWindow(); os.exit(2) }
						if viewer.selected_creature >= 0 {
							// The order runs on the same update path the game uses, stepped with
							// a fixed delta so the result does not depend on wall-clock time.
							capture_mission_layer(&viewer, "test-tmp/game-order-before.png")
							ordered := viewer.map_view.mission_creature_draws[viewer.selected_creature]
							// Walk away from the settlement so the order is visible against open ground.
							target_x, target_y := ordered.x - 4, ordered.y - 3
							if viewer_order_move(&viewer, target_x, target_y) {
								// His own order; a second order on him reuses the same entry.
								move := viewer_move_of(&viewer, viewer.selected_creature)
								fmt.printfln(
									"SMOKE GAME order creature=%d from=%d,%d target=%d,%d speed=%.1f ticks=%d frames=%d animation=%s waypoints=%d",
									viewer.selected_creature, ordered.x, ordered.y, target_x, target_y,
									move.speed, move.ticks, move.walk_frames,
									viewer.map_view.animations.animations[move.walk_animation].name,
									len(move.waypoints),
								)
								// A settler's order follows a path over the economy's walk grid.
								if viewer_order_grid(&viewer, viewer.selected_creature) == nil || len(move.waypoints) < 2 {
									fmt.eprintln("SMOKE GAME the settler's walk order is not routed over the walk grid")
									rl.CloseWindow()
									os.exit(2)
								}
								step := f32(ANIMATION_FRAME_SECONDS)
								walk_captured := false
								reordered := false
								steps := 0
								for move.active && steps < 4000 {
									viewer_update_moves(&viewer, step)
									steps += 1
									// A second order mid-walk replaces the first; he must still
									// stand as he did before the first one when he arrives.
									if !reordered && steps == 10 && move.active {
										reordered = viewer_order_move(&viewer, target_x, target_y)
										move = viewer_move_of(&viewer, viewer.selected_creature)
									}
									if !walk_captured && f32(steps) * step >= move.duration * 0.5 {
										walking := viewer.map_view.mission_creature_draws[viewer.selected_creature]
										_, texture_ok := creature_texture(&viewer.map_view, &viewer.assets, viewer.selected_creature, walking.frame, false)
										world_x, world_y := creature_world_position(&viewer.map_view, walking)
										fmt.printfln(
											"SMOKE GAME walk frame=%d bob_offset=%d frames=%d texture_ok=%v unresolved_frames=%d at=%.0f,%.0f screen=%.0f,%.0f",
											walking.frame, move.walk_bob_offset, move.walk_frames, texture_ok,
											viewer.map_view.unresolved_frames, world_x, world_y,
											world_x * viewer.camera.zoom + viewer.camera.x,
											world_y * viewer.camera.zoom + viewer.camera.y + MAP_VIEW_OFFSET_Y,
										)
										capture_mission_layer(&viewer, "test-tmp/game-order-walk.png")
										walk_captured = true
									}
								}
								arrived := viewer.map_view.mission_creature_draws[viewer.selected_creature]
								world_x, world_y := creature_world_position(&viewer.map_view, arrived)
								fmt.printfln(
									"SMOKE GAME order landed screen=%.0f,%.0f",
									world_x * viewer.camera.zoom + viewer.camera.x,
									world_y * viewer.camera.zoom + viewer.camera.y + MAP_VIEW_OFFSET_Y,
								)
								// Compared with the draw as it stood before the first order, so a
								// walk frame saved as the stand pose cannot pass.
								stand_restored := arrived.animation == ordered.animation && arrived.frame == ordered.frame
								// Depth order follows the walk: he is sorted at the target cell.
								sorted_x, sorted_y, sorted_ok := map_world_creature_cell(&viewer.map_view, viewer.selected_creature)
								depth_follows := sorted_ok && sorted_x == target_x && sorted_y == target_y
								fmt.printfln(
									"SMOKE GAME order arrived=%v steps=%d at=%d,%d offset=%.1f,%.1f reordered=%v stand_restored=%v depth_cell=%d,%d",
									move.arrived, steps, arrived.x, arrived.y, arrived.offset_x, arrived.offset_y,
									reordered, stand_restored, sorted_x, sorted_y,
								)
								capture_mission_layer(&viewer, "test-tmp/game-order-after.png")
								if !move.arrived || arrived.x != target_x || arrived.y != target_y || !reordered || !stand_restored || !depth_follows {
									fmt.eprintfln("SMOKE GAME order did not land in the target cell in its stand pose")
									rl.CloseWindow()
									os.exit(2)
								}
								// Sent onto the nearest house's own cell, he walks to the open
								// cell beside it, never onto blocked ground on the way.
								if !smoke_order_onto_house(&viewer) {
									rl.CloseWindow()
									os.exit(2)
								}
								// A right-click goes where it is aimed on raised ground too: click
								// the highest visible empty cell through the window pointer and
								// the order must name that cell.
								{
									view_width, view_height := game_view_size(&viewer)
									window_width, window_height := int(rl.GetScreenWidth()), int(rl.GetScreenHeight())
									fit := aspect_cover_rect(window_width, window_height, view_width, view_height)
									scale := fit.width / f32(view_width)
									best_x, best_y, best_height := -1, -1, -1
									// visible_cell_range counts terrain vertices; cells are twice as fine.
									row_lo, row_hi, col_lo, col_hi := visible_cell_range(&viewer.camera, int(viewer.map_view.parsed.width) / 2, int(viewer.map_view.parsed.depth) / 2)
									for row in 2 * row_lo ..= min(2 * row_hi + 1, int(viewer.map_view.parsed.depth) - 1) {
										for col in 2 * col_lo ..< min(2 * col_hi, int(viewer.map_view.parsed.width)) {
											layer := map_screen_point(map_cell_world(&viewer.map_view, col, row), &viewer.camera)
											if layer.x < 60 || layer.x > f32(view_width) - 60 || layer.y < 120 || layer.y > f32(view_height) - 120 { continue }
											if _, taken := mission_creature_at(&viewer.map_view, layer, &viewer.camera); taken { continue }
											vertex := (row / 2) * (int(viewer.map_view.parsed.width) / 2) + col / 2
											if vertex < 0 || vertex >= len(viewer.map_view.heights) { continue }
											if height := int(viewer.map_view.heights[vertex]); height > best_height {
												best_x, best_y, best_height = col, row, height
											}
										}
									}
									aimed := false
									ordered_x, ordered_y := -1, -1
									if best_x >= 0 {
										layer := map_screen_point(map_cell_world(&viewer.map_view, best_x, best_y), &viewer.camera)
										pointer := rl.Vector2{fit.x + layer.x * scale, fit.y + layer.y * scale}
										viewer_right_click(&viewer, pointer, i32(window_width), i32(window_height))
										if aim := viewer_move_of(&viewer, viewer.selected_creature); aim != nil {
											// The cell the order names (a blocked one is reached beside it).
											ordered_x, ordered_y = aim.target_cell_x, aim.target_cell_y
											aimed = aim.active && aim.target_cell_x == best_x && aim.target_cell_y == best_y
										}
									}
									fmt.printfln("SMOKE GAME right-click aim cell=%d,%d height=%d ordered=%d,%d aimed=%v", best_x, best_y, best_height, ordered_x, ordered_y, aimed)
									if !aimed {
										fmt.eprintln("SMOKE GAME a right-click did not send the walker to the clicked cell")
										rl.CloseWindow()
										os.exit(2)
									}
								}
								// Leave an order unfinished: the next mission load must drop it
								// (checked when c1_01 starts).
								if !viewer_order_move(&viewer, ordered.x, ordered.y) {
									fmt.eprintfln("SMOKE GAME could not order creature %d back", viewer.selected_creature)
									rl.CloseWindow()
									os.exit(2)
								}
							} else {
								fmt.eprintfln("SMOKE GAME could not order creature %d", viewer.selected_creature)
								rl.CloseWindow()
								os.exit(2)
							}
						}
						// f_005's 20 Indian soldiers, spearmen and archers draw from
						// Base_Charakter_2_packed (first bob 2800), so nothing may lack art.
						smoke_require_known_absent_art(&viewer.map_view, "heavy", 0)
						if viewer.map_view.unresolved_creatures > 0 || viewer.map_view.unresolved_frames > 0 {
							fmt.eprintfln(
								"SMOKE GAME unresolved mission content (creatures=%d frames=%d)",
								viewer.map_view.unresolved_creatures, viewer.map_view.unresolved_frames,
							)
							rl.CloseWindow()
							os.exit(2)
						}
						row_min, row_max := visible_row_band(&viewer.camera)
						first := world_draw_lower_row(viewer.map_view.world_draws[:], row_min)
						rl.TakeScreenshot("test-tmp/heavy-map.png")
						fmt.printfln("SMOKE GAME heavy map=%s terrain_ms=%.1f load_s=%.2f elements=%d used=%d textures=%d draws=%d visible=%d sprite_draws=%d tex_switches=%d pages=%d gpu_tex=%d unresolved_creatures=%d unresolved_frames=%d unsupported_frames=%d unsupported_creatures=%d rebuild_iters=%d rebuild_ms=%.1f steady_ms=%.1f pan_ms=%.1f", viewer.game_map, terrain_seconds * 1000, load_seconds, len(viewer.map_view.landscape.elements), len(viewer.map_view.used_elements), len(viewer.map_view.textures), len(viewer.map_view.world_draws), len(viewer.map_view.visible_draws), viewer.map_view.sprite_draws, viewer.map_view.sprite_texture_switches, len(viewer.map_view.sprite_pages), viewer_map_gpu_textures(&viewer.map_view), viewer.map_view.unresolved_creatures, viewer.map_view.unresolved_frames, viewer.map_view.unsupported_frames, viewer.map_view.unsupported_creatures, rebuild_iterations, rebuild_seconds * 1000, steady_seconds * 1000, pan_seconds * 1000)
					}
					viewer_set_mode(&viewer, .GUI)
				}
			case 8:
				// Escape pops one screen: Tutorial -> Singleplayer -> Main Menu.
				_ = gui_select_screen_name(&viewer.gui, MENU_TUTORIAL_SCREEN)
				viewer.gui.menu_flow = Menu_Flow{
					current = MENU_TUTORIAL_SCREEN,
					depth = 2,
				}
				viewer.gui.menu_flow.history[0] = MENU_MAIN_SCREEN
				viewer.gui.menu_flow.history[1] = MENU_SINGLEPLAYER_SCREEN
				_, after_first := gui_menu_input(&viewer.gui, false, false, true)
				_ = gui_select_screen_name(&viewer.gui, after_first)
				_, after_second := gui_menu_input(&viewer.gui, false, false, true)
				_ = gui_select_screen_name(&viewer.gui, after_second)
				fmt.printfln("SMOKE GAME escape went %s -> %s", after_first, after_second)
				if !menu_screen_is(after_first, MENU_SINGLEPLAYER_SCREEN) || !menu_screen_is(after_second, MENU_MAIN_SCREEN) {
					rl.CloseWindow()
					os.exit(2)
				}
			case 9:
				// Read by job number, c1_01 places no creature without installed art (the
				// Indianer types it seemed to place came from the old 100 + index reading), so
				// it must be fully supported, as the beginner start now is. The smoke then
				// measures c1_04, which is fully supported too.
				if viewer_start_map(&viewer, "data_m/c1_01.map") {
					viewer_finish_loading(&viewer)
					smoke_require_supported_content(&viewer.map_view, "campaign c1_01")
					fmt.printfln("SMOKE GAME campaign c1_01 fully supported map=%s walk order dropped=%v", viewer.game_map, len(viewer.moves) == 0)
					if len(viewer.moves) > 0 {
						fmt.eprintln("SMOKE GAME a walk order from the previous mission survived the load")
						rl.CloseWindow()
						os.exit(2)
					}
					// The ship headquarters' settlement at the original's zoom, plain, for
					// comparison with an original in-game capture (docs/VISUAL_PARITY.md).
					ground_width, ground_height := game_view_size(&viewer)
					saved_camera := viewer.camera
					viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, 222, 128), 1.0, ground_width, ground_height)
					capture_mission_layer(&viewer, "test-tmp/game-c1-01-base.png")
					// The houses' ground overlay over the same settlement.
					viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, 222, 128), 1.4, ground_width, ground_height)
					viewer.show_ground = true
					capture_mission_layer(&viewer, "test-tmp/game-house-ground.png")
					viewer.show_ground = false
					viewer.camera = saved_camera
					// Needs: hunger rises, and a hungry settler eats (docs/NEEDS.md).
					if !smoke_needs(&viewer) {
						fmt.eprintln("SMOKE GAME needs: hunger did not rise or nobody ate")
						rl.CloseWindow()
						os.exit(2)
					}
				}
				// Ragnarok - The Last Stand (mvp/freeplay row 1): the base the mission opens
				// on, at its StartPos, plain and with the houses' ground.
				if viewer_start_map(&viewer, "data_m/f_001.map") {
					viewer_finish_loading(&viewer)
					mission := &viewer.map_view.mission
					fmt.printfln("SMOKE GAME last stand map=%s start=%d,%d houses=%d creatures=%d unresolved_houses=%d",
						viewer.game_map, mission.start_x, mission.start_y, len(mission.houses), len(mission.creatures), viewer.map_view.unresolved_houses)
					capture_mission_layer(&viewer, "test-tmp/game-last-stand-base.png")
					viewer.show_ground = true
					capture_mission_layer(&viewer, "test-tmp/game-last-stand-ground.png")
					viewer.show_ground = false
					// Zoomed out, the whole settlement round the start.
					wide_width, wide_height := game_view_size(&viewer)
					viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, mission.start_x, mission.start_y), 0.5, wide_width, wide_height)
					capture_mission_layer(&viewer, "test-tmp/game-last-stand-wide.png")
					// The fence below the base at the original's zoom, for comparison with
					// Screenshot (74): every post near the start and the rails it draws.
					view := &viewer.map_view
					fence_posts, fence_links, sum_x, sum_y := 0, 0, 0, 0
					for placement, i in view.placements.placements {
						if i >= len(view.fence_links) { break }
						element := view.element_for_name[placement.name_id] if int(placement.name_id) < len(view.element_for_name) else -1
						if element < 0 || view.landscape.elements[element].mode != LANDSCAPE_MODE_FENCE { continue }
						if abs(int(placement.x) - mission.start_x) > 40 || abs(int(placement.y) - mission.start_y) > 40 { continue }
						fence_posts += 1
						fence_links += card(view.fence_links[i])
						sum_x += int(placement.x)
						sum_y += int(placement.y)
						fmt.printfln("SMOKE GAME last stand fence post %d,%d links=%v", placement.x, placement.y, view.fence_links[i])
					}
					fmt.printfln("SMOKE GAME last stand fence posts=%d links=%d", fence_posts, fence_links)
					if fence_posts == 0 || fence_links == 0 {
						fmt.eprintln("SMOKE GAME last stand has no linked fence near the start")
						rl.CloseWindow()
						os.exit(2)
					}
					viewer.camera = map_focus_camera(map_cell_world(view, sum_x / fence_posts, sum_y / fence_posts), 1.0, wide_width, wide_height)
					capture_mission_layer(&viewer, "test-tmp/game-last-stand-fence.png")
				}
				// Tutorial i_003: its huntsman kills and brings a cadaver piece home, and
				// its well draws water (economy_hunting.odin, economy_wells.odin).
				if viewer_start_map(&viewer, "data_m/i_003.map") {
					viewer_finish_loading(&viewer)
					smoke_animals_report(&viewer, "i_003")
					if !smoke_hunter_and_well(&viewer) {
						fmt.eprintln("SMOKE GAME hunter and well: no kill brought home or no water drawn on i_003 in 600 s")
						rl.CloseWindow()
						os.exit(2)
					}
					// The tent now holds Pelt and Food: its window rows and its piles.
					if !smoke_hunter_tent_stock(&viewer) {
						fmt.eprintln("SMOKE GAME hunter tent stock: no goods rows or piles to show")
						rl.CloseWindow()
						os.exit(2)
					}
				}
				// Ice Age (f_009) gives the human the violet colour 5 with PlayerColor.
				if viewer_start_map(&viewer, "data_m/f_009.map") {
					viewer_finish_loading(&viewer)
					mission := &viewer.map_view.mission
					colours := viewer.map_view.player_colors
					fmt.printfln("SMOKE GAME ice age map=%s player colours=%v", viewer.game_map, colours[:5])
					if colours[0] != 5 || colours[1] != 0 || colours[2] != 8 || colours[3] != 3 || colours[4] != 4 {
						fmt.eprintln("SMOKE GAME ice age did not take its PlayerColor commands")
						rl.CloseWindow()
						os.exit(2)
					}
					ice_width, ice_height := game_view_size(&viewer)
					viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, mission.start_x, mission.start_y), 1.0, ice_width, ice_height)
					capture_mission_layer(&viewer, "test-tmp/game-ice-age.png")
				}
				if viewer_start_map(&viewer, "data_m/c1_04.map") {
					viewer_finish_loading(&viewer)
					if viewer.mode == .Game && viewer.map_loaded {
						start := rl.GetTime()
						draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, 0)
						rebuild := rl.GetTime() - start
						camera := viewer.camera
						start = rl.GetTime()
						draw_map_world(&viewer.map_view, &viewer.assets, &camera, 0)
						steady := rl.GetTime() - start
						panned := camera
						panned.x += 240
						start = rl.GetTime()
						draw_map_world(&viewer.map_view, &viewer.assets, &panned, 0)
						pan := rl.GetTime() - start
						if viewer.map_view.unresolved_creatures > 0 || viewer.map_view.unresolved_frames > 0 ||
						   viewer.map_view.unsupported_frames > 0 || viewer.map_view.unsupported_creatures > 0 {
							fmt.eprintfln(
								"SMOKE GAME campaign content not fully supported (creatures=%d frames=%d unsupported_creatures=%d unsupported_frames=%d)",
								viewer.map_view.unresolved_creatures, viewer.map_view.unresolved_frames,
								viewer.map_view.unsupported_creatures, viewer.map_view.unsupported_frames,
							)
							rl.CloseWindow()
							os.exit(2)
						}
						fmt.printfln("SMOKE GAME campaign map=%s draws=%d visible=%d unresolved_creatures=%d unresolved_frames=%d unsupported_frames=%d unsupported_creatures=%d rebuild_ms=%.1f steady_ms=%.1f pan_ms=%.1f", viewer.game_map, len(viewer.map_view.world_draws), len(viewer.map_view.visible_draws), viewer.map_view.unresolved_creatures, viewer.map_view.unresolved_frames, viewer.map_view.unsupported_frames, viewer.map_view.unsupported_creatures, rebuild * 1000, steady * 1000, pan * 1000)
					}
					viewer_set_mode(&viewer, .GUI)
				}
				// Combat: c1_10 has swordsmen I of player 0 and of player 2, whom player
				// 0 counts hostile (SetDiplomacy 0 2 30); player 2 answers once struck.
				if viewer_start_map(&viewer, "data_m/c1_10.map") {
					viewer_finish_loading(&viewer)
					if !smoke_combat(&viewer, "test-tmp/game-combat.png") {
						fmt.eprintln("SMOKE GAME combat did not land timed blows down to a death")
						rl.CloseWindow()
						os.exit(2)
					}
					if !smoke_combat_house(&viewer) {
						fmt.eprintln("SMOKE GAME house attack did not reach the forced exit and the fall")
						rl.CloseWindow()
						os.exit(2)
					}
					if !smoke_barracks(&viewer) {
						fmt.eprintln("SMOKE GAME barracks: recruiting and promoting through the barracks failed")
						rl.CloseWindow()
						os.exit(2)
					}
					if !smoke_tower(&viewer, "test-tmp/game-tower-arrow.png") {
						fmt.eprintln("SMOKE GAME tower: a stationed archer did not shoot and hit from inside")
						rl.CloseWindow()
						os.exit(2)
					}
					if !smoke_military_hud(&viewer, "test-tmp/game-military-hud.png") {
						fmt.eprintln("SMOKE GAME military: the HUD's counts do not match the session's soldiers")
						rl.CloseWindow()
						os.exit(2)
					}
					viewer_set_mode(&viewer, .GUI)
				} else {
					fmt.eprintln("SMOKE GAME combat: c1_10 did not start")
					rl.CloseWindow()
					os.exit(2)
				}
				_ = gui_select_screen_name(&viewer.gui, MENU_TUTORIAL_SCREEN)
				name, _ := gui_current_screen_name(&viewer.gui)
				if !menu_screen_is(name, MENU_TUTORIAL_SCREEN) {
					fmt.eprintfln("SMOKE GAME did not return to the Tutorial screen (got %s)", name)
					rl.CloseWindow()
					os.exit(2)
				}
				fmt.printfln("SMOKE GAME menu ok screen=%s", name)
			case 10:
				// The lobby (viewer_lobby.odin): a start on Bone Valley in the beginner
				// list opens it, through the same request a double-click makes.
				if !smoke_lobby_request(&viewer) { rl.CloseWindow(); os.exit(2) }
			case 11:
				// Every slot made Computer by clicking the human's type icon; the frame
				// then draws the spectator lobby.
				if !smoke_lobby_all_computer(&viewer) { rl.CloseWindow(); os.exit(2) }
			case 12:
				// The lobby as drawn, then Start: the script plays every tribe live for a
				// game minute and the spectator's orders are all refused.
				if !smoke_lobby_start(&viewer) { rl.CloseWindow(); os.exit(2) }
			}

		} else if smoke == .Menus {
			if !run_menu_flow_step(&viewer, frame) {
				rl.CloseWindow()
				os.exit(2)
			}
		} else if smoke == .GUI && !gui_screen_focused && len(viewer.gui.screens) > 0 {
			screen := frame / 2
			viewer.gui.selected = screen < len(viewer.gui.screens) ? screen : 0
		}
		// Smoke navigation reloads the map and recentres the camera, so a
		// requested focus is re-applied every frame until the capture settles.
		if focus.has && viewer.map_loaded && viewer.mode == .Map {
			zoom := focus.zoom > 0 ? focus.zoom : viewer.camera.zoom
			viewer.camera = map_focus_camera(focus.world, zoom, int(rl.GetScreenWidth()), int(rl.GetScreenHeight()))
		}
		if viewer.extracting { viewer_extract_batch(&viewer) }
		if viewer.loading { viewer_load_creature_batch(&viewer, viewer.load_batch) }
		// Input, the camera and the menus run once per drawn frame, and the commands
		// they give apply at once; game time then advances in fixed steps.
		delta := min(rl.GetFrameTime(), f32(0.1))
		viewer_update(&viewer, delta)
		viewer_jobs_frame(&viewer)
		now := rl.GetTime()
		// Deterministic runs step once per frame, never by wall-clock time.
		viewer_sim_frame(&viewer, smoke == .None ? now - sim_last_time : SIM_STEP)
		sim_last_time = now
		// Between steps, once a frame, so it answers in the menus and paused too.
		game_api_poll(&viewer.api, &viewer, viewer.computers[:])
		alpha := smoke == .None ? sim_clock_alpha(&viewer.sim) : 1
		if now - sim_rate_since >= 1 {
			sim_rate = int(math.round(f64(viewer.sim.steps - sim_rate_steps) / (now - sim_rate_since)))
			sim_rate_steps = viewer.sim.steps
			sim_rate_since = now
		}
		rl.BeginDrawing()
		frame_begin(&viewer)
		if viewer.extracting {
			rl.DrawText(
				fmt.ctprintf("Extracting game data  %d/%d", viewer.extract_index, len(viewer.extract_entries)),
				24, rl.GetScreenHeight() / 2, HUD_TEXT_SIZE, rl.RAYWHITE,
			)
			frame += 1
			frame_present(&viewer)
			continue
		}
		if viewer.loading {
			draw_loading_screen(&viewer)
			if smoke == .None { draw_fps_hud(sim_rate) }
			frame += 1
			frame_present(&viewer)
			continue
		}
		switch viewer.mode {
		case .Game:
			if viewer.map_loaded {
				game_time := smoke == .None ? rl.GetTime() : 0
				// The walker is drawn between his last two steps, and a followed settler
				// is centred where he is drawn, so neither moves in 60 Hz jumps.
				viewer_walk_render(&viewer, alpha)
				viewer_jobs_follow(&viewer)
				// The heart and pulse serve this world pass and the live view after it.
				prepare_selection_heart(&viewer, game_time)
				fit, source := draw_game_layer(&viewer, game_time)
				prepare_viewer_jobs(&viewer, game_time)
				minimap_prepare(&viewer)
				resume_frame_target()
				// Cover, not fit: the window is filled edge to edge so the mission never
				// shows black bars around the play area.
				rl.DrawTexturePro(viewer.game_layer.texture, source, fit, rl.Vector2{}, 0, rl.WHITE)
				// Under the windows and the chart, which cover it.
				draw_game_hud(&viewer)
				draw_viewer_jobs(&viewer, rl.GetScreenWidth(), rl.GetScreenHeight())
				draw_game_notices(&viewer)
				viewer.map_view.walker_alpha = 1
			} else {
				rl.DrawText("No mission map is loaded.", 24, 100, HUD_TEXT_SIZE, rl.ORANGE)
			}
		case .Map:
			if viewer.map_loaded {
				draw_map_terrain(&viewer.map_view, &viewer.assets, &viewer.camera)
				// Smoke captures pin the animation clock so landscape frames are
				// reproducible; interactive mode follows elapsed time.
				map_time := smoke == .None ? rl.GetTime() : 0
				// The map browser selects nothing, so no heart is left from a mission.
				viewer.map_view.selection_heart.active = false
				draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, map_time)
				name := ""
				if viewer.map_index >= 0 && viewer.map_index < len(viewer.maps) { name = viewer.maps[viewer.map_index] }
				// The map is drawn under the chrome, so the two HUD lines need
				// their own backdrop to stay readable over bright terrain.
				rl.DrawRectangle(0, 78, rl.GetScreenWidth(), 78, rl.Color{25, 31, 37, 215})
				label_buffer: [64]u8
				label := campaign_map_label(name, label_buffer[:])
				rl.DrawText(fmt.ctprintf("MAP %d/%d  %s  [%s]  %dx%d   zoom %.2f   unresolved %d/%d", viewer.map_index + 1, len(viewer.maps), label, name, viewer.map_view.parsed.width, viewer.map_view.parsed.depth, viewer.camera.zoom, viewer.map_view.unresolved_names, viewer.map_view.unresolved_frames), 16, 84, HUD_TEXT_SIZE, rl.RAYWHITE)
				rl.DrawText(fmt.ctprintf("TRANSITIONS drawn/matched %d/%d  unmatched %d  ambiguous %d  unsupported %d", viewer.map_view.transitions_drawn, viewer.map_view.transition_matches, viewer.map_view.transition_unmatched, viewer.map_view.transition_ambiguous, viewer.map_view.transition_unsupported), 16, 106, HUD_TEXT_SIZE, rl.RAYWHITE)
				if viewer.map_view.has_mission {
					rl.DrawText(fmt.ctprintf("MISSION script objects  houses %d (%d unresolved)  creatures %d (%d unresolved)  unmodelled commands %d", len(viewer.map_view.mission_houses), viewer.map_view.unresolved_houses, len(viewer.map_view.mission_creature_draws), viewer.map_view.unresolved_creatures, viewer.map_view.unmodelled_mission_commands), 16, 128, HUD_TEXT_SIZE, rl.RAYWHITE)
				} else {
					rl.DrawText("MISSION no script for this map", 16, 128, HUD_TEXT_SIZE, rl.GRAY)
				}
			} else {
				rl.DrawText("No supported official map was found.", 24, 100, HUD_TEXT_SIZE, rl.ORANGE)
			}
		case .Sprites:
			// Smoke captures pin the animation clock so the recorded frame is
			// reproducible; interactive mode follows elapsed time.
			sprite_time := smoke == .None ? rl.GetTime() : 0
			draw_sprite_view(&viewer.sprites, &viewer.assets, sprite_time)
		case .GUI:
			draw_gui_view(&viewer.gui, &viewer.assets)
		}
		// Viewer chrome belongs to the inspection modes; the game presentation
		// (menus and mission) carries no inspector text. The mission's only overlay is
		// the job panels, drawn above with the selected settler. The frame-rate HUD is
		// the only always-on readout and never appears in captures.
		if smoke == .None {
			inspector := viewer.mode == .Map || viewer.mode == .Sprites || (viewer.mode == .GUI && !viewer.gui.focused)
			if inspector { draw_viewer_chrome(&viewer) }
			if !viewer.extracting && !viewer.loading { draw_fps_hud(sim_rate, viewer.mode == .Game ? sim_clock_speed(&viewer.sim) : 0) }
		}
		frame_present(&viewer)
		if smoke == .Map || smoke == .Sprites {
			if frame == 4 {
				os.make_directory_all("test-tmp")
				rl.TakeScreenshot("test-tmp/viewer-smoke.png")
				if smoke == .Map {
					rl.TakeScreenshot("test-tmp/viewer-map.png")
					fmt.printfln("SMOKE MAP transitions drawn/matched=%d/%d unmatched=%d ambiguous=%d unsupported=%d", viewer.map_view.transitions_drawn, viewer.map_view.transition_matches, viewer.map_view.transition_unmatched, viewer.map_view.transition_ambiguous, viewer.map_view.transition_unsupported)
				}
			}
		} else if smoke == .Menus {
			// Odd frames are drawn with the state the previous release produced, so
			// the first capture shows a fully drawn frame instead of the empty one.
			if frame % 2 == 1 && (frame + 1) / 2 <= len(MENU_FLOW_SCRIPT) + 1 {
				os.make_directory_all("test-tmp")
				rl.TakeScreenshot(fmt.ctprintf("test-tmp/menu-flow-%d.png", (frame + 1) / 2))
			}
			// Screenshots read the framebuffer that was presented one frame earlier, so
			// the capture at frame 5 holds the hovered frame and the capture at frame 6
			// holds the frame where the Back control was pressed.
			if frame == 5 { rl.TakeScreenshot("test-tmp/menu-tutorial-idle.png") }
			if frame == 6 { rl.TakeScreenshot("test-tmp/menu-press.png") }
			if frame == len(MENU_FLOW_SCRIPT) * 2 + 2 {
				fmt.printfln("SMOKE MENUS ok transitions=%d", len(MENU_FLOW_SCRIPT))
			}
		} else if smoke == .GUI && gui_screen_focused {
			os.make_directory_all("test-tmp")
			// Capture after the presentation boundary so the recorded frame is
			// the one that shows the selected screen.
			if frame == 4 {
				rl.TakeScreenshot("test-tmp/viewer-smoke.png")
				rl.TakeScreenshot("test-tmp/viewer-gui-focus.png")
				name, _ := section_name(&viewer.gui.gui.definition.sections[viewer.gui.screens[viewer.gui.selected]])
				fmt.printfln("SMOKE GUI FOCUS %s state=%d pointer=%v unresolved=%d", name, viewer.gui.control_state, viewer.gui.pointer, viewer.gui.unresolved)
			}
		} else if smoke == .GUI {
			os.make_directory_all("test-tmp")
			screen := frame / 2
			if screen < len(viewer.gui.screens) && frame % 2 == 1 {
				rl.TakeScreenshot(fmt.ctprintf("test-tmp/gui-smoke-%02d.png", screen))
				name, _ := section_name(&viewer.gui.gui.definition.sections[viewer.gui.screens[screen]])
				fmt.printfln("SMOKE GUI %02d/%d %s unresolved=%d", screen + 1, len(viewer.gui.screens), name, viewer.gui.unresolved)
			} else if frame == len(viewer.gui.screens) * 2 + 2 {
				rl.TakeScreenshot("test-tmp/viewer-smoke.png")
			}
		}
		frame += 1
		if (smoke == .Map || smoke == .Sprites) && frame >= 5 { return }
		if smoke == .GUI && gui_screen_focused && frame >= 6 { return }
		if smoke == .Menus && frame >= len(MENU_FLOW_SCRIPT) * 2 + 3 { return }
		if smoke == .Game && frame >= 13 { return }
		if smoke == .GUI && frame >= len(viewer.gui.screens) * 2 + 3 { return }
	}
}
