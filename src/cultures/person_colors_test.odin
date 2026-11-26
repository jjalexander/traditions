package cultures

import "core:testing"

@(test)
remap_random_lines_read_options_weights_and_row_copies :: proc(t: ^testing.T) {
	store: Remap_Random_Store
	defer destroy_remap_random_store(&store)
	line, ok := parse_remap_random_line(&store, []string{"13", "3", "1", "200", "colors blue bright", "20", "hair red", "50"})
	testing.expect(t, ok)
	testing.expect_value(t, line.slot, 13)
	testing.expect_value(t, line.option_count, 3)
	options := store.options[line.first_option:][:line.option_count]
	testing.expect_value(t, options[0], Remap_Random_Option{copy_row = 1, weight = 200})
	testing.expect_value(t, options[1], Remap_Random_Option{remap = "colors blue bright", weight = 20})

	// Fewer pairs than the count, and a last option without its weight: what
	// is missing weighs nothing, and unlisted options are not stored.
	short, short_ok := parse_remap_random_line(&store, []string{"7", "3", "player01a", "40", "player01b"})
	testing.expect(t, short_ok)
	testing.expect_value(t, short.option_count, 2)
	options = store.options[short.first_option:][:short.option_count]
	testing.expect_value(t, options[1], Remap_Random_Option{remap = "player01b"})

	// Pairs past the count are never read.
	stored := len(store.options)
	long, long_ok := parse_remap_random_line(&store, []string{"5", "1", "colors grey dark", "50", "hair brown dark", "50"})
	testing.expect(t, long_ok)
	testing.expect_value(t, long.option_count, 1)
	testing.expect_value(t, len(store.options), stored + 1)
	testing.expect_value(t, store.options[long.first_option], Remap_Random_Option{remap = "colors grey dark", weight = 50})

	// A corrupt count cannot grow the store past what the line lists.
	stored = len(store.options)
	huge, huge_ok := parse_remap_random_line(&store, []string{"5", "2000000000", "hair red", "1"})
	testing.expect(t, huge_ok)
	testing.expect_value(t, huge.option_count, 1)
	testing.expect_value(t, len(store.options), stored + 1)

	// A rejected line leaves the store as it was.
	stored = len(store.options)
	_, bad_weight := parse_remap_random_line(&store, []string{"5", "2", "hair red", "1", "hair blond", "heavy"})
	testing.expect(t, !bad_weight)
	testing.expect_value(t, len(store.options), stored)
	_, no_count := parse_remap_random_line(&store, []string{"5"})
	testing.expect(t, !no_count)
	_, zero_count := parse_remap_random_line(&store, []string{"5", "0"})
	testing.expect(t, !zero_count)
}

@(test)
person_base_type_follows_age_and_sex :: proc(t: ^testing.T) {
	testing.expect_value(t, person_base_type_name(2 | 4), "civilian")
	// Job bits (64 worker, 128 soldier) do not change the base type.
	testing.expect_value(t, person_base_type_name(2 | 4 | 128), "civilian")
	testing.expect_value(t, person_base_type_name(2 | 8), "woman_01")
	testing.expect_value(t, person_base_type_name(2 | 4 | 16), "boy_00")
	testing.expect_value(t, person_base_type_name(2 | 8 | 16), "girl_00")
	testing.expect_value(t, person_base_type_name(2 | 4 | 32), "baby_male")
	testing.expect_value(t, person_base_type_name(2 | 8 | 32), "baby_female")
	// A boy must carry exactly the human, male and child bits.
	testing.expect_value(t, person_base_type_name(2 | 4 | 8 | 16), "girl_00")
}

@(test)
person_rng_is_park_miller :: proc(t: ^testing.T) {
	rng := person_rng_seed(0)
	testing.expect_value(t, rng.state, u32(1))
	expected := [?]u32{16807, 282475249, 1622650073, 984943658}
	for value in expected { testing.expect_value(t, person_rng_next(&rng), value) }
}

@(private = "file")
Person_Fixture :: struct {
	remaps:         Cdf_Remaps,
	creature_data:  [dynamic]u8,
	creatures:      Creature_Set,
	group_data:     [dynamic]u8,
	groups:         Remap_Random_Groups,
}

// Three base tables, each one channel counting 0..255: "Mann1" in red,
// "Frau1" in green, "Colours" in blue. Remap16 rows come from "Colours", so
// row r of a person reads back as blue 16 * selector + entry.
@(private = "file")
make_person_fixture :: proc(t: ^testing.T, fixture: ^Person_Fixture) {
	fixture.remaps.tables = make([dynamic]Cdf_Remap_Table)
	fixture.remaps.derived = make([dynamic]Cdf_Remap16)
	for name, channel in ([]string{"Colours", "Frau1", "Mann1"}) {
		table := Cdf_Remap_Table{name = name}
		for i in 0 ..< 256 { table.palette[i] = u32(i) << uint(8 * channel) }
		append(&fixture.remaps.tables, table)
	}
	append(&fixture.remaps.derived,
		Cdf_Remap16{name = "red", base_index = 0, selector = 3},
		Cdf_Remap16{name = "player a", base_index = 0, selector = 5},
		Cdf_Remap16{name = "player b", base_index = 0, selector = 6},
		Cdf_Remap16{name = "beer", base_index = 0, selector = 9},
	)
	creature_lines := []Cif_Line{
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"civilian\""},
		{kind = 2, text = "MasterType 2 4"},
		{kind = 2, text = "RemapName \"Mann1\""},
		{kind = 2, text = "RemapRandom 1 1 \"red\" 50"},
		{kind = 2, text = "RemapRandom 10 1 1 50"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"woman_01\""},
		{kind = 2, text = "MasterType 2 8"},
		{kind = 2, text = "RemapName \"Frau1\""},
		{kind = 2, text = "RemapRandom 17 1 \"red\" 50"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"carrier\""},
		{kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"baby_female\""},
		{kind = 2, text = "MasterType 2 8 32"},
		{kind = 2, text = "RemapName \"Frau1\""},
	}
	fixture.creature_data = make_cif_text_fixture(creature_lines)
	error: Definition_Error
	fixture.creatures, error = parse_creatures(fixture.creature_data[:])
	testing.expect_value(t, error, Definition_Error.None)
	group_lines := []Cif_Line{
		{kind = 1, text = "view_only"},
		{kind = 1, text = "RemapRandom"},
		{kind = 2, text = "Name \"Player_0_Color_Man\""},
		{kind = 2, text = "RemapRandom 7 2 \"player a\" 40 \"player b\""},
		{kind = 2, text = "RemapRandom 12 1 7 50"},
		{kind = 1, text = "RemapRandom"},
		{kind = 2, text = "Name \"Player_0_Color_Woman\""},
		{kind = 2, text = "RemapRandom 28 1 \"player b\" 30"},
		{kind = 2, text = "RemapRandom 23 1 28 1"},
		{kind = 1, text = "RemapRandom"},
		{kind = 2, text = "Name \"Player_5_Color_Man\""},
		{kind = 2, text = "RemapRandom 7 1 \"player b\" 10"},
		{kind = 1, text = "RemapRandom"},
		{kind = 2, text = "Name \"Fur_Male\""},
		{kind = 2, text = "RemapRandom 2 1 \"red\" 5"},
		{kind = 1, text = "RemapRandom"},
		{kind = 2, text = "Name \"Fur_Female\""},
		{kind = 2, text = "RemapRandom 3 1 \"red\" 5"},
	}
	fixture.group_data = make_cif_text_fixture(group_lines)
	fixture.groups, error = parse_remap_random_groups(fixture.group_data[:])
	testing.expect_value(t, error, Definition_Error.None)
}

@(private = "file")
destroy_person_fixture :: proc(fixture: ^Person_Fixture) {
	destroy_remap_random_groups(&fixture.groups)
	delete(fixture.group_data)
	destroy_creature_set(&fixture.creatures)
	delete(fixture.creature_data)
	destroy_cdf_remaps(&fixture.remaps)
}

@(private = "file")
expect_row :: proc(t: ^testing.T, colors: ^[256]Rgb, row: int, expected: proc(entry: int) -> Rgb, loc := #caller_location) {
	for entry in 0 ..< 16 {
		testing.expect_value(t, colors[row * 16 + entry], expected(entry), loc = loc)
	}
}

@(test)
creature_types_keep_master_type_and_remap_random_lines :: proc(t: ^testing.T) {
	fixture: Person_Fixture
	make_person_fixture(t, &fixture)
	defer destroy_person_fixture(&fixture)
	civilian := &fixture.creatures.types[0]
	testing.expect_value(t, civilian.master_type, 2 | 4)
	testing.expect_value(t, civilian.remap_random.line_count, 2)
	testing.expect_value(t, fixture.creatures.types[2].master_type, 2 | 4 | 64)
	testing.expect_value(t, fixture.creatures.types[2].remap_random.line_count, 0)
	testing.expect_value(t, len(fixture.groups.groups), 5)
	lines, found := find_remap_random_group(&fixture.groups, "player_0_color_woman")
	testing.expect(t, found)
	testing.expect_value(t, lines.line_count, 2)
}

@(test)
a_worker_wears_his_base_type_and_player_colours :: proc(t: ^testing.T) {
	fixture: Person_Fixture
	make_person_fixture(t, &fixture)
	defer destroy_person_fixture(&fixture)
	colors: [256]Rgb
	// The carrier type has no remap of its own: he is coloured as a civilian.
	error := build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 4 | 64, 0, "", 7)
	testing.expect_value(t, error, Person_Colors_Error.None)
	// Untouched rows keep Mann1's RGB words, here red.
	expect_row(t, &colors, 0, proc(e: int) -> Rgb { return Rgb{u8(e), 0, 0} })
	expect_row(t, &colors, 2, proc(e: int) -> Rgb { return Rgb{u8(32 + e), 0, 0} })
	// Row 1 is the "red" Remap16 (Colours row 3); row 10 copies it.
	expect_row(t, &colors, 1, proc(e: int) -> Rgb { return Rgb{0, 0, u8(48 + e)} })
	expect_row(t, &colors, 10, proc(e: int) -> Rgb { return Rgb{0, 0, u8(48 + e)} })
	// "player b" has no weight, so the player row is always "player a"; row 12 copies it.
	expect_row(t, &colors, 7, proc(e: int) -> Rgb { return Rgb{0, 0, u8(80 + e)} })
	expect_row(t, &colors, 12, proc(e: int) -> Rgb { return Rgb{0, 0, u8(80 + e)} })

	// A player past the ten colours wears colour 0; a tribe adds its group last.
	tribal: [256]Rgb
	error = build_person_colors(&tribal, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 4, 12, "Fur", 7)
	testing.expect_value(t, error, Person_Colors_Error.None)
	expect_row(t, &tribal, 2, proc(e: int) -> Rgb { return Rgb{0, 0, u8(48 + e)} })
	expect_row(t, &tribal, 7, proc(e: int) -> Rgb { return Rgb{0, 0, u8(80 + e)} })

	// The group follows the colour, not the player: colour 5 wears Player_5.
	violet: [256]Rgb
	error = build_person_colors(&violet, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 4, 5, "", 7)
	testing.expect_value(t, error, Person_Colors_Error.None)
	expect_row(t, &violet, 7, proc(e: int) -> Rgb { return Rgb{0, 0, u8(96 + e)} })

	// With faction colours the player rows wear the faction's first ramp (the
	// group picks "player a", its first option); colours past the original ten
	// still find a group.
	faction: [256]Rgb
	error = build_person_colors(&faction, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 4, 12, "", 7, factions = true)
	testing.expect_value(t, error, Person_Colors_Error.None)
	ramp := faction_ramp(12)
	for i in 0 ..< 16 {
		testing.expect_value(t, faction[7 * 16 + i], ramp[i])
		testing.expect_value(t, faction[12 * 16 + i], ramp[i])
	}
	// Rows outside the player group are as without factions.
	testing.expect_value(t, faction[1 * 16 + 3], colors[1 * 16 + 3])

	// A missing player group is reported, not guessed.
	error = build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 4, 3, "", 7)
	testing.expect_value(t, error, Person_Colors_Error.No_Player_Group)
	error = build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 4 | 16, 0, "", 7)
	testing.expect_value(t, error, Person_Colors_Error.No_Base_Type)
}

@(test)
a_woman_takes_slots_above_fifteen_as_rows :: proc(t: ^testing.T) {
	fixture: Person_Fixture
	make_person_fixture(t, &fixture)
	defer destroy_person_fixture(&fixture)
	colors: [256]Rgb
	error := build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 8, 0, "", 1)
	testing.expect_value(t, error, Person_Colors_Error.None)
	expect_row(t, &colors, 0, proc(e: int) -> Rgb { return Rgb{0, u8(e), 0} })
	// Slot 17 is row 1; 28 is row 12; 23 copies row 12 into row 7.
	expect_row(t, &colors, 1, proc(e: int) -> Rgb { return Rgb{0, 0, u8(48 + e)} })
	expect_row(t, &colors, 12, proc(e: int) -> Rgb { return Rgb{0, 0, u8(96 + e)} })
	expect_row(t, &colors, 7, proc(e: int) -> Rgb { return Rgb{0, 0, u8(96 + e)} })

	// A woman takes her tribe's _Female group; a baby skips the tribe.
	error = build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 8, 0, "Fur", 1)
	testing.expect_value(t, error, Person_Colors_Error.None)
	expect_row(t, &colors, 3, proc(e: int) -> Rgb { return Rgb{0, 0, u8(48 + e)} })
	error = build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 8 | 32, 0, "Fur", 1)
	testing.expect_value(t, error, Person_Colors_Error.None)
	expect_row(t, &colors, 3, proc(e: int) -> Rgb { return Rgb{0, u8(48 + e), 0} })
	// A tribe whose group the file lacks is reported.
	error = build_person_colors(&colors, &fixture.remaps, &fixture.creatures, &fixture.groups, 2 | 8, 0, "Scales", 1)
	testing.expect_value(t, error, Person_Colors_Error.No_Tribe_Group)
}

@(test)
players_take_their_tribe_colours_from_the_script :: proc(t: ^testing.T) {
	tribe_lines := []Cif_Line{
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 0"},
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 2"},
		{kind = 2, text = "ColorReplacement \"Maya_Colors\""},
	}
	data := make_cif_text_fixture(tribe_lines)
	defer delete(data)
	tribes, error := parse_tribes(data[:])
	defer destroy_tribe_set(&tribes)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, tribes.tribes[0].color_replacement, "")
	testing.expect_value(t, tribes.tribes[1].color_replacement, "Maya_Colors")
	testing.expect_value(t, tribes.unmodelled_fields, 0)

	mission: Mission_Definition
	mission.cif.lines = make([dynamic]Cif_Line, context.temp_allocator)
	append(&mission.cif.lines,
		Cif_Line{kind = 1, text = "Other"},
		Cif_Line{kind = 2, text = "Tribe 3 2"},
		Cif_Line{kind = 1, text = "StartUp"},
		Cif_Line{kind = 2, text = "Tribe 1 2"},
		Cif_Line{kind = 2, text = "tribe 2 0"},
		Cif_Line{kind = 2, text = "Tribe 4 9"},
		Cif_Line{kind = 2, text = "Tribe 99 2"},
		Cif_Line{kind = 2, text = "Tribe 1 7"},
	)
	colors := mission_tribe_colors(&mission, &tribes)
	// Player 1 is Maya, and a later command naming an unknown tribe does not
	// undo that. Tribe outside StartUp, an unknown tribe and players without a
	// command keep the Vikings' (none).
	testing.expect_value(t, colors[1], "Maya_Colors")
	testing.expect_value(t, colors[0], "")
	testing.expect_value(t, colors[2], "")
	testing.expect_value(t, colors[3], "")
	testing.expect_value(t, colors[4], "")
}

@(test)
critters_are_white_and_factions_never_are :: proc(t: ^testing.T) {
	defaults := [MAX_JOB_PLAYERS]int{0, 1, 2, 3, 4, 5, 6, 7}
	testing.expect_value(t, heart_colour(defaults, 255), NO_FACTION_COLOUR)
	testing.expect_value(t, heart_colour(defaults, -1), NO_FACTION_COLOUR)
	// Slots 6 and 7 are not factions.
	testing.expect_value(t, heart_colour(defaults, 6), NO_FACTION_COLOUR)
	testing.expect_value(t, heart_colour(defaults, 3), 3)
	// Every faction colour is coloured: no channel spread under 40 at the base.
	for base in FACTION_COLOURS {
		hi := max(base.r, base.g, base.b)
		lo := min(base.r, base.g, base.b)
		testing.expect(t, int(hi) - int(lo) >= 40)
	}
}

@(test)
faction_ramps_run_dark_to_light_through_the_base :: proc(t: ^testing.T) {
	for colour in 0 ..< FACTION_COLOUR_COUNT {
		ramp := faction_ramp(colour)
		testing.expect_value(t, ramp[11], FACTION_COLOURS[colour])
		for i in 1 ..< 16 {
			a, b := ramp[i - 1], ramp[i]
			testing.expect(t, int(a.r) + int(a.g) + int(a.b) <= int(b.r) + int(b.g) + int(b.b))
		}
		soft := faction_ramp_soft(colour)
		testing.expect_value(t, soft[0], ramp[2])
		testing.expect_value(t, soft[15], ramp[10])
	}
	// Out of range reads as colour 0.
	testing.expect_value(t, faction_ramp(16), faction_ramp(0))
	testing.expect_value(t, faction_ramp(-1), faction_ramp(0))
}

@(test)
faction_sign_tables_replace_only_the_player_rows :: proc(t: ^testing.T) {
	remaps: Cdf_Remaps
	defer destroy_cdf_remaps(&remaps)
	blue := Cdf_Remap_Table{name = "Sign_Player00"}
	white := Cdf_Remap_Table{name = "Sign_Player06"}
	for i in 0 ..< 256 {
		blue.palette[i] = 0x00010203
		white.palette[i] = 0x00fafafa
	}
	append(&remaps.tables, blue, white)
	colours, ok := faction_sign_colours(&remaps, 5)
	testing.expect(t, ok)
	ramp, soft := faction_ramp(5), faction_ramp_soft(5)
	testing.expect_value(t, colours[15], Rgb{1, 2, 3})
	testing.expect_value(t, colours[16], ramp[0])
	testing.expect_value(t, colours[31], ramp[15])
	testing.expect_value(t, colours[32], Rgb{1, 2, 3})
	testing.expect_value(t, colours[223], Rgb{1, 2, 3})
	testing.expect_value(t, colours[224], ramp[0])
	testing.expect_value(t, colours[240], soft[0])
	testing.expect_value(t, colours[255], soft[15])
	// The rings, 64-79, take the faction's ring ramp.
	rings, rings_ok := faction_ring_ramp(&remaps, faction_ring_colour(&remaps, 5))
	testing.expect(t, rings_ok)
	testing.expect_value(t, colours[63], Rgb{1, 2, 3})
	testing.expect_value(t, colours[64], rings[0])
	testing.expect_value(t, colours[79], rings[15])
	testing.expect_value(t, colours[80], Rgb{1, 2, 3})
	// No faction keeps the original white table, all but its rings.
	none, none_ok := faction_sign_colours(&remaps, NO_FACTION_COLOUR)
	testing.expect(t, none_ok)
	testing.expect_value(t, none[20], Rgb{250, 250, 250})
	testing.expect_value(t, none[80], Rgb{250, 250, 250})
}

@(test)
banner_rings_stand_out_from_every_faction_cloth :: proc(t: ^testing.T) {
	remaps: Cdf_Remaps
	defer destroy_cdf_remaps(&remaps)
	// A gold ring ramp like the original's, and its green one.
	gold := Cdf_Remap_Table{name = "Sign_Player00"}
	green := Cdf_Remap_Table{name = "Sign_Player07"}
	white := Cdf_Remap_Table{name = "Sign_Player06"}
	for i in 0 ..< 256 {
		k := u32(i & 15)
		gold.palette[i] = (0x37 + k * 12) << 16 | (0x07 + k * 16) << 8
		green.palette[i] = (0x27 + k * 10) << 8 | (0x0f + k)
		white.palette[i] = 0x00010101 * (0x0a + k * 15)
	}
	append(&remaps.tables, gold, green, white)
	for colour in NO_FACTION_COLOUR ..< FACTION_COLOUR_COUNT {
		cloth := faction_ramp(colour)
		if colour == NO_FACTION_COLOUR {
			words, _ := remap_table_rgb(&remaps, NO_FACTION_SIGN_TABLE)
			copy(cloth[:], words[16:32])
		}
		rings, ok := faction_ring_ramp(&remaps, faction_ring_colour(&remaps, colour))
		testing.expect(t, ok)
		score := ring_contrast(rings, cloth)
		testing.expectf(t, score >= 120, "colour %d: ring contrast %.0f", colour, score)
	}
	// Orange cloth never gets the original's gold rings.
	testing.expect(t, faction_ring_colour(&remaps, 7) != .Gold)
}

@(test)
players_take_their_colours_from_the_script :: proc(t: ^testing.T) {
	mission: Mission_Definition
	mission.cif.lines = make([dynamic]Cif_Line, context.temp_allocator)
	defaults := mission_player_colors(&mission)
	testing.expect(t, defaults == [MAX_JOB_PLAYERS]int{0, 1, 2, 3, 4, 5, 6, 7})

	// Ice Age (f_009) makes the human violet; the others below test the rules.
	append(&mission.cif.lines,
		Cif_Line{kind = 1, text = "Other"},
		Cif_Line{kind = 2, text = "PlayerColor 4 7"},
		Cif_Line{kind = 1, text = "StartUp"},
		Cif_Line{kind = 2, text = "PlayerColor 0 5"},
		Cif_Line{kind = 2, text = "PlayerColor 1 0"},
		Cif_Line{kind = 2, text = "PlayerColor 2 8 8"},
		Cif_Line{kind = 2, text = "playercolor 3 2"},
		Cif_Line{kind = 2, text = "PlayerColor 3 10"},
		Cif_Line{kind = 2, text = "PlayerColor 3 -1"},
		Cif_Line{kind = 2, text = "PlayerColor 1 9"},
		Cif_Line{kind = 2, text = "PlayerColor 6 4"},
		Cif_Line{kind = 2, text = "PlayerColor -1 4"},
		Cif_Line{kind = 2, text = "PlayerColor 99 4"},
		Cif_Line{kind = 2, text = "PlayerColor 5"},
	)
	colors := mission_player_colors(&mission)
	// A later command overwrites (player 1), a third token is never read
	// (player 2), a colour of the sixteen is taken and one outside them
	// leaves the earlier one (player 3), and commands outside StartUp or naming
	// a player past the six slots change nothing.
	testing.expect(t, colors == [MAX_JOB_PLAYERS]int{5, 9, 8, 10, 4, 5, 6, 7})

	// Lookups clamp to the sixteen faction colours; the original's ten player
	// groups clamp to colour 0.
	testing.expect_value(t, player_colour(colors, 0), 5)
	testing.expect_value(t, player_colour(colors, 3), 10)
	testing.expect_value(t, player_colour(colors, 255), 0)
	testing.expect_value(t, player_colour(colors, -1), 0)
	testing.expect_value(t, person_colour_index(12), 0)
}

@(test)
remap_random_draws_once_per_line_and_picks_by_weight :: proc(t: ^testing.T) {
	fixture: Person_Fixture
	make_person_fixture(t, &fixture)
	defer destroy_person_fixture(&fixture)
	store: Remap_Random_Store
	defer destroy_remap_random_store(&store)
	// Weights 10, 40, 10. From state 1 the draws are 16807, 282475249 and
	// 1622650073: 7, 49 and 53 modulo 60, so options 0, 1, 2 in turn.
	args := []string{"4", "3", "red", "10", "player a", "40", "player b", "10"}
	for _ in 0 ..< 3 {
		line, ok := parse_remap_random_line(&store, args)
		testing.expect(t, ok)
		append(&store.lines, line)
	}
	colors: [256]Rgb
	rows := [3]int{3, 5, 6}
	for row, i in rows {
		rng := person_rng_seed(0)
		missing := apply_remap_random(&colors, &fixture.remaps, &store, {first_line = 0, line_count = i + 1}, &rng)
		testing.expect_value(t, missing, 0)
		testing.expect_value(t, colors[4 * 16 + 2], Rgb{0, 0, u8(row * 16 + 2)})
	}
	// A line whose options weigh nothing still draws, and changes nothing.
	clear(&store.lines)
	nothing, _ := parse_remap_random_line(&store, []string{"4", "1", "red"})
	append(&store.lines, nothing)
	rng := person_rng_seed(0)
	before := colors
	apply_remap_random(&colors, &fixture.remaps, &store, {first_line = 0, line_count = 1}, &rng)
	testing.expect_value(t, rng.state, u32(16807))
	testing.expect(t, colors == before)
}

@(test)
carried_goods_paint_rows_fourteen_and_fifteen :: proc(t: ^testing.T) {
	fixture: Person_Fixture
	make_person_fixture(t, &fixture)
	defer destroy_person_fixture(&fixture)
	colors: [256]Rgb
	apply_person_carry_rows(&colors, &fixture.remaps, []string{"beer"})
	expect_row(t, &colors, 14, proc(e: int) -> Rgb { return Rgb{0, 0, u8(144 + e)} })
	// One table leaves row 15 alone; an unknown name changes nothing.
	expect_row(t, &colors, 15, proc(e: int) -> Rgb { return Rgb{} })
	apply_person_carry_rows(&colors, &fixture.remaps, []string{"nothing", "red"})
	expect_row(t, &colors, 14, proc(e: int) -> Rgb { return Rgb{0, 0, u8(144 + e)} })
	expect_row(t, &colors, 15, proc(e: int) -> Rgb { return Rgb{0, 0, u8(48 + e)} })
}
