package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
house_sign_offset_follows_the_offset_row_alone :: proc(t: ^testing.T) {
	// SignOffsets of the potter, swords, armory and goldsmith (0x4352d1 at 32/14).
	testing.expect_value(t, house_sign_offset(0, 3), rl.Vector2{16, 42})
	testing.expect_value(t, house_sign_offset(2, 1), rl.Vector2{80, 14})
	testing.expect_value(t, house_sign_offset(-2, 2), rl.Vector2{-64, 28})
	testing.expect_value(t, house_sign_offset(-1, 3), rl.Vector2{-16, 42})
	// A negative odd row shifts right as well.
	testing.expect_value(t, house_sign_offset(0, -1), rl.Vector2{16, -14})
}

@(test)
house_signs_stack_upward_onto_the_anchor :: proc(t: ^testing.T) {
	testing.expect_value(t, house_sign_stack_y(0, 1), 0)
	testing.expect_value(t, house_sign_stack_y(0, 3), -50)
	testing.expect_value(t, house_sign_stack_y(1, 3), -25)
	testing.expect_value(t, house_sign_stack_y(2, 3), 0)
}

@(test)
house_sign_frame_marks_carriers_and_soldiers :: proc(t: ^testing.T) {
	civil :: MASTER_TYPE_HUMAN | MASTER_TYPE_MALE
	testing.expect_value(t, house_sign_frame(17, civil), 1)
	testing.expect_value(t, house_sign_frame(60, civil), 1)
	testing.expect_value(t, house_sign_frame(23, civil), 2)
	testing.expect_value(t, house_sign_frame(82, civil | MASTER_TYPE_SOLDIER), 3)
	// The soldier test runs after the carrier test (0x4147a3).
	testing.expect_value(t, house_sign_frame(17, civil | MASTER_TYPE_SOLDIER), 3)
}

@(test)
house_definitions_read_the_sign_offset :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"stock_tent\""},
		{kind = 2, text = "TempLandscape \"stock_tent\""},
		{kind = 2, text = "SignOffset 1 3"},
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"fountain_tent\""},
		{kind = 2, text = "SignOffset -3 -2"},
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"plain\""},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_houses(data[:])
	defer destroy_house_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(set.houses), 3)
	testing.expect(t, set.houses[0].has_sign)
	testing.expect_value(t, set.houses[0].sign_x, 1)
	testing.expect_value(t, set.houses[0].sign_y, 3)
	testing.expect_value(t, set.houses[1].sign_x, -3)
	testing.expect_value(t, set.houses[1].sign_y, -2)
	testing.expect(t, !set.houses[2].has_sign)
	testing.expect_value(t, set.unmodelled_fields, 0)

	bad := []Cif_Line{
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"stock_tent\""},
		{kind = 2, text = "SignOffset 1"},
	}
	bad_data := make_cif_text_fixture(bad)
	defer delete(bad_data)
	bad_set, bad_error := parse_houses(bad_data[:])
	destroy_house_set(&bad_set)
	testing.expect_value(t, bad_error, Definition_Error.Invalid_Field)
}

@(test)
house_signs_take_the_sign_table_palette_words_not_its_remap :: proc(t: ^testing.T) {
	// The installed Sign_Player05 maps source 20 to a brown system entry while
	// its palette word is violet (55,5,83); the sign shows the word.
	remaps: Cdf_Remaps
	defer destroy_cdf_remaps(&remaps)
	table := Cdf_Remap_Table{name = "Sign_Player05"}
	table.remap[20] = 31
	table.palette[20] = 0x00370553
	append(&remaps.tables, table)
	colours, ok := remap_table_rgb(&remaps, "sign_player05")
	testing.expect(t, ok)
	testing.expect_value(t, colours[20], Rgb{55, 5, 83})
	_, missing := remap_table_rgb(&remaps, "sign_player04")
	testing.expect(t, !missing)
}

@(test)
houses_and_signs_take_palette_words_other_elements_the_remap :: proc(t: ^testing.T) {
	// 0x40609d: Mode 2 (houses and their goods), 29 (signs) and 90 only.
	testing.expect(t, element_takes_palette_words(2))
	testing.expect(t, element_takes_palette_words(29))
	testing.expect(t, element_takes_palette_words(90))
	testing.expect(t, !element_takes_palette_words(0))
	testing.expect(t, !element_takes_palette_words(91))

	assets: Render_Assets
	defer destroy_cdf_remaps(&assets.remaps)
	table := Cdf_Remap_Table{name = "haus1"}
	table.remap[5] = 7
	table.palette[5] = 0x00102030
	append(&assets.remaps.tables, table)
	assets.identity_palette[7] = Rgb{200, 100, 50}
	pixels := []u8{0, 5}
	sprite := Sprite{width = 2, height = 1, pixels = pixels}

	house := Landscape_Element{mode = 2, remap_name = "haus1"}
	got, ok := landscape_sprite_rgba(&house, &sprite, &assets, false)
	testing.expect(t, ok)
	testing.expect_value(t, got[0].a, u8(0))
	testing.expect_value(t, got[1], rl.Color{0x10, 0x20, 0x30, 255})

	tree := Landscape_Element{mode = 0, remap_name = "haus1"}
	got, ok = landscape_sprite_rgba(&tree, &sprite, &assets, false)
	testing.expect(t, ok)
	testing.expect_value(t, got[1], rl.Color{200, 100, 50, 255})

	missing := Landscape_Element{mode = 2, remap_name = "nothing"}
	_, ok = landscape_sprite_rgba(&missing, &sprite, &assets, false)
	testing.expect(t, !ok)
}

@(test)
house_signs_list_workers_and_carriers_in_their_player_colour :: proc(t: ^testing.T) {
	view: Map_View
	defer delete(view.mission_houses)
	defer delete(view.house_signs)
	append(&view.mission_houses, Mission_House_Draw{x = 10, y = 20, player = 0})
	append(&view.mission_houses, Mission_House_Draw{x = 30, y = 40, player = 1})
	// Player 0 plays in colour 5 (violet), player 1 in colour 0: the remap is the
	// colour's, not the player index's.
	view.player_colors = {5, 0, 2, 3, 4, 5, 6, 7}

	session: Job_Session
	defer delete(session.settlers)
	defer delete(session.workplaces)
	// The workplaces list the houses in another order than the mission draws.
	append(&session.workplaces, Job_Workplace{player = 1, x = 30, y = 40})
	append(&session.workplaces, Job_Workplace{player = 0, x = 10, y = 20})
	// The carrier arrived first and holds place 0, so his sign comes first even
	// though he is listed later.
	append(&session.settlers, Job_Settler{player = 0, workplace = 1, slot = .Worker, place = 1, jobs = {job = 23}})
	append(&session.settlers, Job_Settler{player = 0, workplace = 1, slot = .Carrier, place = 0, jobs = {job = 17}})
	append(&session.settlers, Job_Settler{player = 0, workplace = 1, slot = .Student, place = 2, jobs = {job = 23}})
	append(&session.settlers, Job_Settler{player = 0, workplace = 1, slot = .Visitor, place = 12, jobs = {job = 23}})
	append(&session.settlers, Job_Settler{player = 0, workplace = -1, place = 12, jobs = {job = 23}})
	append(&session.settlers, Job_Settler{player = 1, workplace = 0, slot = .Worker, place = 0, jobs = {job = 60}})

	rebuild_house_signs(&view, &session)
	testing.expect_value(t, len(view.house_signs), 5)
	testing.expect_value(t, view.house_signs[0], House_Sign_Draw{house = 0, frame = 1, colour = 5, place = 0})
	testing.expect_value(t, view.house_signs[1], House_Sign_Draw{house = 0, frame = 2, colour = 5, place = 1})
	// Students and visitors carry the shields the original leaves unused.
	testing.expect_value(t, view.house_signs[2], House_Sign_Draw{house = 0, frame = HOUSE_SIGN_STUDENT, colour = 5, place = 2})
	testing.expect_value(t, view.house_signs[3], House_Sign_Draw{house = 0, frame = HOUSE_SIGN_VISITOR, colour = 5, place = 12})
	testing.expect_value(t, view.house_signs[4], House_Sign_Draw{house = 1, frame = 1, colour = 0, place = 0})

	// A rebuild replaces the list rather than adding to it.
	session.settlers[0].slot = .None
	session.settlers[0].workplace = -1
	rebuild_house_signs(&view, &session)
	testing.expect_value(t, len(view.house_signs), 4)
}

@(test)
house_families_pick_their_banners :: proc(t: ^testing.T) {
	testing.expect_value(t, house_banner_for(0), -1)
	testing.expect_value(t, house_banner_for(FAMILY_MAN), 0)
	testing.expect_value(t, house_banner_for(FAMILY_WOMAN | FAMILY_CHILD), 0)
	testing.expect_value(t, house_banner_for(FAMILY_MAN | FAMILY_WOMAN), 1)
	testing.expect_value(t, house_banner_for(FAMILY_MAN | FAMILY_WOMAN | FAMILY_CHILD), 2)

	// A couple, a single man, and a child: the child joins the couple.
	members := []Family_Member{
		{settler = 3, kind = FAMILY_MAN, partner = 7},
		{settler = 4, kind = FAMILY_MAN, partner = -1},
		{settler = 5, kind = FAMILY_CHILD, partner = -1},
		{settler = 7, kind = FAMILY_WOMAN, partner = 3},
	}
	flags, count := house_family_flags(members)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, flags[0], FAMILY_MAN | FAMILY_WOMAN | FAMILY_CHILD)
	testing.expect_value(t, flags[1], FAMILY_MAN)

	// With no couple a child joins the first family; alone it starts one.
	flags, count = house_family_flags(members[1:3])
	testing.expect_value(t, count, 1)
	testing.expect_value(t, flags[0], FAMILY_MAN | FAMILY_CHILD)
	flags, count = house_family_flags(members[2:3])
	testing.expect_value(t, count, 1)
	testing.expect_value(t, flags[0], FAMILY_CHILD)
}

@(test)
house_banners_stack_and_animate :: proc(t: ^testing.T) {
	testing.expect_value(t, house_banner_stack_y(0, 2), -30)
	testing.expect_value(t, house_banner_stack_y(1, 2), 0)
	testing.expect_value(t, house_banner_frame(0, 0, 0), 0)
	testing.expect_value(t, house_banner_frame(3, 2, 6), (3 + 2 + 4) % 8)
}
