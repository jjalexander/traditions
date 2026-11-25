package cultures

import "core:testing"

// A job table shaped like the installed one: two civil trades with masters, an
// advanced trade opened by the woodcutter master, a scout without a master form,
// a carrier, a woman and two soldier ranks. The joiner's tent has an incoming
// store.
build_rules_fixture :: proc() -> (Job_Fixture, Definition_Error) {
	creatures := []Cif_Line{
		{kind = 1, text = "view_only"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"civilian\""}, {kind = 2, text = "MasterJob 0"}, {kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "AllowsJobType 50"}, {kind = 2, text = "AllowsJobType 55"}, {kind = 2, text = "AllowsJobType 73"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woodworker_trainee\""}, {kind = 2, text = "MasterJob 50"}, {kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "EducatesJobType 7"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woodworker_master\""}, {kind = 2, text = "MasterJob 7"}, {kind = 2, text = "JobLevel 1"},
		{kind = 2, text = "AllowsJobType 59"}, {kind = 2, text = "ForbidsJobType 50"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"joiner_trainee\""}, {kind = 2, text = "MasterJob 59"}, {kind = 2, text = "JobLevel 2"},
		{kind = 2, text = "EducatesJobType 16"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"joiner_master\""}, {kind = 2, text = "MasterJob 16"}, {kind = 2, text = "JobLevel 3"},
		{kind = 2, text = "ForbidsJobType 59"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"constructionworker_trainee\""}, {kind = 2, text = "MasterJob 55"}, {kind = 2, text = "JobLevel 0"},
		{kind = 2, text = "EducatesJobType 11"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"constructionworker_master\""}, {kind = 2, text = "MasterJob 11"}, {kind = 2, text = "JobLevel 1"},
		{kind = 2, text = "ForbidsJobType 55"}, {kind = 2, text = "MasterType 2 4 64"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"scout_trainee\""}, {kind = 2, text = "MasterJob 73"}, {kind = 2, text = "JobLevel 8"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"carrier_trainee\""}, {kind = 2, text = "MasterJob 60"}, {kind = 2, text = "JobLevel 6"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woman_01\""}, {kind = 2, text = "MasterJob 1"}, {kind = 2, text = "JobLevel 0"}, {kind = 2, text = "MasterType 2 8"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"soldier_a\""}, {kind = 2, text = "MasterJob 82"}, {kind = 2, text = "JobLevel 9"},
		{kind = 2, text = "EducatesJobType 83"}, {kind = 2, text = "MasterType 2 4 128"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"soldier_b\""}, {kind = 2, text = "MasterJob 83"}, {kind = 2, text = "JobLevel 9"}, {kind = 2, text = "MasterType 2 4 128"},
	}
	houses := []Cif_Line{
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"residence_tent\""},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"woodworker_tent\""}, {kind = 2, text = "Inhabitant 50"}, {kind = 2, text = "Inhabitant 7"}, {kind = 2, text = "NumberOfWorkers 3"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"joiner_tent\""}, {kind = 2, text = "Inhabitant 59"}, {kind = 2, text = "Inhabitant 16"},
		{kind = 2, text = "Stock 0 5 10 0 0 0"}, {kind = 2, text = "Stock 1 6 10 0 0 0"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"school_house\""}, {kind = 2, text = "NumberOfWorkers 3"},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"potter_house\""},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"home_house\""},
		{kind = 1, text = "House"}, {kind = 2, text = "Name \"tower_house\""},
	}
	levels := []Cif_Line{
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 0"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 20"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 1"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 5"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 2"}, {kind = 2, text = "Motivate 0 20"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 15"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 3"}, {kind = 2, text = "Motivate 20 20"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 5"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 6"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 10"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 8"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 5"},
		{kind = 1, text = "JobDescription"}, {kind = 2, text = "Job 9"}, {kind = 2, text = "Motivate 0 0"}, {kind = 2, text = "Energy 20"}, {kind = 2, text = "Condition 20"}, {kind = 2, text = "JobEducationValue 10"},
	}
	tribes := []Cif_Line{
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 0"},
		{kind = 2, text = "AllowedHouses \"residence_tent\" \"woodworker_tent\" \"joiner_tent\" \"school_house\""},
		{kind = 2, text = "AllowedHouses \"potter_house\" \"home_house\""},
		{kind = 2, text = "AllowedJobs 0 99"},
		{kind = 2, text = "StartHouses \"woodworker_tent\""},
		{kind = 2, text = "StartHouses \"residence_tent\""},
		{kind = 2, text = "StartHouses \"school_house\""},
		{kind = 2, text = "JobsAllowsHouse 7 \"joiner_tent\""},
		{kind = 2, text = "JobsAllowsHouse 16 \"potter_house\""},
		{kind = 2, text = "HouseNeedsHouses \"home_house\" \"residence_tent\" \"potter_house\""},
	}
	return build_job_fixture(creatures, houses, levels, tribes)
}

@(test)
job_certificates_pair_trainees_with_masters_that_forbid_them :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	master, ok := job_certificate(book, 50)
	testing.expect(t, ok)
	testing.expect_value(t, master, 7)
	master, ok = job_certificate(book, 59)
	testing.expect_value(t, master, 16)
	// Soldier ranks educate the next rank, which does not forbid them back; the
	// scout has no master form.
	_, ok = job_certificate(book, 82)
	testing.expect(t, !ok)
	_, ok = job_certificate(book, 73)
	testing.expect(t, !ok)
	trainee, trainee_ok := job_trainee(book, 16)
	testing.expect(t, trainee_ok)
	testing.expect_value(t, trainee, 59)
	testing.expect(t, job_is_master(book, 7))
	testing.expect(t, !job_is_master(book, 50))
	testing.expect(t, job_takes_trades(book, CIVILIAN_JOB))
	testing.expect(t, !job_takes_trades(book, 1))
	testing.expect(t, !job_takes_trades(book, 82))
}

@(test)
trades_open_from_the_civilian_list_and_held_certificates :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	tribe := Tribe_Jobs{}
	defer destroy_tribe_jobs(&tribe)
	options := make([dynamic]Trade_Option)
	defer delete(options)

	civilian := Settler_Jobs{job = CIVILIAN_JOB}
	trade_options(book, &tribe, &civilian, &options)
	testing.expect_value(t, len(options), 4)
	testing.expect_value(t, options[0], Trade_Option{job = CIVILIAN_JOB, current = true})
	testing.expect_value(t, options[1].job, 50)
	testing.expect_value(t, options[2].job, 55)
	testing.expect_value(t, options[3].job, 73)
	testing.expect(t, !settler_may_learn(book, &tribe, &civilian, 59))

	// A master woodcutter keeps his trade in its master form and may take the
	// trade it opens, listed below it.
	master := Settler_Jobs{job = 7}
	job_set_insert(&master.certificates, 7)
	trade_options(book, &tribe, &master, &options)
	testing.expect_value(t, len(options), 5)
	testing.expect_value(t, options[1], Trade_Option{job = 7, depth = 0, mastered = true, current = true})
	testing.expect_value(t, options[2], Trade_Option{job = 59, depth = 1})
	testing.expect(t, !settler_may_learn(book, &tribe, &master, 50))

	// A forbidden job drops out of the list; women take no trade.
	job_set_insert(&tribe.forbidden_jobs, 55)
	trade_options(book, &tribe, &civilian, &options)
	testing.expect_value(t, len(options), 3)
	woman := Settler_Jobs{job = 1}
	trade_options(book, &tribe, &woman, &options)
	testing.expect_value(t, len(options), 0)
	testing.expect(t, !change_trade(book, &tribe, &woman, 50))
	testing.expect(t, !change_trade(book, &tribe, &civilian, 55))
	testing.expect(t, !change_trade(book, &tribe, &civilian, 7))

	// A script may place an advanced trainee without the certificate that opens
	// his trade: the list still shows it as current, and choosing it keeps it.
	joiner := Settler_Jobs{job = 59, experience = 300}
	trade_options(book, &tribe, &joiner, &options)
	current := -1
	for option, i in options { if option.current { current = i } }
	testing.expect(t, current >= 0 && options[current].job == 59)
	testing.expect(t, !settler_may_learn(book, &tribe, &joiner, 59))
	testing.expect(t, change_trade(book, &tribe, &joiner, 59))
	testing.expect_value(t, joiner.experience, 300)
}

@(test)
workshops_with_an_incoming_store_take_a_carrier :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	testing.expect(t, book.houses[2].has_inputs)
	testing.expect(t, !book.houses[1].has_inputs)
	testing.expect(t, job_is_carrier(book, 60))
	testing.expect(t, !job_is_carrier(book, 59))

	carrier := Settler_Jobs{job = 60}
	joiner := Settler_Jobs{job = 59}
	woman := Settler_Jobs{job = 1}
	testing.expect_value(t, workplace_slot(book, &carrier, &book.houses[2]), Workplace_Slot.Carrier)
	testing.expect_value(t, workplace_slot(book, &carrier, &book.houses[1]), Workplace_Slot.None)
	testing.expect_value(t, workplace_slot(book, &joiner, &book.houses[2]), Workplace_Slot.Worker)
	testing.expect_value(t, workplace_slot(book, &woman, &book.houses[2]), Workplace_Slot.None)
	testing.expect(t, settler_fits_workplace(book, &carrier, &book.houses[2]))

	// The school seats students, not workers or carriers.
	testing.expect_value(t, workplace_slot(book, &carrier, &book.houses[3]), Workplace_Slot.None)
}

@(test)
work_earns_a_certificate_then_bonus_points :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	tribe := Tribe_Jobs{}
	defer destroy_tribe_jobs(&tribe)

	// Level 0 earns 20 per piece of work: the fifth reaches 100 (0x45b6f8).
	settler := Settler_Jobs{job = 50}
	testing.expect(t, settler_fits_workplace(book, &settler, &book.houses[1]))
	testing.expect(t, !settler_fits_workplace(book, &settler, &book.houses[2]))
	for _ in 0 ..< 4 { testing.expect_value(t, settler_work_done(book, &tribe, &settler), Education_Event.None) }
	testing.expect_value(t, education_percent(&settler), 80)
	testing.expect_value(t, settler_work_done(book, &tribe, &settler), Education_Event.Certificate)
	testing.expect_value(t, settler.job, 7)
	testing.expect(t, job_set_has(settler.certificates, 7))
	testing.expect(t, job_set_has(tribe.mastered, 7))
	testing.expect_value(t, settler.bonus_points, 1)
	testing.expect_value(t, settler.experience, 0)
	testing.expect(t, settler_fits_workplace(book, &settler, &book.houses[1]))

	// A master earns 5: the next bonus point takes 20 pieces.
	for _ in 0 ..< 19 { testing.expect_value(t, settler_work_done(book, &tribe, &settler), Education_Event.None) }
	testing.expect_value(t, settler_work_done(book, &tribe, &settler), Education_Event.Bonus_Point)
	testing.expect_value(t, settler.bonus_points, 2)
	testing.expect_value(t, settler.experience, 0)

	// Bonus points raise a characteristic up to its limit.
	settler.bonus_points = MAX_CHARACTERISTIC + 1
	for _ in 0 ..< MAX_CHARACTERISTIC { testing.expect(t, spend_bonus_point(&settler, .Piety)) }
	testing.expect(t, !spend_bonus_point(&settler, .Piety))
	testing.expect_value(t, settler.bonus_points, 1)

	// Soldiers and civilians learn nothing by working.
	soldier := Settler_Jobs{job = 82}
	testing.expect_value(t, settler_work_done(book, &tribe, &soldier), Education_Event.None)
	testing.expect_value(t, soldier.experience, 0)
}

@(test)
changing_trade_loses_unmastered_experience :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	tribe := Tribe_Jobs{}
	defer destroy_tribe_jobs(&tribe)

	settler := Settler_Jobs{job = 50}
	for _ in 0 ..< 2 { settler_work_done(book, &tribe, &settler) }
	testing.expect_value(t, settler.experience, 40)
	testing.expect(t, change_trade(book, &tribe, &settler, 55))
	testing.expect_value(t, settler.experience, 0)
	testing.expect(t, change_trade(book, &tribe, &settler, 50))
	testing.expect_value(t, settler.experience, 0)

	// A certificate survives a change of trade; the master returns to it directly.
	for _ in 0 ..< 5 { settler_work_done(book, &tribe, &settler) }
	testing.expect_value(t, settler.job, 7)
	testing.expect(t, change_trade(book, &tribe, &settler, 55))
	testing.expect(t, change_trade(book, &tribe, &settler, 7))
	testing.expect_value(t, settler.bonus_points, 1)
	testing.expect(t, !change_trade(book, &tribe, &settler, 50))
}

@(test)
school_teaches_trades_the_tribe_has_mastered :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	tribe := Tribe_Jobs{}
	defer destroy_tribe_jobs(&tribe)

	student := Settler_Jobs{job = CIVILIAN_JOB}
	testing.expect(t, !start_study(book, &tribe, &student, 59))
	job_set_insert(&tribe.mastered, 16)
	// No woodcutter certificate is needed once the tribe has a joiner master.
	testing.expect(t, start_study(book, &tribe, &student, 59))
	testing.expect_value(t, settler_study(book, &tribe, &student, STUDY_SECONDS / 2), Education_Event.None)
	testing.expect_value(t, study_percent(&student), 50)
	testing.expect_value(t, settler_study(book, &tribe, &student, STUDY_SECONDS / 2), Education_Event.Certificate)
	testing.expect_value(t, student.job, 16)
	testing.expect(t, job_set_has(student.certificates, 16))
	testing.expect_value(t, student.bonus_points, 0)
	testing.expect(t, !start_study(book, &tribe, &student, 59))
	testing.expect(t, !start_study(book, &tribe, &student, 73))
}

@(test)
houses_open_from_start_houses_masters_and_prerequisites :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	tribe := Tribe_Jobs{}
	defer destroy_tribe_jobs(&tribe)

	testing.expect(t, house_available(book, &tribe, "WOODWORKER_TENT"))
	testing.expect(t, !house_available(book, &tribe, "joiner_tent"))
	testing.expect(t, !house_available(book, &tribe, "home_house"))
	testing.expect(t, !house_available(book, &tribe, "tower_house"))
	job_set_insert(&tribe.mastered, 7)
	testing.expect(t, house_available(book, &tribe, "joiner_tent"))
	testing.expect(t, !house_available(book, &tribe, "home_house"))
	job_set_insert(&tribe.mastered, 16)
	testing.expect(t, house_available(book, &tribe, "home_house"))

	// A mission may forbid a start house, and forbidding a prerequisite closes the
	// house that needs it; it may also allow a house the tribe never unlocks.
	append(&tribe.forbidden_houses, "residence_tent")
	testing.expect(t, !house_available(book, &tribe, "residence_tent"))
	testing.expect(t, !house_available(book, &tribe, "home_house"))
	append(&tribe.allowed_houses, "tower_house")
	testing.expect(t, house_available(book, &tribe, "tower_house"))
}

@(test)
needs_follow_the_job_level :: proc(t: ^testing.T) {
	fixture, error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, error, Definition_Error.None)
	book := &fixture.book
	testing.expect_value(t, job_needs(book, 50), Needs{.Food, .Sleep})
	testing.expect_value(t, job_needs(book, 59), Needs{.Food, .Sleep, .Conversation})
	testing.expect_value(t, job_needs(book, 16), Needs{.Food, .Sleep, .Conversation, .Religion})
}
