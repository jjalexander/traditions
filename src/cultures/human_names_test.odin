package cultures

import "core:testing"

human_names_test_lines :: proc() -> [14]Cif_Line {
	return [14]Cif_Line{
		{kind = 1, text = "NameGroup"}, {kind = 2, text = "Mode 0 1"},
		{kind = 2, text = "Name \"Ralf\""}, {kind = 2, text = "Name \"Sven\""}, {kind = 2, text = "Name \"Sven\""},
		{kind = 1, text = "NameGroup"}, {kind = 2, text = "Mode 0 0"}, {kind = 2, text = "Name \"Ingrid\""},
		{kind = 1, text = "NameGroup"}, {kind = 2, text = "Mode 2 1"}, {kind = 2, text = "Name \"Kokopotl\""},
		{kind = 1, text = "NameGroup"}, {kind = 2, text = "Mode 4 0"},
		{kind = 2, text = "Name \"A name of exactly thirty-five chars\""},
	}
}

@(test)
human_names_parse_groups_by_tribe_and_sex_and_count_repeats :: proc(t: ^testing.T) {
	lines := human_names_test_lines()
	names := human_names_from_lines(lines[:])
	defer {
		for &tribe in names.lists { for &list in tribe { delete(list) } }
	}
	testing.expect_value(t, len(names.lists[0][1]), 3)
	testing.expect_value(t, names.lists[0][1][1], "Sven")
	testing.expect_value(t, len(names.lists[0][0]), 1)
	testing.expect_value(t, len(names.lists[2][1]), 1)
	testing.expect_value(t, len(names.lists[2][0]), 0)
	testing.expect_value(t, len(names.lists[4][0][0]), HUMAN_NAME_MAX)
	testing.expect_value(t, len(names.lists[3][1]), 0)
}

@(test)
human_names_pick_by_tribe_and_sex_with_one_draw_and_fallbacks :: proc(t: ^testing.T) {
	lines := human_names_test_lines()
	names := human_names_from_lines(lines[:])
	defer {
		for &tribe in names.lists { for &list in tribe { delete(list) } }
	}
	man, woman, none := MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, MASTER_TYPE_HUMAN | MASTER_TYPE_FEMALE, MASTER_TYPE_HUMAN
	seed := u32(12345)
	expected_seed := seed
	index := int(needs_random(&expected_seed) % 3)
	testing.expect_value(t, human_name_roll(&names, 0, 0, man, &seed), names.lists[0][1][index])
	// One draw, from the same stream.
	testing.expect_value(t, seed, expected_seed)

	// One-entry lists pick that entry, per tribe and sex.
	testing.expect_value(t, human_name_roll(&names, 0, 0, woman, &seed), "Ingrid")
	testing.expect_value(t, human_name_roll(&names, 1, 2, man, &seed), "Kokopotl")
	testing.expect_value(t, len(human_name_roll(&names, 5, 4, woman, &seed)), HUMAN_NAME_MAX)

	// No list, an invalid owner or no sex bit: placeholders, and no draw when
	// there is nothing to pick.
	before := seed
	testing.expect_value(t, human_name_roll(&names, 0, 3, man, &seed), HUMAN_NAME_NONE)
	testing.expect_value(t, human_name_roll(&names, 6, 0, man, &seed), HUMAN_NAME_NONE)
	testing.expect_value(t, human_name_roll(&names, 255, 0, man, &seed), HUMAN_NAME_NONE)
	testing.expect_value(t, human_name_roll(&names, 0, 0, none, &seed), HUMAN_NAME_NO_SEX)
	testing.expect_value(t, human_name_roll(nil, 0, 0, man, &seed), HUMAN_NAME_NONE)
	testing.expect_value(t, seed, before)
}

@(test)
human_names_session_names_settlers_births_and_keeps_them_when_growing :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 2, text = "TextFile \"data_m\\x_txt.ini\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 0 10 10 1"},
		{kind = 2, text = "SetCreature 0 1 11 10 1"},
		{kind = 2, text = "SetCreature 7 0 12 10 1"},
		{kind = 2, text = "SetCreature 0 0 13 10 1"},
		{kind = 2, text = "SetCreatureName 13 10 3"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	mission, mission_error := parse_mission(data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)
	name_lines := human_names_test_lines()
	names := human_names_from_lines(name_lines[:])
	defer {
		for &tribe in names.lists { for &list in tribe { delete(list) } }
	}

	jobs: Job_View
	error := begin_job_session(&jobs.session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:], names = &names)
	defer destroy_job_session(&jobs.session)
	testing.expect_value(t, error, Definition_Error.None)
	session := &jobs.session
	testing.expect_value(t, len(session.settlers), 4)
	in_list :: proc(list: [dynamic]string, name: string) -> bool {
		for entry in list { if entry == name { return true } }
		return false
	}
	testing.expect(t, in_list(names.lists[0][1], job_session_generated_name(&session.settlers[0])))
	testing.expect_value(t, job_session_generated_name(&session.settlers[1]), "Ingrid")
	// Player 7 has no slot: the placeholder.
	testing.expect_value(t, job_session_generated_name(&session.settlers[2]), HUMAN_NAME_NONE)
	got, named := job_settler_name(&jobs, 1)
	testing.expect(t, named)
	testing.expect_value(t, got, "Ingrid")

	// SetCreatureName overwrites the drawn name (the draw still happened).
	texts_lines := []Cif_Line{{kind = 1, text = "text"}, {kind = 2, text = "sn 3 \"Gunnar\""}}
	texts_data := make_cif_text_fixture(texts_lines)
	defer delete(texts_data)
	texts, texts_error := parse_mission_texts(texts_data[:])
	defer destroy_mission_texts(&texts)
	testing.expect_value(t, texts_error, Definition_Error.None)
	jobs.texts, jobs.has_texts = texts, true
	testing.expect(t, session.settlers[3].has_name)
	testing.expect(t, job_session_generated_name(&session.settlers[3]) != "")
	got, named = job_settler_name(&jobs, 3)
	testing.expect(t, named)
	testing.expect_value(t, got, "Gunnar")
	// Unnamed by the script: his drawn name shows.
	got, _ = job_settler_name(&jobs, 0)
	testing.expect(t, in_list(names.lists[0][1], got))

	// A birth draws a name from his player's tribe and his sex.
	baby := job_session_add_baby(session, 1, 1, 20, 20)
	testing.expect(t, baby >= 0)
	testing.expect_value(t, job_session_generated_name(&session.settlers[baby]), "Ingrid")
	got, named = job_settler_name(&jobs, baby)
	testing.expect(t, named)
	boy := job_session_add_baby(session, 1, 0, 21, 20)
	testing.expect(t, in_list(names.lists[0][1], job_session_generated_name(&session.settlers[boy])))

	// Growing up changes the job, not the name.
	before := job_session_generated_name(&session.settlers[boy])
	testing.expect(t, job_session_grow(session, boy, 7))
	testing.expect_value(t, job_session_generated_name(&session.settlers[boy]), before)
	got, _ = job_settler_name(&jobs, boy)
	testing.expect_value(t, got, before)
}

@(test)
human_names_without_lists_are_placeholders_and_long_names_are_cut :: proc(t: ^testing.T) {
	testing.expect_value(t, human_name_text("short"), "short")
	long := "0123456789012345678901234567890123456789"
	testing.expect_value(t, len(human_name_text(long)), HUMAN_NAME_MAX)
	seed := u32(1)
	testing.expect_value(t, human_name_roll(nil, 0, 0, MASTER_TYPE_HUMAN | MASTER_TYPE_FEMALE, &seed), HUMAN_NAME_NONE)
}
