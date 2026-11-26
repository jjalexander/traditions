package cultures

import "core:testing"

mission_fixture_lines :: proc() -> [13]Cif_Line {
	return [13]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "TextFile \"data_m\\C1_01_A_txt.ini\""},
		{kind = 2, text = "MapIdentifier 10000 0"},
		{kind = 2, text = "MapFile \"C1_01.map\""},
		{kind = 2, text = "NumberOfPlayer 1 2"},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "StartPos 0 222 128"},
		{kind = 2, text = "SetCreature 0 55 214 133 1"},
		{kind = 2, text = "SetCreature 0 73 220 145 1"},
		{kind = 2, text = "SetHouse 0 \"HEADQUARTER_SHIP_HOUSE\" 222 128 1"},
		{kind = 2, text = "SetHouse 0 \"stock_house\" 210 124 1"},
		{kind = 2, text = "AddHouseStock 222 128 \"Food\" 12"},
		{kind = 2, text = "SetHouse 0 \"home_house\" 207 114 1"},
	}
}

@(test)
mission_script_reads_start_position_houses_and_creatures :: proc(t: ^testing.T) {
	lines := mission_fixture_lines()
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	mission, error := parse_mission(data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, error, Mission_Error.None)
	testing.expect_value(t, mission.map_file, "C1_01.map")
	testing.expect(t, mission.has_start_position)
	testing.expect_value(t, mission.start_x, 222)
	testing.expect_value(t, mission.start_y, 128)
	testing.expect_value(t, len(mission.houses), 3)
	testing.expect_value(t, mission.houses[0].house_type, "HEADQUARTER_SHIP_HOUSE")
	testing.expect_value(t, mission.houses[0].x, 222)
	testing.expect_value(t, mission.houses[0].y, 128)
	testing.expect_value(t, mission.houses[1].house_type, "stock_house")
	testing.expect_value(t, len(mission.creatures), 2)
	testing.expect_value(t, mission.creatures[0].creature_type, 55)
	testing.expect_value(t, mission.creatures[1].x, 220)
	// Two Control commands plus three StartUp placements are modelled; the rest
	// stays counted so the corpus can show unmodelled script coverage.
	testing.expect_value(t, mission.unmodelled_commands, 4)
}

@(test)
mission_script_rejects_malformed_placement_commands :: proc(t: ^testing.T) {
	bad_house := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"C1_01.map\""},
		{kind = 2, text = "SetHouse 0 \"stock_house\" 210"},
	}
	data := make_cif_text_fixture(bad_house)
	mission, error := parse_mission(data[:])
	destroy_mission(&mission)
	delete(data)
	testing.expect_value(t, error, Mission_Error.Invalid_Command)

	bad_start := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"C1_01.map\""},
		{kind = 2, text = "StartPos 0 222 x"},
	}
	start_data := make_cif_text_fixture(bad_start)
	mission, error = parse_mission(start_data[:])
	destroy_mission(&mission)
	delete(start_data)
	testing.expect_value(t, error, Mission_Error.Invalid_Command)

	missing_map := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "StartPos 0 222 128"},
	}
	map_data := make_cif_text_fixture(missing_map)
	mission, error = parse_mission(map_data[:])
	destroy_mission(&mission)
	delete(map_data)
	testing.expect_value(t, error, Mission_Error.Missing_Map_File)
}

@(test)
house_definitions_map_types_to_their_landscape_artwork :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"stock_house\""},
		{kind = 2, text = "State 2 4 8 128"},
		{kind = 2, text = "TempLandscape \"stock_house\""},
		{kind = 2, text = "BuildTime 30"},
		{kind = 2, text = "Stock 1 4 20 1 0 0"},
		{kind = 2, text = "StockGFX 4 \"Hunter_Tent pelt\""},
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"headquarter_ship_house\""},
		{kind = 2, text = "TempLandscape \"headquarter_ship_house\""},
		{kind = 2, text = "Overlay 1 1 \"fire_blue\" -72 20 0"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_houses(data[:])
	defer destroy_house_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(set.houses), 2)
	index, found := find_house(&set, "STOCK_HOUSE")
	testing.expect(t, found)
	testing.expect_value(t, set.houses[index].temp_landscape, "stock_house")
	testing.expect(t, set.houses[index].has_temp_landscape)
	index, found = find_house(&set, "headquarter_ship_house")
	testing.expect(t, found)
	testing.expect_value(t, set.houses[index].temp_landscape, "headquarter_ship_house")
	// State is every argument ORed; a house without the field has none.
	stock, _ := find_house(&set, "stock_house")
	testing.expect_value(t, set.houses[stock].state, 2 | 4 | 8 | 128)
	testing.expect_value(t, set.houses[index].state, 0)
	// StockGFX names the pile drawn for a good's Stock row.
	testing.expect_value(t, set.houses[stock].stock_gfx_count, 1)
	gfx := set.houses[stock].stock_gfx[0]
	testing.expect(t, gfx.good == 4 && gfx.element == "Hunter_Tent pelt" && gfx.landscape == -1)
	testing.expect_value(t, set.houses[index].stock_gfx_count, 0)
	// BuildTime is read now (construction); Overlay rows too (the fire of
	// damaged houses, combat).
	testing.expect_value(t, set.unmodelled_fields, 0)
	testing.expect_value(t, set.houses[stock].build_time, 30)
	testing.expect_value(t, set.houses[index].overlay_count, 1)
	row := set.houses[index].overlays[0]
	testing.expect(t, row.flags == 1 && row.mode == 1 && row.element == "fire_blue" && row.x == -72 && row.y == 20 && row.landscape == -1)
}

@(test)
house_pile_shows_one_frame_per_good_up_to_its_last :: proc(t: ^testing.T) {
	// hunter_tent pelt: FirstBob 7, Elements 5 (0x405ec2).
	_, shown := house_pile_frame(7, 5, 0)
	testing.expect(t, !shown)
	units := [5]int{1, 2, 5, 6, 20}
	frames := [5]int{7, 8, 11, 11, 11}
	for i in 0 ..< 5 {
		got, ok := house_pile_frame(7, 5, units[i])
		testing.expect(t, ok)
		testing.expect_value(t, got, frames[i])
	}
}

@(test)
house_state_stops_at_the_first_token_that_is_not_a_number :: proc(t: ^testing.T) {
	testing.expect_value(t, house_state_flags([]string{"2", "4", "8", "128"}), 2 | 4 | 8 | 128)
	testing.expect_value(t, house_state_flags([]string{"2", "x", "8"}), 2)
	testing.expect_value(t, house_state_flags([]string{"1", "-4", "8"}), 1)
	testing.expect_value(t, house_state_flags([]string{"x"}), 0)
	testing.expect_value(t, house_state_flags([]string{}), 0)

	// Such a line no longer rejects houses.cif (0x403e99 ends the loop).
	lines := []Cif_Line{
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"odd_house\""},
		{kind = 2, text = "State 2 \"word\" 8"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_houses(data[:])
	defer destroy_house_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(set.houses), 1)
	if len(set.houses) == 1 { testing.expect_value(t, set.houses[0].state, 2) }
}

@(test)
mission_script_accepts_installed_arity_variants :: proc(t: ^testing.T) {
	// Installed scripts omit the state on some houses and append one integer to
	// StartPos; both variants must parse with the extra values preserved as
	// uninterpreted trailing arguments.
	lines := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"m_014.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "StartPos 3 354 204 1"},
		{kind = 2, text = "SetHouse 5 \"indians_temple\" 157 54"},
		{kind = 2, text = "SetHouse 2 \"indians_stock\" 229 126 1 1"},
		{kind = 2, text = "SetCreature 0 55 214 133"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	mission, error := parse_mission(data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, error, Mission_Error.None)
	testing.expect_value(t, mission.start_x, 354)
	testing.expect_value(t, mission.start_y, 204)
	testing.expect_value(t, len(mission.houses), 2)
	testing.expect(t, !mission.houses[0].has_state)
	testing.expect_value(t, mission.houses[0].trailing_arguments, 0)
	testing.expect(t, mission.houses[1].has_state)
	testing.expect_value(t, mission.houses[1].state, 1)
	testing.expect_value(t, mission.houses[1].trailing_arguments, 1)
	testing.expect_value(t, len(mission.creatures), 1)
	testing.expect(t, !mission.creatures[0].has_state)
}

@(test)
creature_types_resolve_walk_animation_and_default_remap :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"civilian\""},
		{kind = 2, text = "WalkType \"BaseCharacter_Walk\" 1000"},
		{kind = 2, text = "RemapName \"Mann1\""},
		{kind = 2, text = "AllowsJobType 50"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"soldier_c\""},
		{kind = 2, text = "WalkType \"Soldier_Walk\" 1000"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_creatures(data[:])
	defer destroy_creature_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(set.types), 2)
	testing.expect_value(t, set.types[0].name, "civilian")
	testing.expect_value(t, set.types[0].walk_type, "BaseCharacter_Walk")
	testing.expect_value(t, set.types[0].remap_name, "Mann1")
	testing.expect(t, !set.types[1].has_remap)

	// Walk data names the animation per direction; the preview prefers the
	// vertical south entry, then the south-west horizontal.
	walks := Walk_Set{}
	walks.types = make([dynamic]Walk_Type, 1)
	defer delete(walks.types)
	walks.types[0].name = "BaseCharacter_Walk"
	walks.types[0].vertical = [2]string{"BaseCharacter_Walk_N", "BaseCharacter_Walk_S"}
	walks.types[0].horizontal = [6]string{"BaseCharacter_Walk_E", "BaseCharacter_Walk_SE", "BaseCharacter_Walk_SW", "BaseCharacter_Walk_W", "BaseCharacter_Walk_NW", "BaseCharacter_Walk_NE"}

	animations := Animation_Set{}
	animations.animations = make([dynamic]Animation, 2)
	defer {
		for &animation in animations.animations { delete(animation.bobs) }
		delete(animations.animations)
	}
	animations.animations[0].name = "BaseCharacter_Walk_S"
	animations.animations[0].bobs = make([dynamic]int, 1)
	animations.animations[1].name = "BaseCharacter_Walk_N"
	animations.animations[1].bobs = make([dynamic]int, 1)
	index, found := creature_stand_animation(&animations, &walks, "BaseCharacter_Walk")
	testing.expect(t, found)
	testing.expect_value(t, index, 0)
	_, found = creature_stand_animation(&animations, &walks, "Soldier_Walk")
	testing.expect(t, !found)
}

@(test)
mission_creature_ids_name_the_type_by_its_master_job :: proc(t: ^testing.T) {
	// Section order differs from job order, as in the installed table: the id names
	// the MasterJob, never the section index.
	lines := []Cif_Line{
		{kind = 1, text = "view_only"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"civilian\""},
		{kind = 2, text = "MasterJob 0"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"constructionworker_trainee\""},
		{kind = 2, text = "MasterJob 55"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"rabbit\""},
		{kind = 2, text = "MasterJob 180"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_creatures(data[:])
	defer destroy_creature_set(&set)
	testing.expect_value(t, error, Definition_Error.None)

	index, ok := mission_creature_type_index(&set, 55)
	testing.expect(t, ok)
	testing.expect_value(t, index, 1)
	testing.expect_value(t, set.types[index].name, "constructionworker_trainee")
	index, ok = mission_creature_type_index(&set, 180)
	testing.expect(t, ok)
	testing.expect_value(t, index, 2)
	index, ok = mission_creature_type_index(&set, 0)
	testing.expect(t, ok)
	testing.expect_value(t, index, 0)

	// A number no type declares, or a negative one, stays unmapped.
	_, ok = mission_creature_type_index(&set, 2)
	testing.expect(t, !ok)
	_, ok = mission_creature_type_index(&set, -1)
	testing.expect(t, !ok)
}

@(test)
creature_types_reject_a_job_number_declared_twice :: proc(t: ^testing.T) {
	shared := []Cif_Line{
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"a\""},
		{kind = 2, text = "MasterJob 7"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"b\""},
		{kind = 2, text = "MasterJob 7"},
	}
	data := make_cif_text_fixture(shared)
	defer delete(data)
	set, error := parse_creatures(data[:])
	defer destroy_creature_set(&set)
	testing.expect_value(t, error, Definition_Error.Invalid_Field)

	twice := []Cif_Line{
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"a\""},
		{kind = 2, text = "MasterJob 7"},
		{kind = 2, text = "MasterJob 8"},
	}
	data_twice := make_cif_text_fixture(twice)
	defer delete(data_twice)
	set_twice, error_twice := parse_creatures(data_twice[:])
	defer destroy_creature_set(&set_twice)
	testing.expect_value(t, error_twice, Definition_Error.Invalid_Field)
}
