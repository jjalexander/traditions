package cultures

import "core:fmt"
import "core:testing"

// Animals, the animal trades, wells, growth and sowing on a small world
// (economy_animals.odin, economy_hunting.odin, economy_wells.odin,
// economy_ground.odin, resources.odin).

trades_creature_lines :: proc() -> []Cif_Line {
	@(static) lines := [?]Cif_Line{
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"civilian\""}, {kind = 2, text = "MasterJob 0"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"hunter_trainee\""}, {kind = 2, text = "MasterJob 56"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 100"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"fisher_trainee\""}, {kind = 2, text = "MasterJob 54"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 100"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"shepherd_trainee\""}, {kind = 2, text = "MasterJob 63"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 100"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"farmer_trainee\""}, {kind = 2, text = "MasterJob 58"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 30"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"rabbit\""}, {kind = 2, text = "MasterJob 180"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"},
		{kind = 2, text = "WalkOn 128 8"}, {kind = 2, text = "Corpse \"good_cadaver_02\""}, {kind = 2, text = "AnimalHuntable"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"sheep\""}, {kind = 2, text = "MasterJob 185"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"}, {kind = 2, text = "WalkOn 128 8"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"sheepnude\""}, {kind = 2, text = "MasterJob 193"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"}, {kind = 2, text = "WalkOn 128 8"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"fish 01\""}, {kind = 2, text = "MasterJob 186"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"}, {kind = 2, text = "WalkOn 16 2"}, {kind = 2, text = "AnimalHuntable"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"fish 02\""}, {kind = 2, text = "MasterJob 187"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"}, {kind = 2, text = "WalkOn 16 2"}, {kind = 2, text = "AnimalHuntable"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"fish 03\""}, {kind = 2, text = "MasterJob 188"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"}, {kind = 2, text = "WalkOn 16 2"}, {kind = 2, text = "AnimalHuntable"},
	}
	return lines[:]
}

trades_house_lines :: proc() -> []Cif_Line {
	@(static) lines := [?]Cif_Line{
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"residence_tent\""}, {kind = 2, text = "State 1"}, {kind = 2, text = "Stock 0 2 5 0 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"hunter_tent\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "Inhabitant 56"}, {kind = 2, text = "NumberOfWorkers 3"},
		{kind = 2, text = "Stock 1 4 20 1 0 0"}, {kind = 2, text = "Stock 1 2 20 1 0 0"}, {kind = 2, text = "Production 100 25"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"fisher_tent\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "Inhabitant 54"}, {kind = 2, text = "NumberOfWorkers 3"}, {kind = 2, text = "Stock 1 2 20 1 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"shepherd_house\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "Inhabitant 63"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 1 9 20 1 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"farmer_tent\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "Inhabitant 58"}, {kind = 2, text = "NumberOfWorkers 3"}, {kind = 2, text = "Stock 1 6 20 1 0 0"}, {kind = 2, text = "Production 75 17"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"fountain_tent\""}, {kind = 2, text = "State 16 4"}, {kind = 2, text = "Stock 1 8 5 1 0 0"},
	}
	return lines[:]
}

trades_landscape_lines :: proc() -> []Cif_Line {
	@(static) lines := [?]Cif_Line{
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_cadaver_01\""}, {kind = 2, text = "GroupName \"goods\""}, {kind = 2, text = "Mode 31"}, {kind = 2, text = "AddNextLandscape 2 \"good_cadaver_02\" 0"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_cadaver_02\""}, {kind = 2, text = "GroupName \"goods\""}, {kind = 2, text = "Mode 31"}, {kind = 2, text = "AddNextLandscape 2 \"good_cadaver_03\" 0"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_cadaver_03\""}, {kind = 2, text = "GroupName \"goods\""}, {kind = 2, text = "Mode 31"}, {kind = 2, text = "AddNextLandscape 2 \"remove\" 0"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain 01a\""}, {kind = 2, text = "GroupName \"grain\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "Seedling"},
		{kind = 2, text = "WaterNecessity 5"}, {kind = 2, text = "WaterLimit 8"}, {kind = 2, text = "NutritionalNecessity 2"}, {kind = 2, text = "NutritionalLimit 6"}, {kind = 2, text = "AddNextLandscape 1 \"grain 01d\" 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain 01d\""}, {kind = 2, text = "GroupName \"grain\""}, {kind = 2, text = "Mode 22"},
		{kind = 2, text = "WaterNecessity 5"}, {kind = 2, text = "WaterLimit 8"}, {kind = 2, text = "NutritionalNecessity 2"}, {kind = 2, text = "NutritionalLimit 6"}, {kind = 2, text = "AddNextLandscape 4 \"good_grain_01\" 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_grain_01\""}, {kind = 2, text = "GroupName \"goods\""}, {kind = 2, text = "Mode 33"}, {kind = 2, text = "AddNextLandscape 2 \"remove\" 0"},
		// Grass that seeds round itself on ring 2 every visit, its seedling, and
		// a bush whose ExtendedArea blocks growth round it.
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"meadow\""}, {kind = 2, text = "GroupName \"meadow\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "FlagSet 2"},
		{kind = 2, text = "Reproduce"}, {kind = 2, text = "ReproduceData 2 2 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"meadow seed\""}, {kind = 2, text = "GroupName \"meadow\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "Seedling"}, {kind = 2, text = "FlagSet 2"},
		{kind = 2, text = "WaterLimit 15"}, {kind = 2, text = "NutritionalLimit 15"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"bush\""}, {kind = 2, text = "GroupName \"bushes\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "BaseArea 0 0 1"}, {kind = 2, text = "ExtendedArea -1 -1 2"}, {kind = 2, text = "ExtendedArea -1 0 3"}, {kind = 2, text = "ExtendedArea -1 1 2"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"sapling\""}, {kind = 2, text = "GroupName \"saplings\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "AddNextLandscape 1 \"grain 01d\" 4"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"mushroom\""}, {kind = 2, text = "GroupName \"mushroom\""}, {kind = 2, text = "Mode 14"}, {kind = 2, text = "Seedling"}, {kind = 2, text = "Reproduce"},
		{kind = 2, text = "WaterLimit 15"}, {kind = 2, text = "NutritionalLimit 15"},
	}
	return lines[:]
}

trades_good_lines :: proc() -> []Cif_Line {
	@(static) lines := [?]Cif_Line{
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Food\""}, {kind = 2, text = "Type 2"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Pelt\""}, {kind = 2, text = "Type 4"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Grain\""}, {kind = 2, text = "Type 6"}, {kind = 2, text = "Gfx \"good_grain_01\" 1"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Water\""}, {kind = 2, text = "Type 8"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Wool\""}, {kind = 2, text = "Type 9"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Cadaver\""}, {kind = 2, text = "Type 27"}, {kind = 2, text = "Gfx \"good_cadaver_01\" 1"},
	}
	return lines[:]
}

Trades_Fixture :: struct {
	jobs:         Job_Fixture,
	goods_data, mission_data, land_data: [dynamic]u8,
	goods:        Good_Set,
	mission:      Mission_Definition,
	session:      Job_Session,
	economy:      Economy,
	landscape:    Landscape_Set,
	animations:   Animation_Set,
	size:         int,
}

Trades_Setup :: struct {
	size:        int,
	// Every terrain triangle's MaxWater and MaxNutritional.
	water, food: u8,
	// Water cells (the map's ground flags without land).
	water_cells: [][2]int,
	// Landscape placements by element name.
	placements:  []Trades_Placement,
	spawns:      []Animal_Spawn,
}

Trades_Placement :: struct {
	x, y: int,
	name: string,
}

build_trades_fixture :: proc(f: ^Trades_Fixture, mission_lines: []Cif_Line, setup: Trades_Setup) -> bool {
	levels := []Cif_Line{
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 0"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 20"},
	}
	tribes := []Cif_Line{{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 0"}, {kind = 2, text = "AllowedJobs 0 99"}}
	error: Definition_Error
	f.jobs, error = build_job_fixture(trades_creature_lines(), trades_house_lines(), levels, tribes)
	if error != .None { return false }
	f.goods_data = make_cif_text_fixture(trades_good_lines())
	f.goods, error = parse_goods(f.goods_data[:])
	if error != .None { return false }
	f.mission_data = make_cif_text_fixture(mission_lines)
	mission_error: Mission_Error
	f.mission, mission_error = parse_mission(f.mission_data[:])
	if mission_error != .None { return false }
	if begin_job_session(&f.session, &f.mission, &f.jobs.creatures, &f.jobs.houses, f.jobs.level_data[:], f.jobs.tribe_data[:]) != .None { return false }
	begin_economy(&f.economy, &f.session, &f.mission, &f.jobs.houses, &f.goods)
	// The fixture's hunts are the original's: a species' last animals are
	// game (animal_hunt_kept off; its own test turns it on).
	f.economy.config.trades.animal_breed_keep = 0
	f.land_data = make_cif_text_fixture(trades_landscape_lines())
	land_error: Landscape_Error
	f.landscape, land_error = parse_landscape(f.land_data[:])
	if land_error != .None { return false }
	size := setup.size > 0 ? setup.size : 40
	f.size = size
	ground := make([]u8, size * size, context.temp_allocator)
	for &g in ground { g = GROUND_LAND }
	for cell in setup.water_cells { ground[cell[1] * size + cell[0]] = 0 }
	points := (size / 2) * (size / 2)
	patterns := Ground_Patterns{
		water_a = make([]u8, points, context.temp_allocator), water_b = make([]u8, points, context.temp_allocator),
		nutrition_a = make([]u8, points, context.temp_allocator), nutrition_b = make([]u8, points, context.temp_allocator),
	}
	for i in 0 ..< points {
		patterns.water_a[i], patterns.water_b[i] = setup.water, setup.water
		patterns.nutrition_a[i], patterns.nutrition_b[i] = setup.food, setup.food
	}
	names := make([dynamic]int, context.temp_allocator)
	placements := make([dynamic]Landscape_Placement, context.temp_allocator)
	for p in setup.placements {
		element, found := find_landscape(&f.landscape, p.name)
		if !found { return false }
		append(&names, element)
		append(&placements, Landscape_Placement{x = u16(p.x), y = u16(p.y), name_id = u16(len(names) - 1)})
	}
	cells := make([][2]int, len(f.session.settlers), context.temp_allocator)
	speeds := make([]f32, len(f.session.settlers), context.temp_allocator)
	for settler, i in f.session.settlers { cells[i] = {settler.x, settler.y}; speeds[i] = 0.5 }
	types := make([]Animal_Type, MAX_JOB_NUMBER + 1, context.temp_allocator)
	for &creature in f.jobs.creatures.types {
		if creature.master_type & MASTER_TYPE_ANIMAL == 0 { continue }
		kind := Animal_Type{known = true, huntable = creature.huntable, water = creature.walk_on & 2 != 0, corpse = -1, step_seconds = 0.5}
		if element, found := find_landscape(&f.landscape, creature.corpse); found && creature.corpse != "" { kind.corpse = element }
		types[creature.master_job] = kind
	}
	timings := build_job_timings(&f.jobs.creatures, &f.animations, context.temp_allocator)
	begin_economy_world(&f.economy, &f.session, &f.jobs.houses, &f.goods, Economy_World{
		width = size, height = size, ground = ground, landscape = &f.landscape,
		placements = placements[:], element_for_name = names[:], cells = cells, speeds = speeds,
		timings = timings, ground_patterns = patterns, animal_types = types, animal_spawns = setup.spawns,
	})
	return true
}

destroy_trades_fixture :: proc(f: ^Trades_Fixture) {
	destroy_economy(&f.economy)
	destroy_job_session(&f.session)
	destroy_mission(&f.mission)
	destroy_good_set(&f.goods)
	destroy_landscape_set(&f.landscape)
	destroy_job_fixture(&f.jobs)
	delete(f.goods_data)
	delete(f.mission_data)
	delete(f.land_data)
}

run_trades :: proc(f: ^Trades_Fixture, seconds: f64, until: proc(f: ^Trades_Fixture) -> bool = nil) -> f64 {
	steps := int(seconds * 60)
	for step in 0 ..< steps {
		economy_step(&f.economy, &f.session, &f.jobs.houses, &f.landscape)
		economy_clear_changes(&f.economy)
		if until != nil && until(f) { return f64(step + 1) * SIM_STEP }
	}
	return seconds
}

// trades_mission's lines are formatted with the temp allocator, which is the
// test thread's own.
trades_mission :: proc(house: string, job: int) -> [7]Cif_Line {
	return [7]Cif_Line{
		{kind = 1, text = "Control"}, {kind = 2, text = "MapFile \"x.map\""}, {kind = 1, text = "StartUp"},
		{kind = 2, text = fmt.tprintf("SetHouse 0 \"%s\" 20 20 1", house)},
		{kind = 2, text = fmt.tprintf("SetCreature 0 %d 20 22 1", job)},
		{kind = 2, text = "SetCreatureWork 20 22 20 20"},
		{kind = 2, text = "SetCreature 0 1 2 2 1"},
	}
}

@(test)
ground_water_follows_the_terrain_patterns_and_water_holes :: proc(t: ^testing.T) {
	// 8 x 8 cells, 4 x 4 points; point (1, 1) has triangles 9 and 3 water, 4
	// and 2 nutrition, every other point 6 / 4 each.
	points := 16
	patterns := Ground_Patterns{
		water_a = make([]u8, points), water_b = make([]u8, points),
		nutrition_a = make([]u8, points), nutrition_b = make([]u8, points),
	}
	defer { delete(patterns.water_a); delete(patterns.water_b); delete(patterns.nutrition_a); delete(patterns.nutrition_b) }
	for i in 0 ..< points { patterns.water_a[i], patterns.water_b[i], patterns.nutrition_a[i], patterns.nutrition_b[i] = 6, 6, 4, 4 }
	own := 1 * 4 + 1
	patterns.water_a[own], patterns.water_b[own], patterns.nutrition_a[own], patterns.nutrition_b[own] = 9, 3, 4, 2
	layer: Ground_Layer
	defer destroy_ground_layer(&layer)
	build_ground_layer(&layer, 8, 8, patterns, nil)
	// (own 12 + ring 72 / 6) / 4 = 6; nutrition (6 + 48 / 6) / 4 = 3.
	testing.expect_value(t, layer.water[own], u8(6))
	testing.expect_value(t, layer.nutrition[own], u8(3))
	// A neighbour sees the odd point in its ring: (12 + (60 + 12) / 6) / 4 = 6,
	// nutrition (8 + (40 + 6) / 6) / 4 = 3.
	testing.expect_value(t, layer.water[1 * 4 + 2], u8(6))
	testing.expect_value(t, layer.nutrition[1 * 4 + 2], u8(3))
	// The cell on a point reads it; the cell between two points their mean.
	px, py := ground_point_cell(1, 1)
	testing.expect_value(t, px, 3)
	testing.expect_value(t, py, 2)
	testing.expect_value(t, ground_nutrition(&layer, px, py), 3)
	hx, hy, sx, sy := ground_cell_point(3, 2)
	testing.expect_value(t, [4]int{hx, hy, sx, sy}, [4]int{1, 1, 0, 0})
	// A water hole on the point's cell adds 10 (16 wraps to 0: 6 + 10 = 16 & 15).
	roads := make([]u8, 8 * 8 * 2)
	defer delete(roads)
	roads[2 * (2 * 8 + 3)] = 0x11
	testing.expect(t, ground_water_hole(0x11))
	testing.expect(t, !ground_water_hole(0x01))
	destroy_ground_layer(&layer)
	build_ground_layer(&layer, 8, 8, patterns, roads)
	testing.expect_value(t, layer.water[own], u8(0))
	// The well's test reads rings 1..3, not the cell itself.
	for i in 0 ..< points { patterns.water_a[i], patterns.water_b[i] = 10, 10 }
	destroy_ground_layer(&layer)
	build_ground_layer(&layer, 8, 8, patterns, nil)
	testing.expect_value(t, ground_ring_water(&layer, 4, 4, 3), 10)
}

@(test)
hex_rings_walk_from_the_north_west_corner :: proc(t: ^testing.T) {
	// Ring 1 of (10, 10) (an even row): NE, E, SE, SW, W, NW.
	expected := [6][2]int{{10, 9}, {11, 10}, {10, 11}, {9, 11}, {9, 10}, {9, 9}}
	for e, i in expected {
		x, y := hex_ring_cell(10, 10, 1, i)
		testing.expect_value(t, [2]int{x, y}, e)
	}
	// Every cell of ring 3 is 3 steps away, and there are 18.
	for i in 0 ..< 18 {
		x, y := hex_ring_cell(20, 21, 3, i)
		testing.expect_value(t, cell_steps(20, 21, x, y), 3)
	}
}

@(test)
regions_flood_land_and_water_and_drop_small_ones :: proc(t: ^testing.T) {
	ground := make([]u8, 20 * 20)
	defer delete(ground)
	for &g in ground { g = GROUND_LAND }
	// A pond of 3 cells (dropped) and a lake of 12.
	for x in 2 ..< 5 { ground[2 * 20 + x] = 0 }
	for y in 10 ..< 13 { for x in 10 ..< 14 { ground[y * 20 + x] = 0 } }
	regions: Region_Map
	defer destroy_region_map(&regions)
	build_region_map(&regions, 20, 20, ground)
	testing.expect_value(t, len(regions.kind), 2)
	testing.expect_value(t, region_at(&regions, 3, 2), REGION_NONE)
	lake := region_at(&regions, 11, 11)
	testing.expect(t, region_is_water(&regions, lake))
	testing.expect(t, !region_is_water(&regions, region_at(&regions, 0, 0)))
	testing.expect_value(t, regions.size[lake], 12)
}

@(test)
animals_wander_near_where_they_were_placed :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	// SetCreature's count: 4 rabbits on one cell, 2 sheep on another.
	spawns := []Animal_Spawn{{job = 180, x = 30, y = 30, count = 4, source = 7}, {job = 185, x = 10, y = 30, count = 2, source = 8}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	world := &f.economy.animals
	testing.expect_value(t, len(world.animals), 6)
	// The rabbits count in their region; the sheep are not huntable.
	testing.expect_value(t, region_huntable(&f.economy.regions, region_at(&f.economy.regions, 30, 30)), 4)
	moved := false
	for _ in 0 ..< 600 {
		run_trades(&f, 1)
		for &animal in world.animals {
			x, y := animal_cell(&animal)
			testing.expect(t, cell_steps(x, y, animal.anchor_x, animal.anchor_y) <= 10)
			if x != animal.anchor_x || y != animal.anchor_y { moved = true }
		}
	}
	testing.expect(t, moved)
	for animal in world.animals { testing.expect(t, animal.state != .Gone) }
}

@(test)
an_animal_with_no_step_is_deleted_without_a_corpse :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	// A rabbit on a one-cell island in a lake.
	water := make([dynamic][2]int, context.temp_allocator)
	for y in 15 ..< 26 { for x in 15 ..< 26 { if x != 20 || y != 20 { append(&water, [2]int{x, y}) } } }
	spawns := []Animal_Spawn{{job = 180, x = 20, y = 20, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, water_cells = water[:], spawns = spawns}))
	world := &f.economy.animals
	testing.expect_value(t, len(world.animals), 1)
	run_trades(&f, 60, proc(f: ^Trades_Fixture) -> bool { return f.economy.animals.animals[0].state == .Gone })
	testing.expect_value(t, world.animals[0].state, Animal_State.Gone)
	testing.expect_value(t, world.counts.removed, 1)
	testing.expect_value(t, world.counts.kills, 0)
	live, _ := resource_at(&f.economy.resources, 20, 20)
	testing.expect_value(t, live, -1)
}

@(test)
fish_are_caught_first_in_row_order_and_step_down :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	water := make([dynamic][2]int, context.temp_allocator)
	for y in 10 ..< 20 { for x in 10 ..< 20 { append(&water, [2]int{x, y}) } }
	// A fish 03 lower down, a fish 01 higher up; a fish on land is not placed.
	spawns := []Animal_Spawn{{job = 188, x = 12, y = 16, count = 1, source = 7}, {job = 186, x = 15, y = 12, count = 1, source = 8}, {job = 186, x = 2, y = 2, count = 1, source = 9}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, water_cells = water[:], spawns = spawns}))
	world := &f.economy.animals
	testing.expect_value(t, len(world.animals), 2)
	testing.expect_value(t, world.counts.dropped, 1)
	lake := region_at(&f.economy.regions, 12, 12)
	testing.expect_value(t, region_huntable(&f.economy.regions, lake), 2)
	// Four catches: fish 01 (gone), then fish 03 → 02 → 01 → gone; then none.
	testing.expect(t, animals_catch_fish(&f.economy, lake))
	testing.expect_value(t, world.animals[1].state, Animal_State.Gone)
	testing.expect_value(t, region_huntable(&f.economy.regions, lake), 1)
	testing.expect(t, animals_catch_fish(&f.economy, lake))
	testing.expect_value(t, world.animals[0].job, 187)
	testing.expect(t, animals_catch_fish(&f.economy, lake))
	testing.expect_value(t, world.animals[0].job, 186)
	testing.expect(t, animals_catch_fish(&f.economy, lake))
	testing.expect_value(t, world.animals[0].state, Animal_State.Gone)
	testing.expect(t, !animals_catch_fish(&f.economy, lake))
	testing.expect_value(t, region_huntable(&f.economy.regions, lake), 0)
	testing.expect_value(t, world.counts.catches, 4)
}

@(test)
the_fisher_catches_from_the_shore_and_goes_home_empty_when_the_water_is_empty :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("fisher_tent", 54)
	water := make([dynamic][2]int, context.temp_allocator)
	for y in 10 ..< 20 { for x in 26 ..< 36 { append(&water, [2]int{x, y}) } }
	spawns := []Animal_Spawn{{job = 187, x = 30, y = 14, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, water_cells = water[:], spawns = spawns}))
	economy := &f.economy
	// A shore cell: two placement cells from the water through the coarse grid.
	_, _, region, ok := fish_shore_water(economy, 25, 14)
	testing.expect(t, ok)
	testing.expect(t, region_is_water(&economy.regions, region))
	_, _, _, ok = fish_shore_water(economy, 18, 14)
	testing.expect(t, !ok)
	run_trades(&f, 120, proc(f: ^Trades_Fixture) -> bool { return f.economy.counts.deliveries >= 2 })
	// Two catches (fish 02 → 01 → gone), each 1 Food home: rate 100, 10 tenths.
	testing.expect_value(t, economy.counts.deliveries, 2)
	testing.expect_value(t, economy.stocks[0].tenths[GOOD_FOOD], 20)
	testing.expect_value(t, economy.animals.counts.catches, 2)
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.Fisher)
	// The water is empty: no shore cell qualifies, so he stays home.
	run_trades(&f, 30)
	testing.expect_value(t, economy.counts.deliveries, 2)
}

@(test)
the_hunter_kills_and_brings_home_every_piece :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 26, y = 20, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	run_trades(&f, 300, proc(f: ^Trades_Fixture) -> bool { return f.economy.counts.deliveries >= 2 })
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.Hunter)
	testing.expect_value(t, economy.animals.counts.kills, 1)
	testing.expect_value(t, economy.animals.animals[0].state, Animal_State.Gone)
	testing.expect_value(t, region_huntable(&economy.regions, region_at(&economy.regions, 26, 20)), 0)
	// A rabbit is 2 pieces; each adds rate/10 = 10 tenths to Pelt and to Food.
	testing.expect_value(t, economy.counts.deliveries, 2)
	testing.expect_value(t, economy.stocks[0].tenths[GOOD_PELT], 20)
	testing.expect_value(t, economy.stocks[0].tenths[GOOD_FOOD], 20)
	testing.expect_value(t, economy.counts.gathered[GOOD_CADAVER], 2)
	// The carcass is gone.
	for element in economy.resources.element { testing.expect(t, element < 0) }
	// Nothing left to hunt: he waits at home.
	run_trades(&f, 30)
	testing.expect_value(t, economy.counts.deliveries, 2)
}

// With breed_keep 2, a species' last 2 animals are no hunter's target: of 3
// rabbits the hunter kills one, then hunts no more; with breeding off they
// are game again. The species' alive count follows kills.
// An animal with no step anywhere is deleted (0x411a5e), but not one of a
// breeding species' last breed_keep: it stands and tries again.
@(test)
a_species_last_animals_are_not_deleted_when_boxed_in :: proc(t: ^testing.T) {
	for keep in ([]int{0, 2}) {
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		lines := trades_mission("residence_tent", 0)
		spawns := []Animal_Spawn{{job = 180, x = 30, y = 30, count = 1, source = 7}, {job = 180, x = 34, y = 30, count = 1, source = 8}}
		testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
		economy := &f.economy
		economy.config.trades.animal_breed_keep = keep
		economy.config.trades.animal_breed_ticks = 1_000_000_000 // breeding on, no pass during the test
		// No step within range 0 of its anchor, and never standing by chance.
		economy.config.trades.animal_anchor_range = 0
		economy.config.trades.animal_stand_one_in = 0
		run_trades(&f, 120)
		alive := economy.animals.types[180].alive
		if keep == 0 {
			testing.expect_value(t, alive, 0)
		} else {
			testing.expect_value(t, alive, 2)
		}
	}
}

@(test)
the_hunter_spares_a_species_last_animals :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 26, y = 20, count = 1, source = 7}, {job = 180, x = 27, y = 22, count = 1, source = 8}, {job = 180, x = 24, y = 23, count = 1, source = 9}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	economy.config.trades.animal_breed_keep = 2
	economy.config.trades.animal_breed_ticks = 0 // no young during the test
	world := &economy.animals
	testing.expect_value(t, world.types[180].alive, 3)
	testing.expect(t, !animal_hunt_kept(economy, &world.animals[0]))
	// With 2 alive they are kept; with breeding off, not (nothing could
	// breed back).
	world.types[180].alive = 2
	testing.expect(t, !animal_hunt_kept(economy, &world.animals[0]))
	economy.config.trades.animal_breed_ticks = 1_000_000_000
	testing.expect(t, animal_hunt_kept(economy, &world.animals[0]))
	world.types[180].alive = 3
	run_trades(&f, 600)
	testing.expect_value(t, world.counts.kills, 1)
	testing.expect_value(t, world.types[180].alive, 2)
	testing.expect(t, animal_hunt_kept(economy, &world.animals[1]) || world.animals[1].state == .Gone)
	_, found := hunt_find(economy, 20, 20, 40)
	testing.expect(t, !found)
	// breed_keep 0: game again.
	economy.config.trades.animal_breed_keep = 0
	_, found = hunt_find(economy, 20, 20, 40)
	testing.expect(t, found)
}

// A carcass in reach comes before a living animal, though the animal stands
// nearer (the user's rule) [O: the user saw a huntsman go after a living
// animal while a carcass lay nearby].
@(test)
the_hunter_takes_a_carcass_before_a_nearer_animal :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 22, y = 20, count = 1, source = 7}, {job = 180, x = 32, y = 26, count = 1, source = 8}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	world := &economy.animals
	near, far := -1, -1
	for &animal, i in world.animals {
		x, _ := animal_cell(&animal)
		if x < 27 { near = i } else { far = i }
	}
	testing.expect(t, near >= 0 && far >= 0)
	// Both alive: the nearer animal.
	target, found := hunt_find(economy, 20, 20, 40)
	testing.expect(t, found && target.animal == near)
	// The far one killed: its carcass, not the nearer living one.
	corpse := animal_kill(economy, &f.landscape, far)
	testing.expect(t, corpse >= 0)
	target, found = hunt_find(economy, 20, 20, 40)
	testing.expect(t, found && target.cadaver == corpse && target.animal == -1)
}

// The selected house's highlight: what its men work at within its range, by
// their trade (house_work_targets).
@(test)
a_house_lists_what_its_men_work_at_in_range :: proc(t: ^testing.T) {
	{
		// A huntsman: the animal in range, not the one beyond it.
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		lines := trades_mission("hunter_tent", 56)
		spawns := []Animal_Spawn{{job = 180, x = 24, y = 20, count = 1, source = 7}, {job = 180, x = 44, y = 44, count = 1, source = 8}}
		testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
		economy := &f.economy
		near := [2]int{-1, -1}
		for &animal in economy.animals.animals {
			if x, y := animal_cell(&animal); x < 30 { near = {x, y} }
		}
		targets := house_work_targets(economy, &f.session, 0, 10)
		testing.expect_value(t, len(targets), 1)
		if len(targets) == 1 { testing.expect_value(t, targets[0], near) }
		// Out of reach entirely: nothing.
		testing.expect_value(t, len(house_work_targets(economy, &f.session, 0, 0)), 0)
	}
	{
		// A farmer: the ripe grain in range, not the grain beyond it nor a bush.
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		lines := trades_mission("farmer_tent", 58)
		placements := []Trades_Placement{{25, 20, "grain 01d"}, {40, 38, "grain 01d"}, {23, 17, "bush"}}
		testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, placements = placements}))
		targets := house_work_targets(&f.economy, &f.session, 0, 10)
		testing.expect_value(t, len(targets), 1)
		if len(targets) == 1 { testing.expect_value(t, targets[0], [2]int{25, 20}) }
	}
}

// A full Pelt row stops the huntsman even while his Food row has room (the
// food was taken, the pelts were not): he does not hunt on past the row.
@(test)
the_hunter_stops_when_his_pelt_row_is_full :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 26, y = 20, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	stock := &economy.stocks[0]
	testing.expect(t, stock.capacity[GOOD_PELT] > 0)
	stock.tenths[GOOD_PELT] = stock.capacity[GOOD_PELT] * 10
	stock.tenths[GOOD_FOOD] = 0
	run_trades(&f, 120)
	testing.expect_value(t, economy.animals.counts.kills, 0)
	testing.expect_value(t, stock_units(stock, GOOD_PELT), stock.capacity[GOOD_PELT])
}

@(test)
the_hunter_gives_up_after_four_retries :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 30, y = 20, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	// He may only strike from his own cell (throw range 0) while the rabbit is
	// kept out of reach each time he arrives: every arrival is a retry.
	economy.config.trades.hunt_throw_below = 0
	retries := 0
	for _ in 0 ..< 60 * 120 {
		walker := &economy.pool.walkers[0]
		if walker.task.phase == .Hunt_Walk && walker.motion == .Standing && walker.arrived {
			economy.animals.animals[0].x = walker.x > 25 ? walker.x - 6 : walker.x + 6
			economy.animals.animals[0].to_x = economy.animals.animals[0].x
			economy.animals.animals[0].state = .Frozen
			economy.animals.animals[0].timer = 100
		}
		retries = max(retries, walker.task.hunt.retries)
		economy_step(economy, &f.session, &f.jobs.houses, &f.landscape)
		economy_clear_changes(economy)
		if retries > economy.config.trades.hunt_retries { break }
	}
	testing.expect_value(t, retries, 5)
	testing.expect_value(t, economy.animals.counts.kills, 0)
}

@(test)
rabbits_come_back_north_west_of_a_hunter_tent_with_its_hunter :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4}))
	economy := &f.economy
	world := &economy.animals
	// The original's spawner (off by default here).
	economy.config.trades.rabbit_respawn_tents = 3
	// Nothing to hunt within the probe: one rabbit 5 steps north-west.
	animals_respawn_rabbits(economy, &f.session, &f.jobs.houses)
	testing.expect_value(t, len(world.animals), 1)
	x, y := 20, 20
	for _ in 0 ..< 5 { x, y = hex_step(x, y, 4) }
	testing.expect_value(t, [2]int{world.animals[0].x, world.animals[0].y}, [2]int{x, y})
	testing.expect_value(t, world.animals[0].job, ANIMAL_RABBIT)
	testing.expect_value(t, world.animals[0].source, -1)
	// A huntable animal on the probe: no second rabbit.
	px, py := hex_step(20, 20, 4)
	world.animals[0].x, world.animals[0].y, world.animals[0].to_x, world.animals[0].to_y = px, py, px, py
	animals_respawn_rabbits(economy, &f.session, &f.jobs.houses)
	testing.expect_value(t, len(world.animals), 1)
	// The pass comes every 3600 ticks (298.8 s).
	testing.expect(t, abs(original_ticks_to_seconds(f64(economy.config.trades.rabbit_respawn_ticks)) - 298.8) < 1e-9)
	// A tent without its hunter brings none.
	f.session.workplaces[0].workers = 0
	world.animals[0].state = .Gone
	animals_respawn_rabbits(economy, &f.session, &f.jobs.houses)
	testing.expect_value(t, len(world.animals), 1)
}

@(test)
the_shepherd_shears_a_sheep_on_its_cell :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("shepherd_house", 63)
	spawns := []Animal_Spawn{{job = 185, x = 23, y = 20, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	// The sheep stands on every decision (no wander; with no step at all it
	// would be deleted) and does not regrow.
	economy.config.trades.animal_stand_one_in = 1
	economy.config.trades.sheep_regrow_one_in = 1 << 20
	run_trades(&f, 120, proc(f: ^Trades_Fixture) -> bool { return f.economy.counts.deliveries >= 1 })
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.Shepherd)
	testing.expect_value(t, economy.animals.animals[0].job, ANIMAL_SHEEP_NUDE)
	testing.expect_value(t, economy.animals.counts.shorn, 1)
	testing.expect_value(t, economy.stocks[0].tenths[GOOD_WOOL], 10)
	// A shorn sheep is not chosen again.
	run_trades(&f, 30)
	testing.expect_value(t, economy.animals.counts.shorn, 1)
}

// The working area is flooded from the door (economy_work_area.odin), so a
// placement cell walled in by the house's own cells does not hide the flock
// [O: autoplay f_001 seed 1, the shepherd's area flooded from his house's
// placement cell held 7 cells and no sheep, from the door 2140 cells and all
// 4 sheep; 109 searches found nothing].
@(test)
the_shepherd_searches_from_his_door_not_his_walled_in_house_cell :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("shepherd_house", 63)
	spawns := []Animal_Spawn{{job = 185, x = 23, y = 24, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	economy.config.trades.animal_stand_one_in = 1
	economy.config.trades.sheep_regrow_one_in = 1 << 20
	place := &f.session.workplaces[0]
	// The fixture's door is the placement cell; a real house's lies outside
	// its cells (f_001: house 42,140, door 40,141).
	dx, dy := hex_step(place.x, place.y, 1)
	dx, dy = hex_step(dx, dy, 1)
	economy.doors[0] = {dx, dy}
	// The placement cell and its ring are the house's (blocked).
	for d in -1 ..< 6 {
		x, y := place.x, place.y
		if d >= 0 { x, y = hex_step(place.x, place.y, d) }
		testing.expect(t, x != dx || y != dy)
		economy.grid.flags[y * economy.grid.width + x] |= WALK_BLOCKED
	}
	run_trades(&f, 120, proc(f: ^Trades_Fixture) -> bool { return f.economy.counts.deliveries >= 1 })
	testing.expect_value(t, economy.animals.counts.shorn, 1)
	testing.expect_value(t, economy.counts.shear[0].shorn, 1)
	testing.expect_value(t, economy.stocks[0].tenths[GOOD_WOOL], 10)
}

@(test)
a_shorn_sheep_regrows_on_one_idle_decision_in_twelve :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	spawns := []Animal_Spawn{{job = 193, x = 20, y = 30, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	animal := &economy.animals.animals[0]
	decisions, stands, regrown := 12000, 0, 0
	for _ in 0 ..< decisions {
		animal.job = ANIMAL_SHEEP_NUDE
		animal.state = .Deciding
		animal.timer = 0
		animal.x, animal.y, animal.to_x, animal.to_y = 20, 30, 20, 30
		update_animal(economy, 0, 0)
		if animal.state == .Standing { stands += 1 }
		if animal.job == ANIMAL_SHEEP {
			regrown += 1
			// Regrowth happens only in the stand branch.
			testing.expect_value(t, animal.state, Animal_State.Standing)
		}
	}
	// One decision in 3 stands, one in 12 regrows.
	testing.expect(t, abs(stands - decisions / 3) < decisions / 30)
	testing.expect(t, abs(regrown - decisions / 12) < decisions / 60)
	testing.expect_value(t, economy.animals.counts.regrown, regrown)
}

// The well fills nothing by itself (the user's rule): it holds no water, but
// on wet ground it is a supply of water that the fetcher draws on the spot.
@(test)
a_well_gives_water_to_whoever_draws_it_while_the_ground_is_wet :: proc(t: ^testing.T) {
	lines := trades_mission("fountain_tent", 0)
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		// Every triangle MaxWater 10: every point 10, so the ring test passes.
		testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 10, food = 4}))
		economy := &f.economy
		testing.expect(t, economy.stocks[0].well)
		testing.expect(t, well_has_water(economy, 20, 20))
		gate := house_gate_seconds(&economy.config.trades)
		run_trades(&f, gate * 8)
		testing.expect_value(t, stock_units(&economy.stocks[0], GOOD_WATER), 0)
		testing.expect_value(t, economy.counts.well_water, 0)
		// Yet it supplies water: a carrier is sent there.
		testing.expect(t, well_supplies(economy, &f.session, 0, GOOD_WATER))
		testing.expect_value(t, nearest_supply(economy, &f.session, 0, GOOD_WATER, -1, 10, 10), 0)
		// The well never counts as idle.
		testing.expect_value(t, economy.idle_gates[0], 0)
	}
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		// Meadow wetness (6): no water.
		testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4}))
		testing.expect(t, !well_has_water(&f.economy, 20, 20))
		testing.expect(t, !well_supplies(&f.economy, &f.session, 0, GOOD_WATER))
		testing.expect_value(t, nearest_supply(&f.economy, &f.session, 0, GOOD_WATER, -1, 10, 10), -1)
	}
}

// One person draws at a well at a time (the user's rule): another who comes
// waits his turn; a drawer who is called away or dies frees it.
@(test)
a_well_serves_one_drawer_at_a_time :: proc(t: ^testing.T) {
	lines := trades_mission("fountain_tent", 0)
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	if !testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 10, food = 4})) { return }
	economy := &f.economy
	// Walker 0 draws; index 1 stands for anyone else who comes.
	if !testing.expect(t, len(economy.pool.walkers) >= 1) { return }
	testing.expect(t, !well_busy(economy, 0, 1))
	drawing := &economy.pool.walkers[0].task
	drawing.phase, drawing.source, drawing.action = .To_Source, 0, TASK_ACTION_DOOR
	economy.stocks[0].drawer = 1
	testing.expect(t, well_busy(economy, 0, 1))
	// His own turn never blocks him.
	testing.expect(t, !well_busy(economy, 0, 0))
	// Called away: the well is free again.
	drawing.phase = .Idle
	testing.expect(t, !well_busy(economy, 0, 1))
	testing.expect_value(t, economy.stocks[0].drawer, 0)
	drawing.phase = .To_Source
	economy.stocks[0].drawer = 1
	economy.pool.walkers[0].dead = true
	testing.expect(t, !well_busy(economy, 0, 1))
}

// Drawing at a well brings up two buckets: the drawer carries one, the other
// stays in the well, and the next who comes takes it without drawing (the
// user's rule).
@(test)
a_draw_leaves_a_second_bucket_in_the_well :: proc(t: ^testing.T) {
	// A farmer (a walker with a trade) fetches for his tent from a finished
	// well beside it.
	lines := trades_mission("farmer_tent", 58)
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	if !testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 10, food = 4})) { return }
	economy := &f.economy
	if !testing.expect(t, len(economy.pool.walkers) >= 1) { return }
	well_type, found := find_house(&f.jobs.houses, "fountain_tent")
	if !testing.expect(t, found) { return }
	well := economy_add_house(economy, &f.session, &f.jobs.houses, 0, well_type, 30, 28, false)
	fetch :: proc(f: ^Trades_Fixture, well: int) -> f64 {
		economy := &f.economy
		walker := &economy.pool.walkers[0]
		walker.motion, walker.arrived = .Standing, true
		task := &walker.task
		task.role, task.workplace = walker_role(economy, &f.session, &f.jobs.houses, walker.settler)
		task.phase, task.source, task.delivery, task.good, task.carry, task.action, task.timer = .To_Source, well, 0, GOOD_WATER, -1, 0, 0
		economy.stocks[well].promised_out[GOOD_WATER] += 1
		for step in 0 ..< 60 * 30 {
			update_walker_task(economy, &f.session, &f.jobs.houses, &f.landscape, 0, SIM_STEP)
			if task.carry == GOOD_WATER { return f64(step + 1) * SIM_STEP }
		}
		return -1
	}
	draw := economy.config.trades.well_draw_seconds
	took := fetch(&f, well)
	testing.expectf(t, took >= draw - 0.1 && took < draw + 1, "drew in %.2f s", took)
	testing.expect_value(t, economy.counts.well_water, 1)
	testing.expect_value(t, stock_units(&economy.stocks[well], GOOD_WATER), 1)
	testing.expect_value(t, economy.stocks[well].drawer, 0)
	// The next takes the waiting bucket, quickly, and draws nothing.
	took = fetch(&f, well)
	testing.expectf(t, took > 0 && took < draw - 1, "took in %.2f s", took)
	testing.expect_value(t, economy.counts.well_water, 1)
	testing.expect_value(t, stock_units(&economy.stocks[well], GOOD_WATER), 0)
	testing.expect_value(t, economy.stocks[well].promised_out[GOOD_WATER], 0)
}

// A well may stand on dry ground (the user's rule in place of the water
// orders): its site takes one BuildRiver a water hole on top of its
// BuildTime, and the holes are dug when it is finished. Snow (water 0) needs
// one hole, meadow (7) two (7 + 10 wraps to 1), wet ground none.
@(test)
a_well_on_dry_ground_digs_its_holes_while_it_is_built :: proc(t: ^testing.T) {
	lines := trades_mission("fountain_tent", 0)
	Case :: struct { water: u8, holes: int }
	for c in ([3]Case{{0, 1}, {7, 2}, {10, 0}}) {
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		if !testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = c.water, food = 4})) { continue }
		economy, houses := &f.economy, &f.jobs.houses
		well, found := find_house(houses, "fountain_tent")
		if !testing.expect(t, found) { continue }
		houses.houses[well].build_time = 20
		x, y := 30, 28
		plan, ok := well_dig_plan(economy, -1, x, y)
		testing.expect(t, ok)
		testing.expect_value(t, plan.count, c.holes)
		config := &economy.config.construction
		base := construction_new_build(config, houses, well, true).build_time
		w := economy_add_house(economy, &f.session, houses, 0, well, x, y, true)
		build := &economy.builds[w]
		testing.expect_value(t, build.dig_holes, c.holes)
		testing.expect(t, build.build_time >= base + c.holes * construction_dig_steps(config))
		testing.expect(t, build.build_time < base + c.holes * construction_dig_steps(config) + max(build.n, 1))
		if build.n > 0 { testing.expect_value(t, build.build_time % build.n, 0) }
		testing.expect_value(t, well_has_water(economy, x, y), c.holes == 0)
		construction_complete(economy, &f.session, houses, w)
		testing.expect(t, well_has_water(economy, x, y))
		testing.expect_value(t, economy.counts.water_holes, c.holes)
		testing.expect(t, well_supplies(economy, &f.session, w, GOOD_WATER))
	}
}

@(test)
an_unmanned_workplace_raises_the_idle_notice_once_at_forty_gates :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := [5]Cif_Line{
		{kind = 1, text = "Control"}, {kind = 2, text = "MapFile \"x.map\""}, {kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"farmer_tent\" 20 20 1"}, {kind = 2, text = "SetHouse 0 \"residence_tent\" 10 10 1"},
	}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4}))
	economy := &f.economy
	for gate in 1 ..= 39 {
		economy_house_gate(economy, &f.session, &f.jobs.houses)
		testing.expect_value(t, len(economy.events), 0)
		_ = gate
	}
	economy_house_gate(economy, &f.session, &f.jobs.houses)
	testing.expect_value(t, len(economy.events), 1)
	testing.expect_value(t, economy.events[0].kind, Economy_Event_Kind.Idle_Workplace)
	testing.expect_value(t, economy.events[0].workplace, 0)
	clear(&economy.events)
	for _ in 0 ..< 10 { economy_house_gate(economy, &f.session, &f.jobs.houses) }
	testing.expect_value(t, len(economy.events), 0)
	testing.expect_value(t, economy.idle_gates[0], 50)
	// The residence never counts; a worker resets the farm's count.
	testing.expect_value(t, economy.idle_gates[1], 0)
	f.session.workplaces[0].workers = 1
	economy_house_gate(economy, &f.session, &f.jobs.houses)
	testing.expect_value(t, economy.idle_gates[0], 0)
}

@(test)
growth_spreads_one_seedling_on_one_ring_and_respects_blocked_cells :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	// A meadow (ring 2 every visit), a mushroom (no ReproduceData: never), and a
	// bush whose ExtendedArea covers the meadow's first ring-2 cell.
	first_x, first_y := hex_ring_cell(10, 10, 2, 0)
	bush_x, bush_y := hex_step(first_x, first_y, 0)
	placements := []Trades_Placement{{10, 10, "meadow"}, {30, 30, "mushroom"}, {bush_x, bush_y, "bush"}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, placements = placements}))
	economy := &f.economy
	field := &economy.resources
	testing.expect(t, walk_grid_extended(&economy.grid, first_x, first_y))
	seed, _ := find_landscape(&f.landscape, "meadow seed")
	ground := Growth_Ground{layer = &economy.ground, grid = &economy.grid, landscape = &f.landscape}
	// One run visits 40 x 40 / 2000 = 0 cells: a map this small never grows.
	resource_growth_run(field, ground)
	testing.expect_value(t, field.spread, 0)
	// With a run of every cell: the meadow seeds once, on the first free ring-2
	// cell after the blocked one; the mushroom does not.
	ground.cell_divisor = 1
	before := len(field.element)
	resource_growth_run(field, ground)
	testing.expect(t, field.spread >= 1)
	free := -1
	for i in 0 ..< 12 {
		x, y := hex_ring_cell(10, 10, 2, i)
		live, _ := resource_at(field, x, y)
		has_seed := live >= 0 && int(field.element[live]) == seed
		if free < 0 && !walk_grid_extended(&economy.grid, x, y) {
			free = i
			testing.expect(t, has_seed)
		} else if free < 0 {
			// Blocked cells before it stay as they were.
			testing.expect(t, !has_seed)
		}
	}
	testing.expect(t, free > 0)
	blocked, _ := resource_at(field, first_x, first_y)
	testing.expect_value(t, blocked, -1)
	testing.expect(t, len(field.element) > before)
	mushroom_ring := 0
	for p in before ..< len(field.element) {
		if cell_steps(int(field.x[p]), int(field.y[p]), 30, 30) <= 1 { mushroom_ring += 1 }
	}
	testing.expect_value(t, mushroom_ring, 0)
	// Every seedling it placed is marked as added for the view.
	added := 0
	for change in field.changes { if change.added { added += 1 } }
	testing.expect_value(t, added, len(field.element) - before)
}

@(test)
a_seedling_roots_on_a_reserved_spot :: proc(t: ^testing.T) {
	// Trees do not keep to people's plans (the user's rule): a spot reserved
	// for a house takes a seedling; a plant's ExtendedArea still does not.
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	bush_x, bush_y := hex_step(12, 10, 0)
	placements := []Trades_Placement{{bush_x, bush_y, "bush"}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, placements = placements}))
	economy := &f.economy
	grid := &economy.grid
	testing.expect(t, walk_grid_extended(grid, 12, 10))
	seed, _ := find_landscape(&f.landscape, "meadow seed")
	element := &f.landscape.elements[seed]
	ground := Growth_Ground{layer = &economy.ground, grid = grid, landscape = &f.landscape}
	testing.expect(t, !growth_cell_fits(ground, element, 12, 10))
	// The first cell that takes it unreserved still takes it reserved.
	fx, fy := -1, -1
	search: for y in 0 ..< grid.height { for x in 0 ..< grid.width {
		if growth_cell_fits(ground, element, x, y) { fx, fy = x, y; break search }
	} }
	testing.expect(t, fx >= 0)
	clearing_add(economy, nil, 0, 0, fx, fy)
	testing.expect(t, growth_cell_fits(ground, element, fx, fy))
}

@(test)
the_nearest_woodcutters_tent_clears_a_far_spot :: proc(t: ^testing.T) {
	// A reserved spot beyond every woodcutter's reach is cleared by the men of
	// the player's staffed woodcutter's tent nearest it (the user's rule): not
	// an empty one, a site, another player's or one gathering another good.
	economy: Economy
	defer delete(economy.stocks)
	defer delete(economy.doors)
	economy.gatherable[GOOD_WOOD] = true
	economy.gatherable[GOOD_GRAIN] = true
	session: Job_Session
	defer delete(session.workplaces)
	tent :: proc(economy: ^Economy, session: ^Job_Session, player, x, workers, good: int, building := false) {
		stock: House_Stock
		stock.outgoing = {good}
		append(&economy.stocks, stock)
		append(&economy.doors, [2]int{x, 10})
		append(&session.workplaces, Job_Workplace{player = player, x = x, y = 10, workers = workers, building = building})
	}
	tent(&economy, &session, 0, 10, 3, GOOD_WOOD)       // 0: far from the spot
	tent(&economy, &session, 0, 60, 3, GOOD_WOOD)       // 1: the nearest staffed one
	tent(&economy, &session, 0, 95, 0, GOOD_WOOD)       // 2: nearer, empty
	tent(&economy, &session, 0, 96, 3, GOOD_WOOD, true) // 3: nearer, a site
	tent(&economy, &session, 1, 97, 3, GOOD_WOOD)       // 4: nearer, another player's
	tent(&economy, &session, 0, 98, 3, GOOD_GRAIN)      // 5: nearer, gathers grain
	testing.expect_value(t, clearing_far_woodcutter(&economy, &session, 0, 100, 10), 1)
	testing.expect_value(t, clearing_far_woodcutter(&economy, &session, 1, 100, 10), 4)
	testing.expect_value(t, clearing_far_woodcutter(&economy, &session, 2, 100, 10), -1)
}

@(test)
growth_applies_the_event_one_step_with_its_chance :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	placements := []Trades_Placement{{5, 5, "grain 01a"}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, placements = placements}))
	field := &f.economy.resources
	ripe, _ := find_landscape(&f.landscape, "grain 01d")
	// p = 1: the visit applies it; growth never reproduces on that visit.
	resource_growth_run(field, Growth_Ground{grid = &f.economy.grid, landscape = &f.landscape, cell_divisor = 1})
	testing.expect_value(t, int(field.element[0]), ripe)
	testing.expect_value(t, field.grown, 1)
	testing.expect_value(t, field.spread, 0)
}

@(test)
a_young_plant_counts_as_its_good_still_growing :: proc(t: ^testing.T) {
	// A sapling grows into grain: no ripe grain lies there, but the area is
	// not spent (a woodcutter's young trees, the same way).
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	placements := []Trades_Placement{{5, 5, "sapling"}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, placements = placements}))
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &f.economy}
	ripe := make([dynamic][2]int, context.temp_allocator)
	player_view_land_spots(&view, GOOD_GRAIN, 5, 5, 10, &ripe)
	testing.expect_value(t, len(ripe), 0)
	testing.expect(t, player_view_land_growing(&view, GOOD_GRAIN, 5, 5, 10))
	testing.expect(t, !player_view_land_growing(&view, GOOD_GRAIN, 30, 30, 10))
	testing.expect(t, !player_view_land_growing(&view, GOOD_WOOD, 5, 5, 10))
}

@(test)
growth_with_chance_four_takes_one_residue_class_of_x_per_run :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	placements := make([dynamic]Trades_Placement, context.temp_allocator)
	for x in 0 ..< 12 { append(&placements, Trades_Placement{x, 5, "sapling"}) }
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, placements = placements[:]}))
	field := &f.economy.resources
	ripe, _ := find_landscape(&f.landscape, "grain 01d")
	// One run over every cell shares r1: exactly the x with (x + r1) % 4 == 0.
	resource_growth_run(field, Growth_Ground{grid = &f.economy.grid, landscape = &f.landscape, cell_divisor = 1})
	grown := make([dynamic]int, context.temp_allocator)
	for p in 0 ..< 12 { if int(field.element[p]) == ripe { append(&grown, int(field.x[p])) } }
	testing.expect_value(t, len(grown), 3)
	for x in grown { testing.expect_value(t, x % 4, grown[0] % 4) }
}

@(test)
the_rabbit_pass_runs_every_3600_ticks :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4}))
	world := &f.economy.animals
	// Off by default (the user's choice); the original's 3 tents here.
	testing.expect_value(t, economy_default_config().trades.rabbit_respawn_tents, 0)
	f.economy.config.trades.rabbit_respawn_tents = 3
	// Not before 298.8 s, then one rabbit for the manned tent with no game near.
	run_trades(&f, 298.7)
	testing.expect_value(t, world.counts.spawned, 0)
	run_trades(&f, 0.2)
	testing.expect_value(t, world.counts.spawned, 1)
}

@(test)
no_rabbit_appears_with_the_spawner_off :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4}))
	f.economy.config.trades.rabbit_respawn_tents = 0
	run_trades(&f, 610)
	testing.expect_value(t, f.economy.animals.counts.spawned, 0)
}

@(test)
the_farmer_does_not_choose_grass_under_another_objects_extended_area :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("residence_tent", 0)
	first_x, first_y := hex_ring_cell(30, 30, 2, 0)
	bush_x, bush_y := hex_step(first_x, first_y, 0)
	placements := []Trades_Placement{{bush_x, bush_y, "bush"}, {first_x, first_y, "meadow"}, {10, 10, "meadow"}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 40, water = 6, food = 4, placements = placements}))
	economy := &f.economy
	testing.expect(t, walk_grid_extended(&economy.grid, first_x, first_y))
	grain, _ := find_landscape(&f.landscape, "grain 01a")
	seed := &f.landscape.elements[grain]
	// Grass may be sown over, but not where ThrowOut's own test would refuse it.
	testing.expect(t, sow_cell_fits(economy, &f.landscape, seed, 10, 10))
	testing.expect(t, !sow_cell_fits(economy, &f.landscape, seed, first_x, first_y))
}

@(test)
the_farmer_sows_grain_where_the_ground_suits_it :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("farmer_tent", 58)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4}))
	economy := &f.economy
	testing.expect_value(t, len(economy.grain_seeds), 1)
	run_trades(&f, 60, proc(f: ^Trades_Fixture) -> bool { return f.economy.counts.sown >= 2 })
	testing.expect(t, economy.counts.sown >= 2)
	grain, _ := find_landscape(&f.landscape, "grain 01a")
	sown := 0
	for element, p in economy.resources.element {
		if int(element) != grain { continue }
		sown += 1
		// Within his radius (JobWalkRange 30 x 0.4 = 12 steps) of his door.
		testing.expect(t, cell_steps(int(economy.resources.x[p]), int(economy.resources.y[p]), 20, 20) <= 12)
	}
	testing.expect(t, sown >= 2)
	// Sowing earns experience.
	testing.expect(t, economy.pool.walkers[0].task.work_done >= 2)
	// Dry ground (water 2) suits no grain: nothing is sown.
	g: Trades_Fixture
	defer destroy_trades_fixture(&g)
	testing.expect(t, build_trades_fixture(&g, lines[:], Trades_Setup{size = 50, water = 2, food = 4}))
	run_trades(&g, 30)
	testing.expect_value(t, g.economy.counts.sown, 0)
}

@(test)
the_farmer_sows_while_his_grain_has_nowhere_to_go :: proc(t: ^testing.T) {
	// His tent full of grain and no store to take it (the fixture has none):
	// he sows instead of waiting.
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("farmer_tent", 58)
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4}))
	economy := &f.economy
	stock := &economy.stocks[0]
	stock_add(stock, GOOD_GRAIN, stock.capacity[GOOD_GRAIN])
	testing.expect(t, stock_full(stock, GOOD_GRAIN))
	run_trades(&f, 60, proc(f: ^Trades_Fixture) -> bool { return f.economy.counts.sown >= 1 })
	testing.expect(t, economy.counts.sown >= 1)
	testing.expect(t, stock_full(stock, GOOD_GRAIN))
}

@(test)
trades_config_reads_its_sections_and_keeps_defaults :: proc(t: ^testing.T) {
	text := `hunting:
  retries: 2
  freeze_ticks: 120
  rabbit_respawn_near: 6
  rabbit_respawn_far: 5
wells:
  water_needed: 9
animals:
  wander_steps: 4
  bogus: 1
fishing:
  candidates: 99
woodcutters:
  fruit_tree_steps: -1
`
	reader := Config_Reader{file = "economy.yaml"}
	defer destroy_config_reader(&reader)
	config := load_economy_config(text, &reader)
	testing.expect_value(t, config.trades.hunt_retries, 2)
	testing.expect_value(t, config.trades.hunt_freeze_ticks, 120)
	testing.expect_value(t, config.trades.well_water_needed, 9)
	testing.expect_value(t, config.trades.animal_wander_steps, 4)
	testing.expect_value(t, config.trades.fruit_tree_steps, -1)
	testing.expect_value(t, trades_default_config().fruit_tree_steps, 10)
	testing.expect_value(t, config.trades.settlement_steps, 5)
	// far below near: both near; candidates out of range: kept; bogus key warned.
	testing.expect_value(t, config.trades.rabbit_respawn_far, 6)
	testing.expect_value(t, config.trades.fish_candidates, 2)
	testing.expect_value(t, len(reader.warnings), 3)
	// Untouched sections keep the original's values.
	defaults := trades_default_config()
	testing.expect_value(t, config.trades.shear_freeze_ticks, defaults.shear_freeze_ticks)
	testing.expect_value(t, config.trades.house_gate_ticks, 360)
	testing.expect_value(t, config.trades.rabbit_respawn_ticks, 3600)
	testing.expect_value(t, config.trades.growth_cell_divisor, 2000)
}
