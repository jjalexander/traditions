package cultures

import "core:fmt"
import rl "vendor:raylib"
import "vendor:raylib/rlgl"

// Job panels for the game session, drawn in window space over the mission
// layer: the selected settler's trade, progress, certificates, workplace, needs
// and bonus points; the Change Trade and workplace lists; and the technology
// chart. The layout and labels are our own presentation, not installed art; the
// trade and house names come from the game's name tables, and the settler names
// from the mission's text file.
//
// Keys, with one of player 0's settlers selected: B change trade and F8
// technology chart, as in the manual's key table [M 16.1]; E assign a workplace
// (the manual's A pans the camera in this viewer); 1-4 spend a bonus point on
// strength, stamina, rhetoric or piety. In a list, Up and Down (or the wheel)
// move, Enter or a left-click on a row chooses, and the key that opened it
// closes it. Clicks and the wheel over the panels do not reach the map.

Job_Menu :: enum {
	None,
	Trades,
	Workplaces,
	School_Trades,
}

Job_Place_Kind :: enum {
	Release,
	Workplace,
	School,
}

Job_Place_Entry :: struct {
	kind:      Job_Place_Kind,
	workplace: int,
}

Job_View :: struct {
	session:            Job_Session,
	active:             bool,
	creature_names:     Language_Table,
	has_creature_names: bool,
	house_names:        Language_Table,
	has_house_names:    bool,
	texts:              Mission_Texts,
	has_texts:          bool,
	menu:               Job_Menu,
	chart:              bool,
	cursor:             int,
	// The open list's first shown row; -1 centres the next layout on the cursor.
	first:              int,
	// Where the pointer was last frame: only a pointer that moves puts the cursor on
	// the row under it, so a resting one leaves the arrow keys, the wheel and a
	// list that has just opened alone.
	last_pointer:       rl.Vector2,
	settler:            int,
	school:             int,
	options:            [dynamic]Trade_Option,
	places:             [dynamic]Job_Place_Entry,
	notice:             [160]u8,
	notice_length:      int,
	notice_until:       f64,
	// The job each settler is drawn as; a settler whose job changes takes on the
	// look of the new job's creature type.
	shown_jobs:         [dynamic]int,
}

JOB_PANEL_TEXT :: 18
JOB_PANEL_LINE :: 22
JOB_PANEL_WIDTH :: 520
JOB_PANEL_BACK :: rl.Color{18, 22, 26, 225}
JOB_PANEL_EDGE :: rl.Color{120, 104, 64, 255}
JOB_TEXT :: rl.Color{236, 232, 220, 255}
JOB_TEXT_DIM :: rl.Color{130, 130, 124, 255}
JOB_TEXT_GOLD :: rl.Color{240, 200, 90, 255}
JOB_BAR_FILL :: rl.Color{92, 168, 72, 255}
JOB_WORKPLACE_RING :: rl.Color{240, 200, 90, 235}

// job_text formats into a caller buffer and NUL-terminates it, so drawing needs
// no allocation.
@(private = "file")
job_text :: proc(buffer: []u8, format: string, args: ..any) -> cstring {
	text := fmt.bprintf(buffer[:len(buffer) - 1], format, ..args)
	buffer[len(text)] = 0
	return cstring(raw_data(buffer))
}

@(private = "file")
job_notice :: proc(jobs: ^Job_View, format: string, args: ..any) {
	text := fmt.bprintf(jobs.notice[:len(jobs.notice) - 1], format, ..args)
	jobs.notice_length = len(text)
	jobs.notice_until = rl.GetTime() + 4
}

// begin_viewer_jobs starts the job session for the mission that just loaded.
// Missions without placed people or houses have no session.
begin_viewer_jobs :: proc(viewer: ^Viewer) {
	end_viewer_jobs(viewer)
	jobs := &viewer.jobs
	view := &viewer.map_view
	if !viewer.map_loaded || !view.has_mission || !view.has_creature_set || !view.has_house_set { return }
	levels, levels_found := render_asset_bytes(&viewer.assets, JOB_DESCRIPTIONS_PATH)
	tribes, tribes_found := render_asset_bytes(&viewer.assets, TRIBES_PATH)
	if !levels_found || !tribes_found { return }
	if error := begin_job_session(&jobs.session, &view.mission, &view.creature_set, &view.house_set, levels, tribes); error != .None {
		destroy_job_session(&jobs.session)
		fmt.eprintfln("JOBS: job tables rejected (%v)", error)
		return
	}
	jobs.active = true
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

// end_viewer_jobs drops the session; it borrows from the map view, so this runs
// before the view is destroyed.
end_viewer_jobs :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	if jobs.active { destroy_job_session(&jobs.session) }
	if jobs.has_texts { destroy_mission_texts(&jobs.texts) }
	jobs.active = false
	jobs.has_texts = false
	jobs.menu = .None
	jobs.chart = false
	jobs.notice_until = 0
}

destroy_viewer_jobs :: proc(viewer: ^Viewer) {
	end_viewer_jobs(viewer)
	jobs := &viewer.jobs
	delete(jobs.options)
	delete(jobs.places)
	delete(jobs.shown_jobs)
	if jobs.has_creature_names { destroy_language_table(&jobs.creature_names) }
	if jobs.has_house_names { destroy_language_table(&jobs.house_names) }
	jobs^ = Job_View{}
}

// viewer_selected_settler maps the selected creature draw to its settler.
viewer_selected_settler :: proc(viewer: ^Viewer) -> int {
	if !viewer.jobs.active { return -1 }
	index := viewer.selected_creature
	if index < 0 || index >= len(viewer.map_view.mission_creature_draws) { return -1 }
	settler, ok := job_session_settler_for_source(&viewer.jobs.session, viewer.map_view.mission_creature_draws[index].source)
	return ok ? settler : -1
}

// job_name returns the game's name for a job, without the master mark ("[ ").
job_name :: proc(jobs: ^Job_View, job: int) -> string {
	book := &jobs.session.book
	index, ok := job_type_index(book, job)
	if !ok { return "?" }
	if jobs.has_creature_names {
		if name, found := job_display_name(book, &jobs.creature_names, index); found {
			if len(name) >= 2 && name[0] == '[' && name[1] == ' ' { return name[2:] }
			return name
		}
	}
	return book.types[index].name
}

job_workplace_name :: proc(jobs: ^Job_View, workplace: int) -> string {
	place := &jobs.session.workplaces[workplace]
	house := &jobs.session.book.houses[place.house]
	if jobs.has_house_names && house.has_name_text {
		if name, found := language_table_entry(&jobs.house_names, house.name_text); found { return name }
	}
	return place.name
}

job_settler_name :: proc(jobs: ^Job_View, settler: int) -> (string, bool) {
	entry := &jobs.session.settlers[settler]
	if !entry.has_name || !jobs.has_texts { return "", false }
	return mission_text(&jobs.texts, entry.name_text)
}

@(private = "file")
open_trade_menu :: proc(jobs: ^Job_View, settler: int) {
	job_session_trade_options(&jobs.session, settler, &jobs.options)
	if len(jobs.options) == 0 { return }
	jobs.menu = .Trades
	jobs.settler = settler
	jobs.cursor = 0
	for option, i in jobs.options { if option.current { jobs.cursor = i } }
	reset_menu_view(jobs)
}

@(private = "file")
reset_menu_view :: proc(jobs: ^Job_View) {
	jobs.first = -1
}

@(private = "file")
open_workplace_menu :: proc(jobs: ^Job_View, settler: int) -> bool {
	session := &jobs.session
	clear(&jobs.places)
	entry := &session.settlers[settler]
	if entry.workplace >= 0 { append(&jobs.places, Job_Place_Entry{kind = .Release, workplace = entry.workplace}) }
	fitting := make([dynamic]int)
	defer delete(fitting)
	job_session_fitting_workplaces(session, settler, &fitting)
	for workplace in fitting { append(&jobs.places, Job_Place_Entry{kind = .Workplace, workplace = workplace}) }
	tree := make([dynamic]Trade_Option)
	defer delete(tree)
	job_trade_order(&session.book, &tree)
	teaches := false
	for node in tree {
		if school_teaches(&session.book, job_session_tribe(session, settler), &entry.jobs, node.job) { teaches = true; break }
	}
	if teaches {
		for &place, i in session.workplaces {
			if place.player == entry.player && entry_name_equal(place.name, SCHOOL_HOUSE) {
				append(&jobs.places, Job_Place_Entry{kind = .School, workplace = i})
			}
		}
	}
	if len(jobs.places) == 0 { return false }
	jobs.menu = .Workplaces
	jobs.settler = settler
	jobs.cursor = 0
	reset_menu_view(jobs)
	return true
}

@(private = "file")
open_school_menu :: proc(jobs: ^Job_View, settler: int, school: int) {
	session := &jobs.session
	clear(&jobs.options)
	tree := make([dynamic]Trade_Option)
	defer delete(tree)
	job_trade_order(&session.book, &tree)
	for node in tree {
		if school_teaches(&session.book, job_session_tribe(session, settler), &session.settlers[settler].jobs, node.job) {
			append(&jobs.options, node)
		}
	}
	if len(jobs.options) == 0 { jobs.menu = .None; return }
	jobs.menu = .School_Trades
	jobs.school = school
	jobs.cursor = 0
	reset_menu_view(jobs)
}

@(private = "file")
choose_menu_entry :: proc(jobs: ^Job_View) {
	session := &jobs.session
	settler := jobs.settler
	switch jobs.menu {
	case .None:
	case .Trades:
		option := jobs.options[jobs.cursor]
		jobs.menu = .None
		// Choosing the current trade changes nothing and keeps the workplace.
		if option.current { return }
		if !job_session_change_trade(session, settler, option.job) { return }
		job_notice(jobs, "Now %s%s", job_name(jobs, option.job), option.mastered ? " (master)" : "")
		// For most trades the new workplace can be assigned straight away [M 14.4.7.6].
		if session.settlers[settler].jobs.job != CIVILIAN_JOB { open_workplace_menu(jobs, settler) }
	case .Workplaces:
		entry := jobs.places[jobs.cursor]
		jobs.menu = .None
		switch entry.kind {
		case .Release:
			job_session_release(session, settler)
			job_notice(jobs, "Workplace taken away")
		case .Workplace:
			result := job_session_assign(session, settler, entry.workplace)
			if result == .Assigned { job_notice(jobs, "Works at %s", job_workplace_name(jobs, entry.workplace)) } else { job_notice(jobs, "Cannot work there: %v", result) }
		case .School:
			open_school_menu(jobs, settler, entry.workplace)
		}
	case .School_Trades:
		option := jobs.options[jobs.cursor]
		jobs.menu = .None
		result := job_session_enroll(session, settler, jobs.school, option.job)
		if result == .Assigned { job_notice(jobs, "Studies %s at school", job_name(jobs, option.job)) } else { job_notice(jobs, "Cannot study: %v", result) }
	}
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
		if draw_index >= 0 && viewer.move.active && viewer.move.draw_index == draw_index { continue }
		jobs.shown_jobs[i] = settler.jobs.job
		if draw_index < 0 { continue }
		type_index, known := job_type_index(&jobs.session.book, settler.jobs.job)
		if !known || type_index >= len(view.creature_set.types) { continue }
		creature_type := &view.creature_set.types[type_index]
		if !creature_type.has_walk_type { continue }
		animation, animation_ok := creature_stand_animation(&view.animations, &view.walks, creature_type.walk_type)
		if !animation_ok { continue }
		draw := &view.mission_creature_draws[draw_index]
		// The texture cache is keyed by draw and frame, not by library or remap, so
		// every frame cached for this draw (stand and walk) is dropped first.
		stale := make([dynamic]Map_Texture_Key)
		defer delete(stale)
		for key in view.texture_index {
			if key.element == CREATURE_TEXTURE_BASE + draw_index { append(&stale, key) }
		}
		for key in stale { delete_key(&view.texture_index, key) }
		entry := &view.animations.animations[animation]
		draw.animation = animation
		draw.frame = entry.bob_offset + entry.bobs[0]
		draw.remap = creature_type.remap_name
		draw.walk_type = creature_type.walk_type
	}
}

// announce_job_events turns the latest update's education events for player
// 0's settlers into one notice: the settler and trade when there is one event,
// a count otherwise. Other players' settlers learn too, unannounced.
@(private = "file")
announce_job_events :: proc(jobs: ^Job_View) {
	own, certificates, bonus_points := 0, 0, 0
	last: Job_Event
	last_certificate := -1
	for event in jobs.session.events {
		if jobs.session.settlers[event.settler].player != LOCAL_PLAYER { continue }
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

// viewer_jobs_take_escape closes an open job list or the chart instead of
// leaving the mission [A]. It reports whether Escape was used.
viewer_jobs_take_escape :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	if !jobs.active || (jobs.menu == .None && !jobs.chart) { return false }
	jobs.menu = .None
	jobs.chart = false
	return true
}

// viewer_takes_walk_order reports whether a right-click may send the selected
// creature walking. Nothing behind the technology chart or an open job list
// takes orders, and another player's settler refuses them as he refuses the job
// keys. A creature that is not a settler of the session can still be walked.
viewer_takes_walk_order :: proc(viewer: ^Viewer) -> bool {
	if viewer.selected_creature < 0 { return false }
	jobs := &viewer.jobs
	if !jobs.active { return true }
	if jobs.chart || jobs.menu != .None { return false }
	settler := viewer_selected_settler(viewer)
	return settler < 0 || jobs.session.settlers[settler].player == LOCAL_PLAYER
}

// Job_Keys are the job keys pressed this frame; the live loop reads them from
// raylib and the smoke test supplies its own. Escape reaches the live loop
// through viewer_jobs_take_escape, before the session would leave the mission.
Job_Keys :: struct {
	trade, workplace, chart: bool,
	up, down, choose:        bool,
	bonus:                   [Characteristic]bool,
}

job_keys_from_raylib :: proc() -> Job_Keys {
	keys := Job_Keys{
		trade     = rl.IsKeyPressed(.B),
		workplace = rl.IsKeyPressed(.E),
		chart     = rl.IsKeyPressed(.F8),
		up        = rl.IsKeyPressed(.UP),
		down      = rl.IsKeyPressed(.DOWN),
		choose    = rl.IsKeyPressed(.ENTER) || rl.IsKeyPressed(.KP_ENTER),
	}
	bonus_keys := [Characteristic]rl.KeyboardKey{.Strength = .ONE, .Stamina = .TWO, .Rhetoric = .THREE, .Piety = .FOUR}
	for key, characteristic in bonus_keys { keys.bonus[characteristic] = rl.IsKeyPressed(key) }
	return keys
}

// viewer_jobs_frame advances the session by the frame time and reads the job keys.
viewer_jobs_frame :: proc(viewer: ^Viewer, delta: f32) {
	viewer_jobs_step(viewer, delta, job_keys_from_raylib())
}

viewer_jobs_step :: proc(viewer: ^Viewer, delta: f32, keys: Job_Keys) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || viewer.loading {
		jobs.menu = .None
		jobs.chart = false
		return
	}
	session := &jobs.session
	job_session_update(session, delta)
	announce_job_events(jobs)
	defer viewer_sync_settler_looks(viewer)
	if keys.chart { jobs.chart = !jobs.chart }
	// The chart covers the panels, so nothing behind it takes orders.
	if jobs.chart { return }
	selected := viewer_selected_settler(viewer)
	if jobs.menu != .None && jobs.settler != selected { jobs.menu = .None }
	local := selected >= 0 && session.settlers[selected].player == LOCAL_PLAYER
	if keys.trade {
		if jobs.menu == .Trades {
			jobs.menu = .None
		} else if local {
			open_trade_menu(jobs, selected)
			// Women, children and soldiers take no trade [M 11.9].
			if jobs.menu != .Trades { job_notice(jobs, "A %s takes no trade", job_name(jobs, session.settlers[selected].jobs.job)) }
		}
	}
	if keys.workplace {
		if jobs.menu == .Workplaces || jobs.menu == .School_Trades { jobs.menu = .None } else if local && !open_workplace_menu(jobs, selected) {
			job_notice(jobs, "No workplace here employs a %s", job_name(jobs, session.settlers[selected].jobs.job))
		}
	}
	if jobs.menu != .None {
		count := jobs.menu == .Workplaces ? len(jobs.places) : len(jobs.options)
		if count == 0 { jobs.menu = .None; return }
		if keys.down { jobs.cursor = (jobs.cursor + 1) % count }
		if keys.up { jobs.cursor = (jobs.cursor + count - 1) % count }
		if keys.choose { choose_menu_entry(jobs) }
		return
	}
	if local {
		for pressed, characteristic in keys.bonus {
			if pressed { spend_bonus_point(&session.settlers[selected].jobs, characteristic) }
		}
	}
}

// viewer_jobs_pointer lets the mouse use the job panels, in window coordinates:
// moving over a row of the open list puts the cursor on it, a left-click on a
// row chooses it as Enter would, and the wheel over the list moves the cursor.
// It reports whether the pointer is over a panel (the chart covers the whole
// window), so the caller keeps that click, wheel or right-click off the map.
viewer_jobs_pointer :: proc(viewer: ^Viewer, pointer: rl.Vector2, pressed: bool, wheel: f32, screen_width, screen_height: i32) -> (over: bool) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || viewer.loading { return false }
	pointer_moved := pointer != jobs.last_pointer
	jobs.last_pointer = pointer
	if jobs.chart { return true }
	selected := viewer_selected_settler(viewer)
	if jobs.menu != .None && jobs.settler != selected { jobs.menu = .None }
	if selected >= 0 {
		top := job_panel_top(screen_height)
		over = rl.CheckCollisionPointRec(pointer, rl.Rectangle{16, f32(top), JOB_PANEL_WIDTH, f32(JOB_PANEL_HEIGHT)})
	}
	if jobs.menu == .None { return over }
	layout := job_menu_layout(jobs, screen_width, job_panel_top(screen_height))
	if layout.count == 0 { return over }
	jobs.first = layout.first
	if !rl.CheckCollisionPointRec(pointer, rl.Rectangle{f32(layout.x), f32(layout.top), JOB_MENU_WIDTH, f32(layout.height)}) { return over }
	row, on_row := job_menu_row_at(layout, pointer)
	if on_row && pointer_moved { jobs.cursor = row }
	if wheel != 0 {
		// The view follows the cursor on the next layout.
		step := wheel > 0 ? -1 : 1
		jobs.cursor = clamp(jobs.cursor + step, 0, layout.count - 1)
	}
	if pressed && on_row {
		jobs.cursor = row
		choose_menu_entry(jobs)
	}
	return true
}

// draw_job_markers rings the selected settler's workplace, or the workplace the
// list's cursor is on, inside the mission layer. It is drawn after the world, so
// the house does not cover its own ring.
draw_job_markers :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	selected := viewer_selected_settler(viewer)
	if selected < 0 { return }
	workplace := jobs.session.settlers[selected].workplace
	if jobs.menu == .Workplaces && jobs.cursor < len(jobs.places) { workplace = jobs.places[jobs.cursor].workplace }
	if workplace < 0 { return }
	place := &jobs.session.workplaces[workplace]
	centre := map_screen_point(map_cell_world(&viewer.map_view, place.x, place.y), &viewer.camera)
	zoom := viewer.camera.zoom
	radius_x := f32(TERRAIN_HALF_WIDTH) * 1.6 * zoom
	radius_y := f32(TERRAIN_HALF_HEIGHT) * 1.0 * zoom
	rl.DrawEllipseLines(i32(centre.x), i32(centre.y), radius_x, radius_y, SELECTION_RING_SHADOW)
	rl.DrawEllipseLines(i32(centre.x), i32(centre.y), radius_x - zoom, radius_y - zoom * 0.5, JOB_WORKPLACE_RING)
}

@(private = "file")
draw_job_line :: proc(text: cstring, x: i32, y: ^i32, color: rl.Color) {
	rl.DrawText(text, x, y^, JOB_PANEL_TEXT, color)
	y^ += JOB_PANEL_LINE
}

@(private = "file")
needs_text :: proc(buffer: []u8, needs: Needs) -> cstring {
	names := [Need]string{.Food = "food", .Sleep = "sleep", .Conversation = "conversation", .Religion = "religion"}
	length := 0
	for need in Need {
		if need not_in needs { continue }
		separator := length > 0 ? ", " : ""
		written := fmt.bprintf(buffer[length:len(buffer) - 1], "%s%s", separator, names[need])
		length += len(written)
	}
	buffer[length] = 0
	return cstring(raw_data(buffer))
}

JOB_PANEL_LINES :: 7
JOB_PANEL_HEIGHT :: JOB_PANEL_LINES * JOB_PANEL_LINE + 34

job_panel_top :: proc(screen_height: i32) -> i32 {
	return screen_height - JOB_PANEL_HEIGHT - 16
}

@(private = "file")
draw_settler_panel :: proc(jobs: ^Job_View, settler: int, screen_height: i32) {
	session := &jobs.session
	entry := &session.settlers[settler]
	settler_jobs := &entry.jobs
	book := &session.book
	buffer: [256]u8
	x: i32 = 16
	height: i32 = JOB_PANEL_HEIGHT
	top := job_panel_top(screen_height)
	rl.DrawRectangle(x, top, JOB_PANEL_WIDTH, height, JOB_PANEL_BACK)
	rl.DrawRectangleLines(x, top, JOB_PANEL_WIDTH, height, JOB_PANEL_EDGE)
	tx := x + 12
	y := top + 10
	trade := job_name(jobs, settler_jobs.job)
	name, named := job_settler_name(jobs, settler)
	if !named { name = "Settler" }
	master := job_set_has(settler_jobs.certificates, settler_jobs.job)
	draw_job_line(job_text(buffer[:], "%s, %s%s  (player %d)", name, trade, master ? " (master)" : "", entry.player), tx, &y, JOB_TEXT_GOLD)

	// Progress: a student's course, a trainee's way to his certificate, or a
	// master's way to his next bonus point [M 14.4.5.5].
	percent := 0
	status: cstring
	_, has_certificate := job_certificate(book, settler_jobs.job)
	switch {
	case settler_jobs.studying:
		percent = study_percent(settler_jobs)
		status = job_text(buffer[:], "studies %s at school (%d%%)", job_name(jobs, settler_jobs.study_job), percent)
	case !job_takes_trades(book, settler_jobs.job):
		status = "takes no trade"
	case settler_jobs.job == CIVILIAN_JOB:
		status = "has no trade"
	case has_certificate:
		percent = education_percent(settler_jobs)
		status = job_text(buffer[:], "learns to be a %s (%d%% learnt)", trade, percent)
	case:
		percent = education_percent(settler_jobs)
		status = job_text(buffer[:], "is a %s; next bonus point %d%%", trade, percent)
	}
	draw_job_line(status, tx, &y, JOB_TEXT)
	bar_width := i32(JOB_PANEL_WIDTH - 24)
	rl.DrawRectangle(tx, y, bar_width, 8, rl.Color{50, 50, 50, 255})
	// A master's bar is full [M 14.4.5.5]; his next bonus point is in the text.
	bar_percent := master && !settler_jobs.studying ? 100 : percent
	rl.DrawRectangle(tx, y, bar_width * i32(bar_percent) / 100, 8, JOB_BAR_FILL)
	y += 14

	// Certificates held [M 14.4.5.8].
	length := copy(buffer[:], "Certificates: ")
	count := 0
	for job in 0 ..= MAX_JOB_NUMBER {
		if !job_set_has(settler_jobs.certificates, job) { continue }
		separator := count > 0 ? ", " : ""
		written := fmt.bprintf(buffer[length:len(buffer) - 1], "%s%s", separator, job_name(jobs, job))
		length += len(written)
		count += 1
	}
	if count == 0 { length += copy(buffer[length:len(buffer) - 1], "none") }
	buffer[length] = 0
	draw_job_line(cstring(raw_data(buffer[:])), tx, &y, JOB_TEXT)

	if entry.workplace >= 0 {
		place := &session.workplaces[entry.workplace]
		house := &book.houses[place.house]
		name := job_workplace_name(jobs, entry.workplace)
		text: cstring
		switch entry.slot {
		case .Worker, .Student, .None: text = job_text(buffer[:], "Workplace: %s (%d/%d)", name, place.workers, house_workers(house))
		case .Carrier: text = job_text(buffer[:], "Workplace: %s, carrier (%d/%d)", name, place.carriers, CARRIERS_PER_WORKSHOP)
		// The script put him in a house that does not employ his trade.
		case .Visitor: text = job_text(buffer[:], "Workplace: %s, not his trade", name)
		}
		draw_job_line(text, tx, &y, entry.slot == .Visitor ? JOB_TEXT_DIM : JOB_TEXT)
	} else {
		draw_job_line("Workplace: none", tx, &y, JOB_TEXT_DIM)
	}
	draw_job_line(job_text(buffer[:], "Needs: %s", needs_text(buffer[128:], job_needs(book, settler_jobs.job))), tx, &y, JOB_TEXT)
	c := settler_jobs.characteristics
	draw_job_line(job_text(buffer[:], "Bonus points %d   strength %d  stamina %d  rhetoric %d  piety %d", settler_jobs.bonus_points, c[.Strength], c[.Stamina], c[.Rhetoric], c[.Piety]), tx, &y, JOB_TEXT)
	hint: cstring = entry.player == LOCAL_PLAYER ? "B trade   E workplace   1-4 bonus point   F8 chart" : "Another player's settler"
	if entry.player == LOCAL_PLAYER && !job_takes_trades(book, settler_jobs.job) { hint = "F8 chart" }
	draw_job_line(hint, tx, &y, JOB_TEXT_DIM)
}

JOB_MENU_WIDTH :: 420
JOB_MENU_TOP :: 100

// Job_Menu_Layout places the open list at the top right, above the settler
// panel; drawing and the pointer share it, so a click lands on the drawn row.
Job_Menu_Layout :: struct {
	x, top, height: i32,
	rows_top:       i32,
	first, visible: int,
	count:          int,
}

// job_menu_layout fits as many rows as the space above `bottom` (the settler
// panel's top edge) holds, scrolled so the cursor's row is shown: a list that
// has just opened is centred on it, otherwise it scrolls only as far as needed.
job_menu_layout :: proc(jobs: ^Job_View, screen_width, bottom: i32) -> Job_Menu_Layout {
	count := jobs.menu == .Workplaces ? len(jobs.places) : len(jobs.options)
	visible := clamp(int((bottom - 8 - JOB_MENU_TOP - 20) / JOB_PANEL_LINE) - 1, 1, max(count, 1))
	first := jobs.first < 0 ? jobs.cursor - visible / 2 : jobs.first
	if jobs.cursor < first { first = jobs.cursor }
	if jobs.cursor >= first + visible { first = jobs.cursor - visible + 1 }
	first = clamp(first, 0, max(count - visible, 0))
	return Job_Menu_Layout{
		x        = max(screen_width - JOB_MENU_WIDTH - 16, 16),
		top      = JOB_MENU_TOP,
		height   = i32(visible + 1) * JOB_PANEL_LINE + 20,
		rows_top = JOB_MENU_TOP + 10 + JOB_PANEL_LINE,
		first    = first,
		visible  = min(visible, count),
		count    = count,
	}
}

// job_menu_row_at gives the list row under a window point.
job_menu_row_at :: proc(layout: Job_Menu_Layout, pointer: rl.Vector2) -> (row: int, ok: bool) {
	if pointer.x < f32(layout.x) || pointer.x >= f32(layout.x + JOB_MENU_WIDTH) || pointer.y < f32(layout.rows_top) { return -1, false }
	index := int(pointer.y - f32(layout.rows_top)) / JOB_PANEL_LINE
	if index >= layout.visible { return -1, false }
	return layout.first + index, true
}

// job_menu_row_centre is the window point in the middle of a shown row.
job_menu_row_centre :: proc(layout: Job_Menu_Layout, row: int) -> rl.Vector2 {
	return rl.Vector2{f32(layout.x + JOB_MENU_WIDTH / 2), f32(layout.rows_top) + (f32(row - layout.first) + 0.5) * JOB_PANEL_LINE}
}

// draw_job_menu draws the open list where job_menu_layout places it.
@(private = "file")
draw_job_menu :: proc(jobs: ^Job_View, screen_width, bottom: i32) {
	buffer: [256]u8
	title: cstring = "Change trade"
	if jobs.menu == .Workplaces { title = "Assign workplace" }
	if jobs.menu == .School_Trades { title = "Learn at school" }
	layout := job_menu_layout(jobs, screen_width, bottom)
	jobs.first = layout.first
	x, top, height := layout.x, layout.top, layout.height
	rl.DrawRectangle(x, top, JOB_MENU_WIDTH, height, JOB_PANEL_BACK)
	rl.DrawRectangleLines(x, top, JOB_MENU_WIDTH, height, JOB_PANEL_EDGE)
	y := top + 10
	draw_job_line(title, x + 12, &y, JOB_TEXT_GOLD)
	for i in layout.first ..< layout.first + layout.visible {
		selected := i == jobs.cursor
		marker := selected ? "> " : "  "
		color := selected ? JOB_TEXT_GOLD : JOB_TEXT
		text: cstring
		if jobs.menu == .Workplaces {
			entry := jobs.places[i]
			switch entry.kind {
			case .Release: text = job_text(buffer[:], "%sTake away workplace", marker)
			case .Workplace:
				place := &jobs.session.workplaces[entry.workplace]
				house := &jobs.session.book.houses[place.house]
				name := job_workplace_name(jobs, entry.workplace)
				if workplace_slot(&jobs.session.book, &jobs.session.settlers[jobs.settler].jobs, house) == .Carrier {
					text = job_text(buffer[:], "%s%s, as carrier (%d/%d)", marker, name, place.carriers, CARRIERS_PER_WORKSHOP)
				} else {
					text = job_text(buffer[:], "%s%s (%d/%d)", marker, name, place.workers, house_workers(house))
				}
			case .School: text = job_text(buffer[:], "%s%s: learn a trade", marker, job_workplace_name(jobs, entry.workplace))
			}
		} else {
			option := jobs.options[i]
			indent := min(option.depth, 6) * 2
			spaces := "            "
			current := option.current ? "  (current)" : ""
			text = job_text(buffer[:], "%s%s%s%s%s", marker, spaces[:indent], job_name(jobs, option.job), option.mastered ? " (master)" : "", current)
			if option.current && !selected { color = JOB_TEXT_GOLD }
		}
		draw_job_line(text, x + 12, &y, color)
	}
}

// JOB_CHART_FOOT is the strip below the chart's rows: its frame and a notice.
JOB_CHART_FOOT :: 80

@(private = "file")
draw_job_chart :: proc(jobs: ^Job_View, houses: ^House_Set, screen_width, screen_height: i32) {
	session := &jobs.session
	book := &session.book
	tribe := &session.tribes[LOCAL_PLAYER]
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
		if index, found := find_house(houses, name); found && jobs.has_house_names && book.houses[index].has_name_text {
			if text, text_found := language_table_entry(&jobs.house_names, book.houses[index].name_text); text_found { label = text }
		}
		row := i32(i / 2)
		x := column + i32(i % 2) * ((screen_width - column - 40) / 2)
		format := open ? "%s" : "[%s]"
		rl.DrawText(job_text(buffer[:], format, label), x, 30 + line * (2 + row), size, open ? JOB_TEXT : JOB_TEXT_DIM)
	}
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
	sven_draw := -1
	for draw, i in viewer.map_view.mission_creature_draws {
		if draw.source == session.settlers[sven].source { sven_draw = i; break }
	}
	if sven_draw < 0 { fmt.eprintln("SMOKE GAME jobs: Sven has no draw"); return false }
	start_animation := viewer.map_view.mission_creature_draws[sven_draw].animation
	// Drive the keys as a player would: B opens Change Trade, Down moves to the
	// huntsman, Enter chooses; E then finds no workplace for him.
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	options := len(jobs.options)
	huntsman := -1
	for option, i in jobs.options { if option.job == 56 { huntsman = i } }
	opened := jobs.menu == .Trades
	for step := 0; huntsman >= 0 && jobs.cursor != huntsman && step < options; step += 1 { viewer_jobs_step(viewer, 0, Job_Keys{down = true}) }
	viewer_jobs_step(viewer, 0, Job_Keys{choose = true})
	viewer_jobs_step(viewer, 0, Job_Keys{workplace = true})
	notice := string(jobs.notice[:jobs.notice_length])
	// The huntsman type walks with a spear, the contractor with a hammer.
	animation := viewer.map_view.mission_creature_draws[sven_draw].animation
	fmt.printfln("SMOKE GAME jobs tutorial settlers=%d sven job=%d (%s) menu=%v options=%d huntsman at=%d now job=%d (%s) look animation %d -> %d workplace menu=%v notice=%q forbidden jobs=%d",
		len(session.settlers), start_job, job_name(jobs, start_job), opened, options, huntsman,
		session.settlers[sven].jobs.job, job_name(jobs, session.settlers[sven].jobs.job), start_animation, animation, jobs.menu, notice, session.report.forbidden_jobs)
	// Re-choosing his current trade leaves it, and the notice, as they were (the
	// f_010 check covers a settler with a workplace).
	notice_before := jobs.notice
	notice_length := jobs.notice_length
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	viewer_jobs_step(viewer, 0, Job_Keys{choose = true})
	kept := session.settlers[sven].jobs.job == 56 && jobs.menu == .None &&
		jobs.notice_length == notice_length && jobs.notice == notice_before
	// The chart takes Escape first and blocks the job keys and walk orders while it
	// is open; Sven, player 0's settler, takes a walk order before it opens.
	walks_before := viewer_takes_walk_order(viewer)
	viewer_jobs_step(viewer, 0, Job_Keys{chart = true})
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	chart_blocks := walks_before && jobs.chart && jobs.menu == .None && !viewer_takes_walk_order(viewer)
	escaped := viewer_jobs_take_escape(viewer) && !jobs.chart && !viewer_jobs_take_escape(viewer)
	fmt.printfln("SMOKE GAME jobs tutorial current trade kept=%v chart blocks keys=%v escape closes chart=%v", kept, chart_blocks, escaped)
	clicked := smoke_click_trades(viewer, sven)
	return start_job == 55 && opened && huntsman >= 0 && session.settlers[sven].jobs.job == 56 && jobs.menu == .None &&
		animation != start_animation && kept && chart_blocks && escaped && clicked
}

// smoke_click_trades plays Change Trade with the mouse, as a player would: B
// opens the list, the wheel brings a row into view and a left-click on the row
// chooses it. The list is laid out for a short window, two rows high, so the
// wheel has to scroll it. The settler goes to another trade and back to the one
// he had, so the captures after this show him as before. Clicks go through
// viewer_game_pointer, the live loop's path: one on his panel must leave the
// selection, one on open ground must clear it.
@(private = "file")
smoke_click_trades :: proc(viewer: ^Viewer, settler: int) -> bool {
	SHORT_HEIGHT :: 400
	jobs := &viewer.jobs
	session := &jobs.session
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	start_job := session.settlers[settler].jobs.job
	click_trade :: proc(viewer: ^Viewer, job: int, width: i32) -> (wheel_steps: int, chosen: bool) {
		jobs := &viewer.jobs
		viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
		row := -1
		for option, i in jobs.options { if option.job == job { row = i } }
		if jobs.menu != .Trades || row < 0 { return 0, false }
		// Wheel over the list's title until the row is shown, then click its middle.
		layout := job_menu_layout(jobs, width, job_panel_top(SHORT_HEIGHT))
		title := rl.Vector2{f32(layout.x + 8), f32(layout.top + 4)}
		for (row < layout.first || row >= layout.first + layout.visible) && wheel_steps < len(jobs.options) {
			_ = viewer_game_pointer(viewer, title, false, row < layout.first ? 1 : -1, width, SHORT_HEIGHT)
			layout = job_menu_layout(jobs, width, job_panel_top(SHORT_HEIGHT))
			jobs.first = layout.first
			wheel_steps += 1
		}
		if row < layout.first || row >= layout.first + layout.visible { return wheel_steps, false }
		over := viewer_game_pointer(viewer, job_menu_row_centre(layout, row), true, 0, width, SHORT_HEIGHT)
		return wheel_steps, over && jobs.session.settlers[jobs.settler].jobs.job == job
	}
	// A trade far from his own in the list, so that one of the two trips has to
	// scroll (in Tutorial 1 it is the way back).
	other := -1
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	current_row := jobs.cursor
	far := -1
	for option, i in jobs.options {
		if option.current || option.job == CIVILIAN_JOB { continue }
		if far < 0 || abs(i - current_row) > abs(far - current_row) { far = i; other = option.job }
	}
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	selected_before := viewer.selected_creature
	other_steps, other_chosen := click_trade(viewer, other, width)
	jobs.menu = .None
	back_steps, back_chosen := click_trade(viewer, start_job, width)
	jobs.menu = .None

	// A pointer that moves onto a row takes the cursor there; resting there, it
	// leaves the arrow keys alone.
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	layout := job_menu_layout(jobs, width, job_panel_top(height))
	jobs.first = layout.first
	rest := job_menu_row_centre(layout, layout.first)
	_ = viewer_game_pointer(viewer, rest, false, 0, width, height)
	hovered := jobs.cursor == layout.first
	viewer_jobs_step(viewer, 0, Job_Keys{down = true})
	moved_to := jobs.cursor
	_ = viewer_game_pointer(viewer, rest, false, 0, width, height)
	rest_kept := moved_to != layout.first && jobs.cursor == moved_to
	jobs.menu = .None

	panel := rl.Vector2{40, f32(job_panel_top(height) + 20)}
	panel_taken := viewer_game_pointer(viewer, panel, true, 0, width, height)
	selection_kept := viewer.selected_creature == selected_before
	// The window's top-left corner is open ground in this view.
	ground_taken := viewer_game_pointer(viewer, rl.Vector2{2, 2}, true, 0, width, height)
	ground_cleared := !ground_taken && viewer.selected_creature != selected_before
	viewer.selected_creature = selected_before
	fmt.printfln("SMOKE GAME jobs tutorial mouse: to %s wheel=%d chosen=%v, back to %s wheel=%d chosen=%v, hover=%v rest keeps keys=%v, panel takes click=%v selection kept=%v ground clears=%v",
		job_name(jobs, other), other_steps, other_chosen, job_name(jobs, start_job), back_steps, back_chosen, hovered, rest_kept, panel_taken, selection_kept, ground_cleared)
	return other >= 0 && other_steps + back_steps > 0 && other_chosen && back_chosen && session.settlers[settler].jobs.job == start_job &&
		hovered && rest_kept && panel_taken && selection_kept && ground_cleared
}

// smoke_beginner_jobs runs the f_010 woodcutter trainee the script sets to work
// at (235,154) until he earns his certificate, in fixed steps.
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
	seconds := 0
	for seconds < 2000 && session.settlers[trainee].jobs.job == 50 {
		job_session_update(session, 1)
		seconds += 1
	}
	entry := &session.settlers[trainee]
	certified := entry.jobs.job == 7 && entry.jobs.bonus_points == 1 && job_set_has(tribe.mastered, 7)
	fmt.printfln("SMOKE GAME jobs beginner trainee job=%d after %ds bonus=%d tribe woodcutter master before=%v after=%v scripted workplaces=%d (%d fit)",
		entry.jobs.job, seconds, entry.jobs.bonus_points, before, job_set_has(tribe.mastered, 7), session.report.scripted_work, session.report.scripted_fitting)
	// With him selected, E lists "take away" first: choosing it frees him, and the
	// next E list's first entry sends him back to the nearest woodcutter's tent.
	if viewer_selected_settler(viewer) != trainee { fmt.eprintln("SMOKE GAME jobs: f_010 trainee not selected"); return false }
	viewer_jobs_step(viewer, 0, Job_Keys{workplace = true})
	release_first := jobs.menu == .Workplaces && len(jobs.places) > 0 && jobs.places[0].kind == .Release
	viewer_jobs_step(viewer, 0, Job_Keys{choose = true})
	released := entry.workplace < 0
	viewer_jobs_step(viewer, 0, Job_Keys{workplace = true})
	viewer_jobs_step(viewer, 0, Job_Keys{choose = true})
	workplace := entry.workplace
	fmt.printfln("SMOKE GAME jobs beginner workplace list release first=%v released=%v reassigned=%v notice=%q",
		release_first, released, workplace >= 0, string(jobs.notice[:jobs.notice_length]))
	// B opens Change Trade on his current trade; choosing it keeps his workplace
	// and opens no workplace list, which a real change of trade would.
	viewer_jobs_step(viewer, 0, Job_Keys{trade = true})
	on_current := jobs.menu == .Trades && jobs.options[jobs.cursor].current
	viewer_jobs_step(viewer, 0, Job_Keys{choose = true})
	kept := on_current && entry.jobs.job == 7 && entry.workplace == workplace && jobs.menu == .None
	fmt.printfln("SMOKE GAME jobs beginner current trade kept workplace=%v", kept)
	return certified && release_first && released && workplace >= 0 && kept
}

// smoke_select_settler selects the first drawn creature that is one of player
// 0's settlers, so the next drawn frame shows the job panel.
smoke_select_settler :: proc(viewer: ^Viewer, x, y: int) -> bool {
	for draw, i in viewer.map_view.mission_creature_draws {
		if draw.x == x && draw.y == y { viewer.selected_creature = i; return viewer_selected_settler(viewer) >= 0 }
	}
	return false
}

// smoke_capture_jobs renders the mission and the job panels of the selected
// settler into an offscreen window-sized target and writes it to `path`; with
// `menu`, the Change Trade list is open; with `chart`, the technology chart.
smoke_capture_jobs :: proc(viewer: ^Viewer, path: string, width, height: i32, menu, chart: bool) {
	jobs := &viewer.jobs
	viewer_sync_settler_looks(viewer)
	jobs.menu = .None
	jobs.chart = chart
	if selected := viewer_selected_settler(viewer); menu && selected >= 0 { open_trade_menu(jobs, selected) }
	view_width, view_height := game_view_size(viewer)
	if viewer.game_layer.id == 0 || viewer.game_layer.texture.width != i32(view_width) || viewer.game_layer.texture.height != i32(view_height) {
		if viewer.game_layer.id != 0 { rl.UnloadRenderTexture(viewer.game_layer) }
		viewer.game_layer = rl.LoadRenderTexture(i32(view_width), i32(view_height))
	}
	rl.BeginTextureMode(viewer.game_layer)
	rl.ClearBackground(rl.Color{12, 16, 18, 255})
	draw_map_terrain(&viewer.map_view, &viewer.assets, &viewer.camera)
	draw_mission_selection(viewer)
	draw_map_world(&viewer.map_view, &viewer.assets, &viewer.camera, 0)
	draw_job_markers(viewer)
	rlgl.DrawRenderBatchActive()
	rl.EndTextureMode()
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
	jobs.menu = .None
	jobs.chart = false
}

// draw_viewer_jobs draws the job panels in window space after the mission layer.
draw_viewer_jobs :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	if !jobs.active || viewer.mode != .Game { return }
	selected := viewer_selected_settler(viewer)
	if jobs.chart {
		draw_job_chart(jobs, &viewer.map_view.house_set, screen_width, screen_height)
	} else {
		if selected >= 0 { draw_settler_panel(jobs, selected, screen_height) }
		if jobs.menu != .None { draw_job_menu(jobs, screen_width, job_panel_top(screen_height)) }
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
