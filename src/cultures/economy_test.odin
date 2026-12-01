package cultures

import "core:testing"

// A small economy in the installed layout: a woodcutter's tent that makes wood,
// a joiner's tent that turns wood into tools, a supply tent, a headquarters, a
// barracks (which employs carriers but is no store) and a dwelling tent.
Economy_Fixture :: struct {
	jobs:         Job_Fixture,
	goods_data:   [dynamic]u8,
	goods:        Good_Set,
	mission_data: [dynamic]u8,
	mission:      Mission_Definition,
	session:      Job_Session,
	economy:      Economy,
}

economy_good_lines :: proc() -> [23]Cif_Line {
	return [23]Cif_Line{
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Stone\""}, {kind = 2, text = "Type 0"}, {kind = 2, text = "NameText 0"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Wood\""}, {kind = 2, text = "Type 1"},
		{kind = 2, text = "Gfx \"good_wood01\" 1"}, {kind = 2, text = "Gfx \"good_wood02\" 2"}, {kind = 2, text = "Gfx \"good_wood05\" 10000"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Food\""}, {kind = 2, text = "Type 2"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Cadaver\""}, {kind = 2, text = "Type 27"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"Tools A\""}, {kind = 2, text = "Type 12"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"spear\""}, {kind = 2, text = "Type 20"},
		{kind = 2, text = "NameText 84"},
	}
}

build_economy_fixture :: proc(mission_lines: []Cif_Line) -> (fixture: ^Economy_Fixture, ok: bool) {
	fixture = new(Economy_Fixture)
	creatures := []Cif_Line{
		{kind = 1, text = "view_only"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"civilian\""}, {kind = 2, text = "MasterJob 0"}, {kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "AllowsJobType 50"}, {kind = 2, text = "AllowsJobType 60"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woodworker_trainee\""}, {kind = 2, text = "MasterJob 50"}, {kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "EducatesJobType 7"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woodworker_master\""}, {kind = 2, text = "MasterJob 7"}, {kind = 2, text = "JobLevel 1"},
		{kind = 2, text = "ForbidsJobType 50"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"joiner_trainee\""}, {kind = 2, text = "MasterJob 59"}, {kind = 2, text = "JobLevel 2"},
		{kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"carrier_trainee\""}, {kind = 2, text = "MasterJob 60"}, {kind = 2, text = "JobLevel 6"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"carrier_master\""}, {kind = 2, text = "MasterJob 17"}, {kind = 2, text = "JobLevel 6"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"merchant_trainee\""}, {kind = 2, text = "MasterJob 72"}, {kind = 2, text = "JobLevel 7"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woman_01\""}, {kind = 2, text = "MasterJob 1"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 8"},
		// The family and barracks tests (family_test.odin): babies, spearmen.
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"baby_male\""}, {kind = 2, text = "MasterJob 4"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 4 32"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"baby_female\""}, {kind = 2, text = "MasterJob 5"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 8 32"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"spearman_1\""}, {kind = 2, text = "MasterJob 85"}, {kind = 2, text = "JobLevel 9"}, {kind = 2, text = "MasterType 2 4 128"}, {kind = 2, text = "WalkOn 256"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"spearman_2\""}, {kind = 2, text = "MasterJob 86"}, {kind = 2, text = "JobLevel 9"}, {kind = 2, text = "MasterType 2 4 128"}, {kind = 2, text = "WalkOn 256"},
		// An Inuit recruit's job (tribe_creation_job).
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"escimo spearman\""}, {kind = 2, text = "MasterJob 43"}, {kind = 2, text = "JobLevel 9"}, {kind = 2, text = "MasterType 2 4 128"}, {kind = 2, text = "WalkOn 256"},
		// The tower tests (family_test.odin): an Archer I.
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"archer_1\""}, {kind = 2, text = "MasterJob 79"}, {kind = 2, text = "JobLevel 9"}, {kind = 2, text = "MasterType 2 4 128"}, {kind = 2, text = "WalkOn 256"},
	}
	houses := []Cif_Line{
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"residence_tent\""}, {kind = 2, text = "Stock 0 2 5 0 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"woodworker_tent\""}, {kind = 2, text = "Inhabitant 50"}, {kind = 2, text = "Inhabitant 7"},
		{kind = 2, text = "NumberOfWorkers 3"}, {kind = 2, text = "Stock 1 1 20 1 0 0"}, {kind = 2, text = "Production 100 10"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"joiner_tent\""}, {kind = 2, text = "Inhabitant 59"},
		{kind = 2, text = "Stock 0 1 10 0 0 0"}, {kind = 2, text = "Stock 1 12 20 1 0 0"}, {kind = 2, text = "Production 100 50"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"stock_tent\""}, {kind = 2, text = "State 2 4 8"}, {kind = 2, text = "Level 1"}, {kind = 2, text = "Inhabitant 60"}, {kind = 2, text = "Inhabitant 17"}, {kind = 2, text = "NumberOfWorkers 3"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"headquarter_house\""}, {kind = 2, text = "State 2 4 8 128"}, {kind = 2, text = "Level 2"}, {kind = 2, text = "Inhabitant 60"}, {kind = 2, text = "Inhabitant 17"}, {kind = 2, text = "NumberOfWorkers 5"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"barracks_house\""}, {kind = 2, text = "State 2 4 64"}, {kind = 2, text = "Inhabitant 60"}, {kind = 2, text = "Stock 0 20 100 0 0 0"},
		// Dwellings of Level 0 and 3 (1 and 5 families) with a pantry, and a
		// barracks holding the spearman's kit, gold and beer (family_test.odin).
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"hut_house\""}, {kind = 2, text = "State 1"}, {kind = 2, text = "Level 0"}, {kind = 2, text = "Stock 0 2 10 0 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"home_house\""}, {kind = 2, text = "State 1"}, {kind = 2, text = "Level 3"}, {kind = 2, text = "Stock 0 2 10 0 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"kit_barracks\""}, {kind = 2, text = "State 2 64"},
		{kind = 2, text = "Stock 0 20 10 0 0 0"}, {kind = 2, text = "Stock 0 14 10 0 0 0"}, {kind = 2, text = "Stock 0 11 10 0 0 0"}, {kind = 2, text = "Stock 0 26 10 0 0 0"},
		// A defended tower with two archer places (tower_house: State 2 4 128,
		// Inhabitant 79 80 81; two places here so the test can fill it).
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"tower_house\""}, {kind = 2, text = "State 2 4 128"}, {kind = 2, text = "Inhabitant 79"}, {kind = 2, text = "NumberOfWorkers 2"}, {kind = 2, text = "ExplorationRadius 20"},
		// A barracks that is defended too (indians_war_tent: State 64 and 128).
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"war_tent\""}, {kind = 2, text = "State 2 4 64 128"}, {kind = 2, text = "Inhabitant 79"}, {kind = 2, text = "Stock 0 21 10 0 0 0"},
	}
	levels := []Cif_Line{
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 0"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 20"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 1"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 5"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 2"}, {kind = 2, text = "Motivate 0 20"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 15"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 6"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 10"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 7"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 1"},
	}
	tribes := []Cif_Line{
		{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 0"},
		{kind = 2, text = "AllowedHouses \"residence_tent\" \"woodworker_tent\" \"joiner_tent\" \"stock_tent\""},
		{kind = 2, text = "AllowedJobs 0 99"},
	}
	error: Definition_Error
	fixture.jobs, error = build_job_fixture(creatures, houses, levels, tribes)
	if error != .None { return fixture, false }
	good_lines := economy_good_lines()
	fixture.goods_data = make_cif_text_fixture(good_lines[:])
	fixture.goods, error = parse_goods(fixture.goods_data[:])
	if error != .None { return fixture, false }
	fixture.mission_data = make_cif_text_fixture(mission_lines)
	mission_error: Mission_Error
	fixture.mission, mission_error = parse_mission(fixture.mission_data[:])
	if mission_error != .None { return fixture, false }
	error = begin_job_session(&fixture.session, &fixture.mission, &fixture.jobs.creatures, &fixture.jobs.houses, fixture.jobs.level_data[:], fixture.jobs.tribe_data[:])
	if error != .None { return fixture, false }
	begin_economy(&fixture.economy, &fixture.session, &fixture.mission, &fixture.jobs.houses, &fixture.goods)
	return fixture, true
}

destroy_economy_fixture :: proc(fixture: ^Economy_Fixture) {
	destroy_economy(&fixture.economy)
	destroy_job_session(&fixture.session)
	destroy_mission(&fixture.mission)
	delete(fixture.mission_data)
	destroy_good_set(&fixture.goods)
	delete(fixture.goods_data)
	destroy_job_fixture(&fixture.jobs)
	free(fixture)
}

@(test)
goods_are_indexed_by_type_with_their_piles :: proc(t: ^testing.T) {
	lines := economy_good_lines()
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	set, error := parse_goods(data[:])
	defer destroy_good_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(set.goods), 6)
	// Cadaver is the fourth section but Type 27.
	testing.expect_value(t, set.by_type[27], 3)
	testing.expect_value(t, set.by_type[5], -1)
	testing.expect_value(t, good_name(&set, 27), "Cadaver")
	// With the names table a good is shown by its NameText row; a good without
	// one, or whose row is missing or empty, by its section name; either with
	// its first letter upper case (the user's choice).
	names: Language_Table
	names.entries = make([dynamic]string, 85)
	names.entries[0] = "stone"
	names.entries[84] = ""
	good_set_take_names(&set, names)
	testing.expect_value(t, good_name(&set, 0), "Stone")
	testing.expect_value(t, good_name(&set, 20), "Spear")
	testing.expect_value(t, good_name(&set, 12), "Tools A")
	set.goods[set.by_type[20]].name_text = 90
	testing.expect_value(t, good_name(&set, 20), "Spear")
	// Scripts still find goods by section name.
	type, found := find_good_type(&set, "SPEAR")
	testing.expect(t, found)
	testing.expect_value(t, type, 20)
	_, found = find_good_type(&set, "Gold")
	testing.expect(t, !found)
	pile, has_pile := good_pile(&set, 1, 2)
	testing.expect(t, has_pile)
	testing.expect_value(t, pile, "good_wood02")
	pile, _ = good_pile(&set, 1, 7)
	testing.expect_value(t, pile, "good_wood05")
	_, has_pile = good_pile(&set, 1, 0)
	testing.expect(t, !has_pile)

	// Two sections with one Type, or a Type past the table, are rejected.
	duplicate := []Cif_Line{
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"A\""}, {kind = 2, text = "Type 3"},
		{kind = 1, text = "Good"}, {kind = 2, text = "Name \"B\""}, {kind = 2, text = "Type 3"},
	}
	duplicate_data := make_cif_text_fixture(duplicate)
	defer delete(duplicate_data)
	bad, bad_error := parse_goods(duplicate_data[:])
	destroy_good_set(&bad)
	testing.expect_value(t, bad_error, Definition_Error.Invalid_Field)
	outside := []Cif_Line{{kind = 1, text = "Good"}, {kind = 2, text = "Name \"A\""}, {kind = 2, text = "Type 28"}}
	outside_data := make_cif_text_fixture(outside)
	defer delete(outside_data)
	bad, bad_error = parse_goods(outside_data[:])
	destroy_good_set(&bad)
	testing.expect_value(t, bad_error, Definition_Error.Invalid_Field)
}

@(test)
house_definitions_read_stock_rows_and_production :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"toolsmith_house\""},
		{kind = 2, text = "Stock 0 1 10 0 0 0"}, {kind = 2, text = "Stock 0 19 10 0 0 0"}, {kind = 2, text = "Stock 1 13 20 1 0 0"},
		{kind = 2, text = "Production 100 50"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"plain\""},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_houses(data[:])
	defer destroy_house_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, set.houses[0].stock_count, 3)
	testing.expect_value(t, set.houses[0].stocks[1], House_Stock_Row{incoming = true, good = 19, capacity = 10})
	testing.expect_value(t, set.houses[0].stocks[2], House_Stock_Row{incoming = false, good = 13, capacity = 20, flag = 1})
	testing.expect(t, set.houses[0].has_production)
	testing.expect_value(t, set.houses[0].production, [2]int{100, 50})
	testing.expect_value(t, set.houses[1].stock_count, 0)
	testing.expect(t, !set.houses[1].has_production)
	testing.expect_value(t, set.unmodelled_fields, 0)

	bad_lines := []Cif_Line{{kind = 1, text = "House"}, {kind = 2, text = "Name \"x\""}, {kind = 2, text = "Stock 2 1 10 0 0 0"}}
	bad_data := make_cif_text_fixture(bad_lines)
	defer delete(bad_data)
	bad, bad_error := parse_houses(bad_data[:])
	destroy_house_set(&bad)
	testing.expect_value(t, bad_error, Definition_Error.Invalid_Field)
}

economy_mission_lines :: proc() -> [17]Cif_Line {
	return [17]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 30 20 1"},
		{kind = 2, text = "SetHouse 0 \"stock_tent\" 20 30 1"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetHouse 0 \"barracks_house\" 50 40 1"},
		{kind = 2, text = "AddHouseStock 40 40 \"Food\" 250"},
		{kind = 2, text = "AddHouseStock 40 40 \"wood\" 20"},
		{kind = 2, text = "AddHouseStock 30 20 \"Wood\" 4"},
		{kind = 2, text = "AddHouseStock 30 20 \"Stone\" 3"},
		{kind = 2, text = "AddHouseStock 30 20 1 2"},
		{kind = 2, text = "AddHouseStock 41 40 \"Wood\" 1"},
		{kind = 2, text = "AddHouseStock 40 40 \"Marble\" 1"},
		{kind = 2, text = "AddHousStock 40 40 \"Food\" 70"},
		{kind = 2, text = "AddHouseStock 40 40 \"Food\""},
	}
}

@(test)
economy_gives_each_house_its_stores_and_the_script_stock :: proc(t: ^testing.T) {
	lines := economy_mission_lines()
	fixture, ok := build_economy_fixture(lines[:])
	defer destroy_economy_fixture(fixture)
	testing.expect(t, ok)
	economy := &fixture.economy
	testing.expect_value(t, len(economy.stocks), 5)
	wood :: 1
	tools :: 12
	// Workshops store only their rows; stores take every good.
	woodcutter := &economy.stocks[0]
	testing.expect_value(t, woodcutter.capacity[wood], 20)
	testing.expect_value(t, woodcutter.outgoing, Good_Mask{wood})
	testing.expect_value(t, woodcutter.incoming, Good_Mask{})
	joiner := &economy.stocks[1]
	testing.expect_value(t, joiner.capacity[wood], 10)
	testing.expect_value(t, joiner.capacity[tools], 20)
	testing.expect_value(t, joiner.incoming, Good_Mask{wood})
	// Stores take every good but Cadaver, with no limit (the user's design;
	// capacity only marks the goods taken).
	testing.expect(t, economy.stocks[2].storage)
	testing.expect(t, economy.stocks[2].capacity[0] > 0)
	testing.expect(t, economy.stocks[2].capacity[26] > 0)
	testing.expect_value(t, economy.stocks[2].capacity[27], 0)
	testing.expect(t, economy.stocks[3].storage)
	testing.expect(t, !economy.stocks[4].storage)
	testing.expect_value(t, economy.stocks[4].capacity[20], 100)
	testing.expect_value(t, economy.report.storages, 2)
	testing.expect_value(t, economy.report.workshops, 2)

	// A store takes all the script stock; a house without a row for the good drops the command; names match
	// without case and a number is a Type.
	food :: 2
	headquarters := &economy.stocks[3]
	testing.expect_value(t, stock_units(headquarters, food), 250)
	testing.expect_value(t, stock_units(headquarters, wood), 20)
	testing.expect_value(t, store_used(headquarters), 270)
	testing.expect_value(t, stock_units(joiner, wood), 6)
	testing.expect_value(t, joiner.tenths[wood], 60)
	testing.expect_value(t, stock_units(joiner, 0), 0)
	testing.expect_value(t, economy.report.stock_commands, 8)
	testing.expect_value(t, economy.report.stock_applied, 4)
	testing.expect_value(t, economy.report.clamped, 0)
	testing.expect_value(t, economy.report.dropped_goods, 1)
	testing.expect_value(t, economy.report.unmatched_cells, 1)
	testing.expect_value(t, economy.report.unknown_goods, 1)
	testing.expect_value(t, economy.report.ignored, 2)

	// Stores take every addition and are never full; workshops take whole goods
	// past their row's capacity and production tenths unclamped (0x41a27f), and
	// are full at it.
	testing.expect_value(t, stock_add(headquarters, food, 200), 200)
	testing.expect(t, !stock_full(headquarters, 0))
	testing.expect_value(t, stock_take(headquarters, food, 10), 10)
	testing.expect_value(t, stock_units(headquarters, food), 440)
	testing.expect_value(t, stock_add(woodcutter, wood, 19), 19)
	testing.expect(t, !stock_full(woodcutter, wood))
	stock_add_tenths(woodcutter, wood, 11)
	testing.expect_value(t, woodcutter.tenths[wood], 201)
	testing.expect_value(t, stock_units(woodcutter, wood), 20)
	testing.expect(t, stock_full(woodcutter, wood))
	testing.expect_value(t, stock_room(woodcutter, wood), 0)
	testing.expect_value(t, stock_take(woodcutter, wood, 3), 3)
	testing.expect_value(t, woodcutter.tenths[wood], 171)
	woodcutter.promised_in[wood] = 2
	testing.expect_value(t, stock_room(woodcutter, wood), 1)
	woodcutter.promised_out[wood] = 5
	testing.expect_value(t, stock_available(woodcutter, wood), 12)
	testing.expect_value(t, stock_add(woodcutter, 99, 1), 0)
	testing.expect_value(t, stock_add(woodcutter, food, 1), 0)
	testing.expect_value(t, stock_take(joiner, tools, 1), 0)
	stock_add_tenths(woodcutter, wood, 0x10000)
	testing.expect_value(t, woodcutter.tenths[wood], STOCK_TENTHS_MAX)
}
