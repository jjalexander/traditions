package cultures

import "core:fmt"
import "core:os"
import "core:slice"

// Storage buildings: their shared room, the player's per-good limits, and the
// original's store policy (required, minimum, demand).
//
// **The user's design, not the original's.** The original gives every store
// Level x 100 of EACH good (0x45d625, merchants_and_stores.md §1.1), which
// gives a store room it cannot use for anything else. Here a store has ONE
// total room that all goods share, Level x storage.total_capacity_per_level
// (config/economy.yaml, 200; a house type may set its own total), and the
// player may cap any good below it:
//
// - store_has_room(g, n): total stock + n <= total AND count[g] + n <= limit[g].
//   It replaces the original's three capacity reads (§5.1): R1 has_room (the
//   carrier and worker delivery choice through stock_full / stock_room, the
//   merchant), R2 the store-add clamp (stock_add: deposits, AddHouseStock, the
//   merchant's unload) and R3 the window's capacity line.
// - A good has no limit of its own by default (it may take any free room). The
//   window's - sets one (total - step the first time), + raises it, and a limit
//   raised to the total or above is cleared again.
// - A limit lowered below the stock destroys nothing: no more of that good comes
//   in until the stock falls below it. Nothing carries the excess out on
//   purpose: carriers never take from stores (they collect from workplaces);
//   consumers (meals, tools, housekeeping) and merchants (count above minimum)
//   take from it as they always do.
// - A config reload changes every store's total at once (economy_apply_config);
//   a store left over its new total keeps its goods and takes no more.
// - **Unlimited (storage.unlimited, on by default, the user's choice).** A store
//   then takes any amount: no shared total, no 0xffff tenths ceiling per good.
//   The player's per-good limits still work; the first - caps the good at what
//   the store holds, and + to STORE_UNLIMITED_LIMIT_CLEAR or above clears it
//   [our rule, there being no total to reach].
//
// The original's policy is kept as researched (§3, §4): required and minimum
// per good (0..255, -/+ by 1, 10 with Shift; commands 37-40), demand (0..20),
// raised by one at every own store a store-allowed goods search scanned without
// finding the good (nearest_supply_within) and lowered by one for every good
// every 360 ticks. Only merchants read required and minimum; demand drives
// merchants and the window's "items required" marks.

ECONOMY_CONFIG_PATH :: "config/economy.yaml"
ECONOMY_CONFIG_CHECK_SECONDS :: 1.0
// The user's design value (config storage.total_capacity_per_level).
STORAGE_TOTAL_PER_LEVEL_DEFAULT :: 200
// The user's choice (config storage.unlimited): stores take any amount.
STORAGE_UNLIMITED_DEFAULT :: true
// An unlimited store's room, for the arithmetic: more than any game holds.
STORE_UNLIMITED_ROOM :: 1 << 40
// An unlimited store's limit raised with + to this or above is cleared [our rule].
STORE_UNLIMITED_LIMIT_CLEAR :: 1000
STORAGE_OVERRIDES_MAX :: 16
STORAGE_OVERRIDE_NAME_MAX :: 48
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

Storage_Override :: struct {
	name:     [STORAGE_OVERRIDE_NAME_MAX]u8,
	name_len: int,
	total:    int,
}

Economy_Config :: struct {
	loaded:                   bool,
	total_capacity_per_level: int,
	// Stores take any amount; the totals below are then not used.
	unlimited_storage:        bool,
	// House types (houses.cif Name) with a total of their own.
	overrides:      [STORAGE_OVERRIDES_MAX]Storage_Override,
	override_count: int,
	// The animal trades, wells, growth and the idle notice
	// (economy_trades_config.odin).
	trades:         Trades_Config,
	// Construction (economy_construction.odin).
	construction:   Construction_Config,
}

economy_default_config :: proc() -> Economy_Config {
	return Economy_Config{loaded = true, total_capacity_per_level = STORAGE_TOTAL_PER_LEVEL_DEFAULT, unlimited_storage = STORAGE_UNLIMITED_DEFAULT, trades = trades_default_config(), construction = construction_default_config()}
}

storage_override_name :: proc(entry: ^Storage_Override) -> string {
	return string(entry.name[:entry.name_len])
}

// storage_total is a store's shared room: its house type's own total when the
// config names it (a tribe variant answers to its Viking house's name), else
// Level x total_capacity_per_level.
storage_total :: proc(config: ^Economy_Config, houses: ^House_Set, house: int) -> int {
	if house < 0 || house >= len(houses.houses) { return 0 }
	definition := &houses.houses[house]
	for i in 0 ..< config.override_count {
		if entry_name_equal(storage_override_name(&config.overrides[i]), house_logic_name(houses, house)) { return config.overrides[i].total }
	}
	return definition.level * config.total_capacity_per_level
}

// store_set_total makes a stock a store with this shared room, or with no
// limit at all when `unlimited`. Its goods and policy stay; each good it takes
// is marked in capacity.
store_set_total :: proc(stock: ^House_Stock, total: int, unlimited := false) {
	stock.storage = true
	stock.unlimited = unlimited
	stock.total = unlimited ? STORE_UNLIMITED_ROOM : max(total, 0)
	for good in 0 ..< STORAGE_GOOD_TYPES { stock.capacity[good] = max(stock.total, 1) }
}

// store_used is how many whole goods the store holds, all goods together.
store_used :: proc(stock: ^House_Stock) -> int {
	used := 0
	for good in 0 ..< STORAGE_GOOD_TYPES { used += stock_units(stock, good) }
	return used
}

// store_limit is the most of a good the store takes: the player's limit, or
// the total when the good has none of its own.
store_limit :: proc(stock: ^House_Stock, good: int) -> int {
	if good < 0 || good >= STORAGE_GOOD_TYPES { return 0 }
	if good in stock.limited { return min(stock.limit[good], stock.total) }
	return stock.total
}

// store_room is how many more of a good the store takes now: the least of its
// limit's room and the shared room; with `promised`, after the room carriers on
// their way already hold (promised_in, every good's for the shared room).
store_room :: proc(stock: ^House_Stock, good: int, promised: bool) -> int {
	if !stock.storage || good < 0 || good >= STORAGE_GOOD_TYPES { return 0 }
	own := store_limit(stock, good) - stock_units(stock, good)
	shared := stock.total - store_used(stock)
	if promised {
		own -= stock.promised_in[good]
		for g in 0 ..< STORAGE_GOOD_TYPES { shared -= stock.promised_in[g] }
	}
	return max(min(own, shared), 0)
}

// store_has_room: n more of the good fit (total + n <= total room and count + n
// <= limit), without counting promises; the original's R1 (0x45d697).
store_has_room :: proc(stock: ^House_Stock, good, n: int) -> bool {
	return stock.storage && n <= store_room(stock, good, false)
}

// store_set_limit sets a good's limit (clamped to 0..total); at the total or
// above the good has no limit of its own again.
store_set_limit :: proc(stock: ^House_Stock, good, value: int) {
	if good < 0 || good >= STORAGE_GOOD_TYPES { return }
	if value >= stock.total {
		stock.limited -= {good}
		stock.limit[good] = 0
		return
	}
	stock.limited += {good}
	stock.limit[good] = max(value, 0)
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

// Store_Command is a storage window button's command: the per-good limit (the
// user's design) and the original's required (commands 37/38) and minimum
// (39/40).
Store_Command :: enum {
	Limit_Up,
	Limit_Down,
	Required_Up,
	Required_Down,
	Minimum_Up,
	Minimum_Down,
}

// store_command applies a button to a store's selected good with a step;
// false when it changed nothing. required and minimum clamp to 0..255 with no
// relation to the room (0x45d6ce); the limit to 0..total.
store_command :: proc(stock: ^House_Stock, command: Store_Command, good, step: int) -> bool {
	if !stock.storage || good < 0 || good >= STORAGE_GOOD_TYPES { return false }
	limit_before, limited_before := stock.limit[good], good in stock.limited
	required_before, minimum_before := stock.required[good], stock.minimum[good]
	switch command {
	case .Limit_Up:
		if good in stock.limited {
			// An unlimited store: + to STORE_UNLIMITED_LIMIT_CLEAR or above clears the limit.
			value := stock.limit[good] + step
			store_set_limit(stock, good, stock.unlimited && value >= STORE_UNLIMITED_LIMIT_CLEAR ? stock.total : value)
		}
	case .Limit_Down:
		// An unlimited store's first - caps the good at what it holds.
		if stock.unlimited && good not_in stock.limited { store_set_limit(stock, good, stock_units(stock, good)) }
		else { store_set_limit(stock, good, store_limit(stock, good) - step) }
	case .Required_Up: stock.required[good] = clamp(stock.required[good] + step, 0, STORE_POLICY_MAX)
	case .Required_Down: stock.required[good] = clamp(stock.required[good] - step, 0, STORE_POLICY_MAX)
	case .Minimum_Up: stock.minimum[good] = clamp(stock.minimum[good] + step, 0, STORE_POLICY_MAX)
	case .Minimum_Down: stock.minimum[good] = clamp(stock.minimum[good] - step, 0, STORE_POLICY_MAX)
	}
	return stock.limit[good] != limit_before || (good in stock.limited) != limited_before || stock.required[good] != required_before || stock.minimum[good] != minimum_before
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

// economy_apply_config gives every store its total from a (re)loaded config;
// goods, limits and policy stay.
economy_apply_config :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, config: Economy_Config) {
	economy.config = config
	economy.config.loaded = true
	for &place, i in session.workplaces {
		if i >= len(economy.stocks) || !economy.stocks[i].storage { continue }
		store_set_total(&economy.stocks[i], storage_total(&economy.config, houses, place.house), economy.config.unlimited_storage)
	}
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
	config_keys(reader, doc, {"storage", "houses", "wells", "growth", "animals", "hunting", "fishing", "shepherd", "farming", "construction"})
	load_trades_config(reader, doc, &config.trades)
	load_construction_config(reader, doc, &config.construction)
	storage, found := yaml_get(doc, "storage")
	if !found { return config }
	if storage.kind != .Map { config_warn(reader, storage.line, "`storage` must be a block of keys"); return config }
	config_keys(reader, storage, {"unlimited", "total_capacity_per_level", "house_types"})
	config_bool(reader, storage, "unlimited", &config.unlimited_storage)
	config_int(reader, storage, "total_capacity_per_level", &config.total_capacity_per_level, 0, 1 << 20)
	types, types_found := yaml_get(storage, "house_types")
	if !types_found { return config }
	if types.kind != .Map { config_warn(reader, types.line, "`house_types` must be a block of `house_name: total` keys"); return config }
	for key in types.keys {
		if config.override_count >= STORAGE_OVERRIDES_MAX {
			config_warn(reader, types.line, "more than %d house types; `%s` ignored", STORAGE_OVERRIDES_MAX, key)
			continue
		}
		if len(key) == 0 || len(key) > STORAGE_OVERRIDE_NAME_MAX {
			config_warn(reader, types.line, "house type name `%s` is empty or longer than %d; ignored", key, STORAGE_OVERRIDE_NAME_MAX)
			continue
		}
		total := -1
		if !config_int(reader, types, key, &total, 0, 1 << 20) { continue }
		entry := &config.overrides[config.override_count]
		copy(entry.name[:], key)
		entry.name_len = len(key)
		entry.total = total
		config.override_count += 1
	}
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
	if config.unlimited_storage {
		fmt.printfln("ECONOMY config from %s: %d warnings; stores unlimited", source, len(reader.warnings))
	} else {
		fmt.printfln("ECONOMY config from %s: %d warnings; store total %d per level, %d house type totals", source, len(reader.warnings), config.total_capacity_per_level, config.override_count)
	}
	return config
}
