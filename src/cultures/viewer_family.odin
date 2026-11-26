package cultures

// Newborns in the game view (family.odin, economy_orders.odin). A baby is
// born inside an economy step; afterwards the viewer gives him what every
// placed settler has from the load:
//
// - a mission creature at his source index (the session numbers newborns
//   after the script's creatures), so every lookup by source finds him;
// - a draw of his job's creature type at his walker's cell, in the world
//   order, coloured as his mother is drawn [I: presentation only; the
//   original rolls a newborn's colours, which the engine's colour tables
//   take from the load];
// - his walker's look and his walk style's speed;
// - his job in the job view's list, and a combat body and fighter.

// viewer_sync_new_settlers catches the views up with settlers who joined the
// session since the last call.
viewer_sync_new_settlers :: proc(viewer: ^Viewer) {
	jobs := &viewer.jobs
	session := &jobs.session
	if len(jobs.shown_jobs) >= len(session.settlers) { return }
	view := &viewer.map_view
	ve := &jobs.economy
	changed := false
	for i in len(jobs.shown_jobs) ..< len(session.settlers) {
		entry := &session.settlers[i]
		append(&jobs.shown_jobs, entry.jobs.job)
		// His mission creature, so source == its index.
		if entry.source != len(view.mission.creatures) { entry.source = len(view.mission.creatures) }
		append(&view.mission.creatures, Mission_Creature{player = entry.player, creature_type = entry.jobs.job, x = entry.x, y = entry.y})
		walker_index := -1
		if ve.active && i < len(ve.economy.walker_of_settler) { walker_index = ve.economy.walker_of_settler[i] }
		x, y := entry.x, entry.y
		if walker_index >= 0 { x, y = ve.economy.pool.walkers[walker_index].x, ve.economy.pool.walkers[walker_index].y }
		draw := viewer_newborn_draw(viewer, i, x, y)
		if draw >= 0 { changed = true }
		if walker_index >= 0 {
			for len(ve.looks) <= walker_index { append(&ve.looks, Walker_Look{draw = -1}) }
			ve.looks[walker_index] = Walker_Look{draw = draw, sorted_x = x, sorted_y = y}
			if draw >= 0 {
				if walk, found := find_walk_type(&view.walks, view.mission_creature_draws[draw].walk_type); found && walk.has_walk_speed {
					walker := &ve.economy.pool.walkers[walker_index]
					walker.speed = walk_step_seconds(walk.walk_speed)
					config := &ve.economy.needs.config
					walker.road_speed = walk_step_seconds(walk.walk_speed * config.road_speed_num / max(config.road_speed_den, 1))
				}
			}
		}
	}
	if changed { finish_world_creature_moves(view) }
	viewer_combat_add_settlers(viewer)
}

// viewer_newborn_draw adds the draw of a settler who joined the session; -1
// when his type has no walk style or stand animation.
@(private = "file")
viewer_newborn_draw :: proc(viewer: ^Viewer, settler, x, y: int) -> int {
	view := &viewer.map_view
	session := &viewer.jobs.session
	entry := &session.settlers[settler]
	type_index, found := mission_creature_type_index(&view.creature_set, entry.jobs.job)
	if !found { return -1 }
	creature := &view.creature_set.types[type_index]
	if !creature.has_walk_type { return -1 }
	stand, ok := creature_stand_animation(&view.animations, &view.walks, creature.walk_type)
	if !ok { return -1 }
	animation := &view.animations.animations[stand]
	draw := Mission_Creature_Draw{
		animation = stand, frame = animation.bob_offset + animation.bobs[0],
		x = x, y = y,
		walk_type = creature.walk_type, remap = creature.remap_name, source = entry.source,
		head = OVERLAY_NONE, cap = OVERLAY_NONE, job_hat = OVERLAY_NONE,
	}
	if entry.has_mother {
		if mother_draw := settler_draw_index(viewer, entry.mother); mother_draw >= 0 {
			draw.colors = view.mission_creature_draws[mother_draw].colors
			draw.has_colors = view.mission_creature_draws[mother_draw].has_colors
		}
	}
	append(&view.mission_creature_draws, draw)
	index := len(view.mission_creature_draws) - 1
	map_view_add_world_draw(view, .Creature, index, x, y)
	return index
}
