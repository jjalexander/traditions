package cultures

import "core:testing"

// Phase 3 orders (docs/AI.md "Player actions", docs/NEEDS.md "Families"):
// the family, rest and barracks commands on the economy world fixture.
//
// The world: the headquarters (food), a hut (Level 0: 1 family), a home
// (Level 3: 5 families), a barracks with stock rows for the spearman's kit,
// gold and beer, and a woodworker tent. Settlers: a woman (0) and a civilian
// man (1) by the hut, a spearman (2, WalkOn 256) by the headquarters, a
// homeless woman far away (3) and player 1's man (4).

@(private = "file")
family_world_lines :: proc() -> [14]Cif_Line {
	return [14]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetHouse 0 \"hut_house\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"home_house\" 30 20 1"},
		{kind = 2, text = "SetHouse 0 \"kit_barracks\" 50 50 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 40 1"},
		{kind = 2, text = "AddHouseStock 40 40 \"Food\" 250"},
		{kind = 2, text = "SetCreature 0 1 22 25 1"},
		{kind = 2, text = "SetCreature 0 0 26 25 1"},
		{kind = 2, text = "SetCreature 0 85 44 46 1"},
		{kind = 2, text = "SetCreature 0 1 78 78 1"},
		{kind = 2, text = "SetCreature 1 0 75 76 1"},
	}
}

@(private = "file")
family_place :: proc(session: ^Job_Session, x, y: int) -> int {
	for &place, w in session.workplaces { if place.x == x && place.y == y { return w } }
	return -1
}

// Steps the economy until `done` or `seconds` pass; true when done.
@(private = "file")
family_run_until :: proc(fixture: ^Economy_World_Fixture, seconds: int, done: proc(fixture: ^Economy_World_Fixture) -> bool) -> bool {
	for _ in 0 ..< seconds * 60 {
		if done(fixture) { return true }
		economy_step(&fixture.base.economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.landscape)
	}
	return done(fixture)
}

@(private = "file")
family_full_needs :: proc(entry: ^Job_Settler) {
	entry.needs.food = 10000
	entry.needs.sleep = 10000
}

@(test)
family_commands_refuse_as_the_windows_do :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := family_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	world := Player_World{session = session, economy = &fixture.base.economy}
	hut := family_place(session, 20, 20)
	home := family_place(session, 30, 20)
	barracks := family_place(session, 50, 50)
	tent := family_place(session, 20, 40)
	testing.expect(t, hut >= 0 && home >= 0 && barracks >= 0 && tent >= 0)
	woman, man, spearman, far_woman, stranger := 0, 1, 2, 3, 4
	testing.expect_value(t, dwelling_capacity(session, hut), 1)
	testing.expect_value(t, dwelling_capacity(session, home), 5)
	testing.expect_value(t, dwelling_capacity(session, tent), 0)
	check :: proc(world: ^Player_World, command: Player_Command) -> Command_Refusal { return player_command_check(world, 0, command) }
	// Homes: a dwelling with room; Detach only with a home.
	testing.expect_value(t, check(&world, Command_Assign_Home{settler = woman, home = tent}), Command_Refusal.Not_A_Dwelling)
	testing.expect_value(t, check(&world, Command_Assign_Home{settler = stranger, home = hut}), Command_Refusal.Not_Yours)
	testing.expect_value(t, check(&world, Command_Detach_Home{settler = woman}), Command_Refusal.No_Home)
	ok, reason := player_command_apply(&world, 0, Command_Assign_Home{settler = woman, home = hut})
	testing.expect(t, ok && reason == .None)
	testing.expect(t, session.settlers[woman].has_home && session.settlers[woman].home == hut)
	// The hut holds one family: the single man finds no room.
	testing.expect_value(t, check(&world, Command_Assign_Home{settler = man, home = hut}), Command_Refusal.No_Room)
	testing.expect_value(t, check(&world, Command_Assign_Home{settler = man, home = home}), Command_Refusal.None)
	// Look for spouse: no soldier, someone in reach.
	testing.expect_value(t, check(&world, Command_Search_Spouse{settler = spearman}), Command_Refusal.Is_Soldier)
	testing.expect_value(t, check(&world, Command_Search_Spouse{settler = far_woman}), Command_Refusal.Nobody_Found)
	testing.expect_value(t, check(&world, Command_Search_Spouse{settler = woman}), Command_Refusal.None)
	// Births: a married woman with a home and no child.
	testing.expect_value(t, check(&world, Command_Give_Birth{settler = woman, boy = true}), Command_Refusal.Not_Fertile)
	testing.expect_value(t, check(&world, Command_Give_Birth{settler = man, boy = true}), Command_Refusal.Not_Fertile)
	// Eat! and Sleep!: directly controlled types only, a passable cell.
	testing.expect_value(t, check(&world, Command_Eat{settler = woman, x = 22, y = 25}), Command_Refusal.Not_Controlled)
	testing.expect_value(t, check(&world, Command_Sleep{settler = man}), Command_Refusal.Not_Controlled)
	testing.expect_value(t, check(&world, Command_Eat{settler = spearman, x = -1, y = -1}), Command_Refusal.Cannot_Walk)
	testing.expect_value(t, check(&world, Command_Eat{settler = spearman, x = 44, y = 46}), Command_Refusal.None)
	testing.expect_value(t, check(&world, Command_Sleep{settler = stranger}), Command_Refusal.Not_Yours)
	// The barracks rows: a barracks, a recruit inside, a valid row.
	testing.expect_value(t, check(&world, Command_Barracks{settler = spearman, workplace = tent, option = 0}), Command_Refusal.Not_A_Barracks)
	testing.expect_value(t, check(&world, Command_Barracks{settler = spearman, workplace = barracks, option = 0}), Command_Refusal.Not_Inside)
	// Soldiers take Assign workplace only to a barracks.
	testing.expect_value(t, check(&world, Command_Assign_Workplace{settler = spearman, workplace = tent}), Command_Refusal.Takes_No_Workplace)
	testing.expect_value(t, check(&world, Command_Assign_Workplace{settler = spearman, workplace = barracks}), Command_Refusal.None)
	// A refused order changes nothing.
	before := session.settlers[man]
	ok, reason = player_command_apply(&world, 0, Command_Assign_Home{settler = man, home = hut})
	testing.expect(t, !ok && reason == .No_Room)
	testing.expect_value(t, session.settlers[man].has_home, before.has_home)
}

@(private = "file")
family_married :: proc(fixture: ^Economy_World_Fixture) -> bool { return fixture.base.session.settlers[0].has_partner }

@(private = "file")
family_born :: proc(fixture: ^Economy_World_Fixture) -> bool { return fixture.base.session.births[0] > 0 }

// The husband (settler 1) is on a food run for the birth.
@(private = "file")
family_husband_helps :: proc(fixture: ^Economy_World_Fixture) -> bool {
	economy := &fixture.base.economy
	w := economy.walker_of_settler[1]
	return w >= 0 && economy.pool.walkers[w].task.housework.for_birth
}

@(test)
family_birth_couple_sends_the_closer_one_for_the_last_unit :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := family_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	economy := &fixture.base.economy
	economy.needs.active = true
	hut := family_place(session, 20, 20)
	woman, man := 0, 1
	for s in ([]int{woman, man}) {
		session.settlers[s].home, session.settlers[s].has_home = hut, true
	}
	session.settlers[woman].partner, session.settlers[woman].has_partner = man, true
	session.settlers[man].partner, session.settlers[man].has_partner = woman, true
	session.settlers[woman].birth_order = BIRTH_ORDER_BOY
	// Three of the four units: one is missing.
	stock_add(&economy.stocks[hut], GOOD_FOOD, 3)
	testing.expect_value(t, birth_food_needed(economy, session, woman), 1)
	// He stands by the headquarters' food, she by the hut: he goes, she waits.
	hq := economy.doors[family_place(session, 40, 40)]
	he := &economy.pool.walkers[economy.walker_of_settler[man]]
	she := &economy.pool.walkers[economy.walker_of_settler[woman]]
	he.x, he.y = hq[0], hq[1]
	she.x, she.y = 21, 21
	testing.expect(t, birth_should_fetch(economy, session, man))
	testing.expect(t, !birth_should_fetch(economy, session, woman))
	// The other way round: she goes and he waits.
	he.x, he.y, she.x, she.y = she.x, she.y, he.x, he.y
	testing.expect(t, !birth_should_fetch(economy, session, man))
	testing.expect(t, birth_should_fetch(economy, session, woman))
	// Once he is on his run nothing is missing: she does not go too.
	he.x, he.y, she.x, she.y = hq[0], hq[1], 21, 21
	testing.expect(t, task_birth_help(economy, session, economy.walker_of_settler[man]))
	testing.expect_value(t, birth_food_needed(economy, session, woman), 0)
	testing.expect(t, !birth_should_fetch(economy, session, woman))
	// Two missing while he brings one: she goes too.
	stock_take(&economy.stocks[hut], GOOD_FOOD, 1)
	testing.expect_value(t, birth_food_needed(economy, session, woman), 1)
	testing.expect(t, birth_should_fetch(economy, session, woman))
}

// Look for spouse follows the target, both ways: while the target is inside
// a house the searcher heads for its door and keeps looking; once the target
// is out again they marry (research/needs/spouse_follow.md).
@(test)
family_spouse_search_follows_into_a_house_both_ways :: proc(t: ^testing.T) {
	for searcher in 0 ..< 2 {
		fixture: Economy_World_Fixture
		defer destroy_economy_world_fixture(&fixture)
		lines := family_world_lines()
		testing.expect(t, build_economy_world(&fixture, lines[:], {}))
		session := &fixture.base.session
		economy := &fixture.base.economy
		economy.needs.active = true
		world := Player_World{session = session, economy = economy}
		hut := family_place(session, 20, 20)
		for &entry in session.settlers { family_full_needs(&entry) }
		target := 1 - searcher
		ok, _ := player_command_apply(&world, 0, Command_Search_Spouse{settler = searcher})
		testing.expect(t, ok)
		me := &economy.pool.walkers[economy.walker_of_settler[searcher]]
		other := &economy.pool.walkers[economy.walker_of_settler[target]]
		walker_go_inside(other, hut)
		for _ in 0 ..< 120 { economy_step(economy, session, &fixture.base.jobs.houses, &fixture.landscape) }
		testing.expectf(t, me.task.need == .Search_Partner, "searcher %d gave up while the target was inside", searcher)
		door := economy.doors[hut]
		testing.expectf(t, me.task.need_cell == door, "searcher %d heads for %v, not the door %v", searcher, me.task.need_cell, door)
		testing.expect(t, !session.settlers[searcher].has_partner)
		walker_go_outside(other)
		testing.expectf(t, family_run_until(&fixture, 120, family_married), "searcher %d did not marry", searcher)
		testing.expect_value(t, session.settlers[searcher].partner, target)
	}
}

@(test)
family_marriage_home_move_and_birth :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := family_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	economy := &fixture.base.economy
	economy.needs.active = true
	world := Player_World{session = session, economy = economy}
	hut := family_place(session, 20, 20)
	home := family_place(session, 30, 20)
	woman, man := 0, 1
	for &entry in session.settlers { family_full_needs(&entry) }
	_, _ = player_command_apply(&world, 0, Command_Assign_Home{settler = woman, home = hut})
	_, _ = player_command_apply(&world, 0, Command_Assign_Home{settler = man, home = home})
	// Look for spouse: the man is frozen, she walks onto his cell, they marry.
	ok, reason := player_command_apply(&world, 0, Command_Search_Spouse{settler = woman})
	testing.expect(t, ok && reason == .None)
	man_walker := &economy.pool.walkers[economy.walker_of_settler[man]]
	testing.expect_value(t, man_walker.task.need, Need_Errand.Frozen)
	testing.expect_value(t, economy.pool.walkers[economy.walker_of_settler[woman]].task.need, Need_Errand.Search_Partner)
	testing.expect(t, family_run_until(&fixture, 60, family_married))
	testing.expect_value(t, session.settlers[woman].partner, man)
	testing.expect_value(t, session.settlers[man].partner, woman)
	testing.expect_value(t, session.marriages[0], 1)
	// Both had a home; he has no workplace, so they live in hers (the searcher's).
	testing.expect_value(t, session.settlers[man].home, hut)
	testing.expect_value(t, home_families(session, hut), 1)
	testing.expect_value(t, home_residents(session, home), 0)
	testing.expect_value(t, player_command_check(&world, 0, Command_Search_Spouse{settler = woman}), Command_Refusal.Married)
	// The birth: an empty pantry first (task 37), then home with the husband.
	testing.expect(t, family_fertile(session, woman))
	settlers_before := len(session.settlers)
	ok, reason = player_command_apply(&world, 0, Command_Give_Birth{settler = woman, boy = true})
	testing.expect(t, ok && reason == .None)
	testing.expect_value(t, session.settlers[woman].birth_order, BIRTH_ORDER_BOY)
	// The order is her husband's next order at once (birth_order_husband.md).
	testing.expect(t, session.settlers[man].birth_call)
	for &entry in session.settlers { family_full_needs(&entry) }
	// The pantry is empty, so he brings food too (both work to fulfil it).
	testing.expect(t, family_run_until(&fixture, 300, family_husband_helps))
	testing.expect(t, family_run_until(&fixture, 900, family_born))
	testing.expect_value(t, len(session.settlers), settlers_before + 1)
	baby := len(session.settlers) - 1
	entry := &session.settlers[baby]
	testing.expect_value(t, entry.jobs.job, JOB_BABY_BOY)
	testing.expect(t, entry.has_mother && entry.mother == woman)
	testing.expect(t, session.settlers[woman].has_child && session.settlers[woman].child == baby)
	testing.expect(t, entry.has_home && entry.home == hut)
	testing.expect_value(t, session.settlers[woman].birth_order, 0)
	testing.expect_value(t, entry.source, settlers_before)
	// Every per-settler array grew with him; he has needs and a walker.
	testing.expect_value(t, len(economy.walker_of_settler), len(session.settlers))
	testing.expect_value(t, len(economy.needs.charged_steps), len(session.settlers))
	testing.expect(t, economy.walker_of_settler[baby] >= 0)
	testing.expect(t, entry.needs.tracked)
	points := 0
	for c in Characteristic { points += entry.jobs.characteristics[c] }
	testing.expect(t, points > 0)
	// A mother with a child is not fertile; the baby joins her family.
	testing.expect_value(t, player_command_check(&world, 0, Command_Give_Birth{settler = woman, boy = false}), Command_Refusal.Not_Fertile)
	testing.expect_value(t, home_families(session, hut), 1)
	// The baby runs a few steps without trouble.
	run_economy(&fixture, 5)
	// Detach the home: the husband, wife and child leave together.
	ok, _ = player_command_apply(&world, 0, Command_Detach_Home{settler = man})
	testing.expect(t, ok)
	testing.expect(t, !session.settlers[man].has_home && !session.settlers[woman].has_home && !session.settlers[baby].has_home)
}

@(private = "file")
family_recruit_inside :: proc(fixture: ^Economy_World_Fixture) -> bool {
	return settler_in_barracks(&fixture.base.economy, 1, family_place(&fixture.base.session, 50, 50))
}

@(test)
family_barracks_kit_out :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := family_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	economy := &fixture.base.economy
	economy.needs.active = true
	world := Player_World{session = session, economy = economy}
	barracks := family_place(session, 50, 50)
	stock := &economy.stocks[barracks]
	stock_add(stock, GOOD_SPEAR, 1)
	stock_add(stock, GOOD_LEATHER_ARMOUR, 1)
	stock_add(stock, GOOD_GOLD, 2)
	stock_add(stock, GOOD_BEER, 1)
	man := 1
	for &entry in session.settlers { family_full_needs(&entry) }
	// Assign workplace on a barracks recruits him: Stay_in_barracks.
	ok, reason := player_command_apply(&world, 0, Command_Assign_Workplace{settler = man, workplace = barracks})
	testing.expect(t, ok && reason == .None)
	testing.expect_value(t, session.settlers[man].workplace, -1)
	testing.expect(t, family_run_until(&fixture, 120, family_recruit_inside))
	row :: proc(world: ^Player_World, settler, barracks: int, option: Barracks_Option) -> (bool, Command_Refusal) {
		return player_command_apply(world, 0, Command_Barracks{settler = settler, workplace = barracks, option = int(option)})
	}
	testing.expect_value(t, player_command_check(&world, 0, Command_Barracks{settler = man, workplace = barracks, option = 12}), Command_Refusal.Bad_Option)
	// The window offers a civilian the rank-I rows, not Release or rank II.
	_, reason = row(&world, man, barracks, .Release)
	testing.expect_value(t, reason, Command_Refusal.Not_Offered)
	_, reason = row(&world, man, barracks, .Spearman_2)
	testing.expect_value(t, reason, Command_Refusal.Not_Offered)
	// No bow or tunic in this barracks; without the spear, no spearman.
	_, reason = row(&world, man, barracks, .Archer_1)
	testing.expect_value(t, reason, Command_Refusal.Missing_Goods)
	stock_take(stock, GOOD_SPEAR, 1)
	_, reason = row(&world, man, barracks, .Spearman_1)
	testing.expect_value(t, reason, Command_Refusal.Missing_Goods)
	stock_add(stock, GOOD_SPEAR, 1)
	ok, _ = row(&world, man, barracks, .Spearman_1)
	testing.expect(t, ok)
	testing.expect_value(t, session.settlers[man].jobs.job, 85)
	testing.expect_value(t, stock_units(stock, GOOD_SPEAR), 0)
	testing.expect_value(t, stock_units(stock, GOOD_LEATHER_ARMOUR), 0)
	// Now a soldier: rank II for 2 gold; rank III's job is not in this book.
	_, reason = row(&world, man, barracks, .Spearman_1)
	testing.expect_value(t, reason, Command_Refusal.Not_Offered)
	ok, _ = row(&world, man, barracks, .Spearman_2)
	testing.expect(t, ok)
	testing.expect_value(t, session.settlers[man].jobs.job, 86)
	testing.expect_value(t, stock_units(stock, GOOD_GOLD), 0)
	_, reason = row(&world, man, barracks, .Spearman_3)
	testing.expect_value(t, reason, Command_Refusal.Bad_Option)
	// Beer: the bit and 200 units (slot 200); not offered again at 100 or more.
	ok, _ = row(&world, man, barracks, .Beer)
	testing.expect(t, ok)
	testing.expect(t, .Beer in session.settlers[man].needs.gear)
	testing.expect_value(t, session.settlers[man].needs.gear_slots[.Beer], economy.needs.config.beer_units)
	testing.expect_value(t, stock_units(stock, GOOD_BEER), 0)
	_, reason = row(&world, man, barracks, .Beer)
	testing.expect_value(t, reason, Command_Refusal.Not_Offered)
	// Release returns the rank-I kit and makes him a civilian.
	ok, _ = row(&world, man, barracks, .Release)
	testing.expect(t, ok)
	testing.expect_value(t, session.settlers[man].jobs.job, JOB_CIVILIAN)
	testing.expect_value(t, stock_units(stock, GOOD_SPEAR), 1)
	testing.expect_value(t, stock_units(stock, GOOD_LEATHER_ARMOUR), 1)
	// An Inuit recruit becomes his tribe's warrior, the escimo spearman (43),
	// not the Viking spearman; it has no Viking rank II, and Release, like the
	// original's (79-87 only), gives none of the kit back.
	session.tribes[0].tribe = TRIBE_INUIT
	ok, _ = row(&world, man, barracks, .Spearman_1)
	testing.expect(t, ok)
	testing.expect_value(t, session.settlers[man].jobs.job, 43)
	_, reason = row(&world, man, barracks, .Spearman_2)
	testing.expect_value(t, reason, Command_Refusal.Not_Offered)
	ok, _ = row(&world, man, barracks, .Release)
	testing.expect(t, ok)
	testing.expect_value(t, session.settlers[man].jobs.job, JOB_CIVILIAN)
	testing.expect_value(t, stock_units(stock, GOOD_SPEAR), 0)
	session.tribes[0].tribe = 0
	// Leave puts him out.
	ok, _ = row(&world, man, barracks, .Leave)
	testing.expect(t, ok)
	testing.expect(t, !family_recruit_inside(&fixture))
	_, reason = row(&world, man, barracks, .Leave)
	testing.expect_value(t, reason, Command_Refusal.Not_Inside)
}

// The tower: a headquarters (food), a defended tower with two archer places,
// a woodworker tent, three Archer I (0..2) and a spearman (3) of player 0.
@(private = "file")
tower_world_lines :: proc() -> [12]Cif_Line {
	return [12]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetHouse 0 \"tower_house\" 60 40 1"},
		{kind = 2, text = "SetHouse 0 \"war_tent\" 60 60 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 40 1"},
		{kind = 2, text = "AddHouseStock 40 40 \"Food\" 250"},
		{kind = 2, text = "SetCreature 0 79 50 44 1"},
		{kind = 2, text = "SetCreature 0 79 52 44 1"},
		{kind = 2, text = "SetCreature 0 79 54 44 1"},
		{kind = 2, text = "SetCreature 0 85 56 44 1"},
	}
}

// Any archer inside a store (the supply tent too), a tower or a headquarters
// shoots from it, whatever brought him in; not from a barracks, defended or
// not, nor from a workshop (the user's rule).
@(test)
archers_shoot_from_inside_stores_towers_and_headquarters :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := [?]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetHouse 0 \"tower_house\" 60 40 1"},
		{kind = 2, text = "SetHouse 0 \"war_tent\" 60 60 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 40 1"},
		{kind = 2, text = "SetHouse 0 \"stock_tent\" 20 60 1"},
	}
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	supply_tent := family_place(session, 20, 60)
	testing.expect(t, !house_is_defended(session, supply_tent))
	testing.expect(t, house_shelters_archers(session, supply_tent))
	testing.expect(t, house_shelters_archers(session, family_place(session, 40, 40)))
	testing.expect(t, house_shelters_archers(session, family_place(session, 60, 40)))
	testing.expect(t, !house_shelters_archers(session, family_place(session, 60, 60)))
	testing.expect(t, !house_shelters_archers(session, family_place(session, 20, 40)))
	testing.expect(t, !house_shelters_archers(session, -1))
}

@(private = "file")
tower_guard_inside :: proc(fixture: ^Economy_World_Fixture) -> bool {
	economy := &fixture.base.economy
	w := economy.walker_of_settler[0]
	walker := &economy.pool.walkers[w]
	return walker.hidden && walker.inside == family_place(&fixture.base.session, 60, 40) && walker.task.role == .Guard
}

@(private = "file")
tower_guard_out :: proc(fixture: ^Economy_World_Fixture) -> bool {
	economy := &fixture.base.economy
	return !economy.pool.walkers[economy.walker_of_settler[0]].hidden
}

@(test)
tower_stations_archers_only_while_it_has_room :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := tower_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	economy := &fixture.base.economy
	economy.needs.active = true
	for &entry in session.settlers { family_full_needs(&entry) }
	world := Player_World{session = session, economy = economy}
	tower := family_place(session, 60, 40)
	tent := family_place(session, 20, 40)
	headquarters := family_place(session, 40, 40)
	testing.expect(t, house_is_defended(session, tower))
	testing.expect(t, house_is_defended(session, headquarters))
	testing.expect(t, !house_is_defended(session, tent))
	check :: proc(world: ^Player_World, settler, workplace: int) -> Command_Refusal {
		return player_command_check(world, 0, Command_Assign_Workplace{settler = settler, workplace = workplace})
	}
	// A melee soldier is kept out of a defended house (SPEC 3.8).
	testing.expect_value(t, check(&world, 3, tower), Command_Refusal.Takes_No_Workplace)
	// A barracks that is defended too recruits an archer, as any barracks.
	war_tent := family_place(session, 60, 60)
	testing.expect(t, house_is_defended(session, war_tent) && house_is_barracks(session, war_tent))
	testing.expect(t, !command_stations(session, 2, war_tent))
	testing.expect(t, command_recruits(session, 2, war_tent))
	// An archer is stationed while the tower has a free place; the third finds it full.
	testing.expect_value(t, check(&world, 0, tent), Command_Refusal.Takes_No_Workplace)
	ok, reason := player_command_apply(&world, 0, Command_Assign_Workplace{settler = 0, workplace = tower})
	testing.expect(t, ok && reason == .None)
	testing.expect_value(t, session.settlers[0].workplace, tower)
	ok, reason = player_command_apply(&world, 0, Command_Assign_Workplace{settler = 1, workplace = tower})
	testing.expect(t, ok && reason == .None)
	testing.expect_value(t, check(&world, 2, tower), Command_Refusal.Full)
	// The Guard role walks him in, and he stays.
	testing.expect(t, family_run_until(&fixture, 120, tower_guard_inside))
	for _ in 0 ..< 10 * 60 { economy_step(&fixture.base.economy, session, &fixture.base.jobs.houses, &fixture.landscape) }
	testing.expect(t, tower_guard_inside(&fixture))
	// Hungry, he comes out at his next boundary.
	session.settlers[0].needs.food = economy.needs.config.eat_below - 1
	testing.expect(t, family_run_until(&fixture, 10, tower_guard_out))
	// Still hungry, he walks back in and guards one wait (Guard_House's scan
	// before its needs check) before he leaves again.
	session.settlers[0].needs.food = economy.needs.config.eat_below - 1
	testing.expect(t, family_run_until(&fixture, 10, tower_guard_inside))
	for _ in 0 ..< int(TASK_GUARD_SECONDS * 60) - 30 { economy_step(&fixture.base.economy, session, &fixture.base.jobs.houses, &fixture.landscape) }
	testing.expect(t, tower_guard_inside(&fixture))
	testing.expect(t, family_run_until(&fixture, 10, tower_guard_out))
	// Called out by Detach workplace: the place is free for the third archer.
	ok, reason = player_command_apply(&world, 0, Command_Detach_Workplace{settler = 1})
	testing.expect(t, ok && reason == .None)
	testing.expect_value(t, session.settlers[1].workplace, -1)
	testing.expect_value(t, check(&world, 2, tower), Command_Refusal.None)
}

@(private = "file")
family_soldier_ate :: proc(fixture: ^Economy_World_Fixture) -> bool { return fixture.base.session.settlers[2].needs.food > 1000 }

@(test)
family_eat_and_sleep_orders :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := family_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	session := &fixture.base.session
	economy := &fixture.base.economy
	economy.needs.active = true
	world := Player_World{session = session, economy = economy}
	spearman := 2
	for &entry in session.settlers { family_full_needs(&entry) }
	testing.expect(t, needs_profile(session, spearman).controlled)
	// Eat!: he walks to the cell, finds the headquarters' food and eats.
	session.settlers[spearman].needs.food = 1000
	ok, reason := player_command_apply(&world, 0, Command_Eat{settler = spearman, x = 44, y = 46})
	testing.expect(t, ok && reason == .None)
	walker := &economy.pool.walkers[economy.walker_of_settler[spearman]]
	testing.expect_value(t, walker.task.need, Need_Errand.Eat)
	testing.expect(t, family_run_until(&fixture, 120, family_soldier_ate))
	// Sleep!: the nap at once, whatever his sleep; not again while it runs.
	run_economy(&fixture, 10)
	session.settlers[spearman].needs.food = 10000
	ok, _ = player_command_apply(&world, 0, Command_Sleep{settler = spearman})
	testing.expect(t, ok)
	testing.expect_value(t, walker.task.need, Need_Errand.Sleep)
	testing.expect_value(t, player_command_check(&world, 0, Command_Sleep{settler = spearman}), Command_Refusal.Asleep)
}
