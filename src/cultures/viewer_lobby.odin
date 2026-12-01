package cultures

import "core:fmt"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

// The lobby on screen (lobby.odin holds its state). It is drawn on the
// original's declared `MP Lobby` screen (gui.cif): the stone panel with the
// "Lobby" plaque, the map's picture and name in the parchment box, the chat
// list and input, the Start Game swords (id 146), the signpost (Back, 106) and
// the Viking with the shield are all the screen's own controls. gui.cif
// declares no player rows (the original fills them at runtime), so the rows
// are drawn here, at [A] positions, from gui_rahmen_packed.bmd sprites whose
// look was checked by eye (CULTURES_UI_FORMAT.md, Lobby).
//
// Start sets the local player (the human's slot, or none) and which players a
// computer plays; when the mission has loaded, each of those gets the scripted
// computer player (LOBBY_COMPUTER_PLAYER), which thinks once per game second as in the
// autoplay harness and orders only through player_command_apply.

LOBBY_CHAT_LISTBOX :: "Chat Listbox"
LOBBY_CHAT_BACK :: "Chat Back"
LOBBY_GUI_LIBRARY :: "GUI\\Graphics\\gui_rahmen_packed.bmd"

// Sprites of gui_rahmen_packed.bmd [D, read by eye]: a Viking helmet (the
// human), a computer screen and keyboard (a computer player) and a grey disc
// that the `Player Color <name>` palette sets colour.
LOBBY_SPRITE_HUMAN :: 67
LOBBY_SPRITE_COMPUTER :: 64
LOBBY_SPRITE_COLOUR :: 72
LOBBY_ICON_STYLE :: "Default"

// Row geometry in the 800x600 screen [A] (docs/TO_MEASURE.md): six rows fit
// between the plaque and the chat input (y 323).
LOBBY_ROW_LEFT :: 222
LOBBY_ROW_TOP :: 84
LOBBY_ROW_WIDTH :: 426
LOBBY_ROW_HEIGHT :: 38
LOBBY_ICON_WIDTH :: 40
// The name column holds two lines: the tribe's name (NameTribe) and, small
// below it, the chief (NameChief) and the tribe kind.
LOBBY_NAME_LEFT :: 264
LOBBY_NAME_WIDTH :: 328
LOBBY_COLOUR_LEFT :: 594
LOBBY_COLOUR_WIDTH :: 26
LOBBY_TEAM_LEFT :: 620
LOBBY_TEAM_WIDTH :: 28
LOBBY_TEXT_FONT :: "Papyrus16_NoBackground"
LOBBY_SMALL_FONT :: "Papyrus10_NoBackground"
// The chat list and the status line (the screen's "Error Text" field).
LOBBY_CHAT_RECT :: rl.Rectangle{195, 361, 445, 80}
LOBBY_STATUS_RECT :: rl.Rectangle{180, 455, 500, 30}

// The computer player a lobby Computer slot gets, and its seed.
LOBBY_COMPUTER_PLAYER :: "script" // config/ai/default.per (docs/AI.md, "Scripted computer players")
LOBBY_COMPUTER_SEED :: u32(1)

lobby_row_rect :: proc(index: int) -> rl.Rectangle {
	return rl.Rectangle{LOBBY_ROW_LEFT, f32(LOBBY_ROW_TOP + index * LOBBY_ROW_HEIGHT), LOBBY_ROW_WIDTH, LOBBY_ROW_HEIGHT - 2}
}

// lobby_type_rect is the slot's type icon, which a click cycles.
lobby_type_rect :: proc(index: int) -> rl.Rectangle {
	row := lobby_row_rect(index)
	return rl.Rectangle{row.x, row.y, LOBBY_ICON_WIDTH, row.height}
}

// lobby_slot_at is the slot whose type icon holds the point (screen
// coordinates), or -1.
lobby_slot_at :: proc(lobby: ^Lobby, point: rl.Vector2) -> int {
	for i in 0 ..< lobby.count {
		if rl.CheckCollisionPointRec(point, lobby_type_rect(i)) { return i }
	}
	return -1
}

// gui_lobby_click is a released left click on the lobby: a type icon cycles
// its slot. It reports whether the click hit one.
gui_lobby_click :: proc(view: ^Gui_View, release: bool) -> bool {
	if !release || view.lobby == nil || !view.lobby.active || !view.pointer_enabled { return false }
	index := lobby_slot_at(view.lobby, view.pointer)
	if index < 0 { return false }
	lobby_cycle(view.lobby, index)
	return true
}

// draw_lobby_rows draws the slots, the chat placeholder and the status line
// into the screen's layer (800x600 coordinates).
draw_lobby_rows :: proc(view: ^Gui_View, assets: ^Render_Assets, lobby: ^Lobby) {
	for i in 0 ..< lobby.count {
		slot := lobby.slots[i]
		row := lobby_row_rect(i)
		rl.DrawRectangleRec(row, rl.Color{0, 0, 0, 56})
		icon := rl.Rectangle{row.x, row.y, LOBBY_ICON_WIDTH, row.height}
		hovered := view.pointer_enabled && rl.CheckCollisionPointRec(view.pointer, icon)
		if hovered { rl.DrawRectangleRec(icon, rl.Color{255, 255, 255, 40}) }
		sprite := slot.kind == .Human ? LOBBY_SPRITE_HUMAN : LOBBY_SPRITE_COMPUTER
		if index, ok := gui_graphic(view, assets, LOBBY_GUI_LIBRARY, sprite, LOBBY_ICON_STYLE); ok {
			draw_gui_graphic_fitted(&view.graphics[index], icon, 1)
		}
		name_style := slot.kind == .Human ? GUI_LISTBOX_SELECTED_FONT_STYLE : GUI_LISTBOX_FONT_STYLE
		draw_gui_text(LOBBY_TEXT_FONT, name_style, slot.tribe_name, rl.Rectangle{LOBBY_NAME_LEFT, row.y, LOBBY_NAME_WIDTH, 24}, 1)
		detail := fmt.tprintf("%s - %s", slot.name, tribe_display_name(slot.tribe))
		draw_gui_text(LOBBY_SMALL_FONT, GUI_LISTBOX_FONT_STYLE, detail, rl.Rectangle{LOBBY_NAME_LEFT, row.y + 22, LOBBY_NAME_WIDTH, 14}, 1)
		if index, ok := gui_graphic(view, assets, LOBBY_GUI_LIBRARY, LOBBY_SPRITE_COLOUR, lobby_colour_palette(slot.colour)); ok {
			draw_gui_graphic_fitted(&view.graphics[index], rl.Rectangle{LOBBY_COLOUR_LEFT, row.y, LOBBY_COLOUR_WIDTH, row.height}, 1)
		}
		// The engine has no teams: every player keeps the mission's diplomacy.
		draw_gui_text(LOBBY_TEXT_FONT, GUI_LISTBOX_FONT_STYLE, "-", rl.Rectangle{LOBBY_TEAM_LEFT, row.y, LOBBY_TEAM_WIDTH, row.height}, 1)
	}
	// The chat needs the network game, which this build has not.
	draw_gui_text(LOBBY_SMALL_FONT, "Font Grey", "Chat is not available (no network game)", LOBBY_CHAT_RECT, 1)
	status: string
	if human := lobby_human(lobby); human >= 0 {
		slot := lobby.slots[human]
		status = fmt.tprintf("You play %s (%s). Click an icon to change who plays.", slot.name, slot.tribe_name)
	} else {
		status = "Spectator: the computer plays every tribe."
	}
	draw_gui_text(LOBBY_SMALL_FONT, GUI_LISTBOX_FONT_STYLE, status, LOBBY_STATUS_RECT, 1)
}

// viewer_on_lobby reports whether the menus show the lobby screen.
viewer_on_lobby :: proc(viewer: ^Viewer) -> bool {
	if !viewer.gui_loaded || !viewer.gui.focused { return false }
	screen, ok := gui_current_screen_name(&viewer.gui)
	return ok && menu_screen_is(screen, MENU_LOBBY_SCREEN)
}

// viewer_menu_step acts on a menu step (gui_menu_input): a screen change, the
// lobby's Start, or Quit.
viewer_menu_step :: proc(viewer: ^Viewer, step: Menu_Step, next: string) {
	switch step {
	case .Moved: _ = gui_select_screen_name(&viewer.gui, next)
	case .Start_Game: _ = viewer_lobby_start(viewer)
	case .Quit: viewer.quit_requested = true
	case .Ignored, .None:
	}
}

// viewer_selected_map_path is the map of the scenario row the menu shows.
viewer_selected_map_path :: proc(viewer: ^Viewer) -> (string, bool) {
	row, has_row := gui_selected_scenario(&viewer.gui)
	if !has_row {
		viewer_notice(viewer, "No scenario row is selected")
		return "", false
	}
	if row.map_path != "" { return preview_archive_path(row.map_path), true }
	stem, has_stem := gui_preview_stem(row.source)
	if !has_stem {
		viewer_notice(viewer, fmt.tprintf("%s has no map", row.name))
		return "", false
	}
	return fmt.tprintf("data_m/%s.map", stem), true
}

viewer_notice :: proc(viewer: ^Viewer, text: string) {
	delete(viewer.game_notice)
	viewer.game_notice = strings.clone(text)
	viewer.game_notice_until = rl.GetTime() + 3
}

// viewer_list_opens_lobby reports whether a start from this screen opens the
// lobby: the beginner scenarios and the free games do; the tutorials start at
// once, since they are single-player lessons.
viewer_list_opens_lobby :: proc(screen: string) -> bool {
	return menu_screen_is(screen, MENU_BEGINNER_SCREEN) || menu_screen_is(screen, MENU_NEW_SCENARIO_SCREEN)
}

// viewer_open_lobby builds the lobby of the selected row's mission and shows
// the lobby screen.
viewer_open_lobby :: proc(viewer: ^Viewer) -> bool {
	map_path, ok := viewer_selected_map_path(viewer)
	if !ok { return false }
	if viewer_map_index(viewer, map_path) < 0 {
		viewer_notice(viewer, fmt.tprintf("Map %s is not installed", map_path))
		return false
	}
	mission_path, path_ok := mission_path_for_map(map_path)
	if !path_ok { return false }
	bytes, found := render_asset_bytes(&viewer.assets, mission_path)
	if !found {
		bytes, found = render_asset_bytes(&viewer.assets, fmt.tprintf("%s.cif", map_path[:len(map_path) - 4]))
	}
	if !found {
		viewer_notice(viewer, fmt.tprintf("%s has no mission script", map_path))
		return false
	}
	mission, mission_error := parse_mission(bytes)
	defer destroy_mission(&mission)
	if mission_error != .None {
		viewer_notice(viewer, fmt.tprintf("%s: mission script rejected", map_path))
		return false
	}
	// The players' names come through the map's text file: the row's own source
	// (data_m\f_010txt.cif) or, for a row of our own content, beside the map.
	texts: Lobby_Texts
	defer delete(texts)
	definition: Definition
	has_definition := false
	defer if has_definition { destroy_definition(&definition) }
	stem := map_path[:len(map_path) - 4]
	candidates := [3]string{"", fmt.tprintf("%stxt.cif", stem), fmt.tprintf("%s_txt.cif", stem)}
	if row, has_row := gui_selected_scenario(&viewer.gui); has_row && strings.has_suffix(strings.to_lower(row.source, context.temp_allocator), "txt.cif") {
		candidates[0] = preview_archive_path(row.source)
	}
	for candidate in candidates {
		if candidate == "" { continue }
		text_bytes, text_found := render_asset_bytes(&viewer.assets, candidate)
		if !text_found { continue }
		parsed, text_error := parse_definition(text_bytes)
		if text_error != .None { destroy_definition(&parsed); continue }
		definition, has_definition = parsed, true
		lobby_read_texts(&definition, &texts)
		break
	}
	lobby_from_mission(&viewer.lobby, &mission, map_path, &texts)
	if viewer.lobby.count == 0 {
		viewer_notice(viewer, fmt.tprintf("%s has no players", map_path))
		destroy_lobby(&viewer.lobby)
		return false
	}
	viewer.gui.lobby = &viewer.lobby
	viewer.gui.lobby_filter = viewer.gui.filter
	menu_flow_open_lobby(&viewer.gui.menu_flow)
	return gui_select_screen_name(&viewer.gui, MENU_LOBBY_SCREEN)
}

// viewer_lobby_start starts the lobby's mission with its setup. The menus go
// back to the list, so leaving the mission returns there.
viewer_lobby_start :: proc(viewer: ^Viewer) -> bool {
	if !viewer.lobby.active { return false }
	setup := lobby_setup(&viewer.lobby)
	viewer.no_local_player = setup.spectator
	viewer.local_player = setup.spectator ? LOCAL_PLAYER : setup.local_player
	viewer.computer_slots = setup.computer
	if menu_screen_is(viewer.gui.menu_flow.current, MENU_LOBBY_SCREEN) {
		_, back := menu_flow_apply(&viewer.gui.menu_flow, .Back)
		_ = gui_select_screen_name(&viewer.gui, back)
	}
	return viewer_start_map(viewer, viewer.lobby.map_path)
}

// viewer_reset_players gives a mission started without the lobby the old
// setup: the human plays player 0 and no computer plays.
viewer_reset_players :: proc(viewer: ^Viewer) {
	viewer.no_local_player = false
	viewer.local_player = LOCAL_PLAYER
	viewer.computer_slots = {}
}

// viewer_begin_computers gives every Computer slot of the started mission its
// computer player; called once the mission's job session exists.
viewer_begin_computers :: proc(viewer: ^Viewer) {
	viewer_end_computers(viewer)
	if !viewer.jobs.active { return }
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !viewer.computer_slots[p] { continue }
		ai, known := computer_player_make(LOBBY_COMPUTER_PLAYER, p, LOBBY_COMPUTER_SEED)
		if !known { continue }
		viewer.computers[p] = ai
		viewer.computers_live = true
	}
}

viewer_end_computers :: proc(viewer: ^Viewer) {
	for &ai in viewer.computers {
		if ai.think != nil || ai.memory != nil { destroy_computer_player(&ai) }
	}
	viewer.computers_live = false
	viewer.computer_steps = 0
	destroy_player_view(&viewer.computer_view)
}

// ---------------------------------------------------------------- smoke

// smoke_lobby_request asks for a start on Bone Valley in the beginner list;
// the frame's viewer_update opens the lobby, as after a double-click.
smoke_lobby_request :: proc(viewer: ^Viewer) -> bool {
	if !gui_select_screen_name(&viewer.gui, MENU_BEGINNER_SCREEN) {
		fmt.eprintln("SMOKE LOBBY could not select the beginner list")
		return false
	}
	menu_flow_reset(&viewer.gui.menu_flow, MENU_BEGINNER_SCREEN)
	viewer.gui.filter = .Beginner
	gui_select_scenario_row(&viewer.gui, 0)
	viewer.gui.menu_start_requested = true
	return true
}

// smoke_lobby_all_computer checks the opened lobby and clicks the human's type
// icon, which leaves every slot Computer.
smoke_lobby_all_computer :: proc(viewer: ^Viewer) -> bool {
	lobby := &viewer.lobby
	if !viewer_on_lobby(viewer) || !lobby.active || viewer.mode != .GUI {
		fmt.eprintln("SMOKE LOBBY the start on the beginner list did not open the lobby")
		return false
	}
	fmt.printfln("SMOKE LOBBY map=%s slots=%d", lobby.map_path, lobby.count)
	for i in 0 ..< lobby.count {
		slot := lobby.slots[i]
		fmt.printfln("SMOKE LOBBY slot=%d player=%d tribe=%d (%s) colour=%d (%s) kind=%v tribe_name=%q chief=%q", i, slot.player, slot.tribe, tribe_display_name(slot.tribe), slot.colour, lobby_colour_palette(slot.colour), slot.kind, slot.tribe_name, slot.name)
	}
	if !entry_name_equal(lobby.map_path, "data_m/f_010.map") || lobby.count != 5 || lobby_human(lobby) != 0 {
		fmt.eprintln("SMOKE LOBBY expected Bone Valley's five slots with slot 0 Human")
		return false
	}
	// The names are the mission's (NameTribe / NameChief through f_010txt.cif).
	if lobby.slots[1].tribe_name != "The Steinthors" || lobby.slots[1].name != "Gunnar Steinthor" {
		fmt.eprintln("SMOKE LOBBY slot 1 is not the Steinthors led by Gunnar Steinthor")
		return false
	}
	icon := lobby_type_rect(lobby_human(lobby))
	viewer.gui.pointer = rl.Vector2{icon.x + icon.width / 2, icon.y + icon.height / 2}
	viewer.gui.pointer_fixed = true
	viewer.gui.pointer_enabled = true
	clicked := gui_lobby_click(&viewer.gui, true)
	viewer.gui.pointer = rl.Vector2{-1, -1}
	fmt.printfln("SMOKE LOBBY human icon click=%v humans=%d (expected true 0)", clicked, lobby_humans(lobby))
	return clicked && lobby_humans(lobby) == 0
}

// SMOKE_LOBBY_SECONDS is how long the spectator game runs: in the script
// autoplay of Bone Valley every faction has accepted orders by minute 1.
SMOKE_LOBBY_SECONDS :: 60

// smoke_lobby_start writes the lobby the last frame composed, presses the
// swords through the menu's click path, runs the spectator game and checks
// that every computer player's orders were applied and the spectator's own
// orders refused.
smoke_lobby_start :: proc(viewer: ^Viewer) -> bool {
	os.make_directory_all("test-tmp")
	if viewer.gui.layer.id != 0 {
		image := rl.LoadImageFromTexture(viewer.gui.layer.texture)
		if image.data != nil {
			rl.ImageFlipVertical(&image)
			rl.ExportImage(image, "test-tmp/game-lobby.png")
			rl.UnloadImage(image)
		}
	}
	point, has_point := gui_menu_control_center(&viewer.gui, MENU_ID_LOBBY_START)
	if !has_point {
		fmt.eprintln("SMOKE LOBBY the lobby screen has no Start Game control")
		return false
	}
	viewer.gui.pointer = point
	_, _ = gui_menu_input(&viewer.gui, true, false, false)
	step, next := gui_menu_input(&viewer.gui, false, true, false)
	viewer.gui.pointer = rl.Vector2{-1, -1}
	fmt.printfln("SMOKE LOBBY start action=%v (expected Start_Game)", step)
	if step != .Start_Game { return false }
	viewer_menu_step(viewer, step, next)
	viewer_finish_loading(viewer)
	if viewer.mode != .Game || !entry_name_equal(viewer.game_map, "data_m/f_010.map") {
		fmt.eprintfln("SMOKE LOBBY Start did not enter Bone Valley (mode %v map %q)", viewer.mode, viewer.game_map)
		return false
	}
	screen, _ := gui_current_screen_name(&viewer.gui)
	fmt.printfln("SMOKE LOBBY started map=%s local_player=%d computers_live=%v menus_back_on=%s", viewer.game_map, viewer_local_player(viewer), viewer.computers_live, screen)
	if viewer_local_player(viewer) != NO_LOCAL_PLAYER || !viewer.computers_live { return false }
	for i in 0 ..< viewer.lobby.count {
		p := viewer.lobby.slots[i].player
		if viewer.computers[p].think == nil {
			fmt.eprintfln("SMOKE LOBBY player %d has no computer player", p)
			return false
		}
	}
	viewer.sim_running = true
	for _ in 0 ..< SMOKE_LOBBY_SECONDS * 60 {
		free_all(context.temp_allocator)
		viewer_sim_step(viewer)
		viewer_computers_step(viewer)
	}
	all_ordered := true
	for i in 0 ..< viewer.lobby.count {
		p := viewer.lobby.slots[i].player
		ai := &viewer.computers[p]
		fmt.printfln("SMOKE LOBBY player=%d ai=%s orders_ok=%d refused=%d after %d s", p, ai.name, ai.commands_ok, ai.commands_refused, SMOKE_LOBBY_SECONDS)
		if ai.commands_ok == 0 { all_ordered = false }
	}
	if !all_ordered {
		fmt.eprintln("SMOKE LOBBY a computer player had no order applied")
		return false
	}
	// The running game around one of player 0's settlers.
	session := &viewer.jobs.session
	settler := -1
	for s, i in session.settlers {
		if s.player == 0 && !s.dead && settler_draw_index(viewer, i) >= 0 { settler = i; break }
	}
	if settler < 0 { fmt.eprintln("SMOKE LOBBY player 0 has no drawn settler"); return false }
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	view_width, view_height := game_view_size(viewer)
	viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, session.settlers[settler].x, session.settlers[settler].y), viewer.camera.zoom, view_width, view_height)
	viewer.selected_creature, viewer.selected_house = -1, -1
	smoke_capture_jobs(viewer, "test-tmp/game-lobby-running.png", width, height, false, false)
	// The spectator: that settler selected, his walk order and a right-click on
	// him do nothing, and the build menu is empty.
	viewer_select_creature(viewer, settler_draw_index(viewer, settler))
	moved := viewer_order_move(viewer, session.settlers[settler].x + 2, session.settlers[settler].y)
	click := viewer_right_click_settler(viewer, settler)
	takes := viewer_takes_walk_order(viewer)
	build_gui_refresh(viewer)
	built := len(viewer.jobs.build.menu)
	smoke_capture_jobs(viewer, "test-tmp/game-lobby-spectator.png", width, height, false, false)
	// Player 0's storage window opens as an own storage, so its stock shows
	// (viewer_sees_all), but its policy order is refused.
	house := -1
	for h, i in viewer.map_view.mission_houses {
		if h.player == 0 && house_window_kind(house_state(viewer, i), true) == .Storage { house = i; break }
	}
	owned_kind := house >= 0 ? house_kind(viewer, house) : House_Window_Kind{}
	policy_ok := true
	if house >= 0 {
		viewer_select_house(viewer, house)
		smoke_capture_jobs(viewer, "test-tmp/game-lobby-spectator-house.png", width, height, false, false)
		policy_ok, _ = viewer_player_command(viewer, viewer_local_player(viewer), Command_Store_Policy{workplace = house_workplace(viewer, house), good = 0, command = .Minimum_Up, step = 1})
		viewer_select_house(viewer, -1)
	}
	fmt.printfln("SMOKE LOBBY spectator walk=%v right_click=%v takes_walk=%v build_menu=%d storage=%d kind=%v policy=%v (expected false Nothing false 0 Storage false)", moved, click, takes, built, house, owned_kind, policy_ok)
	viewer.selected_creature = -1
	if moved || click != .Nothing || takes || built != 0 || owned_kind != .Storage || policy_ok { return false }
	return smoke_lobby_human(viewer)
}

// smoke_lobby_human starts the same lobby again with slot 2 (player 2, the
// Mayans) Human: he is the local player, plays without a computer, and his
// orders are taken while another player's are refused.
smoke_lobby_human :: proc(viewer: ^Viewer) -> bool {
	icon := lobby_type_rect(2)
	viewer.gui.pointer = rl.Vector2{icon.x + icon.width / 2, icon.y + icon.height / 2}
	clicked := gui_lobby_click(&viewer.gui, true)
	viewer.gui.pointer = rl.Vector2{-1, -1}
	if !clicked || lobby_human(&viewer.lobby) != 2 { fmt.eprintln("SMOKE LOBBY slot 2 did not become Human"); return false }
	if !viewer_lobby_start(viewer) { return false }
	viewer_finish_loading(viewer)
	player := viewer.lobby.slots[2].player
	ok := viewer.mode == .Game && viewer_local_player(viewer) == player && viewer.computers[player].think == nil
	for i in 0 ..< viewer.lobby.count {
		p := viewer.lobby.slots[i].player
		if p != player && viewer.computers[p].think == nil { ok = false }
	}
	session := &viewer.jobs.session
	own, other := -1, -1
	for s, i in session.settlers {
		if s.dead || settler_draw_index(viewer, i) < 0 { continue }
		if s.player == player && own < 0 { own = i }
		if s.player == 0 && other < 0 { other = i }
	}
	if own < 0 || other < 0 { fmt.eprintln("SMOKE LOBBY no settlers to order"); return false }
	viewer_select_creature(viewer, settler_draw_index(viewer, own))
	own_walk := viewer_order_move(viewer, session.settlers[own].x + 2, session.settlers[own].y)
	viewer_select_creature(viewer, settler_draw_index(viewer, other))
	other_walk := viewer_order_move(viewer, session.settlers[other].x + 2, session.settlers[other].y)
	viewer.selected_creature = -1
	fmt.printfln("SMOKE LOBBY human slot player=%d local_player=%d own_walk=%v other_walk=%v computers_ok=%v (expected %d true false true)", player, viewer_local_player(viewer), own_walk, other_walk, ok, player)
	viewer_set_mode(viewer, .GUI)
	return ok && own_walk && !other_walk
}

@(private = "file")
viewer_lobby_apply :: proc(user: rawptr, player: int, command: Player_Command) -> (bool, Command_Refusal) {
	return viewer_player_command((^Viewer)(user), player, command)
}

// viewer_computers_step runs after each simulation step: once per game second
// every computer player sees his view and gives his orders.
viewer_computers_step :: proc(viewer: ^Viewer) {
	if !viewer.computers_live { return }
	jobs := &viewer.jobs
	if !jobs.active || !jobs.economy.active { return }
	viewer.computer_steps += 1
	if viewer.computer_steps % int(COMPUTER_THINK_SECONDS * 60) != 0 { return }
	session := &jobs.session
	economy := &jobs.economy.economy
	combat_state := jobs.combat.active ? &jobs.combat.state : nil
	combat_rules := jobs.combat.active ? &jobs.combat.config.rules : nil
	for p in 0 ..< MAX_JOB_PLAYERS {
		if viewer.computers[p].think == nil { continue }
		player_view_build(&viewer.computer_view, p, session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
		computer_player_turn(&viewer.computers[p], &viewer.computer_view, viewer_lobby_apply, viewer)
	}
}
