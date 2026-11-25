package cultures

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
//   26, 0x41a2d9), up to Level x 100 of each (0x45d625): the supply tent and the
//   Maya, Eskimo and Indian stores 100, the warehouse and the headquarters 200
//   [M 11.11.3.1-3]. Its additions clamp at the capacity (0x41a1b9).
// - `AddHouseStock <x> <y> <good> <amount>` (handler 0x428599) adds whole goods
//   to the house placed on that cell. The good is a name, matched without case,
//   or a Type number (0x4285cf). A store clamps the amount to its capacity, so an
//   Indian store given 500 food holds 100; a command for a good the house has no
//   row for is dropped, as is Cadaver at a store. The misspelt `AddHousStock`
//   is not one of the original's commands (table 0x4abe18) and is ignored.
//
// Goods promised to a carrier on his way (to be fetched, or delivered) are
// counted apart, so two carriers never fetch the same good or fill the same
// room [A: the original does not coordinate its contractors, M 11.10.5.2].
//
// The economy keeps one stock per job-session workplace, in the same order.

STORAGE_CAPACITY_PER_LEVEL :: 100
// Storage buildings take goods below this Type (0x41a2d9 rejects 0x1b).
STORAGE_GOOD_TYPES :: 27
STOCK_TENTHS_MAX :: 0xffff

Good_Mask :: bit_set[0 ..< 32; u32]

House_Stock :: struct {
	// Tenths of a good; a store only ever holds whole goods.
	tenths:   [GOOD_TYPES]int,
	// The most the house stores of each good, in goods; 0 means it takes none.
	capacity: [GOOD_TYPES]int,
	incoming: Good_Mask,
	outgoing: Good_Mask,
	storage:  bool,
	// Goods a carrier is on his way to fetch, and room one is on his way to fill.
	promised_out: [GOOD_TYPES]int,
	promised_in:  [GOOD_TYPES]int,
}

Economy_Report :: struct {
	stock_commands:  int,
	stock_applied:   int,
	unknown_goods:   int,
	unmatched_cells: int,
	// Commands for a good the house has no row for (or Cadaver at a store):
	// dropped, as the original drops them.
	dropped_goods:   int,
	// Commands a store clamped to its capacity.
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

// storage_capacity is how much of each good a storage building holds: Level x
// 100 (0x45d625 `imul ax, 0x64`).
storage_capacity :: proc(houses: ^House_Set, house: int) -> int {
	return houses.houses[house].level * STORAGE_CAPACITY_PER_LEVEL
}

// house_stock_for builds an empty stock with a house type's stores.
house_stock_for :: proc(houses: ^House_Set, house: int) -> House_Stock {
	stock: House_Stock
	if house < 0 || house >= len(houses.houses) { return stock }
	if house_is_storage(houses, house) {
		stock.storage = true
		capacity := storage_capacity(houses, house)
		for good in 0 ..< STORAGE_GOOD_TYPES { stock.capacity[good] = capacity }
		return stock
	}
	definition := &houses.houses[house]
	for row in definition.stocks[:definition.stock_count] {
		stock.capacity[row.good] = max(stock.capacity[row.good], row.capacity)
		if row.incoming { stock.incoming += {row.good} } else { stock.outgoing += {row.good} }
	}
	return stock
}

// stock_units is how many whole goods the house holds (tenths / 10, 0x41a24c).
// Windows and every decision read this, never the tenths.
stock_units :: proc(stock: ^House_Stock, good: int) -> int {
	if good < 0 || good >= GOOD_TYPES { return 0 }
	return stock.tenths[good] / 10
}

// stock_full: the store holds its capacity or more (0x419b44).
stock_full :: proc(stock: ^House_Stock, good: int) -> bool {
	return stock_units(stock, good) >= stock.capacity[good]
}

// stock_room is how many more goods the house takes, after the room already
// promised to carriers on their way.
stock_room :: proc(stock: ^House_Stock, good: int) -> int {
	return max(stock.capacity[good] - stock_units(stock, good) - stock.promised_in[good], 0)
}

// stock_available is how many whole goods may still be taken, after the goods
// already promised to carriers on their way.
stock_available :: proc(stock: ^House_Stock, good: int) -> int {
	return max(stock_units(stock, good) - stock.promised_out[good], 0)
}

// stock_add puts whole goods in and returns how many went in: a store up to its
// capacity (0x41a1b9), any other house as long as it has a row for the good,
// saturating at 0xffff tenths.
stock_add :: proc(stock: ^House_Stock, good, count: int) -> int {
	if good < 0 || good >= GOOD_TYPES || count <= 0 || stock.capacity[good] <= 0 { return 0 }
	added := count
	if stock.storage { added = min(count, max(stock.capacity[good] - stock_units(stock, good), 0)) }
	added = min(added, (STOCK_TENTHS_MAX - stock.tenths[good]) / 10)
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
	begin_needs_world(&economy.needs, session, allocator)
	for place in session.workplaces {
		stock := house_stock_for(houses, place.house)
		if stock.storage { economy.report.storages += 1 } else if stock.outgoing != {} { economy.report.workshops += 1 }
		append(&economy.stocks, stock)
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
	// Per settler: his walker, -1 for none.
	walker_of_settler: [dynamic]int,
	// Per workplace: its door cell (EntryPoint through footprint_cell).
	doors:  [dynamic][2]int,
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
	if workplace < len(economy.stocks) { economy.stocks[workplace] = House_Stock{} }
	if workplace < len(economy.needs.site_value) { economy.needs.site_value[workplace] = 0 }
	if workplace < len(economy.needs.comfort) { economy.needs.comfort[workplace] = {} }
	// The footprint is cleared from the map (0x41e5bd and the landscape layers).
	if economy.has_world && houses != nil && landscape != nil && place.house >= 0 && place.house < len(houses.houses) {
		definition := &houses.houses[place.house]
		if definition.has_temp_landscape {
			if element, found := find_landscape(landscape, definition.temp_landscape); found {
				stamp_area(&economy.grid, landscape, landscape.elements[element].base_area, place.x, place.y, false)
			}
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
}

GROUND_LAND :: u8(2)

destroy_economy :: proc(economy: ^Economy) {
	if economy == nil { return }
	delete(economy.stocks)
	delete(economy.house_closed)
	destroy_needs_world(&economy.needs)
	if economy.has_world {
		destroy_walk_grid(&economy.grid)
		destroy_walker_pool(&economy.pool)
		destroy_resource_field(&economy.resources)
		delete(economy.resource_list)
		delete(economy.walker_of_settler)
		delete(economy.doors)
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

// begin_economy_world builds the walk grid, the resources and a walker for every
// settler. Water blocks, and so does the ground every house and landscape
// object covers (its BaseArea, ground flag bit 0).
begin_economy_world :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, goods: ^Good_Set, world: Economy_World, allocator := context.allocator) {
	economy.grid = make_walk_grid(world.width, world.height, allocator)
	if len(world.ground) == world.width * world.height {
		for flags, i in world.ground {
			if flags & GROUND_LAND == 0 { economy.grid.flags[i] = WALK_BLOCKED }
		}
	}
	if len(world.roads) == world.width * world.height * 2 {
		for i in 0 ..< world.width * world.height {
			value := u16(world.roads[2 * i]) | u16(world.roads[2 * i + 1]) << 8
			if map_road_cell(value) { economy.grid.flags[i] |= WALK_ROAD; economy.road_cells += 1 }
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
			if index, found := find_landscape(set, pile.element); found { is_pile[index] = true }
		}
	}
	for element, i in set.elements {
		if is_pile[i] { continue }
		if lies := economy.resources.lies_as[i]; lies >= 0 { economy.gatherable[lies] = true }
		if yields := economy.resources.yields[i]; yields >= 0 { economy.gatherable[yields] = true }
		_ = element
	}
	for element, i in economy.resources.element {
		if element < 0 { continue }
		stamp_area(&economy.grid, set, set.elements[element].base_area, int(economy.resources.x[i]), int(economy.resources.y[i]), true)
		// What gives a good now, or may once it has grown (a berry bush, grain).
		field := &economy.resources
		if field.lies_as[element] >= 0 || field.yields[element] >= 0 || field.next_grow[element] != -1 { append(&economy.resource_list, i) }
	}
	economy.doors = make([dynamic][2]int, allocator)
	for place in session.workplaces {
		definition := &houses.houses[place.house]
		door := [2]int{place.x, place.y}
		if definition.has_entry {
			door[0], door[1] = footprint_cell(place.x, place.y, definition.entry_x, definition.entry_y)
		}
		append(&economy.doors, door)
		if definition.has_temp_landscape {
			if element, found := find_landscape(set, definition.temp_landscape); found {
				stamp_area(&economy.grid, set, set.elements[element].base_area, place.x, place.y, true)
				// A prayer site: its element's MotivateReligion (needs.odin).
				w := len(economy.doors) - 1
				if w < len(economy.needs.site_value) { economy.needs.site_value[w] = set.elements[element].motivate_religion }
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
		walker.task = Walker_Task{carry = -1, good = -1, source = -1, delivery = -1, resource = -1, workplace = -1, need_house = -1, need_partner = -1, need_resource = -1}
		for &u in walker.task.unreachable { u = -1 }
	}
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
	update_resource_field(&economy.resources, SIM_STEP)
	for i in 0 ..< len(economy.pool.walkers) {
		update_walker_task(economy, session, houses, landscape, i, SIM_STEP)
	}
	update_walkers(&economy.pool, &economy.grid, f32(SIM_STEP))
	if economy.needs.active {
		// Every completed cell step costs food and sleep (0x4122e6), then the
		// periodic needs, gear and house ticks run (needs_world.odin).
		for &walker in economy.pool.walkers { needs_charge_walk(&economy.needs, session, walker.settler, walker.steps_done, walker.road_steps_done) }
		needs_step(&economy.needs, session, economy.stocks[:], SIM_STEP)
		// A settler starved (job_session_kill ran): his walker stops for good and
		// what he carried or had claimed is lost (combat, when it runs, also
		// removes his draw).
		for event in economy.needs.events {
			if event.kind != .Starved || event.index < 0 || event.index >= len(economy.walker_of_settler) { continue }
			economy_release_dead_walker(economy, economy.walker_of_settler[event.index])
		}
	}
	// A felled tree or a picked-up stone changes the ground it covers.
	for change in economy.resources.changes[economy.grid_changes:] {
		x, y := int(economy.resources.x[change.placement]), int(economy.resources.y[change.placement])
		if change.from >= 0 { stamp_area(&economy.grid, landscape, landscape.elements[change.from].base_area, x, y, false) }
		if change.to >= 0 { stamp_area(&economy.grid, landscape, landscape.elements[change.to].base_area, x, y, true) }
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
	walker.task = Walker_Task{carry = -1, good = -1, source = -1, delivery = -1, resource = -1, workplace = -1, need_house = -1, need_partner = -1}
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
