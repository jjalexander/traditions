package cultures

import "core:slice"

// The economy: every placed house's stock of goods, seeded from the mission
// script, and the rules for what a house takes.
//
// - A workshop or gatherer's hut stores only what its `Stock` rows name: an
//   incoming store per raw material (`Stock 0`) and an outgoing store per
//   product (`Stock 1`), each up to the row's capacity [D houses.cif;
//   M 11.11.2.2]. It counts in tenths of a good (house+0x54, u16 per row; read
//   as stored/10 by 0x41a24c), because a cycle's output can be a fraction
//   (production.odin). Whole goods go in and out; production deposits tenths,
//   saturating at 0xffff and not clamped to the row's capacity (0x41a27f).
// - A storage building (`State` flag 8) takes every good but Cadaver (Types 0 to
//   26, 0x41a2d9). The original gives it Level x 100 of EACH good (0x45d625).
//   Here, by the user's design (economy_storage.odin, docs/PRODUCTION.md), it has
//   no limit: any amount of every good it takes.
// - `AddHouseStock <x> <y> <good> <amount>` (handler 0x428599) adds whole goods
//   to the house placed on that cell. The good is a name, matched without case,
//   or a Type number (0x4285cf). A store takes the whole amount; a command for a
//   good the house has no row for is dropped, as is Cadaver at a store. The misspelt
//   `AddHousStock` is not one of the original's commands (table 0x4abe18) and is
//   ignored.
//
// Goods promised to a carrier on his way (to be fetched, or delivered) are
// counted apart, so two carriers never fetch the same good or fill the same
// room [A: the original does not coordinate its contractors, M 11.10.5.2].
//
// The economy keeps one stock per job-session workplace, in the same order.

// The original's per-good room per Level (0x45d625); kept for reference only:
// the engine's stores have no limit.
ORIGINAL_STORAGE_CAPACITY_PER_LEVEL :: 100
// Storage buildings take goods below this Type (0x41a2d9 rejects 0x1b).
STORAGE_GOOD_TYPES :: 27
STOCK_TENTHS_MAX :: 0xffff

Good_Mask :: bit_set[0 ..< 32; u32]

House_Stock :: struct {
	// Tenths of a good; a store only ever holds whole goods.
	tenths:   [GOOD_TYPES]int,
	// The most the house stores of each good, in goods; 0 means it takes none.
	// A store marks every good it takes with STORE_ROOM (it has no limit).
	capacity: [GOOD_TYPES]int,
	incoming: Good_Mask,
	outgoing: Good_Mask,
	storage:  bool,
	// A well (State 16): it holds no water; whoever comes for its product draws
	// it there (economy_wells.odin).
	well:     bool,
	// The walker drawing water at it now, + 1 (0: free); one at a time
	// (well_busy).
	drawer:   int,
	// Tenths of each good the house has made itself (gathered, caught or
	// produced), for reports.
	made:     [GOOD_TYPES]int,
	// Goods a carrier is on his way to fetch, and room one is on his way to fill.
	promised_out: [GOOD_TYPES]int,
	promised_in:  [GOOD_TYPES]int,
	// A store only (economy_storage.odin): required, minimum (0..255) and demand
	// (0..20) are the original's store policy (0x45d5c7 record +0x3c, +0x57,
	// +0x72), read only by merchants and the window.
	required: [STORAGE_GOOD_TYPES]int,
	minimum:  [STORAGE_GOOD_TYPES]int,
	demand:   [STORAGE_GOOD_TYPES]int,
}

Economy_Report :: struct {
	stock_commands:  int,
	stock_applied:   int,
	unknown_goods:   int,
	unmatched_cells: int,
	// Commands for a good the house has no row for (or Cadaver at a store):
	// dropped, as the original drops them.
	dropped_goods:   int,
	// Commands that did not fit (a workshop row at 0xffff tenths; stores take all).
	clamped:         int,
	// Commands with the wrong arity, or the misspelt AddHousStock.
	ignored:         int,
	storages:        int,
	workshops:       int,
}

// house_is_storage: a supply tent, warehouse or headquarters, the houses that
// take every good [M 11.11.3]. Their `State` carries flag 8 [D: exactly the
// eight stores and headquarters of houses.cif; the barracks, which also employs
// carriers, has 64 instead]. HOUSE_STATE_STORAGE lives with the other State
// flags in viewer_house_gui.odin.
house_is_storage :: proc(houses: ^House_Set, house: int) -> bool {
	if house < 0 || house >= len(houses.houses) { return false }
	return houses.houses[house].state & HOUSE_STATE_STORAGE != 0
}

// house_stock_for builds an empty stock with a house type's stores; a store
// takes every good, without limit.
house_stock_for :: proc(houses: ^House_Set, house: int, config: ^Economy_Config = nil) -> House_Stock {
	stock: House_Stock
	if house < 0 || house >= len(houses.houses) { return stock }
	if house_is_storage(houses, house) {
		store_make(&stock)
		return stock
	}
	definition := &houses.houses[house]
	for row in definition.stocks[:definition.stock_count] {
		stock.capacity[row.good] = max(stock.capacity[row.good], row.capacity)
		if row.incoming { stock.incoming += {row.good} } else { stock.outgoing += {row.good} }
	}
	stock.well = house_is_well(houses, house)
	return stock
}

// stock_units is how many whole goods the house holds (tenths / 10, 0x41a24c).
// Windows and every decision read this, never the tenths.
stock_units :: proc(stock: ^House_Stock, good: int) -> int {
	if good < 0 || good >= GOOD_TYPES { return 0 }
	return stock.tenths[good] / 10
}

// stock_full: the row holds its capacity or more (0x419b44); a store is never
// full for a good it takes.
stock_full :: proc(stock: ^House_Stock, good: int) -> bool {
	if stock.storage { return good < 0 || good >= STORAGE_GOOD_TYPES }
	return stock_units(stock, good) >= stock.capacity[good]
}

// stock_room is how many more goods the house takes, after the room already
// promised to carriers on their way (a store: STORE_ROOM, it has no limit).
stock_room :: proc(stock: ^House_Stock, good: int) -> int {
	if stock.storage { return good >= 0 && good < STORAGE_GOOD_TYPES ? STORE_ROOM : 0 }
	return max(stock.capacity[good] - stock_units(stock, good) - stock.promised_in[good], 0)
}

// stock_available is how many whole goods may still be taken, after the goods
// already promised to carriers on their way.
stock_available :: proc(stock: ^House_Stock, good: int) -> int {
	return max(stock_units(stock, good) - stock.promised_out[good], 0)
}

// stock_fetchable is what a builder may take of a good from the house: its
// available goods when it is a store or offers the good, else none.
stock_fetchable :: proc(stock: ^House_Stock, good: int) -> int {
	if !stock.storage && good not_in stock.outgoing { return 0 }
	return stock_available(stock, good)
}

// store_output_room: how many more goods a house's output row takes before it
// is full, once the goods promised to carriers are gone (a store carrier's
// near-full test, near_full_room).
store_output_room :: proc(stock: ^House_Stock, good: int) -> int {
	return max(stock.capacity[good] - stock_available(stock, good), 0)
}

// stock_add puts whole goods in and returns how many went in: a store all of
// them (it has no limit; the original clamps at its per-good capacity,
// 0x41a1b9), any other house as long as it has a row for the good, saturating
// at 0xffff tenths. What does not go in is not destroyed: the caller keeps it.
stock_add :: proc(stock: ^House_Stock, good, count: int) -> int {
	if good < 0 || good >= GOOD_TYPES || count <= 0 || stock.capacity[good] <= 0 { return 0 }
	added := count
	if !stock.storage { added = min(added, (STOCK_TENTHS_MAX - stock.tenths[good]) / 10) }
	stock.tenths[good] += added * 10
	return added
}

// stock_add_tenths deposits a production's tenths, unclamped up to 0xffff
// (0x41a27f).
stock_add_tenths :: proc(stock: ^House_Stock, good, tenths: int) {
	if good < 0 || good >= GOOD_TYPES || tenths <= 0 { return }
	stock.tenths[good] = min(stock.tenths[good] + tenths, STOCK_TENTHS_MAX)
}

// stock_take takes up to `count` whole goods out and returns how many it took.
stock_take :: proc(stock: ^House_Stock, good, count: int) -> int {
	if good < 0 || good >= GOOD_TYPES || count <= 0 { return 0 }
	taken := min(count, stock_units(stock, good))
	stock.tenths[good] -= taken * 10
	return taken
}

// begin_economy gives every workplace of the session its house's stores and
// applies the script's AddHouseStock commands.
begin_economy :: proc(economy: ^Economy, session: ^Job_Session, mission: ^Mission_Definition, houses: ^House_Set, goods: ^Good_Set, allocator := context.allocator) {
	economy.stocks = make([dynamic]House_Stock, allocator)
	economy.merchants = make([dynamic]Merchant, allocator)
	if !economy.config.loaded { economy.config = economy_default_config() }
	begin_needs_world(&economy.needs, session, allocator)
	economy.builds = make([dynamic]House_Build, allocator)
	economy.anchors = make([dynamic]Economy_Anchor, allocator)
	economy.repairs = make([dynamic]int, allocator)
	economy.road_orders = make([dynamic]Road_Order, allocator)
	economy.pavings = make([dynamic]int, allocator)
	economy.road_path = make([dynamic]Path_Cell, allocator)
	for place in session.workplaces {
		stock := house_stock_for(houses, place.house, &economy.config)
		if stock.storage { economy.report.storages += 1 } else if stock.outgoing != {} { economy.report.workshops += 1 }
		append(&economy.stocks, stock)
		// Placed houses start finished and full (combat's condition).
		append(&economy.builds, construction_new_build(&economy.config.construction, houses, place.house, false))
		append(&economy.anchors, Economy_Anchor{x = place.x, y = place.y, house = place.house, player = place.player})
	}
	in_startup := false
	for line in mission.cif.lines {
		if line.kind == 1 {
			in_startup = entry_name_equal(line.text, "StartUp")
			continue
		}
		if !in_startup || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count == 0 { continue }
		if entry_name_equal(tokens[0], "AddHousStock") { economy.report.ignored += 1; continue }
		if !entry_name_equal(tokens[0], "AddHouseStock") { continue }
		economy.report.stock_commands += 1
		x, x_ok := mission_int(count > 1 ? tokens[1] : "")
		y, y_ok := mission_int(count > 2 ? tokens[2] : "")
		amount, amount_ok := mission_int(count > 4 ? tokens[4] : "")
		if count != 5 || !x_ok || !y_ok || !amount_ok || amount < 0 { economy.report.ignored += 1; continue }
		// A name, or the good's Type as a number (0x4285cf).
		good, known := find_good_type(goods, tokens[3])
		if number, is_number := mission_int(tokens[3]); is_number {
			good, known = number, number >= 0 && number < GOOD_TYPES
		}
		if !known { economy.report.unknown_goods += 1; continue }
		workplace := -1
		for place, i in session.workplaces {
			if place.x == x && place.y == y { workplace = i; break }
		}
		if workplace < 0 { economy.report.unmatched_cells += 1; continue }
		stock := &economy.stocks[workplace]
		if stock.capacity[good] == 0 { economy.report.dropped_goods += 1; continue }
		if stock_add(stock, good, amount) < amount { economy.report.clamped += 1 }
		economy.report.stock_applied += 1
	}
}

Economy :: struct {
	stocks: [dynamic]House_Stock,
	report: Economy_Report,
	// The world the walkers move in, once begin_economy_world has run.
	has_world: bool,
	grid:      Walk_Grid,
	pool:      Walker_Pool,
	resources: Resource_Field,
	// Placements that are resources at the start (resources.odin), the ones a
	// gatherer looks through.
	resource_list: [dynamic]int,
	// Goods some landscape element gives a gatherer, besides goods' own piles.
	gatherable: [GOOD_TYPES]bool,
	// Per element: a woodcutter takes it away (a grown tree, a falling one, a
	// log; not a seedling). Per cell: how many of the grid's covers and
	// ExtendedAreas are such elements', so a computer player can plan a house
	// where only trees stand (construction_check_place, Clear_Mode.Trees).
	clearable:     []bool,
	tree_covers:   []u8,
	tree_extended: []u8,
	// The same for everything a gatherer can take at that moment (lying as a
	// good, or worked into one: trees, logs, ripe bushes, rocks, clay, piles),
	// where any player may place a site (Clear_Mode.Gatherable).
	takeable:        []bool,
	gather_covers:   []u8,
	gather_extended: []u8,
	// Per element: a seedling or young tree that grows into a tree. On a
	// reserved spot a woodcutter cuts it down for nothing (the user's rule), so
	// it counts in both clear layers too.
	sapling: []bool,
	// Saplings cut on reserved spots (economy_tasks.odin; the autoplay summary).
	saplings_cut: int,
	// Reserved spots placed as sites by clearing_update (the viewer adds their
	// draws when this changes).
	clearings_placed: int,
	// Spots computer players reserved for a house while woodcutters clear
	// their trees (Command_Plan_Site, economy_clearing.odin).
	clearings: [dynamic]Site_Clearing,
	// Per player: woodcutters sent to a tree or log on a reserved spot [0],
	// or toward one [1] (economy_tasks.odin; the autoplay summary).
	clearing_picks: [MAX_JOB_PLAYERS][2]int,
	// Per settler: his walker, -1 for none.
	walker_of_settler: [dynamic]int,
	// Per workplace: its door cell (EntryPoint through footprint_cell).
	doors:  [dynamic][2]int,
	// Per workplace: its player.
	owners: [dynamic]int,
	// Per player: the hostile soldiers and houses he knows of. His workers
	// keep clear of them when they pick what to gather (economy_near_enemy).
	// Combat sets them every step (viewer_combat.odin); empty: none known.
	enemy_spots: [MAX_JOB_PLAYERS][dynamic]Enemy_Spot,
	enemies_at:  f64,
	counts: Economy_Counts,
	// Resource changes already applied to the walk grid.
	grid_changes: int,
	// Road cells read from the map (WALK_ROAD).
	road_cells:   int,
	// Per job number: the trade's timing (production.odin); empty for defaults.
	timings: []Walker_Timing,
	// Sim steps run, and the game seconds they make.
	steps:   int,
	seconds: f64,
	// Needs, life and the dwellings' comfort (needs_world.odin); stepped by
	// needs_step.
	needs:   Needs_World,
	// Per workplace: nobody may go in (economy_house_closed): the house fell,
	// or, the user's forced exit, its condition is below forced_exit_below.
	// Combat sets it every step (viewer_combat.odin); empty: every house open.
	house_closed: [dynamic]bool,
	// Per workplace: its player targets the house for salvage (Command_Salvage,
	// a computer player's order): its workers carry its goods out instead of
	// working, and his store carriers empty it before anything else (the
	// user's rule); grown on use. Where a targeted house came down, its refund
	// piles, which his store carriers pick up first (salvage_spots).
	salvage:       [dynamic]bool,
	salvage_spots: [dynamic]Salvage_Spot,
	// The storage config (config/economy.yaml) the stores' totals come from.
	config: Economy_Config,
	// Seconds counted towards the next 360-tick house gate (economy_wells.odin):
	// stores' demand decay, the idle counter and the wells.
	demand_clock: f64,
	// Per settler: his merchant record (economy_merchant.odin), grown on use.
	merchants: [dynamic]Merchant,
	// The landscape the placements' elements index (borrowed).
	landscape: ^Landscape_Set,
	// Water and nutrition, and the map's regions (economy_ground.odin).
	ground:    Ground_Layer,
	regions:   Region_Map,
	// The simulated animals (economy_animals.odin).
	animals:   Animal_World,
	// Per workplace: house gates without a worker (the idle counter, +0x6e).
	idle_gates: [dynamic]int,
	// The step's notifications (the idle notice); cleared each step.
	events:    [dynamic]Economy_Event,
	// The `grain` group's seedlings the farmer sows.
	grain_seeds: [dynamic]i32,
	// Births of this step (task 46's end), made after every walker has run, so
	// no walker loop sees the settler and walker arrays grow under it
	// (economy_orders.odin).
	births: [dynamic]Pending_Birth,
	// Per player: Eat! orders that found no food (the player counter, Q4).
	food_not_found: [MAX_JOB_PLAYERS]int,
	// Construction (economy_construction.odin). Per workplace: its record
	// (site materials and steps, condition) and its anchor, type and owner.
	builds:  [dynamic]House_Build,
	anchors: [dynamic]Economy_Anchor,
	// The terrain points' heights (borrowed from the map view; the first build
	// step flattens them), (width / 2) x (height / 2); empty: all 0.
	heights: []u8,
	// Per good: its pile elements (goods.cif Gfx), for refunds and surplus.
	pile_elements: [GOOD_TYPES][MAX_GOOD_PILES]i32,
	pile_counts:   [GOOD_TYPES]int,
	// Seconds towards the next 12-tick house update (the site clock).
	construction_clock: f64,
	// Per player: site orders on his list (capped at max_sites); the jobs his
	// settlers have held (JobsAllowsHouse unlocks).
	site_orders: [MAX_JOB_PLAYERS]int,
	jobs_seen:   [MAX_JOB_PLAYERS]Job_Set,
	// Per settler: the house a builder repairs (task 8), -1 none; grown on use.
	repairs: [dynamic]int,
	// Roads (economy_roads.odin): every player's road orders, how many each
	// has, the cell each builder paves (per settler, y * width + x, -1 none;
	// grown on use), when a player's idle builders may look for stone again,
	// and the search a road line is laid along.
	road_orders: [dynamic]Road_Order,
	road_counts: [MAX_JOB_PLAYERS]int,
	pavings:     [dynamic]int,
	road_wait:   [MAX_JOB_PLAYERS]f64,
	road_search: Path_Search,
	road_path:   [dynamic]Path_Cell,
	// Water holes (economy_digging.odin): the map's `rtsm` layer, copied so a
	// finished well's holes can be dug (zeros when the map has none); the
	// terrain patterns the ground water is recomputed from (copied).
	roads:           []u8,
	ground_patterns: Ground_Patterns,
}

// Economy_Anchor is a workplace's placement as the economy needs it.
Economy_Anchor :: struct {
	x, y:   int,
	house:  int,
	player: int,
}

// Workers keep clear of known enemies when they pick what to gather [the
// user's rule, not the original's]: nothing within ENEMY_KEEP_SOLDIER cells
// of a hostile soldier or ENEMY_KEEP_HOUSE of a hostile house.
// docs/research/movement/enemy_keep.md.
ENEMY_KEEP_SOLDIER :: 12
ENEMY_KEEP_HOUSE :: 15

Enemy_Spot :: struct {
	x, y, keep: int,
}

// economy_workplace_player: the player whose house it is, -1 for none.
economy_workplace_player :: proc(economy: ^Economy, workplace: int) -> int {
	if workplace < 0 || workplace >= len(economy.owners) { return -1 }
	return economy.owners[workplace]
}

// economy_near_enemy: (x, y) lies within the keep of a hostile soldier or
// house the player knows of; false for no player.
economy_near_enemy :: proc(economy: ^Economy, player, x, y: int) -> bool {
	if player < 0 || player >= MAX_JOB_PLAYERS { return false }
	for spot in economy.enemy_spots[player] {
		if cell_steps(x, y, spot.x, spot.y) <= spot.keep { return true }
	}
	return false
}

// Salvage_Spot is where a house targeted for salvage came down: its refund
// piles lie within construction.refund_reach of it.
Salvage_Spot :: struct {
	x, y, player: int,
}

// economy_salvage: the house is targeted for salvage.
economy_salvage :: proc(economy: ^Economy, workplace: int) -> bool {
	return workplace >= 0 && workplace < len(economy.salvage) && economy.salvage[workplace]
}

// economy_set_salvage targets the house for salvage or takes the target off.
economy_set_salvage :: proc(economy: ^Economy, workplace: int, on: bool) {
	if workplace < 0 { return }
	if workplace >= len(economy.salvage) {
		if !on { return }
		resize(&economy.salvage, workplace + 1)
	}
	economy.salvage[workplace] = on
}

// economy_house_closed: the house takes nobody in.
economy_house_closed :: proc(economy: ^Economy, workplace: int) -> bool {
	return workplace >= 0 && workplace < len(economy.house_closed) && economy.house_closed[workplace]
}

// economy_set_house_closed opens or closes a house to entry.
economy_set_house_closed :: proc(economy: ^Economy, workplace: int, closed: bool) {
	if workplace < 0 { return }
	if workplace >= len(economy.house_closed) {
		if !closed { return }
		resize(&economy.house_closed, workplace + 1)
	}
	economy.house_closed[workplace] = closed
}

// economy_eject_house puts everyone inside the house out alive, at its door
// with an empty task stack (0x41a033): what he had promised or claimed is
// released, an errand under way ends without its gain, and he decides afresh
// next step (a worker of a closed workplace takes task_house_refused). Returns
// how many came out.
economy_eject_house :: proc(economy: ^Economy, workplace: int) -> int {
	if workplace < 0 || !economy.has_world { return 0 }
	ejected := 0
	for &walker, index in economy.pool.walkers {
		if walker.dead || !walker.hidden || walker.inside != workplace { continue }
		task_release(economy, index)
		walker_stop(&economy.pool, index)
		task := &walker.task
		task.need = .None
		task.need_stage = .None
		task.need_home = false
		task.need_partner = -1
		task.housework = {}
		task.phase = .Idle
		task.action = 0
		task.timer = 0
		walker_go_outside(&walker)
		ejected += 1
	}
	return ejected
}

// economy_destroy_house removes a fallen house from the economy (0x4184f4,
// buildings.md 3): everyone inside comes out alive (economy_eject_house); every
// home, workplace and school place in it is given up; walkers on their way to
// fetch from it, deliver to it or run an errand there give it up (their
// promises released) and take their failure path; its goods are lost, it stops
// being a store, a workshop, a prayer site and a dwelling, its ground is free
// to walk on, and it stays closed. The workplace keeps its index (marked
// destroyed in the session), so no other index moves.
economy_destroy_house :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, landscape: ^Landscape_Set, workplace: int) -> int {
	if workplace < 0 || workplace >= len(session.workplaces) { return 0 }
	place := &session.workplaces[workplace]
	if place.destroyed { return 0 }
	ejected := economy_eject_house(economy, workplace)
	economy_set_house_closed(economy, workplace, true)
	job_session_lose_house(session, workplace)
	if economy.has_world {
		for &walker, index in economy.pool.walkers {
			if walker.dead { continue }
			task := &walker.task
			errand := task.need_house == workplace && (task.phase == .Need_Walk || task.phase == .Need_Act)
			housework := task.housework.kind != .None && (task.housework.home == workplace || task.housework.source == workplace)
			fetch := task.source == workplace || task.delivery == workplace
			if task.workplace == workplace {
				// His workplace (or her home) is gone: the role changes next step
				// (update_walker_task sees the link differ and rebuilds the task).
				task_release(economy, index)
				walker_stop(&economy.pool, index)
				walker_go_outside(&walker)
				task.workplace = -1
				task.phase = .Idle
				task.timer = 0
			} else if errand || housework {
				failed := task.need
				if housework { failed = .Housekeep }
				walker_stop(&economy.pool, index)
				if economy.needs.active { task_need_fail(economy, session, index, failed) } else { task_need_release(economy, index); task.phase = .Idle }
			} else if fetch {
				task_release(economy, index)
				walker_stop(&economy.pool, index)
				task_send_home(economy, session, index)
			}
		}
	}
	// The refund (0x417c89, construction.md §8): a site gives back what was
	// brought, a finished house half its goods and all its stock, as piles; a
	// site's order goes. A house targeted for salvage leaves its spot, so its
	// player's store carriers pick its piles up first.
	if economy_salvage(economy, workplace) {
		if economy.has_world {
			x, y := economy_house_anchor(economy, workplace)
			append(&economy.salvage_spots, Salvage_Spot{x = x, y = y, player = economy_workplace_player(economy, workplace)})
		}
		economy_set_salvage(economy, workplace, false)
	}
	if houses != nil { construction_refund(economy, houses, workplace) }
	construction_drop_order(economy, workplace)
	if workplace < len(economy.builds) { economy.builds[workplace].building = false }
	place.building = false
	if workplace < len(economy.stocks) { economy.stocks[workplace] = House_Stock{} }
	// A fallen house is no merchant's post any more (0x45c382).
	economy_merchants_forget_post(economy, workplace)
	if workplace < len(economy.needs.site_value) { economy.needs.site_value[workplace] = 0 }
	if workplace < len(economy.needs.comfort) { economy.needs.comfort[workplace] = {} }
	// The footprint is cleared from the map (0x41e5bd and the landscape layers).
	if economy.has_world && houses != nil && landscape != nil && place.house >= 0 && place.house < len(houses.houses) {
		definition := &houses.houses[place.house]
		if definition.has_temp_landscape {
			if element, found := find_landscape(landscape, definition.temp_landscape); found {
				stamp_element(&economy.grid, landscape, element, place.x, place.y, false)
			}
		}
		for cell in ([2][2]int{{place.x, place.y}, economy.doors[workplace]}) {
			if walk_grid_inside(&economy.grid, cell[0], cell[1]) { economy.grid.flags[cell[1] * economy.grid.width + cell[0]] &~= WALK_HOUSE }
		}
	}
	return ejected
}

// economy_house_references counts what still names a workplace: settlers'
// workplace and home links, walkers inside it or whose task names it, and
// goods promised at it. 0 after economy_destroy_house.
economy_house_references :: proc(economy: ^Economy, session: ^Job_Session, workplace: int) -> int {
	count := 0
	for &entry in session.settlers {
		if entry.workplace == workplace { count += 1 }
		if entry.has_home && entry.home == workplace { count += 1 }
	}
	if workplace >= 0 && workplace < len(session.workplaces) {
		place := &session.workplaces[workplace]
		count += place.workers + place.carriers
		for taken in place.taken { if taken { count += 1 } }
	}
	if economy.has_world {
		for &walker in economy.pool.walkers {
			if walker.dead { continue }
			task := &walker.task
			if walker.hidden && walker.inside == workplace { count += 1 }
			if task.workplace == workplace || task.source == workplace || task.delivery == workplace { count += 1 }
			if task.need_house == workplace && (task.phase == .Need_Walk || task.phase == .Need_Act) { count += 1 }
			if task.housework.kind != .None && (task.housework.home == workplace || task.housework.source == workplace) { count += 1 }
		}
	}
	if workplace >= 0 && workplace < len(economy.stocks) {
		stock := &economy.stocks[workplace]
		for good in 0 ..< GOOD_TYPES { count += stock.promised_in[good] + stock.promised_out[good] }
	}
	return count
}

// Economy_World is what the viewer knows of the map: its size, its land, its
// landscape placements, and each settler's cell and walk speed.
Economy_World :: struct {
	width, height:    int,
	// Per cell ground flags as the map file stores them (`sfgm`): bit 1 is land
	// [D: the running game's flag layer 0x4bd044, CULTURES_HOUSE_FORMAT.md; in
	// the file it is clear exactly on water]. Empty means all land.
	ground:           []u8,
	// Per cell what its terrain is (GROUND_KIND_*), from the patterns of the
	// cell's point: water only where they are water patterns, so the map's
	// black border and cliffs off buildable ground are not water. Empty: every
	// cell off buildable ground is water.
	ground_kind:      []u8,
	// Per cell the map's `rtsm` layer as stored (u16 little-endian per cell):
	// roads (map_road_cell). Empty means no roads.
	roads:            []u8,
	landscape:        ^Landscape_Set,
	placements:       []Landscape_Placement,
	element_for_name: []int,
	// Per settler of the session.
	cells:            [][2]int,
	// Seconds per cell step (walk_step_seconds); 0 for one who cannot walk.
	speeds:           []f32,
	// Seconds per step onto a road cell; empty or 0 uses speeds.
	road_speeds:      []f32,
	// Per job number (build_job_timings); empty gives every trade the defaults.
	timings:          []Walker_Timing,
	// Per terrain point, the MaxWater and MaxNutritional of its triangles'
	// patterns (economy_ground.odin); empty leaves the ground dry.
	ground_patterns:  Ground_Patterns,
	// The animals' types by MasterJob and the script's animal placements
	// (economy_animals.odin); empty for none.
	animal_types:     []Animal_Type,
	animal_spawns:    []Animal_Spawn,
	// The terrain points' heights, borrowed (economy.heights); empty: flat.
	heights:          []u8,
}

GROUND_LAND :: u8(2)

// Economy_World.ground_kind values. The terrain patterns' GroundFlagSet [D
// patterndefs_normal.cif]: 1 on the map's border pattern (`Border 1`, drawn
// black round every map), 2 on water and underwater (`unterwasser`, `sand
// trans`), 4 8 16 on land (research/production/construction.md 3.1).
GROUND_KIND_LAND :: u8(0)
GROUND_KIND_WATER :: u8(1)
GROUND_KIND_BORDER :: u8(2)
PATTERN_FLAG_BORDER :: 1
PATTERN_FLAG_WATER :: 2

destroy_economy :: proc(economy: ^Economy) {
	if economy == nil { return }
	delete(economy.stocks)
	delete(economy.house_closed)
	delete(economy.salvage)
	delete(economy.salvage_spots)
	delete(economy.merchants)
	delete(economy.idle_gates)
	delete(economy.events)
	delete(economy.grain_seeds)
	delete(economy.births)
	delete(economy.builds)
	delete(economy.anchors)
	delete(economy.repairs)
	delete(economy.road_orders)
	delete(economy.pavings)
	delete(economy.road_path)
	destroy_path_search(&economy.road_search)
	delete(economy.roads)
	delete(economy.ground_patterns.water_a)
	delete(economy.ground_patterns.water_b)
	delete(economy.ground_patterns.nutrition_a)
	delete(economy.ground_patterns.nutrition_b)
	destroy_ground_layer(&economy.ground)
	destroy_region_map(&economy.regions)
	destroy_animal_world(&economy.animals)
	destroy_needs_world(&economy.needs)
	if economy.has_world {
		destroy_walk_grid(&economy.grid)
		destroy_walker_pool(&economy.pool)
		destroy_resource_field(&economy.resources)
		delete(economy.resource_list)
		delete(economy.clearable)
		delete(economy.tree_covers)
		delete(economy.tree_extended)
		delete(economy.takeable)
		delete(economy.sapling)
		delete(economy.gather_covers)
		delete(economy.gather_extended)
		delete(economy.clearings)
		delete(economy.walker_of_settler)
		delete(economy.doors)
		delete(economy.owners)
		for &spots in economy.enemy_spots { delete(spots) }
		delete(economy.timings)
	}
	economy^ = Economy{}
}

// stamp_area covers (or uncovers) the cells of an area placed at x, y.
stamp_area :: proc(grid: ^Walk_Grid, set: ^Landscape_Set, area: Area_Range, x, y: int, cover: bool) {
	for run in landscape_area(set, area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			walk_grid_cover(grid, cx, cy, cover)
		}
	}
}

// house_base_cells: the cells a house of type `house` placed at x, y covers,
// its TempLandscape element's BaseArea, as stamp_element blocks them (a site
// stamps the same element, construction_footprint); nil without one.
house_base_cells :: proc(set: ^Landscape_Set, houses: ^House_Set, house, x, y: int, allocator := context.temp_allocator) -> [][2]int {
	if set == nil || houses == nil || house < 0 || house >= len(houses.houses) { return nil }
	definition := &houses.houses[house]
	if !definition.has_temp_landscape { return nil }
	element, found := find_landscape(set, definition.temp_landscape)
	if !found || element < 0 || element >= len(set.elements) { return nil }
	cells := make([dynamic][2]int, allocator)
	for run in landscape_area(set, set.elements[element].base_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			append(&cells, [2]int{cx, cy})
		}
	}
	return cells[:]
}

// stamp_element covers (or uncovers) an element's ground: its BaseArea blocks
// walking (flag bit 0), its ExtendedArea blocks growth and sowing (bit 2).
stamp_element :: proc(grid: ^Walk_Grid, set: ^Landscape_Set, element, x, y: int, cover: bool) {
	if element < 0 || element >= len(set.elements) { return }
	entry := &set.elements[element]
	stamp_area(grid, set, entry.base_area, x, y, cover)
	for run in landscape_area(set, entry.extended_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			walk_grid_extend(grid, cx, cy, cover)
		}
	}
}

// economy_stamp_resource stamps a resource's element (stamp_element) and, for
// one a woodcutter takes away, counts it in the tree layers too.
economy_stamp_resource :: proc(economy: ^Economy, set: ^Landscape_Set, element, x, y: int, cover: bool) {
	stamp_element(&economy.grid, set, element, x, y, cover)
	if element < 0 || element >= len(set.elements) || element >= len(economy.takeable) || !economy.takeable[element] { return }
	entry := &set.elements[element]
	grid := &economy.grid
	for pass in 0 ..< 4 {
		if pass < 2 && !economy.clearable[element] { continue }
		layer: []u8
		switch pass {
		case 0: layer = economy.tree_covers
		case 1: layer = economy.tree_extended
		case 2: layer = economy.gather_covers
		case 3: layer = economy.gather_extended
		}
		if len(layer) != grid.width * grid.height { continue }
		for run in landscape_area(set, pass % 2 == 0 ? entry.base_area : entry.extended_area) {
			for offset_x in run.x ..< run.x + run.count {
				cx, cy := footprint_cell(x, y, offset_x, run.row)
				if !walk_grid_inside(grid, cx, cy) { continue }
				i := cy * grid.width + cx
				if cover {
					if layer[i] < 255 { layer[i] += 1 }
				} else if layer[i] > 0 {
					layer[i] -= 1
				}
			}
		}
	}
}

// begin_economy_world builds the walk grid, the resources and a walker for every
// settler. Ground off buildable ground blocks (water among it), and so does the
// ground every house and landscape object covers (its BaseArea, ground flag
// bit 0).
begin_economy_world :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, goods: ^Good_Set, world: Economy_World, allocator := context.allocator) {
	economy.grid = make_walk_grid(world.width, world.height, allocator)
	n := world.width * world.height
	kinds := len(world.ground_kind) == n ? world.ground_kind : nil
	if len(world.ground) == n {
		for flags, i in world.ground {
			if flags & GROUND_LAND != 0 { continue }
			economy.grid.flags[i] = WALK_BLOCKED | WALK_UNBUILDABLE
			if kinds == nil || kinds[i] == GROUND_KIND_WATER { economy.grid.flags[i] |= WALK_WATER }
		}
	}
	economy.landscape = world.landscape
	economy.heights = world.heights
	// Water and nutrition from the terrain patterns and the dug water holes, and
	// the land and water regions (economy_ground.odin).
	economy.roads = make([]u8, max(len(world.roads), world.width * world.height * 2), allocator)
	copy(economy.roads, world.roads)
	// Copied: the setup builds them in temporary memory.
	economy.ground_patterns = Ground_Patterns{
		water_a = slice.clone(world.ground_patterns.water_a, allocator),
		water_b = slice.clone(world.ground_patterns.water_b, allocator),
		nutrition_a = slice.clone(world.ground_patterns.nutrition_a, allocator),
		nutrition_b = slice.clone(world.ground_patterns.nutrition_b, allocator),
	}
	build_ground_layer(&economy.ground, world.width, world.height, world.ground_patterns, economy.roads, allocator)
	build_region_map(&economy.regions, world.width, world.height, world.ground, allocator, kinds)
	economy.idle_gates = make([dynamic]int, len(session.workplaces), allocator)
	economy.events = make([dynamic]Economy_Event, allocator)
	economy.grain_seeds = make([dynamic]i32, allocator)
	if len(world.roads) == world.width * world.height * 2 {
		for i in 0 ..< world.width * world.height {
			value := u16(world.roads[2 * i]) | u16(world.roads[2 * i + 1]) << 8
			if map_road_cell(value) && walk_grid_set_road(&economy.grid, i % world.width, i / world.width) { economy.road_cells += 1 }
		}
	}
	set := world.landscape
	economy.resources = Resource_Field{}
	build_resource_tables(&economy.resources, set, goods, allocator)
	begin_resource_field(&economy.resources, world.placements, world.element_for_name, world.width, world.height, allocator)
	economy.timings = make([]Walker_Timing, len(world.timings), allocator)
	copy(economy.timings, world.timings)
	economy.resource_list = make([dynamic]int, allocator)
	is_pile := make([]bool, len(set.elements), context.temp_allocator)
	for &good in goods.goods {
		for pile in good.piles[:good.pile_count] {
			if index, found := find_landscape(set, pile.element); found {
				is_pile[index] = true
				// The piles a refund or a surplus is laid as (construction).
				if good.type >= 0 && good.type < GOOD_TYPES && economy.pile_counts[good.type] < MAX_GOOD_PILES {
					economy.pile_elements[good.type][economy.pile_counts[good.type]] = i32(index)
					economy.pile_counts[good.type] += 1
				}
			}
		}
	}
	for element, i in set.elements {
		if is_pile[i] { continue }
		if lies := economy.resources.lies_as[i]; lies >= 0 { economy.gatherable[lies] = true }
		if yields := economy.resources.yields[i]; yields >= 0 { economy.gatherable[yields] = true }
		_ = element
	}
	economy.clearable = make([]bool, len(set.elements), allocator)
	economy.takeable = make([]bool, len(set.elements), allocator)
	for &entry, e in set.elements {
		field := &economy.resources
		lands := -1
		if field.lies_as[e] >= 0 {
			lands = int(field.lies_as[e])
		} else if field.yields[e] >= 0 {
			lands = int(field.yields[e])
		} else if entry.mode == 0 {
			// Something falling (Mode 0, a felled tree) lands as a good.
			next := field.next_work[e]
			for _ in 0 ..< MAX_RESOURCE_CHAIN {
				if next < 0 { break }
				if field.lies_as[next] >= 0 { lands = int(field.lies_as[next]); break }
				if set.elements[next].mode != 0 { break }
				next = field.next_work[next]
			}
		}
		economy.takeable[e] = lands >= 0
		economy.clearable[e] = lands == GOOD_WOOD
	}
	// Saplings: nothing to take yet, but growing (event 1) into a tree.
	economy.sapling = make([]bool, len(set.elements), allocator)
	for _, e in set.elements {
		if economy.takeable[e] { continue }
		next := economy.resources.next_grow[e]
		for _ in 0 ..< MAX_RESOURCE_CHAIN {
			if next < 0 { break }
			if economy.clearable[next] { economy.sapling[e] = true; break }
			next = economy.resources.next_grow[next]
		}
		if economy.sapling[e] { economy.clearable[e], economy.takeable[e] = true, true }
	}
	economy.tree_covers = make([]u8, world.width * world.height, allocator)
	economy.tree_extended = make([]u8, world.width * world.height, allocator)
	economy.gather_covers = make([]u8, world.width * world.height, allocator)
	economy.gather_extended = make([]u8, world.width * world.height, allocator)
	economy.clearings = make([dynamic]Site_Clearing, allocator)
	for element, i in economy.resources.element {
		if element < 0 { continue }
		economy_stamp_resource(economy, set, int(element), int(economy.resources.x[i]), int(economy.resources.y[i]), true)
		// What gives a good now, or may once it has grown (a berry bush, grain).
		economy_list_resource(economy, i)
	}
	// The farmer's seedlings: the `grain` group's (0x454f42).
	for &element, i in set.elements {
		if entry_name_equal(element.group, GRAIN_GROUP) {
			for seed in resource_seeds(&economy.resources, i) { append(&economy.grain_seeds, seed) }
			break
		}
	}
	economy.doors = make([dynamic][2]int, allocator)
	economy.owners = make([dynamic]int, allocator)
	for place in session.workplaces {
		append(&economy.owners, place.player)
		definition := &houses.houses[place.house]
		door := [2]int{place.x, place.y}
		if definition.has_entry {
			door[0], door[1] = footprint_cell(place.x, place.y, definition.entry_x, definition.entry_y)
		}
		append(&economy.doors, door)
		// The house's own cell and its door take no seedling ([0x4bd034]).
		for cell in ([2][2]int{{place.x, place.y}, door}) {
			if walk_grid_inside(&economy.grid, cell[0], cell[1]) { economy.grid.flags[cell[1] * economy.grid.width + cell[0]] |= WALK_HOUSE }
		}
		if definition.has_temp_landscape {
			if element, found := find_landscape(set, definition.temp_landscape); found {
				stamp_element(&economy.grid, set, element, place.x, place.y, true)
				// A prayer site: its element's MotivateReligion, a tribe's temple
				// the Viking temple's (house_prayer_value).
				w := len(economy.doors) - 1
				if w < len(economy.needs.site_value) { economy.needs.site_value[w] = house_prayer_value(houses, place.house, set.elements[element].motivate_religion) }
			}
		}
	}
	economy.pool = make_walker_pool(world.width, world.height, allocator)
	economy.walker_of_settler = make([dynamic]int, len(session.settlers), allocator)
	for &walker_index, settler in economy.walker_of_settler {
		walker_index = -1
		if settler >= len(world.cells) || settler >= len(world.speeds) { continue }
		cell := world.cells[settler]
		walker_index = add_walker(&economy.pool, settler, cell[0], cell[1], world.speeds[settler])
		walker := &economy.pool.walkers[walker_index]
		if settler < len(world.road_speeds) { walker.road_speed = world.road_speeds[settler] }
		walker.task = Walker_Task{carry = -1, good = -1, source = -1, delivery = -1, resource = -1, workplace = -1, need_house = -1, need_partner = -1, need_resource = -1, hunt = {animal = -1}}
		for &u in walker.task.unreachable { u = -1 }
	}
	// The script's animals, n per SetCreature, once the ground and regions are
	// known (economy_animals.odin).
	begin_animals(economy, world.animal_types, world.animal_spawns, allocator)
	economy.has_world = true
}

// economy_step runs one 60 Hz sim step: resources fall and grow, every walker
// runs his task, then everyone walks. Original durations are counted down in
// seconds (production.odin), so the outcome per game second matches the
// original's 12 ticks.
economy_step :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, landscape: ^Landscape_Set) {
	if !economy.has_world { return }
	economy.steps += 1
	economy.seconds = f64(economy.steps) * SIM_STEP
	// The step's needs events (meals during the tasks, ticks after the walk).
	clear(&economy.needs.events)
	clear(&economy.events)
	trades := &economy.config.trades
	update_resource_field(&economy.resources, SIM_STEP, Growth_Ground{
		layer = &economy.ground, grid = &economy.grid, landscape = landscape,
		every_ticks = trades.growth_every_ticks, cell_divisor = trades.growth_cell_divisor,
	})
	// The 360-tick house gate (0x419826): the idle counter, the wells, then
	// every store's demand falls by one per good (economy_wells.odin).
	economy.demand_clock += SIM_STEP
	gate := house_gate_seconds(trades)
	for economy.demand_clock >= gate - 1e-9 {
		economy.demand_clock -= gate
		economy_house_gate(economy, session, houses)
	}
	update_animals(economy, session, houses, SIM_STEP)
	// The house update's site branch, every 12 ticks (economy_construction.odin).
	construction_update(economy, session, houses, SIM_STEP)
	// Builders' claims on road orders run out (economy_roads.odin).
	roads_update(economy, SIM_STEP)
	// A reserved spot placed by Command_Place_Site becomes its site once
	// cleared (economy_clearing.odin), checked once a second.
	if len(economy.clearings) > 0 && economy.steps % 60 == 0 { clearing_update(economy, session, houses) }
	for i in 0 ..< len(economy.pool.walkers) {
		update_walker_task(economy, session, houses, landscape, i, SIM_STEP)
	}
	// Babies born this step join the session and the walkers now.
	economy_make_births(economy, session)
	update_walkers(&economy.pool, &economy.grid, f32(SIM_STEP), f32(economy.config.trades.walk_speed_factor))
	if economy.needs.active {
		// Every completed cell step costs food and sleep (0x4122e6), then the
		// periodic needs, gear and house ticks run (needs_world.odin).
		for &walker in economy.pool.walkers {
			before := economy.needs.steps_charged
			needs_charge_walk(&economy.needs, session, walker.settler, walker.steps_done, walker.road_steps_done)
			if walked := economy.needs.steps_charged - before; walked > 0 {
				if walker.task.phase == .Need_Walk || walker.task.phase == .Need_Act {
					economy.needs.steps_by_errand[walker.task.need] += walked
				} else {
					economy.needs.steps_by_role[walker.task.role] += walked
				}
			}
		}
		needs_step(&economy.needs, session, economy.stocks[:], SIM_STEP)
		// A settler starved (job_session_kill ran): his walker stops for good and
		// what he carried or had claimed is lost (combat, when it runs, also
		// removes his draw).
		for event in economy.needs.events {
			if event.kind != .Starved || event.index < 0 || event.index >= len(economy.walker_of_settler) { continue }
			economy_release_dead_walker(economy, economy.walker_of_settler[event.index])
		}
	}
	// A felled tree, a picked-up stone, a corpse or a seedling changes the
	// ground it covers; what may give a good is listed for the searches.
	for change in economy.resources.changes[economy.grid_changes:] {
		x, y := int(economy.resources.x[change.placement]), int(economy.resources.y[change.placement])
		if change.from >= 0 { economy_stamp_resource(economy, landscape, change.from, x, y, false) }
		if change.to >= 0 {
			economy_stamp_resource(economy, landscape, change.to, x, y, true)
			economy_list_resource(economy, change.placement)
		}
	}
	economy.grid_changes = len(economy.resources.changes)
}

// economy_release_dead_walker stops a dead settler's walker for good: what he
// had claimed or promised is released, what he carried is lost (0x411203).
economy_release_dead_walker :: proc(economy: ^Economy, index: int) {
	if index < 0 || index >= len(economy.pool.walkers) { return }
	task_release(economy, index)
	walker_stop(&economy.pool, index)
	walker := &economy.pool.walkers[index]
	walker.task = Walker_Task{carry = -1, good = -1, source = -1, delivery = -1, resource = -1, workplace = -1, need_house = -1, need_partner = -1, need_resource = -1, hunt = {animal = -1}}
	for &u in walker.task.unreachable { u = -1 }
	walker.fighting = false
	walker.dead = true
}

// economy_clear_changes forgets the resource changes once the viewer has drawn
// them (economy.resources.changes).
economy_clear_changes :: proc(economy: ^Economy) {
	clear(&economy.resources.changes)
	economy.grid_changes = 0
}
