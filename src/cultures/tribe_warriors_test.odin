package cultures

import "core:testing"

@(test)
inuit_and_native_americans_get_their_own_warriors :: proc(t: ^testing.T) {
	for job in 79 ..= 87 {
		testing.expect_value(t, tribe_creation_job(TRIBE_INUIT, job), 43)
		testing.expect_value(t, tribe_creation_job(0, job), job)
		testing.expect_value(t, tribe_creation_job(2, job), job)
		testing.expect_value(t, tribe_creation_job(-1, job), job)
	}
	testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, 79), 40)
	testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, 81), 40)
	testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, 82), 41)
	testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, 84), 41)
	testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, 85), 42)
	testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, 87), 42)
	// Other jobs and the tribes' own warriors stay.
	for job in ([]int{0, 1, 40, 41, 42, 43, 78, 88}) {
		testing.expect_value(t, tribe_creation_job(TRIBE_INUIT, job), job)
		testing.expect_value(t, tribe_creation_job(TRIBE_NATIVE_AMERICANS, job), job)
	}
}

@(test)
scripted_warriors_take_their_owners_tribe_job :: proc(t: ^testing.T) {
	tribe_lines := []Cif_Line{
		{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 0"},
		{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 3"},
		{kind = 1, text = "TribeDescription"}, {kind = 2, text = "TribeId 4"},
	}
	data := make_cif_text_fixture(tribe_lines)
	defer delete(data)
	tribes, error := parse_tribes(data[:])
	defer destroy_tribe_set(&tribes)
	testing.expect_value(t, error, Definition_Error.None)

	mission: Mission_Definition
	mission.cif.lines = make([dynamic]Cif_Line, context.temp_allocator)
	append(&mission.cif.lines,
		Cif_Line{kind = 1, text = "StartUp"},
		Cif_Line{kind = 2, text = "Tribe 1 3"},
		Cif_Line{kind = 2, text = "Tribe 2 4"},
	)
	mission.creatures = make([dynamic]Mission_Creature, context.temp_allocator)
	append(&mission.creatures,
		Mission_Creature{player = 0, creature_type = 84},
		Mission_Creature{player = 1, creature_type = 82},
		Mission_Creature{player = 1, creature_type = 85},
		Mission_Creature{player = 2, creature_type = 80},
		Mission_Creature{player = 2, creature_type = 7},
		Mission_Creature{player = 7, creature_type = 84},
	)
	mission_apply_tribe_jobs(&mission, &tribes)
	got: [6]int
	for creature, i in mission.creatures { got[i] = creature.creature_type }
	// A Viking keeps his soldier; the Inuit's become spearmen 43, the Native
	// American archer becomes 40; a carrier and a player without a tribe stay.
	testing.expect(t, got == [6]int{84, 43, 43, 40, 7, 84})
}
