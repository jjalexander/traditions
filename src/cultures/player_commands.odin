package cultures

// The player command layer (docs/AI.md): every order a player can give his
// tribe, as one value, and player_command_apply, which checks it exactly as
// the windows do before they act and then carries it out. The human's windows
// (viewer_settler_gui.odin, viewer_house_gui.odin, viewer_jobs.odin,
// viewer_combat.odin) and the computer players (computer_player.odin) give
// their orders only through it, so both play by the same rules: a player
// orders only his own living settlers, to his own standing houses, and only
// what the windows offer that settler.
//
// What the UI does around an order (notices, target picking, opening the
// school's course list, halting a running walk) stays in the viewer; this file
// knows nothing of the window, so the tests drive it with a bare session.

// Player_World is what the commands act on, borrowed from the running mission.
// A nil economy or combat state refuses the commands that need it.
Player_World :: struct {
	session:       ^Job_Session,
	economy:       ^Economy,
	combat_state:  ^Combat_State,
	combat_config: ^Combat_Config,
	// Every settler's combat body, refreshed by the caller before the order.
	bodies:        []Combat_Body,
	// The walk order (viewer_order_move_draw in the game); nil refuses Go to.
	walk:          proc(user: rawptr, settler, x, y: int) -> bool,
	walk_user:     rawptr,
	// The house types (construction); nil refuses Place site.
	houses:        ^House_Set,
	// Told after a site was placed or a house demolished, so the game adds or
	// drops its draw and combat house (viewer_construction.odin); may be nil.
	houses_changed: proc(user: rawptr),
	houses_user:    rawptr,
}

// Place a building site (the build window, then a click on the map; command
// 49 with finished = 0): `house` is the house type's index in houses.cif.
Command_Place_Site :: struct {
	house, x, y: int,
}

// Reserve a spot for a house where only trees and logs stand in its way, so
// his woodcutters clear it first (economy_clearing.odin); a computer player's
// order, which the original's human cannot give [O: the user]. A
// Command_Place_Site at the same anchor ends the reservation.
Command_Plan_Site :: struct {
	house, x, y: int,
}

// Drop a reservation of his (Command_Plan_Site) at that anchor.
Command_Cancel_Plan :: struct {
	x, y: int,
}

// Plan a road ("Build a road", command 47 with kind 1): his road orders on
// every cell of the walking path from (x0, y0) to (x1, y1), which his idle
// builders pave with stone (economy_roads.odin).
Command_Plan_Road :: struct {
	x0, y0, x1, y1: int,
}

// Take his road order off a cell (command 48).
Command_Cancel_Road :: struct {
	x, y: int,
}

// Demolish ("Burn house", command 46) a house or building site of his.
Command_Demolish :: struct {
	workplace: int,
}

// Target a finished house of his for salvage (on), or take the target off: a
// computer player's order before it tears the house down, which the
// original's human cannot give. While targeted its workers carry its goods
// out instead of working and his store carriers empty it first; once it comes
// down, they pick its refund piles up first (economy_salvage, the user's rule).
Command_Salvage :: struct {
	workplace: int,
	on:        bool,
}

// Send a builder to repair a damaged finished house (command 30 on it).
Command_Repair :: struct {
	settler, workplace: int,
}

// Change trade (key B, ring 103, the Change Trade list): `job` must be a row
// of his list; his current trade changes nothing.
Command_Change_Trade :: struct {
	settler, job: int,
}

// Assign workplace (key E, ring 101, then a click on one of his houses). A
// school is not a workplace: there the window opens the course list
// (Command_Enroll).
Command_Assign_Workplace :: struct {
	settler, workplace: int,
}

// Detach workplace (ring 105, offered while he has one).
Command_Detach_Workplace :: struct {
	settler: int,
}

// Study at school: the course list after Assign workplace on a school, or a
// course row of the school's window with the pupil chosen. `trainee` is the
// trainee job the course leads to.
Command_Enroll :: struct {
	settler, school, trainee: int,
}

// Spend a bonus point (keys 1-4, the settler window's + buttons).
Command_Spend_Bonus :: struct {
	settler:        int,
	characteristic: Characteristic,
}

// Go to (ring 110, or a right-click on the ground): a walk to a map cell.
Command_Go_To :: struct {
	settler, x, y: int,
}

// A merchant's trading post (ring 158/159, then a click on one of his stores).
Command_Assign_Post :: struct {
	settler, slot, workplace: int,
}

// Clear a merchant's trading post (ring 160/161, offered while it is set).
Command_Clear_Post :: struct {
	settler, slot: int,
}

// A soldier's attack on a creature (right-click on it with him selected).
Command_Attack :: struct {
	settler, target: int,
}

// A soldier's attack on a house (right-click on it with him selected).
Command_Attack_House :: struct {
	settler, workplace: int,
}

// His own attitude toward another player falls to the enemy line, so his
// soldiers may attack that player's people and houses. The original's
// computer player does this before it attacks a player (0x45f640 sets
// rel[AI][q] = 30, docs/research/ai/computer_player.md §5.4).
Command_Declare_War :: struct {
	target: int,
}

// A storage window button: required or minimum, by 1 or 10 (Shift).
Command_Store_Policy :: struct {
	workplace, good: int,
	command:         Store_Command,
	step:            int,
}

// Eat! (ring 108, then a click on the ground; order 0x12): a soldier or scout
// walks to the cell and eats the nearest food from there (task 31).
Command_Eat :: struct {
	settler, x, y: int,
}

// Sleep! (ring 115; order 0x13): a soldier or scout leaves what he does and
// naps at once.
Command_Sleep :: struct {
	settler: int,
}

// Assign a home (ring 100, then a click on one of his dwellings; set_home):
// he moves in with his spouse and child.
Command_Assign_Home :: struct {
	settler, home: int,
}

// Detach a home (ring 104, offered while he has one; leave_home).
Command_Detach_Home :: struct {
	settler: int,
}

// Look for spouse (ring 112; order 0x1d, task 26).
Command_Search_Spouse :: struct {
	settler: int,
}

// Give birth to a boy or a girl (ring 107 / 109; order 0x1f): the order her
// housekeeping carries out (H+0x22).
Command_Give_Birth :: struct {
	settler: int,
	boy:     bool,
}

// A barracks window row for a recruit inside (command 0x415e03): options 0..8
// arm and promote, 9 beer, 10 release to civilian life, 11 leave the
// barracks (Barracks_Option). Recruiting is Assign workplace on the barracks.
Command_Barracks :: struct {
	settler, workplace, option: int,
}

Player_Command :: union {
	Command_Change_Trade,
	Command_Assign_Workplace,
	Command_Detach_Workplace,
	Command_Enroll,
	Command_Spend_Bonus,
	Command_Go_To,
	Command_Assign_Post,
	Command_Clear_Post,
	Command_Attack,
	Command_Attack_House,
	Command_Declare_War,
	Command_Store_Policy,
	Command_Eat,
	Command_Sleep,
	Command_Assign_Home,
	Command_Detach_Home,
	Command_Search_Spouse,
	Command_Give_Birth,
	Command_Barracks,
	Command_Place_Site,
	Command_Plan_Site,
	Command_Cancel_Plan,
	Command_Plan_Road,
	Command_Cancel_Road,
	Command_Demolish,
	Command_Salvage,
	Command_Repair,
}

// Command_Refusal says why an order was not carried out; None when it was.
Command_Refusal :: enum u8 {
	None,
	No_Command,
	No_Session,
	// The settler or house index names nothing.
	No_Settler,
	No_House,
	// Another player's settler or house.
	Not_Yours,
	Dead,
	// The windows do not offer it to him: women, children and soldiers take no
	// trade; only men who are not scouts or merchants take a workplace.
	Takes_No_Trade,
	Takes_No_Workplace,
	// The trade is not a row of his Change Trade list.
	Not_Offered,
	Wrong_Trade,
	Full,
	Not_A_School,
	// Assign workplace on a school opens the course list: use Command_Enroll.
	Is_A_School,
	Cannot_Study,
	No_Workplace,
	No_Bonus_Point,
	// Children take no Go to.
	Child,
	Cannot_Walk,
	Not_A_Merchant,
	Bad_Slot,
	Not_A_Store,
	Already_A_Post,
	// The ring offers Assign only for an empty post and Clear only for a set one.
	Post_Set,
	No_Post,
	Bad_Step,
	// The button changed nothing (at its limit).
	No_Change,
	No_Economy,
	No_Combat,
	Attack_Refused,
	// The peace treaty's first minutes (combat_peace): no attack, no war.
	Peace_Treaty,
	// Eat! and Sleep! are offered only to directly controlled types (WalkOn
	// 256: soldiers and scouts); Sleep! not while Sleep runs.
	Not_Controlled,
	Asleep,
	// Homes: a dwelling with room for him (0x419c27); Detach needs a home.
	Not_A_Dwelling,
	No_Room,
	No_Home,
	// Look for spouse: an adult (Child), single, not a soldier; nobody
	// eligible within the radius (task 26 fails at once).
	Married,
	Is_Soldier,
	Nobody_Found,
	// Give birth: alive, an adult woman, married, with a home, no child
	// (0x412adf).
	Not_Fertile,
	// The barracks rows: a recruit inside the barracks; the row the window
	// offers him; the goods in its stock.
	Not_A_Barracks,
	Not_Inside,
	Bad_Option,
	Missing_Goods,
	// Construction (construction_check_place, in the preview's order): not in
	// his build window; off the map; not a lattice cell; the type has no
	// footprint; a well without water; the ExtendedArea not buildable or
	// covered; the BaseArea covered; too steep; no own creature within 40.
	Not_In_Menu,
	Off_Map,
	Bad_Anchor,
	No_Footprint,
	No_Water,
	Ground_Blocked,
	Area_Blocked,
	Too_Steep,
	Too_Far,
	// A building site is no workplace, home or store; only builders go in.
	Under_Construction,
	Not_A_Builder,
	// Repair: the house is at full condition.
	Not_Damaged,
	// Roads: no order of his on that cell to take off; no cell of the line
	// could take an order (all ordered, roads, unpavable, or his 100 used).
	No_Road_Order,
	No_Road_Cell,
}

// The barracks window's rows (0x4ab0c8; combat/data.md §7).
Barracks_Option :: enum {
	Archer_1,
	Archer_2,
	Archer_3,
	Swordsman_1,
	Swordsman_2,
	Swordsman_3,
	Spearman_1,
	Spearman_2,
	Spearman_3,
	Beer,
	Release,
	Leave,
}

// One row of the barracks table: up to two goods and counts, the job it
// gives (-1 none), and the job it needs (BARRACKS_ANY_CIVILIAN: any
// non-soldier; BARRACKS_ANYONE: anyone).
Barracks_Row :: struct {
	good:     [2]int,
	count:    [2]int,
	new_job:  int,
	need_job: int,
}

BARRACKS_ANY_CIVILIAN :: -1
BARRACKS_ANYONE :: -2
GOOD_GOLD :: 11
GOOD_LEATHER_ARMOUR :: 14
GOOD_TUNIC :: 15
GOOD_SPEAR :: 20
GOOD_BOW :: 21
GOOD_SWORD :: 22
GOOD_IRON_ARMOUR :: 23
GOOD_BEER :: 26

// The table at 0x4ab0c8 [V, combat/data.md §7, ranged_verify.md C24]. The
// executor does not read the required job; the window offers only the rows
// it allows, and the command checks it as the window does.
BARRACKS_ROWS := [Barracks_Option]Barracks_Row{
	.Archer_1    = {good = {GOOD_BOW, GOOD_TUNIC}, count = {1, 1}, new_job = 79, need_job = BARRACKS_ANY_CIVILIAN},
	.Archer_2    = {good = {GOOD_GOLD, -1}, count = {2, 0}, new_job = 80, need_job = 79},
	.Archer_3    = {good = {GOOD_GOLD, -1}, count = {2, 0}, new_job = 81, need_job = 80},
	.Swordsman_1 = {good = {GOOD_SWORD, GOOD_IRON_ARMOUR}, count = {1, 1}, new_job = 82, need_job = BARRACKS_ANY_CIVILIAN},
	.Swordsman_2 = {good = {GOOD_GOLD, -1}, count = {2, 0}, new_job = 83, need_job = 82},
	.Swordsman_3 = {good = {GOOD_GOLD, -1}, count = {2, 0}, new_job = 84, need_job = 83},
	.Spearman_1  = {good = {GOOD_SPEAR, GOOD_LEATHER_ARMOUR}, count = {1, 1}, new_job = 85, need_job = BARRACKS_ANY_CIVILIAN},
	.Spearman_2  = {good = {GOOD_GOLD, -1}, count = {2, 0}, new_job = 86, need_job = 85},
	.Spearman_3  = {good = {GOOD_GOLD, -1}, count = {2, 0}, new_job = 87, need_job = 86},
	.Beer        = {good = {GOOD_BEER, -1}, count = {1, 0}, new_job = -1, need_job = BARRACKS_ANYONE},
	.Release     = {good = {-1, -1}, new_job = JOB_CIVILIAN, need_job = BARRACKS_ANYONE},
	.Leave       = {good = {-1, -1}, new_job = -1, need_job = BARRACKS_ANYONE},
}

// barracks_release_goods is what Release returns to the stock (0x415ecd):
// the rank-I weapon and armour of the jobs 79..87; no gold, no beer.
barracks_release_goods :: proc(job: int) -> (weapon, armour: int, ok: bool) {
	switch {
	case job >= 79 && job <= 81: return GOOD_BOW, GOOD_TUNIC, true
	case job >= 82 && job <= 84: return GOOD_SWORD, GOOD_IRON_ARMOUR, true
	case job >= 85 && job <= 87: return GOOD_SPEAR, GOOD_LEATHER_ARMOUR, true
	}
	return -1, -1, false
}

// barracks_offers is the window's row test (0x4159c3..0x415a8c): a row whose
// required job is his, a non-soldier row for a non-soldier, Release for a
// soldier, Beer without the beer bit or below beer_offer_below units, and
// Leave for anyone inside.
barracks_offers :: proc(session: ^Job_Session, config: ^Needs_Config, settler: int, option: Barracks_Option) -> bool {
	entry := &session.settlers[settler]
	soldier := settler_is_soldier(session, settler)
	#partial switch option {
	case .Beer: return .Beer not_in entry.needs.gear || entry.needs.gear_slots[.Beer] < config.beer_offer_below
	case .Release: return soldier
	case .Leave: return true
	}
	row := BARRACKS_ROWS[option]
	if row.need_job == BARRACKS_ANY_CIVILIAN { return !soldier }
	return entry.jobs.job == row.need_job
}

// player_command_apply checks `command` for `player` as the windows do and
// carries it out. ok is false with the reason when it was refused; a refused
// order changes nothing.
player_command_apply :: proc(world: ^Player_World, player: int, command: Player_Command) -> (ok: bool, reason: Command_Refusal) {
	reason = player_command_check(world, player, command)
	if reason != .None { return false, reason }
	session := world.session
	switch c in command {
	case Command_Change_Trade:
		if c.job == session.settlers[c.settler].jobs.job { return true, .None }
		if !job_session_change_trade(session, c.settler, c.job, player) { return false, .Not_Offered }
	case Command_Assign_Workplace:
		if command_stations(session, c.settler, c.workplace) {
			// Stationing (0x415d09): his workplace is the house; the economy's
			// Guard role walks him in (task 47 state 0) and combat takes his
			// shots from inside. Whatever he was doing ends.
			result := job_session_assign(session, c.settler, c.workplace, player)
			if result != .Assigned { return false, assign_refusal(result) }
			combat_begin_errand(world.combat_state, c.settler)
			return true, .None
		}
		if command_recruits(session, c.settler, c.workplace) {
			// Recruiting (0x415c1f, order 0x1e for a soldier): his workplace is
			// cleared and he stays in the barracks (task 51).
			job_session_release(session, c.settler, player)
			index := command_walker(world, c.settler)
			order_barracks(world.economy, session, index, c.workplace)
			combat_begin_errand(world.combat_state, c.settler)
			return true, .None
		}
		if session.workplaces[c.workplace].building {
			// A builder sent into a site works on it (0x419c75 → 0x41334c).
			if !construction_join_site(world.economy, session, c.settler, c.workplace) { return false, .Full }
			return true, .None
		}
		result := job_session_assign(session, c.settler, c.workplace, player)
		if result != .Assigned { return false, assign_refusal(result) }
	case Command_Detach_Workplace:
		if !job_session_release(session, c.settler, player) { return false, .Not_Yours }
	case Command_Enroll:
		result := job_session_enroll(session, c.settler, c.school, c.trainee, player)
		if result != .Assigned { return false, assign_refusal(result) }
	case Command_Spend_Bonus:
		if !spend_bonus_point(&session.settlers[c.settler].jobs, c.characteristic) { return false, .No_Bonus_Point }
	case Command_Go_To:
		if !world.walk(world.walk_user, c.settler, c.x, c.y) { return false, .Cannot_Walk }
	case Command_Assign_Post:
		result := economy_merchant_assign_post(world.economy, session, c.settler, c.slot, c.workplace)
		if result != .Assigned { return false, merchant_refusal(result) }
	case Command_Clear_Post:
		if !economy_merchant_clear_post(world.economy, c.settler, c.slot) { return false, .No_Post }
	case Command_Attack:
		if !combat_order_attack(world.combat_state, world.combat_config, world.bodies, c.settler, c.target) { return false, .Attack_Refused }
	case Command_Attack_House:
		if !combat_order_attack_house(world.combat_state, world.combat_config, world.bodies, c.settler, c.workplace) { return false, .Attack_Refused }
	case Command_Declare_War:
		combat_set_attitude(world.combat_state, player, c.target, world.combat_config.rules.enemy_at_most)
	case Command_Store_Policy:
		if !store_command(&world.economy.stocks[c.workplace], c.command, c.good, c.step) { return false, .No_Change }
	case Command_Eat:
		order_eat(world.economy, session, command_walker(world, c.settler), c.x, c.y)
		combat_begin_errand(world.combat_state, c.settler)
	case Command_Sleep:
		order_sleep(world.economy, session, command_walker(world, c.settler))
		combat_begin_errand(world.combat_state, c.settler)
	case Command_Assign_Home:
		family_set_home(session, c.settler, c.home)
	case Command_Detach_Home:
		family_leave_home(session, c.settler)
	case Command_Search_Spouse:
		if !order_search_spouse(world.economy, session, command_walker(world, c.settler)) { return false, .Nobody_Found }
	case Command_Give_Birth:
		wife := &session.settlers[c.settler]
		wife.birth_order = c.boy ? BIRTH_ORDER_BOY : BIRTH_ORDER_GIRL
		// The order is also her husband's next order at once [O: the user, in
		// the original]: he goes home at his next decision and waits there for
		// her (task_birth_home), while she may still be filling the pantry
		// (docs/research/needs/birth_order_husband.md).
		if wife.has_partner && wife.partner >= 0 && wife.partner < len(session.settlers) {
			session.settlers[wife.partner].birth_call = true
		}
	case Command_Barracks:
		command_barracks(world, c)
	case Command_Place_Site:
		clearing_remove(world.economy, world.houses, player, c.x, c.y)
		// Ground still to be cleared: the spot is reserved and becomes the
		// site once free (clearing_update).
		if construction_check_place(world.economy, session, world.houses, player, c.house, c.x, c.y) != .None {
			clearing_add(world.economy, world.houses, player, c.house, c.x, c.y, auto = true)
			return true, .None
		}
		construction_place_site(world.economy, session, world.houses, player, c.house, c.x, c.y)
		if world.houses_changed != nil { world.houses_changed(world.houses_user) }
	case Command_Plan_Site:
		clearing_add(world.economy, world.houses, player, c.house, c.x, c.y)
	case Command_Cancel_Plan:
		clearing_remove(world.economy, world.houses, player, c.x, c.y)
	case Command_Plan_Road:
		if economy_plan_road(world.economy, player, c.x0, c.y0, c.x1, c.y1) == 0 { return false, .No_Road_Cell }
	case Command_Cancel_Road:
		economy_cancel_road(world.economy, player, c.x, c.y)
	case Command_Demolish:
		construction_demolish(world.economy, session, world.houses, c.workplace)
		// The combat house falls with it, so the game drops its draw.
		if world.combat_state != nil && c.workplace < len(world.combat_state.houses) {
			world.combat_state.houses[c.workplace].destroyed = true
			world.combat_state.houses[c.workplace].condition = 0
		}
		if world.houses_changed != nil { world.houses_changed(world.houses_user) }
	case Command_Salvage:
		economy_set_salvage(world.economy, c.workplace, c.on)
	case Command_Repair:
		construction_order_repair(world.economy, session, c.settler, c.workplace)
	}
	return true, .None
}

// command_walker is the settler's walker in the world's economy (checked by
// command_has_walker before an order uses it).
@(private = "file")
command_walker :: proc(world: ^Player_World, settler: int) -> int {
	return world.economy.walker_of_settler[settler]
}

@(private = "file")
command_has_walker :: proc(world: ^Player_World, settler: int) -> bool {
	economy := world.economy
	if economy == nil || !economy.has_world || settler >= len(economy.walker_of_settler) { return false }
	index := economy.walker_of_settler[settler]
	return index >= 0 && index < len(economy.pool.walkers) && !economy.pool.walkers[index].dead
}

// command_stations: Assign workplace on a finished defended house stations an
// archer there (0x415d09: the archer class, State 0x80; entering needs the
// finished house, so a site takes none).
command_stations :: proc(session: ^Job_Session, settler, workplace: int) -> bool {
	if session.workplaces[workplace].building { return false }
	// A barracks recruits first (order 0x1e: Stay_in_barracks before Guard_House),
	// also the tribes' barracks that are defended too (maya_barrack,
	// eskimoes_barracks, indians_war_tent: State 64 and 128, SPEC 1.4).
	if house_is_barracks(session, workplace) || !house_is_defended(session, workplace) { return false }
	return job_is_archer(session.settlers[settler].jobs.job)
}

// command_recruits: Assign workplace on a barracks recruits him (0x419c75
// cases 2 and 3): a soldier, or a man who is not a carrier (a carrier becomes
// the barracks' worker, job_session_assign).
command_recruits :: proc(session: ^Job_Session, settler, workplace: int) -> bool {
	if !house_is_barracks(session, workplace) { return false }
	class := settler_class(&session.book, session.settlers[settler].jobs.job)
	if class == .Soldier { return true }
	return class == .Man && settler_takes_workplaces(&session.book, session.settlers[settler].jobs.job) && !job_is_carrier(&session.book, session.settlers[settler].jobs.job)
}

// command_barracks carries out a checked barracks row (0x415e03): the goods
// taken from the barracks' stock, then the new job; beer sets the beer bit and
// its units (slot 200, not added); Release returns the rank-I kit and makes
// him a civilian; Leave puts him out.
@(private = "file")
command_barracks :: proc(world: ^Player_World, c: Command_Barracks) {
	session := world.session
	economy := world.economy
	option := Barracks_Option(c.option)
	stock := &economy.stocks[c.workplace]
	entry := &session.settlers[c.settler]
	row := BARRACKS_ROWS[option]
	for k in 0 ..< 2 {
		if row.good[k] >= 0 && row.count[k] > 0 { stock_take(stock, row.good[k], row.count[k]) }
	}
	#partial switch option {
	case .Beer:
		needs_gear_pickup(&economy.needs.config, &entry.needs, .Beer)
	case .Release:
		if weapon, armour, ok := barracks_release_goods(entry.jobs.job); ok {
			stock_add(stock, weapon, 1)
			stock_add(stock, armour, 1)
		}
		// The job reset (0x412945); a recruit holds no workplace to lose.
		job_session_grow(session, c.settler, JOB_CIVILIAN)
	case .Leave:
		order_leave_barracks(economy, session, command_walker(world, c.settler))
	case:
		// The new job at +6 and +8 (0x415fc3): the table's, as it is (0x415e88)
		// [V]. The Inuit and Native Americans have no Viking warriors, and no
		// barracks in the original (their Ice barracks and barracks variant are
		// this engine's, docs/JOB_SYSTEM.md), so their recruit becomes the
		// warrior the original creates for his tribe instead (0x41102b,
		// tribe_creation_job), whose body their head overlays fit; in a Viking
		// body they drew headless.
		tribe := entry.player >= 0 && entry.player < MAX_JOB_PLAYERS ? session.tribes[entry.player].tribe : -1
		job_session_grow(session, c.settler, tribe_creation_job(tribe, row.new_job))
	}
}

// player_command_check is the validation alone: the refusal the order would
// meet, None when it would be carried out up to the final rule check of the
// action itself (room, the merchant's own checks, the combat filter).
player_command_check :: proc(world: ^Player_World, player: int, command: Player_Command) -> Command_Refusal {
	if command == nil { return .No_Command }
	if world == nil || world.session == nil { return .No_Session }
	session := world.session
	book := &session.book
	switch c in command {
	case Command_Change_Trade:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !job_takes_trades(book, session.settlers[c.settler].jobs.job) { return .Takes_No_Trade }
		options := make([dynamic]Trade_Option, context.temp_allocator)
		job_session_trade_options(session, c.settler, &options, player)
		for option in options { if option.job == c.job { return .None } }
		return .Not_Offered
	case Command_Assign_Workplace:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		// The ring offers Assign workplace to soldiers too: a barracks takes
		// them (0x419c75 case 2), and a defended house (State 128) takes an
		// archer while it has a free place (stationing, 0x415d09; SPEC 3.8).
		// Melee soldiers are kept out of defended houses (SPEC 3.8, Q19).
		soldier := settler_class(book, session.settlers[c.settler].jobs.job) == .Soldier
		if soldier {
			if refusal := own_house(session, player, c.workplace); refusal != .None { return refusal }
			if command_stations(session, c.settler, c.workplace) {
				if !command_has_walker(world, c.settler) { return .No_Economy }
				entry := &session.settlers[c.settler]
				place := &session.workplaces[c.workplace]
				slot := workplace_slot(book, &entry.jobs, &book.houses[place.house])
				if slot == .None { return .Wrong_Trade }
				if entry.workplace == c.workplace { return .None }
				if !workplace_has_room(session, place, slot) { return .Full }
				return .None
			}
			if !house_is_barracks(session, c.workplace) { return .Takes_No_Workplace }
		}
		if !soldier && !settler_takes_workplaces(book, session.settlers[c.settler].jobs.job) { return .Takes_No_Workplace }
		if refusal := own_house(session, player, c.workplace, true); refusal != .None { return refusal }
		if session.workplaces[c.workplace].building {
			// A site accepts any builder while a place is free (0x419d74).
			if !job_is_builder(session.settlers[c.settler].jobs.job) { return .Under_Construction }
			if world.economy == nil || c.workplace >= len(world.economy.builds) { return .No_Economy }
			if construction_site_full(world.economy, session, c.workplace) { return .Full }
			return .None
		}
		if command_recruits(session, c.settler, c.workplace) {
			if !command_has_walker(world, c.settler) { return .No_Economy }
			return .None
		}
		if entry_name_equal(session.workplaces[c.workplace].name, SCHOOL_HOUSE) {
			return job_session_school_has_seat(session, c.settler, c.workplace) ? .Is_A_School : .Full
		}
	case Command_Detach_Workplace:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		// A stationed archer is called out of his house the same way.
		stationed := settler_is_soldier(session, c.settler) && session.settlers[c.settler].workplace >= 0
		if !stationed && !settler_takes_workplaces(book, session.settlers[c.settler].jobs.job) { return .Takes_No_Workplace }
		if session.settlers[c.settler].workplace < 0 { return .No_Workplace }
	case Command_Enroll:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		// The school window offers its courses to whoever sits in it as a
		// pupil; the settler's own path reaches the school by Assign workplace.
		entry := &session.settlers[c.settler]
		pupil := entry.workplace == c.school && entry.slot == .Student
		if !pupil && !settler_takes_workplaces(book, entry.jobs.job) { return .Takes_No_Workplace }
		if refusal := own_house(session, player, c.school); refusal != .None { return refusal }
		if !entry_name_equal(session.workplaces[c.school].name, SCHOOL_HOUSE) { return .Not_A_School }
		if !job_session_school_has_seat(session, c.settler, c.school) { return .Full }
		if !school_teaches(book, job_session_tribe(session, c.settler), &session.settlers[c.settler].jobs, c.trainee) { return .Cannot_Study }
	case Command_Spend_Bonus:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if session.settlers[c.settler].jobs.bonus_points <= 0 { return .No_Bonus_Point }
	case Command_Go_To:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if settler_class(book, session.settlers[c.settler].jobs.job) == .Child { return .Child }
		if world.walk == nil { return .Cannot_Walk }
	case Command_Assign_Post:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if world.economy == nil { return .No_Economy }
		if !settler_is_merchant(session, c.settler) { return .Not_A_Merchant }
		if c.slot < 0 || c.slot > 1 { return .Bad_Slot }
		if economy_merchant_posts(world.economy, c.settler)[c.slot] >= 0 { return .Post_Set }
		if refusal := own_house(session, player, c.workplace); refusal != .None { return refusal }
	case Command_Clear_Post:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if world.economy == nil { return .No_Economy }
		if !settler_is_merchant(session, c.settler) { return .Not_A_Merchant }
		if c.slot < 0 || c.slot > 1 { return .Bad_Slot }
		if economy_merchant_posts(world.economy, c.settler)[c.slot] < 0 { return .No_Post }
	case Command_Attack:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if world.combat_state == nil || world.combat_config == nil { return .No_Combat }
		if c.target < 0 || c.target >= len(session.settlers) { return .No_Settler }
		if combat_peace(world.combat_state, &world.combat_config.rules) { return .Peace_Treaty }
		if combat_right_click(world.combat_state, world.combat_config, world.bodies, player, c.settler, c.target) != .Attack { return .Attack_Refused }
	case Command_Attack_House:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if world.combat_state == nil || world.combat_config == nil { return .No_Combat }
		if c.workplace < 0 || c.workplace >= len(world.combat_state.houses) { return .No_House }
		if combat_peace(world.combat_state, &world.combat_config.rules) { return .Peace_Treaty }
		if combat_right_click_house(world.combat_state, world.combat_config, world.bodies, player, c.settler, c.workplace) != .Attack { return .Attack_Refused }
	case Command_Declare_War:
		if world.combat_state == nil || world.combat_config == nil { return .No_Combat }
		if player < 0 || player >= COMBAT_PLAYERS { return .No_Combat }
		if c.target == player || c.target < 0 || c.target >= COMBAT_PLAYERS { return .Attack_Refused }
		if combat_peace(world.combat_state, &world.combat_config.rules) { return .Peace_Treaty }
		if combat_hostile(world.combat_state, &world.combat_config.rules, player, c.target) { return .No_Change }
	case Command_Store_Policy:
		if world.economy == nil { return .No_Economy }
		if refusal := own_house(session, player, c.workplace); refusal != .None { return refusal }
		if c.workplace >= len(world.economy.stocks) || !world.economy.stocks[c.workplace].storage { return .Not_A_Store }
		if c.good < 0 || c.good >= STORAGE_GOOD_TYPES { return .No_Change }
		if c.step != STORE_STEP && c.step != STORE_STEP_SHIFT { return .Bad_Step }
	case Command_Eat:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !needs_profile(session, c.settler).controlled { return .Not_Controlled }
		if !command_has_walker(world, c.settler) { return .No_Economy }
		// The picked cell must be on the map and passable (0x41cafc) [I].
		grid := &world.economy.grid
		if !walk_grid_inside(grid, c.x, c.y) || walk_grid_blocked(grid, c.x, c.y) { return .Cannot_Walk }
	case Command_Sleep:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !needs_profile(session, c.settler).controlled { return .Not_Controlled }
		if !command_has_walker(world, c.settler) { return .No_Economy }
		if world.economy.pool.walkers[command_walker(world, c.settler)].task.need == .Sleep { return .Asleep }
	case Command_Assign_Home:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !settler_is_adult(session, c.settler) { return .Child }
		if refusal := own_house(session, player, c.home); refusal != .None { return refusal }
		if !house_is_dwelling(session, c.home) { return .Not_A_Dwelling }
		if !dwelling_has_room(session, c.home, c.settler) { return .No_Room }
	case Command_Detach_Home:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !settler_is_adult(session, c.settler) { return .Child }
		if !session.settlers[c.settler].has_home { return .No_Home }
	case Command_Search_Spouse:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !settler_is_adult(session, c.settler) { return .Child }
		if session.settlers[c.settler].has_partner { return .Married }
		if settler_is_soldier(session, c.settler) { return .Is_Soldier }
		if !command_has_walker(world, c.settler) { return .No_Economy }
		// Task 26 with nobody in reach fails at once; the order then changes
		// nothing, and the windows' order reports it.
		if !spouse_in_reach(world.economy, session, command_walker(world, c.settler)) { return .Nobody_Found }
	case Command_Give_Birth:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !family_fertile(session, c.settler) { return .Not_Fertile }
	case Command_Barracks:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if refusal := own_house(session, player, c.workplace); refusal != .None { return refusal }
		if !house_is_barracks(session, c.workplace) { return .Not_A_Barracks }
		if !command_has_walker(world, c.settler) || c.workplace >= len(world.economy.stocks) { return .No_Economy }
		if !settler_in_barracks(world.economy, c.settler, c.workplace) { return .Not_Inside }
		if c.option < 0 || c.option > int(max(Barracks_Option)) { return .Bad_Option }
		option := Barracks_Option(c.option)
		if !barracks_offers(session, &world.economy.needs.config, c.settler, option) { return .Not_Offered }
		row := BARRACKS_ROWS[option]
		if row.new_job >= 0 {
			if _, known := job_type_for(book, row.new_job); !known { return .Bad_Option }
		}
		stock := &world.economy.stocks[c.workplace]
		for k in 0 ..< 2 {
			if row.good[k] >= 0 && row.count[k] > 0 && stock_units(stock, row.good[k]) < row.count[k] { return .Missing_Goods }
		}
	case Command_Place_Site:
		// The build window's preview and click, the same test for every player.
		// A spot where only what can be gathered now stands in the way is
		// taken too: the site waits until it is cleared (economy_clearing.odin).
		refusal := construction_check_place(world.economy, session, world.houses, player, c.house, c.x, c.y)
		if refusal == .Ground_Blocked || refusal == .Area_Blocked || refusal == .No_Water {
			if world.economy != nil && clearing_find(world.economy, player, c.x, c.y) >= 0 { return refusal }
			if construction_check_place(world.economy, session, world.houses, player, c.house, c.x, c.y, .Gatherable) == .None { return .None }
		}
		return refusal
	case Command_Plan_Site:
		if world.economy != nil && clearing_find(world.economy, player, c.x, c.y) >= 0 { return .Area_Blocked }
		return construction_check_place(world.economy, session, world.houses, player, c.house, c.x, c.y, .Trees)
	case Command_Cancel_Plan:
		if world.economy == nil { return .No_Economy }
		if clearing_find(world.economy, player, c.x, c.y) < 0 { return .No_House }
	case Command_Plan_Road:
		// No terrain or ownership test beyond the path search (§9.2).
		if world.economy == nil || !world.economy.has_world { return .No_Economy }
		if player < 0 || player >= MAX_JOB_PLAYERS { return .Not_Yours }
		grid := &world.economy.grid
		if !walk_grid_inside(grid, c.x0, c.y0) || !walk_grid_inside(grid, c.x1, c.y1) { return .Off_Map }
		if world.economy.road_counts[player] >= ROAD_ORDER_CAP { return .No_Road_Cell }
	case Command_Cancel_Road:
		if world.economy == nil { return .No_Economy }
		order := economy_road_order(world.economy, c.x, c.y)
		if order < 0 || world.economy.road_orders[order].player != player { return .No_Road_Order }
	case Command_Demolish:
		// The house window's Burn button: any own house or site.
		if refusal := own_house(session, player, c.workplace, true); refusal != .None { return refusal }
		if world.economy == nil || c.workplace >= len(world.economy.builds) { return .No_Economy }
	case Command_Salvage:
		if refusal := own_house(session, player, c.workplace); refusal != .None { return refusal }
		if world.economy == nil { return .No_Economy }
	case Command_Repair:
		if refusal := own_settler(session, player, c.settler); refusal != .None { return refusal }
		if !job_is_builder(session.settlers[c.settler].jobs.job) { return .Not_A_Builder }
		if refusal := own_house(session, player, c.workplace, true); refusal != .None { return refusal }
		// A builder sent to a site works on it (Assign workplace), not repairs.
		if session.workplaces[c.workplace].building { return .Under_Construction }
		if !command_has_walker(world, c.settler) || c.workplace >= len(world.economy.builds) { return .No_Economy }
		if !construction_damaged(world.economy, session, c.workplace) { return .Not_Damaged }
	}
	return .None
}

// own_settler: the settler exists, is the player's and lives (the dead cannot
// be selected).
@(private = "file")
own_settler :: proc(session: ^Job_Session, player, settler: int) -> Command_Refusal {
	if settler < 0 || settler >= len(session.settlers) { return .No_Settler }
	entry := &session.settlers[settler]
	if entry.player != player { return .Not_Yours }
	if entry.dead { return .Dead }
	return .None
}

// own_house: the workplace exists, stands and is the player's (the map pick
// answers only for his own houses, job_workplace_at_cell).
// A building site answers Under_Construction unless `site_ok` (demolish,
// repair and builders check it themselves).
@(private = "file")
own_house :: proc(session: ^Job_Session, player, workplace: int, site_ok := false) -> Command_Refusal {
	if workplace < 0 || workplace >= len(session.workplaces) || session.workplaces[workplace].destroyed { return .No_House }
	if session.workplaces[workplace].player != player { return .Not_Yours }
	if !site_ok && session.workplaces[workplace].building { return .Under_Construction }
	return .None
}

assign_refusal :: proc(result: Assign_Result) -> Command_Refusal {
	switch result {
	case .Assigned: return .None
	case .Not_Yours: return .Not_Yours
	case .Wrong_Trade: return .Wrong_Trade
	case .Full: return .Full
	case .Not_A_School: return .Not_A_School
	case .Cannot_Study: return .Cannot_Study
	}
	return .Not_Yours
}

merchant_refusal :: proc(result: Merchant_Post_Result) -> Command_Refusal {
	switch result {
	case .Assigned: return .None
	case .Not_A_Merchant: return .Not_A_Merchant
	case .Bad_Slot: return .Bad_Slot
	case .Not_A_Store: return .Not_A_Store
	case .Not_Own: return .Not_Yours
	case .Already_A_Post: return .Already_A_Post
	}
	return .Not_A_Store
}
