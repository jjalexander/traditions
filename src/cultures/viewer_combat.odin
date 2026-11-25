package cultures

import "core:fmt"
import "core:math"
import "core:os"
import "core:path/filepath"
import "core:time"
import rl "vendor:raylib"

// Combat in the game session: it starts with the economy, whose walkers it
// moves, and runs in each sim step right after it (combat.odin has the rules).
// It reads the settlers' cells into Combat_Body records, applies the step's
// orders to their walkers, draws the attack poses over the economy's stand
// poses, and releases the dead. config/combat.yaml is read at mission start and
// again when it changes on disk, checked about once a second from the frame
// loop, never inside a sim step.

COMBAT_CONFIG_CHECK_SECONDS :: 1.0

Viewer_Combat :: struct {
	active:         bool,
	config:         Combat_Config,
	has_config:     bool,
	state:          Combat_State,
	// Per unit of the config: its attack resolved against the animations.
	attacks:        [dynamic]Combat_Attack,
	// Per settler.
	bodies:         [dynamic]Combat_Body,
	posed:          [dynamic]bool,
	creature_types: [dynamic]int,
	shown_jobs:     [dynamic]int,
	// Per settler: his walk type's wait animations, and when his hungry message
	// last went out (sim seconds, -1 never).
	waits:          [dynamic]Combat_Waits,
	hungry_at:      [dynamic]f64,
	// The file's last modification time, and when it was last looked at.
	config_time:    time.Time,
	config_checked: f64,
	reloads:        int,
}

// viewer_combat_load_config reads config/combat.yaml (or keeps the built-in
// values when it is missing) and logs one line with the swordsman's timing.
@(private = "file")
viewer_combat_load_config :: proc(combat: ^Viewer_Combat, reason: string) {
	if combat.has_config { destroy_combat_config(&combat.config) }
	reader := Config_Reader{file = COMBAT_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	text, read_error := os.read_entire_file(COMBAT_CONFIG_PATH, context.allocator)
	defer delete(text)
	source := "built-in values (no file)"
	if read_error == nil {
		combat.config = load_combat_config(string(text), &reader)
		source = COMBAT_CONFIG_PATH
		if info, stat_error := os.stat(COMBAT_CONFIG_PATH, context.temp_allocator); stat_error == nil { combat.config_time = info.modification_time }
	} else {
		combat.config = combat_default_config()
		combat.config_time = {}
	}
	combat.has_config = true
	for warning in reader.warnings { fmt.eprintfln("COMBAT warning: %s", warning) }
	summary := "no soldier_a unit"
	if unit := combat_find_unit(&combat.config, "soldier_a"); unit >= 0 { summary = combat_unit_summary(&combat.config.units[unit]) }
	fmt.printfln("COMBAT config %s from %s: %d units, %d warnings; %s", reason, source, len(combat.config.units), len(reader.warnings), summary)
}

// viewer_combat_resolve binds every unit to its animations and every settler to
// his unit.
@(private = "file")
viewer_combat_resolve :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	view := &viewer.map_view
	reader := Config_Reader{file = COMBAT_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	clear(&combat.attacks)
	for &unit in combat.config.units { append(&combat.attacks, resolve_combat_attack(&unit, &view.animations, &reader)) }
	for warning in reader.warnings { fmt.eprintfln("COMBAT warning: %s", warning) }
	for i in 0 ..< len(combat.shown_jobs) { combat.shown_jobs[i] = -1 }
	viewer_combat_refresh_settlers(viewer)
}

// viewer_combat_refresh_settlers re-reads the unit and stats of every settler
// whose job changed since the last look.
@(private = "file")
viewer_combat_refresh_settlers :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	session := &viewer.jobs.session
	view := &viewer.map_view
	mission := filepath.stem(viewer.game_map)
	for &settler, i in session.settlers {
		if combat.shown_jobs[i] == settler.jobs.job { continue }
		combat.shown_jobs[i] = settler.jobs.job
		body := &combat.bodies[i]
		body.player = settler.player
		body.unit = -1
		body.attack, body.defence, body.reach, body.guard = 0, 0, 1, 0
		body.flags = 0
		if job_type, known := job_type_for(&session.book, settler.jobs.job); known { body.flags = job_type.flags }
		combat.waits[i] = {}
		body.waits = &combat.waits[i]
		if draw := settler_draw_index(viewer, i); draw >= 0 {
			if walk, walk_found := find_walk_type(&view.walks, view.mission_creature_draws[draw].walk_type); walk_found {
				combat.waits[i] = combat_resolve_waits(walk, &view.animations)
			}
		}
		type_index, found := mission_creature_type_index(&view.creature_set, settler.jobs.job)
		combat.creature_types[i] = found ? type_index : -1
		if !found { continue }
		creature := &view.creature_set.types[type_index]
		body.attack, body.defence = creature.attack, creature.defence
		body.reach, body.guard = max(creature.attack_range, 1), creature.guard_range
		unit_index := combat_unit_for(&combat.config, creature.name, settler.name_text, settler.has_name, mission)
		if unit_index < 0 || unit_index >= len(combat.attacks) || !combat.attacks[unit_index].ok { continue }
		unit := &combat.config.units[unit_index]
		body.unit = unit_index
		if !unit.attack_from_cif { body.attack = unit.attack }
		if !unit.defence_from_cif { body.defence = unit.defence }
		if !unit.reach_from_cif { body.reach = unit.reach }
		if !unit.guard_from_cif { body.guard = unit.guard_radius }
	}
}

// begin_viewer_combat starts combat for the session that just began, with the
// mission's SetDiplomacy lines over the starting attitudes.
begin_viewer_combat :: proc(viewer: ^Viewer) {
	end_viewer_combat(viewer)
	combat := &viewer.jobs.combat
	if !viewer.jobs.economy.active { return }
	viewer_combat_load_config(combat, "loaded")
	count := len(viewer.jobs.session.settlers)
	combat.attacks = make([dynamic]Combat_Attack)
	combat.bodies = make([dynamic]Combat_Body, count)
	combat.posed = make([dynamic]bool, count)
	combat.creature_types = make([dynamic]int, count)
	combat.shown_jobs = make([dynamic]int, count)
	combat.waits = make([dynamic]Combat_Waits, count)
	combat.hungry_at = make([dynamic]f64, count)
	for &at in combat.hungry_at { at = -1 }
	for &body in combat.bodies { body = Combat_Body{unit = -1, heading = -1} }
	viewer_combat_resolve(viewer)
	viewer_combat_fill_bodies(viewer)
	begin_combat_state(&combat.state, &combat.config, combat.bodies[:], LOCAL_PLAYER)
	diplomacy := 0
	in_startup := false
	for line in viewer.map_view.mission.cif.lines {
		if line.kind == 1 { in_startup = entry_name_equal(line.text, "StartUp"); continue }
		if !in_startup || line.kind != 2 { continue }
		tokens, token_count, ok := mission_tokens(line.text)
		if !ok || token_count != 4 || !entry_name_equal(tokens[0], "SetDiplomacy") { continue }
		a, a_ok := mission_int(tokens[1])
		b, b_ok := mission_int(tokens[2])
		v, v_ok := mission_int(tokens[3])
		if a_ok && b_ok && v_ok && combat_set_attitude(&combat.state, a, b, v) { diplomacy += 1 }
	}
	combat.config_checked = rl.GetTime()
	combat.active = true
	_ = diplomacy
}

end_viewer_combat :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	destroy_combat_state(&combat.state)
	delete(combat.attacks)
	delete(combat.bodies)
	delete(combat.posed)
	delete(combat.creature_types)
	delete(combat.shown_jobs)
	delete(combat.waits)
	delete(combat.hungry_at)
	if combat.has_config { destroy_combat_config(&combat.config) }
	reloads := combat.reloads
	combat^ = Viewer_Combat{reloads = reloads}
}

// viewer_combat_watch_config re-reads the file when its modification time
// changed, at most once per COMBAT_CONFIG_CHECK_SECONDS.
viewer_combat_watch_config :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	now := rl.GetTime()
	if now - combat.config_checked < COMBAT_CONFIG_CHECK_SECONDS { return }
	combat.config_checked = now
	viewer_combat_reload_if_changed(viewer)
}

// viewer_combat_reload_if_changed reloads when the file's time differs from the
// one last read; reports whether it did.
viewer_combat_reload_if_changed :: proc(viewer: ^Viewer) -> bool {
	combat := &viewer.jobs.combat
	info, stat_error := os.stat(COMBAT_CONFIG_PATH, context.temp_allocator)
	changed := stat_error == nil ? info.modification_time != combat.config_time : combat.config_time != {}
	if !changed { return false }
	viewer_combat_load_config(combat, "reloaded")
	combat.reloads += 1
	viewer_combat_resolve(viewer)
	return true
}

// viewer_combat_cancel drops a settler's attack: a walk order replaces it.
viewer_combat_cancel :: proc(viewer: ^Viewer, settler: int) {
	combat := &viewer.jobs.combat
	if !combat.active || settler < 0 || settler >= len(combat.state.fighters) { return }
	combat_cancel(&combat.state, settler)
	if walker := viewer_combat_walker(viewer, settler); walker != nil { walker.fighting = false }
}

@(private = "file")
viewer_combat_walker :: proc(viewer: ^Viewer, settler: int) -> ^Walker {
	economy := &viewer.jobs.economy.economy
	if settler < 0 || settler >= len(economy.walker_of_settler) { return nil }
	index := economy.walker_of_settler[settler]
	if index < 0 { return nil }
	return &economy.pool.walkers[index]
}

@(private = "file")
viewer_combat_draw :: proc(viewer: ^Viewer, settler: int) -> int {
	economy := &viewer.jobs.economy.economy
	if settler < 0 || settler >= len(economy.walker_of_settler) { return -1 }
	index := economy.walker_of_settler[settler]
	if index < 0 || index >= len(viewer.jobs.economy.looks) { return -1 }
	return viewer.jobs.economy.looks[index].draw
}

// viewer_order_attack is the right-click attack order of the selected soldier
// on a creature (0x434eb2): refused for a non-soldier or a target he may not
// attack. A running walk order on him ends where he is.
viewer_order_attack :: proc(viewer: ^Viewer, attacker, target: int) -> bool {
	combat := &viewer.jobs.combat
	if !combat.active { return false }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	if !combat_order_attack(&combat.state, &combat.config, combat.bodies[:], attacker, target) { return false }
	if draw := viewer_combat_draw(viewer, attacker); draw >= 0 && viewer.move.active && viewer.move.draw_index == draw { viewer_halt_move(viewer) }
	return true
}

// viewer_right_click_settler is what a right-click on one of the session's
// settlers does with the current selection (combat_right_click): Select for
// the local player's own, Attack when the selected soldier took the order,
// Nothing otherwise. Without combat, only his own are selected.
viewer_right_click_settler :: proc(viewer: ^Viewer, target: int) -> Combat_Click {
	jobs := &viewer.jobs
	combat := &jobs.combat
	if target < 0 || target >= len(jobs.session.settlers) { return .Nothing }
	if !combat.active { return jobs.session.settlers[target].player == LOCAL_PLAYER ? .Select : .Nothing }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	click := combat_right_click(&combat.state, &combat.config, combat.bodies[:], LOCAL_PLAYER, viewer_selected_settler(viewer), target)
	if click == .Attack && !viewer_order_attack(viewer, viewer_selected_settler(viewer), target) { return .Nothing }
	return click
}

// viewer_combat_fill_bodies reads every settler's cell and motion: the walker's
// nearer cell, or the draw's while a walk order moves him.
@(private = "file")
viewer_combat_fill_bodies :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	view := &viewer.map_view
	for &body, i in combat.bodies {
		// The settler array never grows during a session, so the pointer holds.
		body.life = &viewer.jobs.session.settlers[i].life
		// The needs' regeneration stops at the unit's full life (0 = 200).
		viewer.jobs.session.settlers[i].needs.life_max = combat_max_life(&combat.config, body.unit)
		walker := viewer_combat_walker(viewer, i)
		draw_index := viewer_combat_draw(viewer, i)
		if walker == nil || draw_index < 0 {
			body.hidden = true
			continue
		}
		draw := &view.mission_creature_draws[draw_index]
		entry := &viewer.jobs.session.settlers[i]
		body.ordered = viewer.move.active && viewer.move.draw_index == draw_index
		body.hidden = walker.hidden || draw.hidden || walker.dead || entry.dead
		body.workplace = entry.workplace >= 0
		body.errand = walker.task.need != .None
		body.asleep = walker.task.need == .Sleep
		body.walk_failed = walker.path_failed
		// A soldier in the idle cycle takes his decisions from combat's selector.
		walker.combat_idle = combat.config.rules.idle_engage && body.unit >= 0 && body.flags & MASTER_TYPE_SOLDIER != 0 && !body.workplace
		if body.ordered {
			body.x, body.y = draw.x, draw.y
			body.moving = true
			body.heading = -1
			continue
		}
		body.x, body.y = walker_nearest_cell(walker)
		body.moving = walker.motion != .Standing
		body.heading = -1
		if walker.motion == .Walking {
			dx, dy := walker_heading(walker)
			body.heading = heading_direction(dx, dy)
		}
	}
}

// viewer_combat_bind gives the rules the session's walk grid and the needs
// the selector consults.
@(private = "file")
viewer_combat_bind :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	combat.state.grid = viewer.jobs.economy.active ? &viewer.jobs.economy.economy.grid : nil
	combat.state.hooks = Combat_Hooks{user = viewer, feed = viewer_combat_feed, sleep = viewer_combat_sleep}
}

// viewer_combat_feed is the selector's food step for a soldier (findings 1):
// below the eating line he drinks his beer (0x45a950); still below it, the
// hungry message, at most once per hungry_message_seconds. Soldiers never
// fetch food.
@(private = "file")
viewer_combat_feed :: proc(user: rawptr, settler: int) {
	viewer := (^Viewer)(user)
	combat := &viewer.jobs.combat
	economy := &viewer.jobs.economy.economy
	entry := &viewer.jobs.session.settlers[settler]
	needs := &economy.needs
	if !needs.active || entry.dead || !entry.needs.tracked || entry.needs.food >= needs.config.eat_below { return }
	needs_beer(&needs.config, &entry.needs)
	if entry.needs.food >= needs.config.eat_below { return }
	last := combat.hungry_at[settler]
	if last >= 0 && combat.state.seconds - last < combat.config.rules.hungry_message_seconds { return }
	combat.hungry_at[settler] = combat.state.seconds
	if entry.player == LOCAL_PLAYER { job_notice(&viewer.jobs, "%s is hungry", job_name(&viewer.jobs, entry.jobs.job)) }
}

// viewer_combat_sleep is the selector's rest step: below the sleep line the
// needs' Sleep (task 24) starts: a soldier (WalkOn 256) naps on a free spot
// near him, his own cell if free (needs_world.odin, economy_needs.odin).
@(private = "file")
viewer_combat_sleep :: proc(user: rawptr, settler: int) -> bool {
	viewer := (^Viewer)(user)
	economy := &viewer.jobs.economy.economy
	entry := &viewer.jobs.session.settlers[settler]
	needs := &economy.needs
	if !needs.active || entry.dead || !entry.needs.tracked || entry.needs.sleep >= needs.config.sleep_below { return false }
	index := economy.walker_of_settler[settler]
	if index < 0 { return false }
	walker := &economy.pool.walkers[index]
	walker.fighting = false
	task_need_start(economy, &viewer.jobs.session, index, .Sleep)
	return walker.task.need == .Sleep
}

// viewer_combat_sim_step runs combat for one sim step, after the economy.
viewer_combat_sim_step :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	viewer_combat_bind(viewer)
	combat_step(&combat.state, &combat.config, combat.attacks[:], combat.bodies[:], SIM_STEP)
	economy := &viewer.jobs.economy.economy
	pool := &economy.pool
	for order in combat.state.orders {
		walker := viewer_combat_walker(viewer, order.settler)
		if walker == nil { continue }
		index := economy.walker_of_settler[order.settler]
		switch order.kind {
		case .Walk:
			walker.fighting = true
			if order.within > 0 {
				walker_send_within(pool, index, order.x, order.y, order.within)
			} else {
				walker_send(pool, index, Path_Goal{x = order.x, y = order.y})
			}
		case .Wake:
			// The needs' errand ends where he stands, without its gain.
			if walker.task.need != .None { task_need_stop(economy, &viewer.jobs.session, index) }
		case .Stop:
			walker.fighting = false
			// He finishes the step he is in and stands.
			if walker.motion == .Walking {
				resize(&walker.path, walker.path_next)
			} else if walker.motion == .Waiting_Path {
				walker_stop(pool, index)
			}
		case .Kill:
			viewer_combat_kill(viewer, order.settler)
		case .Remove:
			walker.hidden = true
			if draw := viewer_combat_draw(viewer, order.settler); draw >= 0 {
				viewer.map_view.mission_creature_draws[draw].hidden = true
				viewer.map_view.mission_creature_draws[draw].interpolate = false
			}
		}
	}
	for &fighter, i in combat.state.fighters {
		if fighter.task == .None && !fighter.walking && !fighter.dead {
			if walker := viewer_combat_walker(viewer, i); walker != nil && walker.fighting && walker.motion == .Standing { walker.fighting = false }
		}
		viewer_combat_pose(viewer, i)
	}
}

// viewer_combat_pose draws a fighter who stands: the attack frame of his
// facing while he swings or holds, walk frame 0 of the new direction while he
// turns (0x4140c2); the stand pose again once he stops.
@(private = "file")
viewer_combat_pose :: proc(viewer: ^Viewer, settler: int) {
	combat := &viewer.jobs.combat
	fighter := &combat.state.fighters[settler]
	walker := viewer_combat_walker(viewer, settler)
	draw_index := viewer_combat_draw(viewer, settler)
	if walker == nil || draw_index < 0 { return }
	view := &viewer.map_view
	draw := &view.mission_creature_draws[draw_index]
	body := &combat.bodies[settler]
	standing := !fighter.dead && walker.motion == .Standing && !body.ordered && !body.hidden && body.unit >= 0
	attacking := standing && fighter.task == .Attack && fighter.phase != .Approach
	// The idle cycle owns his pose while he stands: the wait animation, its turn,
	// and between waits the last frame shown (the original keeps it).
	idling := standing && fighter.task == .None && (fighter.idle == .Wait || fighter.idle == .Brain)
	if !attacking && !idling {
		if combat.posed[settler] && walker.motion == .Standing && !body.ordered {
			if walk := walk_animations(viewer, draw.walk_type); walk.ok && walk.stand >= 0 {
				stand := &view.animations.animations[walk.stand]
				draw.animation = walk.stand
				draw.frame = stand.bob_offset + stand.bobs[0]
			}
		}
		combat.posed[settler] = false
		return
	}
	draw.offset_x, draw.offset_y = 0, 0
	draw.interpolate = false
	combat.posed[settler] = true
	// While a turn has taken no step the old pose holds; each step shows walk
	// frame 0 of the new direction (0x4140c2).
	turn_pose :: proc(viewer: ^Viewer, draw: ^Mission_Creature_Draw, fighter: ^Combat_Fighter) {
		if fighter.turn_done == 0 { return }
		walk := walk_animations(viewer, draw.walk_type)
		if !walk.ok || fighter.facing < 0 || walk.walk[fighter.facing] < 0 { return }
		entry := &viewer.map_view.animations.animations[walk.walk[fighter.facing]]
		draw.animation = walk.walk[fighter.facing]
		draw.frame = entry.bob_offset + entry.bobs[0]
	}
	if idling {
		if fighter.idle != .Wait { return }
		if fighter.wait_elapsed + COMBAT_EPSILON < original_ticks_to_seconds(f64(fighter.wait_turn_ticks)) {
			turn_pose(viewer, draw, fighter)
			return
		}
		waits := &combat.waits[settler]
		if fighter.wait_set < 0 || fighter.wait_set >= waits.count { return }
		wait := &waits.sets[fighter.wait_set]
		if wait.animation < 0 || wait.frames <= 0 { return }
		entry := &view.animations.animations[wait.animation]
		frame_seconds := f64(max(wait.ticks_per_frame, 1)) * ORIGINAL_TICK_SECONDS
		played := max(int(math.floor(fighter.wait_anim / frame_seconds + COMBAT_EPSILON)), 0)
		frame := wait.loops ? played % wait.frames : min(played, wait.frames - 1)
		draw.animation = wait.animation
		draw.frame = entry.bob_offset + entry.bobs[frame % len(entry.bobs)]
		return
	}
	attack := &combat.attacks[body.unit]
	switch fighter.phase {
	case .Approach, .Ready:
	case .Turn:
		turn_pose(viewer, draw, fighter)
	case .Swing, .Pause:
		elapsed := fighter.phase == .Swing ? fighter.elapsed : attack.swing_seconds
		draw.animation, draw.frame = combat_attack_bob(attack, fighter.facing, elapsed)
	}
}

// viewer_combat_kill releases a dead settler (0x411203): his place in the
// session and its workplace, his walker and whatever it had claimed, and the
// selection and windows if he was selected.
@(private = "file")
viewer_combat_kill :: proc(viewer: ^Viewer, settler: int) {
	jobs := &viewer.jobs
	economy := &jobs.economy.economy
	// The one death path (wounds or starvation): the session's links and the
	// walker (job_session_kill, economy_release_dead_walker; both idempotent).
	job_session_kill(&jobs.session, settler)
	economy_release_dead_walker(economy, economy.walker_of_settler[settler])
	draw := viewer_combat_draw(viewer, settler)
	if draw < 0 { return }
	if viewer.move.active && viewer.move.draw_index == draw { viewer_halt_move(viewer) }
	if viewer.selected_creature == draw {
		viewer.selected_creature = -1
		close_job_windows(jobs)
	}
}

// viewer_settler_heart_life is a settler's life on the heart's 0..200 scale
// (selection_heart_sprite); full without combat.
viewer_settler_heart_life :: proc(viewer: ^Viewer, settler: int) -> int {
	combat := &viewer.jobs.combat
	if !combat.active || settler < 0 || settler >= len(combat.state.fighters) || settler >= len(combat.bodies) { return 200 }
	full := combat_max_life(&combat.config, combat.bodies[settler].unit)
	return viewer.jobs.session.settlers[settler].life * 200 / max(full, 1)
}

// viewer_creature_heart_life is the heart life of the creature a draw shows.
viewer_creature_heart_life :: proc(viewer: ^Viewer, draw_index: int) -> int {
	if !viewer.jobs.active || draw_index < 0 || draw_index >= len(viewer.map_view.mission_creature_draws) { return 200 }
	settler, found := job_session_settler_for_source(&viewer.jobs.session, viewer.map_view.mission_creature_draws[draw_index].source)
	return found ? viewer_settler_heart_life(viewer, settler) : 200
}

// smoke_combat duels two hostile swordsmen I of c1_10: player 0's first one
// is placed near player 2's first through the session's walker and ordered by
// a right-click on him (or the hostile swordsman drawn over him). It checks the blows land at the impact times, the life
// values fall by 25, one side dies, and the heart frame changes; a capture
// mid-swing goes to `capture`.
smoke_combat :: proc(viewer: ^Viewer, capture: string) -> bool {
	jobs := &viewer.jobs
	combat := &jobs.combat
	session := &jobs.session
	if !combat.active { fmt.eprintln("SMOKE GAME combat: no combat for the session"); return false }
	// The reload path, as when the file changes on disk: a forgotten time reads
	// as a change.
	combat.config_time = {}
	reloaded := viewer_combat_reload_if_changed(viewer)
	fmt.printfln("SMOKE GAME combat config reload=%v reloads=%d", reloaded, combat.reloads)
	if !reloaded { return false }
	attacker, target := -1, -1
	for &settler, i in session.settlers {
		if settler.jobs.job != 82 { continue }
		if settler.player == LOCAL_PLAYER && attacker < 0 { attacker = i }
		if settler.player != LOCAL_PLAYER && target < 0 && combat_hostile(&combat.state, &combat.config.rules, LOCAL_PLAYER, settler.player) { target = i }
	}
	if attacker < 0 || target < 0 { fmt.eprintfln("SMOKE GAME combat: no hostile swordsmen I (attacker %d, target %d)", attacker, target); return false }
	economy := &jobs.economy.economy
	attacker_walker := economy.walker_of_settler[attacker]
	target_walker := economy.walker_of_settler[target]
	// A few cells east of the target, so the attacker walks to him himself.
	tx, ty := economy.pool.walkers[target_walker].x, economy.pool.walkers[target_walker].y
	place_x, place_y := tx, ty
	for dx in 2 ..< 6 {
		if !walk_grid_blocked(&economy.grid, tx + dx, ty) && !walk_grid_blocked(&economy.grid, tx + dx - 1, ty) { place_x = tx + dx; break }
	}
	walker_place(&economy.pool, attacker_walker, place_x, place_y)
	if draw := viewer_combat_draw(viewer, attacker); draw >= 0 {
		d := &viewer.map_view.mission_creature_draws[draw]
		d.x, d.y = place_x, place_y
		d.interpolate = true
		viewer_select_creature(viewer, draw)
	}
	heart_before := selection_heart_sprite(viewer_settler_heart_life(viewer, attacker))
	target_heart_before := selection_heart_sprite(viewer_settler_heart_life(viewer, target))
	// The order goes through the player's right-click on the target: his
	// sprite is loaded so the pick sees it.
	if target_draw := viewer_combat_draw(viewer, target); target_draw >= 0 {
		viewer_centre_on_settler(viewer, target_draw)
		_, _ = creature_texture(&viewer.map_view, &viewer.assets, target_draw, viewer.map_view.mission_creature_draws[target_draw].frame, false)
		pointer := smoke_settler_pointer(viewer, target_draw, rl.GetScreenWidth(), rl.GetScreenHeight())
		viewer_right_click(viewer, pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
	}
	if !combat_attacking(&combat.state, attacker) { fmt.eprintln("SMOKE GAME combat: the right-click gave no attack order"); return false }
	// A neighbour's sprite may cover the aimed one; the pick takes the sprite on
	// top, so any hostile swordsman I under the pointer will do.
	if picked := combat.state.fighters[attacker].target; picked != target {
		if picked < 0 || picked >= len(session.settlers) || session.settlers[picked].jobs.job != 82 ||
		   !combat_hostile(&combat.state, &combat.config.rules, LOCAL_PLAYER, session.settlers[picked].player) {
			fmt.eprintfln("SMOKE GAME combat: the right-click picked settler %d, not a hostile swordsman I", picked)
			return false
		}
		fmt.printfln("SMOKE GAME combat right-click picked settler %d, drawn over %d", picked, target)
		target = picked
		target_walker = economy.walker_of_settler[target]
		tx, ty = economy.pool.walkers[target_walker].x, economy.pool.walkers[target_walker].y
		target_heart_before = selection_heart_sprite(viewer_settler_heart_life(viewer, target))
	}
	fmt.printfln("SMOKE GAME combat right-click ordered the attack on settler %d", target)
	attacker_unit := combat.bodies[attacker].unit
	attack := &combat.attacks[attacker_unit]
	// His idle waits come from the game's walk and animation data: the
	// swordsman's two play-once sets with their Event 140 frames.
	waits := &combat.waits[attacker]
	waits_ok := waits.count == 2
	for &wait in waits.sets[:waits.count] {
		waits_ok = waits_ok && !wait.loops && wait.start_direction == 1 && wait.check_count >= 2
		fmt.printfln("SMOKE GAME combat wait %s frames=%d loops=%v start=%d end=%d event140=%v",
			viewer.map_view.animations.animations[wait.animation].name, wait.frames, wait.loops, wait.start_direction, wait.end_direction, wait.checks[:wait.check_count])
	}
	if !waits_ok { fmt.eprintfln("SMOKE GAME combat: the swordsman's wait animations did not resolve (%d sets)", waits.count); return false }
	cycle := attack.swing_seconds + attack.pause_seconds
	impact := combat_impact_seconds(attack, 0)
	fmt.printfln("SMOKE GAME combat map=%s attacker=%d (player %d, %s) at %d,%d target=%d (player %d) at %d,%d hostile=%v/%v %s",
		viewer.game_map, attacker, session.settlers[attacker].player, combat.config.units[attacker_unit].name, place_x, place_y, target, session.settlers[target].player, tx, ty,
		combat_hostile(&combat.state, &combat.config.rules, LOCAL_PLAYER, session.settlers[target].player),
		combat_hostile(&combat.state, &combat.config.rules, session.settlers[target].player, LOCAL_PLAYER), combat_unit_summary(&combat.config.units[attacker_unit]))
	first_swing := -1.0
	blows := 0
	timing_ok := true
	lives := make([dynamic]int, context.temp_allocator)
	answer_lives := make([dynamic]int, context.temp_allocator)
	died := -1
	captured := false
	for step := 0; step < 60 * 60 && died < 0; step += 1 {
		viewer_jobs_sim_step(viewer)
		for event in combat.state.events {
			if event.kind == .Swing && event.attacker == attacker && first_swing < 0 { first_swing = event.seconds }
			if event.kind == .Hit && event.attacker == attacker {
				expected := first_swing + impact + f64(blows) * cycle
				on_time := abs(event.seconds - expected) <= SIM_STEP + 1e-6
				timing_ok = timing_ok && on_time
				fmt.printfln("SMOKE GAME combat blow %d at %.3f s (expected %.3f) damage=%d life %d", blows + 1, event.seconds - first_swing, expected - first_swing, event.damage, event.life)
				append(&lives, event.life)
				blows += 1
			}
			if event.kind == .Hit && event.attacker == target { append(&answer_lives, event.life) }
			if event.kind == .Hit && event.victim == attacker {
				fmt.printfln("SMOKE GAME combat answer by settler %d (player %d) at %.3f s life %d", event.attacker, session.settlers[event.attacker].player, event.seconds - first_swing, event.life)
			}
			if (event.kind == .Pursue || event.kind == .Engage) && event.attacker != attacker && first_swing >= 0 && session.settlers[event.attacker].player != LOCAL_PLAYER {
				fmt.printfln("SMOKE GAME combat %v by settler %d at %.3f s", event.kind, event.attacker, event.seconds - first_swing)
			}
			if event.kind == .Miss && event.attacker == attacker { fmt.printfln("SMOKE GAME combat miss at %.3f s", event.seconds - first_swing) }
			if event.kind == .Death { died = event.victim }
		}
		// Mid-swing of the second blow: the sword raised, frame 5 of 11.
		fighter := &combat.state.fighters[attacker]
		if !captured && blows == 1 && fighter.phase == .Swing && combat_attack_frame(attack, fighter.elapsed) == 5 {
			captured = true
			if draw := viewer_combat_draw(viewer, attacker); draw >= 0 {
				d := &viewer.map_view.mission_creature_draws[draw]
				width, height := game_view_size(viewer)
				viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, d.x, d.y), 2.0, width, height)
				capture_mission_layer(viewer, capture)
				fmt.printfln("SMOKE GAME combat capture %s frame=%d bob=%d facing=%d", capture, combat_attack_frame(attack, fighter.elapsed), d.frame, fighter.facing)
			}
		}
	}
	heart_after := selection_heart_sprite(viewer_settler_heart_life(viewer, attacker))
	target_heart_after := selection_heart_sprite(viewer_settler_heart_life(viewer, target))
	winner := died == target ? attacker : target
	dead_walker := died >= 0 ? economy.pool.walkers[economy.walker_of_settler[died]] : Walker{}
	released := died >= 0 && session.settlers[died].dead && session.settlers[died].workplace < 0 && dead_walker.dead
	fmt.printfln("SMOKE GAME combat attacker lives=%v answer lives=%v died=%d winner=%d life=%d released=%v",
		lives[:], answer_lives[:], died, winner, session.settlers[winner].life, released)
	fmt.printfln("SMOKE GAME combat hearts attacker %d -> %d target %d -> %d timing_ok=%v captured=%v",
		heart_before, heart_after, target_heart_before, target_heart_after, timing_ok, captured)
	falls := len(lives) >= 2 && lives[0] == 175 && lives[1] == 150
	hearts := heart_after != heart_before || target_heart_after != target_heart_before
	return timing_ok && falls && died >= 0 && released && hearts && captured && len(answer_lives) > 0
}
