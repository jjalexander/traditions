package cultures

import "core:fmt"
import "core:os"
import "core:time"
import rl "vendor:raylib"

// The economy in the game session: it starts with the job session, runs in each
// simulation step after it, and writes every walker's cell, walk frame and
// visibility into his creature draw, re-sorting him into the world order when he
// crosses into another cell. Felled trees and picked-up goods change the
// placements' elements on the map.
//
// Looks, from the creature's own slots (creatures.cif) where it has them:
// - the walk out is the creature's first walk style (slot 1000: the woodcutter's
//   `BaseCharacter_Walk_Axe`);
// - working a resource plays the six-direction `AnimationX` of slot 2000
//   facing it; picking up plays slot 1002 and putting down at the door 1003;
// - a man carrying a good walks with that good's carry walk
//   (`BaseCharacter_Walk_Wood`, `_Stone`, ...; the creature lists them as
//   WalkType 2000-2027), whose animations paint the good into colour rows 14
//   and 15 (CarryGoodRemapTables) [A: matched by name, GOOD_CARRY_WALKS].
// Women and other walk styles keep their own walk.

// Carry walks by good Type; "" keeps the creature's own walk.
GOOD_CARRY_WALKS :: [GOOD_TYPES]string{
	"BaseCharacter_Walk_Stone", "BaseCharacter_Walk_Wood", "BaseCharacter_Walk_Food", "BaseCharacter_Walk_Clay",
	"BaseCharacter_Walk_Leather", "BaseCharacter_Walk_Gold_Ore", "BaseCharacter_Walk_Grain", "BaseCharacter_Walk_Flour",
	"BaseCharacter_Walk_Water", "BaseCharacter_Walk_Woll", "BaseCharacter_Walk_ore", "BaseCharacter_walk_nuggets",
	"BaseCharacter_Walk_toolsa", "BaseCharacter_Walk_toolsb", "BaseCharacter_Walk_clothing_A", "BaseCharacter_Walk_clothing_B",
	"BaseCharacter_walk_Boot", "BaseCharacter_Walk_box", "BaseCharacter_Walk_crockery", "BaseCharacter_Walk_iron",
	"BaseCharacter_Walk_pike", "BaseCharacter_Walk_bow", "BaseCharacter_Walk_swordshield", "BaseCharacter_Walk_Armor",
	"", "", "BaseCharacter_walk_Beer", "BaseCharacter_Walk_Cadaver",
}
MAN_WALK_PREFIX :: "BaseCharacter_Walk"
// A placement name that no element answers to: the map draws nothing for it.
ECONOMY_REMOVED_NAME :: u16(0xffff)

// A walk style's animations, resolved once: the six directions and the stand.
Walk_Animations :: struct {
	walk:  [6]int,
	stand: int,
	ok:    bool,
}

Walker_Look :: struct {
	draw:        int,
	sorted_x, sorted_y: int,
	was_ordered: bool,
}

Viewer_Economy :: struct {
	active:    bool,
	economy:   Economy,
	goods:     Good_Set,
	has_goods: bool,
	looks:     [dynamic]Walker_Look,
	// Walk styles and animations by name, resolved on first use.
	walk_cache:      map[string]Walk_Animations,
	animation_cache: map[string]int,
	// The placement name each landscape element draws with.
	name_of_element: []u16,
	// config/economy.yaml: when it was read, last checked, and reloads so far.
	config_time:    time.Time,
	config_checked: f64,
	config_reloads: int,
	// Per economy animal: its creature draw (-1 none) and the cell it is sorted
	// at in the world order (viewer_animals.odin).
	animal_draws:   [dynamic]int,
	animal_cells:   [dynamic][2]int,
	// Per economy animal: its walk style's animations, looked up when its type
	// changes rather than every step.
	animal_walks:   [dynamic]Walk_Animations,
	// A draw was added to the world order this step: the visible set is stale.
	world_changed:  bool,
	// The computed ground's points that equal the map's stored `oibm` byte.
	ground_match, ground_points: int,
	// Per workplace (economy stock): its house draw, -1 for none.
	house_draws:    [dynamic]int,
}

// viewer_economy_read_config reads config/economy.yaml and notes its time.
@(private = "file")
viewer_economy_read_config :: proc(ve: ^Viewer_Economy) -> Economy_Config {
	config := read_economy_config_file()
	ve.config_time = {}
	if info, stat_error := os.stat(ECONOMY_CONFIG_PATH, context.temp_allocator); stat_error == nil { ve.config_time = info.modification_time }
	ve.config_checked = rl.GetTime()
	return config
}

// viewer_economy_watch_config re-reads config/economy.yaml when its
// modification time changed, at most once per ECONOMY_CONFIG_CHECK_SECONDS.
viewer_economy_watch_config :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	if !ve.active { return }
	if rl.GetTime() - ve.config_checked < ECONOMY_CONFIG_CHECK_SECONDS { return }
	ve.config_checked = rl.GetTime()
	viewer_economy_reload_if_changed(viewer)
}

// viewer_economy_reload_if_changed reloads when the file's time differs from
// the one last read and gives every store its new total; reports whether it
// did.
viewer_economy_reload_if_changed :: proc(viewer: ^Viewer) -> bool {
	ve := &viewer.jobs.economy
	if !ve.active { return false }
	info, stat_error := os.stat(ECONOMY_CONFIG_PATH, context.temp_allocator)
	changed := stat_error == nil ? info.modification_time != ve.config_time : ve.config_time != {}
	if !changed { return false }
	config := viewer_economy_read_config(ve)
	economy_apply_config(&ve.economy, &viewer.jobs.session, &viewer.map_view.house_set, config)
	ve.config_reloads += 1
	return true
}

begin_viewer_economy :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	end_viewer_economy(viewer)
	view := &viewer.map_view
	session := &viewer.jobs.session
	if !view.has_animations || !view.has_walks { return }
	if !ve.has_goods {
		bytes, found := render_asset_bytes(&viewer.assets, GOODS_PATH)
		if !found { return }
		goods, error := parse_goods(bytes)
		if error != .None { destroy_good_set(&goods); fmt.eprintfln("ECONOMY: goods table rejected (%v)", error); return }
		// The names shown (gg_text), else the section names.
		if names_bytes, names_found := render_asset_bytes(&viewer.assets, GOOD_NAMES_PATH); names_found {
			names, names_error := parse_language_table(names_bytes)
			if names_error == .None { good_set_take_names(&goods, names) } else { destroy_language_table(&names); fmt.eprintfln("ECONOMY: goods names rejected (%v)", names_error) }
		}
		ve.goods, ve.has_goods = goods, true
	}
	// The economy's values (config/economy.yaml over the built-in ones).
	ve.economy.config = viewer_economy_read_config(ve)
	begin_economy(&ve.economy, session, &view.mission, &view.house_set, &ve.goods)
	ground, ground_error := map_decode_layer(view, "sfgm")
	defer delete(ground)
	if ground_error != .None { ground = nil }
	// Roads: the map's `rtsm` layer, u16 per cell (0x4bd048).
	roads, roads_error := map_decode_layer(view, "rtsm")
	defer delete(roads)
	if roads_error != .None { roads = nil }
	// The needs run in the game (config/needs.yaml over the built-in values).
	needs_config := read_needs_config_file()
	cells := make([][2]int, len(session.settlers), context.temp_allocator)
	speeds := make([]f32, len(session.settlers), context.temp_allocator)
	road_speeds := make([]f32, len(session.settlers), context.temp_allocator)
	for settler, i in session.settlers {
		cells[i] = {settler.x, settler.y}
		draw := settler_draw_index(viewer, i)
		if draw < 0 { continue }
		creature := &view.mission_creature_draws[draw]
		cells[i] = {creature.x, creature.y}
		if walk, found := find_walk_type(&view.walks, creature.walk_type); found && walk.has_walk_speed {
			speeds[i] = walk_step_seconds(walk.walk_speed)
			// A step onto a road: WalkSpeed x 6/4 (0x4172f1).
			road_speeds[i] = walk_step_seconds(walk.walk_speed * needs_config.road_speed_num / max(needs_config.road_speed_den, 1))
		}
	}
	timings := build_job_timings(&view.creature_set, &view.animations, context.temp_allocator)
	// Water and nutrition from the terrain patterns; the animals and their counts.
	animal_types, animal_spawns := viewer_economy_animal_inputs(view)
	begin_economy_world(&ve.economy, session, &view.house_set, &ve.goods, Economy_World{
		ground_patterns = viewer_economy_ground_patterns(view),
		animal_types = animal_types,
		animal_spawns = animal_spawns,
		width = int(view.parsed.width),
		height = int(view.parsed.depth),
		ground = ground,
		ground_kind = viewer_economy_ground_kind(view, ground),
		roads = roads,
		landscape = &view.landscape,
		placements = view.placements.placements[:],
		element_for_name = view.element_for_name,
		cells = cells,
		speeds = speeds,
		road_speeds = road_speeds,
		timings = timings,
		// Borrowed: the first build step flattens the terrain the map draws.
		heights = view.heights,
	})
	needs_set_config(&ve.economy.needs, session, needs_config, true)
	needs_set_animations(&ve.economy.needs, build_needs_animations(&view.creature_set, &view.animations, &ve.economy.needs.config))
	construction_read_dig_ticks(&ve.economy, &view.creature_set, &view.animations)
	ve.economy.needs.active = true
	ve.looks = make([dynamic]Walker_Look)
	for walker in ve.economy.pool.walkers {
		append(&ve.looks, Walker_Look{draw = settler_draw_index(viewer, walker.settler), sorted_x = walker.x, sorted_y = walker.y})
	}
	prepare_economy_names(viewer)
	// How the computed ground compares with the map's stored layer (overwritten
	// at mission start by the original, 0x41d6be).
	if stored, stored_error := map_decode_layer(view, "oibm"); stored_error == .None && stored != nil {
		ve.ground_match, ve.ground_points = ground_compare_stored(&ve.economy.ground, stored)
		delete(stored)
	}
	viewer_animals_begin(viewer)
	ve.house_draws = make([dynamic]int)
	for &place in session.workplaces { append(&ve.house_draws, mission_house_at(view, place.x, place.y)) }
	view.walker_alpha = 1
	// The map draws the economy's roads and water holes (draw_map_roads).
	view.roads = ve.economy.roads
	ve.active = true
	viewer_economy_sync_stock(viewer)
}

// viewer_economy_sync_stock copies each house's whole goods per Stock row of
// its type into its draw, for the piles (draw_house_stock).
viewer_economy_sync_stock :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	view := &viewer.map_view
	if !view.has_house_set { return }
	for d, w in ve.house_draws {
		if d < 0 || d >= len(view.mission_houses) || w >= len(ve.economy.stocks) { continue }
		draw := &view.mission_houses[d]
		if draw.house < 0 || draw.house >= len(view.house_set.houses) { continue }
		definition := &view.house_set.houses[draw.house]
		stock := &ve.economy.stocks[w]
		for row, r in definition.stocks[:definition.stock_count] { draw.stock[r] = stock_units(stock, row.good) }
	}
}

end_viewer_economy :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	if ve.active { destroy_economy(&ve.economy) }
	viewer.map_view.roads = nil
	delete(ve.looks)
	ve.looks = nil
	delete(ve.animal_draws)
	ve.animal_draws = nil
	delete(ve.animal_cells)
	ve.animal_cells = nil
	delete(ve.animal_walks)
	ve.animal_walks = nil
	// Without an economy the houses hold nothing to pile.
	for d in ve.house_draws {
		if d >= 0 && d < len(viewer.map_view.mission_houses) { viewer.map_view.mission_houses[d].stock = {} }
	}
	delete(ve.house_draws)
	ve.house_draws = nil
	ve.world_changed = false
	delete(ve.name_of_element)
	ve.name_of_element = nil
	clear(&ve.walk_cache)
	clear(&ve.animation_cache)
	ve.active = false
}

destroy_viewer_economy :: proc(viewer: ^Viewer) {
	end_viewer_economy(viewer)
	ve := &viewer.jobs.economy
	delete(ve.walk_cache)
	delete(ve.animation_cache)
	if ve.has_goods { destroy_good_set(&ve.goods) }
	ve^ = Viewer_Economy{}
}

// prepare_economy_names gives every element the map's placements can turn into
// (felled, picked, grown) a placement name, and uploads its sprites now, as the
// loader does for the map's own elements, so no frame pays for them later.
@(private = "file")
prepare_economy_names :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	view := &viewer.map_view
	field := &ve.economy.resources
	count := len(view.landscape.elements)
	ve.name_of_element = make([]u16, count)
	for &name in ve.name_of_element { name = ECONOMY_REMOVED_NAME }
	for element, name in view.element_for_name {
		if element >= 0 && element < count && ve.name_of_element[element] == ECONOMY_REMOVED_NAME { ve.name_of_element[element] = u16(name) }
	}
	// Every successor, by any event, of an element the map places.
	needed := make([]bool, count, context.temp_allocator)
	pending := make([dynamic]i32, context.temp_allocator)
	for element in view.element_for_name {
		if element < 0 || element >= count || needed[element] { continue }
		needed[element] = true
		append(&pending, i32(element))
	}
	// The animals' corpses (economy_animals.odin), and the grain the farmer sows.
	for kind in ve.economy.animals.types {
		if kind.known && kind.corpse >= 0 && kind.corpse < count && !needed[kind.corpse] { needed[kind.corpse] = true; append(&pending, i32(kind.corpse)) }
	}
	for seed in ve.economy.grain_seeds {
		if seed >= 0 && int(seed) < count && !needed[seed] { needed[seed] = true; append(&pending, seed) }
	}
	// The goods' piles a refund or a builder's surplus lays (construction).
	for good in 0 ..< GOOD_TYPES {
		for k in 0 ..< ve.economy.pile_counts[good] {
			pile := ve.economy.pile_elements[good][k]
			if pile >= 0 && int(pile) < count && !needed[pile] { needed[pile] = true; append(&pending, pile) }
		}
	}
	for len(pending) > 0 {
		element := pop(&pending)
		for successor in ([3]i32{field.next_take[element], field.next_work[element], field.next_grow[element]}) {
			if successor < 0 || needed[successor] { continue }
			needed[successor] = true
			append(&pending, successor)
		}
		// The seedlings its group spreads (resources.odin, reproduction).
		for seed in resource_seeds(field, int(element)) {
			if needed[seed] { continue }
			needed[seed] = true
			append(&pending, seed)
		}
	}
	added := 0
	for element in 0 ..< count {
		if !needed[element] || ve.name_of_element[element] != ECONOMY_REMOVED_NAME { continue }
		if len(view.placements.names) >= int(ECONOMY_REMOVED_NAME) { break }
		ve.name_of_element[element] = u16(len(view.placements.names))
		append(&view.placements.names, view.landscape.elements[element].name)
		added += 1
		if entry := &view.landscape.elements[element]; entry.has_graphics {
			for frame in 0 ..< clamp(entry.elements, 1, 32) {
				_, _ = landscape_texture(view, &viewer.assets, element, entry.first_bob + frame, false)
			}
			if landscape_shadow_fits(entry, landscape_shadow_sprites(view, &viewer.assets, element)) {
				for frame in 0 ..< clamp(entry.elements, 1, 32) { _, _ = landscape_texture(view, &viewer.assets, element, frame, true) }
			}
		}
	}
	if added == 0 { return }
	grown := make([]int, len(view.placements.names))
	copy(grown, view.element_for_name)
	for element in 0 ..< count {
		name := int(ve.name_of_element[element])
		if name >= len(view.element_for_name) && name < len(grown) { grown[name] = element }
	}
	delete(view.element_for_name)
	view.element_for_name = grown
}

walk_animations :: proc(viewer: ^Viewer, name: string) -> Walk_Animations {
	ve := &viewer.jobs.economy
	if cached, found := ve.walk_cache[name]; found { return cached }
	view := &viewer.map_view
	result: Walk_Animations
	if walk, found := find_walk_type(&view.walks, name); found {
		result.ok = true
		for animation_name, i in walk.horizontal {
			result.walk[i] = -1
			if index, ok := find_animation_index(&view.animations, animation_name); ok { result.walk[i] = index } else { result.ok = false }
		}
		result.stand, _ = creature_stand_animation(&view.animations, &view.walks, name)
	}
	ve.walk_cache[name] = result
	return result
}

// slot_animation is the animation a settler's creature type plays for a slot,
// in one of six directions for an AnimationX; -1 for none.
@(private = "file")
slot_animation :: proc(viewer: ^Viewer, settler, slot, direction: int) -> int {
	view := &viewer.map_view
	ve := &viewer.jobs.economy
	type_index, found := mission_creature_type_index(&view.creature_set, viewer.jobs.session.settlers[settler].jobs.job)
	if !found { return -1 }
	entry, has_slot := creature_slot(&view.creature_set, &view.creature_set.types[type_index], slot, false)
	if !has_slot { return -1 }
	name := entry.names[entry.count == 6 ? direction : 0]
	if cached, cached_found := ve.animation_cache[name]; cached_found { return cached }
	index, ok := find_animation_index(&view.animations, name)
	result := ok ? index : -1
	ve.animation_cache[name] = result
	return result
}

MERCHANT_WALK_EMPTY :: 1000
MERCHANT_WALK_FULL :: 1002

// slot_walk_name is the walk style a settler's creature type declares for a
// WalkType slot.
@(private = "file")
slot_walk_name :: proc(viewer: ^Viewer, settler, slot: int) -> (string, bool) {
	view := &viewer.map_view
	type_index, found := mission_creature_type_index(&view.creature_set, viewer.jobs.session.settlers[settler].jobs.job)
	if !found { return "", false }
	entry, has_slot := creature_slot(&view.creature_set, &view.creature_set.types[type_index], slot, true)
	if !has_slot || entry.names[0] == "" { return "", false }
	return entry.names[0], true
}

// find_animation_index finds a named animation that has frames.
find_animation_index :: proc(animations: ^Animation_Set, name: string) -> (int, bool) {
	if name == "" { return 0, false }
	for &animation, i in animations.animations {
		if len(animation.bobs) > 0 && entry_name_equal(animation.name, name) { return i, true }
	}
	return 0, false
}

// heading_direction is the authored direction (E, SE, SW, W, NW, NE) of a step
// or a facing; vertical never occurs between neighbouring cells.
heading_direction :: proc(dx, dy: f32) -> int {
	switch {
	case dy == 0: return dx >= 0 ? 0 : 3
	case dy > 0: return dx >= 0 ? 1 : 2
	}
	return dx >= 0 ? 5 : 4
}

@(private = "file")
set_animation_frame :: proc(view: ^Map_View, draw: ^Mission_Creature_Draw, animation, frame: int) {
	if animation < 0 || animation >= len(view.animations.animations) { return }
	entry := &view.animations.animations[animation]
	if len(entry.bobs) == 0 { return }
	draw.animation = animation
	draw.frame = entry.bob_offset + entry.bobs[frame % len(entry.bobs)]
}

// viewer_economy_sim_step runs the economy for one simulation step and shows
// the result.
viewer_economy_sim_step :: proc(viewer: ^Viewer) {
	ve := &viewer.jobs.economy
	if !ve.active { return }
	view := &viewer.map_view
	economy := &ve.economy
	pool := &economy.pool
	// A player's walk order owns its creature until it ends; then his walker
	// starts from where the order left him.
	for &look, i in ve.looks {
		walker := &pool.walkers[i]
		if look.draw < 0 { continue }
		move := viewer_move_of(viewer, look.draw)
		ordered := move != nil && move.active
		if ordered && !look.was_ordered {
			draw := &view.mission_creature_draws[look.draw]
			draw.interpolate = false
			draw.hidden = false
			// The order returns him to a stand pose, not the walk he was in.
			if walk := walk_animations(viewer, draw.walk_type); walk.ok && walk.stand >= 0 {
				stand := &view.animations.animations[walk.stand]
				move.stand_animation = walk.stand
				move.stand_frame = stand.bob_offset + stand.bobs[0]
			}
		}
		if !ordered && look.was_ordered {
			draw := &view.mission_creature_draws[look.draw]
			walker_place(pool, i, draw.x, draw.y)
			look.sorted_x, look.sorted_y = draw.x, draw.y
		}
		walker.ordered = ordered
		look.was_ordered = ordered
	}
	placed := economy.clearings_placed
	economy_step(economy, &viewer.jobs.session, &view.house_set, &view.landscape)
	// A reserved spot became its site: the game adds its draw and combat house.
	if economy.clearings_placed != placed { viewer_sync_houses(viewer) }
	viewer_economy_sync_stock(viewer)
	for change in economy.resources.changes {
		// A corpse, a seedling or sown grain on a cell no placement had.
		if change.added { viewer_add_placement(viewer, change) }
		if change.placement >= len(view.placements.placements) { continue }
		name := ECONOMY_REMOVED_NAME
		if change.to >= 0 && change.to < len(ve.name_of_element) { name = ve.name_of_element[change.to] }
		view.placements.placements[change.placement].name_id = name
	}
	if len(economy.resources.changes) > 0 { view.visible_valid = false }
	economy_clear_changes(economy)
	viewer_animals_sim_step(viewer)
	resorted := false
	for &look, i in ve.looks {
		if look.draw < 0 || look.was_ordered { continue }
		walker := &pool.walkers[i]
		// The dead are drawn and removed by combat (viewer_combat.odin).
		if walker.dead { continue }
		draw := &view.mission_creature_draws[look.draw]
		if walker.task.role == .None && walker.motion == .Standing && !draw.interpolate && !draw.hidden && !walker.hidden && walker.task.action == 0 { continue }
		draw.prev_x, draw.prev_y = creature_world_position(view, draw^)
		draw.interpolate = !draw.hidden && !walker.hidden
		draw.hidden = walker.hidden
		task := &walker.task
		man := len(draw.walk_type) >= len(MAN_WALK_PREFIX) && entry_name_equal(draw.walk_type[:len(MAN_WALK_PREFIX)], MAN_WALK_PREFIX)
		walk_name := draw.walk_type
		if man && task.carry >= 0 {
			carry := GOOD_CARRY_WALKS
			if carry[task.carry] != "" { walk_name = carry[task.carry] }
		}
		// A merchant walks Walk_Merchant_Full (slot 1002) with goods in his cart,
		// else Walk_Merchant_Empty (1000) (0x45c7db).
		if task.role == .Merchant && walker.settler < len(economy.merchants) {
			slot := merchant_cart_used(&economy.merchants[walker.settler]) > 0 ? MERCHANT_WALK_FULL : MERCHANT_WALK_EMPTY
			if name, found := slot_walk_name(viewer, walker.settler, slot); found { walk_name = name }
		}
		walk := walk_animations(viewer, walk_name)
		if !walk.ok { walk = walk_animations(viewer, draw.walk_type) }
		cell_x, cell_y := walker.x, walker.y
		if walker.to_x != walker.x || walker.to_y != walker.y {
			from := map_cell_world(view, walker.x, walker.y)
			to := map_cell_world(view, walker.to_x, walker.to_y)
			fraction := walker.step_time > 0 ? clamp(walker.step / walker.step_time, 0, 1) : 1
			wx := f32(from.x) + f32(to.x - from.x) * fraction
			wy := f32(from.y) + f32(to.y - from.y) * fraction
			cell_x, cell_y = walker_nearest_cell(walker)
			anchor := map_cell_world(view, cell_x, cell_y)
			draw.x, draw.y = cell_x, cell_y
			draw.offset_x, draw.offset_y = wx - f32(anchor.x), wy - f32(anchor.y)
			dx, dy := walker_heading(walker)
			if walk.ok {
				animation := walk.walk[heading_direction(dx, dy)]
				if animation >= 0 { set_animation_frame(view, draw, animation, walker_frame(walker.walk_clock, len(view.animations.animations[animation].bobs))) }
			}
		} else {
			draw.x, draw.y = cell_x, cell_y
			draw.offset_x, draw.offset_y = 0, 0
			animation := walk.ok ? walk.stand : -1
			frame := 0
			if task.action != 0 {
				// Working faces the resource; the frame follows the action's ticks.
				direction := 0
				if task.resource >= 0 || task.need_resource >= 0 {
					placement := task.resource >= 0 ? task.resource : task.need_resource
					rx, ry := int(economy.resources.x[placement]), int(economy.resources.y[placement])
					direction = heading_direction(f32(map_cell_half_steps(rx, ry) - map_cell_half_steps(cell_x, cell_y)), f32(ry - cell_y))
				}
				// The animal trades face their target: the animal's cell, the
				// water, the cell sown (economy_hunting.odin).
				if task_trade_phase(task.phase) {
					tx, ty := task.hunt.x, task.hunt.y
					if task.phase == .Fish_Act { tx, ty = task.hunt.water_x, task.hunt.water_y }
					if tx != cell_x || ty != cell_y {
						direction = heading_direction(f32(map_cell_half_steps(tx, ty) - map_cell_half_steps(cell_x, cell_y)), f32(ty - cell_y))
					}
				}
				// A talk faces the partner (its events follow that facing).
				if task.need == .Talk { direction = clamp(task.need_direction, 0, 5) }
				// A good passing a door (TASK_ACTION_DOOR) has no slot: he stands.
				if action := slot_animation(viewer, walker.settler, task.action, direction); action >= 0 {
					animation = action
					frame = int(max(task.action_seconds - task.timer, 0) / CREATURE_FRAME_SECONDS)
				}
			}
			if animation >= 0 { set_animation_frame(view, draw, animation, frame) }
		}
		if cell_x != look.sorted_x || cell_y != look.sorted_y {
			if map_view_move_world_creature_deferred(view, look.draw, cell_x, cell_y, look.sorted_x, look.sorted_y) {
				look.sorted_x, look.sorted_y = cell_x, cell_y
				resorted = true
			}
		}
	}
	if resorted { finish_world_creature_moves(view) }
}

// smoke_economy_trainee runs the session until the trainee leaves `job` (his
// certificate) and is out of doors again, and prints how the goods flowed.
// delivered: his certificate took ceil(100 / JobEducationValue) deliveries.
smoke_economy_trainee :: proc(viewer: ^Viewer, trainee, job: int) -> (seconds: int, delivered: bool) {
	ve := &viewer.jobs.economy
	session := &viewer.jobs.session
	if !ve.active { fmt.eprintln("SMOKE GAME economy: no economy for the session"); return 0, false }
	economy := &ve.economy
	walker := trainee < len(economy.walker_of_settler) ? economy.walker_of_settler[trainee] : -1
	workplace := session.settlers[trainee].workplace
	if walker < 0 || workplace < 0 { fmt.eprintln("SMOKE GAME economy: trainee has no walker or workplace"); return 0, false }
	expected := 0
	if job_type, ok := job_type_for(&session.book, job); ok {
		if level, level_ok := find_job_level(&session.book, job_type.level); level_ok && level.education_value > 0 {
			expected = (EXPERIENCE_PER_CERTIFICATE + level.education_value - 1) / level.education_value
		}
	}
	start := time.now()
	steps := 0
	for steps < 60 * 60 * 45 && session.settlers[trainee].jobs.job == job {
		viewer_jobs_sim_step(viewer)
		steps += 1
	}
	done := economy.pool.walkers[walker].task.work_done
	// Out of doors again, so his ring and window can be tried on him.
	for extra := 0; extra < 60 * 60 && economy.pool.walkers[walker].hidden; extra += 1 {
		viewer_jobs_sim_step(viewer)
		steps += 1
	}
	elapsed := time.duration_milliseconds(time.since(start))
	roles: [Walker_Role]int
	for entry in economy.pool.walkers { roles[entry.task.role] += 1 }
	stock := &economy.stocks[workplace]
	product := house_product(stock)
	counts := &economy.counts
	fmt.printfln("SMOKE GAME economy f_010 trainee deliveries to certificate=%d (expected %d) game_s=%d sim_ms=%.0f tent %s=%d/%d (%d tenths) gathered=%d brought_home_tenths=%d stored=%d supplied=%d cycles=%d trips=%d path_failures=%d certificates=%d",
		done, expected, steps / 60, elapsed, good_name(&ve.goods, product), stock_units(stock, product), stock.capacity[product], stock.tenths[product],
		counts.gathered[product], counts.produced[product], counts.stored[product], counts.supplied[product], counts.cycles, counts.trips, counts.path_failures, counts.certificates)
	fmt.printfln("SMOKE GAME economy f_010 walkers=%d gatherers=%d producers=%d workshop_carriers=%d storage_carriers=%d idle=%d stores=%d workshops=%d resources=%d game_s=%.2f",
		len(economy.pool.walkers), roles[.Gatherer], roles[.Producer], roles[.Workshop_Carrier], roles[.Storage_Carrier], roles[.None],
		economy.report.storages, economy.report.workshops, len(economy.resource_list), economy.seconds)
	return steps / 60, expected > 0 && done == expected
}

// smoke_economy_store_flow runs the session until a gatherer's product reaches a
// storage building: with no carrier at his hut he carries it there himself once
// the hut's row is full (M 11.10.4.2.3).
smoke_economy_store_flow :: proc(viewer: ^Viewer, gatherer: int) -> bool {
	ve := &viewer.jobs.economy
	session := &viewer.jobs.session
	if !ve.active { return false }
	economy := &ve.economy
	workplace := session.settlers[gatherer].workplace
	if workplace < 0 { fmt.eprintln("SMOKE GAME economy: gatherer has no workplace"); return false }
	product := house_product(&economy.stocks[workplace])
	if product < 0 { return false }
	before := make([]int, len(economy.stocks), context.temp_allocator)
	for &stock, i in economy.stocks { before[i] = stock_units(&stock, product) }
	stored := economy.counts.stored[product]
	start := economy.seconds
	steps := 0
	// With the needs on, the homeless woodcutter walks 44 steps to the main
	// stock house for each meal and naps outdoors (+1000 a nap), so he fills
	// his hut about 2.6 times slower than without needs: 40 game minutes.
	for steps < 60 * 60 * 40 && economy.counts.stored[product] == stored {
		viewer_jobs_sim_step(viewer)
		steps += 1
	}
	store := -1
	for &stock, i in economy.stocks {
		if stock.storage && stock_units(&stock, product) > before[i] { store = i }
	}
	reached := store >= 0 && economy.counts.stored[product] > stored
	hut := &economy.stocks[workplace]
	store_name := store >= 0 ? job_workplace_name(&viewer.jobs, store) : "none"
	store_units, store_before := 0, 0
	if store >= 0 { store_units, store_before = stock_units(&economy.stocks[store], product), before[store] }
	fmt.printfln("SMOKE GAME economy f_010 %s reached a store=%v after %.0f s more: hut %d/%d, %s %d -> %d, deliveries=%d stored=%d path_failures=%d",
		good_name(&ve.goods, product), reached, economy.seconds - start, stock_units(hut, product), hut.capacity[product],
		store_name, store_before, store_units, economy.counts.deliveries, economy.counts.stored[product], economy.counts.path_failures)
	return reached
}

// economy_house_units is how many whole goods a placed house holds now (the
// house window's in/out figures), false without a running economy.
economy_house_units :: proc(viewer: ^Viewer, workplace, good: int) -> (units, capacity: int, ok: bool) {
	ve := &viewer.jobs.economy
	if !ve.active || workplace < 0 || workplace >= len(ve.economy.stocks) || good < 0 || good >= GOOD_TYPES { return 0, 0, false }
	stock := &ve.economy.stocks[workplace]
	return stock_units(stock, good), stock.capacity[good], true
}
