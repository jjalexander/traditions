package cultures

import "core:slice"
import "core:strings"
import "core:testing"

// The rule language (computer_script.odin) and its engine side
// (computer_script_ai.odin) on hand-built views.

@(test)
script_parse_reads_rules_consts_and_path :: proc(t: ^testing.T) {
	text := `
; a comment
(defconst t 3)
(defrule
	(timer-triggered t)
	(not (food-wanted))
	(house-count joiner_tent < 2)
=>
	(build-path joiner_tent)
	(enable-timer t 15))
(defrule (sn builders == 2) (goods spear >= 1) => (set-sn builders 3) (disable-self))
`
	script, err, _ := script_parse(text)
	defer destroy_script(&script)
	testing.expect_value(t, err, "")
	testing.expect_value(t, len(script.rules), 2)
	if len(script.rules) == 2 {
		r := script.rules[0]
		testing.expect_value(t, r.line, 4)
		testing.expect_value(t, len(r.facts), 3)
		testing.expect(t, r.facts[0].kind == .Timer_Triggered && r.facts[0].index == 3)
		testing.expect(t, r.facts[1].kind == .Not && len(r.facts[1].children) == 1)
		testing.expect(t, r.facts[2].kind == .House_Count && r.facts[2].arg == "joiner_tent" && r.facts[2].op == .Lt && r.facts[2].value == 2)
		testing.expect(t, r.actions[1].kind == .Enable_Timer && r.actions[1].index == 3 && r.actions[1].value == 15)
		testing.expect(t, script.rules[1].facts[0].index == int(Script_Sn.Builders))
	}
	testing.expect_value(t, len(script.path), 1)
}

@(test)
script_parse_rejects_with_the_line :: proc(t: ^testing.T) {
	Case :: struct { text: string, line: int, says: string }
	cases := [?]Case{
		{"(defrule (true) => (no-such-action))", 1, "unknown action"},
		{"\n(defrule (no-such-fact) => (feed))", 2, "unknown fact"},
		{"(defrule (true) (feed))", 1, "=>"},
		{"(defrule (population <> 3) => (feed))", 1, "comparison"},
		{"(defrule (population < lots) => (feed))", 1, "unknown value"},
		{"(defrule (goods gold-bars > 1) => (feed))", 1, "unknown good"},
		{"(defrule (true) => (set-sn nonsense 1))", 1, "strategic number"},
		{"(defrule (goal 40 == 1) => (feed))", 1, "goal 40"},
		{"(defrule (true) =>\n (feed)", 1, "never closed"},
		{"(defrule (true) => (feed)))", 1, "unbalanced"},
		{"(defrule => (feed))", 1, "at least one fact"},
	}
	for c in cases {
		script, err, line := script_parse(c.text)
		testing.expectf(t, strings.contains(err, c.says), "%q: error %q, wanted %q", c.text, err, c.says)
		testing.expectf(t, line == c.line, "%q: line %d, wanted %d", c.text, line, c.line)
		testing.expect_value(t, len(script.rules), 0)
		delete(err)
	}
}

@(test)
script_built_in_script_loads :: proc(t: ^testing.T) {
	script, err, line := script_parse(SCRIPT_BUILT_IN)
	defer destroy_script(&script)
	testing.expectf(t, err == "", "default.per:%d: %s", line, err)
	testing.expect(t, len(script.rules) > 20)
	testing.expect_value(t, script.path[0], "joiner_tent")
	// The user's rule: the computer players build no school and send nobody
	// to one.
	for rule in script.rules {
		for act in rule.actions { testing.expect(t, act.kind != .Build_School && act.kind != .Enroll_Certificate) }
	}
}

// script_staff_view: a pioneer-only player's view with workshops (name, its
// one trade, places, workers; a food house when food) and men (trade,
// workplace or -1 for free, the trade on his Change Trade list or -1).
Script_Staff_House :: struct { name: string, job, places, workers: int, food: bool }
Script_Staff_Man :: struct { job, workplace, lists: int }
script_staff_orders :: proc(houses: []Script_Staff_House, men: []Script_Staff_Man, keep_food_men := 0, kept: []Script_Kept = nil) -> (changes, assigns: map[int]int, enrolls: int) {
	script, _, _ := script_parse("(defrule (true) => (pioneer))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.sn[.Keep_Food_Men] = keep_food_men
	for k in kept { append(&a.kept, k) }
	view: Player_View
	defer destroy_player_view(&view)
	for h, i in houses {
		v := Player_House_View{workplace = i, house = i + 1, name = h.name, kind = .Workshop, places = h.places, workers = h.workers, x = 10 * i}
		job_set_insert(&v.jobs, h.job)
		if h.food { v.stock.outgoing = {GOOD_FOOD} }
		append(&view.houses, v)
	}
	for m, i in men {
		s := Player_Settler_View{settler = 1 + i, job = m.job, workplace = m.workplace, slot = m.workplace >= 0 ? .Worker : .None, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
		if m.lists >= 0 { job_set_insert(&s.trades, m.lists) }
		append(&view.settlers, s)
	}
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view.seconds = 100
	changes = make(map[int]int, context.temp_allocator)
	assigns = make(map[int]int, context.temp_allocator)
	for order in script_think(a, &view) {
		#partial switch c in order {
		case Command_Change_Trade: changes[c.settler] = c.job
		case Command_Assign_Workplace: assigns[c.settler] = c.workplace
		case Command_Enroll: enrolls += 1
		}
	}
	return
}

// The user's rule: higher level houses are staffed by Change Trade, not
// school. A master farmer in a farm that keeps another farmer becomes the
// miller of the empty mill (no free man can).
@(test)
script_pioneer_makes_a_master_farmer_the_miller :: proc(t: ^testing.T) {
	FARMER, MILLER :: 40, 41
	changes, assigns, _ := script_staff_orders(
		{{"farmer_tent", FARMER, 3, 2, false}, {"miller_house", MILLER, 1, 0, false}},
		{{FARMER, 0, MILLER}, {FARMER, 0, -1}})
	testing.expect_value(t, changes[1], MILLER)
	testing.expect_value(t, assigns[1], 1)
	testing.expect_value(t, len(assigns), 1)
	// The farm's only farmer stays.
	changes, assigns, _ = script_staff_orders(
		{{"farmer_tent", FARMER, 3, 1, false}, {"miller_house", MILLER, 1, 0, false}},
		{{FARMER, 0, MILLER}})
	testing.expect_value(t, len(assigns), 0)
}

// A food house's master climbs when a free man can take his place: the lone
// hunter master becomes the shoemaker (the free man can hunt), unless
// keep-food-men is 1; and the lone shoemaker master becomes the tanner, since
// that hunter master can take his place.
@(test)
script_pioneer_lets_a_food_house_master_climb :: proc(t: ^testing.T) {
	HUNTER, SHOEMAKER, TANNER :: 50, 51, 52
	changes, assigns, _ := script_staff_orders(
		{{"hunter_tent", HUNTER, 2, 1, true}, {"shoemaker_house", SHOEMAKER, 1, 0, false}},
		{{HUNTER, 0, SHOEMAKER}, {CIVILIAN_JOB, -1, HUNTER}})
	testing.expect_value(t, changes[1], SHOEMAKER)
	testing.expect_value(t, assigns[1], 1)
	_, assigns, _ = script_staff_orders(
		{{"hunter_tent", HUNTER, 2, 1, true}, {"shoemaker_house", SHOEMAKER, 1, 0, false}},
		{{HUNTER, 0, SHOEMAKER}, {CIVILIAN_JOB, -1, HUNTER}}, keep_food_men = 1)
	testing.expect_value(t, len(assigns), 0)
	changes, assigns, _ = script_staff_orders(
		{{"hunter_tent", HUNTER, 2, 1, true}, {"shoemaker_house", SHOEMAKER, 1, 1, false}, {"tanner_house", TANNER, 1, 0, false}},
		{{HUNTER, 0, SHOEMAKER}, {CIVILIAN_JOB, -1, HUNTER}, {SHOEMAKER, 1, TANNER}})
	testing.expect_value(t, changes[3], TANNER)
	testing.expect_value(t, assigns[3], 2)
	// With no free man to hunt, neither master may go.
	_, assigns, _ = script_staff_orders(
		{{"hunter_tent", HUNTER, 2, 1, true}, {"shoemaker_house", SHOEMAKER, 1, 1, false}, {"tanner_house", TANNER, 1, 0, false}},
		{{HUNTER, 0, SHOEMAKER}, {SHOEMAKER, 1, TANNER}})
	testing.expect_value(t, len(assigns), 0)
}

// The empty shoemaker's house gets the joiner from the joiners' tent, which
// keeps others, not the lone shepherd (first in the list) whose place another
// joiner could take: else the shepherd's house stood empty and pioneer sent
// the shepherd back into it, and so on every 5 seconds (probe at 0344dbb).
@(test)
script_pioneer_sends_a_spare_man_before_a_lone_one :: proc(t: ^testing.T) {
	SHEPHERD, SHOEMAKER, JOINER :: 50, 51, 52
	changes, assigns, _ := script_staff_orders(
		{{"shepherd_house", SHEPHERD, 1, 1, false}, {"shoemaker_house", SHOEMAKER, 1, 0, false}, {"joiner_tent", JOINER, 3, 3, false}},
		{{SHEPHERD, 0, SHOEMAKER}, {JOINER, 2, SHOEMAKER}, {JOINER, 2, SHEPHERD}, {JOINER, 2, -1}})
	testing.expect_value(t, changes[2], SHOEMAKER)
	testing.expect_value(t, assigns[2], 1)
	testing.expect_value(t, len(assigns), 1)
}

// A fisher master leaves a full fisher's tent only when a free man can take
// his place: one place short, feed or build-food took a workshop's lone man
// into it, often him, and pioneer took him back (probe at 0344dbb).
@(test)
script_pioneer_leaves_a_food_house_as_full_as_feed_fills_it :: proc(t: ^testing.T) {
	FISHER, SHOEMAKER :: 50, 51
	_, assigns, _ := script_staff_orders(
		{{"fisher_tent", FISHER, 3, 3, true}, {"shoemaker_house", SHOEMAKER, 1, 0, false}},
		{{FISHER, 0, SHOEMAKER}, {FISHER, 0, -1}, {FISHER, 0, -1}})
	testing.expect_value(t, len(assigns), 0)
	changes, assigns2, _ := script_staff_orders(
		{{"fisher_tent", FISHER, 3, 3, true}, {"shoemaker_house", SHOEMAKER, 1, 0, false}},
		{{FISHER, 0, SHOEMAKER}, {FISHER, 0, -1}, {FISHER, 0, -1}, {CIVILIAN_JOB, -1, FISHER}})
	testing.expect_value(t, changes[1], SHOEMAKER)
	testing.expect_value(t, assigns2[1], 1)
}

// Pioneer takes a man keep-staffed holds more of than it wants (as
// ai_may_leave counts him as a replacement), not one it wants: the lone
// miners went between the miner's and stone collector's houses while the
// spare woodworker counted on stayed in his tent (probe at 0344dbb).
@(test)
script_pioneer_takes_a_kept_house_spare_man :: proc(t: ^testing.T) {
	MINER, WOOD :: 50, 51
	houses := []Script_Staff_House{{"woodworker_tent", WOOD, 3, 3, false}, {"miner_house", MINER, 3, 0, false}}
	men := []Script_Staff_Man{{WOOD, 0, MINER}, {WOOD, 0, -1}, {WOOD, 0, -1}}
	changes, assigns, _ := script_staff_orders(houses, men, kept = {{name = "woodworker_tent", want = 2}})
	testing.expect_value(t, changes[1], MINER)
	testing.expect_value(t, assigns[1], 1)
	_, assigns2, _ := script_staff_orders(houses, men, kept = {{name = "woodworker_tent", want = 3}})
	testing.expect_value(t, len(assigns2), 0)
}

// Staffing sends nobody to school: a free man who could study the empty
// mill's trade, with a school seat free, is not enrolled.
@(test)
script_staffing_sends_nobody_to_school :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (set-goal 1 1))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	mill := Player_House_View{workplace = 0, house = 1, name = "miller_house", kind = .Workshop, places = 1}
	job_set_insert(&mill.jobs, 41)
	school := Player_House_View{workplace = 1, house = 2, name = "school_house", kind = .School, places = 3, x = 5}
	append(&view.houses, mill, school)
	man := Player_Settler_View{settler = 1, job = CIVILIAN_JOB, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
	job_set_insert(&man.courses, 41)
	append(&view.settlers, man)
	a.next_homes, a.next_ground = 1e9, 1e9
	view.seconds = 100
	for order in script_think(a, &view) {
		_, enrolled := order.(Command_Enroll)
		testing.expect(t, !enrolled)
	}
}

// A new woodcutter's tent takes a master woodcutter before a rookie, though
// the rookie stands beside it: a free master, or the master of a tent whose
// trees are gone (the user's rule) [O: the user saw the Mayans hire rookies
// for a new tent while the old tent's master stood by].
@(test)
script_staffing_takes_a_master_of_the_trade_first :: proc(t: ^testing.T) {
	run :: proc(master_at_dead_tent: bool) -> (assigns, changes: map[int]int) {
		WOOD_TRAINEE, WOOD_MASTER :: 50, 7
		script, _, _ := script_parse("(defrule (true) => (set-goal 1 1))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		new_tent := Player_House_View{workplace = 0, house = 1, name = "woodworker_tent", kind = .Workshop, places = 3, x = 10}
		job_set_insert(&new_tent.jobs, WOOD_TRAINEE)
		job_set_insert(&new_tent.jobs, WOOD_MASTER)
		old_tent := new_tent
		old_tent.workplace, old_tent.x, old_tent.workers = 1, 60, 1
		append(&view.houses, new_tent, old_tent)
		rookie := Player_Settler_View{settler = 1, job = CIVILIAN_JOB, workplace = -1, home = -1, partner = -1, in_house = -1, carry = -1, adult = true, takes_workplace = true, x = 11}
		job_set_insert(&rookie.trades, WOOD_TRAINEE)
		master := Player_Settler_View{settler = 2, job = WOOD_MASTER, workplace = -1, home = -1, partner = -1, in_house = -1, carry = -1, adult = true, takes_workplace = true, x = 60}
		job_set_insert(&master.trades, WOOD_MASTER)
		job_set_insert(&master.trades_mastered, WOOD_MASTER)
		if master_at_dead_tent {
			// The old tent's last man, its trees long gone and nothing in it.
			master.workplace, master.slot = 1, .Worker
			append(&a.land, Script_Ground{workplace = 1, seen = 0})
		}
		append(&view.settlers, rookie, master)
		a.next_homes, a.next_ground = 1e9, 1e9
		view.seconds = 1000
		assigns = make(map[int]int, context.temp_allocator)
		changes = make(map[int]int, context.temp_allocator)
		for order in script_think(a, &view) {
			#partial switch c in order {
			case Command_Assign_Workplace: assigns[c.settler] = c.workplace
			case Command_Change_Trade: changes[c.settler] = c.job
			}
		}
		return
	}
	for at_dead_tent in ([]bool{false, true}) {
		assigns, changes := run(at_dead_tent)
		testing.expectf(t, assigns[2] == 0 && len(assigns) == 1, "master at a dead tent %v: assigns %v", at_dead_tent, assigns)
		testing.expect_value(t, len(changes), 0)
	}
}

@(test)
script_rules_fire_in_order_with_goals_timers_and_disable_self :: proc(t: ^testing.T) {
	text := `
(defrule (true) => (enable-timer 1 10) (add-goal 1 1) (disable-self))
(defrule (timer-triggered 1) => (add-goal 2 1) (enable-timer 1 10))
(defrule (goal 1 == 1) (or (goal 2 >= 2) (tribe mayans)) => (set-goal 3 7) (set-sn max-sites 4))
`
	script, err, _ := script_parse(text)
	testing.expect_value(t, err, "")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	for second in 0 ..= 25 {
		view.seconds = f64(second)
		_ = script_think(a, &view)
	}
	// The first rule ran once; the timer fired at 10 and 20.
	testing.expect_value(t, a.goals[0], 1)
	testing.expect_value(t, a.goals[1], 2)
	testing.expect(t, a.disabled[0])
	testing.expect_value(t, a.goals[2], 7)
	testing.expect_value(t, a.sn[.Max_Sites], 4)
	// Every other strategic number keeps its default.
	testing.expect_value(t, a.sn[.Builders], SCRIPT_SN_DEFAULTS[.Builders])
}

// A weapon workshop with plenty of bows held keeps its worker and takes a man.
@(test)
script_plentiful_weapon_workshop_stays_staffed :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (fill-places))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	bows := Player_House_View{workplace = 0, house = 1, name = "weaponsmithery_bows_house", kind = .Workshop, places = 1, workers = 1}
	job_set_insert(&bows.jobs, 65)
	bows.stock.outgoing = {GOOD_BOW}
	pots := Player_House_View{workplace = 1, house = 2, name = "potter_house", kind = .Workshop, places = 1}
	pots.stock.outgoing = {GOOD_CROCKERY}
	append(&view.houses, bows, pots)
	worker := Player_Settler_View{settler = 1, job = 65, workplace = 0, slot = .Worker, home = -1, partner = -1, in_house = -1, carry = -1, adult = true, takes_workplace = true}
	append(&view.settlers, worker)
	job_set_insert(&view.mastered, 65)
	view.goods[GOOD_BOW] = 100
	// Plenty held: the workshop keeps its man (the engine rests a master).
	testing.expect(t, !ai_staffing_held(a, &view, &view.houses[0]))
	view.houses[0].workers = 0
	view.settlers[0].workplace = -1
	testing.expect(t, ai_send(a, &view, &view.settlers[0], 0, view.houses[0].jobs))
}

// While food is wanted, fill-places sends a man who could hunt to a free
// woodcutter's place when no food house or food site could take him; with a
// hunter's tent of 3 free places, its 3 men are kept for it [O: the user saw
// the Mayans keep 81 civilians idle beside free places; every civilian may
// learn hunting; research/ai/mayan_idle_men.md].
@(test)
script_fill_places_sends_a_hunting_man_where_no_food_place_waits :: proc(t: ^testing.T) {
	run :: proc(hunter_tent: bool) -> (assigns: map[int]int) {
		HUNTER, WOOD :: 56, 50
		script, _, _ := script_parse("(defrule (true) => (fill-places))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		// Food wanted with the tent standing too.
		a.sn[.Food_Margin] = 100
		view: Player_View
		defer destroy_player_view(&view)
		tent_row := Player_Menu_House{house = 1, name = "hunter_tent", kind = .Workshop, outgoing = {GOOD_PELT, GOOD_FOOD}}
		job_set_insert(&tent_row.jobs, HUNTER)
		append(&view.menu, tent_row)
		wood := Player_House_View{workplace = 0, house = 2, name = "woodworker_tent", kind = .Workshop, places = 3, x = 10}
		job_set_insert(&wood.jobs, WOOD)
		wood.stock.outgoing = {GOOD_WOOD}
		append(&view.houses, wood)
		if hunter_tent {
			tent := Player_House_View{workplace = 1, house = 1, name = "hunter_tent", kind = .Workshop, places = 3, x = 40}
			job_set_insert(&tent.jobs, HUNTER)
			tent.stock.outgoing = {GOOD_PELT, GOOD_FOOD}
			append(&view.houses, tent)
		}
		for i in 0 ..< 3 {
			s := Player_Settler_View{settler = 1 + i, job = CIVILIAN_JOB, workplace = -1, home = -1, partner = -1, in_house = -1, carry = -1, adult = true, takes_workplace = true, x = 11}
			job_set_insert(&s.trades, HUNTER)
			job_set_insert(&s.trades, WOOD)
			append(&view.settlers, s)
		}
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		assigns = make(map[int]int, context.temp_allocator)
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Assign_Workplace); ok { assigns[c.settler] = c.workplace }
		}
		return
	}
	// No food place: one of the three goes to the woodcutter's tent.
	to_wood := 0
	for _, workplace in run(false) { if workplace == 0 { to_wood += 1 } }
	testing.expect_value(t, to_wood, 1)
	// The hunter's tent could take all three: the woodcutter's tent waits.
	to_wood = 0
	for _, workplace in run(true) { if workplace == 0 { to_wood += 1 } }
	testing.expect_value(t, to_wood, 0)
}

// A soldier in no army eats and sleeps up to SCRIPT_KIT_FIT, what an army
// asks (ai_war_fit), the more urgent need first; a civilian only below
// SCRIPT_EAT_BELOW and SCRIPT_SLEEP_BELOW.
@(test)
script_idle_soldiers_eat_and_sleep_to_war_fitness :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (set-goal 1 1))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.seconds = 100
	store := Player_House_View{workplace = 0, house = 1, kind = .Storage}
	store.stock.storage = true
	store.stock.tenths[GOOD_FOOD] = 100
	append(&view.houses, store)
	man :: proc(id: int, class: Settler_Class, food, sleep: int) -> Player_Settler_View {
		s := Player_Settler_View{settler = id, class = class, workplace = -1, home = -1, partner = -1, in_house = -1, carry = -1, adult = true, controlled = true, tracked = true}
		s.needs[.Food], s.needs[.Sleep] = food, sleep
		return s
	}
	append(&view.settlers,
		man(1, .Soldier, 40, 80),  // eats
		man(2, .Soldier, 80, 40),  // sleeps
		man(3, .Soldier, 45, 20),  // sleep is urgent: sleeps
		man(4, .Soldier, 60, 60),  // fit: nothing
		man(5, .Man, 40, 40))      // a civilian above the low lines: nothing
	orders := script_think(a, &view)
	got: [6]string
	for order in orders {
		#partial switch c in order {
		case Command_Eat: got[c.settler] = "eat"
		case Command_Sleep: got[c.settler] = "sleep"
		}
	}
	testing.expect_value(t, got[1], "eat")
	testing.expect_value(t, got[2], "sleep")
	testing.expect_value(t, got[3], "sleep")
	testing.expect_value(t, got[4], "")
	testing.expect_value(t, got[5], "")
}

@(test)
script_feed_moves_a_surplus_worker_in_one_turn :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (food-short) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	hunter := Player_House_View{workplace = 0, house = 1, name = "hunter_tent", kind = .Workshop, places = 3, workers = 1}
	job_set_insert(&hunter.jobs, 56)
	hunter.stock.outgoing = {GOOD_FOOD}
	tannery := Player_House_View{workplace = 1, house = 2, name = "coatcutter_house", kind = .Workshop, places = 3, workers = 1, x = 5}
	job_set_insert(&tannery.jobs, 50)
	tannery.stock.outgoing = {GOOD_PELT}
	append(&view.houses, hunter, tannery)
	for i in 0 ..< 20 { append(&view.settlers, Player_Settler_View{settler = 100 + i, workplace = -1}) }
	worker := Player_Settler_View{settler = 1, job = 50, workplace = 1, slot = .Worker, takes_workplace = true, takes_trade = true, home = -1, partner = -1, in_house = -1, adult = true}
	job_set_insert(&worker.trades, 50)
	job_set_insert(&worker.trades, 56)
	append(&view.settlers, worker)
	// No surplus of pelt: he stays.
	view.seconds = 100
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	orders := script_think(a, &view)
	testing.expect_value(t, len(orders), 0)
	// With the surplus he changes trade and is assigned in the same turn.
	view.goods[GOOD_PELT] = SCRIPT_SN_DEFAULTS[.Surplus]
	view.seconds = 101
	orders = script_think(a, &view)
	testing.expect_value(t, len(orders), 2)
	if len(orders) == 2 {
		c, ok := orders[0].(Command_Change_Trade)
		testing.expect(t, ok && c.settler == 1 && c.job == 56)
		w, ok2 := orders[1].(Command_Assign_Workplace)
		testing.expect(t, ok2 && w.settler == 1 && w.workplace == 0)
	}
	testing.expect_value(t, a.acted[.Feed], 1)
}

// A farm with a farmer master (who may become a miller) and a trainee, an
// empty mill; with `master_in_mill` the master is the mill's miller and the
// trainee works the farm alone.
@(private = "file")
script_test_ladder :: proc(view: ^Player_View, master_in_mill: bool) {
	farm := Player_House_View{workplace = 0, house = 1, name = "farmer_tent", kind = .Workshop, places = 3, workers = master_in_mill ? 1 : 2}
	job_set_insert(&farm.jobs, 58)
	job_set_insert(&farm.jobs, 15)
	farm.stock.outgoing = {6}
	mill := Player_House_View{workplace = 1, house = 2, name = "miller_house", kind = .Workshop, places = 1, workers = master_in_mill ? 1 : 0, x = 8}
	job_set_insert(&mill.jobs, 61)
	job_set_insert(&mill.jobs, 18)
	mill.stock.incoming = {6}
	mill.stock.outgoing = {7}
	append(&view.houses, farm, mill)
	man := Player_Settler_View{workplace = 0, slot = .Worker, takes_workplace = true, takes_trade = true, home = -1, partner = -1, in_house = -1, adult = true}
	master, trainee := man, man
	master.settler, master.job = 1, 15
	if master_in_mill { master.job, master.workplace = 61, 1 }
	trainee.settler, trainee.job = 2, 58
	job_set_insert(&master.trades, 58)
	job_set_insert(&master.trades, 15)
	job_set_insert(&master.trades, 61)
	job_set_insert(&trainee.trades, 58)
	append(&view.settlers, master, trainee)
}

@(test)
script_keep_staffed_climbs_the_ladder_and_never_falls_back :: proc(t: ^testing.T) {
	text := "(defrule (true) => (keep-staffed farmer_tent 3) (keep-staffed miller_house 1))"
	{
		// The farm keeps its trainee: the master goes to the mill as a miller.
		script, _, _ := script_parse(text)
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		script_test_ladder(&view, false)
		view.seconds = 100
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		orders := script_think(a, &view)
		testing.expect_value(t, len(orders), 2)
		if len(orders) == 2 {
			c, ok := orders[0].(Command_Change_Trade)
			testing.expect(t, ok && c.settler == 1 && c.job == 61)
			w, ok2 := orders[1].(Command_Assign_Workplace)
			testing.expect(t, ok2 && w.settler == 1 && w.workplace == 1)
		}
	}
	{
		// The farm has free places, but the miller does not go back down.
		script, _, _ := script_parse(text)
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		script_test_ladder(&view, true)
		view.seconds = 100
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		orders := script_think(a, &view)
		testing.expect_value(t, len(orders), 0)
	}
}

// The lone farmer master leaves for the mill only when keep-staffed could
// refill the farm: a store-keeper doesn't count, a second shoemaker does.
@(test)
script_keep_staffed_leaves_no_farm_empty :: proc(t: ^testing.T) {
	text := "(defrule (true) => (keep-staffed farmer_tent 3) (keep-staffed miller_house 1))"
	for workshop in ([?]bool{false, true}) {
		script, _, _ := script_parse(text)
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		script_test_ladder(&view, false)
		// The farm holds only its master: the trainee works elsewhere.
		view.houses[0].workers = 1
		other := Player_House_View{workplace = 2, house = 3, kind = workshop ? .Workshop : .Storage, places = 3, workers = 2, x = 30}
		if workshop { other.stock.outgoing = {16} }
		append(&view.houses, other)
		view.settlers[1].workplace = 2
		view.seconds = 100
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		orders := script_think(a, &view)
		moved := false
		for o in orders {
			if w, ok := o.(Command_Assign_Workplace); ok && w.settler == 1 && w.workplace == 1 { moved = true }
		}
		testing.expectf(t, moved == workshop, "replacement in a workshop %v: master moved %v", workshop, moved)
	}
}

// An empty kept webmill does not take the only shepherd, whose wool it takes
// in; it takes the only goldsmith (pass 2).
@(test)
script_keep_staffed_leaves_its_supplier_alone :: proc(t: ^testing.T) {
	text := "(defrule (true) => (keep-staffed webmill_house 1))"
	for supplier in ([?]bool{true, false}) {
		script, _, _ := script_parse(text)
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		mill := Player_House_View{workplace = 0, house = 1, name = "webmill_house", kind = .Workshop, places = 3}
		job_set_insert(&mill.jobs, 71)
		mill.stock.incoming = {GOOD_WOOL}
		mill.stock.outgoing = {GOOD_TUNIC}
		other := Player_House_View{workplace = 1, house = 2, name = supplier ? "shepherd_house" : "goldsmithery_house", kind = .Workshop, places = 1, workers = 1, x = 6}
		other.stock.outgoing = {supplier ? GOOD_WOOL : GOOD_GOLD}
		append(&view.houses, mill, other)
		man := Player_Settler_View{settler = 1, job = 20, workplace = 1, slot = .Worker, takes_workplace = true, takes_trade = true, home = -1, partner = -1, in_house = -1, adult = true}
		job_set_insert(&man.trades, 71)
		append(&view.settlers, man)
		view.seconds = 100
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		orders := script_think(a, &view)
		moved := false
		for o in orders {
			if w, ok := o.(Command_Assign_Workplace); ok && w.settler == 1 && w.workplace == 0 { moved = true }
		}
		testing.expectf(t, moved == !supplier, "from the supplier %v: moved %v", supplier, moved)
	}
}

// A food worker, a material gatherer and a woman: the ranks and who courts.
@(private = "file")
script_test_village :: proc(view: ^Player_View) {
	fisher := Player_House_View{workplace = 0, house = 1, kind = .Workshop, places = 3, workers = 1}
	fisher.stock.outgoing = {GOOD_FOOD}
	wood := Player_House_View{workplace = 1, house = 2, kind = .Workshop, places = 3, workers = 1, x = 10}
	wood.stock.outgoing = {CONSTRUCTION_SLOT_GOODS[0]}
	append(&view.houses, fisher, wood)
	man := Player_Settler_View{workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, seeks_spouse = true, slot = .Worker}
	a, b := man, man
	a.settler, a.workplace = 1, 0
	b.settler, b.workplace = 2, 1
	woman := Player_Settler_View{settler = 3, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, female = true, seeks_spouse = true}
	append(&view.settlers, a, b, woman)
}

@(test)
script_court_workers_sends_the_food_worker_for_the_one_woman :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (court-workers))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view: Player_View
	defer destroy_player_view(&view)
	script_test_village(&view)
	testing.expect_value(t, ai_worker_rank(&view, &view.settlers[0]), 3)
	testing.expect_value(t, ai_worker_rank(&view, &view.settlers[1]), 1)
	testing.expect_value(t, ai_worker_rank(&view, &view.settlers[2]), 0)
	orders := script_think(a, &view)
	testing.expect_value(t, len(orders), 1)
	if len(orders) == 1 {
		c, ok := orders[0].(Command_Search_Spouse)
		testing.expect(t, ok && c.settler == 1)
	}
	// Once he is on his way the woman is spoken for.
	view.settlers[0].errand = .Search_Partner
	orders = script_think(a, &view)
	testing.expect_value(t, len(orders), 0)
}

@(test)
script_takes_a_builder_from_the_least_important_work :: proc(t: ^testing.T) {
	// A site, no builder and no free man: the woodcutter (rank 1) becomes
	// one, not the fisherman (rank 3); with a builder kept, nobody else does.
	script, _, _ := script_parse("(defrule (true) => (court-workers))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view: Player_View
	defer destroy_player_view(&view)
	script_test_village(&view)
	for &s in view.settlers {
		s.seeks_spouse = false
		job_set_insert(&s.trades, SCRIPT_BUILDER_ROW)
	}
	append(&view.sites, Player_Site_View{workplace = 5})
	builder_orders :: proc(orders: []Player_Command) -> (settler, count: int) {
		settler = -1
		for order in orders {
			if c, ok := order.(Command_Change_Trade); ok && c.job == SCRIPT_BUILDER_ROW { settler = c.settler; count += 1 }
		}
		return
	}
	settler, count := builder_orders(script_think(a, &view))
	testing.expect_value(t, count, 1)
	testing.expect_value(t, settler, 2)
	view.settlers[1].job, view.settlers[1].workplace = JOB_BUILDER_TRAINEE, -1
	_, count = builder_orders(script_think(a, &view))
	testing.expect_value(t, count, 0)
}

@(test)
script_builder_crew_carries_at_the_store_between_sites :: proc(t: ^testing.T) {
	// No site: the idle builder becomes the store's carrier. A site: he goes
	// back to building.
	script, _, _ := script_parse("(defrule (true) => (court-workers))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view: Player_View
	defer destroy_player_view(&view)
	store := Player_House_View{workplace = 4, kind = .Storage, places = 3}
	job_set_insert(&store.jobs, SCRIPT_CARRIER_ROW)
	append(&view.houses, store)
	man := Player_Settler_View{settler = 7, job = JOB_BUILDER_TRAINEE, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true}
	job_set_insert(&man.trades, SCRIPT_CARRIER_ROW)
	job_set_insert(&man.trades, SCRIPT_BUILDER_ROW)
	append(&view.settlers, man)
	orders := script_think(a, &view)
	testing.expect_value(t, len(orders), 2)
	if len(orders) == 2 {
		c, ok := orders[0].(Command_Change_Trade)
		testing.expect(t, ok && c.settler == 7 && c.job == SCRIPT_CARRIER_ROW)
		w, assigned := orders[1].(Command_Assign_Workplace)
		testing.expect(t, assigned && w.settler == 7 && w.workplace == 4)
	}
	testing.expect_value(t, len(a.crew), 1)
	view.settlers[0].job, view.settlers[0].level, view.settlers[0].workplace, view.settlers[0].slot = SCRIPT_CARRIER_ROW, SCRIPT_CARRIER_LEVEL, 4, .Worker
	view.houses[0].workers = 1
	append(&view.sites, Player_Site_View{workplace = 5})
	orders = script_think(a, &view)
	back := false
	for order in orders {
		if c, ok := order.(Command_Change_Trade); ok && c.settler == 7 && c.job == SCRIPT_BUILDER_ROW { back = true }
	}
	testing.expect(t, back)
}

@(test)
script_builders_repair_a_damaged_house :: proc(t: ^testing.T) {
	// A damaged house gets two idle crew builders (the original's two), and a
	// builder at a repair counts as one; the third, with nothing to build or
	// repair, carries at the store.
	script, _, _ := script_parse("(defrule (true) => (court-workers))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	a.sn[.Builders] = 3
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.menu, Player_Menu_House{house = 1, name = "hut", kind = .Dwelling})
	store := Player_House_View{workplace = 4, kind = .Storage, places = 3}
	job_set_insert(&store.jobs, SCRIPT_CARRIER_ROW)
	append(&view.houses, store, Player_House_View{workplace = 6, kind = .Dwelling, condition = 40, max_condition = 100, x = 10})
	for i in 0 ..< 3 {
		man := Player_Settler_View{settler = 7 + i, job = JOB_BUILDER_TRAINEE, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
		job_set_insert(&man.trades, SCRIPT_CARRIER_ROW)
		job_set_insert(&man.trades, SCRIPT_BUILDER_ROW)
		append(&view.settlers, man)
	}
	count :: proc(orders: []Player_Command) -> (repairs, carriers: int) {
		for order in orders {
			if c, ok := order.(Command_Repair); ok && c.workplace == 6 { repairs += 1 }
			if c, ok := order.(Command_Change_Trade); ok && c.job == SCRIPT_CARRIER_ROW { carriers += 1 }
		}
		return
	}
	repairs, carriers := count(script_think(a, &view))
	testing.expect_value(t, repairs, 2)
	testing.expect_value(t, carriers, 0)
	testing.expect_value(t, a.repaired, 2)
	// Two at the repair: the third carries.
	for i in 0 ..< 2 { view.settlers[i].repairing, view.settlers[i].repair_house = true, 6 }
	repairs, carriers = count(script_think(a, &view))
	testing.expect_value(t, repairs, 0)
	testing.expect_value(t, carriers, 1)
	// One at the repair: one more goes.
	view.settlers[1].repairing, view.settlers[1].repair_house = false, -1
	repairs, carriers = count(script_think(a, &view))
	testing.expect_value(t, repairs, 1)
	testing.expect_value(t, carriers, 0)
}

@(test)
script_a_resting_workshops_carrier_goes_where_he_is_wanted :: proc(t: ^testing.T) {
	// The spearmaker's master rests while 10 spears are held: his carrier goes
	// to a store's free place, or to a bakery that has none; with 9 spears, or
	// a trainee still working, he stays.
	script, _, _ := script_parse("(defrule (true) => (staff-chain-carriers))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	economy: Economy
	economy.config.trades.enough_stock = 10
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &economy}
	spears := Player_House_View{workplace = 1, kind = .Workshop, takes_carrier = true, workers = 1, carriers = 1, places = 1}
	spears.stock.outgoing, spears.stock.incoming = {GOOD_SPEAR}, {GOOD_WOOD}
	store := Player_House_View{workplace = 2, kind = .Storage, places = 3, x = 10}
	job_set_insert(&store.jobs, SCRIPT_CARRIER_ROW)
	append(&view.houses, spears, store)
	master := Player_Settler_View{settler = 1, workplace = 1, slot = .Worker, master = true, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
	porter := Player_Settler_View{settler = 2, job = SCRIPT_CARRIER_ROW, workplace = 1, slot = .Carrier, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
	append(&view.settlers, master, porter)
	sent_to :: proc(orders: []Player_Command) -> int {
		for order in orders {
			if c, ok := order.(Command_Assign_Workplace); ok && c.settler == 2 { return c.workplace }
		}
		return -1
	}
	view.goods[GOOD_SPEAR] = 10
	testing.expect(t, ai_resting_workshop(&view, &view.houses[0]))
	testing.expect_value(t, sent_to(script_think(a, &view)), 2)
	view.goods[GOOD_SPEAR] = 9
	testing.expect_value(t, sent_to(script_think(a, &view)), -1)
	view.goods[GOOD_SPEAR] = 10
	view.settlers[0].master = false
	testing.expect_value(t, sent_to(script_think(a, &view)), -1)
	view.settlers[0].master = true
	// A bakery with a worker and no carrier wants him more.
	bakery := Player_House_View{workplace = 3, kind = .Workshop, takes_carrier = true, workers = 1, places = 1, x = 20}
	bakery.stock.outgoing, bakery.stock.incoming = {GOOD_FOOD}, {GOOD_GRAIN}
	append(&view.houses, bakery)
	append(&view.settlers, Player_Settler_View{settler = 3, workplace = 3, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true})
	testing.expect_value(t, sent_to(script_think(a, &view)), 3)
}

// test_growing_trees gives the economy a sapling (element 0) that grows into
// a tree (1) giving wood, and a rock (2) giving stone that grows into nothing.
@(private = "file")
test_growing_trees :: proc(economy: ^Economy) {
	@(static) lies_as := [3]i8{-1, -1, -1}
	@(static) yields := [3]i8{-1, i8(GOOD_WOOD), 0}
	@(static) picks := [3]i8{-1, -1, -1}
	@(static) next_grow := [3]i32{1, -1, -1}
	economy.resources.lies_as, economy.resources.yields = lies_as[:], yields[:]
	economy.resources.picks, economy.resources.next_grow = picks[:], next_grow[:]
}

// The user's rule: no second woodcutter's tent while one still has trees in
// reach; a new one once a spent tent is salvaged, not before; none beside a
// site of the row.
@(test)
script_no_second_gatherer_while_one_has_its_good :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (set-goal 1 1))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	economy: Economy
	economy.gatherable[GOOD_WOOD] = true
	test_growing_trees(&economy)
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &economy}
	view.seconds = 10000
	append(&view.menu, Player_Menu_House{house = 1, name = "woodworker_tent", kind = .Workshop, places = 3, outgoing = {GOOD_WOOD}})
	row := &view.menu[0]
	// None standing: the first may go up.
	testing.expect(t, !ai_gatherer_live(a, &view, row))
	tent := Player_House_View{workplace = 0, house = 1, name = "woodworker_tent", kind = .Workshop, places = 3, workers = 3}
	tent.stock.outgoing = {GOOD_WOOD}
	append(&view.houses, tent)
	// A full tent with its trees in reach: no second.
	testing.expect(t, ai_gatherer_live(a, &view, row))
	testing.expect(t, !ai_place(a, &view, row))
	testing.expect_value(t, a.refused[.Gatherer_Live], 1)
	// Its trees gone for longer than the ground memory: still no second until
	// it is salvaged; once it is gone a new one may go up (the user's rule: a
	// new spot only after the salvage).
	append(&a.land, Script_Ground{workplace = 0, seen = view.seconds - f64(a.sn[.Ground_Memory]) - 1})
	testing.expect(t, ai_gatherer_live(a, &view, row))
	ordered_remove(&view.houses, 0)
	testing.expect(t, !ai_gatherer_live(a, &view, row))
	// A site of the row is being built: no other.
	append(&view.sites, Player_Site_View{house = 1})
	testing.expect(t, ai_gatherer_live(a, &view, row))
	// A spent stone collector's tent bars a new one until it is salvaged:
	// stone never grows back.
	clear(&view.sites)
	economy.gatherable[0] = true
	append(&view.menu, Player_Menu_House{house = 2, name = "stonecollector_tent", kind = .Workshop, places = 3, outgoing = {0}})
	stone_row := &view.menu[len(view.menu) - 1]
	stone := Player_House_View{workplace = 5, house = 2, name = "stonecollector_tent", kind = .Workshop, places = 3}
	append(&view.houses, stone)
	append(&a.land, Script_Ground{workplace = 5, seen = view.seconds - f64(a.sn[.Ground_Memory]) - 1})
	testing.expect(t, ai_gatherer_live(a, &view, stone_row))
	ordered_remove(&view.houses, len(view.houses) - 1)
	testing.expect(t, !ai_gatherer_live(a, &view, stone_row))
}

// A good grows back when an element that does not give it grows into one
// that does (a sapling into a tree); stone, whose rock grows into nothing,
// does not, so a spent stone collector's tent is salvaged without a
// replacement (demolish-exhausted) [O: the user's rule].
@(test)
land_regrows_reads_the_growth_chain :: proc(t: ^testing.T) {
	economy: Economy
	test_growing_trees(&economy)
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &economy}
	testing.expect(t, player_view_land_regrows(&view, GOOD_WOOD))
	testing.expect(t, !player_view_land_regrows(&view, 0))
	testing.expect(t, !player_view_land_regrows(&view, -1))
}

// A tribal building with its own logic that employs only a gatherer's trades
// (the Native Americans' second woodcutter's tent, indians_worker) counts as that gatherer's
// house: house-count names it, no second goes up beside it while its trees
// last, and its trees are watched like the tent's [O: the user saw P4's
// indians_worker and an empty variant tent beside it on Bone Valley]. One
// employing another trade too counts as nothing.
@(test)
script_a_tribal_woodcutter_house_counts_as_the_tent :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (set-goal 1 1))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	economy: Economy
	economy.gatherable[GOOD_WOOD] = true
	test_growing_trees(&economy)
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &economy}
	view.seconds = 10000
	tent_row := Player_Menu_House{house = 1, name = "woodworker_tent", kind = .Workshop, places = 3, outgoing = {GOOD_WOOD}}
	job_set_insert(&tent_row.jobs, 7)
	job_set_insert(&tent_row.jobs, 50)
	append(&view.menu, tent_row)
	row := &view.menu[0]
	tribal := Player_House_View{workplace = 0, house = 9, name = "indians_worker", kind = .Workshop, places = 1, workers = 1}
	job_set_insert(&tribal.jobs, 7)
	job_set_insert(&tribal.jobs, 50)
	append(&view.houses, tribal)
	testing.expect(t, ai_house_row(&view, &view.houses[0]) == row)
	testing.expect_value(t, ai_count_name(&view, "woodworker_tent"), 1)
	testing.expect(t, ai_gatherer_live(a, &view, row))
	testing.expect(t, !ai_first_wood_hut(a, &view, row))
	good, tracked := ai_land_house(&view, &view.houses[0])
	testing.expect(t, tracked && good == GOOD_WOOD)
	// Its trees gone for longer than the ground memory: it still counts, until
	// it is salvaged (the user's rule: a new spot only after the salvage).
	append(&a.land, Script_Ground{workplace = 0, seen = view.seconds - f64(a.sn[.Ground_Memory]) - 1})
	testing.expect(t, ai_gatherer_live(a, &view, row))
	// A building that also employs a trade the row has not counts as nothing.
	job_set_insert(&view.houses[0].jobs, 40)
	testing.expect(t, ai_house_row(&view, &view.houses[0]) == nil)
	testing.expect_value(t, ai_count_name(&view, "woodworker_tent"), 0)
}

@(test)
script_homes_go_to_couples_near_the_work :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (house-workers))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view: Player_View
	defer destroy_player_view(&view)
	script_test_village(&view)
	far := Player_House_View{workplace = 2, kind = .Dwelling, family_capacity = 1, x = 40}
	near := Player_House_View{workplace = 3, kind = .Dwelling, family_capacity = 1, x = 2}
	append(&view.houses, far, near)
	// A homeless couple (the fisher and his wife) goes before a single woman
	// standing at the dwelling.
	view.settlers[0].partner, view.settlers[0].has_partner = 3, true
	view.settlers[2].partner, view.settlers[2].has_partner = 1, true
	single := Player_Settler_View{settler = 4, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, female = true, x = 40}
	append(&view.settlers, single)
	testing.expect_value(t, ai_home_candidate(a, &view, &view.houses[2], SCRIPT_HOME_RANGE), 1)
	// Housed far from his work, he moves next to it.
	view.settlers[0].home, view.settlers[0].has_home = 2, true
	view.settlers[2].home, view.settlers[2].has_home = 2, true
	view.houses[2].families, view.houses[2].residents = 1, 2
	view.seconds = 1
	orders := script_think(a, &view)
	testing.expect_value(t, len(orders), 1)
	if len(orders) == 1 {
		c, ok := orders[0].(Command_Assign_Home)
		testing.expect(t, ok && c.settler == 1 && c.home == 3)
	}
	// Not while his wife has a birth order.
	view.settlers[2].birth_order = 4
	view.seconds = 2
	orders = script_think(a, &view)
	testing.expect_value(t, len(orders), 0)
}

// The user's rule: a soldier standing by a hostile tower with archers in it,
// with no hostile soldier left to fight, attacks the tower; not while an
// enemy soldier is near, nor at an empty tower.
@(test)
script_soldier_storms_a_manned_tower_that_shoots_him :: proc(t: ^testing.T) {
	stormed :: proc(guards: int, enemy_near: bool) -> (house: int) {
		script, _, _ := script_parse("(defrule (food-short) => (feed))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		soldier := Player_Settler_View{settler = 1, job = 85, class = .Soldier, x = 10, y = 10, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true}
		for &need in soldier.needs { need = 100 }
		append(&view.settlers, soldier)
		append(&view.foreign_houses, Player_Foreign_House{workplace = 7, player = 3, x = 16, y = 10, hostile = true, guards = guards})
		if enemy_near {
			append(&view.others, Player_Foreign_Settler{settler = 50, player = 3, x = 12, y = 10, class = .Soldier, hostile = true})
		}
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		house = -1
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Attack_House); ok && c.settler == 1 { house = c.workplace }
		}
		return
	}
	testing.expect_value(t, stormed(2, false), 7)
	testing.expect_value(t, stormed(2, true), -1)
	testing.expect_value(t, stormed(0, false), -1)
}

// The user's rule: build-dwelling tries the dwelling with the most families
// first; ai_place then passes over one he cannot afford.
@(test)
script_dwellings_are_tried_largest_first :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.menu,
		Player_Menu_House{house = 1, name = "residence_tent", kind = .Dwelling, family_capacity = 1},
		Player_Menu_House{house = 2, name = "woodworker_tent", kind = .Workshop},
		Player_Menu_House{house = 3, name = "house_3", kind = .Dwelling, family_capacity = 3},
		Player_Menu_House{house = 4, name = "house_2", kind = .Dwelling, family_capacity = 2},
		Player_Menu_House{house = 5, name = "home_house", kind = .Dwelling, family_capacity = 1},
	)
	order: [dynamic]int
	defer delete(order)
	for row in ai_dwelling_rows(&view) { append(&order, row.house) }
	testing.expect_value(t, len(order), 4)
	if len(order) == 4 {
		testing.expect_value(t, order[0], 3)
		testing.expect_value(t, order[1], 4)
		testing.expect_value(t, order[2], 1)
		testing.expect_value(t, order[3], 5)
	}
	// Short of stone for the big ones: the window says so, and ai_place skips them.
	view.menu[2].needed = {3, 2, 0, 0, 0}
	view.goods[CONSTRUCTION_SLOT_GOODS[0]] = 10
	testing.expect(t, !ai_affordable(&view, &view.menu[2]))
}

// A wall splits the map with one gap at its far end: a spot just beyond the
// wall is close in a straight line but a long walk round. Without the gap
// it cannot be reached at all.
@(test)
script_sites_go_by_the_walk_not_the_straight_line :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (false) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	economy: Economy
	economy.has_world = true
	economy.grid = make_walk_grid(40, 40)
	defer destroy_walk_grid(&economy.grid)
	defer delete(economy.doors)
	append(&economy.doors, [2]int{2, 2})
	for y in 0 ..< 39 { economy.grid.flags[y * 40 + 6] = WALK_BLOCKED }
	houses: House_Set
	defer delete(houses.houses)
	append(&houses.houses, House_Definition{})
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &economy, houses = &houses}
	append(&view.houses, Player_House_View{workplace = 0, kind = .Storage, x = 2, y = 2})
	x, y, ok := ai_store_door(&view)
	testing.expect(t, ok && x == 2 && y == 2)
	steps := ai_walk_steps(a, &view, 2, 2)
	testing.expect_value(t, a.walk_width, 40)
	near := ai_site_steps(&view, steps, a.walk_width, 0, 4, 2)
	behind := ai_site_steps(&view, steps, a.walk_width, 0, 8, 2)
	testing.expect_value(t, near, 2)
	// 6 cells away in a straight line, but round the wall's end at row 39.
	testing.expect(t, behind > 2 * 6 + SCRIPT_DETOUR_SLACK)
	testing.expect_value(t, ai_site_steps(&view, steps, a.walk_width, 0, 6, 2), -1)
	// Closed off entirely: unreachable.
	economy.grid.flags[39 * 40 + 6] = WALK_BLOCKED
	a.walk_at = 0
	steps = ai_walk_steps(a, &view, 2, 2)
	testing.expect_value(t, ai_site_steps(&view, steps, a.walk_width, 0, 8, 2), -1)
}

@(test)
script_named_settler_has_one_owner_per_turn :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	append(&a.orders, Command_Eat{settler = 4})
	append(&a.pending, Script_Pending{settler = 5, workplace = 0})
	append(&a.resting, Script_Rest{settler = 6, until = 10})
	testing.expect(t, ai_named(a, 4))
	testing.expect(t, ai_named(a, 5))
	testing.expect(t, ai_named(a, 6))
	testing.expect(t, !ai_named(a, 7))
	testing.expect_value(t, ai_command_settler(Command_Place_Site{house = 1}), -1)
}

@(test)
script_keeps_one_workshop_per_military_good :: proc(t: ^testing.T) {
	// The user's rule: one house per military good's row, a site counting.
	view: Player_View
	defer destroy_player_view(&view)
	swords := Player_Menu_House{house = 3, name = "swords", kind = .Workshop, places = 1, outgoing = {GOOD_SWORD}}
	tools := Player_Menu_House{house = 4, name = "tools", kind = .Workshop, places = 1, outgoing = {13}}
	testing.expect(t, !ai_one_only(&view, &swords))
	append(&view.sites, Player_Site_View{house = 3, name = "swords"})
	testing.expect(t, ai_one_only(&view, &swords))
	clear(&view.sites)
	append(&view.houses, Player_House_View{house = 3, name = "swords", kind = .Workshop})
	testing.expect(t, ai_one_only(&view, &swords))
	append(&view.houses, Player_House_View{house = 4, name = "tools", kind = .Workshop})
	testing.expect(t, !ai_one_only(&view, &tools))
	// The brewery too: beer is a soldier's provisions only.
	brewery := Player_Menu_House{house = 5, name = "brewery", kind = .Workshop, places = 1, outgoing = {GOOD_BEER}}
	append(&view.houses, Player_House_View{house = 5, name = "brewery", kind = .Workshop})
	testing.expect(t, ai_one_only(&view, &brewery))
}

// defend: his idle soldier attacks a hostile soldier within defend-range of
// his houses; one farther out, or not hostile, is left alone.
@(test)
script_defend_attacks_an_intruder_near_his_houses :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (defend))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.houses, Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 10, y = 10})
	soldier := Player_Settler_View{settler = 1, job = 82, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, beer = SCRIPT_BEER_BELOW, x = 12, y = 10}
	for &need in soldier.needs { need = 100 }
	append(&view.settlers, soldier)
	reach := SCRIPT_SN_DEFAULTS[.Defend_Range]
	append(&view.others, Player_Foreign_Settler{settler = 7, player = 2, x = 10 + reach + 5, y = 10, class = .Soldier, hostile = true})
	append(&view.others, Player_Foreign_Settler{settler = 8, player = 3, x = 11, y = 10, class = .Soldier, hostile = false})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view.seconds = 100
	attacks := proc(orders: []Player_Command) -> (n, target: int) {
		target = -1
		for order in orders { if c, ok := order.(Command_Attack); ok { n += 1; target = c.target } }
		return
	}
	n, _ := attacks(script_think(a, &view))
	testing.expect_value(t, n, 0)
	append(&view.others, Player_Foreign_Settler{settler = 9, player = 2, x = 10 + reach - 2, y = 10, class = .Soldier, hostile = true})
	view.seconds = 101
	target: int
	n, target = attacks(script_think(a, &view))
	testing.expect_value(t, n, 1)
	testing.expect_value(t, target, 9)
}

// attack: nothing during the 30-minute treaty; after it, six soldiers (two
// stay home) go only for the closest enemy base (the user's rule): too strong,
// no attack, though a weaker one stands farther; that neighbour a friend, the
// next, declaring war first. They fall back once half their strength is gone.
@(test)
script_attack_waits_out_the_treaty_and_goes_for_the_closest_enemy :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (attack))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.player = 0
	append(&view.houses, Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 10, y = 10})
	for i in 0 ..< 6 {
		s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, x = 10 + i, y = 12}
		for &need in s.needs { need = 100 }
		append(&view.settlers, s)
	}
	// Player 2: one rank-I soldier (1) and two Archer I in his tower, which
	// count double (4): 5, too strong for 4 rank-I soldiers. Player 3: one
	// soldier, an empty tower (no strength of its own), farther away.
	append(&view.foreign_houses, Player_Foreign_House{workplace = 20, player = 2, x = 40, y = 10, guards = 2})
	append(&view.others, Player_Foreign_Settler{settler = 50, player = 2, x = 40, y = 12, class = .Soldier, job = 85})
	append(&view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 80, y = 10})
	append(&view.foreign_houses, Player_Foreign_House{workplace = 31, player = 3, x = 84, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 60, player = 3, x = 82, y = 12, class = .Soldier, job = 85})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	// Someone could strike back all along: two stay home (ai_watch_threat).
	a.war.threat_until = 1e9
	count :: proc(orders: []Player_Command) -> (war, houses, creatures, home: int) {
		for order in orders {
			#partial switch c in order {
			case Command_Declare_War: if c.target == 3 { war += 1 }
			case Command_Attack_House: if c.workplace == 30 { houses += 1 }
			case Command_Attack: creatures += 1
			case Command_Go_To: home += 1
			}
		}
		return
	}
	view.seconds = 29 * 60
	view.peace = true
	war, houses, creatures, home := count(script_think(a, &view))
	testing.expect_value(t, war + houses + creatures, 0)
	testing.expect(t, !a.war.active)
	view.peace = false
	// Player 2 is the closest and too strong: no attack, never the weaker
	// player 3 farther off.
	for &value in view.attitude { value = 50 }
	view.seconds = 30 * 60 + 1
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, war + houses + creatures, 0)
	testing.expect(t, !a.war.active)
	// Player 2 a friend (the mission's 70): player 3 is the closest enemy.
	view.attitude[2] = SCRIPT_FRIEND_AT_LEAST
	view.seconds += SCRIPT_WAR_DECIDE
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, war, 0)
	testing.expect(t, a.war.active && a.war.preparing && len(a.war.soldiers) == 4)
	// Ready (script_test_ready): war, and out.
	war, houses, creatures, home = count(script_test_ready(a, &view))
	testing.expect_value(t, war, 1)
	testing.expect(t, a.war.active && a.war.target == 3 && len(a.war.soldiers) == 4)
	// The army (x 12-15) first gathers at its middle, where it already stands:
	// no walk. Then it goes leg by leg, 12 cells each, all to one rally point.
	testing.expect_value(t, houses + creatures + home, 0)
	testing.expect_value(t, a.war.rally, [2]int{13, 12})
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, home, 4)
	testing.expect_value(t, a.war.rally, [2]int{25, 12})
	// Not there yet and not moving: no new leg; after two looks the stalled
	// walks are given again.
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, home, 0)
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, home, 4)
	testing.expect_value(t, a.war.rally, [2]int{25, 12})
	testing.expect_value(t, a.war.soldiers[0].tries, 1)
	// Near player 3's soldier: they attack him, never his houses (no archers
	// in them).
	for w in a.war.soldiers {
		for &s in view.settlers { if s.settler == w.settler { s.x, s.y = 70, 12 } }
	}
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, houses, 0)
	testing.expect_value(t, creatures, 4)
	// The same orders are not given again while they hold; one that ended on
	// its own is.
	for &s in view.settlers { s.fighting = true }
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, houses + creatures, 0)
	for &s in view.settlers { if s.settler == a.war.soldiers[0].settler { s.fighting = false } }
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, creatures, 1)
	testing.expect_value(t, a.war.soldiers[0].tries, 1)
	// Two of the four fall: half the strength is gone, the rest go home.
	for w in a.war.soldiers[:2] {
		for i := len(view.settlers) - 1; i >= 0; i -= 1 { if view.settlers[i].settler == w.settler { ordered_remove(&view.settlers, i) } }
	}
	view.seconds += 3
	war, houses, creatures, home = count(script_think(a, &view))
	testing.expect_value(t, home, 2)
	testing.expect(t, !a.war.active)
	testing.expect_value(t, a.retreats, 1)
}

// The user's rules: the army leaves the target's people alone while his
// defenders stand; once they are gone it kills his people (adults; children
// cannot be struck), then tears down his whole base, house after house, and
// goes home. Only the closest enemy is a target (player 3's house rebuilt
// before player 4's two farther off); one with houses and nobody left on the
// map is still one, so they come down (the user: clear out defeated foes'
// buildings); one with people left and no house is one too.
@(test)
script_an_army_that_beat_the_defenders_tears_the_base_down :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (attack))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.player = 0
	append(&view.houses, Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 10, y = 10})
	// Two stay home (defend-keep); four stand by player 3's base.
	for i in 0 ..< 6 {
		x := i < 2 ? 11 + i : 68 + i
		s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, x = x, y = 12}
		for &need in s.needs { need = 100 }
		append(&view.settlers, s)
	}
	append(&view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 80, y = 10})
	append(&view.foreign_houses, Player_Foreign_House{workplace = 31, player = 3, x = 84, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 60, player = 3, x = 82, y = 12, class = .Soldier, job = 85})
	// His people: a man and a child by the army.
	append(&view.others, Player_Foreign_Settler{settler = 61, player = 3, x = 74, y = 12, class = .Man})
	append(&view.others, Player_Foreign_Settler{settler = 62, player = 3, x = 72, y = 12, class = .Child})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	// Someone could strike back all along: two stay home (ai_watch_threat).
	a.war.threat_until = 1e9
	// Attack orders on the defender (60), the man (61), the child (62).
	Counts :: struct { houses: [2]int, on: [3]int, home: int }
	count :: proc(orders: []Player_Command) -> (c: Counts) {
		for order in orders {
			#partial switch o in order {
			case Command_Attack_House:
				switch o.workplace {
				case 30: c.houses[0] += 1
				case 31: c.houses[1] += 1
				}
			case Command_Attack: if o.target >= 60 && o.target <= 62 { c.on[o.target - 60] += 1 }
			case Command_Go_To: c.home += 1
			}
		}
		return
	}
	view.seconds = 30 * 60 + 1
	c := count(script_think(a, &view))
	c = count(script_test_ready(a, &view))
	testing.expect(t, a.war.active && a.war.target == 3 && len(a.war.soldiers) == 4)
	// The defender first; his people are left alone while he stands.
	testing.expect_value(t, c.on, [3]int{4, 0, 0})
	// The defender falls: they kill the man, never the child, before the
	// houses.
	ordered_remove(&view.others, 0)
	view.seconds += 3
	c = count(script_think(a, &view))
	testing.expect_value(t, c.on, [3]int{0, 4, 0})
	testing.expect_value(t, c.houses, [2]int{0, 0})
	// He is dead: they go for the houses, the nearest first.
	ordered_remove(&view.others, 0)
	view.seconds += 3
	c = count(script_think(a, &view))
	testing.expect_value(t, c.houses, [2]int{4, 0})
	testing.expect(t, a.war.active && a.war.target == 3)
	houses, home := c.houses, c.home
	// Orders that hold are not given again.
	for &s in view.settlers { s.fighting = true }
	view.seconds += 3
	houses = count(script_think(a, &view)).houses
	testing.expect_value(t, houses, [2]int{0, 0})
	// The first house falls: the next.
	ordered_remove(&view.foreign_houses, 0)
	for &s in view.settlers { s.fighting = false }
	view.seconds += 3
	houses = count(script_think(a, &view)).houses
	testing.expect_value(t, houses, [2]int{0, 4})
	// None left, only the child: home.
	ordered_remove(&view.foreign_houses, 0)
	view.seconds += 3
	home = count(script_think(a, &view)).home
	testing.expect_value(t, home, 4)
	testing.expect(t, !a.war.active)
	testing.expect_value(t, a.retreats, 0)
	// He builds again with no soldier: the next army goes for him.
	append(&view.foreign_houses, Player_Foreign_House{workplace = 32, player = 3, x = 90, y = 10})
	view.seconds += SCRIPT_WAR_REST + 1
	script_think(a, &view)
	testing.expect(t, a.war.active && a.war.target == 3)
	// Player 4, two houses, a woman and no soldier, farther: player 3 still.
	clear(&a.war.soldiers)
	a.war.active, a.war.preparing = false, false
	append(&view.foreign_houses, Player_Foreign_House{workplace = 40, player = 4, x = 100, y = 10})
	append(&view.foreign_houses, Player_Foreign_House{workplace = 41, player = 4, x = 104, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 70, player = 4, x = 102, y = 12, class = .Woman})
	view.seconds += SCRIPT_WAR_REST + 1
	script_think(a, &view)
	testing.expect(t, a.war.active && a.war.target == 3)
	// Nobody of player 3's on the map now, his house left: still the target.
	clear(&a.war.soldiers)
	a.war.active, a.war.preparing = false, false
	for i := len(view.others) - 1; i >= 0; i -= 1 { if view.others[i].player == 3 { ordered_remove(&view.others, i) } }
	view.seconds += SCRIPT_WAR_REST + 1
	script_think(a, &view)
	testing.expect(t, a.war.active && a.war.target == 3)
	// That house down, and player 4's houses: his woman is left, a target.
	clear(&a.war.soldiers)
	a.war.active, a.war.preparing = false, false
	for i := len(view.foreign_houses) - 1; i >= 0; i -= 1 { if view.foreign_houses[i].player == 3 || view.foreign_houses[i].player == 4 { ordered_remove(&view.foreign_houses, i) } }
	view.seconds += SCRIPT_WAR_REST + 1
	script_think(a, &view)
	testing.expect(t, a.war.active && a.war.target == 4)
}

// With no house of his left, his army's war goes on from where its soldiers
// stand [O: the user saw Player 1's army stand idle in Player 0's base once
// Player 1's houses and civilians were all killed].
@(test)
script_an_army_with_no_base_left_fights_on :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (attack))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.player = 0
	append(&view.houses, Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 10, y = 10})
	for i in 0 ..< 4 {
		s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, x = 70 + i, y = 12}
		for &need in s.needs { need = 100 }
		append(&view.settlers, s)
	}
	append(&view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 80, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 61, player = 3, x = 74, y = 12, class = .Man})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view.seconds = 30 * 60 + 1
	script_think(a, &view)
	script_test_ready(a, &view)
	testing.expect(t, a.war.active && a.war.target == 3)
	// His last house falls: the army goes on killing the target's man.
	clear(&view.houses)
	view.seconds += 3
	on_man := 0
	for order in script_think(a, &view) {
		if o, ok := order.(Command_Attack); ok && o.target == 61 { on_man += 1 }
	}
	testing.expect_value(t, on_man, 4)
	testing.expect(t, a.war.active && a.war.target == 3)
}

// With no house left his army does not stop (the user's rule): soldiers under
// war fitness with no food anywhere form an army at once, nobody kept home
// though someone could strike back, set out with no sleep or meal first, and
// stay in it below the low lines.
@(test)
script_a_houseless_army_sets_out_hungry_and_stays_out :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (attack))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.player = 0
	for i in 0 ..< 4 {
		s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, controlled = true, tracked = true, x = 70 + i, y = 12}
		// Under SCRIPT_KIT_FIT, over the low lines.
		for &need in s.needs { need = 40 }
		append(&view.settlers, s)
	}
	append(&view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 80, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 61, player = 3, x = 74, y = 12, class = .Man})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	a.war.threat_until = 1e9
	view.seconds = 30 * 60 + 1
	count :: proc(orders: []Player_Command) -> (readying, on_man: int) {
		for order in orders {
			if _, ok := order.(Command_Sleep); ok { readying += 1 }
			if _, ok := order.(Command_Eat); ok { readying += 1 }
			if o, ok := order.(Command_Attack); ok && o.target == 61 { on_man += 1 }
		}
		return
	}
	readying, on_man := count(script_think(a, &view))
	testing.expect(t, a.war.active && !a.war.preparing && a.war.target == 3)
	testing.expect_value(t, len(a.war.soldiers), 4)
	testing.expect_value(t, readying, 0)
	testing.expect_value(t, on_man, 4)
	// Under the low lines a turn later: all four stay in it.
	for &s in view.settlers { for &need in s.needs { need = 20 } }
	view.seconds += 3
	readying, on_man = count(script_think(a, &view))
	testing.expect_value(t, len(a.war.soldiers), 4)
	testing.expect_value(t, readying, 0)
	testing.expect_value(t, on_man, 4)
}

// The army walks to a house's door, not its cell (no ground to walk on), and
// passes over a house it finds no way to for the next [O: probe, f_005 and
// f_010, armies sent to tear a base down went home at once, their goal a
// house's cell].
@(test)
script_an_army_walks_to_a_door_and_passes_over_a_house_out_of_reach :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (attack))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	W :: 80
	economy: Economy
	economy.has_world = true
	economy.grid = make_walk_grid(W, 40)
	defer destroy_walk_grid(&economy.grid)
	defer delete(economy.doors)
	for len(economy.doors) < 32 { append(&economy.doors, [2]int{0, 0}) }
	economy.doors[0] = {5, 22}
	// House 30 at (50, 20): it and the cells round it are the house; its door
	// (50, 22) is open. House 31 at (34, 20), nearer: a ring of rock 3 cells
	// out closes it and its door in.
	economy.doors[30] = {50, 22}
	economy.doors[31] = {34, 22}
	for y in 0 ..< 40 {
		for x in 0 ..< W {
			if cell_steps(x, y, 50, 20) <= 1 || cell_steps(x, y, 34, 20) <= 1 || cell_steps(x, y, 34, 20) == 3 {
				economy.grid.flags[y * W + x] = WALK_BLOCKED
			}
		}
	}
	houses: House_Set
	defer delete(houses.houses)
	append(&houses.houses, House_Definition{})
	view: Player_View
	defer destroy_player_view(&view)
	view.place_world = Player_Place_World{economy = &economy, houses = &houses}
	view.player = 0
	append(&view.houses, Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 5, y = 20})
	for i in 0 ..< 6 {
		s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, x = 6 + i, y = 24}
		for &need in s.needs { need = 100 }
		append(&view.settlers, s)
	}
	append(&view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 50, y = 20})
	append(&view.foreign_houses, Player_Foreign_House{workplace = 31, player = 3, x = 34, y = 20})
	// One of his people, past house 30: houses first on the march.
	append(&view.others, Player_Foreign_Settler{settler = 60, player = 3, x = 56, y = 24, class = .Woman})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	// Someone could strike back all along: two stay home (ai_watch_threat).
	a.war.threat_until = 1e9
	view.seconds = 30 * 60 + 1
	script_think(a, &view)
	script_test_ready(a, &view)
	// Out, gathered where it stands: the way goes to house 30's door.
	testing.expect(t, a.war.active && a.war.target == 3 && a.war.has_rally)
	testing.expect(t, slice.contains(a.war.no_way[:], 31))
	testing.expect_value(t, a.war.goal_from, [2]int{50, 22})
	testing.expect_value(t, a.war.unreachable[3], 0)
	// The next leg: toward it.
	view.seconds += 3
	walks := 0
	for order in script_think(a, &view) {
		if c, ok := order.(Command_Go_To); ok && c.x > 12 { walks += 1 }
	}
	testing.expect_value(t, walks, 4)
}

// script_test_ready plays out the getting ready of the army formed this turn,
// its soldiers fed and rested: they nap (3 s) and wake (3 s later); the
// orders of the turn it sets out.
script_test_ready :: proc(a: ^Script_Ai, view: ^Player_View) -> []Player_Command {
	for &s in view.settlers { if ai_in_army(a, s.settler) { s.errand = .Sleep } }
	view.seconds += 3
	script_think(a, view)
	for &s in view.settlers { if ai_in_army(a, s.settler) { s.errand = .None } }
	view.seconds += 3
	return script_think(a, view)
}

// While no player who is not his friend has an army's worth of soldiers on
// the map (attack-min, 4), nobody stays home (defend-keep, 2): four fit
// soldiers form an army against a player with none, though one with 1-3
// soldiers elsewhere or a friend with 4 is about; one who is no friend with 4
// keeps 2 at home, too few left to set out, and still 60 s after his soldiers
// went out of sight [O: the user's game on f_005, the Mayans' 4 free spearmen
// never attacked the Vikings, who had no soldier].
@(test)
script_nobody_stays_home_while_nobody_could_strike_back :: proc(t: ^testing.T) {
	Run :: struct { ai: Computer_Player, a: ^Script_Ai, view: Player_View }
	start :: proc(r: ^Run, foe_soldiers, foe_attitude: int) {
		script, _, _ := script_parse("(defrule (true) => (attack))")
		r.ai = computer_player_from_script(0, 1, script)
		r.a = (^Script_Ai)(r.ai.memory)
		r.view.player = 0
		store := Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 10, y = 10}
		store.stock.storage = true
		store.stock.tenths[GOOD_FOOD] = 100
		append(&r.view.houses, store)
		for i in 0 ..< 4 {
			s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, controlled = true, tracked = true, x = 10 + i, y = 12}
			s.needs[.Food], s.needs[.Sleep] = 60, 60
			append(&r.view.settlers, s)
		}
		// The target, player 3: a house and an unarmed man, no defence.
		append(&r.view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 80, y = 10})
		append(&r.view.others, Player_Foreign_Settler{settler = 60, player = 3, x = 82, y = 12, class = .Man, job = 1})
		// Player 4's soldiers, far from both; with no house and no people
		// besides, he is no target himself.
		r.view.attitude[4] = foe_attitude
		for i in 0 ..< foe_soldiers {
			append(&r.view.others, Player_Foreign_Settler{settler = 70 + i, player = 4, x = 150, y = 150 + i, class = .Soldier, job = 85})
		}
		r.a.next_staff, r.a.next_homes, r.a.next_ground = 1e9, 1e9, 1e9
		r.view.seconds = 30 * 60 + 1
		script_think(r.a, &r.view)
	}
	stop :: proc(r: ^Run) {
		destroy_computer_player(&r.ai)
		destroy_player_view(&r.view)
	}
	cases := []struct { soldiers, attitude: int, formed: bool } {
		{0, 0, true},
		{3, 0, true},
		{4, 70, true},
		{4, 0, false},
	}
	for c in cases {
		r: Run
		start(&r, c.soldiers, c.attitude)
		testing.expectf(t, r.a.war.active == c.formed, "player 4 with %d soldiers at attitude %d: formed %v", c.soldiers, c.attitude, r.a.war.active)
		if c.formed {
			testing.expect(t, r.a.war.target == 3 && len(r.a.war.soldiers) == 4)
			testing.expect_value(t, r.a.none_kept, 1)
		} else {
			testing.expect_value(t, r.a.none_kept, 0)
		}
		stop(&r)
	}
	// Player 4's soldiers go out of sight (into a house): still kept home
	// until SCRIPT_THREAT_HOLD has passed, then out.
	r: Run
	start(&r, 4, 0)
	defer stop(&r)
	t0 := r.view.seconds
	resize(&r.view.others, 1)
	r.view.seconds = t0 + SCRIPT_WAR_DECIDE + 1
	script_think(r.a, &r.view)
	testing.expect(t, !r.a.war.active)
	r.view.seconds = t0 + SCRIPT_THREAT_HOLD + 1
	script_think(r.a, &r.view)
	testing.expect(t, r.a.war.active && len(r.a.war.soldiers) == 4)
}

// The user's rule: an army gets ready before it sets out. Every soldier is
// sent to sleep, however rested; once he wakes with full sleep he eats, meal
// after meal, until his food is over 85 %; the idle soldiers' needs rule leaves
// them to it. War is declared and the march begins once all have been over
// 85 %. No attack when the food would not feed the army (the user's rule),
// before it forms or while it gets ready, nor when not all are ready after
// SCRIPT_WAR_PREPARE.
@(test)
script_an_army_sleeps_then_eats_before_it_sets_out :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (attack))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.player = 0
	store := Player_House_View{workplace = 0, house = 1, name = "stock_tent", kind = .Storage, x = 10, y = 10}
	store.stock.storage = true
	store.stock.tenths[GOOD_FOOD] = 100
	append(&view.houses, store)
	// Two stay home (defend-keep, 1 and 2); 3-6 form the army.
	for i in 0 ..< 6 {
		s := Player_Settler_View{settler = 1 + i, job = 85, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, controlled = true, tracked = true, x = 10 + i, y = 12}
		s.needs[.Food], s.needs[.Sleep] = 60, 60
		append(&view.settlers, s)
	}
	append(&view.foreign_houses, Player_Foreign_House{workplace = 30, player = 3, x = 80, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 60, player = 3, x = 82, y = 12, class = .Soldier, job = 85})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	// Someone could strike back all along: two stay home (ai_watch_threat).
	a.war.threat_until = 1e9
	// Three are enough to set out (four by default: three would break up).
	a.sn[.Attack_Min] = 3
	Count :: struct { war, walks: int, sleep, eat: [7]int }
	count :: proc(orders: []Player_Command) -> (c: Count) {
		for order in orders {
			#partial switch o in order {
			case Command_Declare_War: c.war += 1
			case Command_Go_To: c.walks += 1
			case Command_Sleep: c.sleep[o.settler] += 1
			case Command_Eat: c.eat[o.settler] += 1
			}
		}
		return
	}
	army :: proc(view: ^Player_View) -> []Player_Settler_View { return view.settlers[2:] }
	// Formed: each soldier is sent to sleep first, though his food is as low,
	// and 4, though his sleep is full.
	army(&view)[1].needs[.Sleep] = 100
	t0 := 30 * 60 + 1.0
	view.seconds = t0
	c := count(script_think(a, &view))
	testing.expect(t, a.war.active && a.war.preparing && a.war.target == 3 && len(a.war.soldiers) == 4)
	testing.expect_value(t, c.war + c.walks, 0)
	testing.expect_value(t, c.sleep, [7]int{0, 0, 0, 1, 1, 1, 1})
	testing.expect_value(t, c.eat, [7]int{})
	// Asleep: nothing.
	for &s in army(&view) { s.errand = .Sleep }
	view.seconds = t0 + 9
	c = count(script_think(a, &view))
	testing.expect_value(t, c.sleep + c.eat, [7]int{})
	// Awake with full sleep: each goes to eat, once, but 5, already over
	// 85 %; 3 is hungry, but the idle soldiers' rule leaves him to the army.
	for &s in army(&view) { s.errand, s.needs[.Sleep] = .None, 100 }
	army(&view)[0].needs[.Food] = 25
	army(&view)[2].needs[.Food] = 90
	view.seconds = t0 + 30
	c = count(script_think(a, &view))
	testing.expect_value(t, c.eat, [7]int{0, 0, 0, 1, 1, 0, 1})
	testing.expect_value(t, c.sleep, [7]int{})
	// 3 is over 85 % now, 6 full; 4 at 85 % eats again. Not yet out.
	army(&view)[0].needs[.Food] = 86
	army(&view)[1].needs[.Food] = 85
	army(&view)[3].needs[.Food] = 100
	view.seconds = t0 + 40
	c = count(script_think(a, &view))
	testing.expect_value(t, c.eat, [7]int{0, 0, 0, 0, 1, 0, 0})
	testing.expect_value(t, c.war, 0)
	testing.expect(t, a.war.preparing)
	// 4 is over 85 % too: all four set out, 3 though his food fell back under
	// 85 % meanwhile.
	army(&view)[1].needs[.Food] = 90
	army(&view)[0].needs[.Food] = 84
	view.seconds = t0 + 50
	c = count(script_think(a, &view))
	testing.expect(t, a.war.active && !a.war.preparing && len(a.war.soldiers) == 4)
	testing.expect_value(t, c.war, 1)
	testing.expect_value(t, a.war.strength, 4)
	testing.expect_value(t, a.armies, 1)
	// Nothing of player 3 left: home.
	clear(&view.foreign_houses)
	clear(&view.others)
	view.seconds += 3
	script_think(a, &view)
	testing.expect(t, !a.war.active)
	// The next army sends them all to sleep again, rested or not.
	append(&view.foreign_houses, Player_Foreign_House{workplace = 33, player = 3, x = 80, y = 10})
	append(&view.others, Player_Foreign_Settler{settler = 61, player = 3, x = 82, y = 12, class = .Soldier, job = 85})
	for &s in army(&view) { s.errand, s.needs[.Food], s.needs[.Sleep] = .None, 95, 97 }
	army(&view)[1].needs[.Food], army(&view)[1].needs[.Sleep] = 100, 100
	view.seconds += SCRIPT_WAR_REST + 1
	c = count(script_think(a, &view))
	testing.expect(t, a.war.active && a.war.preparing && len(a.war.soldiers) == 4)
	testing.expect_value(t, c.sleep, [7]int{0, 0, 0, 1, 1, 1, 1})
	testing.expect_value(t, c.eat, [7]int{})
	// They wake at 60 % food: 8 meals, the store holds 10. They eat.
	for &s in army(&view) { s.errand = .Sleep }
	view.seconds += 3
	script_think(a, &view)
	for &s in army(&view) { s.errand, s.needs[.Sleep], s.needs[.Food] = .None, 100, 60 }
	view.seconds += 3
	c = count(script_think(a, &view))
	testing.expect_value(t, c.eat, [7]int{0, 0, 0, 1, 1, 1, 1})
	// Others ate the store down to 5: the food would not feed them, no attack.
	view.houses[0].stock.tenths[GOOD_FOOD] = 50
	view.seconds += 6
	c = count(script_think(a, &view))
	testing.expect(t, !a.war.active)
	testing.expect_value(t, c.war + c.walks, 0)
	testing.expect_value(t, a.called_off, 1)
	testing.expect_value(t, a.armies, 1)
	// Nor is the next army formed while the food would not feed it.
	view.seconds += SCRIPT_WAR_REST + 1
	c = count(script_think(a, &view))
	testing.expect(t, !a.war.active)
	testing.expect_value(t, c.sleep, [7]int{})
	testing.expect_value(t, a.food_short, 1)
	// Food enough again: formed, though 3 stands far from it (he is sent to
	// the store's door to eat). Not all ready in time: no attack.
	view.houses[0].stock.tenths[GOOD_FOOD] = 100
	army(&view)[0].x = 10 + SCRIPT_EAT_REACH + 10
	view.seconds += SCRIPT_WAR_DECIDE
	script_think(a, &view)
	testing.expect(t, a.war.active && a.war.preparing)
	testing.expect_value(t, a.food_short, 1)
	view.seconds += SCRIPT_WAR_PREPARE
	c = count(script_think(a, &view))
	testing.expect(t, !a.war.active)
	testing.expect_value(t, c.war, 0)
	testing.expect_value(t, a.disbanded, 1)
}

// The user's rule: a boy who grows up while the food feeds more people than
// there are (the staffed food houses' estimate, or a rising food stock) goes
// to a barracks holding a kit; not when the food would not feed one more, nor
// when the barracks has no kit to spare.
@(test)
script_drafts_new_adults_when_the_food_feeds_more :: proc(t: ^testing.T) {
	drafted :: proc(fishers, spears: int, people: int, food_trend := 0.0, food_stock := 100) -> (sent: int, count: int) {
		script, _, _ := script_parse("(defrule (food-short) => (feed))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		fisher := Player_House_View{workplace = 0, house = 1, name = "fisher_tent", kind = .Workshop, places = 3, workers = fishers, x = 5}
		fisher.stock.outgoing = {GOOD_FOOD}
		barracks := Player_House_View{workplace = 1, house = 2, name = "barracks_house", kind = .Barracks, places = 5, workers = 1, x = 20}
		barracks.stock.tenths[GOOD_SPEAR] = 10 * spears
		barracks.stock.tenths[GOOD_LEATHER_ARMOUR] = 20
		append(&view.houses, fisher, barracks)
		boy := Player_Settler_View{settler = 1, workplace = -1, home = -1, partner = -1, in_house = -1}
		append(&view.settlers, boy)
		for i in 1 ..< people {
			append(&view.settlers, Player_Settler_View{settler = 100 + i, job = 19, workplace = 0, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true})
		}
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		// The food stock's measured trend, units a minute (ai_bread_sample).
		a.bread.windows, a.bread.window_at, a.bread.trend[0] = 1, 90, food_trend
		view.goods[GOOD_FOOD] = food_stock
		view.seconds = 100
		script_think(a, &view)
		// He grows up: a civilian with no workplace.
		view.settlers[0].adult, view.settlers[0].job, view.settlers[0].takes_workplace = true, CIVILIAN_JOB, true
		view.seconds = 101
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Assign_Workplace); ok && c.settler == 1 { sent = c.workplace }
		}
		return sent, a.drafted
	}
	// Two fishers feed 20, the barracks holds 2 kits: drafted.
	sent, count := drafted(2, 2, 10)
	testing.expect_value(t, sent, 1)
	testing.expect_value(t, count, 1)
	// One fisher feeds 15, there are 15 people: not drafted.
	sent, count = drafted(1, 2, 15)
	testing.expect_value(t, count, 0)
	// The same, but his food stock is rising: it feeds more, drafted.
	sent, count = drafted(1, 2, 15, 0.5)
	testing.expect_value(t, count, 1)
	// Rising, but under 2 food a head (29 for 15): not drafted.
	sent, count = drafted(1, 2, 15, 0.5, 29)
	testing.expect_value(t, count, 0)
	// Falling: not drafted.
	sent, count = drafted(1, 2, 15, -0.5)
	testing.expect_value(t, count, 0)
	// No spear, no kit: not drafted.
	sent, count = drafted(2, 0, 10)
	testing.expect_value(t, count, 0)
}

// An empty food house nobody of his can work does not hold back the barracks'
// carrier; one a free man can work does (food first).
@(test)
script_barracks_gets_its_carrier_past_a_food_house_nobody_can_work :: proc(t: ^testing.T) {
	sent_to_barracks :: proc(berry_trade: bool) -> bool {
		script, _, _ := script_parse("(defrule (true) => (arm-recruits))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		berries := Player_House_View{workplace = 0, house = 1, name = "berrycollector_house", kind = .Workshop, places = 1, x = 5}
		berries.stock.outgoing = {GOOD_FOOD}
		job_set_insert(&berries.jobs, 23)
		spears := Player_House_View{workplace = 1, house = 2, name = "weaponsmithery_spears_house", kind = .Workshop, places = 1, workers = 1, x = 10}
		spears.stock.outgoing = {GOOD_SPEAR}
		barracks := Player_House_View{workplace = 2, house = 3, name = "barracks_house", kind = .Barracks, places = 5, x = 20}
		job_set_insert(&barracks.jobs, 60)
		append(&view.houses, berries, spears, barracks)
		man := Player_Settler_View{settler = 1, job = 60, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
		if berry_trade { job_set_insert(&man.trades, 23) }
		append(&view.settlers, man)
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Assign_Workplace); ok && c.settler == 1 && c.workplace == 2 { return true }
		}
		return false
	}
	testing.expect(t, sent_to_barracks(false))
	testing.expect(t, !sent_to_barracks(true))
}

// How near a kit's goods are (ai_kit_good_steps): a staffed spear workshop,
// a leather workshop in the window, nothing that makes tunics. Only the
// spearman's kit is within reach, so he is drawn; with no kit within reach,
// none (he waits).
@(test)
script_picks_the_warrior_whose_kit_is_nearest :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	spears := Player_House_View{workplace = 0, house = 1, name = "weaponsmithery_spears_house", kind = .Workshop, places = 1, workers = 1}
	spears.stock.outgoing = {GOOD_SPEAR}
	append(&view.houses, spears)
	append(&view.menu, Player_Menu_House{house = 2, name = "coatcutter_house", kind = .Workshop, outgoing = {GOOD_LEATHER_ARMOUR}})
	append(&view.menu, Player_Menu_House{house = 3, name = "weaponsmithery_bows_house", kind = .Workshop, outgoing = {GOOD_BOW}})
	testing.expect_value(t, ai_kit_good_steps(&view, GOOD_SPEAR), 1)
	testing.expect_value(t, ai_kit_good_steps(&view, GOOD_LEATHER_ARMOUR), 3)
	testing.expect_value(t, ai_kit_good_steps(&view, GOOD_TUNIC), SCRIPT_KIT_UNREACHABLE)
	for _ in 0 ..< 20 {
		ai_pick_kit(a, &view)
		testing.expect_value(t, a.kit.target, Barracks_Option.Spearman_1)
	}
	// Nothing makes spears either: no kit within reach. None is decided: he
	// waits (step Blocked) and draws again on the next pass; no pick counted.
	// The same with a staffed sword workshop but no iron armour anywhere.
	clear(&view.houses)
	ai_pick_kit(a, &view)
	testing.expect(t, !a.kit.chosen)
	testing.expect_value(t, a.kit.step, Kit_Step.Blocked)
	swords := Player_House_View{workplace = 5, house = 6, name = "weaponsmithery_swords_house", kind = .Workshop, places = 1, workers = 1}
	swords.stock.outgoing = {GOOD_SWORD}
	append(&view.houses, swords)
	testing.expect_value(t, ai_kit_good_steps(&view, GOOD_SWORD), 1)
	ai_pick_kit(a, &view)
	testing.expect(t, !a.kit.chosen)
	testing.expect_value(t, a.kit.picks, 20)
	clear(&view.houses)
	// Bows and tunics held: the archer's kit alone within reach, so drawn.
	view.goods[GOOD_BOW], view.goods[GOOD_TUNIC] = 1, 1
	for _ in 0 ..< 20 {
		ai_pick_kit(a, &view)
		testing.expect_value(t, a.kit.target, Barracks_Option.Archer_1)
	}
	testing.expect_value(t, a.kit.picks, 40)
}

// The next warrior is drawn by SCRIPT_KIT_SHARES: over many draws each kit
// within reach comes up about as often as its share of the kits drawn among;
// one out of reach never; one set aside not while another may be drawn.
@(test)
script_draws_the_next_warrior_by_the_shares :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	shares := SCRIPT_KIT_SHARES
	DRAWS :: 4000
	draw :: proc(a: ^Script_Ai, view: ^Player_View) -> (counts: [Barracks_Option]int) {
		for _ in 0 ..< DRAWS {
			ai_pick_kit(a, view)
			counts[a.kit.target] += 1
		}
		return
	}
	// Every kit within reach (its goods held): each about its share, within
	// 3 points.
	for option in SCRIPT_KITS {
		row := BARRACKS_ROWS[option]
		for k in 0 ..< 2 { if row.good[k] >= 0 { view.goods[row.good[k]] = 1 } }
	}
	view.seconds = 100
	counts := draw(a, &view)
	for option, i in SCRIPT_KITS {
		percent := counts[option] * 100 / DRAWS
		testing.expectf(t, abs(percent - shares[i]) <= 3, "%v drawn %d%%, share %d", option, percent, shares[i])
	}
	// The swordsman's kit out of reach (nothing makes swords or iron armour):
	// never drawn; the other two by their shares between them.
	view.goods[GOOD_SWORD], view.goods[GOOD_IRON_ARMOUR] = 0, 0
	counts = draw(a, &view)
	testing.expect_value(t, counts[.Swordsman_1], 0)
	spear_share := shares[0] * 100 / (shares[0] + shares[1])
	testing.expectf(t, abs(counts[.Spearman_1] * 100 / DRAWS - spear_share) <= 3, "spearman drawn %d of %d", counts[.Spearman_1], DRAWS)
	// The archer set aside: the spearman alone; every kit within reach set
	// aside: both drawn again.
	a.kit.aside[.Archer_1] = view.seconds + 10
	counts = draw(a, &view)
	testing.expect_value(t, counts[.Spearman_1], DRAWS)
	a.kit.aside[.Spearman_1] = view.seconds + 10
	counts = draw(a, &view)
	testing.expect(t, counts[.Spearman_1] > 0 && counts[.Archer_1] > 0)
	testing.expect_value(t, counts[.Swordsman_1], 0)
}

// A row is affordable when every material it takes is held beyond what the
// sites owe; a material it does not take is no shortfall, however much the
// sites owe of it.
@(test)
script_affordable_ignores_materials_the_row_does_not_take :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	site := Player_Site_View{workplace = 9, house = 9}
	GOOD_CLAY_FOR_TEST :: 3
	clay_slot, wood_slot := -1, -1
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		if CONSTRUCTION_SLOT_GOODS[slot] == GOOD_CLAY_FOR_TEST { clay_slot = slot }
		if CONSTRUCTION_SLOT_GOODS[slot] == GOOD_WOOD { wood_slot = slot }
	}
	site.needed[clay_slot] = 1
	append(&view.sites, site)
	view.goods[GOOD_WOOD] = 10
	row := Player_Menu_House{house = 3, name = "hut"}
	row.needed[wood_slot] = 3
	testing.expect(t, ai_affordable(&view, &row))
	// Taking clay too: short by the site's owed clay.
	row.needed[clay_slot] = 1
	testing.expect(t, !ai_affordable(&view, &row))
}

// The first mill waits until the store holds its materials, as every house
// but the first wood hut and a store when he has none (ai_may_pay) [O: the
// user saw the Mayans' first mill, placed unpaid, hold both builders and a
// site place, waiting for clay he had no clay worker's tent for].
@(test)
script_the_first_mill_waits_for_its_materials :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (build miller_house))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	GOOD_CLAY_FOR_TEST :: 3
	mill := Player_Menu_House{house = 1, name = "miller_house", kind = .Workshop}
	mill.incoming, mill.outgoing = {GOOD_GRAIN}, {GOOD_FLOUR}
	pelt_slot := -1
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		switch CONSTRUCTION_SLOT_GOODS[slot] {
		case GOOD_WOOD: mill.needed[slot] = 3
		case GOOD_CLAY_FOR_TEST: mill.needed[slot] = 1
		case GOOD_PELT: pelt_slot = slot
		}
	}
	append(&view.menu, mill)
	view.goods[GOOD_WOOD] = 89
	testing.expect(t, !ai_may_pay(a, &view, &view.menu[0]))
	a.next_staff, a.next_homes = 1e9, 1e9
	view.seconds = 10
	for order in script_think(a, &view) {
		_, placed := order.(Command_Place_Site)
		_, planned := order.(Command_Plan_Site)
		testing.expect(t, !placed && !planned)
	}
	testing.expect(t, a.refused[.Unaffordable] > 0)
	// With the clay in the store it may go up.
	view.goods[GOOD_CLAY_FOR_TEST] = 1
	testing.expect(t, ai_may_pay(a, &view, &view.menu[0]))
	// A store when he has none still goes up unpaid: a pelt he does not hold.
	store := Player_Menu_House{house = 2, name = "stock_tent", kind = .Storage}
	store.needed[pelt_slot] = 1
	testing.expect(t, ai_may_pay(a, &view, &store))
}

// A huntsman's house whose game is out of view for a while still counts as
// live and as room for a hunter; once out of view for SCRIPT_ROOM_DEAD
// ground-memories, neither, so a new tent may go up. A huntsman's site counts
// as hunting. The spare pelts are those builders can fetch less what sites
// owe; a row that costs pelts is held back only while the pelts are kept.
@(test)
script_a_long_dead_tent_lets_a_new_one_go_up :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (false) => (supply-pelts))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	tent_row := Player_Menu_House{house = 1, name = "hunter_tent", kind = .Workshop}
	tent_row.outgoing = {GOOD_PELT, GOOD_FOOD}
	job_set_insert(&tent_row.jobs, 56)
	pelt_slot := -1
	for slot in 0 ..< CONSTRUCTION_SLOTS { if CONSTRUCTION_SLOT_GOODS[slot] == GOOD_PELT { pelt_slot = slot } }
	tent_row.needed[pelt_slot] = 1
	append(&view.menu, tent_row)
	hut_row := Player_Menu_House{house = 2, name = "hut", kind = .Dwelling}
	hut_row.needed[pelt_slot] = 1
	append(&view.menu, hut_row)
	testing.expect(t, ai_hunts(&view.menu[0]))
	testing.expect(t, !ai_hunts(&view.menu[1]))
	testing.expect(t, ai_tent_row(&view) == &view.menu[0])
	testing.expect_value(t, ai_row_pelts(&view.menu[0]), 1)
	// Nobody hunts: no house, no site.
	testing.expect(t, !ai_hunting_live(a, &view))
	tent := Player_House_View{workplace = 0, house = 1, name = "hunter_tent", kind = .Workshop, places = 3}
	tent.stock.outgoing = {GOOD_PELT, GOOD_FOOD}
	append(&view.houses, tent)
	view.seconds = 10000
	memory := f64(a.sn[.Ground_Memory])
	append(&a.ground, Script_Ground{workplace = 0, seen = view.seconds, hunts = true})
	testing.expect(t, ai_hunting_live(a, &view))
	testing.expect(t, ai_food_room(a, &view, &view.menu[0]))
	// Out of view a little past the ground memory: still live, still room.
	a.ground[0].seen = view.seconds - memory - 1
	testing.expect(t, ai_ground_dead(a, &view, 0))
	testing.expect(t, ai_hunting_live(a, &view))
	testing.expect(t, ai_food_room(a, &view, &view.menu[0]))
	// Out of view for SCRIPT_ROOM_DEAD ground-memories: neither.
	a.ground[0].seen = view.seconds - f64(SCRIPT_ROOM_DEAD) * memory - 1
	testing.expect(t, ai_ground_long_dead(a, &view, 0))
	testing.expect(t, !ai_hunting_live(a, &view))
	testing.expect(t, !ai_food_room(a, &view, &view.menu[0]))
	// A huntsman's site is hunting soon.
	append(&view.sites, Player_Site_View{workplace = 5, house = 1})
	testing.expect(t, ai_hunting_live(a, &view))
	// Not while it is still owed its pelt.
	view.sites[0].needed[pelt_slot] = 1
	testing.expect(t, ai_site_owes_pelts(&view.sites[0]))
	testing.expect(t, !ai_hunting_live(a, &view))
	view.sites[0].delivered[pelt_slot] = 1
	testing.expect(t, ai_hunting_live(a, &view))
	clear(&view.sites)
	// Spare pelts: the store's and the tent's made ones, less a site's debt.
	store := Player_House_View{workplace = 3, house = 4, kind = .Storage}
	store.stock.storage = true
	store.stock.tenths[GOOD_PELT] = 20
	append(&view.houses, store)
	view.houses[0].stock.tenths[GOOD_PELT] = 10
	view.goods[GOOD_PELT] = 3 // as player_view_build sums the houses
	testing.expect_value(t, ai_pelts_spare(&view), 3)
	owing := Player_Site_View{workplace = 6, house = 2}
	owing.needed[pelt_slot] = 1
	append(&view.sites, owing)
	testing.expect_value(t, ai_pelts_spare(&view), 2)
	// Without game in reach (no world here) he keeps nothing back: the hut
	// is not held, nor a shoemaker's place.
	shoes := Player_House_View{workplace = 7, house = 8, name = "shoemaker_house", kind = .Workshop, places = 1}
	shoes.stock.incoming = {GOOD_PELT}
	append(&view.houses, shoes)
	testing.expect(t, !ai_pelt_hold(a, &view))
	testing.expect(t, !ai_pelt_reserve_blocks(a, &view, &view.menu[1]))
	testing.expect(t, !ai_pelt_user_held(a, &view, &view.houses[2]))
	// The brake alone (a few pelts spare): the shoemaker waits, the hut does
	// not.
	a.pelt_hold_at, a.pelt_hold, a.pelt_brake = view.seconds, false, true
	testing.expect(t, !ai_pelt_reserve_blocks(a, &view, &view.menu[1]))
	testing.expect(t, ai_pelt_user_held(a, &view, &view.houses[2]))
	// Held (as with game in reach): the hut and the shoemaker wait; the tent
	// itself never does, and ai_send sends nobody into the shoemaker's.
	a.pelt_hold = true
	testing.expect(t, ai_pelt_reserve_blocks(a, &view, &view.menu[1]))
	testing.expect(t, !ai_pelt_reserve_blocks(a, &view, &view.menu[0]))
	testing.expect(t, ai_pelt_user_held(a, &view, &view.houses[2]))
	testing.expect(t, !ai_pelt_user_held(a, &view, &view.houses[0]))
	job_set_insert(&view.houses[2].jobs, 65)
	man := Player_Settler_View{settler = 1, job = 65, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
	job_set_insert(&man.trades, 65)
	testing.expect(t, !ai_send(a, &view, &man, 7, view.houses[2].jobs))
	// Its man already there goes (the worker first).
	worker := Player_Settler_View{settler = 2, job = 65, workplace = 7, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
	append(&view.settlers, worker)
	clear(&a.orders)
	ai_pelt_release(a, &view)
	if testing.expect_value(t, len(a.orders), 1) {
		d, ok := a.orders[0].(Command_Detach_Workplace)
		testing.expect(t, ok && d.settler == 2)
	}
	clear(&a.orders)
	a.pelt_brake = false
	ai_pelt_release(a, &view)
	testing.expect_value(t, len(a.orders), 0)
	testing.expect(t, ai_send(a, &view, &man, 7, view.houses[2].jobs))
	// Pelts in a workshop's input row are not the builders': neither spare
	// nor affordable.
	view.houses[2].stock.tenths[GOOD_PELT] = 50
	view.goods[GOOD_PELT] = 8
	testing.expect_value(t, ai_material_held(&view, GOOD_PELT), 3)
}

// A huntsman's site owed a pelt nothing can pay is due a salvage, and the
// house taken is the least useful one that cost a pelt: a spare empty well,
// then an empty dwelling, then an empty workshop, then any of a type of which
// another stands; never the only house of its type in use, a store, or one
// holding pelts. No salvage while a pelt is carried or within the wait after
// the last; while the site waits, the pelt workshops' men go without the
// settling wait.
@(test)
script_a_tent_site_without_a_pelt_salvages_a_house :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (false) => (supply-pelts))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	pelt_slot := -1
	for slot in 0 ..< CONSTRUCTION_SLOTS { if CONSTRUCTION_SLOT_GOODS[slot] == GOOD_PELT { pelt_slot = slot } }
	tent_row := Player_Menu_House{house = 1, name = "hunter_tent", kind = .Workshop}
	tent_row.outgoing = {GOOD_PELT, GOOD_FOOD}
	job_set_insert(&tent_row.jobs, 56)
	tent_row.needed[pelt_slot] = 1
	append(&view.menu, tent_row)
	for row in ([]Player_Menu_House{
		{house = 2, name = "residence_tent", kind = .Dwelling},
		{house = 3, name = "fountain_tent", kind = .Other},
		{house = 4, name = "store_tent", kind = .Storage},
		{house = 5, name = "joiner_tent", kind = .Workshop},
	}) {
		r := row
		r.needed[pelt_slot] = 1
		append(&view.menu, r)
	}
	view.seconds = 10000
	append(&view.houses, Player_House_View{workplace = 10, house = 4, kind = .Storage, stock = {storage = true}})
	append(&view.houses, Player_House_View{workplace = 11, house = 2, kind = .Dwelling, residents = 2, x = 5, y = 5})
	append(&view.houses, Player_House_View{workplace = 12, house = 5, kind = .Workshop, workers = 1, x = 6, y = 6})
	// Nothing owed: no salvage, and with no other house of a type in use free
	// to go, nothing to take.
	testing.expect(t, !ai_pelt_salvage_due(a, &view))
	testing.expect(t, ai_pelt_salvage_house(a, &view, {0, 0}) == nil)
	// The tent site owes its pelt and none is held: due.
	site := Player_Site_View{workplace = 20, house = 1}
	site.needed[pelt_slot] = 1
	append(&view.sites, site)
	testing.expect(t, ai_tent_site_owes(&view))
	testing.expect(t, ai_pelt_salvage_due(a, &view))
	// A second residence nobody lives in goes before anything in use.
	append(&view.houses, Player_House_View{workplace = 13, house = 2, kind = .Dwelling, x = 7, y = 7})
	h := ai_pelt_salvage_house(a, &view, {0, 0})
	testing.expect(t, h != nil && h.workplace == 13)
	// Not one too far from the site for its builders to pick the pelt up.
	testing.expect(t, ai_pelt_salvage_house(a, &view, {7 + SCRIPT_SALVAGE_NEAR + 5, 7}) == nil)
	// Two wells, one drawn by nobody: the spare well goes first.
	append(&view.houses, Player_House_View{workplace = 14, house = 3, kind = .Other, workers = 1})
	append(&view.houses, Player_House_View{workplace = 15, house = 3, kind = .Other, x = 8, y = 8})
	h = ai_pelt_salvage_house(a, &view, {0, 0})
	testing.expect(t, h != nil && h.workplace == 15)
	// One holding a pelt is not taken.
	view.houses[5].stock.tenths[GOOD_PELT] = 10
	h = ai_pelt_salvage_house(a, &view, {0, 0})
	testing.expect(t, h != nil && h.workplace == 13)
	view.houses[5].stock.tenths[GOOD_PELT] = 0
	// A pelt carried by one of his people is on its way: not due.
	append(&view.settlers, Player_Settler_View{settler = 1, carry = GOOD_PELT, workplace = -1, home = -1, partner = -1, in_house = -1})
	testing.expect(t, !ai_pelt_salvage_due(a, &view))
	view.settlers[0].carry = -1
	// Within the wait after the last salvage: not due; after it, due again.
	a.pelt_salvaged, a.pelt_salvage_at, a.pelt_salvage_spot = 1, view.seconds - 10, {8, 8}
	testing.expect(t, !ai_pelt_salvage_due(a, &view))
	a.pelt_salvage_at = view.seconds - SCRIPT_SALVAGE_WAIT - 1
	testing.expect(t, ai_pelt_salvage_due(a, &view))
	// A pelt held for the site: not due.
	view.houses[0].stock.tenths[GOOD_PELT] = 10
	view.goods[GOOD_PELT] = 1
	testing.expect(t, !ai_pelt_salvage_due(a, &view))
	view.houses[0].stock.tenths[GOOD_PELT] = 0
	view.goods[GOOD_PELT] = 0
	// No world here, so no pelt pile element: the refund would be lost, so
	// neither a salvage nor an unpaid tent site.
	clear(&a.orders)
	a.pelt_salvaged = 0
	ai_pelt_salvage(a, &view)
	testing.expect_value(t, len(a.orders), 0)
	clear(&view.sites)
	testing.expect(t, !ai_pelt_salvage_site(a, &view, &view.menu[0], [2]int{0, 0}))
	// While the site waits and the brake is on, a pelt workshop's man goes at
	// once, though the brake came on only now.
	append(&view.sites, site)
	shoes := Player_House_View{workplace = 16, house = 8, name = "shoemaker_house", kind = .Workshop, places = 1}
	shoes.stock.incoming = {GOOD_PELT}
	append(&view.houses, shoes)
	append(&view.settlers, Player_Settler_View{settler = 2, job = 65, workplace = 16, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true})
	a.pelt_hold_at, a.pelt_brake, a.pelt_brake_since = view.seconds, true, view.seconds
	testing.expect(t, !ai_pelt_settled(a, &view))
	clear(&a.orders)
	ai_pelt_release(a, &view)
	if testing.expect_value(t, len(a.orders), 1) {
		d, ok := a.orders[0].(Command_Detach_Workplace)
		testing.expect(t, ok && d.settler == 2)
	}
	// Without a waiting site it keeps the settling wait.
	clear(&view.sites)
	clear(&a.orders)
	ai_pelt_release(a, &view)
	testing.expect_value(t, len(a.orders), 0)
}

// The man of a food house whose ground is dead may leave it like a
// workshop's: ai_may_leave lets him go, ai_kit_worker takes him for a chain
// house; while the ground lives, neither.
@(test)
script_a_dead_food_house_lets_its_man_go :: proc(t: ^testing.T) {
	JOB_HUNTER_MASTER :: 12
	JOB_SHOEMAKER :: 65
	script, _, _ := script_parse("(defrule (false) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	hunter := Player_House_View{workplace = 0, house = 1, name = "hunter_tent", kind = .Workshop, places = 3, workers = 1}
	hunter.stock.outgoing = {GOOD_PELT, GOOD_FOOD}
	job_set_insert(&hunter.jobs, 56)
	append(&view.houses, hunter)
	man := Player_Settler_View{settler = 1, job = JOB_HUNTER_MASTER, workplace = 0, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
	job_set_insert(&man.trades, JOB_SHOEMAKER)
	append(&view.settlers, man)
	shoe_jobs: Job_Set
	job_set_insert(&shoe_jobs, JOB_SHOEMAKER)
	a.kit.target, a.kit.chosen = .Spearman_1, true
	view.seconds = 1000
	append(&a.ground, Script_Ground{workplace = 0, seen = view.seconds})
	testing.expect(t, ai_makes_food(&view.houses[0]))
	testing.expect(t, !ai_dead_food(a, &view, &view.houses[0]))
	testing.expect(t, !ai_may_leave(a, &view, &view.houses[0], 1))
	testing.expect(t, ai_kit_worker(a, &view, shoe_jobs, 5) == nil)
	// No game seen for longer than the ground memory: dead.
	a.ground[0].seen = view.seconds - f64(a.sn[.Ground_Memory]) - 1
	testing.expect(t, ai_dead_food(a, &view, &view.houses[0]))
	testing.expect(t, ai_may_leave(a, &view, &view.houses[0], 1))
	s := ai_kit_worker(a, &view, shoe_jobs, 5)
	testing.expect(t, s != nil && s.settler == 1)
	// He counts as able for a house of his trade (ai_anyone_for); a live food
	// house's man too, when his tent can spare him (pioneer takes him): it
	// has had more men than game for a while (ai_crew_over), unless
	// keep-food-men is 1; not while its game is enough for both.
	testing.expect(t, ai_anyone_for(a, &view, shoe_jobs))
	a.ground[0].seen = view.seconds
	a.ground[0].hunts, a.ground[0].game = true, 1
	view.houses[0].workers = 2
	testing.expect(t, ai_anyone_for(a, &view, shoe_jobs))
	a.sn[.Keep_Food_Men] = 1
	testing.expect(t, !ai_anyone_for(a, &view, shoe_jobs))
	a.sn[.Keep_Food_Men] = 0
	a.ground[0].game = 2
	testing.expect(t, !ai_anyone_for(a, &view, shoe_jobs))
	a.ground[0].hunts, a.ground[0].game = false, 0
	view.houses[0].workers = 1
	a.ground[0].seen = view.seconds - f64(a.sn[.Ground_Memory]) - 1
	// As a replacement for a lone farmer: yes; not while another rule keeps
	// his dead tent (keep-staffed would not take him).
	farm := Player_House_View{workplace = 2, house = 3, name = "farmer_tent", kind = .Workshop, places = 3, workers = 1}
	job_set_insert(&farm.jobs, 30)
	append(&view.houses, farm)
	job_set_insert(&view.settlers[0].trades, 30)
	append(&view.settlers, Player_Settler_View{settler = 2, workplace = 2, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true})
	testing.expect(t, ai_may_leave(a, &view, &view.houses[1], 2))
	append(&a.kept, Script_Kept{name = "hunter_tent", rule = SCRIPT_KIT_RULE, want = 1})
	testing.expect(t, !ai_may_leave(a, &view, &view.houses[1], 2))
}

// A kit counts as within reach only when its whole chain is (ai_kit_reachable):
// - a sword workshop the window does not offer, unlocked by a master with no
//   trade house to learn in: out of reach, though its good is 4 steps away;
// - the same master learnt at a house in the window: within reach;
// - a staffed leather workshop whose pelts nothing makes: out of reach;
//   pelts held: within reach.
// The draw leaves kits out of reach out.
@(test)
script_reach_follows_the_whole_chain :: proc(t: ^testing.T) {
	JOB_SWORD_MASTER :: 30
	view: Player_View
	defer destroy_player_view(&view)
	append(&view.unlocks, Player_Unlock{job = JOB_SWORD_MASTER, house = "weaponsmithery_swords_house", outgoing = {GOOD_SWORD}})
	visited: Good_Mask
	testing.expect_value(t, ai_kit_good_steps(&view, GOOD_SWORD), 4)
	testing.expect(t, !ai_kit_reachable(&view, GOOD_SWORD, 0, &visited))
	// The master's trade house in the window, but it works pelts nothing
	// makes: out of reach; pelts held: within reach.
	smith := Player_Menu_House{house = 7, name = "smithy_house", kind = .Workshop, incoming = {GOOD_PELT}}
	job_set_insert(&smith.jobs, JOB_SWORD_MASTER)
	append(&view.menu, smith)
	visited = {}
	testing.expect(t, !ai_kit_reachable(&view, GOOD_SWORD, 0, &visited))
	view.goods[GOOD_PELT] = 1
	visited = {}
	testing.expect(t, ai_kit_reachable(&view, GOOD_SWORD, 0, &visited))
	view.goods[GOOD_PELT] = 0
	view.menu[0].incoming = {}
	// A bow workshop in the window that costs a pelt he lacks and nothing
	// makes: out of reach; that pelt held: within reach.
	bows := Player_Menu_House{house = 8, name = "weaponsmithery_bows_house", kind = .Workshop, outgoing = {GOOD_BOW}}
	for slot in 0 ..< CONSTRUCTION_SLOTS { if CONSTRUCTION_SLOT_GOODS[slot] == GOOD_PELT { bows.needed[slot] = 1 } }
	append(&view.menu, bows)
	visited = {}
	testing.expect(t, !ai_kit_reachable(&view, GOOD_BOW, 0, &visited))
	view.goods[GOOD_PELT] = 1
	visited = {}
	testing.expect(t, ai_kit_reachable(&view, GOOD_BOW, 0, &visited))
	view.goods[GOOD_PELT] = 0
	visited = {}
	testing.expect(t, ai_kit_reachable(&view, GOOD_SWORD, 0, &visited))

	coat := Player_House_View{workplace = 0, house = 1, name = "coatcutter_house", kind = .Workshop, places = 1, workers = 1}
	coat.stock.outgoing, coat.stock.incoming = {GOOD_LEATHER_ARMOUR}, {GOOD_PELT}
	append(&view.houses, coat)
	visited = {}
	testing.expect_value(t, ai_kit_good_steps(&view, GOOD_LEATHER_ARMOUR), 1)
	testing.expect(t, !ai_kit_reachable(&view, GOOD_LEATHER_ARMOUR, 0, &visited))
	view.goods[GOOD_PELT] = 1
	visited = {}
	testing.expect(t, ai_kit_reachable(&view, GOOD_LEATHER_ARMOUR, 0, &visited))

	// Two locks deep: a leather workshop locked by the shoemaker master,
	// whose workshop is locked by the hunter master, whose tent stands. The
	// trade house of the first lock is the locked workshop (ai_kit_trade_house)
	// and the chain is within reach; with no hunter's tent, out of reach.
	{
		JOB_SHOEMAKER_MASTER :: 26
		JOB_HUNTER_MASTER :: 12
		JOB_SHOEMAKER :: 65
		deep: Player_View
		defer destroy_player_view(&deep)
		shoes := Player_Unlock{job = JOB_HUNTER_MASTER, house = "shoemaker_house", incoming = {}, outgoing = {GOOD_FURNITURE}}
		job_set_insert(&shoes.jobs, JOB_SHOEMAKER)
		job_set_insert(&shoes.jobs, JOB_SHOEMAKER_MASTER)
		append(&deep.unlocks, Player_Unlock{job = JOB_SHOEMAKER_MASTER, house = "coatcutter_house", outgoing = {GOOD_LEATHER_ARMOUR}}, shoes)
		testing.expect_value(t, ai_kit_trade_house(&deep, JOB_SHOEMAKER_MASTER), "shoemaker_house")
		v: Good_Mask
		testing.expect(t, !ai_kit_reachable(&deep, GOOD_LEATHER_ARMOUR, 0, &v))
		hunter := Player_House_View{workplace = 0, house = 1, name = "hunter_tent", kind = .Workshop, places = 3, workers = 1}
		job_set_insert(&hunter.jobs, JOB_HUNTER_MASTER)
		append(&deep.houses, hunter)
		v = {}
		testing.expect(t, ai_kit_reachable(&deep, GOOD_LEATHER_ARMOUR, 0, &v))
		// Hunter master made but the shoemaker's workshop still not offered:
		// no way through.
		job_set_insert(&deep.mastered, JOB_HUNTER_MASTER)
		testing.expect_value(t, ai_kit_trade_house(&deep, JOB_SHOEMAKER_MASTER), "")
	}

	// Spears held, pelts gone again: the spearman's chain is broken, the
	// swordsman's (iron armour held) is whole, so he alone is drawn.
	view.goods[GOOD_PELT] = 0
	view.goods[GOOD_SPEAR], view.goods[GOOD_IRON_ARMOUR] = 3, 3
	script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	for _ in 0 ..< 30 {
		ai_pick_kit(a, &view)
		testing.expect_value(t, a.kit.target, Barracks_Option.Swordsman_1)
	}
}

// The reach test and the draw:
// - a staffed leather workshop whose pelts only a hunter's tent he cannot pay
//   for (it costs a pelt) would bring: a loop, out of reach (Cycle);
// - a good two houses take in (wood for the smelter and the sword workshop)
//   counts within reach both times;
// - every man of his a soldier: no kit is drawn (No_Workers);
// - three full spearman's kits held: in stock only with a staffed barracks;
//   then the spearman is drawn only when no other kit is within reach, and
//   nothing is pursued for him (Stocked).
@(test)
script_reach_refuses_loops_and_the_draw_skips_kits_in_stock :: proc(t: ^testing.T) {
	view: Player_View
	defer destroy_player_view(&view)
	coat := Player_House_View{workplace = 0, house = 1, name = "coatcutter_house", kind = .Workshop, places = 1, workers = 1}
	coat.stock.outgoing, coat.stock.incoming = {GOOD_LEATHER_ARMOUR}, {GOOD_PELT}
	append(&view.houses, coat)
	tent := Player_Menu_House{house = 2, name = "hunter_tent", kind = .Workshop, outgoing = {GOOD_PELT}}
	for slot in 0 ..< CONSTRUCTION_SLOTS { if CONSTRUCTION_SLOT_GOODS[slot] == GOOD_PELT { tent.needed[slot] = 1 } }
	append(&view.menu, tent)
	proven: Good_Mask
	ai_kit_reach_why = {}
	testing.expect(t, !ai_kit_reachable(&view, GOOD_LEATHER_ARMOUR, 0, &proven))
	testing.expect_value(t, ai_kit_reach_why.fail, Kit_Reach_Fail.Cycle)
	// One pelt held: the tent can be paid for.
	view.goods[GOOD_PELT] = 1
	proven = {}
	testing.expect(t, ai_kit_reachable(&view, GOOD_LEATHER_ARMOUR, 0, &proven))
	view.goods[GOOD_PELT] = 0

	// Wood for both the smelter and the sword workshop, from a woodcutter's
	// tent; ore from a miner.
	{
		// Goods 10 iron ore, 19 iron (spec_production.md).
		GOOD_IRON_ORE :: 10
		GOOD_IRON :: 19
		iron: Player_View
		defer destroy_player_view(&iron)
		wood := Player_House_View{workplace = 0, house = 1, name = "woodworker_tent", kind = .Workshop, places = 3, workers = 1}
		wood.stock.outgoing = {GOOD_WOOD}
		mine := Player_House_View{workplace = 1, house = 2, name = "miner_house", kind = .Workshop, places = 3, workers = 1}
		mine.stock.outgoing = {GOOD_IRON_ORE}
		smelter := Player_House_View{workplace = 2, house = 3, name = "iron_smelter_house", kind = .Workshop, places = 1, workers = 1}
		smelter.stock.incoming, smelter.stock.outgoing = {GOOD_WOOD, GOOD_IRON_ORE}, {GOOD_IRON}
		swords := Player_House_View{workplace = 3, house = 4, name = "weaponsmithery_swords_house", kind = .Workshop, places = 1, workers = 1}
		swords.stock.incoming, swords.stock.outgoing = {GOOD_WOOD, GOOD_IRON}, {GOOD_SWORD}
		append(&iron.houses, wood, mine, smelter, swords)
		p: Good_Mask
		testing.expect(t, ai_kit_reachable(&iron, GOOD_SWORD, 0, &p))
	}

	// The draw: leather armour and spears held, archer and swordsman kits
	// within reach (their goods held one each).
	script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view.goods[GOOD_BOW], view.goods[GOOD_TUNIC], view.goods[GOOD_SWORD], view.goods[GOOD_IRON_ARMOUR] = 1, 1, 1, 1
	view.goods[GOOD_SPEAR], view.goods[GOOD_LEATHER_ARMOUR] = SCRIPT_KIT_BUFFER, SCRIPT_KIT_BUFFER
	// Kits in stock count only with a barracks that has its carrier.
	barracks := Player_House_View{workplace = 9, house = 9, name = "barracks_house", kind = .Barracks, places = 5}
	append(&view.houses, barracks)
	testing.expect(t, !ai_kit_stocked(&view, .Spearman_1))
	view.houses[len(view.houses) - 1].workers = 1
	testing.expect(t, ai_kit_stocked(&view, .Spearman_1))
	soldier := Player_Settler_View{settler = 1, class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true}
	append(&view.settlers, soldier)
	ai_pick_kit(a, &view)
	testing.expect(t, !a.kit.chosen)
	testing.expect_value(t, a.kit.why[.Spearman_1].fail, Kit_Reach_Fail.No_Workers)
	// A civilian man: kits are drawn, never the spearman's in stock.
	view.settlers[0].class = .Man
	for _ in 0 ..< 40 {
		a.kit.chosen = false
		ai_pick_kit(a, &view)
		testing.expect(t, a.kit.chosen && a.kit.target != .Spearman_1)
	}
	// The others out of reach: the spearman, and nothing is pursued for him.
	view.goods[GOOD_BOW], view.goods[GOOD_SWORD] = 0, 0
	a.kit.chosen = false
	view.seconds = 100
	orders := script_think(a, &view)
	testing.expect(t, a.kit.chosen && a.kit.target == .Spearman_1)
	testing.expect_value(t, a.kit.step, Kit_Step.Stocked)
	testing.expect_value(t, len(orders), 0)
}

// A kit is set aside after SCRIPT_KIT_STUCK without moving on. The spearman's
// kit, spears held, leather armour from a staffed leather workshop, a pass
// every 5 s for twice SCRIPT_KIT_STUCK:
// - the workshop holds pelts: it works them, the kit moves on;
// - its pelts are in the stores only, or it takes only food: it holds
//   nothing to work, the kit stalls;
// - no pelts anywhere, a staffed huntsman (no goods in): stalls;
// - the same, leather armour rising: moves on;
// - the same, one leather armour carried off and set down again over and
//   over: no more than before, stalls;
// - the same, but the rule off (food short) for 400 s: that time is no stall;
// - the leather workshop unstaffed and a tanner free: the order moves it on.
@(test)
script_sets_a_stalled_kit_aside :: proc(t: ^testing.T) {
	Case :: enum { Workshop, Inputs_In_Store, Food_Only, Gatherer, Kit_Rising, Carried, Paused, Order }
	run :: proc(c: Case) -> (stalls: int, orders: int) {
		JOB_TANNER :: 70
		script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		view.goods[GOOD_SPEAR] = 50
		coat := Player_House_View{workplace = 0, house = 1, name = "coatcutter_house", kind = .Workshop, places = 1, workers = 1}
		coat.stock.outgoing, coat.stock.incoming = {GOOD_LEATHER_ARMOUR}, {GOOD_PELT}
		job_set_insert(&coat.jobs, JOB_TANNER)
		#partial switch c {
		case .Workshop:
			coat.stock.tenths[GOOD_PELT] = 20
			view.goods[GOOD_PELT] = 2
		case .Inputs_In_Store:
			view.goods[GOOD_PELT] = 2
		case .Food_Only:
			coat.stock.incoming = {GOOD_FOOD}
			coat.stock.tenths[GOOD_FOOD] = 20
		case .Order:
			coat.workers = 0
		case:
			hunter := Player_House_View{workplace = 1, house = 2, name = "hunter_tent", kind = .Workshop, places = 1, workers = 1}
			hunter.stock.outgoing = {GOOD_PELT, GOOD_FOOD}
			append(&view.houses, hunter)
		}
		append(&view.houses, coat)
		a.kit.target, a.kit.chosen = .Spearman_1, true
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		for seconds := 5.0; seconds <= 2 * SCRIPT_KIT_STUCK; seconds += 5 {
			if c == .Paused && seconds > 100 && seconds < 500 { continue }
			view.seconds = seconds
			if c == .Kit_Rising { view.goods[GOOD_LEATHER_ARMOUR] = int(seconds) / 100 }
			if c == .Carried { view.goods[GOOD_LEATHER_ARMOUR] = int(seconds) / 5 % 2 }
			if c == .Order && seconds == 200 {
				// A tanner comes free at 200 s: sent, so no stall at 305 s.
				man := Player_Settler_View{settler = 1, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
				job_set_insert(&man.trades, JOB_TANNER)
				append(&view.settlers, man)
			}
			orders += len(script_think(a, &view))
			if a.kit.stalls > 0 || (c == .Order && seconds >= 450) { break }
		}
		return a.kit.stalls, orders
	}
	stalls, orders: int
	for c in ([]Case{.Workshop, .Kit_Rising, .Paused}) {
		stalls, _ = run(c)
		testing.expectf(t, stalls == 0, "%v: %d stalls", c, stalls)
	}
	for c in ([]Case{.Inputs_In_Store, .Food_Only, .Gatherer, .Carried}) {
		stalls, _ = run(c)
		testing.expectf(t, stalls == 1, "%v: %d stalls", c, stalls)
	}
	stalls, orders = run(.Order)
	testing.expect(t, orders > 0)
	testing.expect_value(t, stalls, 0)
}

// pursue-kit's steps toward the spearman's kit (spears held): the leather
// workshop gets a man; while it is locked, the shoemaker's workshop whose
// master unlocks it gets one; a staffed leather workshop without pelts gets
// a huntsman; one the window offers but he cannot pay for gets a woodcutter
// for its wood, to the woodcutter's full crew.
@(test)
script_pursue_kit_works_back_along_the_chain :: proc(t: ^testing.T) {
	JOB_TANNER :: 70
	JOB_SHOEMAKER :: 65
	JOB_SHOEMAKER_MASTER :: 26
	JOB_HUNTER :: 56
	JOB_WOODCUTTER :: 50
	GOOD_SHOES_FOR_TEST :: GOOD_FURNITURE
	Case :: enum { Staff, Locked, Input, Material, Taken }
	step :: proc(c: Case) -> (house: string, kit_step: Kit_Step, sent_to: int) {
		script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		view.goods[GOOD_SPEAR] = 5
		barracks := Player_House_View{workplace = 0, house = 1, name = "barracks_house", kind = .Barracks, places = 5, x = 30}
		append(&view.houses, barracks)
		man := Player_Settler_View{settler = 1, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
		switch c {
		case .Staff, .Input:
			coat := Player_House_View{workplace = 1, house = 2, name = "coatcutter_house", kind = .Workshop, places = 1, x = 10}
			coat.stock.outgoing, coat.stock.incoming = {GOOD_LEATHER_ARMOUR}, {GOOD_PELT}
			job_set_insert(&coat.jobs, JOB_TANNER)
			job_set_insert(&man.trades, JOB_TANNER)
			if c == .Input {
				coat.workers = 1
				hunter := Player_House_View{workplace = 2, house = 3, name = "hunter_tent", kind = .Workshop, places = 3, x = 20}
				hunter.stock.outgoing = {GOOD_PELT, GOOD_FOOD}
				job_set_insert(&hunter.jobs, JOB_HUNTER)
				append(&view.houses, hunter)
				job_set_insert(&man.trades, JOB_HUNTER)
			}
			append(&view.houses, coat)
		case .Locked:
			append(&view.unlocks, Player_Unlock{job = JOB_SHOEMAKER_MASTER, house = "coatcutter_house", outgoing = {GOOD_LEATHER_ARMOUR}, incoming = {GOOD_PELT}})
			shoes := Player_House_View{workplace = 1, house = 4, name = "shoemaker_house", kind = .Workshop, places = 1, x = 10}
			job_set_insert(&shoes.jobs, JOB_SHOEMAKER)
			job_set_insert(&shoes.jobs, JOB_SHOEMAKER_MASTER)
			append(&view.houses, shoes)
			job_set_insert(&man.trades, JOB_SHOEMAKER)
		case .Taken:
			// Only the shoemaker master, at his last, may tan.
			coat := Player_House_View{workplace = 1, house = 2, name = "coatcutter_house", kind = .Workshop, places = 1, x = 10}
			coat.stock.outgoing = {GOOD_LEATHER_ARMOUR}
			job_set_insert(&coat.jobs, JOB_TANNER)
			shoes := Player_House_View{workplace = 2, house = 4, name = "shoemaker_house", kind = .Workshop, places = 1, workers = 1, x = 20}
			shoes.stock.outgoing = {GOOD_SHOES_FOR_TEST}
			job_set_insert(&shoes.jobs, JOB_SHOEMAKER_MASTER)
			append(&view.houses, coat, shoes)
			man.workplace, man.slot, man.job = 2, .Worker, JOB_SHOEMAKER_MASTER
			job_set_insert(&man.trades, JOB_TANNER)
		case .Material:
			row := Player_Menu_House{house = 2, name = "coatcutter_house", kind = .Workshop, outgoing = {GOOD_LEATHER_ARMOUR}}
			row.needed = {3, 0, 0, 0, 0}
			job_set_insert(&row.jobs, JOB_TANNER)
			append(&view.menu, row)
			wood := Player_House_View{workplace = 1, house = 5, name = "woodworker_tent", kind = .Workshop, places = 3, workers = 1, x = 10}
			wood.stock.outgoing = {GOOD_WOOD}
			job_set_insert(&wood.jobs, JOB_WOODCUTTER)
			append(&view.houses, wood)
			job_set_insert(&man.trades, JOB_WOODCUTTER)
		}
		append(&view.settlers, man)
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		// The spearman decided on (the pursuit, not the draw, is tested: some
		// cases have no pelts made anywhere, out of reach for the draw).
		a.kit.target, a.kit.chosen = .Spearman_1, true
		sent_to = -1
		for order in script_think(a, &view) {
			if o, ok := order.(Command_Assign_Workplace); ok && o.settler == 1 { sent_to = o.workplace }
		}
		// The spearman's kit: spears are held, nothing else is near.
		if a.kit.target != .Spearman_1 { return "wrong kit", .None, -1 }
		return a.kit.house, a.kit.step, sent_to
	}
	house, kit_step, sent := step(.Staff)
	testing.expect_value(t, house, "coatcutter_house")
	testing.expect_value(t, kit_step, Kit_Step.Staff)
	testing.expect_value(t, sent, 1)
	house, kit_step, sent = step(.Locked)
	testing.expect_value(t, house, "shoemaker_house")
	testing.expect_value(t, kit_step, Kit_Step.Staff)
	testing.expect_value(t, sent, 1)
	house, kit_step, sent = step(.Input)
	testing.expect_value(t, house, "hunter_tent")
	testing.expect_value(t, kit_step, Kit_Step.Staff)
	testing.expect_value(t, sent, 2)
	house, kit_step, sent = step(.Material)
	testing.expect_value(t, house, "woodworker_tent")
	testing.expect_value(t, kit_step, Kit_Step.Staff)
	testing.expect_value(t, sent, 1)
	house, kit_step, sent = step(.Taken)
	testing.expect_value(t, house, "coatcutter_house")
	testing.expect_value(t, kit_step, Kit_Step.Staff)
	testing.expect_value(t, sent, 1)
}

// Shoes are no kit: once the leather workshop is unlocked the shoemaker's
// workshop is kept no longer, and while the staffed leather workshop has no
// pelts the shoemaker gives up his worker so the pelts go to the armour.
@(test)
script_pursue_kit_leaves_shoes_to_the_kit :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (pursue-kit))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	view.goods[GOOD_SPEAR] = 5
	coat := Player_House_View{workplace = 0, house = 2, name = "coatcutter_house", kind = .Workshop, places = 1, workers = 1, x = 10}
	coat.stock.outgoing, coat.stock.incoming = {GOOD_LEATHER_ARMOUR}, {GOOD_PELT}
	shoes := Player_House_View{workplace = 1, house = 4, name = "shoemaker_house", kind = .Workshop, places = 1, workers = 1, x = 20}
	shoes.stock.outgoing, shoes.stock.incoming = {GOOD_FURNITURE}, {GOOD_PELT}
	append(&view.houses, coat, shoes)
	append(&view.settlers, Player_Settler_View{settler = 1, job = 26, workplace = 1, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true})
	append(&view.settlers, Player_Settler_View{settler = 2, job = 70, workplace = 0, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true})
	// The shoemaker's workshop was kept while it was the way to the leather workshop.
	append(&a.kept, Script_Kept{name = "shoemaker_house", rule = SCRIPT_KIT_RULE, want = 1})
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view.seconds = 100
	a.kit.target, a.kit.chosen = .Spearman_1, true
	detached := -1
	for order in script_think(a, &view) {
		if o, ok := order.(Command_Detach_Workplace); ok { detached = o.settler }
	}
	testing.expect_value(t, detached, 1)
	testing.expect_value(t, a.kit.step, Kit_Step.Freed)
	testing.expect_value(t, a.kit.house, "shoemaker_house")
	// Freeing a man outside the chain is no step toward the kit: the stall
	// clock does not move.
	testing.expect_value(t, a.kit.moved_at, 0.0)
	testing.expect(t, !ai_kept(a, &view.houses[1]))
	// While the leather workshop is still locked, the shoemaker's workshop
	// stays kept: its master unlocks it.
	append(&view.unlocks, Player_Unlock{job = 26, house = "coatcutter_house", outgoing = {GOOD_LEATHER_ARMOUR}, incoming = {GOOD_PELT}})
	job_set_insert(&view.houses[1].jobs, 26)
	ordered_remove(&view.houses, 0)
	view.houses[0].workplace = 0
	view.settlers[0].workplace = 0
	append(&a.kept, Script_Kept{name = "shoemaker_house", rule = SCRIPT_KIT_RULE, want = 1})
	view.seconds = 200
	script_think(a, &view)
	testing.expect(t, ai_kept(a, &view.houses[0]))
}

// arm-recruits arms a recruit with the warrior decided on when the barracks
// holds his kit, and the next warrior is decided afresh.
@(test)
script_arms_the_warrior_decided_on :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (true) => (arm-recruits))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	barracks := Player_House_View{workplace = 0, house = 1, name = "barracks_house", kind = .Barracks, places = 5, workers = 1}
	barracks.stock.tenths[GOOD_SPEAR], barracks.stock.tenths[GOOD_LEATHER_ARMOUR] = 10, 10
	barracks.stock.tenths[GOOD_SWORD], barracks.stock.tenths[GOOD_IRON_ARMOUR] = 10, 10
	append(&view.houses, barracks)
	append(&view.settlers, Player_Settler_View{settler = 1, workplace = -1, home = -1, partner = -1, in_house = 0, adult = true})
	a.kit.target, a.kit.chosen = .Spearman_1, true
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view.seconds = 100
	option := -1
	for order in script_think(a, &view) {
		if o, ok := order.(Command_Barracks); ok && o.settler == 1 { option = o.option }
	}
	testing.expect_value(t, option, int(Barracks_Option.Spearman_1))
	testing.expect(t, !a.kit.chosen)
}

// arm-recruits' recruits: an idle tradesman goes when no civilian is free,
// unless a house of his trade has room or is being built, or he is a builder;
// a man hungry or tired, or on his way to eat, is not sent; a recruit on his
// way is not free and no second one is sent; a recruit inside a barracks with
// no full kit leaves.
@(test)
script_recruits_idle_tradesmen_one_at_a_time :: proc(t: ^testing.T) {
	Case :: enum { Idle_Hunter, Hunter_Wanted, Hunter_Site, Builder, Hungry, Tired, Eating, Fed, Walking, Inside_No_Kit }
	run :: proc(c: Case) -> (recruited, left: bool) {
		JOB_HUNTER_TRAINEE :: 56
		script, _, _ := script_parse("(defrule (true) => (arm-recruits))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		barracks := Player_House_View{workplace = 0, house = 1, name = "barracks_house", kind = .Barracks, places = 5, workers = 1}
		if c != .Inside_No_Kit { barracks.stock.tenths[GOOD_SPEAR], barracks.stock.tenths[GOOD_LEATHER_ARMOUR] = 10, 10 }
		append(&view.houses, barracks)
		if c == .Hunter_Wanted {
			tent := Player_House_View{workplace = 1, house = 2, name = "hunter_tent", kind = .Workshop, places = 3, workers = 1, x = 10}
			job_set_insert(&tent.jobs, JOB_HUNTER_TRAINEE)
			append(&view.houses, tent)
		}
		if c == .Hunter_Site {
			row := Player_Menu_House{house = 2, name = "hunter_tent", kind = .Workshop, outgoing = {GOOD_PELT}}
			job_set_insert(&row.jobs, JOB_HUNTER_TRAINEE)
			append(&view.menu, row)
			append(&view.sites, Player_Site_View{workplace = 1, house = 2, name = "hunter_tent", x = 10})
		}
		man := Player_Settler_View{settler = 1, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
		hunter := man
		hunter.job = c == .Walking ? CIVILIAN_JOB : c == .Builder ? JOB_BUILDER_TRAINEE : JOB_HUNTER_TRAINEE
		#partial switch c {
		case .Hungry, .Tired, .Fed:
			hunter.tracked = true
			hunter.needs[.Food] = c == .Hungry ? SCRIPT_RECRUIT_FIT - 1 : 100
			hunter.needs[.Sleep] = c == .Tired ? SCRIPT_RECRUIT_FIT - 1 : SCRIPT_RECRUIT_FIT
		case .Eating:
			hunter.errand = .Eat
		}
		append(&view.settlers, hunter)
		if c == .Walking {
			walker := man
			walker.settler, walker.errand = 2, .Barracks
			append(&view.settlers, walker)
		}
		if c == .Inside_No_Kit {
			inside := man
			inside.settler, inside.errand, inside.in_house = 3, .Barracks, 0
			append(&view.settlers, inside)
		}
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		for order in script_think(a, &view) {
			if o, ok := order.(Command_Assign_Workplace); ok && o.workplace == 0 { recruited = true }
			if o, ok := order.(Command_Barracks); ok && o.settler == 3 && o.option == int(Barracks_Option.Leave) { left = true }
		}
		return
	}
	r, _ := run(.Idle_Hunter)
	testing.expect(t, r)
	r, _ = run(.Hunter_Wanted)
	testing.expect(t, !r)
	r, _ = run(.Hunter_Site)
	testing.expect(t, !r)
	r, _ = run(.Builder)
	testing.expect(t, !r)
	r, _ = run(.Hungry)
	testing.expect(t, !r)
	r, _ = run(.Tired)
	testing.expect(t, !r)
	r, _ = run(.Eating)
	testing.expect(t, !r)
	r, _ = run(.Fed)
	testing.expect(t, r)
	r, _ = run(.Walking)
	testing.expect(t, !r)
	_, l := run(.Inside_No_Kit)
	testing.expect(t, l)
	walker := Player_Settler_View{settler = 2, workplace = -1, takes_workplace = true, errand = .Barracks}
	testing.expect(t, !ai_free(&walker))
}

// staff-empty-food: an empty food house gets the free man with its trade;
// with none, the worker of a workshop that makes no food and no building
// material.
@(test)
script_staff_empty_food_sends_a_free_man_else_takes_a_worker :: proc(t: ^testing.T) {
	sent :: proc(free_man: bool) -> (settler: int) {
		script, _, _ := script_parse("(defrule (true) => (staff-empty-food))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		berries := Player_House_View{workplace = 0, house = 1, name = "berrycollector_house", kind = .Workshop, places = 1, x = 5}
		berries.stock.outgoing = {GOOD_FOOD}
		job_set_insert(&berries.jobs, 23)
		shoes := Player_House_View{workplace = 1, house = 2, name = "cabinetmaker_house", kind = .Workshop, places = 1, workers = 1, x = 10}
		shoes.stock.outgoing = {GOOD_FURNITURE}
		append(&view.houses, berries, shoes)
		worker := Player_Settler_View{settler = 1, job = 30, workplace = 1, slot = .Worker, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
		job_set_insert(&worker.trades, 23)
		append(&view.settlers, worker)
		if free_man {
			man := Player_Settler_View{settler = 2, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, takes_workplace = true}
			job_set_insert(&man.trades, 23)
			append(&view.settlers, man)
		}
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Assign_Workplace); ok && c.workplace == 0 { return c.settler }
		}
		return -1
	}
	testing.expect_value(t, sent(true), 2)
	testing.expect_value(t, sent(false), 1)
}

// A rank-I archer goes to the barracks that holds two gold, is promoted and
// sent out; a rank-III archer goes into the tower with room.
@(test)
script_promotes_in_the_barracks_and_stations_archers_in_towers :: proc(t: ^testing.T) {
	script, _, _ := script_parse("(defrule (food-short) => (feed))")
	ai := computer_player_from_script(0, 1, script)
	defer destroy_computer_player(&ai)
	a := (^Script_Ai)(ai.memory)
	view: Player_View
	defer destroy_player_view(&view)
	tower := Player_House_View{workplace = 0, house = 1, name = "tower_house", kind = .Other, places = 2, stations = true, x = 10}
	barracks := Player_House_View{workplace = 1, house = 2, name = "barracks_house", kind = .Barracks, places = 5, x = 20}
	for job in 79 ..= 81 { job_set_insert(&tower.jobs, job) }
	// A nearer defended store lists only carriers: no archer is sent there.
	store := Player_House_View{workplace = 2, house = 3, name = "maya_stock", kind = .Storage, places = 3, stations = true, x = 2}
	job_set_insert(&store.jobs, 60)
	barracks.stock.tenths[GOOD_GOLD] = 20
	append(&view.houses, tower, barracks, store)
	soldier := Player_Settler_View{class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, beer = SCRIPT_BEER_BELOW}
	for &need in soldier.needs { need = 100 }
	rookie, veteran := soldier, soldier
	rookie.settler, rookie.job = 1, 79
	veteran.settler, veteran.job = 2, 81
	append(&view.settlers, rookie, veteran)
	a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
	view.seconds = 100
	orders := script_think(a, &view)
	sent := map[int]int{}
	defer delete(sent)
	for order in orders {
		if c, ok := order.(Command_Assign_Workplace); ok { sent[c.settler] = c.workplace }
	}
	testing.expect_value(t, sent[1], 1)
	testing.expect_value(t, sent[2], 0)
	testing.expect_value(t, a.stationed, 1)
	// Inside the barracks the rookie becomes Archer II and leaves.
	view.settlers[0].inside, view.settlers[0].in_house, view.settlers[0].errand = true, 1, .Barracks
	view.settlers[1].workplace = 0
	view.seconds = 101
	orders = script_think(a, &view)
	options: [dynamic]Barracks_Option
	defer delete(options)
	for order in orders {
		if c, ok := order.(Command_Barracks); ok && c.settler == 1 { append(&options, Barracks_Option(c.option)) }
	}
	testing.expect_value(t, len(options), 2)
	if len(options) == 2 {
		testing.expect_value(t, options[0], Barracks_Option.Archer_2)
		testing.expect_value(t, options[1], Barracks_Option.Leave)
	}
	testing.expect_value(t, a.promoted, 1)
}

// A barracks sends for as many soldiers as its gold raises a rank: a free
// rank-I spearman at 40 % food (fed enough for the walk, under the kit
// fitness) first, then a rank-I archer stationed in a tower; never a rank-III
// one. With gold for one rank, only the free one goes.
@(test)
script_promotes_as_many_as_the_gold_covers_stationed_archers_too :: proc(t: ^testing.T) {
	sent_for :: proc(gold: int) -> (sent: map[int]int) {
		script, _, _ := script_parse("(defrule (food-short) => (feed))")
		ai := computer_player_from_script(0, 1, script)
		defer destroy_computer_player(&ai)
		a := (^Script_Ai)(ai.memory)
		view: Player_View
		defer destroy_player_view(&view)
		tower := Player_House_View{workplace = 0, house = 1, name = "tower_house", kind = .Other, places = 2, workers = 1, stations = true, x = 10}
		for job in 79 ..= 81 { job_set_insert(&tower.jobs, job) }
		barracks := Player_House_View{workplace = 1, house = 2, name = "barracks_house", kind = .Barracks, places = 5, workers = 1, x = 20}
		barracks.stock.tenths[GOOD_GOLD] = 10 * gold
		append(&view.houses, tower, barracks)
		soldier := Player_Settler_View{class = .Soldier, workplace = -1, home = -1, partner = -1, in_house = -1, adult = true, beer = SCRIPT_BEER_BELOW}
		for &need in soldier.needs { need = 100 }
		spearman, archer, veteran := soldier, soldier, soldier
		spearman.settler, spearman.job, spearman.x = 1, 85, 30
		spearman.needs[.Food] = 40
		archer.settler, archer.job, archer.x = 2, 79, 10
		archer.workplace, archer.inside, archer.in_house = 0, true, 0
		veteran.settler, veteran.job, veteran.x = 3, 87, 21
		append(&view.settlers, spearman, archer, veteran)
		a.next_staff, a.next_homes, a.next_ground = 1e9, 1e9, 1e9
		view.seconds = 100
		for order in script_think(a, &view) {
			if c, ok := order.(Command_Assign_Workplace); ok { sent[c.settler] = c.workplace }
		}
		return
	}
	sent := sent_for(4)
	testing.expect_value(t, len(sent), 2)
	testing.expect_value(t, sent[1], 1)
	testing.expect_value(t, sent[2], 1)
	delete(sent)
	sent = sent_for(2)
	testing.expect_value(t, len(sent), 1)
	testing.expect_value(t, sent[1], 1)
	delete(sent)
}
