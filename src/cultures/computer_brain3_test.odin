package cultures

import "core:testing"

// Brain v3 (computer_brain3.odin) on hand-built views: the unlock path, the
// idle men's workshop, the barracks kit and F1's margin.

@(private = "file")
brain3_row :: proc(house: int, name: string, jobs: ..int) -> Player_Menu_House {
	row := Player_Menu_House{house = house, name = name, kind = .Workshop, places = 3}
	for j in jobs { job_set_insert(&row.jobs, j) }
	row.needed = {3, 0, 0, 1, 0}
	return row
}

@(private = "file")
brain3_test_man :: proc(settler: int, trades: ..int) -> Player_Settler_View {
	s := Player_Settler_View{settler = settler, job = CIVILIAN_JOB, takes_workplace = true, takes_trade = true, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true}
	for j in trades { job_set_insert(&s.trades, j) }
	return s
}

@(test)
brain3_unlock_path_follows_the_chart :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.unlocks, Player_Unlock{job = 7, house = "joiner_tent"}, Player_Unlock{job = 12, house = "shoemaker_house"})
	append(&view.menu, brain3_row(1, "woodworker_tent", 7, 50), brain3_row(2, "hunter_tent", 12, 56))
	// No woodcutter master and no woodworker tent: build the tent to train one.
	row, path := brain3_next_unlock(&view)
	testing.expect(t, row != nil && row.name == "woodworker_tent")
	testing.expect_value(t, path, "joiner_tent")
	// With a woodworker tent standing, the joiner waits for its master; the
	// next goal (shoemaker) wants a hunter's tent.
	append(&view.houses, Player_House_View{workplace = 0, house = 1, name = "woodworker_tent", kind = .Workshop, places = 3})
	job_set_insert(&view.houses[0].jobs, 7)
	job_set_insert(&view.houses[0].jobs, 50)
	row, path = brain3_next_unlock(&view)
	testing.expect(t, row != nil && row.name == "hunter_tent")
	testing.expect_value(t, path, "shoemaker_house")
	// The master opened the joiner's tent: the window offers it, build it.
	job_set_insert(&view.mastered, 7)
	append(&view.menu, brain3_row(3, "joiner_tent", 16, 59))
	row, path = brain3_next_unlock(&view)
	testing.expect(t, row != nil && row.name == "joiner_tent")
	testing.expect_value(t, brain3_unlock_job(&view, "shoemaker_house"), 12)
	testing.expect_value(t, brain3_unlocks_gained(&view), 1)
}

@(test)
brain3_idle_men_get_a_staffable_supplied_workshop :: proc(t: ^testing.T) {
	m: Brain3_Memory
	view: Player_View
	defer destroy_player_view(&view)
	wood, clay := CONSTRUCTION_SLOT_GOODS[0], CONSTRUCTION_SLOT_GOODS[2]
	view.goods[wood] = 20
	view.goods[GOOD_PELT] = 20
	// A potter needs clay nobody has or makes; a woodworker needs nothing.
	potter := brain3_row(1, "potter_x", 66)
	potter.incoming = {clay}
	append(&view.menu, potter, brain3_row(2, "woodworker_tent", 7, 50), brain3_row(3, "farmer_tent", 15, 58))
	for i in 0 ..< 4 { append(&view.settlers, brain3_test_man(i, 50, 58, 66)) }
	// Two woodworker tents stand, full: the farmer's tent has the fewest copies.
	for w in 0 ..< 2 {
		h := Player_House_View{workplace = w, house = 2, name = "woodworker_tent", kind = .Workshop, places = 1, workers = 1}
		job_set_insert(&h.jobs, 50)
		append(&view.houses, h)
	}
	testing.expect_value(t, brain3_idle_without_place(&view), 4)
	row := brain3_workshop_choice(&m, &view)
	testing.expect(t, row != nil && row.name == "farmer_tent")
	// Nobody can take the farmer's trade: the woodworker tent it is.
	for &s in view.settlers { s.trades = {}; job_set_insert(&s.trades, 50); job_set_insert(&s.trades, 66) }
	row = brain3_workshop_choice(&m, &view)
	testing.expect(t, row != nil && row.name == "woodworker_tent")
	// Clay in stock makes the potter's row supplied (none built yet: chosen).
	view.goods[clay] = 5
	row = brain3_workshop_choice(&m, &view)
	testing.expect(t, row != nil && row.name == "potter_x")
	// An open place a free man can take: he is not idle without a place.
	view.houses[0].places = 3
	testing.expect_value(t, brain3_idle_without_place(&view), 0)
	// Trade choice: his own trade at once, else a list row.
	s := brain3_test_man(9, 50)
	job, now := brain3_trade_for(&s, view.houses[0].jobs)
	testing.expect(t, job == 50 && !now)
	s.job = 50
	job, now = brain3_trade_for(&s, view.houses[0].jobs)
	testing.expect(t, job == 50 && now)
}

@(test)
brain3_barracks_kit_trigger :: proc(t: ^testing.T) {
	stock: House_Stock
	_, ok := brain3_kit_option(&stock)
	testing.expect(t, !ok)
	// A bow alone is no kit; with a tunic it arms an archer.
	stock.tenths[GOOD_BOW] = 10
	_, ok = brain3_kit_option(&stock)
	testing.expect(t, !ok)
	stock.tenths[GOOD_TUNIC] = 10
	option, ok2 := brain3_kit_option(&stock)
	testing.expect(t, ok2 && option == .Archer_1)
	// A sword and an iron armour come first.
	stock.tenths[GOOD_SWORD] = 10
	stock.tenths[GOOD_IRON_ARMOUR] = 10
	option, ok2 = brain3_kit_option(&stock)
	testing.expect(t, ok2 && option == .Swordsman_1)
	// The barracks trigger: a house that makes beer.
	view: Player_View
	defer destroy_player_view(&view)
	testing.expect(t, !brain3_makes_kit(&view))
	brewery := Player_House_View{workplace = 0, kind = .Workshop}
	brewery.stock.outgoing = {GOOD_BEER}
	append(&view.houses, brewery)
	testing.expect(t, brain3_makes_kit(&view))
}

@(test)
brain3_barracks_gets_a_carrier_and_arms_only_recruits :: proc(t: ^testing.T) {
	m := new(Brain3_Memory)
	m.off = {.P1, .W1, .T3}
	defer { delete(m.pending); delete(m.orders); free(m) }
	view: Player_View
	defer destroy_player_view(&view)
	barracks := Player_House_View{workplace = 4, kind = .Barracks, places = 5}
	job_set_insert(&barracks.jobs, 60) // carrier trainee
	append(&view.houses, barracks)
	append(&view.settlers, brain3_test_man(0, 60))
	// No kit made or held: the starting barracks stays without a carrier.
	orders := brain3_think(m, &view)
	testing.expect_value(t, len(orders), 0)
	// A spearmaker of his makes spears: the free man with the carrier row is
	// made the barracks' carrier.
	spears := Player_House_View{workplace = 6, kind = .Workshop, places = 1, workers = 1}
	spears.stock.outgoing = {GOOD_SPEAR}
	append(&view.houses, spears)
	m.next_staff = 0
	orders = brain3_think(m, &view)
	testing.expect_value(t, len(orders), 1)
	if len(orders) == 1 {
		c, ok := orders[0].(Command_Change_Trade)
		testing.expect(t, ok && c.settler == 0 && c.job == 60)
	}
	testing.expect_value(t, m.barracks_carriers, 1)
	// Staffed and stocked with a spearman's kit: the recruit inside is armed,
	// the carrier (his workplace is the barracks) is not.
	clear(&m.pending)
	m.next_staff = 0
	view.houses[0].workers = 1
	view.houses[0].stock.tenths[GOOD_SPEAR] = 10
	view.houses[0].stock.tenths[GOOD_LEATHER_ARMOUR] = 10
	view.settlers[0].job = 60
	view.settlers[0].workplace = 4
	view.settlers[0].in_house = 4
	recruit := brain3_test_man(1)
	recruit.in_house = 4
	append(&view.settlers, recruit)
	orders = brain3_think(m, &view)
	testing.expect_value(t, len(orders), 1)
	if len(orders) == 1 {
		c, ok := orders[0].(Command_Barracks)
		testing.expect(t, ok && c.settler == 1 && c.option == int(Barracks_Option.Spearman_1))
	}
}

@(test)
brain3_fill_places_leaves_food_men_to_f1 :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	hunter := brain3_row(1, "hunter_tent", 12, 56)
	hunter.outgoing = {GOOD_FOOD}
	append(&view.menu, hunter, brain3_row(2, "woodworker_tent", 7, 50))
	tent := Player_House_View{workplace = 0, house = 2, name = "woodworker_tent", kind = .Workshop, places = 3, workers = 1}
	job_set_insert(&tent.jobs, 50)
	food := Player_House_View{workplace = 1, house = 1, name = "hunter_tent", kind = .Workshop, places = 3, workers = 1}
	job_set_insert(&food.jobs, 56)
	food.stock.outgoing = {GOOD_FOOD}
	// A man with the hunter row on his list is F1's; one without is not.
	hunterman := brain3_test_man(0, 50, 56)
	woodman := brain3_test_man(1, 50)
	testing.expect(t, brain3_food_trade(&view, &hunterman))
	testing.expect(t, !brain3_food_trade(&view, &woodman))
	// While F1 wants food, the woodworker tent never takes a food man.
	testing.expect(t, !brain3_w1_may_take(&view, &hunterman, &tent, true, 10))
	testing.expect(t, brain3_w1_may_take(&view, &woodman, &tent, true, 0))
	// Without a food need, it takes one only above the reserve.
	testing.expect(t, !brain3_w1_may_take(&view, &hunterman, &tent, false, BRAIN3_FOOD_RESERVE))
	testing.expect(t, brain3_w1_may_take(&view, &hunterman, &tent, false, BRAIN3_FOOD_RESERVE + 1))
	// A food house takes him at any time.
	testing.expect(t, brain3_w1_may_take(&view, &hunterman, &food, true, 0))
	// An ablation switch (brain3-f1) turns F1' off in the inner brain v2.
	b3 := computer_player_brain3(0, 1, {.F1})
	defer destroy_computer_player(&b3)
	testing.expect(t, !(^Brain2_Memory)((^Brain3_Memory)(b3.memory).inner.memory).margin_counts_births)
	off, known := computer_player_make("brain3-w1-p1", 0, 1)
	defer destroy_computer_player(&off)
	testing.expect(t, known && (^Brain3_Memory)(off.memory).off == {.W1, .P1})
	_, unknown := computer_player_make("brain3-zz", 0, 1)
	testing.expect(t, !unknown)
}

@(test)
brain3_food_margin_counts_ordered_births :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	for i in 0 ..< 25 { append(&view.settlers, brain3_test_man(i)) }
	for i in 0 ..< 3 { view.settlers[i].birth_order = 5 }
	// Brain v2's target: the population plus the margin.
	testing.expect_value(t, brain2_food_target(&view, false), 25 + BRAIN2_FOOD_MARGIN)
	// Brain v3's: the ordered births too, so two producers (30) no longer
	// satisfy F1 while B1 wants 25 + 3 + 1.
	testing.expect_value(t, brain2_food_target(&view, true), 25 + 3 + BRAIN2_FOOD_MARGIN)
	// Brain v3 turns the fix on in its brain v2; brain v2 alone keeps it off.
	b3 := computer_player_brain3(0, 1)
	defer destroy_computer_player(&b3)
	inner := (^Brain2_Memory)((^Brain3_Memory)(b3.memory).inner.memory)
	testing.expect(t, inner.margin_counts_births)
	b2 := computer_player_brain2(0, 1)
	defer destroy_computer_player(&b2)
	testing.expect(t, !(^Brain2_Memory)(b2.memory).margin_counts_births)
}

@(test)
brain3_births_use_a_softer_food_bar :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	for i in 0 ..< 10 {
		s := brain3_test_man(i)
		s.needs[.Food] = BRAIN1_FOOD_BAR - 10 // a working tribe's bar
		append(&view.settlers, s)
	}
	view.goods[GOOD_FOOD] = 20
	// Brain v1's F3 b fails on the bar; B3 keeps only the stock test.
	testing.expect(t, !brain1_food_healthy(&view))
	testing.expect(t, brain1_food_healthy(&view, true))
	// A hungry tribe (below B3's softer bar) has no births either.
	for &s in view.settlers { s.needs[.Food] = BRAIN3_BIRTH_FOOD_BAR - 5 }
	testing.expect(t, !brain1_food_healthy(&view, true))
	for &s in view.settlers { s.needs[.Food] = BRAIN1_FOOD_BAR - 10 }
	view.goods[GOOD_FOOD] = 5
	testing.expect(t, !brain1_food_healthy(&view, true))
	// Only brain v3 sets it; the ablation brain3-b3 and brain v2 do not.
	inner1 :: proc(p: ^Computer_Player) -> ^Brain1_Memory {
		b3 := (^Brain3_Memory)(p.memory)
		return (^Brain1_Memory)((^Brain2_Memory)(b3.inner.memory).inner.memory)
	}
	b3 := computer_player_brain3(0, 1)
	defer destroy_computer_player(&b3)
	testing.expect(t, inner1(&b3).births_ignore_bar)
	off, known := computer_player_make("brain3-b3", 0, 1)
	defer destroy_computer_player(&off)
	testing.expect(t, known && !inner1(&off).births_ignore_bar)
	b2 := computer_player_brain2(0, 1)
	defer destroy_computer_player(&b2)
	testing.expect(t, !(^Brain1_Memory)((^Brain2_Memory)(b2.memory).inner.memory).births_ignore_bar)
}

@(test)
brain3_unstaffable_goal_is_passed_over_and_a_sole_master_may_leave :: proc(t: ^testing.T) {
	m: Brain3_Memory
	view: Player_View
	defer destroy_player_view(&view)
	view.goods[CONSTRUCTION_SLOT_GOODS[0]] = 20
	view.goods[GOOD_PELT] = 20
	append(&view.unlocks, Player_Unlock{job = 7, house = "joiner_tent"}, Player_Unlock{job = 12, house = "shoemaker_house"})
	append(&view.menu, brain3_row(1, "joiner_tent", 16), brain3_row(2, "shoemaker_house", 18))
	// A free man can be a shoemaker; nobody can be a joiner.
	append(&view.settlers, brain3_test_man(0, 18))
	row, _ := brain3_next_unlock(&view)
	testing.expect(t, row != nil && row.name == "joiner_tent")
	row, _ = brain3_next_unlock(&view, &m)
	testing.expect(t, row != nil && row.name == "shoemaker_house")
	// The woodcutter master works alone in his tent: he may leave it only
	// when a free man can take his place there.
	tent := Player_House_View{workplace = 5, house = 3, name = "woodworker_tent", kind = .Workshop, places = 3, workers = 1}
	job_set_insert(&tent.jobs, 7)
	testing.expect(t, !brain3_may_leave(&m, &view, &tent, 9))
	append(&view.settlers, brain3_test_man(1, 7))
	testing.expect(t, brain3_may_leave(&m, &view, &tent, 9))
	testing.expect(t, !brain3_may_leave(&m, &view, &tent, 1)) // not himself
	tent.workers = 2
	testing.expect(t, brain3_may_leave(&m, &view, &tent, 1))
}

@(test)
brain3_unstaffable_unlocked_house_wants_a_certificate :: proc(t: ^testing.T) {
	m: Brain3_Memory
	view: Player_View
	defer destroy_player_view(&view)
	// The leather workshop (tanner 30) is unlocked by the shoemaker master
	// (16), whom the tribe has; the only man with tanner on his list works
	// alone in the shoemaker's house.
	append(&view.unlocks, Player_Unlock{job = 16, house = "coatcutter_house"})
	append(&view.menu, brain3_row(1, "coatcutter_house", 30))
	job_set_insert(&view.mastered, 16)
	shop := Player_House_View{workplace = 3, house = 2, name = "shoemaker_house", kind = .Workshop, places = 1, workers = 1}
	job_set_insert(&shop.jobs, 16)
	job_set_insert(&shop.jobs, 31)
	append(&view.houses, shop)
	master := brain3_test_man(0, 30)
	master.job = 16
	master.workplace = 3
	append(&view.settlers, master)
	testing.expect_value(t, brain3_certificate_wanted(&view, &m), 16)
	// A free man who can study the shoemaker's course is enrolled in it.
	student := brain3_test_man(1)
	job_set_insert(&student.courses, 31)
	append(&view.settlers, student)
	testing.expect_value(t, brain3_course_for(&view, &student, 16), 31)
	// Once a free man has tanner on his list, nothing is wanted.
	append(&view.settlers, brain3_test_man(2, 30))
	testing.expect_value(t, brain3_certificate_wanted(&view, &m), -1)
}

@(test)
brain3_failed_site_search_is_retried_later :: proc(t: ^testing.T) {
	m: Brain3_Memory
	defer delete(m.retry)
	view: Player_View
	defer destroy_player_view(&view)
	view.seconds = 100
	append(&m.retry, Brain2_Retry{house = 4, until = 100 + BRAIN2_SITE_RETRY})
	testing.expect(t, brain3_retrying(&m, &view, 4))
	testing.expect(t, !brain3_retrying(&m, &view, 5))
	view.seconds = 100 + BRAIN2_SITE_RETRY
	testing.expect(t, !brain3_retrying(&m, &view, 4))
	testing.expect_value(t, len(m.retry), 0)
}

@(test)
brain3_live_capacity_drops_dead_ground :: proc(t: ^testing.T) {
	m: Brain3_Memory
	defer delete(m.ground)
	view: Player_View
	defer destroy_player_view(&view)
	for w in 0 ..< 3 {
		tent := Player_House_View{workplace = w, kind = .Workshop, places = 3, workers = 3}
		tent.stock.outgoing = {GOOD_FOOD}
		append(&view.houses, tent)
	}
	view.seconds = 1000
	// Tent 0 showed game just now, tent 1 a while ago (inside the memory),
	// tent 2 not for longer than BRAIN3_GROUND_MEMORY: only tent 2 is dead.
	append(&m.ground, Brain3_Ground{workplace = 0, seen = 1000}, Brain3_Ground{workplace = 1, seen = 1000 - BRAIN3_GROUND_MEMORY + 10}, Brain3_Ground{workplace = 2, seen = 1000 - BRAIN3_GROUND_MEMORY - 10})
	testing.expect(t, !brain3_ground_dead(&m, &view, 0))
	testing.expect(t, !brain3_ground_dead(&m, &view, 1))
	testing.expect(t, brain3_ground_dead(&m, &view, 2))
	testing.expect(t, !brain3_ground_dead(&m, &view, 9)) // never looked at: not dead
	testing.expect_value(t, brain3_live_capacity(&m, &view), 2 * BRAIN2_FED_PER_PRODUCER)
	testing.expect_value(t, brain2_planned_capacity(&view), 3 * BRAIN2_FED_PER_PRODUCER)
}

@(test)
brain3_wide_search_keeps_off_hostile_ground :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.foreign_houses, Player_Foreign_House{workplace = 1, player = 2, x = 100, y = 100, hostile = true})
	append(&view.foreign_houses, Player_Foreign_House{workplace = 2, player = 3, x = 10, y = 10, hostile = false})
	testing.expect(t, brain3_near_hostile(&view, 100 + BRAIN3_HOSTILE_KEEP, 100))
	testing.expect(t, !brain3_near_hostile(&view, 100 + BRAIN3_HOSTILE_KEEP + 1, 100))
	testing.expect(t, !brain3_near_hostile(&view, 10, 10)) // a friendly house
	append(&view.others, Player_Foreign_Settler{settler = 5, player = 2, x = 50, y = 50, class = .Soldier, hostile = true})
	append(&view.others, Player_Foreign_Settler{settler = 6, player = 2, x = 200, y = 200, class = .Man, hostile = true})
	testing.expect(t, brain3_near_hostile(&view, 55, 50))
	testing.expect(t, !brain3_near_hostile(&view, 200, 200)) // a civilian is no threat
}

@(test)
brain3_defence_picks_the_nearest_hostile_soldier_near_home :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.houses, Player_House_View{workplace = 0, x = 100, y = 100})
	testing.expect_value(t, brain3_intruder(&view, 100, 100), -1)
	// A hostile soldier beyond the range, a hostile civilian and a friendly
	// soldier near home are no intruders.
	append(&view.others, Player_Foreign_Settler{settler = 7, player = 2, x = 100 + BRAIN3_DEFEND_RANGE + 1, y = 100, class = .Soldier, hostile = true})
	append(&view.others, Player_Foreign_Settler{settler = 8, player = 2, x = 105, y = 100, class = .Man, hostile = true})
	append(&view.others, Player_Foreign_Settler{settler = 9, player = 3, x = 104, y = 100, class = .Soldier, hostile = false})
	testing.expect_value(t, brain3_intruder(&view, 100, 100), -1)
	append(&view.others, Player_Foreign_Settler{settler = 10, player = 2, x = 100 + BRAIN3_DEFEND_RANGE, y = 100, class = .Soldier, hostile = true})
	append(&view.others, Player_Foreign_Settler{settler = 11, player = 2, x = 100, y = 90, class = .Soldier, hostile = true})
	testing.expect_value(t, brain3_intruder(&view, 100, 100), 11)
	testing.expect_value(t, brain3_intruder(&view, 118, 100), 10)
}

@(test)
brain3_bread_chain_trigger_and_order :: proc(t: ^testing.T) {
	m: Brain3_Memory
	defer delete(m.ground)
	defer delete(m.orders)
	defer delete(m.retry)
	view: Player_View
	defer destroy_player_view(&view)
	for i in 0 ..< BRAIN3_BREAD_POPULATION - 1 { append(&view.settlers, brain3_test_man(i)) }
	tent := Player_House_View{workplace = 0, kind = .Workshop, places = 3, workers = 1}
	tent.stock.outgoing = {GOOD_FOOD}
	append(&view.houses, tent)
	view.seconds = 1000
	append(&m.ground, Brain3_Ground{workplace = 0, seen = 1000})
	testing.expect(t, !brain3_bread_wanted(&m, &view))
	// A tent whose ground is dead starts the chain, as does the 40th settler.
	m.ground[0].seen = 1000 - BRAIN3_GROUND_MEMORY - 1
	testing.expect(t, brain3_bread_wanted(&m, &view))
	m.ground[0].seen = 1000
	append(&view.settlers, brain3_test_man(BRAIN3_BREAD_POPULATION))
	testing.expect(t, brain3_bread_wanted(&m, &view))
	// He has the farmer's tent; the mill is not in his build window yet, so
	// the chain waits (nothing placed, the well and bakery not tried).
	append(&view.houses, Player_House_View{workplace = 1, name = "farmer_tent", kind = .Workshop})
	append(&view.menu, Player_Menu_House{house = 5, name = "fountain_tent", kind = .Other})
	testing.expect(t, !brain3_bread(&m, &view))
	testing.expect_value(t, len(m.orders), 0)
}

@(test)
brain3_food_stock_guard_trigger :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	for i in 0 ..< 10 { append(&view.settlers, brain3_test_man(i)) }
	view.goods[GOOD_FOOD] = BRAIN3_FOOD_STOCK_PER_HEAD * 10
	testing.expect(t, !brain3_food_stock_low(&view))
	view.goods[GOOD_FOOD] -= 1
	testing.expect(t, brain3_food_stock_low(&view))
	// Not while a food house waits for staff: that one comes first.
	tent := Player_House_View{workplace = 0, kind = .Workshop, places = 3}
	tent.stock.outgoing = {GOOD_FOOD}
	append(&view.houses, tent)
	testing.expect(t, !brain3_food_stock_low(&view))
}

// A built house's reference cell lies inside its footprint, and on the maps
// its six neighbours do too, so a working area flooded from there holds 7
// cells. G1 looks from the door and still sees the game (f_010 seed 1:
// computer-built huntsman's tents went dead while their doors saw game [O:
// autoplay]).
@(test)
brain3_ground_check_sees_game_from_the_door_of_a_covered_house :: proc(t: ^testing.T) {
	f: Trades_Fixture
	defer destroy_trades_fixture(&f)
	lines := trades_mission("hunter_tent", 56)
	spawns := []Animal_Spawn{{job = 180, x = 25, y = 25, count = 1, source = 7}}
	testing.expect(t, build_trades_fixture(&f, lines[:], Trades_Setup{size = 50, water = 6, food = 4, spawns = spawns}))
	economy := &f.economy
	// The fixture's door is the reference cell; a real one lies outside the
	// footprint, here two steps out of the covered ring.
	place := &f.session.workplaces[0]
	nx, ny := hex_step(place.x, place.y, 1)
	dx, dy := hex_step(nx, ny, 1)
	economy.doors[0] = {dx, dy}
	walk_grid_cover(&economy.grid, place.x, place.y, true)
	for direction in 0 ..< 6 {
		cx, cy := hex_step(place.x, place.y, direction)
		walk_grid_cover(&economy.grid, cx, cy, true)
	}
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, &f.session, economy, &f.jobs.houses, nil, nil)
	if !testing.expect_value(t, len(view.houses), 1) { return }
	h := &view.houses[0]
	// The fixture's mission offers no build window; the huntsman's row tells
	// G1 the house lives on game.
	row := Player_Menu_House{house = h.house, name = "hunter_tent", kind = .Workshop, places = 3}
	job_set_insert(&row.jobs, 56)
	append(&view.menu, row)
	// From the reference cell nothing is in reach; from the door the rabbit is.
	testing.expect(t, !player_view_resource_near(&view, .Game, h.x, h.y, BRAIN2_GAME_RANGE))
	testing.expect(t, player_view_resource_near(&view, .Game, dx, dy, BRAIN2_GAME_RANGE))
	brain := computer_player_brain3(0, 1)
	defer destroy_computer_player(&brain)
	m := (^Brain3_Memory)(brain.memory)
	// The first look only records the house; a look one ground-memory later
	// sees the game again, so the ground is alive.
	view.seconds = 100
	brain3_update_ground(m, &view)
	if !testing.expect_value(t, len(m.ground), 1) { return }
	later := 100 + f64(BRAIN3_GROUND_MEMORY) + 50
	view.seconds = later
	brain3_update_ground(m, &view)
	testing.expect_value(t, m.ground[0].seen, later)
	testing.expect(t, !brain3_ground_dead(m, &view, h.workplace))
}
