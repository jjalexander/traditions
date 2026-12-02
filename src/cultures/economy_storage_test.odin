package cultures

import "core:testing"

ECONOMY_TEST_SHIPPED :: #load("../../config/economy.yaml", string)

@(private = "file")
test_store :: proc() -> House_Stock {
	stock: House_Stock
	store_make(&stock)
	return stock
}

// A store has no limit: any amount of every good it takes, past the 0xffff
// tenths a workshop row saturates at; never full, its room promised or not.
@(test)
storage_takes_any_amount_of_every_good :: proc(t: ^testing.T) {
	stone :: 0
	wood :: 1
	food :: 2
	s := test_store()
	testing.expect(t, s.storage)
	testing.expect_value(t, stock_add(&s, wood, 10000), 10000)
	testing.expect_value(t, stock_add(&s, stone, 7000), 7000)
	testing.expect_value(t, stock_units(&s, wood), 10000)
	testing.expect_value(t, store_used(&s), 17000)
	testing.expect(t, !stock_full(&s, wood))
	testing.expect(t, !stock_full(&s, food))
	s.promised_in[food] = 3
	testing.expect_value(t, stock_room(&s, food), STORE_ROOM)
	testing.expect_value(t, stock_take(&s, stone, 10), 10)
	testing.expect_value(t, stock_units(&s, stone), 6990)
	// Cadaver is never stored; a good past the store's types neither.
	testing.expect_value(t, stock_add(&s, 27, 1), 0)
	testing.expect_value(t, stock_add(&s, 99, 1), 0)
	testing.expect(t, stock_full(&s, 27))
	testing.expect_value(t, stock_room(&s, 27), 0)
}

@(test)
storage_window_commands_step_by_one_or_ten :: proc(t: ^testing.T) {
	wood :: 1
	s := test_store()
	testing.expect_value(t, store_step(false), 1)
	testing.expect_value(t, store_step(true), 10)
	// required and minimum: 0..255 (0x45d6ce).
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
good_list_order_lists_every_good_once_in_its_group :: proc(t: ^testing.T) {
	seen: [GOOD_TYPES]int
	last := Good_Group.Building
	for good in GOOD_LIST_ORDER {
		testing.expect(t, good >= 0 && good < STORAGE_GOOD_TYPES)
		seen[good] += 1
		// The groups follow each other in Good_Group order, each in one run.
		group := good_group(good)
		testing.expectf(t, group >= last, "good %d (%v) after a %v good", good, group, last)
		last = group
	}
	for count, good in seen {
		testing.expect_value(t, count, good == GOOD_CADAVER ? 0 : 1)
	}
	// Each rank-I kit is a group of its own (the user's choice).
	testing.expect_value(t, good_group(GOOD_SWORD), Good_Group.Swordsman_Kit)
	testing.expect_value(t, good_group(GOOD_IRON_ARMOUR), Good_Group.Swordsman_Kit)
	testing.expect_value(t, good_group(GOOD_BOW), Good_Group.Archer_Kit)
	testing.expect_value(t, good_group(GOOD_TUNIC), Good_Group.Archer_Kit)
	testing.expect_value(t, good_group(GOOD_SPEAR), Good_Group.Spearman_Kit)
	testing.expect_value(t, good_group(GOOD_LEATHER_ARMOUR), Good_Group.Spearman_Kit)
	testing.expect_value(t, good_group(GOOD_GOLD), Good_Group.Military)
	testing.expect_value(t, good_group(GOOD_BEER), Good_Group.Military)
}

@(test)
storage_list_groups_goods_under_headings :: proc(t: ^testing.T) {
	rows := make([dynamic]int, context.temp_allocator)
	goods: Good_Set
	storage_list_goods(&goods, false, &rows)
	// 27 goods and one heading per group, a heading first.
	testing.expect_value(t, len(rows), STORAGE_GOOD_TYPES + len(Good_Group))
	group, heading := storage_row_heading(rows[0])
	testing.expect(t, heading && group == .Building)
	testing.expect_value(t, rows[1], 1)
	headings := 0
	current := Good_Group.Building
	for row in rows {
		if g, ok := storage_row_heading(row); ok {
			headings += 1
			current = g
			continue
		}
		testing.expect_value(t, good_group(row), current)
	}
	testing.expect_value(t, headings, len(Good_Group))
	// A goods table without a group's goods leaves out that heading.
	for &index in goods.by_type { index = -1 }
	goods.by_type[0] = 0
	goods.by_type[26] = 1
	storage_list_goods(&goods, true, &rows)
	testing.expect_value(t, len(rows), 4)
	testing.expect_value(t, rows[0], storage_heading_row(.Building))
	testing.expect_value(t, rows[1], 0)
	testing.expect_value(t, rows[2], storage_heading_row(.Military))
	testing.expect_value(t, rows[3], 26)
}

@(test)
storage_window_heading_click_keeps_the_selection :: proc(t: ^testing.T) {
	s := test_store()
	rows := []int{storage_heading_row(.Building), 1, 0}
	window := House_Window{house = 0, good = 0}
	list := STORAGE_LIST
	pointer := Game_Pointer{position = {f32(list.x + 30), f32(list.y + 5)}, left_pressed = true, left_down = true}
	testing.expect(t, storage_window_click(&window, &s, rows, {0, 0}, 1, pointer))
	testing.expect_value(t, window.good, 0)
	pointer.position.y += INGAME_ROW
	testing.expect(t, storage_window_click(&window, &s, rows, {0, 0}, 1, pointer))
	testing.expect_value(t, window.good, 1)
}

@(test)
storage_window_buttons_apply_to_the_selected_good :: proc(t: ^testing.T) {
	s := test_store()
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
	x, y := centre(.Required_Up)
	testing.expect(t, storage_window_click(&window, &s, rows, {origin[0], origin[1]}, 1, at(origin, x, y, true)))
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
	s := test_store()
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

// A script's AddHouseStock puts the whole amount into a store.
@(test)
storage_script_stock_goes_in_whole :: proc(t: ^testing.T) {
	lines := storage_world_lines()
	fixture, ok := build_economy_fixture(lines[:])
	defer destroy_economy_fixture(fixture)
	testing.expect(t, ok)
	economy := &fixture.economy
	tent := &economy.stocks[0]
	testing.expect_value(t, stock_units(tent, 2), 150)
	testing.expect_value(t, stock_units(tent, 1), 100)
	testing.expect_value(t, economy.report.clamped, 0)
	testing.expect_value(t, stock_units(&economy.stocks[1], 1), 10)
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
storage_config_has_no_storage_keys :: proc(t: ^testing.T) {
	// The shipped file is the built-in values, but for the walking speed it
	// may raise for testing (walking.speed_factor; 1 built in).
	{
		reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
		defer destroy_config_reader(&reader)
		config := load_economy_config(ECONOMY_TEST_SHIPPED, &reader)
		testing.expect_value(t, len(reader.warnings), 0)
		testing.expect_value(t, economy_default_config().trades.walk_speed_factor, 1)
		config.trades.walk_speed_factor = 1
		testing.expect_value(t, config, economy_default_config())
	}
	// An old file's storage block is an unknown key: one warning, nothing else.
	reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	config := load_economy_config("storage:\n  total_capacity_per_level: 150\n", &reader)
	testing.expect_value(t, len(reader.warnings), 1)
	testing.expect_value(t, config, economy_default_config())
	// The reload path keeps every store's goods and policy.
	lines := storage_world_lines()
	fixture, ok := build_economy_fixture(lines[:])
	defer destroy_economy_fixture(fixture)
	testing.expect(t, ok)
	economy := &fixture.economy
	economy.stocks[1].required[1] = 7
	economy_apply_config(economy, &fixture.session, &fixture.jobs.houses, config)
	testing.expect_value(t, economy.stocks[1].required[1], 7)
	testing.expect_value(t, stock_units(&economy.stocks[0], 2), 150)
	// A broken file keeps the built-in values.
	broken_reader := Config_Reader{file = ECONOMY_CONFIG_PATH}
	defer destroy_config_reader(&broken_reader)
	broken := load_economy_config("houses: [1, 2\n", &broken_reader)
	testing.expect(t, len(broken_reader.warnings) > 0)
	testing.expect_value(t, broken, economy_default_config())
}
