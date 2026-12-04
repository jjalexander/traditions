package cultures

import "core:fmt"
import rl "vendor:raylib"

// The game's side of construction (economy_construction.odin): a house the
// economy added gets its draw, world-order entry and combat house; a site's
// condition goes to combat and combat's back to the economy; sites draw by
// their progress. The build window and the placement preview are in
// viewer_build_gui.odin, the house window's Burn in viewer_house_gui.odin and
// the Repair pick in viewer_settler_gui.odin.

// viewer_sync_houses gives every workplace the session gained since the last
// call (a placed site) its map draw and combat house, and refreshes the sites'
// progress on their draws. Cheap when nothing changed.
viewer_sync_houses :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	// Combat holds the per-workplace draw list; it runs whenever the economy does.
	if !jobs.active || !jobs.economy.active || !jobs.combat.active { return }
	view := &viewer.map_view
	economy := &jobs.economy.economy
	combat := &jobs.combat
	session := &jobs.session
	for w in len(combat.house_draws) ..< len(session.workplaces) {
		place := &session.workplaces[w]
		draw := -1
		if view.has_house_set && place.house >= 0 && place.house < len(view.house_set.houses) {
			definition := &view.house_set.houses[place.house]
			if element, found := find_landscape(&view.landscape, definition.temp_landscape); found && definition.has_temp_landscape {
				append(&view.mission_houses, Mission_House_Draw{element = element, x = place.x, y = place.y, player = place.player, house = place.house})
				draw = len(view.mission_houses) - 1
				map_view_add_world_draw(view, .House, draw, place.x, place.y)
			}
		}
		door := w < len(economy.doors) ? economy.doors[w] : [2]int{place.x, place.y}
		set := construction_set_of(&view.house_set, place.house)
		base := house_base_cells(&view.landscape, &view.house_set, place.house, place.x, place.y)
		combat_add_house(&combat.state, &combat.config.rules, place.player, place.x, place.y, door[0], door[1], set, base)
		if w < len(economy.builds) {
			// A site starts at 0 HP; a house finished at placement is full.
			house := &combat.state.houses[len(combat.state.houses) - 1]
			house.condition = min(economy.builds[w].hp, house.max_condition)
			economy.builds[w].max_hp = house.max_condition
			house.destroyed = place.destroyed
		}
		append(&combat.house_draws, draw)
	}
	// The sites' draws follow their steps.
	for &place, w in session.workplaces {
		if w >= len(combat.house_draws) { break }
		draw := combat.house_draws[w]
		if draw < 0 || draw >= len(view.mission_houses) { continue }
		d := &view.mission_houses[draw]
		d.site = place.building && !place.destroyed
		if d.site && w < len(economy.builds) {
			build := &economy.builds[w]
			d.progress = build.build_time > 0 ? f32(build.steps) / f32(build.build_time) : 1
			d.fire_stage = 0
		}
		if place.destroyed && !d.destroyed {
			d.destroyed = true
			if viewer.selected_house == draw {
				viewer.selected_house = -1
				close_job_windows(jobs)
			}
		}
	}
}

// viewer_houses_changed is Player_World.houses_changed: a site was placed or a
// house demolished.
viewer_houses_changed :: proc(user: rawptr) {
	viewer_sync_houses((^Viewer)(user))
}

// viewer_construction_push_hp passes the conditions the economy changed this
// step (site steps, repairs) to combat, which draws and damages them.
viewer_construction_push_hp :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	if !combat.active || !viewer.jobs.economy.active { return }
	economy := &viewer.jobs.economy.economy
	for &build, w in economy.builds {
		if !build.hp_changed { continue }
		build.hp_changed = false
		if w < len(combat.state.houses) && !combat.state.houses[w].destroyed {
			combat.state.houses[w].condition = min(build.hp, combat.state.houses[w].max_condition)
		}
	}
}

// viewer_construction_pull_hp copies combat's conditions (blows) back, so the
// economy's repair and site steps start from the damaged value.
viewer_construction_pull_hp :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	if !combat.active || !viewer.jobs.economy.active { return }
	economy := &viewer.jobs.economy.economy
	for &house, w in combat.state.houses {
		if w >= len(economy.builds) { break }
		economy.builds[w].hp = house.condition
		economy.builds[w].max_hp = house.max_condition
	}
}

// smoke_construction builds a house the way the player does: C opens the build
// window, a click on the row of the menu's cheapest house starts placing, and a
// left click on the map, where the preview accepts the anchor, sends
// Command_Place_Site. Then the mission runs until the builders have carried
// every good and the site is finished: it stops being a site, its draw is a
// plain house and the economy counts it built. The anchor is the first one
// near player 0's first builder that the check accepts and that the window's
// centre names once the camera is on it.
smoke_construction :: proc(viewer: ^Viewer, capture: string) -> bool {
	jobs := &viewer.jobs
	if !jobs.active || !jobs.economy.active || !jobs.combat.active || !viewer.map_view.has_house_set {
		fmt.eprintln("SMOKE GAME construction: no session, economy or combat")
		return false
	}
	economy := &jobs.economy.economy
	session := &jobs.session
	houses := &viewer.map_view.house_set
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	viewer.selected_creature, viewer.selected_house = -1, -1
	close_job_windows(jobs)
	builders, first_builder := 0, -1
	for &settler, i in session.settlers {
		if settler.player != LOCAL_PLAYER || (settler.jobs.job != JOB_BUILDER_TRAINEE && settler.jobs.job != JOB_BUILDER_MASTER) { continue }
		builders += 1
		if first_builder < 0 { first_builder = i }
	}
	if first_builder < 0 { fmt.eprintln("SMOKE GAME construction: player 0 has no builder"); return false }
	if capture != "" { smoke_capture_jobs(viewer, fmt.tprintf("%s-window.png", capture), width, height, false, false, build_window = true) }
	// The window, through the key.
	jobs.last_pointer = rl.Vector2{f32(width) / 2, f32(height) / 2}
	viewer_jobs_step(viewer, Job_Keys{build = true})
	if !jobs.build.open { fmt.eprintln("SMOKE GAME construction: C did not open the build window"); return false }
	menu := jobs.build.menu[:]
	cheapest, cheapest_goods := -1, 1 << 30
	for house, row in menu {
		build := construction_new_build(&economy.config.construction, houses, house, true)
		total := 0
		for n in build.needed { total += n }
		if total > 0 && total < cheapest_goods { cheapest, cheapest_goods = row, total }
	}
	if cheapest < 0 { fmt.eprintfln("SMOKE GAME construction: no house in the menu (%d rows) needs goods", len(menu)); return false }
	scale := ingame_gui_scale(height)
	inside := jobs.build.origin + rl.Vector2{TRADE_WINDOW_WIDTH / 2, TRADE_LIST_Y + 20} * f32(scale)
	for steps := 0; (cheapest < jobs.build.first || cheapest >= jobs.build.first + TRADE_VISIBLE_ROWS) && steps < len(menu); steps += 1 {
		_ = viewer_game_pointer(viewer, Game_Pointer{position = inside, wheel = cheapest < jobs.build.first ? 1 : -1}, width, height)
	}
	row_point := trade_list_row_centre(jobs.build.origin, scale, jobs.build.first, build_gui_rows(&jobs.build), cheapest)
	_ = viewer_game_pointer(viewer, Game_Pointer{position = row_point, left_pressed = true, left_down = true}, width, height)
	if !jobs.build.placing || jobs.build.house != menu[cheapest] { fmt.eprintln("SMOKE GAME construction: the row click did not start placing"); return false }
	house := jobs.build.house
	name := build_house_name(viewer, house)
	// An anchor the preview accepts, under the window's centre.
	centre := rl.Vector2{f32(width) / 2, f32(height) / 2}
	view_width, view_height := game_view_size(viewer)
	sx, sy := session.settlers[first_builder].x, session.settlers[first_builder].y
	anchor_x, anchor_y, found := 0, 0, false
	refused := 0
	search: for r in 2 ..< 40 {
		for i in 0 ..< 6 * r {
			x, y := hex_ring_cell(sx, sy, r, i)
			if !construction_on_lattice(x, y) { continue }
			if construction_check_place(economy, session, houses, LOCAL_PLAYER, house, x, y) != .None { refused += 1; continue }
			viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, x, y), viewer.camera.zoom, view_width, view_height)
			cx, cy := build_cell_at(viewer, centre, width, height)
			if build_check(viewer, house, cx, cy) != .None { continue }
			anchor_x, anchor_y, found = cx, cy, true
			break search
		}
	}
	if !found { fmt.eprintfln("SMOKE GAME construction: no anchor for %s near %d,%d (%d refused)", name, sx, sy, refused); return false }
	if capture != "" {
		// The capture closes the windows and ends placing; placing resumes.
		smoke_capture_jobs(viewer, fmt.tprintf("%s-placing.png", capture), width, height, false, false, placing = house)
		jobs.build.placing, jobs.build.house = true, house
	}
	workplaces_before := len(session.workplaces)
	built_before := economy.counts.houses_built
	_ = viewer_game_pointer(viewer, Game_Pointer{position = centre, left_pressed = true, left_down = true}, width, height)
	if jobs.build.placing || len(session.workplaces) != workplaces_before + 1 {
		fmt.eprintfln("SMOKE GAME construction: the map click placed no site (notice %q)", string(jobs.notice[:jobs.notice_length]))
		return false
	}
	site := len(session.workplaces) - 1
	drawn := site < len(jobs.combat.house_draws) && jobs.combat.house_draws[site] >= 0
	site_drawn := drawn && viewer.map_view.mission_houses[jobs.combat.house_draws[site]].site
	place := &session.workplaces[site]
	fmt.printfln("SMOKE GAME construction %s (%d goods) placed at %d,%d through the build window: site %d building %v drawn as site %v, builders %d",
		name, cheapest_goods, anchor_x, anchor_y, site, place.building, site_drawn, builders)
	deliveries_before := 0
	for n in economy.counts.site_deliveries { deliveries_before += n }
	steps := 0
	for ; steps < 60 * 60 * 20 && session.workplaces[site].building && !session.workplaces[site].destroyed; steps += 1 { viewer_jobs_sim_step(viewer) }
	place = &session.workplaces[site]
	deliveries := -deliveries_before
	for n in economy.counts.site_deliveries { deliveries += n }
	plain := drawn && !viewer.map_view.mission_houses[jobs.combat.house_draws[site]].site
	condition := jobs.combat.state.houses[site].condition
	fmt.printfln("SMOKE GAME construction finished %v after %.1f s: deliveries %d, built %d -> %d, drawn plain %v, condition %d/%d",
		!place.building, f64(steps) * SIM_STEP, deliveries, built_before, economy.counts.houses_built, plain, condition, jobs.combat.state.houses[site].max_condition)
	return place.building == false && !place.destroyed && site_drawn && plain && deliveries >= cheapest_goods && economy.counts.houses_built == built_before + 1
}
