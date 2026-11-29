package cultures

import "core:testing"

// Construction (economy_construction.odin): the build menu and its unlocks,
// each placement rule, the site's steps and goods order, builders, completion,
// refunds, repair, and the commands' refusals.
//
// The fixture: an 80 x 80 flat map. Player 0 has a store at (40, 46) holding
// wood, stone, pelt and grain, and two builder trainees at (30, 46) and
// (32, 46); player 1 has nobody. A tent (set 0: wood x3, pelt; BuildTime 30
// → 32) has a 5-cell-wide footprint round its anchor and its door at row +2.

@(private = "file")
construction_creature_lines := []Cif_Line{
		{kind = 1, text = "view_only"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"civilian\""}, {kind = 2, text = "MasterJob 0"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "AllowsJobType 55"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"constructionworker_trainee\""}, {kind = 2, text = "MasterJob 55"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "EducatesJobType 11"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"constructionworker_master\""}, {kind = 2, text = "MasterJob 11"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"hunter_master\""}, {kind = 2, text = "MasterJob 12"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woodworker_trainee\""}, {kind = 2, text = "MasterJob 50"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woman_01\""}, {kind = 2, text = "MasterJob 1"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 8"},
}

@(private = "file")
construction_house_lines := []Cif_Line{
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"build_tent\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"},
		{kind = 2, text = "State 2 4"}, {kind = 2, text = "ConstructionSet 0"}, {kind = 2, text = "BuildTime 30"}, {kind = 2, text = "BuildGroundDeltaHeight 20"},
		{kind = 2, text = "Inhabitant 50"}, {kind = 2, text = "NumberOfWorkers 1"}, {kind = 2, text = "Stock 1 1 20 1 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"stock_tent\""}, {kind = 2, text = "State 2 4 8"}, {kind = 2, text = "Level 1"}, {kind = 2, text = "Inhabitant 60"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"well_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 4 16"}, {kind = 2, text = "ConstructionSet 0"}, {kind = 2, text = "BuildTime 30"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"big_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "EntryPoint 0 2"}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "ConstructionSet 2"}, {kind = 2, text = "BuildTime 30"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"hq_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 2 4 8 128"}, {kind = 2, text = "Level 2"}, {kind = 2, text = "ConstructionSet 4"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"locked_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "BuildTime 30"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"chain_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "BuildTime 30"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"plain_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 2"}, {kind = 2, text = "BuildTime 30"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"merchant_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "BuildTime 30"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"maya_house\""}, {kind = 2, text = "TempLandscape \"tent_ls\""}, {kind = 2, text = "State 2 4"}, {kind = 2, text = "BuildTime 30"},
}

CONSTRUCTION_TENT :: 0
CONSTRUCTION_STORE :: 1
CONSTRUCTION_WELL :: 2
CONSTRUCTION_BIG :: 3
CONSTRUCTION_HQ :: 4
CONSTRUCTION_LOCKED :: 5
CONSTRUCTION_CHAIN :: 6
CONSTRUCTION_PLAIN :: 7
CONSTRUCTION_MERCHANT :: 8
CONSTRUCTION_MAYA :: 9

@(private = "file")
construction_tribe_lines := []Cif_Line{
		{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 0"},
		{kind = 2, text = "AllowedHouses \"build_tent\" \"stock_tent\" \"well_house\" \"big_house\" \"hq_house\" \"locked_house\" \"chain_house\" \"plain_house\" \"merchant_house\""},
		{kind = 2, text = "StartHouses \"build_tent\" \"stock_tent\" \"well_house\" \"big_house\" \"hq_house\" \"plain_house\" \"merchant_house\""},
		{kind = 2, text = "JobsAllowsHouse 12 \"locked_house\""},
		{kind = 2, text = "HouseNeedsHouses \"chain_house\" 2 \"build_tent\" \"locked_house\""},
		{kind = 2, text = "AllowedJobs 0 99"},
		// A tribe of its own houses: the Viking list offers it none.
		{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 2"},
		{kind = 2, text = "AllowedHouses \"maya_house\" \"build_tent\""},
		{kind = 2, text = "StartHouses \"maya_house\""},
		{kind = 2, text = "AllowedJobs 0 99"},
}

@(private = "file")
construction_landscape_lines := []Cif_Line{
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_wood01\""}, {kind = 2, text = "Mode 11"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_wood02\""}, {kind = 2, text = "Mode 11"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"tent_ls\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "BaseArea -1 0 3"}, {kind = 2, text = "BaseArea -1 1 2"},
		{kind = 2, text = "ExtendedArea -2 -1 5"}, {kind = 2, text = "ExtendedArea -2 0 5"}, {kind = 2, text = "ExtendedArea -2 1 4"}, {kind = 2, text = "ExtendedArea -1 2 3"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"rock\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "BaseArea 0 0 1"}, {kind = 2, text = "ExtendedArea -1 0 3"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"flowers\""}, {kind = 2, text = "Mode 0"}, {kind = 2, text = "ExtendedArea -1 0 3"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grass\""}, {kind = 2, text = "Mode 0"},
}

@(private = "file")
construction_level_lines := []Cif_Line{
	{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 0"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 20"},
}

@(private = "file")
construction_mission_lines := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"stock_tent\" 40 46 1"},
		{kind = 2, text = "AddHouseStock 40 46 1 10"},
		{kind = 2, text = "AddHouseStock 40 46 0 6"},
		{kind = 2, text = "AddHouseStock 40 46 4 5"},
		{kind = 2, text = "AddHouseStock 40 46 6 5"},
		{kind = 2, text = "SetCreature 0 55 30 46 1"},
		{kind = 2, text = "SetCreature 0 55 32 46 1"},
		{kind = 2, text = "SetCreature 0 50 34 46 1"},
}

@(private = "file")
Construction_Fixture :: struct {
	base:       ^Economy_Fixture,
	land_data:  [dynamic]u8,
	landscape:  Landscape_Set,
	names:      [dynamic]int,
	placements: [dynamic]Landscape_Placement,
	cells:      [dynamic][2]int,
	speeds:     [dynamic]f32,
	heights:    []u8,
	world:      Player_World,
}

@(private = "file")
construction_fixture :: proc(t: ^testing.T, f: ^Construction_Fixture) -> bool {
	f.base = new(Economy_Fixture)
	error: Definition_Error
	f.base.jobs, error = build_job_fixture(construction_creature_lines, construction_house_lines, construction_level_lines, construction_tribe_lines)
	if error != .None { testing.expectf(t, false, "job fixture: %v", error); return false }
	good_lines := economy_good_lines()
	f.base.goods_data = make_cif_text_fixture(good_lines[:])
	f.base.goods, error = parse_goods(f.base.goods_data[:])
	if error != .None { return false }
	f.base.mission_data = make_cif_text_fixture(construction_mission_lines)
	mission_error: Mission_Error
	f.base.mission, mission_error = parse_mission(f.base.mission_data[:])
	if mission_error != .None { return false }
	if begin_job_session(&f.base.session, &f.base.mission, &f.base.jobs.creatures, &f.base.jobs.houses, f.base.jobs.level_data[:], f.base.jobs.tribe_data[:]) != .None { return false }
	begin_economy(&f.base.economy, &f.base.session, &f.base.mission, &f.base.jobs.houses, &f.base.goods)
	f.land_data = make_cif_text_fixture(construction_landscape_lines)
	landscape_error: Landscape_Error
	f.landscape, landscape_error = parse_landscape(f.land_data[:])
	if landscape_error != .None { testing.expectf(t, false, "landscape: %v", landscape_error); return false }
	grass, _ := find_landscape(&f.landscape, "grass")
	rock, _ := find_landscape(&f.landscape, "rock")
	flowers, _ := find_landscape(&f.landscape, "flowers")
	f.names = make([dynamic]int)
	append(&f.names, grass, rock, flowers)
	f.placements = make([dynamic]Landscape_Placement)
	// Grass inside the tent's BaseArea at (30, 40); a rock at (50, 40);
	// flowers (an ExtendedArea alone) at (70, 40).
	append(&f.placements, Landscape_Placement{x = 31, y = 40, name_id = 0}, Landscape_Placement{x = 50, y = 40, name_id = 1}, Landscape_Placement{x = 70, y = 40, name_id = 2})
	f.cells = make([dynamic][2]int)
	f.speeds = make([dynamic]f32)
	for settler in f.base.session.settlers {
		append(&f.cells, [2]int{settler.x, settler.y})
		append(&f.speeds, 0.5)
	}
	f.heights = make([]u8, 40 * 40)
	begin_economy_world(&f.base.economy, &f.base.session, &f.base.jobs.houses, &f.base.goods, Economy_World{
		width = 80, height = 80,
		landscape = &f.landscape,
		placements = f.placements[:],
		element_for_name = f.names[:],
		cells = f.cells[:],
		speeds = f.speeds[:],
		heights = f.heights,
	})
	f.world = Player_World{session = &f.base.session, economy = &f.base.economy, houses = &f.base.jobs.houses}
	return true
}

@(private = "file")
construction_fixture_destroy :: proc(f: ^Construction_Fixture) {
	destroy_economy_fixture(f.base)
	destroy_landscape_set(&f.landscape)
	delete(f.land_data)
	delete(f.names)
	delete(f.placements)
	delete(f.cells)
	delete(f.speeds)
	delete(f.heights)
}

@(private = "file")
construction_run :: proc(f: ^Construction_Fixture, seconds: f64) {
	for _ in 0 ..< int(seconds * 60) {
		economy_step(&f.base.economy, &f.base.session, &f.base.jobs.houses, &f.landscape)
	}
}

@(private = "file")
construction_expect :: proc(t: ^testing.T, world: ^Player_World, player: int, command: Player_Command, want: Command_Refusal, loc := #caller_location) {
	ok, reason := player_command_apply(world, player, command)
	testing.expect_value(t, reason, want, loc = loc)
	testing.expect_value(t, ok, want == .None, loc = loc)
}

@(test)
construction_menu_follows_the_tribe_and_its_unlocks :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session, houses := &f.base.economy, &f.base.session, &f.base.jobs.houses
	menu := make([dynamic]int)
	defer delete(menu)
	construction_menu(economy, session, houses, 0, &menu)
	// StartHouses with State 4, in the Viking list's order; plain_house lacks
	// State 4, merchant_house is left out of the list, locked_house waits.
	testing.expect_value(t, len(menu), 5)
	want := [5]int{CONSTRUCTION_TENT, CONSTRUCTION_STORE, CONSTRUCTION_WELL, CONSTRUCTION_BIG, CONSTRUCTION_HQ}
	for house, i in want { if i < len(menu) { testing.expect_value(t, menu[i], house) } }
	testing.expect(t, !construction_house_in_menu(economy, session, houses, 0, CONSTRUCTION_LOCKED))
	testing.expect(t, !construction_house_in_menu(economy, session, houses, 0, CONSTRUCTION_CHAIN))
	// A settler gains the hunter master's job: JobsAllowsHouse unlocks the
	// house for good, and HouseNeedsHouses (with its count) the chained one.
	session.settlers[2].jobs.job = 12
	construction_run(&f, 1.0 / 60)
	testing.expect(t, construction_house_in_menu(economy, session, houses, 0, CONSTRUCTION_LOCKED))
	testing.expect(t, construction_house_in_menu(economy, session, houses, 0, CONSTRUCTION_CHAIN))
	session.settlers[2].jobs.job = 50
	testing.expect(t, construction_house_in_menu(economy, session, houses, 0, CONSTRUCTION_LOCKED))
	// ForbidHouse hides a house whatever unlocks it.
	append(&session.tribes[0].forbidden_houses, "build_tent")
	testing.expect(t, !construction_house_in_menu(economy, session, houses, 0, CONSTRUCTION_TENT))
	// A tribe whose AllowedHouses are its own gets only the Viking houses it
	// shares, and those once unlocked: here AllowHouse.
	session.tribes[1].tribe = 2
	construction_menu(economy, session, houses, 1, &menu)
	testing.expect_value(t, len(menu), 0)
	append(&session.tribes[1].allowed_houses, "build_tent")
	construction_menu(economy, session, houses, 1, &menu)
	testing.expect_value(t, len(menu), 1)
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, session, economy, houses, nil, nil)
	testing.expect_value(t, len(view.build_menu), 6)
}

@(test)
construction_placement_checks_each_rule :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session, houses := &f.base.economy, &f.base.session, &f.base.jobs.houses
	world := &f.world
	check :: proc(f: ^Construction_Fixture, player, house, x, y: int) -> Command_Refusal {
		return construction_check_place(&f.base.economy, &f.base.session, &f.base.jobs.houses, player, house, x, y)
	}
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 30, 40), Command_Refusal.None)
	// Any cell may hold an anchor, not only a terrain point's own cell (the
	// original's lattice: y even, x even on rows y % 4 == 0, odd on rows
	// y % 4 == 2) [O: the user].
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 31, 40), Command_Refusal.None)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 30, 41), Command_Refusal.None)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 30, 42), Command_Refusal.None)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 31, 42), Command_Refusal.None)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 200, 40), Command_Refusal.Off_Map)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_LOCKED, 30, 40), Command_Refusal.Not_In_Menu)
	testing.expect_value(t, check(&f, 0, -1, 30, 40), Command_Refusal.No_House)
	// The rock's BaseArea inside the tent's ExtendedArea; the flowers'
	// ExtendedArea under the tent's BaseArea.
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 52, 40), Command_Refusal.Ground_Blocked)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 70, 40), Command_Refusal.Area_Blocked)
	// Off buildable ground (water: the map's sfgm bit 1 clear).
	economy.grid.flags[39 * 80 + 12] |= WALK_WATER | WALK_BLOCKED | WALK_UNBUILDABLE
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 12, 40), Command_Refusal.Ground_Blocked)
	// A BaseArea cell more than BuildGroundDeltaHeight from the anchor:
	// (21, 40) lies between points (10, 20) and (11, 20).
	f.heights[20 * 40 + 11] = 100
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 20, 40), Command_Refusal.Too_Steep)
	// The ground overlay's per-cell mark: with only the tent to build, the
	// anchor it is too steep for is marked, flat ground is not, and no menu
	// marks nothing.
	tent := []int{CONSTRUCTION_TENT}
	testing.expect(t, !construction_slope_fits(economy, houses, CONSTRUCTION_TENT, 20, 40))
	testing.expect(t, construction_cell_steep(economy, houses, tent, 20, 40))
	testing.expect(t, !construction_cell_steep(economy, houses, tent, 30, 40))
	testing.expect(t, !construction_cell_steep(economy, houses, {}, 20, 40))
	f.heights[20 * 40 + 11] = 40
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 20, 40), Command_Refusal.None)
	testing.expect(t, !construction_cell_steep(economy, houses, tent, 20, 40))
	// A well needs ground water 10 round it, or ground its site can dig water
	// holes in (the user's rule): refused only where no hole may go (every
	// cell marked, as a road).
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_WELL, 30, 24), Command_Refusal.None)
	for i in 0 ..< len(economy.roads) / 2 { economy.roads[2 * i] = 0x01 }
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_WELL, 30, 24), Command_Refusal.No_Water)
	for &w in economy.ground.water { w = 12 }
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_WELL, 30, 24), Command_Refusal.None)
	for &r in economy.roads { r = 0 }
	// Player 1 has no creature within 40 cells; far from player 0's people
	// player 0 is refused too.
	testing.expect_value(t, check(&f, 1, CONSTRUCTION_TENT, 30, 40), Command_Refusal.Too_Far)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 34, 8), Command_Refusal.None)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 70, 8), Command_Refusal.Too_Far)
	// A footprint reaching off the map is not buildable ground.
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 34, 0), Command_Refusal.Ground_Blocked)
	// The command refuses exactly as the check, and a refusal changes nothing.
	before := len(session.workplaces)
	construction_expect(t, world, 0, Command_Place_Site{house = CONSTRUCTION_TENT, x = 52, y = 40}, .Ground_Blocked)
	construction_expect(t, world, 1, Command_Place_Site{house = CONSTRUCTION_TENT, x = 30, y = 40}, .Too_Far)
	testing.expect_value(t, len(session.workplaces), before)
	testing.expect_value(t, len(economy.stocks), before)
	construction_expect(t, world, 0, Command_Place_Site{house = CONSTRUCTION_TENT, x = 30, y = 40}, .None)
	testing.expect_value(t, len(session.workplaces), before + 1)
	// Its footprint now blocks a second site there and next to it.
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 30, 40), Command_Refusal.Ground_Blocked)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 32, 40), Command_Refusal.Ground_Blocked)
	testing.expect_value(t, check(&f, 0, CONSTRUCTION_TENT, 34, 40), Command_Refusal.None)
	// Without a world the command is refused.
	bare := Player_World{session = session, houses = houses}
	construction_expect(t, &bare, 0, Command_Place_Site{house = CONSTRUCTION_TENT, x = 30, y = 40}, .No_Economy)
}

// Brain v2's site search (computer_brain2.odin) picks only anchors the
// preview accepts (player_view_check_place), nearest the store first, and
// skips a type whose resource the map does not show.
@(test)
brain2_site_search_uses_the_preview_check :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session, houses := &f.base.economy, &f.base.session, &f.base.jobs.houses
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, session, economy, houses, nil, nil)
	// The build window's row: the tent's set 0, wood x3 and a pelt.
	testing.expect(t, len(view.menu) > 0 && view.menu[0].house == CONSTRUCTION_TENT)
	if len(view.menu) > 0 { testing.expect(t, view.menu[0].needed == [CONSTRUCTION_SLOTS]int{3, 0, 0, 1, 0}) }
	x, y, found := brain2_find_site(&view, CONSTRUCTION_TENT, 40, 46, nil)
	testing.expect(t, found)
	testing.expect_value(t, construction_check_place(economy, session, houses, 0, CONSTRUCTION_TENT, x, y), Command_Refusal.None)
	testing.expect(t, max(abs(x - 40), abs(y - 46)) >= BRAIN2_SITE_NEAR)
	// Once a site stands there, the next search takes another accepted anchor.
	construction_expect(t, &f.world, 0, Command_Place_Site{house = CONSTRUCTION_TENT, x = x, y = y}, .None)
	player_view_build(&view, 0, session, economy, houses, nil, nil)
	x2, y2, found2 := brain2_find_site(&view, CONSTRUCTION_TENT, 40, 46, nil)
	testing.expect(t, found2 && (x2 != x || y2 != y))
	testing.expect_value(t, construction_check_place(economy, session, houses, 0, CONSTRUCTION_TENT, x2, y2), Command_Refusal.None)
	// No game and no fish on this map: a hunter's or fisher's site is not found.
	_, _, found3 := brain2_find_site(&view, CONSTRUCTION_TENT, 40, 46, Player_Map_Resource.Game)
	testing.expect(t, !found3)
	testing.expect(t, !player_view_resource_near(&view, .Fish, 40, 46, 10))
	// Brain v3's wider rings (Q3', G1) keep the same rules: an anchor beyond
	// brain v2's reach that the preview accepts, and none for a hunter here.
	if fx, fy, ffound := brain3_find_far(&view, CONSTRUCTION_TENT, 40, 46); ffound {
		testing.expect(t, max(abs(fx - 40), abs(fy - 46)) > BRAIN2_SITE_REACH)
		testing.expect_value(t, construction_check_place(economy, session, houses, 0, CONSTRUCTION_TENT, fx, fy), Command_Refusal.None)
	}
	_, _, far_game := brain3_find_far(&view, CONSTRUCTION_TENT, 40, 46, Player_Map_Resource.Game)
	testing.expect(t, !far_game)
}

@(test)
a_builder_picks_up_a_fallen_log_when_no_store_holds_wood :: proc(t: ^testing.T) {
	// The store has no wood: the builders take the wood lying near the site
	// to it instead of waiting.
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	wood :: 1
	economy.stocks[0].tenths[wood] = 0
	testing.expect_value(t, construction_drop_goods(economy, 34, 40, wood, 3), 3)
	construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 40)
	construction_run(&f, 120)
	// The tent's three wood all came off the ground.
	testing.expect_value(t, economy.counts.gathered[wood], 3)
	testing.expect_value(t, economy.counts.site_deliveries[wood], 3)
}

@(test)
construction_site_steps_people_off_its_footprint :: proc(t: ^testing.T) {
	// One walks across the anchor, one stands on it: the site steps both to
	// an open cell, and the walker goes on to his goal.
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	pool := &economy.pool
	walking := add_walker(pool, 0, 30, 40, 0.5)
	walker_send(pool, walking, Path_Goal{x = 10, y = 10})
	standing := add_walker(pool, 1, 30, 40, 0.5)
	construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 40)
	grid := &economy.grid
	testing.expect(t, walk_grid_blocked(grid, 30, 40))
	for index in ([2]int{walking, standing}) {
		w := &pool.walkers[index]
		testing.expect(t, !walk_grid_blocked(grid, w.x, w.y))
		testing.expect(t, cell_steps(w.x, w.y, 30, 40) <= CONSTRUCTION_CLEAR_REACH)
	}
	testing.expect_value(t, pool.walkers[walking].motion, Walker_Motion.Waiting_Path)
	testing.expect_value(t, pool.walkers[walking].goal.x, 10)
	testing.expect_value(t, pool.walkers[standing].motion, Walker_Motion.Standing)
}

@(test)
construction_site_steps_follow_the_goods_in_set_order :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	config := &economy.config.construction
	// Nobody builds: the builders go away (a site no builder joins).
	session.settlers[0].jobs.job, session.settlers[1].jobs.job = 50, 50
	f.heights[20 * 40 + 16] = 30
	w := construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 40)
	build := &economy.builds[w]
	testing.expect(t, build.building && session.workplaces[w].building)
	// BuildTime 30 rounds up to 32, a multiple of the set's 4 goods: 8 steps
	// per good; full condition 4 x 100.
	testing.expect_value(t, build.build_time, 32)
	testing.expect_value(t, build.n, 4)
	testing.expect_value(t, build.max_hp, 400)
	testing.expect_value(t, build.hp, 0)
	testing.expect_value(t, build.needed, [CONSTRUCTION_SLOTS]int{3, 0, 0, 1, 0})
	testing.expect_value(t, economy.site_orders[0], 1)
	// A site is no store or workplace: its stock takes nothing.
	testing.expect_value(t, stock_add(&economy.stocks[w], 1, 1), 0)
	testing.expect_value(t, job_session_assign(session, 2, w, 0), Assign_Result.Wrong_Trade)
	// Strictly in set order: a pelt lying there does not let the work start.
	testing.expect(t, construction_deliver(build, 4))
	testing.expect(t, !construction_can_work(config, build))
	testing.expect(t, !construction_use(config, build))
	testing.expect(t, !construction_deliver(build, 4))
	testing.expect(t, !construction_deliver(build, 0))
	testing.expect(t, construction_deliver(build, 1))
	testing.expect(t, construction_use(config, build))
	testing.expect_value(t, build.budget, 8)
	testing.expect_value(t, construction_next_good(config, build), 1)
	// One step a 12-tick second, HP += 400 / 32; the first flattens the
	// ExtendedArea to the anchor's height and clears the grass on the BaseArea.
	construction_run(&f, 12 * ORIGINAL_TICK_SECONDS + 0.01)
	testing.expect_value(t, build.steps, 1)
	testing.expect_value(t, build.hp, 12)
	testing.expect_value(t, int(f.heights[20 * 40 + 16]), 0)
	testing.expect_value(t, economy.resources.element[0], RESOURCE_REMOVED)
	// The budget runs out after 8 steps; with nothing more it stays (no decay).
	construction_run(&f, 20)
	testing.expect_value(t, build.steps, 8)
	testing.expect_value(t, build.budget, 0)
	testing.expect_value(t, build.hp, 96)
	for _ in 0 ..< 2 {
		testing.expect(t, construction_deliver(build, 1))
		testing.expect(t, construction_use(config, build))
	}
	testing.expect(t, construction_use(config, build))
	testing.expect_value(t, build.goods_used, 4)
	testing.expect(t, construction_can_work(config, build))
	testing.expect_value(t, construction_next_good(config, build), -1)
	construction_run(&f, 30)
	// Completed: flag 4 off, its stores, the order gone, the owner told, full.
	testing.expect(t, !build.building && !session.workplaces[w].building)
	testing.expect_value(t, build.hp, 400)
	testing.expect_value(t, economy.site_orders[0], 0)
	testing.expect_value(t, economy.stocks[w].capacity[1], 20)
	testing.expect_value(t, economy.counts.houses_built, 1)
	// Now a workplace like any other.
	session.settlers[2].jobs.job = 50
	testing.expect_value(t, job_session_assign(session, 2, w, 0), Assign_Result.Assigned)
	// BuildTime 0 (a headquarters) is finished at placement.
	hq := construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_HQ, 30, 16)
	testing.expect(t, !economy.builds[hq].building)
	testing.expect(t, economy.stocks[hq].storage)
	testing.expect_value(t, economy.builds[hq].hp, 1000)
}

@(private = "file")
construction_count_carried :: proc(f: ^Construction_Fixture) -> (most: int) {
	for walker in f.base.economy.pool.walkers { if walker.task.carry >= 0 { most += 1 } }
	return
}

@(test)
construction_builders_share_a_site_one_good_a_trip :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	store := 0
	wood_before := stock_units(&economy.stocks[store], 1)
	pelt_before := stock_units(&economy.stocks[store], 4)
	// Without an order the idle builders do nothing (a game nobody builds in
	// runs as before).
	construction_run(&f, 5)
	testing.expect_value(t, session.settlers[0].workplace, -1)
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.None)
	construction_expect(t, &f.world, 0, Command_Place_Site{house = CONSTRUCTION_TENT, x = 30, y = 40}, .None)
	w := len(session.workplaces) - 1
	construction_run(&f, 0.1)
	// Both idle builders join the one site (sites are never reserved).
	testing.expect_value(t, session.settlers[0].workplace, w)
	testing.expect_value(t, session.settlers[1].workplace, w)
	testing.expect_value(t, session.settlers[0].slot, Workplace_Slot.Builder)
	// The second builder subtracts the first's fetch: with three wood needed
	// both fetch wood; set A carrying the last wood and B fetching it apart.
	fetching := 0
	for walker in economy.pool.walkers[:2] { if walker.task.phase == .Build_Fetch && walker.task.good == 1 { fetching += 1 } }
	testing.expect_value(t, fetching, 2)
	build := &economy.builds[w]
	most := 0
	for _ in 0 ..< 400 * 60 {
		economy_step(economy, session, &f.base.jobs.houses, &f.landscape)
		for walker in economy.pool.walkers[:2] {
			// One good a trip.
			testing.expect(t, walker.task.carry == -1 || walker.task.carry == 1 || walker.task.carry == 4)
		}
		most = max(most, construction_count_carried(&f))
		if !build.building { break }
	}
	testing.expect(t, !build.building)
	testing.expect(t, most <= 2)
	// Exactly the set came from the store: 3 wood and 1 pelt.
	testing.expect_value(t, stock_units(&economy.stocks[store], 1), wood_before - 3)
	testing.expect_value(t, stock_units(&economy.stocks[store], 4), pelt_before - 1)
	// Completion clears the record (+0x54..+0x77); the deliveries were counted.
	testing.expect_value(t, economy.counts.site_deliveries[1], 3)
	testing.expect_value(t, economy.counts.site_deliveries[4], 1)
	testing.expect_value(t, economy.counts.surplus, 0)
	// Completion released the builders; with no order left they stay idle.
	construction_run(&f, 0.1)
	testing.expect_value(t, session.settlers[0].workplace, -1)
	testing.expect_value(t, session.settlers[1].workplace, -1)
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.None)
	// choose_good: next good in set order unless others carry it all.
	construction_expect(t, &f.world, 0, Command_Place_Site{house = CONSTRUCTION_BIG, x = 30, y = 16}, .None)
	big := len(session.workplaces) - 1
	construction_run(&f, 1.0 / 60)
	b := &economy.builds[big]
	b.delivered[0] = 3
	economy.pool.walkers[1].task.carry = 0
	economy.pool.walkers[1].task.phase = .Build_Carry
	// Wood is lying there (3 of 3): stone is the first slot with any left,
	// less the stone the other builder carries: one of two remains.
	testing.expect_value(t, construction_choose_good(economy, session, 0, big), 0)
	economy.pool.walkers[1].task.good = 0
	economy.pool.walkers[1].task.phase = .Build_Fetch
	b.delivered[1] = 1
	testing.expect_value(t, construction_choose_good(economy, session, 0, big), 6)
	b.delivered[4] = 1
	testing.expect_value(t, construction_choose_good(economy, session, 0, big), -1)
	economy.pool.walkers[1].task.carry = -1
}

@(test)
construction_surplus_is_dropped_as_a_pile :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	w := construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 40)
	construction_run(&f, 0.1)
	// Two wood of three lie there already; both builders bring one more.
	build := &economy.builds[w]
	build.delivered[0] = 2
	door := economy.doors[w]
	for i in 0 ..< 2 {
		walker := &economy.pool.walkers[i]
		task_release(economy, i)
		walker.task.carry = 1
		walker.task.phase = .Build_Carry
		walker.task.timer = 0
		walker_send(&economy.pool, i, Path_Goal{x = door[0], y = door[1], accept_adjacent = true})
	}
	construction_run(&f, 20)
	// The site took one; the other was not needed and lies as a pile (the
	// deliberate deviation: the original's builder loses it).
	testing.expect_value(t, economy.counts.surplus, 1)
	testing.expect_value(t, economy.counts.refunded[1], 1)
	piles := 0
	for element in economy.resources.element {
		if element >= 0 && int(economy.resources.lies_as[element]) == 1 { piles += 1 }
	}
	testing.expect_value(t, piles, 1)
}

@(test)
construction_assign_and_site_room :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	economy.config.construction.builder_places = 1
	construction_expect(t, &f.world, 0, Command_Place_Site{house = CONSTRUCTION_TENT, x = 30, y = 40}, .None)
	w := len(session.workplaces) - 1
	// A non-builder is refused by a site; a builder is taken while room lasts.
	construction_expect(t, &f.world, 0, Command_Assign_Workplace{settler = 2, workplace = w}, .Under_Construction)
	construction_expect(t, &f.world, 0, Command_Assign_Workplace{settler = 0, workplace = w}, .None)
	construction_expect(t, &f.world, 0, Command_Assign_Workplace{settler = 1, workplace = w}, .Full)
	// No home, store or barracks order reaches a site.
	construction_expect(t, &f.world, 0, Command_Store_Policy{workplace = w, good = 1, command = .Minimum_Up, step = 1}, .Under_Construction)
	construction_expect(t, &f.world, 0, Command_Assign_Home{settler = 1, home = w}, .Under_Construction)
	// A full site is not taken by an idle builder either.
	construction_run(&f, 1)
	testing.expect_value(t, session.settlers[1].workplace, -1)
}

@(test)
construction_refunds_on_demolition :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	config := &economy.config.construction
	session.settlers[0].jobs.job, session.settlers[1].jobs.job = 50, 50
	pile_goods :: proc(economy: ^Economy, good: int) -> (total: int) {
		for p in 0 ..< len(economy.resources.element) {
			element := economy.resources.element[p]
			if element >= 0 && int(economy.resources.lies_as[element]) == good { total += 1 }
		}
		return
	}
	// A site gives back what was brought, the goods built in as well.
	w := construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 40)
	build := &economy.builds[w]
	construction_deliver(build, 1)
	construction_deliver(build, 1)
	construction_use(config, build)
	construction_expect(t, &f.world, 1, Command_Demolish{workplace = w}, .Not_Yours)
	construction_expect(t, &f.world, 0, Command_Demolish{workplace = w}, .None)
	testing.expect(t, session.workplaces[w].destroyed)
	testing.expect_value(t, economy.counts.refunded[1], 2)
	testing.expect_value(t, pile_goods(economy, 1), 2)
	testing.expect_value(t, economy.site_orders[0], 0)
	construction_expect(t, &f.world, 0, Command_Demolish{workplace = w}, .No_House)
	// The ground is free again: a new site fits on the same anchor.
	testing.expect_value(t, construction_check_place(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 16), Command_Refusal.None)
	// A finished house: half of each good of its set, rounded up (tent: 2
	// wood, 1 pelt), plus its stock.
	h := construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 16)
	hb := &economy.builds[h]
	for good in ([4]int{1, 1, 1, 4}) { construction_deliver(hb, good); construction_use(config, hb) }
	construction_run(&f, 40)
	testing.expect(t, !hb.building)
	stock_add(&economy.stocks[h], 1, 3)
	construction_expect(t, &f.world, 0, Command_Demolish{workplace = h}, .None)
	testing.expect_value(t, economy.counts.refunded[1], 2 + 2 + 3)
	// The fixture's goods give Pelt no pile element: its refund finds no pile
	// and is lost.
	testing.expect_value(t, economy.counts.refunded[4], 0)
	testing.expect_value(t, economy_house_references(economy, session, h), 0)
}

@(test)
construction_repair_adds_condition_without_goods :: proc(t: ^testing.T) {
	f: Construction_Fixture
	defer construction_fixture_destroy(&f)
	if !construction_fixture(t, &f) { return }
	economy, session := &f.base.economy, &f.base.session
	config := &economy.config.construction
	session.settlers[1].jobs.job = 50
	w := construction_place_site(economy, session, &f.base.jobs.houses, 0, CONSTRUCTION_TENT, 30, 40)
	// A builder sent to a site works on it; Repair is for finished houses.
	construction_expect(t, &f.world, 0, Command_Repair{settler = 0, workplace = w}, .Under_Construction)
	build := &economy.builds[w]
	for good in ([4]int{1, 1, 1, 4}) { construction_deliver(build, good); construction_use(config, build) }
	construction_run(&f, 40)
	testing.expect(t, !build.building)
	construction_expect(t, &f.world, 0, Command_Repair{settler = 0, workplace = w}, .Not_Damaged)
	construction_expect(t, &f.world, 0, Command_Repair{settler = 2, workplace = w}, .Not_A_Builder)
	build.hp = 300
	wood := stock_units(&economy.stocks[0], 1)
	construction_expect(t, &f.world, 0, Command_Repair{settler = 0, workplace = w}, .None)
	testing.expect_value(t, session.settlers[0].workplace, -1)
	// 20 HP per BuildHouse (210 ticks), no goods; he stops at full condition.
	construction_run(&f, 10)
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.Repairer)
	construction_run(&f, 2 * 210 * ORIGINAL_TICK_SECONDS)
	testing.expect(t, build.hp > 300 && build.hp < 400)
	testing.expect_value(t, (build.hp - 300) % 20, 0)
	construction_run(&f, 4 * 210 * ORIGINAL_TICK_SECONDS)
	testing.expect_value(t, build.hp, 400)
	testing.expect_value(t, economy.counts.repairs, 5)
	testing.expect_value(t, stock_units(&economy.stocks[0], 1), wood)
	testing.expect_value(t, economy_repair_target(economy, 0), -1)
}

@(test)
construction_config_reads_its_section :: proc(t: ^testing.T) {
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	text := "construction:\n  step_ticks: 24\n  repair_hp: 30\n  surplus_to_ground: 0\n  sets:\n    set_0: [1, 4]\n"
	config := load_economy_config(text, &reader)
	testing.expect_value(t, len(reader.warnings), 0)
	testing.expect_value(t, config.construction.step_ticks, 24)
	testing.expect_value(t, config.construction.repair_hp, 30)
	testing.expect(t, !config.construction.surplus_to_ground)
	testing.expect_value(t, config.construction.set_count[0], 2)
	testing.expect_value(t, config.construction.set_goods[0][1], 4)
	defaults := construction_default_config()
	testing.expect_value(t, defaults.set_count, [CONSTRUCTION_SETS]int{4, 5, 6, 7, 10, 4})
	testing.expect_value(t, defaults.build_house_ticks, 210)
	testing.expect_value(t, defaults.vicinity_cells, 40)
}
