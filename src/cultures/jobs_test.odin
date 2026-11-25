package cultures

import "core:testing"

Job_Fixture :: struct {
	creature_data, house_data, level_data, tribe_data: [dynamic]u8,
	creatures:                                         Creature_Set,
	houses:                                            House_Set,
	book:                                              Job_Book,
}

build_job_fixture :: proc(creature_lines, house_lines, level_lines, tribe_lines: []Cif_Line) -> (fixture: Job_Fixture, error: Definition_Error) {
	fixture.creature_data = make_cif_text_fixture(creature_lines)
	fixture.house_data = make_cif_text_fixture(house_lines)
	fixture.level_data = make_cif_text_fixture(level_lines)
	fixture.tribe_data = make_cif_text_fixture(tribe_lines)
	fixture.creatures, error = parse_creatures(fixture.creature_data[:])
	if error != .None { return }
	fixture.houses, error = parse_houses(fixture.house_data[:])
	if error != .None { return }
	fixture.book, error = build_job_book(&fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	return
}

destroy_job_fixture :: proc(fixture: ^Job_Fixture) {
	destroy_job_book(&fixture.book)
	destroy_house_set(&fixture.houses)
	destroy_creature_set(&fixture.creatures)
	delete(fixture.creature_data)
	delete(fixture.house_data)
	delete(fixture.level_data)
	delete(fixture.tribe_data)
}

// A small Viking job table in the installed layout: a civilian who may start two
// trades, a woodcutter trainee who grows into a master, the master who opens the
// next trade, and a constructor trainee.
job_creature_lines :: proc() -> [27]Cif_Line {
	return [27]Cif_Line{
		{kind = 1, text = "view_only"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"civilian\""},
		{kind = 2, text = "MasterJob 0"},
		{kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "AllowsJobType 50"},
		{kind = 2, text = "AllowsJobType 55"},
		{kind = 2, text = "MasterType 2 4"},
		{kind = 2, text = "NameText 1"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"woodworker_trainee\""},
		{kind = 2, text = "MasterJob 50"},
		{kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "EducatesJobType 7"},
		{kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"woodworker_master\""},
		{kind = 2, text = "MasterJob 7"},
		{kind = 2, text = "JobLevel 1"},
		{kind = 2, text = "AllowsJobType 59"},
		{kind = 2, text = "ForbidsJobType 50"},
		{kind = 2, text = "MasterType 2 4 64"},
		{kind = 2, text = "NameText 29"},
		{kind = 1, text = "CreatureType"},
		{kind = 2, text = "Name \"constructionworker_trainee\""},
		{kind = 2, text = "MasterJob 55"},
		{kind = 2, text = "JobLevel 0"},
	}
}

job_house_lines :: proc() -> [12]Cif_Line {
	return [12]Cif_Line{
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"residence_tent\""},
		{kind = 2, text = "NameText 0"},
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"woodworker_tent\""},
		{kind = 2, text = "Inhabitant 50"},
		{kind = 2, text = "Inhabitant 7"},
		{kind = 2, text = "NumberOfWorkers 3"},
		{kind = 2, text = "NumberOfWorkers 3"},
		{kind = 1, text = "House"},
		{kind = 2, text = "Name \"joiner_tent\""},
		{kind = 2, text = "Inhabitant 59 16"},
	}
}

job_level_lines :: proc() -> [12]Cif_Line {
	return [12]Cif_Line{
		{kind = 1, text = "JobDescription"},
		{kind = 2, text = "Job 1"},
		{kind = 2, text = "Motivate 0 0"},
		{kind = 2, text = "Energy 20"},
		{kind = 2, text = "Condition 20"},
		{kind = 2, text = "JobEducationValue 5"},
		{kind = 1, text = "JobDescription"},
		{kind = 2, text = "Job 0"},
		{kind = 2, text = "Motivate 0 20"},
		{kind = 2, text = "Energy 20"},
		{kind = 2, text = "Condition 20"},
		{kind = 2, text = "JobEducationValue 20"},
	}
}

job_tribe_lines :: proc() -> [10]Cif_Line {
	return [10]Cif_Line{
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 0"},
		{kind = 2, text = "AllowedHouses \"residence_tent\" \"woodworker_tent\""},
		{kind = 2, text = "AllowedHouses \"joiner_tent\""},
		{kind = 2, text = "AllowedJobs 0 99"},
		{kind = 2, text = "StartHouses \"woodworker_tent\""},
		{kind = 2, text = "OverlayRange 5 0 0"},
		{kind = 2, text = "JobsAllowsHouse 7 \"joiner_tent\""},
		{kind = 2, text = "HouseNeedsHouses \"home_house\" \"residence_tent\" \"potter_house\""},
		{kind = 2, text = "StartHouses \"residence_tent\""},
	}
}

@(test)
job_book_reads_trades_levels_tribes_and_workplaces :: proc(t: ^testing.T) {
	creatures, houses, levels, tribes := job_creature_lines(), job_house_lines(), job_level_lines(), job_tribe_lines()
	fixture, error := build_job_fixture(creatures[:], houses[:], levels[:], tribes[:])
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book

	// Types follow Creature_Set order and are looked up by job number.
	testing.expect_value(t, len(book.types), 4)
	index, found := job_type_index(book, 7)
	testing.expect(t, found)
	testing.expect_value(t, index, 2)
	master := &book.types[index]
	testing.expect_value(t, master.name, "woodworker_master")
	testing.expect_value(t, master.level, 1)
	testing.expect_value(t, len(master.allows), 1)
	testing.expect_value(t, master.allows[0], 59)
	testing.expect_value(t, master.forbids[0], 50)
	testing.expect_value(t, master.flags, 2 | 4 | 64)
	testing.expect_value(t, master.name_text, 29)
	trainee := &book.types[1]
	testing.expect(t, trainee.has_educates)
	testing.expect_value(t, trainee.educates, 7)
	testing.expect(t, !trainee.has_name_text)
	testing.expect_value(t, len(book.types[0].allows), 2)
	_, found = job_type_index(book, 59)
	testing.expect(t, !found)

	// Workplaces: repeated and multi-number Inhabitant lines; a redeclared count
	// replaces the earlier one; a workshop without a count takes one worker.
	testing.expect_value(t, len(book.houses), 3)
	testing.expect_value(t, len(book.houses[0].inhabitants), 0)
	testing.expect_value(t, len(book.houses[1].inhabitants), 2)
	testing.expect_value(t, house_workers(&book.houses[1]), 3)
	testing.expect_value(t, len(book.houses[2].inhabitants), 2)
	testing.expect_value(t, book.houses[2].inhabitants[1], 16)
	testing.expect_value(t, house_workers(&book.houses[2]), 1)
	testing.expect_value(t, book.redeclared_house_fields, 1)

	// Job levels are keyed by their Job number, not file order.
	level, level_found := find_job_level(book, 0)
	testing.expect(t, level_found)
	testing.expect_value(t, level.education_value, 20)
	testing.expect_value(t, level.motivate[1], 20)

	tribe, tribe_found := find_tribe(book, 0)
	testing.expect(t, tribe_found)
	testing.expect_value(t, len(tribe.allowed_houses), 3)
	testing.expect_value(t, len(tribe.start_houses), 2)
	testing.expect_value(t, tribe.allowed_jobs[0], Job_Range{0, 99})
	testing.expect_value(t, tribe.house_unlocks[0], Job_House_Unlock{7, "joiner_tent"})
	testing.expect_value(t, tribe.house_prerequisites[0].house, "home_house")
	testing.expect_value(t, len(tribe.house_prerequisites[0].needs), 2)
	testing.expect_value(t, book.tribes.unmodelled_fields, 0)
	testing.expect_value(t, tribe.overlay_ranges[5], Overlay_Range{0, 0})
	testing.expect_value(t, tribe.overlay_ranges[4], OVERLAY_RANGE_NONE)

	// Cross-references: the master's AllowsJobType 59 and the joiner tent's two
	// inhabitants name no type; home_house and potter_house are not defined.
	report := check_job_book(book, &fixture.houses)
	testing.expect_value(t, report.unresolved_jobs, 3)
	testing.expect_value(t, report.unresolved_houses, 2)
	testing.expect_value(t, report.unresolved_levels, 0)
	testing.expect_value(t, report.workplaces, 2)
}

@(test)
job_book_rejects_malformed_job_fields :: proc(t: ^testing.T) {
	Mutation :: struct {
		file:  int,
		index: int,
		text:  string,
	}
	mutations := []Mutation{
		{0, 4, "JobLevel x"},
		{0, 13, "EducatesJobType 7 8"},
		{0, 5, "AllowsJobType fifty"},
		{0, 20, "ForbidsJobType -50"},
		{0, 7, "MasterType"},
		{0, 8, "NameText 1 2"},
		{1, 5, "Inhabitant -1"},
		{1, 7, "NumberOfWorkers"},
		{2, 1, "Job 0"},
		{2, 3, "Energy x"},
		{2, 5, "JobEducationValue 0"},
		{2, 2, "Motivate 0"},
		{3, 4, "AllowedJobs 9 3"},
		{3, 7, "JobsAllowsHouse 7"},
		{3, 8, "HouseNeedsHouses \"home_house\""},
		{3, 3, "AllowedHouses \"\""},
		{3, 6, "OverlayRange 5 0"},
		{3, 6, "OverlayRange 13 0 0"},
		{3, 6, "OverlayRange 5 0 256"},
		{3, 6, "OverlayRange -1 0 0"},
	}
	for mutation in mutations {
		creatures, houses, levels, tribes := job_creature_lines(), job_house_lines(), job_level_lines(), job_tribe_lines()
		switch mutation.file {
		case 0: creatures[mutation.index].text = mutation.text
		case 1: houses[mutation.index].text = mutation.text
		case 2: levels[mutation.index].text = mutation.text
		case 3: tribes[mutation.index].text = mutation.text
		}
		fixture, error := build_job_fixture(creatures[:], houses[:], levels[:], tribes[:])
		testing.expectf(t, error == .Invalid_Field, "%q gave %v", mutation.text, error)
		destroy_job_fixture(&fixture)
	}

	// A type without a JobLevel, and a second TribeId, are rejected too.
	creatures, houses, levels, tribes := job_creature_lines(), job_house_lines(), job_level_lines(), job_tribe_lines()
	fixture, error := build_job_fixture(creatures[:26], houses[:], levels[:], tribes[:])
	testing.expect_value(t, error, Definition_Error.Invalid_Field)
	destroy_job_fixture(&fixture)

	two_tribes := [4]Cif_Line{
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 0"},
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 0"},
	}
	fixture, error = build_job_fixture(creatures[:], houses[:], levels[:], two_tribes[:])
	testing.expect_value(t, error, Definition_Error.Invalid_Field)
	destroy_job_fixture(&fixture)
}
