package cultures

// Animals (research/production/animal_trades.md 2): the mission's critters as
// simulated creatures. Each is placed by `SetCreature 255 <job> <x> <y> <n>`,
// which creates n of them on the cell (0x428ed3..0x428eed); a water animal
// (`WalkOn` bit 2, the fish) is created only on a cell of a water region
// (0x428e92). Every tick an animal with no request running decides (0x4119ed):
//
// - one decision in 3 (r % 3 == 0): stand (r & 15) + 1 units of 12 ticks
//   (12..192 ticks); in the same branch a `sheepnude` with r % 12 == 0 becomes a
//   `sheep` again (0x411a28), the only wool regrowth;
// - otherwise wander (0x412f35): for each of the six directions count the
//   steps, up to 8, that stay in its region, on cells it can walk on (land: no
//   object's BaseArea, flag bit 0; water: a water cell) and within hex distance
//   10 of where it was placed; pick a direction and walk those steps; with no
//   step anywhere it is deleted without a corpse (0x411203(id, 0)).
//
// Animals never eat, breed, age, attack or flee (2.4); the breeding in
// economy_animal_breeding.odin is ours, at the user's request. They leave the map by a
// hunter's kill (which leaves the type's `Corpse`), a catch of a `fish 01`, a
// wander with no step, nothing else. The region a huntable animal stands in
// counts it (record +0xc): +1 when placed, -1 when removed.
//
// Ours: the direction is drawn evenly among those with a step [A: the original
// biases it by the facing, table 0x4aaf80, not read]; the walk takes all the
// steps counted in it [I]; a step takes the animal's own WalkSpeed time, the
// rule measured on people [I for animals].
//
// Rabbits come back (2.5): every 3600 ticks, at up to 3 `hunter_tent`s per
// player with their hunter, when the probe round the tent finds no huntable
// animal and no cadaver, one rabbit (180) appears on the first of the cells 5..8
// steps north-west (direction 4) of the tent whose ground no object covers.

// MasterJob numbers [D z_creature_descriptions]: the fish levels, the sheep and
// the shorn sheep, and the rabbit the hunter tents bring back.
ANIMAL_FISH_FIRST :: 186
ANIMAL_FISH_LAST :: 190
ANIMAL_SHEEP :: 185
ANIMAL_SHEEP_NUDE :: 193
ANIMAL_RABBIT :: 180
// The probe round a hunter tent (0x41802a): 9 rounds of one step north-west
// and r steps in direction r (6..8 are no steps, 0x423eda).
RABBIT_PROBE_ROUNDS :: 9
RABBIT_TENT_HOUSE :: "hunter_tent"

Animal_Type :: struct {
	known:    bool,
	huntable: bool,
	// Swims (WalkOn bit 2): water cells of a water region.
	water:    bool,
	// The landscape element a kill leaves, -1 for none.
	corpse:   int,
	// Seconds per cell step (walk_step_seconds of its walk style).
	step_seconds: f32,
	// How many of it the mission placed (begin_animals): the base of the
	// breeding's map ceiling (economy_animal_breeding.odin).
	placed:       int,
	// How many of it are on the map now (animal_add, animal_remove).
	alive:        int,
}

Animal_State :: enum u8 {
	Deciding,
	Standing,
	Walking,
	// Stopped by a hunter or a shepherd (0x4130ce): stands 240 ticks.
	Frozen,
	// Playing Sheep_Work while the shepherd shears it.
	Working,
	Gone,
}

Animal :: struct {
	job:        int,
	// The cell it stands on or steps from, the one it steps into, how far.
	x, y:       int,
	to_x, to_y: int,
	step:       f32,
	step_time:  f32,
	anchor_x, anchor_y: int,
	region:     u8,
	state:      Animal_State,
	// Seconds left in a stand, freeze or work; at or below 0 the remainder.
	timer:      f64,
	direction:  int,
	steps_left: int,
	walk_clock: f32,
	// The mission placement it came from (Mission_Definition.creatures), -1 for
	// a rabbit the tents brought back or a young born on the map.
	source:     int,
	// Its type changed (sheared, regrown, a fish level less): the viewer
	// refreshes its look.
	changed:    bool,
}

Animal_Counts :: struct {
	// spawned: rabbits from the hunter tents; born: young from breeding.
	placed, dropped, removed, kills, catches, shorn, regrown, spawned, born: int,
}

Animal_World :: struct {
	animals: [dynamic]Animal,
	// By MasterJob.
	types:   []Animal_Type,
	random:  u32,
	respawn_clock: f64,
	breed_clock:   f64,
	counts:  Animal_Counts,
}

// Animal_Spawn is one SetCreature of an animal: n creatures on the cell.
Animal_Spawn :: struct {
	job, x, y, count, source: int,
}

destroy_animal_world :: proc(world: ^Animal_World) {
	delete(world.animals)
	delete(world.types)
	world^ = Animal_World{}
}

animal_type :: proc(world: ^Animal_World, job: int) -> ^Animal_Type {
	if job < 0 || job >= len(world.types) || !world.types[job].known { return nil }
	return &world.types[job]
}

animal_huntable :: proc(world: ^Animal_World, animal: ^Animal) -> bool {
	kind := animal_type(world, animal.job)
	return kind != nil && kind.huntable
}

animal_is_fish :: proc(job: int) -> bool { return job >= ANIMAL_FISH_FIRST && job <= ANIMAL_FISH_LAST }

// animal_random is the animals' own generator (Park-Miller x16807 like the
// original's 0x48d600, seeded per world).
animal_random :: proc(world: ^Animal_World) -> int {
	if world.random == 0 { world.random = 1 }
	world.random = u32(u64(world.random) * 16807 % 0x7fffffff)
	return int(world.random)
}

// animal_cell_open: the animal may stand on the cell (0x413013..0x41301e).
animal_cell_open :: proc(economy: ^Economy, water: bool, region: u8, x, y: int) -> bool {
	grid := &economy.grid
	if !walk_grid_inside(grid, x, y) { return false }
	if region_at(&economy.regions, x, y) != region { return false }
	i := y * grid.width + x
	if water { return grid.flags[i] & WALK_WATER != 0 }
	return !walk_grid_blocked(grid, x, y)
}

// animal_add creates one animal on a cell; a water animal off a water region's
// water is not created (0x428e92). Returns its index, -1 when dropped.
animal_add :: proc(economy: ^Economy, job, x, y, source: int) -> int {
	world := &economy.animals
	kind := animal_type(world, job)
	if kind == nil { world.counts.dropped += 1; return -1 }
	region := region_at(&economy.regions, x, y)
	if kind.water {
		grid := &economy.grid
		if !region_is_water(&economy.regions, region) || !walk_grid_inside(grid, x, y) || grid.flags[y * grid.width + x] & WALK_WATER == 0 {
			world.counts.dropped += 1
			return -1
		}
	}
	append(&world.animals, Animal{job = job, x = x, y = y, to_x = x, to_y = y, anchor_x = x, anchor_y = y, region = region, source = source})
	if kind.huntable { region_count_huntable(&economy.regions, region, 1) }
	kind.alive += 1
	world.counts.placed += 1
	return len(world.animals) - 1
}

// begin_animals places every SetCreature's n animals (0x435b91 → 0x41102b).
begin_animals :: proc(economy: ^Economy, types: []Animal_Type, spawns: []Animal_Spawn, allocator := context.allocator) {
	world := &economy.animals
	world.animals = make([dynamic]Animal, allocator)
	world.types = make([]Animal_Type, len(types), allocator)
	copy(world.types, types)
	world.random = 0x1d872b41
	for spawn in spawns {
		for _ in 0 ..< max(spawn.count, 1) {
			if animal_add(economy, spawn.job, spawn.x, spawn.y, spawn.source) >= 0 { world.types[spawn.job].placed += 1 }
		}
	}
}

// animal_remove takes an animal off the map; a huntable one leaves its region's
// count (0x411289).
animal_remove :: proc(economy: ^Economy, index: int) {
	world := &economy.animals
	if index < 0 || index >= len(world.animals) { return }
	animal := &world.animals[index]
	if animal.state == .Gone { return }
	if animal_huntable(world, animal) { region_count_huntable(&economy.regions, animal.region, -1) }
	if kind := animal_type(world, animal.job); kind != nil { kind.alive -= 1 }
	animal.state = .Gone
	animal.to_x, animal.to_y = animal.x, animal.y
	animal.step = 0
	world.counts.removed += 1
}

// animal_stop ends a step at the nearer cell (as walker_stop).
@(private = "file")
animal_stop :: proc(animal: ^Animal) {
	if animal.state == .Walking && animal.step_time > 0 && animal.step >= animal.step_time / 2 {
		animal.x, animal.y = animal.to_x, animal.to_y
	}
	animal.to_x, animal.to_y = animal.x, animal.y
	animal.step = 0
	animal.steps_left = 0
}

// animal_freeze stops an animal and makes it stand for `ticks` (0x4130ce: a
// hunter's or a shepherd's target, 20 units = 240 ticks).
animal_freeze :: proc(economy: ^Economy, index, ticks: int) {
	world := &economy.animals
	if index < 0 || index >= len(world.animals) { return }
	animal := &world.animals[index]
	if animal.state == .Gone { return }
	animal_stop(animal)
	animal.state = .Frozen
	animal.timer = original_ticks_to_seconds(f64(ticks))
}

// animal_work makes it play a work animation for `seconds` (the sheep's
// Sheep_Work while it is shorn).
animal_work :: proc(economy: ^Economy, index: int, seconds: f64) {
	world := &economy.animals
	if index < 0 || index >= len(world.animals) { return }
	animal := &world.animals[index]
	if animal.state == .Gone { return }
	animal_stop(animal)
	animal.state = .Working
	animal.timer = seconds
}

// animal_set_job changes its type (sheared, regrown, a fish level less).
animal_set_job :: proc(economy: ^Economy, index, job: int) {
	animal := &economy.animals.animals[index]
	if animal.job == job { return }
	if old := animal_type(&economy.animals, animal.job); old != nil && animal.state != .Gone { old.alive -= 1 }
	animal.job = job
	if new := animal_type(&economy.animals, job); new != nil && animal.state != .Gone { new.alive += 1 }
	animal.changed = true
}

// animal_decide is one idle decision (0x4119ed).
@(private = "file")
animal_decide :: proc(economy: ^Economy, index: int) {
	world := &economy.animals
	config := &economy.config.trades
	animal := &world.animals[index]
	r := animal_random(world)
	if config.animal_stand_one_in > 0 && r % config.animal_stand_one_in == 0 {
		units := (r & config.animal_stand_units_mask) + 1
		animal.state = .Standing
		animal.timer += original_ticks_to_seconds(f64(units * config.animal_stand_unit_ticks))
		if animal.job == ANIMAL_SHEEP_NUDE && config.sheep_regrow_one_in > 0 && r % config.sheep_regrow_one_in == 0 {
			animal_set_job(economy, index, ANIMAL_SHEEP)
			world.counts.regrown += 1
		}
		return
	}
	kind := animal_type(world, animal.job)
	water := kind != nil && kind.water
	steps: [6]int
	open := 0
	for d in 0 ..< 6 {
		x, y := animal.x, animal.y
		for steps[d] < config.animal_wander_steps {
			x, y = hex_step(x, y, d)
			if !animal_cell_open(economy, water, animal.region, x, y) { break }
			if cell_steps(x, y, animal.anchor_x, animal.anchor_y) > config.animal_anchor_range { break }
			steps[d] += 1
		}
		if steps[d] > 0 { open += 1 }
	}
	if open == 0 {
		// One of a breeding species' last animals (animal_hunt_kept) moves to
		// the nearest open cell of its region instead, which becomes its home:
		// deleted, the species died out for good though hunters spared it [O:
		// verification autoplays, f_001 seed 1, the last two snow rabbits went
		// at once at minute 57 with no kill, a building beside them]; left
		// standing, it could neither move nor breed. Our rule, with breeding
		// (docs/PRODUCTION.md).
		if animal_hunt_kept(economy, animal) && animal_refuge(economy, animal, water) {
			animal.state = .Standing
			animal.timer += original_ticks_to_seconds(f64(config.animal_stand_unit_ticks))
			return
		}
		// No step anywhere: deleted without a corpse (0x411a5e).
		animal_remove(economy, index)
		return
	}
	pick := animal_random(world) % open
	for d in 0 ..< 6 {
		if steps[d] == 0 { continue }
		if pick == 0 { animal.direction = d; animal.steps_left = steps[d]; break }
		pick -= 1
	}
	if kind == nil || kind.step_seconds <= 0 {
		// It cannot walk (no walk speed): it stands a unit instead [I].
		animal.steps_left = 0
		animal.state = .Standing
		animal.timer += original_ticks_to_seconds(f64(config.animal_stand_unit_ticks))
		return
	}
	animal.state = .Walking
	animal.step_time = kind.step_seconds
	animal.to_x, animal.to_y = hex_step(animal.x, animal.y, animal.direction)
	// The step starts with what is left of the last request.
	animal.step = f32(max(-animal.timer, 0))
	animal.timer = 0
}

// update_animal runs one animal for `seconds`.
update_animal :: proc(economy: ^Economy, index: int, seconds: f64) {
	world := &economy.animals
	animal := &world.animals[index]
	animal.changed = false
	if animal.state == .Gone { return }
	remaining := seconds
	// A decision follows at once when a request ends; a few per step at most.
	for _ in 0 ..< 4 {
		animal = &world.animals[index]
		switch animal.state {
		case .Gone:
			return
		case .Standing, .Frozen, .Working:
			animal.timer -= remaining
			remaining = 0
			if animal.timer > 0 { return }
			animal.state = .Deciding
		case .Walking:
			animal.step += f32(remaining)
			animal.walk_clock += f32(remaining)
			remaining = 0
			if animal.step < animal.step_time { return }
			left := animal.step - animal.step_time
			animal.x, animal.y = animal.to_x, animal.to_y
			animal.step = 0
			animal.steps_left -= 1
			if animal.steps_left > 0 {
				animal.to_x, animal.to_y = hex_step(animal.x, animal.y, animal.direction)
				animal.step = left
				continue
			}
			animal.walk_clock = 0
			animal.state = .Deciding
			animal.timer = -f64(left)
		case .Deciding:
			if animal.timer > 0 { animal.timer = 0 }
			animal_decide(economy, index)
			if animal.state == .Deciding { return }
			if animal.state == .Standing && animal.timer > 0 { return }
		}
	}
}

// update_animals runs every animal, then the breeding's clock (ours, the
// user's rule; economy_animal_breeding.odin), then the rabbit respawn's clock.
update_animals :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, seconds: f64) {
	world := &economy.animals
	for i in 0 ..< len(world.animals) { update_animal(economy, i, seconds) }
	breed := original_ticks_to_seconds(f64(economy.config.trades.animal_breed_ticks))
	if breed > 0 {
		world.breed_clock += seconds
		for world.breed_clock >= breed - 1e-9 {
			world.breed_clock -= breed
			animals_breed(economy)
		}
	}
	period := original_ticks_to_seconds(f64(economy.config.trades.rabbit_respawn_ticks))
	if period <= 0 { return }
	world.respawn_clock += seconds
	for world.respawn_clock >= period - 1e-9 {
		world.respawn_clock -= period
		animals_respawn_rabbits(economy, session, houses)
	}
}

// animal_at is the first animal standing on a cell that passes `want` (-1).
// ANIMAL_REFUGE_RANGE: how far a kept animal with no step looks for an open
// cell (animal_refuge). Ours, guessed (docs/TO_MEASURE.md).
ANIMAL_REFUGE_RANGE :: 12

// animal_refuge moves a boxed-in animal to the nearest open cell of its
// region with no animal on it, within ANIMAL_REFUGE_RANGE, and makes it its
// anchor. False when there is none.
@(private = "file")
animal_refuge :: proc(economy: ^Economy, animal: ^Animal, water: bool) -> bool {
	for r in 1 ..= ANIMAL_REFUGE_RANGE {
		for i in 0 ..< 6 * r {
			x, y := hex_ring_cell(animal.x, animal.y, r, i)
			if !animal_cell_open(economy, water, animal.region, x, y) || animal_at(economy, x, y, false) >= 0 { continue }
			animal_stop(animal)
			animal.x, animal.y, animal.to_x, animal.to_y = x, y, x, y
			animal.anchor_x, animal.anchor_y = x, y
			animal.changed = true
			return true
		}
	}
	return false
}

animal_at :: proc(economy: ^Economy, x, y: int, huntable_only: bool, job := -1) -> int {
	world := &economy.animals
	for &animal, i in world.animals {
		if animal.state == .Gone { continue }
		ax, ay := animal_cell(&animal)
		if ax != x || ay != y { continue }
		if huntable_only && !animal_huntable(world, &animal) { continue }
		if job >= 0 && animal.job != job { continue }
		return i
	}
	return -1
}

// animal_cell is the cell an animal counts as standing on: the one it steps
// from until half way, then the next.
animal_cell :: proc(animal: ^Animal) -> (int, int) {
	if animal.state == .Walking && animal.step_time > 0 && animal.step >= animal.step_time / 2 { return animal.to_x, animal.to_y }
	return animal.x, animal.y
}

// animal_kill is a hunter's kill (0x411203(animal, 1)): the animal goes and its
// `Corpse` is placed on its cell when the cell holds no element, or one with
// FlagSet 2 [I: a cell with another element gets no corpse].
animal_kill :: proc(economy: ^Economy, landscape: ^Landscape_Set, index: int) -> (corpse_placement: int) {
	world := &economy.animals
	corpse_placement = -1
	if index < 0 || index >= len(world.animals) || world.animals[index].state == .Gone { return }
	animal := &world.animals[index]
	x, y := animal_cell(animal)
	kind := animal_type(world, animal.job)
	animal_remove(economy, index)
	world.counts.kills += 1
	if kind == nil || kind.corpse < 0 { return }
	field := &economy.resources
	live, _ := resource_at(field, x, y)
	if live >= 0 {
		element := int(field.element[live])
		if landscape == nil || element >= len(landscape.elements) || landscape.elements[element].flag_set & LANDSCAPE_FLAG_REPLACEABLE == 0 { return }
	}
	return economy_place_element(economy, x, y, kind.corpse)
}

// animals_catch_fish is a catch in a water body (Angle event 129, 0x45b405): the
// first fish of the region in row order (0x42274a); a `fish 01` is removed, a
// `fish 0n` becomes `fish 0(n-1)`. false when the water holds none.
animals_catch_fish :: proc(economy: ^Economy, region: u8) -> bool {
	world := &economy.animals
	best, best_key := -1, max(int)
	for &animal, i in world.animals {
		if animal.state == .Gone || !animal_is_fish(animal.job) || animal.region != region { continue }
		x, y := animal_cell(&animal)
		key := y * economy.grid.width + x
		if key < best_key { best, best_key = i, key }
	}
	if best < 0 { return false }
	world.counts.catches += 1
	if world.animals[best].job == ANIMAL_FISH_FIRST {
		animal_remove(economy, best)
	} else {
		animal_set_job(economy, best, world.animals[best].job - 1)
	}
	return true
}

// animals_respawn_rabbits is one pass of the rabbit spawner (0x41802a).
animals_respawn_rabbits :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set) {
	if session == nil || houses == nil || animal_type(&economy.animals, ANIMAL_RABBIT) == nil { return }
	per_player: [MAX_JOB_PLAYERS]int
	for &place, i in session.workplaces {
		if place.destroyed || place.house < 0 || place.house >= len(houses.houses) { continue }
		if !entry_name_equal(house_logic_name(houses, place.house), RABBIT_TENT_HOUSE) { continue }
		// Only a tent with its hunter [I: inhabitant flag bit 3 read as the
		// employed worker].
		if place.workers <= 0 { continue }
		player := clamp(place.player, 0, MAX_JOB_PLAYERS - 1)
		if per_player[player] >= economy.config.trades.rabbit_respawn_tents { continue }
		per_player[player] += 1
		if rabbit_probe_finds_game(economy, place.x, place.y) { continue }
		x, y := place.x, place.y
		for _ in 0 ..< economy.config.trades.rabbit_respawn_near - 1 { x, y = hex_step(x, y, 4) }
		for _ in economy.config.trades.rabbit_respawn_near ..= economy.config.trades.rabbit_respawn_far {
			x, y = hex_step(x, y, 4)
			grid := &economy.grid
			// Only the object flag (bit 0) is read; creatures do not block (0x4563d3
			// with a null creature, 0x41dbf6).
			if !walk_grid_inside(grid, x, y) || grid.covers[y * grid.width + x] > 0 { continue }
			if animal_add(economy, ANIMAL_RABBIT, x, y, -1) >= 0 { economy.animals.counts.spawned += 1 }
			break
		}
	}
}

// rabbit_probe_finds_game walks the spawner's probe round a tent: 9 rounds, each
// one step north-west and then r steps in direction r (none for 6..8), testing
// each cell reached for a huntable animal or a cadaver piece (0x455f48) [V
// walk; I: a cell is tested after every step].
rabbit_probe_finds_game :: proc(economy: ^Economy, x, y: int) -> bool {
	cx, cy := x, y
	for round in 0 ..< RABBIT_PROBE_ROUNDS {
		cx, cy = hex_step(cx, cy, 4)
		if hunt_cell_has_game(economy, cx, cy) { return true }
		for _ in 0 ..< round {
			if round < 6 { cx, cy = hex_step(cx, cy, round) }
			if hunt_cell_has_game(economy, cx, cy) { return true }
		}
	}
	return false
}

// hunt_cell_has_game: a cadaver piece lies on the cell, or a huntable animal
// stands there (0x455f48).
hunt_cell_has_game :: proc(economy: ^Economy, x, y: int) -> bool {
	if hunt_cadaver_at(economy, x, y) >= 0 { return true }
	return animal_at(economy, x, y, true) >= 0
}

// hunt_cadaver_at is the placement of a cadaver piece (Mode 31, lying as
// Cadaver) on the cell, -1 for none.
hunt_cadaver_at :: proc(economy: ^Economy, x, y: int) -> int {
	field := &economy.resources
	if x < 0 || y < 0 || x >= field.width || y >= field.height || len(field.cell_head) == 0 { return -1 }
	for p := field.cell_head[y * field.width + x]; p >= 0; p = field.cell_next[p] {
		element := field.element[p]
		if element >= 0 && int(field.lies_as[element]) == GOOD_CADAVER { return int(p) }
	}
	return -1
}
