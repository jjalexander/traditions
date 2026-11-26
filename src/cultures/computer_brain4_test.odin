package cultures

import "core:testing"

// Brain v4 (computer_brain4.odin) on hand-built views: S4's trigger, its
// surplus test and its choice of man.

@(private = "file")
brain4_test_man :: proc(settler: int, trades: ..int) -> Player_Settler_View {
	s := Player_Settler_View{settler = settler, job = CIVILIAN_JOB, takes_workplace = true, takes_trade = true, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true}
	for j in trades { job_set_insert(&s.trades, j) }
	return s
}

@(test)
brain4_food_first_moves_a_surplus_worker_to_food :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	b4 := computer_player_brain4(0, 1)
	defer destroy_computer_player(&b4)
	m := (^Brain4_Memory)(b4.memory)
	testing.expect(t, (^Brain3_Memory)(m.inner.memory).keep_food_men)

	hunter := Player_House_View{workplace = 0, house = 1, name = "hunter_tent", kind = .Workshop, places = 3, workers = 1}
	job_set_insert(&hunter.jobs, 56)
	hunter.stock.outgoing = {GOOD_FOOD}
	wood := Player_House_View{workplace = 1, house = 2, name = "woodworker_tent", kind = .Workshop, places = 3, workers = 1, x = 5}
	job_set_insert(&wood.jobs, 50)
	wood.stock.outgoing = {GOOD_PELT}
	append(&view.houses, hunter, wood)

	// Twenty settlers, one food worker, no stock: food is short.
	for i in 0 ..< 20 { append(&view.settlers, Player_Settler_View{settler = 100 + i, workplace = -1}) }
	testing.expect(t, brain4_food_short(m, &view))
	view.goods[GOOD_FOOD] = BRAIN3_FOOD_STOCK_PER_HEAD * 20
	testing.expect(t, !brain4_food_short(m, &view))
	view.goods[GOOD_FOOD] = 0

	// The workshop gives a man only while the store holds a surplus of its output.
	testing.expect(t, !brain4_surplus_house(&view, &view.houses[1]))
	view.goods[GOOD_PELT] = BRAIN4_SURPLUS
	testing.expect(t, brain4_surplus_house(&view, &view.houses[1]))
	testing.expect(t, !brain4_surplus_house(&view, &view.houses[0]))

	// No free man: the woodworker with the hunter row on his list goes.
	worker := brain4_test_man(1, 50, 56)
	worker.job, worker.workplace, worker.slot = 50, 1, .Worker
	append(&view.settlers, worker)
	s, from_work := brain4_pick_man(m, &view, &view.houses[0])
	testing.expect(t, s != nil && s.settler == 1 && from_work)

	// A free man with the row comes first.
	append(&view.settlers, brain4_test_man(2, 56))
	s, from_work = brain4_pick_man(m, &view, &view.houses[0])
	testing.expect(t, s != nil && s.settler == 2 && !from_work)

	// S4 changes his trade, then assigns him once the trade has switched.
	testing.expect(t, brain4_feed(m, &view))
	testing.expect_value(t, m.fed_free, 1)

	// The ablation name turns S4 off.
	off, known := computer_player_make("brain4-s4", 0, 1)
	defer destroy_computer_player(&off)
	testing.expect(t, known && (^Brain4_Memory)(off.memory).off == {.S4})
}
