package cultures

// Brain v2 (docs/AI.md, "Brain v2"): brain v1 plus building. It feeds first,
// lets a birth happen only when food production covers the newborn, builds
// homes, a school and a barracks when they are of use, and keeps its builders.
// Like v0 and v1 it reads only its Player_View (the build window's rows in
// `menu`, the preview's verdict from player_view_check_place, and what the map
// shows of fish and game from player_view_resource_near) and acts only by
// Player_Commands.
//
// Rules, in the order a turn applies them:
//
// V1 Brain v1 runs first (computer_brain1.odin; brain v0's staffing inside it)
//    with two changes: brain v0 never picks the reserved builders (K1), and
//    B1 removes the births it may not order.
// K1 Builders: when the build window offers anything, up to BRAIN2_BUILDERS
//    own men holding a builder trade (55, 11) are reserved: the staffing rule
//    never gives them another trade or workplace. While a site stands and
//    fewer builders exist, a free man whose Change Trade list has the builder
//    trainee row is given it. A reserved builder with no workplace is sent to
//    the site with the fewest builders (Assign workplace).
// E1 Food estimate: each own staffed house that makes food (food in its
//    output) feeds BRAIN2_FED_PER_PRODUCER settlers (brain2_food_capacity).
//    The value is this brain's policy: under brain v1 three such houses fed 42-43
//    Eskimos and Native Americans with their stores still rising.
// B1 Births look ahead: brain v1's Get a boy / girl is kept only when E1's
//    capacity covers the living settlers, the births already ordered and the
//    newborn (brain2_birth_allowed). Stock alone never opens it.
// F1 Feed first, in the build pass (every BRAIN2_BUILD_PERIOD): when the
//    planned capacity (staffed, unstaffed and building food houses) is below
//    the population plus BRAIN2_FOOD_MARGIN, a food house of the menu is
//    placed: the type with the fewest own houses and sites whose resource
//    (fish for a fisher, game for a hunter) the map shows near a free anchor
//    (brain2_find_site).
// F2 A food house nobody can staff: when it stands empty and no free man has
//    its trade on his list, one man of a workshop that makes no building
//    material (wood, stone, clay, pelt) and has that trade on his list is
//    detached; brain v0's food-first pass then sends him.
// H1 Homes: each dwelling holding fewer families than its Level allows gets
//    the nearest homeless adult woman (Assign a home), one per pass (brain v1
//    only fills empty dwellings). In the build pass, when homeless women are
//    left with no room anywhere and E1's capacity covers the population, a
//    dwelling of the menu is placed near the store.
// T1 Train: when the menu has a school, he has none, and an empty workshop
//    employs a trade that some free man can study (a school course) but not
//    take from his Change Trade list, a school is placed. Brain v0's R4c
//    then enrols men in that trade.
// Q1 Equip: tool and shoe makers are workshops, which brain v0 staffs
//    already. A barracks is placed only when the menu has one, he has no
//    barracks, and his stock holds beer or a weapon and an armour to kit a
//    soldier with; brain v1's S3 then gives the soldiers beer, and S1/S2
//    keep Eat! and Sleep!.
// L1 Build limits: at most BRAIN2_MAX_SITES sites at once; one placement per
//    pass; a type is placed only when the stock holds every material it needs
//    beyond what the standing sites still need, and (for a workshop) a free
//    or detachable man has one of its trades on his list; a type that found no
//    anchor is not searched again for BRAIN2_SITE_RETRY seconds.
//
// The file reads nothing but the view and its own memory
// (computer_brain_test.odin checks the source).

BRAIN2_BUILDERS :: 2
BRAIN2_FED_PER_PRODUCER :: 15
BRAIN2_FOOD_MARGIN :: 2
BRAIN2_BUILD_PERIOD :: 15.0
BRAIN2_MAX_SITES :: 2
BRAIN2_SITE_RETRY :: 120.0
// The site search: rings round the store from BRAIN2_SITE_NEAR to
// BRAIN2_SITE_REACH cells, fish within BRAIN2_FISH_RANGE steps of the anchor,
// game within BRAIN2_GAME_RANGE (this brain's policy, not game values).
BRAIN2_SITE_NEAR :: 3
BRAIN2_SITE_REACH :: 20
BRAIN2_FISH_RANGE :: 6
BRAIN2_GAME_RANGE :: 15
JOB_BUILDER_ROW :: 55

Brain2_Retry :: struct {
	house: int,
	until: f64,
}

Brain2_Memory :: struct {
	inner:      Computer_Player,
	next_build: f64,
	retry:      [dynamic]Brain2_Retry,
	// Sites seen in the view; one that turns up among the houses is finished.
	sites_seen: [dynamic]int,
	orders:     [dynamic]Player_Command,
	// Counters for the docs and tests.
	sites_placed, sites_finished, food_sites, home_sites, school_sites, barracks_sites: int,
	births_held, builders_made, builders_sent, detached, homes_filled: int,
	// Brain v3's F1 fix (computer_brain3.odin): F1's margin also counts the
	// births already ordered. Off for brain v2, so its runs are unchanged.
	margin_counts_births: bool,
}

computer_player_brain2 :: proc(player: int, seed: u32) -> Computer_Player {
	memory := new(Brain2_Memory)
	memory.inner = computer_player_brain1(player, seed)
	memory.next_build = f64(3 + player % int(BRAIN2_BUILD_PERIOD))
	return Computer_Player{name = "brain2", player = player, memory = memory, think = brain2_think, destroy = brain2_destroy}
}

@(private = "file")
brain2_destroy :: proc(memory: rawptr) {
	m := (^Brain2_Memory)(memory)
	destroy_computer_player(&m.inner)
	delete(m.retry)
	delete(m.sites_seen)
	delete(m.orders)
	free(m)
}

// brain2_staffing is brain v0's memory inside brain v1.
brain2_staffing :: proc(m: ^Brain2_Memory) -> ^Brain0_Memory {
	inner := (^Brain1_Memory)(m.inner.memory)
	if inner == nil { return nil }
	return (^Brain0_Memory)(inner.staffing.memory)
}

brain2_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	m := (^Brain2_Memory)(memory)
	clear(&m.orders)
	if view.eliminated { return nil }
	brain2_note_sites(m, view)
	brain2_reserve_builders(m, view)
	// V1 with B1.
	if m.inner.think != nil {
		allowed := brain2_birth_allowed(view)
		for order in m.inner.think(m.inner.memory, view) {
			if _, is_birth := order.(Command_Give_Birth); is_birth && !allowed {
				m.births_held += 1
				continue
			}
			append(&m.orders, order)
		}
	}
	brain2_builders(m, view)
	brain2_fill_homes(m, view)
	if view.seconds >= m.next_build {
		m.next_build = view.seconds + BRAIN2_BUILD_PERIOD
		brain2_free_food_worker(m, view)
		brain2_build(m, view)
	}
	return m.orders[:]
}

// The sites he placed, and those finished since.
@(private = "file")
brain2_note_sites :: proc(m: ^Brain2_Memory, view: ^Player_View) {
	for i := len(m.sites_seen) - 1; i >= 0; i -= 1 {
		w := m.sites_seen[i]
		still := false
		for &s in view.sites { if s.workplace == w { still = true } }
		if still { continue }
		if brain0_house(view, w) != nil { m.sites_finished += 1 }
		ordered_remove(&m.sites_seen, i)
	}
	for &s in view.sites {
		seen := false
		for w in m.sites_seen { if w == s.workplace { seen = true } }
		if !seen { append(&m.sites_seen, s.workplace) }
	}
}

// ---------------------------------------------------------------- E1, B1

brain2_makes_food :: proc(h: ^Player_House_View) -> bool {
	return (h.kind == .Workshop || h.kind == .Other) && GOOD_FOOD in h.stock.outgoing
}

// brain2_food_capacity is E1: settlers his staffed food houses feed.
brain2_food_capacity :: proc(view: ^Player_View) -> int {
	staffed := 0
	for &h in view.houses { if brain2_makes_food(&h) && h.workers > 0 { staffed += 1 } }
	return staffed * BRAIN2_FED_PER_PRODUCER
}

// brain2_planned_capacity counts every food house he has or builds, staffed
// or not (F1 builds no more while those are coming).
brain2_planned_capacity :: proc(view: ^Player_View) -> int {
	planned := 0
	for &h in view.houses { if brain2_makes_food(&h) { planned += 1 } }
	for &s in view.sites {
		if row := brain2_menu_row(view, s.house); row != nil && GOOD_FOOD in row.outgoing { planned += 1 }
	}
	return planned * BRAIN2_FED_PER_PRODUCER
}

// brain2_food_target is F1's threshold: the population plus the margin, and
// with `count_births` (brain v3) the births already ordered too, so F1 builds
// for the mouths B1 has let in and the two gates cannot wait for each other.
brain2_food_target :: proc(view: ^Player_View, count_births: bool) -> int {
	target := len(view.settlers) + BRAIN2_FOOD_MARGIN
	if count_births {
		for &s in view.settlers { if s.birth_order != 0 { target += 1 } }
	}
	return target
}

// brain2_birth_allowed is B1: capacity for the living, the births ordered and
// one more.
brain2_birth_allowed :: proc(view: ^Player_View) -> bool {
	expected := 0
	for &s in view.settlers { if s.birth_order != 0 { expected += 1 } }
	return brain2_food_capacity(view) >= len(view.settlers) + expected + 1
}

// ---------------------------------------------------------------- K1

@(private = "file")
brain2_is_builder :: proc(s: ^Player_Settler_View) -> bool {
	return s.job == JOB_BUILDER_TRAINEE || s.job == JOB_BUILDER_MASTER
}

@(private = "file")
brain2_reserve_builders :: proc(m: ^Brain2_Memory, view: ^Player_View) {
	staffing := brain2_staffing(m)
	if staffing == nil { return }
	clear(&staffing.reserved)
	if len(view.menu) == 0 { return }
	// Those at a site first, then the idle ones, by index.
	for pass in 0 ..< 2 {
		for &s in view.settlers {
			if len(staffing.reserved) >= BRAIN2_BUILDERS { return }
			if !brain2_is_builder(&s) { continue }
			at_site := s.workplace >= 0 && s.slot == .Builder
			idle := s.workplace < 0
			if (pass == 0 && at_site) || (pass == 1 && idle) { append(&staffing.reserved, s.settler) }
		}
	}
}

// brain2_ordered: an order of this turn names him already.
@(private = "file")
brain2_ordered :: proc(m: ^Brain2_Memory, settler: int) -> bool {
	for order in m.orders {
		#partial switch c in order {
		case Command_Change_Trade: if c.settler == settler { return true }
		case Command_Assign_Workplace: if c.settler == settler { return true }
		case Command_Detach_Workplace: if c.settler == settler { return true }
		case Command_Enroll: if c.settler == settler { return true }
		case Command_Assign_Home: if c.settler == settler { return true }
		}
	}
	return false
}

// brain2_free: a man brain v0 could staff with (no workplace, not studying).
@(private = "file")
brain2_free :: proc(s: ^Player_Settler_View) -> bool {
	return s.takes_workplace && !s.studying && (s.workplace < 0 || s.slot == .Visitor)
}

@(private = "file")
brain2_reserved :: proc(m: ^Brain2_Memory, settler: int) -> bool {
	staffing := brain2_staffing(m)
	if staffing == nil { return false }
	for r in staffing.reserved { if r == settler { return true } }
	return false
}

@(private = "file")
brain2_builders :: proc(m: ^Brain2_Memory, view: ^Player_View) {
	if len(view.sites) == 0 { return }
	builders := 0
	for &s in view.settlers { if brain2_is_builder(&s) { builders += 1 } }
	if builders < BRAIN2_BUILDERS {
		for &s in view.settlers {
			if !brain2_free(&s) || brain2_is_builder(&s) || !job_set_has(s.trades, JOB_BUILDER_ROW) || brain2_ordered(m, s.settler) { continue }
			append(&m.orders, Command_Change_Trade{settler = s.settler, job = JOB_BUILDER_ROW})
			m.builders_made += 1
			break
		}
	}
	for &s in view.settlers {
		if !brain2_is_builder(&s) || s.workplace >= 0 || !brain2_reserved(m, s.settler) || brain2_ordered(m, s.settler) { continue }
		best, fewest := -1, max(int)
		for &site in view.sites {
			sent := 0
			for order in m.orders {
				if c, ok := order.(Command_Assign_Workplace); ok && c.workplace == site.workplace { sent += 1 }
			}
			if site.builders + sent < fewest { best, fewest = site.workplace, site.builders + sent }
		}
		if best < 0 { break }
		append(&m.orders, Command_Assign_Workplace{settler = s.settler, workplace = best})
		m.builders_sent += 1
	}
}

// ---------------------------------------------------------------- F2

@(private = "file")
brain2_material_house :: proc(h: ^Player_House_View) -> bool {
	for good in CONSTRUCTION_SLOT_GOODS { if good in h.stock.outgoing { return true } }
	return false
}

// brain2_detachable: a man working in a workshop that makes no building
// material and no food.
@(private = "file")
brain2_detachable :: proc(view: ^Player_View, s: ^Player_Settler_View) -> bool {
	if !s.takes_workplace || s.workplace < 0 || s.slot == .Builder || s.slot == .Visitor { return false }
	h := brain0_house(view, s.workplace)
	return h != nil && h.kind == .Workshop && !brain2_makes_food(h) && !brain2_material_house(h)
}

@(private = "file")
brain2_has_trade :: proc(s: ^Player_Settler_View, jobs: Job_Set) -> bool {
	for job in 0 ..= MAX_JOB_NUMBER {
		if job != CIVILIAN_JOB && job_set_has(jobs, job) && (job_set_has(s.trades, job) || s.job == job) { return true }
	}
	return false
}

@(private = "file")
brain2_free_food_worker :: proc(m: ^Brain2_Memory, view: ^Player_View) {
	for &h in view.houses {
		if !brain2_makes_food(&h) || h.workers > 0 || h.places <= 0 { continue }
		free_man := false
		for &s in view.settlers {
			if brain2_free(&s) && !brain2_reserved(m, s.settler) && brain2_has_trade(&s, h.jobs) { free_man = true; break }
		}
		if free_man { continue }
		for &s in view.settlers {
			if !brain2_detachable(view, &s) || !brain2_has_trade(&s, h.jobs) || brain2_ordered(m, s.settler) { continue }
			append(&m.orders, Command_Detach_Workplace{settler = s.settler})
			m.detached += 1
			return
		}
	}
}

// ---------------------------------------------------------------- H1

@(private = "file")
brain2_fill_homes :: proc(m: ^Brain2_Memory, view: ^Player_View) {
	for &h in view.houses {
		if h.kind != .Dwelling || h.residents == 0 || h.families >= h.family_capacity { continue }
		best, best_distance := -1, max(int)
		for &s in view.settlers {
			if !s.adult || !s.female || s.has_home || brain2_ordered(m, s.settler) { continue }
			d := brain2_distance(s.x, s.y, h.x, h.y)
			if d < best_distance { best, best_distance = s.settler, d }
		}
		if best < 0 { return }
		append(&m.orders, Command_Assign_Home{settler = best, home = h.workplace})
		m.homes_filled += 1
		return
	}
}

// brain2_homeless_left: homeless adult women and no dwelling with room.
brain2_homeless_left :: proc(view: ^Player_View) -> bool {
	homeless := 0
	for &s in view.settlers { if s.adult && s.female && !s.has_home { homeless += 1 } }
	if homeless == 0 { return false }
	for &h in view.houses {
		if h.kind == .Dwelling && h.family_capacity > 0 && h.families < h.family_capacity { return false }
	}
	return true
}

// ---------------------------------------------------------------- L1 and the build pass

brain2_menu_row :: proc(view: ^Player_View, house: int) -> ^Player_Menu_House {
	for &row in view.menu { if row.house == house { return &row } }
	return nil
}

// brain2_affordable is L1's material test: the stock holds the row's
// materials beyond what the standing sites still need.
brain2_affordable :: proc(view: ^Player_View, row: ^Player_Menu_House) -> bool {
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		owed := 0
		for &s in view.sites { owed += max(s.needed[slot] - s.delivered[slot] - s.used[slot], 0) }
		if view.goods[CONSTRUCTION_SLOT_GOODS[slot]] - owed < row.needed[slot] { return false }
	}
	return true
}

// brain2_staffable is L1's staffing test for a workshop: a free man (not a
// reserved builder) or a detachable one has one of its trades on his list.
brain2_staffable :: proc(m: ^Brain2_Memory, view: ^Player_View, row: ^Player_Menu_House) -> bool {
	if row.kind != .Workshop && row.kind != .Other { return true }
	for &s in view.settlers {
		if brain2_reserved(m, s.settler) { continue }
		if (brain2_free(&s) || brain2_detachable(view, &s)) && brain2_has_trade(&s, row.jobs) { return true }
	}
	return false
}

@(private = "file")
brain2_retrying :: proc(m: ^Brain2_Memory, view: ^Player_View, house: int) -> bool {
	for i := len(m.retry) - 1; i >= 0; i -= 1 {
		if m.retry[i].until <= view.seconds { ordered_remove(&m.retry, i); continue }
		if m.retry[i].house == house { return true }
	}
	return false
}

@(private = "file")
brain2_distance :: proc(ax, ay, bx, by: int) -> int {
	return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
}

// brain2_centre is where he builds round: his store, else his first house,
// else his first settler.
brain2_centre :: proc(view: ^Player_View) -> (x, y: int, ok: bool) {
	for &h in view.houses { if h.kind == .Storage { return h.x, h.y, true } }
	if len(view.houses) > 0 { return view.houses[0].x, view.houses[0].y, true }
	if len(view.settlers) > 0 { return view.settlers[0].x, view.settlers[0].y, true }
	return 0, 0, false
}

// brain2_find_site is the site search: the anchor nearest the centre, ring by
// ring (square rings from BRAIN2_SITE_NEAR to BRAIN2_SITE_REACH), on the
// terrain-point lattice, that the preview accepts (player_view_check_place:
// the human's check) and, with `needs`, near that resource on the map.
brain2_find_site :: proc(view: ^Player_View, house, cx, cy: int, needs: Maybe(Player_Map_Resource)) -> (x, y: int, found: bool) {
	for r in BRAIN2_SITE_NEAR ..= BRAIN2_SITE_REACH {
		best_x, best_y, best_d := 0, 0, max(int)
		for dy in -r ..= r {
			for dx in -r ..= r {
				if max(abs(dx), abs(dy)) != r { continue }
				ax, ay := cx + dx, cy + dy
				if ax < 0 || ay < 0 { continue }
				// One cell in four is a terrain point's own cell.
				if _, _, sx, sy := ground_cell_point(ax, ay); sx != 0 || sy != 0 { continue }
				d := dx * dx + dy * dy
				if d >= best_d { continue }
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

// brain2_food_resource is the map resource a food house's trade lives on.
brain2_food_resource :: proc(row: ^Player_Menu_House) -> Maybe(Player_Map_Resource) {
	if job_set_has(row.jobs, 13) || job_set_has(row.jobs, 54) { return .Fish }
	if job_set_has(row.jobs, 12) || job_set_has(row.jobs, 56) { return .Game }
	return nil
}

// brain2_count_type: his houses and sites of a type.
@(private = "file")
brain2_count_type :: proc(view: ^Player_View, house: int) -> int {
	n := 0
	for &h in view.houses { if h.house == house { n += 1 } }
	for &s in view.sites { if s.house == house { n += 1 } }
	return n
}

@(private = "file")
brain2_has_kind :: proc(view: ^Player_View, kind: Player_House_Kind) -> bool {
	for &h in view.houses { if h.kind == kind { return true } }
	for &s in view.sites {
		if row := brain2_menu_row(view, s.house); row != nil && row.kind == kind { return true }
	}
	return false
}

// brain2_try_place places one row if L1 allows and a site is found.
@(private = "file")
brain2_try_place :: proc(m: ^Brain2_Memory, view: ^Player_View, row: ^Player_Menu_House, needs: Maybe(Player_Map_Resource)) -> bool {
	if !brain2_affordable(view, row) || !brain2_staffable(m, view, row) || brain2_retrying(m, view, row.house) { return false }
	cx, cy, ok := brain2_centre(view)
	if !ok { return false }
	x, y, found := brain2_find_site(view, row.house, cx, cy, needs)
	if !found {
		append(&m.retry, Brain2_Retry{house = row.house, until = view.seconds + BRAIN2_SITE_RETRY})
		return false
	}
	append(&m.orders, Command_Place_Site{house = row.house, x = x, y = y})
	m.sites_placed += 1
	return true
}

// brain2_school_needed is T1's need: an empty workshop employs a trade that a
// free man can study but not take from his list.
brain2_school_needed :: proc(view: ^Player_View) -> bool {
	for &h in view.houses {
		if h.kind != .Workshop || h.workers > 0 || h.places <= 0 { continue }
		for &s in view.settlers {
			if !brain2_free(&s) || brain2_has_trade(&s, h.jobs) { continue }
			for job in 0 ..= MAX_JOB_NUMBER {
				if job_set_has(h.jobs, job) && job_set_has(s.courses, job) { return true }
			}
		}
	}
	return false
}

// brain2_kit_in_stock is Q1's goods test: beer, or a weapon and an armour.
brain2_kit_in_stock :: proc(view: ^Player_View) -> bool {
	if view.goods[GOOD_BEER] > 0 { return true }
	weapon := view.goods[GOOD_BOW] + view.goods[GOOD_SPEAR] + view.goods[GOOD_SWORD]
	armour := view.goods[GOOD_LEATHER_ARMOUR] + view.goods[GOOD_IRON_ARMOUR]
	return weapon > 0 && armour > 0
}

// F1, H1, T1, Q1 under L1: one placement per pass, in that order.
@(private = "file")
brain2_build :: proc(m: ^Brain2_Memory, view: ^Player_View) {
	if len(view.menu) == 0 || len(view.sites) >= BRAIN2_MAX_SITES { return }
	population := len(view.settlers)
	// F1.
	if brain2_planned_capacity(view) < brain2_food_target(view, m.margin_counts_births) {
		// The food rows, fewest own houses and sites first.
		for _ in 0 ..< len(view.menu) {
			best: ^Player_Menu_House
			best_count := max(int)
			for &row in view.menu {
				if GOOD_FOOD not_in row.outgoing || brain2_retrying(m, view, row.house) { continue }
				if !brain2_affordable(view, &row) || !brain2_staffable(m, view, &row) { continue }
				if n := brain2_count_type(view, row.house); n < best_count { best, best_count = &row, n }
			}
			if best == nil { break }
			if brain2_try_place(m, view, best, brain2_food_resource(best)) {
				m.food_sites += 1
				return
			}
		}
	}
	// H1.
	if brain2_homeless_left(view) && brain2_food_capacity(view) >= population {
		for &row in view.menu {
			if row.kind != .Dwelling || brain2_has_dwelling_site(view) { continue }
			if brain2_try_place(m, view, &row, nil) { m.home_sites += 1; return }
		}
	}
	// T1.
	if !brain2_has_kind(view, .School) && brain2_school_needed(view) {
		for &row in view.menu {
			if row.kind != .School { continue }
			if brain2_try_place(m, view, &row, nil) { m.school_sites += 1; return }
		}
	}
	// Q1.
	if !brain2_has_kind(view, .Barracks) && brain2_kit_in_stock(view) {
		for &row in view.menu {
			if row.kind != .Barracks { continue }
			if brain2_try_place(m, view, &row, nil) { m.barracks_sites += 1; return }
		}
	}
}

@(private = "file")
brain2_has_dwelling_site :: proc(view: ^Player_View) -> bool {
	for &s in view.sites {
		if row := brain2_menu_row(view, s.house); row != nil && row.kind == .Dwelling { return true }
	}
	return false
}
