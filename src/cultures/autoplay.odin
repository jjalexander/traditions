package cultures

import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"
import rl "vendor:raylib"

// The autoplay harness (docs/AI.md): `--autoplay <map> --minutes N [--seed S]
// [--ai noop|refuse|brain0|brain1] [--out file.csv] [--expect file.csv]
// [--expect-hash H]`. It loads the map as the game does (a hidden window,
// since the mission's tables come with its sprites), gives every faction that
// has people to a computer player, runs the simulation as fast as it goes
// without drawing, and writes per player per game minute metrics
// (autoplay_metrics.odin) to the CSV and a summary with a score line to stdout.
//
// No player is the human (Viewer.no_local_player): every faction starts with
// the same attitudes and no player gets notices.
//
// Determinism: the simulation's own random numbers are seeded from fixed
// constants and the settlers' sources, so a map always plays the same; the
// seed reaches only the computer players. The run's `csv_hash` covers every
// column but the two order counts, so a no-op run and a run whose orders were
// all refused hash the same; --expect and --expect-hash fail the run (exit 3)
// when the metrics differ from a reference.

Autoplay_Options :: struct {
	map_path:    string,
	minutes:     int,
	seed:        u32,
	out:         string,
	// The computer player every faction gets (computer_player_make).
	ai:          string,
	// A reference CSV: the run's rows must equal its first rows, the order
	// counts aside.
	expect:      string,
	// A reference csv_hash for a run of the same length.
	expect_hash: u64,
	has_hash:    bool,
}

AUTOPLAY_STEPS_PER_MINUTE :: 60 * 60

Autoplay_Summary :: struct {
	metrics: [MAX_JOB_PLAYERS]Player_Metrics,
	present: [MAX_JOB_PLAYERS]bool,
	score:   int,
	minutes: int,
	seconds: f64,
}

// computer_player_make makes the named computer player: noop (the baseline),
// refuse (only refused orders) or brain0 (computer_brain.odin).
computer_player_make :: proc(name: string, player: int, seed: u32) -> (Computer_Player, bool) {
	switch name {
	case "", "noop": return computer_player_noop(player, seed), true
	case "refuse": return computer_player_refuse(player, seed), true
	case "brain0": return computer_player_brain0(player, seed), true
	case "brain1": return computer_player_brain1(player, seed), true
	case "brain2": return computer_player_brain2(player, seed), true
	case "brain3": return computer_player_brain3(player, seed), true
	case "brain4": return computer_player_brain4(player, seed), true
	case "script": return computer_player_script(player, seed)
	}
	// script:PATH plays another script file.
	if strings.has_prefix(name, "script:") { return computer_player_script(player, seed, name[len("script:"):]) }
	// brain4-s4 is brain v4 without S4 (docs/AI.md).
	if strings.has_prefix(name, "brain4-") {
		off: bit_set[Brain4_Rule]
		for part in strings.split(name[len("brain4-"):], "-", context.temp_allocator) {
			found := false
			for rule in Brain4_Rule {
				if strings.equal_fold(part, fmt.tprint(rule)) { off += {rule}; found = true }
			}
			if !found { return {}, false }
		}
		return computer_player_brain4(player, seed, off), true
	}
	// Ablation runs: brain3-w1-p1 is brain v3 without W1 and P1 (docs/AI.md).
	if strings.has_prefix(name, "brain3-") {
		off: bit_set[Brain3_Rule]
		for part in strings.split(name[len("brain3-"):], "-", context.temp_allocator) {
			found := false
			for rule in Brain3_Rule {
				if strings.equal_fold(part, fmt.tprint(rule)) { off += {rule}; found = true }
			}
			if !found { return {}, false }
		}
		return computer_player_brain3(player, seed, off), true
	}
	return {}, false
}

@(private = "file")
autoplay_apply :: proc(user: rawptr, player: int, command: Player_Command) -> (bool, Command_Refusal) {
	return viewer_player_command((^Viewer)(user), player, command)
}

// run_autoplay runs the harness; false when the map could not be played or
// the metrics differ from the expected ones.
run_autoplay :: proc(installation: ^Installation, options: Autoplay_Options) -> (ok: bool, mismatch: bool) {
	if _, known := computer_player_make(options.ai, 0, 0); !known {
		fmt.eprintfln("AUTOPLAY unknown computer player %q (noop, refuse, brain0, brain1, brain2, brain3, brain4)", options.ai)
		return false, false
	}
	rl.SetTraceLogLevel(.WARNING)
	rl.SetConfigFlags({.WINDOW_HIDDEN})
	rl.InitWindow(640, 480, "Traditions - autoplay")
	defer rl.CloseWindow()
	if !rl.IsWindowReady() {
		fmt.eprintln("AUTOPLAY could not open the (hidden) window")
		return false, false
	}
	viewer := Viewer{mode = .Game, maps = make([dynamic]string), selected_creature = -1, selected_house = -1, no_local_player = true}
	defer delete(viewer.maps)
	defer delete(viewer.moves)
	defer if viewer.map_loaded { destroy_map_view(&viewer.map_view) }
	defer destroy_viewer_jobs(&viewer)
	defer {
		delete(viewer.game_map)
		delete(viewer.game_notice)
	}
	defer destroy_render_assets(&viewer.assets)
	assets, asset_error := load_render_assets(installation)
	viewer.assets = assets
	if asset_error != .None {
		fmt.eprintfln("AUTOPLAY could not load the game's assets: %v", asset_error)
		return false, false
	}
	viewer.map_index = viewer_load_map_index(&viewer)
	if !viewer_start_map(&viewer, options.map_path) {
		fmt.eprintfln("AUTOPLAY map %s is not installed", options.map_path)
		return false, false
	}
	load_start := time.tick_now()
	viewer_finish_loading(&viewer)
	jobs := &viewer.jobs
	if !jobs.active || !jobs.economy.active {
		fmt.eprintfln("AUTOPLAY %s has no running economy (people and houses)", options.map_path)
		return false, false
	}
	session := &jobs.session
	economy := &jobs.economy.economy
	fmt.printfln("AUTOPLAY map=%s loaded in %.1f s, %d settlers, %d houses", viewer.game_map, time.duration_seconds(time.tick_since(load_start)), len(session.settlers), len(session.workplaces))

	// Every player with people gets a computer player.
	summary: Autoplay_Summary
	players: [MAX_JOB_PLAYERS]Computer_Player
	present := [MAX_JOB_PLAYERS]bool{}
	for settler in session.settlers {
		if settler.player >= 0 && settler.player < MAX_JOB_PLAYERS { present[settler.player] = true }
	}
	view: Player_View
	defer destroy_player_view(&view)
	combat_state := jobs.combat.active ? &jobs.combat.state : nil
	combat_rules := jobs.combat.active ? &jobs.combat.config.rules : nil
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		players[p], _ = computer_player_make(options.ai, p, options.seed)
		settlers, houses := 0, 0
		for s in session.settlers { if s.player == p { settlers += 1 } }
		for w in session.workplaces { if w.player == p { houses += 1 } }
		fmt.printfln("AUTOPLAY faction player=%d tribe=%d (%s) settlers=%d houses=%d ai=%s", p, session.tribes[p].tribe, tribe_display_name(session.tribes[p].tribe), settlers, houses, players[p].name)
		player_view_build(&view, p, session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
		autoplay_print_inventory(&view, &session.book)
	}
	defer for &ai in players { if ai.think != nil { destroy_computer_player(&ai) } }
	autoplay_print_start(&viewer, present)

	csv := strings.builder_make()
	defer strings.builder_destroy(&csv)
	// The same rows with the order counts at 0, for the hash.
	hashed := strings.builder_make()
	defer strings.builder_destroy(&hashed)
	player_metrics_csv_header(&csv)
	player_metrics_csv_header(&hashed)
	write_rows :: proc(csv, hashed: ^strings.Builder, minute: int, session: ^Job_Session, economy: ^Economy, present: [MAX_JOB_PLAYERS]bool, players: []Computer_Player, summary: ^Autoplay_Summary) {
		summary.score = 0
		for p in 0 ..< MAX_JOB_PLAYERS {
			if !present[p] { continue }
			m := player_metrics(session, economy, p)
			player_metrics_csv_row(hashed, minute, m)
			m.commands_ok, m.commands_refused = players[p].commands_ok, players[p].commands_refused
			player_metrics_csv_row(csv, minute, m)
			summary.metrics[p], summary.present[p] = m, true
			summary.score += player_metrics_score(m)
		}
		summary.minutes = minute
	}
	write_rows(&csv, &hashed, 0, session, economy, present, players[:], &summary)

	think_steps := int(COMPUTER_THINK_SECONDS * 60)
	total_steps := options.minutes * AUTOPLAY_STEPS_PER_MINUTE
	run_start := time.tick_now()
	viewer.sim_running = true
	for step in 1 ..= total_steps {
		free_all(context.temp_allocator)
		viewer_sim_step(&viewer)
		if step % think_steps == 0 {
			for p in 0 ..< MAX_JOB_PLAYERS {
				if !present[p] { continue }
				player_view_build(&view, p, session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
				computer_player_turn(&players[p], &view, autoplay_apply, &viewer)
			}
		}
		if step % AUTOPLAY_STEPS_PER_MINUTE == 0 {
			write_rows(&csv, &hashed, step / AUTOPLAY_STEPS_PER_MINUTE, session, economy, present, players[:], &summary)
		}
	}
	summary.seconds = time.duration_seconds(time.tick_since(run_start))
	if options.out != "" {
		if os.write_entire_file(options.out, transmute([]u8)strings.to_string(csv)) != nil {
			fmt.eprintfln("AUTOPLAY could not write %s", options.out)
			return false, false
		}
	}
	autoplay_print_summary(viewer.game_map, options, &summary)
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		player_view_build(&view, p, session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
		autoplay_print_houses(&view, &players[p])
		autoplay_print_families(session, &view, p)
	}
	hash :=autoplay_csv_hash(strings.to_string(hashed))
	fmt.printfln("AUTOPLAY csv_hash=%016x (all columns but commands_ok and commands_refused)", hash)
	if options.has_hash && hash != options.expect_hash {
		fmt.eprintfln("AUTOPLAY MISMATCH csv_hash=%016x, expected %016x", hash, options.expect_hash)
		mismatch = true
	}
	if options.expect != "" {
		data, read_error := os.read_entire_file(options.expect, context.allocator)
		if read_error != nil {
			fmt.eprintfln("AUTOPLAY could not read %s", options.expect)
			return false, false
		}
		defer delete(data)
		same, line, got, want := autoplay_csv_matches(strings.to_string(csv), string(data))
		if same {
			fmt.printfln("AUTOPLAY expect %s: the %d rows match", options.expect, strings.count(strings.to_string(csv), "\n") - 1)
		} else {
			fmt.eprintfln("AUTOPLAY MISMATCH with %s at line %d:\n  got  %s\n  want %s", options.expect, line, got, want)
			mismatch = true
		}
	}
	return true, mismatch
}

// autoplay_csv_hash is FNV-1a 64 over the text.
autoplay_csv_hash :: proc(text: string) -> u64 {
	hash: u64 = 0xcbf29ce484222325
	for i in 0 ..< len(text) {
		hash ~= u64(text[i])
		hash *= 0x100000001b3
	}
	return hash
}

// autoplay_csv_matches compares a run's CSV with a reference: every line of the
// run must equal the reference's line, the commands_ok and commands_refused
// columns aside (the header names them), so a shorter run checks against a
// longer reference. It returns the first differing line (1-based) and both
// texts.
autoplay_csv_matches :: proc(got, want: string) -> (same: bool, line: int, got_line, want_line: string) {
	got_lines := strings.split_lines(strings.trim_right(got, "\n"), context.temp_allocator)
	want_lines := strings.split_lines(strings.trim_right(want, "\r\n"), context.temp_allocator)
	if len(got_lines) == 0 || len(want_lines) == 0 { return false, 1, "", "" }
	skip := make([dynamic]bool, context.temp_allocator)
	for name in strings.split(strings.trim_right(want_lines[0], "\r"), ",", context.temp_allocator) {
		append(&skip, name == "commands_ok" || name == "commands_refused")
	}
	strip :: proc(text: string, skip: []bool) -> string {
		b := strings.builder_make(context.temp_allocator)
		first := true
		for field, column in strings.split(strings.trim_right(text, "\r"), ",", context.temp_allocator) {
			if column < len(skip) && skip[column] { continue }
			if !first { strings.write_byte(&b, ',') }
			strings.write_string(&b, field)
			first = false
		}
		return strings.to_string(b)
	}
	for text, i in got_lines {
		if i >= len(want_lines) { return false, i + 1, text, "" }
		if strip(text, skip[:]) != strip(want_lines[i], skip[:]) { return false, i + 1, text, strings.trim_right(want_lines[i], "\r") }
	}
	return true, 0, "", ""
}

// autoplay_print_inventory prints what a faction starts with, read from its
// Player_View (job names from the book): houses by the house window's kind,
// with food producers (a workshop whose output is food) apart, each house by
// name, men, women, children and soldiers, the homeless (grown people without
// a home), and the trades.
autoplay_print_inventory :: proc(view: ^Player_View, book: ^Job_Book) {
	kinds: [Player_House_Kind]int
	food := 0
	names := make(map[string]int, context.temp_allocator)
	order := make([dynamic]string, context.temp_allocator)
	for &h in view.houses {
		kinds[h.kind] += 1
		if h.kind == .Workshop && GOOD_FOOD in h.stock.outgoing { food += 1 }
		if h.name not_in names { append(&order, h.name) }
		names[h.name] += 1
	}
	fmt.printfln("AUTOPLAY   houses: dwellings=%d workshops=%d (food=%d) stores=%d schools=%d barracks=%d other=%d", kinds[.Dwelling], kinds[.Workshop], food, kinds[.Storage], kinds[.School], kinds[.Barracks], kinds[.Other])
	b := strings.builder_make(context.temp_allocator)
	for name in order { fmt.sbprintf(&b, " %s:%d", name, names[name]) }
	fmt.printfln("AUTOPLAY   house list:%s", strings.to_string(b))
	men, women, children, soldiers, homeless, idle := 0, 0, 0, 0, 0, 0
	trades := make(map[int]int, context.temp_allocator)
	trade_order := make([dynamic]int, context.temp_allocator)
	for &s in view.settlers {
		switch s.class {
		case .Child: children += 1
		case .Soldier: soldiers += 1
		case .Woman: women += 1
		case .Man: men += 1
		}
		if s.class != .Child && !s.has_home { homeless += 1 }
		if s.takes_workplace && s.workplace < 0 { idle += 1 }
		if s.job not_in trades { append(&trade_order, s.job) }
		trades[s.job] += 1
	}
	fmt.printfln("AUTOPLAY   people: men=%d women=%d children=%d soldiers=%d homeless=%d idle_men=%d", men, women, children, soldiers, homeless, idle)
	b = strings.builder_make(context.temp_allocator)
	for job in trade_order {
		name := "?"
		if job_type, known := job_type_for(book, job); known { name = job_type.name }
		fmt.sbprintf(&b, " %s(%d):%d", name, job, trades[job])
	}
	fmt.printfln("AUTOPLAY   trades:%s", strings.to_string(b))
	// The build window's rows: name, kind, trades, food made, materials.
	b = strings.builder_make(context.temp_allocator)
	for &row in view.menu {
		fmt.sbprintf(&b, " %s[%v", row.name, row.kind)
		for job in 0 ..= MAX_JOB_NUMBER { if job_set_has(row.jobs, job) { fmt.sbprintf(&b, " j%d", job) } }
		if GOOD_FOOD in row.outgoing { fmt.sbprintf(&b, " food") }
		fmt.sbprintf(&b, " cost%v]", row.needed)
	}
	fmt.printfln("AUTOPLAY   build menu:%s", strings.to_string(b))
	b = strings.builder_make(context.temp_allocator)
	for count, good in view.goods { if count > 0 { fmt.sbprintf(&b, " %d:%d", good, count) } }
	fmt.printfln("AUTOPLAY   goods (good:count):%s", strings.to_string(b))
}

// autoplay_print_start prints the starting attitudes and who is hostile to
// whom, and the script's lines that make a player different: Tribe,
// SetDiplomacy, ForbidJob, ForbidHouse, AllowHouse, and how many
// AddHouseStock lines each player gets.
autoplay_print_start :: proc(viewer: ^Viewer, present: [MAX_JOB_PLAYERS]bool) {
	combat := &viewer.jobs.combat
	if combat.active {
		for a in 0 ..< MAX_JOB_PLAYERS {
			if !present[a] { continue }
			b := strings.builder_make(context.temp_allocator)
			for p in 0 ..< MAX_JOB_PLAYERS {
				if !present[p] { continue }
				fmt.sbprintf(&b, " %d:%d%s", p, combat.state.attitude[a][p], combat_hostile(&combat.state, &combat.config.rules, a, p) ? "(hostile)" : "")
			}
			fmt.printfln("AUTOPLAY attitude of %d toward:%s", a, strings.to_string(b))
		}
	}
	stock_lines: [MAX_JOB_PLAYERS]int
	session := &viewer.jobs.session
	in_startup := false
	for line in viewer.map_view.mission.cif.lines {
		if line.kind == 1 { in_startup = entry_name_equal(line.text, "StartUp"); continue }
		if line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count == 0 { continue }
		keyword := tokens[0]
		if in_startup && entry_name_equal(keyword, "AddHouseStock") && count == 5 {
			x, _ := mission_int(tokens[1])
			y, _ := mission_int(tokens[2])
			for place in session.workplaces {
				if place.x == x && place.y == y && place.player >= 0 && place.player < MAX_JOB_PLAYERS { stock_lines[place.player] += 1; break }
			}
			continue
		}
		for name in ([]string{"Tribe", "SetDiplomacy", "ForbidJob", "ForbidHouse", "AllowHouse", "SetPlayerKind", "AI_UnitLimit", "SetCreatureHome", "SetCreaturePartner"}) {
			if entry_name_equal(keyword, name) { fmt.printfln("AUTOPLAY script %s", line.text); break }
		}
	}
	b := strings.builder_make(context.temp_allocator)
	for p in 0 ..< MAX_JOB_PLAYERS { if present[p] { fmt.sbprintf(&b, " %d:%d", p, stock_lines[p]) } }
	fmt.printfln("AUTOPLAY script AddHouseStock lines per player:%s", strings.to_string(b))
	report := &session.report
	fmt.printfln("AUTOPLAY script family: homes=%d partners=%d unmatched=%d ambiguous=%d", report.homes, report.partners, report.family_unmatched, report.family_ambiguous)
}

// autoplay_print_houses prints a faction's houses at the end of the run (name,
// workers/places, carriers, food in stock) and, for brain v0, what it ordered.
autoplay_print_houses :: proc(view: ^Player_View, ai: ^Computer_Player) {
	b := strings.builder_make(context.temp_allocator)
	for &h in view.houses {
		fmt.sbprintf(&b, " %s:%d/%d", h.name, h.workers, h.places)
		if h.carriers > 0 { fmt.sbprintf(&b, "+c%d", h.carriers) }
		if food := stock_units(&h.stock, GOOD_FOOD); food > 0 { fmt.sbprintf(&b, "(food %d)", food) }
	}
	fmt.printfln("AUTOPLAY end houses %d:%s", view.player, strings.to_string(b))
	// Houses whose outline covers green land (the farmer's ground), farms
	// included, with their anchors.
	green := strings.builder_make(context.temp_allocator)
	for &h in view.houses {
		if player_view_footprint_green(view, h.house, h.x, h.y) { fmt.sbprintf(&green, " %s@%d,%d", h.name, h.x, h.y) }
	}
	fmt.printfln("AUTOPLAY end on green %d:%s", view.player, strings.to_string(green))
	places := strings.builder_make(context.temp_allocator)
	for &h in view.houses { fmt.sbprintf(&places, " %s@%d,%d", h.name, h.x, h.y) }
	fmt.printfln("AUTOPLAY end places %d:%s", view.player, strings.to_string(places))
	// The men left without work, with the rows of their Change Trade list.
	for &s in view.settlers {
		if !s.takes_workplace || (s.workplace >= 0 && s.slot != .Visitor) { continue }
		rows := strings.builder_make(context.temp_allocator)
		for job in 0 ..= MAX_JOB_NUMBER { if job_set_has(s.trades, job) { fmt.sbprintf(&rows, " %d", job) } }
		fmt.printfln("AUTOPLAY end idle %d: settler %d job %d studying=%v trades:%s", view.player, s.settler, s.job, s.studying, strings.to_string(rows))
	}
	if ai.name == "brain0" && ai.memory != nil {
		m := (^Brain0_Memory)(ai.memory)
		fmt.printfln("AUTOPLAY end brain0 %d: assigned=%d trade_changes=%d enrolled=%d bonus_spent=%d posts_set=%d", view.player, m.assigned, m.trade_changes, m.enrolled, m.bonus_spent, m.posts_set)
	}
	brain1_memory: ^Brain1_Memory
	if ai.name == "brain1" { brain1_memory = (^Brain1_Memory)(ai.memory) }
	brain2_memory: ^Brain2_Memory
	if ai.name == "brain2" { brain2_memory = (^Brain2_Memory)(ai.memory) }
	if ai.name == "script" && ai.memory != nil {
		sa := (^Script_Ai)(ai.memory)
		acted := strings.builder_make(context.temp_allocator)
		for kind in Script_Action_Kind {
			if sa.acted[kind] > 0 { fmt.sbprintf(&acted, " %v=%d", kind, sa.acted[kind]) }
		}
		women := strings.builder_make(context.temp_allocator)
		for &s in view.settlers {
			if !s.adult || !s.female { continue }
			pantry := -1
			if home := ai_house(view, s.home); home != nil { pantry = stock_units(&home.stock, GOOD_FOOD) }
			fmt.sbprintf(&women, " %d(home=%d partner=%v fertile=%v birth=%d pantry=%d seeks=%v)", s.settler, s.home, s.has_partner, s.fertile, s.birth_order, pantry, s.seeks_spouse)
			if husband := ai_settler(view, s.partner); s.has_partner && husband != nil {
				fmt.sbprintf(&women, "[husband %d job=%d work=%d slot=%v errand=%v inside=%v in=%d home=%d]", husband.settler, husband.job, husband.workplace, husband.slot, husband.errand, husband.inside, husband.in_house, husband.home)
			}
		}
		fmt.printfln("AUTOPLAY end women %d:%s", view.player, strings.to_string(women))
		sites := strings.builder_make(context.temp_allocator)
		for &s in view.sites { fmt.sbprintf(&sites, " %s(%d,%d builders=%d needed=%v delivered=%v)", s.name, s.x, s.y, s.builders, s.needed, s.delivered) }
		fmt.printfln("AUTOPLAY end sites %d:%s", view.player, strings.to_string(sites))
		// Each well: its product, stock and the ground water round it.
		wells := strings.builder_make(context.temp_allocator)
		if economy, houses := view.place_world.economy, view.place_world.houses; economy != nil && houses != nil {
			for &h in view.houses {
				if !house_is_well(houses, h.house) || h.workplace >= len(economy.stocks) { continue }
				stock := &economy.stocks[h.workplace]
				good := house_product(stock)
				units := good >= 0 ? stock_units(stock, good) : 0
				capacity := good >= 0 ? stock.capacity[good] : 0
				water := ground_ring_water(&economy.ground, h.x, h.y, economy.config.trades.well_rings)
				fmt.sbprintf(&wells, " %s(%d,%d good=%d %d/%d ground_water=%d)", h.name, h.x, h.y, good, units, capacity, water)
			}
			fmt.sbprintf(&wells, " drawn=%d", economy.counts.well_water)
		}
		fmt.printfln("AUTOPLAY end wells %d:%s", view.player, strings.to_string(wells))
		fmt.printfln("AUTOPLAY end script %d: fired=%d staffed=%d births=%d searches=%d homes=%d courted=%d rehoused=%d recruits=%d kitted=%d food_workers=%d acted:%s", view.player, sa.fired, sa.staffed, sa.births, sa.searches, sa.homes, sa.courted, sa.rehoused, sa.recruits, sa.kitted, ai_food_workers(sa, view), strings.to_string(acted))
	}
	brain3_memory: ^Brain3_Memory
	if ai.name == "brain3" { brain3_memory = (^Brain3_Memory)(ai.memory) }
	if ai.name == "brain4" && ai.memory != nil {
		m4 := (^Brain4_Memory)(ai.memory)
		brain3_memory = (^Brain3_Memory)(m4.inner.memory)
		fmt.printfln("AUTOPLAY end brain4 %d: fed_free=%d fed_moved=%d fed_assigned=%d food_workers=%d", view.player, m4.fed_free, m4.fed_moved, m4.fed_assigned, brain4_food_workers(brain3_memory, view))
	}
	if brain3_memory != nil {
		m3 := brain3_memory
		brain2_memory = (^Brain2_Memory)(m3.inner.memory)
		students, soldiers := 0, 0
		for &s in view.settlers {
			if s.studying { students += 1 }
			if s.class == .Soldier { soldiers += 1 }
		}
		menu_names := strings.builder_make(context.temp_allocator)
		for &row in view.menu { fmt.sbprintf(&menu_names, " %s", row.name) }
		mastered := strings.builder_make(context.temp_allocator)
		for job in 0 ..= MAX_JOB_NUMBER { if job_set_has(view.mastered, job) { fmt.sbprintf(&mastered, " %d", job) } }
		fmt.printfln("AUTOPLAY end brain3 %d: filled=%d released=%d pioneers=%d enrolled=%d studying=%d path_sites=%d workshop_sites=%d school_sites=%d barracks_sites=%d barracks_carriers=%d recruits=%d kitted=%d food_sites=%d dead_released=%d quarry_moves=%d far_sites=%d defend_orders=%d bread_sites=%d soldiers=%d unlocks_gained=%d idle_without_place=%d", view.player, m3.filled, m3.released, m3.pioneers, m3.enrolled, students, m3.path_sites, m3.workshop_sites, m3.school_sites, m3.barracks_sites, m3.barracks_carriers, m3.recruits, m3.kitted, m3.food_sites, m3.dead_released, m3.quarry_moves, m3.far_sites, m3.defend_orders, m3.bread_sites, soldiers, brain3_unlocks_gained(view), brain3_idle_without_place(view))
		fmt.printfln("AUTOPLAY end menu %d:%s", view.player, strings.to_string(menu_names))
		fmt.printfln("AUTOPLAY end mastered %d:%s", view.player, strings.to_string(mastered))
	}
	if brain2_memory != nil {
		m := brain2_memory
		brain1_memory = (^Brain1_Memory)(m.inner.memory)
		fmt.printfln("AUTOPLAY end brain2 %d: sites_placed=%d finished=%d food=%d homes=%d schools=%d barracks=%d births_held=%d builders_made=%d builders_sent=%d detached=%d homes_filled=%d", view.player, m.sites_placed, m.sites_finished, m.food_sites, m.home_sites, m.school_sites, m.barracks_sites, m.births_held, m.builders_made, m.builders_sent, m.detached, m.homes_filled)
	}
	if brain1_memory != nil {
		m := brain1_memory
		if m.staffing.memory != nil {
			b := (^Brain0_Memory)(m.staffing.memory)
			fmt.printfln("AUTOPLAY end brain0 %d: assigned=%d trade_changes=%d enrolled=%d bonus_spent=%d posts_set=%d", view.player, b.assigned, b.trade_changes, b.enrolled, b.bonus_spent, b.posts_set)
		}
		fmt.printfln("AUTOPLAY end brain1 %d: homes=%d searches=%d boys=%d girls=%d eat=%d sleep=%d recruits=%d beer=%d leaves=%d", view.player, m.homes, m.searches, m.boys, m.girls, m.eat_orders, m.sleep_orders, m.recruits, m.beer, m.leaves)
	}
}

// autoplay_print_families prints a faction's families at the end of the run
// (summary only: the CSV and its hash stay as they were): dwellings with
// residents of all dwellings, homed adults, married couples, the session's
// marriage and birth counters, and the living children and babies.
autoplay_print_families :: proc(session: ^Job_Session, view: ^Player_View, player: int) {
	dwellings, filled, homed, married, young, families, capacity := 0, 0, 0, 0, 0, 0, 0
	for w in 0 ..< len(session.workplaces) {
		if session.workplaces[w].destroyed || session.workplaces[w].player != player || !house_is_dwelling(session, w) { continue }
		dwellings += 1
		if home_residents(session, w) > 0 { filled += 1 }
		families += home_families(session, w)
		capacity += dwelling_capacity(session, w)
	}
	barracks, barracks_beer := 0, 0
	for &h in view.houses {
		if h.kind != .Barracks { continue }
		barracks += 1
		barracks_beer += stock_units(&h.stock, GOOD_BEER)
	}
	for &entry, i in session.settlers {
		if entry.dead || entry.player != player { continue }
		if !settler_is_adult(session, i) { young += 1; continue }
		if entry.has_home { homed += 1 }
		if entry.has_partner && settler_is_female(session, i) { married += 1 }
	}
	fmt.printfln("AUTOPLAY end families %d: dwellings_filled=%d/%d families=%d/%d homed=%d couples=%d marriages=%d births=%d young=%d barracks=%d barracks_beer=%d beer=%d", player, filled, dwellings, families, capacity, homed, married, session.marriages[player], session.births[player], young, barracks, barracks_beer, view.goods[GOOD_BEER])
}

autoplay_print_summary :: proc(map_name: string, options: Autoplay_Options, summary: ^Autoplay_Summary) {
	rate := summary.seconds > 0 ? f64(summary.minutes) / summary.seconds : 0
	fmt.printfln("AUTOPLAY summary map=%s minutes=%d seed=%d ai=%s real=%.1f s speed=%.2f game min/s", map_name, summary.minutes, options.seed, options.ai == "" ? "noop" : options.ai, summary.seconds, rate)
	fmt.println("AUTOPLAY player alive adults/children/babies dead(starved/killed) food_avg sleep_avg starving masters trained(L1+) tool shoes soldiers(top rank) food_stored houses_lost idle orders(ok/refused) score")
	for m, p in summary.metrics {
		if !summary.present[p] { continue }
		fmt.printfln("AUTOPLAY %d %d %d/%d/%d %d(%d/%d) %d %d %d %d %d %d %d %d(%d) %d %d %d %d/%d %d",
			p, m.alive, m.adults, m.children, m.babies, m.dead, m.starved, m.killed, m.food_avg, m.sleep_avg, m.starving,
			m.masters, player_metrics_trained(m), m.with_tool, m.with_shoes, m.soldiers, m.soldiers_top_rank, m.food_stored, m.houses_lost, m.idle,
			m.commands_ok, m.commands_refused, player_metrics_score(m))
	}
	fmt.printfln("AUTOPLAY score=%d", summary.score)
}

// tribe_display_name names the tribe ids of tribes.cif: 0 and 1 Vikings, 3
// Eskimos, 4 Indians (docs/research/combat/ranged.md, survey/job-data.md);
// 2 is the Mayans, whose colour group is Maya_Colors [I].
tribe_display_name :: proc(tribe: int) -> string {
	switch tribe {
	case 0, 1: return "Vikings"
	case 2: return "Mayans"
	case 3: return "Eskimos"
	case 4: return "Native Americans"
	}
	return "other"
}
