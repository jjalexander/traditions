package cultures

// The player view (docs/AI.md): what one player can know about his own tribe,
// as copies, built from the running mission. A computer player reads only
// this; it never holds the session, the economy or the combat state.
//
// - His living settlers: trade, class and level, where he stands, workplace
//   and place, home and partner, study and education, bonus points and
//   characteristics, the four needs bars as the settler window shows them
//   (settler_need_percent), the status icons' gear, and his life.
// - His standing houses: kind (from the house type's state bits, as the house
//   window picks its panel), people at work, and the stock his windows show.
// - His goods totals over all his houses.
// - Other players' settlers and houses as the map draws them (no fog of war
//   exists in the engine, so a player sees the whole map): position, owner,
//   class, and whether his side and theirs are hostile. Never their needs,
//   stocks or trades beyond what the figure shows.

Player_Settler_View :: struct {
	settler:         int,
	job:             int,
	class:           Settler_Class,
	// The trade's job level (jobdescription.cif) and whether it is a master's.
	level:           int,
	master:          bool,
	x, y:            int,
	// Inside a house (not drawn on the map).
	inside:          bool,
	workplace:       int,
	slot:            Workplace_Slot,
	home:            int,
	has_home:        bool,
	partner:         int,
	has_partner:     bool,
	studying:        bool,
	study_job:       int,
	study_percent:   int,
	education:       int,
	bonus_points:    int,
	characteristics: [Characteristic]int,
	// The needs rows' bars in percent (full for an untracked settler).
	needs:           [Need]int,
	// Food and sleep as raw values (0..need_max, 10000 by default).
	food, sleep:     int,
	tracked:         bool,
	gear:            bit_set[Gear; u8],
	life:            int,
	// Holds the merchant's posts (MERCHANT_NO_POST for none).
	posts:           [2]int,
	// What his windows offer him. takes_trade: the ring has Change Trade (a
	// grown man, not a soldier); takes_workplace: it has Assign workplace (not a
	// scout or merchant either).
	takes_trade:     bool,
	takes_workplace: bool,
	// The rows of his Change Trade list (job_session_trade_options), and the
	// rows shown as mastered (he holds the certificate: the master job).
	trades:          Job_Set,
	trades_mastered: Job_Set,
	// The courses a school's list offers him (school_teaches): trainee jobs of
	// trades his tribe has a master of and he lacks.
	courses:         Job_Set,
	// What the map and his window show of what he does: the house he is in
	// (-1 outside) and his errand (eating, asleep, in the barracks, looking for
	// a spouse, at home for a birth, ...; None for his work).
	in_house:        int,
	errand:          Need_Errand,
	// A soldier on an attack order (on a creature or a house), as the map
	// shows him going for it or fighting.
	fighting:        bool,
	// The good he carries, as the map draws it in his hands; -1 for none.
	carry:           int,
	// A builder at a repair, as the map shows him at work on the house
	// repair_house.
	repairing:       bool,
	repair_house:    int,
	// A builder paving one of his road orders, as the map shows him at it.
	paving:          bool,
	// Adult, female; the child link (a mother's child, a child's mother) and a
	// woman's birth order (0, 4 boy, 5 girl).
	adult:           bool,
	female:          bool,
	child:           int,
	has_child:       bool,
	mother:          int,
	has_mother:      bool,
	birth_order:     int,
	// Beer units carried (the window shows units x 100 / 200).
	beer:            int,
	// More of what his ring offers: Sleep! and Eat! (a directly controlled
	// type), Assign a home (an adult), Look for spouse (an unmarried adult, no
	// soldier), Get a boy / girl (fertile, 0x412adf).
	controlled:      bool,
	takes_home:      bool,
	seeks_spouse:    bool,
	fertile:         bool,
}

Player_House_Kind :: enum u8 {
	Other,
	Dwelling,
	Workshop,
	Storage,
	School,
	Barracks,
}

Player_House_View :: struct {
	workplace: int,
	house:     int,
	name:      string,
	kind:      Player_House_Kind,
	x, y:      int,
	workers:   int,
	carriers:  int,
	// What the house window and the building help show: the trades that work
	// there (its Inhabitant jobs), its worker places (NumberOfWorkers; a
	// school's are its seats) and whether it takes a carrier besides.
	jobs:          Job_Set,
	places:        int,
	takes_carrier: bool,
	// A finished defended house that is no barracks (a tower, a headquarters):
	// his archers may be stationed in its worker places (command_stations).
	stations:      bool,
	// The house's stock as its window shows it (all zero without an economy).
	stock:     House_Stock,
	// Targeted for salvage (Command_Salvage, economy_salvage).
	salvage:   bool,
	// Food units in a dwelling's pantry, and its crockery, furniture and fire.
	comfort:   House_Comfort,
	// A dwelling's families, how many it holds, and its residents (the house
	// window's family banners and people).
	families:        int,
	family_capacity: int,
	residents:       int,
	// Its condition as the house window's bar shows it (repair).
	condition, max_condition: int,
}

// Player_Site_View is a building site of his as the house window shows it:
// steps done of the build time, the materials (per slot wood, stone, clay,
// pelt, grain: needed, lying there, built in), goods used of the set's n, the
// condition and the builders working on it.
Player_Site_View :: struct {
	workplace:  int,
	house:      int,
	name:       string,
	x, y:       int,
	steps:      int,
	build_time: int,
	goods_used: int,
	goods:      int,
	needed:     [CONSTRUCTION_SLOTS]int,
	delivered:  [CONSTRUCTION_SLOTS]int,
	used:       [CONSTRUCTION_SLOTS]int,
	condition, max_condition: int,
	builders:   int,
}

Player_Foreign_Settler :: struct {
	settler:  int,
	player:   int,
	x, y:     int,
	class:    Settler_Class,
	// His trade, which his look shows (a soldier's rank).
	job:      int,
	// His side is hostile to the viewing player's (combat attitudes).
	hostile:  bool,
}

Player_Foreign_House :: struct {
	workplace: int,
	player:    int,
	x, y:      int,
	hostile:   bool,
	// The archers stationed in it, by rank summed (I = 1 .. III = 3): the
	// original leaves them on the map at its entry cell, so they are seen
	// (combat/SPEC.md §3.8 occupants).
	guards:    int,
}

Player_View :: struct {
	player:         int,
	settlers:       [dynamic]Player_Settler_View,
	houses:         [dynamic]Player_House_View,
	// Goods over all his houses, in whole goods.
	goods:          [GOOD_TYPES]int,
	others:         [dynamic]Player_Foreign_Settler,
	foreign_houses: [dynamic]Player_Foreign_House,
	// His own attitude toward each player (0..100; 30 or less an enemy, 70 a
	// friend), as the mission's diplomacy and the fighting left it; the
	// default for every player without combat.
	attitude:       [COMBAT_PLAYERS]int,
	// Whether he is hostile to each player (his attitude at most combat's
	// enemy line): his soldiers may attack that player.
	hostile_to:     [COMBAT_PLAYERS]bool,
	// The peace treaty still holds (combat_peace): nobody may attack.
	peace:          bool,
	// The tribe's mastered trades (what his school can teach).
	mastered:       Job_Set,
	// His tribe (tribes.cif id; the lobby and the house window name it).
	tribe:          int,
	// Game seconds since the mission started.
	seconds:        f64,
	eliminated:     bool,
	// The orders he gave at his previous turn and what became of each (None
	// when carried out), as the windows' notices tell the human. Set by
	// computer_player_turn; borrowed from the Computer_Player.
	last_orders:    []Player_Command,
	last_results:   []Command_Refusal,
	// Scratch for the build: the trade tree (job_trade_order, the book's alone)
	// and one settler's list.
	trade_tree:     [dynamic]Trade_Option,
	trade_rows:     [dynamic]Trade_Option,
	// Construction: his building sites (not in `houses`), the house types his
	// build window offers (houses.cif indices, in the window's order), and the
	// preview's placement test (player_view_check_place).
	sites:          [dynamic]Player_Site_View,
	// His road orders not yet paved (the markers the map shows him; at most
	// ROAD_ORDER_CAP).
	road_orders:    int,
	build_menu:     [dynamic]int,
	// The build window's rows described (one per build_menu entry, same order).
	menu:           [dynamic]Player_Menu_House,
	// The technology chart the human reads in the manual and the game's chart
	// window: which master trade opens which house (his tribe's
	// JobsAllowsHouse rows, master job and house name). Empty for tribes that
	// have every house from the start.
	unlocks:        [dynamic]Player_Unlock,
	place_world:    Player_Place_World,
}

Player_Unlock :: struct {
	job:   int,
	house: string,
	// What the house takes in and makes, as its building help shows (empty
	// when the house set is not known).
	incoming, outgoing: Good_Mask,
	// The jobs that work the house (its inhabitants), as a menu row's.
	jobs: Job_Set,
}

// Player_Menu_House is one build window row as the window and the building
// help show it: its kind, the trades that work there and their places, the
// goods it takes (incoming) and makes (outgoing), a dwelling's families and
// the materials per site slot (wood, stone, clay, pelt, grain).
Player_Menu_House :: struct {
	house:           int,
	name:            string,
	kind:            Player_House_Kind,
	jobs:            Job_Set,
	places:          int,
	incoming:        Good_Mask,
	outgoing:        Good_Mask,
	family_capacity: int,
	needed:          [CONSTRUCTION_SLOTS]int,
	// How far its trade searches from the door, in steps (JobWalkRange x 0.4,
	// the building help's work radius); 0 when unknown.
	reach:           int,
}

destroy_player_view :: proc(view: ^Player_View) {
	delete(view.sites)
	delete(view.build_menu)
	delete(view.menu)
	delete(view.unlocks)
	delete(view.settlers)
	delete(view.houses)
	delete(view.others)
	delete(view.foreign_houses)
	delete(view.trade_tree)
	delete(view.trade_rows)
	view^ = Player_View{}
}

// need_percent is a needs row's bar: food and sleep of need_max, conversation
// and religion of social_max (0x44dda6); full for an untracked settler.
need_percent :: proc(config: ^Needs_Config, n: ^Settler_Needs, need: Need) -> int {
	if !n.tracked { return 100 }
	switch need {
	case .Food: return n.food * 100 / max(config.need_max, 1)
	case .Sleep: return n.sleep * 100 / max(config.need_max, 1)
	case .Conversation: return n.social[.Conversation] * 100 / max(config.social_max, 1)
	case .Religion: return n.social[.Religion] * 100 / max(config.social_max, 1)
	}
	return 0
}

// player_house_kind is the house window's panel kind for a house type's state
// bits (house_window_kind for an own house).
player_house_kind :: proc(state: int) -> Player_House_Kind {
	switch {
	case state & HOUSE_STATE_STORAGE != 0: return .Storage
	case state & HOUSE_STATE_SCHOOL != 0: return .School
	case state & HOUSE_STATE_BARRACKS != 0: return .Barracks
	case state & HOUSE_STATE_DWELLING != 0: return .Dwelling
	case state & HOUSE_STATE_WORKPLACE != 0: return .Workshop
	}
	return .Other
}

// player_settler_cell is where a settler stands: his walker's cell, or his
// placed cell without one.
player_settler_cell :: proc(session: ^Job_Session, economy: ^Economy, settler: int) -> (x, y: int, inside: bool) {
	entry := &session.settlers[settler]
	x, y = entry.x, entry.y
	if economy == nil || settler >= len(economy.walker_of_settler) { return }
	index := economy.walker_of_settler[settler]
	if index < 0 || index >= len(economy.pool.walkers) { return }
	walker := &economy.pool.walkers[index]
	return walker.x, walker.y, walker.hidden
}

// player_view_build fills `view` for `player` from the mission. economy,
// houses and combat may be nil.
player_view_build :: proc(view: ^Player_View, player: int, session: ^Job_Session, economy: ^Economy, houses: ^House_Set, combat: ^Combat_State, rules: ^Combat_Rules) {
	clear(&view.settlers)
	clear(&view.houses)
	clear(&view.sites)
	clear(&view.build_menu)
	clear(&view.menu)
	clear(&view.others)
	clear(&view.foreign_houses)
	view.player = player
	view.road_orders = economy != nil && player >= 0 && player < MAX_JOB_PLAYERS ? economy.road_counts[player] : 0
	view.goods = {}
	view.seconds = economy != nil ? economy.seconds : 0
	view.eliminated = economy != nil && player >= 0 && player < MAX_JOB_PLAYERS && economy.needs.eliminated[player]
	view.peace = combat != nil && rules != nil && combat_peace(combat, rules)
	for &value, b in view.attitude {
		value = 50
		view.hostile_to[b] = false
		if combat != nil && rules != nil && player >= 0 && player < COMBAT_PLAYERS {
			value = combat.attitude[player][b]
			view.hostile_to[b] = b != player && combat_hostile(combat, rules, player, b)
		}
	}
	if session == nil { return }
	book := &session.book
	// The trade tree depends on the book alone; made once per build.
	clear(&view.trade_tree)
	if player >= 0 && player < MAX_JOB_PLAYERS {
		view.mastered = session.tribes[player].mastered
		view.tribe = session.tribes[player].tribe
	}
	config := needs_default_config()
	needs_config := economy != nil ? &economy.needs.config : &config
	hostile :: proc(combat: ^Combat_State, rules: ^Combat_Rules, a, b: int) -> bool {
		if combat == nil || rules == nil { return a != b }
		return combat_hostile(combat, rules, a, b)
	}
	for &entry, i in session.settlers {
		if entry.dead { continue }
		x, y, inside := player_settler_cell(session, economy, i)
		class := settler_class(book, entry.jobs.job)
		if entry.player != player {
			// Someone inside a house is not drawn.
			if inside { continue }
			append(&view.others, Player_Foreign_Settler{settler = i, player = entry.player, x = x, y = y, class = class, job = entry.jobs.job, hostile = hostile(combat, rules, player, entry.player)})
			continue
		}
		s := Player_Settler_View{
			settler = i, job = entry.jobs.job, class = class, x = x, y = y, inside = inside,
			workplace = entry.workplace, slot = entry.slot, home = entry.home, has_home = entry.has_home,
			partner = entry.partner, has_partner = entry.has_partner,
			studying = entry.jobs.studying, study_job = entry.jobs.study_job, study_percent = study_percent(&entry.jobs),
			education = education_percent(&entry.jobs), bonus_points = entry.jobs.bonus_points,
			characteristics = entry.jobs.characteristics,
			food = entry.needs.food, sleep = entry.needs.sleep, tracked = entry.needs.tracked,
			gear = entry.needs.gear, life = entry.life,
			posts = {MERCHANT_NO_POST, MERCHANT_NO_POST},
		}
		if job_type, known := job_type_for(book, entry.jobs.job); known { s.level = job_type.level }
		s.master = job_is_master(book, entry.jobs.job)
		for need in Need { s.needs[need] = need_percent(needs_config, &entry.needs, need) }
		if economy != nil { s.posts = economy_merchant_posts(economy, i) }
		s.takes_trade = job_takes_trades(book, entry.jobs.job)
		s.takes_workplace = settler_takes_workplaces(book, entry.jobs.job)
		s.in_house, s.errand, s.carry = -1, .None, -1
		// The repair holds while he has no workplace (economy_tasks' Repairer role).
		s.repair_house = economy != nil && entry.workplace < 0 ? economy_repair_target(economy, i) : -1
		s.repairing = s.repair_house >= 0
		s.paving = economy != nil && entry.workplace < 0 && !s.repairing && economy_paving_cell(economy, i) >= 0
		if economy != nil && economy.has_world && i < len(economy.walker_of_settler) {
			if index := economy.walker_of_settler[i]; index >= 0 && index < len(economy.pool.walkers) {
				walker := &economy.pool.walkers[index]
				if walker.hidden { s.in_house = walker.inside }
				s.errand = walker.task.need
				s.carry = walker.task.carry
			}
		}
		if combat != nil && i < len(combat.fighters) { s.fighting = !combat.fighters[i].dead && combat.fighters[i].task != .None }
		s.adult = settler_is_adult(session, i)
		s.female = settler_is_female(session, i)
		s.child, s.has_child = entry.child, entry.has_child
		s.mother, s.has_mother = entry.mother, entry.has_mother
		s.birth_order = entry.birth_order
		s.beer = .Beer in entry.needs.gear ? entry.needs.gear_slots[.Beer] : 0
		s.controlled = needs_profile(session, i).controlled
		s.takes_home = s.adult
		s.seeks_spouse = s.adult && !entry.has_partner && class != .Soldier
		s.fertile = family_fertile(session, i)
		if s.takes_trade {
			tribe := &session.tribes[player]
			if len(view.trade_tree) == 0 { job_trade_order(book, &view.trade_tree) }
			trade_options_in_order(book, tribe, &entry.jobs, view.trade_tree[:], &view.trade_rows)
			for row in view.trade_rows {
				job_set_insert(&s.trades, row.job)
				if row.mastered { job_set_insert(&s.trades_mastered, row.job) }
			}
			// The school's course rows: the trainee job of each trade the tribe
			// has a master of (school_teaches).
			for word, w in tribe.mastered.bits {
				if word == 0 { continue }
				for bit in 0 ..< 64 {
					if word & (u64(1) << uint(bit)) == 0 { continue }
					trainee, has_trainee := job_trainee(book, w * 64 + bit)
					if has_trainee && school_teaches(book, tribe, &entry.jobs, trainee) { job_set_insert(&s.courses, trainee) }
				}
			}
		}
		append(&view.settlers, s)
	}
	for &place, w in session.workplaces {
		if place.destroyed { continue }
		if place.player != player {
			guards := 0
			if !place.building && house_is_defended(session, w) && !house_is_barracks(session, w) {
				for &entry in session.settlers {
					if !entry.dead && entry.workplace == w && entry.slot == .Worker && job_is_archer(entry.jobs.job) { guards += ai_soldier_rank(entry.jobs.job) }
				}
			}
			append(&view.foreign_houses, Player_Foreign_House{workplace = w, player = place.player, x = place.x, y = place.y, hostile = hostile(combat, rules, player, place.player), guards = guards})
			continue
		}
		if place.building {
			// A building site: the house window's construction panel, kept apart
			// so the staffing rules never see it as a house.
			site := Player_Site_View{workplace = w, house = place.house, name = place.name, x = place.x, y = place.y}
			if economy != nil && w < len(economy.builds) {
				build := &economy.builds[w]
				site.steps, site.build_time, site.goods_used, site.goods = build.steps, build.build_time, build.goods_used, build.n
				site.needed, site.delivered, site.used = build.needed, build.delivered, build.used
				site.condition, site.max_condition = build.hp, build.max_hp
			}
			for &entry in session.settlers { if entry.workplace == w && entry.slot == .Builder { site.builders += 1 } }
			append(&view.sites, site)
			continue
		}
		h := Player_House_View{workplace = w, house = place.house, name = place.name, x = place.x, y = place.y, workers = place.workers, carriers = place.carriers}
		if economy != nil && w < len(economy.builds) { h.condition, h.max_condition = economy.builds[w].hp, economy.builds[w].max_hp }
		if economy != nil { h.salvage = economy_salvage(economy, w) }
		if place.house >= 0 && place.house < len(book.houses) {
			house_jobs := &book.houses[place.house]
			for job in house_jobs.inhabitants { job_set_insert(&h.jobs, job) }
			h.places = house_workers(house_jobs)
			h.takes_carrier = house_takes_carrier(book, house_jobs)
		}
		if houses != nil && place.house >= 0 && place.house < len(houses.houses) { h.kind = player_house_kind(houses.houses[place.house].state) }
		// The orders know a school by its name (player_command_check).
		if entry_name_equal(place.name, SCHOOL_HOUSE) { h.kind = .School }
		h.stations = !house_is_barracks(session, w) && house_is_defended(session, w)
		if economy != nil && w < len(economy.stocks) {
			h.stock = economy.stocks[w]
			for good in 0 ..< GOOD_TYPES { view.goods[good] += stock_units(&h.stock, good) }
		}
		if economy != nil && w < len(economy.needs.comfort) { h.comfort = economy.needs.comfort[w] }
		if house_is_dwelling(session, w) {
			h.families = home_families(session, w)
			h.family_capacity = dwelling_capacity(session, w)
			h.residents = home_residents(session, w)
		}
		append(&view.houses, h)
	}
	// What his build window offers (economy_construction.odin), and the
	// placement test the window's preview runs, for the computer players.
	construction_menu(economy, session, houses, player, &view.build_menu)
	// Each row as the build window and the building help describe it: name,
	// kind, the trades that work there and their places, its stores (what it
	// takes and makes), a dwelling's families and the materials it costs.
	clear(&view.menu)
	for house in view.build_menu {
		// Named as the Viking house it stands for, the names the script plans with.
		row := Player_Menu_House{house = house, name = house_logic_name(houses, house), kind = player_house_kind(houses.houses[house].state)}
		if entry_name_equal(row.name, SCHOOL_HOUSE) { row.kind = .School }
		if house < len(book.houses) {
			house_jobs := &book.houses[house]
			for job in house_jobs.inhabitants {
				job_set_insert(&row.jobs, job)
				if row.reach == 0 && economy != nil && job >= 0 && job < len(economy.timings) { row.reach = economy.timings[job].search_steps }
			}
			row.places = house_workers(house_jobs)
			if house_jobs.state & HOUSE_STATE_DWELLING != 0 {
				table := DWELLING_FAMILIES
				row.family_capacity = table[clamp(house_jobs.level, 0, len(table) - 1)]
			}
		}
		stock := house_stock_for(houses, house, economy != nil ? &economy.config : nil)
		row.incoming, row.outgoing = stock.incoming, stock.outgoing
		if economy != nil { row.needed = construction_new_build(&economy.config.construction, houses, house, true).needed }
		append(&view.menu, row)
	}
	// The technology chart's unlock lines (the manual's chart; tribes.cif).
	clear(&view.unlocks)
	if player >= 0 && player < MAX_JOB_PLAYERS {
		if description, found := find_tribe(book, session.tribes[player].tribe); found {
			for unlock in description.house_unlocks {
				name := unlock.house
				if houses == nil { append(&view.unlocks, Player_Unlock{job = unlock.job, house = name}); continue }
				entry := Player_Unlock{job = unlock.job, house = name}
				if index, found := find_house(houses, name); found {
					entry.house = house_logic_name(houses, index)
					stock := house_stock_for(houses, index, economy != nil ? &economy.config : nil)
					entry.incoming, entry.outgoing = stock.incoming, stock.outgoing
					if index < len(book.houses) { for job in book.houses[index].inhabitants { job_set_insert(&entry.jobs, job) } }
				}
				append(&view.unlocks, entry)
			}
		}
	}
	view.place_world = Player_Place_World{economy = economy, session = session, houses = houses}
}

// Player_Place_World is what the placement test reads; opaque to a computer
// player, which calls player_view_check_place.
Player_Place_World :: struct {
	economy: ^Economy,
	session: ^Job_Session,
	houses:  ^House_Set,
}

// Player_Map_Resource is a source the map draws for a trade that lives on
// animals: fish in water seen from a shore cell, game (a huntable animal or a
// cadaver piece on land), or sheep (the shepherd's, shorn or not).
Player_Map_Resource :: enum u8 {
	Fish,
	Game,
	Sheep,
}

// player_view_resource_near answers what the human sees on the map round a
// cell: a shore cell within `range` steps that faces water still holding fish
// (the fisherman's shore test, fish_shore_water), or game within `range` (the
// huntsman's search, hunt_find). Both read the map only and draw no random
// number, so asking changes nothing.
player_view_resource_near :: proc(view: ^Player_View, resource: Player_Map_Resource, x, y, range: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return false }
	switch resource {
	case .Fish:
		area := work_area_build(economy, x, y, range)
		for r in 0 ..= range {
			for i in 0 ..< max(6 * r, 1) {
				cx, cy := hex_ring_cell(x, y, r, i)
				if !walk_grid_inside(&economy.grid, cx, cy) || !work_area_has(&area, cx, cy) { continue }
				if _, _, _, ok := fish_shore_water(economy, cx, cy); ok { return true }
			}
		}
	case .Game:
		_, found := hunt_find(economy, x, y, range)
		return found
	case .Sheep:
		return player_view_sheep_count(view, x, y, range) > 0
	}
	return false
}

// player_view_sheep_count: the sheep, woolly or shorn (a shorn one grows its
// wool back), a shepherd at (x, y) would reach within `range` steps walking
// round what blocks the way, outside an enemy's keep (sheep_find leaves those
// out), and not within `covered_range` steps of any cell of `covered` (the
// doors of the shepherds already on them). Reads the map only.
player_view_sheep_count :: proc(view: ^Player_View, x, y, range: int, covered: [][2]int = nil, covered_range := 0) -> int {
	n, _ := player_view_sheep_near(view, x, y, range, covered, covered_range)
	return n
}

// player_view_sheep_near: player_view_sheep_count's sheep, and the walk in
// steps to the nearest of them (-1 with none).
player_view_sheep_near :: proc(view: ^Player_View, x, y, range: int, covered: [][2]int = nil, covered_range := 0) -> (count, nearest: int) {
	nearest = -1
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return }
	area := work_area_build(economy, x, y, range)
	sheep: for &animal in economy.animals.animals {
		if animal.state == .Gone || (animal.job != ANIMAL_SHEEP && animal.job != ANIMAL_SHEEP_NUDE) { continue }
		ax, ay := animal_cell(&animal)
		if !work_area_has(&area, ax, ay) || economy_near_enemy(economy, view.player, ax, ay) { continue }
		for c in covered { if cell_steps(c[0], c[1], ax, ay) <= covered_range { continue sheep } }
		count += 1
		d := area.open ? cell_steps(x, y, ax, ay) : int(area.dist[work_area_index(&area, ax, ay)])
		if nearest < 0 || d < nearest { nearest = d }
	}
	return
}

// player_view_enough_stock: how many of a good his houses hold before its
// master rests (trades.enough_stock, workshop_has_enough); 0 when masters
// never rest or without an economy.
player_view_enough_stock :: proc(view: ^Player_View) -> int {
	economy := view.place_world.economy
	return economy != nil ? max(economy.config.trades.enough_stock, 0) : 0
}

// player_view_near_enemy: (x, y) lies within the keep of a hostile soldier or
// house he knows of (economy_near_enemy), as the map shows them.
player_view_near_enemy :: proc(view: ^Player_View, x, y: int) -> bool {
	economy := view.place_world.economy
	return economy != nil && economy_near_enemy(economy, view.player, x, y)
}

// player_view_any_sheep: a sheep, woolly or shorn, stands anywhere on the map
// outside an enemy's keep. Reads the map only.
player_view_any_sheep :: proc(view: ^Player_View) -> bool {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return false }
	for &animal in economy.animals.animals {
		if animal.state == .Gone || (animal.job != ANIMAL_SHEEP && animal.job != ANIMAL_SHEEP_NUDE) { continue }
		ax, ay := animal_cell(&animal)
		if !economy_near_enemy(economy, view.player, ax, ay) { return true }
	}
	return false
}

// player_view_work_area: the cells a house's men at (x, y) would reach within
// `range` steps walking round what blocks the way, as the map shows it
// (Work_Area). Empty without a world.
player_view_work_area :: proc(view: ^Player_View, x, y, range: int) -> Work_Area {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return Work_Area{cx = x, cy = y, range = range, open = true} }
	return work_area_build(economy, x, y, range)
}

// player_view_game_count: the game a huntsman searching from (x, y) could go
// for within `range` steps, as the map shows it: huntable animals on land and
// cadavers lying there (hunt_find's targets), each one counted.
player_view_game_count :: proc(view: ^Player_View, x, y, range: int) -> int {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return 0 }
	n := 0
	area := work_area_build(economy, x, y, range)
	field := &economy.resources
	for placement in economy.resource_list {
		element := field.element[placement]
		if element < 0 || int(field.lies_as[element]) != GOOD_CADAVER { continue }
		cx, cy := int(field.x[placement]), int(field.y[placement])
		// Nothing in an enemy's keep: his huntsmen never take it (hunt_find).
		if economy_near_enemy(economy, view.player, cx, cy) { continue }
		if work_area_has(&area, cx, cy) { n += 1 }
	}
	world := &economy.animals
	for &animal in world.animals {
		if animal.state == .Gone || !animal_huntable(world, &animal) || animal_hunt_kept(economy, &animal) { continue }
		ax, ay := animal_cell(&animal)
		if walk_grid_inside(&economy.grid, ax, ay) && economy.grid.flags[ay * economy.grid.width + ax] & WALK_WATER != 0 { continue }
		if economy_near_enemy(economy, view.player, ax, ay) { continue }
		if work_area_has(&area, ax, ay) { n += 1 }
	}
	return n
}

// player_view_land_good is what a build window row gathers from the land: a
// house that takes no goods and whose first product lies on the map (trees,
// stone, clay, ore, gold, berries, grain); false otherwise.
player_view_land_good :: proc(view: ^Player_View, row: ^Player_Menu_House) -> (good: int, ok: bool) {
	economy := view.place_world.economy
	if economy == nil || row == nil || row.incoming != {} { return -1, false }
	for g in 0 ..< GOOD_TYPES {
		if g not_in row.outgoing { continue }
		return g, economy.gatherable[g]
	}
	return -1, false
}

// player_view_land_spots appends the cells of the map's placements giving
// the good within `range` steps of (x, y): the trees, rocks, clay, ore or ripe
// berry bushes the human sees there. A pile of the good set down (a carried
// load, a refund) is no source to gather from and is left out. Reads the map
// only.
player_view_land_spots :: proc(view: ^Player_View, good, x, y, range: int, out: ^[dynamic][2]int) {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return }
	field := &economy.resources
	piles: []i32
	if good >= 0 && good < GOOD_TYPES { piles = economy.pile_elements[good][:economy.pile_counts[good]] }
	area := work_area_build(economy, x, y, range)
	spot: for i in economy.resource_list {
		element := field.element[i]
		if element < 0 || !resource_gives(field, int(element), good) { continue }
		for p in piles { if p == element { continue spot } }
		px, py := int(field.x[i]), int(field.y[i])
		if work_area_has(&area, px, py) { append(out, [2]int{px, py}) }
	}
}

// player_view_goods_lying: how many placements within `range` cell steps of
// (x, y) lie on the ground as the good (a refund or surplus pile, a carried
// load set down): what the human sees lying there. Reads the map only.
player_view_goods_lying :: proc(view: ^Player_View, good, x, y, range: int) -> int {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world || good < 0 || good >= GOOD_TYPES { return 0 }
	field := &economy.resources
	n := 0
	for i in economy.resource_list {
		element := field.element[i]
		if element < 0 || int(element) >= len(field.lies_as) || int(field.lies_as[element]) != good { continue }
		if cell_steps(x, y, int(field.x[i]), int(field.y[i])) <= range { n += 1 }
	}
	return n
}

// player_view_good_piles: a refund of the good can lie on the ground at all
// (goods.cif gives it a pile element); without one it is lost (docs/PRODUCTION.md,
// Demolition). False without an economy.
player_view_good_piles :: proc(view: ^Player_View, good: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || good < 0 || good >= GOOD_TYPES { return false }
	return economy.pile_counts[good] > 0
}

// player_view_clearings: the spots the view's player reserved for a house
// while its trees are cleared (Command_Plan_Site), oldest first.
player_view_clearings :: proc(view: ^Player_View) -> []Site_Clearing {
	out := make([dynamic]Site_Clearing, context.temp_allocator)
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return out[:] }
	for c in economy.clearings { if c.player == view.player { append(&out, c) } }
	return out[:]
}

// player_view_land_growing: within `range` steps of (x, y) lies a placement
// that gives the good now or will once it has grown (a seedling or young tree
// on its way to a tree, a bush on its way to berries): what the human sees
// growing there. Reads the map only.
player_view_land_growing :: proc(view: ^Player_View, good, x, y, range: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return false }
	field := &economy.resources
	area := work_area_build(economy, x, y, range)
	for i in economy.resource_list {
		px, py := int(field.x[i]), int(field.y[i])
		if !work_area_has(&area, px, py) { continue }
		element := field.element[i]
		for _ in 0 ..< MAX_RESOURCE_CHAIN {
			if element < 0 { break }
			if resource_gives(field, int(element), good) { return true }
			element = field.next_grow[element]
		}
	}
	return false
}

// player_view_land_regrows: the good grows back where it was taken: some
// landscape element that does not give it grows (its growth successors) into
// one that does, as a sapling into a tree or a picked bush into a ripe one.
// Stone, clay and ore have no such element [I: read from the loaded
// resource elements; none checked against the original].
player_view_land_regrows :: proc(view: ^Player_View, good: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || good < 0 { return false }
	field := &economy.resources
	for e in 0 ..< len(field.next_grow) {
		if resource_gives(field, e, good) { continue }
		element := field.next_grow[e]
		for _ in 0 ..< MAX_RESOURCE_CHAIN {
			if element < 0 || int(element) >= len(field.next_grow) { break }
			if resource_gives(field, int(element), good) { return true }
			element = field.next_grow[element]
		}
	}
	return false
}

// player_view_game_spots appends the cells of the huntable animals on the
// whole map: the game the human sees grazing there. Reads the map only.
player_view_game_spots :: proc(view: ^Player_View, out: ^[dynamic][2]int) {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return }
	for &animal in economy.animals.animals {
		if animal.state == .Gone || !animal_huntable(&economy.animals, &animal) || animal_hunt_kept(economy, &animal) { continue }
		x, y := animal_cell(&animal)
		// Nor in an enemy's keep: his huntsmen never take it (hunt_find).
		if economy_near_enemy(economy, view.player, x, y) { continue }
		append(out, [2]int{x, y})
	}
}

// player_view_field_ground: the ground at (x, y) suits the farmer's grain
// (the green land the map shows; ground_fits for a grain seedling).
player_view_field_ground :: proc(view: ^Player_View, x, y: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world || economy.landscape == nil || !walk_grid_inside(&economy.grid, x, y) { return false }
	for seed in economy.grain_seeds {
		if int(seed) < 0 || int(seed) >= len(economy.landscape.elements) { continue }
		if ground_fits(&economy.ground, &economy.landscape.elements[seed], x, y) { return true }
	}
	return false
}

// player_view_sowable: a farmer could sow (x, y) now: the ground suits a grain
// seedling and nothing stands there (sow_cell_fits, the farmer's own test).
player_view_sowable :: proc(view: ^Player_View, x, y: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world || economy.landscape == nil { return false }
	for seed in economy.grain_seeds {
		if int(seed) < 0 || int(seed) >= len(economy.landscape.elements) { continue }
		if sow_cell_fits(economy, economy.landscape, &economy.landscape.elements[seed], x, y) { return true }
	}
	return false
}

// player_view_footprint_cells appends the cells a house of this type placed
// at (x, y) would take: its ground and the ring it keeps clear (the outline
// the build window shows).
player_view_footprint_cells :: proc(view: ^Player_View, house, x, y: int, out: ^[dynamic][2]int) {
	w := &view.place_world
	if w.economy == nil || w.economy.landscape == nil { return }
	element, found := construction_footprint(w.economy, w.houses, house)
	if !found { return }
	for run in landscape_area(w.economy.landscape, w.economy.landscape.elements[element].extended_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			append(out, [2]int{cx, cy})
		}
	}
}

// player_view_footprint_green: a house of this type placed at (x, y) would
// cover green land with any cell of its ground or the ring it keeps clear (the
// outline the build window shows); with `margin`, also a cell next to one of
// them (the ground drawn green blends a little past the cells grain fits).
player_view_footprint_green :: proc(view: ^Player_View, house, x, y: int, margin := false) -> bool {
	w := &view.place_world
	if w.economy == nil || w.economy.landscape == nil { return false }
	element, found := construction_footprint(w.economy, w.houses, house)
	if !found { return false }
	for run in landscape_area(w.economy.landscape, w.economy.landscape.elements[element].extended_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			if player_view_field_ground(view, cx, cy) { return true }
			if !margin { continue }
			for nb in cell_neighbours(cx, cy) {
				if player_view_field_ground(view, nb[0], nb[1]) { return true }
			}
		}
	}
	return false
}

// player_view_walkable: a creature may stand at (x, y) (not water, rock or a
// house), as the map shows it.
player_view_walkable :: proc(view: ^Player_View, x, y: int) -> bool {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world || !walk_grid_inside(&economy.grid, x, y) { return false }
	return !walk_grid_blocked(&economy.grid, x, y)
}

// player_view_map_size is the map's width and height in cells; 0, 0 without
// a map.
player_view_map_size :: proc(view: ^Player_View) -> (width, height: int) {
	economy := view.place_world.economy
	if economy == nil { return 0, 0 }
	return economy.grid.width, economy.grid.height
}

// Player_Road_Ground: what the road tool shows of a cell. Open: a road may go
// on it and it is none yet (economy_can_pave); Road: a finished road;
// Blocked: neither (water, unbuildable ground, a house, off the map).
Player_Road_Ground :: enum u8 {
	Blocked,
	Open,
	Road,
}

// player_view_road_ground is the cell's Player_Road_Ground; road orders on it
// are not counted (player_view_road_markers lists them).
player_view_road_ground :: proc(view: ^Player_View, x, y: int) -> Player_Road_Ground {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world || !walk_grid_inside(&economy.grid, x, y) { return .Blocked }
	if economy_road_cell(economy, x, y) { return .Road }
	return economy_can_pave(economy, x, y) ? .Open : .Blocked
}

// player_view_road_markers fills `own` with the cells of his road orders not
// yet paved and `others` with every other player's, as the map shows the
// markers.
player_view_road_markers :: proc(view: ^Player_View, own, others: ^[dynamic][2]int) {
	clear(own)
	clear(others)
	economy := view.place_world.economy
	if economy == nil { return }
	for &order in economy.road_orders {
		append(order.player == view.player ? own : others, [2]int{order.x, order.y})
	}
}

// player_view_road_orders: how many of his road orders are not yet paved.
player_view_road_orders :: proc(view: ^Player_View) -> int {
	economy := view.place_world.economy
	if economy == nil { return 0 }
	n := 0
	for &order in economy.road_orders { if order.player == view.player { n += 1 } }
	return n
}

// player_view_road_step_time is a step onto a road as a share of a step off
// one: the step speed onto a road is WalkSpeed x road_speed_num /
// road_speed_den (needs config, 0x4172f1), so the time is den / num (2/3 by
// default); 1 without a world.
player_view_road_step_time :: proc(view: ^Player_View) -> f64 {
	economy := view.place_world.economy
	if economy == nil { return 1 }
	c := &economy.needs.config
	return f64(max(c.road_speed_den, 1)) / f64(max(c.road_speed_num, 1))
}

// player_view_people_reach: the rings round (cx, cy) past which no site of
// his can lie. A site needs one of his people within the vicinity
// (construction.vicinity_cells, construction_own_creature_near), and a cell
// within n cell steps lies within n + 1 rings, so his farthest person's ring
// plus that; 0 when he has nobody on the map, false without a world.
player_view_people_reach :: proc(view: ^Player_View, cx, cy: int) -> (reach: int, ok: bool) {
	w := &view.place_world
	if w.economy == nil || w.session == nil { return 0, false }
	economy, session := w.economy, w.session
	farthest := -1
	for &walker in economy.pool.walkers {
		if walker.dead || walker.settler < 0 || walker.settler >= len(session.settlers) { continue }
		entry := &session.settlers[walker.settler]
		if entry.dead || entry.player != view.player { continue }
		farthest = max(farthest, abs(walker.x - cx), abs(walker.y - cy))
	}
	if farthest < 0 { return 0, true }
	return farthest + economy.config.construction.vicinity_cells + 1, true
}

// player_view_open_near: the cell one may stand on fewest steps from (x, y)
// over the blocked ground round it, (x, y) itself when open
// (walk_grid_nearest_open); false without a map or with none near.
player_view_open_near :: proc(view: ^Player_View, x, y: int) -> (ox, oy: int, ok: bool) {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return x, y, false }
	ox, oy, _, ok = walk_grid_nearest_open(&economy.grid, x, y)
	return
}

// player_view_door is the door cell of one of his houses; false without one.
player_view_door :: proc(view: ^Player_View, workplace: int) -> (x, y: int, ok: bool) {
	economy := view.place_world.economy
	if economy == nil || workplace < 0 || workplace >= len(economy.doors) { return 0, 0, false }
	return economy.doors[workplace][0], economy.doors[workplace][1], true
}

// player_view_site_door is where the door of a house of this type placed at
// (x, y) would be (the build window's outline shows it).
player_view_site_door :: proc(view: ^Player_View, house, x, y: int) -> (dx, dy: int) {
	houses := view.place_world.houses
	if houses == nil || house < 0 || house >= len(houses.houses) { return x, y }
	if d := &houses.houses[house]; d.has_entry { return footprint_cell(x, y, d.entry_x, d.entry_y) }
	return x, y
}

// player_view_walk_flood writes the walking distance in steps from (x, y) to
// every cell, by cell index (y * width + x), -1 where one cannot walk: a
// flood over the cells the walkers' search may enter (the map shows water,
// houses, mountains and forest), so a spot behind an obstacle counts the
// whole way round. Returns the map width, 0 without a map.
player_view_walk_flood :: proc(view: ^Player_View, x, y: int, steps: ^[dynamic]i32, queue: ^[dynamic][2]int, through_trees := false) -> int {
	economy := view.place_world.economy
	if economy == nil || !economy.has_world { return 0 }
	grid := &economy.grid
	if !walk_grid_inside(grid, x, y) { return 0 }
	resize(steps, grid.width * grid.height)
	for &s in steps { s = -1 }
	clear(queue)
	steps[y * grid.width + x] = 0
	append(queue, [2]int{x, y})
	for head := 0; head < len(queue); head += 1 {
		c := queue[head]
		next := steps[c[1] * grid.width + c[0]] + 1
		for nb in cell_neighbours(c[0], c[1]) {
			if walk_grid_blocked(grid, nb[0], nb[1]) {
				// With through_trees, a cell only trees and logs cover counts as
				// open: the walk once a woodcutter has cleared them.
				if !through_trees || !walk_grid_inside(grid, nb[0], nb[1]) { continue }
				j := nb[1] * grid.width + nb[0]
				if grid.flags[j] & WALK_BLOCKED != 0 || construction_covers(economy, j, .Trees) > 0 { continue }
			}
			i := nb[1] * grid.width + nb[0]
			if steps[i] >= 0 { continue }
			steps[i] = next
			append(queue, nb)
		}
	}
	return grid.width
}

// player_view_check_place is the build window's preview for the view's
// player: the refusal Command_Place_Site would meet (construction_check_place).
player_view_check_place :: proc(view: ^Player_View, house, x, y: int, clear_trees := false) -> Command_Refusal {
	w := &view.place_world
	return construction_check_place(w.economy, w.session, w.houses, view.player, house, x, y, clear_trees ? .Trees : .None)
}
