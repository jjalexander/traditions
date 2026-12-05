package cultures

import pq "core:container/priority_queue"
import "core:math"
import "core:slice"

// Scripted computer players (docs/AI.md, "Scripted computer players"): the
// engine side of the rule language (computer_script.odin). Like AoE2's engine,
// which sends idle villagers to work and places the buildings a script asks
// for, it does the work no rule names every turn, and it carries out the
// facts and actions the rules use. It reads only the player's view and acts
// only by Player_Commands, like the human (computer_player_test.odin scans the
// source).
//
// Always on, every turn (the settings are strategic numbers):
//   staffing   every staff-period seconds each house short of workers takes
//              one free man: food houses first; 1 worker a workshop,
//              store-workers a store. His own trade works there: Assign; a
//              trade it employs is on his list: Change Trade and Assign in the
//              same turn (a later Assign came too late: another rule took the
//              freed man first); a course of a school with a seat: Enroll,
//              Assign when he holds the master's trade.
//   builders   up to `builders` builders are kept (no other rule takes them);
//              while a site stands and fewer exist, a free man takes the
//              builder row; an idle kept builder goes to the site with fewest.
//   homes      every 30 s each empty dwelling gets the nearest homeless woman
//              (within 100 cells); each turn one dwelling with room takes one.
//   needs      soldiers and scouts outside: Eat! under 30 % food with food
//              within 50 cells, else Sleep! under 25 % sleep; not again for 30 s.
//   beer       a barracks holding beer calls in its nearest fit soldier under
//              100 beer: Support with beer, then Leave barracks.
//   bonus      every bonus point goes to strength, stamina, rhetoric, piety.
//   posts      a merchant with no posts gets his two nearest stores.
//   roads      every 30 s, with no road order left, stone above a reserve and
//              every site manned: the road between two of his doors whose
//              walking time saved (his people's measured footsteps) most
//              exceeds its stone's price; its stone is owed until it is
//              paved, withdrawn only if an end building goes (ai_roads).
//   refusals   a man whose order was refused is left alone for 30 s.
// One owner per man per turn: every rule and service skips a man an order of
// this turn, a pending trade change or a rest already names.

SCRIPT_TRADE_WAIT :: 30.0
SCRIPT_SCHOOL_WAIT :: 300.0
SCRIPT_COOLDOWN :: 30.0
SCRIPT_HOME_PERIOD :: 30.0
SCRIPT_HOME_RANGE :: 100
SCRIPT_EAT_BELOW :: 30
SCRIPT_SLEEP_BELOW :: 25
SCRIPT_EAT_REACH :: 50
SCRIPT_KIT_FIT :: 50
SCRIPT_BEER_BELOW :: 100
SCRIPT_KIT_WAIT :: 120.0
SCRIPT_GROUND_PERIOD :: 15.0
// Workers housed near their work (the user's way of playing): house-workers
// moves an important worker's family when a dwelling with room lies at least
// SCRIPT_REHOME_GAIN cells nearer his workplace than his home; court-workers
// sends single men whose work ranks SCRIPT_COURT_RANK or more to look for a
// wife. Policy.
SCRIPT_REHOME_GAIN :: 12
SCRIPT_COURT_RANK :: 2
// The site search: rings round the store from SCRIPT_SITE_NEAR to
// SCRIPT_SITE_REACH cells (build-far: to SCRIPT_FAR_REACH, keeping
// SCRIPT_HOSTILE_KEEP off hostile houses and soldiers), fish within
// SCRIPT_FISH_RANGE steps, game within SCRIPT_GAME_RANGE. Policy. When no
// ring has a site, the rings go on out to the whole map (ai_search_beyond,
// the user's rule: no limit).
SCRIPT_SITE_NEAR :: 3
SCRIPT_SITE_REACH :: 20
SCRIPT_FAR_REACH :: 40
SCRIPT_HOSTILE_KEEP :: 25
// Every site keeps off hostile houses and soldiers: SCRIPT_SITE_KEEP cells
// for a house whose men stay in, SCRIPT_HOSTILE_KEEP + SCRIPT_GATHER_ROAM for
// one whose men go out to gather (they walk that far from the door). Policy.
SCRIPT_SITE_KEEP :: 15
// A dwelling keeps SCRIPT_HOSTILE_KEEP off every other tribe's houses, friend
// or foe, not only hostile ones: nobody is hostile during the peace treaty,
// when most homes go up [O: the user: residences close to the enemy bases].
// A dwelling's site is the one with the least walking for its families (the
// user: optimise walking distances; ai_home_cost). Per meal of a husband
// [I, docs/NEEDS.md]: he walks from his work home and back
// SCRIPT_HOME_WORK_TRIPS times (sleep falls twice as fast as food, food loss
// being halved, and he eats on a home visit when below 7000, so on one visit
// in two), and his wife makes SCRIPT_HOME_STORE_TRIPS food runs from the
// store and back (a carried food is 2 pantry units: his meal and hers).
SCRIPT_HOME_WORK_TRIPS :: 2
SCRIPT_HOME_STORE_TRIPS :: 1
// A workplace whose good does not come back (ai_runs_dry: a fisher's or
// huntsman's tent, a miner's) stands for only part of a dwelling's life; his
// family then works elsewhere, counted from the stores [O: the user: count
// that food tents run dry]. Of his SCRIPT_HOME_WORK_TRIPS,
// SCRIPT_HOME_DRY_WORK_TRIPS count from such a workplace, as it lasts about
// half the dwelling's life [A]. Any share below 3/4 puts a one-family home by
// the store.
SCRIPT_HOME_DRY_WORK_TRIPS :: 1
// The green land round his farms' doors is kept for their grain, where the
// farmer sows first. While he has a farm, a house first takes a near site
// with no cell of its outline on green land, round every centre in turn
// (ai_place); failing that, within SCRIPT_FIELD_CORE cells of a farm door no
// other house ever covers it, and out to SCRIPT_FIELD_RANGE it is avoided
// while another near site exists. Policy.
SCRIPT_FIELD_RANGE :: 10
SCRIPT_FIELD_CORE :: 6
SCRIPT_GATHER_ROAM :: 15
SCRIPT_FISH_RANGE :: 6
SCRIPT_GAME_RANGE :: 15
// A fisher's tent is alive while water with fish lies within the fisher's own
// search round its door: JobWalkRange 100 / 3 x 0.4 = 13 steps (fish_find).
SCRIPT_FISH_REACH :: 13
// A shepherd's house: its site has a sheep within SCRIPT_SHEEP_RANGE steps of
// its placement cell that no shepherd's house of his already has within
// SCRIPT_SHEEP_REACH of its door; it is alive while a sheep, woolly or shorn,
// stands within his own search, SCRIPT_GATHER_SEARCH of its door (sheep_find,
// JobWalkRange 100 x 0.4). A flock wanders: the same 4 sheep stood 5-22 steps
// from a hut's door in one game, and that hut made 265 wool, while the huts
// that made none or a few stood 23 or more steps from the nearest sheep [O:
// verify16, the shepherds lines minute by minute]. 15 rather than 8 lets a
// site stand within that swing; with the site scored by its walk to the
// nearest sheep it lost 15 % of its trips against 13 % at 8 [O: verify17,
// verify19]. Neither gives f_010's player 1 a site in most games: no free
// cell lies near his flock [O: verify19, the retry preview]. Both values
// guessed [A].
SCRIPT_SHEEP_RANGE :: 15
SCRIPT_SHEEP_REACH :: 20
JOB_SHEPHERD_MASTER :: 20
JOB_SHEPHERD_TRAINEE :: 63
// A gatherer's site (woodcutter, stone, clay, miner, gold miner, berries):
// SCRIPT_LAND_ENOUGH placements of its good within SCRIPT_LAND_RANGE steps.
// Policy.
SCRIPT_LAND_RANGE :: 10
SCRIPT_LAND_ENOUGH :: 3
// A fruit farm's site: ripe berry bushes within its collector's reach that no
// other fruit farm of his reaches. Guessed (docs/TO_MEASURE.md).
SCRIPT_FRUIT_ENOUGH :: 10
// A gatherer's site scores its walk from the store plus this many times its
// men's mean walk to the nearest SCRIPT_LAND_ENOUGH of its good. Guessed
// (docs/TO_MEASURE.md).
SCRIPT_GATHER_WEIGHT :: 2
// When no site has its good that near: within this many steps, inside the
// gatherer's reach (SCRIPT_GATHER_SEARCH). Policy.
SCRIPT_LAND_RANGE_FAR :: 30
// Sites go by the walk to their door from the store's door (or the door a
// build rule names), flooded again every SCRIPT_REACH_PERIOD seconds: the
// shortest walk wins, and none longer than SCRIPT_DETOUR_FACTOR x its ring +
// SCRIPT_DETOUR_SLACK steps. SCRIPT_DOOR_OFFSET: how far a door may lie from
// its anchor. Policy.
SCRIPT_REACH_PERIOD :: 15.0
SCRIPT_DETOUR_FACTOR :: 2
SCRIPT_DETOUR_SLACK :: 4
SCRIPT_DOOR_OFFSET :: 3
SCRIPT_BUILDER_ROW :: 55
// The carrier's trainee and master jobs and their job level (jobdescription:
// level 6 is the carriers').
SCRIPT_CARRIER_ROW :: 60
SCRIPT_CARRIER_MASTER :: 17
SCRIPT_CARRIER_LEVEL :: 6

Script_Pending_Kind :: enum u8 { Trade, School }

Script_Pending :: struct {
	settler, workplace: int,
	kind:               Script_Pending_Kind,
	since:              f64,
}

Script_Rest :: struct {
	settler: int,
	until:   f64,
}

Script_Retry :: struct {
	house: int,
	until: f64,
}

// Script_Rebuild: a salvaged gatherer (its workplace and house type) whose
// new house is searched for once it is gone, not before `until`.
Script_Rebuild :: struct {
	workplace, house: int,
	until:            f64,
}

Script_Ground :: struct {
	workplace: int,
	seen:      f64,
	// A hunter's house: the game its hunters can reach (ai_update_ground), and
	// when that last was at least its men, and when any last was in reach.
	hunts:     bool,
	game:      int,
	rich:      f64,
	hunted:    f64,
}

Script_Kit :: struct {
	settler, barracks: int,
	since:             f64,
}

// Script_Warrior: a soldier of the army out on an attack and the order he was
// last given (none, a creature, a house) with its target, so an order is not
// given again while it still holds (a repeated order restarts his swing).
Script_Warrior :: struct {
	settler: int,
	// Walk: to the army's rally point (target holds its cell, y * 65536 + x).
	order:   enum u8 {None, Creature, House, Walk},
	target:  int,
	// Times the same order was given again after it ended on its own.
	tries:   int,
	// Where he stood when last seen on a walk, and the looks since that found
	// him not moving, to tell a stalled walk.
	x, y:    int,
	stalls:  int,
	// His own cell round the rally point, where his walk of this leg ends
	// (ai_war_slots).
	slot:    [2]int,
	// While the army gets ready (ai_war_prepare): what he still has to do, and
	// until when no new nap or meal is ordered for him.
	prep:      enum u8 {Sleep, Eat, Ready},
	prep_wait: f64,
	// Seen asleep since the army formed.
	napped:    bool,
}

// Script_War: the army out on an attack (ai_attack): the target player, the
// house it goes for, its soldiers and its strength when it set out.
Script_War :: struct {
	active:      bool,
	target:      int,
	house:       int,
	strength:    int,
	soldiers:    [dynamic]Script_Warrior,
	next_decide: f64,
	// Getting ready before it sets out (ai_war_prepare), and since when.
	preparing:   bool,
	prep_since:  f64,
	// The cell the army gathers at before its next leg (ai_war_step), and
	// since when it waits there.
	rally:       [2]int,
	has_rally:   bool,
	leg_since:   f64,
	// The walking distances to the goal (player_view_walk_flood from it), its
	// cell and when they are flooded again; the map width, 0 for none.
	goal_steps:  [dynamic]i32,
	goal_queue:  [dynamic][2]int,
	goal_from:   [2]int,
	goal_at:     f64,
	goal_width:  int,
	// Until when each player counts as out of his armies' walking reach.
	unreachable: [COMBAT_PLAYERS]f64,
	// Until when someone could strike back (ai_watch_threat).
	threat_until: f64,
	// The target's houses this army found no way to (ai_war_raze).
	no_way:      [dynamic]int,
}

// Script_Walk: one store door's walking distances (ai_walk_from).
Script_Walk :: struct {
	from:  [2]int,
	// Through the cells only trees cover (player_view_walk_flood).
	trees: bool,
	at:    f64,
	width: int,
	steps: [dynamic]i32,
}

// Script_Outpost: the store he is founding by a distant resource (ai_outpost):
// where, for which row's resource, who walks there first, since when and when
// he was last sent.
Script_Outpost :: struct {
	target:      [2]int,
	house:       int,
	walker:      int,
	since, sent: f64,
	active:      bool,
}

// Script_Placed: a far gatherer he placed, waiting for its store.
// Script_Place_Note: a site ai_place ordered: its house type and anchor, the
// search pass (0 off the green land, 1 the rings, 2 beyond them) and the
// centre searched round (its index in ai_place's list, and its cell).
Script_Place_Note :: struct {
	house:  int,
	at:     [2]int,
	pass:   int,
	centre: int,
	from:   [2]int,
}

Script_Placed :: struct {
	at:    [2]int,
	since: f64,
}

Script_Timer :: struct {
	on: bool,
	at: f64,
}

Script_Ai :: struct {
	script:   Script,
	player:   int,
	rng:      u32,
	orders:   [dynamic]Player_Command,
	pending:  [dynamic]Script_Pending,
	resting:  [dynamic]Script_Rest,
	retry:    [dynamic]Script_Retry,
	// Rows whose reservation was given up, searching without the trees
	// counted as gone until then (ai_tend_plans).
	no_clear: [dynamic]Script_Retry,
	// Dead houses salvaged whose new house is still to be placed
	// (ai_rebuild_salvaged).
	rebuild:  [dynamic]Script_Rebuild,
	ground:   [dynamic]Script_Ground,
	// When each land gatherer's house last had its good in its men's reach
	// (ai_update_land, ai_demolish_exhausted).
	land:     [dynamic]Script_Ground,
	kits:     [dynamic]Script_Kit,
	war:      Script_War,
	reserved: [dynamic]int,
	// The boys seen as children, and the men who grew up since, each with the
	// time until which the army may still take him (ai_draft).
	boys:       [dynamic]int,
	new_adults: [dynamic]Script_Rest,
	// The builder crew: up to `builders` men kept for building, who carry at a
	// store while nothing is being built (ai_builders).
	crew:     [dynamic]int,
	// The houses keep-staffed names, each with the rule that names it, bottom
	// of each ladder first: the other staffing rules leave their men there,
	// and a man leaves one only for a house the same rule names after it
	// (ai_keep_staffed).
	kept:     [dynamic]Script_Kept,
	disabled: [dynamic]bool,
	goals:    [SCRIPT_GOALS]int,
	timers:   [SCRIPT_TIMERS]Script_Timer,
	sn:       [Script_Sn]int,
	next_staff, next_homes, next_ground, next_recruit: f64,
	sites_this_turn: int,
	// Whether green land is scarce round the base (ai_green_scarce), worked out
	// once.
	green_known, green_scarce: bool,
	green_spots: [dynamic][2]int,
	// Counters for the docs and tests: orders given by each action, rules fired.
	acted:    [Script_Action_Kind]int,
	fired:    int,
	staffed, births, searches, homes, recruits, kitted, promoted, stationed: int,
	// Repairs ordered (ai_builders).
	repaired: int,
	// Builders taken off a road they were paving: to a repair, to a site
	// (ai_builders).
	paver_repairs, paver_sites: int,
	// Recruits armed, by the kit they were armed with.
	kitted_as: [Barracks_Option]int,
	// New adults sent to the barracks (ai_draft; counted in recruits too).
	drafted: int,
	// Every man sent to a barracks as a recruit, once each (for the trace: what
	// became of them).
	recruited: [dynamic]int,
	// Attack orders on a manned hostile house a soldier stood by (ai_storm_towers).
	stormed: int,
	// Armies sent out, wars declared, armies that fell back, and the attack
	// orders given.
	armies, wars, retreats, attacks: int,
	// Armies that broke up after getting ready (too few left, no player weak
	// enough then, or not all ready in time), and the seconds armies spent
	// getting ready (ai_war_prepare).
	disbanded:    int,
	// Armies called off while getting ready, and armies not formed, because
	// the food would not feed them (ai_war_prepare, ai_attack).
	called_off:   int,
	food_short:   int,
	// Armies formed keeping nobody home, as nobody could strike back
	// (ai_attack, ai_watch_threat).
	none_kept:    int,
	prep_seconds: f64,
	// Walks to a rally point ordered, and refused (ai_war_march).
	marches, marches_refused: int,
	courted, rehoused: int,
	// Why placing a site failed, by reason (ai_place), and why a build-path
	// goal was passed over (ai_next_path_row).
	refused:      [Place_Refusal]int,
	path_refused: [Place_Refusal]int,
	// The walking distances from a door (ai_walk_steps), by cell, which door,
	// and when they are flooded again.
	walk:       [dynamic]i32,
	walk_queue: [dynamic][2]int,
	walk_from:  [2]int,
	walk_at:    f64,
	walk_width: int,
	walks:      [dynamic]Script_Walk,
	// The outpost being founded, the targets given up on, and how many
	// outpost stores he placed (ai_outpost).
	outpost:        Script_Outpost,
	outpost_failed: [dynamic][2]int,
	outpost_placed: [dynamic]Script_Placed,
	outposts:       int,
	// How ai_place found each site it placed (the autoplay site trace).
	places:         [dynamic]Script_Place_Note,
	// Roads (ai_roads): his people's footsteps and the route search's scratch.
	roads:          Script_Roads,
	// What scale-bread measures of the bread chain (ai_bread_sample).
	bread:          Script_Bread,
	// The warrior he trains next and how pursue-kit works toward his kit
	// (ai_pursue_kit): the rank-I kit drawn (held until a recruit is armed
	// with it or it stalls), how many times one was drawn, the house and step
	// of the latest pass, and the stall clock.
	kit:            Script_Kit_Focus,
	// Whether he keeps his last pelts for a hunter's tent (ai_pelt_hold),
	// worked out once per view time; hunter's tents supply-pelts placed.
	pelt_hold_at:   f64,
	pelt_hold:      bool,
	pelt_brake:     bool,
	pelt_brake_since: f64,
	pelt_sites:     int,
	pelt_released:  int,
	// The last house torn down for its pelt (ai_pelt_salvage): when, where
	// its refund lies, and how many so far.
	pelt_salvage_at:   f64,
	pelt_salvage_spot: [2]int,
	pelt_salvaged:     int,
}

// Script_Kit_Focus: the next warrior's kit and the step pursue-kit took.
Script_Kit_Focus :: struct {
	target: Barracks_Option,
	chosen: bool,
	picks:  int,
	house:  string,
	step:   Kit_Step,
	good:   int,
	// Why ai_place refused the site, with step .Refused.
	refusal: Place_Refusal,
	// Until when each warrior is set aside after his kit stalled
	// (SCRIPT_KIT_STUCK), and how many times one was.
	aside:  [Barracks_Option]f64,
	stalls: int,
	// When the kit last moved on (ai_pursue_kit), the most of its scarcer
	// good held since it was drawn, and when pursue-kit last ran.
	moved_at:  f64,
	scarce:    int,
	last_pass: f64,
	// The latest pass's order freed a workshop's man (ai_kit_free_input).
	freed:     bool,
	// Why each kit was out of reach at the latest draw (trace).
	why:       [Barracks_Option]Kit_Reach_Why,
}

// Kit_Step: what the latest pursue-kit pass did, or why it stopped, at
// `house` (Script_Kit_Focus).
Kit_Step :: enum u8 {
	None,      // nothing to do: the kit's goods are held or being made
	Making,    // the house stands staffed with its inputs: nothing to do there
	Staff,     // sent a man to the house
	Freed,     // took the worker from a workshop outside the kit that used up a short input
	Build,     // placed (or reserved) the house's site
	Unstaffed, // the house, standing or in the window, has nobody who can work it
	Material,  // the house cannot be paid for and its materials could not be pursued
	Retrying,  // the house's site search failed lately
	Refused,   // ai_place refused the house's site for another reason (Script_Kit_Focus.refusal)
	Blocked,  // no house makes the good, in the window or unlockable
	Stocked,   // SCRIPT_KIT_BUFFER full kits of the warrior are held: nothing pursued
}

// Script_Bread: the bread chain as scale-bread watches it. Each bakery's and
// mill's input rows (and every other workshop's that takes goods in, for
// build-workshop's ai_copy_waits), sampled every think while it has a worker; per window
// (SCRIPT_BREAD_WINDOW) the goods it lacked a whole unit of in at least
// SCRIPT_BREAD_SHORT_PERCENT of the samples (`short`). The trend of his total
// stock of food, flour and grain (BREAD_STOCK_GOODS, over all his houses,
// pantries included): goods a minute, the last window's change averaged with
// the trend before.
Script_Bread :: struct {
	houses:    [dynamic]Script_Bread_House,
	window_at: f64,
	windows:   int,
	stock_at:  [len(BREAD_STOCK_GOODS)]int,
	trend:     [len(BREAD_STOCK_GOODS)]f64,
	placed_at: f64,
}

// BREAD_STOCK_GOODS: the stocks scale-bread follows, each the product of one
// step of the chain: the bakery's food, the mill's flour, the farm's grain.
BREAD_STOCK_GOODS :: [3]int{GOOD_FOOD, GOOD_FLOUR, GOOD_GRAIN}

Script_Bread_House :: struct {
	workplace: int,
	samples:   int,
	lacked:    [GOOD_TYPES]i32,
	short:     Good_Mask,
	// Windows closed with samples (a worker in it): `short` is measured.
	windows:   int,
}

// computer_player_script loads config/ai/default.per (or `path`) and makes the
// scripted player; false when the script does not load.
computer_player_script :: proc(player: int, seed: u32, path := SCRIPT_DEFAULT_PATH) -> (Computer_Player, bool) {
	script, ok := script_load(path)
	if !ok { return {}, false }
	return computer_player_from_script(player, seed, script), true
}

// computer_player_from_script makes the player from a parsed script, which it
// then owns.
computer_player_from_script :: proc(player: int, seed: u32, script: Script) -> Computer_Player {
	a := new(Script_Ai)
	a.script = script
	a.player = player
	a.rng = computer_player_seed(seed, player)
	if a.rng == 0 { a.rng = 1 }
	a.sn = SCRIPT_SN_DEFAULTS
	resize(&a.disabled, len(script.rules))
	// Players start their passes on different seconds.
	a.next_staff = f64(player % 5)
	a.next_homes = f64(player % int(SCRIPT_HOME_PERIOD))
	a.roads.next = f64(player % int(SCRIPT_ROAD_PERIOD))
	return Computer_Player{name = "script", player = player, memory = a, think = script_think, destroy = script_destroy}
}

@(private = "file")
script_destroy :: proc(memory: rawptr) {
	a := (^Script_Ai)(memory)
	destroy_script(&a.script)
	delete(a.orders)
	delete(a.pending)
	delete(a.resting)
	delete(a.retry)
	delete(a.no_clear)
	delete(a.rebuild)
	delete(a.ground)
	delete(a.land)
	delete(a.green_spots)
	delete(a.kits)
	delete(a.war.soldiers)
	delete(a.war.goal_steps)
	delete(a.war.goal_queue)
	delete(a.war.no_way)
	delete(a.reserved)
	delete(a.boys)
	delete(a.recruited)
	delete(a.new_adults)
	delete(a.crew)
	delete(a.kept)
	delete(a.disabled)
	delete(a.walk)
	delete(a.walk_queue)
	delete(a.outpost_failed)
	delete(a.outpost_placed)
	delete(a.places)
	ai_roads_destroy(&a.roads)
	for &w in a.walks { delete(w.steps) }
	delete(a.walks)
	delete(a.bread.houses)
	free(a)
}

script_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	a := (^Script_Ai)(memory)
	clear(&a.orders)
	a.sites_this_turn = 0
	if view.eliminated { return nil }
	ai_bread_sample(a, view)
	ai_note_refusals(a, view)
	ai_resolve_pending(a, view)
	ai_reserve_builders(a, view)
	// Before any staffing rule sees a new adult.
	ai_draft(a, view)
	if view.seconds >= a.next_ground {
		a.next_ground = view.seconds + SCRIPT_GROUND_PERIOD
		ai_update_ground(a, view)
		ai_update_land(a, view)
		if a.sn[.Outposts] > 0 {
			ai_outpost(a, view)
			ai_outpost_store(a, view)
			ai_outpost_merchant(a, view)
		}
	}
	if view.seconds >= a.next_staff {
		a.next_staff = view.seconds + f64(max(a.sn[.Staff_Period], 1))
		ai_staff(a, view)
	}
	ai_builders(a, view)
	ai_tend_plans(a, view)
	if view.seconds >= a.next_homes {
		a.next_homes = view.seconds + SCRIPT_HOME_PERIOD
		ai_homes_empty(a, view)
	}
	ai_homes_fill(a, view)
	ai_soldier_needs(a, view)
	ai_storm_towers(a, view)
	ai_beer(a, view)
	ai_station(a, view)
	ai_spend_bonus(a, view)
	ai_merchant_posts(a, view)
	ai_road_heat(&a.roads, view)
	if view.seconds >= a.roads.next {
		a.roads.next = view.seconds + SCRIPT_ROAD_PERIOD
		ai_roads(a, view)
	}
	for &rule, i in a.script.rules {
		if a.disabled[i] { continue }
		holds := true
		for &f in rule.facts {
			if !ai_fact(a, view, &f) { holds = false; break }
		}
		if !holds { continue }
		a.fired += 1
		for &action in rule.actions { ai_action(a, view, &action, i) }
	}
	return a.orders[:]
}

// ---------------------------------------------------------------- helpers

ai_settler :: proc(view: ^Player_View, settler: int) -> ^Player_Settler_View {
	for &s in view.settlers { if s.settler == settler { return &s } }
	return nil
}

ai_house :: proc(view: ^Player_View, workplace: int) -> ^Player_House_View {
	for &h in view.houses { if h.workplace == workplace { return &h } }
	return nil
}

ai_menu_row :: proc(view: ^Player_View, house: int) -> ^Player_Menu_House {
	for &row in view.menu { if row.house == house { return &row } }
	return nil
}

// ai_house_row: the build window row a standing house counts as: its own
// type's; for a tribal building that keeps its own logic and that no row
// offers, the row of a gatherer from the land (not a farm or a food house)
// whose trades take in every trade the house employs. The Native Americans
// have two woodcutter's tents in the data, `indians_woodworker` (which the
// woodcutter's tent variant is drawn as) and `indians_worker`, both named
// "Woodcutter's tent" and employing woodcutters (docs/tech_trees/README.md).
// A placed `indians_worker` keeps its own logic and picture (the user: leave
// it out of the tree) and counts as their woodcutter's tent [O: the user saw
// it and a variant tent beside it on Bone Valley; the AI had placed the
// variant in minute 1 and it stood empty, its master working in the other;
// research/ai/second_woodcutter.md]. nil for none.
ai_house_row :: proc(view: ^Player_View, h: ^Player_House_View) -> ^Player_Menu_House {
	if row := ai_menu_row(view, h.house); row != nil { return row }
	if job_set_count(h.jobs) == 0 { return nil }
	for &row in view.menu {
		if _, gathers := player_view_land_good(view, &row); !gathers || ai_sows(&row) || ai_food_resource(&row) != nil { continue }
		inside := true
		for word, i in h.jobs.bits { if word & ~row.jobs.bits[i] != 0 { inside = false } }
		if inside { return &row }
	}
	return nil
}

ai_menu_named :: proc(view: ^Player_View, name: string) -> ^Player_Menu_House {
	for &row in view.menu { if row.name == name { return &row } }
	return nil
}

ai_distance :: proc(ax, ay, bx, by: int) -> int {
	return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
}

// ai_roll is rand % 100 from the player's own xorshift generator.
ai_roll :: proc(a: ^Script_Ai) -> int {
	x := a.rng
	x ~= x << 13
	x ~= x >> 17
	x ~= x << 5
	a.rng = x
	return int(x % 100)
}

// ai_command_settler: the settler a command names; -1 for none.
ai_command_settler :: proc(c: Player_Command) -> int {
	switch v in c {
	case Command_Change_Trade: return v.settler
	case Command_Assign_Workplace: return v.settler
	case Command_Detach_Workplace: return v.settler
	case Command_Enroll: return v.settler
	case Command_Spend_Bonus: return v.settler
	case Command_Go_To: return v.settler
	case Command_Assign_Post: return v.settler
	case Command_Clear_Post: return v.settler
	case Command_Attack: return v.settler
	case Command_Attack_House: return v.settler
	case Command_Eat: return v.settler
	case Command_Sleep: return v.settler
	case Command_Assign_Home: return v.settler
	case Command_Detach_Home: return v.settler
	case Command_Search_Spouse: return v.settler
	case Command_Give_Birth: return v.settler
	case Command_Barracks: return v.settler
	case Command_Repair: return v.settler
	case Command_Declare_War, Command_Store_Policy, Command_Place_Site, Command_Plan_Site, Command_Cancel_Plan, Command_Plan_Road, Command_Cancel_Road, Command_Demolish, Command_Salvage:
	}
	return -1
}

// ai_named: an order of this turn, a pending trade change or a rest names him.
ai_named :: proc(a: ^Script_Ai, settler: int) -> bool {
	for order in a.orders { if ai_command_settler(order) == settler { return true } }
	for p in a.pending { if p.settler == settler { return true } }
	for r in a.resting { if r.settler == settler { return true } }
	return false
}

ai_reserved :: proc(a: ^Script_Ai, settler: int) -> bool {
	for r in a.reserved { if r == settler { return true } }
	return false
}

ai_rest :: proc(a: ^Script_Ai, settler: int, until: f64) {
	for &r in a.resting {
		if r.settler == settler { r.until = max(r.until, until); return }
	}
	append(&a.resting, Script_Rest{settler = settler, until = until})
}

// ai_free: a man with no workplace (or a visitor's place) who can take one
// and is not studying, nor a recruit on his way to a barracks or in one (his
// workplace is cleared when he is recruited) [O: verify10, 894 recruit orders
// went to 457 men, the same walking recruit ordered again every 30 s, and 43
// were taken on the way by a staffing rule].
ai_free :: proc(s: ^Player_Settler_View) -> bool {
	return s.takes_workplace && !s.studying && (s.workplace < 0 || s.slot == .Visitor) && !ai_recruit(s) && !ai_building_errand(s)
}

// ai_building_errand: a builder at work without a workplace, repairing a
// house or paving a road order. A workplace or trade given to him ends it,
// so he counts as busy (the guards knew repairing and not paving, so a
// paving builder was free to any staffing rule).
ai_building_errand :: proc(s: ^Player_Settler_View) -> bool {
	return s.repairing || s.paving
}

// ai_recruit: a man who is no soldier yet on the barracks errand (walking to a
// barracks as a recruit, or inside one waiting for his kit).
ai_recruit :: proc(s: ^Player_Settler_View) -> bool {
	return s.class != .Soldier && s.errand == .Barracks
}

// ai_available: free, not a kept builder and not named this turn.
ai_available :: proc(a: ^Script_Ai, s: ^Player_Settler_View) -> bool {
	return ai_free(s) && !ai_reserved(a, s.settler) && !ai_named(a, s.settler)
}

ai_is_builder :: proc(s: ^Player_Settler_View) -> bool {
	return s.job == JOB_BUILDER_TRAINEE || s.job == JOB_BUILDER_MASTER
}

ai_makes_food :: proc(h: ^Player_House_View) -> bool {
	return ai_producer_kind(h.kind) && GOOD_FOOD in h.stock.outgoing
}

// ai_trade_for: the trade he would work at a house with these jobs: his own
// (Assign at once), else a row of his list (mastered first, then the lowest
// number); -1 when none.
ai_trade_for :: proc(s: ^Player_Settler_View, jobs: Job_Set) -> (job: int, now: bool) {
	if s.job != CIVILIAN_JOB && job_set_has(jobs, s.job) { return s.job, true }
	for pass in 0 ..< 2 {
		for j in 0 ..= MAX_JOB_NUMBER {
			if j == CIVILIAN_JOB || !job_set_has(jobs, j) || !job_set_has(s.trades, j) { continue }
			if pass == 0 && !job_set_has(s.trades_mastered, j) { continue }
			return j, false
		}
	}
	return -1, false
}

// ai_send sends him to the house: Assign when his trade works there, else
// Change Trade and Assign in the same turn (pending for SCRIPT_TRADE_WAIT, in
// case the Assign did not take).
ai_send :: proc(a: ^Script_Ai, view: ^Player_View, s: ^Player_Settler_View, workplace: int, jobs: Job_Set) -> bool {
	job, now := ai_trade_for(s, jobs)
	if job < 0 { return false }
	// Nobody into a pelt workshop while the pelts are kept (ai_pelt_brake),
	// whichever rule sends him.
	if h := ai_house(view, workplace); h != nil && ai_staffing_held(a, view, h) { return false }
	if !now { append(&a.orders, Command_Change_Trade{settler = s.settler, job = job}) }
	append(&a.orders, Command_Assign_Workplace{settler = s.settler, workplace = workplace})
	if !now { append(&a.pending, Script_Pending{settler = s.settler, workplace = workplace, kind = .Trade, since = view.seconds}) }
	return true
}

// ai_queued: men this turn's orders or the pending list send to the house.
ai_queued :: proc(a: ^Script_Ai, workplace: int) -> int {
	n := 0
	for order in a.orders {
		if c, ok := order.(Command_Assign_Workplace); ok && c.workplace == workplace { n += 1 }
	}
	for p in a.pending {
		if p.workplace != workplace { continue }
		named := false
		for order in a.orders {
			if c, ok := order.(Command_Assign_Workplace); ok && c.settler == p.settler { named = true }
		}
		if !named { n += 1 }
	}
	return n
}

ai_count_name :: proc(view: ^Player_View, name: string) -> int {
	n := 0
	for &h in view.houses {
		if h.name == name { n += 1; continue }
		// A tribal building that counts as the row (ai_house_row).
		if ai_menu_row(view, h.house) == nil {
			if row := ai_house_row(view, &h); row != nil && row.name == name { n += 1 }
		}
	}
	for &s in view.sites { if s.name == name { n += 1 } }
	return n
}

ai_count_type :: proc(view: ^Player_View, house: int) -> int {
	n := 0
	for &h in view.houses { if h.house == house { n += 1 } }
	for &s in view.sites { if s.house == house { n += 1 } }
	return n
}

ai_count_kind :: proc(view: ^Player_View, kind: Player_House_Kind) -> int {
	n := 0
	for &h in view.houses { if h.kind == kind { n += 1 } }
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && row.kind == kind { n += 1 }
	}
	return n
}

ai_births_ordered :: proc(view: ^Player_View) -> int {
	n := 0
	for &s in view.settlers { if s.birth_order != 0 { n += 1 } }
	return n
}

// ---------------------------------------------------------------- refusals, pending

@(private = "file")
ai_note_refusals :: proc(a: ^Script_Ai, view: ^Player_View) {
	for result, i in view.last_results {
		if result == .None || i >= len(view.last_orders) { continue }
		settler := ai_command_settler(view.last_orders[i])
		if settler < 0 { continue }
		#partial switch c in view.last_orders[i] {
		// A refused attack is given again: the army forgets it.
		case Command_Attack, Command_Attack_House:
			for &w in a.war.soldiers { if w.settler == settler { w.order = .None } }
			continue
		// A refused walk to the rally point counts as a try (ai_war_step).
		case Command_Go_To:
			if ai_in_army(a, settler) {
				for &w in a.war.soldiers { if w.settler == settler { w.order = .None } }
				a.marches_refused += 1
				continue
			}
		case Command_Eat, Command_Sleep: continue
		case Command_Assign_Workplace:
			for j := len(a.kits) - 1; j >= 0; j -= 1 {
				if a.kits[j].settler == c.settler { ordered_remove(&a.kits, j) }
			}
		}
		ai_rest(a, settler, view.seconds + SCRIPT_COOLDOWN)
		for j := len(a.pending) - 1; j >= 0; j -= 1 {
			if a.pending[j].settler == settler { ordered_remove(&a.pending, j) }
		}
	}
	for i := len(a.resting) - 1; i >= 0; i -= 1 {
		if a.resting[i].until <= view.seconds { ordered_remove(&a.resting, i) }
	}
}

@(private = "file")
ai_resolve_pending :: proc(a: ^Script_Ai, view: ^Player_View) {
	for i := len(a.pending) - 1; i >= 0; i -= 1 {
		p := a.pending[i]
		s := ai_settler(view, p.settler)
		h := ai_house(view, p.workplace)
		wait := p.kind == .Trade ? SCRIPT_TRADE_WAIT : SCRIPT_SCHOOL_WAIT
		if s == nil || h == nil || view.seconds - p.since > wait || (s.workplace >= 0 && s.slot != .Visitor) {
			ordered_remove(&a.pending, i)
			continue
		}
		if s.studying || s.job == CIVILIAN_JOB || !job_set_has(h.jobs, s.job) { continue }
		// Not into a pelt workshop while the pelts are kept (ai_pelt_brake):
		// he waits, and goes once the brake is off or the wait runs out.
		if ai_staffing_held(a, view, h) { continue }
		ordered_remove(&a.pending, i)
		if h.workers < h.places {
			append(&a.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
		}
	}
}

// ---------------------------------------------------------------- staffing

@(private = "file")
ai_wanted :: proc(a: ^Script_Ai, h: ^Player_House_View) -> int {
	#partial switch h.kind {
	case .Storage: return min(a.sn[.Store_Workers], h.places)
	case .Workshop, .Other:
		if job_set_count(h.jobs) == 0 { return 0 }
		return min(1, h.places)
	}
	return 0
}

@(private = "file")
ai_staff :: proc(a: ^Script_Ai, view: ^Player_View) {
	// The chain of the kit decided on (pursue-kit), whose houses are staffed
	// (or a man schooled for them) though their inputs are not made yet.
	chain: Good_Mask
	masters: [dynamic]string
	if a.kit.chosen { chain, masters = ai_kit_chain(view, a.kit.target) }
	for pass in 0 ..< 2 {
		for &h in view.houses {
			if ai_makes_food(&h) != (pass == 0) { continue }
			// Nobody into a workshop outside that chain with none of its
			// inputs anywhere, as fill-places: pursue-kit frees such a house's
			// man for the chain, and refilling it every pass undid that [O:
			// verification runs, f_005/f_010: staffed and Pursue_Kit counts
			// matched one to one].
			if pass == 1 && ai_inputs_gone(view, &h) && h.stock.outgoing & chain == {} && !slice.contains(masters[:], h.name) { continue }
			// Nor into one that would use up the pelts kept for a hunter's
			// tent, or whose military goods are held.
			if ai_staffing_held(a, view, &h) { continue }
			// Nobody into a food house whose game or fish is gone (release-dead-ground
			// empties a fished-out tent), nor a hunter more than its game.
			open := ai_open_places(a, view, &h)
			if open == 0 { continue }
			wanted := ai_wanted(a, &h)
			// An outpost store keeps one worker: someone of his near the
			// ground for the gatherers' sites (the vicinity rule).
			if a.sn[.Outposts] > 0 && ai_is_outpost(view, &h) { wanted = min(wanted, 1) }
			workers := h.workers + ai_queued(a, h.workplace)
			if wanted == 0 || workers >= wanted || workers >= open { continue }
			ai_staff_house(a, view, &h)
		}
	}
}

// ai_staff_house sends one man to the house: a man who already works its trade
// first, a master before a trainee, then anyone whose Change Trade list has
// it; nearest first within each. A man of a house whose good is gone
// (ai_dying_house_man) counts as free for a house of his trade [O: the user
// saw the Mayans build a new woodcutter's tent and hire rookies, while the
// master of the old tent, about to be torn down, and the masters it had let
// go stood by].
@(private = "file")
ai_staff_house :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) {
	tried := make([dynamic]int, context.temp_allocator)
	for {
		best: ^Player_Settler_View
		best_rank, best_d := max(int), max(int)
		for &s in view.settlers {
			if !ai_available(a, &s) && !ai_dying_house_man(a, view, &s, h) { continue }
			skip := false
			for t in tried { if t == s.settler { skip = true } }
			if skip { continue }
			rank := ai_staff_rank(&s, h.jobs)
			d := ai_distance(s.x, s.y, h.x, h.y)
			if rank < best_rank || (rank == best_rank && d < best_d) { best, best_rank, best_d = &s, rank, d }
		}
		if best == nil { return }
		append(&tried, best.settler)
		// His trade or one on his Change Trade list; nobody is sent to school
		// (the user's rule: the computer players staff by Change Trade).
		if ai_send(a, view, best, h.workplace, h.jobs) { a.staffed += 1; return }
	}
}

// ai_staff_rank: 0 a master of one of the house's trades, 1 a trainee of one,
// 2 anyone else.
ai_staff_rank :: proc(s: ^Player_Settler_View, jobs: Job_Set) -> int {
	if s.job == CIVILIAN_JOB || !job_set_has(jobs, s.job) { return 2 }
	return job_set_has(s.trades_mastered, s.job) ? 0 : 1
}

// ai_dying_house_man: a worker, in a trade of house h, of another house whose
// good is gone (ai_land_dead, ai_dead_food), which takes nobody new and comes
// down once replaced; not its last man while it still holds goods, which he
// carries out first (demolish-exhausted, the user's rule).
ai_dying_house_man :: proc(a: ^Script_Ai, view: ^Player_View, s: ^Player_Settler_View, h: ^Player_House_View) -> bool {
	if s.workplace < 0 || s.workplace == h.workplace || s.slot != .Worker || s.studying { return false }
	if ai_named(a, s.settler) || ai_reserved(a, s.settler) || s.job == CIVILIAN_JOB || !job_set_has(h.jobs, s.job) { return false }
	from := ai_house(view, s.workplace)
	if from == nil || !(ai_land_dead(a, view, from.workplace) || ai_dead_food(a, view, from)) { return false }
	if ai_salvage_holds(view, from) { return false }
	return from.workers > 1 || !ai_holds_goods(view, from)
}

// ---------------------------------------------------------------- builders

@(private = "file")
ai_reserve_builders :: proc(a: ^Script_Ai, view: ^Player_View) {
	clear(&a.reserved)
	if len(view.menu) == 0 { return }
	// The crew first, carrying or building: no other rule takes them.
	ai_crew_prune(a, view)
	for c in a.crew { append(&a.reserved, c) }
	for pass in 0 ..< 2 {
		for &s in view.settlers {
			if len(a.reserved) >= a.sn[.Builders] { return }
			if !ai_is_builder(&s) || ai_reserved(a, s.settler) { continue }
			at_site := (s.workplace >= 0 && s.slot == .Builder) || ai_building_errand(&s)
			idle := s.workplace < 0 && !ai_building_errand(&s)
			if (pass == 0 && at_site) || (pass == 1 && idle) { append(&a.reserved, s.settler) }
		}
	}
}

// ai_is_carrier: a carrier's trade (job level 6, trainee or master).
ai_is_carrier :: proc(s: ^Player_Settler_View) -> bool {
	return s.level == SCRIPT_CARRIER_LEVEL
}

// ai_crew_prune drops crew members who died, are gone, became soldiers or
// took a trade other than builder or carrier, and keeps the crew within
// `builders`.
@(private = "file")
ai_crew_prune :: proc(a: ^Script_Ai, view: ^Player_View) {
	for i := len(a.crew) - 1; i >= 0; i -= 1 {
		s := ai_settler(view, a.crew[i])
		if s == nil || s.class == .Soldier || !(ai_is_builder(s) || ai_is_carrier(s)) || i >= a.sn[.Builders] {
			ordered_remove(&a.crew, i)
		}
	}
}

@(private = "file")
ai_in_crew :: proc(a: ^Script_Ai, settler: int) -> bool {
	for c in a.crew { if c == settler { return true } }
	return false
}

// ai_trade_job: the master's job when his Change Trade list offers it, else
// the trainee's; -1 when it offers neither.
@(private = "file")
ai_trade_job :: proc(s: ^Player_Settler_View, trainee, master: int) -> int {
	if job_set_has(s.trades, master) { return master }
	if job_set_has(s.trades, trainee) { return trainee }
	return -1
}

// SCRIPT_REPAIRERS: builders a damaged finished house gets [V: the original's
// AI wants 2 builders for a house needing repair, research/ai/computer_player.md
// §3.3].
SCRIPT_REPAIRERS :: 2

// ai_damaged: a finished house of his below full condition (the house window's
// bar) whose door lies outside every known enemy's keep (economy_near_enemy):
// builders sent while the enemy is at it are killed, and the enemy follows
// them in [O: verify45, f_001: the garrison's attack orders rose from 216 to
// 1987 and player 0 was dead by minute 41 in every seed].
@(private = "file")
ai_damaged :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	if h.max_condition <= 0 || h.condition >= h.max_condition { return false }
	d := ai_house_door(view, h)
	return !player_view_near_enemy(view, d[0], d[1])
}

// ai_repairers: his builders repairing a house, and those sent to it this turn.
@(private = "file")
ai_repairers :: proc(a: ^Script_Ai, view: ^Player_View, workplace: int) -> int {
	n := 0
	for &s in view.settlers { if s.repairing && s.repair_house == workplace { n += 1 } }
	for order in a.orders {
		if c, ok := order.(Command_Repair); ok && c.workplace == workplace { n += 1 }
	}
	return n
}

// ai_repair_target: the damaged house nearest a builder that has fewer than
// SCRIPT_REPAIRERS repairing it; -1 for none.
@(private = "file")
ai_repair_target :: proc(a: ^Script_Ai, view: ^Player_View, s: ^Player_Settler_View) -> int {
	best, best_steps := -1, max(int)
	for &h in view.houses {
		if !ai_damaged(view, &h) || ai_repairers(a, view, h.workplace) >= SCRIPT_REPAIRERS { continue }
		d := ai_house_door(view, &h)
		if n := cell_steps(s.x, s.y, d[0], d[1]); n < best_steps { best, best_steps = h.workplace, n }
	}
	return best
}

// ai_builders keeps the builder crew, the user's way of playing the original:
// a few men reserved for building carry at a store while nothing is being
// built or repaired, and go back to building when a site stands or a house is
// damaged [O: the user]. An idle crew builder repairs before he builds.
@(private = "file")
ai_builders :: proc(a: ^Script_Ai, view: ^Player_View) {
	// Builders join the crew up to its size.
	for &s in view.settlers {
		if len(a.crew) >= a.sn[.Builders] { break }
		if ai_is_builder(&s) && !ai_in_crew(a, s.settler) { append(&a.crew, s.settler) }
	}
	// Repairers his damaged houses still want.
	repairs := 0
	for &h in view.houses {
		if ai_damaged(view, &h) { repairs += max(SCRIPT_REPAIRERS - ai_repairers(a, view, h.workplace), 0) }
	}
	// Road orders are building work too: idle builders take them by themselves
	// (the engine's nearest-order choice), so the crew stays builders.
	building := len(view.sites) > 0 || view.road_orders > 0
	if !building && repairs == 0 {
		// Nothing to build or repair: an idle crew builder carries at a store
		// with room.
		for c in a.crew {
			s := ai_settler(view, c)
			if s == nil || !ai_is_builder(s) || s.workplace >= 0 || ai_building_errand(s) || ai_named(a, c) { continue }
			job := ai_trade_job(s, SCRIPT_CARRIER_ROW, SCRIPT_CARRIER_MASTER)
			if job < 0 { continue }
			for &h in view.houses {
				if h.kind != .Storage || !job_set_has(h.jobs, job) || h.workers + ai_queued(a, h.workplace) >= h.places { continue }
				append(&a.orders, Command_Change_Trade{settler = c, job = job})
				append(&a.orders, Command_Assign_Workplace{settler = c, workplace = h.workplace})
				break
			}
		}
		return
	}
	// A site stands or a house wants repair: the crew's carriers go back to
	// building (changing trade releases their place); for repairs alone, only
	// as many as the idle crew builders leave wanted.
	wanted := max(int)
	if !building {
		wanted = repairs
		for c in a.crew {
			if s := ai_settler(view, c); s != nil && ai_is_builder(s) && s.workplace < 0 && !ai_building_errand(s) && !ai_named(a, c) { wanted -= 1 }
		}
	}
	back := 0
	for c in a.crew {
		if back >= wanted { break }
		s := ai_settler(view, c)
		if s == nil || !ai_is_carrier(s) || ai_named(a, c) { continue }
		if job := ai_trade_job(s, SCRIPT_BUILDER_ROW, JOB_BUILDER_MASTER); job >= 0 {
			append(&a.orders, Command_Change_Trade{settler = c, job = job})
			back += 1
		}
	}
	builders := back
	for &s in view.settlers { if ai_is_builder(&s) { builders += 1 } }
	if builders < a.sn[.Builders] {
		made := false
		for &s in view.settlers {
			if !ai_free(&s) || ai_is_builder(&s) || ai_named(a, s.settler) || !job_set_has(s.trades, SCRIPT_BUILDER_ROW) { continue }
			append(&a.orders, Command_Change_Trade{settler = s.settler, job = SCRIPT_BUILDER_ROW})
			made = true
			break
		}
		// Nobody free: the man whose work counts least leaves it (lowest
		// ai_worker_rank, from the house with the most workers). A tribe that
		// starts without builders, its men all placed before the first site,
		// would otherwise never build (the Mayans on Heirs of Vinland, f_005).
		if !made && builders == 0 {
			best, best_rank, best_workers := -1, max(int), -1
			for &s in view.settlers {
				rank := ai_worker_rank(view, &s)
				if rank == 0 || s.studying || ai_named(a, s.settler) || !job_set_has(s.trades, SCRIPT_BUILDER_ROW) { continue }
				workers := 0
				if h := ai_house(view, s.workplace); h != nil { workers = h.workers }
				if rank < best_rank || (rank == best_rank && workers > best_workers) {
					best, best_rank, best_workers = s.settler, rank, workers
				}
			}
			// Changing trade releases his place.
			if best >= 0 { append(&a.orders, Command_Change_Trade{settler = best, job = SCRIPT_BUILDER_ROW}) }
		}
	}
	for &s in view.settlers {
		// Buildings and repairs before roads (the user: "builders should
		// prioritize actual buildings and repairs before roads"): a builder
		// paving a road is free for them. The engine's idle builder takes the
		// nearest order, road or site, as in the original
		// (construction_idle_builder), so without this a road beside him won
		// over a site farther off. A repairer finishes his house.
		if !ai_is_builder(&s) || s.workplace >= 0 || s.repairing || !ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		// A damaged house first (the original's AI sends builders straight to it).
		if house := ai_repair_target(a, view, &s); house >= 0 {
			append(&a.orders, Command_Repair{settler = s.settler, workplace = house})
			a.repaired += 1
			if s.paving { a.paver_repairs += 1 }
			continue
		}
		best, fewest := -1, max(int)
		for &site in view.sites {
			if n := site.builders + ai_queued(a, site.workplace); n < fewest && n < JOB_WORKPLACE_PLACES { best, fewest = site.workplace, n }
		}
		if best < 0 { continue }
		append(&a.orders, Command_Assign_Workplace{settler = s.settler, workplace = best})
		if s.paving { a.paver_sites += 1 }
	}
}

// ---------------------------------------------------------------- homes and needs

// ai_worker_rank: how much his work counts when homes and wives are handed
// out: 3 a food house, 2 another workshop that makes no building material,
// 1 any other place he works at, 0 none (women, soldiers, builders, the idle).
ai_worker_rank :: proc(view: ^Player_View, s: ^Player_Settler_View) -> int {
	if !s.adult || s.female || s.class == .Soldier || s.workplace < 0 || s.slot != .Worker { return 0 }
	h := ai_house(view, s.workplace)
	if h == nil { return 0 }
	if ai_makes_food(h) { return 3 }
	if h.kind != .Workshop || ai_makes_material(h) { return 1 }
	return 2
}

// ai_cells: cell steps between two points.
ai_cells :: proc(ax, ay, bx, by: int) -> int {
	return max(abs(ax - bx), abs(ay - by))
}

// ai_work_cells: his workplace's distance from (x, y); his own position when
// he has none.
ai_work_cells :: proc(view: ^Player_View, s: ^Player_Settler_View, x, y: int) -> int {
	if w := ai_house(view, s.workplace); w != nil { return ai_cells(w.x, w.y, x, y) }
	return ai_cells(s.x, s.y, x, y)
}

// ai_home_candidate is who gets dwelling h: first the husband of a homeless
// couple, the highest-ranked work first and then the workplace nearest h (his
// family follows him in); else the homeless woman nearest h within `reach`
// cells, so that she may look for a husband.
ai_home_candidate :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View, reach: int) -> int {
	best, best_rank, best_d := -1, -1, max(int)
	for &s in view.settlers {
		if !s.adult || s.female || !s.has_partner || s.has_home || ai_named(a, s.settler) || ai_named(a, s.partner) { continue }
		rank := ai_worker_rank(view, &s)
		d := ai_work_cells(view, &s, h.x, h.y)
		if rank > best_rank || (rank == best_rank && d < best_d) { best, best_rank, best_d = s.settler, rank, d }
	}
	if best >= 0 { return best }
	best_d = reach * reach + 1
	for &s in view.settlers {
		if !s.adult || !s.female || s.has_home || ai_named(a, s.settler) { continue }
		if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = s.settler, d }
	}
	return best
}

@(private = "file")
ai_homes_empty :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		if h.kind != .Dwelling || h.family_capacity <= 0 || h.residents > 0 { continue }
		best := ai_home_candidate(a, view, &h, SCRIPT_HOME_RANGE)
		if best < 0 { continue }
		append(&a.orders, Command_Assign_Home{settler = best, home = h.workplace})
		a.homes += 1
	}
}

@(private = "file")
ai_homes_fill :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		if h.kind != .Dwelling || h.residents == 0 || h.families >= h.family_capacity { continue }
		best := ai_home_candidate(a, view, &h, max(int) / 4)
		if best < 0 { return }
		append(&a.orders, Command_Assign_Home{settler = best, home = h.workplace})
		a.homes += 1
		return
	}
}

// house-workers: the married man with the highest-ranked work (rank 2 or
// more) whose home lies SCRIPT_REHOME_GAIN cells farther from his workplace
// than a dwelling with room moves there with his family; one move a call,
// never while his wife has a birth order (the pantry stays behind).
@(private = "file")
ai_house_workers :: proc(a: ^Script_Ai, view: ^Player_View) {
	best, best_home, best_rank, best_gain := -1, -1, 0, 0
	for &s in view.settlers {
		if !s.has_partner || !s.has_home || ai_named(a, s.settler) || ai_named(a, s.partner) { continue }
		rank := ai_worker_rank(view, &s)
		if rank < SCRIPT_COURT_RANK || rank < best_rank { continue }
		wife := ai_settler(view, s.partner)
		if wife == nil || wife.birth_order != 0 || wife.errand == .Birth { continue }
		home := ai_house(view, s.home)
		if home == nil { continue }
		now := ai_work_cells(view, &s, home.x, home.y)
		for &h in view.houses {
			if h.kind != .Dwelling || h.workplace == s.home || h.families >= h.family_capacity { continue }
			gain := now - ai_work_cells(view, &s, h.x, h.y)
			if gain < SCRIPT_REHOME_GAIN { continue }
			if rank > best_rank || gain > best_gain { best, best_home, best_rank, best_gain = s.settler, h.workplace, rank, gain }
		}
	}
	if best < 0 { return }
	append(&a.orders, Command_Assign_Home{settler = best, home = best_home})
	a.rehoused += 1
}

// court-workers: as many single men as there are single women not already
// sought, the highest-ranked work first (rank SCRIPT_COURT_RANK or more, a
// master before a trainee), each look for a wife; he takes the nearest.
@(private = "file")
ai_court_workers :: proc(a: ^Script_Ai, view: ^Player_View) {
	open := 0
	for &s in view.settlers {
		if !s.adult || s.has_partner { continue }
		if s.female && s.errand != .Frozen && s.errand != .Search_Partner { open += 1 }
		if !s.female && s.errand == .Search_Partner { open -= 1 }
	}
	for open > 0 {
		best, best_key := -1, 0
		for &s in view.settlers {
			if !s.adult || s.female || s.has_partner || !s.seeks_spouse || ai_named(a, s.settler) { continue }
			if s.errand != .None && s.errand != .Work && s.errand != .Idle { continue }
			rank := ai_worker_rank(view, &s)
			if rank < SCRIPT_COURT_RANK { continue }
			key := rank * 2 + (s.master ? 1 : 0)
			if key > best_key { best, best_key = s.settler, key }
		}
		if best < 0 { return }
		append(&a.orders, Command_Search_Spouse{settler = best})
		a.courted += 1
		open -= 1
	}
}

// ai_dwelling_anchor: the workplace a new dwelling is meant for, whose walk
// counts in its site (ai_home_cost): that of the highest-ranked worker (rank
// 2 or more) with a wife and no home, then one whose home lies
// SCRIPT_REHOME_GAIN cells or more from his work; false when there is none.
// Not a single man's: a new home goes to a homeless couple or woman
// (ai_home_candidate), so he would not live in it. `at`: his workplace's
// door, nil when there is none; `dries`: that workplace runs dry
// (ai_runs_dry).
ai_dwelling_anchor :: proc(view: ^Player_View) -> (at: Maybe([2]int), dries: bool) {
	best_key := 0
	for &s in view.settlers {
		if !s.has_partner { continue }
		rank := ai_worker_rank(view, &s)
		if rank < SCRIPT_COURT_RANK { continue }
		w := ai_house(view, s.workplace)
		if w == nil { continue }
		need := 3
		if s.has_home {
			home := ai_house(view, s.home)
			if home == nil || ai_cells(home.x, home.y, w.x, w.y) < SCRIPT_REHOME_GAIN { continue }
			need = 2
		}
		if key := need * 10 + rank; key > best_key {
			at, dries, best_key = ai_house_door(view, w), ai_runs_dry(view, w), key
		}
	}
	return
}

// ai_runs_dry: the house gathers a good that does not come back where it is
// taken, so it stands for a while only: fish (never), game (our game breeds
// back across the map, but a huntsman's tent still goes dead and is
// salvaged), and a land good that does not regrow (stone, clay, ore, gold).
// Not a farm, a shepherd's (ai_land_house's good -1) or a fruit farm.
ai_runs_dry :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	if ai_food_jobs(h.jobs) != nil { return true }
	good, gathers := ai_land_house(view, h)
	return gathers && good >= 0 && !player_view_land_regrows(view, good)
}

@(private = "file")
ai_food_in_reach :: proc(view: ^Player_View, x, y: int) -> bool {
	for &h in view.houses {
		if stock_units(&h.stock, GOOD_FOOD) > 0 && ai_distance(x, y, h.x, h.y) <= SCRIPT_EAT_REACH * SCRIPT_EAT_REACH { return true }
	}
	return false
}

// A soldier of his within this many cells of a hostile house with archers in
// it, and no hostile soldier there to fight, attacks the house [A: the
// longest archer reach, rank III, is 18].
SCRIPT_STORM_REACH :: 18
// Seconds before the same soldier may be sent at a tower again [A].
SCRIPT_STORM_RETRY :: 10.0

// storm-towers: the user's rule. A soldier of his on the map who is not in the
// army nor given an order, with a hostile house manned by archers within
// SCRIPT_STORM_REACH and no hostile soldier within it, attacks the nearest
// such house. His own search finds only soldiers and the archers inside
// cannot be struck, so he stood there and was shot [O: the API, f_005, the
// Native Americans' soldiers on their way home after a won war stood by a
// Mayan tower until its archers killed them].
@(private = "file")
ai_storm_towers :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if s.class != .Soldier || s.inside || s.workplace >= 0 || s.errand != .None || s.fighting { continue }
		if ai_named(a, s.settler) || ai_on_kit(a, s.settler) || ai_in_army(a, s.settler) { continue }
		enemy := false
		for &o in view.others {
			if o.class == .Soldier && o.hostile && max(abs(o.x - s.x), abs(o.y - s.y)) <= SCRIPT_STORM_REACH { enemy = true; break }
		}
		if enemy { continue }
		target, best_d := -1, max(int)
		for &h in view.foreign_houses {
			if !h.hostile || h.guards == 0 || max(abs(h.x - s.x), abs(h.y - s.y)) > SCRIPT_STORM_REACH { continue }
			if d := ai_distance(h.x, h.y, s.x, s.y); d < best_d { target, best_d = h.workplace, d }
		}
		if target < 0 { continue }
		append(&a.orders, Command_Attack_House{settler = s.settler, workplace = target})
		// Not again for a while if the order is refused or ends at once.
		ai_rest(a, s.settler, view.seconds + SCRIPT_STORM_RETRY)
		a.stormed += 1
	}
}

// ai_dwelling_rows: the build window's dwellings, most families first, then
// in the window's order (temp memory).
ai_dwelling_rows :: proc(view: ^Player_View) -> []^Player_Menu_House {
	rows := ai_rows_of_kind(view, .Dwelling)
	slice.stable_sort_by(rows, proc(x, y: ^Player_Menu_House) -> bool { return x.family_capacity > y.family_capacity })
	return rows
}

// ai_rows_of_kind: the build window's rows of this kind, in its order (temp
// memory).
ai_rows_of_kind :: proc(view: ^Player_View, kind: Player_House_Kind) -> []^Player_Menu_House {
	rows := make([dynamic]^Player_Menu_House, context.temp_allocator)
	for &row in view.menu { if row.kind == kind { append(&rows, &row) } }
	return rows[:]
}

ai_on_kit :: proc(a: ^Script_Ai, settler: int) -> bool {
	for k in a.kits { if k.settler == settler { return true } }
	return false
}

// ai_soldier_needs sends a controlled man to eat below SCRIPT_EAT_BELOW and
// to sleep below SCRIPT_SLEEP_BELOW. A soldier in no army is kept fit to
// march: he eats, then sleeps, until both are at SCRIPT_KIT_FIT, what
// ai_war_fit asks; an army getting ready for its attack sees to its own men
// (ai_war_prepare). With the low lines alone a soldier, who has no home and
// eats at a store (+20 a meal, docs/NEEDS.md), went from under 30 to under 50
// and never joined an army [O: the user saw the Mayans, with 24 soldiers to
// the others' 1-16, never attack; at 655:07 none of their 17 soldiers on the
// map had 50 food, all stood at 31-48].
// Houseless, his army does not stop (ai_houseless): a soldier in it is sent
// to neither, and one in none only below the low lines.
@(private = "file")
ai_soldier_needs :: proc(a: ^Script_Ai, view: ^Player_View) {
	houseless := ai_houseless(view)
	for &s in view.settlers {
		if !s.controlled || s.inside || s.errand != .None || !s.tracked { continue }
		if ai_named(a, s.settler) || ai_on_kit(a, s.settler) { continue }
		if (a.war.preparing || houseless) && ai_in_army(a, s.settler) { continue }
		eat_below, sleep_below := SCRIPT_EAT_BELOW, SCRIPT_SLEEP_BELOW
		if s.class == .Soldier && !ai_in_army(a, s.settler) && !houseless {
			// The urgent need first: a soldier at 45 food and 20 sleep naps.
			urgent := s.needs[.Food] < SCRIPT_EAT_BELOW || s.needs[.Sleep] < SCRIPT_SLEEP_BELOW
			if !urgent { eat_below, sleep_below = SCRIPT_KIT_FIT, SCRIPT_KIT_FIT }
		}
		if s.needs[.Food] < eat_below && ai_food_in_reach(view, s.x, s.y) {
			append(&a.orders, Command_Eat{settler = s.settler, x = s.x, y = s.y})
			ai_rest(a, s.settler, view.seconds + SCRIPT_COOLDOWN)
		} else if s.needs[.Sleep] < sleep_below {
			append(&a.orders, Command_Sleep{settler = s.settler})
			ai_rest(a, s.settler, view.seconds + SCRIPT_COOLDOWN)
		}
	}
}

@(private = "file")
ai_beer :: proc(a: ^Script_Ai, view: ^Player_View) {
	for i := len(a.kits) - 1; i >= 0; i -= 1 {
		k := a.kits[i]
		s := ai_settler(view, k.settler)
		h := ai_house(view, k.barracks)
		// Forgotten when he is gone, or after the wait when he is not even on
		// his way (still walking there, the kit stays).
		if s == nil || h == nil || (view.seconds - k.since > SCRIPT_KIT_WAIT && s.errand != .Barracks) {
			ordered_remove(&a.kits, i)
			continue
		}
		if s.errand != .Barracks || s.in_house != k.barracks { continue }
		// The orders below are checked one after another against the stock, so
		// what one takes is taken from this turn's view too (two recruits, one
		// promotion's gold).
		if s.beer < SCRIPT_BEER_BELOW && stock_units(&h.stock, GOOD_BEER) > 0 {
			append(&a.orders, Command_Barracks{settler = k.settler, workplace = k.barracks, option = int(Barracks_Option.Beer)})
			h.stock.tenths[GOOD_BEER] -= 10
		}
		// Two gold raise a rank-I or rank-II soldier one rank (BARRACKS_ROWS).
		if option, ok := ai_promotion(s.job); ok && stock_units(&h.stock, GOOD_GOLD) >= BARRACKS_ROWS[option].count[0] {
			append(&a.orders, Command_Barracks{settler = k.settler, workplace = k.barracks, option = int(option)})
			h.stock.tenths[GOOD_GOLD] -= BARRACKS_ROWS[option].count[0] * 10
			a.promoted += 1
		}
		append(&a.orders, Command_Barracks{settler = k.settler, workplace = k.barracks, option = int(Barracks_Option.Leave)})
		ordered_remove(&a.kits, i)
	}
	// A soldier of his inside a barracks with no kit (sent by hand, or his kit
	// was forgotten) is sent out, so he does not sit there until he is hungry.
	for &s in view.settlers {
		if s.class != .Soldier || !s.inside || s.errand != .Barracks || s.in_house < 0 { continue }
		if ai_on_kit(a, s.settler) || ai_named(a, s.settler) { continue }
		append(&a.orders, Command_Barracks{settler = s.settler, workplace = s.in_house, option = int(Barracks_Option.Leave)})
	}
	// Each barracks takes as many soldiers at once as its gold raises a rank
	// (every one on his way or inside counts for a rank's gold), or one for
	// beer alone. A soldier goes when he would not stop at once to eat or
	// sleep (ai_rank_fit), the free ones first, then archers stationed in a
	// tower, who leave it (command_recruits) and are stationed again after.
	for &h in view.houses {
		if h.kind != .Barracks { continue }
		beer := stock_units(&h.stock, GOOD_BEER) > 0
		rank_gold := BARRACKS_ROWS[.Archer_2].count[0]
		going := 0
		for k in a.kits { if k.barracks == h.workplace { going += 1 } }
		ranks := stock_units(&h.stock, GOOD_GOLD) / rank_gold - going
		slots := max(ranks, 0)
		if slots == 0 && beer && going == 0 { slots = 1 }
		for _ in 0 ..< slots {
			best, best_d := -1, max(int)
			for &s in view.settlers {
				if s.class != .Soldier || s.errand != .None || !ai_rank_fit(&s) { continue }
				if ai_named(a, s.settler) || ai_on_kit(a, s.settler) || ai_in_army(a, s.settler) { continue }
				_, promotable := ai_promotion(s.job)
				gold := ranks > 0 && promotable
				d := ai_distance(s.x, s.y, h.x, h.y)
				switch {
				case s.workplace < 0 && !s.inside:
					if !(beer && s.beer < SCRIPT_BEER_BELOW) && !gold { continue }
				case s.workplace >= 0 && gold:
					tower := ai_house(view, s.workplace)
					if tower == nil || !tower.stations { continue }
					// After every free one.
					d += SCRIPT_STATIONED_LAST
				case:
					continue
				}
				if d < best_d { best, best_d = s.settler, d }
			}
			if best < 0 { break }
			append(&a.orders, Command_Assign_Workplace{settler = best, workplace = h.workplace})
			append(&a.kits, Script_Kit{settler = best, barracks = h.workplace, since = view.seconds})
			ranks -= 1
		}
	}
}

// ai_rank_fit: fed and rested enough for a walk to the barracks: he would not
// stop at once to eat or sleep (ai_soldier_needs). The kit fitness (50 %) kept
// every free soldier home: they eat below 30 % and a meal brings them only to
// about 50 % [O: autoplay f_005 seed 1, the Mayans' 7 free soldiers at 30-49 %
// food for 160 minutes while their barracks' gold grew from 2 to 59].
ai_rank_fit :: proc(s: ^Player_Settler_View) -> bool {
	return s.needs[.Food] >= SCRIPT_EAT_BELOW && s.needs[.Sleep] >= SCRIPT_SLEEP_BELOW
}

// A squared distance past any on the map: a stationed archer is chosen after
// every free soldier.
SCRIPT_STATIONED_LAST :: 1 << 40

// ai_rank_waiting: a barracks of his holds the gold to raise a soldier a rank.
ai_rank_waiting :: proc(view: ^Player_View) -> bool {
	for &h in view.houses {
		if h.kind == .Barracks && stock_units(&h.stock, GOOD_GOLD) >= BARRACKS_ROWS[.Archer_2].count[0] { return true }
	}
	return false
}

// ai_promotion: the barracks row that raises a soldier of this job one rank
// (Archer, Swordsman and Spearman II and III); false for a rank-III soldier
// or a tribe's soldier the table has no row for.
ai_promotion :: proc(job: int) -> (Barracks_Option, bool) {
	for option in ([]Barracks_Option{.Archer_2, .Archer_3, .Swordsman_2, .Swordsman_3, .Spearman_2, .Spearman_3}) {
		if BARRACKS_ROWS[option].need_job == job { return option, true }
	}
	return .Leave, false
}

// ai_station: an idle, fed and rested archer of his goes into the nearest
// finished tower or headquarters with a free place (command_stations), where
// he shoots at hostiles within the house's exploration radius
// (combat_garrison) and comes out only to eat and sleep.
@(private = "file")
ai_station :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if s.class != .Soldier || !job_is_archer(s.job) || s.inside || s.errand != .None || s.workplace >= 0 { continue }
		if s.needs[.Food] < SCRIPT_KIT_FIT || s.needs[.Sleep] < SCRIPT_KIT_FIT || ai_named(a, s.settler) || ai_on_kit(a, s.settler) || ai_in_army(a, s.settler) { continue }
		// One who can rise a rank goes to the barracks first (ai_beer).
		if _, promotable := ai_promotion(s.job); promotable && ai_rank_waiting(view) { continue }
		best, best_d := -1, max(int)
		for &h in view.houses {
			// Only a house that lists his job takes him (workplace_slot): the
			// tribes' stores are defended but list carriers only.
			if !h.stations || !job_set_has(h.jobs, s.job) || h.workers + ai_queued(a, h.workplace) >= h.places { continue }
			if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = h.workplace, d }
		}
		if best < 0 { continue }
		append(&a.orders, Command_Assign_Workplace{settler = s.settler, workplace = best})
		a.stationed += 1
	}
}

@(private = "file")
ai_spend_bonus :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if s.bonus_points <= 0 || ai_named(a, s.settler) { continue }
		for characteristic in ([]Characteristic{.Strength, .Stamina, .Rhetoric, .Piety}) {
			if s.characteristics[characteristic] >= MAX_CHARACTERISTIC { continue }
			append(&a.orders, Command_Spend_Bonus{settler = s.settler, characteristic = characteristic})
			break
		}
	}
}

@(private = "file")
ai_merchant_posts :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if s.job != JOB_MERCHANT || s.posts[0] != MERCHANT_NO_POST || s.posts[1] != MERCHANT_NO_POST || ai_named(a, s.settler) { continue }
		// With outposts, he links the first store with an outpost store no
		// merchant serves yet.
		if a.sn[.Outposts] > 0 {
			home := ai_first_store(view)
			if out := ai_unserved_outpost(view); home >= 0 && out >= 0 {
				append(&a.orders, Command_Assign_Post{settler = s.settler, slot = 0, workplace = home})
				append(&a.orders, Command_Assign_Post{settler = s.settler, slot = 1, workplace = out})
				continue
			}
		}
		first, second := -1, -1
		first_d, second_d := max(int), max(int)
		for &h in view.houses {
			if h.kind != .Storage { continue }
			d := ai_distance(s.x, s.y, h.x, h.y)
			if d < first_d {
				second, second_d = first, first_d
				first, first_d = h.workplace, d
			} else if d < second_d {
				second, second_d = h.workplace, d
			}
		}
		if second < 0 { continue }
		append(&a.orders, Command_Assign_Post{settler = s.settler, slot = 0, workplace = first})
		append(&a.orders, Command_Assign_Post{settler = s.settler, slot = 1, workplace = second})
	}
}

// ---------------------------------------------------------------- outposts

// Outposts (strategic number `outposts`, off by default): a gatherer may stand
// anywhere safe, however far from his stores [the user]. A gatherer's row that
// searched round every store and found no site (it waits site-retry seconds)
// names the resource: game for a hunter's row while food is wanted, the land
// good for any other gatherer's. Its nearest cluster on safe ground, by the
// walk from his first store, beside which the gatherer could stand, is the
// target. A soldier (else a free man) walks there first, as a site needs one
// of his people within the vicinity; then the gatherer's site goes down beside
// him. A gatherer beyond the far reach of every store gets a store beside it
// (an outpost), which a merchant links with the first store; more gatherers
// follow there by the search round every store.
SCRIPT_OUTPOST_CLUSTER :: 10 // cells round a spot its cluster counts [A]
SCRIPT_OUTPOST_GAME :: 5 // huntable animals a game cluster needs [A]
SCRIPT_OUTPOST_REACH :: 8 // the gatherer site's rings round the target [A]
SCRIPT_OUTPOST_WAIT :: 600.0 // seconds before a target is given up [A]
SCRIPT_OUTPOST_RESEND :: 60.0 // seconds between Go To orders to the walker [A]
SCRIPT_OUTPOST_HOME_FOOD :: 30 // food the first store requires while a merchant serves an outpost [A]
SCRIPT_OUTPOST_TRIES :: 20 // clusters a target search looks at for an anchor (policy, cost)
SCRIPT_OUTPOST_FAR :: SCRIPT_FAR_REACH + SCRIPT_SITE_REACH // a gatherer with no store this near gets one [A]

// ai_first_store: the workplace of his first store; -1 without one.
ai_first_store :: proc(view: ^Player_View) -> int {
	for &h in view.houses { if h.kind == .Storage { return h.workplace } }
	return -1
}

// ai_house_door: the house's door, its anchor when it has none.
ai_house_door :: proc(view: ^Player_View, h: ^Player_House_View) -> [2]int {
	if x, y, ok := player_view_door(view, h.workplace); ok { return {x, y} }
	return {h.x, h.y}
}

// ai_is_outpost: a store whose door lies beyond the far reach of the first
// store's.
ai_is_outpost :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	if h.kind != .Storage { return false }
	home := ai_house(view, ai_first_store(view))
	if home == nil || home.workplace == h.workplace { return false }
	a, b := ai_house_door(view, home), ai_house_door(view, h)
	return cell_steps(a[0], a[1], b[0], b[1]) > SCRIPT_FAR_REACH
}

// ai_outpost_used: one of his houses or sites other than a store stands
// within the site search's reach of the outpost store's door.
ai_outpost_used :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	door := ai_house_door(view, h)
	reach := SCRIPT_SITE_REACH + SCRIPT_DOOR_OFFSET
	for &o in view.houses {
		if o.kind != .Storage && cell_steps(o.x, o.y, door[0], door[1]) <= reach { return true }
	}
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && row.kind != .Storage && cell_steps(s.x, s.y, door[0], door[1]) <= reach { return true }
	}
	return false
}

// ai_outpost_pending: a store site stands, an outpost store nothing uses yet,
// or a gatherer he placed far away still waits for its store (for up to
// twice outpost-wait seconds); no new far gatherer is placed meanwhile.
ai_outpost_pending :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && row.kind == .Storage { return true }
	}
	for &h in view.houses {
		if ai_is_outpost(view, &h) && !ai_outpost_used(view, &h) { return true }
	}
	for i := len(a.outpost_placed) - 1; i >= 0; i -= 1 {
		p := a.outpost_placed[i]
		if view.seconds - p.since > 2 * SCRIPT_OUTPOST_WAIT || ai_store_near(view, p.at[0], p.at[1], SCRIPT_OUTPOST_FAR) {
			ordered_remove(&a.outpost_placed, i)
		}
	}
	return len(a.outpost_placed) > 0
}

// ai_gatherer_row: the row gathers from the map: game or fish, or a good
// lying on the land (the farm, which sows, is left out).
ai_gatherer_row :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if row == nil || ai_sows(row) { return false }
	if ai_food_resource(row) != nil { return true }
	_, gathers := player_view_land_good(view, row)
	return gathers
}

// ai_far_gatherers lists the doors of his gatherers' houses and sites with no
// store and no store site within SCRIPT_OUTPOST_FAR of their anchors: where
// outpost stores go (the walk starts at the door; the anchor lies inside the
// house's own ground). The site search's wider rings reach 40 cells from a
// store's door, so a gatherer there keeps carrying home [O: a store beside
// one cost Bone Valley's player 4 half its shoes].
ai_far_gatherers :: proc(view: ^Player_View, out: ^[dynamic][2]int) {
	for &h in view.houses {
		if !ai_gatherer_row(view, ai_menu_row(view, h.house)) { continue }
		if !ai_store_near(view, h.x, h.y, SCRIPT_OUTPOST_FAR) { append(out, ai_house_door(view, &h)) }
	}
	for &s in view.sites {
		if !ai_gatherer_row(view, ai_menu_row(view, s.house)) { continue }
		if !ai_store_near(view, s.x, s.y, SCRIPT_OUTPOST_FAR) {
			dx, dy := player_view_site_door(view, s.house, s.x, s.y)
			append(out, [2]int{dx, dy})
		}
	}
}

// ai_unserved_outpost: an outpost store in use that is no merchant's post;
// -1.
ai_unserved_outpost :: proc(view: ^Player_View) -> int {
	for &h in view.houses {
		if !ai_is_outpost(view, &h) || !ai_outpost_used(view, &h) { continue }
		served := false
		for &s in view.settlers {
			if s.job == JOB_MERCHANT && (s.posts[0] == h.workplace || s.posts[1] == h.workplace) { served = true; break }
		}
		if !served { return h.workplace }
	}
	return -1
}

// ai_store_row: the build window's store row he can afford (the first, else
// the first offered); nil without one.
ai_store_row :: proc(view: ^Player_View) -> ^Player_Menu_House {
	first: ^Player_Menu_House
	for &row in view.menu {
		if row.kind != .Storage { continue }
		if ai_affordable(view, &row) { return &row }
		if first == nil { first = &row }
	}
	return first
}

// ai_store_near: a store or a store site stands within `reach` of (x, y).
ai_store_near :: proc(view: ^Player_View, x, y, reach: int) -> bool {
	for &h in view.houses {
		if h.kind == .Storage && cell_steps(h.x, h.y, x, y) <= reach { return true }
	}
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && row.kind == .Storage && cell_steps(s.x, s.y, x, y) <= reach { return true }
	}
	return false
}

// ai_outpost_target: the gatherer anchor beside the nearest safe cluster of a
// wanted resource, by the walk from his first store, and the row; false for
// none.
ai_outpost_target :: proc(a: ^Script_Ai, view: ^Player_View) -> (target: [2]int, house: int, ok: bool) {
	home := ai_house(view, ai_first_store(view))
	if home == nil { return }
	door := ai_house_door(view, home)
	steps, width := ai_walk_from(a, view, door[0], door[1])
	if width <= 0 { return }
	spots := make([dynamic][2]int, context.temp_allocator)
	Candidate :: struct { at: [2]int, walk: int }
	candidates := make([dynamic]Candidate, context.temp_allocator)
	// Food rows first, then the gatherers of building material and ore.
	for pass in 0 ..< 2 do for &row in view.menu {
		if !ai_retrying(a, view, row.house) || (ai_food_resource(&row) != nil) != (pass == 0) { continue }
		// Staffed by a free man only: nobody leaves a working house for it.
		if !ai_gatherer_row(view, &row) || !ai_affordable(view, &row) || !ai_can_staff(a, view, &row) { continue }
		enough := SCRIPT_LAND_ENOUGH
		land := -1
		clear(&spots)
		if resource, is_food := ai_food_resource(&row).?; is_food {
			// Fish is not listed yet: only game names a target.
			if resource != .Game || !ai_food_wanted(a, view) { continue }
			player_view_game_spots(view, &spots)
			enough = SCRIPT_OUTPOST_GAME
		} else {
			land, _ = player_view_land_good(view, &row)
			player_view_land_spots(view, land, door[0], door[1], max(int), &spots)
		}
		keep := ai_site_keep(view, &row)
		clear(&candidates)
		spot_loop: for p in spots {
			i := p[1] * width + p[0]
			if i < 0 || i >= len(steps) || steps[i] < 0 { continue }
			for f in a.outpost_failed { if cell_steps(f[0], f[1], p[0], p[1]) <= SCRIPT_OUTPOST_CLUSTER { continue spot_loop } }
			if ai_near_hostile(view, p[0], p[1], keep) || ai_near_foreign(view, p[0], p[1], keep) { continue }
			append(&candidates, Candidate{p, int(steps[i])})
		}
		// Nearest walk first (insertion sort: a few hundred spots).
		for i in 1 ..< len(candidates) {
			c := candidates[i]
			j := i
			for j > 0 && candidates[j - 1].walk > c.walk { candidates[j] = candidates[j - 1]; j -= 1 }
			candidates[j] = c
		}
		tried := 0
		for c in candidates {
			if tried >= SCRIPT_OUTPOST_TRIES { break }
			n := 0
			for p in spots {
				if cell_steps(c.at[0], c.at[1], p[0], p[1]) <= SCRIPT_OUTPOST_CLUSTER { n += 1; if n >= enough { break } }
			}
			if n < enough { continue }
			tried += 1
			// The target is a gatherer anchor beside the cluster that only
			// waits for one of his people to come near (game grazes in the
			// forest, where nothing can be built).
			if x, y, found := ai_outpost_anchor(view, &row, c.at[0], c.at[1], keep, land, spots[:]); found { return {x, y}, row.house, true }
		}
	}
	return
}

// ai_near_foreign: another tribe's house, friend or foe, within `keep` cells
// of (x, y): a far gatherer's men never hunt or dig on its ground [O: Bone
// Valley seed 1, a hunter 26 cells from a neighbour's houses, then 55 killed].
ai_near_foreign :: proc(view: ^Player_View, x, y, keep: int) -> bool {
	for &h in view.foreign_houses {
		if ai_cells(h.x, h.y, x, y) <= keep { return true }
	}
	return false
}

// ai_outpost_anchor: the nearest anchor within the outpost reach of (x, y)
// where the row's gatherer could stand, its resource in reach, once one of his
// people is near.
ai_outpost_anchor :: proc(view: ^Player_View, row: ^Player_Menu_House, x, y, keep, land: int, spots: [][2]int) -> (ax, ay: int, found: bool) {
	needs := ai_food_resource(row)
	for r in 0 ..= SCRIPT_OUTPOST_REACH {
		for dy in -r ..= r {
			for dx in -r ..= r {
				if max(abs(dx), abs(dy)) != r { continue }
				px, py := x + dx, y + dy
				if px < 0 || py < 0 { continue }
				if _, _, sx, sy := ground_cell_point(px, py); sx != 0 || sy != 0 { continue }
				if ai_near_hostile(view, px, py, keep) || ai_near_foreign(view, px, py, keep) { continue }
				if refusal := player_view_check_place(view, row.house, px, py); refusal != .None && refusal != .Too_Far { continue }
				if resource, has := needs.?; has {
					range := resource == .Fish ? SCRIPT_FISH_RANGE : SCRIPT_GAME_RANGE
					if !player_view_resource_near(view, resource, px, py, range) { continue }
				}
				if land >= 0 {
					n := 0
					for p in spots {
						if cell_steps(px, py, p[0], p[1]) <= SCRIPT_LAND_RANGE { n += 1; if n >= SCRIPT_LAND_ENOUGH { break } }
					}
					if n < SCRIPT_LAND_ENOUGH { continue }
				}
				return px, py, true
			}
		}
	}
	return
}

// ai_outpost_walker: the soldier outside every house nearest the target, else
// the nearest available man who is not a kept builder; -1.
ai_outpost_walker :: proc(a: ^Script_Ai, view: ^Player_View, target: [2]int) -> int {
	for pass in 0 ..< 2 {
		best, best_d := -1, max(int)
		for &s in view.settlers {
			if pass == 0 && (s.class != .Soldier || s.in_house >= 0 || ai_named(a, s.settler)) { continue }
			if pass == 1 && (!ai_available(a, &s) || ai_is_builder(&s)) { continue }
			if d := cell_steps(s.x, s.y, target[0], target[1]); d < best_d { best, best_d = s.settler, d }
		}
		if best >= 0 { return best }
	}
	return -1
}

// ai_outpost places one far gatherer at a time: target, walker, then the
// gatherer's site.
@(private = "file")
ai_outpost :: proc(a: ^Script_Ai, view: ^Player_View) {
	o := &a.outpost
	if !o.active {
		if ai_outpost_pending(a, view) { return }
		target, house, ok := ai_outpost_target(a, view)
		if !ok { return }
		walker := ai_outpost_walker(a, view, target)
		if walker < 0 { return }
		append(&a.orders, Command_Go_To{settler = walker, x = target[0], y = target[1]})
		// A man is kept out of the staffing meanwhile; a soldier takes no
		// workplace, and his meals and sleep go on (he is sent on again).
		if s := ai_settler(view, walker); s != nil && s.class != .Soldier { ai_rest(a, walker, view.seconds + SCRIPT_OUTPOST_WAIT) }
		o^ = {target = target, house = house, walker = walker, since = view.seconds, sent = view.seconds, active = true}
		return
	}
	// The gatherer or its site stands by the target: placed. The walker is
	// free again.
	placed := false
	for &h in view.houses { if h.house == o.house && cell_steps(h.x, h.y, o.target[0], o.target[1]) <= SCRIPT_OUTPOST_REACH { placed = true } }
	for &s in view.sites { if s.house == o.house && cell_steps(s.x, s.y, o.target[0], o.target[1]) <= SCRIPT_OUTPOST_REACH { placed = true } }
	if placed {
		o.active = false
		for r, i in a.resting {
			if r.settler == o.walker { ordered_remove(&a.resting, i); break }
		}
		return
	}
	w := ai_settler(view, o.walker)
	if w == nil || view.seconds - o.since > SCRIPT_OUTPOST_WAIT {
		append(&a.outpost_failed, o.target)
		o.active = false
		return
	}
	// The gatherer may go down past max-sites and its row's site-retry: the
	// walker stands waiting for it.
	// The pelts kept for a huntsman's house hold it back as any site.
	if row := ai_menu_row(view, o.house); row != nil && a.sites_this_turn < a.sn[.Sites_Per_Turn] && ai_affordable(view, row) && !ai_pelt_reserve_blocks(a, view, row) {
		needs, keep, land := ai_food_resource(row), ai_site_keep(view, row), -1
		if needs == nil { land, _ = player_view_land_good(view, row) }
		steps, width := ai_walk_steps(a, view, o.target[0], o.target[1])
		if x, y, found := ai_find_site(view, row, o.target[0], o.target[1], 0, SCRIPT_OUTPOST_REACH, needs, keep, land, steps, width); found && !ai_near_foreign(view, x, y, keep) {
			append(&a.orders, Command_Place_Site{house = row.house, x = x, y = y})
			a.sites_this_turn += 1
			a.outposts += 1
			append(&a.outpost_placed, Script_Placed{at = {x, y}, since = view.seconds})
			return
		}
	}
	// Not there yet: sent on again now and then, in case something turned him.
	if cell_steps(w.x, w.y, o.target[0], o.target[1]) > SCRIPT_OUTPOST_REACH && view.seconds - o.sent >= SCRIPT_OUTPOST_RESEND {
		append(&a.orders, Command_Go_To{settler = o.walker, x = o.target[0], y = o.target[1]})
		o.sent = view.seconds
	}
}

// ai_outpost_store: a gatherer far from every store gets a store beside it
// (past max-sites), where its men bring what they gather.
@(private = "file")
ai_outpost_store :: proc(a: ^Script_Ai, view: ^Player_View) {
	if a.sites_this_turn >= a.sn[.Sites_Per_Turn] { return }
	far := make([dynamic][2]int, context.temp_allocator)
	ai_far_gatherers(view, &far)
	if len(far) == 0 { return }
	row := ai_store_row(view)
	if row == nil || !ai_affordable(view, row) || ai_pelt_reserve_blocks(a, view, row) { return }
	for g in far {
		steps, width := ai_walk_steps(a, view, g[0], g[1])
		if x, y, found := ai_find_site(view, row, g[0], g[1], SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, nil, SCRIPT_SITE_KEEP, -1, steps, width); found {
			append(&a.orders, Command_Place_Site{house = row.house, x = x, y = y})
			a.sites_this_turn += 1
			return
		}
	}
}

// ai_outpost_merchant: an outpost store that no merchant serves gets one, a
// man whose list offers the merchant's trade: a free one, else one carrying
// at a store (ai_merchant_posts then gives him his posts); none while a
// merchant still waits for posts.
@(private = "file")
ai_outpost_merchant :: proc(a: ^Script_Ai, view: ^Player_View) {
	// While a merchant serves an outpost, the first store asks for food
	// (its Required button), so he brings the outpost's food home.
	home := ai_house(view, ai_first_store(view))
	if home != nil && home.stock.required[GOOD_FOOD] < SCRIPT_OUTPOST_HOME_FOOD {
		for &s in view.settlers {
			if s.job != JOB_MERCHANT || (s.posts[0] != home.workplace && s.posts[1] != home.workplace) { continue }
			append(&a.orders, Command_Store_Policy{workplace = home.workplace, good = GOOD_FOOD, command = .Required_Up, step = STORE_STEP_SHIFT})
			break
		}
	}
	if ai_unserved_outpost(view) < 0 { return }
	for &s in view.settlers {
		if s.job == JOB_MERCHANT && s.posts[0] == MERCHANT_NO_POST && s.posts[1] == MERCHANT_NO_POST { return }
	}
	for pass in 0 ..< 2 {
		for &s in view.settlers {
			if ai_is_builder(&s) || ai_named(a, s.settler) || ai_reserved(a, s.settler) || s.studying || !job_set_has(s.trades, JOB_MERCHANT) { continue }
			if pass == 0 && !ai_free(&s) { continue }
			if pass == 1 {
				h := ai_house(view, s.workplace)
				if h == nil || h.kind != .Storage { continue }
			}
			// Changing trade releases his place.
			append(&a.orders, Command_Change_Trade{settler = s.settler, job = JOB_MERCHANT})
			return
		}
	}
}

// ---------------------------------------------------------------- food

// ai_food_resource: the map resource a food row's trade lives on (fish for a
// fisher, game for a hunter).
ai_food_resource :: proc(row: ^Player_Menu_House) -> Maybe(Player_Map_Resource) {
	if row == nil { return nil }
	return ai_food_jobs(row.jobs)
}

// ai_food_jobs: ai_food_resource by a house's jobs.
ai_food_jobs :: proc(jobs: Job_Set) -> Maybe(Player_Map_Resource) {
	if job_set_has(jobs, 13) || job_set_has(jobs, 54) { return .Fish }
	if job_set_has(jobs, 12) || job_set_has(jobs, 56) { return .Game }
	return nil
}

// ai_shears: a house with these jobs is a shepherd's.
ai_shears :: proc(jobs: Job_Set) -> bool {
	return job_set_has(jobs, JOB_SHEPHERD_MASTER) || job_set_has(jobs, JOB_SHEPHERD_TRAINEE)
}

// ai_site_resource: the animals a row's site must stand by: a food row's fish
// or game, a shepherd's sheep [O: verify16, 13 of 27 shepherds' houses stood
// with no sheep in their men's reach, the nearest 43-259 steps off, their
// trainees inside after thousands of searches; the user saw them].
ai_site_resource :: proc(row: ^Player_Menu_House) -> Maybe(Player_Map_Resource) {
	if resource, has := ai_food_resource(row).?; has { return resource }
	if row != nil && ai_shears(row.jobs) { return .Sheep }
	return nil
}

// ai_shepherd_doors appends the doors of his shepherds' houses, standing and
// being built: the sheep within SCRIPT_SHEEP_REACH of them are taken.
ai_shepherd_doors :: proc(view: ^Player_View, out: ^[dynamic][2]int) {
	for &h in view.houses {
		if !ai_shears(h.jobs) { continue }
		if x, y, ok := player_view_door(view, h.workplace); ok { append(out, [2]int{x, y}) } else { append(out, [2]int{h.x, h.y}) }
	}
	for &s in view.sites {
		r := ai_menu_row(view, s.house)
		if r == nil || !ai_shears(r.jobs) { continue }
		if x, y := player_view_site_door(view, s.house, s.x, s.y); x >= 0 && y >= 0 { append(out, [2]int{x, y}) } else { append(out, [2]int{s.x, s.y}) }
	}
}

// ai_update_ground: a hunter's or fisher's house that shows its game or fish
// within the search ranges is seen now; a new one starts as seen.
@(private = "file")
ai_update_ground :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		if !ai_makes_food(&h) { continue }
		resource, has := ai_food_resource(ai_menu_row(view, h.house)).?
		if !has { continue }
		index := -1
		for g, i in a.ground { if g.workplace == h.workplace { index = i } }
		if index < 0 {
			append(&a.ground, Script_Ground{workplace = h.workplace, seen = view.seconds, rich = view.seconds, hunted = view.seconds})
			index = len(a.ground) - 1
		}
		if resource == .Game {
			g := &a.ground[index]
			g.hunts = true
			dx, dy, ok := player_view_door(view, h.workplace)
			if !ok { dx, dy = h.x, h.y }
			g.game = player_view_game_count(view, dx, dy, SCRIPT_HUNT_REACH)
			if g.game >= h.workers { g.rich = view.seconds }
			// A huntsman's ground lives while game is in his huntsmen's reach
			// of the door, as they search (hunt_search): judged at 15 steps from
			// the anchor, tents went dead 3 minutes after they were finished
			// while their crews still brought pelts in [O: verification
			// autoplays, f_005 seeds 1-3, about 50 tents].
			if g.game > 0 {
				g.hunted = view.seconds
				g.seen = view.seconds
			}
			continue
		}
		x, y := h.x, h.y
		if dx, dy, ok := player_view_door(view, h.workplace); ok { x, y = dx, dy }
		if player_view_resource_near(view, resource, x, y, SCRIPT_FISH_REACH) { a.ground[index].seen = view.seconds }
	}
}

// ai_ground_dead: the view has not shown the house's game or fish for
// ground-memory seconds (animals move, so one look flickers).
ai_ground_dead :: proc(a: ^Script_Ai, view: ^Player_View, workplace: int) -> bool {
	for g in a.ground {
		if g.workplace == workplace { return view.seconds - g.seen > f64(a.sn[.Ground_Memory]) }
	}
	return false
}

// ai_land_dead: a house of ai_land_house whose good, or sheep, has been gone
// from its men's reach for ground-memory seconds (demolish-exhausted's).
ai_land_dead :: proc(a: ^Script_Ai, view: ^Player_View, workplace: int) -> bool {
	for g in a.land {
		if g.workplace == workplace { return view.seconds - g.seen > f64(a.sn[.Ground_Memory]) }
	}
	return false
}

// ai_dead_food: a food house whose game or fish is gone (ai_ground_dead). It
// takes nobody new (ai_open_places), and its men may go where they are
// needed like a workshop's: the movers that refuse a food house's man let
// this one go [O: autoplay f_001/f_005/f_010 seeds 1-3, 300 min: before 104
// of 126 kit stalls at an unstaffed chain house a hunter's tent with dead
// ground held one man for hours, often the only one with the trade].
ai_dead_food :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	return ai_makes_food(h) && ai_ground_dead(a, view, h.workplace)
}

// SCRIPT_HUNT_REACH: how far a huntsman searches from his house's door
// (JobWalkRange 100 / hunt divisor 1 x 0.4 steps, hunt_search; the unit is
// docs/TO_MEASURE.md's). SCRIPT_CREW_MEMORY: seconds a hunter's house has
// shown less game than men before one of them goes. Guessed (docs/TO_MEASURE.md).
SCRIPT_HUNT_REACH :: 40
SCRIPT_CREW_MEMORY :: 30.0

// ai_open_places: how many men a house takes now. A food house whose game or
// fish is gone takes none; a hunter's house no more than the game its hunters
// can reach, one at least: nothing reserves an animal, so every hunter of a
// tent went after the one rabbit the spawner put beside it, and the tent was
// filled up again each time one came [O: the user saw 6 hunters of two tents
// wait for a rabbit, chase it, and wait again].
ai_open_places :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> int {
	// A house whose good is gone takes nobody either: it stands only until it
	// is salvaged (demolish-exhausted), and its free places kept every man of
	// its trade out of the army (ai_recruit_for) [O: verify21, f_010 seed 3
	// player 0 sent no recruit with 16-35 free men and full kits].
	if ai_land_dead(a, view, h.workplace) { return 0 }
	if !ai_makes_food(h) { return h.places }
	if ai_ground_dead(a, view, h.workplace) { return 0 }
	for g in a.ground {
		if g.workplace == h.workplace && g.hunts { return min(h.places, max(1, g.game)) }
	}
	return h.places
}

// ai_crew_over: a hunter's house has had more men than game in reach (one at
// least) for SCRIPT_CREW_MEMORY seconds.
ai_crew_over :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	for g in a.ground {
		if g.workplace != h.workplace || !g.hunts { continue }
		return h.workers > max(1, g.game) && view.seconds - g.rich > SCRIPT_CREW_MEMORY
	}
	return false
}

// ai_live_capacity: settlers the food houses with ground left, and the food
// sites, feed (fed-per-producer each).
ai_live_capacity :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &h in view.houses { if ai_makes_food(&h) && !ai_ground_dead(a, view, h.workplace) { n += 1 } }
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && GOOD_FOOD in row.outgoing { n += 1 }
	}
	return n * a.sn[.Fed_Per_Producer]
}

// ai_staffed_capacity: settlers the staffed food houses feed, fed-per-producer
// for a house's first worker and fed-per-extra-worker for each one after him:
// since build-food fills a house's free places before it builds another, the
// men must count, not only the houses [O: f_005 seed 1, the Mayans' fisher's
// tent with 2 and hunter's tent with 1 counted 30 against 31 people, and no
// child was born all game].
ai_staffed_capacity :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &h in view.houses {
		if ai_makes_food(&h) && h.workers > 0 { n += a.sn[.Fed_Per_Producer] + (h.workers - 1) * a.sn[.Fed_Per_Extra_Worker] }
	}
	return n
}

// ai_feeds_more: his food feeds one more person (birth-capacity): the staffed
// food houses feed one more than his people (the soldiers included) and the
// births ordered, or, the user's rule, his food stock is rising
// (ai_bread_sample's trend), holds SCRIPT_TREND_RESERVE food a head and no
// birth is ordered yet. The estimate alone held births while the stock kept
// growing [O: autoplay f_010 seed 1, player 2 at capacity 25 for 40 people,
// food stored 98 → 200 over 240 minutes].
ai_feeds_more :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	ordered := ai_births_ordered(view)
	if ai_staffed_capacity(a, view) >= len(view.settlers) + ordered + 1 { return true }
	if a.bread.windows == 0 || a.bread.trend[0] <= 0 || ordered > 0 { return false }
	return view.goods[GOOD_FOOD] >= SCRIPT_TREND_RESERVE * len(view.settlers)
}

// The food a head a rising stock must hold to count as feeding more [A: with
// none, f_009 seed 1 player 2 grew from 29 to 60 on a stock of 10-64 that then
// fell, and 11 starved].
SCRIPT_TREND_RESERVE :: 2

ai_food_target :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	return len(view.settlers) + a.sn[.Food_Margin] + ai_births_ordered(view)
}

ai_food_wanted :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	return ai_live_capacity(a, view) < ai_food_target(a, view)
}

// ai_food_workers: the workers in food houses whose ground is still seen.
ai_food_workers :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &h in view.houses {
		if ai_makes_food(&h) && !ai_ground_dead(a, view, h.workplace) { n += h.workers }
	}
	return n
}

ai_food_short :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	people := len(view.settlers)
	if view.goods[GOOD_FOOD] >= a.sn[.Food_Stock_Per_Head] * people { return false }
	return ai_food_workers(a, view) * a.sn[.Fed_Per_Worker] < people
}

// ai_food_staffing_open: an own food house stands without workers that
// staff-empty-food can fill, or a food site stands that will need one.
ai_food_staffing_open :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	return ai_food_places_waiting(a, view) > 0
}

// ai_food_places_waiting: the own food houses standing without workers that
// staff-empty-food can still fill (ground left, no man sent there yet, and a
// free man with the trade or a worker it may take who is not already named:
// ai_food_staffer), and the food sites, one each. A food house nobody can be
// sent to does not count: the Vikings' empty berry collector's house held
// their barracks without a carrier all game [O: the user: "a carrier is not
// being assigned to the vikings' barracks"].
ai_food_places_waiting :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &h in view.houses {
		if !ai_makes_food(&h) || h.places <= 0 || h.workers > 0 || ai_ground_dead(a, view, h.workplace) || ai_land_dead(a, view, h.workplace) || ai_queued(a, h.workplace) > 0 { continue }
		if staffer, ok := ai_food_staffer(a, view, &h); ok && staffer != nil { n += 1 }
	}
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && GOOD_FOOD in row.outgoing { n += 1 }
	}
	return n
}

// ai_food_takes: the men his food houses and food sites could still take: a
// food house's free places under ai_open_places where a free man has its
// trade (a berry collector's place no civilian may learn holds nobody back),
// and a food site's places.
ai_food_takes :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &h in view.houses {
		if !ai_makes_food(&h) || ai_staffing_held(a, view, &h) { continue }
		room := ai_open_places(a, view, &h) - h.workers - ai_queued(a, h.workplace)
		if room <= 0 { continue }
		for &s in view.settlers {
			if !ai_available(a, &s) { continue }
			if job, _ := ai_trade_for(&s, h.jobs); job >= 0 { n += room; break }
		}
	}
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && GOOD_FOOD in row.outgoing { n += max(row.places, 1) }
	}
	return n
}

// ai_food_holds_free_men: the food places waiting would take every free man
// he has, so none goes to a barracks. With more free men than places, the
// rest may go: the Vikings' bakery site, its builders waiting for materials,
// held 6-14 free men from their barracks [O: autoplay f_005 seed 1].
ai_food_holds_free_men :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	waiting := ai_food_places_waiting(a, view)
	if waiting == 0 { return false }
	free := 0
	for &s in view.settlers { if ai_available(a, &s) { free += 1 } }
	return free <= waiting
}

// ai_food_staffer: who staff-empty-food sends to the empty food house h: the
// nearest free man with its trade (nil when every such man is already named
// this turn); where no free man has it, a worker of a workshop that makes no
// food and no building material and is not kept, who has the trade on his
// list. ok is false when nobody can be sent.
ai_food_staffer :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> (staffer: ^Player_Settler_View, ok: bool) {
	nearest_d := max(int)
	free_man := false
	for &s in view.settlers {
		if !ai_free(&s) || ai_reserved(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
		free_man = true
		if ai_named(a, s.settler) { continue }
		if d := ai_distance(s.x, s.y, h.x, h.y); d < nearest_d { staffer, nearest_d = &s, d }
	}
	if free_man { return staffer, true }
	for &s in view.settlers {
		if !s.takes_workplace || s.workplace < 0 || s.slot != .Worker || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
		from := ai_house(view, s.workplace)
		if from == nil || from.kind != .Workshop || ai_makes_food(from) || ai_kept(a, from) || ai_makes_material(from) { continue }
		return &s, true
	}
	return nil, false
}

ai_food_healthy :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	people := len(view.settlers)
	if people == 0 || view.goods[GOOD_FOOD] < people { return false }
	total := 0
	for &s in view.settlers { total += s.needs[.Food] }
	return total / people >= a.sn[.Birth_Food_Bar]
}

// ai_food_trade: a food row of the build window employs a trade on his list.
ai_food_trade :: proc(view: ^Player_View, s: ^Player_Settler_View) -> bool {
	for &row in view.menu {
		if GOOD_FOOD not_in row.outgoing { continue }
		if job, _ := ai_trade_for(s, row.jobs); job >= 0 { return true }
	}
	return false
}

@(private = "file")
ai_food_men :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &s in view.settlers {
		if ai_available(a, &s) && ai_food_trade(view, &s) { n += 1 }
	}
	return n
}

// ai_surplus_house: a non-food workshop that makes something and whose every
// output the store holds `surplus` of.
ai_surplus_house :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	if h.kind != .Workshop || ai_makes_food(h) || card(h.stock.outgoing) == 0 || ai_kept(a, h) { return false }
	for good in h.stock.outgoing {
		if view.goods[good] < a.sn[.Surplus] { return false }
	}
	return true
}

// ---------------------------------------------------------------- the build side

// ai_affordable: the stock holds the row's materials beyond what the standing
// sites still need.
ai_affordable :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		// A material the row does not take is no shortfall, however much the
		// sites owe of it [O: autoplay f_010 seeds 1-3: one site owing clay
		// that could not be had froze every build of player 2 from minute 9].
		if row.needed[slot] > 0 && ai_slot_spare(view, slot) < row.needed[slot] { return false }
	}
	return true
}

// ai_slot_spare: the slot's material his builders could fetch
// (ai_material_held) less what his sites still owe of it and, for stone, the
// stone his unpaved road markers still take (ai_road_stones): once he orders
// a road its stone is owed like a site's (the user: "stones should also be
// owed to roads").
ai_slot_spare :: proc(view: ^Player_View, slot: int) -> int {
	good := CONSTRUCTION_SLOT_GOODS[slot]
	n := ai_material_held(view, good)
	for &s in view.sites { n -= max(s.needed[slot] - s.delivered[slot] - s.used[slot], 0) }
	if good == GOOD_STONE { n -= ai_road_stones(player_view_road_orders(view)) }
	return n
}

// ai_good_slot: the construction slot of a building material, -1 for any
// other good.
ai_good_slot :: proc(good: int) -> int {
	for slot in 0 ..< CONSTRUCTION_SLOTS { if CONSTRUCTION_SLOT_GOODS[slot] == good { return slot } }
	return -1
}

// ai_makes_material: the house makes a building material.
ai_makes_material :: proc(h: ^Player_House_View) -> bool {
	for good in CONSTRUCTION_SLOT_GOODS { if good in h.stock.outgoing { return true } }
	return false
}

// ai_material_held: the goods of a kind his builders could fetch: all he
// holds less what lies in a house's input row (a workshop's pelts wait for
// its worker; no builder takes them) [O: verification autoplays, f_005: two
// huntsman's sites placed on pelts held only in workshops stood at 24/32 to
// the end].
ai_material_held :: proc(view: ^Player_View, good: int) -> int {
	n := view.goods[good]
	for &h in view.houses {
		if !h.stock.storage && good in h.stock.incoming && good not_in h.stock.outgoing { n -= stock_units(&h.stock, good) }
	}
	return max(n, 0)
}

// ai_may_pay: he can pay for the row's site (ai_affordable), or it is one of
// the two placed before they can be: the first wood hut (its builders bring
// fallen logs) and a store when he has none. Any other site waits until the
// store holds its materials: a site's builders stay at it until it is done, so
// one started on a material he cannot get holds them and a site place for good
// [O: the user saw the Mayans' first mill, placed unpaid, wait on f_010 for
// clay he had no clay worker's tent for, with both his builders at it and the
// 2-site limit full, so the clay worker's tent was never placed; the user:
// "starting to build a building for which you don't have the resources for is
// stupid"; research/ai/mayan_unpaid_mill.md].
ai_may_pay :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	return ai_affordable(view, row) || ai_first_wood_hut(a, view, row) || ai_storeless_store(view, row)
}

// ai_storeless_store: the row is a store and he has none, standing or a site. Its
// site is placed though he cannot pay for it yet, and the pelt reserve does
// not hold it back: without a store no hunter, gatherer or workshop puts
// goods away, and nothing else of the AI builds one [O: verify24, f_010 player
// 0 lost his only store to an attack at minutes 81 and 88 (seeds 3 and 2) and
// never had one again; his hunters sat in dead tents with pelts they could
// take nowhere, and he armed 0 and 6 men against 47 and 44 in base20;
// research/ai/hunters_without_store.md].
ai_storeless_store :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	return row.kind == .Storage && ai_count_kind(view, .Storage) == 0
}

// build-store: with no store, standing or a site, a site of the cheapest store
// row the build window offers (ai_storeless_store) [O: the user wants a lost store
// rebuilt].
@(private = "file")
ai_build_store :: proc(a: ^Script_Ai, view: ^Player_View) {
	if ai_count_kind(view, .Storage) > 0 { return }
	best: ^Player_Menu_House
	best_cost := max(int)
	for &row in view.menu {
		if row.kind != .Storage { continue }
		cost := 0
		for n in row.needed { cost += n }
		if cost < best_cost { best, best_cost = &row, cost }
	}
	if best != nil { ai_place(a, view, best) }
}

// ai_first_wood_hut: the row gathers wood and he has no house or site that
// does. Its site is placed though he cannot pay for it yet: its builders
// bring fallen logs to it, so a tribe that starts without wood (the Inuit on
// Heirs of Vinland) gets its lumber going [O: the user]. A wood hut whose
// trees are gone (ai_land_dead) is none: it stands until a replacement is
// found, and counting it kept a tribe out of wood from minute 129 to the end,
// its last hut dead and no new one affordable [O: verify22, f_005 seed 1,
// player 1; verify23, f_005's players 1 and 4 went 161-200 minutes without wood
// in five of six games]. `a` is nil in the kit reach check, which counts every standing
// house.
ai_first_wood_hut :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if good, gathers := player_view_land_good(view, row); !gathers || good != GOOD_WOOD { return false }
	for &h in view.houses {
		if a != nil && ai_land_dead(a, view, h.workplace) { continue }
		if other := ai_house_row(view, &h); other != nil {
			if good, gathers := player_view_land_good(view, other); gathers && good == GOOD_WOOD { return false }
		}
	}
	for &s in view.sites {
		if other := ai_menu_row(view, s.house); other != nil {
			if good, gathers := player_view_land_good(view, other); gathers && good == GOOD_WOOD { return false }
		}
	}
	return true
}

// ai_supplied: every good the row takes is in his stock or made by a house.
ai_supplied :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	made: Good_Mask
	for &h in view.houses { made += h.stock.outgoing }
	for good in 0 ..< GOOD_TYPES {
		if good not_in row.incoming || good == GOOD_FOOD { continue }
		if view.goods[good] <= 0 && good not_in made { return false }
	}
	return true
}


ai_retrying :: proc(a: ^Script_Ai, view: ^Player_View, house: int) -> bool {
	for i := len(a.retry) - 1; i >= 0; i -= 1 {
		if a.retry[i].until <= view.seconds { ordered_remove(&a.retry, i); continue }
		if a.retry[i].house == house { return true }
	}
	return false
}

ai_is_path :: proc(a: ^Script_Ai, name: string) -> bool {
	for p in a.script.path { if p == name { return true } }
	return false
}

ai_unlock_job :: proc(view: ^Player_View, name: string) -> int {
	for u in view.unlocks { if u.house == name { return u.job } }
	return -1
}

// ai_may_leave: a man may leave his house when it keeps another worker, or
// when another man (not kept) can take his place: a free man, or a worker of a
// house that keeps another worker and makes no food (the farmer master who
// follows the miller master up the ladder) [O: autoplay f_010 seed 1, a lone
// miller never left for the bakery while the farm held a farmer master].
// The replacement must be a man keep-staffed would send: not named this turn,
// a workshop's worker, and not from a kept house unless it holds more men than
// kept there [O: autoplay f_005 seed 1, the Mayans' only farmer climbed to the
// mill on the strength of a store-keeper, whom keep-staffed then would not
// take, and the farm stood empty the rest of the game].
//
// A live food house's man goes only when the house stays as full as the food
// rules fill it (ai_spare): left short, build-food or staff-empty-food took a
// workshop's lone man into it, often the same man, and pioneer took him back
// to his empty workshop every few seconds [O: probe at 0344dbb, f_005 seed 1
// player 3: the lone shoemaker went between the fisher's tent and the
// shoemaker's house 120 times in 100 minutes; research/ai/verification_autoplay.md].
ai_may_leave :: proc(a: ^Script_Ai, view: ^Player_View, from: ^Player_House_View, leaver: int) -> bool {
	if ai_salvage_holds(view, from) { return false }
	if ai_spare(a, view, from, leaver) { return true }
	if ai_makes_food(from) { return false }
	for &s in view.settlers {
		if s.settler == leaver || !s.takes_workplace || s.studying || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, from.jobs); job < 0 { continue }
		if ai_free(&s) { return true }
		if s.workplace < 0 || s.workplace == from.workplace || s.slot != .Worker { continue }
		other := ai_house(view, s.workplace)
		if other == nil || ai_salvage_holds(view, other) { continue }
		// The man of a dead food house may replace him (ai_dead_food), unless
		// another rule keeps that house (keep-staffed would not take him).
		if ai_dead_food(a, view, other) {
			if !ai_kept(a, other) || ai_kept_spare(a, other) { return true }
			continue
		}
		// A live food house's man, when his house stays as full as the food
		// rules fill it or a free man takes his place there (ai_spare; unless
		// keep-food-men is 1): the hunter master climbs to the shoemaker's
		// house while the lone shoemaker master climbs to the leather
		// workshop, as a school's certificate once let one skip (the user's
		// rule: staff by Change Trade).
		if other.kind == .Workshop && ai_makes_food(other) {
			if a.sn[.Keep_Food_Men] != 0 || (ai_kept(a, other) && !ai_kept_spare(a, other)) { continue }
			if ai_spare(a, view, other, s.settler) { return true }
			continue
		}
		if other.kind != .Workshop || other.workers < 2 { continue }
		if !ai_kept(a, other) || ai_kept_spare(a, other) { return true }
		// Up the same ladder: the farmer master in a full farm follows the
		// miller master to the bakery.
		rank, rule := ai_kept_rank(a, from)
		if other_rank, other_rule := ai_kept_rank(a, other); rank >= 0 && other_rule == rule && other_rank < rank { return true }
	}
	return false
}

// ai_spare: the man may leave without his house waiting for another house's
// worker: its game or fish is gone (ai_dead_food), it keeps enough men without
// him, or a free man can take his place. Enough is one, but a food workshop
// keeps as many as feed and build-food fill it to (its open places), so
// neither takes a workshop's man into it again; a hunter's house lets one go
// only once it has had more men than game for a while (ai_crew_over), as the
// game in reach flickers while animals move: feed took a man in whenever it
// showed one more and pioneer took him out whenever it showed one less [O:
// probe, f_010 seed 2 player 1, a clay-worker 18 times in 25 minutes].
ai_spare :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View, leaver: int) -> bool {
	if ai_salvage_holds(view, h) { return false }
	if ai_dead_food(a, view, h) { return true }
	n := h.workers + ai_queued(a, h.workplace)
	if h.kind == .Workshop && ai_makes_food(h) {
		hunts := false
		for g in a.ground { if g.workplace == h.workplace && g.hunts { hunts = true } }
		if hunts ? ai_crew_over(a, view, h) : n - 1 >= ai_open_places(a, view, h) { return true }
	} else if n >= 2 {
		return true
	}
	for &s in view.settlers {
		if s.settler == leaver || !s.takes_workplace || s.studying || !ai_available(a, &s) { continue }
		if job, _ := ai_trade_for(&s, h.jobs); job >= 0 { return true }
	}
	return false
}

Script_Kept :: struct {
	name: string,
	rule: int,
	want: int,
}

// ai_kept_spare: a kept house holds more men than keep-staffed wants there, so
// one may go.
ai_kept_spare :: proc(a: ^Script_Ai, h: ^Player_House_View) -> bool {
	for k in a.kept { if k.name == h.name { return h.workers > k.want } }
	return false
}

// ai_kept_rank: where keep-staffed named the house (0 first), -1 when it is
// not kept, and the rule that named it.
ai_kept_rank :: proc(a: ^Script_Ai, h: ^Player_House_View) -> (rank, rule: int) {
	for k, i in a.kept { if k.name == h.name { return i, k.rule } }
	return -1, -1
}

ai_kept :: proc(a: ^Script_Ai, h: ^Player_House_View) -> bool {
	rank, _ := ai_kept_rank(a, h)
	return rank >= 0
}

// keep-staffed: each finished workshop of this name takes men up to `want`
// (at most its places), one man per call, and from then on the other staffing rules leave
// its men where they are. The man is the nearest free man with one of its
// trades on his list, else the nearest worker of a house he may leave that
// makes no food; out of a kept house only into one the same rule names after
// it, so men climb the ladder (farm, mill, bakery: a miller must be a farmer
// master, a baker a miller master) and never fall back down it or across to
// another ladder. [O: autoplay f_010 seed 1: farms finished and stood empty
// for 40 minutes, a mill stood empty 45 minutes beside a farm whose only
// farmer was a master, and the berry collectors (also farmer masters' trade)
// took the millers.]
@(private = "file")
ai_keep_staffed :: proc(a: ^Script_Ai, view: ^Player_View, name: string, want, rule: int) {
	known := false
	for &k in a.kept { if k.name == name { known, k.want = true, want } }
	if !known { append(&a.kept, Script_Kept{name = name, rule = rule, want = want}) }
	for &h in view.houses {
		if h.name != name || h.kind != .Workshop || h.places <= 0 { continue }
		if h.workers + ai_queued(a, h.workplace) >= min(want, h.places) { continue }
		rank, ladder := ai_kept_rank(a, &h)
		// An empty kept house may also take the only worker of a workshop that
		// makes neither food nor a building material (a goldsmith, a
		// shoemaker), as staff-empty-food does [O: autoplay f_005 seed 1, the
		// Mayans' clay-worker's and woodcutter's tents stood empty all game
		// while every man worked alone in such a workshop].
		passes := h.workers + ai_queued(a, h.workplace) == 0 ? 3 : 2
		for pass in 0 ..< passes {
			best: ^Player_Settler_View
			best_d := max(int)
			for &s in view.settlers {
				if !s.takes_workplace || s.studying || s.workplace == h.workplace || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
				if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
				if pass == 0 && !ai_free(&s) { continue }
				if pass >= 1 {
					if ai_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
					from := ai_house(view, s.workplace)
					if from == nil || ai_salvage_holds(view, from) || ((ai_makes_food(from) || from.kind != .Workshop) && !ai_dead_food(a, view, from)) { continue }
					spare := ai_kept_spare(a, from)
					if r, from_ladder := ai_kept_rank(a, from); r >= 0 && (from_ladder != ladder || r >= rank) && !spare { continue }
					if pass == 1 && !ai_may_leave(a, view, from, s.settler) { continue }
					if pass == 2 {
						if (ai_kept(a, from) && !spare) || ai_makes_material(from) { continue }
						// Nor the only worker of the house that makes what this
						// one takes in: the house would get its last delivery
						// and then stand idle [O: autoplay f_001, every seed: at
						// minute 5 the webmill's weaver left for the new farm
						// and the only shepherd was sent into the webmill, which
						// then got no wool all game].
						if from.stock.outgoing & h.stock.incoming != {} { continue }
					}
				}
				if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = &s, d }
			}
			if best != nil && ai_send(a, view, best, h.workplace, h.jobs) { return }
		}
	}
}

// ai_can_staff: a free man (not kept) has one of the row's trades, or for a
// path house an employed man could pioneer it.
ai_can_staff :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if !ai_producer_kind(row.kind) { return true }
	for &s in view.settlers {
		if !s.takes_workplace || ai_reserved(a, s.settler) || s.studying { continue }
		if job, _ := ai_trade_for(&s, row.jobs); job < 0 { continue }
		if ai_free(&s) { return true }
		if ai_is_path(a, row.name) && s.workplace >= 0 && s.slot != .Builder {
			if from := ai_house(view, s.workplace); from != nil && ai_may_leave(a, view, from, s.settler) { return true }
		}
	}
	return false
}

// ai_detachable_for: a man, not named this turn, working in a workshop that
// is not kept and makes no food and no building material has one of these
// trades on his list: the staffing test for a new food house, by the rule the
// staffing pass sends him by (ai_food_staffer), so no house goes up for a man
// nobody would send.
ai_detachable_for :: proc(a: ^Script_Ai, view: ^Player_View, jobs: Job_Set) -> bool {
	for &s in view.settlers {
		if !s.takes_workplace || s.workplace < 0 || s.slot != .Worker || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, jobs); job < 0 { continue }
		h := ai_house(view, s.workplace)
		if h != nil && h.kind == .Workshop && !ai_makes_food(h) && !ai_makes_material(h) && !ai_kept(a, h) { return true }
	}
	return false
}

// ai_centre: his first store; with none, where his people stand
// (ai_people_middle); else his first house, else his first settler.
ai_centre :: proc(view: ^Player_View) -> (x, y: int, ok: bool) {
	for &h in view.houses { if h.kind == .Storage { return h.x, h.y, true } }
	if x, y, ok = ai_people_middle(view); ok { return }
	if len(view.houses) > 0 { return view.houses[0].x, view.houses[0].y, true }
	if len(view.settlers) > 0 { return view.settlers[0].x, view.settlers[0].y, true }
	return 0, 0, false
}

// ai_people_middle: the cell of his settler (no soldier, on the map) nearest
// the middle of them all (the median across and down): where his village is.
// A cell someone stands on, so the walk floods from it. False with none [O:
// the user's game on f_005, the Native Americans' store fell to the Mayans;
// the new one went up by the house listed first, a hunter's tent at the edge
// of a forest, 55 cells from where his 134 people stood].
ai_people_middle :: proc(view: ^Player_View) -> (x, y: int, ok: bool) {
	xs := make([dynamic]int, context.temp_allocator)
	ys := make([dynamic]int, context.temp_allocator)
	for &s in view.settlers {
		if s.class == .Soldier || s.inside { continue }
		append(&xs, s.x)
		append(&ys, s.y)
	}
	if len(xs) == 0 { return 0, 0, false }
	slice.sort(xs[:])
	slice.sort(ys[:])
	mx, my := xs[len(xs) / 2], ys[len(ys) / 2]
	best := max(int)
	for &s in view.settlers {
		if s.class == .Soldier || s.inside { continue }
		if d := ai_distance(s.x, s.y, mx, my); d < best { x, y, best = s.x, s.y, d }
	}
	return x, y, true
}

// ai_near_hostile: a hostile house or soldier within `keep` cells of (x, y).
ai_near_hostile :: proc(view: ^Player_View, x, y, keep: int) -> bool {
	for &h in view.foreign_houses {
		if h.hostile && ai_cells(h.x, h.y, x, y) <= keep { return true }
	}
	for &s in view.others {
		if s.hostile && s.class == .Soldier && ai_cells(s.x, s.y, x, y) <= keep { return true }
	}
	return false
}

// ai_site_keep is how far a site of the row keeps off hostile houses and
// soldiers: a house whose men go out for game, fish or a resource counts
// their range on top (SCRIPT_GATHER_ROAM), as they walk that far from its
// door; any other house keeps SCRIPT_SITE_KEEP.
ai_site_keep :: proc(view: ^Player_View, row: ^Player_Menu_House) -> int {
	if ai_food_resource(row) != nil { return SCRIPT_HOSTILE_KEEP + SCRIPT_GATHER_ROAM }
	if _, gathers := player_view_land_good(view, row); gathers { return SCRIPT_HOSTILE_KEEP + SCRIPT_GATHER_ROAM }
	return SCRIPT_SITE_KEEP
}

// Roads (the user: "adds road like in the original game"; the original's
// computer player plans none, research/ai/computer_player.md, so this is our
// rule; the user set how it weighs stone against walking,
// research/ai/road_planning.md). He keeps a heat map of the cells his own
// people walk over (ai_road_heat). Every SCRIPT_ROAD_PERIOD seconds, when none
// of his road orders is left unpaved and every site has a builder, he orders
// the road between two of his doors (any two within SCRIPT_ROAD_MAX steps)
// whose walking time saved most exceeds the price of its stone, when the stone
// above his sites' needs and a reserve pays for all of it. Its stone is then
// owed like a site's, and its markers stand until paved, unless a building at
// either end goes. The values are guessed [A] (docs/TO_MEASURE.md).
SCRIPT_ROAD_PERIOD :: 30.0
// The heat map is sampled every SCRIPT_ROAD_SAMPLE seconds and halves every
// SCRIPT_ROAD_HALF_LIFE (the user's choice of 30 minutes).
SCRIPT_ROAD_SAMPLE :: 5.0
SCRIPT_ROAD_HALF_LIFE :: 1800.0
// A stone's price in walking seconds saved when the stone left above his
// sites' needs equals the reserve (ai_road_price). On f_010 in an hour, 120 s
// paved nothing, 60 s 15 cells, and 30 s (with a least reserve of 4) 159
// cells; the user asked for more roads than 15 [O: --capture-roads,
// research/ai/road_planning.md].
SCRIPT_ROAD_STONE_SECONDS :: 30.0
// The reserve: two of his build window's rows' worth of stone (the mean over
// the rows that need any), at least SCRIPT_ROAD_RESERVE_MIN.
SCRIPT_ROAD_RESERVE_MIN :: 4
// Doors farther apart (cell steps) make no pair; the route search keeps within
// SCRIPT_ROAD_DETOUR cells more round its first door.
SCRIPT_ROAD_MAX :: 40
SCRIPT_ROAD_DETOUR :: 8
// What entering a cell costs the route search besides its stone, so that of
// routes at the same price the shortest wins.
SCRIPT_ROAD_STEP :: 0.01
// The least a new road cell costs the route search, however busy, as a share
// of its half stone (the user: existing roads should pull new ones more).
// Without it a busy cell cost no more than a road cell, so a route paved its
// own line beside a road as readily as it followed it.
SCRIPT_ROAD_PULL :: 0.5

// Script_Roads: what ai_roads keeps. `heat`: his people's footsteps by cell,
// one per sample a settler of his stood on it having moved since the last,
// halved every SCRIPT_ROAD_HALF_LIFE; `seen`: each settler's cell at the last
// sample (y * width + x + 1, 0 for none); `width`: the map's, 0 before the
// first sample; `sampled`: the last sample's time; `next`: the next look;
// `ends`: the doors at the two ends of the road he is paving, while
// `ends_known`; `ordered`, `withdrawals`: the roads ordered and withdrawn so
// far (the autoplay road trace). The rest is the route search's scratch, and
// `note` what the last look found.
Script_Roads :: struct {
	heat:    [dynamic]f32,
	seen:    [dynamic]i32,
	width:   int,
	sampled: f64,
	next:    f64,
	ends:       [2][2]int,
	ends_known: bool,
	ordered:     int,
	withdrawals: int,
	enter:   [dynamic]f32,
	open:    [dynamic]bool,
	cost:    [dynamic]f32,
	prev:    [dynamic]i32,
	queue:   pq.Priority_Queue(Script_Road_Node),
	own:     [dynamic][2]int,
	others:  [dynamic][2]int,
	doors:   [dynamic][2]int,
	route:   [dynamic][2]int,
	best:    [dynamic][2]int,
	note:    Script_Road_Note,
}

Script_Road_Node :: struct {
	cost: f32,
	cell: i32,
}

// Script_Road_Note: the last look. heat: the hottest cell's footsteps; spare:
// his stone above his sites' and roads' needs; reserve; pairs: the door pairs
// scored; price, value, cells, stones: the best road whose stone fits,
// ordered only if it pays: a stone's price and the walking seconds saved,
// both over the heat's memory, the new cells and their stone (while markers
// stand, only their cells and stone); withdrawn: the markers taken back when
// an end building went.
Script_Road_Note :: struct {
	heat:      f32,
	spare:     int,
	reserve:   int,
	pairs:     int,
	price:     f64,
	value:     f64,
	cells:     int,
	stones:    int,
	withdrawn: int,
}

ai_roads_destroy :: proc(r: ^Script_Roads) {
	delete(r.heat)
	delete(r.seen)
	delete(r.enter)
	delete(r.open)
	delete(r.cost)
	delete(r.prev)
	pq.destroy(&r.queue)
	delete(r.own)
	delete(r.others)
	delete(r.doors)
	delete(r.route)
	delete(r.best)
}

// ai_road_heat samples his people's footsteps every SCRIPT_ROAD_SAMPLE
// seconds (Script_Roads.heat): one on the cell of each settler of his on the
// map who stands elsewhere than at the last sample, so walking counts and
// standing at work does not. A sample stands for SCRIPT_ROAD_SAMPLE seconds
// of a walker's time, so a cell's heat times that is about the seconds his
// people walked over it, the older the less [I].
@(private = "file")
ai_road_heat :: proc(r: ^Script_Roads, view: ^Player_View) {
	if r.width > 0 && view.seconds < r.sampled + SCRIPT_ROAD_SAMPLE { return }
	width, height := player_view_map_size(view)
	if width <= 0 || height <= 0 { return }
	if r.width != width || len(r.heat) != width * height {
		clear(&r.heat)
		resize(&r.heat, width * height)
		clear(&r.seen)
		r.width = width
	} else {
		keep := f32(math.pow(0.5, (view.seconds - r.sampled) / SCRIPT_ROAD_HALF_LIFE))
		for &h in r.heat { h *= keep }
	}
	r.sampled = view.seconds
	landwork := make([dynamic]int, context.temp_allocator)
	ai_landwork_places(view, &landwork)
	for &s in view.settlers {
		if s.settler < 0 { continue }
		if s.settler >= len(r.seen) { resize(&r.seen, s.settler + 1) }
		seen := &r.seen[s.settler]
		gathering := s.slot == .Worker && slice.contains(landwork[:], s.workplace)
		if gathering || s.inside || s.x < 0 || s.y < 0 || s.x >= width || s.y >= height {
			seen^ = 0
			continue
		}
		cell := s.y * width + s.x
		if seen^ != 0 && int(seen^) != cell + 1 { r.heat[cell] += 1 }
		seen^ = i32(cell + 1)
	}
}

// ai_landwork_places appends the workplaces whose workers work the land, so
// their walks count no road footsteps (ai_road_heat):
// - a gatherer's (ai_gatherer_row): from the hut to the trees, stones or game
//   and back, paths that move as the trees fall, out to land a road does not
//   serve; however hot, a woodcutter's path into the forest is never paved
//   (the user);
// - a sowing house's (ai_sows): the farmer's steps over his fields, which made
//   a road from his farm across the field to a tower [O: f_010, the user saw
//   it live; the autoplay road trace put all its heat on the farmer].
// Their carriers count.
ai_landwork_places :: proc(view: ^Player_View, out: ^[dynamic]int) {
	for &h in view.houses {
		row := ai_house_row(view, &h)
		if ai_sows(row) || ai_gatherer_row(view, row) { append(out, h.workplace) }
	}
}

// ai_road_value: the walking seconds a road on the cell would have saved his
// people over the heat's memory: their seconds on it times the share of a
// step a road saves (`saved`, 1 - player_view_road_step_time).
@(private = "file")
ai_road_value :: proc(r: ^Script_Roads, c: [2]int, saved: f64) -> f64 {
	return f64(r.heat[c[1] * r.width + c[0]]) * SCRIPT_ROAD_SAMPLE * saved
}

// ai_road_stones: the stone n new road cells take. One stone paves a cell
// and the next one ordered (the builder's claim keeps the neighbours,
// economy_roads.odin), so about one per two cells [O: 1.9 to 2.1 cells per
// stone in four 270-minute f_010 autoplays, research/ai/road_planning.md].
ai_road_stones :: proc(n: int) -> int {
	return (n + 1) / 2
}

// ai_road_price: a stone's price in walking seconds saved once `stones` more
// go into roads: SCRIPT_ROAD_STONE_SECONDS x reserve / the stone then left
// above his sites' needs (the user's "inverse to surplus": the base price
// when what is left equals the reserve, half at twice it). Pricing what is
// left after the road keeps a road's price from rising while it is paved:
// each stone laid leaves one fewer in store and one fewer to lay. Infinite
// (no road pays) when nothing would be left.
@(private = "file")
ai_road_price :: proc(spare, reserve, stones: int) -> f64 {
	left := spare - stones
	if left <= 0 { return math.INF_F64 }
	return SCRIPT_ROAD_STONE_SECONDS * f64(reserve) / f64(left)
}

// ai_road_reserve: the stone kept off roads: two of his build window's rows'
// worth (the mean need over the rows that need stone), at least
// SCRIPT_ROAD_RESERVE_MIN.
@(private = "file")
ai_road_reserve :: proc(view: ^Player_View) -> int {
	slot := ai_good_slot(GOOD_STONE)
	total, rows := 0, 0
	for &row in view.menu {
		if row.needed[slot] <= 0 { continue }
		total += row.needed[slot]
		rows += 1
	}
	return max(rows > 0 ? 2 * total / rows : 0, SCRIPT_ROAD_RESERVE_MIN)
}

// ai_roads withdraws his road markers once an end building is gone, or orders
// the next road (see SCRIPT_ROAD_PERIOD).
@(private = "file")
ai_roads :: proc(a: ^Script_Ai, view: ^Player_View) {
	r := &a.roads
	r.note = {}
	width, height := player_view_map_size(view)
	if width <= 0 || r.width != width || len(r.heat) != width * height { return }
	for h in r.heat { r.note.heat = max(r.note.heat, h) }
	spare := ai_slot_spare(view, ai_good_slot(GOOD_STONE))
	reserve := ai_road_reserve(view)
	saved := 1 - player_view_road_step_time(view)
	r.note.spare, r.note.reserve = spare, reserve
	player_view_road_markers(view, &r.own, &r.others)
	// One road at a time. While his markers stand none is ordered, so they are
	// one road's. Its stone is owed (ai_slot_spare) and it is paved to the
	// end; it is withdrawn only when a building at either end is gone or
	// marked for salvage (the user: "once the bot decides to lay a stretch of
	// road, it does complete it"). Weighing standing markers by the walking
	// they save took them back half paved: the paved cells were often the hot
	// ones [O: the user saw markers go after some cells were laid].
	if len(r.own) > 0 {
		r.note.cells, r.note.stones = len(r.own), ai_road_stones(len(r.own))
		if r.ends_known && (!ai_road_end_stands(view, r.ends[0]) || !ai_road_end_stands(view, r.ends[1])) {
			for c in r.own { append(&a.orders, Command_Cancel_Road{x = c[0], y = c[1]}) }
			r.note.withdrawn = len(r.own)
			r.withdrawals += 1
			r.ends_known = false
		}
		return
	}
	r.ends_known = false
	for &site in view.sites { if site.builders == 0 { return } }
	// Only the stone above his sites' needs and the reserve pays for a road,
	// and it must pay for all of it (the user's rules).
	if spare <= reserve { return }
	// What entering each cell costs the route search: a new road cell's half
	// stone at the price before the road, less the walking it saves, never
	// below SCRIPT_ROAD_PULL of that half stone, plus SCRIPT_ROAD_STEP.
	// A walkable cell no road goes on (a road already, unpavable ground,
	// another player's marker) costs the step only; -1: no walking there.
	price := ai_road_price(spare, reserve, 0)
	r.note.price = price
	resize(&r.enter, width * height)
	resize(&r.open, width * height)
	for y in 0 ..< height {
		for x in 0 ..< width {
			cell := y * width + x
			r.open[cell] = player_view_road_ground(view, x, y) == .Open
			switch {
			case !player_view_walkable(view, x, y): r.enter[cell] = -1
			case !r.open[cell]: r.enter[cell] = SCRIPT_ROAD_STEP
			case: r.enter[cell] = f32(max(price / 2 - ai_road_value(r, {x, y}, saved), SCRIPT_ROAD_PULL * price / 2) + SCRIPT_ROAD_STEP)
			}
		}
	}
	for c in r.others {
		cell := c[1] * width + c[0]
		r.open[cell] = false
		if r.enter[cell] >= 0 { r.enter[cell] = SCRIPT_ROAD_STEP }
	}
	if r.queue.less == nil {
		pq.init(&r.queue, proc(l, m: Script_Road_Node) -> bool { return l.cost < m.cost }, pq.default_swap_proc(Script_Road_Node))
	}
	clear(&r.doors)
	// A building marked for salvage is no end: its road would be withdrawn
	// at the next look (ai_road_end_stands).
	for &h in view.houses {
		if h.salvage { continue }
		if x, y, ok := player_view_door(view, h.workplace); ok { append(&r.doors, [2]int{x, y}) }
	}
	// Every pair of his doors: one search from each door scores every door
	// after it. The best road saves the most walking above its stone's price
	// at the stone left after it; the best that fits is noted (Script_Road_Note)
	// even when it does not pay.
	clear(&r.best)
	best_net := math.INF_F64 * -1
	best_ends: [2][2]int
	for from, i in r.doors {
		x0, y0, bw, bh := ai_road_search(r, from, width, height)
		for j in i + 1 ..< len(r.doors) {
			to := r.doors[j]
			if cell_steps(from[0], from[1], to[0], to[1]) > SCRIPT_ROAD_MAX { continue }
			r.note.pairs += 1
			// The route ends on the door, or on the cell beside it the search
			// reached most cheaply (a door may stand on the house's ground).
			end, end_cost := -1, math.INF_F32
			for c in cell_and_neighbours(to[0], to[1]) {
				lx, ly := c[0] - x0, c[1] - y0
				if lx < 0 || ly < 0 || lx >= bw || ly >= bh { continue }
				if k := ly * bw + lx; r.cost[k] < end_cost { end, end_cost = k, r.cost[k] }
			}
			if end < 0 { continue }
			// The route's new cells, from `to` back to `from`. Both doors are
			// in it whenever a road may go on them (the user: roads occupy the
			// door hexes), though the search ends beside a door that stands on
			// the house's ground, or where that is cheaper.
			clear(&r.route)
			ai_road_add(r, to, width)
			for k := end; k >= 0; k = int(r.prev[k]) { ai_road_add(r, {x0 + k % bw, y0 + k / bw}, width) }
			ai_road_add(r, from, width)
			n, value := len(r.route), 0.0
			for c in r.route { value += ai_road_value(r, c, saved) }
			stones := ai_road_stones(n)
			if n == 0 || n > ROAD_ORDER_CAP || stones > spare - reserve { continue }
			p := ai_road_price(spare, reserve, stones)
			net := value - f64(stones) * p
			if net <= best_net { continue }
			best_net = net
			best_ends = {from, to}
			r.note.price, r.note.value, r.note.cells, r.note.stones = p, value, n, stones
			clear(&r.best)
			append(&r.best, ..r.route[:])
		}
	}
	if best_net <= 0 { return }
	// One order on each new cell of the route: a line between its ends would
	// follow the walking path, not the route.
	#reverse for c in r.best { append(&a.orders, Command_Plan_Road{x0 = c[0], y0 = c[1], x1 = c[0], y1 = c[1]}) }
	r.ends, r.ends_known = best_ends, true
	r.ordered += 1
}

// ai_road_end_stands: a building of his, not marked for salvage, has its door
// on the cell (an end of the road he is paving).
@(private = "file")
ai_road_end_stands :: proc(view: ^Player_View, door: [2]int) -> bool {
	for &h in view.houses {
		if h.salvage { continue }
		if x, y, ok := player_view_door(view, h.workplace); ok && x == door[0] && y == door[1] { return true }
	}
	return false
}

// ai_road_add puts the cell on Script_Roads.route when a new road may go on
// it (Script_Roads.open) and it is not there yet.
@(private = "file")
ai_road_add :: proc(r: ^Script_Roads, c: [2]int, width: int) {
	if r.open[c[1] * width + c[0]] && !slice.contains(r.route[:], c) { append(&r.route, c) }
}

// ai_road_search runs the route search from the door `from` (Dijkstra over
// Script_Roads.enter) within SCRIPT_ROAD_MAX + SCRIPT_ROAD_DETOUR cells of
// it: Script_Roads.cost and prev by cell of the box at (x0, y0), bw wide and
// bh high (prev -1 where a route starts). Routes start on the door and the
// cells beside it.
@(private = "file")
ai_road_search :: proc(r: ^Script_Roads, from: [2]int, width, height: int) -> (x0, y0, bw, bh: int) {
	reach := SCRIPT_ROAD_MAX + SCRIPT_ROAD_DETOUR
	x0, y0 = max(from[0] - reach, 0), max(from[1] - reach, 0)
	bw, bh = min(from[0] + reach, width - 1) - x0 + 1, min(from[1] + reach, height - 1) - y0 + 1
	if bw <= 0 || bh <= 0 { return x0, y0, 0, 0 }
	resize(&r.cost, bw * bh)
	resize(&r.prev, bw * bh)
	slice.fill(r.cost[:], math.INF_F32)
	slice.fill(r.prev[:], -1)
	pq.clear(&r.queue)
	for c in cell_and_neighbours(from[0], from[1]) {
		lx, ly := c[0] - x0, c[1] - y0
		if lx < 0 || ly < 0 || lx >= bw || ly >= bh { continue }
		e := r.enter[c[1] * width + c[0]]
		if e < 0 { continue }
		k := ly * bw + lx
		r.cost[k] = e
		pq.push(&r.queue, Script_Road_Node{cost = e, cell = i32(k)})
	}
	for pq.len(r.queue) > 0 {
		node := pq.pop(&r.queue)
		k := int(node.cell)
		if node.cost > r.cost[k] { continue }
		for c in cell_neighbours(x0 + k % bw, y0 + k / bw) {
			lx, ly := c[0] - x0, c[1] - y0
			if lx < 0 || ly < 0 || lx >= bw || ly >= bh { continue }
			e := r.enter[c[1] * width + c[0]]
			if e < 0 { continue }
			nk := ly * bw + lx
			if next := node.cost + e; next < r.cost[nk] {
				r.cost[nk], r.prev[nk] = next, i32(k)
				pq.push(&r.queue, Script_Road_Node{cost = next, cell = i32(nk)})
			}
		}
	}
	return
}

// ai_store_door: the door of his first storage house.
ai_store_door :: proc(view: ^Player_View) -> (x, y: int, ok: bool) {
	for &h in view.houses {
		if h.kind == .Storage { return player_view_door(view, h.workplace) }
	}
	return 0, 0, false
}

// ai_walk_steps is the walking distance from the door (ox, oy) to every cell
// (player_view_walk_flood), flooded again for another door or every
// SCRIPT_REACH_PERIOD; nil without a map. `width`: the grid's.
ai_walk_steps :: proc(a: ^Script_Ai, view: ^Player_View, ox, oy: int) -> (steps: []i32, width: int) {
	if a.walk_width > 0 && view.seconds < a.walk_at && a.walk_from == {ox, oy} { return a.walk[:], a.walk_width }
	a.walk_at = view.seconds + SCRIPT_REACH_PERIOD
	a.walk_from = {ox, oy}
	a.walk_width = player_view_walk_flood(view, ox, oy, &a.walk, &a.walk_queue)
	return a.walk_width > 0 ? a.walk[:] : nil, a.walk_width
}

// ai_walk_from: the walking distances from the door (ox, oy) and the grid's
// width. The first door asked for keeps ai_walk_steps' cache; every other
// store's door has its own (a.walks), flooded again every SCRIPT_REACH_PERIOD,
// so several stores do not flood each other's away.
// With `trees`, the walks as they will be once the trees are cleared (a
// reservation's search, ai_place).
ai_walk_from :: proc(a: ^Script_Ai, view: ^Player_View, ox, oy: int, trees := false) -> (steps: []i32, width: int) {
	if !trees && (a.walk_at == 0 || a.walk_from == {ox, oy}) {
		return ai_walk_steps(a, view, ox, oy)
	}
	for &w in a.walks {
		if w.from != {ox, oy} || w.trees != trees { continue }
		if view.seconds >= w.at {
			w.at = view.seconds + SCRIPT_REACH_PERIOD
			w.width = player_view_walk_flood(view, ox, oy, &w.steps, &a.walk_queue, trees)
		}
		return w.width > 0 ? w.steps[:] : nil, w.width
	}
	// A stale entry is flooded again for the new door: searches round one-off
	// centres (supply-pelts' animal) would otherwise add a whole-map flood
	// each, without end. One flooded this pass is never stale (its `at` is
	// ahead), so no slice handed out this pass is overwritten.
	for &w in a.walks {
		if view.seconds < w.at { continue }
		w.from, w.trees, w.at = {ox, oy}, trees, view.seconds + SCRIPT_REACH_PERIOD
		w.width = player_view_walk_flood(view, ox, oy, &w.steps, &a.walk_queue, trees)
		return w.width > 0 ? w.steps[:] : nil, w.width
	}
	append(&a.walks, Script_Walk{from = {ox, oy}, trees = trees, at = view.seconds + SCRIPT_REACH_PERIOD})
	w := &a.walks[len(a.walks) - 1]
	w.width = player_view_walk_flood(view, ox, oy, &w.steps, &a.walk_queue, trees)
	return w.width > 0 ? w.steps[:] : nil, w.width
}

// Home_Walks: what a dwelling's site costs its families in walking
// (ai_home_cost): the walks from the door of the workplace it is meant for
// and from every store's door (one grid wide `width`), the round trips to
// each per meal of a husband, and those doors (for ai_home_bound).
Home_Walks :: struct {
	work:        []i32,
	stores:      [dynamic][]i32,
	width:       int,
	work_trips:  int,
	store_trips: int,
	work_door:   [2]int,
	store_doors: [dynamic][2]int,
}

// ai_home_walks: a dwelling row's Home_Walks, per meal of a husband: his
// trips to the workplace `work` it is meant for (fewer when it runs dry), his
// wife's food runs to the nearest store, and the rest of his trips, all of
// them with no workplace, and every other family's, whose work is not known
// yet, counted from the stores, round which most work stands [I]. False when
// no door has a walk.
ai_home_walks :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, stores: [][2]int, work: Maybe([2]int), dries, clear: bool) -> (home: Home_Walks, ok: bool) {
	home.stores = make([dynamic][]i32, context.temp_allocator)
	home.store_doors = make([dynamic][2]int, context.temp_allocator)
	for s in stores {
		steps, width := ai_walk_from(a, view, s[0], s[1], clear)
		if steps == nil { continue }
		append(&home.stores, steps)
		append(&home.store_doors, s)
		home.width = width
	}
	if p, has := work.?; has {
		if steps, width := ai_walk_from(a, view, p[0], p[1], clear); steps != nil {
			home.work, home.width, home.work_door = steps, width, p
			home.work_trips = dries ? SCRIPT_HOME_DRY_WORK_TRIPS : SCRIPT_HOME_WORK_TRIPS
		}
	}
	families := max(row.family_capacity, 1)
	home.store_trips = families * (SCRIPT_HOME_STORE_TRIPS + SCRIPT_HOME_WORK_TRIPS) - home.work_trips
	return home, home.work != nil || len(home.stores) > 0
}

// ai_home_cost: the families' walking for a dwelling of this type at (x, y):
// work_trips times the walk from the workplace's door to its door, plus
// store_trips times the walk from the nearest store's; -1 where they cannot
// walk.
ai_home_cost :: proc(view: ^Player_View, home: ^Home_Walks, house, x, y: int) -> int {
	cost := 0
	if home.work != nil && home.work_trips > 0 {
		w := ai_site_steps(view, home.work, home.width, house, x, y)
		if w < 0 { return -1 }
		cost += home.work_trips * w
	}
	if len(home.stores) > 0 && home.store_trips > 0 {
		near := -1
		for s in home.stores {
			if d := ai_site_steps(view, s, home.width, house, x, y); d >= 0 && (near < 0 || d < near) { near = d }
		}
		if near < 0 { return -1 }
		cost += home.store_trips * near
	}
	return cost
}

// ai_home_bound: the least ai_home_cost any site in ring `r` round (cx, cy)
// can have. A walk is never shorter than the cells between its ends, and a
// door in ring r lies at least r - SCRIPT_DOOR_OFFSET - d cells from a door d
// cells from (cx, cy). Lets a search scored by the families' walking stop
// at the ring past which no site can beat the best found.
ai_home_bound :: proc(home: ^Home_Walks, cx, cy, r: int) -> int {
	bound := 0
	if home.work != nil && home.work_trips > 0 {
		bound += home.work_trips * max(0, r - SCRIPT_DOOR_OFFSET - cell_steps(cx, cy, home.work_door[0], home.work_door[1]))
	}
	if len(home.store_doors) > 0 && home.store_trips > 0 {
		far := 0
		for s in home.store_doors { far = max(far, cell_steps(cx, cy, s[0], s[1])) }
		bound += home.store_trips * max(0, r - SCRIPT_DOOR_OFFSET - far)
	}
	return bound
}

// ai_site_steps: the walking distance to the door a house of this type would
// have at (x, y), -1 where nobody can walk.
ai_site_steps :: proc(view: ^Player_View, steps: []i32, width, house, x, y: int) -> int {
	dx, dy := player_view_site_door(view, house, x, y)
	i := dy * width + dx
	if dx < 0 || dy < 0 || dx >= width || i >= len(steps) { return -1 }
	return int(steps[i])
}

// ai_site_worse: a site scored `walk` at squared distance `d` from the search
// centre loses to the best so far (the nearer wins a tie).
ai_site_worse :: proc(walk, d, best_walk, best_d: int) -> bool {
	return walk > best_walk || (walk == best_walk && d >= best_d)
}

// ai_farm_spots: the doors of his farms and farm sites (rows whose men sow):
// the farmer sows the nearest free cells to his door, so the green land round
// it is kept for the grain.
ai_farm_spots :: proc(view: ^Player_View, out: ^[dynamic][2]int) {
	for &h in view.houses {
		if ai_sows(ai_menu_row(view, h.house)) { append(out, ai_house_door(view, &h)) }
	}
	for &s in view.sites {
		if !ai_sows(ai_menu_row(view, s.house)) { continue }
		x, y := player_view_site_door(view, s.house, s.x, s.y)
		append(out, [2]int{x, y})
	}
}

// ai_on_field: a house of this type anchored at (x, y), within `range` cells
// of one of `farms`, would cover green land with any cell of its outline (its
// ground and the ring it keeps clear), not only its anchor: a mill's outline
// reaches 2-3 cells past its anchor [O: the user saw two mills on the Native
// Americans' fields, Heirs of Vinland].
//
// Each outline cell is measured from the farm doors itself, not the anchor:
// a house anchored just past the range still covered cells right in front of
// a farm [O: the user saw a tent standing in a Viking farm's field].
ai_on_field :: proc(view: ^Player_View, house: int, farms: [][2]int, x, y: int, range := SCRIPT_FIELD_RANGE) -> bool {
	near := false
	for f in farms { if cell_steps(x, y, f[0], f[1]) <= range + SCRIPT_DOOR_OFFSET + 2 { near = true; break } }
	if !near { return false }
	cells := make([dynamic][2]int, context.temp_allocator)
	player_view_footprint_cells(view, house, x, y, &cells)
	for c in cells {
		if !player_view_field_ground(view, c[0], c[1]) { continue }
		for f in farms { if cell_steps(c[0], c[1], f[0], f[1]) <= range { return true } }
	}
	return false
}

// SCRIPT_FARM_ROOM: free cells a farmer could sow that a farm's site needs
// within its farmer's reach, its own outline left out. Guessed
// (docs/TO_MEASURE.md).
SCRIPT_FARM_ROOM :: 12

// ai_farm_field_cost: the farmer's walking for SCRIPT_FARM_ROOM grain from a
// farm of this type anchored at (x, y): to each of the nearest free sowable
// cells within `reach` of its door and back, once to sow and once to reap
// (4 x the distance each), its own outline left out; false when fewer lie in
// reach [O: the user saw a Viking farm with no field in front of it, a tent
// standing there]. The trips are counted, not where the field lies: the field
// is best round the door, but anywhere close to the farm will do [O: the
// user].
ai_farm_field_cost :: proc(view: ^Player_View, house, x, y, reach: int) -> (cost: int, ok: bool) {
	own := make([dynamic][2]int, context.temp_allocator)
	player_view_footprint_cells(view, house, x, y, &own)
	dx, dy := player_view_site_door(view, house, x, y)
	n, sum := 0, 0
	for r in 1 ..= reach {
		for i in 0 ..< 6 * r {
			cx, cy := hex_ring_cell(dx, dy, r, i)
			if !player_view_sowable(view, cx, cy) { continue }
			mine := false
			for c in own { if c == {cx, cy} { mine = true; break } }
			if mine { continue }
			n += 1
			sum += r
			if n >= SCRIPT_FARM_ROOM { return 4 * sum, true }
		}
	}
	return 0, false
}

// SCRIPT_GREEN_RANGE, SCRIPT_GREEN_SCARCE: green land is scarce when under
// SCRIPT_GREEN_SCARCE percent of the terrain points within SCRIPT_GREEN_RANGE
// steps of the base suit grain (a winter map). Guessed (docs/TO_MEASURE.md).
SCRIPT_GREEN_RANGE :: 30
SCRIPT_GREEN_SCARCE :: 25
// Where it is scarce: how far other houses keep their anchors from it, and
// how much of it a farm needs within SCRIPT_FIELD_RANGE of its door. Guessed.
SCRIPT_GREEN_KEEP :: 8
SCRIPT_FARM_GREEN :: 10

// ai_green_scarce: the base stands where green land is scarce, so that every
// patch of it is kept for the farms, not only the ground round a farm
// [O: the user saw houses built on the little green land of winter maps].
ai_green_scarce :: proc(a: ^Script_Ai, view: ^Player_View, cx, cy: int) -> bool {
	if a.green_known { return a.green_scarce }
	a.green_known = true
	points, green := 0, 0
	for dy in -SCRIPT_GREEN_RANGE ..= SCRIPT_GREEN_RANGE {
		for dx in -SCRIPT_GREEN_RANGE ..= SCRIPT_GREEN_RANGE {
			x, y := cx + dx, cy + dy
			if x < 0 || y < 0 || cell_steps(cx, cy, x, y) > SCRIPT_GREEN_RANGE { continue }
			if _, _, sx, sy := ground_cell_point(x, y); sx != 0 || sy != 0 { continue }
			if !player_view_walkable(view, x, y) { continue }
			points += 1
			if player_view_field_ground(view, x, y) { green += 1 }
		}
	}
	a.green_scarce = points > 0 && green * 100 < points * SCRIPT_GREEN_SCARCE
	// Where it is scarce, every green cell within the site search's reach is
	// listed for the farms (ai_place).
	if a.green_scarce {
		r := SCRIPT_FAR_REACH + SCRIPT_FIELD_CORE
		for dy in -r ..= r {
			for dx in -r ..= r {
				x, y := cx + dx, cy + dy
				if x >= 0 && y >= 0 && player_view_field_ground(view, x, y) { append(&a.green_spots, [2]int{x, y}) }
			}
		}
	}
	return a.green_scarce
}

// ai_find_site: an anchor ring by ring round the door (cx, cy) from `near` to
// `reach`, on the terrain-point lattice, that the preview accepts (the
// human's check) and, with `needs` or `land`, near that resource; `keep`
// keeps it off hostile houses and soldiers, and a dwelling keeps
// SCRIPT_HOSTILE_KEEP off every other tribe's houses. With `steps` (the
// walking distances from the door) the site whose door is the shortest walk
// wins, nobody's way there blocked, and none whose walk is more than
// SCRIPT_DETOUR_FACTOR times its ring plus SCRIPT_DETOUR_SLACK (the long way
// round a mountain or a lake); rings stop once they lie beyond the best walk.
// With `home` too (a dwelling's), the score is its families' walking
// (ai_home_cost) instead, and rings stop once ai_home_bound passes the best.
// Only a score below `limit` counts. Without `steps`, the nearest anchor in
// the first ring with one. `row` is a build window row of his.
ai_find_site :: proc(view: ^Player_View, row: ^Player_Menu_House, cx, cy, near, reach: int, needs: Maybe(Player_Map_Resource), keep := 0, land := -1, steps: []i32 = nil, width := 0, farms: [][2]int = nil, field_range := SCRIPT_FIELD_RANGE, off_green := false, near_green: [][2]int = nil, near_count := 0, keep_green: [][2]int = nil, land_range := SCRIPT_LAND_RANGE, clear_trees := false, land_need := SCRIPT_LAND_ENOUGH, home: ^Home_Walks = nil, limit := max(int)) -> (x, y: int, found: bool) {
	house := row.house
	dwelling := row.kind == .Dwelling
	// A gatherer's site needs `land_need` of its good within `land_range`,
	// never farther than its men search from the door (the row's reach). A
	// fruit farm needs SCRIPT_FRUIT_ENOUGH ripe bushes within that reach, not
	// counting those within reach of another of his fruit farms: a picked bush
	// takes about 72 minutes to ripen again (research/production/
	// spec_production.md), so 3 bushes kept a man for 3 berries an hour, and a
	// second farm beside the first shared its bushes [O: the user saw the Inuit
	// on Heirs of Vinland build two fruit farms that stood at 0 of 20 food].
	// A farm needs free field within its farmer's reach, and goes where the
	// walking per grain is least (ai_farm_field_cost).
	sows := ai_sows(row)
	farm_reach := SCRIPT_FIELD_RANGE
	if sows && row.reach > 0 { farm_reach = row.reach }
	land_range := land_range
	land_enough := land_need
	taken := make([dynamic][2]int, context.temp_allocator)
	taken_range := 0
	if land >= 0 && row.reach > 0 {
		land_range = min(land_range, row.reach)
		if land == GOOD_FOOD {
			land_range, land_enough, taken_range = row.reach, SCRIPT_FRUIT_ENOUGH, row.reach
			for &h in view.houses { if h.house == house { append(&taken, ai_house_door(view, &h)) } }
			for &s in view.sites {
				if s.house == house { dx, dy := player_view_site_door(view, s.house, s.x, s.y); append(&taken, [2]int{dx, dy}) }
			}
		}
	}
	// A shepherd's site leaves out the sheep his shepherds already reach, as a
	// fruit farm's the bushes [O: verify16, f_005 seed 2 player 1 put up three
	// shepherds' houses on the same few sheep; wool made 118 / 6 / 3].
	shepherds := make([dynamic][2]int, context.temp_allocator)
	if resource, has := needs.?; has && resource == .Sheep { ai_shepherd_doors(view, &shepherds) }
	// Those within the search's reach are listed once.
	spots := make([dynamic][2]int, context.temp_allocator)
	if land >= 0 {
		player_view_land_spots(view, land, cx, cy, reach + land_range, &spots)
		for i := len(spots) - 1; i >= 0; i -= 1 {
			for d in taken {
				if cell_steps(spots[i][0], spots[i][1], d[0], d[1]) <= taken_range { unordered_remove(&spots, i); break }
			}
		}
		if len(spots) < land_enough { return 0, 0, false }
	}
	// A candidate's walks to the spots its men would reach, one buffer for the
	// whole search.
	land_walks := make([dynamic]int, 0, len(spots), context.temp_allocator)
	walking := steps != nil && width > 0
	// `best_walk` is the site's score: the walk to its door, or for a farm
	// the walking per SCRIPT_FARM_ROOM grain, the farmer's to his field and
	// back plus the grain's from the farm to the door the search starts at
	// (the mill, else the store) and back. The trips decide between a farm
	// farther off with its field at its door and a nearer one whose field
	// lies behind it [O: the user: minimise trips between buildings; the
	// south-western Native Americans on Heirs of Vinland have a small alcove
	// of farmable land closed in to the north, west and east, and a farm south
	// of it is acceptable].
	// `limit`: only a site scoring below it counts (a site found by an
	// earlier search scored that).
	best_x, best_y, best_walk, best_d := 0, 0, limit, max(int)
	for r in near ..= reach {
		// A walk is never shorter than the ring (a step moves one cell at
		// most); the door may sit a few cells off the anchor.
		bound := r - SCRIPT_DOOR_OFFSET
		if sows { bound = 2 * SCRIPT_FARM_ROOM * bound }
		if walking && home == nil && best_walk < max(int) && bound > best_walk { break }
		if walking && home != nil && best_walk < max(int) && ai_home_bound(home, cx, cy, r) > best_walk { break }
		// The ring's own cells only, row by row as the square's would be (its
		// top and bottom rows whole, its sides two cells a row): a ring is
		// O(r) cells, so the rings out to the whole map (ai_search_beyond)
		// stay O(reach^2), not O(reach^3).
		for dy in -r ..= r {
			edge := abs(dy) == r
			for dx := -r; dx <= r; dx += edge || dx == r ? 1 : 2 * r {
				ax, ay := cx + dx, cy + dy
				if ax < 0 || ay < 0 { continue }
				// One cell in four is a terrain point's own cell.
				if _, _, sx, sy := ground_cell_point(ax, ay); sx != 0 || sy != 0 { continue }
				d := dx * dx + dy * dy
				if !walking && !sows && d >= best_d { continue }
				// Nobody can walk to its door, or only the long way round:
				// cheap, so before the house and hostile checks.
				walk := 0
				if walking {
					walk = ai_site_steps(view, steps, width, house, ax, ay)
					if walk < 0 || walk > SCRIPT_DETOUR_FACTOR * r + SCRIPT_DETOUR_SLACK { continue }
					if home != nil {
						walk = ai_home_cost(view, home, house, ax, ay)
						if walk < 0 { continue }
					}
					// Off the best before the dearer checks below; only a
					// farm's score is not the walk (later scores only add).
					if !sows && ai_site_worse(walk, d, best_walk, best_d) { continue }
				}
				if keep > 0 && ai_near_hostile(view, ax, ay, keep) { continue }
				if dwelling && ai_near_foreign(view, ax, ay, SCRIPT_HOSTILE_KEEP) { continue }
				if len(farms) > 0 && ai_on_field(view, house, farms, ax, ay, field_range) { continue }
				if player_view_check_place(view, house, ax, ay, clear_trees) != .None { continue }
				// Every cell of the house's outline, not only its anchor: a
				// house 5 cells wide stood on a green strip 3 cells from its
				// anchor [O: the user, Heirs of Vinland].
				if off_green && player_view_footprint_green(view, house, ax, ay, margin = true) { continue }
				// Any other house keeps its anchor off the ground beside the
				// green land, where the farms go.
				if len(keep_green) > 0 {
					beside := false
					for g in keep_green { if cell_steps(ax, ay, g[0], g[1]) <= SCRIPT_GREEN_KEEP { beside = true; break } }
					if beside { continue }
				}
				// A farm beside the green land: `near_count` green cells within
				// its fields' reach of its door.
				if near_count > 0 {
					door_x, door_y := player_view_site_door(view, house, ax, ay)
					n := 0
					for g in near_green {
						if cell_steps(door_x, door_y, g[0], g[1]) <= SCRIPT_FIELD_RANGE { n += 1; if n >= near_count { break } }
					}
					if n < near_count { continue }
				}
				if sows {
					trip := walking ? walk : r
					if 2 * SCRIPT_FARM_ROOM * trip > best_walk { continue }
					field, ok := ai_farm_field_cost(view, house, ax, ay, farm_reach)
					if !ok { continue }
					walk = field + 2 * SCRIPT_FARM_ROOM * trip
				}
				if (walking || sows) && ai_site_worse(walk, d, best_walk, best_d) { continue }
				if resource, has := needs.?; has {
					if resource == .Sheep {
						n, nearest := player_view_sheep_near(view, ax, ay, SCRIPT_SHEEP_RANGE, shepherds[:], SCRIPT_SHEEP_REACH)
						if n == 0 { continue }
						// As a gatherer's, its score adds SCRIPT_GATHER_WEIGHT times
						// the walk to the nearest sheep: the shepherd walks there for
						// every fleece, and the farther a sheep stands, the likelier it
						// has moved on when he arrives. Without it a cell by the
						// store beat one by the flock [O: verify18, f_010 player 0's
						// huts made 66 / 67 / 67 wool against 107 / 64 / 130 at 8
						// steps].
						if walking {
							walk += SCRIPT_GATHER_WEIGHT * nearest
							if ai_site_worse(walk, d, best_walk, best_d) { continue }
						}
					} else {
						range := resource == .Fish ? SCRIPT_FISH_RANGE : SCRIPT_GAME_RANGE
						if !player_view_resource_near(view, resource, ax, ay, range) { continue }
					}
				}
				if land >= 0 {
					// Counted within the walked working area its men would have.
					area := player_view_work_area(view, ax, ay, land_range)
					clear(&land_walks)
					for p in spots {
						if !work_area_has(&area, p[0], p[1]) { continue }
						append(&land_walks, area.open ? cell_steps(ax, ay, p[0], p[1]) : int(area.dist[work_area_index(&area, p[0], p[1])]))
					}
					if len(land_walks) < land_enough { continue }
					// A gatherer's score adds SCRIPT_GATHER_WEIGHT times its
					// men's mean walk to the nearest land_enough of its good: he
					// walks there and back for every good, the carrier once per
					// good to the store [O: the user: the Mayans' clay-worker's
					// tent stood by their store, 22 steps from the clay, with a
					// spot 6 steps from it 22 steps from the store]. Not a
					// woodcutter: trees stand all round him anyway, and the
					// Inuit's first hut, moved deeper into them, got no logs
					// from the trunks its builders fetch, so they had no wood
					// until minute 40 [O: autoplay f_005 seed 1].
					if walking && !sows && land != GOOD_WOOD {
						slice.sort(land_walks[:])
						gather := 0
						for w in land_walks[:land_enough] { gather += w }
						walk += SCRIPT_GATHER_WEIGHT * gather / land_enough
						if ai_site_worse(walk, d, best_walk, best_d) { continue }
					}
				}
				best_x, best_y, best_walk, best_d = ax, ay, walk, d
			}
		}
		if !walking && !sows && best_d < max(int) { return best_x, best_y, true }
	}
	return best_x, best_y, best_d < max(int)
}

// Place_Refusal: why a site was not placed (the counters in Script_Ai).
Place_Refusal :: enum {
	No_Row,       // no menu row to place
	Site_Limit,   // sites-per-turn or max-sites reached
	Retrying,     // a failed search waits site-retry seconds
	Unaffordable, // the stock lacks its materials beyond the standing sites' needs
	Unsupplied,   // nothing feeds its workshop
	Unstaffed,    // no man can work it
	No_Site,      // no free place found
	Room_Left,    // a food house of the row with live ground has a free place
	Planned,      // a spot of the row is reserved while its trees are cleared
	One_Only,     // a military workshop of the row stands or is being built
	Pelt_Reserve, // it costs pelts kept for a hunter's tent (ai_pelt_hold)
	Gatherer_Live, // a house of the gatherer's row still has its good in reach (ai_gatherer_live)
}

// SCRIPT_MILITARY_GOODS: goods only the barracks takes: a soldier's kit
// (archer bow + tunic, swordsman sword + iron armour, spearman spear +
// leather armour [V 0x4ab0c8, research/combat/data.md]) and beer, his
// provisions ("Support with beer"; only a soldier drinks it, needs_beer). No
// need or production uses them. A brewery also takes the grain and water a
// bakery needs, so more than one could starve the tribe [O: the user]. Gold
// is not among them.
SCRIPT_MILITARY_GOODS :: Good_Mask{GOOD_SPEAR, GOOD_BOW, GOOD_SWORD, GOOD_IRON_ARMOUR, GOOD_LEATHER_ARMOUR, GOOD_TUNIC, GOOD_BEER}

// ai_one_only: the row makes a military good and he already has a house or
// site of it. A computer player keeps one workshop per military good [O: the
// user: "the buildings creating these should be limited to only one
// instance"].
ai_one_only :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	return row.outgoing & SCRIPT_MILITARY_GOODS != {} && ai_count_type(view, row.house) > 0
}

// ai_gatherer_live: the row gathers a good from the land (a woodcutter's,
// stone collector's, clay worker's or miner's house; not a shepherd's, a farm
// or a food house) and he has a site of it or a house of it. The user's rule:
// another house of such a row goes up only to replace one whose good is gone
// [O: the user saw the Vikings add a second woodcutter's tent beside a full
// one with trees in reach and staff it with three trainees;
// research/ai/second_woodcutter.md]. A reserved spot beyond his woodcutters'
// reach needs no tent of its own: the nearest tent's men walk out to clear it
// (clearing_target). A house whose good is gone counts too until it is
// salvaged: its new one goes up only after (ai_rebuild_salvaged) [O: the
// user: "only after the building is emptied and salvaged, should a new spot
// be searched"].
ai_gatherer_live :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if row == nil || ai_shears(row.jobs) || ai_food_resource(row) != nil || !ai_gatherer_row(view, row) { return false }
	for &s in view.sites { if s.house == row.house { return true } }
	for &h in view.houses {
		if counts := ai_house_row(view, &h); counts != nil && counts.house == row.house { return true }
	}
	return false
}

// ai_food_room: an own food house of the row, with live ground, has a free
// place, so (with feed-before-build) no other of that row is built. A
// huntsman's house counts with its game out of view too: animals walk back in
// (release-dead-ground keeps him), and its game drops out of view for minutes
// at a time [O: the user saw the Vikings on Heirs of Vinland build a second
// huntsman's tent; in autoplay, seed 2, they stood four within 25 cells, each
// at 1 or 2 men of 3, the second put up while the first's game was out of
// view].
ai_food_room :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if a.sn[.Feed_Before_Build] == 0 || GOOD_FOOD not_in row.outgoing { return false }
	game := ai_hunts(row)
	for &h in view.houses {
		if h.house != row.house || h.workers + ai_queued(a, h.workplace) >= h.places { continue }
		// Not a fruit farm whose bushes are gone: it takes nobody, and would bar
		// every other of its row until it is salvaged.
		if ai_land_dead(a, view, h.workplace) { continue }
		// A huntsman's house out of view for minutes still counts, but not
		// one whose game has stayed out of view far longer: it takes nobody
		// (ai_open_places) and would bar every new tent for good [O: autoplay
		// f_005 seed 2, a 0/3 tent with no game seen for 7139 s while 29
		// animals grazed 41-80 steps from the store, pelts at 0].
		if !ai_ground_dead(a, view, h.workplace) || (game && !ai_ground_long_dead(a, view, h.workplace)) { return true }
	}
	// A huntsman's site is a tent with all its places to come [O: verification
	// autoplays, f_005 seed 3 player 4, a second tent site placed beside the
	// first three minutes after it].
	if game {
		for &s in view.sites { if s.house == row.house { return true } }
	}
	return false
}

// SCRIPT_ROOM_DEAD: how many ground-memories a huntsman's house's game may
// stay out of view while the house still counts as live (ai_food_room,
// ai_hunting_live). Guessed (docs/TO_MEASURE.md).
SCRIPT_ROOM_DEAD :: 3

// ai_ground_long_dead: the food house's game or fish has been out of view for
// SCRIPT_ROOM_DEAD ground-memories.
ai_ground_long_dead :: proc(a: ^Script_Ai, view: ^Player_View, workplace: int) -> bool {
	for g in a.ground {
		if g.workplace == workplace { return view.seconds - g.seen > f64(SCRIPT_ROOM_DEAD * a.sn[.Ground_Memory]) }
	}
	return false
}

// ai_hunts: the row's trade hunts game (a huntsman's house).
ai_hunts :: proc(row: ^Player_Menu_House) -> bool {
	resource, has := ai_food_resource(row).?
	return has && resource == .Game
}

// ai_tent_row: the build window's huntsman's house; nil without one.
ai_tent_row :: proc(view: ^Player_View) -> ^Player_Menu_House {
	for &row in view.menu { if row.kind == .Workshop && ai_hunts(&row) { return &row } }
	return nil
}

// ai_hunting_live: he hunts somewhere, or soon will: a huntsman's site that
// has its pelts, or a huntsman's house whose game has not been out of view
// for long. A site still owed its pelts is not hunting yet: counted, it
// turned the brake off while the pelt workshops took the pelts it waited
// for, and it never got them.
ai_hunting_live :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	for &s in view.sites {
		if ai_hunts(ai_menu_row(view, s.house)) && !ai_site_owes_pelts(&s) { return true }
	}
	for &h in view.houses {
		if ai_hunts(ai_menu_row(view, h.house)) && !ai_ground_long_dead(a, view, h.workplace) { return true }
	}
	return false
}

// ai_pelts_spare: the pelts his builders could fetch (ai_material_held, as
// ai_affordable counts them) less what his sites still owe.
ai_pelts_spare :: proc(view: ^Player_View) -> int {
	slot := ai_good_slot(GOOD_PELT)
	return slot >= 0 ? ai_slot_spare(view, slot) : ai_material_held(view, GOOD_PELT)
}

// ai_site_owes_pelts: pelts are still to be brought to the site.
ai_site_owes_pelts :: proc(s: ^Player_Site_View) -> bool {
	slot := ai_good_slot(GOOD_PELT)
	return slot >= 0 && s.needed[slot] - s.delivered[slot] - s.used[slot] > 0
}

// ai_row_pelts: the pelts the row's site takes.
ai_row_pelts :: proc(row: ^Player_Menu_House) -> int {
	slot := ai_good_slot(GOOD_PELT)
	return slot >= 0 ? row.needed[slot] : 0
}

// SCRIPT_PELT_REACH: how far, by the walk from his first store's door, he
// looks for game to put a huntsman's house by when he hunts nowhere.
// Guessed (docs/TO_MEASURE.md).
SCRIPT_PELT_REACH :: 80

// SCRIPT_PELT_HERD: how many huntable animals within SCRIPT_GAME_RANGE of
// one make a herd worth a huntsman's house. SCRIPT_PELT_BUFFER: how many
// pelts beyond a tent's cost he stops sending men into pelt workshops at
// while he hunts nowhere. Guessed (docs/TO_MEASURE.md).
SCRIPT_PELT_HERD :: 3
SCRIPT_PELT_BUFFER :: 4

// ai_pelt_target: the huntable animal nearest his first store's door by the
// walk, within SCRIPT_PELT_REACH, among those with SCRIPT_PELT_HERD animals
// within SCRIPT_GAME_RANGE of them (itself counted); else the one with the
// most such, nearest first; false for none. A lone animal walks off while
// the tent is built [O: verification autoplays, f_005: tents put by one
// animal saw no game once finished].
ai_pelt_target :: proc(a: ^Script_Ai, view: ^Player_View) -> (target: [2]int, ok: bool) {
	home := ai_house(view, ai_first_store(view))
	if home == nil { return }
	door := ai_house_door(view, home)
	steps, width := ai_walk_from(a, view, door[0], door[1])
	if width <= 0 { return }
	spots := make([dynamic][2]int, context.temp_allocator)
	player_view_game_spots(view, &spots)
	best_walk, best_herd := max(int), 0
	for p in spots {
		i := p[1] * width + p[0]
		if p[0] < 0 || p[1] < 0 || p[0] >= width || i >= len(steps) || steps[i] < 0 { continue }
		walk := int(steps[i])
		if walk > SCRIPT_PELT_REACH { continue }
		herd := 0
		for q in spots { if cell_steps(p[0], p[1], q[0], q[1]) <= SCRIPT_GAME_RANGE { herd += 1 } }
		herd = min(herd, SCRIPT_PELT_HERD)
		if herd > best_herd || (herd == best_herd && walk < best_walk) { best_walk, best_herd, target, ok = walk, herd, p, true }
	}
	return
}

// ai_pelt_hold: he keeps his last pelts for a huntsman's house. Every house
// costs a pelt and only hunting brings pelts in, so with nobody hunting the
// last pelts spent on anything else stop all building for good [O: autoplay
// f_001/f_005/f_010 seeds 1-3, 300 min: 20 of 36 players ended with no pelt,
// their tents' game gone, no tent affordable, while the herds stood full].
// He holds them while he hunts nowhere, his spare pelts are no more than a
// tent costs, the tent row is not waiting out a failed search, a man could
// work the tent, and game grazes within SCRIPT_PELT_REACH of his store; else
// he spends them as before. Worked out once per view time, with the brake
// (ai_pelt_brake).
ai_pelt_hold :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	ai_pelt_levels(a, view)
	return a.pelt_hold
}

// ai_pelt_brake: as ai_pelt_hold, but already while his spare pelts are no
// more than a tent's cost and SCRIPT_PELT_BUFFER: no man goes into a pelt
// workshop then. Holding only the last pelt came too late: the workshops had
// drawn the rest into their input rows, where no builder takes them [O:
// verification autoplays, f_005: the Pelt_Reserve refusals stayed 0 until
// the pelts were gone].
ai_pelt_brake :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	ai_pelt_levels(a, view)
	return a.pelt_brake
}

@(private = "file")
ai_pelt_levels :: proc(a: ^Script_Ai, view: ^Player_View) {
	if a.pelt_hold_at == view.seconds && view.seconds > 0 { return }
	a.pelt_hold_at = view.seconds
	was := a.pelt_brake
	a.pelt_hold, a.pelt_brake = false, false
	defer if a.pelt_brake && !was { a.pelt_brake_since = view.seconds }
	row := ai_tent_row(view)
	if row == nil { return }
	cost := ai_row_pelts(row)
	spare := ai_pelts_spare(view)
	if cost <= 0 || spare > cost + SCRIPT_PELT_BUFFER || ai_retrying(a, view, row.house) || ai_hunting_live(a, view) { return }
	// Only for a tent he could staff [O: verification autoplays, f_001
	// player 1, a garrison with no civilians, held back 1200 rows for a tent
	// nobody could work].
	if !(ai_can_staff(a, view, row) || ai_detachable_for(a, view, row.jobs)) { return }
	if _, ok := ai_pelt_target(a, view); !ok { return }
	a.pelt_brake = true
	// Not while his own huntsman's site waits: its pelts are kept already
	// (ai_pelts_spare takes them off), and no second tent may go up beside
	// it (ai_food_room), so holding more froze every house for nothing.
	site := false
	for &s in view.sites { if ai_hunts(ai_menu_row(view, s.house)) { site = true } }
	a.pelt_hold = !site && spare <= cost
}

// ai_pelt_settled: the brake has been on for a ground-memory: the hunting it
// waits for is not a glimpse of game coming and going [O: verification
// autoplays, f_001 seed 2: a tent's ground flickered at the long-dead line
// every 10 minutes, and each flicker sent the bowmaker out and back].
ai_pelt_settled :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	ai_pelt_levels(a, view)
	return a.pelt_brake && view.seconds - a.pelt_brake_since >= f64(a.sn[.Ground_Memory])
}

// ai_pelt_reserve_blocks: placing the row would spend pelts kept for a
// huntsman's house (ai_pelt_hold).
ai_pelt_reserve_blocks :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	return !ai_hunts(row) && ai_row_pelts(row) > 0 && ai_pelt_hold(a, view)
}

// ai_row_payable: ai_place would pay for the row's site (ai_may_pay) and not
// hold it back for a reserved spot of the row (ai_planned) or the pelts kept
// for a huntsman's house (ai_pelt_reserve_blocks; a first store is exempt).
// The rules that pick one row to place test this, not ai_affordable alone:
// a row ai_place refuses would leave the pass placing nothing while another
// row could have gone up.
ai_row_payable :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if !ai_may_pay(a, view, row) || ai_planned(a, view, row.house) { return false }
	return ai_storeless_store(view, row) || !ai_pelt_reserve_blocks(a, view, row)
}

// ai_pelt_user_held: the house is a workshop making no food that takes pelts
// in, and the brake is on (ai_pelt_brake): no man is sent into it meanwhile
// (ai_send refuses, so every mover keeps it).
// With no pelt left that a builder could fetch, a workshop holding pelts in
// its input row goes on using them: holding it back keeps nothing for the
// tent.
ai_pelt_user_held :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	if h.kind != .Workshop || GOOD_PELT not_in h.stock.incoming || ai_makes_food(h) || !ai_pelt_brake(a, view) { return false }
	return !(ai_material_held(view, GOOD_PELT) <= 0 && stock_units(&h.stock, GOOD_PELT) > 0)
}

// ai_pelt_release: while the brake is on (ai_pelt_brake), one man of a pelt
// workshop goes, the worker first, then the carrier, one a pass: refusing
// only new men left the staffed ones fetching the last pelts into their
// input rows. They come back through the staffing once the brake is off.
//
// While his huntsman's site waits for its pelts they go at once, without the
// settling wait: the site is no glimpse of game, and the wait let the
// shoemaker's carrier take the pelt the site was placed on [O: autoplay
// f_005 seed 1, Vikings, minutes 146-151; research/ai/pelt_salvage.md].
ai_pelt_release :: proc(a: ^Script_Ai, view: ^Player_View) {
	if !ai_pelt_settled(a, view) && !(ai_pelt_brake(a, view) && ai_tent_site_owes(view)) { return }
	for &h in view.houses {
		if !ai_pelt_user_held(a, view, &h) { continue }
		for slot in ([]Workplace_Slot{.Worker, .Carrier}) {
			for &s in view.settlers {
				if s.workplace != h.workplace || s.slot != slot || ai_named(a, s.settler) { continue }
				append(&a.orders, Command_Detach_Workplace{settler = s.settler})
				a.pelt_released += 1
				return
			}
		}
	}
}

// supply-pelts: while he hunts nowhere (ai_hunting_live), a huntsman's house
// by the huntable animal nearest his store (ai_pelt_target), if he can pay
// for it and staff it. Hunting is his only source of pelts, and every house
// costs one; build-food puts up food houses only while food is wanted and
// round his stores, where the game is gone [O: autoplay f_005 seed 2, minute
// 120: every tribe's tent dead, 12-35 animals 41-80 steps from the store].
ai_supply_pelts :: proc(a: ^Script_Ai, view: ^Player_View) {
	ai_pelt_release(a, view)
	ai_pelt_salvage(a, view)
	row := ai_tent_row(view)
	if row == nil || ai_hunting_live(a, view) || ai_retrying(a, view, row.house) { return }
	// One tent at a time: a site still waiting for its pelt is coming.
	for &s in view.sites { if ai_hunts(ai_menu_row(view, s.house)) { return } }
	if !(ai_can_staff(a, view, row) || ai_detachable_for(a, view, row.jobs)) { return }
	target, ok := ai_pelt_target(a, view)
	if !ok { return }
	if ai_place(a, view, row, true, target) { a.pelt_sites += 1 }
}

// ai_tent_site_owes: a huntsman's site of his still waits for pelts.
ai_tent_site_owes :: proc(view: ^Player_View) -> bool {
	for &s in view.sites {
		if ai_hunts(ai_menu_row(view, s.house)) && ai_site_owes_pelts(&s) { return true }
	}
	return false
}

// SCRIPT_SALVAGE_WAIT: seconds after a house is torn down for its pelt before
// another may be, while the order takes effect and the refund is laid.
// SCRIPT_SALVAGE_REACH: how far from that house's anchor, in cell steps, its
// refund is looked for (the refund lies within refund_reach, 10). Guessed
// (docs/TO_MEASURE.md).
SCRIPT_SALVAGE_WAIT :: 60
SCRIPT_SALVAGE_REACH :: 12

// SCRIPT_SALVAGE_NEAR: how far, in cell steps, the door of a house torn down
// for a tent's pelt may be from the site's door: the site's builders pick up
// a good no house holds where it lies within pickup_cells (50) of the site,
// and the refund lies within refund_reach (10) of the house [O: autoplay
// f_005 seed 1, before the store carriers took a site's lacking material
// first: three residence tents' pelts lay 30 minutes uncollected 55-60 cells
// from the tent site; the fourth, 48 away, was fetched by its builder]. Letting
// a house within the store carriers' reach go as well, now that they take such
// a pelt first, helped in no measured game and once tore down two houses a
// minute apart [O: research/ai/pelt_salvage.md]. SCRIPT_SALVAGE_PATIENCE:
// seconds a refund lying uncollected holds the next salvage back. Guessed
// (docs/TO_MEASURE.md).
SCRIPT_SALVAGE_NEAR :: 40
SCRIPT_SALVAGE_PATIENCE :: 600

// ai_pelt_salvage_house: the house he would tear down for its pelt refund
// (half each of its building materials, rounded up, so one pelt from a house
// that cost one) when nothing else can bring a pelt; nil for none. Only a
// house whose row the build window offers and costs pelts; never a store, a
// barracks, a school, a defended house, a huntsman's house, a kept workshop, or one holding pelts
// or a whole product. The least useful first [O: the user chose salvaging a
// working house]:
//   0. a spare (another of its type stands) empty house that is neither
//      dwelling nor workshop (a well);
//   1. a dwelling with nobody living in it;
//   2. a workshop with no man in it;
//   3. any other house of a type of which another stands,
// fewest people first. The only house of its type that is in use is never
// taken, nor one whose door is farther than SCRIPT_SALVAGE_NEAR from `near`
// (the tent site's door, or where its site is searched for).
ai_pelt_salvage_house :: proc(a: ^Script_Ai, view: ^Player_View, near: [2]int) -> ^Player_House_View {
	best: ^Player_House_View
	best_rank, best_people := max(int), max(int)
	for &h in view.houses {
		row := ai_menu_row(view, h.house)
		if row == nil || ai_row_pelts(row) <= 0 || ai_hunts(row) { continue }
		d := ai_house_door(view, &h)
		if cell_steps(d[0], d[1], near[0], near[1]) > SCRIPT_SALVAGE_NEAR { continue }
		if h.kind == .Storage || h.kind == .Barracks || h.kind == .School || h.stations { continue }
		if ai_kept(a, &h) || stock_units(&h.stock, GOOD_PELT) > 0 || ai_holds_goods(view, &h) { continue }
		others := 0
		for &o in view.houses { if o.house == h.house && o.workplace != h.workplace { others += 1 } }
		people := h.workers + h.carriers + h.residents
		rank := -1
		switch {
		case h.kind != .Dwelling && h.kind != .Workshop && people == 0 && others > 0: rank = 0
		case h.kind == .Dwelling && h.residents == 0: rank = 1
		case h.kind == .Workshop && people == 0: rank = 2
		case others > 0: rank = 3
		}
		if rank < 0 { continue }
		if rank < best_rank || (rank == best_rank && people < best_people) { best, best_rank, best_people = &h, rank, people }
	}
	return best
}

// ai_pelt_salvage_due: his huntsman's site waits for pelts that nothing he
// holds can pay (ai_pelts_spare below 0), and no pelt is on its way: none
// carried by his people, none lying by the last house he tore down for one,
// which went at least SCRIPT_SALVAGE_WAIT ago.
ai_pelt_salvage_due :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	if !ai_tent_site_owes(view) || ai_pelts_spare(view) >= 0 { return false }
	for &s in view.settlers { if s.carry == GOOD_PELT { return false } }
	if a.pelt_salvaged > 0 {
		if view.seconds - a.pelt_salvage_at < SCRIPT_SALVAGE_WAIT { return false }
		spot := a.pelt_salvage_spot
		if view.seconds - a.pelt_salvage_at < SCRIPT_SALVAGE_PATIENCE && player_view_goods_lying(view, GOOD_PELT, spot[0], spot[1], SCRIPT_SALVAGE_REACH) > 0 { return false }
	}
	return true
}

// salvage-pelts (within supply-pelts): his huntsman's site waits for a pelt
// nothing can bring (ai_pelt_salvage_due), so a house is torn down for its
// refund (ai_pelt_salvage_house), near enough the site that its builders pick
// the pelt up where it lies. Not where a pelt has no pile element: its refund
// would be lost. Every house costs a pelt and only hunting brings pelts in, so
// without this a tent site that lost its pelt froze every pelt-costing house
// for good [O: autoplay f_005 seed 1, the Vikings' tent site at 207,206 stood
// at 24/32 from minute 159 on, with no pelt held; the same in the user's game;
// research/ai/pelt_salvage.md].
ai_pelt_salvage :: proc(a: ^Script_Ai, view: ^Player_View) {
	if !ai_pelt_salvage_due(a, view) || !player_view_good_piles(view, GOOD_PELT) { return }
	h: ^Player_House_View
	for &s in view.sites {
		if !ai_hunts(ai_menu_row(view, s.house)) || !ai_site_owes_pelts(&s) { continue }
		dx, dy := player_view_site_door(view, s.house, s.x, s.y)
		if h = ai_pelt_salvage_house(a, view, {dx, dy}); h != nil { break }
	}
	if h == nil { return }
	append(&a.orders, Command_Demolish{workplace = h.workplace})
	a.pelt_salvage_at = view.seconds
	a.pelt_salvage_spot = {h.x, h.y}
	a.pelt_salvaged += 1
}

// ai_pelt_salvage_site: the row is the huntsman's house, he has no site of
// it, holds its other materials but not its pelts, a pelt refund can lie on
// the ground and a house near `at`, where the site is searched for, could be
// torn down for it (ai_pelt_salvage_house): its site is placed unpaid, and
// salvage-pelts pays its pelt. Only with a search centre (supply-pelts' herd).
ai_pelt_salvage_site :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, at: Maybe([2]int)) -> bool {
	centre, has := at.?
	if !has || !ai_hunts(row) || !player_view_good_piles(view, GOOD_PELT) { return false }
	for &s in view.sites { if ai_hunts(ai_menu_row(view, s.house)) { return false } }
	unpelted := row^
	if slot := ai_good_slot(GOOD_PELT); slot >= 0 { unpelted.needed[slot] = 0 }
	return ai_affordable(view, &unpelted) && ai_pelt_salvage_house(a, view, centre) != nil
}

ai_may_place :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	if len(view.menu) == 0 || a.sites_this_turn >= a.sn[.Sites_Per_Turn] { return false }
	return ai_site_count(a, view) < a.sn[.Max_Sites]
}

// ai_site_count: his sites, with those ordered this turn.
ai_site_count :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := len(view.sites)
	for order in a.orders { if _, ok := order.(Command_Place_Site); ok { n += 1 } }
	return n
}

// SCRIPT_MAX_PLANS: spots reserved at once. A reservation takes no builder or
// material, so it has its own cap: counted among the sites it held the
// Mayans' bakery back 10 minutes [O: autoplay f_005 seed 1]. Policy.
SCRIPT_MAX_PLANS :: 2

// ai_may_plan: fewer than SCRIPT_MAX_PLANS spots reserved, with this turn's.
ai_may_plan :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	n := len(player_view_clearings(view))
	for order in a.orders { if _, ok := order.(Command_Plan_Site); ok { n += 1 } }
	return n < SCRIPT_MAX_PLANS
}

// ai_clearing_off: the row's last reservation was given up lately, so it
// searches without counting the trees as gone until then (the same search
// would only find the same spot again). Lapsed entries are dropped, as in
// ai_retrying.
ai_clearing_off :: proc(a: ^Script_Ai, view: ^Player_View, house: int) -> bool {
	for i := len(a.no_clear) - 1; i >= 0; i -= 1 {
		if a.no_clear[i].until <= view.seconds { ordered_remove(&a.no_clear, i); continue }
		if a.no_clear[i].house == house { return true }
	}
	return false
}

// ai_room_row: a house whose search counts the trees as gone and reserves a
// spot they block (ai_tend_plans) [O: the user]: one that needs only room (a
// workshop with inputs, a well, a dwelling, a store, a school, a barracks)
// and a gatherer of stone, clay, ore, gold or berries, whose best spot by its
// good may stand among trees (the Mayans' clay lies past a wood). Not a
// woodcutter (the trees are his work), huntsman, fisher or farm.
ai_room_row :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if row == nil || ai_sows(row) || ai_food_resource(row) != nil { return false }
	good, gathers := player_view_land_good(view, row)
	return !gathers || good != GOOD_WOOD
}

// ai_planned: a spot of the house type is reserved, or is being this turn.
ai_planned :: proc(a: ^Script_Ai, view: ^Player_View, house: int) -> bool {
	for c in player_view_clearings(view) { if c.house == house { return true } }
	for order in a.orders {
		if p, ok := order.(Command_Plan_Site); ok && p.house == house { return true }
	}
	return false
}

// ai_plan_ready: a house reserved at x, y could be placed now: the preview
// takes it with the trees as they stand, and his men can walk to its door from
// his store's (the trees round it felled too).
ai_plan_ready :: proc(a: ^Script_Ai, view: ^Player_View, house, x, y: int) -> bool {
	if player_view_check_place(view, house, x, y) != .None { return false }
	sx, sy, ok := ai_store_door(view)
	if !ok { return true }
	steps, width := ai_walk_from(a, view, sx, sy)
	return steps == nil || ai_site_steps(view, steps, width, house, x, y) >= 0
}

// SCRIPT_PLAN_PATIENCE: seconds a reserved spot waits for its trees before
// it is given up and the row searches again after site-retry. Policy
// (docs/TO_MEASURE.md).
SCRIPT_PLAN_PATIENCE :: 1200

// ai_tend_plans, every second: a reserved spot whose trees are gone becomes
// the site (within sites-per-turn), once he can still pay for it (ai_may_pay:
// the materials held when it was reserved may have gone to other sites); one
// that waited SCRIPT_PLAN_PATIENCE is dropped (the trees not grown yet, no
// woodcutter reaches it, an enemy near).
ai_tend_plans :: proc(a: ^Script_Ai, view: ^Player_View) {
	for c in player_view_clearings(view) {
		row := ai_menu_row(view, c.house)
		// Paid as ai_place pays, the pelts kept for a huntsman's house
		// included: a spot reserved before the hold waits for it.
		paid := row == nil || (ai_may_pay(a, view, row) && (ai_storeless_store(view, row) || !ai_pelt_reserve_blocks(a, view, row)))
		if paid && ai_may_place(a, view) && ai_plan_ready(a, view, c.house, c.x, c.y) {
			append(&a.orders, Command_Place_Site{house = c.house, x = c.x, y = c.y})
			a.sites_this_turn += 1
			continue
		}
		if view.seconds - c.since >= SCRIPT_PLAN_PATIENCE {
			append(&a.orders, Command_Cancel_Plan{x = c.x, y = c.y})
			append(&a.retry, Script_Retry{house = c.house, until = view.seconds + f64(a.sn[.Site_Retry])})
			append(&a.no_clear, Script_Retry{house = c.house, until = view.seconds + SCRIPT_PLAN_PATIENCE})
		}
	}
}

// ai_place puts a site of the row in the near rings (and, with `far`, the
// wider ones after), within the site limits; a failed search is not tried
// again for site-retry seconds (with `retry`; ai_rebuild_salvaged keeps its own wait).
// Without `beyond`, no search past the rings round its doors (ai_search_beyond):
// for a caller that tries several rows, each near first (ai_place_rows);
// without `near`, only that search, for the same caller's second round.
// `at_dries`: a dwelling's workplace `at` runs dry (ai_runs_dry).
ai_place :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, far := false, at: Maybe([2]int) = nil, retry := true, beyond := true, at_dries := false, near := true) -> bool {
	if row == nil { a.refused[.No_Row] += 1; return false }
	if ai_one_only(view, row) { a.refused[.One_Only] += 1; return false }
	if ai_gatherer_live(a, view, row) { a.refused[.Gatherer_Live] += 1; return false }
	if !ai_may_place(a, view) { a.refused[.Site_Limit] += 1; return false }
	if ai_retrying(a, view, row.house) { a.refused[.Retrying] += 1; return false }
	if ai_planned(a, view, row.house) { a.refused[.Planned] += 1; return false }
	storeless := ai_storeless_store(view, row)
	if !ai_may_pay(a, view, row) && !ai_pelt_salvage_site(a, view, row, at) { a.refused[.Unaffordable] += 1; return false }
	if !storeless && ai_pelt_reserve_blocks(a, view, row) { a.refused[.Pelt_Reserve] += 1; return false }
	// Every rule that builds (build-food, build-workshop, build) fills a food
	// house's free places before a second of its row [O: Bone Valley seed 1,
	// build-workshop put a fourth huntsman's tent beside one with 1 man of 3].
	if ai_food_room(a, view, row) { a.refused[.Room_Left] += 1; return false }
	// No sheep left on the map: no shepherd's site to search the rings for.
	if ai_shears(row.jobs) && !player_view_any_sheep(view) {
		if retry { append(&a.retry, Script_Retry{house = row.house, until = view.seconds + f64(a.sn[.Site_Retry])}) }
		a.refused[.No_Site] += 1
		return false
	}
	// Round the door `at` names; else round each of his stores' doors in turn
	// (the first store first), the first that has a site winning; the anchor
	// when the store has no door, or where his people stand when he has no
	// store (ai_centre). A dwelling searches round the workplace `at` names
	// (ai_dwelling_anchor) and round every store's door, and of the sites
	// those searches find, the one with the least walking for its families
	// wins (ai_home_cost) [O: the user: optimise walking distances].
	centres := make([dynamic][2]int, context.temp_allocator)
	stores := make([dynamic][2]int, context.temp_allocator)
	dwelling := row.kind == .Dwelling
	// A workshop also searches round its chain partners' doors first, and of
	// the sites round every centre takes the one nearest its partners
	// (ai_chain_cost), not the first one found.
	partners := make([dynamic][dynamic][2]int, context.temp_allocator)
	p, anchored := at.?
	if anchored { append(&centres, p) } else {
		ai_chain_partners(view, row, &partners)
		for g in partners { for d in g { if !slice.contains(centres[:], d) { append(&centres, d) } } }
	}
	if !anchored || dwelling {
		for &h in view.houses {
			if h.kind != .Storage { continue }
			// An outpost store serves the gatherers only: homes and
			// workshops stay at the base.
			if a.sn[.Outposts] > 0 && ai_is_outpost(view, &h) && !ai_gatherer_row(view, row) { continue }
			door := ai_house_door(view, &h)
			append(&centres, door)
			append(&stores, door)
		}
		if len(centres) == 0 {
			cx, cy, ok := ai_centre(view)
			if !ok { return false }
			append(&centres, [2]int{cx, cy})
		}
	}
	// Off the green land first, round every centre in turn: the first centre
	// is a chain partner's door (a mill searches round its farm), and the
	// search round it fell back to the field's outer band, or to green land
	// just past SCRIPT_FIELD_RANGE, before the store's centre was tried [O: the
	// user saw two mills on the Native Americans' fields, Heirs of Vinland].
	// Only while he has a farm (the green land is then his farming area), and
	// not where green land is scarce (ai_search_from keeps it all there).
	farms := make([dynamic][2]int, context.temp_allocator)
	if !ai_sows(row) { ai_farm_spots(view, &farms) }
	off_first := len(farms) > 0 && !ai_green_scarce(a, view, centres[0][0], centres[0][1])
	// A house that needs only room takes the best spot as if no trees stood
	// there; where they do, it reserves the spot and his woodcutters clear it
	// before the site is placed (ai_tend_plans) [O: the user].
	clear := ai_room_row(view, row) && !ai_clearing_off(a, view, row.house)
	// A dwelling's site in the rings goes by its families' walking
	// (ai_home_walks, ai_home_cost); nil when no door has a walk.
	home, scored := Home_Walks{}, false
	if dwelling { home, scored = ai_home_walks(a, view, row, stores[:], at, at_dries, clear) }
	walks: ^Home_Walks = scored ? &home : nil
	// Last, once no centre's rings had a site, the rings past them out to the
	// whole map round the first centre (ai_search_beyond), the nearest walk
	// first; for a dwelling meant for a workplace, round the first store's
	// door instead.
	beyond_from := anchored && dwelling && len(centres) > 1 ? 1 : 0
	// A dwelling scored by its families' walking takes the site with the least
	// of it from every search, off the green land, in the rings round his
	// doors and past them, not the first search's best: the nearest good
	// housing position (the user, who saw the Mayans put three-family homes
	// by fishers' tents 80 steps from their only store while room lay just
	// past the rings round it). Its first call from ai_place_rows weighs the
	// search past the rings too, so the second has nothing left to search.
	if walks != nil && !near {
		if retry { append(&a.retry, Script_Retry{house = row.house, until = view.seconds + f64(a.sn[.Site_Retry])}) }
		a.refused[.No_Site] += 1
		return false
	}
	home_x, home_y, home_cost, home_pass, home_ci := 0, 0, max(int), 0, 0
	for pass in 0 ..< 3 {
		if pass == 0 && !off_first { continue }
		if pass < 2 && !near { continue }
		if pass == 2 && !beyond && walks == nil { continue }
		hw := walks
		bx, by, best, best_ci := 0, 0, max(int), 0
		for c, ci in centres {
			if pass == 2 && ci != beyond_from { continue }
			x, y: int
			found: bool
			switch pass {
			case 0: x, y, found = ai_search_off_green(a, view, row, c[0], c[1], clear, hw)
			case 1: x, y, found = ai_search_from(a, view, row, c[0], c[1], far, clear, hw)
			case:   x, y, found = ai_search_beyond(a, view, row, c[0], c[1], far, clear, hw, home_cost)
			}
			if !found { continue }
			// With outposts, a gatherer keeps its distance from every tribe's
			// houses, as the far ones do.
			if a.sn[.Outposts] > 0 && ai_gatherer_row(view, row) && ai_near_foreign(view, x, y, ai_site_keep(view, row)) { continue }
			if hw != nil {
				if cost := ai_home_cost(view, hw, row.house, x, y); cost >= 0 && cost < home_cost { home_x, home_y, home_cost, home_pass, home_ci = x, y, cost, pass, ci }
				continue
			}
			if len(partners) > 0 && pass < 2 {
				if cost := ai_chain_cost(view, partners[:], row.house, x, y); cost < best { bx, by, best, best_ci = x, y, cost, ci }
				continue
			}
			if ai_place_at(a, view, row, x, y, clear) {
				append(&a.places, Script_Place_Note{house = row.house, at = {x, y}, pass = pass, centre = ci, from = c})
				return true
			}
		}
		if best < max(int) && ai_place_at(a, view, row, bx, by, clear) {
			append(&a.places, Script_Place_Note{house = row.house, at = {bx, by}, pass = pass, centre = best_ci, from = centres[best_ci]})
			return true
		}
	}
	if home_cost < max(int) && ai_place_at(a, view, row, home_x, home_y, clear) {
		append(&a.places, Script_Place_Note{house = row.house, at = {home_x, home_y}, pass = home_pass, centre = home_ci, from = centres[home_ci]})
		return true
	}
	if retry { append(&a.retry, Script_Retry{house = row.house, until = view.seconds + f64(a.sn[.Site_Retry])}) }
	a.refused[.No_Site] += 1
	return false
}

// ai_place_at orders the row's site at (x, y), or with `clear` reserves the
// spot while its trees are felled (ai_tend_plans); false when no more spots
// may be reserved.
@(private = "file")
ai_place_at :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, x, y: int, clear: bool) -> bool {
	if clear && !ai_plan_ready(a, view, row.house, x, y) {
		if !ai_may_plan(a, view) { return false }
		append(&a.orders, Command_Plan_Site{house = row.house, x = x, y = y})
		a.sites_this_turn += 1
		return true
	}
	append(&a.orders, Command_Place_Site{house = row.house, x = x, y = y})
	a.sites_this_turn += 1
	return true
}

// ai_place_rows places the first of `rows` that takes a site: each row's
// rings round its doors first, and only when none of them has a site there,
// the search past them (ai_search_beyond) row by row, so a smaller dwelling
// near the base beats a larger one far off. The near round sets no retry
// wait; the far round does, as ai_place, and does not search the rings the
// near round found empty again.
ai_place_rows :: proc(a: ^Script_Ai, view: ^Player_View, rows: []^Player_Menu_House, far := false, at: Maybe([2]int) = nil, at_dries := false) -> bool {
	for row in rows { if ai_place(a, view, row, far, at, retry = false, beyond = false, at_dries = at_dries) { return true } }
	for row in rows { if ai_place(a, view, row, far, at, at_dries = at_dries, near = false) { return true } }
	return false
}

// ai_chain_partners fills `groups` with the row's chain partners, one group of
// doors per good: his workshops and sites that make a good the row takes in,
// or take in a good it makes (the farm and the bakery for a mill, the mill and
// the well for a bakery), so the houses of a production chain stand together
// [O: the user]. Stores, homes, schools and barracks are no partners: every
// chain passes through them. Neither is a gatherer's hut (woodcutter, stone
// or clay collector, hunter, fisher, berry collector): it stands by its wood,
// stone or game, out from the base, and its goods go to the stores; only the
// farm and the well, which feed the mill and the bakery, are partners of the
// houses that take nothing in (ai_anchors) [O: the user saw a Native American
// carpenter's workshop put up by a woodcutter's tent at the forest's edge, far
// from the village].
// A row that takes nothing in (a well) also has the workshops that make its
// customers' other goods as partners (the mill, whose flour the bakery takes
// with the well's water), so it stands where its customer should: by the
// mill. Before, a well's only partner was the bakery and a second bakery's
// first site was found by the well, so bakeries and wells crept away from the
// mill one by one [O: the user saw two bakeries and a well far from the mills,
// Heirs of Vinland player 1; research/ai/bread_chain_sites.md].
ai_chain_partners :: proc(view: ^Player_View, row: ^Player_Menu_House, groups: ^[dynamic][dynamic][2]int) {
	clear(groups)
	if !ai_producer_kind(row.kind) { return }
	// Each link: a good, whether the partner makes it (else takes it in), and
	// whether only partners that take goods in count.
	Link :: struct {
		good:      int,
		makes:     bool,
		workshops: bool,
	}
	links := make([dynamic]Link, context.temp_allocator)
	for g in row.incoming { append(&links, Link{good = g, makes = true}) }
	for g in row.outgoing { append(&links, Link{good = g, makes = false}) }
	if row.incoming == {} {
		for &m in view.menu {
			if m.incoming & row.outgoing == {} { continue }
			for g in m.incoming - row.outgoing { append(&links, Link{good = g, makes = true, workshops = true}) }
		}
	}
	for link in links {
		doors := make([dynamic][2]int, context.temp_allocator)
		for &h in view.houses {
			r := ai_menu_row(view, h.house)
			if !ai_producer_kind(h.kind) || !ai_anchors(r) || (link.workshops && h.stock.incoming == {}) { continue }
			if link.good not_in (link.makes ? h.stock.outgoing : h.stock.incoming) { continue }
			if x, y, ok := player_view_door(view, h.workplace); ok { append(&doors, [2]int{x, y}) }
		}
		for &s in view.sites {
			r := ai_menu_row(view, s.house)
			if r == nil || !ai_producer_kind(r.kind) || !ai_anchors(r) || (link.workshops && r.incoming == {}) { continue }
			if link.good not_in (link.makes ? r.outgoing : r.incoming) { continue }
			if x, y := player_view_site_door(view, s.house, s.x, s.y); x >= 0 && y >= 0 { append(&doors, [2]int{x, y}) }
		}
		if len(doors) > 0 { append(groups, doors) }
	}
}

// ai_chain_cost: how far a site of this type at (x, y) would stand from its
// chain partners (ai_chain_partners): for each group, the cell steps from its
// door to the nearest partner's door, summed.
ai_chain_cost :: proc(view: ^Player_View, groups: [][dynamic][2]int, house, x, y: int) -> int {
	dx, dy := player_view_site_door(view, house, x, y)
	cost := 0
	for g in groups {
		near := max(int)
		for d in g { near = min(near, cell_steps(dx, dy, d[0], d[1])) }
		cost += near
	}
	return cost
}

// ai_anchors: a house of this row draws its chain partners to it
// (ai_chain_partners): a workshop that takes goods in, a farm or a well.
ai_anchors :: proc(row: ^Player_Menu_House) -> bool {
	if row == nil { return false }
	if row.incoming != {} { return true }
	role := ai_bread_role(row)
	return role == .Farm || role == .Well
}

// ai_site_needs: what a row's site must stand by: its animals
// (ai_site_resource), else the land good it gathers (trees for the
// woodcutter, ore for the miner, gold for the gold miner), -1 for none; a
// farm may stand anywhere, as the farmer sows.
ai_site_needs :: proc(view: ^Player_View, row: ^Player_Menu_House) -> (needs: Maybe(Player_Map_Resource), land: int) {
	needs, land = ai_site_resource(row), -1
	if good, gathers := player_view_land_good(view, row); gathers && needs == nil { land = good }
	return
}

// ai_search_off_green is ai_place's first search round one door (cx, cy):
// the near rings, with no cell of the house's outline, nor one next to it, on
// green land. `home` as in ai_find_site.
ai_search_off_green :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, cx, cy: int, clear := false, home: ^Home_Walks = nil) -> (x, y: int, found: bool) {
	needs, land := ai_site_needs(view, row)
	steps, width := ai_walk_from(a, view, cx, cy, clear)
	return ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, needs, ai_site_keep(view, row), land, steps, width, off_green = true, clear_trees = clear, home = home)
}

// ai_search_from is ai_place's search round one door (cx, cy). With `clear`,
// as if the trees and logs were gone (ai_room_row). `home` as in
// ai_find_site.
ai_search_from :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, cx, cy: int, far: bool, clear := false, home: ^Home_Walks = nil) -> (x, y: int, found: bool) {
	// A house that gathers from the land goes where its good lies, in the
	// wider rings too (ai_site_needs).
	needs, land := ai_site_needs(view, row)
	// By the walk there, not the straight line: never where nobody can walk
	// (across water, inside a forest), nor the long way round a mountain.
	steps, width := ai_walk_from(a, view, cx, cy, clear)
	// Off the enemy: every site keeps its distance from hostile houses and
	// soldiers, a gatherer's counting how far its men walk out.
	keep := ai_site_keep(view, row)
	far_keep := max(keep, SCRIPT_HOSTILE_KEEP)
	// Off the farms' green land, which the farmers sow (a farm itself may
	// stand on it).
	farms := make([dynamic][2]int, context.temp_allocator)
	if !ai_sows(row) { ai_farm_spots(view, &farms) }
	// Where green land is scarce, every patch of it is kept for farms, near and
	// far, before the rules below allow any.
	// Other houses also keep their anchors SCRIPT_GREEN_KEEP off it, leaving
	// the ground beside it to the farms. A farm there stands just off the
	// green land with SCRIPT_FARM_GREEN of it within its fields' reach, or is
	// not built: on the plain ground (mud, snow) round it nothing grows [O:
	// the user saw the Inuit put their farm on the mud by a lake, beside a few
	// fertile cells of its shore].
	if ai_green_scarce(a, view, cx, cy) {
		if !ai_sows(row) {
			x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, needs, keep, land, steps, width, farms[:], off_green = true, keep_green = a.green_spots[:], clear_trees = clear, home = home)
			if !found && (far || land >= 0) { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_REACH + 1, SCRIPT_FAR_REACH, needs, far_keep, land, steps, width, farms[:], off_green = true, keep_green = a.green_spots[:], clear_trees = clear, home = home) }
		} else {
			need := min(SCRIPT_FARM_GREEN, len(a.green_spots))
			if need > 0 {
				x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, nil, keep, -1, steps, width, off_green = true, near_green = a.green_spots[:], near_count = need, home = home)
				if !found { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_REACH + 1, SCRIPT_FAR_REACH, nil, far_keep, -1, steps, width, off_green = true, near_green = a.green_spots[:], near_count = need, home = home) }
			}
			// No farm without green land in reach: none of the plain searches below.
			return x, y, found
		}
	}
	if !found { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, needs, keep, land, steps, width, farms[:], clear_trees = clear, home = home) }
	// Beyond the core round the farm doors the green land is a preference: a
	// near site there beats a far one (a base ringed by green land would
	// otherwise stop growing). The core stays free [O: the user saw a mill
	// built in front of a farm].
	if !found && len(farms) > 0 { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, needs, keep, land, steps, width, farms[:], SCRIPT_FIELD_CORE, clear_trees = clear, home = home) }
	if !found && (far || land >= 0) { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_REACH + 1, SCRIPT_FAR_REACH, needs, far_keep, land, steps, width, farms[:], clear_trees = clear, home = home) }
	// No grain in reach: a farm takes a plain near site, as the farmer sows.
	// Any other gatherer (berries, wood, stone, ore) is not built without its
	// resource; the row waits site-retry seconds.
	if !found && land >= 0 && ai_sows(row) { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, nil, keep, -1, steps, width, home = home) }
	// Its good lies only farther off (clay in the hills round the Mayans on
	// Heirs of Vinland, 21 steps from every free site): a near site with the
	// good within SCRIPT_LAND_RANGE_FAR, still inside the gatherer's own reach,
	// rather than none [O: autoplay f_005 seed 1, their clay-worker's tent
	// failed every search for 180 minutes, so they never built a mill].
	if !found && land >= 0 && !ai_sows(row) { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_SITE_REACH, needs, keep, land, steps, width, farms[:], land_range = SCRIPT_LAND_RANGE_FAR, clear_trees = clear, home = home) }
	// A building material nothing of his makes, of which fewer than
	// SCRIPT_LAND_ENOUGH placements lie together: a site by the few there are,
	// in the wider rings too, rather than none [O: the user saw clay rocks
	// inside the Mayans' base on Bone Valley; their only clay within 80 cells
	// is 2 rocks 41-50 cells from their store, so the clay worker's tent never
	// found a site and they never had a mill; autoplay f_010 seed 1 and a
	// probe, research/ai/mayan_unpaid_mill.md].
	if !found && land >= 0 && !ai_sows(row) && ai_material_unmade(view, land) {
		x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_NEAR, SCRIPT_FAR_REACH, needs, far_keep, land, steps, width, farms[:], land_range = SCRIPT_LAND_RANGE_FAR, clear_trees = clear, land_need = 1, home = home)
	}
	return x, y, found
}

// ai_search_beyond is ai_place's last search round one door (cx, cy), when
// no ring round any of his doors had a site: the rings past those
// ai_search_from looked at (past SCRIPT_FAR_REACH for a gatherer or a
// build-far row, else past SCRIPT_SITE_REACH) out to the farthest any site
// can lie (ai_people_reach), so his settlement grows into free land however
// far off it lies. The nearest such site wins, by the walk to its door as in every ring
// search, keeping SCRIPT_HOSTILE_KEEP off hostile houses and soldiers, off
// his farms' fields, and, for a gatherer, by its good [O: the user: "the
// bots do not expand into free land"; asked whether to found stores at the
// edge or turn outposts on, the user said "remove the limit"]. A dwelling's
// site goes by its families' walking (`home`, ai_home_cost) and must score
// below `limit`, the best the rings round his doors found.
ai_search_beyond :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, cx, cy: int, far: bool, clear := false, home: ^Home_Walks = nil, limit := max(int)) -> (x, y: int, found: bool) {
	needs, land := ai_site_needs(view, row)
	sows := ai_sows(row)
	reach := ai_people_reach(view, cx, cy)
	from := far || land >= 0 ? SCRIPT_FAR_REACH + 1 : SCRIPT_SITE_REACH + 1
	if reach <= SCRIPT_SITE_REACH { return }
	steps, width := ai_walk_from(a, view, cx, cy, clear)
	keep := max(ai_site_keep(view, row), SCRIPT_HOSTILE_KEEP)
	farms := make([dynamic][2]int, context.temp_allocator)
	if !sows { ai_farm_spots(view, &farms) }
	// Where green land is scarce, as in ai_search_from: a farm still needs
	// some beside it; any other house keeps off it first, then takes plain
	// ground.
	if ai_green_scarce(a, view, cx, cy) {
		if sows {
			need := min(SCRIPT_FARM_GREEN, len(a.green_spots))
			if need == 0 { return }
			return ai_find_site(view, row, cx, cy, SCRIPT_FAR_REACH + 1, reach, nil, keep, -1, steps, width, off_green = true, near_green = a.green_spots[:], near_count = need)
		}
		if from <= reach { x, y, found = ai_find_site(view, row, cx, cy, from, reach, needs, keep, land, steps, width, farms[:], off_green = true, keep_green = a.green_spots[:], clear_trees = clear, home = home, limit = limit) }
	}
	if !found && from <= reach { x, y, found = ai_find_site(view, row, cx, cy, from, reach, needs, keep, land, steps, width, farms[:], clear_trees = clear, home = home, limit = limit) }
	// The fallbacks ai_search_from tries in its near rings only: a farm on
	// plain ground, as the farmer sows; a gatherer with its good within
	// SCRIPT_LAND_RANGE_FAR.
	if !found && land >= 0 && sows { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_REACH + 1, reach, nil, keep, -1, steps, width) }
	if !found && land >= 0 && !sows { x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_SITE_REACH + 1, reach, needs, keep, land, steps, width, farms[:], land_range = SCRIPT_LAND_RANGE_FAR, clear_trees = clear) }
	// A building material nothing of his makes, by the few placements there
	// are (ai_search_from's last rule, which stops at SCRIPT_FAR_REACH).
	if !found && land >= 0 && !sows && ai_material_unmade(view, land) {
		x, y, found = ai_find_site(view, row, cx, cy, SCRIPT_FAR_REACH + 1, reach, needs, keep, land, steps, width, farms[:], land_range = SCRIPT_LAND_RANGE_FAR, clear_trees = clear, land_need = 1)
	}
	return x, y, found
}

// ai_map_reach: the rings round any cell that take in the whole map.
ai_map_reach :: proc(view: ^Player_View) -> int {
	width, height := player_view_map_size(view)
	return max(width, height, SCRIPT_FAR_REACH)
}

// ai_people_reach: the rings round (cx, cy) past which no site of his can
// lie (player_view_people_reach: his farthest person's ring plus the
// vicinity a site needs); the whole map at most.
ai_people_reach :: proc(view: ^Player_View, cx, cy: int) -> int {
	reach, ok := player_view_people_reach(view, cx, cy)
	if !ok { return ai_map_reach(view) }
	return min(reach, ai_map_reach(view))
}

// ai_material_unmade: the good is a building material other than wood (stone,
// clay), and no house of his but a store, and no site of his, puts it out.
ai_material_unmade :: proc(view: ^Player_View, good: int) -> bool {
	if good == GOOD_WOOD { return false }
	material := false
	for g in CONSTRUCTION_SLOT_GOODS { if g == good { material = true } }
	if !material { return false }
	for &h in view.houses { if !h.stock.storage && good in h.stock.outgoing { return false } }
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && good in row.outgoing { return false }
	}
	return true
}

// ai_sows: the row employs a farmer, who sows where no grain stands.
ai_sows :: proc(row: ^Player_Menu_House) -> bool {
	return row != nil && (job_set_has(row.jobs, 58) || job_set_has(row.jobs, 15))
}

// ai_next_path_row is build-path's row for a goal: the goal itself when the
// build window offers it and it can be afforded, supplied and staffed; when
// the window does not offer it and his tribe lacks the master the chart says
// opens it, a menu workshop that employs that master's trade (its trainee
// earns the certificate there), unless he has one; else nil.
ai_next_path_row :: proc(a: ^Script_Ai, view: ^Player_View, goal: string) -> ^Player_Menu_House {
	if ai_count_name(view, goal) > 0 { return nil }
	if r := ai_menu_named(view, goal); r != nil {
		if ai_retrying(a, view, r.house) { a.path_refused[.Retrying] += 1; return nil }
		if !ai_may_pay(a, view, r) { a.path_refused[.Unaffordable] += 1; return nil }
		if ai_planned(a, view, r.house) { a.path_refused[.Planned] += 1; return nil }
		if !ai_storeless_store(view, r) && ai_pelt_reserve_blocks(a, view, r) { a.path_refused[.Pelt_Reserve] += 1; return nil }
		if !ai_supplied(view, r) { a.path_refused[.Unsupplied] += 1; return nil }
		if !ai_can_staff(a, view, r) { a.path_refused[.Unstaffed] += 1; return nil }
		return r
	}
	master := ai_unlock_job(view, goal)
	if master < 0 || job_set_has(view.mastered, master) { return nil }
	for &h in view.houses { if job_set_has(h.jobs, master) { return nil } }
	for &s in view.sites {
		if r := ai_menu_row(view, s.house); r != nil && job_set_has(r.jobs, master) { return nil }
	}
	for &r in view.menu {
		if ai_producer_kind(r.kind) && job_set_has(r.jobs, master) { return &r }
	}
	return nil
}

// ai_idle_without_place: free men (not builders) no open place could take (a
// house whose good is gone has none, ai_land_dead).
ai_idle_without_place :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	n := 0
	for &s in view.settlers {
		if !ai_free(&s) || ai_is_builder(&s) { continue }
		open := false
		for &h in view.houses {
			if h.kind != .Workshop || h.workers >= h.places || ai_land_dead(a, view, h.workplace) { continue }
			if job, _ := ai_trade_for(&s, h.jobs); job >= 0 { open = true; break }
		}
		if !open { n += 1 }
	}
	return n
}

// ai_anyone_for: a man could work at a house with these jobs now.
ai_anyone_for :: proc(a: ^Script_Ai, view: ^Player_View, jobs: Job_Set) -> bool {
	for &s in view.settlers {
		if !s.takes_workplace || s.studying { continue }
		if job, _ := ai_trade_for(&s, jobs); job < 0 { continue }
		if ai_free(&s) { return true }
		if s.workplace >= 0 && s.slot != .Builder {
			// A live food house's man counts only where a mover would take
			// him (pioneer, unless keep-food-men is 1) [O: autoplay f_010
			// seed 1, the Vikings' only hunter master kept the shoemaker's and
			// shepherd's houses empty for three hours while 29 men stood free].
			if from := ai_house(view, s.workplace); from != nil && (a.sn[.Keep_Food_Men] == 0 || !ai_makes_food(from) || ai_dead_food(a, view, from)) && ai_may_leave(a, view, from, s.settler) { return true }
		}
	}
	return false
}

// ai_certificate_wanted: a path house that stands empty, or that the window
// offers, which nobody can staff, opened by a master his tribe has; the
// master job, -1 for none.
ai_certificate_wanted :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	for &h in view.houses {
		if h.kind != .Workshop || h.workers > 0 || h.places <= 0 || ai_land_dead(a, view, h.workplace) || !ai_is_path(a, h.name) { continue }
		master := ai_unlock_job(view, h.name)
		if master < 0 || !job_set_has(view.mastered, master) { continue }
		if !ai_anyone_for(a, view, h.jobs) { return master }
	}
	for goal in a.script.path {
		if ai_count_name(view, goal) > 0 { continue }
		row := ai_menu_named(view, goal)
		if row == nil || row.kind != .Workshop { continue }
		master := ai_unlock_job(view, goal)
		if master < 0 || !job_set_has(view.mastered, master) { continue }
		if !ai_anyone_for(a, view, row.jobs) { return master }
	}
	return -1
}

// ai_course_for: the school course that makes a master of `master`.
ai_course_for :: proc(view: ^Player_View, s: ^Player_Settler_View, master: int) -> int {
	for j in 0 ..= MAX_JOB_NUMBER {
		if !job_set_has(s.courses, j) { continue }
		for &r in view.menu { if job_set_has(r.jobs, master) && job_set_has(r.jobs, j) { return j } }
		for &h in view.houses { if job_set_has(h.jobs, master) && job_set_has(h.jobs, j) { return j } }
	}
	return -1
}

// ai_school_needed: an empty workshop whose good is not gone (ai_land_dead)
// employs a trade a free man can study but not take from his list.
ai_school_needed :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	for &h in view.houses {
		if h.kind != .Workshop || h.workers > 0 || h.places <= 0 || ai_land_dead(a, view, h.workplace) { continue }
		for &s in view.settlers {
			if !ai_free(&s) { continue }
			if job, _ := ai_trade_for(&s, h.jobs); job >= 0 { continue }
			for job in 0 ..= MAX_JOB_NUMBER {
				if job_set_has(h.jobs, job) && job_set_has(s.courses, job) { return true }
			}
		}
	}
	return false
}

ai_kit_in_stock :: proc(view: ^Player_View) -> bool {
	if view.goods[GOOD_BEER] > 0 { return true }
	weapon := view.goods[GOOD_BOW] + view.goods[GOOD_SPEAR] + view.goods[GOOD_SWORD]
	armour := view.goods[GOOD_LEATHER_ARMOUR] + view.goods[GOOD_IRON_ARMOUR]
	return weapon > 0 && armour > 0
}

// ai_makes_kit: an own workshop makes beer, a weapon or an armour, or his
// stock holds a kit.
ai_makes_kit :: proc(view: ^Player_View) -> bool {
	kit := Good_Mask{GOOD_BEER, GOOD_BOW, GOOD_SPEAR, GOOD_SWORD, GOOD_LEATHER_ARMOUR, GOOD_IRON_ARMOUR}
	for &h in view.houses { if h.kind == .Workshop && h.stock.outgoing & kit != {} { return true } }
	return ai_kit_in_stock(view)
}

// ai_gold_for_ranks: an own workshop makes gold (or a store holds two) and a
// soldier of his that ai_beer would send in can rise a rank (not a stationed
// one), so the barracks' carrier has gold to fetch.
ai_gold_for_ranks :: proc(view: ^Player_View) -> bool {
	gold := view.goods[GOOD_GOLD] >= BARRACKS_ROWS[.Archer_2].count[0]
	for &h in view.houses { if h.kind == .Workshop && GOOD_GOLD in h.stock.outgoing { gold = true } }
	if !gold { return false }
	for &s in view.settlers {
		if _, ok := ai_promotion(s.job); ok && s.class == .Soldier && s.workplace < 0 { return true }
	}
	return false
}

ai_kit_option :: proc(stock: ^House_Stock) -> (Barracks_Option, bool) {
	for option in ([]Barracks_Option{.Swordsman_1, .Spearman_1, .Archer_1}) {
		row := BARRACKS_ROWS[option]
		ok := true
		for k in 0 ..< 2 {
			if row.good[k] >= 0 && row.count[k] > 0 && stock_units(stock, row.good[k]) < row.count[k] { ok = false }
		}
		if ok { return option, true }
	}
	return .Leave, false
}

ai_homeless_left :: proc(view: ^Player_View) -> bool {
	homeless := 0
	for &s in view.settlers { if s.adult && s.female && !s.has_home { homeless += 1 } }
	if homeless == 0 { return false }
	for &h in view.houses {
		if h.kind == .Dwelling && h.family_capacity > 0 && h.families < h.family_capacity { return false }
	}
	return true
}

// ai_intruder: the hostile soldier nearest (x, y) among those within
// defend-range cells of one of his houses or sites; -1.
ai_intruder :: proc(a: ^Script_Ai, view: ^Player_View, x, y: int) -> int {
	reach := a.sn[.Defend_Range]
	best, best_d := -1, max(int)
	for &o in view.others {
		if !o.hostile || o.class != .Soldier { continue }
		near := false
		for &h in view.houses {
			if ai_cells(h.x, h.y, o.x, o.y) <= reach { near = true; break }
		}
		if !near {
			for &s in view.sites {
				if ai_cells(s.x, s.y, o.x, o.y) <= reach { near = true; break }
			}
		}
		if !near { continue }
		if d := ai_distance(o.x, o.y, x, y); d < best_d { best, best_d = o.settler, d }
	}
	return best
}

// ---------------------------------------------------------------- facts

ai_fact :: proc(a: ^Script_Ai, view: ^Player_View, f: ^Script_Fact) -> bool {
	num :: proc(f: ^Script_Fact, v: int) -> bool { return script_compare(v, f.op, f.value) }
	switch f.kind {
	case .True: return true
	case .False: return false
	case .Not: return !ai_fact(a, view, &f.children[0])
	case .And:
		for &c in f.children { if !ai_fact(a, view, &c) { return false } }
		return true
	case .Or:
		for &c in f.children { if ai_fact(a, view, &c) { return true } }
		return false
	case .Goal: return num(f, a.goals[f.index - 1])
	case .Timer_Triggered:
		t := a.timers[f.index - 1]
		return t.on && view.seconds >= t.at
	case .Sn: return num(f, a.sn[Script_Sn(f.index)])
	case .Tribe: return script_tribe_name(view.tribe) == f.arg
	case .Game_Time: return num(f, int(view.seconds))
	case .Population: return num(f, len(view.settlers))
	case .Men:
		n := 0
		for &s in view.settlers { if s.adult && !s.female && s.class != .Soldier { n += 1 } }
		return num(f, n)
	case .Women:
		n := 0
		for &s in view.settlers { if s.adult && s.female { n += 1 } }
		return num(f, n)
	case .Soldiers:
		n := 0
		for &s in view.settlers { if s.class == .Soldier { n += 1 } }
		return num(f, n)
	case .Children:
		n := 0
		for &s in view.settlers { if !s.adult { n += 1 } }
		return num(f, n)
	case .Idle_Men:
		n := 0
		for &s in view.settlers { if ai_free(&s) && !ai_reserved(a, s.settler) { n += 1 } }
		return num(f, n)
	case .Idle_Without_Place: return num(f, ai_idle_without_place(a, view))
	case .Food: return num(f, view.goods[GOOD_FOOD])
	case .Goods:
		for g, i in SCRIPT_GOOD_NAMES { if g == f.arg { return num(f, view.goods[i]) } }
		return false
	case .Food_Per_Head: return num(f, len(view.settlers) > 0 ? view.goods[GOOD_FOOD] / len(view.settlers) : 0)
	case .Food_Workers: return num(f, ai_food_workers(a, view))
	case .Food_Short: return ai_food_short(a, view)
	case .Food_Healthy: return ai_food_healthy(a, view)
	case .Food_Wanted: return ai_food_wanted(a, view)
	case .Food_Stock_Low: return view.goods[GOOD_FOOD] < a.sn[.Food_Stock_Per_Head] * len(view.settlers) && !ai_food_staffing_open(a, view)
	case .Food_Staffing_Open: return ai_food_staffing_open(a, view)
	case .Food_Covers_Population: return ai_staffed_capacity(a, view) >= len(view.settlers)
	case .Food_Search_Failed:
		for &row in view.menu {
			if GOOD_FOOD in row.outgoing && row.kind == .Workshop && ai_retrying(a, view, row.house) { return true }
		}
		return false
	case .Clearing_Waiting: return len(player_view_clearings(view)) > 0
	case .Birth_Capacity: return ai_feeds_more(a, view)
	case .Births_Ordered: return num(f, ai_births_ordered(view))
	case .House_Count: return num(f, ai_count_name(view, f.arg))
	case .Houses_Built:
		n := 0
		for &h in view.houses { if h.name == f.arg { n += 1 } }
		return num(f, n)
	case .Site_Count: return num(f, len(view.sites))
	case .Dwelling_Count: return num(f, ai_count_kind(view, .Dwelling))
	case .School_Count: return num(f, ai_count_kind(view, .School))
	case .Barracks_Count: return num(f, ai_count_kind(view, .Barracks))
	case .Store_Count: return num(f, ai_count_kind(view, .Storage))
	case .Can_Build:
		row := ai_menu_named(view, f.arg)
		return row != nil && ai_affordable(view, row) && !ai_retrying(a, view, row.house)
	case .Homeless_Left: return ai_homeless_left(view)
	case .School_Needed: return ai_school_needed(a, view)
	case .Certificate_Wanted: return ai_certificate_wanted(a, view) >= 0
	case .Makes_Kit: return ai_makes_kit(view)
	case .Bread_Wanted:
		if len(view.settlers) >= a.sn[.Bread_Population] { return true }
		for &h in view.houses {
			if ai_makes_food(&h) && ai_ground_dead(a, view, h.workplace) { return true }
		}
		return false
	case .Unlock_Lines: return num(f, len(view.unlocks))
	case .Mastered: return f.index >= 0 && f.index <= MAX_JOB_NUMBER && job_set_has(view.mastered, f.index)
	case .Hostile_Near_Home:
		cx, cy, ok := ai_centre(view)
		return ok && ai_intruder(a, view, cx, cy) >= 0
	}
	return false
}

// ---------------------------------------------------------------- actions

ai_action :: proc(a: ^Script_Ai, view: ^Player_View, act: ^Script_Action, rule: int) {
	before := len(a.orders)
	switch act.kind {
	case .Set_Goal: a.goals[act.index - 1] = act.value
	case .Add_Goal: a.goals[act.index - 1] += act.value
	case .Enable_Timer: a.timers[act.index - 1] = {on = true, at = view.seconds + f64(act.value)}
	case .Disable_Timer: a.timers[act.index - 1] = {}
	case .Set_Sn: a.sn[Script_Sn(act.index)] = act.value
	case .Disable_Self: a.disabled[rule] = true
	case .Build: ai_place(a, view, ai_menu_named(view, act.arg))
	case .Build_Far: ai_place(a, view, ai_menu_named(view, act.arg), true)
	case .Build_Food: ai_build_food(a, view)
	case .Scale_Bread: ai_scale_bread(a, view)
	case .Build_Dwelling:
		dwelling_site := false
		for &s in view.sites {
			if row := ai_menu_row(view, s.house); row != nil && row.kind == .Dwelling { dwelling_site = true }
		}
		if !dwelling_site {
			// Meant for an important worker's workplace when one needs a
			// home near it (his walk there counts in its site, less when it
			// runs dry).
			at, dries := ai_dwelling_anchor(view)
			// The largest dwelling he can pay for first (the user's rule);
			// ai_place passes over what he cannot afford.
			ai_place_rows(a, view, ai_dwelling_rows(view), false, at, dries)
		}
	case .Build_School: ai_place_rows(a, view, ai_rows_of_kind(view, .School))
	case .Build_Barracks: ai_place_rows(a, view, ai_rows_of_kind(view, .Barracks), true)
	case .Build_Store: ai_build_store(a, view)
	case .Build_Workshop: ai_build_workshop(a, view)
	case .Build_Path: ai_place(a, view, ai_next_path_row(a, view, act.arg))
	case .Fill_Places: ai_fill_places(a, view)
	case .Release_For_Food: ai_release_for_food(a, view)
	case .Staff_Empty_Food: ai_staff_empty_food(a, view)
	case .Staff_Chain_Carriers: ai_staff_chain_carriers(a, view)
	case .Keep_Staffed: ai_keep_staffed(a, view, act.arg, act.value, rule)
	case .Feed: ai_feed(a, view)
	case .Pioneer: ai_pioneer(a, view)
	case .Enroll_Certificate: ai_enroll_certificate(a, view)
	case .Release_Dead_Ground: ai_release_dead_ground(a, view)
	case .Demolish_Exhausted:
		ai_demolish_exhausted(a, view)
		ai_rebuild_salvaged(a, view)
	case .Quarry: ai_quarry(a, view)
	case .Arm_Recruits: ai_arm_recruits(a, view)
	case .Pursue_Kit: ai_pursue_kit(a, view)
	case .Supply_Pelts: ai_supply_pelts(a, view)
	case .Defend: ai_defend(a, view)
	case .Attack: ai_attack(a, view)
	case .Seek_Spouses: ai_seek_spouses(a, view)
	case .Give_Births: ai_give_births(a, view)
	case .House_Workers: ai_house_workers(a, view)
	case .Court_Workers: ai_court_workers(a, view)
	}
	if len(a.orders) > before { a.acted[act.kind] += 1 }
}

// build-food: a food house of a row is built only when every own house of
// that row with live ground is full [O: the user saw the Mayans on Heirs of
// Vinland build a second huntsman's tent beside their first, which had game
// round it and empty places; on Bone Valley the Native Americans stood four
// huntsman's tents at 1 man of 3]. A free place first takes the man who would
// have staffed the new house: a free man with its trade, else the only kind of
// worker staff-empty-food takes (a workshop's that makes neither food nor
// building material, not kept). Then the food row with the fewest live houses
// that a man can staff, where the map shows its game or fish (the near rings
// only: tents in the wider rings were measured with the earlier brain v3 and
// lost men killed, docs/AI.md). Births count each food worker (ai_staffed_capacity), so a full
// house counts as much as the houses it saves.
@(private = "file")
ai_build_food :: proc(a: ^Script_Ai, view: ^Player_View) {
	fill_first := a.sn[.Feed_Before_Build] != 0
	if fill_first {
		for &h in view.houses {
			if !ai_makes_food(&h) || h.kind != .Workshop { continue }
			if h.workers + ai_queued(a, h.workplace) >= ai_open_places(a, view, &h) { continue }
			best: ^Player_Settler_View
			best_d := max(int)
			for pass in 0 ..< 2 {
				for &s in view.settlers {
					if !s.takes_workplace || s.studying || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
					if pass == 0 && !ai_free(&s) { continue }
					if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
					if pass == 1 {
						if ai_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
						from := ai_house(view, s.workplace)
						if from == nil || from.kind != .Workshop || ai_makes_food(from) || ai_kept(a, from) || ai_makes_material(from) { continue }
					}
					if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = &s, d }
				}
				if best != nil { break }
			}
			if best != nil && ai_send(a, view, best, h.workplace, h.jobs) { return }
		}
	}
	best: ^Player_Menu_House
	best_n := max(int)
	for &row in view.menu {
		// Gatherers only: the bread chain's houses have their own rules [O:
		// Bone Valley, with the tents held back build-food put up three
		// bakeries a player beside one mill].
		if GOOD_FOOD not_in row.outgoing || row.incoming != {} || row.kind != .Workshop || ai_retrying(a, view, row.house) { continue }
		// While he hunts nowhere, supply-pelts puts the huntsman's house by
		// the game; a search round the store failed there and its retry kept
		// supply-pelts off for hours [O: verification autoplays, f_005].
		// Only where supply-pelts has game to go to; else build-food tries
		// round the store as before.
		if ai_hunts(&row) && !ai_hunting_live(a, view) {
			if _, ok := ai_pelt_target(a, view); ok { continue }
		}
		if !ai_row_payable(a, view, &row) || !(ai_can_staff(a, view, &row) || ai_detachable_for(a, view, row.jobs)) { continue }
		if ai_food_room(a, view, &row) { continue }
		n := 0
		for &h in view.houses { if h.house == row.house && !ai_ground_dead(a, view, h.workplace) { n += 1 } }
		for &s in view.sites { if s.house == row.house { n += 1 } }
		if n < best_n { best, best_n = &row, n }
	}
	ai_place(a, view, best)
}

// The bread chain's measuring window, and the share of a window's samples a
// house may lack an input before the input counts as short. Guessed
// (docs/TO_MEASURE.md).
SCRIPT_BREAD_WINDOW :: 120.0
SCRIPT_BREAD_SHORT_PERCENT :: 50
// scale-bread waits this long after placing a chain house, so the new house is
// built, staffed and measured before the next. Guessed (docs/TO_MEASURE.md).
SCRIPT_BREAD_SETTLE :: 360.0

Bread_Role :: enum u8 { None, Farm, Mill, Bakery, Well }

// ai_bread_role: a build window row's place in the bread chain, by its goods:
// the farm grows grain, the mill grinds it to flour, the bakery bakes food
// from flour (and water), the well gives water.
ai_bread_role :: proc(row: ^Player_Menu_House) -> Bread_Role {
	if row == nil || !ai_producer_kind(row.kind) { return .None }
	switch {
	case GOOD_FOOD in row.outgoing && GOOD_FLOUR in row.incoming: return .Bakery
	case GOOD_FLOUR in row.outgoing:                              return .Mill
	case GOOD_GRAIN in row.outgoing && ai_sows(row):              return .Farm
	case GOOD_WATER in row.outgoing && row.incoming == {}:        return .Well
	}
	return .None
}

ai_bread_row :: proc(view: ^Player_View, role: Bread_Role) -> ^Player_Menu_House {
	for &row in view.menu { if ai_bread_role(&row) == role { return &row } }
	return nil
}

// ai_bread_sample, every think: each workshop's input rows while it has a
// worker; at each window's end, which inputs were short and the trend of his
// food, flour and grain stocks.
@(private = "file")
ai_bread_sample :: proc(a: ^Script_Ai, view: ^Player_View) {
	b := &a.bread
	for &h in view.houses {
		if h.stock.incoming == {} { continue }
		entry: ^Script_Bread_House
		for &e in b.houses { if e.workplace == h.workplace { entry = &e } }
		if entry == nil {
			append(&b.houses, Script_Bread_House{workplace = h.workplace})
			entry = &b.houses[len(b.houses) - 1]
		}
		if h.workers > 0 {
			entry.samples += 1
			for good in h.stock.incoming { if h.stock.tenths[good] < 10 { entry.lacked[good] += 1 } }
		}
	}
	if view.seconds - b.window_at < SCRIPT_BREAD_WINDOW { return }
	minutes := (view.seconds - b.window_at) / 60
	first := b.window_at == 0 && b.windows == 0
	b.window_at = view.seconds
	for i := len(b.houses) - 1; i >= 0; i -= 1 {
		e := &b.houses[i]
		h := ai_house(view, e.workplace)
		if h == nil { unordered_remove(&b.houses, i); continue }
		e.short = {}
		if e.samples > 0 {
			for good in 0 ..< GOOD_TYPES {
				if int(e.lacked[good]) * 100 >= SCRIPT_BREAD_SHORT_PERCENT * e.samples { e.short += {good} }
			}
			e.windows += 1
		}
		e.samples, e.lacked = 0, {}
	}
	for good, i in BREAD_STOCK_GOODS {
		now := view.goods[good]
		if !first && minutes > 0 {
			rate := f64(now - b.stock_at[i]) / minutes
			b.trend[i] = b.windows == 0 ? rate : (b.trend[i] + rate) / 2
		}
		b.stock_at[i] = now
	}
	if !first && minutes > 0 { b.windows += 1 }
}

// SCRIPT_BREAD_RUNOUT: a stock counts as running low when, at its trend, it
// would be gone within this many minutes. Guessed (docs/TO_MEASURE.md).
SCRIPT_BREAD_RUNOUT :: 30.0

// ai_bread_falling: his stock of BREAD_STOCK_GOODS[i] falls and would be gone
// within SCRIPT_BREAD_RUNOUT minutes at its trend.
@(private = "file")
ai_bread_falling :: proc(a: ^Script_Ai, view: ^Player_View, i: int) -> bool {
	goods := BREAD_STOCK_GOODS
	t := a.bread.trend[i]
	return t < 0 && f64(view.goods[goods[i]]) < -t * SCRIPT_BREAD_RUNOUT
}

// ai_bread_short: most of his houses of this role lacked the good last window.
@(private = "file")
ai_bread_short :: proc(a: ^Script_Ai, view: ^Player_View, role: Bread_Role, good: int) -> bool {
	n, short := 0, 0
	for &e in a.bread.houses {
		h := ai_house(view, e.workplace)
		if h == nil || ai_bread_role(ai_menu_row(view, h.house)) != role { continue }
		n += 1
		if good in e.short { short += 1 }
	}
	return n > 0 && short * 2 > n
}

// ai_bread_staffable: a man could take the row's trade: free, or working in
// another house of the chain he may climb out of (keep-staffed moves a farmer
// master to the mill, a miller master to the bakery).
@(private = "file")
ai_bread_staffable :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	for &s in view.settlers {
		if !s.takes_workplace || s.studying || ai_reserved(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, row.jobs); job < 0 { continue }
		if ai_free(&s) { return true }
		if s.workplace < 0 || s.slot != .Worker { continue }
		if from := ai_house(view, s.workplace); from != nil && from.house != row.house && ai_bread_role(ai_menu_row(view, from.house)) != .None { return true }
	}
	return false
}

// scale-bread: the bakery is the only food that never runs out, so its chain
// grows with what his tribe eats [O: the user: "The number of buildings should
// be scaled up to match the food consumption of the faction"], read from the
// trend of his total stocks [O: the user: "use the trend in the total stock of
// a grain/flour/food to decide if a new building of a certain type needs to
// be built"]. Food runs low while its stock does not rise: births wait for a
// healthy stock, so the tribe grows only as fast as food allows and a test for
// a falling food stock almost never fired (one bakery a tribe, 25 % less food
// made, f_005 seeds 2-4). Flour and grain run low when the stock falls and
// would be gone within SCRIPT_BREAD_RUNOUT minutes (ai_bread_falling), or
// when it is under one a house and most of the houses taking it lacked it
// last window (a stock held at 0 has no trend). One house a pass, the step
// highest up the chain that runs low: a farm for grain (once every farm has
// its men; with a mill standing), a mill for flour, then, for food, a well
// when most bakeries lack water and he has fewer wells than bakeries, else a
// bakery. Nothing while a chain house stands unstaffed, a chain site or
// reservation stands, or within SCRIPT_BREAD_SETTLE of the last one placed;
// no bakery or mill while one of its kind waits on its input.
@(private = "file")
ai_scale_bread :: proc(a: ^Script_Ai, view: ^Player_View) {
	b := &a.bread
	if b.windows < 2 || b.placed_at > 0 && view.seconds - b.placed_at < SCRIPT_BREAD_SETTLE { return }
	bakeries, wells, mills := 0, 0, 0
	farm_open := false
	for &h in view.houses {
		role := ai_bread_role(ai_menu_row(view, h.house))
		if role == .Well { wells += 1 }
		if role == .None || role == .Well { continue }
		if role == .Bakery { bakeries += 1 }
		if role == .Mill { mills += 1 }
		// Staffing first: an empty chain house waits for its men.
		if h.places > 0 && h.workers == 0 { return }
		if role == .Farm && h.workers < h.places { farm_open = true }
	}
	for &s in view.sites { if ai_bread_role(ai_menu_row(view, s.house)) != .None { return } }
	for c in player_view_clearings(view) { if ai_bread_role(ai_menu_row(view, c.house)) != .None { return } }
	if bakeries == 0 { return }
	// Flour or grain piled in a store or at the mill is fetched too slowly, not
	// made too slowly: the house-row test counts only while his houses hold
	// less than one a house [O: autoplay f_005 seed 1, the Native Americans'
	// four bakeries baked 0.4 food a minute with 40 flour in stock; the
	// Vikings' mill lacked grain with 99 in stock].
	food_low := b.trend[0] <= 0
	flour_low := ai_bread_falling(a, view, 1) || (view.goods[GOOD_FLOUR] < bakeries && ai_bread_short(a, view, .Bakery, GOOD_FLOUR))
	grain_low := mills > 0 && (ai_bread_falling(a, view, 2) || (view.goods[GOOD_GRAIN] < mills && ai_bread_short(a, view, .Mill, GOOD_GRAIN)))
	role: Bread_Role
	switch {
	case grain_low: role = .Farm
	case flour_low: role = .Mill
	case food_low && ai_bread_short(a, view, .Bakery, GOOD_WATER) && wells < bakeries:
		// A well holds no water: the baker or his carrier draws it when he
		// needs it, so the row reads empty most of the time even with water
		// enough [O: autoplay f_005, the Inuit put up four wells by one
		// bakery]. One well a bakery.
		role = .Well
	case food_low: role = .Bakery
	case: return
	}
	// More farmers before another farm: keep-staffed fills its free places.
	if role == .Farm && farm_open { return }
	row := ai_bread_row(view, role)
	// No bakery or mill beside one that waits (ai_copy_waits: still being
	// built, a place open, not yet measured, or short of flour or grain most
	// of last window): it would wait on the same goods. Flour and grain piled
	// in the stores while the houses lacked them, so the stock tests stayed
	// quiet, food did not rise, and bakery after bakery went up [O: the user
	// saw the Vikings build far too many bakeries in a 874-minute f_005 game;
	// verify39 f_001 seed 2, the Vikings' 6 bakeries by 4 mills and 2 farms,
	// the mills mostly without grain and the bakeries without flour: the first
	// bakery baked 355, the last two 37 and 29].
	if row == nil || ((role == .Bakery || role == .Mill) && (!ai_bread_staffable(a, view, row) || ai_copy_waits(a, view, row))) { return }
	if ai_place(a, view, row) { b.placed_at = view.seconds }
}

// build-workshop: the staffable, supplied, affordable menu workshop with the
// fewest own copies, none of which still waits (ai_copy_waits).
@(private = "file")
ai_build_workshop :: proc(a: ^Script_Ai, view: ^Player_View) {
	best: ^Player_Menu_House
	best_n := max(int)
	for &row in view.menu {
		if row.kind != .Workshop || row.places <= 0 { continue }
		if ai_retrying(a, view, row.house) || !ai_row_payable(a, view, &row) || !ai_supplied(view, &row) || !ai_can_staff(a, view, &row) || ai_food_room(a, view, &row) { continue }
		if ai_copy_waits(a, view, &row) || ai_one_only(view, &row) || ai_gatherer_live(a, view, &row) { continue }
		if n := ai_count_type(view, row.house); n < best_n { best, best_n = &row, n }
	}
	ai_place(a, view, best)
}

// ai_copy_waits: one of his houses or sites of this row is not yet working
// at full: still being built, a worker place open, not yet measured for a
// whole window (ai_bread_sample), or short of an input most of last window.
// Another copy would only stand empty or wait on the same goods [O: the user
// saw the Vikings, late in a long game, put up many armourers and swordsmiths
// with nobody in them and no iron; autoplay f_005 seed 3, build-workshop
// added second iron smelters, toolsmiths, swordsmiths and breweries beside
// first ones that had no ore, iron or grain]. Goods piled in his stores do
// not count as supply: in that run every copy went up beside houses short of
// ore, iron or grain while the stores held 26 ore, 11-20 iron and about 100
// grain; the smith fetches each himself (no carrier), so the goods came too
// slowly, not too few were made. Water is left out: a well holds none, its
// drawer fetches it when needed (economy_wells.odin).
ai_copy_waits :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	for &s in view.sites { if s.house == row.house { return true } }
	for &h in view.houses {
		// Not one whose good is gone: it waits for nothing but a replacement.
		if h.house != row.house || ai_land_dead(a, view, h.workplace) { continue }
		if h.workers + ai_queued(a, h.workplace) < h.places { return true }
		if h.stock.incoming == {} { continue }
		entry: ^Script_Bread_House
		for &e in a.bread.houses { if e.workplace == h.workplace { entry = &e } }
		if entry == nil || entry.windows == 0 || ai_input_short(a, &h) { return true }
	}
	return false
}

// fill-places: each workshop with a free place takes one more free man. Men
// with a food trade go into a non-food workshop only while more of them stay
// free than food-reserve and, while food is wanted, than his food houses and
// food sites can still take (ai_food_takes): with food wanted all game and no
// food place left, every one of them stood idle [O: the user saw the Mayans
// on Heirs of Vinland keep 81 civilians idle beside free places; every
// civilian may learn hunting; research/ai/mayan_idle_men.md]. A food house
// whose ground is dead takes nobody.
@(private = "file")
ai_fill_places :: proc(a: ^Script_Ai, view: ^Player_View) {
	keep := a.sn[.Food_Reserve]
	if ai_food_wanted(a, view) { keep = max(keep, ai_food_takes(a, view)) }
	food_men := ai_food_men(a, view)
	for &h in view.houses {
		if h.kind != .Workshop || h.places <= 0 { continue }
		if h.workers + ai_queued(a, h.workplace) >= ai_open_places(a, view, &h) { continue }
		// A workshop none of whose inputs is to be had (none in his stores,
		// none at the house) would only make its man wait; pursue-kit takes
		// such a worker for its kit (ai_kit_free_input), and filling the
		// place again would send a man back and forth.
		if ai_inputs_gone(view, &h) || ai_staffing_held(a, view, &h) { continue }
		best: ^Player_Settler_View
		best_d := max(int)
		for &s in view.settlers {
			if !ai_available(a, &s) { continue }
			if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
			if !ai_makes_food(&h) && ai_food_trade(view, &s) && food_men <= keep { continue }
			if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = &s, d }
		}
		if best != nil && ai_send(a, view, best, h.workplace, h.jobs) {
			if ai_food_trade(view, best) { food_men -= 1 }
		}
	}
}

// release-for-food: when food is wanted and no free man can staff a food row,
// one man with such a trade leaves a non-food workshop that keeps another
// worker.
@(private = "file")
ai_release_for_food :: proc(a: ^Script_Ai, view: ^Player_View) {
	if !ai_food_wanted(a, view) || ai_food_men(a, view) > 0 { return }
	for &s in view.settlers {
		if !s.takes_workplace || s.studying || s.workplace < 0 || s.slot == .Builder || s.slot == .Visitor { continue }
		if ai_reserved(a, s.settler) || ai_named(a, s.settler) || !ai_food_trade(view, &s) { continue }
		from := ai_house(view, s.workplace)
		if from == nil || from.kind != .Workshop || from.workers < 2 || ai_makes_food(from) || ai_kept(a, from) { continue }
		append(&a.orders, Command_Detach_Workplace{settler = s.settler})
		return
	}
}

// staff-empty-food: a food house standing without workers gets the nearest
// free man who can staff it; where none can, a man from a workshop that makes
// no food and no building material, sent straight there (the earlier brain
// v2 detached him and left the rest to the staffing pass). The free man was once
// left to fill-places, which waits while a food house stands empty: the
// Vikings' berry collector's house stood empty all game beside 6-14 free men
// who could work it, and held their barracks without a carrier [O: the user:
// "a carrier is not being assigned to the vikings' barracks"; autoplay f_005
// seed 1].
@(private = "file")
ai_staff_empty_food :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		if !ai_makes_food(&h) || h.workers > 0 || h.places <= 0 || ai_queued(a, h.workplace) > 0 || ai_ground_dead(a, view, h.workplace) || ai_land_dead(a, view, h.workplace) { continue }
		staffer, ok := ai_food_staffer(a, view, &h)
		if !ok || staffer == nil { continue }
		// A worker taken from his workshop: one a call.
		taken := !ai_free(staffer)
		if ai_send(a, view, staffer, h.workplace, h.jobs) && taken { return }
	}
}

// staff-chain-carriers: a staffed workshop that makes food from inputs, or
// makes an input of a food workshop (a bakery, a mill), gets a carrier in its
// carrier place, so its worker makes goods instead of fetching his inputs and
// carrying his product away: the nearest free man, else a worker of a surplus
// non-food workshop. One man per call. [O: autoplay f_010 seed 1, a lone
// baker made 9 food in 80 minutes while his mill held 20 flour.]
//
// Then, while food is not wanted, any other staffed workshop that was short
// of an input most of the last window (ai_bread_sample) gets a free man as
// its carrier; no worker leaves another house for it [O: autoplay f_005 seed
// 3, smelters, smithies and breweries stood empty of ore, iron and grain while
// the stores held 26 ore, 11-20 iron and about 100 grain: the smith fetched
// each himself].
//
// The carrier of a resting workshop (ai_resting_workshop) is taken first for
// either, and with neither wanting one he goes to a store with a free place:
// he has nothing to carry where he is [O: the user: a carrier should leave a
// spearmaker's workshop while the faction holds 10 spears]. A resting
// workshop gets no carrier.
@(private = "file")
ai_staff_chain_carriers :: proc(a: ^Script_Ai, view: ^Player_View) {
	carrier: Job_Set
	job_set_insert(&carrier, SCRIPT_CARRIER_ROW)
	job_set_insert(&carrier, SCRIPT_CARRIER_MASTER)
	// What the player's food workshops take in (flour, water).
	food_inputs: Good_Mask
	for &h in view.houses { if ai_makes_food(&h) { food_inputs += h.stock.incoming } }
	wants_food := ai_food_wanted(a, view)
	for tier in 0 ..< 2 {
	for &h in view.houses {
		if h.kind != .Workshop || !h.takes_carrier || h.carriers > 0 || h.workers == 0 || h.stock.incoming == {} { continue }
		if ai_resting_workshop(view, &h) { continue }
		chain := ai_makes_food(&h) || h.stock.outgoing & food_inputs != {}
		if tier == 0 && !chain { continue }
		if tier == 1 && (chain || wants_food || !ai_input_short(a, &h)) { continue }
		if ai_queued(a, h.workplace) > 0 { continue }
		// Pass 0 the carriers of resting workshops, 1 free men, 2 (chain
		// workshops only) workers of surplus workshops.
		for pass in 0 ..< 3 - tier {
			best: ^Player_Settler_View
			best_d := max(int)
			for &s in view.settlers {
				if !s.takes_workplace || s.studying || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
				switch pass {
				case 0:
					if !ai_resting_carrier(view, &s) { continue }
				case 1:
					if !ai_free(&s) { continue }
				case 2:
					if ai_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
					from := ai_house(view, s.workplace)
					if from == nil || !ai_surplus_house(a, view, from) { continue }
				}
				if job, _ := ai_trade_for(&s, carrier); job < 0 { continue }
				if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = &s, d }
			}
			if best != nil && ai_send(a, view, best, h.workplace, carrier) { return }
		}
	}
	}
	// No workshop wants him: a resting workshop's carrier goes to the nearest
	// store with a free place.
	for &s in view.settlers {
		if !ai_resting_carrier(view, &s) || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		best: ^Player_House_View
		best_d := max(int)
		for &h in view.houses {
			if h.kind != .Storage || h.workers + ai_queued(a, h.workplace) >= h.places { continue }
			if job, _ := ai_trade_for(&s, h.jobs); job < 0 || !job_set_has(carrier, job) { continue }
			if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = &h, d }
		}
		if best != nil && ai_send(a, view, &s, best.workplace, best.jobs) { return }
	}
}

// ai_resting_workshop: a staffed workshop whose product his houses hold
// enough of (player_view_enough_stock) while its every worker is a master:
// he rests there and fetches no input (workshop_has_enough, the engine's rule).
ai_resting_workshop :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	enough := player_view_enough_stock(view)
	if h.kind != .Workshop || h.workers == 0 || enough <= 0 { return false }
	product := house_product(&h.stock)
	if product < 0 || product not_in ENOUGH_STOCK_GOODS || view.goods[product] < enough { return false }
	for &s in view.settlers {
		if s.workplace == h.workplace && s.slot == .Worker && !s.master { return false }
	}
	return true
}

// ai_resting_carrier: a carrier in a resting workshop's carrier place.
ai_resting_carrier :: proc(view: ^Player_View, s: ^Player_Settler_View) -> bool {
	if s.workplace < 0 || s.slot != .Carrier || s.studying { return false }
	h := ai_house(view, s.workplace)
	return h != nil && ai_resting_workshop(view, h)
}

// ai_input_short: the house lacked a whole unit of an input (water aside, a
// well holds none) in most of last window's samples (ai_bread_sample).
ai_input_short :: proc(a: ^Script_Ai, h: ^Player_House_View) -> bool {
	for &e in a.bread.houses {
		if e.workplace == h.workplace { return e.short - {GOOD_FOOD, GOOD_WATER} != {} }
	}
	return false
}

// feed: the food house with live ground and a free place with the fewest
// workers gets the nearest man who can work it: a free man first, else a
// worker of a surplus workshop. One man per call.
@(private = "file")
ai_feed :: proc(a: ^Script_Ai, view: ^Player_View) {
	tried := make([dynamic]int, context.temp_allocator)
	for {
		target: ^Player_House_View
		target_n := max(int)
		for &h in view.houses {
			if !ai_makes_food(&h) || h.kind != .Workshop || h.places <= 0 { continue }
			skip := false
			for t in tried { if t == h.workplace { skip = true } }
			if skip { continue }
			n := h.workers + ai_queued(a, h.workplace)
			if n < ai_open_places(a, view, &h) && n < target_n { target, target_n = &h, n }
		}
		if target == nil { return }
		append(&tried, target.workplace)
		for pass in 0 ..< 2 {
			best: ^Player_Settler_View
			best_d := max(int)
			for &s in view.settlers {
				if !s.takes_workplace || s.studying || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
				if pass == 0 && !ai_free(&s) { continue }
				if pass == 1 {
					if ai_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
					from := ai_house(view, s.workplace)
					if from == nil || !ai_surplus_house(a, view, from) { continue }
				}
				if job, _ := ai_trade_for(&s, target.jobs); job < 0 { continue }
				if d := ai_distance(s.x, s.y, target.x, target.y); d < best_d { best, best_d = &s, d }
			}
			if best != nil && ai_send(a, view, best, target.workplace, target.jobs) { return }
		}
	}
}

// pioneer: a workshop standing without workers, whose trades no free man has,
// takes an employed man who has one on his Change Trade list, from a house he
// may leave (a food house too, unless keep-food-men is 1): a master farmer
// becomes a miller [O: the user: the bots should not build schools, they
// should use the change job order to staff higher level buildings]. Once only
// the unlock path's houses; the others waited for a school. A house off the
// path takes nobody while it takes no one now (dead ground, ai_open_places) or
// none of its inputs is to be had outside the kit's chain, as fill-places.
@(private = "file")
ai_pioneer :: proc(a: ^Script_Ai, view: ^Player_View) {
	chain: Good_Mask
	masters: [dynamic]string
	if a.kit.chosen { chain, masters = ai_kit_chain(view, a.kit.target) }
	for &h in view.houses {
		if h.kind != .Workshop || h.workers > 0 || h.places <= 0 || ai_land_dead(a, view, h.workplace) || ai_queued(a, h.workplace) > 0 { continue }
		if !ai_is_path(a, h.name) {
			if ai_open_places(a, view, &h) == 0 { continue }
			if ai_inputs_gone(view, &h) && h.stock.outgoing & chain == {} && !slice.contains(masters[:], h.name) { continue }
		}
		free_man := false
		for &s in view.settlers {
			if !ai_free(&s) || ai_reserved(a, s.settler) { continue }
			if job, _ := ai_trade_for(&s, h.jobs); job >= 0 { free_man = true }
		}
		if free_man { continue }
		// A man whose house needs nobody after him first (ai_spare), then a
		// lone man (ai_pioneer_man).
		for pass in 0 ..< 2 {
			for &s in view.settlers {
				if !ai_pioneer_man(a, view, &s, &h, pass == 0) { continue }
				if ai_send(a, view, &s, h.workplace, h.jobs) { return }
			}
		}
	}
}

// ai_pioneer_man: pioneer may send him to the house: an employed man (no
// builder or visitor, not named this turn) with one of its trades on his
// Change Trade list but not his own, from a house he may leave (ai_may_leave)
// that keep-staffed holds no more men in than it wants; with keep-food-men 1
// no live food house's man. With spare, only from a house that needs nobody
// after him (ai_spare). Else a lone man goes only when pioneer has a spare man
// to send to the house he leaves, not just any man ai_may_leave counts on:
// the lone man left for the empty house, and pioneer then sent him back to the
// house he had left every 5 seconds, as the man counted on could take either
// place but stayed in his full tent [O: probe at 0344dbb, f_005 seed 1 player
// 1: the shepherd's and shoemaker's houses, 130 moves in 15 minutes], or was
// a kept woodworker pioneer would not take [O: probe with the spare man first
// and the food rule, f_001 seed 1 player 0: the miner's and stone collector's
// houses, 136 moves in 53 minutes; research/ai/verification_autoplay.md].
ai_pioneer_man :: proc(a: ^Script_Ai, view: ^Player_View, s: ^Player_Settler_View, h: ^Player_House_View, spare: bool) -> bool {
	if !s.takes_workplace || s.studying || s.workplace < 0 || s.slot == .Builder || s.slot == .Visitor { return false }
	if ai_reserved(a, s.settler) || ai_named(a, s.settler) { return false }
	if job, now := ai_trade_for(s, h.jobs); job < 0 || now { return false }
	from := ai_house(view, s.workplace)
	if from == nil || (ai_kept(a, from) && !ai_kept_spare(a, from)) { return false }
	if a.sn[.Keep_Food_Men] != 0 && ai_makes_food(from) && !ai_dead_food(a, view, from) { return false }
	if !ai_may_leave(a, view, from, s.settler) { return false }
	if spare { return ai_spare(a, view, from, s.settler) }
	for &r in view.settlers {
		if r.settler != s.settler && ai_pioneer_man(a, view, &r, from, true) { return true }
	}
	return false
}

// enroll-certificate: one student at a time is enrolled in the course of the
// master that opens a path house nobody can staff.
@(private = "file")
ai_enroll_certificate :: proc(a: ^Script_Ai, view: ^Player_View) {
	master := ai_certificate_wanted(a, view)
	if master < 0 { return }
	for &s in view.settlers { if s.studying { return } }
	for &h in view.houses {
		if h.kind != .School || h.workers >= h.places { continue }
		for &s in view.settlers {
			if !ai_available(a, &s) { continue }
			course := ai_course_for(view, &s, master)
			if course < 0 { continue }
			append(&a.orders, Command_Enroll{settler = s.settler, school = h.workplace, trainee = course})
			return
		}
	}
}

// ai_holds_goods: the house still holds a whole good of its products, or one
// of its men carries one (taken out, not yet in a store: a house torn down
// under him would leave it in his hands).
@(private = "file")
ai_holds_goods :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	for good in 0 ..< GOOD_TYPES {
		if good in h.stock.outgoing && h.stock.tenths[good] >= 10 { return true }
	}
	for &s in view.settlers {
		if s.workplace == h.workplace && s.carry >= 0 { return true }
	}
	return false
}

// ai_house_empty: no whole good a store takes (STORAGE_GOOD_TYPES) lies in the
// house, in any row, and none of its men carries one (taken out, not yet in a
// store).
@(private = "file")
ai_house_empty :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	for good in 0 ..< STORAGE_GOOD_TYPES { if stock_units(&h.stock, good) >= 1 { return false } }
	for &s in view.settlers { if s.workplace == h.workplace && s.carry >= 0 { return false } }
	return true
}

// ai_salvage_holds: the house is targeted for salvage and not empty yet: none
// of its men leaves it for another house (ai_may_leave, ai_spare,
// ai_dying_house_man and the movers that take a dead food house's man), so
// they carry its goods out [O: the user: "spent gatherers keep their workers
// until its storage is emptied"].
ai_salvage_holds :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	return h.salvage && !ai_house_empty(view, h)
}

// ai_salvage_unmanned: the house is targeted for salvage, holds goods, and has
// no man of its own to carry them out.
ai_salvage_unmanned :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	return ai_salvage_holds(view, h) && h.workers == 0
}

// ai_salvage_man sends a free man (ai_staff_house) to a house targeted for
// salvage that holds goods with no man of its own, nor one on his way: it takes
// nobody new otherwise (ai_open_places), and his store carriers fetch only
// within their store's range, so a far one that had lost its men stood full
// for good, and a dead land gatherer's barred a new one of its row
// (ai_gatherer_live) [I: from the code, not seen]. He carries its goods out as
// its own men do (task_carry_out_salvage), to the nearest store with room
// however far, and is free again once it is down. Sending him is no teardown
// step: the rule that called goes on to the next dead house.
@(private = "file")
ai_salvage_man :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) {
	if !ai_salvage_unmanned(view, h) || ai_queued(a, h.workplace) > 0 { return }
	ai_staff_house(a, view, h)
}

// ai_target_salvage targets the house for salvage (Command_Salvage) unless it
// is already: its workers carry its goods out and his store carriers empty it
// first, and once it comes down they pick its refund piles up first. A house
// is torn down only once it is empty (ai_house_empty) [O: the user: "buildings
// targeted for salvage should not be salvaged until their storage is
// emptied"]. True when it gave the order.
@(private = "file")
ai_target_salvage :: proc(a: ^Script_Ai, h: ^Player_House_View) -> bool {
	if h.salvage { return false }
	append(&a.orders, Command_Salvage{workplace = h.workplace, on = true})
	return true
}

// ai_salvage_sync takes the salvage target off a house whose good, game or
// fish is back in reach (no longer ai_land_dead or ai_ground_dead), so its men
// work again.
@(private = "file")
ai_salvage_sync :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		if !h.salvage || ai_land_dead(a, view, h.workplace) || ai_ground_dead(a, view, h.workplace) { continue }
		append(&a.orders, Command_Salvage{workplace = h.workplace, on = false})
	}
}

// ai_release_extra_worker gives back one worker of a house but its last, one
// per call; true when it gave one back.
@(private = "file")
ai_release_extra_worker :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	if h.workers < 2 { return false }
	for &s in view.settlers {
		if s.workplace != h.workplace || s.slot != .Worker || ai_named(a, s.settler) { continue }
		append(&a.orders, Command_Detach_Workplace{settler = s.settler})
		return true
	}
	return false
}

// release-dead-ground: a fisher's tent whose water has held no fish for
// ground-memory seconds is salvaged (ai_salvage_food). Fish never come back
// (only rabbits respawn, research/production/animal_trades.md) [O: the user
// saw every tribe keep fishers at fished-out water, then two empty fished-out
// tents stand]. A hunter's house whose game is gone keeps one worker, since
// animals walk back in, and gives the others back, one per call; once no game
// at all has been within its huntsmen's reach (SCRIPT_HUNT_REACH) for
// game-teardown seconds it is salvaged too [O: the user saw an Inuit
// huntsman's tent stand with no game in its range for a long time]. One whose
// game is not gone but has been less than its men for SCRIPT_CREW_MEMORY
// seconds gives back the men beyond it (ai_crew_over), one per call. A house
// whose ground came back first loses its salvage target (ai_salvage_sync).
@(private = "file")
ai_release_dead_ground :: proc(a: ^Script_Ai, view: ^Player_View) {
	ai_salvage_sync(a, view)
	for &h in view.houses {
		if !ai_makes_food(&h) { continue }
		if ai_game_gone(a, view, h.workplace) {
			if ai_salvage_food(a, view, &h) { return }
			continue
		}
		if !ai_ground_dead(a, view, h.workplace) {
			if ai_crew_over(a, view, &h) && ai_release_extra_worker(a, view, &h) { return }
			continue
		}
		if resource, has := ai_food_resource(ai_menu_row(view, h.house)).?; has && resource == .Fish && a.sn[.Fish_Teardown] != 0 {
			if ai_salvage_food(a, view, &h) { return }
			continue
		}
		if ai_release_extra_worker(a, view, &h) { return }
	}
}

// ai_game_gone: a hunter's house has had no game in its huntsmen's reach for
// game-teardown seconds (0: never).
@(private = "file")
ai_game_gone :: proc(a: ^Script_Ai, view: ^Player_View, workplace: int) -> bool {
	if a.sn[.Game_Teardown] <= 0 { return false }
	for g in a.ground {
		if g.workplace == workplace { return g.hunts && view.seconds - g.hunted > f64(a.sn[.Game_Teardown]) }
	}
	return false
}

// ai_salvage_food salvages a dead food house (a fished-out tent, a huntsman's
// tent with no game), one step per call, in the user's salvage order: it is
// targeted for salvage (ai_target_salvage) and keeps all its men, who carry
// its goods out to a store while his store carriers empty it first (with no
// man left it gets a free one, ai_salvage_man); once it is
// empty (ai_house_empty) it is torn down, never with goods in it (a pelt in a
// refund lay on the ground where builders did not count it [O: verification
// autoplays, f_005]); only then is a site for a new house of its type searched
// for (ai_rebuild_salvaged) [O: the user: "only after the building is emptied
// and salvaged, should a new spot be searched"; before, a dead house came down
// only once a replacement was found, and two fished-out tents of the Vikings
// on Bone Valley stood empty for good: "those 2 useless tents should have been
// salvaged"]. True when it gave an order.
@(private = "file")
ai_salvage_food :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	if ai_target_salvage(a, h) { return true }
	if !ai_house_empty(view, h) {
		ai_salvage_man(a, view, h)
		return false
	}
	append(&a.orders, Command_Demolish{workplace = h.workplace})
	append(&a.rebuild, Script_Rebuild{workplace = h.workplace, house = h.house, until = view.seconds})
	for g, i in a.ground {
		if g.workplace == h.workplace { unordered_remove(&a.ground, i); break }
	}
	return true
}

// SCRIPT_GATHER_SEARCH: how far a gatherer looks for his good round his
// house's door, in cell steps (JobWalkRange 100 x 0.4, the default trade's;
// docs/TO_MEASURE.md).
SCRIPT_GATHER_SEARCH :: 40

// ai_land_house: a house spent once what its men work round it is gone (good:
// the land good, -1 for a shepherd's): a gatherer from the land, not a farm,
// whose farmer sows; or a shepherd's, whose sheep may wander off or die out
// (the user saw useless shepherds' houses; verify16: 13 of 27 had no sheep in
// reach). Hunters and fishers live on animals too, but release-dead-ground
// looks after them [O: autoplay, Heirs of Vinland, where the Inuit tore down
// their hunter's and fisher's tents]. ai_update_land and demolish-exhausted
// share it, so a house that is watched is also torn down. A shepherd's is
// known by its own jobs, whether or not the window still offers it.
ai_land_house :: proc(view: ^Player_View, h: ^Player_House_View) -> (good: int, ok: bool) {
	if ai_shears(h.jobs) { return -1, true }
	row := ai_house_row(view, h)
	land, gathers := player_view_land_good(view, row)
	if !gathers || ai_sows(row) || ai_food_resource(row) != nil { return -1, false }
	return land, true
}

// ai_update_land: a house of ai_land_house that still has its good, ripe or
// growing, within SCRIPT_GATHER_SEARCH of its door, or a shepherd's with a
// sheep, woolly or shorn, there, is seen now; a new one starts as seen.
@(private = "file")
ai_update_land :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		good, tracked := ai_land_house(view, &h)
		if !tracked { continue }
		index := -1
		for g, i in a.land { if g.workplace == h.workplace { index = i } }
		if index < 0 {
			append(&a.land, Script_Ground{workplace = h.workplace, seen = view.seconds})
			continue
		}
		x, y, has_door := player_view_door(view, h.workplace)
		if !has_door { x, y = h.x, h.y }
		if good < 0 {
			if player_view_sheep_count(view, x, y, SCRIPT_GATHER_SEARCH) > 0 { a.land[index].seen = view.seconds }
			continue
		}
		// Alive while anything in reach gives the good or will once grown: a
		// woodcutter's area is spent only when no tree stands there in any
		// stage of growth [O: the user].
		if a.sn[.Land_Growing] != 0 {
			if player_view_land_growing(view, good, x, y, SCRIPT_GATHER_SEARCH) { a.land[index].seen = view.seconds }
		} else {
			spots := make([dynamic][2]int, context.temp_allocator)
			player_view_land_spots(view, good, x, y, SCRIPT_GATHER_SEARCH, &spots)
			if len(spots) > 0 { a.land[index].seen = view.seconds }
		}
	}
}

// demolish-exhausted: a land gatherer's house (woodcutter's, fruit farm, stone
// collector's, clay worker's, miner's) whose good, or a shepherd's whose
// sheep, has been gone from its men's reach for ground-memory seconds (180 s;
// a good that grows back counts while anything in reach will grow into it)
// takes nobody new (ai_staffing_held) and is salvaged, one a turn, in the
// user's order:
// 1. it is targeted for salvage (ai_target_salvage) and keeps all its workers,
//    who carry its goods out while his store carriers empty it first; one
//    holding goods with no worker left gets a free man (ai_salvage_man);
// 2. once it is empty (ai_house_empty) it is torn down;
// 3. only then is a site for a new house of its type searched for and queued
//    (ai_rebuild_salvaged).
// [O: the user saw a stonemason's tent left with no stone in reach; "spent
// gatherers keep their workers until its storage is emptied. then it gets
// salvaged. Only after this, a suitable location for a new gatherer of that
// type is determined and a new building should be queued"; "only after the
// building is emptied and salvaged, should a new spot be searched", which
// replaced the earlier rule that a dead house comes down only once a
// replacement has been found.]
@(private = "file")
ai_demolish_exhausted :: proc(a: ^Script_Ai, view: ^Player_View) {
	for g, i in a.land {
		h := ai_house(view, g.workplace)
		if h == nil {
			unordered_remove(&a.land, i)
			return
		}
		if view.seconds - g.seen <= f64(a.sn[.Ground_Memory]) { continue }
		if _, tracked := ai_land_house(view, h); !tracked { continue }
		if ai_target_salvage(a, h) { return }
		if !ai_house_empty(view, h) {
			ai_salvage_man(a, view, h)
			continue
		}
		append(&a.orders, Command_Demolish{workplace = h.workplace})
		append(&a.rebuild, Script_Rebuild{workplace = h.workplace, house = h.house, until = view.seconds})
		unordered_remove(&a.land, i)
		return
	}
}

// ai_rebuild_salvaged, with demolish-exhausted and release-dead-ground: once a
// salvaged house is gone, a site for a new house of its type is searched for
// where its sites go (by its good, sheep, game or fish, in the wider rings
// too) and placed; a failed search waits site-retry seconds and tries again,
// and so does one refused while another house of a gatherer's row stands, dead
// or not (ai_gatherer_live). Dropped once a site of the type, or a house of it
// with its good, sheep, game or fish in reach, stands (ai_type_live), or the
// window no longer offers the type.
@(private = "file")
ai_rebuild_salvaged :: proc(a: ^Script_Ai, view: ^Player_View) {
	for i := len(a.rebuild) - 1; i >= 0; i -= 1 {
		r := &a.rebuild[i]
		if ai_house(view, r.workplace) != nil || view.seconds < r.until { continue }
		row := ai_menu_row(view, r.house)
		if row == nil || ai_type_live(a, view, row) {
			ordered_remove(&a.rebuild, i)
			continue
		}
		// At the site limit: tried again next turn.
		if !ai_may_place(a, view) { continue }
		if ai_place(a, view, row, true, retry = false) {
			ordered_remove(&a.rebuild, i)
			continue
		}
		r.until = view.seconds + f64(a.sn[.Site_Retry])
	}
}

// ai_type_live: a site of the row, or a house of its type (or counted as it,
// ai_house_row) whose good, sheep, game or fish is in reach (neither
// ai_land_dead nor ai_ground_dead), stands.
@(private = "file")
ai_type_live :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	for &s in view.sites { if s.house == row.house { return true } }
	for &h in view.houses {
		counts := ai_house_row(view, &h)
		if h.house != row.house && (counts == nil || counts.house != row.house) { continue }
		if !ai_land_dead(a, view, h.workplace) && !ai_ground_dead(a, view, h.workplace) { return true }
	}
	return false
}

// quarry: while a barracks is wanted and the stone beyond what sites still
// need is short of its row, one more man goes to a stone workshop with a free
// place: a free man with the trade, else one from a non-food house he may
// leave.
@(private = "file")
ai_quarry :: proc(a: ^Script_Ai, view: ^Player_View) {
	if ai_count_kind(view, .Barracks) > 0 || !ai_makes_kit(view) { return }
	stone_slot := ai_good_slot(GOOD_STONE)
	needed := 0
	for &row in view.menu { if row.kind == .Barracks { needed = row.needed[stone_slot] } }
	if needed == 0 || ai_slot_spare(view, stone_slot) >= needed { return }
	for &h in view.houses {
		if h.kind != .Workshop || GOOD_STONE not_in h.stock.outgoing { continue }
		if h.workers + ai_queued(a, h.workplace) >= ai_open_places(a, view, &h) { continue }
		for pass in 0 ..< 2 {
			for &s in view.settlers {
				if !s.takes_workplace || s.studying || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
				if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
				if pass == 0 && !ai_free(&s) { continue }
				if pass == 1 {
					if ai_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
					from := ai_house(view, s.workplace)
					if from == nil || ai_makes_food(from) || from.workplace == h.workplace || ai_kept(a, from) || !ai_may_leave(a, view, from, s.settler) { continue }
				}
				if ai_send(a, view, &s, h.workplace, h.jobs) { return }
			}
		}
	}
}

// arm-recruits: a barracks gets its carrier once he makes or holds a kit and
// no food house waits for staff; a civilian inside is armed with the first
// kit its stock holds; a free civilian is sent in, one at a time.
@(private = "file")
ai_arm_recruits :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &h in view.houses {
		if h.kind != .Barracks { continue }
		if h.workers == 0 && h.places > 0 && ai_queued(a, h.workplace) == 0 && (ai_makes_kit(view) || ai_gold_for_ranks(view)) {
			sent := false
			if !ai_food_holds_free_men(a, view) {
				for &s in view.settlers {
					if ai_available(a, &s) && ai_send(a, view, &s, h.workplace, h.jobs) { sent = true; break }
				}
			}
			// No free man: the worker of a workshop that makes no food, from a
			// house he may leave (not a kept one unless it holds more than it
			// keeps), as keep-staffed takes one [O: autoplay f_005 seed 1, the
			// Mayans held 10-15 gold all game, every man worked and a food
			// house always waited, so their barracks never got its carrier
			// and no soldier rose a rank].
			// Only for gold: taking a worker for a kit carrier cost players 0
			// and 4 a fifth of their people [O: autoplay f_005 seeds 2 and 3].
			if !sent && ai_gold_for_ranks(view) { ai_barracks_carrier_from_work(a, view, &h) }
		}
		option, has_kit := ai_kit_option(&h.stock)
		if !has_kit {
			// A recruit inside with no full kit left (another took it) goes
			// out again: he is no longer free while he waits (ai_recruit).
			for &s in view.settlers {
				if s.in_house != h.workplace || s.workplace == h.workplace || !ai_recruit(&s) || ai_named(a, s.settler) { continue }
				append(&a.orders, Command_Barracks{settler = s.settler, workplace = h.workplace, option = int(Barracks_Option.Leave)})
			}
			continue
		}
		// The warrior he decided on next (pursue-kit), when the barracks holds
		// his kit; else the first full kit it holds.
		if a.kit.chosen && ai_kit_full(&h.stock, a.kit.target) { option = a.kit.target }
		inside := false
		for &s in view.settlers {
			if s.in_house != h.workplace || s.class == .Soldier || s.workplace == h.workplace || ai_named(a, s.settler) { continue }
			inside = true
			append(&a.orders, Command_Barracks{settler = s.settler, workplace = h.workplace, option = int(option)})
			// ai_beer gives him beer and sends him out once he is a soldier.
			append(&a.kits, Script_Kit{settler = s.settler, barracks = h.workplace, since = view.seconds})
			a.kitted += 1
			a.kitted_as[option] += 1
			// Armed as decided: the next warrior is decided afresh.
			if a.kit.chosen && option == a.kit.target { a.kit.chosen = false }
			break
		}
		// One recruit at a time: none while one is inside, ordered this turn
		// or still on his way to a barracks.
		if inside || ai_queued(a, h.workplace) > 0 || ai_recruits_walking(view) > 0 || view.seconds < a.next_recruit { continue }
		a.next_recruit = view.seconds + SCRIPT_TRADE_WAIT
		if s := ai_recruit_for(a, view); s != nil {
			append(&a.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
			a.recruits += 1
			ai_note_recruit(a, s.settler)
		}
	}
}

// Food and sleep (percent) a recruit needs: the lines below which he walks out
// of a barracks are 25 %, and 5 more cover about 2 minutes of walking at the
// sleep drain seen (about 2.3 % a minute) [A]. 50 % (SCRIPT_KIT_FIT) shut out
// most men: one who sleeps outdoors wakes at about 35 % (outdoor sleep 1000),
// and verify14's f_010_2 player 1 sent nobody from minute 236 with 7-19 free
// men and full kits.
SCRIPT_RECRUIT_FIT :: 30

// ai_recruit_fit: a man worth sending to a barracks now. On no errand: the
// order would break off his meal, his sleep or another errand. Fed and rested
// to SCRIPT_RECRUIT_FIT: below the needs lines he walks out of the barracks as
// he arrives (task_barracks_stay), and an untracked man has no needs [O:
// autoplay f_010 seed 2 and f_005 seed 1, 252 recruit orders: 110 sent a man
// already below a line, 84 broke off a meal, a sleep or fetching gear; one man
// got 63 orders, every 30 s as he set out to eat, until his food and sleep
// reached 0; docs/research/ai/kit_chains_verify9.md].
ai_recruit_fit :: proc(s: ^Player_Settler_View) -> bool {
	if s.errand != .None && s.errand != .Idle { return false }
	return !s.tracked || (s.needs[.Food] >= SCRIPT_RECRUIT_FIT && s.needs[.Sleep] >= SCRIPT_RECRUIT_FIT)
}

// ai_recruits_walking: men on the barracks errand who are not inside a
// barracks yet (ai_recruit).
ai_recruits_walking :: proc(view: ^Player_View) -> int {
	n := 0
	for &s in view.settlers {
		if !ai_recruit(&s) { continue }
		if h := ai_house(view, s.in_house); h != nil && h.kind == .Barracks { continue }
		n += 1
	}
	return n
}

// ai_recruit_for: the man arm-recruits sends to a barracks: a free civilian
// (job 0); with none, a free man with a trade (the barracks takes any man who
// is no soldier and no carrier, command_recruits) whose own trade no house of
// his wants a man for, and not one a food house could take while food is
// wanted [O: verify9, idle huntsmen and smiths stood beside 20-40 full kits
// while the AI recruited only job-0 men and every civilian had a trade;
// docs/research/ai/kit_chains_verify9.md]. nil for none.
ai_recruit_for :: proc(a: ^Script_Ai, view: ^Player_View) -> ^Player_Settler_View {
	for &s in view.settlers {
		if ai_available(a, &s) && ai_recruit_fit(&s) && s.job == CIVILIAN_JOB { return &s }
	}
	food_wanted := ai_food_wanted(a, view)
	men: for &s in view.settlers {
		if !ai_available(a, &s) || !ai_recruit_fit(&s) || s.job == CIVILIAN_JOB || ai_is_carrier(&s) || ai_is_builder(&s) || s.class == .Soldier { continue }
		if food_wanted && ai_food_trade(view, &s) { continue }
		// Not while a house of his trade has room, or one is being built.
		for &h in view.houses {
			if !job_set_has(h.jobs, s.job) { continue }
			if h.workers + ai_queued(a, h.workplace) < ai_open_places(a, view, &h) { continue men }
		}
		for &site in view.sites {
			if row := ai_menu_row(view, site.house); row != nil && job_set_has(row.jobs, s.job) { continue men }
		}
		return &s
	}
	return nil
}

// ---------------------------------------------------------------- pursue-kit

// The rank-I kits, in the order a tie between them is broken: the spearman's
// needs no iron, the archer's no iron either but a weaving mill, the
// swordsman's the whole iron chain.
SCRIPT_KITS :: [3]Barracks_Option{.Spearman_1, .Archer_1, .Swordsman_1}
// How many links of a production chain pursue-kit follows back from a kit's
// good (the armourer's iron is 2 links from ore, its wood 1).
SCRIPT_KIT_DEPTH :: 5
// The rule number pursue-kit's houses are kept under (ai_keep_staffed): a
// ladder of its own, so the men it places climb no other ladder.
SCRIPT_KIT_RULE :: -2
// Steps of a good not yet within reach, by how far it is (ai_kit_good_steps).
SCRIPT_KIT_UNREACHABLE :: 9

// pursue-kit: the user's rule. He decides which warrior he trains next and
// works toward that warrior's kit [O: the user: "the bot should decide what
// warrior it wants to recruit next and focus on producing the required
// goods"]. The warrior is drawn by SCRIPT_KIT_SHARES (ai_pick_kit), held
// until a recruit is armed with it (arm-recruits) or its kit stalls for
// SCRIPT_KIT_STUCK (then set aside). Each call takes one step for the
// scarcer of its two goods, else the other: its workshop is staffed, built
// (searched for out to the far rings), or, while the window does not offer
// it, the workshop of the master who unlocks it is worked; a workshop's
// missing inputs are followed back the same way, and so are the materials a
// house of the chain cannot be paid for (their gatherer then takes his full
// crew, and a second one goes up once his is full). One order a call.
@(private = "file")
ai_pursue_kit :: proc(a: ^Script_Ai, view: ^Player_View) {
	// A kit that has not moved on for SCRIPT_KIT_STUCK is set aside for
	// SCRIPT_KIT_ASIDE and another warrior chosen [O: the Vikings chased the
	// spearman's leather armour for hours with no huntsman left to bring
	// pelts, while 89 iron ore waited for a swordsman]. Time the rule did not
	// run (food short) is no stall: the clock moves with the gap.
	if a.kit.chosen && a.kit.last_pass > 0 && view.seconds - a.kit.last_pass > SCRIPT_KIT_PAUSE {
		a.kit.moved_at += view.seconds - a.kit.last_pass
	}
	a.kit.last_pass = view.seconds
	if a.kit.chosen {
		// More of the scarcer good than ever since the draw moves it on (a
		// good a carrier holds on the way, out of every house, then set down
		// again, does not).
		if held := ai_kit_scarce(view, a.kit.target); held > a.kit.scarce {
			a.kit.moved_at, a.kit.scarce = view.seconds, held
		}
	}
	if a.kit.chosen && view.seconds - a.kit.moved_at > SCRIPT_KIT_STUCK {
		a.kit.aside[a.kit.target] = view.seconds + SCRIPT_KIT_ASIDE
		a.kit.stalls += 1
		a.kit.chosen = false
	}
	if !a.kit.chosen { ai_pick_kit(a, view) }
	if !a.kit.chosen { return }
	// His kit in stock: the warrior stays decided on (arm-recruits arms with
	// his kit), but nothing is made for it and its houses keep nobody; the
	// wait is for recruits, no stall.
	if ai_kit_stocked(view, a.kit.target) {
		a.kit.house, a.kit.step, a.kit.good = "", .Stocked, -1
		for i := len(a.kept) - 1; i >= 0; i -= 1 { if a.kept[i].rule == SCRIPT_KIT_RULE { ordered_remove(&a.kept, i) } }
		a.kit.moved_at = view.seconds
		return
	}
	row := BARRACKS_ROWS[a.kit.target]
	goods := [2]int{row.good[0], row.good[1]}
	if ai_kit_held(view, goods[1]) < ai_kit_held(view, goods[0]) { goods[0], goods[1] = goods[1], goods[0] }
	a.kit.house, a.kit.step, a.kit.good = "", .None, -1
	ai_kit_release(a, view)
	visited: Good_Mask
	ordered := false
	a.kit.freed = false
	for good in goods {
		if good < 0 { continue }
		if ai_pursue_good(a, view, good, 0, &visited, false) {
			ordered = true
			break
		}
	}
	// A man freed from a workshop outside the chain is no step toward the
	// kit itself (it may be undone by another rule).
	if (ordered && !a.kit.freed) || ai_kit_moving(a, view) { a.kit.moved_at = view.seconds }
}

// ai_kit_moving: the pass ended where the chain is at work, so the kit moves
// on though no order was given [O: autoplay f_005 seed 1, 240 min: with the
// kit's scarcer good alone counting, nearly every warrior was set aside while
// his workshops were staffed and working (12 to 25 stalls a player)]: a
// staffed house that takes goods in (food and water aside) and holds one of
// them (Making), so it works them, or its man learns the trade whose master
// unlocks a house of the chain. A gatherer (a house that takes no goods in:
// the huntsman, the miner) does not: the pass stops at him only while none
// of his good is left anywhere, so all he made has been used and the chain
// waits on him; while he brings more, the pass stops at the house that
// takes it [O: the Vikings' huntsmen with no game left, no pelts for hours].
// Nor does a house whose inputs are all gone, wherever the pass's search for
// them ended.
@(private = "file")
ai_kit_moving :: proc(a: ^Script_Ai, view: ^Player_View) -> bool {
	if a.kit.step != .Making { return false }
	for &h in view.houses {
		if h.name != a.kit.house || !ai_producer_kind(h.kind) || h.workers <= 0 { continue }
		for input in h.stock.incoming - {GOOD_FOOD, GOOD_WATER} {
			if stock_units(&h.stock, input) > 0 { return true }
		}
	}
	return false
}

// ai_kit_scarce: units held of the option's scarcer good.
ai_kit_scarce :: proc(view: ^Player_View, option: Barracks_Option) -> int {
	row := BARRACKS_ROWS[option]
	n := max(int)
	for k in 0 ..< 2 { if row.good[k] >= 0 { n = min(n, ai_kit_held(view, row.good[k])) } }
	return n
}

// SCRIPT_KIT_STUCK: seconds the kit does not move on (no order toward it, no
// workshop of its chain at work, no more of its scarcer good) before the
// warrior is set aside; SCRIPT_KIT_ASIDE: for how long. Guessed
// (docs/TO_MEASURE.md).
SCRIPT_KIT_STUCK :: 300.0
SCRIPT_KIT_ASIDE :: 900.0
// SCRIPT_KIT_PAUSE: a gap between pursue-kit's passes longer than this (its
// staff timer fires every 5 s) is time the rule was off, not a stall.
SCRIPT_KIT_PAUSE :: 30.0

// SCRIPT_KIT_SHARES: the weight of each of SCRIPT_KITS (spearman, archer,
// swordsman) when the next warrior is drawn (ai_pick_kit). Guessed
// (docs/TO_MEASURE.md).
SCRIPT_KIT_SHARES :: [3]int{40, 25, 35}

// ai_inputs_gone: the workshop takes goods in (food and water aside) and not
// one of them is in his stores or at the house.
ai_inputs_gone :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	takes := false
	for input in 0 ..< GOOD_TYPES {
		if input not_in h.stock.incoming || input == GOOD_FOOD || input == GOOD_WATER { continue }
		takes = true
		if stock_units(&h.stock, input) > 0 || view.goods[input] > 0 { return false }
	}
	return takes
}

// ai_kit_chain: what the kit decided on needs: its goods and, followed back
// through the houses that make them (standing, in the window or locked), every
// input; and the houses whose master still has to unlock a house of that
// chain (the shoemaker's workshop while the leather workshop is locked).
ai_kit_chain :: proc(view: ^Player_View, option: Barracks_Option) -> (goods: Good_Mask, masters: [dynamic]string) {
	masters = make([dynamic]string, context.temp_allocator)
	row := BARRACKS_ROWS[option]
	for k in 0 ..< 2 { if row.good[k] >= 0 { goods += {row.good[k]} } }
	for _ in 0 ..< SCRIPT_KIT_DEPTH {
		grown := goods
		for good in 0 ..< GOOD_TYPES {
			if good not_in goods { continue }
			name, ok := ai_kit_producer(view, good)
			if !ok { continue }
			incoming: Good_Mask
			for &h in view.houses { if h.name == name { incoming += h.stock.incoming } }
			if r := ai_menu_named(view, name); r != nil { incoming += r.incoming }
			for &u in view.unlocks {
				if u.house != name { continue }
				incoming += u.incoming
				if !job_set_has(view.mastered, u.job) {
					if trade := ai_kit_trade_house(view, u.job); trade != "" { append(&masters, trade) }
				}
			}
			grown += incoming - {GOOD_FOOD, GOOD_WATER}
		}
		if grown == goods { break }
		goods = grown
	}
	return
}

// ai_kit_release: a house pursue-kit kept that serves the kit no longer (it
// makes nothing the chain needs and its master unlocks no house of it any
// more) is kept no longer, so its man may go where the kit needs him (the
// shoemaker once the leather workshop is unlocked: shoes are no kit) [O: the
// user: "shoes are not required for warriors"].
@(private = "file")
ai_kit_release :: proc(a: ^Script_Ai, view: ^Player_View) {
	goods, masters := ai_kit_chain(view, a.kit.target)
	for i := len(a.kept) - 1; i >= 0; i -= 1 {
		k := a.kept[i]
		if k.rule != SCRIPT_KIT_RULE { continue }
		if slice.contains(masters[:], k.name) { continue }
		makes: Good_Mask
		for &h in view.houses { if h.name == k.name { makes += h.stock.outgoing } }
		if r := ai_menu_named(view, k.name); r != nil { makes += r.outgoing }
		if makes & goods != {} { continue }
		ordered_remove(&a.kept, i)
	}
}

// ai_kit_free_input: a workshop that makes nothing the kit's chain needs but
// takes in a good the chain is short of (none in his stores, none at the
// house that needs it) gives up a worker, one a call, so the good goes to the
// kit (the shoemaker's pelts to the leather workshop). Not the house whose
// master still has to unlock a house of the chain.
@(private = "file")
ai_kit_free_input :: proc(a: ^Script_Ai, view: ^Player_View, input: int) -> bool {
	goods, masters := ai_kit_chain(view, a.kit.target)
	for &h in view.houses {
		if h.kind != .Workshop || input not_in h.stock.incoming { continue }
		if h.stock.outgoing & goods != {} || ai_makes_food(&h) || slice.contains(masters[:], h.name) { continue }
		// The worker first, then the carrier, who would go on fetching the
		// good into the empty house [O: autoplay f_005 seed 1, a freed
		// shoemaker's workshop held 10 pelts its carrier brought].
		for slot in ([]Workplace_Slot{.Worker, .Carrier}) {
			for &s in view.settlers {
				if s.workplace != h.workplace || s.slot != slot || ai_named(a, s.settler) { continue }
				append(&a.orders, Command_Detach_Workplace{settler = s.settler})
				ai_kit_note(a, h.name, .Freed, input)
				a.kit.freed = true
				return true
			}
		}
	}
	return false
}

// ai_pick_kit decides the next warrior by a draw from his own generator,
// each kit weighted by its share (SCRIPT_KIT_SHARES), so his army mixes the
// three kinds without an even split [O: the user: "i didn't want the bot to
// create only one type of fighter", "i don't want perfect balance either",
// and chose weighted random]. The draw is among the kits within reach (no
// good of it SCRIPT_KIT_UNREACHABLE, and the whole chain of each good within
// reach, ai_kit_reachable) and not set aside; with every kit set
// aside or out of reach, among those within reach; with none within reach,
// none: he waits (step Blocked) and draws again on the next pass.
ai_pick_kit :: proc(a: ^Script_Ai, view: ^Player_View) {
	shares := SCRIPT_KIT_SHARES
	reach: [Barracks_Option]bool
	// A rank-I kit goes to a man who is no soldier (BARRACKS_ANY_CIVILIAN):
	// when every man of his is a soldier (a garrison), no kit is within reach.
	civilian, men := false, 0
	for &s in view.settlers {
		if s.female { continue }
		men += 1
		if s.class != .Soldier { civilian = true; break }
	}
	if men == 0 { civilian = true }
	for option in SCRIPT_KITS {
		if !civilian {
			a.kit.why[option] = Kit_Reach_Why{.No_Workers, -1}
			continue
		}
		row := BARRACKS_ROWS[option]
		reach[option] = true
		a.kit.why[option] = {}
		for k in 0 ..< 2 {
			if row.good[k] < 0 { continue }
			n := ai_kit_good_steps(view, row.good[k])
			visited: Good_Mask
			ai_kit_reach_why = {}
			if n >= SCRIPT_KIT_UNREACHABLE || !ai_kit_reachable(view, row.good[k], 0, &visited) {
				if reach[option] { a.kit.why[option] = n >= SCRIPT_KIT_UNREACHABLE ? Kit_Reach_Why{.No_Producer, row.good[k]} : ai_kit_reach_why }
				reach[option] = false
			}
		}
	}
	// Kits already in stock (ai_kit_stocked) are drawn only when every kit
	// within reach is: their goods are made, the barracks waits for recruits.
	stocked: [Barracks_Option]bool
	for option in SCRIPT_KITS { stocked[option] = ai_kit_stocked(view, option) }
	best, found := SCRIPT_KITS[0], false
	for pass in 0 ..< 3 {
		total := 0
		for option, i in SCRIPT_KITS {
			if !reach[option] || (pass == 0 && a.kit.aside[option] > view.seconds) || (pass < 2 && stocked[option]) { continue }
			total += shares[i]
		}
		if total <= 0 { continue }
		draw := ai_roll(a) * total / 100
		for option, i in SCRIPT_KITS {
			if !reach[option] || (pass == 0 && a.kit.aside[option] > view.seconds) || (pass < 2 && stocked[option]) { continue }
			if draw < shares[i] {
				best, found = option, true
				break
			}
			draw -= shares[i]
		}
		if found { break }
	}
	// None within reach: he waits, drawing again on every pass, instead of
	// chasing a kit whose chain ends nowhere [O: verification runs, f_001
	// player 1, a garrison with no civilians, drew the spearman 42 times, each
	// time Blocked and set aside].
	if !found {
		a.kit.chosen = false
		a.kit.house, a.kit.step, a.kit.good = "", .Blocked, -1
		return
	}
	a.kit.target, a.kit.chosen = best, true
	a.kit.picks += 1
	a.kit.moved_at = view.seconds
	a.kit.scarce = ai_kit_scarce(view, best)
}

// SCRIPT_KIT_BUFFER: full kits of a warrior held (stores and barracks) at
// which his goods count as in stock (ai_kit_stocked). Guessed
// (docs/TO_MEASURE.md).
SCRIPT_KIT_BUFFER :: 3

// ai_kit_stocked: he holds SCRIPT_KIT_BUFFER full kits of the option. Its
// goods are not pursued: the barracks waits for recruits, not goods [O:
// verify9, barracks ended with 13-25 full kits of the warrior pursue-kit was
// still chasing, freeing workshops' men for it, while no recruit came;
// docs/research/ai/kit_chains_verify9.md].
// Only with a barracks that has its carrier: without one the kits held can
// arm nobody, and the warrior would wait in stock for good.
ai_kit_stocked :: proc(view: ^Player_View, option: Barracks_Option) -> bool {
	carried := false
	for &h in view.houses { if h.kind == .Barracks && h.workers > 0 { carried = true; break } }
	if !carried { return false }
	row := BARRACKS_ROWS[option]
	kits := max(int)
	for k in 0 ..< 2 {
		if row.good[k] >= 0 && row.count[k] > 0 { kits = min(kits, ai_kit_held(view, row.good[k]) / row.count[k]) }
	}
	return kits != max(int) && kits >= SCRIPT_KIT_BUFFER
}

// ai_staffing_held: no rule sends a man into the house: it would use up the
// pelts kept for a hunter's tent (ai_pelt_brake), or its good or sheep is gone
// (ai_land_dead). A workshop whose tools, shoes or military goods are plentiful
// keeps its man: once a master he rests there (workshop_has_enough, the
// engine's rule for every player) [O: the user keeps such buildings staffed]:
// demolish-exhausted gave a dead woodcutter's tent's men back and keep-staffed
// sent them in again, so it stood at 2-3 of 3 men [O: probe after verify19,
// f_005 seed 3]. A food house whose game or fish is out of view keeps
// ai_open_places' rule: game walks back in, and with this gate on them too the
// kits stalled more and men armed fell by a third [O: verify20 against base20].
// A dead house targeted for salvage that holds goods with nobody of its own
// to carry them out is not held: demolish-exhausted sends it one
// (ai_salvage_man).
ai_staffing_held :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) -> bool {
	if ai_land_dead(a, view, h.workplace) { return !ai_salvage_unmanned(view, h) }
	return ai_pelt_user_held(a, view, h)
}

// ai_kit_full: the stock holds the option's goods.
ai_kit_full :: proc(stock: ^House_Stock, option: Barracks_Option) -> bool {
	row := BARRACKS_ROWS[option]
	for k in 0 ..< 2 {
		if row.good[k] >= 0 && stock_units(stock, row.good[k]) < row.count[k] { return false }
	}
	return true
}

// ai_kit_held: units of the good in his houses (stores and barracks among
// them: view.goods counts every house).
ai_kit_held :: proc(view: ^Player_View, good: int) -> int {
	if good < 0 || good >= GOOD_TYPES { return 0 }
	return view.goods[good]
}

// ai_kit_good_steps: how far the good is from hand. 0 held; 1 a house of his
// with a worker makes it; 2 one stands without workers or is being built; 3
// the build window offers one; 4 one is unlocked by a master; else
// SCRIPT_KIT_UNREACHABLE.
ai_kit_good_steps :: proc(view: ^Player_View, good: int) -> int {
	if ai_kit_held(view, good) > 0 { return 0 }
	best := SCRIPT_KIT_UNREACHABLE
	for &h in view.houses {
		if !ai_producer_kind(h.kind) || good not_in h.stock.outgoing { continue }
		best = min(best, h.workers > 0 ? 1 : 2)
	}
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && good in row.outgoing { best = min(best, 2) }
	}
	for &r in view.menu { if ai_producer_kind(r.kind) && good in r.outgoing { best = min(best, 3) } }
	for &u in view.unlocks { if good in u.outgoing { best = min(best, 4) } }
	return best
}

// ai_producer_kind: houses of this kind make goods (stores, barracks and
// homes hold them).
ai_producer_kind :: proc(kind: Player_House_Kind) -> bool {
	return kind == .Workshop || kind == .Other
}

// ai_kit_producer: the house that makes the good, by name: the one of his
// with the most workers, else a site of it, else a row of the build window,
// else a house a master unlocks.
ai_kit_producer :: proc(view: ^Player_View, good: int) -> (name: string, ok: bool) {
	most := -1
	for &h in view.houses {
		if !ai_producer_kind(h.kind) || good not_in h.stock.outgoing || h.workers <= most { continue }
		name, most, ok = h.name, h.workers, true
	}
	if ok { return }
	for &s in view.sites {
		if row := ai_menu_row(view, s.house); row != nil && good in row.outgoing { return row.name, true }
	}
	for &r in view.menu { if ai_producer_kind(r.kind) && good in r.outgoing { return r.name, true } }
	for &u in view.unlocks { if good in u.outgoing { return u.house, true } }
	return "", false
}

// ai_kit_reachable: pursue-kit can work its way to the good, the whole chain
// followed back as ai_pursue_good would: held, or made by a house
// (ai_kit_producer) that ai_kit_house_reachable finds within reach [O: the
// Mayans, Vikings and Native Americans drew the swordsman again and again
// while his sword workshop's unlock had no trade house to learn it in, step
// Blocked; the user: "fix the chain check too"]. A good past
// SCRIPT_KIT_DEPTH counts as within reach (pursue-kit would not follow it
// further either), and so does one already found within reach (`proven`: the
// sword workshop and the smelter both take wood). A good met again on its own
// path (`path`) is a loop that holds none of it, out of reach: the hunter's
// tent costs the pelt it would bring [O: verification runs, the f_001
// garrison (no civilians, no wood, no pelt) drew every kit 42 times a game,
// each set aside at Material hunter_tent].
ai_kit_reachable :: proc(view: ^Player_View, good, depth: int, proven: ^Good_Mask, path: Good_Mask = {}) -> bool {
	if good < 0 || good >= GOOD_TYPES || depth > SCRIPT_KIT_DEPTH || good in proven^ || view.goods[good] > 0 { return true }
	if good in path { ai_kit_why(.Cycle, good); return false }
	name, ok := ai_kit_producer(view, good)
	if !ok { ai_kit_why(.No_Producer, good); return false }
	if !ai_kit_house_reachable(view, name, depth, proven, path + {good}) {
		ai_kit_why(.House, good)
		// A lock names no good of its own: the good its house makes.
		if ai_kit_reach_why.good < 0 { ai_kit_reach_why.good = good }
		return false
	}
	proven^ += {good}
	return true
}

// Kit_Reach_Why: where ai_kit_reachable last found a chain broken, for the
// trace (the deepest link first): the good and what failed there. Cycle: the
// good is needed on its own way (none held); No_Workers: he has no man who
// could take a barracks' kit (ai_pick_kit).
Kit_Reach_Fail :: enum u8 { None, No_Producer, House, Site_Material, Row_Material, Locked_No_Trade, Locked_Trade, Mastered_Not_Offered, Input, Cycle, No_Workers, No_Sheep }
Kit_Reach_Why :: struct {
	fail: Kit_Reach_Fail,
	good: int,
}
@(thread_local) ai_kit_reach_why: Kit_Reach_Why

// ai_kit_why records the first (deepest) break of the current reach test.
ai_kit_why :: proc(fail: Kit_Reach_Fail, good: int) {
	if ai_kit_reach_why.fail == .None { ai_kit_reach_why = {fail, good} }
}

// ai_kit_house_reachable: the house `name` within reach, in the order
// ai_pursue_house takes it: it stands; or it is being built and every
// material its sites still lack is held or within reach; or the build window
// offers it and every material it cannot be paid for is within reach
// (ai_kit_build); or, locked, the first master who unlocks it and is not yet
// made has a trade house (ai_kit_trade_house, not the house itself) within
// reach (a made master whose house the window still does not offer leaves it
// out of reach). And every good the house takes in (food and water aside) is
// within reach. `proven` and `path` as ai_kit_reachable's.
ai_kit_house_reachable :: proc(view: ^Player_View, name: string, depth: int, proven: ^Good_Mask, path: Good_Mask = {}) -> bool {
	// A shepherd's house with no sheep left on the map shears nothing, and its
	// trainee never becomes the master the weaving mill waits for (No_Sheep).
	shears := false
	for &h in view.houses { if h.name == name && ai_shears(h.jobs) { shears = true } }
	if r := ai_menu_named(view, name); r != nil && ai_shears(r.jobs) { shears = true }
	if shears && !player_view_any_sheep(view) { ai_kit_why(.No_Sheep, -1); return false }
	standing := false
	incoming: Good_Mask
	for &h in view.houses {
		if h.name == name && ai_producer_kind(h.kind) { standing = true; incoming += h.stock.incoming }
	}
	if !standing {
		building := false
		for &s in view.sites {
			r := ai_menu_row(view, s.house)
			if r == nil || r.name != name { continue }
			building = true
			incoming += r.incoming
			for slot in 0 ..< CONSTRUCTION_SLOTS {
				material := CONSTRUCTION_SLOT_GOODS[slot]
				if s.needed[slot] - s.delivered[slot] - s.used[slot] <= 0 || view.goods[material] > 0 { continue }
				// The first wood gatherer's site: its builders bring fallen
				// logs (ai_first_wood_hut).
				if material == GOOD_WOOD && ai_first_wood_site(view, r) { continue }
				if !ai_kit_reachable(view, material, depth + 1, proven, path) { ai_kit_why(.Site_Material, material); return false }
			}
		}
		if !building {
			if r := ai_menu_named(view, name); r != nil {
				incoming += r.incoming
				if !ai_affordable(view, r) && !ai_first_wood_hut(nil, view, r) {
					for slot in 0 ..< CONSTRUCTION_SLOTS {
						if r.needed[slot] <= 0 || ai_slot_spare(view, slot) >= r.needed[slot] { continue }
						material := CONSTRUCTION_SLOT_GOODS[slot]
						if !ai_kit_reachable(view, material, depth + 1, proven, path) { ai_kit_why(.Row_Material, material); return false }
					}
				}
			} else {
				locked, rows, mastered := false, 0, 0
				for &u in view.unlocks {
					if u.house != name { continue }
					rows += 1
					if job_set_has(view.mastered, u.job) { mastered += 1; continue }
					trade := ai_kit_trade_house(view, u.job)
					if trade == "" || trade == name { continue }
					if depth < SCRIPT_KIT_DEPTH && !ai_kit_house_reachable(view, trade, depth + 1, proven, path) { ai_kit_why(.Locked_Trade, -1); return false }
					locked = true
					incoming += u.incoming
					break
				}
				if !locked {
					ai_kit_why(mastered > 0 && mastered == rows ? .Mastered_Not_Offered : .Locked_No_Trade, -1)
					return false
				}
			}
		}
	}
	for input in incoming - {GOOD_FOOD, GOOD_WATER} {
		if !ai_kit_reachable(view, input, depth + 1, proven, path) { ai_kit_why(.Input, input); return false }
	}
	return true
}

// ai_first_wood_site: the row gathers wood and no house of his that does
// stands (its site's builders bring fallen logs, ai_first_wood_hut). A tribe's
// own woodcutter house counts through ai_house_row, as in ai_first_wood_hut.
ai_first_wood_site :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if good, gathers := player_view_land_good(view, row); !gathers || good != GOOD_WOOD { return false }
	for &h in view.houses {
		if other := ai_house_row(view, &h); other != nil {
			if good, gathers := player_view_land_good(view, other); gathers && good == GOOD_WOOD { return false }
		}
	}
	return true
}

// ai_pursue_good: one step toward the good (the house that makes it); true
// when an order was given. `material`: the good is a building material a
// house of the chain lacks, so its gatherer takes a full crew, and a second
// house of his row goes up once that crew is full.
@(private = "file")
ai_pursue_good :: proc(a: ^Script_Ai, view: ^Player_View, good, depth: int, visited: ^Good_Mask, material: bool) -> bool {
	if depth > SCRIPT_KIT_DEPTH || good < 0 || good >= GOOD_TYPES || good in visited^ { return false }
	visited^ += {good}
	name, ok := ai_kit_producer(view, good)
	if !ok {
		if a.kit.step == .None { a.kit.house, a.kit.step, a.kit.good = "", .Blocked, good }
		return false
	}
	return ai_pursue_house(a, view, name, good, depth, visited, material)
}

// ai_kit_note records where pursue-kit stopped, the first stop of the pass.
@(private = "file")
ai_kit_note :: proc(a: ^Script_Ai, name: string, step: Kit_Step, good: int) {
	if step == .Staff || step == .Build || a.kit.step == .None { a.kit.house, a.kit.step, a.kit.good = name, step, good }
}

// ai_pursue_house: one step toward the house `name` making `good`: staff it,
// supply its inputs, build it, or work the trade that unlocks it.
@(private = "file")
ai_pursue_house :: proc(a: ^Script_Ai, view: ^Player_View, name: string, good, depth: int, visited: ^Good_Mask, material: bool) -> bool {
	// Standing: the house of the row with the most workers. Not one whose good
	// is gone: it takes nobody and makes nothing, and stands only until it is
	// salvaged (demolish-exhausted); the kit waited at such a woodcutter's
	// tent as unstaffed [O: verify20, 534 minute samples].
	standing: ^Player_House_View
	for &h in view.houses {
		if h.name != name || !ai_producer_kind(h.kind) || ai_land_dead(a, view, h.workplace) { continue }
		if standing == nil || h.workers > standing.workers { standing = &h }
	}
	if standing != nil {
		h := standing
		n := h.workers + ai_queued(a, h.workplace)
		// A material: every house of the row up to its places; else one man.
		want := material ? h.places : 1
		if n < min(want, h.places) || material {
			before := len(a.orders)
			ai_keep_staffed(a, view, name, want, SCRIPT_KIT_RULE)
			if len(a.orders) > before { ai_kit_note(a, name, .Staff, good); return true }
			if n == 0 {
				// Nobody keep-staffed may move: the man with the trade from a
				// workshop that serves no kit (ai_kit_worker).
				if s := ai_kit_worker(a, view, h.jobs, h.workplace); s != nil && ai_send(a, view, s, h.workplace, h.jobs) {
					ai_kit_note(a, name, .Staff, good)
					return true
				}
				ai_kit_note(a, name, .Unstaffed, good)
				return false
			}
		}
		// Its inputs, where neither his stock nor the house holds any: first
		// a workshop outside the kit that uses the same good up gives up its
		// worker, then the good's own house.
		for input in 0 ..< GOOD_TYPES {
			if input not_in h.stock.incoming || input == GOOD_FOOD || input == GOOD_WATER { continue }
			if stock_units(&h.stock, input) > 0 || view.goods[input] > 0 { continue }
			if ai_kit_free_input(a, view, input) { return true }
			if ai_pursue_good(a, view, input, depth + 1, visited, false) { return true }
		}
		// A material still short with every house of the row full and none
		// being built: another of the row, but not of a gatherer's row while
		// one of it still has its good in reach (ai_gatherer_live, the user's
		// rule).
		if material && view.goods[good] <= 0 && !ai_gatherer_live(a, view, ai_menu_named(view, name)) {
			room, building := false, false
			for &o in view.houses { if o.name == name && !ai_land_dead(a, view, o.workplace) && o.workers + ai_queued(a, o.workplace) < o.places { room = true } }
			for &s in view.sites { if r := ai_menu_row(view, s.house); r != nil && r.name == name { building = true } }
			if !room && !building {
				if row := ai_menu_named(view, name); row != nil && ai_kit_build(a, view, row, good, depth, visited) { return true }
			}
		}
		ai_kit_note(a, name, .Making, good)
		return false
	}
	// Being built: its builders wait for what it still lacks.
	for &s in view.sites {
		row := ai_menu_row(view, s.house)
		if row == nil || row.name != name { continue }
		for slot in 0 ..< CONSTRUCTION_SLOTS {
			if s.needed[slot] - s.delivered[slot] - s.used[slot] <= 0 { continue }
			material_good := CONSTRUCTION_SLOT_GOODS[slot]
			if view.goods[material_good] > 0 { continue }
			if ai_pursue_good(a, view, material_good, depth + 1, visited, true) { return true }
		}
		return false
	}
	if row := ai_menu_named(view, name); row != nil { return ai_kit_build(a, view, row, good, depth, visited) }
	// Locked: the house where the master who unlocks it is made.
	for &u in view.unlocks {
		if u.house != name || job_set_has(view.mastered, u.job) { continue }
		trade := ai_kit_trade_house(view, u.job)
		if trade == "" || trade == name { continue }
		return ai_pursue_house(a, view, trade, -1, depth + 1, visited, false)
	}
	ai_kit_note(a, name, .Blocked, good)
	return false
}

// ai_kit_worker: a man pursue-kit may move to a house with these jobs when
// keep-staffed finds none: the nearest-listed free man with one of its
// trades, else the worker of a workshop that makes no food, no building
// material and neither good of the kit decided on (the shoemaker master for
// the leather workshop: he alone may tan, and his shoes are no kit) [O:
// autoplay f_005 seed 1, the Mayans' leather workshop stood unstaffed from
// minute 80 while their only shoemaker master stayed at his last]. nil for
// none.
ai_kit_worker :: proc(a: ^Script_Ai, view: ^Player_View, jobs: Job_Set, to: int) -> ^Player_Settler_View {
	row := BARRACKS_ROWS[a.kit.target]
	kit: Good_Mask
	for k in 0 ..< 2 { if row.good[k] >= 0 { kit += {row.good[k]} } }
	for &s in view.settlers {
		if !ai_available(a, &s) { continue }
		if job, _ := ai_trade_for(&s, jobs); job >= 0 { return &s }
	}
	// Not from a house the kit's chain needs (its goods or a master's trade):
	// one man went back and forth between the joiner's tent and the
	// shoemaker's workshop [O: autoplay f_005, verification runs].
	chain, masters := ai_kit_chain(view, a.kit.target)
	for &s in view.settlers {
		if !s.takes_workplace || s.studying || s.workplace < 0 || s.workplace == to || s.slot != .Worker { continue }
		if ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, jobs); job < 0 { continue }
		from := ai_house(view, s.workplace)
		if from == nil || ai_salvage_holds(view, from) { continue }
		// The man of a dead food house may go (ai_dead_food).
		if ai_dead_food(a, view, from) { return &s }
		if from.kind != .Workshop || ai_makes_food(from) || from.stock.outgoing & kit != {} { continue }
		if from.stock.outgoing & chain != {} || slice.contains(masters[:], from.name) || ai_makes_material(from) { continue }
		return &s
	}
	return nil
}

// ai_kit_trade_house: a house where the job is worked, his own first, else a
// row of the build window; "" for none.
ai_kit_trade_house :: proc(view: ^Player_View, job: int) -> string {
	for &h in view.houses { if ai_producer_kind(h.kind) && job_set_has(h.jobs, job) { return h.name } }
	for &r in view.menu { if ai_producer_kind(r.kind) && job_set_has(r.jobs, job) { return r.name } }
	// A house still locked itself, by a master of its own (the iron
	// smelter's works behind the iron miner master, the shoemaker's workshop
	// behind the hunter master): pursue-kit follows that lock in turn [O:
	// verification runs f_005, the Vikings' armourer's forge and leather
	// workshop sat two locks deep and counted as out of reach all game].
	for &u in view.unlocks { if job_set_has(u.jobs, job) && !job_set_has(view.mastered, u.job) { return u.house } }
	return ""
}

// ai_kit_build places a site of the row, out to the far rings; when it cannot
// be paid for, the materials it lacks are pursued instead, and when its
// inputs are made nowhere, those.
@(private = "file")
ai_kit_build :: proc(a: ^Script_Ai, view: ^Player_View, row: ^Player_Menu_House, good, depth: int, visited: ^Good_Mask) -> bool {
	if ai_retrying(a, view, row.house) { ai_kit_note(a, row.name, .Retrying, good); return false }
	if !ai_affordable(view, row) && !ai_first_wood_hut(a, view, row) {
		for slot in 0 ..< CONSTRUCTION_SLOTS {
			if row.needed[slot] <= 0 || ai_slot_spare(view, slot) >= row.needed[slot] { continue }
			if ai_pursue_good(a, view, CONSTRUCTION_SLOT_GOODS[slot], depth + 1, visited, true) { return true }
		}
		ai_kit_note(a, row.name, .Material, good)
		return false
	}
	if !ai_supplied(view, row) {
		made: Good_Mask
		for &h in view.houses { made += h.stock.outgoing }
		for input in 0 ..< GOOD_TYPES {
			if input not_in row.incoming || input == GOOD_FOOD || view.goods[input] > 0 || input in made { continue }
			if ai_pursue_good(a, view, input, depth + 1, visited, false) { return true }
		}
	}
	if ai_producer_kind(row.kind) && !ai_anyone_for(a, view, row.jobs) && ai_kit_worker(a, view, row.jobs, -1) == nil {
		ai_kit_note(a, row.name, .Unstaffed, good)
		return false
	}
	before := a.refused
	if ai_place(a, view, row, true) { ai_kit_note(a, row.name, .Build, good); return true }
	// The refusal ai_place counted: a search that failed now or lately is
	// Retrying, any other (the site limit, a reserved spot, the pelt reserve,
	// room left in a food house) Refused with its reason.
	step, refusal := Kit_Step.Retrying, Place_Refusal.Retrying
	for r in Place_Refusal {
		if a.refused[r] > before[r] {
			if r != .Retrying && r != .No_Site { step, refusal = .Refused, r }
			break
		}
	}
	// ai_kit_note keeps a step that is not Staff or Build only as the pass's
	// first.
	if step == .Refused && a.kit.step == .None { a.kit.refusal = refusal }
	ai_kit_note(a, row.name, step, good)
	return false
}

// A man who grew up may be sent to the army for this long [A].
SCRIPT_DRAFT_WAIT :: 60.0

// draft: the user's rule. While the staffed food houses feed more people than
// he has (ai_feeds_more) and no food house waits for staff, a boy who grows up
// is sent to a barracks with a carrier and more kits than recruits inside or
// on their way, before any staffing rule sees him. Otherwise, or after
// SCRIPT_DRAFT_WAIT, he is left to them.
@(private = "file")
ai_draft :: proc(a: ^Script_Ai, view: ^Player_View) {
	for i := len(a.boys) - 1; i >= 0; i -= 1 {
		s := ai_settler(view, a.boys[i])
		if s != nil && !s.adult { continue }
		if s != nil { append(&a.new_adults, Script_Rest{settler = s.settler, until = view.seconds + SCRIPT_DRAFT_WAIT}) }
		unordered_remove(&a.boys, i)
	}
	for &s in view.settlers {
		if s.adult || s.female || slice.contains(a.boys[:], s.settler) { continue }
		append(&a.boys, s.settler)
	}
	for i := len(a.new_adults) - 1; i >= 0; i -= 1 {
		s := ai_settler(view, a.new_adults[i].settler)
		if s == nil || view.seconds > a.new_adults[i].until || s.female || s.job != CIVILIAN_JOB || (s.workplace >= 0 && s.slot != .Visitor) {
			unordered_remove(&a.new_adults, i)
			continue
		}
		if !ai_available(a, s) || !ai_recruit_fit(s) || !ai_feeds_more(a, view) || ai_food_holds_free_men(a, view) { continue }
		barracks := ai_draft_barracks(a, view)
		if barracks < 0 { continue }
		append(&a.orders, Command_Assign_Workplace{settler = s.settler, workplace = barracks})
		a.recruits += 1
		a.drafted += 1
		ai_note_recruit(a, s.settler)
		unordered_remove(&a.new_adults, i)
	}
}

// ai_note_recruit records a man sent to a barracks, once (a.recruited).
ai_note_recruit :: proc(a: ^Script_Ai, settler: int) {
	if !slice.contains(a.recruited[:], settler) { append(&a.recruited, settler) }
}

// ai_draft_barracks: a barracks of his with a carrier that holds more full
// kits than recruits inside it or sent to it; -1 when none.
@(private = "file")
ai_draft_barracks :: proc(a: ^Script_Ai, view: ^Player_View) -> int {
	for &h in view.houses {
		if h.kind != .Barracks || h.workers == 0 { continue }
		kits := 0
		for option in ([]Barracks_Option{.Swordsman_1, .Spearman_1, .Archer_1}) {
			row := BARRACKS_ROWS[option]
			n := max(int)
			for k in 0 ..< 2 {
				if row.good[k] >= 0 && row.count[k] > 0 { n = min(n, stock_units(&h.stock, row.good[k]) / row.count[k]) }
			}
			if n != max(int) { kits += n }
		}
		// Recruits inside or ordered this turn, and those on their way to a
		// barracks (which one is not known: counted for each).
		waiting := ai_queued(a, h.workplace) + ai_recruits_walking(view)
		for &s in view.settlers {
			if s.in_house == h.workplace && s.class != .Soldier && s.workplace != h.workplace { waiting += 1 }
		}
		if kits > waiting { return h.workplace }
	}
	return -1
}

@(private = "file")
ai_barracks_carrier_from_work :: proc(a: ^Script_Ai, view: ^Player_View, h: ^Player_House_View) {
	best: ^Player_Settler_View
	best_d := max(int)
	for &s in view.settlers {
		if ai_free(&s) || s.workplace < 0 || s.slot != .Worker || s.studying || ai_reserved(a, s.settler) || ai_named(a, s.settler) { continue }
		if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
		from := ai_house(view, s.workplace)
		if from == nil || from.kind != .Workshop || ai_makes_food(from) { continue }
		if ai_kept(a, from) && !ai_kept_spare(a, from) { continue }
		if !ai_may_leave(a, view, from, s.settler) { continue }
		if d := ai_distance(s.x, s.y, h.x, h.y); d < best_d { best, best_d = &s, d }
	}
	if best != nil { ai_send(a, view, best, h.workplace, h.jobs) }
}

// The original's Attack task engages hostiles within 18 cells of each soldier
// (0x4608b9, docs/research/ai/computer_player.md §5.4) and splits its army
// every 10 s (§5.3). After an army falls back, the next waits 2 minutes [A].
SCRIPT_WAR_REACH :: 18
SCRIPT_WAR_DECIDE :: 10.0
SCRIPT_WAR_REST :: 120.0
// How long a sighting of an army's worth of foreign soldiers keeps his men at
// home (ai_watch_threat): soldiers eating or asleep in a house are not seen
// [A].
SCRIPT_THREAT_HOLD :: 60.0
// The defence an army weighs is what stands within this many cells of the
// house it goes for [A: counting a player's whole army made every army on
// f_010 too weak to set out, 7 against 13-30].
SCRIPT_WAR_LOCAL :: 25
// ChangeDiplomacy's categories are 30 enemy, 50 neutral, 70 friend (§2.2);
// combat.yaml's enemy line is 30.
SCRIPT_FRIEND_AT_LEAST :: 70
// A soldier whose order ends this many times without him on it leaves the
// army [A].
SCRIPT_WAR_TRIES :: 5

// ai_soldier_rank: what a soldier counts for in an army: his rank, I to III;
// the tribes' warriors count as rank I [A: rank as strength].
ai_soldier_rank :: proc(job: int) -> int {
	switch job {
	case 80, 83, 86: return 2
	case 81, 84, 87: return 3
	}
	return 1
}

ai_in_army :: proc(a: ^Script_Ai, settler: int) -> bool {
	if !a.war.active { return false }
	for w in a.war.soldiers { if w.settler == settler { return true } }
	return false
}

// ai_base: the middle of his houses; false with none.
ai_base :: proc(view: ^Player_View) -> (x, y: int, ok: bool) {
	if len(view.houses) == 0 { return 0, 0, false }
	for &h in view.houses { x += h.x; y += h.y }
	return x / len(view.houses), y / len(view.houses), true
}

// ai_houseless: he has no house left (sites do not count). His army does not
// stop (the user's rule): no food rule, no getting ready, nobody kept home,
// no rest between wars, and hunger or tiredness takes nobody out of it
// (ai_attack, ai_war_prepare, ai_war_step).
ai_houseless :: proc(view: ^Player_View) -> bool {
	return len(view.houses) == 0
}

// ai_war_rest: how long the next army waits after one ends: SCRIPT_WAR_REST,
// none while he is houseless.
ai_war_rest :: proc(view: ^Player_View) -> f64 {
	return ai_houseless(view) ? 0 : SCRIPT_WAR_REST
}

// ai_soldiers_middle: the middle of his soldiers on the map (none inside a
// house); false with none.
ai_soldiers_middle :: proc(view: ^Player_View) -> (x, y: int, ok: bool) {
	n := 0
	for &s in view.settlers {
		if s.class != .Soldier || s.inside { continue }
		x += s.x
		y += s.y
		n += 1
	}
	if n == 0 { return 0, 0, false }
	return x / n, y / n, true
}

// ai_war_fit: a soldier of his on the map, free (no house, no errand, no
// order this turn), fed and rested enough to march (the army tops him up
// before it sets out, ai_war_prepare).
ai_war_fit :: proc(a: ^Script_Ai, s: ^Player_Settler_View) -> bool {
	if s.class != .Soldier || s.inside || s.workplace >= 0 || s.errand != .None { return false }
	if s.needs[.Food] < SCRIPT_KIT_FIT || s.needs[.Sleep] < SCRIPT_KIT_FIT { return false }
	return !ai_named(a, s.settler) && !ai_on_kit(a, s.settler)
}

// ai_watch_threat: someone could strike back while a player who is not his
// friend (the mission's diplomacy, 70) has an army's worth of soldiers on the
// map by his own measure (attack-min, two at least); remembered for
// SCRIPT_THREAT_HOLD, as soldiers inside a house are not seen (view.others).
ai_watch_threat :: proc(a: ^Script_Ai, view: ^Player_View) {
	need := max(a.sn[.Attack_Min], 2)
	counts: [COMBAT_PLAYERS]int
	for &o in view.others {
		if o.class != .Soldier || o.player < 0 || o.player >= COMBAT_PLAYERS || o.player == view.player { continue }
		if view.attitude[o.player] >= SCRIPT_FRIEND_AT_LEAST { continue }
		counts[o.player] += 1
		if counts[o.player] >= need {
			a.war.threat_until = max(a.war.threat_until, view.seconds + SCRIPT_THREAT_HOLD)
			return
		}
	}
}

// ai_target_house: the target player's house nearest his base; -1.
ai_target_house :: proc(view: ^Player_View, target, bx, by: int) -> int {
	best, best_d := -1, max(int)
	for &h in view.foreign_houses {
		if h.player != target { continue }
		if d := ai_distance(h.x, h.y, bx, by); d < best_d { best, best_d = h.workplace, d }
	}
	return best
}

// attack: the user's rule. No war and no attack during the peace treaty
// (the game's, combat.yaml peace_minutes; view.peace). After it, every 10 s, his fit soldiers on
// the map except the defend-keep nearest home (none while nobody could strike
// back, ai_watch_threat) form an army when there are attack-min of them; its strength is their ranks summed. Against each other
// player with a house he can see, the defence he can see is that player's
// soldiers on the map (by rank) near the house it would go for, plus the
// archers stationed in his towers there at guard-bonus percent. The army goes for the
// weakest such player it is attack-ratio percent as strong as (on a tie the one
// with more houses, then the nearer; one with no defence there is the weakest),
// when the food would feed it: the store meals that take each
// soldier over 85 % food. It
// first gets ready (ai_war_prepare: each soldier sleeps, then
// eats until his food is over 85 %), then picks its target
// again with the soldiers it has left and sets out, declaring war first as the
// original does (0x45f640). Each soldier
// then attacks a soldier of the target, or a hostile one, within 18 cells of
// him, else the target's house nearest his base (the Attack task, §5.4). A
// soldier who goes hungry or tired, goes into a house or takes another order
// leaves the army; at half its starting strength, or one man, it falls back
// home, and the next army waits SCRIPT_WAR_REST. Once nothing that can hurt
// it is left there (or was none), it kills the target's people and tears down
// his whole base (ai_war_raze). With no house of his left, his soldiers' middle
// stands for his base: the war goes on from where they are, and "home" is
// there [O: the user saw Player 1's army stand idle in Player 0's base, with
// a war on it, once Player 1's houses and civilians were all killed: the war
// was stepped only while he had a base]. And it does not stop (the user's
// rule, ai_houseless): every free soldier on the map joins, however hungry or
// tired, none stays home, and the food rule does not hold it back.
@(private = "file")
ai_attack :: proc(a: ^Script_Ai, view: ^Player_View) {
	if view.peace || view.player < 0 || view.player >= COMBAT_PLAYERS { return }
	ai_watch_threat(a, view)
	bx, by, has_base := ai_base(view)
	if !has_base { bx, by, has_base = ai_soldiers_middle(view) }
	if !has_base { return }
	if a.war.active { ai_war_step(a, view, bx, by); return }
	if view.seconds < a.war.next_decide { return }
	a.war.next_decide = view.seconds + SCRIPT_WAR_DECIDE
	houseless := ai_houseless(view)
	Field :: struct { s: ^Player_Settler_View, d: int }
	field := make([dynamic]Field, context.temp_allocator)
	for &s in view.settlers {
		fit := ai_war_fit(a, &s)
		// Houseless: free is enough; there is no food or bed of his to wait for.
		if houseless {
			fit = s.class == .Soldier && !s.inside && s.workplace < 0 && s.errand == .None && !ai_named(a, s.settler) && !ai_on_kit(a, s.settler)
		}
		if fit { append(&field, Field{&s, ai_distance(s.x, s.y, bx, by)}) }
	}
	slice.sort_by(field[:], proc(l, r: Field) -> bool { return l.d < r.d })
	// Two at least: a one-man army falls back at once (ai_war_step).
	need := max(a.sn[.Attack_Min], 2)
	keep := min(max(a.sn[.Defend_Keep], 0), len(field))
	// Nobody who could strike back (ai_watch_threat): nobody stays home [O:
	// the user's game on f_005 at 854:37, the Mayans held 15 soldiers to the
	// Vikings' none, 11 of them archers in towers; the other 4 were all the
	// field, 2 stayed home and 2 were too few for an army, so none set out].
	none_kept := keep > 0 && view.seconds >= a.war.threat_until
	if none_kept { keep = 0 }
	// No home to keep.
	if houseless { keep = 0 }
	army := field[keep:]
	if len(army) < need { return }
	strength := 0
	for f in army { strength += ai_soldier_rank(f.s.job) }
	best := ai_war_target(a, view, strength, bx, by)
	if best < 0 { return }
	// Not enough food to feed the army: no attack (the user's rule), but for
	// one with no house, who has no food to keep.
	meals := 0
	for f in army { meals += ai_war_meals(f.s.needs[.Food]) }
	if !houseless && meals > ai_soldier_food(view) {
		a.food_short += 1
		return
	}
	if none_kept { a.none_kept += 1 }
	clear(&a.war.soldiers)
	clear(&a.war.no_way)
	a.war.active, a.war.target, a.war.strength = true, best, strength
	a.war.preparing, a.war.prep_since = true, view.seconds
	for f in army { append(&a.war.soldiers, Script_Warrior{settler = f.s.settler}) }
	ai_war_step(a, view, bx, by)
}

// ai_war_target: the player an army of this strength goes for (ai_attack); -1
// for none. Only the closest enemy base (the user's rule: "the bots should
// always only attack the closest enemy base"): the player not his friend whose
// house nearest his base is nearest, or with no house left, whose nearest
// adult is; none when the army is too weak for that one, though a farther
// player may be weaker. A player out of walking reach is passed over for
// SCRIPT_WAR_UNREACHABLE. A defeated player's houses standing with nobody of
// his left are a target too, so they are torn down (the user: "be better with
// clearing out remaining buildings of defeated foes"); before, a player with
// nobody on the map was none, and his houses stood for good.
@(private = "file")
ai_war_target :: proc(a: ^Script_Ai, view: ^Player_View, strength, bx, by: int) -> int {
	near, near_d, hx, hy := -1, max(int), 0, 0
	for p in 0 ..< COMBAT_PLAYERS {
		// A friend (the mission's diplomacy, 70) is never attacked.
		if p == view.player || view.attitude[p] >= SCRIPT_FRIEND_AT_LEAST || view.seconds < a.war.unreachable[p] { continue }
		// The house the army would go for; with no house left, the nearest of
		// his adults (the user's rule: they are killed too). Children cannot
		// be struck.
		px, py, pd := 0, 0, max(int)
		if house := ai_target_house(view, p, bx, by); house >= 0 {
			for &h in view.foreign_houses { if h.workplace == house { px, py, pd = h.x, h.y, ai_distance(h.x, h.y, bx, by) } }
		} else {
			for &o in view.others {
				if !ai_war_victim(&o, p) { continue }
				if d := ai_distance(o.x, o.y, bx, by); d < pd { px, py, pd = o.x, o.y, d }
			}
		}
		if pd < near_d { near, near_d, hx, hy = p, pd, px, py }
	}
	if near < 0 { return -1 }
	// What the army would meet: his soldiers within SCRIPT_WAR_LOCAL cells of
	// that house (or adult), and the archers stationed in his towers there.
	defence := 0
	for &o in view.others {
		if o.player == near && o.class == .Soldier && max(abs(o.x - hx), abs(o.y - hy)) <= SCRIPT_WAR_LOCAL { defence += ai_soldier_rank(o.job) }
	}
	// A tower does no harm by itself; the archers in it shoot from safety
	// (they cannot be hit), so they count guard-bonus percent (the user's
	// rule).
	for &h in view.foreign_houses {
		if h.player == near && max(abs(h.x - hx), abs(h.y - hy)) <= SCRIPT_WAR_LOCAL { defence += h.guards * a.sn[.Guard_Bonus] / 100 }
	}
	// Nothing there that can hurt him: the army finds no defender and tears
	// the base down (ai_war_raze, the user's rule).
	if strength * 100 < a.sn[.Attack_Ratio] * defence { return -1 }
	return near
}

// SCRIPT_WAR_SLEPT: the sleep (percent) a soldier wakes with that counts as
// full: his nap fills it, but one needs tick (15 s) takes it to 99 [A].
// SCRIPT_WAR_FED: the food a soldier must have been over before the army sets
// out (the user's rule). SCRIPT_WAR_PREPARE: seconds an army waits for its last
// soldier to be ready; SCRIPT_WAR_PREP_WAIT: seconds before a soldier whose
// nap or meal has not begun is sent again [A].
SCRIPT_WAR_SLEPT :: 99
SCRIPT_WAR_FED :: 85
SCRIPT_WAR_PREPARE :: 240.0
SCRIPT_WAR_PREP_WAIT :: 6.0
// A store meal: +2000 food of 10000 (docs/NEEDS.md).
SCRIPT_WAR_MEAL :: 20

// ai_war_meals: the store meals that take a soldier with this food (percent)
// over SCRIPT_WAR_FED.
ai_war_meals :: proc(food: int) -> int {
	if food > SCRIPT_WAR_FED { return 0 }
	return (SCRIPT_WAR_FED - food) / SCRIPT_WAR_MEAL + 1
}

// ai_soldier_food: the food his soldiers can eat: in stores and in the houses
// that give food out (a home's pantry is the family's).
ai_soldier_food :: proc(view: ^Player_View) -> int {
	n := 0
	for &h in view.houses {
		if h.stock.storage || GOOD_FOOD in h.stock.outgoing { n += stock_units(&h.stock, GOOD_FOOD) }
	}
	return n
}

// ai_soldier_food_door: the door of the house nearest (x, y) holding food a
// soldier can eat; false with none.
ai_soldier_food_door :: proc(view: ^Player_View, x, y: int) -> (dx, dy: int, ok: bool) {
	best, best_d := -1, max(int)
	for &h in view.houses {
		if !h.stock.storage && GOOD_FOOD not_in h.stock.outgoing { continue }
		if stock_units(&h.stock, GOOD_FOOD) == 0 { continue }
		if d := ai_distance(x, y, h.x, h.y); d < best_d { best, best_d = h.workplace, d }
	}
	if best < 0 { return 0, 0, false }
	return player_view_door(view, best)
}

// ai_war_call_off: the army getting ready breaks up where it stands; the next
// is not formed for ai_war_rest.
@(private = "file")
ai_war_call_off :: proc(a: ^Script_Ai, view: ^Player_View) {
	w := &a.war
	a.prep_seconds += view.seconds - w.prep_since
	clear(&w.soldiers)
	w.active, w.preparing = false, false
	w.next_decide = view.seconds + ai_war_rest(view)
}

// ai_war_prepare: an army gets ready before it sets out (the user's rule:
// every soldier it will send is sent to sleep; once he wakes with full sleep
// he goes to eat; once every one has been over 85 % food, the attack starts).
// Each soldier is sent to sleep, however rested; once seen asleep and awake
// again with full sleep (a soldier's nap fills it, docs/NEEDS.md) he eats at
// the nearest house with food (sent to its door), meal after meal (+20 %
// each), until his food is over SCRIPT_WAR_FED
// (one already over it after his nap eats nothing). The bars need only get
// there one after the other, not stay (the user's rule): his sleep may fall
// while he eats, his food while he waits for the others, and each army sends
// its soldiers to sleep again. One who leaves the map, is no soldier now or is
// stationed in a house leaves the army. If the food left would not give its
// soldiers the meals they still need, the attack is called off (the user's
// rule: no attack the food cannot feed); so it is when not all are ready
// after SCRIPT_WAR_PREPARE. Once all
// are, it picks its target again (ai_war_target) and sets out, declaring war
// first; with fewer than attack-min (two at least) or no player weak enough,
// it breaks up.
@(private = "file")
ai_war_prepare :: proc(a: ^Script_Ai, view: ^Player_View, bx, by: int) {
	w := &a.war
	ready, meals := 0, 0
	for i := len(w.soldiers) - 1; i >= 0; i -= 1 {
		warrior := &w.soldiers[i]
		s := ai_settler(view, warrior.settler)
		if s == nil || s.class != .Soldier || s.workplace >= 0 {
			ordered_remove(&w.soldiers, i)
			continue
		}
		// Houseless: no food or bed of his to get ready with; he sets out as
		// he is (ai_houseless).
		if ai_houseless(view) { warrior.prep = .Ready }
		// Asleep, eating, in a house, ordered this turn or just sent.
		busy := s.errand != .None || s.inside || ai_named(a, s.settler) || view.seconds < warrior.prep_wait
		if s.errand == .Sleep { warrior.napped = true }
		if warrior.prep == .Sleep && !busy && warrior.napped && s.needs[.Sleep] >= SCRIPT_WAR_SLEPT { warrior.prep = .Eat }
		if warrior.prep == .Eat && !busy && s.needs[.Food] > SCRIPT_WAR_FED { warrior.prep = .Ready }
		if warrior.prep == .Ready {
			ready += 1
			continue
		}
		meals += ai_war_meals(s.needs[.Food])
	}
	// Too little food for the meals its soldiers still need: no attack (the
	// user's rule). Not all ready in time: none either.
	if meals > ai_soldier_food(view) {
		ai_war_call_off(a, view)
		a.called_off += 1
		return
	}
	if ready < len(w.soldiers) && view.seconds - w.prep_since >= SCRIPT_WAR_PREPARE {
		ai_war_call_off(a, view)
		a.disbanded += 1
		return
	}
	for &warrior in w.soldiers {
		if warrior.prep == .Ready || view.seconds < warrior.prep_wait { continue }
		s := ai_settler(view, warrior.settler)
		if s.errand != .None || s.inside || ai_named(a, s.settler) { continue }
		if warrior.prep == .Sleep {
			append(&a.orders, Command_Sleep{settler = s.settler})
		} else {
			// To the door of the nearest house with food he can eat: from where
			// he stands the food search reaches only so far [O: probe, f_010
			// seed 1, player 2 held 62-74 food for 15-22 meals, but 2-4 of
			// his soldiers stood 54-55 cells from it].
			ex, ey := s.x, s.y
			if dx, dy, ok := ai_soldier_food_door(view, s.x, s.y); ok { ex, ey = dx, dy }
			append(&a.orders, Command_Eat{settler = s.settler, x = ex, y = ey})
		}
		warrior.prep_wait = view.seconds + SCRIPT_WAR_PREP_WAIT
	}
	if ready < len(w.soldiers) { return }
	strength := 0
	for &warrior in w.soldiers {
		if s := ai_settler(view, warrior.settler); s != nil { strength += ai_soldier_rank(s.job) }
	}
	a.prep_seconds += view.seconds - w.prep_since
	w.preparing = false
	target := -1
	if len(w.soldiers) >= max(a.sn[.Attack_Min], 2) { target = ai_war_target(a, view, strength, bx, by) }
	if target < 0 {
		// They stay where they are; idle soldiers are seen to as before.
		clear(&w.soldiers)
		w.active = false
		w.next_decide = view.seconds + SCRIPT_WAR_DECIDE
		a.disbanded += 1
		return
	}
	if !view.hostile_to[target] {
		append(&a.orders, Command_Declare_War{target = target})
		a.wars += 1
	}
	w.target, w.strength = target, strength
	w.house = ai_target_house(view, target, bx, by)
	a.armies += 1
	ai_war_step(a, view, bx, by)
}

@(private = "file")
ai_war_step :: proc(a: ^Script_Ai, view: ^Player_View, bx, by: int) {
	w := &a.war
	if w.preparing { ai_war_prepare(a, view, bx, by); return }
	// Houseless, hunger or tiredness takes nobody out of the army: he has no
	// food or bed to go to (ai_houseless).
	weary := !ai_houseless(view)
	strength := 0
	for i := len(w.soldiers) - 1; i >= 0; i -= 1 {
		s := ai_settler(view, w.soldiers[i].settler)
		// One whose order keeps ending without him reaching it (a door he
		// cannot walk to) leaves the army too.
		if s == nil || s.class != .Soldier || s.inside || s.workplace >= 0 || s.errand != .None || ai_named(a, s.settler) ||
		   weary && (s.needs[.Food] < SCRIPT_EAT_BELOW || s.needs[.Sleep] < SCRIPT_SLEEP_BELOW) || w.soldiers[i].tries > SCRIPT_WAR_TRIES {
			// A soldier who leaves the army on the enemy's ground (not inside,
			// not eating or sleeping) goes home now; otherwise he stays there
			// with no order and the enemy's towers shoot him [O: autoplay, the
			// Native soldiers stood in the Mayan base after a battle].
			if s != nil && s.class == .Soldier && !s.inside && s.workplace < 0 && s.errand == .None && !ai_named(a, s.settler) {
				append(&a.orders, Command_Go_To{settler = s.settler, x = bx, y = by})
			}
			ordered_remove(&w.soldiers, i)
			continue
		}
		strength += ai_soldier_rank(s.job)
	}
	standing := false
	hx, hy := 0, 0
	for &h in view.foreign_houses {
		if h.workplace == w.house && h.player == w.target { standing, hx, hy = true, h.x, h.y }
	}
	if !standing {
		w.house = ai_target_house(view, w.target, bx, by)
		for &h in view.foreign_houses { if h.workplace == w.house { hx, hy = h.x, h.y } }
	}
	beaten := len(w.soldiers) < 2 || strength * 2 <= w.strength
	// The army's middle.
	cx, cy := 0, 0
	for &warrior in w.soldiers {
		s := ai_settler(view, warrior.settler)
		cx += s.x
		cy += s.y
	}
	if len(w.soldiers) > 0 { cx, cy = cx / len(w.soldiers), cy / len(w.soldiers) }
	// What can hurt it (the user's rule): his soldiers (or any hostile one) and
	// his houses with archers in them; his other people and houses are left
	// alone. Near: within SCRIPT_WAR_REACH of the army's middle. Goal: the one
	// nearest the army within SCRIPT_WAR_LOCAL of the house it went for.
	near_soldier, near_house := false, false
	goal_x, goal_y, goal_d, has_goal := 0, 0, max(int), false
	for &o in view.others {
		if o.class != .Soldier || (o.player != w.target && !o.hostile) { continue }
		if max(abs(o.x - cx), abs(o.y - cy)) <= SCRIPT_WAR_REACH { near_soldier = true }
		if o.player != w.target || w.house < 0 || max(abs(o.x - hx), abs(o.y - hy)) > SCRIPT_WAR_LOCAL { continue }
		if d := ai_distance(o.x, o.y, cx, cy); d < goal_d { goal_x, goal_y, goal_d, has_goal = o.x, o.y, d, true }
	}
	for &h in view.foreign_houses {
		if h.player != w.target || h.guards == 0 { continue }
		if max(abs(h.x - cx), abs(h.y - cy)) <= SCRIPT_WAR_REACH { near_house = true }
		if w.house < 0 || max(abs(h.x - hx), abs(h.y - hy)) > SCRIPT_WAR_LOCAL { continue }
		if d := ai_distance(h.x, h.y, cx, cy); d < goal_d {
			goal_d, has_goal = d, true
			goal_x, goal_y = ai_house_goal(view, &h)
		}
	}
	if !beaten && !near_soldier && !near_house && !has_goal {
		// Won: the defenders are gone. The army kills the target's people and
		// tears his base down, house after house, until nothing is left; a
		// soldier of his who comes near is fought first, as above [O: the
		// user: if an attack destroys all the defending soldiers, the
		// attackers should start destroying the whole enemy base; and, asked
		// whether armies should kill civilians so a faction can be
		// eliminated: yes].
		if ai_war_raze(a, view, cx, cy) { return }
	}
	if beaten || (!near_soldier && !near_house && !has_goal) {
		// Beaten, or won with nothing of the base left to tear down (or none
		// of it within walking reach): home.
		if beaten { a.retreats += 1 }
		for s in w.soldiers { append(&a.orders, Command_Go_To{settler = s.settler, x = bx, y = by}) }
		clear(&w.soldiers)
		w.active, w.has_rally = false, false
		w.next_decide = view.seconds + ai_war_rest(view)
		return
	}
	if near_soldier || near_house {
		ai_war_fight(a, view, cx, cy)
		w.has_rally = false
		return
	}
	if !ai_war_march(a, view, cx, cy, goal_x, goal_y) {
		// No way there on foot: home, and that player is left alone a while.
		w.unreachable[w.target] = view.seconds + SCRIPT_WAR_UNREACHABLE
		for s in w.soldiers { append(&a.orders, Command_Go_To{settler = s.settler, x = bx, y = by}) }
		clear(&w.soldiers)
		w.active, w.has_rally = false, false
		w.next_decide = view.seconds + ai_war_rest(view)
	}
}

// SCRIPT_WAR_GROUP: the cells round the rally point within which a soldier
// counts as there; SCRIPT_WAR_LEG: how far each leg goes; SCRIPT_WAR_LEG_WAIT:
// seconds the army waits at a rally point for the slowest before the next leg
// [A: about four walks of a leg].
SCRIPT_WAR_GROUP :: 4
SCRIPT_WAR_LEG :: 12
SCRIPT_WAR_LEG_WAIT :: 60.0

// ai_war_fight: each soldier of the army attacks the nearest of the target's
// soldiers (or a hostile one) within SCRIPT_WAR_REACH of the army's middle,
// else the nearest of his houses with archers in it there. The order he holds
// stands while he is still on it; one that ended on its own (the target hid,
// the walk failed, he gave up) is given again, counted in tries.
@(private = "file")
ai_war_fight :: proc(a: ^Script_Ai, view: ^Player_View, cx, cy: int) {
	w := &a.war
	for &warrior in w.soldiers {
		s := ai_settler(view, warrior.settler)
		order: type_of(warrior.order) = .None
		target, best_d := -1, max(int)
		for &o in view.others {
			if o.class != .Soldier || (o.player != w.target && !o.hostile) || max(abs(o.x - cx), abs(o.y - cy)) > SCRIPT_WAR_REACH { continue }
			if d := ai_distance(o.x, o.y, s.x, s.y); d < best_d { order, target, best_d = .Creature, o.settler, d }
		}
		if target < 0 {
			for &h in view.foreign_houses {
				if h.player != w.target || h.guards == 0 || max(abs(h.x - cx), abs(h.y - cy)) > SCRIPT_WAR_REACH { continue }
				if d := ai_distance(h.x, h.y, s.x, s.y); d < best_d { order, target, best_d = .House, h.workplace, d }
			}
		}
		if target < 0 { continue }
		// A refused order (ai_note_refusals clears it) counts as the same.
		same := warrior.target == target && (warrior.order == order || warrior.order == .None)
		if same && s.fighting { continue }
		warrior.tries = same ? warrior.tries + 1 : 0
		if order == .Creature {
			append(&a.orders, Command_Attack{settler = warrior.settler, target = target})
		} else {
			append(&a.orders, Command_Attack_House{settler = warrior.settler, workplace = target})
		}
		warrior.order, warrior.target = order, target
		a.attacks += 1
	}
}

// ai_war_victim: one of the target's people the army kills once his defenders
// are gone: an adult on the map (children cannot be struck, combat.yaml
// targets.children, 0x415b8c).
ai_war_victim :: proc(o: ^Player_Foreign_Settler, target: int) -> bool {
	return o.player == target && (o.class == .Man || o.class == .Woman)
}

// ai_war_raze: the army destroys the target (the user's rules: his whole base
// once the defenders are gone, and his people killed too): each soldier attacks
// the nearest of his people (ai_war_victim) within SCRIPT_WAR_REACH of the
// army's middle, else the nearest of his houses there, sites too; with none
// there the army marches to the door of the house nearest its middle
// (ai_war_march), passing over one no soldier of it can walk to (`no_way`) for
// the next, and with no house left to the nearest of his people. The original's
// Attack task hits a hostile house at its task cell first [V 0x4608b9,
// research/ai/computer_player.md §5.4]. False when nothing of his is left, or
// none of it can be walked to (that player then counts as out of reach for
// SCRIPT_WAR_UNREACHABLE).
@(private = "file")
ai_war_raze :: proc(a: ^Script_Ai, view: ^Player_View, cx, cy: int) -> bool {
	w := &a.war
	has_any, near := false, false
	for &h in view.foreign_houses {
		if h.player != w.target { continue }
		has_any = true
		if max(abs(h.x - cx), abs(h.y - cy)) <= SCRIPT_WAR_REACH { near = true }
	}
	for &o in view.others {
		if !ai_war_victim(&o, w.target) { continue }
		has_any = true
		if max(abs(o.x - cx), abs(o.y - cy)) <= SCRIPT_WAR_REACH { near = true }
	}
	if !has_any { return false }
	if near {
		for &warrior in w.soldiers {
			s := ai_settler(view, warrior.settler)
			order: type_of(warrior.order) = .None
			target, best_d := -1, max(int)
			for &o in view.others {
				if !ai_war_victim(&o, w.target) || max(abs(o.x - cx), abs(o.y - cy)) > SCRIPT_WAR_REACH { continue }
				if d := ai_distance(o.x, o.y, s.x, s.y); d < best_d { order, target, best_d = .Creature, o.settler, d }
			}
			if target < 0 {
				for &h in view.foreign_houses {
					if h.player != w.target || max(abs(h.x - cx), abs(h.y - cy)) > SCRIPT_WAR_REACH { continue }
					if d := ai_distance(h.x, h.y, s.x, s.y); d < best_d { order, target, best_d = .House, h.workplace, d }
				}
			}
			if target < 0 { continue }
			// A refused order (ai_note_refusals clears it) counts as the same.
			same := warrior.target == target && (warrior.order == order || warrior.order == .None)
			if same && s.fighting { continue }
			warrior.tries = same ? warrior.tries + 1 : 0
			if order == .Creature {
				append(&a.orders, Command_Attack{settler = warrior.settler, target = target})
			} else {
				append(&a.orders, Command_Attack_House{settler = warrior.settler, workplace = target})
			}
			warrior.order, warrior.target = order, target
			a.attacks += 1
		}
		w.has_rally = false
		return true
	}
	for {
		goal: ^Player_Foreign_House
		goal_d := max(int)
		for &h in view.foreign_houses {
			if h.player != w.target || slice.contains(w.no_way[:], h.workplace) { continue }
			if d := ai_distance(h.x, h.y, cx, cy); d < goal_d { goal, goal_d = &h, d }
		}
		if goal == nil { break }
		gx, gy := ai_house_goal(view, goal)
		if ai_war_march(a, view, cx, cy, gx, gy) { return true }
		append(&w.no_way, goal.workplace)
	}
	// No house of his left within walking reach: his people.
	victim: ^Player_Foreign_Settler
	victim_d := max(int)
	for &o in view.others {
		if !ai_war_victim(&o, w.target) { continue }
		if d := ai_distance(o.x, o.y, cx, cy); d < victim_d { victim, victim_d = &o, d }
	}
	if victim != nil && ai_war_march(a, view, cx, cy, victim.x, victim.y) { return true }
	w.unreachable[w.target] = view.seconds + SCRIPT_WAR_UNREACHABLE
	return false
}

// ai_house_goal: where an army walks to for a house: its door, else its cell.
ai_house_goal :: proc(view: ^Player_View, h: ^Player_Foreign_House) -> (x, y: int) {
	if dx, dy, ok := player_view_door(view, h.workplace); ok { return dx, dy }
	return h.x, h.y
}

// A soldier found not moving on this many looks (3 s apart) is sent again;
// a player out of an army's walking reach is left alone this long [A].
SCRIPT_WAR_STALL :: 2
SCRIPT_WAR_UNREACHABLE :: 600.0

// ai_war_march: the army moves as one, leg by leg, along the walking way to the
// goal (the walking distances flooded from it, again for a new goal or every
// SCRIPT_WAR_LEG_WAIT). It first gathers at the soldier nearest its middle;
// once two thirds of it stand within SCRIPT_WAR_GROUP of the rally point (or
// after SCRIPT_WAR_LEG_WAIT for the slowest), the next rally point is the cell
// within SCRIPT_WAR_LEG of that soldier that is fewest steps from the goal. A
// soldier not there is sent there once; one whose walk was refused, or found
// stalled SCRIPT_WAR_STALL times, is sent again, counted in tries for this
// leg (tries over SCRIPT_WAR_TRIES drop him, ai_war_step). False when no
// soldier can walk to the goal [O: autoplay f_010 seed 1, before this the
// rally points were straight lines toward the goal; 264 of an Inuit army's 280
// walks were refused, its soldiers were sent again every 3 s and never
// arrived, and the game slowed].
@(private = "file")
ai_war_march :: proc(a: ^Script_Ai, view: ^Player_View, cx, cy, gx, gy: int) -> bool {
	w := &a.war
	if w.goal_width == 0 || w.goal_from != {gx, gy} || view.seconds >= w.goal_at {
		w.goal_from, w.goal_at = {gx, gy}, view.seconds + SCRIPT_WAR_LEG_WAIT
		// From the open cell nearest the goal: a house's own cells are no
		// ground to walk on, and a flood from one never left it [O: probe,
		// f_005 and f_010 seeds 1-3, 300 minutes: 123 armies whose
		// defenders were gone went home at once, the house they were to walk
		// to a blocked cell (its door open in 121); 38 marches to a defender
		// or a manned house failed so too; 15 armies were beaten].
		fx, fy := gx, gy
		if ox, oy, ok := player_view_open_near(view, gx, gy); ok { fx, fy = ox, oy }
		w.goal_width = player_view_walk_flood(view, fx, fy, &w.goal_steps, &w.goal_queue)
	}
	steps_to_goal := proc(w: ^Script_War, x, y: int) -> i32 {
		if w.goal_width == 0 { return 0 }
		if x < 0 || y < 0 || x >= w.goal_width { return -1 }
		i := y * w.goal_width + x
		return i < len(w.goal_steps) ? w.goal_steps[i] : -1
	}
	there := 0
	for &warrior in w.soldiers {
		s := ai_settler(view, warrior.settler)
		if w.has_rally && max(abs(s.x - w.rally[0]), abs(s.y - w.rally[1])) <= SCRIPT_WAR_GROUP { there += 1 }
	}
	if !w.has_rally || there * 3 >= len(w.soldiers) * 2 || view.seconds - w.leg_since > SCRIPT_WAR_LEG_WAIT {
		// The soldier nearest the army's middle.
		lx, ly, best_d := cx, cy, max(int)
		for &warrior in w.soldiers {
			s := ai_settler(view, warrior.settler)
			if d := ai_distance(s.x, s.y, cx, cy); d < best_d { lx, ly, best_d = s.x, s.y, d }
		}
		rally := [2]int{lx, ly}
		if w.goal_width == 0 {
			// No map (the tests): straight toward the goal.
			if w.has_rally {
				rally = {gx, gy}
				if d := max(abs(gx - lx), abs(gy - ly)); d > SCRIPT_WAR_LEG {
					rally = {lx + (gx - lx) * SCRIPT_WAR_LEG / d, ly + (gy - ly) * SCRIPT_WAR_LEG / d}
				}
			}
		} else {
			best_s := max(i32)
			for dy in -SCRIPT_WAR_LEG ..= SCRIPT_WAR_LEG {
				for dx in -SCRIPT_WAR_LEG ..= SCRIPT_WAR_LEG {
					s := steps_to_goal(w, lx + dx, ly + dy)
					if s < 0 { continue }
					if !w.has_rally {
						// Gathering: the reachable cell nearest him.
						s = i32(max(abs(dx), abs(dy)))
					}
					if s < best_s { rally, best_s = {lx + dx, ly + dy}, s }
				}
			}
			if best_s == max(i32) { return false }
		}
		w.rally = rally
		w.has_rally, w.leg_since = true, view.seconds
		ai_war_slots(view, w, steps_to_goal)
	}
	cell := w.rally[1] * 65536 + w.rally[0]
	for &warrior in w.soldiers {
		s := ai_settler(view, warrior.settler)
		if max(abs(s.x - w.rally[0]), abs(s.y - w.rally[1])) <= SCRIPT_WAR_GROUP { continue }
		new_leg := warrior.target != cell || (warrior.order != .Walk && warrior.order != .None)
		if !new_leg && warrior.order == .Walk {
			if s.x != warrior.x || s.y != warrior.y {
				warrior.x, warrior.y, warrior.stalls = s.x, s.y, 0
				continue
			}
			warrior.stalls += 1
			if warrior.stalls < SCRIPT_WAR_STALL { continue }
		}
		warrior.tries = new_leg ? 0 : warrior.tries + 1
		warrior.stalls = 0
		append(&a.orders, Command_Go_To{settler = warrior.settler, x = warrior.slot[0], y = warrior.slot[1]})
		warrior.order, warrior.target, warrior.x, warrior.y = .Walk, cell, s.x, s.y
		a.marches += 1
	}
	return true
}

// SCRIPT_WAR_SLOT_RINGS: the rings round the rally point the soldiers' own
// cells are taken from (37 cells; more soldiers than that share them).
SCRIPT_WAR_SLOT_RINGS :: 3

// ai_war_slots gives each soldier of the army his own cell round the rally
// point: the open cells within SCRIPT_WAR_SLOT_RINGS of it from which the goal
// can be walked to, nearest the rally point first, each soldier in turn taking
// the one nearest him. Sent all to the rally point itself, the soldiers walked
// the same path from cells side by side and stood on one cell, an army moving
// as one stack [O: the user; autoplay f_010 seed 1, 100 minutes: 84 % of the
// soldier-seconds on a march order shared their cell, research/combat/
// stacking.md]. The original's group move gives each soldier after the first
// his own goal too, up to 3 cells from the target [V 0x434afb,
// research/combat/orders.md 3.4]. Without a map (the tests) every soldier
// keeps the rally point.
@(private = "file")
ai_war_slots :: proc(view: ^Player_View, w: ^Script_War, steps_to_goal: proc(w: ^Script_War, x, y: int) -> i32) {
	cells := make([dynamic][2]int, 0, 40, context.temp_allocator)
	rx, ry := w.rally[0], w.rally[1]
	for r in 0 ..= SCRIPT_WAR_SLOT_RINGS {
		for y in ry - r ..= ry + r {
			for x in rx - r - 1 ..= rx + r + 1 {
				if cell_steps(rx, ry, x, y) != r || !player_view_walkable(view, x, y) { continue }
				if w.goal_width > 0 && steps_to_goal(w, x, y) < 0 { continue }
				append(&cells, [2]int{x, y})
			}
		}
	}
	taken := make([]bool, len(cells), context.temp_allocator)
	free := len(cells)
	for &warrior in w.soldiers {
		warrior.slot = w.rally
		if len(cells) == 0 { continue }
		if free == 0 {
			for &t in taken { t = false }
			free = len(cells)
		}
		s := ai_settler(view, warrior.settler)
		if s == nil { continue }
		best, best_d := -1, max(int)
		for c, i in cells {
			if taken[i] { continue }
			if d := cell_steps(s.x, s.y, c[0], c[1]); d < best_d { best, best_d = i, d }
		}
		taken[best] = true
		free -= 1
		warrior.slot = cells[best]
	}
}

// defend: each soldier on the map with no order this turn attacks the nearest
// hostile soldier within defend-range of his houses.
@(private = "file")
ai_defend :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if s.class != .Soldier || s.inside || s.errand != .None || ai_named(a, s.settler) || ai_on_kit(a, s.settler) || ai_in_army(a, s.settler) { continue }
		target := ai_intruder(a, view, s.x, s.y)
		if target < 0 { return }
		append(&a.orders, Command_Attack{settler = s.settler, target = target})
	}
}

// seek-spouses: each homed unmarried woman who may look: marry-roll in 100.
@(private = "file")
ai_seek_spouses :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if !s.adult || !s.female || !s.has_home || s.has_partner || ai_named(a, s.settler) { continue }
		if !s.seeks_spouse || s.errand == .Search_Partner || s.errand == .Frozen { continue }
		if ai_roll(a) <= a.sn[.Marry_Roll] {
			append(&a.orders, Command_Search_Spouse{settler = s.settler})
			a.searches += 1
		}
	}
}

// give-births: each fertile wife with no birth order whose home's pantry holds
// birth-pantry food rolls: girl-roll or under a girl, boy-roll or under a boy.
@(private = "file")
ai_give_births :: proc(a: ^Script_Ai, view: ^Player_View) {
	for &s in view.settlers {
		if !s.adult || !s.female || !s.has_home || !s.has_partner || !s.fertile || s.birth_order != 0 || ai_named(a, s.settler) { continue }
		home := ai_house(view, s.home)
		if home == nil || stock_units(&home.stock, GOOD_FOOD) < a.sn[.Birth_Pantry] { continue }
		roll := ai_roll(a)
		switch {
		case roll <= a.sn[.Girl_Roll]:
			append(&a.orders, Command_Give_Birth{settler = s.settler, boy = false})
			a.births += 1
		case roll <= a.sn[.Boy_Roll]:
			append(&a.orders, Command_Give_Birth{settler = s.settler, boy = true})
			a.births += 1
		}
	}
}
