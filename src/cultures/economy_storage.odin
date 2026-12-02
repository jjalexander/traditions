package cultures

import "core:fmt"
import "core:os"
import "core:slice"

// Storage buildings: their room, and the original's store policy (required,
// minimum, demand).
//
// **The user's design, not the original's.** The original gives every store
// Level x 100 of EACH good (0x45d625, merchants_and_stores.md §1.1). Here a
// store has no limit at all: it takes any amount of every good it takes, with
// no total, no per-good cap and no 0xffff tenths ceiling. The original's three
// capacity reads (§5.1) always find room: R1 has_room (the carrier and worker
// delivery choice through stock_full / stock_room, the merchant), R2 the
// store-add clamp (stock_add: deposits, AddHouseStock, the merchant's unload);
// R3, the window's capacity line, shows the goods held.
//
// The original's policy is kept as researched (§3, §4): required and minimum
// per good (0..255, -/+ by 1, 10 with Shift; commands 37-40), demand (0..20),
// raised by one at every own store a store-allowed goods search scanned without
// finding the good (nearest_supply_within) and lowered by one for every good
// every 360 ticks. Only merchants read required and minimum; demand drives
// merchants and the window's "items required" marks.

ECONOMY_CONFIG_PATH :: "config/economy.yaml"
ECONOMY_CONFIG_CHECK_SECONDS :: 1.0
// What stock_room answers for a store, which has no limit: more than any game
// holds, so the callers' arithmetic stays plain.
STORE_ROOM :: 1 << 40
// required and minimum are bytes (0x45d6ce, 0x45d704); demand stops at 20
// (0x45d6b8).
STORE_POLICY_MAX :: 255
STORE_DEMAND_MAX :: 20
// Demand falls every 360 ticks (0x419943..0x41995c).
STORE_DEMAND_DECAY_SECONDS :: 360 * ORIGINAL_TICK_SECONDS
// A failed search raises demand at up to 10 stores (0x41e9a6).
STORE_DEMAND_STORES :: 10
// The window's button step: 1, or 10 with Shift (0x44b196, Shift [I]).
STORE_STEP :: 1
STORE_STEP_SHIFT :: 10

Economy_Config :: struct {
	loaded:         bool,
	// The animal trades, wells, growth and the idle notice
	// (economy_trades_config.odin).
	trades:         Trades_Config,
	// Construction (economy_construction.odin).
	construction:   Construction_Config,
}

economy_default_config :: proc() -> Economy_Config {
	return Economy_Config{loaded = true, trades = trades_default_config(), construction = construction_default_config()}
}

// store_make makes a stock a store: each good it takes is marked in capacity
// (a marker only: a store has no limit). Its goods and policy stay.
store_make :: proc(stock: ^House_Stock) {
	stock.storage = true
	for good in 0 ..< STORAGE_GOOD_TYPES { stock.capacity[good] = STORE_ROOM }
}

// store_used is how many whole goods the store holds, all goods together.
store_used :: proc(stock: ^House_Stock) -> int {
	used := 0
	for good in 0 ..< STORAGE_GOOD_TYPES { used += stock_units(stock, good) }
	return used
}

// store_takeable is how many of a good a merchant may take: above the minimum
// (0x45d7a2) and after what other carriers were promised.
store_takeable :: proc(stock: ^House_Stock, good: int) -> int {
	if good < 0 || good >= STORAGE_GOOD_TYPES { return 0 }
	return max(stock_available(stock, good) - stock.minimum[good], 0)
}

// store_need is what a merchant fills a store up to: max(demand, required)
// (0x45d784).
store_need :: proc(stock: ^House_Stock, good: int) -> int {
	if good < 0 || good >= STORAGE_GOOD_TYPES { return 0 }
	return max(stock.demand[good], stock.required[good])
}

// store_demand_bump raises a good's demand by one, up to 20 (0x45d6b8).
store_demand_bump :: proc(stock: ^House_Stock, good: int) {
	if !stock.storage || good < 0 || good >= STORAGE_GOOD_TYPES { return }
	stock.demand[good] = min(stock.demand[good] + 1, STORE_DEMAND_MAX)
}

// store_demand_decay lowers every good's demand by one (0x419943).
store_demand_decay :: proc(stock: ^House_Stock) {
	for &value in stock.demand { value = max(value - 1, 0) }
}

// store_step is the window buttons' step: 10 with Shift, else 1.
store_step :: proc(shift: bool) -> int {
	return shift ? STORE_STEP_SHIFT : STORE_STEP
}

// Store_Command is a storage window button's command: the original's required
// (commands 37/38) and minimum (39/40).
Store_Command :: enum {
	Required_Up,
	Required_Down,
	Minimum_Up,
	Minimum_Down,
}

// store_command applies a button to a store's selected good with a step;
// false when it changed nothing. required and minimum clamp to 0..255
// (0x45d6ce).
store_command :: proc(stock: ^House_Stock, command: Store_Command, good, step: int) -> bool {
	if !stock.storage || good < 0 || good >= STORAGE_GOOD_TYPES { return false }
	required_before, minimum_before := stock.required[good], stock.minimum[good]
	switch command {
	case .Required_Up: stock.required[good] = clamp(stock.required[good] + step, 0, STORE_POLICY_MAX)
	case .Required_Down: stock.required[good] = clamp(stock.required[good] - step, 0, STORE_POLICY_MAX)
	case .Minimum_Up: stock.minimum[good] = clamp(stock.minimum[good] + step, 0, STORE_POLICY_MAX)
	case .Minimum_Down: stock.minimum[good] = clamp(stock.minimum[good] - step, 0, STORE_POLICY_MAX)
	}
	return stock.required[good] != required_before || stock.minimum[good] != minimum_before
}

// store_items_required lists up to 5 goods with demand, highest first (ties by
// good id), and each one's exclamation marks, max(1, demand / 4) (0x44f7cd).
store_items_required :: proc(stock: ^House_Stock) -> (goods: [5]int, marks: [5]int, count: int) {
	taken: Good_Mask
	for count < len(goods) {
		best, best_demand := -1, 0
		for good in 0 ..< STORAGE_GOOD_TYPES {
			if good in taken || stock.demand[good] <= best_demand { continue }
			best, best_demand = good, stock.demand[good]
		}
		if best < 0 { break }
		taken += {best}
		goods[count], marks[count] = best, max(1, best_demand / 4)
		count += 1
	}
	return
}

// economy_demand_failed_search: a goods search that may take from stores found
// none of the good, so every own store it scanned that holds none of it, the
// nearest ten within reach, wants one more (0x42605d tail 0x42651f).
economy_demand_failed_search :: proc(economy: ^Economy, session: ^Job_Session, player, good, from_x, from_y, reach: int) {
	if good < 0 || good >= STORAGE_GOOD_TYPES { return }
	Candidate :: struct { workplace, distance: int }
	candidates := make([dynamic]Candidate, context.temp_allocator)
	for &place, i in session.workplaces {
		if place.player != player || place.destroyed || i >= len(economy.stocks) || i >= len(economy.doors) { continue }
		stock := &economy.stocks[i]
		if !stock.storage || stock_units(stock, good) > 0 { continue }
		door := economy.doors[i]
		if cell_steps(from_x, from_y, door[0], door[1]) > reach { continue }
		append(&candidates, Candidate{i, cell_distance(from_x, from_y, door[0], door[1])})
	}
	slice.stable_sort_by(candidates[:], proc(a, b: Candidate) -> bool { return a.distance < b.distance })
	for entry in candidates[:min(len(candidates), STORE_DEMAND_STORES)] { store_demand_bump(&economy.stocks[entry.workplace], good) }
}

// economy_apply_config takes a (re)loaded config; goods and policy stay.
economy_apply_config :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, config: Economy_Config) {
	economy.config = config
	economy.config.loaded = true
}

// load_economy_config reads config/economy.yaml's text over the defaults. It
// always returns a usable config; what it could not take is in the warnings.
load_economy_config :: proc(text: string, reader: ^Config_Reader) -> Economy_Config {
	config := economy_default_config()
	root, error, line := parse_yaml(text, context.temp_allocator)
	if error != .None {
		config_warn(reader, line, "%s; using the built-in economy values", yaml_error_text(error))
		return config
	}
	doc := &root
	defer destroy_yaml(doc)
	config_keys(reader, doc, {"houses", "wells", "growth", "animals", "hunting", "fishing", "shepherd", "farming", "woodcutters", "walking", "ground_goods", "store_carriers", "workshops", "construction"})
	load_trades_config(reader, doc, &config.trades)
	load_construction_config(reader, doc, &config.construction)
	return config
}

// read_economy_config_file reads config/economy.yaml from disk, or keeps the
// built-in values when it is missing, and prints its warnings and one line.
read_economy_config_file :: proc(path := ECONOMY_CONFIG_PATH) -> Economy_Config {
	reader := Config_Reader{file = path}
	defer destroy_config_reader(&reader)
	text, read_error := os.read_entire_file(path, context.allocator)
	defer delete(text)
	config := economy_default_config()
	source := "built-in values (no file)"
	if read_error == nil {
		config = load_economy_config(string(text), &reader)
		source = path
	}
	for warning in reader.warnings { fmt.eprintfln("ECONOMY warning: %s", warning) }
	fmt.printfln("ECONOMY config from %s: %d warnings", source, len(reader.warnings))
	return config
}
