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
	// Per workplace (combat.state.houses): its mission house draw, -1 for none.
	house_draws:    [dynamic]int,
	// The latest step's ejections: how many came out of a house closed by the
	// forced exit or by its fall, and of which houses (for the smoke).
	ejected:        int,
	ejected_houses: [dynamic]int,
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
		type_index, found := mission_creature_type_index(&view.creature_set, settler.jobs.job)
		combat.creature_types[i] = found ? type_index : -1
		// His idle waits are his job type's walk style's WaitAnimation sets. Not
		// his draw's: viewer_sync_settler_looks gives the draw the new walk
		// style later in the step (or once a walk order ends), and waits read
		// from it then were the old job's: a recruit kept juggling as the
		// civilian he had been.
		walk_type := ""
		if found && view.creature_set.types[type_index].has_walk_type {
			walk_type = view.creature_set.types[type_index].walk_type
		} else if draw := settler_draw_index(viewer, i); draw >= 0 {
			walk_type = view.mission_creature_draws[draw].walk_type
		}
		if walk, walk_found := find_walk_type(&view.walks, walk_type); walk_found {
			combat.waits[i] = combat_resolve_waits(walk, &view.animations)
		}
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

// viewer_combat_truce_override puts --truce-soldiers over the file's
// peace_soldiers, so the option holds for every game and survives a reload.
@(private = "file")
viewer_combat_truce_override :: proc(viewer: ^Viewer) {
	if viewer.truce_soldiers <= 0 { return }
	viewer.jobs.combat.config.rules.peace_soldiers = viewer.truce_soldiers
	fmt.printfln("COMBAT truce: until a player has %d soldiers (--truce-soldiers)", viewer.truce_soldiers)
}

// begin_viewer_combat starts combat for the session that just began, with the
// mission's SetDiplomacy lines over the starting attitudes.
begin_viewer_combat :: proc(viewer: ^Viewer) {
	end_viewer_combat(viewer)
	combat := &viewer.jobs.combat
	if !viewer.jobs.economy.active { return }
	viewer_combat_load_config(combat, "loaded")
	viewer_combat_truce_override(viewer)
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
	begin_combat_state(&combat.state, &combat.config, combat.bodies[:], viewer_local_player(viewer))
	// Every placed house, finished and at full condition, with its door.
	combat.house_draws = make([dynamic]int)
	combat.ejected_houses = make([dynamic]int)
	economy := &viewer.jobs.economy.economy
	for &place, w in viewer.jobs.session.workplaces {
		door := [2]int{place.x, place.y}
		if w < len(economy.doors) { door = economy.doors[w] }
		set := 0
		if viewer.map_view.has_house_set && place.house >= 0 && place.house < len(viewer.map_view.house_set.houses) { set = viewer.map_view.house_set.houses[place.house].construction_set }
		base := house_base_cells(&viewer.map_view.landscape, &viewer.map_view.house_set, place.house, place.x, place.y)
		combat_add_house(&combat.state, &combat.config.rules, place.player, place.x, place.y, door[0], door[1], set, base)
		append(&combat.house_draws, mission_house_at(&viewer.map_view, place.x, place.y))
	}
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

// viewer_combat_add_settlers gives settlers who joined the session (newborns)
// a combat body and fighter; their unit and stats are read at the next
// refresh. The bodies' wait pointers are set again, since the array may have
// moved.
viewer_combat_add_settlers :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	count := len(viewer.jobs.session.settlers)
	if len(combat.bodies) >= count { return }
	for len(combat.bodies) < count {
		append(&combat.bodies, Combat_Body{unit = -1, heading = -1})
		append(&combat.posed, false)
		append(&combat.creature_types, -1)
		append(&combat.shown_jobs, -1)
		append(&combat.waits, Combat_Waits{})
		append(&combat.hungry_at, -1)
	}
	for len(combat.state.fighters) < count {
		append(&combat.state.fighters, Combat_Fighter{target = -1, house = -1, facing = -1, wait_set = -1, wait_entered = -1})
	}
	for &body, i in combat.bodies { body.waits = &combat.waits[i] }
	viewer_combat_refresh_settlers(viewer)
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
	delete(combat.house_draws)
	delete(combat.ejected_houses)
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
	viewer_combat_truce_override(viewer)
	combat.reloads += 1
	viewer_combat_resolve(viewer)
	combat_rebind_houses(&combat.state, &combat.config.rules)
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
	ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Attack{settler = attacker, target = target})
	if reason == .Peace_Treaty { viewer_peace_notice(viewer) }
	return ok
}

// viewer_peace_notice tells the human why his attack did nothing: the peace
// treaty's minutes left (the user's rule; the original has none).
viewer_peace_notice :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	viewer_notice(viewer, string(viewer_peace_text(combat, "Peace treaty: no attacks ")))
}

// viewer_peace_text says how long the treaty still holds: the minutes left, or
// with a soldier-count treaty the most soldiers any player has of the count.
viewer_peace_text :: proc(combat: ^Viewer_Combat, prefix: string) -> cstring {
	rules := &combat.config.rules
	if rules.peace_soldiers > 0 {
		return fmt.ctprintf("%suntil a player has %d soldiers (most: %d)", prefix, rules.peace_soldiers, combat.state.peace_most)
	}
	left := max(f64(rules.peace_minutes) * 60 - combat.state.seconds, 0)
	return fmt.ctprintf("%sfor %d:%02d", prefix, int(left) / 60, int(left) % 60)
}

// viewer_combat_prepare_orders brings every settler's combat body up to date
// before a player's order reads them; false without combat.
viewer_combat_prepare_orders :: proc(viewer: ^Viewer) -> bool {
	combat := &viewer.jobs.combat
	if !combat.active { return false }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	return true
}

// viewer_combat_ordered: an attack order ends a running walk order on him
// where he is.
viewer_combat_ordered :: proc(viewer: ^Viewer, attacker: int) {
	if draw := viewer_combat_draw(viewer, attacker); draw >= 0 { viewer_halt_move(viewer, draw) }
}

// viewer_right_click_settler is what a right-click on one of the session's
// settlers does with the current selection (combat_right_click): Select for
// the local player's own, Attack when the selected soldier took the order,
// Nothing otherwise. Without combat, only his own are selected.
viewer_right_click_settler :: proc(viewer: ^Viewer, target: int) -> Combat_Click {
	jobs := &viewer.jobs
	combat := &jobs.combat
	if target < 0 || target >= len(jobs.session.settlers) { return .Nothing }
	if !combat.active { return jobs.session.settlers[target].player == viewer_local_player(viewer) ? .Select : .Nothing }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	click := combat_right_click(&combat.state, &combat.config, combat.bodies[:], viewer_local_player(viewer), viewer_selected_settler(viewer), target)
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
		body.ordered = viewer_walking(viewer, draw_index)
		body.hidden = walker.hidden || draw.hidden || walker.dead || entry.dead
		body.workplace = entry.workplace >= 0
		body.errand = walker.task.need != .None
		body.asleep = walker.task.need == .Sleep
		body.walk_failed = walker.path_failed
		// A soldier in the idle cycle takes his decisions from combat's selector.
		walker.combat_idle = combat.config.rules.idle_engage && body.unit >= 0 && body.flags & MASTER_TYPE_SOLDIER != 0 && !body.workplace
		// An archer inside the defended house he is stationed in (the
		// economy's Guard role), or inside any store, tower or headquarters
		// for whatever errand (house_shelters_archers, the user's rule):
		// Guard_House shoots from its entry cell.
		body.garrison = false
		economy := &viewer.jobs.economy.economy
		inside := walker.inside
		stationed := walker.task.role == .Guard && inside == entry.workplace
		if walker.hidden && !walker.dead && inside >= 0 && inside < len(economy.doors) && (stationed || job_is_archer(entry.jobs.job) && house_shelters_archers(&viewer.jobs.session, inside)) {
			place := &viewer.jobs.session.workplaces[inside]
			body.garrison = true
			body.garrison_house = inside
			body.garrison_radius = 0
			if viewer.map_view.has_house_set && place.house >= 0 && place.house < len(viewer.map_view.house_set.houses) {
				body.garrison_radius = viewer.map_view.house_set.houses[place.house].exploration_radius
			}
			door := economy.doors[inside]
			body.x, body.y = door[0], door[1]
			body.moving = false
			body.heading = -1
			continue
		}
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
	if entry.player == viewer_local_player(viewer) { job_notice(&viewer.jobs, "%s is hungry", job_name(&viewer.jobs, entry.jobs.job)) }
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
			if order.stop_near {
				// Toward x, y, stopping at the first cell within reach of stop_x, stop_y.
				walker_send(pool, index, Path_Goal{x = order.x, y = order.y})
				walker.stop_within, walker.stop_x, walker.stop_y = order.within, order.stop_x, order.stop_y
			} else if order.within > 0 {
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
	viewer_combat_houses(viewer)
	economy_note_enemies(&viewer.jobs.economy.economy, &viewer.jobs.session, &combat.state, &combat.config.rules)
}

// economy_note_enemies writes, for each player, the hostile soldiers on the
// map and the hostile standing houses (what his view shows him) into
// economy.enemy_spots, once a game second; his workers keep clear of them.
economy_note_enemies :: proc(economy: ^Economy, session: ^Job_Session, state: ^Combat_State, rules: ^Combat_Rules) {
	if !economy.has_world || economy.seconds < economy.enemies_at { return }
	economy.enemies_at = economy.seconds + 1
	for &spots in economy.enemy_spots { clear(&spots) }
	players := 0
	for &place in session.workplaces { players = max(players, place.player + 1) }
	for &entry in session.settlers { players = max(players, entry.player + 1) }
	players = min(players, MAX_JOB_PLAYERS)
	for player in 0 ..< players {
		spots := &economy.enemy_spots[player]
		for &entry, i in session.settlers {
			if entry.dead || entry.player == player || entry.player < 0 { continue }
			if settler_class(&session.book, entry.jobs.job) != .Soldier || !combat_hostile(state, rules, player, entry.player) { continue }
			x, y, inside := player_settler_cell(session, economy, i)
			if inside { continue }
			append(spots, Enemy_Spot{x = x, y = y, keep = ENEMY_KEEP_SOLDIER})
		}
		for &place in session.workplaces {
			if place.destroyed || place.player == player || place.player < 0 || !combat_hostile(state, rules, player, place.player) { continue }
			append(spots, Enemy_Spot{x = place.x, y = place.y, keep = ENEMY_KEEP_HOUSE})
		}
	}
}

// viewer_combat_houses applies the step's house changes: a fallen house leaves
// the economy and the map (viewer_destroy_house); then every house's closed
// state (combat_house_closed: fallen, or the user's forced exit below
// forced_exit_below) goes to the economy, which refuses entry while it lasts,
// and anyone found inside a closed house is put out alive. The fire stage goes
// to the house's draw.
@(private = "file")
viewer_combat_houses :: proc(viewer: ^Viewer) {
	combat := &viewer.jobs.combat
	economy := &viewer.jobs.economy.economy
	combat.ejected = 0
	clear(&combat.ejected_houses)
	rules := &combat.config.rules
	for &house, w in combat.state.houses {
		// A house fallen this step (by state, not by event, so a fall from
		// outside combat_step is taken out too).
		workplaces := viewer.jobs.session.workplaces[:]
		if house.destroyed && w < len(workplaces) && !workplaces[w].destroyed {
			if out := viewer_destroy_house(viewer, w); out > 0 {
				combat.ejected += out
				append(&combat.ejected_houses, w)
			}
		}
		// The forced exit is irrelevant to a building site: nobody goes in.
		site := w < len(workplaces) && workplaces[w].building
		closed := !site && combat_house_closed(rules, &house)
		economy_set_house_closed(economy, w, closed)
		if closed {
			if out := economy_eject_house(economy, w); out > 0 {
				combat.ejected += out
				append(&combat.ejected_houses, w)
			}
		}
		if w < len(combat.house_draws) && combat.house_draws[w] >= 0 && combat.house_draws[w] < len(viewer.map_view.mission_houses) {
			draw := &viewer.map_view.mission_houses[combat.house_draws[w]]
			// A site's low condition is not damage: no fire (0x41a5d1 tests flag 8).
			draw.fire_stage = site ? 0 : combat_house_fire_stage(rules, &house)
			draw.destroyed = house.destroyed
		}
	}
}

// viewer_destroy_house takes a fallen house out of the world (0x4184f4): the
// economy (occupants out alive, links, errands, goods, its ground), its draw,
// the selection and its window, and a message to its owner. The ruin, the dust
// and the BuildingDown sound are not built (docs/COMBAT.md). Returns how many
// came out.
viewer_destroy_house :: proc(viewer: ^Viewer, workplace: int) -> int {
	jobs := &viewer.jobs
	combat := &jobs.combat
	view := &viewer.map_view
	if workplace < 0 || workplace >= len(jobs.session.workplaces) { return 0 }
	place := &jobs.session.workplaces[workplace]
	name := job_workplace_name(jobs, workplace)
	ejected := economy_destroy_house(&jobs.economy.economy, &jobs.session, view.has_house_set ? &view.house_set : nil, &view.landscape, workplace)
	if workplace < len(combat.house_draws) {
		if draw := combat.house_draws[workplace]; draw >= 0 && draw < len(view.mission_houses) {
			view.mission_houses[draw].destroyed = true
			if viewer.selected_house == draw {
				viewer.selected_house = -1
				close_job_windows(jobs)
			}
		}
	}
	// The owner's message (0x42f976); its wording is not researched.
	if place.player == viewer_local_player(viewer) { job_notice(jobs, "%s was destroyed", name) }
	return ejected
}

// viewer_order_attack_house is the right-click attack order of the selected
// soldier on a house (0x434f77, task 44).
viewer_order_attack_house :: proc(viewer: ^Viewer, attacker, house: int) -> bool {
	ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Attack_House{settler = attacker, workplace = house})
	if reason == .Peace_Treaty { viewer_peace_notice(viewer) }
	return ok
}

// viewer_right_click_house is what a right-click on a placed house does with
// the current selection (combat_right_click_house); never a walk.
viewer_right_click_house :: proc(viewer: ^Viewer, house: int) -> Combat_Click {
	combat := &viewer.jobs.combat
	if !combat.active { return .Nothing }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	selected := viewer_selected_settler(viewer)
	click := combat_right_click_house(&combat.state, &combat.config, combat.bodies[:], viewer_local_player(viewer), selected, house)
	if click == .Attack && !viewer_order_attack_house(viewer, selected, house) { return .Nothing }
	return click
}

// viewer_workplace_of_house is the workplace placed where mission house draw
// `draw` stands, -1 for none.
viewer_workplace_of_house :: proc(viewer: ^Viewer, draw: int) -> int {
	if draw < 0 || draw >= len(viewer.map_view.mission_houses) { return -1 }
	house := viewer.map_view.mission_houses[draw]
	for &place, i in viewer.jobs.session.workplaces {
		if place.x == house.x && place.y == house.y && place.destroyed == house.destroyed { return i }
	}
	return -1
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
	attacking := standing && fighter.task != .None && fighter.phase != .Approach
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
	viewer_halt_move(viewer, draw)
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
	// The peace treaty holds at the mission's start: nobody is hostile and an
	// attack order is refused. The smoke's fights then lift it.
	peace := combat.config.rules.peace_minutes
	at_peace := combat_peace(&combat.state, &combat.config.rules)
	combat.config.rules.peace_minutes = 0
	attacker, target := -1, -1
	for &settler, i in session.settlers {
		if settler.jobs.job != 82 { continue }
		if settler.player == LOCAL_PLAYER && attacker < 0 { attacker = i }
		if settler.player != LOCAL_PLAYER && target < 0 && combat_hostile(&combat.state, &combat.config.rules, LOCAL_PLAYER, settler.player) { target = i }
	}
	if attacker < 0 || target < 0 { fmt.eprintfln("SMOKE GAME combat: no hostile swordsmen I (attacker %d, target %d)", attacker, target); return false }
	combat.config.rules.peace_minutes = peace
	_, treaty := viewer_player_command(viewer, LOCAL_PLAYER, Command_Attack{settler = attacker, target = target})
	hostile_at_peace := combat_hostile(&combat.state, &combat.config.rules, LOCAL_PLAYER, session.settlers[target].player)
	combat.config.rules.peace_minutes = 0
	fmt.printfln("SMOKE GAME combat peace treaty %d min: at peace %v, hostile %v, attack %v; lifted for the smoke", peace, at_peace, hostile_at_peace, treaty)
	if peace > 0 && (!at_peace || hostile_at_peace || treaty != .Peace_Treaty) { return false }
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

// smoke_house_pointer is a window point on a visible pixel of mission house
// draw `draw` that no creature covers, after centring the camera on it.
@(private = "file")
smoke_house_pointer :: proc(viewer: ^Viewer, draw: int) -> (pointer: rl.Vector2, ok: bool) {
	view := &viewer.map_view
	house := view.mission_houses[draw]
	if house.element < 0 || house.element >= len(view.landscape.elements) { return }
	element := &view.landscape.elements[house.element]
	if !element.has_graphics { return }
	entry_index, loaded := landscape_texture(view, &viewer.assets, house.element, element.first_bob, false)
	if !loaded { return }
	world := map_cell_world(view, house.x, house.y)
	body := view.textures[entry_index]
	viewer_centre_on_world(viewer, f32(world.x) + f32(body.hotspot.x + body.width / 2), f32(world.y) + f32(body.hotspot.y + body.height / 2))
	cell := Landscape_Placement{x = u16(house.x), y = u16(house.y)}
	rect := mission_creature_rect(&view.textures[entry_index], landscape_position(view, &cell, &viewer.camera), viewer.camera.zoom)
	view_width, view_height := game_view_size(viewer)
	centre := rl.Vector2{rect.x + rect.width / 2, rect.y + rect.height / 2}
	best := max(f32)
	layer := rl.Vector2{}
	for y := rect.y + 1; y < rect.y + rect.height; y += 3 {
		for x := rect.x + 1; x < rect.x + rect.width; x += 3 {
			point := rl.Vector2{x, y}
			if x < 0 || y < 0 || x >= f32(view_width) || y >= f32(view_height) { continue }
			delta := point - centre
			distance := delta.x * delta.x + delta.y * delta.y
			if distance >= best { continue }
			if picked, on_house := mission_house_at_layer(view, &viewer.assets, point, &viewer.camera); !on_house || picked != draw { continue }
			if _, on_creature := mission_creature_at(view, point, &viewer.camera); on_creature { continue }
			layer, ok, best = point, true, distance
		}
	}
	if !ok { return }
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	fit := aspect_cover_rect(int(width), int(height), view_width, view_height)
	scale := fit.width / f32(view_width)
	return rl.Vector2{fit.x + layer.x * scale, fit.y + layer.y * scale}, true
}

// smoke_combat_house_occupied closes and then brings down one of player 0's
// houses with somebody inside, with the needs running, through the combat
// state the viewer reads each step: the forced exit must put the occupants out
// alive and keep everyone out for a minute while the house keeps its people;
// the fall must leave nothing naming it and the session running for a minute.
smoke_combat_house_occupied :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	combat := &jobs.combat
	session := &jobs.session
	economy := &jobs.economy.economy
	rules := &combat.config.rules
	inside_of :: proc(economy: ^Economy, house: int) -> int {
		n := 0
		for &walker in economy.pool.walkers { if !walker.dead && walker.hidden && walker.inside == house { n += 1 } }
		return n
	}
	chosen := -1
	waited := 0
	for step := 0; step < 60 * 120 && chosen < 0; step += 1 {
		for &house, w in combat.state.houses {
			if !house.destroyed && house.player == LOCAL_PLAYER && inside_of(economy, w) > 0 { chosen = w; break }
		}
		if chosen < 0 { viewer_jobs_sim_step(viewer); waited += 1 }
	}
	placed := false
	if chosen < 0 {
		// f_010's farmer used to be the one idling in his farm; he now sows when
		// no grain is ripe (economy_hunting.odin) and goes straight out again, and
		// player 0's other people sleep and talk outdoors. So the stage puts one
		// worker between errands into his workplace itself, as if he waited there.
		for &walker, w in economy.pool.walkers {
			if walker.dead || walker.hidden || walker.task.carry >= 0 || walker.task.role == .None { continue }
			workplace := walker.task.workplace
			if workplace < 0 || workplace >= len(combat.state.houses) || combat.state.houses[workplace].destroyed || combat.state.houses[workplace].player != LOCAL_PLAYER { continue }
			#partial switch walker.task.phase {
			case .Idle, .Inside, .Going_Home, .Sow_Walk, .Sow_Act:
			case: continue
			}
			door := economy.doors[workplace]
			walker_place(&economy.pool, w, door[0], door[1])
			task_wait_inside(&walker, 120)
			chosen, placed = workplace, true
			break
		}
	}
	if chosen < 0 { fmt.eprintln("SMOKE GAME occupied house: nobody went into any of player 0's houses in 120 s and no worker was free to put in one"); return false }
	house := &combat.state.houses[chosen]
	occupant_walkers := make([dynamic]int, context.temp_allocator)
	for &walker, w in economy.pool.walkers { if !walker.dead && walker.hidden && walker.inside == chosen { append(&occupant_walkers, w) } }
	links_before := 0
	for &entry in session.settlers {
		if entry.workplace == chosen { links_before += 1 }
		if entry.has_home && entry.home == chosen { links_before += 1 }
	}
	fmt.printfln("SMOKE GAME occupied house %d (%s) at %d,%d after %.1f s: inside %d, links %d, needs %v, put in by the stage %v",
		chosen, job_workplace_name(jobs, chosen), house.x, house.y, f64(waited) * SIM_STEP, len(occupant_walkers), links_before, economy.needs.active, placed)
	// Below the threshold: the next step closes it and puts everyone out.
	house.condition = int(math.ceil(rules.forced_exit_below * f64(house.max_condition))) - 1
	ejected, entered := 0, 0
	for step := 0; step < 60 * 60; step += 1 {
		viewer_jobs_sim_step(viewer)
		for h in combat.ejected_houses { if h == chosen { ejected += combat.ejected } }
		if inside_of(economy, chosen) > 0 { entered += 1 }
	}
	alive := true
	for w in occupant_walkers { if economy.pool.walkers[w].dead { alive = false } }
	links_kept := 0
	for &entry in session.settlers {
		if entry.workplace == chosen { links_kept += 1 }
		if entry.has_home && entry.home == chosen { links_kept += 1 }
	}
	closed := economy_house_closed(economy, chosen)
	fmt.printfln("SMOKE GAME occupied house forced exit: ejected %d, entered_while_closed %d steps, alive %v, links %d -> %d, closed %v",
		ejected, entered, alive, links_before, links_kept, closed)
	// The fall, through the same path a blow takes.
	for !house.destroyed { combat_hit_house(&combat.state, &combat.config, 1, -1, chosen, 1000) }
	for step := 0; step < 60 * 60; step += 1 { viewer_jobs_sim_step(viewer) }
	references := economy_house_references(economy, session, chosen)
	for w in occupant_walkers { if economy.pool.walkers[w].dead { alive = false } }
	draw := chosen < len(combat.house_draws) ? combat.house_draws[chosen] : -1
	drawn_destroyed := draw >= 0 && viewer.map_view.mission_houses[draw].destroyed
	fmt.printfln("SMOKE GAME occupied house fallen: references %d, alive %v, drawn_destroyed %v, inside %d", references, alive, drawn_destroyed, inside_of(economy, chosen))
	return ejected >= len(occupant_walkers) && entered == 0 && alive && closed && links_kept == links_before &&
		references == 0 && drawn_destroyed && inside_of(economy, chosen) == 0
}

// smoke_combat_house has one of player 0's soldiers attack a hostile house of
// c1_10, ordered by a right-click on its sprite, until the user's forced exit
// (buildings.forced_exit_below) puts its occupants out and bars the door, then
// until it falls: the hits land for attack / 10, the occupants come out alive,
// nobody enters while it is closed, and once fallen nothing names it and it is
// no longer drawn. The house's condition starts a few hits above the threshold
// so the run stays short.
smoke_combat_house :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	combat := &jobs.combat
	session := &jobs.session
	economy := &jobs.economy.economy
	if !combat.active { fmt.eprintln("SMOKE GAME house attack: no combat for the session"); return false }
	rules := &combat.config.rules
	if rules.forced_exit_below <= 0 { fmt.eprintln("SMOKE GAME house attack: buildings.forced_exit_below is 0 in config/combat.yaml"); return false }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	inside_of :: proc(economy: ^Economy, house: int) -> int {
		n := 0
		for &walker in economy.pool.walkers { if !walker.dead && walker.hidden && walker.inside == house { n += 1 } }
		return n
	}
	// The hostile house farthest from any of its side's soldiers, preferring one
	// with somebody inside.
	chosen, chosen_score := -1, min(int)
	for &house, w in combat.state.houses {
		if house.destroyed || house.player == LOCAL_PLAYER || !combat_hostile(&combat.state, rules, LOCAL_PLAYER, house.player) { continue }
		if w >= len(combat.house_draws) || combat.house_draws[w] < 0 { continue }
		nearest := 1 << 20
		for &body, i in combat.bodies {
			if combat.state.fighters[i].dead || body.unit < 0 || body.player == LOCAL_PLAYER || body.flags & MASTER_TYPE_SOLDIER == 0 { continue }
			nearest = min(nearest, max(abs(body.x - house.x), abs(body.y - house.y)))
		}
		score := min(nearest, 1000) + (inside_of(economy, w) > 0 ? 10000 : 0)
		if score > chosen_score { chosen, chosen_score = w, score }
	}
	if chosen < 0 { fmt.eprintln("SMOKE GAME house attack: no hostile house on the map"); return false }
	house := &combat.state.houses[chosen]
	// A melee soldier of player 0, alive and idle.
	attacker := -1
	for &body, i in combat.bodies {
		fighter := &combat.state.fighters[i]
		if fighter.dead || fighter.task != .None || body.player != LOCAL_PLAYER || body.unit < 0 || body.flags & MASTER_TYPE_SOLDIER == 0 || body.hidden { continue }
		if body.reach > 1 || combat.config.units[body.unit].ranged { continue }
		attacker = i
		break
	}
	if attacker < 0 { fmt.eprintln("SMOKE GAME house attack: player 0 has no idle melee soldier"); return false }
	attacker_walker := economy.walker_of_settler[attacker]
	// A few cells from the door with a path to it, so he walks there himself.
	place_x, place_y := house.door_x, house.door_y
	found_cell := false
	path_search := make_path_search(economy.grid.width, economy.grid.height, context.temp_allocator)
	path := make([dynamic]Path_Cell, context.temp_allocator)
	search: for radius in 3 ..< 8 {
		for dy in -radius ..= radius {
			for dx in -radius ..= radius {
				if max(abs(dx), abs(dy)) != radius { continue }
				x, y := house.door_x + dx, house.door_y + dy
				if x < 0 || y < 0 || x >= economy.grid.width || y >= economy.grid.height || walk_grid_blocked(&economy.grid, x, y) { continue }
				if !find_path(&path_search, &economy.grid, x, y, Path_Goal{x = house.door_x, y = house.door_y}, &path) { continue }
				place_x, place_y, found_cell = x, y, true
				break search
			}
		}
	}
	if !found_cell { fmt.eprintfln("SMOKE GAME house attack: no free cell near the door %d,%d with a path to it", house.door_x, house.door_y); return false }
	walker_place(&economy.pool, attacker_walker, place_x, place_y)
	attacker_draw := viewer_combat_draw(viewer, attacker)
	if attacker_draw >= 0 {
		d := &viewer.map_view.mission_creature_draws[attacker_draw]
		d.x, d.y = place_x, place_y
		d.interpolate = true
	}
	unit := combat.bodies[attacker].unit
	damage := combat_house_damage(rules, combat.bodies[attacker].attack)
	threshold := int(math.ceil(rules.forced_exit_below * f64(house.max_condition)))
	house.condition = threshold + 3 * damage - 1
	start_condition := house.condition
	occupants := inside_of(economy, chosen)
	occupant_walkers := make([dynamic]int, context.temp_allocator)
	for &walker, w in economy.pool.walkers { if !walker.dead && walker.hidden && walker.inside == chosen { append(&occupant_walkers, w) } }
	// The order goes through the player's right-click on the house's sprite.
	draw := combat.house_draws[chosen]
	pointer, pointed := smoke_house_pointer(viewer, draw)
	if !pointed { fmt.eprintfln("SMOKE GAME house attack: no clickable pixel on house %d", chosen); return false }
	viewer_select_creature(viewer, attacker_draw)
	viewer_right_click(viewer, pointer, rl.GetScreenWidth(), rl.GetScreenHeight())
	fighter := &combat.state.fighters[attacker]
	if fighter.task != .Attack_House || fighter.house != chosen {
		fmt.eprintfln("SMOKE GAME house attack: the right-click gave no house order (task %v house %d)", fighter.task, fighter.house)
		return false
	}
	fmt.printfln("SMOKE GAME house attack attacker=%d (%s, attack %d, damage %d) at %d,%d house=%d (player %d) at %d,%d door %d,%d condition %d/%d threshold %d occupants=%d",
		attacker, combat.config.units[unit].name, combat.bodies[attacker].attack, damage, place_x, place_y, chosen, house.player, house.x, house.y, house.door_x, house.door_y,
		house.condition, house.max_condition, threshold, occupants)
	hits, wrong_damage := 0, 0
	closed_at, destroyed_at := -1.0, -1.0
	ejected := 0
	entered := 0
	refused_ok := true
	fire_rows := 0
	start := combat.state.seconds
	for step := 0; step < 60 * 180 && destroyed_at < 0; step += 1 {
		viewer_jobs_sim_step(viewer)
		for event in combat.state.events {
			if event.kind == .House_Hit && event.house == chosen {
				hits += 1
				if event.damage != damage { wrong_damage += 1 }
			}
			if event.kind == .House_Destroyed && event.house == chosen { destroyed_at = event.seconds - start }
		}
		for h in combat.ejected_houses { if h == chosen { ejected += combat.ejected } }
		if closed_at < 0 && combat_house_closed(rules, house) {
			closed_at = combat.state.seconds - start
			fmt.printfln("SMOKE GAME house attack forced exit at %.3f s after %d hits: condition %d < %d, ejected %d, inside now %d, economy closed %v",
				closed_at, hits, house.condition, threshold, ejected, inside_of(economy, chosen), economy_house_closed(economy, chosen))
			refused_ok = refused_ok && economy_house_closed(economy, chosen)
			// The fire at its last stage, drawn from the house type's Overlay rows.
			house_draw := viewer.map_view.mission_houses[draw]
			width, height := game_view_size(viewer)
			viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, house_draw.x, house_draw.y), 2.0, width, height)
			capture_mission_layer(viewer, "test-tmp/game-house-fire.png")
			drawn := 0
			if viewer.map_view.has_house_set && house_draw.house >= 0 && house_draw.house < len(viewer.map_view.house_set.houses) {
				definition := &viewer.map_view.house_set.houses[house_draw.house]
				bits := combat_house_fire_bits(house_draw.fire_stage)
				for row in definition.overlays[:definition.overlay_count] { if row.mode == 1 && row.flags & bits != 0 && row.landscape >= 0 { drawn += 1 } }
			}
			fire_rows = drawn
			fmt.printfln("SMOKE GAME house attack fire stage %d, %d overlay rows drawn, capture test-tmp/game-house-fire.png", house_draw.fire_stage, drawn)
		}
		if closed_at >= 0 && inside_of(economy, chosen) > 0 { entered += 1 }
	}
	// The fall is noticed when his swing and pause end (state 2 again): a
	// failure pop, and he waits.
	for step := 0; step < 60 * 3 && fighter.task != .None; step += 1 { viewer_jobs_sim_step(viewer) }
	references := economy_house_references(economy, session, chosen)
	drawn_destroyed := draw >= 0 && viewer.map_view.mission_houses[draw].destroyed
	survivors_ok := true
	for &walker in economy.pool.walkers { if walker.inside == chosen { survivors_ok = false } }
	for w in occupant_walkers { if economy.pool.walkers[w].dead { survivors_ok = false } }
	fmt.printfln("SMOKE GAME house attack destroyed at %.3f s after %d hits (from %d) wrong_damage=%d ejected=%d entered_while_closed=%d references=%d drawn_destroyed=%v counter=%d task=%v",
		destroyed_at, hits, start_condition, wrong_damage, ejected, entered, references, drawn_destroyed, combat.state.houses_destroyed[house.player][LOCAL_PLAYER], fighter.task)
	expected_hits := (start_condition + damage - 1) / damage
	return closed_at >= 0 && destroyed_at > closed_at && refused_ok && fire_rows > 0 && entered == 0 && wrong_damage == 0 && hits == expected_hits &&
		ejected >= occupants && references == 0 && drawn_destroyed && survivors_ok && house.destroyed &&
		combat.state.houses_destroyed[house.player][LOCAL_PLAYER] >= 1 && fighter.task == .None
}

// smoke_barracks recruits and promotes through player 0's barracks as the
// player does: a rank-I swordsman's kit and 2 gold put in its stock, a man sent
// in with Assign workplace (Stay_in_barracks), then the window's rows Swordsman
// I and Swordsman II and Leave barracks; the new soldier must then stand
// outside with his rank's unit bound for combat. A second man is made a
// Spearman I the same way. Both must be drawn as their new type, with its walk
// style and its idle waits (smoke_settler_look).
smoke_barracks :: proc(viewer: ^Viewer) -> bool {
	jobs := &viewer.jobs
	combat := &jobs.combat
	session := &jobs.session
	economy := &jobs.economy.economy
	barracks := -1
	for &place, w in session.workplaces {
		if place.player != LOCAL_PLAYER || place.destroyed || place.building || !house_is_barracks(session, w) { continue }
		barracks = w
		break
	}
	if barracks < 0 {
		// None on the map (c1_10): a finished barracks_house beside the first
		// house of player 0, where its ground is free.
		houses := &viewer.map_view.house_set
		kind := -1
		for &definition, h in houses.houses { if definition.name == "barracks_house" { kind = h; break } }
		element, found := construction_footprint(economy, houses, kind)
		if kind < 0 || !found { fmt.eprintln("SMOKE GAME barracks: no barracks_house type"); return false }
		near := -1
		for &place, w in session.workplaces { if place.player == LOCAL_PLAYER && !place.destroyed { near = w; break } }
		if near < 0 { fmt.eprintln("SMOKE GAME barracks: player 0 has no house"); return false }
		cx, cy := economy.doors[near][0], economy.doors[near][1]
		search: for r in 6 ..< 40 {
			for y in cy - r ..= cy + r {
				for x in cx - r ..= cx + r {
					if cell_steps(cx, cy, x, y) != r || !walk_grid_inside(&economy.grid, x, y) { continue }
					if !construction_extended_free(economy, element, x, y) || construction_base_free(economy, houses, kind, element, x, y) != .None { continue }
					barracks = economy_add_house(economy, session, houses, LOCAL_PLAYER, kind, x, y, false)
					break search
				}
			}
		}
		if barracks < 0 { fmt.eprintln("SMOKE GAME barracks: no free ground for a barracks"); return false }
		viewer_sync_houses(viewer)
		fmt.printfln("SMOKE GAME barracks placed barracks_house as workplace %d at %d,%d", barracks, session.workplaces[barracks].x, session.workplaces[barracks].y)
	}
	stock := &economy.stocks[barracks]
	stock_add(stock, GOOD_SWORD, 1)
	stock_add(stock, GOOD_IRON_ARMOUR, 1)
	stock_add(stock, GOOD_GOLD, 2)
	if stock_units(stock, GOOD_SWORD) < 1 || stock_units(stock, GOOD_IRON_ARMOUR) < 1 || stock_units(stock, GOOD_GOLD) < 2 {
		fmt.eprintln("SMOKE GAME barracks: its stock takes no sword, iron armour or gold"); return false
	}
	recruit := -1
	for &entry, i in session.settlers {
		if entry.dead || entry.player != LOCAL_PLAYER || settler_is_soldier(session, i) { continue }
		if !command_recruits(session, i, barracks) { continue }
		if economy.walker_of_settler[i] < 0 || economy.pool.walkers[economy.walker_of_settler[i]].hidden { continue }
		recruit = i
		break
	}
	if recruit < 0 { fmt.eprintln("SMOKE GAME barracks: player 0 has no man to recruit"); return false }
	session.settlers[recruit].needs.food = 10000
	session.settlers[recruit].needs.sleep = 10000
	done, reason := viewer_player_command(viewer, LOCAL_PLAYER, Command_Assign_Workplace{settler = recruit, workplace = barracks})
	if !done { fmt.eprintfln("SMOKE GAME barracks: recruiting refused: %v", reason); return false }
	inside_at := -1.0
	start := combat.state.seconds
	for step := 0; step < 60 * 180 && inside_at < 0; step += 1 {
		viewer_jobs_sim_step(viewer)
		if settler_in_barracks(economy, recruit, barracks) { inside_at = combat.state.seconds - start }
	}
	if inside_at < 0 { fmt.eprintfln("SMOKE GAME barracks: man %d did not get into barracks %d", recruit, barracks); return false }
	row :: proc(viewer: ^Viewer, settler, barracks: int, option: Barracks_Option) -> (bool, Command_Refusal) {
		return viewer_player_command(viewer, LOCAL_PLAYER, Command_Barracks{settler = settler, workplace = barracks, option = int(option)})
	}
	armed, armed_reason := row(viewer, recruit, barracks, .Swordsman_1)
	rank1 := session.settlers[recruit].jobs.job
	promoted, promoted_reason := row(viewer, recruit, barracks, .Swordsman_2)
	rank2 := session.settlers[recruit].jobs.job
	left, left_reason := row(viewer, recruit, barracks, .Leave)
	for _ in 0 ..< 60 { viewer_jobs_sim_step(viewer) }
	viewer_combat_refresh_settlers(viewer)
	unit := combat.bodies[recruit].unit
	unit_name := unit >= 0 ? combat.config.units[unit].name : "none"
	outside := !economy.pool.walkers[economy.walker_of_settler[recruit]].hidden
	fmt.printfln("SMOKE GAME barracks man=%d barracks=%d inside at %.2f s; Swordsman I %v (%v) job %d; Swordsman II %v (%v) job %d; Leave %v (%v) outside %v; unit %s; stock sword %d armour %d gold %d",
		recruit, barracks, inside_at, armed, armed_reason, rank1, promoted, promoted_reason, rank2, left, left_reason, outside, unit_name,
		stock_units(stock, GOOD_SWORD), stock_units(stock, GOOD_IRON_ARMOUR), stock_units(stock, GOOD_GOLD))
	looks_ok := smoke_settler_look(viewer, recruit)
	// Every soldier rank the barracks gives has a type the look change can draw.
	for job in 79 ..= 87 { looks_ok = smoke_job_drawable(viewer, job) && looks_ok }
	// A second man made a Spearman I, left standing outside long enough for the
	// idle cycle to pose him; test-tmp/game-spearman.png shows him.
	stock_add(stock, GOOD_SPEAR, 1)
	stock_add(stock, GOOD_LEATHER_ARMOUR, 1)
	spearman := -1
	for &entry, i in session.settlers {
		if i == recruit || entry.dead || entry.player != LOCAL_PLAYER || settler_is_soldier(session, i) { continue }
		if !command_recruits(session, i, barracks) { continue }
		if economy.walker_of_settler[i] < 0 || economy.pool.walkers[economy.walker_of_settler[i]].hidden { continue }
		spearman = i
		break
	}
	if spearman < 0 { fmt.eprintln("SMOKE GAME barracks: player 0 has no second man to recruit"); return false }
	session.settlers[spearman].needs.food = 10000
	session.settlers[spearman].needs.sleep = 10000
	if ok, why := viewer_player_command(viewer, LOCAL_PLAYER, Command_Assign_Workplace{settler = spearman, workplace = barracks}); !ok {
		fmt.eprintfln("SMOKE GAME barracks: recruiting the spearman refused: %v", why); return false
	}
	spear_inside := false
	for step := 0; step < 60 * 180 && !spear_inside; step += 1 {
		viewer_jobs_sim_step(viewer)
		spear_inside = settler_in_barracks(economy, spearman, barracks)
	}
	spear_armed, spear_reason := row(viewer, spearman, barracks, .Spearman_1)
	spear_left, _ := row(viewer, spearman, barracks, .Leave)
	for _ in 0 ..< 60 * 20 { viewer_jobs_sim_step(viewer) }
	spear_job := session.settlers[spearman].jobs.job
	fmt.printfln("SMOKE GAME barracks spearman=%d inside %v; Spearman I %v (%v) job %d; Leave %v", spearman, spear_inside, spear_armed, spear_reason, spear_job, spear_left)
	looks_ok = smoke_settler_look(viewer, spearman) && looks_ok
	if draw := settler_draw_index(viewer, spearman); draw >= 0 {
		d := &viewer.map_view.mission_creature_draws[draw]
		width, height := game_view_size(viewer)
		viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, d.x, d.y), 3.0, width, height)
		capture_mission_layer(viewer, "test-tmp/game-spearman.png")
		fmt.printfln("SMOKE GAME barracks spearman capture test-tmp/game-spearman.png animation=%s head=%d cap=%d job_hat=%d",
			viewer.map_view.animations.animations[d.animation].name, d.head, d.cap, d.job_hat)
	}
	return armed && promoted && left && rank1 == 82 && rank2 == 83 && outside && unit >= 0 && unit_name == "soldier_b" && spear_armed && spear_job == 85 && looks_ok
}

// smoke_settler_look checks that a settler is drawn as his job's creature
// type: the draw walks his type's walk style, and combat's idle waits are that
// walk style's WaitAnimation sets.
smoke_settler_look :: proc(viewer: ^Viewer, settler: int) -> bool {
	view := &viewer.map_view
	combat := &viewer.jobs.combat
	job := viewer.jobs.session.settlers[settler].jobs.job
	draw_index := settler_draw_index(viewer, settler)
	type_index, known := job_type_index(&viewer.jobs.session.book, job)
	if draw_index < 0 || !known || type_index >= len(view.creature_set.types) {
		fmt.eprintfln("SMOKE GAME look: settler %d (job %d) has no draw or no creature type", settler, job)
		return false
	}
	creature := &view.creature_set.types[type_index]
	draw := &view.mission_creature_draws[draw_index]
	expected: Combat_Waits
	if walk, found := find_walk_type(&view.walks, creature.walk_type); found { expected = combat_resolve_waits(walk, &view.animations) }
	waits := &combat.waits[settler]
	names :: proc(view: ^Map_View, waits: ^Combat_Waits) -> []string {
		out := make([dynamic]string, context.temp_allocator)
		for &wait in waits.sets[:waits.count] { append(&out, view.animations.animations[wait.animation].name) }
		return out[:]
	}
	same := waits.count == expected.count
	for k in 0 ..< min(waits.count, expected.count) { same = same && waits.sets[k].animation == expected.sets[k].animation }
	drawn := entry_name_equal(draw.walk_type, creature.walk_type)
	fmt.printfln("SMOKE GAME look settler=%d job=%d type=%s walk=%s drawn walk=%s (%v) waits=%v expected=%v (%v)",
		settler, job, creature.name, creature.walk_type, draw.walk_type, drawn, names(view, waits), names(view, &expected), same)
	return drawn && same
}

// smoke_job_drawable checks that a job's creature type has what
// viewer_sync_settler_looks needs to draw it: a walk style, a stand animation
// and walk frames in the installed library.
smoke_job_drawable :: proc(viewer: ^Viewer, job: int) -> bool {
	view := &viewer.map_view
	type_index, known := job_type_index(&viewer.jobs.session.book, job)
	if !known || type_index >= len(view.creature_set.types) { fmt.eprintfln("SMOKE GAME look: job %d has no creature type", job); return false }
	creature := &view.creature_set.types[type_index]
	stand, stand_ok := creature_stand_animation(&view.animations, &view.walks, creature.walk_type)
	frames_ok := stand_ok && creature_animation_frames_available(view, &viewer.assets, stand) && creature_walk_animations_available(view, &viewer.assets, creature.walk_type)
	if !creature.has_walk_type || !frames_ok {
		fmt.eprintfln("SMOKE GAME look: job %d (%s) walk=%q stand=%v frames=%v", job, creature.name, creature.walk_type, stand_ok, frames_ok)
		return false
	}
	return true
}

// smoke_tower stations an archer of player 0 in one of his defended houses
// through Assign workplace (Guard_House), waits until he is inside, puts a
// hostile adult within the house's radius and checks that he shoots and hits
// from inside; test-tmp/game-tower-arrow.png is captured with an arrow halfway.
smoke_tower :: proc(viewer: ^Viewer, capture: string) -> bool {
	jobs := &viewer.jobs
	combat := &jobs.combat
	session := &jobs.session
	economy := &jobs.economy.economy
	if !combat.active { fmt.eprintln("SMOKE GAME tower: no combat for the session"); return false }
	viewer_combat_refresh_settlers(viewer)
	viewer_combat_fill_bodies(viewer)
	// A finished defended house of player 0.
	house := -1
	for &place, w in session.workplaces {
		if place.player != LOCAL_PLAYER || place.destroyed || place.building || !house_is_defended(session, w) { continue }
		if w < len(combat.state.houses) && combat.state.houses[w].destroyed { continue }
		house = w
		break
	}
	if house < 0 { fmt.eprintln("SMOKE GAME tower: player 0 has no defended house"); return false }
	door := economy.doors[house]
	// An archer of player 0: an Archer I, or an idle man made one.
	archer := -1
	for &entry, i in session.settlers {
		if entry.dead || entry.player != LOCAL_PLAYER || !job_is_archer(entry.jobs.job) { continue }
		archer = i
		break
	}
	if archer < 0 {
		for &entry, i in session.settlers {
			if entry.dead || entry.player != LOCAL_PLAYER || !settler_is_male(session, i) || !settler_is_adult(session, i) || settler_is_soldier(session, i) { continue }
			if economy.walker_of_settler[i] < 0 || economy.pool.walkers[economy.walker_of_settler[i]].hidden { continue }
			archer = i
			break
		}
		if archer < 0 { fmt.eprintln("SMOKE GAME tower: player 0 has no archer and no man to make one"); return false }
		job_session_release(session, archer, LOCAL_PLAYER)
		job_session_grow(session, archer, 79)
		viewer_combat_refresh_settlers(viewer)
	}
	session.settlers[archer].needs.food = 10000
	session.settlers[archer].needs.sleep = 10000
	done, reason := viewer_player_command(viewer, LOCAL_PLAYER, Command_Assign_Workplace{settler = archer, workplace = house})
	if !done { fmt.eprintfln("SMOKE GAME tower: stationing refused: %v", reason); return false }
	entered_at := -1.0
	start := combat.state.seconds
	for step := 0; step < 60 * 180 && entered_at < 0; step += 1 {
		viewer_jobs_sim_step(viewer)
		if combat.bodies[archer].garrison { entered_at = combat.state.seconds - start }
	}
	if entered_at < 0 { fmt.eprintfln("SMOKE GAME tower: archer %d did not get into house %d", archer, house); return false }
	radius := combat.bodies[archer].garrison_radius
	// A hostile soldier a few cells from the door, inside the radius. With
	// spare_harmless (the user's rule) the tower's search finds soldiers only,
	// so a civilian stands there unshot; without it, a hostile adult will do.
	enemy := -1
	rules := &combat.config.rules
	for &body, i in combat.bodies {
		if combat.state.fighters[i].dead || body.hidden || i == archer { continue }
		if !combat_can_target(&combat.state, rules, &combat.bodies[archer], &body) { continue }
		soldier := body.flags & MASTER_TYPE_SOLDIER != 0
		if !soldier && (rules.spare_harmless || enemy >= 0) { continue }
		enemy = i
		if soldier { break }
	}
	if enemy < 0 { fmt.eprintfln("SMOKE GAME tower: nobody player 0's tower would shoot on the map (spare_harmless %v)", rules.spare_harmless); return false }
	fmt.printfln("SMOKE GAME tower enemy %d of player %d, job %d, soldier %v", enemy, session.settlers[enemy].player, session.settlers[enemy].jobs.job, combat.bodies[enemy].flags & MASTER_TYPE_SOLDIER != 0)
	enemy_walker := economy.walker_of_settler[enemy]
	placed := false
	path_search := make_path_search(economy.grid.width, economy.grid.height, context.temp_allocator)
	path := make([dynamic]Path_Cell, context.temp_allocator)
	search: for r in 6 ..< min(radius, 14) {
		for dy in -r ..= r {
			for dx in -r ..= r {
				x, y := door[0] + dx, door[1] + dy
				if cell_steps(door[0], door[1], x, y) != r { continue }
				if x < 0 || y < 0 || x >= economy.grid.width || y >= economy.grid.height || walk_grid_blocked(&economy.grid, x, y) { continue }
				if !find_path(&path_search, &economy.grid, x, y, Path_Goal{x = door[0], y = door[1]}, &path) { continue }
				walker_place(&economy.pool, enemy_walker, x, y)
				if d := viewer_combat_draw(viewer, enemy); d >= 0 {
					viewer.map_view.mission_creature_draws[d].x, viewer.map_view.mission_creature_draws[d].y = x, y
				}
				placed = true
				break search
			}
		}
	}
	if !placed { fmt.eprintln("SMOKE GAME tower: no free cell within the radius"); return false }
	enemy_life := session.settlers[enemy].life
	arrows, hits, captured := 0, 0, false
	for step := 0; step < 60 * 30 && hits < 2; step += 1 {
		session.settlers[archer].needs.food = 10000
		session.settlers[archer].needs.sleep = 10000
		viewer_jobs_sim_step(viewer)
		for event in combat.state.events {
			if event.attacker != archer { continue }
			if event.kind == .Arrow { arrows += 1 }
			if event.kind == .Hit { hits += 1 }
		}
		if captured { continue }
		for &arrow in combat.state.arrows {
			if arrow.attacker != archer || arrow.timer > arrow.flight / 2 { continue }
			width, height := game_view_size(viewer)
			mid := map_cell_world(&viewer.map_view, (arrow.from_x + arrow.x) / 2, (arrow.from_y + arrow.y) / 2)
			viewer.camera = map_focus_camera(mid, 2.0, width, height)
			capture_mission_layer(viewer, capture)
			captured = true
			t := f32(1 - arrow.timer / arrow.flight)
			at := arrow_point(&viewer.map_view, &viewer.camera, &arrow, t)
			fmt.printfln("SMOKE GAME tower arrow from %d,%d to %d,%d at %.2f of its flight, drawn at %.0f,%.0f, art %v", arrow.from_x, arrow.from_y, arrow.x, arrow.y, t, at.x, at.y, arrow_art_available(&viewer.map_view, &viewer.assets))
			break
		}
	}
	fmt.printfln("SMOKE GAME tower archer=%d house=%d door %d,%d radius %d entered at %.2f s enemy=%d arrows=%d hits=%d life %d -> %d capture %s",
		archer, house, door[0], door[1], radius, entered_at, enemy, arrows, hits, enemy_life, session.settlers[enemy].life, captured ? capture : "none")
	return radius > 0 && arrows >= 1 && hits >= 1 && session.settlers[enemy].life < enemy_life && captured
}
