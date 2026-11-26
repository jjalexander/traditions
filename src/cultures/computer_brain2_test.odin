package cultures

import "core:testing"

// Brain v2 (computer_brain2.odin) on hand-built views: the food estimate, the
// births' look-ahead, the build limits and the school's need. The site search
// against a real map is in construction_test.odin
// (brain2_site_search_uses_the_preview_check).

@(private = "file")
job_set_remove :: proc(set: ^Job_Set, job: int) {
	set.bits[job / 64] &~= u64(1) << uint(job % 64)
}

@(private = "file")
brain2_food_house :: proc(workplace, workers: int) -> Player_House_View {
	h := Player_House_View{workplace = workplace, kind = .Workshop, workers = workers, places = 1}
	h.stock.outgoing = {GOOD_FOOD}
	job_set_insert(&h.jobs, 13)
	return h
}

@(private = "file")
brain2_fisher_row :: proc() -> Player_Menu_House {
	row := Player_Menu_House{house = 7, kind = .Workshop, places = 1, outgoing = {GOOD_FOOD}}
	job_set_insert(&row.jobs, 13)
	job_set_insert(&row.jobs, 54)
	row.needed = {3, 0, 0, 1, 0}
	return row
}

@(private = "file")
brain2_man :: proc(settler: int) -> Player_Settler_View {
	s := Player_Settler_View{settler = settler, job = 55, takes_workplace = true, takes_trade = true, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true}
	job_set_insert(&s.trades, 54)
	job_set_insert(&s.trades, 55)
	return s
}

@(test)
brain2_food_estimate_and_birth_look_ahead :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	for i in 0 ..< 20 { append(&view.settlers, brain2_man(i)) }
	append(&view.houses, brain2_food_house(0, 1), brain2_food_house(1, 0))
	// A house that makes no food counts for nothing.
	append(&view.houses, Player_House_View{workplace = 2, kind = .Workshop, workers = 1, places = 1})
	append(&view.menu, brain2_fisher_row())
	append(&view.sites, Player_Site_View{workplace = 3, house = 7})
	// One staffed producer; planned: the staffed, the empty and the site.
	testing.expect_value(t, brain2_food_capacity(&view), BRAIN2_FED_PER_PRODUCER)
	testing.expect_value(t, brain2_planned_capacity(&view), 3 * BRAIN2_FED_PER_PRODUCER)
	// 15 feeds fewer than 20 + the newborn: no birth, whatever the stock.
	view.goods[GOOD_FOOD] = 500
	testing.expect(t, !brain2_birth_allowed(&view))
	// Both staffed: 30 covers 21.
	view.houses[1].workers = 1
	testing.expect(t, brain2_birth_allowed(&view))
	// Births already ordered count: 20 + 10 + 1 > 30.
	for i in 0 ..< 10 { view.settlers[i].birth_order = 4 }
	testing.expect(t, !brain2_birth_allowed(&view))
	view.settlers[0].birth_order = 0
	testing.expect(t, brain2_birth_allowed(&view))
}

@(test)
brain2_build_limits_materials_staff_and_sites :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	ai := computer_player_brain2(0, 1)
	defer destroy_computer_player(&ai)
	m := (^Brain2_Memory)(ai.memory)
	append(&view.menu, brain2_fisher_row())
	row := &view.menu[0]
	// Three builders and a free man who can learn the fisher trade.
	for i in 0 ..< 3 { append(&view.settlers, brain2_man(i)) }
	man := brain2_man(3)
	man.job = 0
	append(&view.settlers, man)
	view.goods[1], view.goods[4] = 3, 1
	testing.expect(t, brain2_affordable(&view, row))
	testing.expect(t, brain2_staffable(m, &view, row))
	// A standing site still owed a wood takes it from the budget.
	// (Sites of a type off the menu: they count for materials, not for food.)
	site := Player_Site_View{workplace = 5, house = 99}
	site.needed = {3, 0, 0, 1, 0}
	site.delivered = {1, 0, 0, 1, 0}
	site.used = {1, 0, 0, 0, 0}
	append(&view.sites, site)
	testing.expect(t, !brain2_affordable(&view, row))
	view.goods[1] = 4
	testing.expect(t, brain2_affordable(&view, row))
	// No free man has the trade on his list: not staffable. The reserved
	// builders (two of the three) do not count; the third has lost the row.
	job_set_remove(&view.settlers[3].trades, 54)
	job_set_remove(&view.settlers[2].trades, 54)
	brain2_think(m, &view)
	testing.expect_value(t, len(brain2_staffing(m).reserved), BRAIN2_BUILDERS)
	testing.expect(t, !brain2_staffable(m, &view, row))
	job_set_insert(&view.settlers[3].trades, 54)
	testing.expect(t, brain2_staffable(m, &view, row))
	// Two sites: the build pass places nothing and searches nothing.
	append(&view.sites, Player_Site_View{workplace = 6, house = 99})
	view.goods[1] = 20
	m.next_build = 0
	view.seconds = 10
	for order in brain2_think(m, &view) {
		_, placed := order.(Command_Place_Site)
		testing.expect(t, !placed)
	}
	testing.expect_value(t, len(m.retry), 0)
	// One site: it searches; this view has no map, so no anchor passes the
	// preview, and the type waits BRAIN2_SITE_RETRY before the next search.
	pop(&view.sites)
	m.next_build = 0
	for order in brain2_think(m, &view) {
		_, placed := order.(Command_Place_Site)
		testing.expect(t, !placed)
	}
	testing.expect_value(t, len(m.retry), 1)
	testing.expect_value(t, m.sites_placed, 0)
	// A site and fewer builders than wanted is not the case here; with only
	// one builder left, a free man with the builder row is given it.
	view.settlers[1].job, view.settlers[2].job = 0, 0
	orders := brain2_think(m, &view)
	made := false
	for order in orders {
		if c, ok := order.(Command_Change_Trade); ok && c.job == JOB_BUILDER_ROW { made = true }
	}
	testing.expect(t, made)
}

@(test)
brain2_school_is_needed_only_for_a_course_nobody_can_take :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	joiner := Player_House_View{workplace = 0, kind = .Workshop, places = 1}
	job_set_insert(&joiner.jobs, 59)
	append(&view.houses, joiner)
	man := brain2_man(0)
	append(&view.settlers, man)
	// Nobody can learn the joiner trade at all: no school.
	testing.expect(t, !brain2_school_needed(&view))
	// He could study it: a school is needed.
	job_set_insert(&view.settlers[0].courses, 59)
	testing.expect(t, brain2_school_needed(&view))
	// It is on his list already: brain v0 changes his trade; no school.
	job_set_insert(&view.settlers[0].trades, 59)
	testing.expect(t, !brain2_school_needed(&view))
	// A staffed workshop needs nobody.
	job_set_remove(&view.settlers[0].trades, 59)
	view.houses[0].workers = 1
	testing.expect(t, !brain2_school_needed(&view))
	// The kit test for a barracks: beer, or a weapon with an armour.
	testing.expect(t, !brain2_kit_in_stock(&view))
	view.goods[GOOD_BOW] = 1
	testing.expect(t, !brain2_kit_in_stock(&view))
	view.goods[GOOD_LEATHER_ARMOUR] = 1
	testing.expect(t, brain2_kit_in_stock(&view))
}
