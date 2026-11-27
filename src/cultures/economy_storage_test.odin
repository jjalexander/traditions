package cultures

import "core:testing"

ECONOMY_TEST_SHIPPED :: #load("../../config/economy.yaml", string)

@(private = "file")
test_store :: proc(total: int) -> House_Stock {
	stock: House_Stock
	store_set_total(&stock, total)
	return stock
}

// The game's default: a store takes any amount, past the old total and past
// the 0xffff tenths a workshop row saturates at; the player's limits still
// hold, the first - caps a good at what is there, and a limit raised to 1000
// clears.
@(test)
storage_unlimited_store_takes_any_amount :: proc(t: ^testing.T) {
	wood :: 1
	food :: 2
	testing.expect(t, economy_default_config().unlimited_storage)
	s: House_Stock
	store_set_total(&s, 200, true)
	testing.expect(t, s.unlimited)
	testing.expect_value(t, stock_add(&s, wood, 10000), 10000)
	testing.expect_value(t, stock_add(&s, food, 5000), 5000)
	testing.expect_value(t, stock_units(&s, wood), 10000)
	testing.expect(t, !stock_full(&s, wood))
	testing.expect(t, store_has_room(&s, food, 1_000_000))
	testing.expect(t, store_command(&s, .Limit_Down, food, 1))
	testing.expect_value(t, store_limit(&s, food), 5000)
	testing.expect(t, stock_full(&s, food))
	store_command(&s, .Limit_Down, food, 10)
	testing.expect_value(t, store_limit(&s, food), 4990)
	store_set_limit(&s, food, 995)
	store_command(&s, .Limit_Up, food, 1)
	testing.expect_value(t, store_limit(&s, food), 996)
	store_command(&s, .Limit_Up, food, 10)
	testing.expect(t, food not_in s.limited)
	testing.expect(t, !stock_full(&s, food))
	// The config key switches it off again.
	reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	config := load_economy_config("storage:\n  unlimited: false\n", &reader)
	testing.expect_value(t, len(reader.warnings), 0)
	testing.expect(t, !config.unlimited_storage)
}

@(test)
storage_shares_one_room_between_all_goods :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	food :: 2
	s := test_store(100)
	testing.expect(t, s.storage)
	// Every good may use any free room; together they stop at the total.
	testing.expect_value(t, stock_add(&s, wood, 60), 60)
	testing.expect_value(t, stock_add(&s, stone, 50), 40)
	testing.expect_value(t, store_used(&s), 100)
	testing.expect(t, !store_has_room(&s, food, 1))
	testing.expect(t, stock_full(&s, food))
	testing.expect_value(t, stock_room(&s, food), 0)
	testing.expect_value(t, stock_take(&s, stone, 10), 10)
	testing.expect(t, store_has_room(&s, food, 10))
	testing.expect(t, !store_has_room(&s, food, 11))
	// Room promised to carriers on their way counts against every good.
	s.promised_in[food] = 3
	testing.expect_value(t, stock_room(&s, stone), 7)
	testing.expect_value(t, stock_room(&s, food), 7)
	// has_room and the add clamp do not count promises (R1, R2).
	testing.expect(t, store_has_room(&s, stone, 10))
	s.promised_in[food] = 0
	// Cadaver is never stored; a good past the store's types neither.
	testing.expect_value(t, stock_add(&s, 27, 1), 0)
	testing.expect_value(t, stock_add(&s, 99, 1), 0)
}

@(test)
storage_per_good_limits_cap_a_good_below_the_total :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	s := test_store(100)
	// No limit of its own by default: the total.
	testing.expect_value(t, store_limit(&s, wood), 100)
	testing.expect(t, wood not_in s.limited)
	store_set_limit(&s, wood, 30)
	testing.expect_value(t, store_limit(&s, wood), 30)
	testing.expect_value(t, stock_add(&s, wood, 50), 30)
	testing.expect(t, stock_full(&s, wood))
	testing.expect(t, !stock_full(&s, stone))
	// has_room needs both: count + n <= limit and total + n <= total.
	testing.expect(t, !store_has_room(&s, wood, 1))
	testing.expect_value(t, stock_add(&s, stone, 80), 70)
	store_set_limit(&s, wood, 50)
	testing.expect_value(t, store_room(&s, wood, false), 0)
	testing.expect_value(t, stock_take(&s, stone, 5), 5)
	testing.expect_value(t, store_room(&s, wood, false), 5)
	// A limit at the total or above is no limit of its own.
	store_set_limit(&s, wood, 100)
	testing.expect(t, wood not_in s.limited)
	store_set_limit(&s, wood, -5)
	testing.expect_value(t, store_limit(&s, wood), 0)
}

@(test)
storage_limit_lowered_below_the_stock_destroys_nothing :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	s := test_store(100)
	testing.expect_value(t, stock_add(&s, wood, 60), 60)
	store_set_limit(&s, wood, 20)
	// The 60 stay; no more comes in until the stock falls below 20.
	testing.expect_value(t, stock_units(&s, wood), 60)
	testing.expect_value(t, stock_add(&s, wood, 1), 0)
	testing.expect(t, stock_full(&s, wood))
	testing.expect_value(t, stock_room(&s, wood), 0)
	// Other goods still use the shared room.
	testing.expect_value(t, stock_add(&s, stone, 10), 10)
	// Taking works as always; below the limit it takes goods again.
	testing.expect_value(t, stock_take(&s, wood, 45), 45)
	testing.expect_value(t, stock_add(&s, wood, 10), 5)
	testing.expect_value(t, stock_units(&s, wood), 20)
}

@(test)
storage_window_commands_step_by_one_or_ten :: proc(t: ^testing.T) {
	wood :: 1
	s := test_store(200)
	testing.expect_value(t, store_step(false), 1)
	testing.expect_value(t, store_step(true), 10)
	// + on a good without a limit changes nothing; - sets one below the total.
	testing.expect(t, !store_command(&s, .Limit_Up, wood, 1))
	testing.expect(t, store_command(&s, .Limit_Down, wood, 1))
	testing.expect_value(t, store_limit(&s, wood), 199)
	testing.expect(t, store_command(&s, .Limit_Down, wood, 10))
	testing.expect_value(t, store_limit(&s, wood), 189)
	testing.expect(t, store_command(&s, .Limit_Up, wood, 10))
	testing.expect_value(t, store_limit(&s, wood), 199)
	// Raised to the total, the limit is cleared again.
	testing.expect(t, store_command(&s, .Limit_Up, wood, 10))
	testing.expect(t, wood not_in s.limited)
	// required and minimum: 0..255, no relation to the room (0x45d6ce).
	testing.expect(t, store_command(&s, .Required_Up, wood, 10))
	testing.expect(t, store_command(&s, .Required_Down, wood, 1))
	testing.expect_value(t, s.required[wood], 9)
	for _ in 0 ..< 30 { store_command(&s, .Required_Up, wood, 10) }
	testing.expect_value(t, s.required[wood], 255)
	testing.expect(t, !store_command(&s, .Minimum_Down, wood, 1))
	testing.expect(t, store_command(&s, .Minimum_Up, wood, 1))
	testing.expect_value(t, s.minimum[wood], 1)
	testing.expect_value(t, store_need(&s, wood), 255)
	// Not a store, or a good it does not take: nothing.
	workshop: House_Stock
	testing.expect(t, !store_command(&workshop, .Required_Up, wood, 1))
	testing.expect(t, !store_command(&s, .Required_Up, 27, 1))
}

@(test)
storage_window_buttons_apply_to_the_selected_good :: proc(t: ^testing.T) {
	s := test_store(200)
	rows := []int{0, 1, 2, 3}
	window := House_Window{house = 0}
	origin := [2]f32{100, 50}
	at :: proc(origin: [2]f32, x, y: int, shift := false) -> Game_Pointer {
		return Game_Pointer{position = {origin[0] + f32(x), origin[1] + f32(y)}, left_pressed = true, left_down = true, shift = shift}
	}
	list := STORAGE_LIST
	// A click on the third row selects its good.
	testing.expect(t, storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, list.x + 30, list.y + 2 * INGAME_ROW + 5)))
	testing.expect_value(t, window.good, 2)
	centre :: proc(command: Store_Command) -> (int, int) {
		b := STORAGE_BUTTONS[command]
		return b.x + b.w / 2, b.y + b.h / 2
	}
	x, y := centre(.Limit_Down)
	testing.expect(t, storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, x, y)))
	testing.expect_value(t, store_limit(&s, 2), 199)
	testing.expect(t, storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, x, y, true)))
	testing.expect_value(t, store_limit(&s, 2), 189)
	x, y = centre(.Required_Up)
	storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, x, y, true))
	testing.expect_value(t, s.required[2], 10)
	x, y = centre(.Minimum_Up)
	storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, x, y))
	testing.expect_value(t, s.minimum[2], 1)
	x, y = centre(.Minimum_Down)
	storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, x, y))
	testing.expect_value(t, s.minimum[2], 0)
	// Other goods are untouched; a click elsewhere is not the storage's.
	testing.expect_value(t, s.required[1], 0)
	testing.expect(t, !storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, 200, 20)))
	// The buttons sit between the list and the people box, inside the window.
	for button in STORAGE_BUTTONS {
		testing.expect(t, button.y >= list.y + list.h && button.y + button.h <= HOUSE_PANELS[.Storage].people[1])
		testing.expect(t, button.x + button.w <= HOUSE_PANELS[.Storage].width)
	}
}

@(test)
storage_demand_rises_on_failed_searches_and_decays :: proc(t: ^testing.T) {
	wood :: 1
	food :: 2
	s := test_store(100)
	for _ in 0 ..< 25 { store_demand_bump(&s, wood) }
	testing.expect_value(t, s.demand[wood], STORE_DEMAND_MAX)
	store_demand_bump(&s, food)
	store_demand_bump(&s, food)
	store_demand_bump(&s, food)
	// Items required: by descending demand, max(1, demand / 4) marks; a required
	// amount alone raises none.
	s.required[0] = 50
	goods, marks, count := store_items_required(&s)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, goods[0], wood)
	testing.expect_value(t, marks[0], 5)
	testing.expect_value(t, goods[1], food)
	testing.expect_value(t, marks[1], 1)
	store_demand_decay(&s)
	testing.expect_value(t, s.demand[wood], 19)
	testing.expect_value(t, s.demand[food], 2)
	for _ in 0 ..< 5 { store_demand_decay(&s) }
	testing.expect_value(t, s.demand[food], 0)
	// need = max(demand, required).
	testing.expect_value(t, store_need(&s, wood), 14)
	testing.expect_value(t, store_need(&s, 0), 50)
	testing.expect(t, abs(STORE_DEMAND_DECAY_SECONDS - 29.88) < 1e-9)
}

storage_world_lines :: proc() -> [10]Cif_Line {
	return [10]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetHouse 0 \"stock_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"headquarter_house\" 40 40 1"},
		{kind = 2, text = "SetHouse 0 \"stock_tent\" 70 70 1"},
		{kind = 2, text = "AddHouseStock 20 20 \"Food\" 150"},
		{kind = 2, text = "AddHouseStock 20 20 \"Wood\" 100"},
		{kind = 2, text = "AddHouseStock 40 40 \"Wood\" 10"},
		{kind = 2, text = "SetCreature 0 72 30 30 1"},
	}
}

@(test)
storage_script_stock_fills_the_shared_room_in_order :: proc(t: ^testing.T) {
	lines := storage_world_lines()
	fixture, ok := build_economy_fixture(lines[:])
	defer destroy_economy_fixture(fixture)
	testing.expect(t, ok)
	economy := &fixture.economy
	tent := &economy.stocks[0]
	testing.expect_value(t, tent.total, 200)
	testing.expect_value(t, stock_units(tent, 2), 150)
	// Wood comes second and gets the 50 left.
	testing.expect_value(t, stock_units(tent, 1), 50)
	testing.expect_value(t, economy.report.clamped, 1)
	testing.expect_value(t, economy.stocks[1].total, 400)
}

@(test)
storage_demand_from_searches_and_the_clock :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := storage_world_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], {}))
	economy := &fixture.base.economy
	session := &fixture.base.session
	oil :: 21
	wood :: 1
	// A failed search for oil within reach of the first two stores raises
	// their demand; the far store is out of reach.
	testing.expect_value(t, nearest_supply_within(economy, session, 0, oil, -1, 30, 30, 20), -1)
	testing.expect_value(t, economy.stocks[0].demand[oil], 1)
	testing.expect_value(t, economy.stocks[1].demand[oil], 1)
	testing.expect_value(t, economy.stocks[2].demand[oil], 0)
	// A search that finds the good raises nothing; a store holding it is not
	// bumped even when the search fails elsewhere.
	testing.expect(t, nearest_supply_within(economy, session, 0, wood, -1, 30, 30, 20) >= 0)
	testing.expect_value(t, economy.stocks[0].demand[wood], 0)
	economy_demand_failed_search(economy, session, 0, wood, 30, 30, 200)
	testing.expect_value(t, economy.stocks[0].demand[wood], 0)
	testing.expect_value(t, economy.stocks[2].demand[wood], 1)
	// Another player's search does not touch these stores.
	economy_demand_failed_search(economy, session, 1, oil, 30, 30, 200)
	testing.expect_value(t, economy.stocks[2].demand[oil], 0)
	// Every 360 ticks (29.88 s) each demand falls by one.
	for _ in 0 ..< 29 * 60 { economy_step(economy, session, &fixture.base.jobs.houses, &fixture.landscape) }
	testing.expect_value(t, economy.stocks[0].demand[oil], 1)
	for _ in 0 ..< 60 { economy_step(economy, session, &fixture.base.jobs.houses, &fixture.landscape) }
	testing.expect_value(t, economy.stocks[0].demand[oil], 0)
}

@(test)
storage_limit_lowered_under_a_carrier_on_his_way_loses_no_good :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	trees := [][2]int{{24, 18}, {16, 24}, {26, 22}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	wood :: 1
	hq := &economy.stocks[2]
	carrier := &economy.pool.walkers[1]
	// Wait for the headquarters' carrier to bring wood in, then close the store
	// to wood while he walks.
	caught := false
	for _ in 0 ..< 600 * 60 {
		economy_step(economy, &fixture.base.session, &fixture.base.jobs.houses, &fixture.landscape)
		if carrier.task.role == .Storage_Carrier && carrier.task.phase == .To_Delivery && carrier.task.carry == wood {
			store_set_limit(hq, wood, 0)
			caught = true
			break
		}
	}
	testing.expect(t, caught)
	run_economy(&fixture, 300)
	// He still holds it (no store takes wood), and nothing was lost.
	testing.expect_value(t, carrier.task.carry, wood)
	total := 0
	for stock in economy.stocks { total += stock.tenths[wood] }
	for walker in economy.pool.walkers { if walker.task.carry == wood { total += 10 } }
	testing.expect_value(t, total + economy.counts.cycles * 10, 50 + economy.counts.produced[wood])
	// Room again: he puts it away.
	store_set_limit(hq, wood, 1000)
	run_economy(&fixture, 30)
	testing.expect(t, carrier.task.carry != wood || carrier.task.phase == .To_Delivery || carrier.task.phase == .To_Source)
}

@(test)
storage_config_keys_and_reload :: proc(t: ^testing.T) {
	// The shipped file is the built-in values.
	{
		reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
		defer destroy_config_reader(&reader)
		config := load_economy_config(ECONOMY_TEST_SHIPPED, &reader)
		testing.expect_value(t, len(reader.warnings), 0)
		testing.expect_value(t, config, economy_default_config())
		testing.expect_value(t, config.total_capacity_per_level, 200)
	}
	text := `storage:
  unlimited: false
  total_capacity_per_level: 150
  colour: red
  house_types:
    stock_tent: 300
    headquarter_house: lots
`
	reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	config := load_economy_config(text, &reader)
	// An unknown key and a bad value warn and are skipped.
	testing.expect_value(t, len(reader.warnings), 2)
	testing.expect_value(t, config.total_capacity_per_level, 150)
	testing.expect_value(t, config.override_count, 1)
	testing.expect_value(t, storage_override_name(&config.overrides[0]), "stock_tent")

	lines := storage_world_lines()
	fixture, ok := build_economy_fixture(lines[:])
	defer destroy_economy_fixture(fixture)
	testing.expect(t, ok)
	economy := &fixture.economy
	houses := &fixture.jobs.houses
	testing.expect_value(t, storage_total(&config, houses, fixture.session.workplaces[0].house), 300)
	testing.expect_value(t, storage_total(&config, houses, fixture.session.workplaces[1].house), 300)
	// The reload path: every store gets its new total, goods and policy stay.
	economy.stocks[1].required[1] = 7
	economy_apply_config(economy, &fixture.session, houses, config)
	testing.expect_value(t, economy.stocks[0].total, 300)
	testing.expect_value(t, economy.stocks[1].total, 300)
	testing.expect_value(t, economy.stocks[1].required[1], 7)
	testing.expect_value(t, stock_units(&economy.stocks[0], 2), 150)
	// A smaller total leaves the store over it: nothing is destroyed, nothing
	// more comes in.
	small := economy_default_config()
	small.unlimited_storage = false
	small.total_capacity_per_level = 50
	economy_apply_config(economy, &fixture.session, houses, small)
	testing.expect_value(t, economy.stocks[0].total, 50)
	testing.expect_value(t, store_used(&economy.stocks[0]), 200)
	testing.expect_value(t, stock_add(&economy.stocks[0], 3, 1), 0)
	testing.expect(t, stock_full(&economy.stocks[0], 3))
	// A broken file keeps the built-in values.
	broken_reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
	defer destroy_config_reader(&broken_reader)
	broken := load_economy_config("storage: [1, 2\n", &broken_reader)
	testing.expect(t, len(broken_reader.warnings) > 0)
	testing.expect_value(t, broken.total_capacity_per_level, 200)
}
