package cultures

// Brain v3 (docs/AI.md, "Brain v3"): brain v2 plus training, work for idle
// men and equipment. Like v0-v2 it reads only its Player_View (the settlers'
// Change Trade lists and school courses, the houses' places, the build
// window's rows, the technology chart's unlock lines in `unlocks`, the tribe's
// mastered trades) and acts only by Player_Commands.
//
// Rules, in the order a turn applies them:
//
// V2 Brain v2 runs first, unchanged, except F1 (below).
// F1' F1's margin counts the births already ordered (brain2_food_target with
//    margin_counts_births), so F1 builds for the mouths B1 has let in.
// B3 Births: brain v1's F3 b keeps its stock test, and its food-bar test
//    drops from 50 % to BRAIN3_BIRTH_FOOD_BAR (35 %)
//    (Brain1_Memory.births_ignore_bar). Settlers eat below 25 %, so a tribe
//    whose men all work sits near 40-45 % with stock rising and the 50 % test
//    held every birth; B1 (food capacity) and the pantry still apply.
// F3 Food stock guard (build pass): when the food stored falls below
//    BRAIN3_FOOD_STOCK_PER_HEAD per settler and no food house waits for
//    staff, one more food row is placed (E1's fixed 15 per producer does not
//    see the grounds thin out late in a game).
// L3' Site retries: a row whose site search failed is not searched again for
//    BRAIN2_SITE_RETRY seconds (brain v2's L1 list, brain v3's own).
// W1 Fill places (every BRAIN3_STAFF_PERIOD): brain v0 wants one worker per
//    workshop, but a workshop has up to NumberOfWorkers places. Each own
//    workshop with a free place takes one more free man per pass (not a
//    reserved builder, not studying): one whose trade works there is assigned
//    at once; one with a trade it employs on his list is given Change Trade
//    (mastered rows first) and assigned once he holds it (pending, R1-style).
//    More workers make more goods and more experience, so trainees reach
//    their certificate (the first master opens the chart's next houses).
// P1 Pioneer: a house of the unlock path (BRAIN3_GOALS) that stands without
//    workers, whose trades no free man has on his list, takes an employed man
//    who has one on his list (a master of the prerequisite trade), from a
//    house that keeps another worker or that a free man can refill
//    (brain3_may_leave): Change Trade, then Assign.
// U1 Unlock path (brain3_next_unlock): the first house of BRAIN3_GOALS he
//    neither has nor builds. When the build window offers it, it is the
//    house to build (for W2, only when affordable, supplied and staffable;
//    else the next goal). Otherwise the chart names the master trade that opens it;
//    if his tribe lacks that master, the house to build is a menu workshop
//    employing that trade (its trainee gains the certificate there), unless
//    he has one already.
// T3 School for a certificate: when a path house stands empty, nobody can
//    pioneer it, and his tribe has the master that opens it, a free man is
//    enrolled in the course of that master's trade (the course a house of the
//    trade employs beside the master job); he leaves school a master and has
//    the path trade on his list. A school is placed when he has none.
// W2 Work for idle men (build pass, every BRAIN2_BUILD_PERIOD): when F1 does
//    not want food, the site limit allows (BRAIN2_MAX_SITES, counting this
//    turn's placements) and at least BRAIN3_IDLE_BUILD free men have no place
//    to go, one workshop is placed (brain3_workshop_choice): the U1 house,
//    else the menu workshop with the fewest own copies that a free man can
//    staff and whose input goods he has or makes. L1's material test and
//    brain v2's site search apply.
// Q3 Equip: once he makes beer, a weapon or an armour (an own house's output)
//    or holds a kit, a barracks is placed when he has none. A free man is
//    sent into the barracks when its stock holds a kit, and a civilian inside
//    is armed with the first row whose goods the barracks holds
//    (brain3_kit_option). Brain v1's S3 gives the soldiers beer.
// D1 Defence (every BRAIN3_DEFEND_PERIOD): his soldiers on the map attack the
//    nearest hostile soldier within BRAIN3_DEFEND_RANGE of his houses or sites
//    (Attack, the human's right-click). Brain v1's S1/S2 give them Eat! and
//    Sleep!, which D1 leaves alone that turn.
// F4 Bread chain (build pass): once he has BRAIN3_BREAD_POPULATION settlers,
//    a food house's ground is dead, or G1 wants food and no tent fits, the
//    first of farmer's tent, mill, well and bakery he lacks is placed (one per
//    pass; a house his window does not offer yet holds the chain). W1's food
//    guard stays as it is: letting hunters and fishers into the farmer's tent
//    and mill was measured and stalled player 0 at 28 settlers (seed 1).
//
// The file reads nothing but the view and its own memory
// (computer_brain_test.odin checks the source).

BRAIN3_STAFF_PERIOD :: 5.0
BRAIN3_TRADE_WAIT :: 30.0
BRAIN3_IDLE_BUILD :: 3
BRAIN3_FOOD_RESERVE :: 2
BRAIN3_FOOD_STOCK_PER_HEAD :: 3
BRAIN3_GROUND_MEMORY :: 180.0
BRAIN3_FAR_REACH :: 40
BRAIN3_HOSTILE_KEEP :: 25
BRAIN3_DEFEND_RANGE :: 20
BRAIN3_DEFEND_PERIOD :: 10.0
BRAIN3_BREAD_POPULATION :: 40

// The unlock path, the human's reading of the technology chart toward tools,
// shoes, bread, beer and arms: joiner (woodcutter master), shoemaker (huntsman
// master), the spearman's kit, the mill and bakery (farmer and miller masters;
// before iron since round 5: F4 needs the bakery once the grounds run out),
// the iron chain (clay-worker, iron miner, smelter masters), beer, potter and
// the weapon makers. Policy, not game data; the chart itself comes from `view.unlocks`.
// The spearman's kit needs no iron: spears from wood (spearmaker) and leather
// armour from pelt (leather workshop, `coatcutter_house`), so those come
// right after tools and shoes, before the iron chain.
BRAIN3_GOALS := [?]string{
	"joiner_tent", "shoemaker_house", "coatcutter_house", "weaponsmithery_spears_house",
	"miller_house", "baker_house",
	"miner_house", "iron_smelter_house", "toolsmith_house",
	"brewery_house", "weapon_smithery_armory",
	"weaponsmithery_swords_house", "weaponsmithery_bows_house",
	"potter_house", "shepherd_house",
}

Brain3_Pending :: struct {
	settler, workplace: int,
	since:              f64,
}

// Brain3_Rule names a rule an ablation run can switch off (`--ai brain3-w1-p1`:
// brain v3 without W1 and P1). The plain `brain3` keeps every rule.
Brain3_Rule :: enum {
	F1, // F1': the food margin counts ordered births
	B3, // births without brain v1's food-bar test (stock, pantry and B1 stay)
	W1, // fill places
	P1, // pioneer
	T3, // school for a certificate
	W2, // U1 and W2 sites
	Q3, // barracks and kit
	G1, // live ground: capacity counts only food houses with game or fish left
	Q4, // quarry for the barracks' stone
	D1, // defence: soldiers attack hostile soldiers near his houses
	F4, // bread chain: farmer, mill, well, bakery
}

Brain3_Memory :: struct {
	inner:      Computer_Player,
	off:        bit_set[Brain3_Rule],
	next_staff: f64,
	next_build: f64,
	next_recruit: f64,
	pending:   [dynamic]Brain3_Pending,
	orders:     [dynamic]Player_Command,
	retry:      [dynamic]Brain2_Retry,
	ground:     [dynamic]Brain3_Ground,
	next_quarry: f64,
	next_defend: f64,
	dead_released, quarry_moves, far_sites, defend_orders, bread_sites: int,
	// Brain v4's K4 (computer_brain4.odin): P1 takes nobody out of a food house.
	keep_food_men: bool,
	// Counters for the docs and tests.
	filled, released, pioneers, enrolled, workshop_sites, path_sites, school_sites, barracks_sites, barracks_carriers, recruits, kitted, food_sites: int,
}

computer_player_brain3 :: proc(player: int, seed: u32, off: bit_set[Brain3_Rule] = {}) -> Computer_Player {
	memory := new(Brain3_Memory)
	memory.off = off
	memory.inner = computer_player_brain2(player, seed)
	if b2 := (^Brain2_Memory)(memory.inner.memory); b2 != nil {
		b2.margin_counts_births = .F1 not_in off
		if b1 := (^Brain1_Memory)(b2.inner.memory); b1 != nil { b1.births_ignore_bar = .B3 not_in off }
	}
	memory.next_build = f64(10 + player % int(BRAIN2_BUILD_PERIOD))
	return Computer_Player{name = "brain3", player = player, memory = memory, think = brain3_think, destroy = brain3_destroy}
}

@(private = "file")
brain3_destroy :: proc(memory: rawptr) {
	m := (^Brain3_Memory)(memory)
	destroy_computer_player(&m.inner)
	delete(m.pending)
	delete(m.orders)
	delete(m.retry)
	delete(m.ground)
	free(m)
}

brain3_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	m := (^Brain3_Memory)(memory)
	clear(&m.orders)
	if view.eliminated { return nil }
	if m.inner.think != nil {
		for order in m.inner.think(m.inner.memory, view) { append(&m.orders, order) }
	}
	brain3_resolve_pending(m, view)
	if .D1 not_in m.off { brain3_defend(m, view) }
	if view.seconds >= m.next_staff {
		m.next_staff = view.seconds + BRAIN3_STAFF_PERIOD
		if .P1 not_in m.off { brain3_pioneer(m, view) }
		if .G1 not_in m.off { brain3_dead_ground_release(m, view) }
		if .Q4 not_in m.off { brain3_quarry(m, view) }
		if .W1 not_in m.off {
			brain3_release(m, view)
			brain3_fill_places(m, view)
		}
		if .T3 not_in m.off { brain3_school(m, view) }
		if .Q3 not_in m.off { brain3_barracks(m, view) }
	}
	if view.seconds >= m.next_build {
		m.next_build = view.seconds + BRAIN2_BUILD_PERIOD
		brain3_build(m, view)
	}
	return m.orders[:]
}

// ---------------------------------------------------------------- helpers

@(private = "file")
brain3_named :: proc(m: ^Brain3_Memory, settler: int) -> bool {
	for order in m.orders {
		#partial switch c in order {
		case Command_Change_Trade: if c.settler == settler { return true }
		case Command_Assign_Workplace: if c.settler == settler { return true }
		case Command_Detach_Workplace: if c.settler == settler { return true }
		case Command_Enroll: if c.settler == settler { return true }
		case Command_Barracks: if c.settler == settler { return true }
		}
	}
	for p in m.pending { if p.settler == settler { return true } }
	return false
}

@(private = "file")
brain3_reserved :: proc(m: ^Brain3_Memory, settler: int) -> bool {
	b2 := (^Brain2_Memory)(m.inner.memory)
	if b2 == nil { return false }
	staffing := brain2_staffing(b2)
	if staffing == nil { return false }
	for r in staffing.reserved { if r == settler { return true } }
	return false
}

// brain3_free: a man with no workplace (or a visitor's place) who can take
// one and is not studying.
brain3_free :: proc(s: ^Player_Settler_View) -> bool {
	return s.takes_workplace && !s.studying && (s.workplace < 0 || s.slot == .Visitor)
}

// brain3_trade_for: the trade he would work at a house with these jobs: his
// own (Assign at once), else a row of his list (mastered first, then the
// lowest number); -1 when none.
brain3_trade_for :: proc(s: ^Player_Settler_View, jobs: Job_Set) -> (job: int, now: bool) {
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

@(private = "file")
brain3_send :: proc(m: ^Brain3_Memory, view: ^Player_View, s: ^Player_Settler_View, workplace: int, jobs: Job_Set) -> bool {
	job, now := brain3_trade_for(s, jobs)
	if job < 0 { return false }
	if now {
		append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = workplace})
	} else {
		append(&m.orders, Command_Change_Trade{settler = s.settler, job = job})
		append(&m.pending, Brain3_Pending{settler = s.settler, workplace = workplace, since = view.seconds})
	}
	return true
}

@(private = "file")
brain3_resolve_pending :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	for i := len(m.pending) - 1; i >= 0; i -= 1 {
		p := m.pending[i]
		s := brain0_settler(view, p.settler)
		h := brain0_house(view, p.workplace)
		if s == nil || h == nil || view.seconds - p.since > BRAIN3_TRADE_WAIT || (s.workplace >= 0 && s.slot != .Visitor) {
			ordered_remove(&m.pending, i)
			continue
		}
		if job_set_has(h.jobs, s.job) && s.job != CIVILIAN_JOB {
			ordered_remove(&m.pending, i)
			if !brain3_named(m, s.settler) && h.workers < h.places {
				append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
			}
		}
	}
}

// brain3_queued: men this turn's orders or the pending list send to a house.
@(private = "file")
brain3_queued :: proc(m: ^Brain3_Memory, workplace: int) -> int {
	n := 0
	for order in m.orders {
		if c, ok := order.(Command_Assign_Workplace); ok && c.workplace == workplace { n += 1 }
	}
	for p in m.pending { if p.workplace == workplace { n += 1 } }
	return n
}

@(private = "file")
brain3_count_name :: proc(view: ^Player_View, name: string) -> int {
	n := 0
	for &h in view.houses { if h.name == name { n += 1 } }
	for &s in view.sites { if s.name == name { n += 1 } }
	return n
}

@(private = "file")
brain3_menu_named :: proc(view: ^Player_View, name: string) -> ^Player_Menu_House {
	for &row in view.menu { if row.name == name { return &row } }
	return nil
}

// brain3_unlock_job: the master trade the chart says opens the house; -1.
brain3_unlock_job :: proc(view: ^Player_View, name: string) -> int {
	for u in view.unlocks { if u.house == name { return u.job } }
	return -1
}

brain3_is_goal :: proc(name: string) -> bool {
	for g in BRAIN3_GOALS { if g == name { return true } }
	return false
}

// ---------------------------------------------------------------- U1

// brain3_next_unlock is U1: the house to build next for the unlock path
// (nil when none). `path` names the goal it serves.
// With `m` (W2's use), a goal the build window offers but that he cannot
// afford, supply or staff now is passed over for the next goal, so an
// unstaffable joiner's tent does not hold back the shoemaker.
brain3_next_unlock :: proc(view: ^Player_View, m: ^Brain3_Memory = nil) -> (row: ^Player_Menu_House, path: string) {
	for goal in BRAIN3_GOALS {
		if brain3_count_name(view, goal) > 0 { continue }
		if r := brain3_menu_named(view, goal); r != nil {
			if m != nil && !(!brain3_retrying(m, view, r.house) && brain2_affordable(view, r) && brain3_supplied(view, r) && brain3_can_staff(m, view, r)) { continue }
			return r, goal
		}
		master := brain3_unlock_job(view, goal)
		if master < 0 || job_set_has(view.mastered, master) { continue }
		// A workplace of the master's trade: one he has is enough (W1 staffs it).
		has := false
		for &h in view.houses { if job_set_has(h.jobs, master) { has = true } }
		for &s in view.sites {
			if r := brain2_menu_row(view, s.house); r != nil && job_set_has(r.jobs, master) { has = true }
		}
		if has { continue }
		for &r in view.menu {
			if (r.kind == .Workshop || r.kind == .Other) && job_set_has(r.jobs, master) { return &r, goal }
		}
	}
	return nil, ""
}

// ---------------------------------------------------------------- W1, P1

// brain3_food_trade: a food row of the build window (a house F1 may place)
// employs a trade on his list. Brain v2's L1 places a food house only while
// such a man is free or detachable, and a man W1 put in a material tent is
// neither, so W1 must leave these men to F1.
brain3_food_trade :: proc(view: ^Player_View, s: ^Player_Settler_View) -> bool {
	for &row in view.menu {
		if GOOD_FOOD not_in row.outgoing { continue }
		if job, _ := brain3_trade_for(s, row.jobs); job >= 0 { return true }
	}
	return false
}

// brain3_wants_food: brain v2's F1 wants a food house now (its own test).
brain3_wants_food :: proc(m: ^Brain3_Memory, view: ^Player_View) -> bool {
	return brain3_live_capacity(m, view) < brain2_food_target(view, .F1 not_in m.off)
}

// ---------------------------------------------------------------- G1 live ground

// Brain3_Ground: when the view last showed game or fish near a food house.
Brain3_Ground :: struct {
	workplace: int,
	seen:      f64,
}

// brain3_ground_resource: the map resource a food house lives on (game for a
// hunter, fish for a fisher), none for the others (berries, bakery...).
brain3_ground_resource :: proc(view: ^Player_View, h: ^Player_House_View) -> (Player_Map_Resource, bool) {
	row := brain2_menu_row(view, h.house)
	if row == nil { return .Game, false }
	return brain2_food_resource(row).?
}

// brain3_update_ground is G1's look at the map (each build pass): a hunter's
// or fisher's house that shows its resource within brain v2's ranges of its
// door is seen now; a new one starts as seen.
brain3_update_ground :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	for &h in view.houses {
		if !brain2_makes_food(&h) { continue }
		resource, has := brain3_ground_resource(view, &h)
		if !has { continue }
		index := -1
		for g, i in m.ground { if g.workplace == h.workplace { index = i } }
		if index < 0 {
			append(&m.ground, Brain3_Ground{workplace = h.workplace, seen = view.seconds})
			continue
		}
		// From the door: the house's own cell and its neighbours lie inside
		// its footprint, so a working area flooded from there holds 7 cells
		// [O: autoplay f_010 seed 1, computer-built huntsman's tents went dead
		// while their doors saw game].
		x, y, ok := player_view_door(view, h.workplace)
		if !ok { x, y = h.x, h.y }
		range := resource == .Fish ? BRAIN2_FISH_RANGE : BRAIN2_GAME_RANGE
		if player_view_resource_near(view, resource, x, y, range) { m.ground[index].seen = view.seconds }
	}
}

// brain3_ground_dead is G1's smoothed test: the view has not shown the
// house's game or fish for BRAIN3_GROUND_MEMORY seconds (animals move, so one
// look flickers).
brain3_ground_dead :: proc(m: ^Brain3_Memory, view: ^Player_View, workplace: int) -> bool {
	for g in m.ground {
		if g.workplace == workplace { return view.seconds - g.seen > BRAIN3_GROUND_MEMORY }
	}
	return false
}

// brain3_live_capacity is E1 over the food houses with ground left: brain v2's
// planned capacity counted four 3/3 tents whose game and fish were gone as
// feeding 60, so no new tent was placed and player 0 starved at 360 minutes.
brain3_live_capacity :: proc(m: ^Brain3_Memory, view: ^Player_View) -> int {
	planned := 0
	for &h in view.houses {
		if brain2_makes_food(&h) && !brain3_ground_dead(m, view, h.workplace) { planned += 1 }
	}
	for &s in view.sites {
		if row := brain2_menu_row(view, s.house); row != nil && GOOD_FOOD in row.outgoing { planned += 1 }
	}
	return planned * BRAIN2_FED_PER_PRODUCER
}

// brain3_dead_ground_release: a food house whose ground is dead keeps one
// worker (one hunter lets game come back, as under brain v2) and gives the
// others back, one per pass, for the new tent G1 places.
@(private = "file")
brain3_dead_ground_release :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	for &h in view.houses {
		if !brain2_makes_food(&h) || h.workers < 2 || !brain3_ground_dead(m, view, h.workplace) { continue }
		for &s in view.settlers {
			if s.workplace != h.workplace || s.slot != .Worker || brain3_named(m, s.settler) { continue }
			append(&m.orders, Command_Detach_Workplace{settler = s.settler})
			m.dead_released += 1
			return
		}
	}
}

// brain3_quarry is Q4: while a barracks is wanted (he makes a kit and has
// none) and the stone in stock, beyond what standing sites still need, is
// below the barracks row's, one more man goes to a quarry with a free place
// (every BRAIN3_TRADE_WAIT seconds): a free man with the stone trade on his
// list, else an employed one (a clay-worker master: clay-worker → stone on
// the chart) from a non-food house he may leave. Traced: player 0's quarry
// tent stayed 1/3 all game because no free man had the stone trade, and the
// barracks' 7 stone never existed.
@(private = "file")
brain3_quarry :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	if view.seconds < m.next_quarry || brain3_has_kind(view, .Barracks) || !brain3_makes_kit(view) { return }
	stone_slot := 1
	needed := 0
	for &row in view.menu { if row.kind == .Barracks { needed = row.needed[stone_slot] } }
	if needed == 0 { return }
	owed := 0
	for &s in view.sites { owed += max(s.needed[stone_slot] - s.delivered[stone_slot] - s.used[stone_slot], 0) }
	if view.goods[CONSTRUCTION_SLOT_GOODS[stone_slot]] - owed >= needed { return }
	m.next_quarry = view.seconds + BRAIN3_TRADE_WAIT
	for &h in view.houses {
		if h.kind != .Workshop || CONSTRUCTION_SLOT_GOODS[stone_slot] not_in h.stock.outgoing { continue }
		if h.workers + brain3_queued(m, h.workplace) >= h.places { continue }
		for pass in 0 ..< 2 {
			for &s in view.settlers {
				if !s.takes_workplace || s.studying || brain3_reserved(m, s.settler) || brain3_named(m, s.settler) { continue }
				if job, _ := brain3_trade_for(&s, h.jobs); job < 0 { continue }
				if pass == 0 && !brain3_free(&s) { continue }
				if pass == 1 {
					if brain3_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
					from := brain0_house(view, s.workplace)
					if from == nil || brain2_makes_food(from) || from.workplace == h.workplace || !brain3_may_leave(m, view, from, s.settler) { continue }
				}
				if brain3_send(m, view, &s, h.workplace, h.jobs) { m.quarry_moves += 1; return }
			}
		}
	}
}

// brain3_place_food is G1's placement: the food row with the fewest own
// houses that a free man can staff, at a site whose resource the map shows.
@(private = "file")
brain3_place_food :: proc(m: ^Brain3_Memory, view: ^Player_View) -> bool {
	best: ^Player_Menu_House
	best_n := max(int)
	for &row in view.menu {
		if GOOD_FOOD not_in row.outgoing || row.kind != .Workshop || brain3_retrying(m, view, row.house) { continue }
		if !brain2_affordable(view, &row) || !brain3_can_staff(m, view, &row) { continue }
		n := 0
		for &h in view.houses { if h.house == row.house && !brain3_ground_dead(m, view, h.workplace) { n += 1 } }
		if n < best_n { best, best_n = &row, n }
	}
	// Brain v2's rings only. Food tents in the wider rings (21-40) were
	// measured and taken out: player 0 grew to 67-82 by minute 180 but lost
	// 12-30 men killed and starved 37-47 by minute 360 (docs/AI.md).
	return best != nil && brain3_place(m, view, best)
}

// brain3_food_men: free men (not reserved, not ordered) F1 could staff a food
// row with.
@(private = "file")
brain3_food_men :: proc(m: ^Brain3_Memory, view: ^Player_View) -> int {
	n := 0
	for &s in view.settlers {
		if !brain3_free(&s) || brain3_reserved(m, s.settler) || brain3_named(m, s.settler) { continue }
		if brain3_food_trade(view, &s) { n += 1 }
	}
	return n
}

// brain3_w1_may_take is W1's food guard: a man F1 could staff a food row with
// goes into a non-food workshop only while F1 wants no food and more than
// BRAIN3_FOOD_RESERVE such men stay free. Food houses take anyone.
brain3_w1_may_take :: proc(view: ^Player_View, s: ^Player_Settler_View, h: ^Player_House_View, wants_food: bool, food_men: int) -> bool {
	if brain2_makes_food(h) || !brain3_food_trade(view, s) { return true }
	return !wants_food && food_men > BRAIN3_FOOD_RESERVE
}

// brain3_food_staffing_open: an own food house stands without workers, or a
// food site stands that will need one. W1 then adds nobody anywhere: a man it
// puts second into a tent is one brain v0 cannot send to the empty food house
// (seed 1: W1 put a second hunter in while the new fisher's tent stood empty
// all game, and the Vikings starved).
brain3_food_staffing_open :: proc(view: ^Player_View) -> bool {
	for &h in view.houses {
		if brain2_makes_food(&h) && h.places > 0 && h.workers == 0 { return true }
	}
	for &s in view.sites {
		if row := brain2_menu_row(view, s.house); row != nil && GOOD_FOOD in row.outgoing { return true }
	}
	return false
}

@(private = "file")
brain3_fill_places :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	// W1 serves the chart: a tribe with no unlock lines (every house from the
	// start) gains nothing by it, and the Eskimos lost people to it.
	if len(view.unlocks) == 0 || brain3_food_staffing_open(view) { return }
	wants_food := brain3_wants_food(m, view)
	food_men := brain3_food_men(m, view)
	for &h in view.houses {
		if h.kind != .Workshop || h.places <= 0 { continue }
		if .G1 not_in m.off && brain2_makes_food(&h) && brain3_ground_dead(m, view, h.workplace) { continue }
		if h.workers + brain3_queued(m, h.workplace) >= h.places { continue }
		best: ^Player_Settler_View
		best_d := max(int)
		for &s in view.settlers {
			if !brain3_free(&s) || brain3_reserved(m, s.settler) || brain3_named(m, s.settler) { continue }
			if job, _ := brain3_trade_for(&s, h.jobs); job < 0 { continue }
			if !brain3_w1_may_take(view, &s, &h, wants_food, food_men) { continue }
			d := (s.x - h.x) * (s.x - h.x) + (s.y - h.y) * (s.y - h.y)
			if d < best_d { best, best_d = &s, d }
		}
		if best != nil && brain3_send(m, view, best, h.workplace, h.jobs) {
			m.filled += 1
			if brain3_food_trade(view, best) { food_men -= 1 }
		}
	}
}

// brain3_release is W1's undo: when F1 wants food and no free man can staff a
// food row, one man with a food trade on his list leaves a non-food workshop
// that keeps another worker (Detach workplace), so L1 can place the food
// house and brain v0 or W1 can staff it.
@(private = "file")
brain3_release :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	if !brain3_wants_food(m, view) || brain3_food_men(m, view) > 0 { return }
	for &s in view.settlers {
		if !s.takes_workplace || s.studying || s.workplace < 0 || s.slot == .Builder || s.slot == .Visitor { continue }
		if brain3_reserved(m, s.settler) || brain3_named(m, s.settler) || !brain3_food_trade(view, &s) { continue }
		from := brain0_house(view, s.workplace)
		if from == nil || from.kind != .Workshop || from.workers < 2 || brain2_makes_food(from) { continue }
		append(&m.orders, Command_Detach_Workplace{settler = s.settler})
		m.released += 1
		return
	}
}

// brain3_may_leave is P1's source test: a man may leave his house for a path
// house when it keeps another worker, or when a free man (not reserved) can
// take his place there (brain v0 or W1 refills it). Before, only the first:
// the woodcutter master working alone could never open the joiner's tent.
brain3_may_leave :: proc(m: ^Brain3_Memory, view: ^Player_View, from: ^Player_House_View, leaver: int) -> bool {
	if from.workers >= 2 { return true }
	for &s in view.settlers {
		if s.settler == leaver || !brain3_free(&s) || (m != nil && brain3_reserved(m, s.settler)) { continue }
		if job, _ := brain3_trade_for(&s, from.jobs); job >= 0 { return true }
	}
	return false
}

@(private = "file")
brain3_pioneer :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	for &h in view.houses {
		if h.kind != .Workshop || h.workers > 0 || h.places <= 0 || !brain3_is_goal(h.name) { continue }
		if brain3_queued(m, h.workplace) > 0 { continue }
		free_man := false
		for &s in view.settlers {
			if brain3_free(&s) && !brain3_reserved(m, s.settler) {
				if job, _ := brain3_trade_for(&s, h.jobs); job >= 0 { free_man = true }
			}
		}
		if free_man { continue }
		for &s in view.settlers {
			if !s.takes_workplace || s.studying || s.workplace < 0 || s.slot == .Builder || s.slot == .Visitor { continue }
			if brain3_reserved(m, s.settler) || brain3_named(m, s.settler) { continue }
			from := brain0_house(view, s.workplace)
			if from == nil || !brain3_may_leave(m, view, from, s.settler) { continue }
			if m.keep_food_men && brain2_makes_food(from) { continue }
			if job, now := brain3_trade_for(&s, h.jobs); job < 0 || now { continue }
			if brain3_send(m, view, &s, h.workplace, h.jobs) { m.pioneers += 1; return }
		}
	}
}

// ---------------------------------------------------------------- T3

// brain3_course_for: the school course that makes a master of `master`: a
// course of his that a house or menu row employs beside the master job.
brain3_course_for :: proc(view: ^Player_View, s: ^Player_Settler_View, master: int) -> int {
	for j in 0 ..= MAX_JOB_NUMBER {
		if !job_set_has(s.courses, j) { continue }
		for &r in view.menu { if job_set_has(r.jobs, master) && job_set_has(r.jobs, j) { return j } }
		for &h in view.houses { if job_set_has(h.jobs, master) && job_set_has(h.jobs, j) { return j } }
	}
	return -1
}

// brain3_certificate_wanted: a path house standing empty that nobody can
// staff from his list, opened by a master his tribe has; the master job.
brain3_certificate_wanted :: proc(view: ^Player_View, m: ^Brain3_Memory = nil) -> int {
	for &h in view.houses {
		if h.kind != .Workshop || h.workers > 0 || h.places <= 0 || !brain3_is_goal(h.name) { continue }
		master := brain3_unlock_job(view, h.name)
		if master < 0 || !job_set_has(view.mastered, master) { continue }
		// Only men who could go there count: the spearmaker's trade is on
		// the wooden toolmaker master's list, and he works alone in the
		// joiner's tent (the spearmaker's workshop stood 0/1 to the end).
		if !brain3_anyone_for(m, view, h.jobs) { return master }
	}
	// T3': a path house the build window offers (unlocked) but nobody can
	// staff: no free man has its trade on his list, and no employed man who
	// has it may leave his house (brain3_may_leave). The leather workshop's
	// tanner is on the list of the master that opens it (the chart:
	// huntsman → shoemaker → tanner), and the only such master works alone
	// in his house, so U1 passed the house over for ever. A student of that
	// master's course graduates with the trade on his list.
	for goal in BRAIN3_GOALS {
		if brain3_count_name(view, goal) > 0 { continue }
		row := brain3_menu_named(view, goal)
		if row == nil || row.kind != .Workshop { continue }
		master := brain3_unlock_job(view, goal)
		if master < 0 || !job_set_has(view.mastered, master) { continue }
		if !brain3_anyone_for(m, view, row.jobs) { return master }
	}
	return -1
}

// brain3_anyone_for: a man could work at a house with these jobs now: a free
// man has one on his list, or an employed man who has one may leave his house.
brain3_anyone_for :: proc(m: ^Brain3_Memory, view: ^Player_View, jobs: Job_Set) -> bool {
	for &s in view.settlers {
		if !s.takes_workplace || s.studying { continue }
		if job, _ := brain3_trade_for(&s, jobs); job < 0 { continue }
		if brain3_free(&s) { return true }
		if s.workplace >= 0 && s.slot != .Builder {
			if from := brain0_house(view, s.workplace); from != nil && brain3_may_leave(m, view, from, s.settler) { return true }
		}
	}
	return false
}

@(private = "file")
brain3_school :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	master := brain3_certificate_wanted(view, m)
	if master < 0 { return }
	// One student for it at a time.
	for &s in view.settlers {
		if s.studying { return }
	}
	for &h in view.houses {
		if h.kind != .School || h.workers >= h.places { continue }
		for &s in view.settlers {
			if !brain3_free(&s) || brain3_reserved(m, s.settler) || brain3_named(m, s.settler) { continue }
			course := brain3_course_for(view, &s, master)
			if course < 0 { continue }
			append(&m.orders, Command_Enroll{settler = s.settler, school = h.workplace, trainee = course})
			m.enrolled += 1
			return
		}
	}
}

// ---------------------------------------------------------------- Q3

// brain3_kit_option is the barracks row Q3 arms a civilian with: the first
// rank-I row whose goods the barracks' own stock holds.
brain3_kit_option :: proc(stock: ^House_Stock) -> (Barracks_Option, bool) {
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

// brain3_makes_kit: an own house makes beer, a weapon or an armour, or his
// stock holds a kit (Q3's trigger for a barracks).
brain3_makes_kit :: proc(view: ^Player_View) -> bool {
	kit := Good_Mask{GOOD_BEER, GOOD_BOW, GOOD_SPEAR, GOOD_SWORD, GOOD_LEATHER_ARMOUR, GOOD_IRON_ARMOUR}
	for &h in view.houses { if h.kind == .Workshop && h.stock.outgoing & kit != {} { return true } }
	return brain2_kit_in_stock(view)
}

@(private = "file")
brain3_barracks :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	for &h in view.houses {
		if h.kind != .Barracks { continue }
		// The barracks' carrier fetches the soldiers' goods [M 11.10.5.3.3];
		// brain v0 staffs only workshops, so Q3 gives it one (his own trade
		// or a carrier row of his list), but only once he makes or holds a kit
		// and no food house waits for staff: a carrier in the Vikings' starting
		// barracks took player 1's fisher and stopped his births (docs/AI.md).
		if h.workers == 0 && h.places > 0 && brain3_queued(m, h.workplace) == 0 && brain3_makes_kit(view) && !brain3_food_staffing_open(view) {
			for &s in view.settlers {
				if !brain3_free(&s) || brain3_reserved(m, s.settler) || brain3_named(m, s.settler) { continue }
				if brain3_send(m, view, &s, h.workplace, h.jobs) { m.barracks_carriers += 1; break }
			}
		}
		option, has_kit := brain3_kit_option(&h.stock)
		if !has_kit { continue }
		inside := false
		for &s in view.settlers {
			if s.in_house != h.workplace || s.class == .Soldier || s.workplace == h.workplace || brain3_named(m, s.settler) { continue }
			inside = true
			append(&m.orders, Command_Barracks{settler = s.settler, workplace = h.workplace, option = int(option)})
			m.kitted += 1
			break
		}
		// One recruit on his way at a time: the next is sent only
		// BRAIN3_TRADE_WAIT seconds later (it was every pass, 78 orders for 8
		// kitted).
		if inside || brain3_queued(m, h.workplace) > 0 || view.seconds < m.next_recruit { continue }
		m.next_recruit = view.seconds + BRAIN3_TRADE_WAIT
		for &s in view.settlers {
			if !brain3_free(&s) || brain3_reserved(m, s.settler) || brain3_named(m, s.settler) || s.job != CIVILIAN_JOB { continue }
			append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
			m.recruits += 1
			break
		}
	}
}

// ---------------------------------------------------------------- W2 and the build pass

// brain3_supplied: every good the row takes is in his stock or made by a
// house of his.
brain3_supplied :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	made: Good_Mask
	for &h in view.houses { made += h.stock.outgoing }
	for good in 0 ..< GOOD_TYPES {
		if good not_in row.incoming || good >= 32 { continue }
		if good == GOOD_FOOD { continue }
		if view.goods[good] <= 0 && good not_in made { return false }
	}
	return true
}

// brain3_can_staff: a free man (not reserved) has one of the row's trades, or
// for a path house, an employed man could pioneer it.
@(private = "file")
brain3_can_staff :: proc(m: ^Brain3_Memory, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	for &s in view.settlers {
		if !s.takes_workplace || brain3_reserved(m, s.settler) || s.studying { continue }
		job, _ := brain3_trade_for(&s, row.jobs)
		if job < 0 { continue }
		if brain3_free(&s) { return true }
		if brain3_is_goal(row.name) && s.workplace >= 0 && s.slot != .Builder {
			if from := brain0_house(view, s.workplace); from != nil && brain3_may_leave(m, view, from, s.settler) { return true }
		}
	}
	return false
}

// brain3_idle_without_place: free men no open place could take.
brain3_idle_without_place :: proc(view: ^Player_View) -> int {
	n := 0
	for &s in view.settlers {
		if !brain3_free(&s) || s.job == JOB_BUILDER_TRAINEE || s.job == JOB_BUILDER_MASTER { continue }
		open := false
		for &h in view.houses {
			if h.kind != .Workshop || h.workers >= h.places { continue }
			if job, _ := brain3_trade_for(&s, h.jobs); job >= 0 { open = true; break }
		}
		if !open { n += 1 }
	}
	return n
}

// brain3_workshop_choice is W2's row: the U1 house when it can be staffed and
// supplied, else the staffable, supplied, affordable menu workshop with the
// fewest own copies (food rows only where the map shows their resource; the
// site search checks that).
brain3_workshop_choice :: proc(m: ^Brain3_Memory, view: ^Player_View) -> ^Player_Menu_House {
	if row, _ := brain3_next_unlock(view, m); row != nil {
		if brain2_affordable(view, row) && brain3_supplied(view, row) && brain3_can_staff(m, view, row) { return row }
	}
	best: ^Player_Menu_House
	best_count := max(int)
	for &row in view.menu {
		if row.kind != .Workshop || row.places <= 0 { continue }
		if brain3_retrying(m, view, row.house) || !brain2_affordable(view, &row) || !brain3_supplied(view, &row) || !brain3_can_staff(m, view, &row) { continue }
		n := 0
		for &h in view.houses { if h.house == row.house { n += 1 } }
		for &s in view.sites { if s.house == row.house { n += 1 } }
		if n < best_count { best, best_count = &row, n }
	}
	return best
}

@(private = "file")
brain3_sites_now :: proc(m: ^Brain3_Memory, view: ^Player_View) -> int {
	n := len(view.sites)
	for order in m.orders { if _, ok := order.(Command_Place_Site); ok { n += 1 } }
	return n
}

// brain3_food_stock_low is F3's trigger: food stored below
// BRAIN3_FOOD_STOCK_PER_HEAD per settler and no food house waiting for staff.
brain3_food_stock_low :: proc(view: ^Player_View) -> bool {
	return view.goods[GOOD_FOOD] < BRAIN3_FOOD_STOCK_PER_HEAD * len(view.settlers) && !brain3_food_staffing_open(view)
}

// brain3_near_hostile: a hostile tribe's house or soldier within
// BRAIN3_HOSTILE_KEEP cells (the view's foreign lists). The wider rings
// first reached them: player 0 lost 16-20 men killed at his far tents.
brain3_near_hostile :: proc(view: ^Player_View, x, y: int) -> bool {
	for &h in view.foreign_houses {
		if h.hostile && max(abs(h.x - x), abs(h.y - y)) <= BRAIN3_HOSTILE_KEEP { return true }
	}
	for &s in view.others {
		if s.hostile && s.class == .Soldier && max(abs(s.x - x), abs(s.y - y)) <= BRAIN3_HOSTILE_KEEP { return true }
	}
	return false
}

// brain3_find_far is Q3's wider search for a house brain v2's rings (3-20
// cells round the store) never fit: Bone Valley's Viking barracks found no
// anchor there in any run (every lattice cell Ground_Blocked), so player 0
// never had one. Same rule as brain2_find_site, rings
// BRAIN2_SITE_REACH+1 .. BRAIN3_FAR_REACH.
brain3_find_far :: proc(view: ^Player_View, house, cx, cy: int, needs: Maybe(Player_Map_Resource) = nil) -> (x, y: int, found: bool) {
	for r in BRAIN2_SITE_REACH + 1 ..= BRAIN3_FAR_REACH {
		best_x, best_y, best_d := 0, 0, max(int)
		for dy in -r ..= r {
			for dx in -r ..= r {
				if max(abs(dx), abs(dy)) != r { continue }
				ax, ay := cx + dx, cy + dy
				if ax < 0 || ay < 0 { continue }
				if _, _, sx, sy := ground_cell_point(ax, ay); sx != 0 || sy != 0 { continue }
				d := dx * dx + dy * dy
				if d >= best_d { continue }
				if brain3_near_hostile(view, ax, ay) { continue }
				if player_view_check_place(view, house, ax, ay) != .None { continue }
				if resource, has := needs.?; has {
					range := resource == .Fish ? BRAIN2_FISH_RANGE : BRAIN2_GAME_RANGE
					if !player_view_resource_near(view, resource, ax, ay, range) { continue }
				}
				best_x, best_y, best_d = ax, ay, d
			}
		}
		if best_d < max(int) { return best_x, best_y, true }
	}
	return 0, 0, false
}

// brain3_retrying is L3': the row's last site search failed less than
// BRAIN2_SITE_RETRY seconds ago (expired entries are dropped).
brain3_retrying :: proc(m: ^Brain3_Memory, view: ^Player_View, house: int) -> bool {
	for i := len(m.retry) - 1; i >= 0; i -= 1 {
		if m.retry[i].until <= view.seconds { ordered_remove(&m.retry, i); continue }
		if m.retry[i].house == house { return true }
	}
	return false
}

@(private = "file")
brain3_place :: proc(m: ^Brain3_Memory, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if brain3_retrying(m, view, row.house) { return false }
	cx, cy, ok := brain2_centre(view)
	if !ok { return false }
	x, y, found := brain2_find_site(view, row.house, cx, cy, brain2_food_resource(row))
	if !found {
		append(&m.retry, Brain2_Retry{house = row.house, until = view.seconds + BRAIN2_SITE_RETRY})
		return false
	}
	append(&m.orders, Command_Place_Site{house = row.house, x = x, y = y})
	return true
}

@(private = "file")
brain3_has_kind :: proc(view: ^Player_View, kind: Player_House_Kind) -> bool {
	for &h in view.houses { if h.kind == kind { return true } }
	for &s in view.sites {
		if row := brain2_menu_row(view, s.house); row != nil && row.kind == kind { return true }
	}
	return false
}

@(private = "file")
brain3_build :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	if .G1 not_in m.off { brain3_update_ground(m, view) }
	if len(view.menu) == 0 || brain3_sites_now(m, view) >= BRAIN2_MAX_SITES { return }
	// F1 first: brain v2 builds food while it is wanted. (A stricter gate, one
	// slot kept for F1 and a full producer of slack, was measured and was
	// worse for the Vikings: docs/AI.md, Brain v3.)
	// Q3's barracks comes before F1's gate: brain v2's F1 has already had this
	// pass (it runs first), and in a growing tribe F1 wants food at most
	// passes, so behind the gate player 0 never placed his barracks although
	// he made spears and leather armour.
	if .Q3 not_in m.off && !brain3_has_kind(view, .Barracks) && brain3_makes_kit(view) {
		for &row in view.menu {
			if row.kind != .Barracks || !brain2_affordable(view, &row) { continue }
			if brain3_place(m, view, &row) { m.barracks_sites += 1; return }
			// Brain v2's rings found nothing: the wider search (Q3').
			if cx, cy, ok := brain2_centre(view); ok {
				if x, y, found := brain3_find_far(view, row.house, cx, cy); found {
					append(&m.orders, Command_Place_Site{house = row.house, x = x, y = y})
					m.barracks_sites += 1
					m.far_sites += 1
					return
				}
			}
		}
	}
	// G1: brain v3's own F1 over the houses with ground left (brain v2's F1,
	// which ran first, counts dead tents). Then its gate on the same count.
	if .G1 not_in m.off {
		if brain3_live_capacity(m, view) < brain2_food_target(view, true) {
			if brain3_place_food(m, view) { m.food_sites += 1; return }
			// No tent fits where the map shows game or fish: the grounds are
			// thinning, so F4's chain goes on.
			if .F4 not_in m.off && brain3_bread(m, view) { m.bread_sites += 1 }
			return
		}
	} else if brain2_planned_capacity(view) < brain2_food_target(view, true) { return }
	// F4 bread chain once the tribe is large or a tent's ground is dead.
	if .F4 not_in m.off && brain3_bread_wanted(m, view) && brain3_bread(m, view) { m.bread_sites += 1; return }
	// F3 stock guard: E1's 15 per producer is a fixed estimate; when the food
	// stored falls below BRAIN3_FOOD_STOCK_PER_HEAD per settler and no food
	// site stands, one more food row is placed where the map shows its
	// resource.
	if brain3_food_stock_low(view) && brain3_place_food(m, view) { m.food_sites += 1; return }
	// T3's school.
	if .T3 not_in m.off && !brain3_has_kind(view, .School) && brain3_certificate_wanted(view, m) >= 0 {
		for &row in view.menu {
			if row.kind == .School && brain2_affordable(view, &row) && brain3_place(m, view, &row) { m.school_sites += 1; return }
		}
	}
	// U1 and W2.
	if .W2 in m.off { return }
	path_row, _ := brain3_next_unlock(view, m)
	idle := brain3_idle_without_place(view)
	if row := brain3_workshop_choice(m, view); row != nil {
		if row != path_row && idle < BRAIN3_IDLE_BUILD { return }
		if brain3_place(m, view, row) {
			if row == path_row { m.path_sites += 1 } else { m.workshop_sites += 1 }
		}
	}
}

// ---------------------------------------------------------------- D1 defence

// brain3_intruder: the hostile soldier (view.others) nearest to (x, y) among
// those within BRAIN3_DEFEND_RANGE cells of one of his houses or sites; -1.
brain3_intruder :: proc(view: ^Player_View, x, y: int) -> int {
	best, best_d := -1, max(int)
	for &o in view.others {
		if !o.hostile || o.class != .Soldier { continue }
		near := false
		for &h in view.houses {
			if max(abs(h.x - o.x), abs(h.y - o.y)) <= BRAIN3_DEFEND_RANGE { near = true; break }
		}
		if !near {
			for &s in view.sites {
				if max(abs(s.x - o.x), abs(s.y - o.y)) <= BRAIN3_DEFEND_RANGE { near = true; break }
			}
		}
		if !near { continue }
		d := (o.x - x) * (o.x - x) + (o.y - y) * (o.y - y)
		if d < best_d { best, best_d = o.settler, d }
	}
	return best
}

// brain3_soldier_busy: this turn already gives him an order (brain v1's Eat!
// or Sleep!, Q3's kit).
@(private = "file")
brain3_soldier_busy :: proc(m: ^Brain3_Memory, settler: int) -> bool {
	for order in m.orders {
		#partial switch c in order {
		case Command_Eat: if c.settler == settler { return true }
		case Command_Sleep: if c.settler == settler { return true }
		case Command_Barracks: if c.settler == settler { return true }
		case Command_Attack: if c.settler == settler { return true }
		}
	}
	return false
}

// brain3_defend is D1: every BRAIN3_DEFEND_PERIOD seconds each of his
// soldiers on the map, not eating, asleep or ordered this turn, attacks the
// nearest hostile soldier standing within BRAIN3_DEFEND_RANGE of his houses
// (the human's right-click on the enemy). Traced: one Mayan soldier killed 24
// of player 0's settlers in ten minutes while his own soldiers stood idle.
@(private = "file")
brain3_defend :: proc(m: ^Brain3_Memory, view: ^Player_View) {
	if view.seconds < m.next_defend { return }
	m.next_defend = view.seconds + BRAIN3_DEFEND_PERIOD
	for &s in view.settlers {
		if s.class != .Soldier || s.inside || s.errand != .None || brain3_soldier_busy(m, s.settler) { continue }
		target := brain3_intruder(view, s.x, s.y)
		if target < 0 { return }
		append(&m.orders, Command_Attack{settler = s.settler, target = target})
		m.defend_orders += 1
	}
}

// ---------------------------------------------------------------- F4 bread

// The bread chain: the farmer's grain, the mill's flour, the well's water and
// the bakery's food. Grain regrows where it is sown; game and fish do not
// come back fast enough for a tribe of 60.
BRAIN3_BREAD_CHAIN := [?]string{"farmer_tent", "miller_house", "fountain_tent", "baker_house"}

// brain3_bread_wanted is F4's trigger: BRAIN3_BREAD_POPULATION settlers, or a
// food house whose ground G1 counts as dead.
brain3_bread_wanted :: proc(m: ^Brain3_Memory, view: ^Player_View) -> bool {
	if len(view.settlers) >= BRAIN3_BREAD_POPULATION { return true }
	for &h in view.houses {
		if brain2_makes_food(&h) && brain3_ground_dead(m, view, h.workplace) { return true }
	}
	return false
}

// brain3_bread places the first house of the chain he neither has nor builds,
// when his build window offers it and he can pay; a house not yet offered
// holds the chain (U1, P1 and T3 open the bakery: it is on the unlock path).
// The well's site needs ground water (the preview's No_Water refusal).
brain3_bread :: proc(m: ^Brain3_Memory, view: ^Player_View) -> bool {
	for name in BRAIN3_BREAD_CHAIN {
		if brain3_count_name(view, name) > 0 { continue }
		row := brain3_menu_named(view, name)
		if row == nil || !brain2_affordable(view, row) { return false }
		return brain3_place(m, view, row)
	}
	return false
}

// brain3_unlocks_gained: the chart's houses his build window now offers.
brain3_unlocks_gained :: proc(view: ^Player_View) -> int {
	n := 0
	for &row in view.menu {
		if brain3_unlock_job(view, row.name) >= 0 { n += 1 }
	}
	return n
}
