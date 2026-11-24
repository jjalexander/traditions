package cultures

import "core:testing"

@(test)
mission_texts_number_rows_from_each_sn_line :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "text"},
		{kind = 2, text = "sn 0 \"Tutorial 1\""},
		{kind = 2, text = "s \"Basic game-principles\""},
		{kind = 2, text = "sn 10 \"Ralf\""},
		{kind = 2, text = "s \"Sven\""},
		{kind = 1, text = "other"},
		{kind = 2, text = "x 1"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	texts, error := parse_mission_texts(data[:])
	defer destroy_mission_texts(&texts)
	testing.expect_value(t, error, Definition_Error.None)
	text, found := mission_text(&texts, 11)
	testing.expect(t, found)
	testing.expect_value(t, text, "Sven")
	text, found = mission_text(&texts, 1)
	testing.expect_value(t, text, "Basic game-principles")
	_, found = mission_text(&texts, 2)
	testing.expect(t, !found)
	testing.expect_value(t, texts.unmodelled_fields, 1)

	// An `s` line before any `sn` has no row to take.
	orphan := []Cif_Line{{kind = 1, text = "text"}, {kind = 2, text = "s \"Sven\""}}
	orphan_data := make_cif_text_fixture(orphan)
	defer delete(orphan_data)
	orphan_texts, orphan_error := parse_mission_texts(orphan_data[:])
	defer destroy_mission_texts(&orphan_texts)
	testing.expect_value(t, orphan_error, Definition_Error.Invalid_Field)
}

@(test)
mission_text_path_and_settler_names_follow_the_script :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"I_001.map\""},
		{kind = 2, text = "TextFile \"data_m\\I_001_txt.ini\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 55 51 118 1"},
		{kind = 2, text = "SetCreatureName 51 118 11"},
		{kind = 2, text = "SetCreature 0 55 49 119 1"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	mission, mission_error := parse_mission(data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)
	path, has_path := mission_text_path(&mission)
	defer delete(path)
	testing.expect(t, has_path)
	testing.expect_value(t, path, "data_m/I_001_txt.cif")

	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect(t, session.settlers[0].has_name)
	testing.expect_value(t, session.settlers[0].name_text, 11)
	testing.expect(t, !session.settlers[1].has_name)
}
