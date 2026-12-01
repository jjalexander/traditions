package cultures

import "core:testing"

// The installed tribes.cif ranges, as the table in the research notes reads
// them: Vikings, Maya, Eskimo and Indians.
@(private = "file")
overlay_test_ranges :: proc(tribe: int) -> (ranges: [OVERLAY_CATEGORIES]Overlay_Range) {
	for &range_ in ranges { range_ = OVERLAY_RANGE_NONE }
	switch tribe {
	case 0:
		ranges[OVERLAY_MAN_HEAD] = {0, 4}
		ranges[OVERLAY_WOMAN_HEAD] = {6, 6}
		ranges[OVERLAY_BOY_HEAD] = {7, 7}
		ranges[OVERLAY_GIRL_HEAD] = {8, 8}
		ranges[OVERLAY_MAN_CAP] = {0, 0}
		ranges[OVERLAY_WOMAN_CAP] = {6, 8}
		ranges[OVERLAY_SCOUT_HAT] = {2, 2}
		ranges[OVERLAY_MASTER_HAT] = {1, 1}
		ranges[9] = {3, 3}
		ranges[10] = {4, 4}
		ranges[11] = {5, 5}
	case 2:
		ranges[OVERLAY_MAN_HEAD] = {13, 14}
		ranges[OVERLAY_WOMAN_HEAD] = {17, 17}
		ranges[OVERLAY_BOY_HEAD] = {7, 7}
		ranges[OVERLAY_GIRL_HEAD] = {8, 8}
		ranges[OVERLAY_WOMAN_CAP] = {9, 9}
	case 3:
		ranges[OVERLAY_MAN_HEAD] = {9, 9}
		ranges[OVERLAY_WOMAN_HEAD] = {10, 10}
		ranges[OVERLAY_BOY_HEAD] = {15, 15}
		ranges[OVERLAY_GIRL_HEAD] = {16, 16}
	case 4:
		ranges[OVERLAY_MAN_HEAD] = {11, 12}
		ranges[OVERLAY_WOMAN_HEAD] = {17, 17}
		ranges[OVERLAY_BOY_HEAD] = {7, 7}
		ranges[OVERLAY_GIRL_HEAD] = {8, 8}
		ranges[OVERLAY_WOMAN_CAP] = {9, 9}
	}
	return
}

@(private = "file")
overlay_draws_after :: proc(seed: u64, count: int) -> Person_Rng {
	rng := person_rng_seed(seed)
	for _ in 0 ..< count { _ = person_rng_next(&rng) }
	return rng
}

@(test)
overlay_pick_follows_the_range :: proc(t: ^testing.T) {
	ranges := overlay_test_ranges(0)
	testing.expect_value(t, overlay_pick(&ranges, OVERLAY_MAN_HEAD, 7), u8(2))
	testing.expect_value(t, overlay_pick(&ranges, OVERLAY_WOMAN_CAP, 4), u8(7))
	testing.expect_value(t, overlay_pick(&ranges, 4, 4), u8(OVERLAY_NONE))
	testing.expect_value(t, overlay_pick(&ranges, 13, 4), u8(OVERLAY_NONE))
	testing.expect_value(t, overlay_pick(nil, 0, 4), u8(OVERLAY_NONE))
	testing.expect_value(t, overlay_library_name(true, 0), "Overlay_Head_00")
	testing.expect_value(t, overlay_library_name(true, 17), "Overlay_Head_17")
	testing.expect_value(t, overlay_library_name(false, 9), "Overlay_Cap_09")
}

@(test)
men_roll_head_cap_and_a_bare_chance :: proc(t: ^testing.T) {
	vikings := overlay_test_ranges(0)
	saw_bare, saw_hair := false, false
	for seed in u64(1) ..= 200 {
		// Three draws: head, cap, then the 20% chance of no cap.
		probe := person_rng_seed(seed)
		first := person_rng_next(&probe)
		_ = person_rng_next(&probe)
		third := person_rng_next(&probe)
		rng := person_rng_seed(seed)
		head, cap := roll_person_overlays(MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, &vikings, &rng)
		testing.expect_value(t, head, u8(first % 5))
		bare := third % 100 < 20
		testing.expect_value(t, cap, bare ? u8(OVERLAY_NONE) : u8(0))
		testing.expect_value(t, rng.state, probe.state)
		if bare { saw_bare = true } else { saw_hair = true }
	}
	testing.expect(t, saw_bare && saw_hair)

	// An Eskimo man has a head but no cap range; he still draws three times.
	eskimos := overlay_test_ranges(3)
	rng := person_rng_seed(5)
	head, cap := roll_person_overlays(MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, &eskimos, &rng)
	testing.expect_value(t, head, u8(9))
	testing.expect_value(t, cap, u8(OVERLAY_NONE))
	testing.expect_value(t, rng.state, overlay_draws_after(5, 3).state)

	maya := overlay_test_ranges(2)
	for seed in u64(1) ..= 20 {
		rng = person_rng_seed(seed)
		head, cap = roll_person_overlays(MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, &maya, &rng)
		testing.expect(t, head == 13 || head == 14)
		testing.expect_value(t, cap, u8(OVERLAY_NONE))
	}
}

@(test)
women_children_and_babies_roll_their_own_overlays :: proc(t: ^testing.T) {
	vikings := overlay_test_ranges(0)
	for seed in u64(1) ..= 50 {
		rng := person_rng_seed(seed)
		head, cap := roll_person_overlays(MASTER_TYPE_HUMAN | MASTER_TYPE_FEMALE, &vikings, &rng)
		testing.expect_value(t, head, u8(6))
		testing.expect(t, cap >= 6 && cap <= 8)
		testing.expect_value(t, rng.state, overlay_draws_after(seed, 2).state)
	}

	// boy_00 (22) and girl_00 (26): one draw, no cap.
	rng := person_rng_seed(3)
	head, cap := roll_person_overlays(22, &vikings, &rng)
	testing.expect_value(t, head, u8(7))
	testing.expect_value(t, cap, u8(OVERLAY_NONE))
	testing.expect_value(t, rng.state, overlay_draws_after(3, 1).state)
	rng = person_rng_seed(3)
	head, cap = roll_person_overlays(26, &vikings, &rng)
	testing.expect_value(t, head, u8(8))
	testing.expect_value(t, cap, u8(OVERLAY_NONE))

	// baby_male (38) and baby_female (42) wear nothing and draw nothing.
	for flags in ([2]int{38, 42}) {
		rng = person_rng_seed(3)
		head, cap = roll_person_overlays(flags, &vikings, &rng)
		testing.expect_value(t, head, u8(OVERLAY_NONE))
		testing.expect_value(t, cap, u8(OVERLAY_NONE))
		testing.expect_value(t, rng.state, person_rng_seed(3).state)
	}

	// A person without a tribe gets nothing and draws nothing.
	rng = person_rng_seed(3)
	head, cap = roll_person_overlays(MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, nil, &rng)
	testing.expect_value(t, head, u8(OVERLAY_NONE))
	testing.expect_value(t, cap, u8(OVERLAY_NONE))
	testing.expect_value(t, rng.state, person_rng_seed(3).state)
}

@(test)
growing_up_rolls_head_and_cap_again :: proc(t: ^testing.T) {
	vikings := overlay_test_ranges(0)
	baby :: 38
	boy :: 22
	man :: MASTER_TYPE_HUMAN | MASTER_TYPE_MALE
	for source in 0 ..< 50 {
		// A baby has no head; as a boy he gets the boy head.
		head, cap := regrow_person_overlays(baby, boy, source, &vikings, OVERLAY_NONE, OVERLAY_NONE)
		testing.expect_value(t, head, u8(7))
		testing.expect_value(t, cap, u8(OVERLAY_NONE))
		// The boy's head gives way to a man's.
		head, cap = regrow_person_overlays(boy, man, source, &vikings, head, cap)
		testing.expect(t, head <= 4)
		testing.expect(t, cap == 0 || cap == OVERLAY_NONE)
		// A new trade at the same age keeps both.
		kept_head, kept_cap := regrow_person_overlays(man, man | MASTER_TYPE_MASTER, source, &vikings, head, cap)
		testing.expect_value(t, kept_head, head)
		testing.expect_value(t, kept_cap, cap)
	}
}

@(test)
job_hats_follow_the_creature_type :: proc(t: ^testing.T) {
	vikings := overlay_test_ranges(0)
	soldier :: MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER
	master :: MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_MASTER
	man :: MASTER_TYPE_HUMAN | MASTER_TYPE_MALE
	testing.expect_value(t, job_hat_overlay(soldier, 79, &vikings), u8(3)) // archer_a
	testing.expect_value(t, job_hat_overlay(soldier, 83, &vikings), u8(4)) // soldier_b
	testing.expect_value(t, job_hat_overlay(soldier, 87, &vikings), u8(5)) // spearman_c
	testing.expect_value(t, job_hat_overlay(master, 7, &vikings), u8(1))
	testing.expect_value(t, job_hat_overlay(man, 73, &vikings), u8(2)) // scout_trainee
	testing.expect_value(t, job_hat_overlay(man, 30, &vikings), u8(2))
	testing.expect_value(t, job_hat_overlay(man, 72, &vikings), u8(OVERLAY_NONE)) // merchant_trainee
	indians := overlay_test_ranges(4)
	testing.expect_value(t, job_hat_overlay(soldier, 41, &indians), u8(OVERLAY_NONE))
	testing.expect_value(t, job_hat_overlay(master, 7, nil), u8(OVERLAY_NONE))
	testing.expect_value(t, soldier_class(43), 1)
	testing.expect_value(t, soldier_class(81), 2)
	testing.expect_value(t, soldier_class(79), 0)
}

@(test)
players_take_their_tribe_overlays_from_the_script :: proc(t: ^testing.T) {
	tribe_lines := []Cif_Line{
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 0"},
		{kind = 2, text = "OverlayRange 0 0 4"},
		{kind = 1, text = "TribeDescription"},
		{kind = 2, text = "TribeId 3"},
		{kind = 2, text = "OverlayRange 0 9 9"},
		{kind = 2, text = "OverlayRange 0 9 10"},
	}
	data := make_cif_text_fixture(tribe_lines)
	defer delete(data)
	tribes, error := parse_tribes(data[:])
	defer destroy_tribe_set(&tribes)
	testing.expect_value(t, error, Definition_Error.None)
	// A later line for a category replaces the earlier one.
	testing.expect_value(t, tribes.tribes[1].overlay_ranges[0], Overlay_Range{9, 10})

	mission: Mission_Definition
	mission.cif.lines = make([dynamic]Cif_Line, context.temp_allocator)
	append(&mission.cif.lines,
		Cif_Line{kind = 1, text = "StartUp"},
		Cif_Line{kind = 2, text = "Tribe 1 3"},
		Cif_Line{kind = 2, text = "Tribe 2 4"},
		Cif_Line{kind = 2, text = "Tribe 6 3"},
	)
	ids := mission_tribe_ids(&mission, &tribes)
	// Player 1 is an Eskimo; an unknown tribe leaves a Viking; players 6 and 7
	// have no tribe.
	testing.expect(t, ids == [MAX_JOB_PLAYERS]int{0, 3, 0, 0, 0, 0, -1, -1})
	ranges, has := mission_overlay_ranges(&mission, &tribes)
	testing.expect(t, has == [MAX_JOB_PLAYERS]bool{true, true, true, true, true, true, false, false})
	testing.expect_value(t, ranges[0][0], Overlay_Range{0, 4})
	testing.expect_value(t, ranges[1][0], Overlay_Range{9, 10})
	testing.expect_value(t, ranges[1][5], OVERLAY_RANGE_NONE)
	testing.expect_value(t, ranges[6][0], OVERLAY_RANGE_NONE)
}

// Fake head art for head_source: frames by (head, bob), each with a hotspot.
@(private = "file")
Fake_Heads :: struct {
	frames: map[[2]int]Sprite,
}

@(private = "file")
fake_head :: proc(data: rawptr, head, bob: int) -> (^Sprite, bool) {
	heads := (^Fake_Heads)(data)
	sprite, found := &heads.frames[[2]int{head, bob}]
	return sprite, found
}

@(test)
head_source_borrows_the_walk_frame_or_a_substitute :: proc(t: ^testing.T) {
	heads: Fake_Heads
	heads.frames = make(map[[2]int]Sprite, context.temp_allocator)
	WALK :: 10 // the plain walk's frame
	CARRY :: 20 // a carry walk's frame, the head where the walk's is
	POTS :: 30 // a pots walk's frame, the head 10 pixels lower
	BENT :: 40 // a work frame, no walk to borrow from
	heads.frames[{9, WALK}] = Sprite{hotspot_x = -13, hotspot_y = -34}
	heads.frames[{4, WALK}] = Sprite{hotspot_x = -5, hotspot_y = -31}
	heads.frames[{4, CARRY}] = Sprite{hotspot_x = -4, hotspot_y = -33}
	heads.frames[{4, BENT}] = Sprite{hotspot_x = 2, hotspot_y = -20}
	heads.frames[{10, WALK}] = Sprite{hotspot_x = -13, hotspot_y = -37}
	heads.frames[{6, WALK}] = Sprite{hotspot_x = -5, hotspot_y = -36}
	heads.frames[{6, POTS}] = Sprite{hotspot_x = -3, hotspot_y = -26}
	head, bob := 0, 0
	// His own frame first.
	head, bob = head_source(9, WALK, -1, fake_head, &heads)
	testing.expect(t, head == 9 && bob == WALK)
	// A carry walk borrows his walk frame: the reference head 04 moved 1 and 2 pixels.
	head, bob = head_source(9, CARRY, WALK, fake_head, &heads)
	testing.expect(t, head == 9 && bob == WALK)
	// A work frame takes the first substitute with a frame there.
	head, bob = head_source(9, BENT, -1, fake_head, &heads)
	testing.expect(t, head == 4 && bob == BENT)
	// The pots walk's head sits 10 pixels lower than the walk's: the woman's
	// head 10 is not borrowed, her substitute 6 is drawn.
	head, bob = head_source(10, POTS, WALK, fake_head, &heads)
	testing.expect(t, head == 6 && bob == POTS)
	// A Viking head has no substitutes: a missing frame stays missing, as in the original.
	head, bob = head_source(0, BENT, -1, fake_head, &heads)
	testing.expect(t, head == 0 && bob == BENT)
	testing.expect(t, head_substitutes(0) == nil)
}
