package cultures

// Wild animal breeding: our rule, not the original's. The original has no
// animal reproduction at all (research/production/animal_trades.md 2.4-2.5:
// 0x41102b, create creature, has no breeding caller; only the hunter tents'
// rabbit spawner brings game back, and that is off in this game). The user
// asked for it [O: the user: "create a system of wild animal reproduction"],
// so that hunted game is not gone for good over a long game. Every value is
// guessed [A] (config/economy.yaml `animals: breed_*`, docs/TO_MEASURE.md).
//
// Every `breed_ticks` (0 turns it off) one breeding pass runs over the animals
// in index order. An animal breeds when all of these hold:
//
// - it is wild game: its type has `AnimalHuntable` and walks on land. That is
//   the rabbits, snow rabbits, the boar, both bears and the bison. Fish (a fish
//   creature is a stock level 01..05, not a head), sheep and the mule (herded,
//   not huntable) and the butterflies and mosquitoes (scenery) do not breed;
// - its species (same MasterJob) has fewer animals alive on the map than
//   `breed_map_percent` % of what the mission placed;
// - another animal of its species, in its region and not yet paired in this
//   pass, stands within `breed_mate_range` steps;
// - fewer than `breed_density_cap` animals of its species (itself included)
//   stand within `breed_density_range` steps;
// - a cell next to it is free: in its region, open land, no animal on it.
//
// The pair then has one young on one of the free neighbouring cells, drawn
// evenly with the animals' own generator; both parents are done for the pass,
// and the young counts toward the density and the map count at once but breeds
// from the next pass on. The young takes its parent's anchor, so it wanders the
// same home range. A species down to one animal (or none) on the map, or with
// its last two in different regions, never comes back.

// animal_breeds: the species is wild game that breeds (land, huntable).
animal_breeds :: proc(world: ^Animal_World, job: int) -> bool {
	kind := animal_type(world, job)
	return kind != nil && kind.huntable && !kind.water
}

// animal_hunt_kept: the animal's species breeds and has `breed_keep` or fewer
// alive on the map, so no hunter takes it (it is no target, a hunter on his
// way to it searches again, a blow at it kills nothing) and the computer
// players do not count it as game. Without it hunters took the last animals
// of a species between two breeding passes and it never came back [O:
// verification runs f_001/f_010 seeds 1-3: snow rabbits 15 to 0 and 11 to 0,
// ice bears 7 to 1 and 3 to 0, with breeding on]. Our rule [A].
animal_hunt_kept :: proc(economy: ^Economy, animal: ^Animal) -> bool {
	keep := economy.config.trades.animal_breed_keep
	if keep <= 0 || economy.config.trades.animal_breed_ticks <= 0 { return false }
	world := &economy.animals
	if !animal_breeds(world, animal.job) { return false }
	return world.types[animal.job].alive <= keep
}

// animals_breed is one breeding pass. Returns the young born.
animals_breed :: proc(economy: ^Economy) -> int {
	world := &economy.animals
	config := &economy.config.trades
	n := len(world.animals)
	if n < 2 { return 0 }
	alive := make([]int, len(world.types), context.temp_allocator)
	for &animal in world.animals {
		if animal.state != .Gone && animal.job >= 0 && animal.job < len(alive) { alive[animal.job] += 1 }
	}
	paired := make([]bool, n, context.temp_allocator)
	born := 0
	for i in 0 ..< n {
		parent := world.animals[i]
		if paired[i] || parent.state == .Gone || !animal_breeds(world, parent.job) { continue }
		if alive[parent.job] * 100 >= world.types[parent.job].placed * config.animal_breed_map_percent { continue }
		px, py := animal_cell(&parent)
		mate, near := -1, 0
		// The young born earlier in this pass count toward the density.
		for j in 0 ..< len(world.animals) {
			other := &world.animals[j]
			if other.state == .Gone || other.job != parent.job || other.region != parent.region { continue }
			ox, oy := animal_cell(other)
			d := cell_steps(px, py, ox, oy)
			if d <= config.animal_breed_density_range { near += 1 }
			if mate < 0 && j != i && j < n && !paired[j] && d <= config.animal_breed_mate_range { mate = j }
		}
		if mate < 0 || near >= config.animal_breed_density_cap { continue }
		free: [6]int
		count := 0
		for d in 0 ..< 6 {
			x, y := hex_step(px, py, d)
			if !animal_cell_open(economy, false, parent.region, x, y) || animal_at(economy, x, y, false) >= 0 { continue }
			free[count] = d
			count += 1
		}
		if count == 0 { continue }
		x, y := hex_step(px, py, free[animal_random(world) % count])
		young := animal_add(economy, parent.job, x, y, -1)
		if young < 0 { continue }
		world.animals[young].anchor_x, world.animals[young].anchor_y = parent.anchor_x, parent.anchor_y
		paired[i], paired[mate] = true, true
		alive[parent.job] += 1
		world.counts.born += 1
		born += 1
	}
	return born
}
