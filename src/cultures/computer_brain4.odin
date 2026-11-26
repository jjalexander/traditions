package cultures

// Brain v4: brain v3 (computer_brain3.odin) plus food-first staffing (docs/AI.md,
// "Brain v4"). Brain v3's player 1 (seed 1) stalled at 26 people from minute 40:
// 9 men at work, of them one hunter and one fisher, while the woodworker, quarry,
// miner and joiner kept one man each and the goods store held 384. No man was
// free (the two idle ones are brain v2's reserved builders), so no rule ever put
// a second man in a food tent, food ran out at minute 80 and births stopped.
//
// S4: while food is short, one man every BRAIN4_FEED_PERIOD seconds goes to a
// food house with live ground (G1) and a free place: a free man first, else a
// worker from a non-food workshop whose every output the store holds
// BRAIN4_SURPLUS of. He is sent straight there (Change trade, then Assign when
// the trade has switched), never detached to wait for another rule: brain v3's
// detach-and-hope F4 churned 115-235 times.
// K4: P1 never takes a man out of a food house (Brain3_Memory.keep_food_men), so
// it does not undo S4.

BRAIN4_FEED_PERIOD :: 30.0
// Policy, not game data. Food is short while the workers of food houses with
// live ground, at BRAIN4_FED_PER_WORKER settlers each, feed fewer than the
// settlers and the stock is under BRAIN3_FOOD_STOCK_PER_HEAD a head.
BRAIN4_FED_PER_WORKER :: 10
// A workshop may give a man to food while the store holds this many of each of
// its outputs.
BRAIN4_SURPLUS :: 15

Brain4_Rule :: enum {
	S4, // food-first staffing
	K4, // P1 leaves food houses alone
}

Brain4_Pending :: struct {
	settler, workplace: int,
	since:              f64,
}

Brain4_Memory :: struct {
	inner:     Computer_Player,
	off:       bit_set[Brain4_Rule],
	next_feed: f64,
	orders:    [dynamic]Player_Command,
	pending:   [dynamic]Brain4_Pending,
	// Counters for the docs and tests.
	fed_free, fed_moved, fed_assigned: int,
}

computer_player_brain4 :: proc(player: int, seed: u32, off: bit_set[Brain4_Rule] = {}) -> Computer_Player {
	memory := new(Brain4_Memory)
	memory.off = off
	memory.inner = computer_player_brain3(player, seed)
	if b3 := (^Brain3_Memory)(memory.inner.memory); b3 != nil { b3.keep_food_men = .K4 not_in off }
	return Computer_Player{name = "brain4", player = player, memory = memory, think = brain4_think, destroy = brain4_destroy}
}

@(private = "file")
brain4_destroy :: proc(memory: rawptr) {
	m := (^Brain4_Memory)(memory)
	destroy_computer_player(&m.inner)
	delete(m.orders)
	delete(m.pending)
	free(m)
}

brain4_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	m := (^Brain4_Memory)(memory)
	clear(&m.orders)
	if view.eliminated { return nil }
	if m.inner.think != nil {
		for order in m.inner.think(m.inner.memory, view) { append(&m.orders, order) }
	}
	brain4_resolve_pending(m, view)
	if .S4 not_in m.off && view.seconds >= m.next_feed && brain4_food_short(m, view) {
		if brain4_feed(m, view) { m.next_feed = view.seconds + BRAIN4_FEED_PERIOD }
	}
	return m.orders[:]
}

// brain4_brain3: the inner brain v3's memory (G1's ground, its pending list).
@(private = "file")
brain4_brain3 :: proc(m: ^Brain4_Memory) -> ^Brain3_Memory {
	return (^Brain3_Memory)(m.inner.memory)
}

// brain4_food_workers: the workers in food houses whose ground G1 still sees.
brain4_food_workers :: proc(b3: ^Brain3_Memory, view: ^Player_View) -> int {
	n := 0
	for &h in view.houses {
		if !brain2_makes_food(&h) { continue }
		if b3 != nil && brain3_ground_dead(b3, view, h.workplace) { continue }
		n += h.workers
	}
	return n
}

// brain4_food_short is S4's trigger: the stock is under
// BRAIN3_FOOD_STOCK_PER_HEAD a head and the staffed food houses feed fewer than
// the settlers.
brain4_food_short :: proc(m: ^Brain4_Memory, view: ^Player_View) -> bool {
	people := len(view.settlers)
	if view.goods[GOOD_FOOD] >= BRAIN3_FOOD_STOCK_PER_HEAD * people { return false }
	return brain4_food_workers(brain4_brain3(m), view) * BRAIN4_FED_PER_WORKER < people
}

// brain4_surplus_house: a non-food workshop that makes something and whose
// every output the store holds BRAIN4_SURPLUS of.
brain4_surplus_house :: proc(view: ^Player_View, h: ^Player_House_View) -> bool {
	if h.kind != .Workshop || brain2_makes_food(h) || card(h.stock.outgoing) == 0 { return false }
	for good in h.stock.outgoing {
		if view.goods[good] < BRAIN4_SURPLUS { return false }
	}
	return true
}

// brain4_named: an order of this turn, or a pending trade change of any brain
// layer, already names him.
@(private = "file")
brain4_named :: proc(m: ^Brain4_Memory, settler: int) -> bool {
	for order in m.orders {
		#partial switch c in order {
		case Command_Change_Trade: if c.settler == settler { return true }
		case Command_Assign_Workplace: if c.settler == settler { return true }
		case Command_Detach_Workplace: if c.settler == settler { return true }
		case Command_Enroll: if c.settler == settler { return true }
		case Command_Barracks: if c.settler == settler { return true }
		case Command_Assign_Home: if c.settler == settler { return true }
		}
	}
	for p in m.pending { if p.settler == settler { return true } }
	if b3 := brain4_brain3(m); b3 != nil {
		for p in b3.pending { if p.settler == settler { return true } }
	}
	return false
}

@(private = "file")
brain4_reserved :: proc(m: ^Brain4_Memory, settler: int) -> bool {
	b3 := brain4_brain3(m)
	if b3 == nil { return false }
	b2 := (^Brain2_Memory)(b3.inner.memory)
	if b2 == nil { return false }
	staffing := brain2_staffing(b2)
	if staffing == nil { return false }
	for r in staffing.reserved { if r == settler { return true } }
	return false
}

// brain4_queued: men this turn's orders or a pending list send to the house.
@(private = "file")
brain4_queued :: proc(m: ^Brain4_Memory, workplace: int) -> int {
	n := 0
	for order in m.orders {
		if c, ok := order.(Command_Assign_Workplace); ok && c.workplace == workplace { n += 1 }
	}
	for p in m.pending { if p.workplace == workplace { n += 1 } }
	if b3 := brain4_brain3(m); b3 != nil {
		for p in b3.pending { if p.workplace == workplace { n += 1 } }
	}
	return n
}

// brain4_feed is S4: the food house with live ground and a free place that has
// the fewest workers gets the nearest man who can work it, a free man before a
// surplus workshop's worker. True when a man was sent.
brain4_feed :: proc(m: ^Brain4_Memory, view: ^Player_View) -> bool {
	b3 := brain4_brain3(m)
	tried := make([dynamic]int, context.temp_allocator)
	for {
		target: ^Player_House_View
		for &h in view.houses {
			if !brain2_makes_food(&h) || h.kind != .Workshop || h.places <= 0 { continue }
			if b3 != nil && brain3_ground_dead(b3, view, h.workplace) { continue }
			skip := false
			for t in tried { if t == h.workplace { skip = true } }
			if skip { continue }
			workers := h.workers + brain4_queued(m, h.workplace)
			if workers >= h.places { continue }
			if target == nil || workers < target.workers + brain4_queued(m, target.workplace) { target = &h }
		}
		if target == nil { return false }
		append(&tried, target.workplace)
		if s, from_work := brain4_pick_man(m, view, target); s != nil {
			brain4_send(m, view, s, target)
			if from_work { m.fed_moved += 1 } else { m.fed_free += 1 }
			return true
		}
	}
}

// brain4_pick_man: the nearest free man (not reserved) with a trade of the
// house on his list; else the nearest worker of a surplus workshop who has one.
brain4_pick_man :: proc(m: ^Brain4_Memory, view: ^Player_View, h: ^Player_House_View) -> (^Player_Settler_View, bool) {
	for pass in 0 ..< 2 {
		best: ^Player_Settler_View
		best_d := max(int)
		for &s in view.settlers {
			if !s.takes_workplace || s.studying || brain4_reserved(m, s.settler) || brain4_named(m, s.settler) { continue }
			if pass == 0 && !brain3_free(&s) { continue }
			if pass == 1 {
				if brain3_free(&s) || s.workplace < 0 || s.slot != .Worker { continue }
				from := brain0_house(view, s.workplace)
				if from == nil || !brain4_surplus_house(view, from) { continue }
			}
			if job, _ := brain3_trade_for(&s, h.jobs); job < 0 { continue }
			d := (s.x - h.x) * (s.x - h.x) + (s.y - h.y) * (s.y - h.y)
			if d < best_d { best, best_d = &s, d }
		}
		if best != nil { return best, pass == 1 }
	}
	return nil, false
}

@(private = "file")
brain4_send :: proc(m: ^Brain4_Memory, view: ^Player_View, s: ^Player_Settler_View, h: ^Player_House_View) {
	job, now := brain3_trade_for(s, h.jobs)
	if now {
		append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
		m.fed_assigned += 1
		return
	}
	// Change trade takes effect at once and frees him (docs/JOB_SYSTEM.md),
	// so the Assign goes in the same turn. A pending Assign one turn later came
	// too late: brain v0 had already sent him back to the workshop he left
	// (seed 1, 47-119 moves and 1-59 arrivals per player).
	append(&m.orders, Command_Change_Trade{settler = s.settler, job = job})
	append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
	append(&m.pending, Brain4_Pending{settler = s.settler, workplace = h.workplace, since = view.seconds})
	m.fed_assigned += 1
}

// brain4_resolve_pending: a man whose trade has switched goes to his food
// house; the order lapses after BRAIN3_TRADE_WAIT or once he works elsewhere.
@(private = "file")
brain4_resolve_pending :: proc(m: ^Brain4_Memory, view: ^Player_View) {
	for i := len(m.pending) - 1; i >= 0; i -= 1 {
		p := m.pending[i]
		s := brain0_settler(view, p.settler)
		h := brain0_house(view, p.workplace)
		if s == nil || h == nil || view.seconds - p.since > BRAIN3_TRADE_WAIT || (s.workplace >= 0 && s.slot != .Visitor) {
			ordered_remove(&m.pending, i)
			continue
		}
		if s.job != CIVILIAN_JOB && job_set_has(h.jobs, s.job) {
			ordered_remove(&m.pending, i)
			if !brain4_named(m, s.settler) && h.workers < h.places {
				append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = h.workplace})
				m.fed_assigned += 1
			}
		}
	}
}
