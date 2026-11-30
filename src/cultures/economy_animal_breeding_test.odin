package cultures

import "core:testing"

// Wild animal breeding (economy_animal_breeding.odin): the rules, on the trades
// fixture (rabbit 180 is the land game, sheep 185 a land animal that is not
// game, fish 186 water game). No hunter: the house is a residence.

// build_breeding_fixture builds the world with `spawns`; the animals stand on
// every decision so they hold their cells, and the map ceiling is lifted
// unless a test sets it.
@(private = "file")
build_breeding_fixture :: proc(f: ^Trades_Fixture, spawns: []Animal_Spawn) -> bool {
	lines := trades_mission("residence_tent", 0)
	if !build_trades_fixture(f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}) { return false }
	trades := &f.economy.config.trades
	trades.animal_stand_one_in = 1
	trades.animal_breed_map_percent = 10000
	return true
}

@(test)
breeding_is_on_by_default_with_the_guessed_values :: proc(t: ^testing.T) {
	defaults := trades_default_config()
	testing.expect_value(t, defaults.animal_breed_ticks, 7200)
	testing.expect_value(t, defaults.animal_breed_keep, 2)
	testing.expect_value(t, defaults.animal_breed_mate_range, 12)
	testing.expect_value(t, defaults.animal_breed_density_range, 8)
	testing.expect_value(t, defaults.animal_breed_density_cap, 6)
	testing.expect_value(t, defaults.animal_breed_map_percent, 100)
}

@(test)
a_pair_has_one_young_on_a_free_cell_next_to_it_after_the_interval :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	mx, my := hex_step(30, 30, 0)
	spawns := []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 7}, {job = ANIMAL_RABBIT, x = mx, y = my, count = 1, source = 8}}
	testing.expect(t, build_breeding_fixture(&f, spawns))
	economy := &f.economy
	world := &economy.animals
	// A pass every 360 ticks (29.88 s).
	economy.config.trades.animal_breed_ticks = 360
	run_trades(&f, 29.8)
	testing.expect_value(t, world.counts.born, 0)
	testing.expect_value(t, len(world.animals), 2)
	run_trades(&f, 0.2)
	// One young for the pair, not one for each parent.
	testing.expect_value(t, world.counts.born, 1)
	testing.expect_value(t, len(world.animals), 3)
	young := world.animals[2]
	testing.expect_value(t, young.job, ANIMAL_RABBIT)
	testing.expect(t, young.state != .Gone)
	testing.expect_value(t, young.source, -1)
	parent := &world.animals[0]
	px, py := animal_cell(parent)
	testing.expect_value(t, cell_steps(young.x, young.y, px, py), 1)
	testing.expect(t, young.x != mx || young.y != my)
	testing.expect(t, animal_cell_open(economy, false, parent.region, young.x, young.y))
	testing.expect_value(t, young.region, parent.region)
	// It wanders its parent's home range.
	testing.expect_value(t, [2]int{young.anchor_x, young.anchor_y}, [2]int{parent.anchor_x, parent.anchor_y})
	// The hunter tents' rabbit count is not touched.
	testing.expect_value(t, world.counts.spawned, 0)
}

@(test)
the_young_lands_only_on_the_free_neighbouring_cell :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	// The mate on neighbour 0, sheep on 1..4: only neighbour 5 is free.
	spawns: [6]Animal_Spawn
	spawns[0] = {job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 0}
	for d in 0 ..< 5 {
		x, y := hex_step(30, 30, d)
		spawns[d + 1] = {job = d == 0 ? ANIMAL_RABBIT : ANIMAL_SHEEP, x = x, y = y, count = 1, source = d + 1}
	}
	testing.expect(t, build_breeding_fixture(&f, spawns[:]))
	world := &f.economy.animals
	testing.expect_value(t, animals_breed(&f.economy), 1)
	fx, fy := hex_step(30, 30, 5)
	testing.expect_value(t, [2]int{world.animals[6].x, world.animals[6].y}, [2]int{fx, fy})
	// Every neighbour of the first rabbit taken (sheep on 1..5).
	g: Trades_Fixture
	defer destroy_trades_fixture(&g)
	full: [7]Animal_Spawn
	full[0] = {job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 0}
	for d in 0 ..< 6 {
		x, y := hex_step(30, 30, d)
		full[d + 1] = {job = d == 0 ? ANIMAL_RABBIT : ANIMAL_SHEEP, x = x, y = y, count = 1, source = d + 1}
	}
	testing.expect(t, build_breeding_fixture(&g, full[:]))
	gw := &g.economy.animals
	// The first rabbit has every neighbour taken: it has no young. Its mate
	// (index 1) pairs with it in turn and has free neighbours: the one young
	// lands next to the mate, on none of the taken cells.
	testing.expect_value(t, animals_breed(&g.economy), 1)
	testing.expect_value(t, len(gw.animals), 8)
	young := gw.animals[7]
	testing.expect_value(t, cell_steps(young.x, young.y, full[1].x, full[1].y), 1)
	for s in full { testing.expect(t, young.x != s.x || young.y != s.y) }
}

@(test)
the_young_lands_only_on_open_ground :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	// The mate on neighbour 0, bushes (BaseArea) on 1..4: only neighbour 5 is
	// open ground.
	bushes: [4]Trades_Placement
	for d in 1 ..< 5 {
		x, y := hex_step(30, 30, d)
		bushes[d - 1] = {x, y, "bush"}
	}
	mx, my := hex_step(30, 30, 0)
	spawns := []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 0}, {job = ANIMAL_RABBIT, x = mx, y = my, count = 1, source = 1}}
	lines := trades_mission("residence_tent", 0)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, placements = bushes[:], spawns = spawns}))
	f.economy.config.trades.animal_breed_map_percent = 10000
	for b in bushes { testing.expect(t, walk_grid_blocked(&f.economy.grid, b.x, b.y)) }
	testing.expect_value(t, animals_breed(&f.economy), 1)
	fx, fy := hex_step(30, 30, 5)
	world := &f.economy.animals
	testing.expect_value(t, [2]int{world.animals[2].x, world.animals[2].y}, [2]int{fx, fy})
}

@(test)
a_mate_across_water_does_not_count :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	// A water column two cells wide splits the land into two regions.
	water := make([dynamic][2]int, context.temp_allocator)
	for y in 0 ..< 50 { append(&water, [2]int{25, y}, [2]int{26, y}) }
	spawns := []Animal_Spawn{{job = ANIMAL_RABBIT, x = 24, y = 30, count = 1, source = 0}, {job = ANIMAL_RABBIT, x = 27, y = 30, count = 1, source = 1}}
	lines := trades_mission("residence_tent", 0)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, water_cells = water[:], spawns = spawns}))
	f.economy.config.trades.animal_breed_map_percent = 10000
	world := &f.economy.animals
	testing.expect(t, world.animals[0].region != world.animals[1].region)
	testing.expect(t, cell_steps(24, 30, 27, 30) <= f.economy.config.trades.animal_breed_mate_range)
	testing.expect_value(t, animals_breed(&f.economy), 0)
}

@(test)
a_lone_animal_or_one_without_a_mate_in_range_does_not_breed :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	testing.expect(t, build_breeding_fixture(&f, []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 0}}))
	for _ in 0 ..< 5 { testing.expect_value(t, animals_breed(&f.economy), 0) }
	testing.expect_value(t, len(f.economy.animals.animals), 1)
	// Two rabbits farther apart than the mate range.
	g: Trades_Fixture
	defer destroy_trades_fixture(&g)
	far := []Animal_Spawn{{job = ANIMAL_RABBIT, x = 20, y = 30, count = 1, source = 0}, {job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 1}}
	testing.expect(t, build_breeding_fixture(&g, far))
	g.economy.config.trades.animal_breed_mate_range = 4
	testing.expect(t, cell_steps(20, 30, 30, 30) > g.economy.config.trades.animal_breed_mate_range)
	testing.expect_value(t, animals_breed(&g.economy), 0)
	// Within the range they breed.
	g.economy.config.trades.animal_breed_mate_range = 10
	testing.expect_value(t, animals_breed(&g.economy), 1)
	// A rabbit next to a sheep has no mate.
	h: Trades_Fixture
	defer destroy_trades_fixture(&h)
	sx, sy := hex_step(30, 30, 0)
	mixed := []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 1, source = 0}, {job = ANIMAL_SHEEP, x = sx, y = sy, count = 1, source = 1}}
	testing.expect(t, build_breeding_fixture(&h, mixed))
	testing.expect_value(t, animals_breed(&h.economy), 0)
}

@(test)
only_land_game_breeds :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	water := [][2]int{{10, 10}, {11, 10}, {12, 10}, {10, 11}, {11, 11}, {12, 11}, {10, 12}, {11, 12}, {12, 12}}
	lines := trades_mission("residence_tent", 0)
	spawns := []Animal_Spawn{
		{job = ANIMAL_SHEEP, x = 30, y = 30, count = 2, source = 0},
		{job = ANIMAL_SHEEP_NUDE, x = 30, y = 40, count = 2, source = 1},
		{job = ANIMAL_FISH_FIRST, x = 11, y = 11, count = 2, source = 2},
	}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, water_cells = water, spawns = spawns}))
	f.economy.config.trades.animal_breed_map_percent = 10000
	world := &f.economy.animals
	testing.expect(t, animal_breeds(world, ANIMAL_RABBIT))
	testing.expect(t, !animal_breeds(world, ANIMAL_SHEEP))
	testing.expect(t, !animal_breeds(world, ANIMAL_SHEEP_NUDE))
	testing.expect(t, !animal_breeds(world, ANIMAL_FISH_FIRST))
	before := len(world.animals)
	testing.expect_value(t, animals_breed(&f.economy), 0)
	testing.expect_value(t, len(world.animals), before)
}

@(test)
no_young_at_or_over_the_density_cap :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	// Six on one cell: the cap (6) is reached.
	testing.expect(t, build_breeding_fixture(&f, []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 6, source = 0}}))
	testing.expect_value(t, f.economy.config.trades.animal_breed_density_cap, 6)
	testing.expect_value(t, animals_breed(&f.economy), 0)
	// Five: the first pair has one young, which brings the count to the cap, so
	// no one else breeds in the pass, nor in the next.
	g: Trades_Fixture
	defer destroy_trades_fixture(&g)
	testing.expect(t, build_breeding_fixture(&g, []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 5, source = 0}}))
	testing.expect_value(t, animals_breed(&g.economy), 1)
	testing.expect_value(t, animals_breed(&g.economy), 0)
	near := 0
	for &animal in g.economy.animals.animals {
		x, y := animal_cell(&animal)
		if animal.state != .Gone && cell_steps(x, y, 30, 30) <= g.economy.config.trades.animal_breed_density_range { near += 1 }
	}
	testing.expect_value(t, near, 6)
	// Animals of another species do not count toward a rabbit's density.
	h: Trades_Fixture
	defer destroy_trades_fixture(&h)
	mixed := []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 2, source = 0}, {job = ANIMAL_SHEEP, x = 32, y = 30, count = 6, source = 1}}
	testing.expect(t, build_breeding_fixture(&h, mixed))
	testing.expect_value(t, animals_breed(&h.economy), 1)
}

@(test)
no_young_while_the_species_is_at_its_map_ceiling :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	testing.expect(t, build_breeding_fixture(&f, []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 2, source = 0}}))
	world := &f.economy.animals
	testing.expect_value(t, world.types[ANIMAL_RABBIT].placed, 2)
	// 100 % of the 2 placed: both alive, no young.
	f.economy.config.trades.animal_breed_map_percent = 100
	testing.expect_value(t, animals_breed(&f.economy), 0)
	// With 150 % (3) one young, then the ceiling holds.
	f.economy.config.trades.animal_breed_map_percent = 150
	testing.expect_value(t, animals_breed(&f.economy), 1)
	testing.expect_value(t, animals_breed(&f.economy), 0)
	// Back at 100 %, one of the three gone: still 2 alive, the ceiling.
	f.economy.config.trades.animal_breed_map_percent = 100
	animal_remove(&f.economy, 2)
	testing.expect_value(t, animals_breed(&f.economy), 0)
	// Two gone: one alive, but it is alone: a species down to one never
	// comes back.
	animal_remove(&f.economy, 1)
	testing.expect_value(t, animals_breed(&f.economy), 0)
}

@(test)
no_breeding_when_the_interval_is_zero :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	testing.expect(t, build_breeding_fixture(&f, []Animal_Spawn{{job = ANIMAL_RABBIT, x = 30, y = 30, count = 2, source = 0}}))
	f.economy.config.trades.animal_breed_ticks = 0
	run_trades(&f, 120)
	testing.expect_value(t, f.economy.animals.counts.born, 0)
	testing.expect_value(t, len(f.economy.animals.animals), 2)
	// The rabbit spawner's clock does not gate it: breeding on, spawner off.
	f.economy.config.trades.animal_breed_ticks = 360
	f.economy.config.trades.rabbit_respawn_ticks = 0
	run_trades(&f, 30)
	testing.expect_value(t, f.economy.animals.counts.born, 1)
}

@(test)
breeding_gives_the_same_animals_for_the_same_start :: proc(t: ^testing.T) {
	spawns := []Animal_Spawn{
		{job = ANIMAL_RABBIT, x = 25, y = 25, count = 3, source = 0},
		{job = ANIMAL_RABBIT, x = 28, y = 27, count = 2, source = 1},
		{job = ANIMAL_RABBIT, x = 35, y = 32, count = 2, source = 2},
	}
	run :: proc(t: ^testing.T, f: ^Trades_Fixture, spawns: []Animal_Spawn) {
		testing.expect(t, build_breeding_fixture(f, spawns))
		// They wander too, sharing the animals' generator with the breeding.
		f.economy.config.trades.animal_stand_one_in = 3
		f.economy.config.trades.animal_breed_ticks = 360
		run_trades(f, 100)
	}
	a, b: Trades_Fixture
	defer destroy_trades_fixture(&a)
	defer destroy_trades_fixture(&b)
	run(t, &a, spawns)
	run(t, &b, spawns)
	testing.expect(t, a.economy.animals.counts.born > 0)
	testing.expect_value(t, a.economy.animals.counts.born, b.economy.animals.counts.born)
	testing.expect_value(t, len(a.economy.animals.animals), len(b.economy.animals.animals))
	if len(a.economy.animals.animals) != len(b.economy.animals.animals) { return }
	for animal, i in a.economy.animals.animals {
		other := b.economy.animals.animals[i]
		testing.expect_value(t, [5]int{animal.job, animal.x, animal.y, animal.anchor_x, int(animal.state)}, [5]int{other.job, other.x, other.y, other.anchor_x, int(other.state)})
	}
	testing.expect_value(t, a.economy.animals.random, b.economy.animals.random)
}
