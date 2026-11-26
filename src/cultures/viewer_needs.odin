package cultures

import "core:fmt"

// The needs in the game window: the step's notices (hungry, starved, grown
// up) and the needs smoke case.

// announce_needs_events turns the step's needs events of player 0's settlers
// into notices: hungry (message 0), starved (0x19) and grown up (7).
announce_needs_events :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	if !ve.active { return }
	jobs := &viewer.jobs
	local_player := viewer_local_player(viewer)
	for event in ve.economy.needs.events {
		if event.kind == .Fire_Out || event.kind == .Ate { continue }
		if event.kind == .Eliminated {
			// Message 0x1b; the engine has no loss screen for the local player.
			if event.index == local_player { job_notice(jobs, "You have lost: none of your people are left") } else { job_notice(jobs, "Player %d has been eliminated", event.index + 1) }
			continue
		}
		if event.index < 0 || event.index >= len(jobs.session.settlers) || jobs.session.settlers[event.index].player != local_player { continue }
		entry := &jobs.session.settlers[event.index]
		who, named := job_settler_name(jobs, event.index)
		if !named { who = "A settler" }
		#partial switch event.kind {
		case .Hungry: job_notice(jobs, "%s is hungry", who)
		case .Starved: job_notice(jobs, "%s has starved to death", who)
		case .Grew: job_notice(jobs, "%s has grown up", who)
		case .Wants_Marry:
			// Message 5 repeats at each of his decisions; the notice shows once [A].
			if !entry.needs.marry_noted {
				entry.needs.marry_noted = true
				job_notice(jobs, "%s wants to marry", who)
			}
		}
	}
}

// smoke_needs shows hunger rising over one needs tick, then makes player 0's
// settlers hungry (food 2400, below the 2500 line) and runs the game until one
// of them eats. It prints one SMOKE GAME needs line.
smoke_needs :: proc(viewer: ^Viewer) -> bool {
	ve := &viewer.jobs.economy
	if !ve.active { fmt.eprintln("SMOKE GAME needs: no economy for the session"); return false }
	economy := &ve.economy
	session := &viewer.jobs.session
	world := &economy.needs
	watched := -1
	for settler, i in session.settlers {
		if settler.player != LOCAL_PLAYER || settler.dead || !settler.needs.tracked { continue }
		if i < len(economy.walker_of_settler) && economy.walker_of_settler[i] >= 0 { watched = i; break }
	}
	if watched < 0 { fmt.eprintln("SMOKE GAME needs: player 0 has no settler with needs"); return false }
	roles: [Walker_Role]int
	for walker in economy.pool.walkers { roles[walker.task.role] += 1 }
	// One needs tick: food falls by the drain plus whatever he walked.
	food_before := session.settlers[watched].needs.food
	ticks_before := world.needs_ticks
	steps := 0
	for world.needs_ticks == ticks_before && steps < 60 * 60 {
		viewer_jobs_sim_step(viewer)
		steps += 1
	}
	food_after := session.settlers[watched].needs.food
	// Everyone of player 0 hungry; the first meal ends the case.
	for &settler in session.settlers {
		if settler.player == LOCAL_PLAYER && !settler.dead && settler.needs.tracked { settler.needs.food = min(settler.needs.food, 2400) }
	}
	meals_before := world.meals
	eater, eater_food := -1, 0
	eat_steps := 0
	for eater < 0 && eat_steps < 60 * 60 * 5 {
		viewer_jobs_sim_step(viewer)
		eat_steps += 1
		for event in world.events {
			if event.kind == .Ate && event.index >= 0 && session.settlers[event.index].player == LOCAL_PLAYER { eater, eater_food = event.index, event.value; break }
		}
	}
	fmt.printfln("SMOKE GAME needs map=%s settler=%d food=%d->%d over one needs tick (%.2f s) hungry_forced=2400 ate settler=%d food=%d after_s=%.1f meals=%d housekeepers=%d workers=%d idle=%d",
		viewer.game_map, watched, food_before, food_after, f64(steps) * SIM_STEP, eater, eater_food, f64(eat_steps) * SIM_STEP, world.meals - meals_before,
		roles[.Housekeeper], roles[.Gatherer] + roles[.Producer] + roles[.Workshop_Carrier] + roles[.Storage_Carrier], roles[.None])
	return food_after < food_before && eater >= 0 && eater_food > 2400
}
