package cultures

// Brain v1 (docs/AI.md, "Brain v1"): brain v0's staffing plus homes,
// families, the soldiers' Eat!/Sleep! and the barracks' beer, all through the
// orders the windows give (player_commands.odin), reading only its
// Player_View.
//
// Rules, in the order a turn applies them:
//
// V0 Staffing: brain v0 runs unchanged first (computer_brain.odin, R1..R7);
//    its orders come first in the turn.
// F1 Homes, every BRAIN1_HOME_PERIOD (30 s, the original's pass 0x45e8d7,
//    computer_player.md §3.4): each own dwelling with no residents gets the
//    nearest own adult woman without a home within BRAIN1_HOME_RANGE (100)
//    cells: Assign a home, which moves her husband and child with her. One
//    family per empty dwelling per pass; a dwelling with a family is not
//    filled further (the original's rule).
// F2 Marriage, every BRAIN1_FAMILY_PERIOD (60 s, 0x45fbf3, §4.1): each own
//    adult woman with a home and no husband: rand % 100 <= 15 -> Look for
//    spouse. A refused order (Nobody_Found: nobody in reach) rests her
//    BRAIN1_COOLDOWN seconds; one already searching is skipped (the original
//    does not check, so its roll can restart a search).
// F3 Births, in the same 60 s pass: each own woman the ring offers Get a boy /
//    girl (fertile: married, homed, no child) with no birth order yet, while
//    a. her home's pantry holds >= BRAIN1_BIRTH_PANTRY (4) food units (the
//       birth takes 4; the original asks for 3, 0x419ae3(2,0)),
//    b. the tribe's food is healthy (brain1_food_healthy: food in its houses
//       >= BRAIN1_FOOD_PER_HEAD per living settler and the average food bar
//       >= BRAIN1_FOOD_BAR percent; the brief's gate, in place of none in the
//       original), and
//    c. the population is below BRAIN1_POPULATION_LIMIT (80, the original's
//       UnitLimit default; the mission's AI_UnitLimit is not in the view):
//    rand % 100: 0..5 a girl, 6..40 a boy, else nothing (the original's roll).
// S1 Eat!, every turn: each own directly controlled settler (soldier, scout)
//    standing outside, not on an errand, whose food bar is below
//    BRAIN1_EAT_BELOW percent and who has an own house holding food within
//    BRAIN1_EAT_REACH cells is ordered to eat from where he stands (Eat! on his
//    own cell: he eats the nearest food from there). He is not ordered again
//    for BRAIN1_EAT_RETRY seconds (a search that finds nothing ends quietly).
// S2 Sleep!, every turn: such a settler not hungry by S1 whose sleep bar is
//    below BRAIN1_SLEEP_BELOW percent: Sleep!. Not again for BRAIN1_EAT_RETRY.
// S3 Beer, every turn: for each own barracks holding beer, with no recruit
//    on the way: the nearest own soldier outside, on no errand, fed and rested
//    (both bars >= BRAIN1_KIT_FIT percent), carrying under BRAIN1_BEER_BELOW
//    units (the window's offer line) is recruited (Assign workplace on the
//    barracks). Once he is inside: Support with beer while the barracks holds
//    beer and he is under the line, then Leave barracks, in the same turn. A
//    recruit not inside after BRAIN1_KIT_WAIT seconds is forgotten.
//
// The rolls use the brain's own generator seeded from --seed and the player.
// The file reads nothing but the view and its own memory
// (computer_brain_test.odin checks the source).

BRAIN1_HOME_PERIOD :: 30.0
BRAIN1_FAMILY_PERIOD :: 60.0
BRAIN1_HOME_RANGE :: 100
BRAIN1_COOLDOWN :: 30.0
BRAIN1_MARRY_ROLL :: 15
BRAIN1_GIRL_ROLL :: 5
BRAIN1_BOY_ROLL :: 40
BRAIN1_BIRTH_PANTRY :: 4
BRAIN1_FOOD_PER_HEAD :: 1
BRAIN1_FOOD_BAR :: 50
// Brain v3's B3 bar (policy): below a working tribe's 40-45 %, above hunger.
BRAIN3_BIRTH_FOOD_BAR :: 35
BRAIN1_POPULATION_LIMIT :: 80
BRAIN1_EAT_BELOW :: 30
BRAIN1_SLEEP_BELOW :: 25
BRAIN1_EAT_REACH :: 50
BRAIN1_EAT_RETRY :: 30.0
BRAIN1_KIT_FIT :: 50
BRAIN1_BEER_BELOW :: 100
BRAIN1_KIT_WAIT :: 120.0

Brain1_Kit :: struct {
	settler, barracks: int,
	since:             f64,
}

Brain1_Memory :: struct {
	rng:         u32,
	// Brain v0, run first each turn.
	staffing:    Computer_Player,
	next_homes:  f64,
	next_family: f64,
	resting:     [dynamic]Brain0_Rest,
	kits:        [dynamic]Brain1_Kit,
	orders:      [dynamic]Player_Command,
	// Brain v3 only (docs/AI.md, Brain v3, B3): F3 b keeps the stock test
	// and drops the food-bar test. False for brain v1 and v2 (their hashes).
	births_ignore_bar: bool,
	// Counters for the docs and tests.
	homes, searches, boys, girls, eat_orders, sleep_orders, recruits, beer, leaves: int,
}

computer_player_brain1 :: proc(player: int, seed: u32) -> Computer_Player {
	memory := new(Brain1_Memory)
	memory.rng = computer_player_seed(seed, player) | 1
	memory.staffing = computer_player_brain0(player, seed)
	// Players start their passes on different seconds.
	memory.next_homes = f64(player % int(BRAIN1_HOME_PERIOD))
	memory.next_family = f64((player * 7) % int(BRAIN1_FAMILY_PERIOD))
	return Computer_Player{name = "brain1", player = player, memory = memory, think = brain1_think, destroy = brain1_destroy}
}

@(private = "file")
brain1_destroy :: proc(memory: rawptr) {
	m := (^Brain1_Memory)(memory)
	destroy_computer_player(&m.staffing)
	delete(m.resting)
	delete(m.kits)
	delete(m.orders)
	free(m)
}

// brain1_roll is rand % 100 from the brain's own xorshift generator.
@(private = "file")
brain1_roll :: proc(m: ^Brain1_Memory) -> int {
	x := m.rng
	x ~= x << 13
	x ~= x >> 17
	x ~= x << 5
	m.rng = x
	return int(x % 100)
}

brain1_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	m := (^Brain1_Memory)(memory)
	clear(&m.orders)
	if view.eliminated { return nil }
	brain1_note_refusals(m, view)
	// V0: brain v0's orders first.
	if m.staffing.think != nil {
		for order in m.staffing.think(m.staffing.memory, view) { append(&m.orders, order) }
	}
	if view.seconds >= m.next_homes {
		m.next_homes = view.seconds + BRAIN1_HOME_PERIOD
		brain1_homes(m, view)
	}
	if view.seconds >= m.next_family {
		m.next_family = view.seconds + BRAIN1_FAMILY_PERIOD
		brain1_families(m, view)
	}
	brain1_soldiers(m, view)
	brain1_beer(m, view)
	return m.orders[:]
}

// A refused order of brain v1's rests its settler.
@(private = "file")
brain1_note_refusals :: proc(m: ^Brain1_Memory, view: ^Player_View) {
	for result, i in view.last_results {
		if result == .None || i >= len(view.last_orders) { continue }
		settler := -1
		#partial switch c in view.last_orders[i] {
		case Command_Search_Spouse: settler = c.settler
		case Command_Assign_Home: settler = c.settler
		case Command_Give_Birth: settler = c.settler
		case Command_Barracks: settler = c.settler
		case Command_Assign_Workplace:
			// A refused recruit ends his kit-out.
			for j := len(m.kits) - 1; j >= 0; j -= 1 {
				if m.kits[j].settler == c.settler { ordered_remove(&m.kits, j); settler = c.settler }
			}
		}
		if settler >= 0 { brain1_rest(m, settler, view.seconds + BRAIN1_COOLDOWN) }
	}
	for i := len(m.resting) - 1; i >= 0; i -= 1 {
		if m.resting[i].until <= view.seconds { ordered_remove(&m.resting, i) }
	}
}

@(private = "file")
brain1_rest :: proc(m: ^Brain1_Memory, settler: int, until: f64) {
	for &r in m.resting {
		if r.settler == settler { r.until = max(r.until, until); return }
	}
	append(&m.resting, Brain0_Rest{settler = settler, until = until})
}

@(private = "file")
brain1_resting :: proc(m: ^Brain1_Memory, settler: int) -> bool {
	for r in m.resting { if r.settler == settler { return true } }
	return false
}

@(private = "file")
brain1_distance :: proc(ax, ay, bx, by: int) -> int {
	return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
}

// F1.
@(private = "file")
brain1_homes :: proc(m: ^Brain1_Memory, view: ^Player_View) {
	chosen := make([dynamic]int, context.temp_allocator)
	for &h in view.houses {
		if h.kind != .Dwelling || h.family_capacity <= 0 || h.residents > 0 { continue }
		best, best_distance := -1, BRAIN1_HOME_RANGE * BRAIN1_HOME_RANGE + 1
		for &s in view.settlers {
			if !s.adult || !s.female || s.has_home || brain1_resting(m, s.settler) { continue }
			taken := false
			for c in chosen { if c == s.settler { taken = true } }
			if taken { continue }
			d := brain1_distance(s.x, s.y, h.x, h.y)
			if d < best_distance { best, best_distance = s.settler, d }
		}
		if best < 0 { continue }
		append(&chosen, best)
		append(&m.orders, Command_Assign_Home{settler = best, home = h.workplace})
		m.homes += 1
	}
}

// brain1_food_healthy is F3 b: food in the tribe's houses for every living
// settler and an average food bar at or above BRAIN1_FOOD_BAR.
// With `ignore_bar` (brain v3's B3) the bar test is the softer
// BRAIN3_BIRTH_FOOD_BAR: settlers eat below 25 % and gain 20 points away from
// home, so a tribe whose men all work settles near 40-45 % with its stock
// rising, and the 50 % test held every birth; 35 % still stops births when
// the tribe goes hungry (docs/AI.md, Brain v3).
brain1_food_healthy :: proc(view: ^Player_View, ignore_bar := false) -> bool {
	people := len(view.settlers)
	if people == 0 { return false }
	if view.goods[GOOD_FOOD] < BRAIN1_FOOD_PER_HEAD * people { return false }
	total := 0
	for &s in view.settlers { total += s.needs[.Food] }
	return total / people >= (ignore_bar ? BRAIN3_BIRTH_FOOD_BAR : BRAIN1_FOOD_BAR)
}

// F2 and F3.
@(private = "file")
brain1_families :: proc(m: ^Brain1_Memory, view: ^Player_View) {
	healthy := brain1_food_healthy(view, m.births_ignore_bar)
	population := len(view.settlers)
	for &s in view.settlers {
		if !s.adult || !s.female || !s.has_home || brain1_resting(m, s.settler) { continue }
		if !s.has_partner {
			if !s.seeks_spouse || s.errand == .Search_Partner { continue }
			if brain1_roll(m) <= BRAIN1_MARRY_ROLL {
				append(&m.orders, Command_Search_Spouse{settler = s.settler})
				m.searches += 1
			}
			continue
		}
		if !s.fertile || s.birth_order != 0 || !healthy || population >= BRAIN1_POPULATION_LIMIT { continue }
		home := brain0_house(view, s.home)
		if home == nil || stock_units(&home.stock, GOOD_FOOD) < BRAIN1_BIRTH_PANTRY { continue }
		roll := brain1_roll(m)
		switch {
		case roll <= BRAIN1_GIRL_ROLL:
			append(&m.orders, Command_Give_Birth{settler = s.settler, boy = false})
			m.girls += 1
		case roll <= BRAIN1_BOY_ROLL:
			append(&m.orders, Command_Give_Birth{settler = s.settler, boy = true})
			m.boys += 1
		}
	}
}

// brain1_food_in_reach: an own house holding food within BRAIN1_EAT_REACH.
@(private = "file")
brain1_food_in_reach :: proc(view: ^Player_View, x, y: int) -> bool {
	for &h in view.houses {
		if stock_units(&h.stock, GOOD_FOOD) <= 0 { continue }
		if brain1_distance(x, y, h.x, h.y) <= BRAIN1_EAT_REACH * BRAIN1_EAT_REACH { return true }
	}
	return false
}

// brain1_kit_settler: he is on his way to a barracks for beer (S3).
@(private = "file")
brain1_kit_settler :: proc(m: ^Brain1_Memory, settler: int) -> bool {
	for k in m.kits { if k.settler == settler { return true } }
	return false
}

// S1 and S2.
@(private = "file")
brain1_soldiers :: proc(m: ^Brain1_Memory, view: ^Player_View) {
	for &s in view.settlers {
		if !s.controlled || s.inside || s.errand != .None || !s.tracked { continue }
		if brain1_resting(m, s.settler) || brain1_kit_settler(m, s.settler) { continue }
		if s.needs[.Food] < BRAIN1_EAT_BELOW && brain1_food_in_reach(view, s.x, s.y) {
			append(&m.orders, Command_Eat{settler = s.settler, x = s.x, y = s.y})
			brain1_rest(m, s.settler, view.seconds + BRAIN1_EAT_RETRY)
			m.eat_orders += 1
			continue
		}
		if s.needs[.Sleep] < BRAIN1_SLEEP_BELOW {
			append(&m.orders, Command_Sleep{settler = s.settler})
			brain1_rest(m, s.settler, view.seconds + BRAIN1_EAT_RETRY)
			m.sleep_orders += 1
		}
	}
}

// S3.
@(private = "file")
brain1_beer :: proc(m: ^Brain1_Memory, view: ^Player_View) {
	// The recruits: inside -> beer and leave; gone or late -> forgotten.
	for i := len(m.kits) - 1; i >= 0; i -= 1 {
		k := m.kits[i]
		s := brain0_settler(view, k.settler)
		h := brain0_house(view, k.barracks)
		if s == nil || h == nil || view.seconds - k.since > BRAIN1_KIT_WAIT {
			ordered_remove(&m.kits, i)
			continue
		}
		if s.errand != .Barracks || s.in_house != k.barracks { continue }
		if s.beer < BRAIN1_BEER_BELOW && stock_units(&h.stock, GOOD_BEER) > 0 {
			append(&m.orders, Command_Barracks{settler = k.settler, workplace = k.barracks, option = int(Barracks_Option.Beer)})
			m.beer += 1
		}
		append(&m.orders, Command_Barracks{settler = k.settler, workplace = k.barracks, option = int(Barracks_Option.Leave)})
		m.leaves += 1
		ordered_remove(&m.kits, i)
	}
	for &h in view.houses {
		if h.kind != .Barracks || stock_units(&h.stock, GOOD_BEER) <= 0 { continue }
		busy := false
		for k in m.kits { if k.barracks == h.workplace { busy = true } }
		if busy { continue }
		best, best_distance := -1, max(int)
		for &s in view.settlers {
			if s.class != .Soldier || s.inside || s.errand != .None || s.beer >= BRAIN1_BEER_BELOW { continue }
			if s.needs[.Food] < BRAIN1_KIT_FIT || s.needs[.Sleep] < BRAIN1_KIT_FIT { continue }
			if brain1_resting(m, s.settler) || brain1_kit_settler(m, s.settler) || brain1_ordered(m, s.settler) { continue }
			d := brain1_distance(s.x, s.y, h.x, h.y)
			if d < best_distance { best, best_distance = s.settler, d }
		}
		if best < 0 { continue }
		append(&m.orders, Command_Assign_Workplace{settler = best, workplace = h.workplace})
		append(&m.kits, Brain1_Kit{settler = best, barracks = h.workplace, since = view.seconds})
		m.recruits += 1
	}
}

// brain1_ordered: he already has an Eat! or Sleep! this turn.
@(private = "file")
brain1_ordered :: proc(m: ^Brain1_Memory, settler: int) -> bool {
	for order in m.orders {
		#partial switch c in order {
		case Command_Eat: if c.settler == settler { return true }
		case Command_Sleep: if c.settler == settler { return true }
		}
	}
	return false
}
