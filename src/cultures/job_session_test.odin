package cultures

import "core:testing"

job_session_mission_lines :: proc() -> [28]Cif_Line {
	return [28]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 0 10 10 1"},
		{kind = 2, text = "SetCreature 0 50 11 10 1"},
		{kind = 2, text = "SetCreature 0 7 12 10 1"},
		{kind = 2, text = "SetCreature 0 1 13 10 1"},
		{kind = 2, text = "SetCreature 255 180 30 30 1"},
		{kind = 2, text = "SetCreature 1 55 40 40 1"},
		{kind = 2, text = "SetCreature 0 55 14 10 1"},
		{kind = 2, text = "SetCreature 0 55 14 10 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 22 20 1"},
		{kind = 2, text = "SetHouse 0 \"school_house\" 24 20 1"},
		{kind = 2, text = "SetHouse 1 \"woodworker_tent\" 40 42 1"},
		{kind = 2, text = "SetHouse 0 \"unknown_house\" 1 1 1"},
		{kind = 2, text = "Tribe 1 0"},
		{kind = 2, text = "TRIBE 2 9"},
		{kind = 2, text = "ForbidJob 0 55"},
		{kind = 2, text = "ForbidHouse 0 \"POTTER_HOUSE\""},
		{kind = 2, text = "AllowHouse 0 \"tower_house\""},
		{kind = 2, text = "SetCreatureWork 11 10 20 20"},
		{kind = 2, text = "SetCreatureWork 13 10 22 20"},
		{kind = 2, text = "SetCreatureWork 14 10 20 20"},
		{kind = 2, text = "SetCreatureWork 99 99 20 20"},
		{kind = 1, text = "Mission"},
		{kind = 2, text = "ForbidJob 0 73"},
		{kind = 2, text = "AddGoal 14 0 12"},
	}
}

@(test)
job_session_seeds_settlers_workplaces_and_tribes_from_the_script :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := job_session_mission_lines()
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, mission_error := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)

	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)

	// People of known human jobs become settlers; the rabbit's job is unknown here
	// and player 255 is not a tribe. A placed master holds his certificate and
	// counts for his tribe.
	testing.expect_value(t, len(session.settlers), 7)
	testing.expect_value(t, session.report.masters, 1)
	testing.expect(t, job_set_has(session.settlers[2].jobs.certificates, 7))
	testing.expect(t, job_set_has(session.tribes[0].mastered, 7))
	testing.expect(t, !job_set_has(session.tribes[1].mastered, 7))
	index, found := job_session_settler_for_source(&session, 5)
	testing.expect(t, found)
	testing.expect_value(t, index, 4)
	testing.expect_value(t, session.settlers[index].player, 1)
	testing.expect_value(t, len(session.workplaces), 4)

	// Only StartUp commands count; an unknown tribe id is ignored.
	testing.expect_value(t, session.report.tribe_commands, 1)
	testing.expect_value(t, session.report.ignored_commands, 1)
	testing.expect_value(t, session.report.forbidden_jobs, 1)
	testing.expect_value(t, session.report.forbidden_houses, 1)
	testing.expect_value(t, session.report.allowed_houses, 1)
	testing.expect(t, job_set_has(session.tribes[0].forbidden_jobs, 55))
	testing.expect(t, !job_set_has(session.tribes[0].forbidden_jobs, 73))
	testing.expect(t, house_available(&session.book, &session.tribes[0], "tower_house"))
	testing.expect(t, house_available(&session.book, &session.tribes[0], "joiner_tent"))

	// Scripted work is kept as written; only the trainee's fits his job.
	testing.expect_value(t, session.report.scripted_work, 4)
	testing.expect_value(t, session.report.scripted_fitting, 1)
	testing.expect_value(t, session.report.ambiguous_cells, 1)
	testing.expect_value(t, session.report.unmatched_cells, 1)
	testing.expect_value(t, session.settlers[1].workplace, 0)
	testing.expect_value(t, session.settlers[1].slot, Workplace_Slot.Worker)
	testing.expect_value(t, session.workplaces[0].workers, 1)
	// The woman sent to the joiner's tent is there as a visitor: she takes no
	// place and does not work.
	testing.expect_value(t, session.settlers[3].workplace, 1)
	testing.expect_value(t, session.settlers[3].slot, Workplace_Slot.Visitor)
	testing.expect_value(t, session.workplaces[1].workers, 0)

	// Time alone teaches nothing; the trainee's fifth finished piece of work
	// (JobEducationValue 20) earns the certificate, and the visitor learns nothing.
	job_session_update(&session, 500)
	testing.expect_value(t, session.settlers[1].jobs.job, 50)
	for _ in 0 ..< 4 { job_session_work_done(&session, 1) }
	testing.expect_value(t, len(session.events), 0)
	testing.expect_value(t, job_session_work_done(&session, 1), Education_Event.Certificate)
	testing.expect_value(t, job_session_work_done(&session, 3), Education_Event.None)
	testing.expect_value(t, session.settlers[1].jobs.job, 7)
	testing.expect_value(t, len(session.events), 1)
	testing.expect_value(t, session.events[0].kind, Education_Event.Certificate)
	testing.expect_value(t, session.events[0].settler, 1)
	testing.expect_value(t, session.settlers[3].jobs.experience, 0)
	job_session_update(&session, 1)
	testing.expect_value(t, len(session.events), 0)
}

@(test)
job_session_seats_carriers_students_and_scripted_pairs :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := []Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 50 14 10 1"},
		{kind = 2, text = "SetCreature 0 55 14 10 1"},
		{kind = 2, text = "SetCreature 0 60 15 10 1"},
		{kind = 2, text = "SetCreature 0 60 16 10 1"},
		{kind = 2, text = "SetCreature 0 0 17 10 1"},
		{kind = 2, text = "SetCreature 0 0 18 10 1"},
		{kind = 2, text = "SetCreature 0 0 19 10 1"},
		{kind = 2, text = "SetCreature 0 0 20 10 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 22 20 1"},
		{kind = 2, text = "SetHouse 0 \"school_house\" 24 20 1"},
		{kind = 2, text = "SetCreatureWork 14 10 20 20"},
		{kind = 2, text = "SetCreatureWork 15 10 22 20"},
	}
	mission_data := make_cif_text_fixture(lines)
	defer delete(mission_data)
	mission, mission_error := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)
	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(session.settlers), 8)

	// Two people share the cell; only the woodcutter trainee works in the tent.
	testing.expect_value(t, session.report.ambiguous_cells, 0)
	testing.expect_value(t, session.report.scripted_fitting, 2)
	testing.expect_value(t, session.settlers[0].workplace, 0)
	testing.expect_value(t, session.settlers[1].workplace, -1)
	testing.expect_value(t, session.workplaces[0].workers, 1)
	// Re-choosing his own trade keeps his place.
	testing.expect(t, job_session_change_trade(&session, 0, 50))
	testing.expect_value(t, session.settlers[0].workplace, 0)
	testing.expect_value(t, session.workplaces[0].workers, 1)

	// The joiner's tent takes one carrier besides its worker.
	testing.expect_value(t, session.settlers[2].slot, Workplace_Slot.Carrier)
	testing.expect_value(t, session.workplaces[1].carriers, 1)
	testing.expect_value(t, session.workplaces[1].workers, 0)
	testing.expect_value(t, job_session_assign(&session, 3, 1), Assign_Result.Full)
	testing.expect_value(t, job_session_assign(&session, 3, 0), Assign_Result.Wrong_Trade)
	// Time alone teaches nothing; a carrier's finished delivery does, and a man
	// without a place learns nothing from work.
	job_session_update(&session, 10)
	testing.expect_value(t, session.settlers[2].jobs.experience, 0)
	testing.expect_value(t, job_session_work_done(&session, 2), Education_Event.None)
	testing.expect_value(t, session.settlers[2].jobs.experience, 10)
	job_session_work_done(&session, 3)
	testing.expect_value(t, session.settlers[3].jobs.experience, 0)

	// Three seats at school; a graduate leaves, which lets the next one in.
	job_set_insert(&session.tribes[0].mastered, 16)
	for settler in 4 ..= 6 { testing.expect_value(t, job_session_enroll(&session, settler, 2, 59), Assign_Result.Assigned) }
	testing.expect_value(t, job_session_enroll(&session, 7, 2, 59), Assign_Result.Full)
	testing.expect_value(t, session.workplaces[2].workers, 3)
	// Each takes the first free place of the house, in the order they came.
	for settler, place in 4 ..= 6 { testing.expect_value(t, session.settlers[settler].place, place) }
	job_session_update(&session, STUDY_SECONDS - 1)
	testing.expect_value(t, len(session.events), 0)
	// Choosing the course he is already taking keeps his progress.
	testing.expect_value(t, job_session_enroll(&session, 4, 2, 59), Assign_Result.Assigned)
	testing.expect_value(t, study_percent(&session.settlers[4].jobs), 99)
	testing.expect_value(t, session.workplaces[2].workers, 3)
	job_session_update(&session, 1)
	testing.expect_value(t, len(session.events), 3)
	testing.expect_value(t, session.workplaces[2].workers, 0)
	testing.expect_value(t, session.settlers[4].jobs.job, 16)
	testing.expect_value(t, session.settlers[4].workplace, -1)
	testing.expect_value(t, session.settlers[4].slot, Workplace_Slot.None)
	testing.expect_value(t, session.settlers[4].place, JOB_WORKPLACE_PLACES)
	// The graduates freed their places, so the next student takes place 0.
	testing.expect_value(t, job_session_enroll(&session, 7, 2, 59), Assign_Result.Assigned)
	testing.expect_value(t, session.settlers[7].place, 0)
}

@(test)
job_session_orders_change_trade_assign_and_enroll :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := job_session_mission_lines()
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, _ := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)

	// The civilian takes up woodcutting and is sent to the woodcutter's tent.
	testing.expect(t, !job_session_change_trade(&session, 0, 55))
	testing.expect(t, job_session_change_trade(&session, 0, 50))
	places := make([dynamic]int)
	defer delete(places)
	job_session_fitting_workplaces(&session, 0, &places)
	testing.expect_value(t, len(places), 1)
	testing.expect_value(t, places[0], 0)
	testing.expect_value(t, job_session_assign(&session, 0, 1), Assign_Result.Wrong_Trade)
	testing.expect_value(t, job_session_assign(&session, 0, 3), Assign_Result.Not_Yours)
	testing.expect_value(t, job_session_assign(&session, 0, 0), Assign_Result.Assigned)
	testing.expect_value(t, job_session_assign(&session, 2, 0), Assign_Result.Assigned)
	testing.expect_value(t, session.workplaces[0].workers, 3)

	// The tent takes three; a fourth woodcutter is turned away.
	testing.expect(t, job_session_change_trade(&session, 5, 50))
	testing.expect_value(t, job_session_assign(&session, 5, 0), Assign_Result.Full)
	job_session_fitting_workplaces(&session, 5, &places)
	testing.expect_value(t, len(places), 0)

	// Changing trade takes the workplace away; other players take no orders.
	testing.expect(t, job_session_change_trade(&session, 0, CIVILIAN_JOB))
	testing.expect_value(t, session.settlers[0].workplace, -1)
	testing.expect_value(t, session.workplaces[0].workers, 2)
	testing.expect(t, !job_session_change_trade(&session, 4, 50))
	testing.expect(t, job_session_release(&session, 2))
	testing.expect_value(t, session.workplaces[0].workers, 1)

	// School teaches what the tribe has a master of.
	testing.expect_value(t, job_session_enroll(&session, 6, 0, 59), Assign_Result.Not_A_School)
	testing.expect_value(t, job_session_enroll(&session, 6, 2, 59), Assign_Result.Cannot_Study)
	job_set_insert(&session.tribes[0].mastered, 16)
	testing.expect_value(t, job_session_enroll(&session, 6, 2, 59), Assign_Result.Assigned)
	testing.expect_value(t, session.workplaces[2].workers, 1)
	job_session_update(&session, STUDY_SECONDS)
	testing.expect_value(t, session.settlers[6].jobs.job, 16)
	testing.expect_value(t, session.settlers[6].jobs.bonus_points, 0)
}
