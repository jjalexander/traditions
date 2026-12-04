package cultures

import "core:testing"

// The script AI's site search (computer_script_ai.odin, ai_place) and a
// huntsman's crew on small worlds. The site search's: an 80 x 80 flat map whose northern half (cells y < 40) suits grain
// and whose southern half is dry. Player 0 has a store at (40, 60) on the dry
// half and a farm at (40, 26) on the green half; every house has a tent's
// 5-cell-wide footprint with its door at row +2.

@(private = "file")
place_creature_lines := []Cif_Line{
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"civilian\""}, {kind = 2, text = "MasterJob 0"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"},
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"miller_trainee\""}, {kind = 2, text = "MasterJob 52"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"},
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"farmer_trainee\""}, {kind = 2, text = "MasterJob 58"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 30"},
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"berrycollector_master\""}, {kind = 2, text = "MasterJob 9"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 60"},
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"shepherd_trainee\""}, {kind = 2, text = "MasterJob 63"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 100"},
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"sheep\""}, {kind = 2, text = "MasterJob 185"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 1"}, {kind = 2, text = "WalkOn 128 8"},
	{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woodworker_master\""}, {kind = 2, text = "MasterJob 7"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"}, {kind = 2, text = "JobWalkRange 100"},
}

@(private = "file")
place_good_lines := []Cif_Line{
	{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Wood\""}, {kind = 2, text = "Type 1"},
	{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Food\""}, {kind = 2, text = "Type 2"}, {kind = 2, text = "Gfx \"good_food_01\" 1"},
	{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Pelt\""}, {kind = 2, text = "Type 4"},
	{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Grain\""}, {kind = 2, text = "Type 6"}, {kind = 2, text = "Gfx \"good_grain_01\" 1"},
	{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Wool\""}, {kind = 2, text = "Type 9"},
}

@(private = "file")
place_house_lines := []Cif_Line{
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"stock_tent\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4 8"}, {kind = 2, text = "Level 1"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"farmer_tent\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "BuildTime 30"},
	{kind = 2, text = "Inhabitant 58"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 1 6 20 1 0 0"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"mill_tent\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4"},
	{kind = 2, text = "Inhabitant 52"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 0 6 20 1 0 0"}, {kind = 2, text = "Stock 1 4 20 1 0 0"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"berrycollector_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4"},
	{kind = 2, text = "Inhabitant 9"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 1 2 20 1 0 0"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"shepherd_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4"},
	{kind = 2, text = "Inhabitant 63"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 1 9 20 1 0 0"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"woodworker_tent\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4"},
	{kind = 2, text = "Inhabitant 7"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 1 1 20 1 0 0"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"residence_tent\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 1"},
	{kind = 2, text = "Stock 0 2 5 0 0 0"},
	{kind = 1, text = "House"}, {kind = 2, text = "Name \"house_3\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 1"},
	{kind = 2, text = "Level 2"}, {kind = 2, text = "Stock 0 2 5 0 0 0"},
}

@(private = "file")
place_tribe_lines := []Cif_Line{
	{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 0"},
	{kind = 2, text = "AllowedHouses \"stock_tent\" \"farmer_tent\" \"mill_tent\" \"berrycollector_house\" \"shepherd_house\" \"woodworker_tent\" \"residence_tent\" \"house_3\""},
	{kind = 2, text = "StartHouses \"stock_tent\" \"farmer_tent\" \"mill_tent\" \"berrycollector_house\" \"shepherd_house\" \"woodworker_tent\" \"residence_tent\" \"house_3\""},
	{kind = 2, text = "AllowedJobs 0 99"},
}

@(private = "file")
place_level_lines := []Cif_Line{
	{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 0"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 20"},
}

@(private = "file")
place_landscape_lines := []Cif_Line{
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"tent_ls\""}, {kind = 2, text = "Mode 0"},
	{kind = 2, text = "BaseArea -1 0 3"}, {kind = 2, text = "BaseArea -1 1 2"},
	{kind = 2, text = "ExtendedArea -2 -1 5"}, {kind = 2, text = "ExtendedArea -2 0 5"}, {kind = 2, text = "ExtendedArea -2 1 4"}, {kind = 2, text = "ExtendedArea -1 2 3"},
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain 01a\""}, {kind = 2, text = "GroupName \"grain\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "Seedling"},
	{kind = 2, text = "WaterNecessity 5"}, {kind = 2, text = "WaterLimit 8"}, {kind = 2, text = "NutritionalNecessity 2"}, {kind = 2, text = "NutritionalLimit 6"}, {kind = 2, text = "AddNextLandscape 1 \"grain 01d\" 1"},
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain 01d\""}, {kind = 2, text = "GroupName \"grain\""}, {kind = 2, text = "Mode 22"},
	{kind = 2, text = "WaterNecessity 5"}, {kind = 2, text = "WaterLimit 8"}, {kind = 2, text = "NutritionalNecessity 2"}, {kind = 2, text = "NutritionalLimit 6"}, {kind = 2, text = "AddNextLandscape 4 \"good_grain_01\" 1"},
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_grain_01\""}, {kind = 2, text = "GroupName \"goods\""}, {kind = 2, text = "Mode 33"}, {kind = 2, text = "AddNextLandscape 2 \"remove\" 0"},
	// A ripe berry bush and a food pile both lie as food (Mode 35).
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"berry 01a 03\""}, {kind = 2, text = "GroupName \"bushes\""}, {kind = 2, text = "Mode 35"},
	// A picked bush ripens again (spec_production.md), so a fruit farm's good
	// grows back (player_view_land_regrows): its dead house waits for a
	// replacement rather than being salvaged.
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"berry 01a 01\""}, {kind = 2, text = "GroupName \"bushes\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "AddNextLandscape 1 \"berry 01a 03\" 1"},
	{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_food_01\""}, {kind = 2, text = "GroupName \"goods\""}, {kind = 2, text = "Mode 35"}, {kind = 2, text = "AddNextLandscape 2 \"remove\" 0"},
}

@(private = "file")
place_mission_lines := []Cif_Line{
	{kind = 1, text = "Control"}, {kind = 2, text = "MapFile \"x.map\""}, {kind = 1, text = "StartUp"},
	{kind = 2, text = "SetHouse 0 \"stock_tent\" 40 60 1"},
	{kind = 2, text = "SetHouse 0 \"farmer_tent\" 40 26 1"},
	{kind = 2, text = "SetCreature 0 0 40 64 1"},
	{kind = 2, text = "SetCreature 0 58 40 30 1"},
}

PLACE_SIZE :: 80
// Terrain point rows above this one suit grain (cells y < 40).
PLACE_GREEN_ROWS :: 20

@(private = "file")
place_fixture :: proc(f: ^Trades_Fixture, mission: []Cif_Line = nil, placements: []Trades_Placement = nil, spawns: []Animal_Spawn = nil) -> bool {
	error: Definition_Error
	f.jobs, error = build_job_fixture(place_creature_lines, place_house_lines, place_level_lines, place_tribe_lines)
	if error != .None { return false }
	f.goods_data = make_cif_text_fixture(place_good_lines)
	f.goods, error = parse_goods(f.goods_data[:])
	if error != .None { return false }
	f.mission_data = make_cif_text_fixture(mission != nil ? mission : place_mission_lines)
	mission_error: Mission_Error
	f.mission, mission_error = parse_mission(f.mission_data[:])
	if mission_error != .None { return false }
	if begin_job_session(&f.session, &f.mission, &f.jobs.creatures, &f.jobs.houses, f.jobs.level_data[:], f.jobs.tribe_data[:]) != .None { return false }
	begin_economy(&f.economy, &f.session, &f.mission, &f.jobs.houses, &f.goods)
	f.land_data = make_cif_text_fixture(place_landscape_lines)
	land_error: Landscape_Error
	f.landscape, land_error = parse_landscape(f.land_data[:])
	if land_error != .None { return false }
	size := PLACE_SIZE
	f.size = size
	ground := make([]u8, size * size, context.temp_allocator)
	for &g in ground { g = GROUND_LAND }
	side := size / 2
	patterns := Ground_Patterns{
		water_a = make([]u8, side * side, context.temp_allocator), water_b = make([]u8, side * side, context.temp_allocator),
		nutrition_a = make([]u8, side * side, context.temp_allocator), nutrition_b = make([]u8, side * side, context.temp_allocator),
	}
	for i in 0 ..< side * side {
		water: u8 = i / side < PLACE_GREEN_ROWS ? 6 : 2
		patterns.water_a[i], patterns.water_b[i] = water, water
		patterns.nutrition_a[i], patterns.nutrition_b[i] = 4, 4
	}
	names := make([dynamic]int, context.temp_allocator)
	placed := make([dynamic]Landscape_Placement, context.temp_allocator)
	for p in placements {
		element, found := find_landscape(&f.landscape, p.name)
		if !found { return false }
		append(&names, element)
		append(&placed, Landscape_Placement{x = u16(p.x), y = u16(p.y), name_id = u16(len(names) - 1)})
	}
	cells := make([][2]int, len(f.session.settlers), context.temp_allocator)
	speeds := make([]f32, len(f.session.settlers), context.temp_allocator)
	for settler, i in f.session.settlers { cells[i] = {settler.x, settler.y}; speeds[i] = 0.5 }
	types := make([]Animal_Type, MAX_JOB_NUMBER + 1, context.temp_allocator)
	for &creature in f.jobs.creatures.types {
		if creature.master_type & MASTER_TYPE_ANIMAL == 0 { continue }
		types[creature.master_job] = Animal_Type{known = true, huntable = creature.huntable, water = creature.walk_on & 2 != 0, corpse = -1, step_seconds = 0.5}
	}
	timings := build_job_timings(&f.jobs.creatures, &f.animations, context.temp_allocator)
	begin_economy_world(&f.economy, &f.session, &f.jobs.houses, &f.goods, Economy_World{
		width = size, height = size, ground = ground, landscape = &f.landscape,
		placements = placed[:], element_for_name = names[:],
		cells = cells, speeds = speeds, timings = timings, ground_patterns = patterns,
		animal_types = types, animal_spawns = spawns,
	})
	return true
}

// place_try puts one site of the named row through ai_place on a fresh view
// (materials waived): where it went, or false.
@(private = "file")
place_try :: proc(f: ^Trades_Fixture, name: string) -> (x, y: int, ok: bool) {
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
	row: ^Player_Menu_House
	for &r in view.menu { if r.name == name { row = &r } }
	if row == nil { return }
	row.needed = {}
	script, _, _ := script_parse("(defrule (false) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	if !ai_place(a, &view, row) || len(a.orders) != 1 { return }
	order := a.orders[0].(Command_Place_Site) or_return
	return order.x, order.y, true
}

// A fruit farm needs SCRIPT_FRUIT_ENOUGH ripe bushes within its collector's
// reach (JobWalkRange 60: 24 steps), not 3 within 10: a picked bush takes
// about 72 minutes to ripen again. Food piles are no bushes, and bushes that
// another fruit farm of his reaches do not count [O: the user saw the Inuit
// on Heirs of Vinland build two fruit farms that stood at 0 of 20 food].
@(test)
a_fruit_farm_needs_bushes_no_other_fruit_farm_reaches :: proc(t: ^testing.T) {
	bushes :: proc(n: int, name: string, out: ^[dynamic]Trades_Placement) {
		for i in 0 ..< n { append(out, Trades_Placement{x = 30 + 2 * (i % 10), y = 70 + 2 * (i / 10), name = name}) }
	}
	{
		// 4 bushes: no site.
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		placements := make([dynamic]Trades_Placement, context.temp_allocator)
		bushes(4, "berry 01a 03", &placements)
		testing.expect(t, place_fixture(&f, nil, placements[:]))
		_, _, ok := place_try(&f, "berrycollector_house")
		testing.expect(t, !ok)
	}
	{
		// 12 food piles: no site either.
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		placements := make([dynamic]Trades_Placement, context.temp_allocator)
		bushes(12, "good_food_01", &placements)
		testing.expect(t, place_fixture(&f, nil, placements[:]))
		_, _, ok := place_try(&f, "berrycollector_house")
		testing.expect(t, !ok)
	}
	{
		// 12 bushes: a site.
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		placements := make([dynamic]Trades_Placement, context.temp_allocator)
		bushes(12, "berry 01a 03", &placements)
		testing.expect(t, place_fixture(&f, nil, placements[:]))
		_, _, ok := place_try(&f, "berrycollector_house")
		testing.expect(t, ok)
	}
	{
		// 12 bushes beside a fruit farm of his: no second.
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		mission := make([dynamic]Cif_Line, context.temp_allocator)
		append(&mission, ..place_mission_lines)
		append(&mission, Cif_Line{kind = 2, text = "SetHouse 0 \"berrycollector_house\" 52 66 1"})
		placements := make([dynamic]Trades_Placement, context.temp_allocator)
		bushes(12, "berry 01a 03", &placements)
		testing.expect(t, place_fixture(&f, mission[:], placements[:]))
		_, _, ok := place_try(&f, "berrycollector_house")
		testing.expect(t, !ok)
	}
}

// A mill searches round its farm's door first (the chain rule). Every cell
// round the farm within 13 rings is green, so the old search took a site on
// the field just past SCRIPT_FIELD_RANGE, or in its outer band, before it
// tried the store [O: the user saw two mills on the Native Americans' fields,
// Heirs of Vinland]. Now no cell of the mill's outline stands on green land.
@(test)
a_mill_is_not_placed_on_its_farm_s_green_land :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	testing.expect(t, place_fixture(&f))
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
	testing.expect(t, player_view_field_ground(&view, 40, 20))
	testing.expect(t, !player_view_field_ground(&view, 40, 60))
	row: ^Player_Menu_House
	for &r in view.menu { if r.name == "mill_tent" { row = &r } }
	if !testing.expect(t, row != nil) { return }
	// The materials are not what this test is about.
	row.needed = {}
	script, _, _ := script_parse("(defrule (false) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	testing.expect(t, ai_place(a, &view, row))
	if !testing.expect_value(t, len(a.orders), 1) { return }
	order, ok := a.orders[0].(Command_Place_Site)
	if !testing.expect(t, ok) { return }
	testing.expectf(t, !player_view_footprint_green(&view, row.house, order.x, order.y), "mill at (%d, %d) stands on green land", order.x, order.y)
}

// A shepherd's site through the whole search (ai_place round the store, whose
// door is at (40, 62)): by a flock 14 steps east of the store it goes beside the
// flock, not at the nearest free cell with a sheep within SCRIPT_SHEEP_RANGE
// [O: verify18, f_010 player 0's huts went up by the store, 12-21 steps from
// their flock, and made about half the wool]. With the flock in the map's far
// corner, beyond that range of every cell of the near rings, the search goes
// on past them (ai_search_beyond, the user's rule: no limit) and the site
// still goes up beside it.
@(test)
a_shepherd_s_site_goes_beside_the_flock :: proc(t: ^testing.T) {
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		spawns := []Animal_Spawn{{job = ANIMAL_SHEEP, x = 54, y = 62, count = 2, source = 7}}
		testing.expect(t, place_fixture(&f, spawns = spawns))
		x, y, ok := place_try(&f, "shepherd_house")
		if testing.expect(t, ok) {
			testing.expectf(t, cell_steps(x, y, 54, 62) <= 5, "shepherd's site at (%d, %d), %d steps from the flock", x, y, cell_steps(x, y, 54, 62))
		}
	}
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		spawns := []Animal_Spawn{{job = ANIMAL_SHEEP, x = 78, y = 78, count = 2, source = 7}}
		testing.expect(t, place_fixture(&f, spawns = spawns))
		x, y, ok := place_try(&f, "shepherd_house")
		if testing.expect(t, ok) {
			testing.expectf(t, max(abs(x - 40), abs(y - 62)) > SCRIPT_SITE_REACH, "shepherd's site at (%d, %d) within the near rings", x, y)
			testing.expectf(t, cell_steps(x, y, 78, 78) <= SCRIPT_SHEEP_RANGE + 2, "shepherd's site at (%d, %d), %d steps from the flock", x, y, cell_steps(x, y, 78, 78))
		}
	}
}

// A dwelling goes where its families walk least, and off other tribes'
// houses [O: the user: residences close to the enemy bases, far from the food
// stores; optimise walking distances]. Store door (40, 62); an important
// worker's workplace door (`at`) at (8, 62) on the dry half, 32 cells west.
// - A one-family tent: by the workplace. Per meal the husband walks home
//   twice and his wife once to the store, so 2 x 0 + 32 beats 2 x 32 + 0.
// - A three-family house: by the store. The two other husbands' work is not
//   known and counts from the store: 2 x 32 + 7 x 0 beats 2 x 0 + 7 x 32.
// - A one-family tent for a workplace that runs dry (a fisher's tent): by the
//   store. One of his two trips counts from the store: 1 x 32 + 2 x 0 beats
//   1 x 0 + 2 x 32.
// - Round the store, with a neutral tribe's house 15 cells south of it: a spot
//   SCRIPT_HOSTILE_KEEP or more off that house, though nobody is hostile.
@(test)
a_dwelling_goes_where_its_families_walk_least :: proc(t: ^testing.T) {
	dwelling_try :: proc(f: ^Trades_Fixture, name: string, at: Maybe([2]int), other: Maybe([2]int), dries := false) -> (x, y: int, ok: bool) {
		view: Player_View
		defer destroy_player_view(&view)
		player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
		if p, has := other.?; has { append(&view.foreign_houses, Player_Foreign_House{workplace = -1, player = 1, x = p[0], y = p[1]}) }
		row: ^Player_Menu_House
		for &r in view.menu { if r.name == name { row = &r } }
		if row == nil { return }
		row.needed = {}
		script, _, _ := script_parse("(defrule (false) => (feed))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		if !ai_place(a, &view, row, at = at, at_dries = dries) || len(a.orders) != 1 { return }
		order := a.orders[0].(Command_Place_Site) or_return
		return order.x, order.y, true
	}
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		testing.expect(t, place_fixture(&f))
		// The door is two rows below the anchor.
		x, y, ok := dwelling_try(&f, "residence_tent", [2]int{8, 62}, nil)
		if testing.expect(t, ok) {
			testing.expectf(t, cell_steps(x, y + 2, 8, 62) < cell_steps(x, y + 2, 40, 62), "tent at (%d, %d) nearer the store than the workplace", x, y)
		}
		x, y, ok = dwelling_try(&f, "house_3", [2]int{8, 62}, nil)
		if testing.expect(t, ok) {
			testing.expectf(t, cell_steps(x, y + 2, 40, 62) < cell_steps(x, y + 2, 8, 62), "house at (%d, %d) nearer the workplace than the store", x, y)
		}
		x, y, ok = dwelling_try(&f, "residence_tent", [2]int{8, 62}, nil, dries = true)
		if testing.expect(t, ok) {
			testing.expectf(t, cell_steps(x, y + 2, 40, 62) < cell_steps(x, y + 2, 8, 62), "tent for a dry workplace at (%d, %d) nearer the workplace than the store", x, y)
		}
	}
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		testing.expect(t, place_fixture(&f))
		x, y, ok := dwelling_try(&f, "residence_tent", nil, [2]int{40, 75})
		if testing.expect(t, ok) {
			testing.expectf(t, cell_steps(x, y, 40, 75) > SCRIPT_HOSTILE_KEEP, "dwelling at (%d, %d), %d cells from the other tribe's house", x, y, cell_steps(x, y, 40, 75))
		}
	}
}

// A dead house is salvaged, and only then is a new site searched for [O: the
// user: "only after the building is emptied and salvaged, should a new spot be
// searched", which replaced "a building should only be torn down if a suitable
// replacement has been found"]. Player 0's fruit farm at (20, 70), a collector
// in it, has no bush within its search; or his shepherd's house there, a
// trainee in it, no sheep. The test plays the economy's part: a salvage target
// shows in the view, a demolished house leaves it.
// - It is targeted for salvage, takes nobody new, keeps its man, and, holding
//   nothing, comes down; no site goes up before.
// - Then bushes or sheep elsewhere: a site of its kind goes up by them; none
//   anywhere: none.
@(test)
a_dead_house_is_salvaged_before_a_new_site :: proc(t: ^testing.T) {
	Outcome :: struct {
		targeted, demolished, released, placed, placed_early: bool,
		site:                                                 [2]int,
		// Its free places once targeted (ai_open_places): none, so no man of
		// its trade is held out of the army for it (ai_recruit_for).
		open:                                                 int,
	}
	run :: proc(t: ^testing.T, house_line, creature_line, house: string, placements: []Trades_Placement = nil, spawns: []Animal_Spawn = nil) -> (o: Outcome) {
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		mission := make([dynamic]Cif_Line, context.temp_allocator)
		append(&mission, ..place_mission_lines)
		append(&mission, Cif_Line{kind = 2, text = house_line}, Cif_Line{kind = 2, text = creature_line}, Cif_Line{kind = 2, text = "SetCreatureWork 20 72 20 70"})
		if !testing.expect(t, place_fixture(&f, mission[:], placements, spawns)) { return }
		view: Player_View
		defer destroy_player_view(&view)
		player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
		for &r in view.menu { r.needed = {} }
		workplace := -1
		for &h in view.houses { if h.name == house { workplace = h.workplace } }
		if !testing.expect(t, workplace >= 0) { return }
		script, _, _ := script_parse("(defrule (true) => (demolish-exhausted))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		a.next_staff, a.next_homes = 1e9, 1e9
		dead := 10 + SCRIPT_GROUND_PERIOD + f64(a.sn[.Ground_Memory]) + 20
		for seconds in ([]f64{10, dead, dead + 1, dead + 2}) {
			view.seconds = seconds
			for order in script_think(a, &view) {
				#partial switch c in order {
				case Command_Salvage:
					if c.workplace != workplace || !c.on { continue }
					o.targeted = true
					for &h in view.houses {
						if h.workplace != workplace { continue }
						h.salvage = true
						o.open = ai_open_places(a, &view, &h)
					}
				case Command_Demolish:
					if c.workplace != workplace { continue }
					o.demolished = true
					for h, i in view.houses { if h.workplace == workplace { ordered_remove(&view.houses, i); break } }
				case Command_Detach_Workplace:
					o.released = true
				case Command_Place_Site:
					o.placed, o.site = true, {c.x, c.y}
					if !o.demolished { o.placed_early = true }
				}
			}
		}
		return
	}
	FARM :: "SetHouse 0 \"berrycollector_house\" 20 70 1"
	COLLECTOR :: "SetCreature 0 9 20 72 1"
	SHEPHERD :: "SetHouse 0 \"shepherd_house\" 20 70 1"
	TRAINEE :: "SetCreature 0 63 20 72 1"
	salvaged :: proc(t: ^testing.T, o: Outcome) {
		testing.expect(t, o.targeted && o.demolished && !o.released && !o.placed_early)
		testing.expect_value(t, o.open, 0)
	}
	{
		// 12 ripe bushes 42 or more steps east of its door.
		bushes := make([dynamic]Trades_Placement, context.temp_allocator)
		for i in 0 ..< 12 { append(&bushes, Trades_Placement{x = 62 + 2 * (i % 6), y = 50 + 2 * (i / 6), name = "berry 01a 03"}) }
		o := run(t, FARM, COLLECTOR, "berrycollector_house", placements = bushes[:])
		salvaged(t, o)
		testing.expect(t, o.placed)
		testing.expectf(t, cell_steps(o.site.x, o.site.y, 67, 51) <= 24, "new fruit farm at (%d, %d)", o.site.x, o.site.y)
	}
	{
		o := run(t, FARM, COLLECTOR, "berrycollector_house")
		salvaged(t, o)
		testing.expect(t, !o.placed)
	}
	{
		spawns := []Animal_Spawn{{job = ANIMAL_SHEEP, x = 72, y = 62, count = 2, source = 7}}
		o := run(t, SHEPHERD, TRAINEE, "shepherd_house", spawns = spawns)
		salvaged(t, o)
		testing.expect(t, o.placed)
		// The near rings are searched first, as for every site: by the flock,
		// within SCRIPT_SHEEP_RANGE, at the near rings' edge.
		testing.expectf(t, cell_steps(o.site.x, o.site.y, 72, 62) <= SCRIPT_SHEEP_RANGE, "new shepherd's house at (%d, %d)", o.site.x, o.site.y)
	}
	{
		o := run(t, SHEPHERD, TRAINEE, "shepherd_house")
		salvaged(t, o)
		testing.expect(t, !o.placed)
	}
}

// A dead house targeted for salvage that holds goods with no man of its own
// gets a free man to carry them out (ai_salvage_man): it takes nobody new, and
// store carriers fetch only within their store's range, so a far one stood full
// for good [I: from the code]. Player 0's fruit farm at (20, 70) has no bush in
// its search and nobody in it; a free collector stands by. The test plays the
// economy's part, as above.
// - Holding a good with nobody: the collector is sent in, and it stands.
// - With him in it: nobody else is sent, and it stands while it holds the good.
// - Empty: it comes down.
@(test)
an_unmanned_salvage_house_gets_a_man_to_empty_it :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	mission := make([dynamic]Cif_Line, context.temp_allocator)
	append(&mission, ..place_mission_lines)
	append(&mission, Cif_Line{kind = 2, text = "SetHouse 0 \"berrycollector_house\" 20 70 1"}, Cif_Line{kind = 2, text = "SetCreature 0 9 20 72 1"})
	if !testing.expect(t, place_fixture(&f, mission[:])) { return }
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
	for &r in view.menu { r.needed = {} }
	farm := -1
	for &h, i in view.houses { if h.name == "berrycollector_house" { farm = i } }
	if !testing.expect(t, farm >= 0) { return }
	workplace := view.houses[farm].workplace
	testing.expect_value(t, view.houses[farm].workers, 0)
	collector := -1
	for &s in view.settlers { if s.job == 9 && s.workplace < 0 { collector = s.settler } }
	if !testing.expect(t, collector >= 0) { return }
	script, _, _ := script_parse("(defrule (true) => (demolish-exhausted))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes = 1e9, 1e9
	Turn :: struct { targeted, demolished: bool, sent: int, by: int }
	think :: proc(a: ^Script_Ai, view: ^Player_View, workplace: int, seconds: f64) -> (o: Turn) {
		view.seconds = seconds
		o.by = -1
		for order in script_think(a, view) {
			#partial switch c in order {
			case Command_Salvage:
				if c.workplace == workplace && c.on { o.targeted = true }
			case Command_Demolish:
				if c.workplace == workplace { o.demolished = true }
			case Command_Assign_Workplace:
				if c.workplace == workplace { o.sent += 1; o.by = c.settler }
			}
		}
		return
	}
	dead := 10 + SCRIPT_GROUND_PERIOD + f64(a.sn[.Ground_Memory]) + 20
	think(a, &view, workplace, 10)
	o := think(a, &view, workplace, dead)
	testing.expect(t, o.targeted && !o.demolished && o.sent == 0)
	view.houses[farm].salvage = true
	view.houses[farm].stock.tenths[GOOD_FOOD] = 10
	o = think(a, &view, workplace, dead + 1)
	testing.expect(t, !o.demolished)
	testing.expect_value(t, o.sent, 1)
	testing.expect_value(t, o.by, collector)
	// He is in it now.
	view.houses[farm].workers = 1
	for &s in view.settlers { if s.settler == collector { s.workplace, s.slot = workplace, .Worker } }
	o = think(a, &view, workplace, dead + 2)
	testing.expect(t, !o.demolished && o.sent == 0)
	view.houses[farm].stock.tenths[GOOD_FOOD] = 0
	o = think(a, &view, workplace, dead + 3)
	testing.expect(t, o.demolished)
}

// A player with no store builds one, paid for or not (store-count, build-store,
// ai_storeless_store): one that fell to an attack was never rebuilt
// [O: verify24, f_010 player 0; research/ai/hunters_without_store.md]. It goes
// up where his people stand (ai_people_middle), not by the house listed first,
// the farm 34 cells off [O: the user's game, the Native Americans' new store
// by a hunter's tent 55 cells from his people]. With his store standing the
// rule places nothing.
@(test)
a_player_without_a_store_builds_one :: proc(t: ^testing.T) {
	run :: proc(t: ^testing.T, with_store: bool) -> (placed: bool, x, y: int) {
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		mission := make([dynamic]Cif_Line, context.temp_allocator)
		for line in place_mission_lines {
			if !with_store && line.text == "SetHouse 0 \"stock_tent\" 40 60 1" { continue }
			append(&mission, line)
		}
		// Two of his three people stand where the store stood.
		append(&mission, Cif_Line{kind = 2, text = "SetCreature 0 0 44 64 1"})
		if !testing.expect(t, place_fixture(&f, mission[:])) { return }
		view: Player_View
		defer destroy_player_view(&view)
		player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
		store := -1
		for &r in view.menu {
			r.needed = {}
			// A store tent's cost, 3 wood and a pelt, none of which he holds.
			if r.kind == .Storage { r.needed = {3, 0, 0, 1, 0}; store = r.house }
		}
		if !testing.expect(t, store >= 0) { return }
		testing.expect_value(t, view.goods[GOOD_WOOD], 0)
		script, _, _ := script_parse("(defrule (store-count == 0) => (build-store))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		a.next_staff, a.next_homes = 1e9, 1e9
		view.seconds = 10
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Place_Site); ok && c.house == store { placed, x, y = true, c.x, c.y }
		}
		return
	}
	placed, x, y := run(t, false)
	testing.expect(t, placed)
	// By his people at (40-44, 64), not by the farm at (40, 26), the only
	// house left.
	if placed { testing.expectf(t, cell_steps(x, y, 40, 64) <= 12 && cell_steps(x, y, 40, 26) > 20, "store site at (%d, %d)", x, y) }
	placed, _, _ = run(t, true)
	testing.expect(t, !placed)
}

// A tribe whose only woodcutter's tent is dead (no tree within its search) may
// place a new one it cannot pay for, as a tribe with none may
// (ai_first_wood_hut): the dead tent stands until a replacement is found, and
// counting it left tribes without wood [O: verify23, f_005's players 1 and 4
// went 161-200 minutes with no wood to fetch in five of six games, 3-33 in
// base20]. The kit reach check (`a` nil) still counts it.
@(test)
a_dead_wood_hut_is_no_wood_hut :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	mission := make([dynamic]Cif_Line, context.temp_allocator)
	append(&mission, ..place_mission_lines)
	append(&mission, Cif_Line{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 70 1"}, Cif_Line{kind = 2, text = "SetCreature 0 7 20 72 1"}, Cif_Line{kind = 2, text = "SetCreatureWork 20 72 20 70"})
	if !testing.expect(t, place_fixture(&f, mission[:])) { return }
	// No tree stands on the map; wood is a land good all the same.
	f.economy.gatherable[GOOD_WOOD] = true
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
	row: ^Player_Menu_House
	for &r in view.menu { if r.name == "woodworker_tent" { row = &r } }
	if !testing.expect(t, row != nil) { return }
	workplace := -1
	for &h in view.houses { if h.name == "woodworker_tent" { workplace = h.workplace } }
	if !testing.expect(t, workplace >= 0) { return }
	script, _, _ := script_parse("(defrule (false) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes = 1e9, 1e9
	view.seconds = 10
	script_think(a, &view)
	testing.expect(t, !ai_land_dead(a, &view, workplace))
	testing.expect(t, !ai_first_wood_hut(a, &view, row))
	view.seconds = 10 + SCRIPT_GROUND_PERIOD + f64(a.sn[.Ground_Memory]) + 20
	script_think(a, &view)
	testing.expect(t, ai_land_dead(a, &view, workplace))
	testing.expect(t, ai_first_wood_hut(a, &view, row))
	testing.expect(t, !ai_first_wood_hut(nil, &view, row))
}

// A shepherd's house (the trades fixture's, at (20, 20), a trainee in it):
// - a second one finds no site by sheep the first already reaches, but one by
//   sheep it does not;
// - with sheep, woolly or shorn, within its shepherd's search it is live, even
//   sheep too far for a new site's; with none there for ground-memory seconds it
//   is dead (whether it comes down: a_dead_house_comes_down_only_with_a_replacement);
// - with no sheep on the map wool is out of a kit's reach (No_Sheep).
// [O: verify16, 13 of 27 shepherds' houses stood with no sheep in reach; f_005
// seed 2 player 1 put three on the same few sheep; the user saw useless
// shepherds' houses.]
@(test)
a_shepherd_s_house_stands_by_sheep_and_comes_down_without_them :: proc(t: ^testing.T) {
	// Away: sheep beyond the shepherd's search (SCRIPT_GATHER_SEARCH).
	Case :: enum { Near, Far, Away, Shorn, None }
	build :: proc(f: ^Trades_Fixture, c: Case) -> bool {
		lines := trades_mission("shepherd_house", JOB_SHEPHERD_TRAINEE)
		spawns := make([dynamic]Animal_Spawn, context.temp_allocator)
		if c == .Near || c == .Shorn { append(&spawns, Animal_Spawn{job = ANIMAL_SHEEP, x = 23, y = 24, count = 2, source = 7}) }
		if c == .Far { append(&spawns, Animal_Spawn{job = ANIMAL_SHEEP, x = 40, y = 40, count = 2, source = 7}) }
		if c == .Away { append(&spawns, Animal_Spawn{job = ANIMAL_SHEEP, x = 80, y = 80, count = 2, source = 7}) }
		if !build_trades_fixture(f, lines[:], Trades_Setup{size = c == .Away ? 90 : 50, water = 6, food = 4, spawns = spawns[:]}) { return false }
		if c == .Shorn { for i in 0 ..< len(f.economy.animals.animals) { animal_set_job(&f.economy, i, ANIMAL_SHEEP_NUDE) } }
		return true
	}
	// A second shepherd's site test (ai_find_site's) at a cell beside the
	// case's sheep: sheep within SCRIPT_SHEEP_RANGE that no shepherd's house of
	// his reaches. (This fixture's window does not offer the house, so the ring
	// search itself is not run here.)
	site :: proc(t: ^testing.T, c: Case) -> bool {
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		if !testing.expect(t, build(&f, c)) { return false }
		view: Player_View
		defer destroy_player_view(&view)
		player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
		if !testing.expect_value(t, len(view.houses), 1) || !testing.expect(t, ai_shears(view.houses[0].jobs)) { return false }
		doors := make([dynamic][2]int, context.temp_allocator)
		ai_shepherd_doors(&view, &doors)
		testing.expect_value(t, len(doors), 1)
		x, y := c == .Far ? 38 : 25, c == .Far ? 38 : 26
		testing.expect(t, c == .None || player_view_sheep_count(&view, x, y, SCRIPT_SHEEP_RANGE) > 0)
		return player_view_sheep_count(&view, x, y, SCRIPT_SHEEP_RANGE, doors[:], SCRIPT_SHEEP_REACH) > 0
	}
	{
		row := Player_Menu_House{name = "shepherd_house"}
		job_set_insert(&row.jobs, JOB_SHEPHERD_TRAINEE)
		resource, has := ai_site_resource(&row).?
		testing.expect(t, has && resource == .Sheep)
		testing.expect(t, ai_food_resource(&row) == nil)
	}
	// The house is dead after two passes of demolish-exhausted, the second
	// after ground-memory seconds.
	dead :: proc(t: ^testing.T, c: Case) -> bool {
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		if !testing.expect(t, build(&f, c)) { return false }
		view: Player_View
		defer destroy_player_view(&view)
		player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
		script, _, _ := script_parse("(defrule (true) => (demolish-exhausted))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		a.next_staff, a.next_homes = 1e9, 1e9
		for seconds in ([]f64{10, 10 + SCRIPT_GROUND_PERIOD + f64(a.sn[.Ground_Memory]) + 20}) {
			view.seconds = seconds
			script_think(a, &view)
		}
		return ai_land_dead(a, &view, view.houses[0].workplace)
	}
	testing.expect(t, !site(t, .Near))
	testing.expect(t, site(t, .Far))
	testing.expect(t, !site(t, .None))
	testing.expect(t, !dead(t, .Near))
	testing.expect(t, !dead(t, .Shorn))
	testing.expect(t, !dead(t, .Far))
	testing.expect(t, dead(t, .Away))
	testing.expect(t, dead(t, .None))
	{
		f: Trades_Fixture
		defer destroy_trades_fixture(&f)
		testing.expect(t, build(&f, .None))
		view: Player_View
		defer destroy_player_view(&view)
		player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
		testing.expect(t, !player_view_any_sheep(&view))
		proven: Good_Mask
		ai_kit_reach_why = {}
		testing.expect(t, !ai_kit_house_reachable(&view, "shepherd_house", 0, &proven))
		testing.expect_value(t, ai_kit_reach_why.fail, Kit_Reach_Fail.No_Sheep)
	}
}

// A huntsman's tent (the trades fixture's, at (20, 20), 3 places) takes no
// more hunters than the game its hunters can reach, one at least, and gives
// back the men beyond it once that has lasted SCRIPT_CREW_MEMORY seconds [O:
// the user saw 6 hunters of two tents chase one respawned rabbit].
@(test)
a_huntsman_s_tent_takes_no_more_hunters_than_its_game :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 25, y = 25, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, &f.session, &f.economy, &f.jobs.houses, nil, nil)
	if !testing.expect_value(t, len(view.houses), 1) { return }
	h := &view.houses[0]
	testing.expect_value(t, h.places, 3)
	testing.expect(t, ai_makes_food(h))
	dx, dy, _ := player_view_door(&view, h.workplace)
	game := player_view_game_count(&view, dx, dy, SCRIPT_HUNT_REACH)
	testing.expect_value(t, game, 1)
	testing.expect_value(t, player_view_game_count(&view, 45, 45, 5), 0)
	script, _, _ := script_parse("(defrule (false) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view.seconds = 100
	append(&a.ground, Script_Ground{workplace = h.workplace, seen = 100, hunts = true, game = game, rich = 80})
	// One rabbit: one hunter.
	testing.expect_value(t, ai_open_places(a, &view, h), 1)
	h.workers = 3
	testing.expect(t, !ai_crew_over(a, &view, h))
	view.seconds = 111
	a.ground[0].seen = 111
	testing.expect(t, ai_crew_over(a, &view, h))
	h.workers = 1
	testing.expect(t, !ai_crew_over(a, &view, h))
	// Four animals: every place; none: still one, until the ground is dead.
	a.ground[0].game = 4
	testing.expect_value(t, ai_open_places(a, &view, h), 3)
	a.ground[0].game = 0
	testing.expect_value(t, ai_open_places(a, &view, h), 1)
	view.seconds = 111 + f64(a.sn[.Ground_Memory]) + 1
	testing.expect_value(t, ai_open_places(a, &view, h), 0)
}
