package cultures

// What the economy's walkers do, every sim step. Timed actions count down in
// seconds converted from the original's ticks (production.odin); an action that
// follows another starts with the remainder of the step, so a run of cycles
// takes exactly their summed duration. A settler's role follows from the place
// he holds in the job session:
//
// - **Gatherer**: a worker at a house whose product lies in the landscape (wood,
//   stone, clay, ore, gold, grain, berries; resources.odin). He looks for the
//   nearest resource within his trade's JobWalkRange of his house that gives
//   its product [M 11.10.4.4: outwards from the centre of his working area],
//   walks to it, works it (animation slot 2000; a tree falls, a stone cracks),
//   picks one good up (1002), carries it home, puts it down (1003) and adds
//   rate/10 tenths to the house (0x4572ac), then gains experience (0x4571af).
// - **Producer**: a worker at a workshop (a house with `Stock 0` raw-material
//   rows and a product). Inside, he runs the workshop cycle (production.odin):
//   one whole good of every raw material, cycle_seconds, then the rate's tenths
//   to the first outgoing row and experience (0x456fb5).
// - Neither starts while the product's row is full (stock >= capacity,
//   0x419b44) [I: where the original gates this is not traced]. Without a
//   carrier at his house, he carries products to the nearest storage building
//   himself, and a producer fetches missing raw materials himself
//   [M 11.10.4.2.1, 11.10.4.2.3]; a raw material he brings adds exactly one
//   good (0x457192).
// - **Workshop carrier**: fetches the raw materials the house lacks, from the
//   nearest storage building or workshop that has them, and takes its products
//   to the nearest storage building [M 11.10.5.3.1]. The barracks' carrier
//   fetches its soldiers' goods the same way [M 11.10.5.3.3].
// - **Storage carrier**: collects products from the workplaces round his
//   storage building, nearest first, and stores them there [M 11.10.5.3.2].
// - Carriers gain experience per delivery [A: the code read credits finished
//   cycles and gatherers' deliveries; nothing else was traced to 0x45b6f8].
//
// - **Merchant**: shuttles between his two trading posts with a cart of 10
//   mixed goods (task_merchant_update, economy_merchant.odin).
//
// Everyone else carries one good at a time, carriers included. Goods on their way
// are promised at both ends (economy.odin), so carriers never chase the same
// good [A]. Huntsmen and fishermen (animals and fish), the shepherd (sheep) and
// equipment are not modelled.

// How long a walker who found nothing to do waits before looking again [A],
// and how long anyone takes to put a good into a house or take one out at its
// door (measured, HOUSE_PUT_DOWN_TICKS and HOUSE_PICK_UP_TICKS).
TASK_RETRY_SECONDS :: 2.0
// How long a stationed archer who walks back in hungry stays inside before
// his needs are checked again: long enough for the garrison's first scan and
// one shot (state_ticks, then a swing) [A].
TASK_GUARD_SECONDS :: 5.0

// TASK_CARRY_OUT_AFTER_SECONDS: how long a gatherer, hunter, fisher or
// shepherd must have found nothing to work before he carries his house's goods
// out (task_carry_out_idle). A design value, the computer player's
// ground-memory (180 s): carrying out at the first empty search took food from
// tents near the homes to far stores and cost births (f_005, 150 minutes,
// seeds 1 and 2: 322 and 329 alive against 355 and 368) [O].
TASK_CARRY_OUT_AFTER_SECONDS :: 180.0
TASK_UNLOAD_SECONDS :: HOUSE_PUT_DOWN_TICKS * ORIGINAL_TICK_SECONDS
TASK_TAKE_OUT_SECONDS :: HOUSE_PICK_UP_TICKS * ORIGINAL_TICK_SECONDS
// task.action while a good passes through a house's door: no creature slot, so
// no animation plays, as in the original.
TASK_ACTION_DOOR :: 1
// Resources a gatherer could not reach, remembered so he looks elsewhere.
TASK_UNREACHABLE_MEMORY :: 4

Walker_Role :: enum u8 {
	None,
	Gatherer,
	Producer,
	Workshop_Carrier,
	Storage_Carrier,
	// A woman keeping her home (task 36; needs_housekeeping.odin).
	Housekeeper,
	// A merchant with both trading posts set (task 5; economy_merchant.odin).
	// He has no workplace (task.workplace -1).
	Merchant,
	// The animal trades (economy_hunting.odin): task 11, task 9 at the shore,
	// task 12.
	Hunter,
	Fisher,
	Shepherd,
	// A builder on his site (task 3, builder branch; economy_construction.odin),
	// and one sent to repair a house (task 8; task.workplace is that house).
	Builder,
	Repairer,
	// A builder paving a road order (task 7 Construct_On_Position,
	// economy_roads.odin); no workplace.
	Paver,
	// An archer stationed in a defended house (Guard_House, task 47; SPEC 3.8):
	// he walks in and stays inside, where combat runs his shots
	// (combat_garrison); his needs bring him out as any worker's.
	Guard,
}

// WALKER_ROLES_WITHOUT_HOUSE work with no house of their own to go home to:
// the merchant's trips, the repairer's and the paver's errands. Their work
// counts as work in the needs check (task_need_check).
WALKER_ROLES_WITHOUT_HOUSE :: bit_set[Walker_Role]{.Merchant, .Repairer, .Paver}

Task_Phase :: enum u8 {
	Idle,
	// Walking to his workplace's door.
	Going_Home,
	// Putting down at the door what he brought home (timer).
	Unloading,
	// In his workplace, deciding what to do next or waiting (timer).
	Inside,
	// One workshop cycle (timer).
	Producing,
	To_Resource,
	// Working a resource, waiting for it to land, or picking up its good (timer).
	At_Resource,
	// Walking to a house to fetch a good, then on to the delivery house.
	To_Source,
	To_Delivery,
	// A need errand (economy_needs.odin): walking to it, then doing it (timer).
	Need_Walk,
	Need_Act,
	// A housekeeper's fetch and return (Walker_Task.housework).
	Housework_Walk,
	// A merchant walking to his current post (task.delivery).
	Merchant_Walk,
	// The animal trades and sowing (economy_hunting.odin): walking out, then
	// the work animation with its event (timer).
	Hunt_Walk,
	Hunt_Act,
	Fish_Walk,
	Fish_Act,
	Shear_Walk,
	Shear_Act,
	Sow_Walk,
	Sow_Act,
	// A builder walking to fetch a good (task.good from task.source), walking
	// to his site (with a good or to work), and his BuildHouse (timer).
	Build_Fetch,
	Build_Carry,
	Build_Act,
	// A builder walking to a lying good (task.resource) his site needs, then
	// picking it up (timer).
	Build_Pick,
	// Repair: the walk to the house's entry, then BuildHouse cycles (timer).
	Repair_Walk,
	Repair_Act,
	// Paving: the walk to the road order's cell with a stone, then BuildStreet
	// (timer). The stone is fetched with Build_Fetch / Build_Pick.
	Pave_Walk,
	Pave_Act,
}

Walker_Task :: struct {
	role:      Walker_Role,
	workplace: int,
	phase:     Task_Phase,
	// Seconds left in the phase; at or below 0 it holds the remainder of the
	// step it ran out in.
	timer:     f64,
	// The creature slot the walker plays now (SLOT_WORK, SLOT_PICK_UP,
	// SLOT_PUT_DOWN, SLOT_HOUSEWORK; 0 for none) and its length.
	action:         int,
	action_seconds: f64,
	// The good in his hands, -1 for none.
	carry:     int,
	// The good being fetched, the house it comes from and the house it goes to.
	good:      int,
	source:    int,
	delivery:  int,
	resource:  int,
	unreachable: [TASK_UNREACHABLE_MEMORY]int,
	unreachable_next: int,
	// Pieces of work finished in this role (cycles, deliveries).
	work_done: int,
	// Seconds a gatherer, hunter, fisher or shepherd has found nothing to work
	// in a row (task_carry_out_idle); 0 again once he works.
	nothing_seconds: f64,
	// The need errand under way (economy_needs.odin): what, the house it goes to
	// (-1 for none), the walker he talks to, and whether it is his home.
	need:         Need_Errand,
	need_house:   int,
	need_partner: int,
	need_home:    bool,
	// Its stage once there; a talk's partner cell, facing and next event; the
	// item an Equip fetches; the bush or food pile a meal is picked from (-1).
	need_stage:     Need_Stage,
	need_cell:      [2]int,
	need_direction: int,
	need_event:     int,
	need_gear:      Gear,
	need_resource:  int,
	// Eat! is still on its way to the picked cell (need_cell), where the food
	// search runs (economy_orders.odin).
	need_ordered:   bool,
	// A housekeeper's errand (needs_housekeeping.odin), and her rolls.
	housework:    Housework,
	rolls:        u32,
	// A hunt, catch, shearing or sowing under way (economy_hunting.odin).
	hunt:         Hunt_Task,
}

Economy_Counts :: struct {
	// Goods picked up in the landscape.
	gathered:  [GOOD_TYPES]int,
	// Tenths added to houses by gatherers' deliveries and workshop cycles.
	produced:  [GOOD_TYPES]int,
	// Goods put into storage buildings, and into workshops' incoming stores.
	stored:    [GOOD_TYPES]int,
	supplied:  [GOOD_TYPES]int,
	// Gatherers' deliveries home and finished workshop cycles.
	deliveries: int,
	cycles:     int,
	trips:      int,
	path_failures: int,
	certificates:  int,
	// Merchants' successful visits, and goods they put into stores.
	merchant_visits: int,
	merchant_moved:  [GOOD_TYPES]int,
	// Grain seedlings a farmer sowed, water a well drew, idle notices raised.
	sown:         int,
	well_water:   int,
	idle_notices: int,
	// Construction: goods builders put into sites, deliveries a site refused
	// (dropped as piles), sites finished, repair cycles, goods laid as refund
	// or surplus piles.
	site_deliveries: [GOOD_TYPES]int,
	surplus:         int,
	houses_built:    int,
	repairs:         int,
	// Water holes dug for wells (economy_digging.odin).
	water_holes:     int,
	// Roads (economy_roads.odin): cells ordered, cells paved, stones laid.
	road_orders:     int,
	roads_paved:     int,
	road_stones:     int,
	refunded:        [GOOD_TYPES]int,
	// The shepherds' tries, by player (for the autoplay trace).
	shear:           [MAX_JOB_PLAYERS]Shear_Counts,
}

// Shear_Counts: a player's shepherd searches (task_trade_decide), those that
// found no woolly sheep, walks that failed, arrivals with no woolly sheep on
// his cell, and sheep shorn.
Shear_Counts :: struct {
	searches, none, path_failures, gone, shorn: int,
}

// economy_shear_counts: the player's shear counters, nil for no player.
economy_shear_counts :: proc(economy: ^Economy, workplace: int) -> ^Shear_Counts {
	player := economy_workplace_player(economy, workplace)
	if player < 0 || player >= MAX_JOB_PLAYERS { return nil }
	return &economy.counts.shear[player]
}

// house_gathers_from_land: a house whose product a gatherer finds lying in the
// landscape or working a source there, and which takes no raw materials.
house_gathers_from_land :: proc(economy: ^Economy, workplace: int) -> (good: int, ok: bool) {
	stock := &economy.stocks[workplace]
	if stock.storage || stock.incoming != {} { return -1, false }
	good = house_product(stock)
	if good >= 0 && economy.gatherable[good] { return good, true }
	return -1, false
}

// task_picks: the gatherer stands at a placement that gives his good where it
// stands (a fruit collector at a full fruit tree, resource_picks).
task_picks :: proc(economy: ^Economy, task: ^Walker_Task) -> bool {
	if task.resource < 0 || task.workplace < 0 || task.workplace >= len(economy.stocks) { return false }
	picked := resource_picks(&economy.resources, task.resource)
	if picked < 0 { return false }
	good, gathers := house_gathers_from_land(economy, task.workplace)
	return gathers && good == picked
}

// task_gathers: the role brings its product home from outside (a gatherer, a
// hunter, a fisher, a shepherd) and deposits rate/10 tenths.
task_gathers :: proc(role: Walker_Role) -> bool {
	#partial switch role {
	case .Gatherer, .Hunter, .Fisher, .Shepherd: return true
	}
	return false
}

// house_product is the house's first outgoing row's good (0x419e60), -1 for
// none.
house_product :: proc(stock: ^House_Stock) -> int {
	for good in 0 ..< GOOD_TYPES { if good in stock.outgoing { return good } }
	return -1
}

// The equipment a man fetches for himself and wears out (docs/NEEDS.md, R9
// and R10): wooden tools, iron tools, shoes (goods.cif Type 12, 13, 16 [D]).
GOOD_TOOLS_A :: 12
GOOD_TOOLS_B :: 13
GOOD_SHOES :: 16

// ENOUGH_STOCK_GOODS: the goods a master makes only while his player holds
// fewer than trades.enough_stock of them: the equipment and the military goods
// (a soldier's kit and his beer). Made on, they use up wood, pelts and iron,
// which are finite [O: the user: tools, shoes and military equipment are to be
// made in limited numbers so as not to waste finite resources like iron].
ENOUGH_STOCK_GOODS :: Good_Mask{GOOD_TOOLS_A, GOOD_TOOLS_B, GOOD_SHOES, GOOD_SPEAR, GOOD_BOW, GOOD_SWORD, GOOD_IRON_ARMOUR, GOOD_LEATHER_ARMOUR, GOOD_TUNIC, GOOD_BEER}

// player_goods_held: units of the good in all his standing houses (stores,
// workshops, barracks; not building sites), as his windows add them up.
player_goods_held :: proc(economy: ^Economy, session: ^Job_Session, player, good: int) -> int {
	held := 0
	for &place, w in session.workplaces {
		if place.player != player || place.destroyed || place.building || w >= len(economy.stocks) { continue }
		held += stock_units(&economy.stocks[w], good)
	}
	return held
}

// workshop_has_enough: the settler is a master of his trade, the product is
// one of ENOUGH_STOCK_GOODS, and his player's buildings hold
// trades.enough_stock of it or more. He then starts no cycle and fetches no
// input, and stays in his house until the stock falls below it. A trainee
// works on to his certificate [O: the user: he keeps such buildings staffed,
// lets the worker become a master, and then the master can sit around while
// the faction's stock of his good over all its buildings is high enough].
workshop_has_enough :: proc(economy: ^Economy, session: ^Job_Session, player, settler, product: int) -> bool {
	enough := economy.config.trades.enough_stock
	if enough <= 0 || product < 0 || product not_in ENOUGH_STOCK_GOODS { return false }
	if settler < 0 || settler >= len(session.settlers) || !job_is_master(&session.book, session.settlers[settler].jobs.job) { return false }
	return player_goods_held(economy, session, player, product) >= enough
}

// house_full_output is the first of the house's outputs whose row is full
// (a huntsman's Pelt or Food, a workshop's second product), -1 for none.
house_full_output :: proc(stock: ^House_Stock) -> int {
	for good in 0 ..< GOOD_TYPES {
		if good in stock.outgoing && stock.capacity[good] > 0 && stock_full(stock, good) { return good }
	}
	return -1
}

// walker_role reads what the settler does from his place in the session.
walker_role :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, settler: int) -> (Walker_Role, int) {
	entry := &session.settlers[settler]
	// A woman with a home keeps it (0x457bb2), once the needs run.
	if economy.needs.active && entry.slot != .Worker && entry.slot != .Carrier && housework_keeper(session, settler) && entry.home < len(economy.stocks) {
		return .Housekeeper, entry.home
	}
	// A merchant works once both his posts are set (0x45ab9d tests 0x45c454).
	if entry.jobs.job == JOB_MERCHANT {
		if settler < len(economy.merchants) && merchant_has_posts(&economy.merchants[settler]) { return .Merchant, -1 }
		return .None, -1
	}
	// A builder sent to repair a house (task 8) has no workplace, nor has one
	// paving a road order (task 7).
	if repair := economy_repair_target(economy, settler); repair >= 0 && entry.workplace < 0 { return .Repairer, repair }
	if economy_paving_cell(economy, settler) >= 0 && entry.workplace < 0 { return .Paver, -1 }
	if entry.workplace < 0 || entry.workplace >= len(economy.stocks) { return .None, -1 }
	stock := &economy.stocks[entry.workplace]
	#partial switch entry.slot {
	case .Builder:
		return .Builder, entry.workplace
	case .Carrier:
		return .Workshop_Carrier, entry.workplace
	case .Worker:
		// A soldier holding a worker place is an archer stationed there
		// (0x45abe3: a soldier with a non-barracks house runs Guard_House).
		if settler_is_soldier(session, settler) {
			if house_is_defended(session, entry.workplace) { return .Guard, entry.workplace }
			return .None, -1
		}
		if stock.storage {
			if job_is_carrier(&session.book, entry.jobs.job) { return .Storage_Carrier, entry.workplace }
			return .None, -1
		}
		// The barracks lists the carrier as its own inhabitant.
		if job_is_carrier(&session.book, entry.jobs.job) && stock.incoming != {} { return .Workshop_Carrier, entry.workplace }
		// The Work task picks the animal trades by job (0x456b17), whatever the
		// house (hunter_tent, indians_hunter, maya_hunter ...).
		if stock.outgoing != {} && stock.incoming == {} {
			job := entry.jobs.job
			if job_is_hunter(job) { return .Hunter, entry.workplace }
			if job_is_fisher(job) { return .Fisher, entry.workplace }
			if job_is_shepherd(job) { return .Shepherd, entry.workplace }
		}
		if _, gathers := house_gathers_from_land(economy, entry.workplace); gathers {
			return .Gatherer, entry.workplace
		}
		if stock.incoming != {} && stock.outgoing != {} { return .Producer, entry.workplace }
	}
	return .None, -1
}


// walker_go_inside hides him in a house; walker_go_outside brings him out.
walker_go_inside :: proc(walker: ^Walker, house: int) {
	walker.hidden = true
	walker.inside = house
}

walker_go_outside :: proc(walker: ^Walker) {
	walker.hidden = false
	walker.inside = -1
}

task_send_to_house :: proc(economy: ^Economy, index, workplace: int, phase: Task_Phase) {
	walker := &economy.pool.walkers[index]
	walker_go_outside(walker)
	walker.task.phase = phase
	walker.task.action = 0
	walker.task.timer = 0
	door := economy.doors[workplace]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
}

// task_send_home sends him back to his workplace (a housekeeper to her home).
// A closed house (economy_house_closed: fallen, or below the forced exit) takes
// nobody in, so he does not go: task_house_refused.
task_send_home :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	workplace := economy.pool.walkers[index].task.workplace
	role := economy.pool.walkers[index].task.role
	if workplace < 0 || role == .Builder || role == .Repairer || role == .Paver {
		// No house to go to (a merchant): he decides afresh where he is.
		walker := &economy.pool.walkers[index]
		walker_go_outside(walker)
		walker.task.phase = .Idle
		walker.task.action = 0
		walker.task.timer = 0
		return
	}
	if economy_house_closed(economy, workplace) {
		task_house_refused(economy, session, index)
		return
	}
	task_send_to_house(economy, index, workplace, .Going_Home)
}

// task_house_refused: his workplace (or home) is closed. Outdoors, he takes
// the failure path of a task that could not go in: with the needs running the
// boundary decision first (eat, sleep, talk, pray), else the failed work's
// handler (needs_failed_errand: the social check, a woman's talk, or Waiting,
// after which he tries again); without the needs he waits and tries again.
task_house_refused :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	walker_stop(&economy.pool, index)
	walker_go_outside(walker)
	task.action = 0
	if economy.needs.active && session != nil && walker.settler >= 0 && walker.settler < len(session.settlers) {
		if task_need_check(economy, session, index) { return }
		task_need_fail(economy, session, index, task.role == .Housekeeper ? .Housekeep : .Work)
		return
	}
	task.phase = .Idle
	task.timer = TASK_RETRY_SECONDS
}

// task_at_door times a good passing through a house's door: the step he
// arrives in starts the wait, and it reports true once the wait is over.
task_at_door :: proc(task: ^Walker_Task, seconds, door_seconds: f64) -> bool {
	if task.action != TASK_ACTION_DOOR {
		task.action = TASK_ACTION_DOOR
		task.action_seconds = door_seconds
		task_wait(task, door_seconds)
		return false
	}
	task.timer -= seconds
	return task.timer <= 0
}

// task_wait sets the next timed phase, after the remainder of the last one.
task_wait :: proc(task: ^Walker_Task, seconds: f64) {
	task.timer = min(task.timer, 0) + seconds
}

task_wait_inside :: proc(walker: ^Walker, seconds: f64) {
	walker.task.phase = .Inside
	walker.task.action = 0
	task_wait(&walker.task, seconds)
	walker_go_inside(walker, walker.task.workplace)
}

task_play :: proc(task: ^Walker_Task, slot: int, seconds: f64) {
	task.action = slot
	task.action_seconds = seconds
	task_wait(task, seconds)
}

// task_release gives back whatever the walker had claimed or promised.
task_release :: proc(economy: ^Economy, index: int) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	if task.resource >= 0 && task.resource < len(economy.resources.claimed) && economy.resources.claimed[task.resource] == i32(index) {
		economy.resources.claimed[task.resource] = -1
	}
	task.resource = -1
	if task.good >= 0 {
		// A fetch not yet picked up holds the good at the source; one on its way
		// holds room at the delivery house.
		if (task.phase == .To_Source || task.phase == .Build_Fetch) && task.source >= 0 {
			economy.stocks[task.source].promised_out[task.good] = max(economy.stocks[task.source].promised_out[task.good] - 1, 0)
		}
		if task.delivery >= 0 && (task.phase == .To_Source || task.phase == .To_Delivery) {
			economy.stocks[task.delivery].promised_in[task.good] = max(economy.stocks[task.delivery].promised_in[task.good] - 1, 0)
		}
	}
	task.good = -1
	task.source = -1
	task.delivery = -1
	task_need_release(economy, index)
}

// nearest_storage_with_room is the player's nearest storage building that takes
// another good of this kind, -1 for none.
nearest_storage_with_room :: proc(economy: ^Economy, session: ^Job_Session, player, good, from_x, from_y: int) -> int {
	best, best_distance := -1, max(int)
	for &place, i in session.workplaces {
		if place.player != player || !economy.stocks[i].storage || stock_room(&economy.stocks[i], good) <= 0 { continue }
		door := economy.doors[i]
		distance := cell_distance(from_x, from_y, door[0], door[1])
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// nearest_supply is the player's nearest house other than `except` that can give
// a good: a storage building, or a workplace whose outgoing store holds it.
nearest_supply :: proc(economy: ^Economy, session: ^Job_Session, player, good, except, from_x, from_y: int) -> int {
	best, best_distance := -1, max(int)
	for &place, i in session.workplaces {
		if i == except || place.player != player { continue }
		stock := &economy.stocks[i]
		if !stock.storage && good not_in stock.outgoing { continue }
		// A wet well always gives its water: it is drawn on the spot.
		if stock_available(stock, good) <= 0 && !well_supplies(economy, session, i, good) { continue }
		door := economy.doors[i]
		distance := cell_distance(from_x, from_y, door[0], door[1])
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}

// task_begin_fetch promises a good at the source and room at the delivery house
// and sends the walker to the source.
@(private = "file")
task_begin_fetch :: proc(economy: ^Economy, index, good, source, delivery: int) {
	walker := &economy.pool.walkers[index]
	walker.task.good = good
	walker.task.source = source
	walker.task.delivery = delivery
	economy.stocks[source].promised_out[good] += 1
	economy.stocks[delivery].promised_in[good] += 1
	task_send_to_house(economy, index, source, .To_Source)
}

// task_begin_delivery takes a good out of the walker's own house and carries it
// to the delivery house.
@(private = "file")
task_begin_delivery :: proc(economy: ^Economy, index, good, delivery: int) {
	walker := &economy.pool.walkers[index]
	if stock_take(&economy.stocks[walker.task.workplace], good, 1) != 1 { return }
	walker.task.carry = good
	walker.task.good = good
	walker.task.source = -1
	walker.task.delivery = delivery
	economy.stocks[delivery].promised_in[good] += 1
	task_send_to_house(economy, index, delivery, .To_Delivery)
}

task_remember_unreachable :: proc(task: ^Walker_Task, placement: int) {
	task.unreachable[task.unreachable_next] = placement
	task.unreachable_next = (task.unreachable_next + 1) % TASK_UNREACHABLE_MEMORY
}

// nearest_resource is the nearest unclaimed placement to the centre in the
// work area (house_work_area) that gives the good, -1 for none; none near an enemy the
// player knows of (economy_near_enemy). With `within`, only placements within
// `within_range` steps of one of those cells. `pick` keeps to the good lying
// ready (a felled log, a pile) or to what must be worked first (a standing
// tree, a whole stone). With `spare`, a woodcutter's player's buildings, no
// fruit tree to be worked (resource_fruit_tree) that he spares
// (fruit_tree_spared).
Resource_Pick :: enum { Any, Lying, Standing }

nearest_resource :: proc(economy: ^Economy, task: ^Walker_Task, good, centre_x, centre_y: int, area: ^Work_Area, player := -1, within: [][2]int = nil, within_range := 0, pick := Resource_Pick.Any, spare: ^Building_Ground = nil) -> int {
	field := &economy.resources
	best, best_distance := -1, max(int)
	for i in economy.resource_list {
		if field.claimed[i] >= 0 { continue }
		element := field.element[i]
		if element < 0 || field.timer[i] > 0 { continue }
		lies, yields := int(field.lies_as[element]) == good, int(field.yields[element]) == good
		// A full fruit tree's food is picked where it stands, ready like a ripe
		// bush (resource_picks); the tree's wood is still felled.
		if int(element) < len(field.picks) && int(field.picks[element]) == good { lies = true }
		switch pick {
		case .Any:      if !lies && !yields { continue }
		case .Lying:    if !lies { continue }
		case .Standing: if lies || !yields { continue }
		}
		x, y := int(field.x[i]), int(field.y[i])
		if !work_area_has(area, x, y) { continue }
		if within != nil {
			inside := false
			for c in within { if cell_steps(c[0], c[1], x, y) <= within_range { inside = true; break } }
			if !inside { continue }
		}
		distance := cell_distance(centre_x, centre_y, x, y)
		if distance >= best_distance { continue }
		skip := false
		for u in task.unreachable { if u == i { skip = true } }
		if skip || economy_near_enemy(economy, player, x, y) { continue }
		if spare != nil && !lies && resource_fruit_tree(field, int(element)) && fruit_tree_spared(economy, spare, x, y) { continue }
		best, best_distance = i, distance
	}
	return best
}

// cells_within: one of the cells lies within `steps` cell steps of (x, y).
cells_within :: proc(cells: [][2]int, x, y, steps: int) -> bool {
	for c in cells { if cell_steps(c[0], c[1], x, y) <= steps { return true } }
	return false
}

// Building_Ground: the ground of a player's buildings, standing or being
// built (player_building_ground).
Building_Ground :: struct {
	// Every building of his.
	all:      [][2]int,
	// Without his woodcutters' houses (house_type_gathers wood): the ground
	// the 5-step settlement zone is measured from (woodcutters.settlement_steps).
	settled:  [][2]int,
	// His fruit farms (house_type_picks_fruit).
	orchards: [][2]int,
}

// player_building_ground reads a player's buildings' ground in one pass
// (house_base_cells); a house whose ground is unknown gives its own cell and
// door.
player_building_ground :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, player: int) -> Building_Ground {
	all := make([dynamic][2]int, context.temp_allocator)
	settled := make([dynamic][2]int, context.temp_allocator)
	orchards := make([dynamic][2]int, context.temp_allocator)
	for &place, w in session.workplaces {
		if place.player != player || place.destroyed { continue }
		first := len(all)
		if base := house_base_cells(economy.landscape, houses, place.house, place.x, place.y); len(base) > 0 {
			append(&all, ..base)
		} else {
			append(&all, [2]int{place.x, place.y})
			if w < len(economy.doors) { append(&all, economy.doors[w]) }
		}
		ground := all[first:]
		if !house_type_gathers(economy, houses, place.house, GOOD_WOOD) { append(&settled, ..ground) }
		if house_type_picks_fruit(economy, session, houses, place.house) { append(&orchards, ..ground) }
	}
	return Building_Ground{all = all[:], settled = settled[:], orchards = orchards[:]}
}

// fruit_tree_spared: a woodcutter leaves the fruit tree at (x, y) standing
// (the user's rules; woodcutters.fruit_tree_steps, 10, and settlement_steps,
// 5; fruit_tree_steps -1 turns both off):
//   - within settlement_steps of a building of his other than a woodcutter's
//     house (Building_Ground.settled, fruit farms included) it is felled;
//   - otherwise within fruit_tree_steps of one of his fruit farms it stands
//     (the farm's orchard);
//   - otherwise it is felled only within fruit_tree_steps of any building of
//     his.
fruit_tree_spared :: proc(economy: ^Economy, ground: ^Building_Ground, x, y: int) -> bool {
	trades := &economy.config.trades
	if trades.fruit_tree_steps < 0 { return false }
	if cells_within(ground.settled, x, y, trades.settlement_steps) { return false }
	if cells_within(ground.orchards, x, y, trades.fruit_tree_steps) { return true }
	return !cells_within(ground.all, x, y, trades.fruit_tree_steps)
}

// house_type_picks_fruit: a house of this type is a fruit farm: it gathers
// food from the land (house_type_gathers) and no hunter or fisher works in it,
// whose tents put out food too.
house_type_picks_fruit :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, house: int) -> bool {
	if !house_type_gathers(economy, houses, house, GOOD_FOOD) { return false }
	if house < 0 || house >= len(session.book.houses) { return false }
	for job in session.book.houses[house].inhabitants {
		if job_is_hunter(job) || job_is_fisher(job) { return false }
	}
	return true
}

// house_type_gathers: a house of this type gathers the good from the land:
// like house_gathers_from_land, it takes no raw material and puts out the
// good, read from the type so a site counts too (wood: a woodcutter's tent,
// the Native Americans' woodcutter's lodge; food: a fruit farm, a hunter's or
// a fisher's tent).
house_type_gathers :: proc(economy: ^Economy, houses: ^House_Set, house, good: int) -> bool {
	if houses == nil || house < 0 || house >= len(houses.houses) { return false }
	stock := house_stock_for(houses, house, &economy.config)
	return !stock.storage && stock.incoming == {} && house_product(&stock) == good
}

// farm_field_doors lists the doors of a player's farms, standing or being
// built: the centres of their fields (Trades_Config.farm_field_radius).
farm_field_doors :: proc(economy: ^Economy, session: ^Job_Session, player: int) -> [][2]int {
	doors := make([dynamic][2]int, context.temp_allocator)
	for &place, w in session.workplaces {
		if place.player != player || place.destroyed || place.house < 0 || place.house >= len(session.book.houses) { continue }
		farm := false
		for job in session.book.houses[place.house].inhabitants { if job_is_farmer(job) { farm = true; break } }
		if !farm { continue }
		append(&doors, w < len(economy.doors) ? economy.doors[w] : [2]int{place.x, place.y})
	}
	return doors[:]
}

// nearest_ground_good is, for a store carrier, the nearest unclaimed good
// lying on the ground within `range` steps that his store has room for: a
// felled log (any wood lying) or a goods pile (a refund, a surplus), not a
// ripe bush or a cracked stone, which are gatherers' work. Like nearest_lying
// it leaves alone what lies within reach of one of the player's staffed huts
// that gathers that good, and anything near an enemy he knows of. Returns the
// placement and its cell_distance, -1 for none.
// With `only`, just those goods.
nearest_ground_good :: proc(economy: ^Economy, session: ^Job_Session, task: ^Walker_Task, stock: ^House_Stock, centre_x, centre_y, range, player: int, only: Good_Mask = {}) -> (best, best_distance: int) {
	Hut :: struct { door: [2]int, good: int }
	huts := make([dynamic]Hut, context.temp_allocator)
	for &place, w in session.workplaces {
		if place.player != player || place.building || place.destroyed || place.workers == 0 || w >= len(economy.doors) { continue }
		if gathered, gathers := house_gathers_from_land(economy, w); gathers { append(&huts, Hut{economy.doors[w], gathered}) }
	}
	hut_areas := make([]Work_Area, len(huts), context.temp_allocator)
	for hut, h in huts { hut_areas[h] = work_area_build(economy, hut.door[0], hut.door[1], range) }
	field := &economy.resources
	area := work_area_build(economy, centre_x, centre_y, range)
	best, best_distance = -1, max(int)
	search: for i in economy.resource_list {
		if field.claimed[i] >= 0 || field.timer[i] > 0 { continue }
		element := field.element[i]
		if element < 0 { continue }
		good := int(field.lies_as[element])
		if good < 0 || good >= GOOD_TYPES || stock_room(stock, good) <= 0 { continue }
		if only != {} && good not_in only { continue }
		if good != GOOD_WOOD {
			pile := false
			for k in 0 ..< economy.pile_counts[good] { if int(economy.pile_elements[good][k]) == int(element) { pile = true; break } }
			if !pile { continue }
		}
		x, y := int(field.x[i]), int(field.y[i])
		if !work_area_has(&area, x, y) { continue }
		distance := cell_distance(centre_x, centre_y, x, y)
		if distance >= best_distance { continue }
		for hut, h in huts { if hut.good == good && work_area_has(&hut_areas[h], x, y) { continue search } }
		for u in task.unreachable { if u == i { continue search } }
		if economy_near_enemy(economy, player, x, y) { continue }
		best, best_distance = i, distance
	}
	return
}

// site_short_goods: the building materials the player's sites still need
// (needed - delivered - used, summed over his sites) beyond what his houses
// hold for builders to fetch (a store's goods and a house's products, those
// not promised already).
site_short_goods :: proc(economy: ^Economy, session: ^Job_Session, player: int) -> Good_Mask {
	owed: [CONSTRUCTION_SLOTS]int
	owes := false
	for &place, i in session.workplaces {
		if place.player != player || place.destroyed || i >= len(economy.builds) || !economy.builds[i].building { continue }
		b := &economy.builds[i]
		for slot in 0 ..< CONSTRUCTION_SLOTS {
			if n := b.needed[slot] - b.delivered[slot] - b.used[slot]; n > 0 { owed[slot] += n; owes = true }
		}
	}
	if !owes { return {} }
	held: [CONSTRUCTION_SLOTS]int
	for &place, i in session.workplaces {
		if place.player != player || place.destroyed || i >= len(economy.stocks) { continue }
		stock := &economy.stocks[i]
		for slot in 0 ..< CONSTRUCTION_SLOTS { held[slot] += stock_fetchable(stock, CONSTRUCTION_SLOT_GOODS[slot]) }
	}
	short: Good_Mask
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		if owed[slot] > held[slot] { short += {CONSTRUCTION_SLOT_GOODS[slot]} }
	}
	return short
}

// nearest_lying is the nearest unclaimed placement within `range` cell steps
// of the centre where the good lies ready to pick up (a fallen log, a pile),
// -1 for none. It leaves alone what a gatherer of the player's will fetch
// (none within `range` of one of his staffed huts that gathers the good: a
// woodcutter takes his own felled logs) and anything near an enemy he knows
// of.
nearest_lying :: proc(economy: ^Economy, session: ^Job_Session, task: ^Walker_Task, good, centre_x, centre_y, range, player: int) -> int {
	huts := make([dynamic][2]int, context.temp_allocator)
	for &place, w in session.workplaces {
		if place.player != player || place.building || place.destroyed || place.workers == 0 || w >= len(economy.doors) { continue }
		if gathered, gathers := house_gathers_from_land(economy, w); gathers && gathered == good { append(&huts, economy.doors[w]) }
	}
	hut_areas := make([]Work_Area, len(huts), context.temp_allocator)
	for hut, h in huts { hut_areas[h] = work_area_build(economy, hut[0], hut[1], range) }
	area := work_area_build(economy, centre_x, centre_y, range)
	field := &economy.resources
	best, best_distance := -1, max(int)
	for i in economy.resource_list {
		if field.claimed[i] >= 0 || field.timer[i] > 0 { continue }
		element := field.element[i]
		if element < 0 || int(field.lies_as[element]) != good { continue }
		x, y := int(field.x[i]), int(field.y[i])
		if !work_area_has(&area, x, y) { continue }
		distance := cell_distance(centre_x, centre_y, x, y)
		if distance >= best_distance { continue }
		watched := false
		for &hut_area in hut_areas { if work_area_has(&hut_area, x, y) { watched = true; break } }
		if watched { continue }
		skip := false
		for u in task.unreachable { if u == i { skip = true } }
		if skip || economy_near_enemy(economy, player, x, y) { continue }
		best, best_distance = i, distance
	}
	return best
}

// task_begin_pickup claims a lying good and sends him to pick it up; the
// gatherer's walk and pick-up (To_Resource, At_Resource) bring it home.
task_begin_pickup :: proc(economy: ^Economy, index, placement: int, phase := Task_Phase.To_Resource) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	economy.resources.claimed[placement] = i32(index)
	task.resource = placement
	task.phase = phase
	task.action = 0
	task.timer = 0
	walker_go_outside(walker)
	walker_send(&economy.pool, index, Path_Goal{x = int(economy.resources.x[placement]), y = int(economy.resources.y[placement]), accept_adjacent = true})
}

// task_credit_work gives the settler a finished piece of work's experience
// (job_session_work_done, 0x45b6f8).
task_credit_work :: proc(economy: ^Economy, session: ^Job_Session, index: int) {
	walker := &economy.pool.walkers[index]
	walker.task.work_done += 1
	if job_session_work_done(session, walker.settler) == .Certificate { economy.counts.certificates += 1 }
	// The cycle's food, sleep, conversation and religion cost (0x45b872).
	needs_charge_work(&economy.needs, session, walker.settler)
}

// task_rate is the walker's production rate at his workplace (production.odin).
@(private = "file")
task_rate :: proc(session: ^Job_Session, houses: ^House_Set, settler, workplace: int) -> int {
	definition := &houses.houses[session.workplaces[workplace].house]
	return production_rate(definition, job_has_master_bonus(&session.book, session.settlers[settler].jobs.job))
}

// update_walker_task runs one walker's task for `seconds` (one sim step).
update_walker_task :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, landscape: ^Landscape_Set, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	if walker.ordered || walker.fighting || walker.dead { return }
	role, workplace := walker_role(economy, session, houses, walker.settler)
	if role != task.role || workplace != task.workplace {
		task_release(economy, index)
		walker_stop(&economy.pool, index)
		walker_go_outside(walker)
		carry := task.carry
		task^ = Walker_Task{role = role, workplace = workplace, carry = carry, good = -1, source = -1, delivery = -1, resource = -1, need_house = -1, need_partner = -1, need_resource = -1, rolls = u32(index) + 1, hunt = {animal = -1}}
		for &u in task.unreachable { u = -1 }
		// A builder works outside his site, and a repairer or paver has no
		// house to go home to: they start at their boundary where they stand.
		if role == .None || role == .Builder || role in WALKER_ROLES_WITHOUT_HOUSE { task.phase = .Idle; return }
		task_send_home(economy, session, index)
		return
	}
	if role == .None {
		// An idle builder without a workplace takes an order when his player
		// has one (economy_construction.odin); otherwise, as everyone without
		// a role, he eats, sleeps and talks (economy_needs.odin).
		if construction_idle_builder(economy, session, index) { return }
		task_need_idle(economy, session, index, seconds)
		return
	}
	if task.phase == .Need_Walk || task.phase == .Need_Act {
		task_need_update(economy, session, index, seconds)
		return
	}
	if role == .Builder {
		task_builder_update(economy, session, index, seconds)
		return
	}
	if role == .Repairer {
		task_repair_update(economy, session, index, seconds)
		return
	}
	if role == .Paver {
		task_paver_update(economy, session, index, seconds)
		return
	}
	if role == .Merchant {
		task_merchant_update(economy, session, index, seconds)
		return
	}
	if task.phase == .Housework_Walk {
		task_housework_update(economy, session, index, seconds)
		return
	}
	settler := walker.settler
	player := session.settlers[settler].player
	timing := job_timing(economy, session.settlers[settler].jobs.job)
	if task_trade_phase(task.phase) {
		task_trade_update(economy, session, houses, landscape, index, seconds, timing)
		return
	}
	switch task.phase {
	case .Idle:
		// Waiting outside after a failed walk home, then trying again; a
		// housekeeper decides where she is (task 36 starts from anywhere).
		task.timer -= seconds
		if task.timer > 0 { return }
		if task.role == .Housekeeper { task_housekeeper_decide(economy, session, index); return }
		task_send_home(economy, session, index)
	case .Going_Home:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task.phase = .Idle
			task.timer = TASK_RETRY_SECONDS
			return
		}
		// Closed while he walked there: he does not go in.
		if economy_house_closed(economy, workplace) {
			task_house_refused(economy, session, index)
			return
		}
		if task.carry < 0 {
			// Guard_House scans and shoots (state 1) before it checks his needs
			// (state 2), so a stationed archer who comes back still hungry
			// guards one wait inside before he may leave again.
			if task.role == .Guard {
				task_wait_inside(walker, TASK_GUARD_SECONDS)
				return
			}
			task_wait_inside(walker, 0)
			task_decide(economy, session, houses, index, player, timing)
			return
		}
		task.phase = .Unloading
		task_play(task, SLOT_PUT_DOWN, task_gathers(task.role) ? timing.put_down_seconds : TASK_UNLOAD_SECONDS)
	case .Unloading:
		task.timer -= seconds
		if task.timer > 0 { return }
		stock := &economy.stocks[workplace]
		good := task.carry
		if task_gathers(task.role) && (good == house_product(stock) || good == GOOD_CADAVER) {
			// A gatherer's own product adds rate/10 tenths, unclamped (0x4572ac);
			// a hunter's Cadaver adds them to Pelt and Food (0x4572a3).
			tenths := production_tenths(task_rate(session, houses, settler, workplace))
			trade_deposit(economy, stock, good, tenths)
			economy.counts.deliveries += 1
			task.carry = -1
			task_credit_work(economy, session, index)
		} else if stock_add(stock, good, 1) == 1 {
			task.carry = -1
		} else if target := nearest_storage_with_room(economy, session, player, good, walker.x, walker.y); target >= 0 {
			// What does not fit goes on to a storage building.
			task.good = good
			task.delivery = target
			economy.stocks[target].promised_in[good] += 1
			task_send_to_house(economy, index, target, .To_Delivery)
			return
		}
		task_wait_inside(walker, 0)
		task_decide(economy, session, houses, index, player, timing)
	case .Inside:
		task.timer -= seconds
		if task.timer > 0 { return }
		task_decide(economy, session, houses, index, player, timing)
	case .Producing:
		task.timer -= seconds
		if task.timer > 0 { return }
		stock := &economy.stocks[workplace]
		if product := house_product(stock); product >= 0 {
			tenths := production_tenths(task_rate(session, houses, settler, workplace))
			stock_add_tenths(stock, product, tenths)
			economy.counts.produced[product] += tenths
			stock.made[product] += tenths
		}
		economy.counts.cycles += 1
		task_credit_work(economy, session, index)
		// The next cycle starts in the same step, with this one's remainder.
		task_wait_inside(walker, 0)
		task_decide(economy, session, houses, index, player, timing)
	case .To_Resource:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_remember_unreachable(task, task.resource)
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		// A full fruit tree: the fruit collector picks its fruit (slot 2002,
		// apples) and leaves it standing (resource_picks).
		if task_picks(economy, task) {
			task.phase = .At_Resource
			task_play(task, SLOT_WORK_ALT, timing.has_alt ? timing.alt_seconds : timing.pick_up_seconds)
			return
		}
		good, needs_work := resource_good(&economy.resources, task.resource)
		// A sapling on a reserved spot (clearing_target): he cuts it down as he
		// fells a tree, for no wood (the user's rule).
		if good < 0 && clearing_sapling(economy, int(economy.resources.element[task.resource])) {
			task.phase = .At_Resource
			task_play(task, SLOT_WORK, timing.work_seconds)
			return
		}
		if good < 0 {
			// Someone else emptied it on the way.
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		task.phase = .At_Resource
		if needs_work { task_play(task, SLOT_WORK, timing.work_seconds) } else { task_play(task, SLOT_PICK_UP, timing.pick_up_seconds) }
	case .At_Resource:
		task.timer -= seconds
		if task.timer > 0 { return }
		field := &economy.resources
		placement := task.resource
		if task.action == SLOT_WORK_ALT {
			if picked, ok := resource_pick(field, placement); ok {
				task.carry = picked
				economy.counts.gathered[picked] += 1
				economy.counts.trips += 1
			}
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		if clearing_sapling(economy, int(field.element[placement])) {
			resource_set_element(field, placement, RESOURCE_REMOVED)
			economy.saplings_cut += 1
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		good, needs_work := resource_good(field, placement)
		if needs_work {
			// Worked: a tree falls and lands before its wood can be picked up; a
			// cracked stone lies at once.
			resource_work(field, landscape, placement)
			good, _ = resource_good(field, placement)
			if good < 0 && field.timer[placement] > 0 {
				task.action = 0
				task_wait(task, f64(field.timer[placement]))
				return
			}
		}
		if good < 0 {
			if field.timer[placement] > 0 { task.timer = f64(field.timer[placement]); return }
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		if task.action != SLOT_PICK_UP {
			task_play(task, SLOT_PICK_UP, timing.pick_up_seconds)
			if task.timer > 0 { return }
		}
		if taken, ok := resource_take(field, placement); ok {
			task.carry = taken
			economy.counts.gathered[taken] += 1
			economy.counts.trips += 1
		}
		task_release(economy, index)
		task_send_home(economy, session, index)
	case .To_Source:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		source := &economy.stocks[task.source]
		// At a well (the user's rule, economy_wells.odin): a bucket left there
		// is taken like any good; otherwise he draws himself, which takes
		// longer, one at a time (while another draws he waits his turn at the
		// door), and brings up two: one he carries, one he leaves in the well.
		if source.well {
			if task.action != TASK_ACTION_DOOR && stock_units(source, task.good) == 0 {
				if well_busy(economy, task.source, index) { return }
				source.drawer = index + 1
			}
			drawing := source.drawer == index + 1
			if !task_at_door(task, seconds, drawing ? economy.config.trades.well_draw_seconds : TASK_TAKE_OUT_SECONDS) { return }
			if !drawing {
				// Someone took the bucket first: he draws after all.
				if stock_take(source, task.good, 1) != 1 { task.action, task.timer = 0, 0; return }
			} else {
				source.drawer = 0
				if !well_supplies(economy, session, task.source, task.good) {
					source.promised_out[task.good] = max(source.promised_out[task.good] - 1, 0)
					economy.stocks[task.delivery].promised_in[task.good] = max(economy.stocks[task.delivery].promised_in[task.good] - 1, 0)
					task.good = -1
					task_send_home(economy, session, index)
					return
				}
				economy.counts.well_water += 1
				economy.counts.produced[task.good] += 10
				// The second bucket stays, while the well has room for it.
				if stock_units(source, task.good) < source.capacity[task.good] && stock_add(source, task.good, 1) == 1 {
					economy.counts.produced[task.good] += 10
				}
			}
			source.promised_out[task.good] = max(source.promised_out[task.good] - 1, 0)
			task.carry = task.good
			task.source = -1
			task_send_to_house(economy, index, task.delivery, .To_Delivery)
			return
		}
		if !task_at_door(task, seconds, TASK_TAKE_OUT_SECONDS) { return }
		source.promised_out[task.good] = max(source.promised_out[task.good] - 1, 0)
		if stock_take(source, task.good, 1) != 1 {
			economy.stocks[task.delivery].promised_in[task.good] = max(economy.stocks[task.delivery].promised_in[task.good] - 1, 0)
			task.good = -1
			task_send_home(economy, session, index)
			return
		}
		task.carry = task.good
		task.source = -1
		task_send_to_house(economy, index, task.delivery, .To_Delivery)
	case .To_Delivery:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_release(economy, index)
			task_send_home(economy, session, index)
			return
		}
		if !task_at_door(task, seconds, TASK_UNLOAD_SECONDS) { return }
		target := &economy.stocks[task.delivery]
		target.promised_in[task.good] = max(target.promised_in[task.good] - 1, 0)
		if stock_add(target, task.carry, 1) == 1 {
			if target.storage { economy.counts.stored[task.carry] += 1 } else { economy.counts.supplied[task.carry] += 1 }
			task.carry = -1
			if task.role == .Workshop_Carrier || task.role == .Storage_Carrier { task_credit_work(economy, session, index) }
		}
		task.good = -1
		task.delivery = -1
		economy.counts.trips += 1
		// What did not fit goes home with him and on from there.
		task_send_home(economy, session, index)
	case .Need_Walk, .Need_Act, .Housework_Walk, .Merchant_Walk:
		// Handled above.
	case .Hunt_Walk, .Hunt_Act, .Fish_Walk, .Fish_Act, .Shear_Walk, .Shear_Act, .Sow_Walk, .Sow_Act:
		// task_trade_update, above.
	case .Build_Fetch, .Build_Carry, .Build_Act, .Build_Pick, .Repair_Walk, .Repair_Act, .Pave_Walk, .Pave_Act:
		// task_builder_update / task_repair_update / task_paver_update, above.
	}
}

// task_merchant_update runs a merchant's trips (task 5, economy_merchant.odin):
// at a boundary his needs come first, then he walks to the current post; on
// arrival the exchange is instant, he gains experience, the other post becomes
// current and the next trip starts. A failed walk or a closed post (message
// 0x11) waits TASK_RETRY_SECONDS and tries again.
task_merchant_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	m := economy_merchant(economy, walker.settler)
	if task.phase == .Merchant_Walk {
		if walker.motion != .Standing { return }
		post := task.delivery
		task.delivery = -1
		if !walker.arrived || post < 0 || economy_house_closed(economy, post) || post != m.posts[m.current & 1] {
			if !walker.arrived { economy.counts.path_failures += 1 }
			task.phase = .Idle
			task.timer = TASK_RETRY_SECONDS
			return
		}
		if merchant_visit(economy, m) {
			m.visits += 1
			economy.counts.merchant_visits += 1
			task.work_done += 1
			// One JobEducationValue per visit (0x45b6f8); no work-cycle cost
			// (0x45b872 is task 3's).
			event := job_session_merchant_visit(session, walker.settler)
			if event == .Certificate { economy.counts.certificates += 1 }
			m.current = 1 - (m.current & 1)
		}
		task.phase = .Idle
		task.timer = 0
		return
	}
	// Idle (or anything left from another role): a trip boundary.
	task.timer -= seconds
	if task.timer > 0 { return }
	if task_need_check(economy, session, index) { return }
	post := m.posts[m.current & 1]
	if post < 0 || post >= len(economy.doors) || economy_house_closed(economy, post) {
		task.phase = .Idle
		task.timer = TASK_RETRY_SECONDS
		return
	}
	walker_go_outside(walker)
	task.phase = .Merchant_Walk
	task.action = 0
	task.timer = 0
	task.delivery = post
	door := economy.doors[post]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
}

// task_carry_out_idle: a gatherer, hunter, fisher or shepherd who has found
// nothing to work for TASK_CARRY_OUT_AFTER_SECONDS carries one whole good of
// his house's products to the nearest store, rather than stand idle beside it
// (the user's rule, as for a full row): a house whose ground is spent is
// emptied by its last worker before the computer player tears it down. False
// while the wait is short, when the house holds none or no store takes it.
// Each call is one failed search, followed by a TASK_RETRY_SECONDS wait.
@(private = "file")
task_carry_out_idle :: proc(economy: ^Economy, session: ^Job_Session, index, player: int) -> bool {
	walker := &economy.pool.walkers[index]
	walker.task.nothing_seconds += TASK_RETRY_SECONDS
	if walker.task.nothing_seconds < TASK_CARRY_OUT_AFTER_SECONDS { return false }
	workplace := walker.task.workplace
	if workplace < 0 || workplace >= len(economy.stocks) { return false }
	stock := &economy.stocks[workplace]
	door := economy.doors[workplace]
	for good in 0 ..< GOOD_TYPES {
		if good not_in stock.outgoing || stock_available(stock, good) < 1 { continue }
		if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
			task_begin_delivery(economy, index, good, target)
			return true
		}
	}
	return false
}

// task_salvage_role: a worker's role that carries the goods of a house
// targeted for salvage out (task_carry_out_salvage).
task_salvage_role :: proc(role: Walker_Role) -> bool {
	#partial switch role {
	case .Hunter, .Fisher, .Shepherd, .Gatherer, .Producer, .Workshop_Carrier: return true
	}
	return false
}

// task_carry_out_salvage: a worker of a house targeted for salvage carries one
// of its goods, whatever its row, to the nearest store with room; false when
// nothing is left to take or no store takes it.
task_carry_out_salvage :: proc(economy: ^Economy, session: ^Job_Session, index, player: int) -> bool {
	workplace := economy.pool.walkers[index].task.workplace
	if workplace < 0 || workplace >= len(economy.stocks) { return false }
	stock := &economy.stocks[workplace]
	door := economy.doors[workplace]
	for good in 0 ..< GOOD_TYPES {
		if stock_available(stock, good) < 1 { continue }
		if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
			task_begin_delivery(economy, index, good, target)
			return true
		}
	}
	return false
}

// salvage_supply: the nearest house of the player's targeted for salvage
// (economy_salvage) whose door lies in the store's reach, and a good in it the
// store takes, whatever its row, not promised to another carrier; -1 for none.
salvage_supply :: proc(economy: ^Economy, session: ^Job_Session, player, store: int, stock: ^House_Stock, x, y: int, area: ^Work_Area) -> (source, good: int) {
	source, good = -1, -1
	best := max(int)
	for on, w in economy.salvage {
		if !on || w == store || w >= len(session.workplaces) || w >= len(economy.stocks) || w >= len(economy.doors) { continue }
		place := &session.workplaces[w]
		if place.player != player || place.destroyed || place.building { continue }
		d := economy.doors[w]
		if !work_area_has(area, d[0], d[1]) { continue }
		distance := cell_distance(x, y, d[0], d[1])
		if distance >= best { continue }
		other := &economy.stocks[w]
		for g in 0 ..< GOOD_TYPES {
			if stock_available(other, g) <= 0 || stock_room(stock, g) <= 0 { continue }
			source, good, best = w, g, distance
			break
		}
	}
	return
}

// nearest_salvage_pile: the nearest unclaimed refund pile in the store's reach
// that lies by a spot where a house of the player's targeted for salvage came
// down (within construction.refund_reach + 1 of it), of a good the store
// takes; -1 for none. A spot with no pile left by it is dropped.
nearest_salvage_pile :: proc(economy: ^Economy, task: ^Walker_Task, stock: ^House_Stock, x, y: int, area: ^Work_Area, player: int) -> int {
	spots := make([dynamic]int, context.temp_allocator)
	for s, i in economy.salvage_spots { if s.player == player { append(&spots, i) } }
	if len(spots) == 0 { return -1 }
	reach := economy.config.construction.refund_reach + 1
	left := make([]bool, len(spots), context.temp_allocator)
	field := &economy.resources
	best, best_distance := -1, max(int)
	search: for i in economy.resource_list {
		element := field.element[i]
		if element < 0 { continue }
		good := int(field.lies_as[element])
		if good < 0 || good >= GOOD_TYPES { continue }
		pile := false
		for k in 0 ..< economy.pile_counts[good] { if int(economy.pile_elements[good][k]) == int(element) { pile = true; break } }
		if !pile { continue }
		px, py := int(field.x[i]), int(field.y[i])
		near := false
		for s, k in spots {
			spot := economy.salvage_spots[s]
			if cell_steps(px, py, spot.x, spot.y) <= reach { left[k], near = true, true }
		}
		if !near || field.claimed[i] >= 0 || field.timer[i] > 0 || stock_room(stock, good) <= 0 { continue }
		if !work_area_has(area, px, py) { continue }
		distance := cell_distance(x, y, px, py)
		if distance >= best_distance { continue }
		for u in task.unreachable { if u == i { continue search } }
		if economy_near_enemy(economy, player, px, py) { continue }
		best, best_distance = i, distance
	}
	// A spot with nothing left by it goes (from the back, so the indices hold).
	for k := len(spots) - 1; k >= 0; k -= 1 {
		if !left[k] { ordered_remove(&economy.salvage_spots, spots[k]) }
	}
	return best
}

// task_decide picks a walker's next errand while he is in his house.
@(private = "file")
task_decide :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, index, player: int, timing: Walker_Timing) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	workplace := task.workplace
	stock := &economy.stocks[workplace]
	door := economy.doors[workplace]
	// Between tasks his needs come first (0x45a4e4): eat, sleep, talk or pray,
	// and the religion gate on work.
	if task.role != .Housekeeper && task_need_check(economy, session, index) { return }
	// Still holding a good no house took (a store whose room or limit filled while
	// he walked): he keeps it and tries to put it away again, here or at another
	// store, instead of starting an errand that would drop it.
	if task.carry >= 0 && task.role != .Housekeeper {
		task.phase = .Unloading
		task.action = 0
		task_wait(task, TASK_RETRY_SECONDS)
		walker_go_inside(walker, workplace)
		return
	}
	// A house his player targets for salvage (Command_Salvage): its workers
	// carry its goods out, whatever row they lie in, to the nearest store with
	// room, and do no other work (the user's rule).
	if economy_salvage(economy, workplace) && task_salvage_role(task.role) {
		if task_carry_out_salvage(economy, session, index, player) { return }
		task_wait_inside(walker, TASK_RETRY_SECONDS)
		return
	}
	switch task.role {
	case .Housekeeper:
		task_housekeeper_decide(economy, session, index)
	case .None, .Merchant, .Builder, .Repairer, .Paver:
	case .Guard:
		// Guard_House state 2: inside until food or rest calls him out.
		if task_guard_leaves(economy, session, index) { return }
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	case .Hunter, .Fisher, .Shepherd:
		// Any full output row stops him. A huntsman's kill fills two rows
		// (Pelt and Food, trade_deposit), so either full one stops him and is
		// the one he carries away; else pelts piled up past their row while
		// the food was taken (whether the original tests the Pelt row is
		// untraced, animal_trades.md open questions; the engine's rule [I]).
		// He carries a load to the store himself, carrier or not, rather
		// than stand idle (the user's rule for every worker; the original
		// leaves it to the carrier [U]).
		if good := house_full_output(stock); good >= 0 {
			if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
				task_begin_delivery(economy, index, good, target)
				return
			}
			task_wait_inside(walker, TASK_RETRY_SECONDS)
			return
		}
		if task_trade_decide(economy, session, houses, index, timing) { task.nothing_seconds = 0; return }
		if task_carry_out_idle(economy, session, index, player) { return }
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	case .Gatherer:
		good, _ := house_gathers_from_land(economy, workplace)
		if stock_full(stock, good) {
			if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
				task_begin_delivery(economy, index, good, target)
				return
			}
			// Nowhere to put his grain: a farmer sows instead of standing idle,
			// so the fields are grown when the stores take grain again (the
			// user's rule; the original's farmer waits like every gatherer [I]).
			if job_is_farmer(session.settlers[walker.settler].jobs.job) && task_sow_begin(economy, economy.landscape, index, timing) { return }
			task_wait_inside(walker, TASK_RETRY_SECONDS)
			return
		}
		// A spot his player reserved for a house goes before anything: what
		// gives his good on it, or for a woodcutter the trees nearest it while
		// he cuts his way in (the user's rule, economy_clearing.odin).
		if good >= 0 {
			if target, on_spot := clearing_target(economy, session, houses, task, player, workplace, good, door[0], door[1], timing.search_steps); target >= 0 {
				if player >= 0 && player < MAX_JOB_PLAYERS { economy.clearing_picks[player][on_spot ? 0 : 1] += 1 }
				task.nothing_seconds = 0
				economy.resources.claimed[target] = i32(index)
				task.resource = target
				task.phase = .To_Resource
				task.action = 0
				walker_go_outside(walker)
				walker_send(&economy.pool, index, Path_Goal{x = int(economy.resources.x[target]), y = int(economy.resources.y[target]), accept_adjacent = true})
				return
			}
		}
		// What still stands to be worked: a woodcutter fells the trees on his
		// player's farm fields in his reach first, so forest does not take a
		// field (the user's rule [A]). He leaves standing the fruit trees far
		// from his player's buildings and those in a fruit farm's orchard
		// (fruit_tree_spared). His work area takes in the parts of his player's
		// settlement it touches (house_work_area). Both are the user's rules.
		trades := &economy.config.trades
		ground: Building_Ground
		spare: ^Building_Ground
		if good == GOOD_WOOD && (trades.fruit_tree_steps >= 0 || trades.settlement_steps > 0) { ground = player_building_ground(economy, session, houses, player) }
		if good == GOOD_WOOD && trades.fruit_tree_steps >= 0 { spare = &ground }
		area := house_work_area(economy, session, houses, workplace, door[0], door[1], timing.search_steps, &ground)
		standing := -1
		if good == GOOD_WOOD && trades.farm_field_radius > 0 {
			if fields := farm_field_doors(economy, session, player); len(fields) > 0 {
				standing = nearest_resource(economy, task, good, door[0], door[1], &area, player, fields, trades.farm_field_radius, .Standing, spare)
			}
		}
		if standing < 0 { standing = nearest_resource(economy, task, good, door[0], door[1], &area, player, pick = .Standing, spare = spare) }
		// What already lies on the ground (a felled log, a pile) goes first unless
		// it lies more than ground_bonus_steps farther (the user's rule [A]).
		placement := standing
		if lying := nearest_resource(economy, task, good, door[0], door[1], &area, player, pick = .Lying); lying >= 0 {
			field := &economy.resources
			lying_distance := cell_distance(door[0], door[1], int(field.x[lying]), int(field.y[lying]))
			standing_distance := standing >= 0 ? cell_distance(door[0], door[1], int(field.x[standing]), int(field.y[standing])) : max(int) / 2
			if lying_distance <= standing_distance + trades.ground_bonus_steps * PATH_COST_ROW { placement = lying }
		}
		if placement < 0 {
			// No ripe grain in reach: the farmer sows (search kind 7, 0x453c2e).
			if job_is_farmer(session.settlers[walker.settler].jobs.job) && task_sow_begin(economy, economy.landscape, index, timing) { task.nothing_seconds = 0; return }
			if task_carry_out_idle(economy, session, index, player) { return }
			task_wait_inside(walker, TASK_RETRY_SECONDS)
			return
		}
		task.nothing_seconds = 0
		economy.resources.claimed[placement] = i32(index)
		task.resource = placement
		task.phase = .To_Resource
		task.action = 0
		walker_go_outside(walker)
		walker_send(&economy.pool, index, Path_Goal{x = int(economy.resources.x[placement]), y = int(economy.resources.y[placement]), accept_adjacent = true})
	case .Producer:
		product := house_product(stock)
		missing := -1
		for good in 0 ..< GOOD_TYPES {
			if good in stock.incoming && stock_units(stock, good) < 1 { missing = good; break }
		}
		// A master whose player holds enough of his product rests in the house
		// (workshop_has_enough); a full row is still carried out below.
		enough := workshop_has_enough(economy, session, player, walker.settler, product)
		if product >= 0 && !enough && !stock_full(stock, product) && missing < 0 {
			// One whole good of every raw material (0x45473f).
			for good in 0 ..< GOOD_TYPES { if good in stock.incoming { stock_take(stock, good, 1) } }
			task.phase = .Producing
			task_play(task, SLOT_HOUSEWORK, timing.cycle_seconds)
			walker_go_inside(walker, workplace)
			return
		}
		// A full output row: he carries one to the store himself, carrier or
		// not (the user's rule, as for the trades above).
		if full := house_full_output(stock); full >= 0 {
			if target := nearest_storage_with_room(economy, session, player, full, door[0], door[1]); target >= 0 {
				task_begin_delivery(economy, index, full, target)
				return
			}
		}
		if enough {
			task_wait_inside(walker, TASK_RETRY_SECONDS)
			return
		}
		// A missing input nobody is bringing (no carrier on his way with
		// one): he fetches it himself, carrier in the house or not. Every
		// missing input is looked at, not only the first: a bakery with no
		// flour and no water whose carrier brings the flour has its baker
		// fetch the water (the user's rule).
		if missing >= 0 {
			for good in 0 ..< GOOD_TYPES {
				if good not_in stock.incoming || stock_units(stock, good) >= 1 { continue }
				if stock.promised_in[good] > 0 || stock_room(stock, good) <= 0 { continue }
				if source := nearest_supply(economy, session, player, good, workplace, door[0], door[1]); source >= 0 {
					task_begin_fetch(economy, index, good, source, workplace)
					return
				}
			}
		}
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	case .Workshop_Carrier:
		// An empty raw-material store first, then the products, then topping up.
		// Among the inputs he always fetches the one the house has least of
		// (in stock plus on its way; ties to the lowest good id), so a bakery
		// with 9 flour and 1 water gets water (the user's rule; the original's
		// order is untraced). The carrier of a house without inputs (a
		// woodcutter's hut) only takes its output to a store: he never picks up
		// goods on the ground, which are the gatherer's and the store carriers'
		// (the user's rule).
		for pass in 0 ..< 2 {
			tried: Good_Mask
			for {
				best, best_supply := -1, max(int)
				for good in 0 ..< GOOD_TYPES {
					if good not_in stock.incoming || good in tried || stock_room(stock, good) <= 0 { continue }
					supply := stock_units(stock, good) + stock.promised_in[good]
					if pass == 0 && supply > 0 { continue }
					if supply < best_supply { best, best_supply = good, supply }
				}
				if best < 0 { break }
				tried += {best}
				if source := nearest_supply(economy, session, player, best, workplace, door[0], door[1]); source >= 0 {
					task_begin_fetch(economy, index, best, source, workplace)
					return
				}
			}
			if pass == 0 {
				for good in 0 ..< GOOD_TYPES {
					if good not_in stock.outgoing || stock_available(stock, good) <= 0 { continue }
					if target := nearest_storage_with_room(economy, session, player, good, door[0], door[1]); target >= 0 {
						task_begin_delivery(economy, index, good, target)
						return
					}
				}
			}
		}
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	case .Storage_Carrier:
		store_area := work_area_build(economy, door[0], door[1], timing.search_steps)
		// Salvage before anything else (the user's rule): the goods of a house
		// of his targeted for salvage (Command_Salvage), whatever row they lie
		// in, the nearest house first; then the refund piles of one that came
		// down, whatever their goods. Both within his reach, as every fetch.
		if source, good := salvage_supply(economy, session, player, workplace, stock, door[0], door[1], &store_area); source >= 0 {
			task_begin_fetch(economy, index, good, source, workplace)
			return
		}
		if pile := nearest_salvage_pile(economy, task, stock, door[0], door[1], &store_area, player); pile >= 0 {
			task_begin_pickup(economy, index, pile)
			return
		}
		// A store without wood: a fallen log first, before the houses' goods,
		// or a tribe that starts with none never gets its first hut built
		// (the user's rule).
		if stock_units(stock, GOOD_WOOD) == 0 && stock_room(stock, GOOD_WOOD) > 0 {
			if placement := nearest_lying(economy, session, task, GOOD_WOOD, door[0], door[1], timing.search_steps, player); placement >= 0 {
				task_begin_pickup(economy, index, placement)
				return
			}
		}
		// A building material his sites need beyond what his houses hold, lying
		// within reach (a refund pile): first, before the nearest log and the
		// houses' goods (the user's rule). Pelts refunded by a torn-down house
		// otherwise lay for 30 minutes while carriers took logs nearer the
		// store [O: autoplay f_005 seed 1, research/ai/pelt_salvage.md].
		if short := site_short_goods(economy, session, player); short != {} {
			if ground, _ := nearest_ground_good(economy, session, task, stock, door[0], door[1], timing.search_steps, player, short); ground >= 0 {
				task_begin_pickup(economy, index, ground)
				return
			}
		}
		// Nearest first [M 11.10.5.3.2], except that a house whose output row
		// is nearly full goes before every other, the one with the least room
		// first (the user's rule, near_full_room).
		best, best_good, best_distance := -1, -1, max(int)
		best_room := max(int)
		near_full := economy.config.trades.near_full_room
		for &place, i in session.workplaces {
			if place.player != player || i == workplace { continue }
			other := &economy.stocks[i]
			// A well's buckets stay at the well for whoever needs water.
			if other.storage || other.well || other.outgoing == {} { continue }
			other_door := economy.doors[i]
			if !work_area_has(&store_area, other_door[0], other_door[1]) { continue }
			distance := cell_distance(door[0], door[1], other_door[0], other_door[1])
			for good in 0 ..< GOOD_TYPES {
				if good not_in other.outgoing || stock_available(other, good) <= 0 || stock_room(stock, good) <= 0 { continue }
				room := store_output_room(other, good)
				// A row without a capacity never stops its house.
				if room > near_full || other.capacity[good] <= 0 { room = max(int) }
				if room < best_room || (room == best_room && distance < best_distance) {
					best, best_good, best_distance, best_room = i, good, distance, room
				}
			}
		}
		// A good lying on the ground (a felled log, a goods pile) goes before a
		// house's goods unless it lies more than ground_bonus_steps farther, and when nothing is to be collected (the user's rules; the
		// original's carriers take only from houses [I]). A nearly full house
		// goes before it.
		ground, ground_distance := nearest_ground_good(economy, session, task, stock, door[0], door[1], timing.search_steps, player)
		bonus := economy.config.trades.ground_bonus_steps * PATH_COST_ROW
		if ground >= 0 && (best < 0 || (best_room == max(int) && ground_distance <= best_distance + bonus)) {
			task_begin_pickup(economy, index, ground)
			return
		}
		if best >= 0 {
			task_begin_fetch(economy, index, best_good, best, workplace)
			return
		}
		task_wait_inside(walker, TASK_RETRY_SECONDS)
	}
}
