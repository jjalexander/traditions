package cultures

// The running mission as a Player_World (player_commands.odin): the windows
// and the computer players give their orders here. The viewer adds what an
// order does to its own state: a walk order moves the creature's draw, and an
// attack order halts a running walk order on the attacker.

// No player is the local player (Viewer.no_local_player).
NO_LOCAL_PLAYER :: -1

// viewer_local_player is the player the human plays: the lobby's Human slot
// (Viewer.local_player, LOCAL_PLAYER for a start without the lobby), or
// NO_LOCAL_PLAYER in an all-computer game (the autoplay harness, a lobby with
// every slot Computer). Everything the simulation does differently for the
// local player reads it here: combat's starting attitudes
// (begin_viewer_combat) and the notices; and the windows and the mouse give
// their orders as this player, so with none every order is refused (the
// spectator sees the windows read-only).
viewer_local_player :: proc(viewer: ^Viewer) -> int {
	return viewer.no_local_player ? NO_LOCAL_PLAYER : viewer.local_player
}

// viewer_sees_all: every faction is a computer player, so the windows show
// every house's goods as if it were the human's own (still read-only: the
// orders are refused).
viewer_sees_all :: proc(viewer: ^Viewer) -> bool {
	return viewer.no_local_player
}

// viewer_player_world borrows the mission's session, economy and combat;
// combat bodies are refreshed first, so the order sees every settler where
// he is now.
viewer_player_world :: proc(viewer: ^Viewer) -> Player_World {
	jobs := &viewer.jobs
	world := Player_World{walk = viewer_walk_settler, walk_user = viewer}
	if !jobs.active { return world }
	world.session = &jobs.session
	if jobs.economy.active { world.economy = &jobs.economy.economy }
	if viewer.map_view.has_house_set { world.houses = &viewer.map_view.house_set }
	world.houses_changed, world.houses_user = viewer_houses_changed, viewer
	if viewer_combat_prepare_orders(viewer) {
		world.combat_state = &jobs.combat.state
		world.combat_config = &jobs.combat.config
		world.bodies = jobs.combat.bodies[:]
	}
	return world
}

// viewer_player_command gives one player's order to the running mission.
viewer_player_command :: proc(viewer: ^Viewer, player: int, command: Player_Command) -> (ok: bool, reason: Command_Refusal) {
	world := viewer_player_world(viewer)
	// An order that sends his walker somewhere (Eat!, Sleep!, Look for spouse,
	// the barracks) ends a running walk order first, where he stands, so the
	// economy's walker starts from there.
	if player_command_check(&world, player, command) == .None {
		settler := -1
		#partial switch c in command {
		case Command_Eat: settler = c.settler
		case Command_Sleep: settler = c.settler
		case Command_Search_Spouse: settler = c.settler
		case Command_Barracks: settler = c.settler
		case Command_Assign_Workplace:
			if world.session != nil && command_recruits(world.session, c.settler, c.workplace) { settler = c.settler }
		}
		if settler >= 0 { viewer_end_walk_order(viewer, settler) }
	}
	ok, reason = player_command_apply(&world, player, command)
	if !ok { return }
	#partial switch c in command {
	case Command_Attack: viewer_combat_ordered(viewer, c.settler)
	case Command_Attack_House: viewer_combat_ordered(viewer, c.settler)
	}
	return
}

// viewer_end_walk_order halts the settler's running walk order and puts his
// walker on the cell the draw reached, as the economy does when an order ends
// by itself (viewer_economy_sim_step).
viewer_end_walk_order :: proc(viewer: ^Viewer, settler: int) {
	draw := settler_draw_index(viewer, settler)
	if draw < 0 || !viewer_walking(viewer, draw) { return }
	viewer_halt_move(viewer, draw)
	ve := &viewer.jobs.economy
	if !ve.active || settler >= len(ve.economy.walker_of_settler) { return }
	index := ve.economy.walker_of_settler[settler]
	if index < 0 || index >= len(ve.looks) { return }
	d := &viewer.map_view.mission_creature_draws[draw]
	walker_place(&ve.economy.pool, index, d.x, d.y)
	ve.economy.pool.walkers[index].ordered = false
	ve.looks[index].was_ordered = false
	ve.looks[index].sorted_x, ve.looks[index].sorted_y = d.x, d.y
}

// viewer_walk_settler is the Go to of the game: the settler's draw walks to
// the cell (viewer_order_move_draw).
@(private = "file")
viewer_walk_settler :: proc(user: rawptr, settler, x, y: int) -> bool {
	viewer := (^Viewer)(user)
	return viewer_order_move_draw(viewer, settler_draw_index(viewer, settler), x, y)
}
