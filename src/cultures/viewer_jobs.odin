package cultures

import "core:fmt"
import rl "vendor:raylib"
import "vendor:raylib/rlgl"

// The game session's job interface. The selected settler's window, the Change
// Trade list, the command ring and target picking use the original's own art
// (viewer_settler_gui.odin); the technology chart and the notices are our own
// presentation. Trade and house names come from the game's name tables, and
// the settler names from the mission's text file.
//
// Mouse: a right-click on one of player 0's settlers opens his command ring;
// one elsewhere sends the selection walking. Keys, with one of player 0's
// settlers selected: B change trade and F8 technology chart, as in the manual's
// key table [M 16.1]; E assign a workplace (the manual's A pans the camera in
// this viewer); 1-4 spend a bonus point on strength, stamina, rhetoric or
// piety. Escape closes the chart, the trade list, a waiting command, the ring
// or, last, the selected house's window (viewer_house_gui.odin).
// Clicks and the wheel over a window do not reach the map.

Job_View :: struct {
	session:            Job_Session,
	active:             bool,
	creature_names:     Language_Table,
	has_creature_names: bool,
	house_names:        Language_Table,
	has_house_names:    bool,
	// The settler name lists (humannames.cif), read once.
	names:              Human_Names,
	has_names:          bool,
	texts:             Mission_Texts,
	has_texts:          bool,
	chart:              bool,
	gui:                Ingame_Gui,
	trade:              Trade_Window,
	ring:               Settler_Ring,
	picking:            Job_Picking,
	picking_settler:    int,
	// The merchant's post being picked (0 first, 1 second).
	picking_post:       int,
	// The observe button: the camera keeps that settler in the middle until the
	// selection changes, as the original's flag lives on his window.
	follow:             bool,
	follow_settler:     int,
	// The settler window's live view and the objects it last drew.
	mini_view:          rl.RenderTexture,
	mini_draws:         [dynamic]int,
	// The pointer as the windows last saw it, for their hover and pressed looks.
	last_pointer:       rl.Vector2,
	pointer_down:       bool,
	// The open list's rows.
	options:            [dynamic]Trade_Option,
	notice:             [160]u8,
	notice_length:      int,
	notice_until:       f64,
	// The job each settler is drawn as; a settler whose job changes takes on the
	// look of the new job's creature type.
	shown_jobs:         [dynamic]int,
	// The selected house's window (viewer_house_gui.odin).
	house:              House_Window,
	// Goods, production and the walkers who carry them (viewer_economy.odin).
	economy:            Viewer_Economy,
	// Soldiers' attacks, life and death (viewer_combat.odin).
	combat:             Viewer_Combat,
	// The build window and the house being placed (viewer_build_gui.odin).
	build:              Build_Gui,
	// The road tool and the selected road marker (viewer_road_tool.odin).
	road:               Road_Tool,
}

JOB_PANEL_TEXT :: 18
JOB_PANEL_LINE :: 22
JOB_PANEL_BACK :: rl.Color{18, 22, 26, 225}
JOB_PANEL_EDGE :: rl.Color{120, 104, 64, 255}
JOB_TEXT :: rl.Color{236, 232, 220, 255}
JOB_TEXT_DIM :: rl.Color{130, 130, 124, 255}
JOB_TEXT_GOLD :: rl.Color{240, 200, 90, 255}

// job_text formats into a caller buffer and NUL-terminates it, so drawing needs
// no allocation.
@(private = "file")
job_text :: proc(buffer: []u8, format: string, args: ..any) -> cstring {
	text := fmt.bprintf(buffer[:len(buffer) - 1], format, ..args)
	buffer[len(text)] = 0
	return cstring(raw_data(buffer))
}

job_notice :: proc(jobs: ^Job_View, format: string, args: ..any) {
	text := fmt.bprintf(jobs.notice[:len(jobs.notice) - 1], format, ..args)
	jobs.notice_length = len(text)
	jobs.notice_until = rl.GetTime() + 4
}

// begin_viewer_jobs starts the job session for the mission that just loaded.
// Missions without placed people or houses have no session.
begin_viewer_jobs :: proc(viewer: ^Viewer) {
	end_viewer_jobs(viewer)
	viewer.victory = {}
	viewer.paused = false
	jobs := &viewer.jobs
	view := &viewer.map_view
	if !viewer.map_loaded || !view.has_mission || !view.has_creature_set || !view.has_house_set { return }
	levels, levels_found := render_asset_bytes(&viewer.assets, JOB_DESCRIPTIONS_PATH)
	tribes, tribes_found := render_asset_bytes(&viewer.assets, TRIBES_PATH)
	if !levels_found || !tribes_found { return }
	// The name lists are read once; a missing file leaves every name "#<NO NAME>".
	if !jobs.has_names {
		if bytes, found := render_asset_bytes(&viewer.assets, HUMAN_NAMES_PATH); found {
			names, error := parse_human_names(bytes)
			if error == .None { jobs.names, jobs.has_names = names, true } else { destroy_human_names(&names) }
		}
	}
	if error := begin_job_session(&jobs.session, &view.mission, &view.creature_set, &view.house_set, levels, tribes, names = jobs.has_names ? &jobs.names : nil); error != .None {
		destroy_job_session(&jobs.session)
		fmt.eprintfln("JOBS: job tables rejected (%v)", error)
		return
	}
	jobs.active = true
	begin_viewer_economy(viewer)
	begin_viewer_combat(viewer)
	// The scripted workers' signs show from the mission's first frame.
	rebuild_house_signs(view, &jobs.session)
	clear(&jobs.shown_jobs)
	for settler in jobs.session.settlers { append(&jobs.shown_jobs, settler.jobs.job) }
	if !jobs.has_creature_names {
		if bytes, found := render_asset_bytes(&viewer.assets, CREATURE_NAMES_PATH); found {
			table, error := parse_language_table(bytes)
			if error == .None { jobs.creature_names, jobs.has_creature_names = table, true } else { destroy_language_table(&table) }
		}
	}
	if !jobs.has_house_names {
		if bytes, found := render_asset_bytes(&viewer.assets, HOUSE_NAMES_PATH); found {
			table, error := parse_language_table(bytes)
			if error == .None { jobs.house_names, jobs.has_house_names = table, true } else { destroy_language_table(&table) }
		}
	}
	if path, has_path := mission_text_path(&view.mission); has_path {
		defer delete(path)
		if bytes, found := render_asset_bytes(&viewer.assets, path); found {
			texts, error := parse_mission_texts(bytes)
			if error == .None { jobs.texts, jobs.has_texts = texts, true } else { destroy_mission_texts(&texts) }
		}
	}
}

// close_job_windows closes everything a settler opened.
close_job_windows :: proc(jobs: ^Job_View) {
	jobs.trade.open = false
	jobs.trade.dragging = false
	jobs.ring.open = false
	jobs.picking = .None
	jobs.follow = false
	jobs.build.open = false
	jobs.build.placing = false
	road_tool_stop(jobs)
	jobs.road.has_marker = false
}

// end_viewer_jobs drops the session; it borrows from the map view, so this runs
// before the view is destroyed.
end_viewer_jobs :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	end_viewer_combat(viewer)
	end_viewer_economy(viewer)
	if jobs.active { destroy_job_session(&jobs.session) }
	// The signs name the session's settlers.
	clear(&viewer.map_view.house_signs)
	clear(&viewer.map_view.house_banners)
	if jobs.has_texts { destroy_mission_texts(&jobs.texts) }
	jobs.active = false
	jobs.has_texts = false
	jobs.chart = false
	close_job_windows(jobs)
	jobs.house = House_Window{house = -1}
	jobs.notice_until = 0
}

destroy_viewer_jobs :: proc(viewer: ^Viewer) {
	end_viewer_jobs(viewer)
	destroy_viewer_economy(viewer)
	jobs := &viewer.jobs
	delete(jobs.options)
	delete(jobs.build.menu)
	destroy_road_tool(&jobs.road)
	delete(jobs.shown_jobs)
	delete(jobs.mini_draws)
	if jobs.has_creature_names { destroy_language_table(&jobs.creature_names) }
	if jobs.has_house_names { destroy_language_table(&jobs.house_names) }
	if jobs.has_names { destroy_human_names(&jobs.names) }
	destroy_ingame_gui(&jobs.gui)
	if jobs.mini_view.id != 0 { rl.UnloadRenderTexture(jobs.mini_view) }
	jobs^ = Job_View{}
}

// viewer_selected_settler maps the selected creature draw to its settler.
viewer_selected_settler :: proc(viewer: ^Viewer) -> int {
	return viewer_draw_settler(viewer, viewer.selected_creature)
}

// viewer_draw_settler maps a creature draw to its settler, -1 for none.
viewer_draw_settler :: proc(viewer: ^Viewer, index: int) -> int {
	if !viewer.jobs.active { return -1 }
	if index < 0 || index >= len(viewer.map_view.mission_creature_draws) { return -1 }
	settler, ok := job_session_settler_for_source(&viewer.jobs.session, viewer.map_view.mission_creature_draws[index].source)
	return ok ? settler : -1
}

// job_name returns the game's name for a job, without the master mark ("[ ").
job_name :: proc(jobs: ^Job_View, job: int) -> string {
	name := job_raw_name(jobs, job)
	if len(name) >= 2 && name[0] == '[' && name[1] == ' ' { return name[2:] }
	return name
}

job_workplace_name :: proc(jobs: ^Job_View, workplace: int) -> string {
	place := &jobs.session.workplaces[workplace]
	if name, found := house_jobs_display_name(jobs, place.house); found { return name }
	return place.name
}

// house_jobs_display_name: a house type's shown name, the engine's name for a
// variant the texts do not name (TRIBE_VARIANT_NAMES), else its NameText row
// in the game's language; false when it has neither.
house_jobs_display_name :: proc(jobs: ^Job_View, house: int) -> (string, bool) {
	if house < 0 || house >= len(jobs.session.book.houses) { return "", false }
	row := &jobs.session.book.houses[house]
	if row.engine_name != "" { return row.engine_name, true }
	if jobs.has_house_names && row.has_name_text {
		if name, found := language_table_entry(&jobs.house_names, row.name_text); found { return name, true }
	}
	return "", false
}

job_settler_name :: proc(jobs: ^Job_View, settler: int) -> (string, bool) {
	entry := &jobs.session.settlers[settler]
	// SetCreatureName overwrites the name drawn at creation.
	if entry.has_name && jobs.has_texts {
		if text, found := mission_text(&jobs.texts, entry.name_text); found { return human_name_text(text), true }
	}
	if entry.name_length > 0 { return job_session_generated_name(entry), true }
	return "", false
}

// viewer_sync_settler_looks redraws every settler whose job changed as the new
// job's creature type: in the data each job is its own type, with its own walk
// style and remap [D], so a contractor who becomes a huntsman carries a spear
// instead of a hammer. The woodcutter's trainee and master types share walk
// style and remap, so his certificate leaves the look as it was.
//
// A settler on a walk order keeps his look until he arrives, since the walk
// restores the stand pose it started from; the change applies on the next
// frame after that. The new walk style is what his next order walks with.
//
// Each change drops the draw's cache keys but leaves their textures loaded
// until the mission ends; changes come from player orders and certificates,
// not every frame.
viewer_sync_settler_looks :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	view := &viewer.map_view
	for &settler, i in jobs.session.settlers {
		if i >= len(jobs.shown_jobs) || jobs.shown_jobs[i] == settler.jobs.job { continue }
		draw_index := -1
		for draw, d in view.mission_creature_draws {
			if draw.source == settler.source { draw_index = d; break }
		}
		if draw_index >= 0 && viewer_walking(viewer, draw_index) { continue }
		old_job := jobs.shown_jobs[i]
		jobs.shown_jobs[i] = settler.jobs.job
		if draw_index < 0 { continue }
		type_index, known := job_type_index(&jobs.session.book, settler.jobs.job)
		if !known || type_index >= len(view.creature_set.types) { continue }
		creature_type := &view.creature_set.types[type_index]
		if !creature_type.has_walk_type { continue }
		animation, animation_ok := creature_stand_animation(&view.animations, &view.walks, creature_type.walk_type)
		if !animation_ok { continue }
		draw := &view.mission_creature_draws[draw_index]
		// The person keeps their own colours: a new trade changes clothes' shape, not
		// their colours. Frames are cached per library and bob, shared by everyone,
		// so the new animation's frames need nothing dropped.
		entry := &view.animations.animations[animation]
		draw.animation = animation
		draw.frame = entry.bob_offset + entry.bobs[0]
		draw.remap = creature_type.remap_name
		draw.walk_type = creature_type.walk_type
		ranges := map_player_overlay_ranges(view, settler.player)
		old_flags := creature_type.master_type
		if old_index, old_known := job_type_index(&jobs.session.book, old_job); old_known && old_index < len(view.creature_set.types) {
			old_flags = view.creature_set.types[old_index].master_type
		}
		draw.head, draw.cap = regrow_person_overlays(old_flags, creature_type.master_type, settler.source, ranges, draw.head, draw.cap)
		// A new type recomputes the job hat (0x45a8fb -> 0x45c09d).
		draw.job_hat = job_hat_overlay(creature_type.master_type, creature_type.master_job, ranges)
	}
}

// announce_job_events turns the latest update's education events for player
// 0's settlers into one notice: the settler and trade when there is one event,
// a count otherwise. Other players' settlers learn too, unannounced.
@(private = "file")
announce_job_events :: proc(jobs: ^Job_View, local_player := LOCAL_PLAYER) {
	own, certificates, bonus_points := 0, 0, 0
	last: Job_Event
	last_certificate := -1
	for event in jobs.session.events {
		if jobs.session.settlers[event.settler].player != local_player { continue }
		own += 1
		last = event
		switch event.kind {
		case .None:
		case .Certificate: certificates += 1; last_certificate = event.job
		case .Bonus_Point: bonus_points += 1
		}
	}
	if own == 0 { return }
	if own == 1 {
		who, named := job_settler_name(jobs, last.settler)
		if !named { who = "A settler" }
		switch last.kind {
		case .None:
		case .Certificate: job_notice(jobs, "%s has earned the master certificate: %s", who, job_name(jobs, last.job))
		case .Bonus_Point: job_notice(jobs, "%s has earned a bonus point", who)
		}
		return
	}
	if certificates > 0 {
		job_notice(jobs, "%d master certificates (last: %s) and %d other bonus points earned", certificates, job_name(jobs, last_certificate), bonus_points)
	} else {
		job_notice(jobs, "%d settlers have earned a bonus point", bonus_points)
	}
}

// viewer_jobs_take_escape closes, in turn, the technology chart, the trade
// list, a command waiting for its target, the ring and a house window that is
// drawn (selection and GUI art in place), instead of leaving the mission [A].
// It reports whether Escape was used.
viewer_jobs_take_escape :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	if !jobs.active { return false }
	switch {
	case jobs.chart: jobs.chart = false
	case jobs.trade.open: jobs.trade.open = false; jobs.trade.dragging = false
	case jobs.build.open: jobs.build.open = false
	case jobs.build.placing: jobs.build.placing = false
	case jobs.road.active: road_tool_stop(jobs)
	case jobs.picking != .None: jobs.picking = .None
	case jobs.ring.open: jobs.ring.open = false
	case viewer.selected_house >= 0:
		// Last, the selected house's window, which closes with the selection.
		if _, shown := viewer_house_window(viewer); !shown || !job_gui_ready(viewer) { return false }
		viewer_select_house(viewer, -1)
	case: return false
	}
	return true
}

// viewer_takes_walk_order reports whether a right-click may send the selected
// creature walking. Nothing behind the technology chart takes orders, and
// another player's settler refuses them as he refuses the job keys. A creature
// that is not a settler of the session can still be walked.
viewer_takes_walk_order :: proc(viewer: ^Viewer) -> bool {
	if viewer.selected_creature < 0 { return false }
	jobs := &viewer.jobs
	if !jobs.active { return true }
	if jobs.chart { return false }
	// A spectator (no local player) gives no walk orders.
	if viewer_local_player(viewer) < 0 { return false }
	settler := viewer_selected_settler(viewer)
	return settler < 0 || jobs.session.settlers[settler].player == viewer_local_player(viewer)
}

// viewer_right_click handles a right-click (released where it was pressed): on
// one of player 0's settlers it selects him and opens his ring at the mouse
// (0x44c1f3); on an enemy it orders the selected soldier to attack; on any
// other creature it does nothing, never a walk (0x4324b5 -> 0x4328b9); on the
// ground or a landscape object it sends the selection walking and closes the
// ring.
viewer_right_click :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) {
	jobs := &viewer.jobs
	view_width, view_height := game_view_size(viewer)
	layer := game_pointer_to_layer(pointer, int(window_width), int(window_height), view_width, view_height)
	if jobs.active && !jobs.chart {
		if picked, ok := mission_creature_at(&viewer.map_view, layer, &viewer.camera); ok {
			// A creature that is not one of the session's settlers (an animal, a
			// critter) takes no order either (the original only clicks).
			settler, found := job_session_settler_for_source(&jobs.session, viewer.map_view.mission_creature_draws[picked].source)
			if !found { return }
			switch viewer_right_click_settler(viewer, settler) {
			case .Select:
				viewer_select_creature(viewer, picked)
				if job_gui_ready(viewer) { open_settler_ring(jobs, settler, pointer) }
			case .Attack:
				jobs.ring.open = false
			case .Nothing:
			}
			return
		}
		// A house under the cursor never becomes a walk either (0x43300b): a
		// hostile foreign house is attacked by the selected soldier, anything
		// else does nothing (an own house's order 0x1e is not built).
		if picked, ok := mission_house_at_layer(&viewer.map_view, &viewer.assets, layer, &viewer.camera); ok {
			if viewer_right_click_house(viewer, viewer_workplace_of_house(viewer, picked)) == .Attack { jobs.ring.open = false }
			return
		}
		// A child takes no Go to; a right-click on the ground deselects him instead
		// (0x4324b5).
		if selected := viewer_selected_settler(viewer); selected >= 0 && settler_class(&jobs.session.book, jobs.session.settlers[selected].jobs.job) == .Child {
			viewer.selected_creature = -1
			jobs.ring.open = false
			return
		}
	}
	if !viewer_takes_walk_order(viewer) { return }
	jobs.ring.open = false
	target_x, target_y := map_view_cell_at_layer(&viewer.map_view, layer, &viewer.camera)
	_ = viewer_order_move(viewer, target_x, target_y)
}

// Job_Keys are the job keys pressed this frame; the live loop reads them from
// raylib and the smoke test supplies its own. Escape reaches the live loop
// through viewer_jobs_take_escape, before the session would leave the mission.
Job_Keys :: struct {
	trade, workplace, chart: bool,
	// The build window (C [A]; construction.md §1).
	build:                   bool,
	// The road tool (R [A]; the manual's S scrolls the camera here).
	road:                    bool,
	bonus:                   [Characteristic]bool,
}

job_keys_from_raylib :: proc() -> Job_Keys {
	keys := Job_Keys{
		trade     = rl.IsKeyPressed(.B),
		workplace = rl.IsKeyPressed(.E),
		chart     = rl.IsKeyPressed(.F8),
		build     = rl.IsKeyPressed(.C),
		road      = rl.IsKeyPressed(.R),
	}
	bonus_keys := [Characteristic]rl.KeyboardKey{.Strength = .ONE, .Stamina = .TWO, .Rhetoric = .THREE, .Piety = .FOUR}
	for key, characteristic in bonus_keys { keys.bonus[characteristic] = rl.IsKeyPressed(key) }
	return keys
}

// viewer_jobs_frame reads the job keys once per drawn frame; the session itself
// advances in viewer_jobs_sim_step.
viewer_jobs_frame :: proc(viewer: ^Viewer) {
	viewer_jobs_step(viewer, job_keys_from_raylib())
	// Between sim steps: a changed config/combat.yaml takes effect.
	viewer_combat_watch_config(viewer)
	// ...and a changed config/economy.yaml gives the stores their new totals.
	viewer_economy_watch_config(viewer)
}

// viewer_jobs_sim_step advances the session by one simulation step and announces
// what player 0's settlers learnt in it. Each update replaces the event list, so
// the announcement belongs to the step. Signs and looks follow at once: a walk
// order given after a certificate takes the new walk style.
viewer_jobs_sim_step :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	if !jobs.active { return }
	job_session_update(&jobs.session, f32(SIM_STEP))
	// Finished work teaches (0x45b6f8), so the economy's certificates belong to
	// the same step's announcement.
	viewer_economy_sim_step(viewer)
	// Site steps and repairs reach combat's conditions before it strikes.
	viewer_construction_push_hp(viewer)
	// Babies born in the step get their draws and combat bodies first.
	viewer_sync_new_settlers(viewer)
	// Combat moves soldiers' walkers and draws over the economy's poses.
	viewer_combat_sim_step(viewer)
	// Blows reach the economy's conditions; sites' draws follow their steps.
	viewer_construction_pull_hp(viewer)
	viewer_sync_houses(viewer)
	announce_job_events(jobs, viewer_local_player(viewer))
	announce_needs_events(viewer)
	viewer_check_victory(viewer)
	announce_economy_events(viewer)
	rebuild_house_signs(&viewer.map_view, &jobs.session)
	viewer_sync_settler_looks(viewer)
}

// viewer_jobs_follow keeps a followed settler in the middle of the view. It runs
// once the frame's steps are done, at the point he is drawn.
viewer_jobs_follow :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || viewer.loading || jobs.chart || !jobs.follow { return }
	viewer_centre_on_settler(viewer, viewer.selected_creature)
}

viewer_jobs_step :: proc(viewer: ^Viewer, keys: Job_Keys) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || viewer.loading {
		jobs.chart = false
		close_job_windows(jobs)
		return
	}
	session := &jobs.session
	// Assignments and trades change on clicks and as the session runs; the sign
	// list is a cheap walk over the settlers, so it follows them every frame.
	rebuild_house_signs(&viewer.map_view, session)
	defer viewer_sync_settler_looks(viewer)
	if keys.chart { jobs.chart = !jobs.chart }
	// The chart covers the windows, so nothing behind it takes orders.
	if jobs.chart { return }
	// The build window needs no selection, only the GUI art.
	if keys.build && job_gui_ready(viewer) { build_gui_toggle(viewer, rl.GetScreenWidth(), rl.GetScreenHeight()) }
	if keys.road && job_gui_ready(viewer) {
		if jobs.road.active { road_tool_stop(jobs) } else { road_tool_start(viewer) }
	}
	selected := viewer_selected_settler(viewer)
	// Every window belongs to the selected settler and closes with the selection.
	if jobs.trade.open && jobs.trade.settler != selected { jobs.trade.open = false }
	if jobs.ring.open && jobs.ring.settler != selected { jobs.ring.open = false }
	if jobs.picking != .None && jobs.picking_settler != selected { jobs.picking = .None }
	if jobs.follow && jobs.follow_settler != selected { jobs.follow = false }
	local := selected >= 0 && session.settlers[selected].player == viewer_local_player(viewer)
	if !local || !job_gui_ready(viewer) { return }
	job := session.settlers[selected].jobs.job
	if keys.trade {
		if jobs.trade.open && jobs.trade.kind == .Change_Trade {
			jobs.trade.open = false
		} else if !job_takes_trades(&session.book, job) || !open_trade_window(jobs, .Change_Trade, selected, -1, jobs.last_pointer, rl.GetScreenWidth(), rl.GetScreenHeight()) {
			// Women, children and soldiers take no trade [M 11.9].
			job_notice(jobs, "A %s takes no trade", job_name(jobs, job))
		}
	}
	if keys.workplace {
		if jobs.picking == .Workplace {
			jobs.picking = .None
		} else if settler_takes_workplaces(&session.book, job) {
			start_picking(jobs, .Workplace, selected)
		} else {
			job_notice(jobs, "A %s takes no workplace", job_name(jobs, job))
		}
	}
	for pressed, characteristic in keys.bonus {
		if pressed { _, _ = viewer_player_command(viewer, viewer_local_player(viewer), Command_Spend_Bonus{settler = selected, characteristic = characteristic}) }
	}
}

// viewer_jobs_pointer lets the mouse use the job windows, in window coordinates.
// It reports whether the pointer is over one of them (the chart covers the whole
// window), so the caller keeps that click, wheel or right-click off the map.
viewer_jobs_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, screen_width, screen_height: i32) -> (over: bool) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || viewer.loading { return false }
	jobs.last_pointer = pointer.position
	jobs.pointer_down = pointer.left_down
	if jobs.chart { return true }
	// Windows that cannot be drawn take no input.
	if !job_gui_ready(viewer) { return false }
	return build_gui_pointer(viewer, pointer, screen_width, screen_height) || settler_gui_pointer(viewer, pointer, screen_width, screen_height) || house_gui_pointer(viewer, pointer, screen_width, screen_height)
}

// JOB_CHART_FOOT is the strip below the chart's rows: its frame and a notice.
JOB_CHART_FOOT :: 80

@(private = "file")
draw_job_chart :: proc(jobs: ^Job_View, houses: ^House_Set, screen_width, screen_height: i32, player := LOCAL_PLAYER) {
	session := &jobs.session
	book := &session.book
	tribe := &session.tribes[clamp(player, 0, MAX_JOB_PLAYERS - 1)]
	buffer: [256]u8
	// The chart lists what the mission can still give the tribe: trades and
	// houses its forbids and allowed ranges leave reachable [M 14.2.10].
	reach := tribe_obtainable(book, tribe)
	tree := make([dynamic]Trade_Option)
	defer delete(tree)
	job_trade_order(book, &tree)
	trades := make([dynamic]Trade_Option)
	defer delete(trades)
	for node in tree {
		if tribe_trade_open(book, &reach, node.job) { append(&trades, node) }
	}
	description, has_description := find_tribe(book, tribe.tribe)
	shown_houses := make([dynamic]string)
	defer delete(shown_houses)
	if has_description {
		for name in description.allowed_houses {
			if house_available(book, &reach, name) { append(&shown_houses, name) }
		}
	}
	rows := max(len(trades), (len(shown_houses) + 1) / 2) + 2
	line := clamp((screen_height - 40 - JOB_CHART_FOOT) / i32(rows), 12, JOB_PANEL_LINE)
	size := line - 4
	rl.DrawRectangle(20, 20, screen_width - 40, screen_height - 40, rl.Color{12, 14, 16, 235})
	rl.DrawRectangleLines(20, 20, screen_width - 40, screen_height - 40, JOB_PANEL_EDGE)
	rl.DrawText("Technology chart: lit = available, [dark] = not yet (F8 closes)", 36, 30, size, JOB_TEXT_GOLD)
	// Trades in tree order; each lit once open to the tribe now.
	y := 30 + line * 2
	for node in trades {
		open := tribe_trade_open(book, tribe, node.job)
		master, has_master := job_certificate(book, node.job)
		mastered := has_master && job_set_has(tribe.mastered, master)
		spaces := "            "
		indent := min(node.depth, 6) * 2
		format := open ? "%s%s%s" : "%s[%s]%s"
		rl.DrawText(job_text(buffer[:], format, spaces[:indent], job_name(jobs, node.job), mastered ? " - master" : ""), 36, y, size, open ? JOB_TEXT : JOB_TEXT_DIM)
		y += line
	}
	column := screen_width / 2 - 40
	for name, i in shown_houses {
		open := house_available(book, tribe, name)
		label := name
		if index, found := find_house(houses, name); found {
			if text, text_found := house_jobs_display_name(jobs, index); text_found { label = text }
		}
		row := i32(i / 2)
		x := column + i32(i % 2) * ((screen_width - column - 40) / 2)
		format := open ? "%s" : "[%s]"
		rl.DrawText(job_text(buffer[:], format, label), x, 30 + line * (2 + row), size, open ? JOB_TEXT : JOB_TEXT_DIM)
	}
}

// Smoke helpers: window points for things in the mission layer, and clicks
// through viewer_game_pointer, the live loop's path.

@(private = "file")
smoke_layer_to_window :: proc(viewer: ^Viewer, layer: rl.Vector2, width, height: i32) -> rl.Vector2 {
	view_width, view_height := game_view_size(viewer)
	fit := aspect_cover_rect(int(width), int(height), view_width, view_height)
	scale := fit.width / f32(view_width)
	return rl.Vector2{fit.x + layer.x * scale, fit.y + layer.y * scale}
}

// smoke_settler_pointer is a window point on a settler's body, 12 pixels above
// his feet.
@(private)
smoke_settler_pointer :: proc(viewer: ^Viewer, draw_index: int, width, height: i32) -> rl.Vector2 {
	world_x, world_y := creature_world_position(&viewer.map_view, viewer.map_view.mission_creature_draws[draw_index])
	camera := &viewer.camera
	layer := rl.Vector2{world_x * camera.zoom + camera.x, (world_y - 12) * camera.zoom + camera.y + MAP_VIEW_OFFSET_Y}
	return smoke_layer_to_window(viewer, layer, width, height)
}

@(private = "file")
smoke_click :: proc(viewer: ^Viewer, point: rl.Vector2, width, height: i32) -> bool {
	return viewer_game_pointer(viewer, Game_Pointer{position = point, left_pressed = true, left_down = true}, width, height)
}

@(private = "file")
rect_centre :: proc(rect: rl.Rectangle) -> rl.Vector2 {
	return rl.Vector2{rect.x + rect.width / 2, rect.y + rect.height / 2}
}

// smoke_click_trade_row wheels the open list until the row is shown, then clicks it.
@(private = "file")
smoke_click_trade_row :: proc(viewer: ^Viewer, row: int, width, height: i32) -> (wheel_steps: int, clicked: bool) {
	jobs := &viewer.jobs
	if !jobs.trade.open || row < 0 || row >= len(jobs.options) { return 0, false }
	scale := ingame_gui_scale(height)
	count := len(jobs.options)
	inside := jobs.trade.origin + rl.Vector2{TRADE_WINDOW_WIDTH / 2, TRADE_LIST_Y + 20} * f32(scale)
	for (row < jobs.trade.first || row >= jobs.trade.first + TRADE_VISIBLE_ROWS) && wheel_steps < count {
		_ = viewer_game_pointer(viewer, Game_Pointer{position = inside, wheel = row < jobs.trade.first ? 1 : -1}, width, height)
		wheel_steps += 1
	}
	if row < jobs.trade.first || row >= jobs.trade.first + TRADE_VISIBLE_ROWS { return wheel_steps, false }
	return wheel_steps, smoke_click(viewer, trade_list_row_centre(jobs.trade.origin, scale, jobs.trade.first, count, row), width, height)
}

// smoke_tutorial_jobs checks Tutorial 1's job setup, where the script names two
// contractors and the briefing asks to make Sven a huntsman: he may take the
// trade, and since the mission places no huntsman's tent, no workplace takes him.
smoke_tutorial_jobs :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	if !jobs.active { fmt.eprintln("SMOKE GAME jobs: no session for the tutorial"); return false }
	session := &jobs.session
	sven := -1
	for _, i in session.settlers {
		if name, named := job_settler_name(jobs, i); named && name == "Sven" { sven = i }
	}
	if sven < 0 || viewer_selected_settler(viewer) != sven { fmt.eprintln("SMOKE GAME jobs: Sven is not named and selected"); return false }
	start_job := session.settlers[sven].jobs.job
	sven_draw := settler_draw_index(viewer, sven)
	if sven_draw < 0 { fmt.eprintln("SMOKE GAME jobs: Sven has no draw"); return false }
	start_animation := viewer.map_view.mission_creature_draws[sven_draw].animation
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	scale := ingame_gui_scale(height)

	// B opens Change Trade at the mouse; a click on the huntsman's row chooses it,
	// and he goes straight on to choosing a workplace, as for most trades.
	mouse := rl.Vector2{f32(width) / 3, f32(height) / 4}
	_ = viewer_game_pointer(viewer, Game_Pointer{position = mouse}, width, height)
	viewer_jobs_step(viewer, Job_Keys{trade = true})
	opened := jobs.trade.open && jobs.trade.kind == .Change_Trade && jobs.trade.origin == trade_window_place(mouse, width, height, scale)
	options := len(jobs.options)
	huntsman := -1
	for option, i in jobs.options { if option.job == 56 { huntsman = i } }
	wheel_steps, clicked := smoke_click_trade_row(viewer, huntsman, width, height)
	picks_workplace := jobs.picking == .Workplace && !jobs.trade.open
	notice := string(jobs.notice[:jobs.notice_length])
	// The huntsman type walks with a spear, the contractor with a hammer.
	viewer_sync_settler_looks(viewer)
	animation := viewer.map_view.mission_creature_draws[sven_draw].animation
	fmt.printfln("SMOKE GAME jobs tutorial settlers=%d sven job=%d (%s) list=%v rows=%d huntsman at=%d wheel=%d clicked=%v now job=%d (%s) look animation %d -> %d picks workplace=%v notice=%q forbidden jobs=%d",
		len(session.settlers), start_job, job_name(jobs, start_job), opened, options, huntsman, wheel_steps, clicked,
		session.settlers[sven].jobs.job, job_name(jobs, session.settlers[sven].jobs.job), start_animation, animation, picks_workplace, notice, session.report.forbidden_jobs)
	// Escape gives up the waiting command; no tent takes a huntsman anyway.
	escape_cancels := viewer_jobs_take_escape(viewer) && jobs.picking == .None

	// Re-choosing his current trade leaves it, and the notice, as they were.
	notice_before := jobs.notice
	notice_length := jobs.notice_length
	viewer_jobs_step(viewer, Job_Keys{trade = true})
	current := -1
	for option, i in jobs.options { if option.current { current = i } }
	_, current_clicked := smoke_click_trade_row(viewer, current, width, height)
	kept := current_clicked && session.settlers[sven].jobs.job == 56 && !jobs.trade.open && jobs.picking == .None &&
		jobs.notice_length == notice_length && jobs.notice == notice_before

	// The chart takes Escape first and blocks the job keys and walk orders while it
	// is open; Sven, player 0's settler, takes a walk order before it opens.
	walks_before := viewer_takes_walk_order(viewer)
	viewer_jobs_step(viewer, Job_Keys{chart = true})
	viewer_jobs_step(viewer, Job_Keys{trade = true})
	chart_blocks := walks_before && jobs.chart && !jobs.trade.open && !viewer_takes_walk_order(viewer)
	escaped := viewer_jobs_take_escape(viewer) && !jobs.chart && !viewer_jobs_take_escape(viewer)
	// Every trade of the data's tree, trainee and master, has its row in the
	// original's order table.
	tree := make([dynamic]Trade_Option)
	defer delete(tree)
	job_trade_order(&session.book, &tree)
	unlisted := 0
	for node in tree {
		if _, _, listed := trade_order_place(node.job); !listed { unlisted += 1 }
		if master, has_master := job_certificate(&session.book, node.job); has_master {
			if _, _, listed := trade_order_place(master); !listed { unlisted += 1 }
		}
	}
	fmt.printfln("SMOKE GAME jobs tutorial escape cancels picking=%v current trade kept=%v chart blocks keys=%v escape closes chart=%v trades %d unlisted=%d", escape_cancels, kept, chart_blocks, escaped, len(tree), unlisted)
	return start_job == 55 && opened && huntsman >= 0 && clicked && session.settlers[sven].jobs.job == 56 && picks_workplace &&
		animation != start_animation && escape_cancels && kept && chart_blocks && escaped && len(tree) > 0 && unlisted == 0
}

// smoke_tutorial_ring plays the selected settler's ring with the mouse (Sven,
// now a huntsman without a workplace): a right-click on him selects him and
// opens it with Go to, Assign workplace and Change profession; Change
// profession opens the trade list and its close box closes it; Go to waits for
// a click on the ground and sends him there. A click on his window must leave
// the selection, one on open ground must clear it.
smoke_tutorial_ring :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	sven := viewer_selected_settler(viewer)
	if sven < 0 { fmt.eprintln("SMOKE GAME jobs: no settler selected for the ring"); return false }
	sven_draw := viewer.selected_creature
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	scale := ingame_gui_scale(height)
	on_sven := smoke_settler_pointer(viewer, sven_draw, width, height)
	viewer.selected_creature = -1
	viewer_right_click(viewer, on_sven, width, height)
	commands, count := settler_ring_commands(&jobs.session, sven)
	ring_opens := jobs.ring.open && viewer_selected_settler(viewer) == sven && jobs.ring.centre == on_sven &&
		count >= 3 && commands[0] == .Go_To && commands[1] == .Assign_Workplace && commands[2] == .Change_Profession

	_ = smoke_click(viewer, rect_centre(ring_coin_rect(2, on_sven, scale)), width, height)
	trade_from_ring := !jobs.ring.open && jobs.trade.open
	close := jobs.trade.origin + rl.Vector2{f32(TRADE_CLOSE_BUTTON[0] + TRADE_CLOSE_BUTTON[2] / 2), f32(TRADE_CLOSE_BUTTON[1] + TRADE_CLOSE_BUTTON[3] / 2)} * f32(scale)
	_ = smoke_click(viewer, close, width, height)
	closes := !jobs.trade.open

	viewer_right_click(viewer, on_sven, width, height)
	_ = smoke_click(viewer, rect_centre(ring_coin_rect(0, on_sven, scale)), width, height)
	go_to := jobs.picking == .Walk && !jobs.ring.open
	target := on_sven - rl.Vector2{120, 0} * f32(scale)
	_ = smoke_click(viewer, target, width, height)
	walks := jobs.picking == .None && viewer_walking(viewer, sven_draw) && viewer_selected_settler(viewer) == sven
	// He stops at once, so the captures after this show him where he stood.
	for &move in viewer.moves {
		if !move.active { continue }
		draw := &viewer.map_view.mission_creature_draws[move.draw_index]
		draw.animation = move.stand_animation
		draw.frame = move.stand_frame
		move.active = false
	}

	viewer_right_click(viewer, on_sven, width, height)
	escape_closes := viewer_jobs_take_escape(viewer) && !jobs.ring.open

	class := settler_class(&jobs.session.book, jobs.session.settlers[sven].jobs.job)
	window := settler_window_origin(class, width, height, scale) + rl.Vector2{60, 150} * f32(scale)
	selected_before := viewer.selected_creature
	window_taken := smoke_click(viewer, window, width, height)
	selection_kept := viewer.selected_creature == selected_before
	// The window's top-left corner is open ground in this view.
	ground_taken := smoke_click(viewer, rl.Vector2{2, 2}, width, height)
	ground_cleared := !ground_taken && viewer.selected_creature != selected_before
	viewer_select_creature(viewer, selected_before)
	fmt.printfln("SMOKE GAME jobs tutorial ring: opens=%v commands=%d change profession opens list=%v close box=%v go to picks=%v walks=%v escape closes=%v window takes click=%v selection kept=%v ground clears=%v",
		ring_opens, count, trade_from_ring, closes, go_to, walks, escape_closes, window_taken, selection_kept, ground_cleared)
	return ring_opens && trade_from_ring && closes && go_to && walks && escape_closes && window_taken && selection_kept && ground_cleared
}

// smoke_beginner_jobs runs the f_010 woodcutter trainee the script sets to work
// at (235,154) until he earns his certificate, in simulation steps: he fells,
// carries wood home and learns from each delivery (smoke_economy_trainee).
smoke_beginner_jobs :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	if !jobs.active { fmt.eprintln("SMOKE GAME jobs: no session for f_010"); return false }
	session := &jobs.session
	trainee := -1
	for settler, i in session.settlers {
		if settler.x == 235 && settler.y == 154 { trainee = i }
	}
	if trainee < 0 || session.settlers[trainee].workplace < 0 { fmt.eprintln("SMOKE GAME jobs: f_010 trainee not at work"); return false }
	tribe := &session.tribes[session.settlers[trainee].player]
	before := job_set_has(tribe.mastered, 7)
	seconds, delivered := smoke_economy_trainee(viewer, trainee, 50)
	entry := &session.settlers[trainee]
	certified := entry.jobs.job == 7 && entry.jobs.bonus_points == 1 && job_set_has(tribe.mastered, 7) && delivered
	fmt.printfln("SMOKE GAME jobs beginner trainee job=%d after %ds bonus=%d tribe woodcutter master before=%v after=%v scripted workplaces=%d (%d fit)",
		entry.jobs.job, seconds, entry.jobs.bonus_points, before, job_set_has(tribe.mastered, 7), session.report.scripted_work, session.report.scripted_fitting)
	if viewer_selected_settler(viewer) != trainee { fmt.eprintln("SMOKE GAME jobs: f_010 trainee not selected"); return false }
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	scale := ingame_gui_scale(height)

	// His ring offers Detach workplace, which frees him. He has walked off to
	// work, so the view follows him first, and his pose is cached as a drawn
	// frame would cache it (only drawn layers can be clicked).
	had := entry.workplace
	him := settler_draw_index(viewer, trainee)
	viewer_centre_on_settler(viewer, him)
	_, _ = creature_texture(&viewer.map_view, &viewer.assets, him, viewer.map_view.mission_creature_draws[him].frame, false)
	on_him := smoke_settler_pointer(viewer, him, width, height)
	viewer_right_click(viewer, on_him, width, height)
	commands, count := settler_ring_commands(session, trainee)
	detach := -1
	for command, i in commands[:count] { if command == .Detach_Workplace { detach = i } }
	if detach >= 0 { _ = smoke_click(viewer, rect_centre(ring_coin_rect(detach, on_him, scale)), width, height) }
	released := detach >= 0 && entry.workplace < 0 && !jobs.ring.open

	// E waits for a workplace; a click on his woodcutter's tent sends him back.
	viewer_jobs_step(viewer, Job_Keys{workplace = true})
	picks := jobs.picking == .Workplace
	camera := viewer.camera
	place := &session.workplaces[had]
	world := map_cell_world(&viewer.map_view, place.x, place.y)
	viewer_centre_on_world(viewer, f32(world.x), f32(world.y))
	tent := smoke_layer_to_window(viewer, map_screen_point(world, &viewer.camera), width, height)
	_ = smoke_click(viewer, tent, width, height)
	reassigned := entry.workplace == had && jobs.picking == .None
	viewer.camera = camera
	fmt.printfln("SMOKE GAME jobs beginner ring detach=%v released=%v E picks=%v tent click reassigned=%v notice=%q",
		detach >= 0, released, picks, reassigned, string(jobs.notice[:jobs.notice_length]))

	// B opens Change Trade on his current trade; choosing it keeps his workplace
	// and starts no workplace picking, which a real change of trade would.
	_ = viewer_game_pointer(viewer, Game_Pointer{position = rl.Vector2{f32(width) / 3, f32(height) / 4}}, width, height)
	viewer_jobs_step(viewer, Job_Keys{trade = true})
	current := -1
	for option, i in jobs.options { if option.current { current = i } }
	_, clicked := smoke_click_trade_row(viewer, current, width, height)
	kept := clicked && entry.jobs.job == 7 && entry.workplace == had && !jobs.trade.open && jobs.picking == .None
	fmt.printfln("SMOKE GAME jobs beginner current trade kept workplace=%v", kept)

	// He goes on felling until his hut is full, then carries wood to a store.
	stored := smoke_economy_store_flow(viewer, trainee)
	smoke_trades_counts(viewer, "f_010")
	return certified && released && picks && reassigned && kept && stored
}

// smoke_select_settler selects the first drawn creature that is one of player
// 0's settlers, so the next drawn frame shows his window.
smoke_select_settler :: proc(viewer: ^Viewer, x, y: int) -> bool {
	for draw, i in viewer.map_view.mission_creature_draws {
		if draw.x == x && draw.y == y { viewer_select_creature(viewer, i); return viewer_selected_settler(viewer) >= 0 }
	}
	return false
}

// smoke_capture_jobs renders the mission and the job windows of the selected
// settler into an offscreen window-sized target and writes it to `path`; with
// `menu`, the Change Trade list is open; with `chart`, the technology chart;
// with `ring`, the settler's ring is open as well, left of the middle; with
// `picking`, that command waits for its target and the pointer, with its hint,
// is in the middle. Otherwise the pointer is kept off every window, so no
// button shows its hover look.
smoke_capture_jobs :: proc(viewer: ^Viewer, path: string, width, height: i32, menu, chart: bool, ring := false, picking := Job_Picking.None, placing := -1, build_window := false) {
	jobs := &viewer.jobs
	viewer_sync_settler_looks(viewer)
	close_job_windows(jobs)
	jobs.chart = chart
	jobs.last_pointer = rl.Vector2{-1, -1}
	jobs.pointer_down = false
	// With `placing`, that house type is being placed with the pointer, its
	// preview and verdict, in the middle.
	if placing >= 0 {
		jobs.build.placing, jobs.build.house = true, placing
		jobs.last_pointer = rl.Vector2{f32(width) / 2, f32(height) / 2}
	}
	// With `build_window`, the build window is open at the left third.
	if build_window {
		jobs.last_pointer = rl.Vector2{f32(width) / 3, f32(height) / 5}
		build_gui_toggle(viewer, width, height)
		jobs.last_pointer = rl.Vector2{-1, -1}
	}
	if selected := viewer_selected_settler(viewer); selected >= 0 {
		if menu { _ = open_trade_window(jobs, .Change_Trade, selected, -1, rl.Vector2{f32(width) / 2, f32(height) / 5}, width, height) }
		if ring { jobs.ring = Settler_Ring{open = true, settler = selected, centre = rl.Vector2{f32(width) / 3, f32(height) / 2}} }
		if picking != .None {
			start_picking(jobs, picking, selected)
			jobs.last_pointer = rl.Vector2{f32(width) / 2, f32(height) / 2}
		}
	}
	view_width, view_height := game_view_size(viewer)
	if viewer.game_layer.id == 0 || viewer.game_layer.texture.width != i32(view_width) || viewer.game_layer.texture.height != i32(view_height) {
		if viewer.game_layer.id != 0 { rl.UnloadRenderTexture(viewer.game_layer) }
		viewer.game_layer = rl.LoadRenderTexture(i32(view_width), i32(view_height))
	}
	prepare_selection_heart(viewer, 0)
	rl.BeginTextureMode(viewer.game_layer)
	rl.ClearBackground(rl.Color{12, 16, 18, 255})
	draw_map_terrain(&viewer.map_view, &viewer.assets, &viewer.camera)
	draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, 0)
	draw_build_preview(viewer, &viewer.camera)
	rlgl.DrawRenderBatchActive()
	rl.EndTextureMode()
	prepare_viewer_jobs(viewer, 0)
	target := rl.LoadRenderTexture(width, height)
	defer rl.UnloadRenderTexture(target)
	rl.BeginTextureMode(target)
	rl.ClearBackground(rl.BLACK)
	fit := aspect_cover_rect(int(width), int(height), view_width, view_height)
	rl.DrawTexturePro(viewer.game_layer.texture, rl.Rectangle{0, 0, f32(view_width), -f32(view_height)}, fit, rl.Vector2{}, 0, rl.WHITE)
	draw_viewer_jobs(viewer, width, height)
	rlgl.DrawRenderBatchActive()
	image := rl.LoadImageFromTexture(target.texture)
	if image.data != nil {
		rl.ImageFlipVertical(&image)
		path_buffer: [256]u8
		rl.ExportImage(image, job_text(path_buffer[:], "%s", path))
		rl.UnloadImage(image)
	}
	rl.EndTextureMode()
	resume_frame_target()
	close_job_windows(jobs)
	jobs.chart = false
}

// prepare_viewer_jobs renders what the windows need from targets of their own
// (the settler's live view); it runs while no other target is bound.
prepare_viewer_jobs :: proc(viewer: ^Viewer, time: f64) {
	if !viewer.jobs.active || viewer.mode != .Game { return }
	prepare_settler_gui(viewer, time)
	prepare_house_gui(viewer, time)
}

// draw_viewer_jobs draws the job windows in window space after the mission layer.
draw_viewer_jobs :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	if !jobs.active || viewer.mode != .Game { return }
	if jobs.chart {
		// The chart shows the local player's tribe; a spectator sees player 0's.
		draw_job_chart(jobs, &viewer.map_view.house_set, screen_width, screen_height, max(viewer_local_player(viewer), 0))
	} else {
		draw_house_gui(viewer, screen_width, screen_height)
		draw_settler_gui(viewer, screen_width, screen_height)
	}
	if jobs.notice_length > 0 && rl.GetTime() < jobs.notice_until {
		buffer: [176]u8
		text := job_text(buffer[:], "%s", string(jobs.notice[:jobs.notice_length]))
		width := rl.MeasureText(text, JOB_PANEL_TEXT + 2)
		x := (screen_width - width) / 2
		// Over the map the notice sits near the top; on the chart it takes the
		// strip the chart keeps free at its foot.
		top: i32 = jobs.chart ? screen_height - JOB_CHART_FOOT - 4 : 56
		rl.DrawRectangle(x - 12, top, width + 24, JOB_PANEL_LINE + 12, JOB_PANEL_BACK)
		rl.DrawText(text, x, top + 6, JOB_PANEL_TEXT + 2, JOB_TEXT_GOLD)
	}
}
