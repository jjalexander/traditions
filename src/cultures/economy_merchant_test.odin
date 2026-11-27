package cultures

import "core:testing"

@(private = "file")
merchant_store :: proc() -> House_Stock {
	stock: House_Stock
	store_make(&stock)
	return stock
}

@(test)
merchant_fills_the_cart_by_the_largest_shortfall :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	food :: 2
	clay :: 3
	here := merchant_store()
	there := merchant_store()
	stock_add(&here, stone, 20)
	stock_add(&here, wood, 20)
	stock_add(&here, food, 20)
	// Shortfalls at the other post: wood 4, food 4 (demand), clay 9 (none here).
	there.required[wood] = 4
	there.demand[food] = 6
	stock_add(&there, food, 2)
	there.required[clay] = 9
	m := merchant_empty()
	m.posts = {0, 1}
	testing.expect_value(t, merchant_load(&m, &here, &there, 1), 8)
	// One unit at a time to the largest shortfall, ties to the lowest good id:
	// wood, food, wood, food, ... a mixed cart.
	testing.expect_value(t, m.cart[0], wood)
	testing.expect_value(t, m.cart[1], food)
	testing.expect_value(t, m.cart[2], wood)
	testing.expect_value(t, m.cart[3], food)
	testing.expect_value(t, m.cart[8], -1)
	for slot in 0 ..< 8 { testing.expect_value(t, m.tag[slot], 1) }
	testing.expect_value(t, stock_units(&here, wood), 16)
	testing.expect_value(t, stock_units(&here, food), 16)
	testing.expect_value(t, stock_units(&here, stone), 20)
	// A second load counts what the cart already holds for that post.
	testing.expect_value(t, merchant_load(&m, &here, &there, 1), 0)
}

@(test)
merchant_leaves_the_minimum_behind :: proc(t: ^testing.T) {
	wood :: 1
	here := merchant_store()
	there := merchant_store()
	stock_add(&here, wood, 10)
	here.minimum[wood] = 7
	there.required[wood] = 50
	m := merchant_empty()
	m.posts = {0, 1}
	testing.expect_value(t, merchant_load(&m, &here, &there, 1), 3)
	testing.expect_value(t, stock_units(&here, wood), 7)
	// Goods promised to a carrier are not his either.
	here.minimum[wood] = 0
	here.promised_out[wood] = 6
	testing.expect_value(t, merchant_load(&m, &here, &there, 1), 1)
	testing.expect_value(t, stock_units(&here, wood), 6)
}

@(test)
merchant_fills_the_whole_cart_for_a_store_with_no_limit :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	food :: 2
	here := merchant_store()
	there := merchant_store()
	stock_add(&here, wood, 50)
	stock_add(&here, food, 50)
	stock_add(&there, stone, 5000)
	there.required[wood] = 30
	there.required[food] = 30
	m := merchant_empty()
	m.posts = {0, 1}
	// The other post holds 5000 stone, yet all 10 slots load.
	testing.expect_value(t, merchant_load(&m, &here, &there, 1), 10)
	testing.expect_value(t, merchant_cart_used(&m), 10)
}

@(test)
merchant_unloads_everything_for_the_post :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	m := merchant_empty()
	m.posts = {0, 1}
	for slot in 0 ..< 6 { m.cart[slot] = wood; m.tag[slot] = 1 }
	m.cart[6] = stone
	m.tag[6] = 0
	there := merchant_store()
	stock_add(&there, stone, 6000)
	// All 6 wood go in; the stone for the other post stays in the cart.
	testing.expect_value(t, merchant_unload(&m, &there, 1), 6)
	testing.expect_value(t, stock_units(&there, wood), 6)
	testing.expect_value(t, merchant_cart_used(&m), 1)
	testing.expect_value(t, m.cart[6], stone)
}

@(test)
merchant_posts_are_own_stores :: proc(t: ^testing.T) {
	lines := storage_world_lines()
	fixture, ok := build_economy_fixture(lines[:])
	defer destroy_economy_fixture(fixture)
	testing.expect(t, ok)
	economy := &fixture.economy
	session := &fixture.session
	merchant := len(session.settlers) - 1
	testing.expect_value(t, session.settlers[merchant].jobs.job, JOB_MERCHANT)
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 0, 0), Merchant_Post_Result.Assigned)
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 1, 0), Merchant_Post_Result.Already_A_Post)
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 2, 1), Merchant_Post_Result.Bad_Slot)
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 1, 99), Merchant_Post_Result.Not_A_Store)
	session.workplaces[2].player = 1
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 1, 2), Merchant_Post_Result.Not_Own)
	session.workplaces[2].player = 0
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 1, 1), Merchant_Post_Result.Assigned)
	testing.expect_value(t, economy_merchant_posts(economy, merchant), [2]int{0, 1})
	// The ring: Clear for a set post, Assign otherwise (row D).
	commands, count := settler_ring_commands(session, merchant, economy_merchant_posts(economy, merchant))
	// Then the home and spouse rows (H, K) of a single man.
	testing.expect_value(t, count, 6)
	testing.expect_value(t, commands[0], Ring_Command.Go_To)
	testing.expect_value(t, commands[1], Ring_Command.Clear_First_Post)
	testing.expect_value(t, commands[2], Ring_Command.Clear_Second_Post)
	testing.expect_value(t, commands[3], Ring_Command.Change_Profession)
	testing.expect_value(t, commands[4], Ring_Command.Assign_Home)
	testing.expect_value(t, commands[5], Ring_Command.Search_Spouse)
	testing.expect(t, economy_merchant_clear_post(economy, merchant, 1))
	testing.expect(t, !economy_merchant_clear_post(economy, merchant, 1))
	commands, count = settler_ring_commands(session, merchant, economy_merchant_posts(economy, merchant))
	testing.expect_value(t, commands[2], Ring_Command.Assign_Second_Post)
	// Someone who is not a merchant takes no posts and sees no post commands.
	session.settlers[merchant].jobs.job = 60
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 0, 2), Merchant_Post_Result.Not_A_Merchant)
	_, count = settler_ring_commands(session, merchant, economy_merchant_posts(economy, merchant))
	testing.expect_value(t, count, 5)
	session.settlers[merchant].jobs.job = JOB_MERCHANT
	// A fallen house leaves every merchant's posts.
	economy_merchants_forget_post(economy, 0)
	testing.expect_value(t, economy_merchant_posts(economy, merchant), [2]int{MERCHANT_NO_POST, MERCHANT_NO_POST})
}

@(test)
merchant_shuttles_between_his_posts :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := storage_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	economy := &fixture.base.economy
	session := &fixture.base.session
	merchant := len(session.settlers) - 1
	walker := economy.walker_of_settler[merchant]
	wood :: 1
	food :: 2
	// Without both posts he has no work.
	run_economy(&fixture, 1)
	testing.expect_value(t, economy.pool.walkers[walker].task.role, Walker_Role.None)
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 0, 0), Merchant_Post_Result.Assigned)
	testing.expect_value(t, economy_merchant_assign_post(economy, session, merchant, 1, 1), Merchant_Post_Result.Assigned)
	// The headquarters wants 25 wood and 3 food; the tent keeps 30 wood.
	hq := &economy.stocks[1]
	tent := &economy.stocks[0]
	hq.required[wood] = 25
	hq.demand[food] = 3
	tent.minimum[wood] = 30
	run_economy(&fixture, 1)
	testing.expect_value(t, economy.pool.walkers[walker].task.role, Walker_Role.Merchant)
	run_economy(&fixture, 300)
	// Wood: 10 there + 70 above the tent's minimum = 80 >= 25, so he stops at 25.
	testing.expect_value(t, stock_units(hq, wood), 25)
	testing.expect_value(t, stock_units(tent, wood), 85)
	// Food: the demand decays while he works, so he brought what was wanted
	// then, at most 3.
	testing.expect(t, stock_units(hq, food) >= 1 && stock_units(hq, food) <= 3)
	testing.expect_value(t, stock_units(tent, food) + stock_units(hq, food), 150)
	m := &economy.merchants[merchant]
	testing.expect(t, m.visits >= 4)
	testing.expect_value(t, economy.counts.merchant_visits, m.visits)
	testing.expect_value(t, economy.counts.path_failures, 0)
	// Nothing more is wanted: he shuttles with an empty cart.
	testing.expect_value(t, merchant_cart_used(m), 0)
	before := m.visits
	run_economy(&fixture, 60)
	testing.expect(t, m.visits > before)
	testing.expect_value(t, stock_units(hq, wood), 25)
	// Each visit is experience (JobEducationValue 1).
	testing.expect_value(t, session.settlers[merchant].jobs.experience, m.visits % 100)
	// A post's house falls: he stops.
	economy_destroy_house(economy, session, &fixture.base.jobs.houses, &fixture.landscape, 1)
	run_economy(&fixture, 1)
	testing.expect_value(t, economy.pool.walkers[walker].task.role, Walker_Role.None)
}
