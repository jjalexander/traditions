package cultures

import "core:testing"

@(test)
production_rate_counts_master_and_tools_and_truncates_tenths :: proc(t: ^testing.T) {
	expect_tenths :: proc(t: ^testing.T, definition: ^House_Definition, expected: [4]int) {
		for n in 0 ..< 4 {
			rate := production_rate(definition, n >= 1, n >= 2, n >= 3)
			testing.expect_value(t, production_tenths(rate), expected[n])
		}
	}
	woodcutter := House_Definition{production = {100, 10}, has_production = true}
	expect_tenths(t, &woodcutter, {10, 11, 12, 13})
	// A farmer trainee makes 7 tenths a sheaf: 75 x 10 / 100, truncated.
	farmer := House_Definition{production = {75, 17}, has_production = true}
	expect_tenths(t, &farmer, {7, 9, 10, 12})
	spearmaker := House_Definition{production = {50, 17}, has_production = true}
	expect_tenths(t, &spearmaker, {5, 6, 8, 10})
	baker := House_Definition{production = {100, 100}, has_production = true}
	expect_tenths(t, &baker, {10, 20, 30, 40})
	// No Production line: 100 25.
	plain := House_Definition{}
	expect_tenths(t, &plain, {10, 12, 15, 17})
	testing.expect_value(t, production_rate(nil, false), 100)
}

@(test)
walker_timing_reads_the_creature_slots_and_animation_lengths :: proc(t: ^testing.T) {
	creature_lines := []Cif_Line{
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"cutter\""}, {kind = 2, text = "MasterJob 50"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 2, text = "Animation \"pick\" 1002 0"}, {kind = 2, text = "Animation \"drop\" 1003 0"},
		{kind = 2, text = "AnimationX \"cut_E\" \"cut_SE\" \"cut_SW\" \"cut_W\" \"cut_NW\" \"cut_NE\" 2000 0"},
		{kind = 2, text = "WalkType \"axe\" 1000"}, {kind = 2, text = "WalkType \"wood\" 2000"},
		{kind = 2, text = "JobWalkRange 30"}, {kind = 2, text = "WalkRange 150"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"joiner\""}, {kind = 2, text = "MasterJob 59"},
		{kind = 2, text = "Animation \"house\" 2007 0"}, {kind = 2, text = "Animation \"house_end\" 2008 0"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"miller\""}, {kind = 2, text = "MasterJob 61"},
	}
	animation_lines := make([dynamic]Cif_Line)
	defer delete(animation_lines)
	frames := [?]struct{ name, frames, bobs, replays: string }{
		{"Name \"pick\"", "Frames 3", "Bobs 0 1 2", ""},
		{"Name \"drop\"", "Frames 2", "Bobs 0 1", ""},
		{"Name \"cut_E\"", "Frames 4", "Bobs 0 1 2 3", "Replays 5"},
		{"Name \"house\"", "Frames 10", "Bobs 0 1 2 3 4 5 6 7 8 9", "Replays 2"},
		{"Name \"house_end\"", "Frames 6", "Bobs 0 1 2 3 4 5", ""},
	}
	for entry in frames {
		append(&animation_lines, Cif_Line{kind = 1, text = "AnimationType"}, Cif_Line{kind = 2, text = entry.name})
		append(&animation_lines, Cif_Line{kind = 2, text = "BobLibrary \"a.bmd\""}, Cif_Line{kind = 2, text = "ShadowBobLibrary \"b.bmd\""})
		append(&animation_lines, Cif_Line{kind = 2, text = "BobOffset 0"}, Cif_Line{kind = 2, text = "ShadowBobOffset 0"}, Cif_Line{kind = 2, text = "Speed 12"})
		append(&animation_lines, Cif_Line{kind = 2, text = entry.frames}, Cif_Line{kind = 2, text = entry.bobs})
		if entry.replays != "" { append(&animation_lines, Cif_Line{kind = 2, text = entry.replays}) }
	}
	append(&animation_lines, Cif_Line{kind = 1, text = "view_only"})
	creature_data := make_cif_text_fixture(creature_lines)
	defer delete(creature_data)
	creatures, creature_error := parse_creatures(creature_data[:])
	defer destroy_creature_set(&creatures)
	testing.expect_value(t, creature_error, Definition_Error.None)
	animation_data := make_cif_text_fixture(animation_lines[:])
	defer delete(animation_data)
	animations, animation_error := parse_animations(animation_data[:])
	defer destroy_animations(&animations)
	testing.expect_value(t, animation_error, Animation_Error.None)

	cutter := &creatures.types[0]
	testing.expect_value(t, cutter.job_walk_range, 30)
	testing.expect_value(t, cutter.walk_range, 150)
	testing.expect_value(t, cutter.walk_type, "axe")
	work, has_work := creature_slot(&creatures, cutter, SLOT_WORK, false)
	testing.expect(t, has_work)
	testing.expect_value(t, work.count, 6)
	testing.expect_value(t, work.names[5], "cut_NE")
	carry, has_carry := creature_slot(&creatures, cutter, 2000, true)
	testing.expect(t, has_carry)
	testing.expect_value(t, carry.names[0], "wood")
	_, has_none := creature_slot(&creatures, cutter, SLOT_HOUSEWORK, false)
	testing.expect(t, !has_none)

	timings := build_job_timings(&creatures, &animations)
	defer delete(timings)
	near :: proc(t: ^testing.T, got, want: f64, loc := #caller_location) {
		testing.expectf(t, abs(got - want) < 1e-9, "got %v, want %v", got, want, loc = loc)
	}
	// Frames x Replays, one frame per original tick of 83 ms.
	near(t, timings[50].work_seconds, 20 * 0.083)
	near(t, timings[50].pick_up_seconds, 3 * 0.083)
	near(t, timings[50].put_down_seconds, 2 * 0.083)
	testing.expect_value(t, timings[50].search_steps, int(f32(30) * JOB_WALK_RANGE_STEPS))
	// Workshop cycle: 2007, the 50-tick countdown and 2 ticks of state changes,
	// 2008; a trade without work animations takes the 52 ticks (4.316 s) the
	// Ice Age mill measured.
	near(t, timings[59].cycle_seconds, 20 * 0.083 + 52 * 0.083 + 6 * 0.083)
	near(t, timings[61].cycle_seconds, 52 * 0.083)
	testing.expect(t, timings[61].known)
	testing.expect(t, !timings[62].known)
	near(t, timings[62].cycle_seconds, 52 * 0.083)
	// The countdown is 249 sim steps at 60 Hz.
	near(t, original_ticks_to_steps(WORKSHOP_COUNTDOWN_TICKS), 249)
}

@(test)
a_cell_step_takes_ceil_256_over_walk_speed_ticks :: proc(t: ^testing.T) {
	// Measured on the Ice Age miller: speed 24 → 11 ticks, 26 → 10, 22 → 12.
	testing.expect(t, abs(walk_step_seconds(24) - f32(11 * 0.083)) < 1e-6)
	testing.expect(t, abs(walk_step_seconds(26) - f32(10 * 0.083)) < 1e-6)
	testing.expect(t, abs(walk_step_seconds(22) - f32(12 * 0.083)) < 1e-6)
	testing.expect_value(t, walk_step_seconds(0), f32(0))
	// Taking a good out of a house and putting one in: 3 and 5 ticks.
	testing.expect(t, abs(TASK_TAKE_OUT_SECONDS - 3 * 0.083) < 1e-9)
	testing.expect(t, abs(TASK_UNLOAD_SECONDS - 5 * 0.083) < 1e-9)
}

@(test)
growth_sweep_visits_the_map_every_332_seconds :: proc(t: ^testing.T) {
	// A grain field grows by itself (p 1) twice, then is ripe and stays.
	lines := []Cif_Line{
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain a\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "AddNextLandscape 1 \"grain b\" 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain b\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "AddNextLandscape 1 \"grain c\" 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"grain c\""}, {kind = 2, text = "Mode 22"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"bush\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "AddNextLandscape 1 \"bush ripe\" 8"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"bush ripe\""}, {kind = 2, text = "Mode 35"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	set, error := parse_landscape(data[:])
	defer destroy_landscape_set(&set)
	testing.expect_value(t, error, Landscape_Error.None)
	good_lines := economy_good_lines()
	good_data := make_cif_text_fixture(good_lines[:])
	defer delete(good_data)
	goods, _ := parse_goods(good_data[:])
	defer destroy_good_set(&goods)
	field: Resource_Field
	defer destroy_resource_field(&field)
	build_resource_tables(&field, &set, &goods)
	grain, _ := find_landscape(&set, "grain a")
	ripe, _ := find_landscape(&set, "grain c")
	bush, _ := find_landscape(&set, "bush")
	// A 100 x 40 map: the original visits 2 cells every 2 ticks (0.166 s), so
	// 12.05 cells a second and the whole map in 4000 / 12.05 = 332 s.
	testing.expect(t, abs(4000 / growth_sweep_cells_per_second(100, 40) - 332) < 1e-9)
	placements := []Landscape_Placement{{x = 10, y = 0, name_id = 0}, {x = 50, y = 39, name_id = 1}}
	element_for_name := []int{grain, bush}
	begin_resource_field(&field, placements, element_for_name, 100, 40)
	steps := 0
	run_until :: proc(field: ^Resource_Field, steps: ^int, seconds: f64) {
		for f64(steps^ + 1) * SIM_STEP <= seconds + 1e-9 { steps^ += 1; update_resource_field(field, SIM_STEP) }
	}
	// Each run visits 2 cells, every 2 ticks: cell 10 is in the 6th run, 12
	// ticks = 0.996 s in.
	testing.expect_value(t, growth_sweep_cells(100, 40, GROWTH_SWEEP_CELL_DIVISOR), 2)
	run_until(&field, &steps, 0.98)
	testing.expect_value(t, int(field.element[0]), grain)
	run_until(&field, &steps, 1.0)
	testing.expect_value(t, int(field.element[0]) != grain, true)
	// One sweep later (2000 runs, run 2006 at 332.996 s) it grows again, now ripe.
	run_until(&field, &steps, 332.98)
	testing.expect_value(t, int(field.element[0]) != ripe, true)
	run_until(&field, &steps, 333.01)
	testing.expect_value(t, int(field.element[0]), ripe)
	// The bush ripens with chance 1/8 a visit: after 40 sweeps it almost surely
	// has (the random sequence is fixed).
	run_until(&field, &steps, 332 * 40)
	testing.expect_value(t, int(field.element[1]) != bush, true)
	testing.expect_value(t, int(field.element[0]), ripe)
}

@(test)
workshop_turns_each_raw_material_into_one_product_and_stops :: proc(t: ^testing.T) {
	// The joiner alone with two wood and no carrier, no store: two cycles of
	// 1.0 tools into his first outgoing row, then he waits.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [7]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 30 40 1"},
		{kind = 2, text = "AddHouseStock 30 40 \"Wood\" 2"},
		{kind = 2, text = "SetCreature 0 59 30 42 1"},
		{kind = 2, text = "SetCreatureWork 30 42 30 40"},
	}
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy := &fixture.base.economy
	session := &fixture.base.session
	houses := &fixture.base.jobs.houses
	wood :: 1
	tools :: 12
	// Each cycle is the default timing's 52 ticks (4.316 s, as the Ice Age mill
	// measured), so the second ends that long after the first, to the step.
	finished: [2]f64
	for economy.steps < 60 * 60 && economy.counts.cycles < 2 {
		before := economy.counts.cycles
		economy_step(economy, session, houses, &fixture.landscape)
		if economy.counts.cycles > before { finished[before] = economy.seconds }
	}
	testing.expect_value(t, economy.counts.cycles, 2)
	testing.expect(t, abs(finished[1] - finished[0] - 52 * 0.083) <= SIM_STEP)
	run_economy(&fixture, 30)
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.Producer)
	testing.expect_value(t, economy.counts.cycles, 2)
	testing.expect_value(t, economy.stocks[0].tenths[tools], 20)
	testing.expect_value(t, stock_units(&economy.stocks[0], wood), 0)
	testing.expect(t, economy.pool.walkers[0].hidden)
	testing.expect_value(t, economy.pool.walkers[0].task.work_done, 2)
	// The joiner trainee's level gives 15 a cycle.
	testing.expect_value(t, session.settlers[0].jobs.experience, 30)
}

@(test)
back_to_back_cycles_do_not_drift_from_the_original_clock :: proc(t: ^testing.T) {
	// Twenty wood make twenty cycles back to back, and the twentieth ends 19 x
	// 52 ticks after the first, within one step: each cycle starts with the last
	// one's remainder. Then the wood is gone and the tools' row is full.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [7]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 30 40 1"},
		{kind = 2, text = "AddHouseStock 30 40 \"Wood\" 20"},
		{kind = 2, text = "SetCreature 0 59 30 42 1"},
		{kind = 2, text = "SetCreatureWork 30 42 30 40"},
	}
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy := &fixture.base.economy
	first, last: f64
	for economy.steps < 60 * 200 {
		before := economy.counts.cycles
		economy_step(economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.landscape)
		if economy.counts.cycles > before {
			if before == 0 { first = economy.seconds }
			last = economy.seconds
		}
	}
	testing.expect_value(t, economy.counts.cycles, 20)
	testing.expect(t, abs(last - first - 19 * 52 * 0.083) <= SIM_STEP)
	testing.expect_value(t, economy.stocks[0].tenths[12], 200)
	testing.expect(t, stock_full(&economy.stocks[0], 12))
}
