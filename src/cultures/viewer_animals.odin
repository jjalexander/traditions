package cultures

import "core:fmt"

// The economy's animals and new landscape placements in the game view.
//
// - The map loader draws one creature per `SetCreature` line. The economy
//   creates n animals for a line's count (economy_animals.odin): the first
//   keeps the line's draw, the others get copies, and a rabbit the hunter tents
//   bring back or a young born on the map gets a draw of its own (source -1),
//   built from its type. An animal the economy did
//   not create (a fish off water) or that left the map is hidden.
// - Each step every moving animal's draw follows it as a walker's does: its
//   cell, the walk animation of its direction, interpolated between steps; a
//   standing or frozen one shows its walk style's stand, a sheep being shorn its
//   Sheep_Work (slot 2000). A type change (shorn, regrown, a fish level less)
//   takes the new type's walk style.
// - A placement the economy adds (a corpse, a seedling, sown grain) is added to
//   the map's placements and its world order.

// viewer_economy_ground_patterns reads, per terrain point, the MaxWater and
// MaxNutritional of its two triangles' patterns (apem / bpem).
viewer_economy_ground_patterns :: proc(view: ^Map_View, allocator := context.temp_allocator) -> Ground_Patterns {
	points := int(view.parsed.width / 2) * int(view.parsed.depth / 2)
	patterns := Ground_Patterns{
		water_a = make([]u8, points, allocator), water_b = make([]u8, points, allocator),
		nutrition_a = make([]u8, points, allocator), nutrition_b = make([]u8, points, allocator),
	}
	for point in 0 ..< points {
		if pattern, ok := map_pattern(view, view.patterns_a, point); ok {
			patterns.water_a[point], patterns.nutrition_a[point] = u8(clamp(pattern.max_water, 0, 255)), u8(clamp(pattern.max_nutritional, 0, 255))
		}
		if pattern, ok := map_pattern(view, view.patterns_b, point); ok {
			patterns.water_b[point], patterns.nutrition_b[point] = u8(clamp(pattern.max_water, 0, 255)), u8(clamp(pattern.max_nutritional, 0, 255))
		}
	}
	return patterns
}

// viewer_economy_ground_kind is, per cell, what its terrain is. A cell on
// buildable ground (`sfgm` bit 1) is land; off it, the border when either
// triangle of the cell's point is the border pattern (GroundFlagSet 1), water
// when either is a water pattern (GroundFlagSet 2), else land (a cliff).
viewer_economy_ground_kind :: proc(view: ^Map_View, ground: []u8, allocator := context.temp_allocator) -> []u8 {
	width, height := int(view.parsed.width), int(view.parsed.depth)
	columns, rows := width / 2, height / 2
	if len(ground) != width * height || columns <= 0 { return nil }
	kinds := make([]u8, width * height, allocator)
	for y in 0 ..< height {
		for x in 0 ..< width {
			hx, hy, _, _ := ground_cell_point(x, y)
			if hx < 0 || hy < 0 || hx >= columns || hy >= rows { continue }
			flags := 0
			for layer in ([][]u8{view.patterns_a, view.patterns_b}) {
				if pattern, ok := map_pattern(view, layer, hy * columns + hx); ok {
					for f in pattern.ground_flags { flags |= f }
				}
			}
			i := y * width + x
			if ground[i] & GROUND_LAND != 0 { continue }
			switch {
			case flags & PATTERN_FLAG_BORDER != 0: kinds[i] = GROUND_KIND_BORDER
			case flags & PATTERN_FLAG_WATER != 0: kinds[i] = GROUND_KIND_WATER
			}
		}
	}
	return kinds
}

// viewer_economy_animal_inputs builds the animals' types by MasterJob and the
// script's animal placements with their counts.
viewer_economy_animal_inputs :: proc(view: ^Map_View, allocator := context.temp_allocator) -> (types: []Animal_Type, spawns: []Animal_Spawn) {
	types = make([]Animal_Type, MAX_JOB_NUMBER + 1, allocator)
	for &creature in view.creature_set.types {
		if !creature.has_master_job || creature.master_job < 0 || creature.master_job > MAX_JOB_NUMBER { continue }
		if creature.master_type & MASTER_TYPE_ANIMAL == 0 { continue }
		kind := Animal_Type{known = true, huntable = creature.huntable, water = creature.walk_on & 2 != 0, corpse = -1}
		if creature.corpse != "" {
			if element, found := find_landscape(&view.landscape, creature.corpse); found { kind.corpse = element }
		}
		if walk, found := find_walk_type(&view.walks, creature.walk_type); found && walk.has_walk_speed {
			kind.step_seconds = walk_step_seconds(walk.walk_speed)
		}
		types[creature.master_job] = kind
	}
	list := make([dynamic]Animal_Spawn, allocator)
	for creature, source in view.mission.creatures {
		if creature.creature_type < 0 || creature.creature_type > MAX_JOB_NUMBER || !types[creature.creature_type].known { continue }
		// The fifth field is a count (0x428ed3); a line without one places one.
		count := creature.has_state ? creature.state : 1
		append(&list, Animal_Spawn{job = creature.creature_type, x = creature.x, y = creature.y, count = count, source = source})
	}
	return types, list[:]
}

// map_view_add_world_draw puts a new draw into the world order after
// everything on its cell.
map_view_add_world_draw :: proc(view: ^Map_View, kind: World_Draw_Kind, index, x, y: int) {
	low, high := 0, len(view.world_draws)
	for low < high {
		mid := (low + high) / 2
		draw := view.world_draws[mid]
		if int(draw.y) < y || (int(draw.y) == y && int(draw.x) <= x) { low = mid + 1 } else { high = mid }
	}
	inject_at(&view.world_draws, low, World_Draw{kind = kind, index = index, x = u16(max(x, 0)), y = u16(max(y, 0))})
	// Every later row starts one draw later.
	for row in max(y, 0) + 1 ..< len(view.row_offsets) { view.row_offsets[row] += 1 }
	view.visible_valid = false
}

// viewer_add_placement adds a placement the economy created to the map.
viewer_add_placement :: proc(viewer: ^Viewer, change: Resource_Change) {
	ve := &viewer.jobs.economy
	view := &viewer.map_view
	field := &ve.economy.resources
	if change.placement != len(view.placements.placements) { return }
	name := ECONOMY_REMOVED_NAME
	if change.to >= 0 && change.to < len(ve.name_of_element) { name = ve.name_of_element[change.to] }
	x, y := int(field.x[change.placement]), int(field.y[change.placement])
	append(&view.placements.placements, Landscape_Placement{x = u16(x), y = u16(y), name_id = name})
	map_view_add_world_draw(view, .Landscape, change.placement, x, y)
	ve.world_changed = true
}

// animal_walk_type is the walk style a job's creature type declares.
@(private = "file")
animal_walk_type :: proc(viewer: ^Viewer, job: int) -> (^Creature_Type, bool) {
	view := &viewer.map_view
	index, found := mission_creature_type_index(&view.creature_set, job)
	if !found { return nil, false }
	return &view.creature_set.types[index], true
}

// viewer_new_animal_draw adds a draw for an animal with no placement line of
// its own (a copy of `template`, or one built from its type).
@(private = "file")
viewer_new_animal_draw :: proc(viewer: ^Viewer, template: int, job, x, y: int) -> int {
	view := &viewer.map_view
	draw: Mission_Creature_Draw
	if template >= 0 {
		draw = view.mission_creature_draws[template]
	} else {
		creature, found := animal_walk_type(viewer, job)
		if !found || !creature.has_walk_type { return -1 }
		stand, ok := creature_stand_animation(&view.animations, &view.walks, creature.walk_type)
		if !ok { return -1 }
		animation := &view.animations.animations[stand]
		draw = Mission_Creature_Draw{
			animation = stand, frame = animation.bob_offset + animation.bobs[0],
			walk_type = creature.walk_type, remap = creature.remap_name, source = -1,
			head = OVERLAY_NONE, cap = OVERLAY_NONE, job_hat = OVERLAY_NONE,
		}
	}
	draw.x, draw.y = x, y
	draw.offset_x, draw.offset_y = 0, 0
	draw.hidden = false
	draw.interpolate = false
	append(&view.mission_creature_draws, draw)
	index := len(view.mission_creature_draws) - 1
	map_view_add_world_draw(view, .Creature, index, x, y)
	viewer.jobs.economy.world_changed = true
	return index
}

// viewer_animals_begin gives every animal the economy created a draw and hides
// the placement lines' draws no animal took.
viewer_animals_begin :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	view := &viewer.map_view
	world := &ve.economy.animals
	ve.animal_draws = make([dynamic]int)
	ve.animal_cells = make([dynamic][2]int)
	ve.animal_walks = make([dynamic]Walk_Animations)
	draw_of_source := make(map[int]int, 64, context.temp_allocator)
	for draw, i in view.mission_creature_draws {
		if draw.source >= 0 && draw.source not_in draw_of_source { draw_of_source[draw.source] = i }
	}
	claimed := make(map[int]bool, 64, context.temp_allocator)
	for &animal in world.animals {
		draw := -1
		if first, found := draw_of_source[animal.source]; found {
			if !claimed[first] {
				draw = first
				claimed[first] = true
			} else {
				draw = viewer_new_animal_draw(viewer, first, animal.job, animal.x, animal.y)
			}
		}
		append(&ve.animal_draws, draw)
		append(&ve.animal_cells, [2]int{animal.x, animal.y})
	}
	// Placement lines of animals the economy did not create.
	for creature, source in view.mission.creatures {
		if creature.creature_type < 0 || creature.creature_type >= len(world.types) || !world.types[creature.creature_type].known { continue }
		if draw, found := draw_of_source[source]; found && !claimed[draw] {
			view.mission_creature_draws[draw].hidden = true
		}
	}
	if ve.world_changed {
		finish_world_creature_moves(view)
		ve.world_changed = false
	}
}

// viewer_animals_sim_step shows the animals after an economy step.
viewer_animals_sim_step :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	view := &viewer.map_view
	world := &ve.economy.animals
	resorted := false
	for i in 0 ..< len(world.animals) {
		animal := &world.animals[i]
		if i >= len(ve.animal_draws) {
			// A rabbit the hunter tents brought back, or a young born on the map.
			append(&ve.animal_draws, viewer_new_animal_draw(viewer, -1, animal.job, animal.x, animal.y))
			append(&ve.animal_cells, [2]int{animal.x, animal.y})
		}
		// Looked up below, once, on its first shown step (not ok yet).
		if i >= len(ve.animal_walks) { resize(&ve.animal_walks, i + 1) }
		index := ve.animal_draws[i]
		if index < 0 || index >= len(view.mission_creature_draws) { continue }
		draw := &view.mission_creature_draws[index]
		if animal.state == .Gone {
			if !draw.hidden { draw.hidden = true; draw.interpolate = false; view.visible_valid = false }
			continue
		}
		if animal.changed {
			if creature, found := animal_walk_type(viewer, animal.job); found && creature.has_walk_type {
				draw.walk_type = creature.walk_type
				draw.remap = creature.remap_name
			}
		}
		if animal.changed || !ve.animal_walks[i].ok { ve.animal_walks[i] = walk_animations(viewer, draw.walk_type) }
		moving := animal.state == .Walking
		if !moving && !draw.interpolate && !animal.changed && animal.state != .Working && draw.offset_x == 0 && draw.offset_y == 0 && draw.x == animal.x && draw.y == animal.y { continue }
		draw.prev_x, draw.prev_y = creature_world_position(view, draw^)
		draw.interpolate = true
		walk := ve.animal_walks[i]
		cell_x, cell_y := animal.x, animal.y
		if moving {
			from := map_cell_world(view, animal.x, animal.y)
			to := map_cell_world(view, animal.to_x, animal.to_y)
			fraction := animal.step_time > 0 ? clamp(animal.step / animal.step_time, 0, 1) : 1
			wx := f32(from.x) + f32(to.x - from.x) * fraction
			wy := f32(from.y) + f32(to.y - from.y) * fraction
			cell_x, cell_y = animal_cell(animal)
			anchor := map_cell_world(view, cell_x, cell_y)
			draw.x, draw.y = cell_x, cell_y
			draw.offset_x, draw.offset_y = wx - f32(anchor.x), wy - f32(anchor.y)
			if walk.ok {
				dx := f32(map_cell_half_steps(animal.to_x, animal.to_y) - map_cell_half_steps(animal.x, animal.y))
				dy := f32(animal.to_y - animal.y)
				animation := walk.walk[heading_direction(dx, dy)]
				if animation >= 0 { animal_set_frame(view, draw, animation, walker_frame(animal.walk_clock, len(view.animations.animations[animation].bobs))) }
			}
		} else {
			draw.x, draw.y = cell_x, cell_y
			draw.offset_x, draw.offset_y = 0, 0
			animation, frame := walk.ok ? walk.stand : -1, 0
			if animal.state == .Working {
				if work := animal_slot_animation(viewer, animal.job, SLOT_WORK); work >= 0 {
					animation = work
					total := job_timing(&ve.economy, animal.job).work_seconds
					frame = int(max(total - animal.timer, 0) / CREATURE_FRAME_SECONDS)
				}
			}
			if animation >= 0 { animal_set_frame(view, draw, animation, frame) }
			// Standing still from now on: no interpolation next step.
			if animal.state != .Working { draw.interpolate = false }
		}
		if cell_x != ve.animal_cells[i][0] || cell_y != ve.animal_cells[i][1] {
			if map_view_move_world_creature_deferred(view, index, cell_x, cell_y, ve.animal_cells[i][0], ve.animal_cells[i][1]) {
				ve.animal_cells[i] = {cell_x, cell_y}
				resorted = true
			}
		}
	}
	if resorted || ve.world_changed {
		finish_world_creature_moves(view)
		ve.world_changed = false
	}
}

@(private = "file")
animal_set_frame :: proc(view: ^Map_View, draw: ^Mission_Creature_Draw, animation, frame: int) {
	if animation < 0 || animation >= len(view.animations.animations) { return }
	entry := &view.animations.animations[animation]
	if len(entry.bobs) == 0 { return }
	draw.animation = animation
	draw.frame = entry.bob_offset + entry.bobs[frame % len(entry.bobs)]
}

// animal_slot_animation is an animal type's animation for a slot (its first
// direction), -1 for none.
@(private = "file")
animal_slot_animation :: proc(viewer: ^Viewer, job, slot: int) -> int {
	view := &viewer.map_view
	creature, found := animal_walk_type(viewer, job)
	if !found { return -1 }
	entry, has := creature_slot(&view.creature_set, creature, slot, false)
	if !has { return -1 }
	index, ok := find_animation_index(&view.animations, entry.names[0])
	return ok ? index : -1
}

// announce_economy_events shows the step's economy notifications for the local
// player: the idle workplace notice 0x16 (its wording is ours [A]: the
// original's message text was not read).
announce_economy_events :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	if !ve.active { return }
	for event in ve.economy.events {
		if event.player != viewer_local_player(viewer) { continue }
		switch event.kind {
		case .Idle_Workplace:
			job_notice(&viewer.jobs, "%s has had no worker for 20 minutes", job_workplace_name(&viewer.jobs, event.workplace))
		case .House_Finished:
			// Message 0x15; its wording is ours.
			job_notice(&viewer.jobs, "%s is finished", job_workplace_name(&viewer.jobs, event.workplace))
		}
	}
}

// smoke_animals_report prints the animals the economy runs and the ground it
// computed, against the map's stored `oibm` layer.
smoke_animals_report :: proc(viewer: ^Viewer, label: string) {
	ve := &viewer.jobs.economy
	if !ve.active { return }
	world := &ve.economy.animals
	alive, fish, sheep, huntable := 0, 0, 0, 0
	for &animal in world.animals {
		if animal.state == .Gone { continue }
		alive += 1
		if animal_is_fish(animal.job) { fish += 1 }
		if animal.job == ANIMAL_SHEEP { sheep += 1 }
		if animal_huntable(world, &animal) { huntable += 1 }
	}
	water_regions := 0
	for kind in ve.economy.regions.kind { if kind == REGION_WATER { water_regions += 1 } }
	fmt.printfln("SMOKE GAME animals %s placed=%d dropped=%d alive=%d fish=%d sheep=%d huntable=%d regions=%d water=%d ground_match=%d/%d",
		label, world.counts.placed, world.counts.dropped, alive, fish, sheep, huntable, len(ve.economy.regions.kind), water_regions, ve.ground_match, ve.ground_points)
}

// smoke_shepherd_shears runs f_001 until its shepherd has shorn a sheep and
// brought the Wool home (economy_hunting.odin), within ten game minutes.
smoke_shepherd_shears :: proc(viewer: ^Viewer) -> bool {
	ve := &viewer.jobs.economy
	if !ve.active { fmt.eprintln("SMOKE GAME shepherd: no economy for the session"); return false }
	economy := &ve.economy
	wool := economy.counts.gathered[GOOD_WOOL]
	start := economy.counts.deliveries
	steps := 0
	for ; steps < 60 * 600; steps += 1 {
		viewer_jobs_sim_step(viewer)
		if economy.animals.counts.shorn > 0 && economy.counts.gathered[GOOD_WOOL] > wool && economy.counts.deliveries > start { break }
	}
	nude := 0
	for &animal in economy.animals.animals { if animal.state != .Gone && animal.job == ANIMAL_SHEEP_NUDE { nude += 1 } }
	fmt.printfln("SMOKE GAME shepherd f_001 shorn=%d nude=%d wool_brought=%d after %.1f s, wells=%d sown=%d kills=%d catches=%d spawned=%d",
		economy.animals.counts.shorn, nude, economy.counts.gathered[GOOD_WOOL] - wool, f64(steps) * SIM_STEP,
		economy.counts.well_water, economy.counts.sown, economy.animals.counts.kills, economy.animals.counts.catches, economy.animals.counts.spawned)
	return economy.animals.counts.shorn > 0 && economy.counts.gathered[GOOD_WOOL] > wool
}

// smoke_hunter_and_well runs i_003 until its huntsman has killed an animal and
// brought a Cadaver piece home (Pelt and Food tenths) and its well has drawn
// Water, within ten game minutes.
smoke_hunter_and_well :: proc(viewer: ^Viewer) -> bool {
	ve := &viewer.jobs.economy
	if !ve.active { fmt.eprintln("SMOKE GAME hunter and well: no economy for the session"); return false }
	economy := &ve.economy
	session := &viewer.jobs.session
	tent := -1
	for &place, i in session.workplaces {
		if place.player == LOCAL_PLAYER && entry_name_equal(place.name, RABBIT_TENT_HOUSE) { tent = i; break }
	}
	pelt_before := tent >= 0 ? economy.stocks[tent].tenths[GOOD_PELT] : 0
	// The well fills nothing by itself (economy_wells.odin): it must stand on
	// wet ground, so a carrier could draw its water.
	well := -1
	for &place, i in session.workplaces {
		if place.player == LOCAL_PLAYER && i < len(economy.stocks) && economy.stocks[i].well { well = i; break }
	}
	well_ok := well >= 0 && well_supplies(economy, session, well, GOOD_WATER)
	steps := 0
	done :: proc(economy: ^Economy, tent, pelt_before: int) -> bool {
		pelt := tent >= 0 && economy.stocks[tent].tenths[GOOD_PELT] > pelt_before
		return economy.animals.counts.kills > 0 && pelt
	}
	for ; steps < 60 * 600 && !done(economy, tent, pelt_before); steps += 1 { viewer_jobs_sim_step(viewer) }
	pelt, food := 0, 0
	if tent >= 0 { pelt, food = economy.stocks[tent].tenths[GOOD_PELT], economy.stocks[tent].tenths[GOOD_FOOD] }
	fmt.printfln("SMOKE GAME hunter i_003 tent=%d kills=%d cadavers_brought=%d tent Pelt=%d Food=%d tenths, well=%d gives water=%v drawn=%d, spawned=%d after %.1f s",
		tent, economy.animals.counts.kills, economy.counts.gathered[GOOD_CADAVER], pelt, food, well, well_ok, economy.counts.well_water, economy.animals.counts.spawned, f64(steps) * SIM_STEP)
	return done(economy, tent, pelt_before) && well_ok
}

// smoke_hunter_tent_stock captures the local hunter tent's window and the tent
// in the world once it holds goods: its goods rows and its piles
// (house_stock_display.md).
smoke_hunter_tent_stock :: proc(viewer: ^Viewer) -> bool {
	ve := &viewer.jobs.economy
	if !ve.active { return false }
	view := &viewer.map_view
	for &place, w in viewer.jobs.session.workplaces {
		if place.player != LOCAL_PLAYER || !entry_name_equal(place.name, RABBIT_TENT_HOUSE) { continue }
		draw := w < len(ve.house_draws) ? ve.house_draws[w] : -1
		if draw < 0 { fmt.eprintln("SMOKE GAME hunter tent stock: the tent has no draw"); return false }
		house := view.mission_houses[draw]
		definition := &view.house_set.houses[house.house]
		piles := 0
		for row, r in definition.stocks[:definition.stock_count] {
			fmt.printfln("SMOKE GAME hunter tent stock row %d %s %d/%d flag=%d", r, good_name(&ve.goods, row.good), house.stock[r], row.capacity, row.flag)
			if row.flag != 0 && house.stock[r] > 0 { piles += 1 }
		}
		fmt.printfln("SMOKE GAME hunter tent stock gfx=%d piles drawn=%d, capture test-tmp/game-house-hunter.png", definition.stock_gfx_count, piles)
		return piles > 0 && smoke_house_window(viewer, draw, "test-tmp/game-house-hunter")
	}
	fmt.eprintln("SMOKE GAME hunter tent stock: no local hunter tent")
	return false
}

// smoke_trades_counts prints what growth, sowing and the idle counter did on
// a running map.
smoke_trades_counts :: proc(viewer: ^Viewer, label: string) {
	ve := &viewer.jobs.economy
	if !ve.active { return }
	economy := &ve.economy
	field := &economy.resources
	fmt.printfln("SMOKE GAME trades %s at %.0f s: sown=%d grown=%d spread=%d sweep_runs=%d idle_notices=%d well_water=%d",
		label, economy.seconds, economy.counts.sown, field.grown, field.spread, field.sweep_runs, economy.counts.idle_notices, economy.counts.well_water)
}
