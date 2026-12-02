package cultures

import "core:testing"

// A pine that falls into two pieces of wood, a ripe bush, a stone and the wood
// pile, in the installed layout of their chains.
economy_landscape_lines :: proc() -> [28]Cif_Line {
	return [28]Cif_Line{
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"pine 01a\""}, {kind = 2, text = "Mode 10"},
		{kind = 2, text = "AddNextLandscape 4 \"pine 01a falling\" 0"}, {kind = 2, text = "BaseArea 0 0 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"pine 01a falling\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "AddNextLandscape 4 \"pine 01a on ground\" 0"}, {kind = 2, text = "BaseArea 0 0 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"pine 01a on ground\""}, {kind = 2, text = "Mode 11"},
		{kind = 2, text = "AddNextLandscape 2 \"pine 01a rest a\" 0"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"pine 01a rest a\""}, {kind = 2, text = "Mode 11"},
		{kind = 2, text = "AddNextLandscape 2 \"remove\" 0"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_wood01\""}, {kind = 2, text = "Mode 11"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"meadow\""}, {kind = 2, text = "Mode 0"},
		{kind = 2, text = "BaseArea 0 0 1"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"good_wood02\""}, {kind = 2, text = "Mode 11"},
	}
}

Economy_World_Fixture :: struct {
	base:       ^Economy_Fixture,
	land_data:  [dynamic]u8,
	landscape:  Landscape_Set,
	names:      [dynamic]int,
	placements: [dynamic]Landscape_Placement,
	cells:      [dynamic][2]int,
	speeds:     [dynamic]f32,
}

build_economy_world :: proc(fixture: ^Economy_World_Fixture, mission_lines: []Cif_Line, trees: [][2]int) -> bool {
	ok: bool
	fixture.base, ok = build_economy_fixture(mission_lines)
	if !ok { return false }
	lines := economy_landscape_lines()
	fixture.land_data = make_cif_text_fixture(lines[:])
	error: Landscape_Error
	fixture.landscape, error = parse_landscape(fixture.land_data[:])
	if error != .None { return false }
	pine, _ := find_landscape(&fixture.landscape, "pine 01a")
	fixture.names = make([dynamic]int)
	append(&fixture.names, pine)
	fixture.placements = make([dynamic]Landscape_Placement)
	for tree in trees { append(&fixture.placements, Landscape_Placement{x = u16(tree[0]), y = u16(tree[1]), name_id = 0}) }
	fixture.cells = make([dynamic][2]int)
	fixture.speeds = make([dynamic]f32)
	for settler in fixture.base.session.settlers {
		append(&fixture.cells, [2]int{settler.x, settler.y})
		append(&fixture.speeds, 0.5)
	}
	begin_economy_world(&fixture.base.economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.base.goods, Economy_World{
		width = 80, height = 80,
		landscape = &fixture.landscape,
		placements = fixture.placements[:],
		element_for_name = fixture.names[:],
		cells = fixture.cells[:],
		speeds = fixture.speeds[:],
	})
	return true
}

destroy_economy_world_fixture :: proc(fixture: ^Economy_World_Fixture) {
	destroy_economy_fixture(fixture.base)
	destroy_landscape_set(&fixture.landscape)
	delete(fixture.land_data)
	delete(fixture.names)
	delete(fixture.placements)
	delete(fixture.cells)
	delete(fixture.speeds)
}

run_economy :: proc(fixture: ^Economy_World_Fixture, seconds: int) {
	for _ in 0 ..< seconds * 60 {
		economy_step(&fixture.base.economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.landscape)
	}
}

@(test)
resource_chains_tie_landscape_elements_to_goods :: proc(t: ^testing.T) {
	lines := economy_landscape_lines()
	data := make_cif_text_fixture(lines[:])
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
	wood :: 1
	// Wood's piles are Mode 11, so a felled pine's pieces lie as wood.
	testing.expect_value(t, field.pile_mode[wood], 11)
	testing.expect_value(t, field.pile_mode[0], -1)
	pine, _ := find_landscape(&set, "pine 01a")
	falling, _ := find_landscape(&set, "pine 01a falling")
	ground, _ := find_landscape(&set, "pine 01a on ground")
	rest, _ := find_landscape(&set, "pine 01a rest a")
	testing.expect_value(t, int(field.yields[pine]), wood)
	testing.expect_value(t, int(field.lies_as[pine]), -1)
	testing.expect_value(t, int(field.yields[falling]), -1)
	testing.expect_value(t, int(field.lies_as[ground]), wood)
	testing.expect_value(t, field.next_take[rest], RESOURCE_REMOVED)

	// Felling: the pine falls for its frames, lands as wood, gives two pieces and
	// is gone.
	placements := []Landscape_Placement{{x = 5, y = 5, name_id = 0}}
	names := []int{pine}
	begin_resource_field(&field, placements, names, 10, 10)
	good, needs_work := resource_good(&field, 0)
	testing.expect_value(t, good, wood)
	testing.expect(t, needs_work)
	testing.expect(t, resource_work(&field, &set, 0))
	testing.expect_value(t, int(field.element[0]), falling)
	good, _ = resource_good(&field, 0)
	testing.expect_value(t, good, -1)
	// The falling element shows its one frame on the 71 ms landscape clock.
	testing.expect_value(t, field.timer[0], f32(ANIMATION_FRAME_SECONDS))
	update_resource_field(&field, 0.05)
	testing.expect_value(t, int(field.element[0]), falling)
	update_resource_field(&field, 0.05)
	testing.expect_value(t, int(field.element[0]), ground)
	taken, ok := resource_take(&field, 0)
	testing.expect(t, ok)
	testing.expect_value(t, taken, wood)
	testing.expect_value(t, int(field.element[0]), rest)
	_, ok = resource_take(&field, 0)
	testing.expect(t, ok)
	testing.expect_value(t, field.element[0], RESOURCE_REMOVED)
	_, ok = resource_take(&field, 0)
	testing.expect(t, !ok)
	testing.expect_value(t, len(field.changes), 4)
}

economy_world_mission_lines :: proc() -> [16]Cif_Line {
	return [16]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 30 40 1"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "AddHouseStock 40 40 \"Wood\" 5"},
		{kind = 2, text = "SetCreature 0 50 20 22 1"},
		{kind = 2, text = "SetCreature 0 60 40 42 1"},
		{kind = 2, text = "SetCreature 0 59 30 42 1"},
		{kind = 2, text = "SetCreature 0 60 32 42 1"},
		{kind = 2, text = "SetCreatureWork 20 22 20 20"},
		{kind = 2, text = "SetCreatureWork 40 42 40 40"},
		{kind = 2, text = "SetCreatureWork 30 42 30 40"},
		{kind = 2, text = "SetCreatureWork 32 42 30 40"},
		{kind = 2, text = "SetCreature 0 1 50 50 1"},
	}
}

// worker_errand_lines: the joiner alone at his tent (no carrier walks), the
// headquarters with 5 wood; his house is made to count a carrier.
@(private = "file")
worker_errand_lines :: proc() -> [8]Cif_Line {
	return [8]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 30 40 1"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "AddHouseStock 40 40 \"Wood\" 5"},
		{kind = 2, text = "SetCreature 0 59 30 42 1"},
		{kind = 2, text = "SetCreatureWork 30 42 30 40"},
	}
}

@(test)
a_worker_carries_a_full_row_to_the_store_even_with_a_carrier :: proc(t: ^testing.T) {
	// His tools row is full: he takes tools to the store himself instead of
	// waiting for the carrier his house counts.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := worker_errand_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy, session := &fixture.base.economy, &fixture.base.session
	tools :: 12
	joiner, hq := 0, 1
	stock := &economy.stocks[joiner]
	stock.tenths[tools] = stock.capacity[tools] * 10
	session.workplaces[joiner].carriers = 1
	testing.expect_value(t, house_full_output(stock), tools)
	run_economy(&fixture, 60)
	testing.expect(t, stock_units(&economy.stocks[hq], tools) >= 1)
}

@(test)
a_master_rests_while_his_player_holds_enough_of_his_product :: proc(t: ^testing.T) {
	// The joiner with wood in his tent: as a master he starts no cycle while
	// his player's buildings hold trades.enough_stock wooden tools (the
	// headquarters' count), and works once they hold one fewer; a trainee
	// works on to his certificate (the user's rule).
	Case :: enum { Master_Enough, Master_One_Short, Trainee_Enough }
	for c in Case {
		fixture: Economy_World_Fixture
		defer destroy_economy_world_fixture(&fixture)
		lines := worker_errand_lines()
		testing.expect(t, build_economy_world(&fixture, lines[:], nil))
		economy, session := &fixture.base.economy, &fixture.base.session
		// The test book's master/trainee pair: woodworker 7 and 50 (the rule
		// asks only whether the worker is a master).
		MASTER :: 7
		joiner, hq := 0, 1
		trainee, has_trainee := job_trainee(&session.book, MASTER)
		testing.expect(t, has_trainee)
		session.settlers[0].jobs.job = c == .Trainee_Enough ? trainee : MASTER
		enough := economy.config.trades.enough_stock
		testing.expect(t, enough > 0)
		stock_add(&economy.stocks[joiner], GOOD_WOOD, 3)
		stock_add(&economy.stocks[hq], GOOD_TOOLS_A, c == .Master_One_Short ? enough - 1 : enough)
		testing.expect(t, workshop_has_enough(economy, session, 0, 0, GOOD_TOOLS_A) == (c != .Master_One_Short && c != .Trainee_Enough))
		run_economy(&fixture, 60)
		switch c {
		case .Master_Enough:
			testing.expect_value(t, economy.counts.cycles, 0)
			testing.expect_value(t, stock_units(&economy.stocks[joiner], GOOD_WOOD), 3)
			testing.expect_value(t, session.settlers[0].workplace, joiner)
		case .Master_One_Short, .Trainee_Enough:
			testing.expect(t, economy.counts.cycles >= 1)
		}
	}
}

@(test)
a_worker_fetches_a_missing_input_nobody_is_bringing :: proc(t: ^testing.T) {
	// No wood and no carrier on his way with any: he fetches wood from the
	// headquarters himself, though his house counts a carrier; with wood
	// promised to the house he waits for it.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := worker_errand_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy, session := &fixture.base.economy, &fixture.base.session
	wood :: 1
	joiner, hq := 0, 1
	session.workplaces[joiner].carriers = 1
	economy.stocks[joiner].promised_in[wood] = 1
	run_economy(&fixture, 30)
	testing.expect_value(t, stock_units(&economy.stocks[hq], wood), 5)
	economy.stocks[joiner].promised_in[wood] = 0
	run_economy(&fixture, 60)
	testing.expect(t, stock_units(&economy.stocks[hq], wood) < 5)
	testing.expect(t, economy.counts.cycles >= 1)
}

@(test)
a_hungry_workshop_worker_with_no_food_in_reach_works_instead_of_waiting :: proc(t: ^testing.T) {
	// Below the eat line with no food anywhere: a workshop worker with his
	// inputs in stock works instead of waiting (the user's rule; the original
	// waits). One whose house makes Food (the joiner's house made a bakery
	// here) then eats what he made. Without his inputs he waits, as the
	// original does, and does not walk to fetch them.
	Case :: enum { Makes_Food, Makes_Tools, No_Input }
	for c in Case {
		fixture: Economy_World_Fixture
		defer destroy_economy_world_fixture(&fixture)
		lines := worker_errand_lines()
		testing.expect(t, build_economy_world(&fixture, lines[:], nil))
		economy, session := &fixture.base.economy, &fixture.base.session
		economy.needs.active = true
		wood :: 1
		hq := 1
		stock := &economy.stocks[0]
		if c == .Makes_Food {
			stock.outgoing = {GOOD_FOOD}
			stock.capacity[GOOD_FOOD] = 10
		}
		if c != .No_Input { stock_add(stock, wood, 3) }
		settler := &session.settlers[0]
		settler.needs.food = 900
		settler.needs.sleep = 9000
		for &s in settler.needs.social { s = 250 }
		run_economy(&fixture, 60)
		switch c {
		case .Makes_Food:
			testing.expect(t, economy.counts.cycles >= 1)
			testing.expect(t, economy.needs.meals >= 1)
			testing.expect(t, settler.needs.food > 900)
		case .Makes_Tools:
			testing.expect(t, economy.counts.cycles >= 1)
			testing.expect_value(t, economy.needs.meals, 0)
			testing.expect(t, settler.needs.hungry_noted)
		case .No_Input:
			testing.expect_value(t, economy.counts.cycles, 0)
			testing.expect_value(t, stock_units(&economy.stocks[hq], wood), 5)
			testing.expect(t, settler.needs.hungry_noted)
		}
	}
}

@(test)
a_store_carrier_brings_in_a_fallen_log :: proc(t: ^testing.T) {
	// Nothing to collect from houses: the headquarters' carrier picks up the
	// wood lying near his store; a log within a staffed woodcutter's reach he
	// leaves to the woodcutter.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [7]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetCreature 0 60 40 42 1"},
		{kind = 2, text = "SetCreatureWork 40 42 40 40"},
		{kind = 2, text = "SetCreature 0 1 50 50 1"},
	}
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy := &fixture.base.economy
	wood :: 1
	testing.expect_value(t, construction_drop_goods(economy, 46, 44, wood, 1), 1)
	run_economy(&fixture, 90)
	testing.expect_value(t, stock_units(&economy.stocks[0], wood), 1)
	testing.expect_value(t, economy.counts.gathered[wood], 1)
}

@(test)
a_store_without_wood_takes_a_fallen_log_before_house_goods :: proc(t: ^testing.T) {
	// The joiner's tools wait to be collected, but the store has no wood:
	// the carrier's first trip is the log.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [8]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 36 40 1"},
		{kind = 2, text = "AddHouseStock 36 40 \"Tools\" 5"},
		{kind = 2, text = "SetCreature 0 60 40 42 1"},
		{kind = 2, text = "SetCreatureWork 40 42 40 40"},
	}
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy := &fixture.base.economy
	wood :: 1
	testing.expect_value(t, construction_drop_goods(economy, 46, 44, wood, 1), 1)
	tools :: 12
	// Until the first good reaches the store, it must be the log.
	for _ in 0 ..< 120 {
		run_economy(&fixture, 1)
		if stock_units(&economy.stocks[0], wood) + stock_units(&economy.stocks[0], tools) > 0 { break }
	}
	testing.expect_value(t, economy.pool.walkers[0].task.role, Walker_Role.Storage_Carrier)
	testing.expect_value(t, stock_units(&economy.stocks[0], wood), 1)
	testing.expect_value(t, stock_units(&economy.stocks[0], tools), 0)
}

@(test)
a_store_carrier_brings_a_material_a_site_lacks_before_a_nearer_log :: proc(t: ^testing.T) {
	// The joiner's tools wait by the store and a log lies well beyond them.
	// With a site of his needing more wood than his houses hold, the
	// carrier's first trip is the log (the user's rule); without it, the
	// tools. The store holds a wood, so the empty-store wood rule stays out.
	first_good :: proc(t: ^testing.T, site_wants_wood: bool) -> int {
		fixture: Economy_World_Fixture
		defer destroy_economy_world_fixture(&fixture)
		lines := [8]Cif_Line{
			{kind = 1, text = "Control"},
			{kind = 2, text = "MapFile \"x.map\""},
			{kind = 1, text = "StartUp"},
			{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
			{kind = 2, text = "SetHouse 0 \"joiner_tent\" 44 40 1"},
			{kind = 2, text = "SetHouse 0 \"joiner_tent\" 20 20 1"},
			{kind = 2, text = "SetCreature 0 60 40 42 1"},
			{kind = 2, text = "SetCreatureWork 40 42 40 40"},
		}
		testing.expect(t, build_economy_world(&fixture, lines[:], nil))
		economy := &fixture.base.economy
		session := &fixture.base.session
		wood, tools :: 1, 12
		joiner, site := 1, 2
		economy.stocks[0].tenths[wood] = 10
		economy.stocks[joiner].tenths[tools] = 30
		testing.expect_value(t, construction_drop_goods(economy, 64, 56, wood, 1), 1)
		testing.expect_value(t, site_short_goods(economy, session, 0), Good_Mask{})
		if site_wants_wood {
			session.workplaces[site].building = true
			economy.builds[site].building = true
			economy.builds[site].needed = {}
			economy.builds[site].needed[construction_slot(wood)] = 5
			testing.expect_value(t, site_short_goods(economy, session, 0), Good_Mask{wood})
		}
		held := stock_units(&economy.stocks[0], wood)
		for _ in 0 ..< 180 {
			run_economy(&fixture, 1)
			if stock_units(&economy.stocks[0], wood) > held { return wood }
			if stock_units(&economy.stocks[0], tools) > 0 { return tools }
		}
		return -1
	}
	testing.expect_value(t, first_good(t, true), 1)
	testing.expect_value(t, first_good(t, false), 12)
}

@(test)
a_store_carrier_collects_first_from_a_nearly_full_house :: proc(t: ^testing.T) {
	// Two joiner's tents hold tools: the nearer has plenty of room left, the
	// farther a full row. The carrier's first trip is to the full one (the
	// user's rule, near_full_room); with the rule off, to the nearer.
	first_from :: proc(t: ^testing.T, near_full_room: int) -> (near_left, far_left: int) {
		fixture: Economy_World_Fixture
		defer destroy_economy_world_fixture(&fixture)
		lines := [8]Cif_Line{
			{kind = 1, text = "Control"},
			{kind = 2, text = "MapFile \"x.map\""},
			{kind = 1, text = "StartUp"},
			{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
			{kind = 2, text = "SetHouse 0 \"joiner_tent\" 44 40 1"},
			{kind = 2, text = "SetHouse 0 \"joiner_tent\" 30 40 1"},
			{kind = 2, text = "SetCreature 0 60 40 42 1"},
			{kind = 2, text = "SetCreatureWork 40 42 40 40"},
		}
		testing.expect(t, build_economy_world(&fixture, lines[:], nil))
		economy := &fixture.base.economy
		economy.config.trades.near_full_room = near_full_room
		tools :: 12
		wood :: 1
		near, far := 1, 2
		// The store holds wood, so the empty-store log rule stays out of it.
		economy.stocks[0].tenths[wood] = 50
		testing.expect(t, economy.stocks[far].capacity[tools] > 1)
		economy.stocks[far].tenths[tools] = economy.stocks[far].capacity[tools] * 10
		economy.stocks[near].tenths[tools] = 10
		full := stock_units(&economy.stocks[far], tools)
		for _ in 0 ..< 240 {
			run_economy(&fixture, 1)
			if stock_units(&economy.stocks[0], tools) > 0 { break }
		}
		testing.expect_value(t, stock_units(&economy.stocks[0], tools), 1)
		return 1 - stock_units(&economy.stocks[near], tools), full - stock_units(&economy.stocks[far], tools)
	}
	near_taken, far_taken := first_from(t, 1)
	testing.expect_value(t, near_taken, 0)
	testing.expect_value(t, far_taken, 1)
	near_taken, far_taken = first_from(t, -1)
	testing.expect_value(t, near_taken, 1)
	testing.expect_value(t, far_taken, 0)
}

@(test)
a_gatherer_with_nothing_in_reach_carries_his_house_s_goods_to_a_store :: proc(t: ^testing.T) {
	// No tree anywhere and 3 wood in his tent (its row not full): after
	// TASK_CARRY_OUT_AFTER_SECONDS of finding nothing the woodcutter takes wood
	// to the headquarters himself instead of standing idle, so a spent house's
	// last worker empties it before it comes down; not before.
	// No carrier at the headquarters, who would collect the wood first.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [?]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetCreature 0 50 20 22 1"},
		{kind = 2, text = "SetCreatureWork 20 22 20 20"},
	}
	testing.expect(t, build_economy_world(&fixture, lines[:], nil))
	economy := &fixture.base.economy
	wood :: 1
	tent := &economy.stocks[0]
	stock_add(tent, wood, 3)
	testing.expect(t, !stock_full(tent, wood))
	woodcutter := &economy.pool.walkers[0]
	carried, steps := false, 0
	for ; steps < 60 * 300 && !carried; steps += 1 {
		economy_step(economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.landscape)
		carried = woodcutter.task.role == .Gatherer && woodcutter.task.carry == wood && woodcutter.task.delivery == 1
	}
	testing.expect(t, carried)
	testing.expect(t, f64(steps) / 60 >= TASK_CARRY_OUT_AFTER_SECONDS - 5)
}

@(test)
a_workshop_carrier_fetches_the_input_the_house_has_least_of :: proc(t: ^testing.T) {
	// The joiner's house made to take stone and wood: with 9 stone and 1 wood
	// his carrier fetches wood, though stone has the lower good id; with wood
	// already on its way (1 + 9) he fetches stone (9 against 10).
	for wood_on_its_way in ([]bool{false, true}) {
		fixture: Economy_World_Fixture
		defer destroy_economy_world_fixture(&fixture)
		base := economy_world_mission_lines()
		lines := make([dynamic]Cif_Line)
		defer delete(lines)
		append(&lines, ..base[:])
		append(&lines, Cif_Line{kind = 2, text = "AddHouseStock 40 40 \"Stone\" 5"})
		testing.expect(t, build_economy_world(&fixture, lines[:], nil))
		economy := &fixture.base.economy
		stone :: 0
		wood :: 1
		joiner := 1
		stock := &economy.stocks[joiner]
		stock.incoming += {stone}
		stock.capacity[stone] = 20
		stock.capacity[wood] = 20
		stock_add(stock, stone, 9)
		stock_add(stock, wood, 1)
		if wood_on_its_way { stock.promised_in[wood] = 9 }
		carrier := &economy.pool.walkers[3]
		for step := 0; step < 60 * 30 && carrier.task.good < 0; step += 1 {
			economy_step(economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.landscape)
		}
		testing.expect_value(t, carrier.task.role, Walker_Role.Workshop_Carrier)
		testing.expect_value(t, carrier.task.good, wood_on_its_way ? stone : wood)
	}
}

@(test)
gathered_wood_reaches_the_store_and_becomes_tools :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	trees := [][2]int{{24, 18}, {16, 24}, {26, 22}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	session := &fixture.base.session
	houses := &fixture.base.jobs.houses
	testing.expect_value(t, len(economy.pool.walkers), 5)
	// Roles: the woodcutter gathers, the headquarters' carrier collects, the
	// joiner makes tools and his carrier supplies him; the woman does nothing.
	run_economy(&fixture, 1)
	roles := [5]Walker_Role{.Gatherer, .Storage_Carrier, .Producer, .Workshop_Carrier, .None}
	for role, i in roles { testing.expect_value(t, economy.pool.walkers[i].task.role, role) }
	// The trees cover their cells.
	testing.expect(t, walk_grid_blocked(&economy.grid, 24, 18))

	run_economy(&fixture, 600)
	wood :: 1
	tools :: 12
	// All three pines are felled and their six pieces gathered.
	testing.expect_value(t, economy.counts.gathered[wood], 6)
	for element in economy.resources.element { testing.expect_value(t, element, RESOURCE_REMOVED) }
	testing.expect(t, !walk_grid_blocked(&economy.grid, 24, 18))
	// Each piece brought home is one delivery of rate/10 tenths. The trainee's
	// fifth (JobEducationValue 20) earns his certificate, so the sixth is a
	// master's: 1.0 five times, then 1.1.
	testing.expect_value(t, economy.counts.deliveries, 6)
	testing.expect_value(t, economy.counts.produced[wood], 5 * 10 + 11)
	testing.expect_value(t, session.settlers[0].jobs.job, 7)
	testing.expect(t, economy.counts.certificates >= 1)
	// The headquarters' carrier brought the wood in; the joiner's carrier took
	// wood to him and his tools to the headquarters.
	testing.expect(t, economy.counts.stored[wood] > 0)
	testing.expect(t, economy.counts.supplied[wood] > 0)
	testing.expect(t, economy.counts.cycles > 0)
	testing.expect_value(t, economy.counts.produced[tools], economy.counts.cycles * 10)
	testing.expect(t, economy.counts.stored[tools] > 0)
	testing.expect_value(t, economy.counts.path_failures, 0)
	// Goods are conserved, in tenths: what was stocked or brought home is in a
	// house, in hand, or was used up by a cycle.
	total := 0
	for stock in economy.stocks { total += stock.tenths[wood] }
	for walker in economy.pool.walkers { if walker.task.carry == wood { total += 10 } }
	testing.expect_value(t, total + economy.counts.cycles * 10, 50 + economy.counts.produced[wood])
	_ = houses
}

// A known enemy next to one of the three pines: the woodcutter fells the other
// two and leaves that one standing (economy_near_enemy).
@(test)
gatherers_keep_clear_of_known_enemies :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	trees := [][2]int{{24, 18}, {16, 24}, {26, 22}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	run_economy(&fixture, 1)
	player := economy_workplace_player(economy, economy.pool.walkers[0].task.workplace)
	testing.expect(t, player >= 0)
	append(&economy.enemy_spots[player], Enemy_Spot{x = 24, y = 17, keep = 1})
	testing.expect(t, economy_near_enemy(economy, player, 24, 18))
	testing.expect(t, !economy_near_enemy(economy, player, 16, 24))
	testing.expect(t, !economy_near_enemy(economy, -1, 24, 18))
	run_economy(&fixture, 600)
	wood :: 1
	testing.expect_value(t, economy.counts.gathered[wood], 4)
	testing.expect(t, walk_grid_blocked(&economy.grid, 24, 18))
	testing.expect(t, !walk_grid_blocked(&economy.grid, 16, 24))
}

// Every stage of a fruit tree counts as one (resource_fruit_tree): the full
// tree is picked for food, the picked and the young ones grow into it. A pine
// does not.
@(test)
every_fruit_tree_stage_counts_as_a_fruit_tree :: proc(t: ^testing.T) {
	lines := [?]Cif_Line{
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"fruit tree small\""}, {kind = 2, text = "Mode 10"},
		{kind = 2, text = "AddNextLandscape 1 \"fruit tree medium\" 3"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"fruit tree medium\""}, {kind = 2, text = "Mode 10"},
		{kind = 2, text = "AddNextLandscape 1 \"fruit tree empty\" 2"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"fruit tree empty\""}, {kind = 2, text = "Mode 10"},
		{kind = 2, text = "AddNextLandscape 1 \"fruit tree bloom\" 3"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"fruit tree bloom\""}, {kind = 2, text = "Mode 10"},
		{kind = 2, text = "AddNextLandscape 1 \"fruit tree\" 3"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"fruit tree\""}, {kind = 2, text = "Mode 10"},
		{kind = 2, text = "AddNextLandscape 2 \"fruit tree empty\" 0"},
		{kind = 1, text = "LandscapeElement"}, {kind = 2, text = "Name \"pine\""}, {kind = 2, text = "Mode 10"},
	}
	data := make_cif_text_fixture(lines[:])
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
	for name in ([?]string{"fruit tree small", "fruit tree medium", "fruit tree empty", "fruit tree bloom", "fruit tree"}) {
		e, found := find_landscape(&set, name)
		testing.expectf(t, found && resource_fruit_tree(&field, e), "%s is a fruit tree", name)
	}
	pine, _ := find_landscape(&set, "pine")
	testing.expect(t, !resource_fruit_tree(&field, pine))
	testing.expect(t, !resource_fruit_tree(&field, -1))
}

// A woodcutter fells a fruit tree only within woodcutters.fruit_tree_steps of
// his player's buildings (the user's rule). The pines stand in for fruit trees
// here: with a building's cell beside the far one, the search passes over the
// pine next to the door for it. With the rule off, or for plain pines, it
// takes the nearer one; with no building near either, neither.
@(test)
a_woodcutter_spares_fruit_trees_far_from_his_buildings :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	trees := [][2]int{{26, 22}, {52, 20}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	field := &economy.resources
	task: Walker_Task
	for &u in task.unreachable { u = -1 }
	wood :: 1
	ground := Building_Ground{all = [][2]int{{60, 20}}}
	area := work_area_build(economy, 20, 22, 40)
	testing.expect_value(t, nearest_resource(economy, &task, wood, 20, 22, &area, pick = .Standing, spare = &ground), 0)
	pine := int(field.element[0])
	field.picks[pine] = GOOD_FOOD
	testing.expect(t, resource_fruit_tree(field, pine))
	testing.expect_value(t, nearest_resource(economy, &task, wood, 20, 22, &area, pick = .Standing, spare = &ground), 1)
	testing.expect_value(t, nearest_resource(economy, &task, wood, 20, 22, &area, pick = .Standing), 0)
	nothing: Building_Ground
	testing.expect_value(t, nearest_resource(economy, &task, wood, 20, 22, &area, pick = .Standing, spare = &nothing), -1)

	// A fruit farm's orchard (the user's rule): a fruit tree more than 5 and
	// at most 10 steps from a fruit farm stands unless it is within 5 of
	// another building that is no woodcutter's house. Along row 60 the steps
	// are the columns between.
	farm := Building_Ground{all = [][2]int{{30, 60}}, settled = [][2]int{{30, 60}}, orchards = [][2]int{{30, 60}}}
	testing.expect(t, !fruit_tree_spared(economy, &farm, 34, 60))
	testing.expect(t, fruit_tree_spared(economy, &farm, 37, 60))
	testing.expect(t, fruit_tree_spared(economy, &farm, 40, 60))
	testing.expect(t, fruit_tree_spared(economy, &farm, 41, 60))
	store := Building_Ground{all = [][2]int{{30, 60}, {44, 60}}, settled = [][2]int{{30, 60}, {44, 60}}, orchards = [][2]int{{30, 60}}}
	testing.expect(t, !fruit_tree_spared(economy, &store, 40, 60))
	testing.expect(t, fruit_tree_spared(economy, &store, 37, 60))
	woodcutter := Building_Ground{all = [][2]int{{30, 60}, {41, 60}}, settled = [][2]int{{30, 60}}, orchards = [][2]int{{30, 60}}}
	testing.expect(t, fruit_tree_spared(economy, &woodcutter, 38, 60))
	testing.expect(t, !fruit_tree_spared(economy, &woodcutter, 44, 60))
}

// A woodcutter's work area takes in the parts of his player's settlement it
// touches (woodcutters.settlement_steps, the user's rule): the cells within 5
// steps of a building's ground at (28, 22) meet his area of 5 steps round
// (20, 22), and those of one at (38, 22) meet them, so both join and the pine
// at (42, 22), 22 steps out, is his. The cells round one at (60, 60) do not
// meet, so they stay out; with no part touching, nothing joins.
@(test)
a_woodcutter_works_the_settlement_his_area_touches :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	trees := [][2]int{{42, 22}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	task: Walker_Task
	for &u in task.unreachable { u = -1 }
	wood :: 1
	area := work_area_build(economy, 20, 22, 5)
	testing.expect_value(t, nearest_resource(economy, &task, wood, 20, 22, &area, pick = .Standing), -1)
	testing.expect(t, !work_area_has(&area, 33, 22))
	work_area_join_zone(economy, &area, [][2]int{{28, 22}, {38, 22}, {60, 60}}, 5)
	testing.expect(t, work_area_has(&area, 33, 22))
	testing.expect(t, work_area_has(&area, 43, 22))
	testing.expect(t, !work_area_has(&area, 44, 22))
	testing.expect(t, !work_area_has(&area, 60, 60))
	testing.expect_value(t, nearest_resource(economy, &task, wood, 20, 22, &area, pick = .Standing), 0)
	apart := work_area_build(economy, 20, 22, 5)
	work_area_join_zone(economy, &apart, [][2]int{{60, 60}}, 5)
	testing.expect(t, apart.joined == nil)
	testing.expect(t, !work_area_has(&apart, 60, 60))
	// Woodcutters' houses make no zone (the user's rule): the woodworker's
	// tent at (20, 20) is left out, the joiner's tent and the headquarters
	// are not.
	houses := &fixture.base.jobs.houses
	session := &fixture.base.session
	testing.expect(t, house_type_gathers(economy, houses, session.workplaces[0].house, GOOD_WOOD))
	testing.expect(t, !house_type_gathers(economy, houses, session.workplaces[1].house, GOOD_WOOD))
	testing.expect(t, !house_type_gathers(economy, houses, session.workplaces[2].house, GOOD_WOOD))
	ground := player_building_ground(economy, session, houses, session.workplaces[0].player)
	testing.expect(t, len(ground.settled) > 0 && len(ground.settled) < len(ground.all))
	for c in ground.settled { testing.expect(t, cell_steps(c[0], c[1], 20, 20) > 3) }
	testing.expect_value(t, len(ground.orchards), 0)
}

@(test)
gatherers_carry_their_goods_to_storage_when_their_store_is_full :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [9]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "AddHouseStock 20 20 \"Wood\" 20"},
		{kind = 2, text = "SetCreature 0 50 20 22 1"},
		{kind = 2, text = "SetCreatureWork 20 22 20 20"},
		{kind = 2, text = "SetCreature 0 1 50 50 1"},
	}
	trees := [][2]int{{24, 18}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	run_economy(&fixture, 300)
	wood :: 1
	// No carrier: with his store full he takes wood to the headquarters himself,
	// one at a time, and gathers again once there is room.
	testing.expect(t, economy.counts.stored[wood] > 0)
	testing.expect_value(t, economy.counts.gathered[wood], 2)
	testing.expect_value(t, stock_units(&economy.stocks[0], wood) + stock_units(&economy.stocks[1], wood) + (economy.pool.walkers[0].task.carry == wood ? 1 : 0), 22)
}
