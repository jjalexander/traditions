package cultures

// Brain v0 (docs/AI.md, "Brain v0"): a rule-based computer player that uses
// only the orders the windows give, reading only its Player_View. It staffs
// the workplaces the way the original's computer player does
// (docs/research/ai/computer_player.md §3.2), without the original's
// certificate cheat: a man learns a trade only from his Change Trade list or
// at school.
//
// Rules, in the order a turn applies them:
//
// R1 Pending orders. A man given Change Trade (or sent to school) for a
//    workplace is remembered; once he holds a trade the workplace employs, he
//    is sent there (Assign workplace). A pending order is dropped when the man
//    or the house is gone, or after BRAIN0_TRADE_WAIT (Change Trade) or
//    BRAIN0_SCHOOL_WAIT (school) seconds.
// R2 Refusals. A man whose order was refused rests BRAIN0_COOLDOWN seconds
//    before he is chosen again, so a refused order is not repeated every second.
// R3 Staffing, every BRAIN0_STAFF_PERIOD seconds. Wanted workers: 2 for a
//    store, 1 for any other workplace (the original's rule); schools,
//    dwellings and barracks are skipped. A tower or barracks lists a soldier
//    trade, which no Change Trade list offers, so it never finds a man and is
//    skipped too. Houses that make food (food in their output) come first,
//    then the rest by index. Each house short of workers and with a free place
//    takes at most one new man per pass.
// R4 The man: the nearest own man who takes a workplace, has none (or only a
//    scripted visitor's place, where he does no work), is not studying, not
//    pending and not resting. His trade, in this order:
//    a. his current trade works there: Assign workplace at once;
//    b. a trade the house employs is on his Change Trade list: Change Trade,
//       mastered rows first, then the lowest job number; Assign follows (R1);
//    c. a trade the house employs is a course the school offers him (it needs
//       a certificate his tribe has a master of) and one of his schools has a
//       seat: Enroll at the nearest such school; Assign follows once he holds
//       the master's trade (R1);
//    d. otherwise the next nearest man.
// R5 Bonus points: each man with a point spends one per turn on strength (a
//    work cycle costs less food) up to the cap, then stamina (less sleep),
//    then rhetoric and piety.
// R6 Merchant posts: a merchant with both posts empty gets the two stores
//    nearest to him, when the player has two or more.
// R7 Store limits are left at their defaults (no cap): nothing in the
//    measurements says a cap helps yet.
//
// The file reads nothing but the view and its own memory
// (computer_brain_test.odin checks the source).

BRAIN0_STAFF_PERIOD :: 5.0
BRAIN0_TRADE_WAIT :: 30.0
BRAIN0_SCHOOL_WAIT :: 300.0
BRAIN0_COOLDOWN :: 30.0
BRAIN0_STORE_WORKERS :: 2

Brain0_Pending_Kind :: enum u8 {
	Trade,
	School,
}

Brain0_Pending :: struct {
	settler:   int,
	workplace: int,
	kind:      Brain0_Pending_Kind,
	since:     f64,
}

Brain0_Rest :: struct {
	settler: int,
	until:   f64,
}

Brain0_Memory :: struct {
	seed:          u32,
	next_staffing: f64,
	pending:       [dynamic]Brain0_Pending,
	resting:       [dynamic]Brain0_Rest,
	// This turn's orders; the slice think returns.
	orders:        [dynamic]Player_Command,
	// Men a wrapping brain keeps for its own use (brain v2's builders); R4
	// never picks them. Empty for brain v0 and v1.
	reserved:      [dynamic]int,
	// Counters for the docs and tests.
	assigned, trade_changes, enrolled, bonus_spent, posts_set: int,
}

computer_player_brain0 :: proc(player: int, seed: u32) -> Computer_Player {
	memory := new(Brain0_Memory)
	memory.seed = computer_player_seed(seed, player)
	// Players start their staffing passes on different seconds.
	memory.next_staffing = f64(player % int(BRAIN0_STAFF_PERIOD))
	return Computer_Player{name = "brain0", player = player, memory = memory, think = brain0_think, destroy = brain0_destroy}
}

@(private = "file")
brain0_destroy :: proc(memory: rawptr) {
	m := (^Brain0_Memory)(memory)
	delete(m.pending)
	delete(m.resting)
	delete(m.orders)
	delete(m.reserved)
	free(m)
}

brain0_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	m := (^Brain0_Memory)(memory)
	clear(&m.orders)
	if view.eliminated { return nil }
	brain0_note_refusals(m, view)
	brain0_resolve_pending(m, view)
	if view.seconds >= m.next_staffing {
		m.next_staffing = view.seconds + BRAIN0_STAFF_PERIOD
		brain0_staff(m, view)
	}
	brain0_spend_bonus(m, view)
	brain0_merchant_posts(m, view)
	return m.orders[:]
}

// brain0_settler finds his own living settler in the view.
brain0_settler :: proc(view: ^Player_View, settler: int) -> ^Player_Settler_View {
	for &s in view.settlers { if s.settler == settler { return &s } }
	return nil
}

brain0_house :: proc(view: ^Player_View, workplace: int) -> ^Player_House_View {
	for &h in view.houses { if h.workplace == workplace { return &h } }
	return nil
}

// R2: every refused order's settler rests.
@(private = "file")
brain0_note_refusals :: proc(m: ^Brain0_Memory, view: ^Player_View) {
	for result, i in view.last_results {
		if result == .None || i >= len(view.last_orders) { continue }
		settler := -1
		#partial switch c in view.last_orders[i] {
		case Command_Change_Trade: settler = c.settler
		case Command_Assign_Workplace: settler = c.settler
		case Command_Enroll: settler = c.settler
		case Command_Spend_Bonus: settler = c.settler
		case Command_Assign_Post: settler = c.settler
		}
		if settler < 0 { continue }
		brain0_rest(m, settler, view.seconds + BRAIN0_COOLDOWN)
		// A refused Assign or Enroll ends the pending order behind it.
		for j := len(m.pending) - 1; j >= 0; j -= 1 {
			if m.pending[j].settler == settler { ordered_remove(&m.pending, j) }
		}
	}
	for i := len(m.resting) - 1; i >= 0; i -= 1 {
		if m.resting[i].until <= view.seconds { ordered_remove(&m.resting, i) }
	}
}

@(private = "file")
brain0_rest :: proc(m: ^Brain0_Memory, settler: int, until: f64) {
	for &r in m.resting {
		if r.settler == settler { r.until = max(r.until, until); return }
	}
	append(&m.resting, Brain0_Rest{settler = settler, until = until})
}

@(private = "file")
brain0_resting :: proc(m: ^Brain0_Memory, settler: int) -> bool {
	for r in m.resting { if r.settler == settler { return true } }
	return false
}

@(private = "file")
brain0_is_pending :: proc(m: ^Brain0_Memory, settler: int) -> bool {
	for p in m.pending { if p.settler == settler { return true } }
	return false
}

// R1: send in the men whose trade now fits; drop the stale orders.
@(private = "file")
brain0_resolve_pending :: proc(m: ^Brain0_Memory, view: ^Player_View) {
	for i := len(m.pending) - 1; i >= 0; i -= 1 {
		p := m.pending[i]
		s := brain0_settler(view, p.settler)
		h := brain0_house(view, p.workplace)
		wait := p.kind == .Trade ? BRAIN0_TRADE_WAIT : BRAIN0_SCHOOL_WAIT
		if s == nil || h == nil || view.seconds - p.since > wait {
			ordered_remove(&m.pending, i)
			continue
		}
		if s.studying { continue }
		if !job_set_has(h.jobs, s.job) { continue }
		append(&m.orders, Command_Assign_Workplace{settler = p.settler, workplace = p.workplace})
		m.assigned += 1
		ordered_remove(&m.pending, i)
	}
}

// brain0_wanted is R3's wanted worker count of a house; 0 skips it.
brain0_wanted :: proc(h: ^Player_House_View) -> int {
	#partial switch h.kind {
	case .Storage: return min(BRAIN0_STORE_WORKERS, h.places)
	case .Workshop, .Other:
		if job_set_count(h.jobs) == 0 { return 0 }
		return min(1, h.places)
	}
	return 0
}

// brain0_makes_food: food is one of the house's outputs.
brain0_makes_food :: proc(h: ^Player_House_View) -> bool {
	return GOOD_FOOD in h.stock.outgoing
}

// R3 and R4.
@(private = "file")
brain0_staff :: proc(m: ^Brain0_Memory, view: ^Player_View) {
	// Food houses first, then the rest, each group by index (the view's order).
	for pass in 0 ..< 2 {
		for &h in view.houses {
			if brain0_makes_food(&h) != (pass == 0) { continue }
			wanted := brain0_wanted(&h)
			// The men sent in this turn (R1) count as there.
			workers := h.workers
			for order in m.orders {
				if c, is_assign := order.(Command_Assign_Workplace); is_assign && c.workplace == h.workplace { workers += 1 }
			}
			if wanted == 0 || workers >= wanted || workers >= h.places { continue }
			if brain0_house_pending(m, h.workplace) { continue }
			brain0_staff_house(m, view, &h)
		}
	}
}

@(private = "file")
brain0_house_pending :: proc(m: ^Brain0_Memory, workplace: int) -> bool {
	for p in m.pending { if p.workplace == workplace { return true } }
	return false
}

// brain0_free_man: R4's candidate test.
brain0_free_man :: proc(m: ^Brain0_Memory, s: ^Player_Settler_View, ordered: []int) -> bool {
	if !s.takes_workplace || s.studying { return false }
	if s.workplace >= 0 && s.slot != .Visitor { return false }
	if brain0_is_pending(m, s.settler) || brain0_resting(m, s.settler) { return false }
	for o in ordered { if o == s.settler { return false } }
	for r in m.reserved { if r == s.settler { return false } }
	return true
}

// brain0_pick_trade is R4 b: a trade of the house on his list, mastered rows
// first, then the lowest job number; -1 for none.
brain0_pick_trade :: proc(s: ^Player_Settler_View, h: ^Player_House_View) -> int {
	best, best_mastered := -1, false
	for job in 0 ..= MAX_JOB_NUMBER {
		if job == CIVILIAN_JOB || !job_set_has(h.jobs, job) || !job_set_has(s.trades, job) { continue }
		mastered := job_set_has(s.trades_mastered, job)
		if best < 0 || (mastered && !best_mastered) { best, best_mastered = job, mastered }
	}
	return best
}

// brain0_pick_course is R4 c: a course of his that the house employs, the
// lowest job number; -1 for none.
brain0_pick_course :: proc(s: ^Player_Settler_View, h: ^Player_House_View) -> int {
	for job in 0 ..= MAX_JOB_NUMBER {
		if job_set_has(h.jobs, job) && job_set_has(s.courses, job) { return job }
	}
	return -1
}

@(private = "file")
brain0_distance :: proc(ax, ay, bx, by: int) -> int {
	return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
}

@(private = "file")
brain0_staff_house :: proc(m: ^Brain0_Memory, view: ^Player_View, h: ^Player_House_View) {
	// Candidates nearest first; ties by settler index (the view's order).
	tried := make([dynamic]int, context.temp_allocator)
	for {
		best: ^Player_Settler_View
		best_distance := max(int)
		for &s in view.settlers {
			if !brain0_free_man(m, &s, tried[:]) || brain0_already_ordered(m, s.settler) { continue }
			d := brain0_distance(s.x, s.y, h.x, h.y)
			if d < best_distance { best, best_distance = &s, d }
		}
		if best == nil { return }
		append(&tried, best.settler)
		if job_set_has(h.jobs, best.job) {
			append(&m.orders, Command_Assign_Workplace{settler = best.settler, workplace = h.workplace})
			m.assigned += 1
			return
		}
		if job := brain0_pick_trade(best, h); job >= 0 {
			append(&m.orders, Command_Change_Trade{settler = best.settler, job = job})
			append(&m.pending, Brain0_Pending{settler = best.settler, workplace = h.workplace, kind = .Trade, since = view.seconds})
			m.trade_changes += 1
			return
		}
		if course := brain0_pick_course(best, h); course >= 0 {
			if school := brain0_school_with_seat(m, view, best); school >= 0 {
				append(&m.orders, Command_Enroll{settler = best.settler, school = school, trainee = course})
				append(&m.pending, Brain0_Pending{settler = best.settler, workplace = h.workplace, kind = .School, since = view.seconds})
				m.enrolled += 1
				return
			}
		}
	}
}

// brain0_already_ordered: he has an order this turn.
@(private = "file")
brain0_already_ordered :: proc(m: ^Brain0_Memory, settler: int) -> bool {
	for order in m.orders {
		#partial switch c in order {
		case Command_Change_Trade: if c.settler == settler { return true }
		case Command_Assign_Workplace: if c.settler == settler { return true }
		case Command_Enroll: if c.settler == settler { return true }
		}
	}
	return false
}

// brain0_school_with_seat: his nearest school with a free seat, counting the
// pupils already sent this turn; -1 for none.
brain0_school_with_seat :: proc(m: ^Brain0_Memory, view: ^Player_View, s: ^Player_Settler_View) -> int {
	best, best_distance := -1, max(int)
	for &h in view.houses {
		if h.kind != .School { continue }
		sent := 0
		for order in m.orders {
			if c, is_enroll := order.(Command_Enroll); is_enroll && c.school == h.workplace { sent += 1 }
		}
		if h.workers + sent >= h.places { continue }
		d := brain0_distance(s.x, s.y, h.x, h.y)
		if d < best_distance { best, best_distance = h.workplace, d }
	}
	return best
}

// R5.
@(private = "file")
brain0_spend_bonus :: proc(m: ^Brain0_Memory, view: ^Player_View) {
	for &s in view.settlers {
		if s.bonus_points <= 0 || brain0_resting(m, s.settler) { continue }
		for characteristic in ([]Characteristic{.Strength, .Stamina, .Rhetoric, .Piety}) {
			if s.characteristics[characteristic] >= MAX_CHARACTERISTIC { continue }
			append(&m.orders, Command_Spend_Bonus{settler = s.settler, characteristic = characteristic})
			m.bonus_spent += 1
			break
		}
	}
}

// R6.
@(private = "file")
brain0_merchant_posts :: proc(m: ^Brain0_Memory, view: ^Player_View) {
	for &s in view.settlers {
		if s.job != JOB_MERCHANT || s.posts[0] != MERCHANT_NO_POST || s.posts[1] != MERCHANT_NO_POST || brain0_resting(m, s.settler) { continue }
		first, second := -1, -1
		first_distance, second_distance := max(int), max(int)
		for &h in view.houses {
			if h.kind != .Storage { continue }
			d := brain0_distance(s.x, s.y, h.x, h.y)
			if d < first_distance {
				second, second_distance = first, first_distance
				first, first_distance = h.workplace, d
			} else if d < second_distance {
				second, second_distance = h.workplace, d
			}
		}
		if second < 0 { continue }
		append(&m.orders, Command_Assign_Post{settler = s.settler, slot = 0, workplace = first})
		append(&m.orders, Command_Assign_Post{settler = s.settler, slot = 1, workplace = second})
		m.posts_set += 1
	}
}
