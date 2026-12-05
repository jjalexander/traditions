package cultures

import "core:fmt"
import "core:math"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:time"
import rl "vendor:raylib"

// The autoplay harness (docs/AI.md): `--autoplay <map> --minutes N [--seed S]
// [--ai noop|refuse|script] [--out file.csv] [--expect file.csv]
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
	// Each game minute, every building site and what its builders are doing.
	trace_sites: bool,
	// At the end, a picture of every faction's farms and farm sites, written
	// into this folder (autoplay_capture_farms).
	capture_farms: string,
	// Every 15 game seconds the biggest battle (two hostile armies of 3 or
	// more fighting) is found; each time one is bigger than any before, it is
	// pictured into this folder
	// (autoplay_capture_battle).
	capture_battles: string,
	// Every 10 game minutes each player's road orders and the cells paved;
	// at the end, pictures where most cells became roads during the run, into
	// this folder (autoplay_capture_roads).
	capture_roads: string,
	// When above 0: the peace treaty lasts until some player has this many
	// living soldiers (combat.yaml peace_soldiers) instead of its minutes.
	truce_soldiers: int,
	// When above 0: the game-state API answers on 127.0.0.1 at this port
	// (game_api.odin).
	api_port: int,
	// A circle of `watch.z` cells round (watch.x, watch.y): its trees counted
	// every 10 game minutes, and pictured at the start and the end into
	// `watch_dir` when set (autoplay_watch).
	watch:     [3]int,
	has_watch: bool,
	watch_dir: string,
	// Every fisherman's trips, logged, and each tent's first ones pictured
	// into this folder (autoplay_trace_fish).
	trace_fish: string,
}

// Fish_Trace follows the fishermen for --trace-fish: each walker's last task
// phase, and how many trips of each tent are pictured.
Fish_Trace :: struct {
	last:     map[int]Task_Phase,
	pictured: map[int]int,
}

AUTOPLAY_FISH_PICTURES :: 2

// autoplay_trace_fish prints each fisherman's trip as he reaches his water: the
// tent and its door, the shore cell he stands on, the water cell he fishes,
// how far each lies and the fish left there; then how the trip ends. With
// `summary`, where every fisherman is and what he does. The first trips of
// each tent are pictured into `dir` with the tent selected, so its working
// area shows.
autoplay_trace_fish :: proc(viewer: ^Viewer, trace: ^Fish_Trace, dir: string, minute: int, summary: bool) {
	session := &viewer.jobs.session
	economy := &viewer.jobs.economy.economy
	for &walker, i in economy.pool.walkers {
		if walker.dead || walker.task.role != .Fisher { continue }
		task := &walker.task
		w := task.workplace
		if w < 0 || w >= len(economy.doors) || w >= len(session.workplaces) { continue }
		door := economy.doors[w]
		player := economy_workplace_player(economy, w)
		tribe := player >= 0 && player < MAX_JOB_PLAYERS ? tribe_display_name(session.tribes[player].tribe) : "?"
		x, y := walker_nearest_cell(&walker)
		before, seen := trace.last[i]
		trace.last[i] = task.phase
		if summary {
			fmt.printfln("AUTOPLAY minute %d fisher p%d (%s) settler %d tent %d door %d,%d: %v at %d,%d (%d steps from the door)%s carry=%d", minute, player, tribe, walker.settler, w, door[0], door[1], task.phase, x, y, cell_steps(door[0], door[1], x, y), walker.hidden ? " inside" : "", task.carry)
		}
		if !seen || before == task.phase { continue }
		switch {
		case task.phase == .Fish_Act:
			wx, wy := task.hunt.water_x, task.hunt.water_y
			fmt.printfln("AUTOPLAY minute %d fish p%d (%s) settler %d tent %d door %d,%d: stands %d,%d (%d steps from the door, goal %d,%d), fishes %d,%d (%d steps from him), region %d holds %d fish", minute, player, tribe, walker.settler, w, door[0], door[1], x, y, cell_steps(door[0], door[1], x, y), task.hunt.x, task.hunt.y, wx, wy, cell_steps(x, y, wx, wy), task.hunt.region, region_huntable(&economy.regions, task.hunt.region))
			if dir != "" && trace.pictured[w] < AUTOPLAY_FISH_PICTURES {
				trace.pictured[w] += 1
				selected := viewer.selected_house
				for _, h in viewer.map_view.mission_houses {
					if house_workplace(viewer, h) == w { viewer.selected_house = h; break }
				}
				rl.SetWindowSize(1280, 960)
				view_width, view_height := game_view_size(viewer)
				viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, x, y), 1, view_width, view_height)
				path := fmt.tprintf("%s/p%d_tent%d_trip%d.png", dir, player, w, trace.pictured[w])
				capture_mission_layer(viewer, path)
				viewer.selected_house = selected
				fmt.printfln("AUTOPLAY minute %d fish picture -> %s", minute, path)
			}
		case before == .Fish_Act:
			fmt.printfln("AUTOPLAY minute %d fish p%d settler %d tent %d: trip ends, %s", minute, player, walker.settler, w, task.carry == GOOD_FOOD ? "carries 1 Food home" : "caught nothing")
		case before == .Fish_Walk:
			fmt.printfln("AUTOPLAY minute %d fish p%d settler %d tent %d: walk to %d,%d failed at %d,%d, goes home", minute, player, walker.settler, w, task.hunt.x, task.hunt.y, x, y)
		}
	}
}

// autoplay_watch prints the trees in the watched circle: grown ones (felling
// gives wood), growing ones (they will), and felled logs lying there.
autoplay_watch :: proc(viewer: ^Viewer, options: Autoplay_Options, minute: int, picture: bool) {
	economy := &viewer.jobs.economy.economy
	field := &economy.resources
	cx, cy, r := options.watch[0], options.watch[1], options.watch[2]
	grown, growing, logs := 0, 0, 0
	for i in economy.resource_list {
		element := field.element[i]
		if element < 0 || cell_steps(cx, cy, int(field.x[i]), int(field.y[i])) > r { continue }
		switch {
		case int(field.lies_as[element]) == GOOD_WOOD: logs += 1
		case int(field.yields[element]) == GOOD_WOOD: grown += 1
		case:
			next := field.next_grow[element]
			for _ in 0 ..< MAX_RESOURCE_CHAIN {
				if next < 0 { break }
				if int(field.yields[next]) == GOOD_WOOD { growing += 1; break }
				next = field.next_grow[next]
			}
		}
	}
	fmt.printfln("AUTOPLAY minute %d watch %d,%d r%d: grown trees %d, growing %d, logs %d", minute, cx, cy, r, grown, growing, logs)
	if picture && options.watch_dir != "" {
		rl.SetWindowSize(1280, 960)
		view_width, view_height := game_view_size(viewer)
		viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, cx, cy), 1, view_width, view_height)
		capture_mission_layer(viewer, fmt.tprintf("%s/watch_m%03d.png", options.watch_dir, minute))
	}
}

// AUTOPLAY_BATTLE_RADIUS: the cells round a fighter counted as one fight;
// AUTOPLAY_BATTLE_ARMY: fighters a player needs there to count as an army.
AUTOPLAY_BATTLE_RADIUS :: 10
AUTOPLAY_BATTLE_ARMY :: 3

// autoplay_capture_battle looks round each fighter (a soldier on an attack
// order or a strike, combat's fighter task) for a battle: at least two
// players with AUTOPLAY_BATTLE_ARMY fighters each within
// AUTOPLAY_BATTLE_RADIUS cells, hostile to one another. Its size is those
// armies' fighters; when the biggest is bigger than `best`, it is pictured
// centred on them into `dir`/battle_m<minute>_s<second>_n<count>.png.
autoplay_capture_battle :: proc(viewer: ^Viewer, best: ^int, dir: string, seconds: f64) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	fighters := make([dynamic][3]int, context.temp_allocator)
	for &fighter, i in combat.state.fighters {
		if fighter.dead || fighter.task == .None || i >= len(combat.bodies) { continue }
		body := &combat.bodies[i]
		append(&fighters, [3]int{body.x, body.y, body.player})
	}
	count, cx, cy := 0, 0, 0
	armies: [COMBAT_PLAYERS]int
	for a in fighters {
		per: [COMBAT_PLAYERS]int
		sx, sy := [COMBAT_PLAYERS]int{}, [COMBAT_PLAYERS]int{}
		for b in fighters {
			if b[2] < 0 || b[2] >= COMBAT_PLAYERS || cell_steps(a[0], a[1], b[0], b[1]) > AUTOPLAY_BATTLE_RADIUS { continue }
			per[b[2]] += 1
			sx[b[2]] += b[0]
			sy[b[2]] += b[1]
		}
		// The armies here that face a hostile army here.
		n, x, y := 0, 0, 0
		for p in 0 ..< COMBAT_PLAYERS {
			if per[p] < AUTOPLAY_BATTLE_ARMY { continue }
			faces := false
			for q in 0 ..< COMBAT_PLAYERS {
				if q != p && per[q] >= AUTOPLAY_BATTLE_ARMY && combat_hostile(&combat.state, &combat.config.rules, p, q) { faces = true }
			}
			if !faces { continue }
			n += per[p]
			x += sx[p]
			y += sy[p]
		}
		if n > count {
			count, cx, cy = n, x / n, y / n
			armies = {}
			for p in 0 ..< COMBAT_PLAYERS { if per[p] >= AUTOPLAY_BATTLE_ARMY { armies[p] = per[p] } }
		}
	}
	if count <= best^ { return }
	best^ = count
	if !os.exists(dir) { os.make_directory_all(dir) }
	minute := int(seconds) / 60
	path := fmt.tprintf("%s/battle_m%03d_s%02d_n%02d.png", dir, minute, int(seconds) % 60, count)
	fmt.printfln("AUTOPLAY battle at %d:%02d: %d fighting near %d,%d, fighters by player %v -> %s", minute, int(seconds) % 60, count, cx, cy, armies, path)
	rl.SetWindowSize(1280, 960)
	view_width, view_height := game_view_size(viewer)
	viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, cx, cy), 1, view_width, view_height)
	capture_mission_layer(viewer, path)
}

// Soldier_Stacks counts, once a game second, the soldiers on the map and those
// who share their cell with another soldier, split by what they do: walking
// under an order (a player's Go to), fighting (an attack task), or else idle.
// `stacked3` counts soldier-samples on a cell holding 3 or more; `worst` is
// the most soldiers seen on one cell, at `worst_at` seconds (the user saw
// armies walk as one "stack of doom", research/combat/stacking.md).
Soldier_Stack_Kind :: enum u8 { Ordered, Attack_Walk, Attack_Stand, House_Walk, House_Stand, Idle_Walk, Idle_Stand }

Soldier_Stacks :: struct {
	seen, shared: [Soldier_Stack_Kind]int,
	// Shared now and a second before, on another cell then: walking on with
	// someone as a stack, not only crossing his path.
	together:     int,
	last_cell:    [dynamic][2]int,
	last_shared:  [dynamic]bool,
	stacked3:     int,
	worst:        int,
	worst_at:     f64,
	worst_cell:   [2]int,
}

soldier_stack_kind :: proc(combat: ^Viewer_Combat, i: int) -> Soldier_Stack_Kind {
	body := &combat.bodies[i]
	if body.ordered { return .Ordered }
	task := i < len(combat.state.fighters) ? combat.state.fighters[i].task : .None
	switch task {
	case .Attack: return body.moving ? .Attack_Walk : .Attack_Stand
	case .Attack_House: return body.moving ? .House_Walk : .House_Stand
	case .None:
	}
	return body.moving ? .Idle_Walk : .Idle_Stand
}

// autoplay_sample_stacks adds one sample of every soldier on the map.
autoplay_sample_stacks :: proc(viewer: ^Viewer, t: ^Soldier_Stacks, seconds: f64) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	cells := make(map[[2]int]int, 64, context.temp_allocator)
	on_map :: proc(combat: ^Viewer_Combat, i: int) -> bool {
		body := &combat.bodies[i]
		if body.hidden || body.flags & MASTER_TYPE_SOLDIER == 0 || combat_life(body) <= 0 { return false }
		return !(i < len(combat.state.fighters) && combat.state.fighters[i].dead)
	}
	for i in 0 ..< len(combat.bodies) {
		if !on_map(combat, i) { continue }
		cells[{combat.bodies[i].x, combat.bodies[i].y}] += 1
	}
	if len(t.last_cell) < len(combat.bodies) {
		resize(&t.last_cell, len(combat.bodies))
		resize(&t.last_shared, len(combat.bodies))
	}
	for i in 0 ..< len(combat.bodies) {
		if !on_map(combat, i) { t.last_shared[i] = false; continue }
		cell := [2]int{combat.bodies[i].x, combat.bodies[i].y}
		n := cells[cell]
		kind := soldier_stack_kind(combat, i)
		t.seen[kind] += 1
		if n > 1 { t.shared[kind] += 1 }
		if n > 1 && t.last_shared[i] && t.last_cell[i] != cell { t.together += 1 }
		t.last_cell[i], t.last_shared[i] = cell, n > 1
		if n > 2 { t.stacked3 += 1 }
		if n > t.worst { t.worst, t.worst_at, t.worst_cell = n, seconds, cell }
	}
}

autoplay_print_stacks :: proc(t: ^Soldier_Stacks, label: string) {
	b := strings.builder_make(context.temp_allocator)
	total, shared := 0, 0
	for kind in Soldier_Stack_Kind {
		total += t.seen[kind]
		shared += t.shared[kind]
		fmt.sbprintf(&b, " %v=%d/%d", kind, t.shared[kind], t.seen[kind])
	}
	pct := total > 0 ? 100 * f64(shared) / f64(total) : 0
	fmt.printfln("AUTOPLAY %s soldier stacks: shared=%d/%d (%.1f%%) on3+=%d walking_together=%d worst=%d at %d:%02d cell %d,%d; by kind (shared/seen):%s", label, shared, total, pct, t.stacked3, t.together, t.worst, int(t.worst_at) / 60, int(t.worst_at) % 60, t.worst_cell[0], t.worst_cell[1], strings.to_string(b))
}

// AUTOPLAY_ROAD_PICTURES: at most this many road pictures; AUTOPLAY_ROAD_SPAN:
// the cells round a picture's centre it counts as shown.
AUTOPLAY_ROAD_PICTURES :: 4
AUTOPLAY_ROAD_SPAN :: 14

// autoplay_trace_roads prints each player's road orders and the paving so far.
// With them, per player: his builders at a site, without a workplace, paving,
// and the seconds his builders still leave the roads after finding no stone.
// A script player's last road look follows (Script_Road_Note): hottest cell,
// stone above his sites and roads, reserve, pairs scored, then the road
// ordered (price per stone, walking seconds saved, cells, stones) or the
// standing markers' cells and stones, and markers withdrawn; then the roads
// he has ordered and withdrawn so far. Last, his standing houses' doors: how many are roads,
// how many more have a road beside them, and how many there are.
autoplay_trace_roads :: proc(economy: ^Economy, session: ^Job_Session, present: [MAX_JOB_PLAYERS]bool, players: []Computer_Player, minute: int) {
	b := strings.builder_make(context.temp_allocator)
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		at_site, free, paving := 0, 0, 0
		for &s, i in session.settlers {
			if s.dead || s.player != p || !job_is_builder(s.jobs.job) { continue }
			if economy_paving_cell(economy, i) >= 0 { paving += 1 } else if s.workplace >= 0 { at_site += 1 } else { free += 1 }
		}
		fmt.sbprintf(&b, " p%d=%d(builders site %d free %d paving %d wait %.0f stone %d", p, economy.road_counts[p], at_site, free, paving, max(economy.road_wait[p] - economy.seconds, 0), autoplay_player_stock(economy, session, p, GOOD_STONE))
		on, beside, doors := 0, 0, 0
		for &place, w in session.workplaces {
			if place.player != p || place.destroyed || place.building || w >= len(economy.doors) { continue }
			doors += 1
			d := economy.doors[w]
			if economy_road_cell(economy, d[0], d[1]) {
				on += 1
				continue
			}
			for c in cell_neighbours(d[0], d[1]) {
				if economy_road_cell(economy, c[0], c[1]) {
					beside += 1
					break
				}
			}
		}
		fmt.sbprintf(&b, " doors road %d beside %d of %d", on, beside, doors)
		if p < len(players) && players[p].name == "script" && players[p].memory != nil {
			r := &(^Script_Ai)(players[p].memory).roads
			n := r.note
			fmt.sbprintf(&b, " heat %.1f spare %d reserve %d pairs %d price %.1f saves %.1f cells %d stones %d withdrawn %d roads ordered %d withdrawn %d", n.heat, n.spare, n.reserve, n.pairs, n.price, n.value, n.cells, n.stones, n.withdrawn, r.ordered, r.withdrawals)
		}
		strings.write_byte(&b, ')')
	}
	fmt.printfln("AUTOPLAY minute %d roads: orders%s, cells paved %d with %d stones (road cells on the walk grid %d)", minute, strings.to_string(b), economy.counts.roads_paved, economy.counts.roads_stones, economy.grid.roads)
}

// player_view_fetchable: a good that builders may take from the player's houses
// (stock_fetchable, as site_short_goods counts it).
player_view_fetchable :: proc(view: ^Player_View, good: int) -> int {
	total := 0
	for &h in view.houses { total += stock_fetchable(&h.stock, good) }
	return total
}

// autoplay_player_stock: a good his standing houses hold that builders may
// take (stock_fetchable, as site_short_goods counts it).
autoplay_player_stock :: proc(economy: ^Economy, session: ^Job_Session, player, good: int) -> int {
	total := 0
	for &place, i in session.workplaces {
		if place.player != player || place.destroyed || i >= len(economy.stocks) { continue }
		total += stock_fetchable(&economy.stocks[i], good)
	}
	return total
}

// autoplay_capture_roads finds the cells that became roads during the run
// (roads now, not marked in `start`), and pictures, greedily, the spots that
// show the most of them, with the markers of the orders still standing.
autoplay_capture_roads :: proc(viewer: ^Viewer, start: []u8, dir: string) {
	economy := &viewer.jobs.economy.economy
	width, height := economy.grid.width, economy.grid.height
	if len(start) < width * height * 2 { return }
	fresh := make([dynamic][2]int, context.temp_allocator)
	for y in 0 ..< height {
		for x in 0 ..< width {
			if economy_road_cell(economy, x, y) && start[2 * (y * width + x)] & u8(ROAD_MARK) == 0 {
				append(&fresh, [2]int{x, y})
			}
		}
	}
	fmt.printfln("AUTOPLAY roads: %d cells became roads during the run; houses built %d, goods brought to sites past their need %d", len(fresh), economy.counts.houses_built, economy.counts.surplus)
	rl.SetWindowSize(1280, 960)
	view_width, view_height := game_view_size(viewer)
	shown := make([]bool, len(fresh), context.temp_allocator)
	for n in 1 ..= AUTOPLAY_ROAD_PICTURES {
		best, best_count := -1, 0
		for c, i in fresh {
			if shown[i] { continue }
			count := 0
			for d, j in fresh { if !shown[j] && cell_steps(c[0], c[1], d[0], d[1]) <= AUTOPLAY_ROAD_SPAN { count += 1 } }
			if count > best_count { best, best_count = i, count }
		}
		if best < 0 { break }
		c := fresh[best]
		for d, j in fresh { if cell_steps(c[0], c[1], d[0], d[1]) <= AUTOPLAY_ROAD_SPAN { shown[j] = true } }
		path := fmt.tprintf("%s/roads%d.png", dir, n)
		fmt.printfln("AUTOPLAY roads picture %d at %d,%d: %d new road cells within %d -> %s", n, c[0], c[1], best_count, AUTOPLAY_ROAD_SPAN, path)
		viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, c[0], c[1]), 1, view_width, view_height)
		capture_mission_layer(viewer, path, 0, proc(viewer: ^Viewer) { draw_road_markers(viewer, &viewer.camera) })
	}
}

// Road_Walkers: who the script players' road heat comes from
// (`--capture-roads`): the footsteps ai_road_heat counts, read from the same
// player view with the same period and half-life, split by walker; and per
// player the last route traced (its first cell and length), so each new road
// is traced once.
Road_Walker :: enum u8 {
	Builder,
	Carrier,
	Worker,
	Soldier,
	Other,
}

Road_Walkers :: struct {
	heat:    [MAX_JOB_PLAYERS][Road_Walker][dynamic]f32,
	seen:    [MAX_JOB_PLAYERS][dynamic]i32,
	sampled: [MAX_JOB_PLAYERS]f64,
	traced:  [MAX_JOB_PLAYERS][3]int,
}

road_walkers_destroy :: proc(t: ^Road_Walkers) {
	for p in 0 ..< MAX_JOB_PLAYERS {
		for w in Road_Walker { delete(t.heat[p][w]) }
		delete(t.seen[p])
	}
}

// autoplay_road_walkers_sample adds the player's footsteps as ai_road_heat
// does (a settler on the map who moved since the last sample, the land
// workers of ai_landwork_places left out), each to its walker's map:
// builders, carriers, other workers, soldiers, everyone else.
autoplay_road_walkers_sample :: proc(t: ^Road_Walkers, view: ^Player_View, p: int) {
	width, height := player_view_map_size(view)
	if width <= 0 || height <= 0 { return }
	heat := &t.heat[p]
	if len(heat[.Other]) != width * height {
		for w in Road_Walker {
			clear(&heat[w])
			resize(&heat[w], width * height)
		}
		clear(&t.seen[p])
	} else {
		if view.seconds < t.sampled[p] + SCRIPT_ROAD_SAMPLE { return }
		keep := f32(math.pow(0.5, (view.seconds - t.sampled[p]) / SCRIPT_ROAD_HALF_LIFE))
		for w in Road_Walker { for &h in heat[w] { h *= keep } }
	}
	t.sampled[p] = view.seconds
	landwork := make([dynamic]int, context.temp_allocator)
	ai_landwork_places(view, &landwork)
	for &s in view.settlers {
		if s.settler < 0 { continue }
		if s.settler >= len(t.seen[p]) { resize(&t.seen[p], s.settler + 1) }
		seen := &t.seen[p][s.settler]
		gathering := s.slot == .Worker && slice.contains(landwork[:], s.workplace)
		if gathering || s.inside || s.x < 0 || s.y < 0 || s.x >= width || s.y >= height {
			seen^ = 0
			continue
		}
		cell := s.y * width + s.x
		if seen^ != 0 && int(seen^) != cell + 1 {
			walker := Road_Walker.Other
			switch {
			case s.slot == .Builder || job_is_builder(s.job): walker = .Builder
			case s.class == .Soldier:                        walker = .Soldier
			case s.slot == .Carrier:                         walker = .Carrier
			case s.slot == .Worker:                          walker = .Worker
			}
			heat[walker][cell] += 1
		}
		seen^ = i32(cell + 1)
	}
}

// autoplay_road_walkers_trace prints a script player's road once he orders
// it: the houses whose doors lie nearest its two ends (steps from the end),
// and its cells' heat split by walker.
autoplay_road_walkers_trace :: proc(t: ^Road_Walkers, view: ^Player_View, economy: ^Economy, ai: ^Computer_Player, p, minute: int) {
	if ai.name != "script" || ai.memory == nil { return }
	r := &(^Script_Ai)(ai.memory).roads
	if len(r.best) == 0 { return }
	first := r.best[0]
	key := [3]int{first[0], first[1], len(r.best)}
	if key == t.traced[p] || economy_road_order(economy, first[0], first[1]) < 0 { return }
	t.traced[p] = key
	width, _ := player_view_map_size(view)
	b := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&b, "AUTOPLAY minute %d p%d road of %d cells, saves %.1f s for %d stones at %.1f;", minute, p, len(r.best), r.note.value, r.note.stones, r.note.price)
	for end in ([2][2]int{first, r.best[len(r.best) - 1]}) {
		name, near := "", -1
		for &h in view.houses {
			x, y, ok := player_view_door(view, h.workplace)
			if !ok { continue }
			if s := cell_steps(end[0], end[1], x, y); near < 0 || s < near { name, near = h.name, s }
		}
		fmt.sbprintf(&b, " end %d,%d by %s's door (%d)", end[0], end[1], name, near)
	}
	total: f32 = 0
	by: [Road_Walker]f32
	for c in r.best {
		cell := c[1] * width + c[0]
		for w in Road_Walker {
			if cell < len(t.heat[p][w]) { by[w] += t.heat[p][w][cell] }
		}
	}
	for w in Road_Walker { total += by[w] }
	fmt.sbprintf(&b, "; heat %.1f:", total)
	for w in Road_Walker { fmt.sbprintf(&b, " %v %.0f%%", w, total > 0 ? 100 * by[w] / total : 0) }
	fmt.sbprintf(&b, "; cells:")
	for c in r.best { fmt.sbprintf(&b, " %d,%d", c[0], c[1]) }
	fmt.println(strings.to_string(b))
}

// Gather_Trace: the footsteps of gatherers' own workers over the run
// (`--capture-roads`), to check that their paths into the forest, quarry or
// hunting ground stay unpaved: one per sample a worker of a gatherer's house
// (ai_gatherer_row) stood on the cell having moved since the last, never
// halved; each settler's last cell (y * width + x + 1, 0 for none); and which
// workplaces are gatherers', refreshed every game minute. Also, counted the
// same way: `wood`, the footsteps of woodcutters' workers alone (gatherers of
// GOOD_WOOD), and `others`, those of everyone who is no gatherer's worker,
// so a cell only woodcutters walk (the path from the hut to the trees) can be
// told from one the village shares.
Gather_Trace :: struct {
	heat:        []u32,
	wood:        []u32,
	others:      []u32,
	seen:        [dynamic]i32,
	gatherers:   [dynamic]bool,
	woodcutters: [dynamic]bool,
}

AUTOPLAY_GATHER_SAMPLE_STEPS :: 5 * 60
AUTOPLAY_GATHER_TOP :: 50

gather_trace_destroy :: proc(t: ^Gather_Trace) {
	delete(t.heat)
	delete(t.wood)
	delete(t.others)
	delete(t.seen)
	delete(t.gatherers)
	delete(t.woodcutters)
}

// autoplay_gather_refresh marks the player's gatherers' and woodcutters'
// workplaces.
autoplay_gather_refresh :: proc(t: ^Gather_Trace, view: ^Player_View) {
	for &h in view.houses {
		if h.workplace >= len(t.gatherers) {
			resize(&t.gatherers, h.workplace + 1)
			resize(&t.woodcutters, h.workplace + 1)
		}
		row := ai_house_row(view, &h)
		t.gatherers[h.workplace] = ai_gatherer_row(view, row)
		good, gathers := player_view_land_good(view, row)
		t.woodcutters[h.workplace] = t.gatherers[h.workplace] && gathers && good == GOOD_WOOD
	}
}

// autoplay_gather_sample counts one footstep for each settler on the map who
// moved since the last sample: into `heat` (and `wood` for a woodcutter) for a
// gatherer's worker, into `others` for anyone else.
autoplay_gather_sample :: proc(t: ^Gather_Trace, economy: ^Economy, session: ^Job_Session) {
	width, height := economy.grid.width, economy.grid.height
	if len(t.heat) != width * height {
		delete(t.heat)
		delete(t.wood)
		delete(t.others)
		t.heat = make([]u32, width * height)
		t.wood = make([]u32, width * height)
		t.others = make([]u32, width * height)
	}
	for &s, i in session.settlers {
		if i >= len(t.seen) { resize(&t.seen, i + 1) }
		x, y, hidden := player_settler_cell(session, economy, i)
		if s.dead || hidden || x < 0 || y < 0 || x >= width || y >= height {
			t.seen[i] = 0
			continue
		}
		gathering := s.slot == .Worker && s.workplace >= 0 && s.workplace < len(t.gatherers) && t.gatherers[s.workplace]
		cell := y * width + x
		if t.seen[i] != 0 && int(t.seen[i]) != cell + 1 {
			if !gathering {
				t.others[cell] += 1
			} else {
				t.heat[cell] += 1
				if t.woodcutters[s.workplace] { t.wood[cell] += 1 }
			}
		}
		t.seen[i] = i32(cell + 1)
	}
}

// autoplay_wood_report checks the woodcutters' paths at the end of the run:
// of every cell woodcutters walked that nobody else did (`others` 0: the way
// from a hut to its trees), how many are roads or hold a road order; the
// AUTOPLAY_GATHER_TOP hottest woodcutter cells, with each paved one's other
// footsteps and cell steps to the nearest woodcutter's door; and pictures the
// hottest woodcutter-only cell into `dir`/woodpath.png.
autoplay_wood_report :: proc(viewer: ^Viewer, t: ^Gather_Trace, dir: string) {
	economy := &viewer.jobs.economy.economy
	width := economy.grid.width
	if width <= 0 || len(t.wood) == 0 { return }
	Hot :: struct {
		cell: int,
		heat: u32,
	}
	cells := make([dynamic]Hot, context.temp_allocator)
	alone := make([dynamic]Hot, context.temp_allocator)
	alone_paved := strings.builder_make(context.temp_allocator)
	alone_roads := 0
	for h, i in t.wood {
		if h == 0 { continue }
		append(&cells, Hot{i, h})
		if t.others[i] != 0 { continue }
		append(&alone, Hot{i, h})
		x, y := i % width, i / width
		if economy_road_cell(economy, x, y) || economy_road_order(economy, x, y) >= 0 {
			alone_roads += 1
			fmt.sbprintf(&alone_paved, " %d,%d wood %d", x, y, h)
		}
	}
	by_heat :: proc(a, b: Hot) -> bool { return a.heat > b.heat || (a.heat == b.heat && a.cell < b.cell) }
	slice.sort_by(cells[:], by_heat)
	slice.sort_by(alone[:], by_heat)
	top := cells[:min(len(cells), AUTOPLAY_GATHER_TOP)]
	roads := 0
	b := strings.builder_make(context.temp_allocator)
	paved := strings.builder_make(context.temp_allocator)
	for hot, k in top {
		c := hot.cell
		x, y := c % width, c / width
		road := economy_road_cell(economy, x, y) || economy_road_order(economy, x, y) >= 0
		if k < 5 { fmt.sbprintf(&b, " %d,%d wood %d others %d%s", x, y, hot.heat, t.others[c], road ? " PAVED" : "") }
		if !road { continue }
		roads += 1
		near := -1
		for g, w in t.woodcutters {
			if !g || w >= len(economy.doors) { continue }
			d := economy.doors[w]
			if s := cell_steps(x, y, d[0], d[1]); near < 0 || s < near { near = s }
		}
		fmt.sbprintf(&paved, " %d,%d wood %d others %d door %d", x, y, hot.heat, t.others[c], near)
	}
	fmt.printfln("AUTOPLAY woodcutters' paths: %d cells walked by woodcutters, %d of them by nobody else, of which %d are roads or road orders:%s; of the %d hottest, %d paved or ordered:%s; hottest:%s", len(cells), len(alone), alone_roads, strings.to_string(alone_paved), len(top), roads, strings.to_string(paved), strings.to_string(b))
	if len(alone) == 0 { return }
	rl.SetWindowSize(1280, 960)
	view_width, view_height := game_view_size(viewer)
	x, y := alone[0].cell % width, alone[0].cell / width
	path := fmt.tprintf("%s/woodpath.png", dir)
	viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, x, y), 1, view_width, view_height)
	capture_mission_layer(viewer, path, 0, proc(viewer: ^Viewer) { draw_road_markers(viewer, &viewer.camera) })
	fmt.printfln("AUTOPLAY woodcutters' paths picture at %d,%d (wood %d, nobody else) -> %s", x, y, alone[0].heat, path)
}

// autoplay_gather_report prints how many of the gatherers' AUTOPLAY_GATHER_TOP
// hottest cells are roads or hold a road order at the end, the five hottest,
// and pictures the hottest one into `dir`/gatherpath.png.
// For a paved or ordered one, also the script players' own footstep count
// there (Script_Roads.heat, which leaves gatherers out: the other people who
// walk the cell; 0 means only gatherers did, over the heat's memory).
autoplay_gather_report :: proc(viewer: ^Viewer, t: ^Gather_Trace, players: []Computer_Player, dir: string) {
	economy := &viewer.jobs.economy.economy
	width := economy.grid.width
	if width <= 0 || len(t.heat) == 0 { return }
	Hot :: struct {
		cell: int,
		heat: u32,
	}
	cells := make([dynamic]Hot, context.temp_allocator)
	for h, i in t.heat { if h > 0 { append(&cells, Hot{i, h}) } }
	slice.sort_by(cells[:], proc(a, b: Hot) -> bool { return a.heat > b.heat || (a.heat == b.heat && a.cell < b.cell) })
	top := cells[:min(len(cells), AUTOPLAY_GATHER_TOP)]
	roads, orders := 0, 0
	b := strings.builder_make(context.temp_allocator)
	paved := strings.builder_make(context.temp_allocator)
	for hot, k in top {
		c := hot.cell
		x, y := c % width, c / width
		road := economy_road_cell(economy, x, y)
		order := economy_road_order(economy, x, y) >= 0
		if road { roads += 1 }
		if order { orders += 1 }
		if k < 5 { fmt.sbprintf(&b, " %d,%d heat %d%s", x, y, t.heat[c], road ? " ROAD" : order ? " ORDER" : "") }
		// A road or order among them: its cell steps to the nearest
		// gatherer's door (0: the door, which a road between doors takes).
		if road || order {
			near := -1
			for g, w in t.gatherers {
				if !g || w >= len(economy.doors) { continue }
				d := economy.doors[w]
				if s := cell_steps(x, y, d[0], d[1]); near < 0 || s < near { near = s }
			}
			others: f32 = 0
			for &ai in players {
				if ai.name != "script" || ai.memory == nil { continue }
				r := &(^Script_Ai)(ai.memory).roads
				if r.width == width && c < len(r.heat) { others = max(others, r.heat[c]) }
			}
			fmt.sbprintf(&paved, " %d,%d heat %d door %d others %.1f", x, y, t.heat[c], near, others)
		}
	}
	fmt.printfln("AUTOPLAY gatherers' paths: of the %d hottest cells (of %d walked), %d are roads and %d hold a road order; hottest:%s; paved or ordered (steps to a gatherer's door):%s", len(top), len(cells), roads, orders, strings.to_string(b), strings.to_string(paved))
	if len(top) == 0 { return }
	rl.SetWindowSize(1280, 960)
	view_width, view_height := game_view_size(viewer)
	x, y := top[0].cell % width, top[0].cell / width
	path := fmt.tprintf("%s/gatherpath.png", dir)
	viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, x, y), 1, view_width, view_height)
	capture_mission_layer(viewer, path, 0, proc(viewer: ^Viewer) { draw_road_markers(viewer, &viewer.camera) })
	fmt.printfln("AUTOPLAY gatherers' paths picture at %d,%d -> %s", x, y, path)
}

// autoplay_capture_farms renders the map round each farm and farm site of
// every faction, as the game draws it, into `dir`/p<player>_farm<n>.png, and
// prints where each stands and the free sowable cells round its door.
autoplay_capture_farms :: proc(viewer: ^Viewer, present: [MAX_JOB_PLAYERS]bool, dir: string) {
	rl.SetWindowSize(1280, 960)
	session := &viewer.jobs.session
	economy := &viewer.jobs.economy.economy
	houses := &viewer.map_view.house_set
	view_width, view_height := game_view_size(viewer)
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		n := 0
		for &place, w in session.workplaces {
			if place.destroyed || place.player != p || place.house < 0 || place.house >= len(session.book.houses) { continue }
			farm := false
			for job in session.book.houses[place.house].inhabitants { if job_is_farmer(job) { farm = true } }
			if !farm { continue }
			n += 1
			door := [2]int{place.x, place.y}
			if w < len(economy.doors) { door = economy.doors[w] }
			view: Player_View
			view.place_world = Player_Place_World{economy = economy, session = session, houses = houses}
			free := 0
			for r in 1 ..= SCRIPT_FIELD_CORE {
				for i in 0 ..< 6 * r {
					cx, cy := hex_ring_cell(door[0], door[1], r, i)
					if player_view_sowable(&view, cx, cy) { free += 1 }
				}
			}
			path := fmt.tprintf("%s/p%d_farm%d.png", dir, p, n)
			fmt.printfln("AUTOPLAY farm player=%d (%s) %s at %d,%d door %d,%d%s free sowable cells within %d of the door: %d -> %s", p, tribe_display_name(session.tribes[p].tribe), place.name, place.x, place.y, door[0], door[1], place.building ? " (site)" : "", SCRIPT_FIELD_CORE, free, path)
			viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, place.x, place.y), 1, view_width, view_height)
			capture_mission_layer(viewer, path)
		}
		if n == 0 { fmt.printfln("AUTOPLAY farm player=%d (%s): no farm", p, tribe_display_name(session.tribes[p].tribe)) }
	}
}

AUTOPLAY_STEPS_PER_MINUTE :: 60 * 60

Autoplay_Summary :: struct {
	metrics: [MAX_JOB_PLAYERS]Player_Metrics,
	present: [MAX_JOB_PLAYERS]bool,
	score:   int,
	minutes: int,
	seconds: f64,
}

// autoplay_trace_needs prints the food spent since the start by cause (the
// needs tick, walking, work cycles), the cell steps charged, the meals eaten,
// and the living humans' average and lowest food.
autoplay_trace_needs :: proc(session: ^Job_Session, economy: ^Economy, minute: int) {
	world := &economy.needs
	alive, total, lowest := 0, 0, 1 << 30
	for &settler in session.settlers {
		if settler.dead || !settler.needs.tracked { continue }
		alive += 1
		total += settler.needs.food
		lowest = min(lowest, settler.needs.food)
	}
	if alive == 0 { lowest = 0 }
	fmt.printfln("AUTOPLAY minute %d needs ticks=%d food_spent tick=%d walk=%d work=%d steps=%d meals=%d alive=%d food avg=%d min=%d", minute, world.needs_ticks, world.food_spent[.Tick], world.food_spent[.Walk], world.food_spent[.Work], world.steps_charged, world.meals, alive, alive > 0 ? total / alive : 0, lowest)
	line := strings.builder_make(context.temp_allocator)
	for steps, errand in world.steps_by_errand { if steps > 0 { fmt.sbprintf(&line, " %v=%d", errand, steps) } }
	fmt.sbprint(&line, " |")
	for steps, role in world.steps_by_role { if steps > 0 { fmt.sbprintf(&line, " %v=%d", role, steps) } }
	fmt.printfln("AUTOPLAY minute %d steps by errand:%s", minute, strings.to_string(line))
}

// autoplay_trace_animals prints the wild game that breeds (animal_breeds):
// per species (MasterJob) alive/placed by the mission, then the young born,
// the kills and the tent rabbits so far.
autoplay_trace_animals :: proc(economy: ^Economy, minute: int) {
	if economy == nil || !economy.has_world { return }
	world := &economy.animals
	alive := make([]int, len(world.types), context.temp_allocator)
	for &animal in world.animals {
		if animal.state != .Gone && animal.job >= 0 && animal.job < len(alive) { alive[animal.job] += 1 }
	}
	line := strings.builder_make(context.temp_allocator)
	for &kind, job in world.types {
		if kind.placed <= 0 && alive[job] <= 0 { continue }
		if !animal_breeds(world, job) { continue }
		fmt.sbprintf(&line, " %d:%d/%d", job, alive[job], kind.placed)
	}
	c := world.counts
	fmt.printfln("AUTOPLAY minute %d animals:%s born=%d kills=%d spawned=%d", minute, strings.to_string(line), c.born, c.kills, c.spawned)
}

// autoplay_trace_sheep prints the sheep, which do not breed and so are not on
// the animals line: woolly alive/placed, nude alive, and the shorn, regrown and
// removed (any animal deleted without a kill) so far.
autoplay_trace_sheep :: proc(economy: ^Economy, minute: int) {
	if economy == nil || !economy.has_world { return }
	world := &economy.animals
	woolly, nude := 0, 0
	for &animal in world.animals {
		if animal.state == .Gone { continue }
		if animal.job == ANIMAL_SHEEP { woolly += 1 } else if animal.job == ANIMAL_SHEEP_NUDE { nude += 1 }
	}
	placed := 0
	if kind := animal_type(world, ANIMAL_SHEEP); kind != nil { placed = kind.placed }
	c := world.counts
	fmt.printfln("AUTOPLAY minute %d sheep: woolly=%d/%d nude=%d shorn=%d regrown=%d removed=%d", minute, woolly, placed, nude, c.shorn, c.regrown, c.removed)
}

// autoplay_trace_shepherds prints, per player, each shepherd's house: its
// working area as sheep_find floods it from the door (cells, woolly and nude
// sheep in it), the nearest woolly sheep's cell steps from the placement cell,
// the wool it holds and made, and each worker's settler, job, education and
// task phase; then the player's shear counters (Shear_Counts).
autoplay_trace_shepherds :: proc(session: ^Job_Session, economy: ^Economy, minute: int) {
	if economy == nil || !economy.has_world { return }
	// The shepherd trainee's job (job-data.md); the master's range is the same.
	SHEPHERD_TRAINEE :: 63
	range := job_search_steps(job_timing(economy, SHEPHERD_TRAINEE), economy.config.trades.shear_search_divisor)
	for p in 0 ..< MAX_JOB_PLAYERS {
		line := strings.builder_make(context.temp_allocator)
		any := false
		for &place, w in session.workplaces {
			if place.player != p || place.destroyed || place.building || w >= len(economy.stocks) { continue }
			stock := &economy.stocks[w]
			if stock.incoming != {} || GOOD_WOOL not_in stock.outgoing { continue }
			any = true
			door := economy.doors[w]
			area := work_area_build(economy, door[0], door[1], range)
			cells := 0
			for d in area.dist { if d >= 0 { cells += 1 } }
			woolly, nude, nearest := 0, 0, -1
			for &animal in economy.animals.animals {
				if animal.state == .Gone || (animal.job != ANIMAL_SHEEP && animal.job != ANIMAL_SHEEP_NUDE) { continue }
				x, y := animal_cell(&animal)
				if work_area_has(&area, x, y) {
					if animal.job == ANIMAL_SHEEP { woolly += 1 } else { nude += 1 }
				}
				if animal.job != ANIMAL_SHEEP { continue }
				if d := cell_steps(place.x, place.y, x, y); nearest < 0 || d < nearest { nearest = d }
			}
			fmt.sbprintf(&line, " %s@%d,%d(area=%d woolly=%d nude=%d nearest=%d out9=%d made=%d", place.name, place.x, place.y, cells, woolly, nude, nearest, stock_units(stock, GOOD_WOOL), stock.made[GOOD_WOOL] / 10)
			for &walker in economy.pool.walkers {
				if walker.dead || walker.settler < 0 || walker.settler >= len(session.settlers) || session.settlers[walker.settler].workplace != w { continue }
				entry := &session.settlers[walker.settler]
				fmt.sbprintf(&line, " [%d job=%d edu=%d %v %v]", walker.settler, entry.jobs.job, education_percent(&entry.jobs), walker.task.role, walker.task.phase)
			}
			fmt.sbprint(&line, ")")
		}
		c := economy.counts.shear[p]
		if !any && c.searches == 0 { continue }
		fmt.printfln("AUTOPLAY minute %d shepherds %d:%s searches=%d none=%d path_failures=%d gone=%d shorn=%d", minute, p, strings.to_string(line), c.searches, c.none, c.path_failures, c.gone, c.shorn)
	}
}

// autoplay_trace_barracks prints a player's barracks: workers/places and the
// kit goods it holds (leather armour, tunic, spear, bow, sword, iron armour);
// the men on their way to a barracks or inside one who are not soldiers yet;
// and the kit goods he holds in all.
autoplay_trace_barracks :: proc(view: ^Player_View, minute: int) {
	KIT_GOODS :: [6]int{GOOD_LEATHER_ARMOUR, GOOD_TUNIC, GOOD_SPEAR, GOOD_BOW, GOOD_SWORD, GOOD_IRON_ARMOUR}
	line := strings.builder_make(context.temp_allocator)
	any := false
	for &h in view.houses {
		if h.kind != .Barracks { continue }
		any = true
		fmt.sbprintf(&line, " %s@%d,%d(%d/%d", h.name, h.x, h.y, h.workers, h.places)
		for good in KIT_GOODS { fmt.sbprintf(&line, " in%d=%d", good, stock_units(&h.stock, good)) }
		fmt.sbprint(&line, ")")
	}
	walking, inside := 0, 0
	for &s in view.settlers {
		if s.class == .Soldier || s.errand != .Barracks { continue }
		h := ai_house(view, s.in_house)
		if h != nil && h.kind == .Barracks { inside += 1 } else { walking += 1 }
	}
	if !any && walking == 0 && inside == 0 { return }
	fmt.sbprintf(&line, " recruits: walking=%d inside=%d held:", walking, inside)
	for good in KIT_GOODS { fmt.sbprintf(&line, " %d=%d", good, view.goods[good]) }
	fmt.printfln("AUTOPLAY minute %d barracks %d:%s", minute, view.player, strings.to_string(line))
}

// autoplay_trace_recruit_orders prints each order of this turn that sends a
// man who is no soldier to a barracks: its result, whether he goes as its
// carrier (the barracks had no worker before the turn) or as a recruit, what
// he was doing before it (the view's errand, from before the turn) and his
// food and sleep against the lines below which he leaves a barracks again
// (task_barracks_stay).
autoplay_trace_recruit_orders :: proc(ai: ^Computer_Player, view: ^Player_View, session: ^Job_Session, economy: ^Economy) {
	config := &economy.needs.config
	for order, i in ai.last_orders {
		c, ok := order.(Command_Assign_Workplace)
		if !ok || c.settler < 0 || c.settler >= len(session.settlers) || !house_is_barracks(session, c.workplace) { continue }
		if settler_is_soldier(session, c.settler) { continue }
		s := ai_settler(view, c.settler)
		if s == nil { continue }
		role := "recruit"
		if h := ai_house(view, c.workplace); h != nil && h.workers == 0 { role = "carrier" }
		needs := &session.settlers[c.settler].needs
		fmt.printfln("AUTOPLAY recruit order %d: t=%.0f settler=%d job=%d result=%v role=%s before=%v work=%d food=%d/%d sleep=%d/%d", view.player, view.seconds, c.settler, s.job, ai.last_results[i], role, s.errand, s.workplace, needs.food, config.eat_below, needs.sleep, config.sleep_below)
	}
}

// autoplay_trace_sites prints, per player, each standing site (steps, goods
// used) and each of its builders: his task phase, the good in his hands and
// the good he fetches.
autoplay_trace_sites :: proc(session: ^Job_Session, economy: ^Economy, minute: int) {
	for p in 0 ..< MAX_JOB_PLAYERS {
		line := strings.builder_make(context.temp_allocator)
		any := false
		for &place, w in session.workplaces {
			if place.player != p || place.destroyed || w >= len(economy.builds) || !economy.builds[w].building { continue }
			build := &economy.builds[w]
			any = true
			fmt.sbprintf(&line, " %s(%d,%d steps=%d/%d used=%v delivered=%v", place.name, place.x, place.y, build.steps, build.build_time, build.used, build.delivered)
			for &walker in economy.pool.walkers {
				if walker.dead || walker.settler < 0 || walker.settler >= len(session.settlers) { continue }
				entry := &session.settlers[walker.settler]
				if entry.workplace != w || entry.slot != .Builder { continue }
				fmt.sbprintf(&line, " [%d %v carry=%d good=%d src=%d", walker.settler, walker.task.phase, walker.task.carry, walker.task.good, walker.task.source)
				if walker.task.phase == .Need_Walk || walker.task.phase == .Need_Act {
					fmt.sbprintf(&line, " need=%v/%v house=%d timer=%.0f", walker.task.need, walker.task.need_stage, walker.task.need_house, walker.task.timer)
				}
				fmt.sbprint(&line, "]")
			}
			fmt.sbprint(&line, ")")
		}
		if any { fmt.printfln("AUTOPLAY minute %d sites %d:%s", minute, p, strings.to_string(line)) }
		// The spots reserved while their trees are cleared.
		plans := strings.builder_make(context.temp_allocator)
		for c in economy.clearings {
			if c.player != p { continue }
			fmt.sbprintf(&plans, " house%d@%d,%d(%.0fs)", c.house, c.x, c.y, economy.seconds - c.since)
		}
		if strings.builder_len(plans) > 0 { fmt.printfln("AUTOPLAY minute %d plans %d:%s", minute, p, strings.to_string(plans)) }
	}
}

// autoplay_trace_chain prints, per player, each workshop with inputs: what it
// holds of them, what it made of its product, and each worker's task phase,
// the good in his hands, the good he fetches and from where.
autoplay_trace_chain :: proc(session: ^Job_Session, economy: ^Economy, minute: int) {
	for p in 0 ..< MAX_JOB_PLAYERS {
		line := strings.builder_make(context.temp_allocator)
		any := false
		for &place, w in session.workplaces {
			if place.player != p || place.destroyed || place.building || w >= len(economy.stocks) { continue }
			stock := &economy.stocks[w]
			if stock.incoming == {} || stock.outgoing == {} { continue }
			any = true
			fmt.sbprintf(&line, " %s(%d,%d", place.name, place.x, place.y)
			for good in stock.incoming { fmt.sbprintf(&line, " in%d=%d", good, stock_units(stock, good)) }
			for good in stock.outgoing { fmt.sbprintf(&line, " out%d=%d made=%d", good, stock_units(stock, good), stock.made[good] / 10) }
			for &walker in economy.pool.walkers {
				if walker.dead || walker.settler < 0 || walker.settler >= len(session.settlers) || session.settlers[walker.settler].workplace != w { continue }
				entry := &session.settlers[walker.settler]
				fmt.sbprintf(&line, " [%d %v %v carry=%d good=%d src=%d", walker.settler, walker.task.role, walker.task.phase, walker.task.carry, walker.task.good, walker.task.source)
				if walker.task.phase == .Need_Walk || walker.task.phase == .Need_Act {
					fmt.sbprintf(&line, " need=%v/%v house=%d timer=%.0f", walker.task.need, walker.task.need_stage, walker.task.need_house, walker.task.timer)
				}
				p := needs_profile(session, walker.settler)
				fmt.sbprintf(&line, " f=%d s=%d conv=%d/%d rel=%d/%d", entry.needs.food, entry.needs.sleep, entry.needs.social[.Conversation], social_threshold(&economy.needs.config, p, .Conversation), entry.needs.social[.Religion], social_threshold(&economy.needs.config, p, .Religion))
				fmt.sbprint(&line, "]")
			}
			fmt.sbprint(&line, ")")
		}
		if any { fmt.printfln("AUTOPLAY minute %d chain %d:%s", minute, p, strings.to_string(line)) }
	}
}

// autoplay_trace_bread_sites prints where a script player's bakeries and
// wells stand against his mills: each one's door's cell steps to the nearest
// mill door, and how ai_place found its site (pass, the centre's house or
// cell; Script_Place_Note), houses and sites alike.
autoplay_trace_bread_sites :: proc(view: ^Player_View, ai: ^Computer_Player, minute: int) {
	if ai == nil || ai.name != "script" || ai.memory == nil { return }
	sa := (^Script_Ai)(ai.memory)
	mills := make([dynamic][2]int, context.temp_allocator)
	for &h in view.houses {
		if ai_bread_role(ai_menu_row(view, h.house)) != .Mill { continue }
		if x, y, ok := player_view_door(view, h.workplace); ok { append(&mills, [2]int{x, y}) }
	}
	line := strings.builder_make(context.temp_allocator)
	report :: proc(line: ^strings.Builder, view: ^Player_View, sa: ^Script_Ai, mills: [][2]int, name: string, house: int, at, door: [2]int, site: bool) {
		near := -1
		for m in mills { if d := cell_steps(door[0], door[1], m[0], m[1]); near < 0 || d < near { near = d } }
		fmt.sbprintf(line, " %s%s@%d,%d mill=%d", site ? "site:" : "", name, at[0], at[1], near)
		#reverse for &n in sa.places {
			if n.house != house || n.at != at { continue }
			from := "?"
			for &h in view.houses {
				if x, y, ok := player_view_door(view, h.workplace); ok && x == n.from[0] && y == n.from[1] { from = h.name; break }
			}
			fmt.sbprintf(line, " pass%d centre%d=%s", n.pass, n.centre, from)
			break
		}
	}
	for &h in view.houses {
		role := ai_bread_role(ai_menu_row(view, h.house))
		if role != .Bakery && role != .Well { continue }
		x, y, _ := player_view_door(view, h.workplace)
		report(&line, view, sa, mills[:], h.name, h.house, {h.x, h.y}, {x, y}, false)
	}
	for &s in view.sites {
		row := ai_menu_row(view, s.house)
		role := ai_bread_role(row)
		if role != .Bakery && role != .Well { continue }
		x, y := player_view_site_door(view, s.house, s.x, s.y)
		report(&line, view, sa, mills[:], row.name, s.house, {s.x, s.y}, {x, y}, true)
	}
	fmt.printfln("AUTOPLAY minute %d player %d bread sites: mills %d%s", minute, view.player, len(mills), strings.to_string(line))
}

// autoplay_trace_home_sites prints each dwelling site a script player placed
// since the last call, once: where, the walk from his nearest store's door to
// its door, and how ai_place found it (pass 0/1 the rings round the doors,
// 2 the search past them; the door it searched round and the cells from it).
autoplay_trace_home_sites :: proc(view: ^Player_View, ai: ^Computer_Player, seen: ^int, minute: int) {
	if ai == nil || ai.name != "script" || ai.memory == nil { return }
	sa := (^Script_Ai)(ai.memory)
	stores := make([dynamic][2]int, context.temp_allocator)
	for &h in view.houses {
		if h.kind != .Storage { continue }
		if x, y, ok := player_view_door(view, h.workplace); ok { append(&stores, [2]int{x, y}) }
	}
	for seen^ < len(sa.places) {
		n := sa.places[seen^]
		seen^ += 1
		row := ai_menu_row(view, n.house)
		if row == nil || row.kind != .Dwelling { continue }
		dx, dy := player_view_site_door(view, n.house, n.at[0], n.at[1])
		walk := -1
		for s in stores {
			steps, width := ai_walk_from(sa, view, s[0], s[1])
			if d := ai_site_steps(view, steps, width, n.house, n.at[0], n.at[1]); d >= 0 && (walk < 0 || d < walk) { walk = d }
		}
		from := "?"
		for &h in view.houses {
			if x, y, ok := player_view_door(view, h.workplace); ok && x == n.from[0] && y == n.from[1] { from = h.name; break }
		}
		fmt.printfln("AUTOPLAY minute %d player %d home site: %s@%d,%d store walk %d of %d stores; pass %d centre %s@%d,%d cells %d", minute, view.player, row.name, n.at[0], n.at[1], walk, len(stores), n.pass, from, n.from[0], n.from[1], cell_steps(dx, dy, n.from[0], n.from[1]))
		if n.pass == 2 { autoplay_probe_home_beyond(view, sa, row, n) }
	}
}

// autoplay_probe_home_beyond: for a dwelling placed past the rings
// (ai_search_beyond), every anchor in the rings it searched whose walk from
// the centre is shorter than the placed site's and passes the detour rule,
// sorted by the first of ai_find_site's checks it fails: a hostile building
// or soldier within SCRIPT_HOSTILE_KEEP, another tribe's building within
// SCRIPT_HOSTILE_KEEP, a farm's field, the build check (by refusal), or none.
// Prints each reason's count and nearest cell.
autoplay_probe_home_beyond :: proc(view: ^Player_View, sa: ^Script_Ai, row: ^Player_Menu_House, n: Script_Place_Note) {
	cx, cy := n.from[0], n.from[1]
	steps, width := ai_walk_from(sa, view, cx, cy)
	if steps == nil { return }
	placed := ai_site_steps(view, steps, width, n.house, n.at[0], n.at[1])
	farms := make([dynamic][2]int, context.temp_allocator)
	ai_farm_spots(view, &farms)
	keep := max(ai_site_keep(view, row), SCRIPT_HOSTILE_KEEP)
	Why :: struct {
		count:   int,
		walk:    int,
		x, y:    int,
	}
	whys := make(map[string]Why, allocator = context.temp_allocator)
	note :: proc(whys: ^map[string]Why, reason: string, walk, x, y: int) {
		w := whys[reason] or_else Why{walk = max(int)}
		w.count += 1
		if walk < w.walk { w.walk, w.x, w.y = walk, x, y }
		whys[reason] = w
	}
	for r in SCRIPT_SITE_REACH + 1 ..= max(placed, SCRIPT_SITE_REACH + 1) {
		for dy in -r ..= r {
			edge := abs(dy) == r
			for dx := -r; dx <= r; dx += edge || dx == r ? 1 : 2 * r {
				ax, ay := cx + dx, cy + dy
				if ax < 0 || ay < 0 { continue }
				if _, _, sx, sy := ground_cell_point(ax, ay); sx != 0 || sy != 0 { continue }
				walk := ai_site_steps(view, steps, width, n.house, ax, ay)
				if walk < 0 || walk >= placed { continue }
				switch {
				case walk > SCRIPT_DETOUR_FACTOR * r + SCRIPT_DETOUR_SLACK: note(&whys, "detour", walk, ax, ay)
				case ai_near_hostile(view, ax, ay, keep):              note(&whys, "hostile", walk, ax, ay)
				case ai_near_foreign(view, ax, ay, SCRIPT_HOSTILE_KEEP): note(&whys, "foreign", walk, ax, ay)
				case len(farms) > 0 && ai_on_field(view, n.house, farms[:], ax, ay, SCRIPT_FIELD_RANGE): note(&whys, "field", walk, ax, ay)
				case:
					refusal := player_view_check_place(view, n.house, ax, ay, false)
					note(&whys, refusal == .None ? "OPEN" : fmt.tprintf("place:%v", refusal), walk, ax, ay)
				}
			}
		}
	}
	b := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&b, "AUTOPLAY home probe: placed walk %d keep %d; nearer anchors by first failed check:", placed, keep)
	for reason, w in whys { fmt.sbprintf(&b, " %s %d (nearest %d,%d walk %d)", reason, w.count, w.x, w.y, w.walk) }
	fmt.println(strings.to_string(b))
}

// autoplay_trace_bread prints a player's bread ladder: the men who could take
// the miller's and the baker's trade (a farmer master, a miller master), where
// they work, the farm, mill, well and bakery (workers/places, sites), and the
// food made so far from game, fish and berries against bread.
autoplay_trace_bread :: proc(view: ^Player_View, minute: int) {
	line := strings.builder_make(context.temp_allocator)
	ladder := [?]int{15, 61, 18, 62}
	for job in ladder {
		holders, working := 0, 0
		fmt.sbprintf(&line, " can%d=", job)
		at := strings.builder_make(context.temp_allocator)
		for &s in view.settlers {
			if s.job != job && !job_set_has(s.trades, job) { continue }
			holders += 1
			place := "free"
			if s.studying { place = "study" } else if s.workplace >= 0 {
				if h := ai_house(view, s.workplace); h != nil { place = h.name }
				working += 1
			}
			fmt.sbprintf(&at, "%s%s%s", strings.builder_len(at) > 0 ? "," : "", s.job == job ? "*" : "", place)
		}
		fmt.sbprintf(&line, "%d[%s]", holders, strings.to_string(at))
	}
	names := [?]string{"farmer_tent", "miller_house", "fountain_tent", "baker_house"}
	for name in names {
		fmt.sbprintf(&line, " %s=", name)
		for &h in view.houses {
			if h.name != name { continue }
			fmt.sbprintf(&line, "%d/%d,", h.workers, h.places)
			// An empty house: where the men who could take it are.
			if h.workers > 0 { continue }
			fmt.sbprint(&line, "who[")
			for &s in view.settlers {
				if !s.takes_workplace { continue }
				if job, _ := ai_trade_for(&s, h.jobs); job < 0 { continue }
				place := "free"
				if s.studying { place = "study" } else if s.workplace >= 0 {
					if w := ai_house(view, s.workplace); w != nil { place = w.name }
					if s.slot != .Worker { place = fmt.tprintf("%s:%v", place, s.slot) }
				}
				fmt.sbprintf(&line, "%s,", place)
			}
			fmt.sbprint(&line, "]")
		}
		for &s in view.sites { if s.name == name { fmt.sbprint(&line, "site,") } }
	}
	ground, bread, ground_men := 0, 0, 0
	for &h in view.houses {
		if !ai_makes_food(&h) { continue }
		if h.stock.incoming == {} { ground += h.stock.made[GOOD_FOOD] / 10; ground_men += h.workers } else { bread += h.stock.made[GOOD_FOOD] / 10 }
	}
	fmt.sbprintf(&line, " ground_food=%d ground_men=%d bread=%d", ground, ground_men, bread)
	// Each fisher's tent: fish seen from the tent (6 steps) and from the door
	// (the fisher's own reach), what it has made, and its workers.
	for &h in view.houses {
		if resource, has := ai_food_resource(ai_menu_row(view, h.house)).?; !has || resource != .Fish { continue }
		dx, dy, _ := player_view_door(view, h.workplace)
		fmt.sbprintf(&line, " fish@%d,%d(near6=%v door13=%v made=%d w=%d)", h.x, h.y,
			player_view_resource_near(view, .Fish, h.x, h.y, SCRIPT_FISH_RANGE),
			player_view_resource_near(view, .Fish, dx, dy, SCRIPT_FISH_REACH), h.stock.made[GOOD_FOOD] / 10, h.workers)
	}
	fmt.printfln("AUTOPLAY minute %d bread %d:%s", minute, view.player, strings.to_string(line))
}

// autoplay_trace_ground prints each gatherer house of a script player (food
// from animals, or a good from the land): workers/places, and the seconds since
// its ground was last seen live (dead past ground-memory). A dead one adds what
// it holds of its products and each worker's task phase and the good in his
// hands (what keeps demolish-exhausted waiting).
autoplay_trace_ground :: proc(view: ^Player_View, ai: ^Computer_Player, session: ^Job_Session, economy: ^Economy, minute: int) {
	if ai.name != "script" || ai.memory == nil { return }
	a := (^Script_Ai)(ai.memory)
	line := strings.builder_make(context.temp_allocator)
	for &h in view.houses {
		since := -1.0
		for g in a.ground { if g.workplace == h.workplace { since = view.seconds - g.seen } }
		for g in a.land { if g.workplace == h.workplace { since = view.seconds - g.seen } }
		if since < 0 { continue }
		dead := since > f64(a.sn[.Ground_Memory])
		fmt.sbprintf(&line, " %s@%d,%d(%d/%d %s%.0f", h.name, h.x, h.y, h.workers, h.places, dead ? "DEAD " : "", since)
		if dead && h.workplace < len(economy.stocks) {
			stock := &economy.stocks[h.workplace]
			for good in stock.outgoing { fmt.sbprintf(&line, " out%d=%d.%d", good, stock.tenths[good] / 10, stock.tenths[good] % 10) }
			// A land gatherer's good: the nearest placement giving it, in cell
			// steps from the door, and how many its men's walked reach holds.
			if good, land := ai_land_house(view, &h); land && good >= 0 {
				dx, dy, has_door := player_view_door(view, h.workplace)
				if !has_door { dx, dy = h.x, h.y }
				nearest := -1
				field := &economy.resources
				for i in economy.resource_list {
					element := field.element[i]
					if element < 0 || !resource_gives(field, int(element), good) { continue }
					if d := cell_steps(dx, dy, int(field.x[i]), int(field.y[i])); nearest < 0 || d < nearest { nearest = d }
				}
				spots := make([dynamic][2]int, context.temp_allocator)
				player_view_land_spots(view, good, dx, dy, SCRIPT_GATHER_SEARCH, &spots)
				fmt.sbprintf(&line, " door=%d,%d nearest=%d reach=%d", dx, dy, nearest, len(spots))
			}
			for &walker in economy.pool.walkers {
				if walker.dead || walker.settler < 0 || walker.settler >= len(session.settlers) || session.settlers[walker.settler].workplace != h.workplace { continue }
				fmt.sbprintf(&line, " [%d %v carry=%d]", walker.settler, walker.task.phase, walker.task.carry)
			}
		}
		fmt.sbprint(&line, ")")
	}
	fmt.printfln("AUTOPLAY minute %d ground %d:%s", minute, view.player, strings.to_string(line))
}

// autoplay_trace_menu prints a player's building materials (held/fetchable),
// the placement refusals so far, and each build-window row that fails a
// test: unaffordable (the slots short), unsupplied or unstaffed.
autoplay_trace_menu :: proc(view: ^Player_View, ai: ^Computer_Player, minute: int) {
	line := strings.builder_make(context.temp_allocator)
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		good := CONSTRUCTION_SLOT_GOODS[slot]
		fetchable := player_view_fetchable(view, good)
		fmt.sbprintf(&line," %d:%d/%d", good, view.goods[good], fetchable)
	}
	// Houses torn down for a tent's pelt (ai_pelt_salvage): how many, the last
	// one's anchor and time, and the pelt placements lying by it; the pelts
	// refunded on the map so far, all players.
	if ai != nil && ai.name == "script" && ai.memory != nil {
		sa := (^Script_Ai)(ai.memory)
		if sa.pelt_salvaged > 0 {
			refunded := 0
			if economy := view.place_world.economy; economy != nil { refunded = economy.counts.refunded[GOOD_PELT] }
			spot := sa.pelt_salvage_spot
			fmt.sbprintf(&line, " salvage=%d@%v/%.0f lying=%d refunded4=%d", sa.pelt_salvaged, spot, sa.pelt_salvage_at, player_view_goods_lying(view, GOOD_PELT, spot[0], spot[1], SCRIPT_SALVAGE_REACH), refunded)
		}
	}
	free := 0
	for &s in view.settlers { if ai_free(&s) { free += 1 } }
	merchants, could, stores := 0, 0, 0
	for &s in view.settlers {
		if s.job == JOB_MERCHANT { merchants += 1 } else if job_set_has(s.trades, JOB_MERCHANT) { could += 1 }
	}
	for &h in view.houses { if h.kind == .Storage { stores += 1 } }
	fmt.sbprintf(&line, " free=%d stores=%d merchants=%d/%d", free, stores, merchants, could)
	// Huntable animals by walking-free distance from his store: within 20,
	// 21-40, 41-80 and beyond, and how many of them stand near an enemy.
	if economy := view.place_world.economy; economy != nil && economy.has_world {
		if cx, cy, ok := ai_centre(view); ok {
			bands: [4]int
			unsafe := 0
			for &animal in economy.animals.animals {
				if animal.state == .Gone || !animal_huntable(&economy.animals, &animal) { continue }
				x, y := animal_cell(&animal)
				d := cell_steps(cx, cy, x, y)
				bands[d <= 20 ? 0 : d <= 40 ? 1 : d <= 80 ? 2 : 3] += 1
				if economy_near_enemy(economy, view.player, x, y) { unsafe += 1 }
			}
			fmt.sbprintf(&line, " game=%v near_enemy=%d", bands, unsafe)
		}
	}
	fmt.sbprint(&line, " |")
	if ai.name == "script" && ai.memory != nil {
		sa := (^Script_Ai)(ai.memory)
		// The give-births gates: food healthy, the staffed food capacity against
		// the people (soldiers included) and the births ordered, and what keeps
		// each woman from a birth.
		women, homeless, single, barren, ordered, low_pantry, ready := 0, 0, 0, 0, 0, 0, 0
		for &s in view.settlers {
			if !s.adult || !s.female { continue }
			women += 1
			switch {
			case !s.has_home: homeless += 1
			case !s.has_partner: single += 1
			case !s.fertile: barren += 1
			case s.birth_order != 0: ordered += 1
			case:
				home := ai_house(view, s.home)
				if home == nil || stock_units(&home.stock, GOOD_FOOD) < sa.sn[.Birth_Pantry] { low_pantry += 1 } else { ready += 1 }
			}
		}
		// The soldiers who could rise a rank while a barracks holds the gold,
		// by what keeps ai_beer from sending them.
		gold := 0
		for &h in view.houses { if h.kind == .Barracks { gold = max(gold, stock_units(&h.stock, GOOD_GOLD)) } }
		if gold >= 2 {
			on_kit, stationed, inside, errand, unfit, army, free := 0, 0, 0, 0, 0, 0, 0
			// Each unfit one's job, food and sleep bars and whether his needs
			// are tracked.
			unfit_list := strings.builder_make(context.temp_allocator)
			for &s in view.settlers {
				if _, ok := ai_promotion(s.job); !ok || s.class != .Soldier { continue }
				switch {
				case ai_on_kit(sa, s.settler): on_kit += 1
				case s.workplace >= 0: stationed += 1
				case s.inside: inside += 1
				case s.errand != .None: errand += 1
				case s.needs[.Food] < SCRIPT_KIT_FIT || s.needs[.Sleep] < SCRIPT_KIT_FIT:
					unfit += 1
					fmt.sbprintf(&unfit_list, " %d:%d/%d%s", s.job, s.needs[.Food], s.needs[.Sleep], s.tracked ? "" : "u")
				case ai_in_army(sa, s.settler): army += 1
				case: free += 1
				}
			}
			fmt.sbprintf(&line, " promote: gold=%d on_kit=%d stationed=%d inside=%d errand=%d unfit=%d[%s] army=%d free=%d |", gold, on_kit, stationed, inside, errand, unfit, strings.to_string(unfit_list), army, free)
		}
		// The army getting ready: its soldiers still to sleep, to eat, and ready,
		// and the seconds since it formed.
		if w := &sa.war; w.active && w.preparing {
			sleep, eat, ready := 0, 0, 0
			for &warrior in w.soldiers {
				switch warrior.prep {
				case .Sleep: sleep += 1
				case .Eat: eat += 1
				case .Ready: ready += 1
				}
			}
			fmt.sbprintf(&line, " prep: target=%d sleep=%d eat=%d ready=%d age=%.0f |", w.target, sleep, eat, ready, view.seconds - w.prep_since)
		}
		// The army out: its target, rally point, middle, the soldiers within 4
		// cells of the rally point, the most tries, the walks ordered and refused.
		if w := &sa.war; w.active && !w.preparing {
			cx, cy, there, tries := 0, 0, 0, 0
			for &warrior in w.soldiers {
				if s := ai_settler(view, warrior.settler); s != nil {
					cx += s.x
					cy += s.y
					if max(abs(s.x - w.rally[0]), abs(s.y - w.rally[1])) <= SCRIPT_WAR_GROUP { there += 1 }
				}
				tries = max(tries, warrior.tries)
			}
			if n := len(w.soldiers); n > 0 { cx, cy = cx / n, cy / n }
			fmt.sbprintf(&line, " war: target=%d rally=%v(%v) middle=%d,%d there=%d/%d tries=%d marches=%d/%d attacks=%d |", w.target, w.rally, w.has_rally, cx, cy, there, len(w.soldiers), tries, sa.marches, sa.marches_refused, sa.attacks)
		}
		// pursue-kit: the warrior decided on, and the step its latest pass took.
		// None decided (no kit within reach, or before the first pass): target=none.
		if sa.kit.chosen || sa.kit.last_pass > 0 {
			target := sa.kit.chosen ? fmt.tprintf("%v", sa.kit.target) : "none"
			// age: seconds since pursue-kit last ran (it waits while food is
			// short; the step shown is then that old).
			fmt.sbprintf(&line, " kit: target=%s step=%v house=%s good=%d picks=%d stalls=%d age=%.0f", target, sa.kit.step, sa.kit.house, sa.kit.good, sa.kit.picks, sa.kit.stalls, view.seconds - sa.kit.last_pass)
			if sa.kit.step == .Refused { fmt.sbprintf(&line, " refusal=%v", sa.kit.refusal) }
			// Why each kit was out of reach at the latest draw.
			for option in SCRIPT_KITS {
				if w := sa.kit.why[option]; w.fail != .None { fmt.sbprintf(&line, " out_%v=%v:%d", option, w.fail, w.good) }
			}
			fmt.sbprint(&line, " |")
		}
		fmt.sbprintf(&line, " births: healthy=%v capacity=%d people=%d ordered=%d women=%d homeless=%d single=%d barren=%d pending=%d pantry_low=%d ready=%d |", ai_food_healthy(sa, view), ai_staffed_capacity(sa, view), len(view.settlers), ai_births_ordered(view), women, homeless, single, barren, ordered, low_pantry, ready)
		for &row in view.menu {
			short := ""
			if !ai_affordable(view, &row) { short = "unaffordable" }
			else if row.kind == .Workshop && !ai_supplied(view, &row) { short = "unsupplied" }
			else if row.kind == .Workshop && !ai_can_staff(sa, view, &row) { short = "unstaffed" }
			else if ai_retrying(sa, view, row.house) { short = "retrying" }
			if short == "unaffordable" {
				fmt.sbprintf(&line, " %s:%s%v", row.name, short, row.needed)
			} else if short != "" {
				fmt.sbprintf(&line, " %s:%s", row.name, short)
			}
			// Any row waiting after a failed search: what the preview says
			// on the lattice anchors within the far reach.
			if short == "retrying" {
				cx, cy, _ := ai_centre(view)
				if x, y, ok := ai_store_door(view); ok { cx, cy = x, y }
				counts: [Command_Refusal]int
				// The first legal anchors, with their steps from the store's door.
				legal := strings.builder_make(context.temp_allocator)
				legal_n := 0
				for dy in -SCRIPT_FAR_REACH ..= SCRIPT_FAR_REACH {
					for dx in -SCRIPT_FAR_REACH ..= SCRIPT_FAR_REACH {
						if _, _, sx, sy := ground_cell_point(cx + dx, cy + dy); sx != 0 || sy != 0 { continue }
						refusal := player_view_check_place(view, row.house, cx + dx, cy + dy)
						counts[refusal] += 1
						if refusal == .None && legal_n < 8 {
							legal_n += 1
							fmt.sbprintf(&legal, " %d,%d(%d)", cx + dx, cy + dy, cell_steps(cx, cy, cx + dx, cy + dy))
						}
					}
				}
				// With the trees counted as cleared (where a reservation may go).
				clear_n := 0
				clear_legal := strings.builder_make(context.temp_allocator)
				for dy in -SCRIPT_SITE_REACH ..= SCRIPT_SITE_REACH {
					for dx in -SCRIPT_SITE_REACH ..= SCRIPT_SITE_REACH {
						if _, _, sx, sy := ground_cell_point(cx + dx, cy + dy); sx != 0 || sy != 0 { continue }
						if player_view_check_place(view, row.house, cx + dx, cy + dy, clear_trees = true) != .None { continue }
						clear_n += 1
						if clear_n <= 8 { fmt.sbprintf(&clear_legal, " %d,%d", cx + dx, cy + dy) }
					}
				}
				fmt.sbprint(&line, "[")
				for n, r in counts { if n > 0 { fmt.sbprintf(&line, "%v=%d ", r, n) } }
				if legal_n > 0 { fmt.sbprintf(&line, "legal:%s ", strings.to_string(legal)) }
				fmt.sbprintf(&line, "treeless(20)=%d:%s ", clear_n, strings.to_string(clear_legal))
				// The nearest anchor the preview accepts, out to twice the reach.
				nearest := -1
				for r in SCRIPT_FAR_REACH + 1 ..= 2 * SCRIPT_FAR_REACH {
					for dy in -r ..= r {
						for dx in -r ..= r {
							if max(abs(dx), abs(dy)) != r { continue }
							if player_view_check_place(view, row.house, cx + dx, cy + dy) == .None { nearest = r; break }
						}
						if nearest >= 0 { break }
					}
					if nearest >= 0 { break }
				}
				fmt.sbprintf(&line, "beyond=%d]", nearest)
			}
			// A land gatherer waiting after a failed search: its good's spots
			// within the far reach, the free sites in the near and far rings,
			// and those with SCRIPT_LAND_ENOUGH of the good in reach.
			if good, gathers := player_view_land_good(view, &row); short == "retrying" && gathers {
				cx, cy, _ := ai_centre(view)
				if x, y, ok := ai_store_door(view); ok { cx, cy = x, y }
				spots := make([dynamic][2]int, context.temp_allocator)
				player_view_land_spots(view, good, cx, cy, SCRIPT_FAR_REACH + SCRIPT_LAND_RANGE, &spots)
				free, fed, nearest := 0, 0, max(int)
				for dy in -SCRIPT_FAR_REACH ..= SCRIPT_FAR_REACH {
					for dx in -SCRIPT_FAR_REACH ..= SCRIPT_FAR_REACH {
						if player_view_check_place(view, row.house, cx + dx, cy + dy) != .None { continue }
						free += 1
						n := 0
						for p in spots {
							d := cell_steps(cx + dx, cy + dy, p[0], p[1])
							nearest = min(nearest, d)
							if d <= SCRIPT_LAND_RANGE { n += 1 }
						}
						if n >= SCRIPT_LAND_ENOUGH { fed += 1 }
					}
				}
				fmt.sbprintf(&line, "(spots=%d free=%d fed=%d nearest=%d", len(spots), free, fed, nearest)
				fmt.sbprint(&line, ")")
			}
		}
		fmt.sbprintf(&line, " | refused=%v path=%v food_wanted=%v", sa.refused, sa.path_refused, ai_food_wanted(sa, view))
		if sa.sn[.Outposts] > 0 {
			o := &sa.outpost
			fmt.sbprintf(&line, " outpost: active=%v target=%v walker=%d placed=%d failed=%d", o.active, o.target, o.walker, sa.outposts, len(sa.outpost_failed))
			if w := ai_settler(view, o.walker); o.active && w != nil { fmt.sbprintf(&line, " walker_at=%d,%d", w.x, w.y) }
			if row := ai_menu_row(view, o.house); row != nil { fmt.sbprintf(&line, " for=%s", row.name) }
			far := make([dynamic][2]int, context.temp_allocator)
			ai_far_gatherers(view, &far)
			fmt.sbprintf(&line, " far_gatherers=%v pending=%v", far[:], ai_outpost_pending(sa, view))
			// Why no store goes beside the first far gatherer.
			if len(far) > 0 {
				if row := ai_store_row(view); row == nil {
					fmt.sbprint(&line, " no_store_row")
				} else {
					counts: [Command_Refusal]int
					g := far[0]
					for dy in -SCRIPT_SITE_REACH ..= SCRIPT_SITE_REACH {
						for dx in -SCRIPT_SITE_REACH ..= SCRIPT_SITE_REACH {
							x, y := g[0] + dx, g[1] + dy
							if _, _, sx, sy := ground_cell_point(x, y); sx != 0 || sy != 0 { continue }
							counts[player_view_check_place(view, row.house, x, y)] += 1
						}
					}
					fmt.sbprintf(&line, " store=%s afford=%v at_first=", row.name, ai_affordable(view, row))
					for n, refusal in counts { if n > 0 { fmt.sbprintf(&line, "%v:%d,", refusal, n) } }
				}
			}
			for &row in view.menu {
				if !ai_retrying(sa, view, row.house) || !ai_gatherer_row(view, &row) { continue }
				fmt.sbprintf(&line, " %s(afford %v staff %v detach %v)", row.name, ai_affordable(view, &row), ai_can_staff(sa, view, &row), ai_detachable_for(sa, view, row.jobs))
			}
			// Why the gatherer's site does not go down while the walker stands
			// there.
			if w := ai_settler(view, o.walker); o.active && w != nil && cell_steps(w.x, w.y, o.target[0], o.target[1]) <= SCRIPT_OUTPOST_REACH {
				if row := ai_menu_row(view, o.house); row == nil {
					fmt.sbprint(&line, " no_row")
				} else {
					counts: [Command_Refusal]int
					for dy in -SCRIPT_OUTPOST_REACH ..= SCRIPT_OUTPOST_REACH {
						for dx in -SCRIPT_OUTPOST_REACH ..= SCRIPT_OUTPOST_REACH {
							x, y := o.target[0] + dx, o.target[1] + dy
							if _, _, sx, sy := ground_cell_point(x, y); sx != 0 || sy != 0 { continue }
							counts[player_view_check_place(view, row.house, x, y)] += 1
						}
					}
					fmt.sbprintf(&line, " affordable=%v sites=%d place=", ai_affordable(view, row), len(view.sites))
					for n, refusal in counts { if n > 0 { fmt.sbprintf(&line, "%v:%d,", refusal, n) } }
				}
			}
			// Each store's food and what a merchant fills it to; each
			// merchant's visits and load.
			if economy := view.place_world.economy; economy != nil {
				for &h in view.houses {
					if h.kind != .Storage { continue }
					fmt.sbprintf(&line, " store%d(food %d need %d out=%v)", h.workplace, stock_units(&h.stock, GOOD_FOOD), store_need(&h.stock, GOOD_FOOD), ai_is_outpost(view, &h))
				}
				for &s in view.settlers {
					if s.job != JOB_MERCHANT || s.settler >= len(economy.merchants) { continue }
					m := &economy.merchants[s.settler]
					fmt.sbprintf(&line, " merchant%d(posts %v visits %d cart %d)", s.settler, m.posts, m.visits, merchant_cart_used(m))
				}
			}
		}
	}
	fmt.printfln("AUTOPLAY minute %d menu %d:%s", minute, view.player, strings.to_string(line))
}

// computer_player_make makes the named computer player: noop (the baseline),
// refuse (only refused orders) or script (computer_script.odin, with its
// variants below).
computer_player_make :: proc(name: string, player: int, seed: u32) -> (Computer_Player, bool) {
	switch name {
	case "", "noop": return computer_player_noop(player, seed), true
	case "refuse": return computer_player_refuse(player, seed), true
	case "script": return computer_player_script(player, seed)
	}
	// script:PATH plays another script file.
	if strings.has_prefix(name, "script:") { return computer_player_script(player, seed, name[len("script:"):]) }
	// script+NAME=VALUE+... plays the default script with those strategic
	// numbers set at the start (ablations: script+fish-teardown=0).
	if strings.has_prefix(name, "script+") {
		ai, ok := computer_player_script(player, seed)
		if !ok { return ai, false }
		a := (^Script_Ai)(ai.memory)
		for part in strings.split(name[len("script+"):], "+", context.temp_allocator) {
			eq := strings.index_byte(part, '=')
			if eq < 0 { destroy_computer_player(&ai); return {}, false }
			value, value_ok := strconv.parse_int(part[eq + 1:])
			known := false
			for sn in Script_Sn {
				if SCRIPT_SN_NAMES[sn] == part[:eq] && value_ok { a.sn[sn] = value; known = true }
			}
			if !known { destroy_computer_player(&ai); return {}, false }
		}
		return ai, true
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
		fmt.eprintfln("AUTOPLAY unknown computer player %q (noop, refuse, script, script:PATH, script+NAME=VALUE)", options.ai)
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
	defer viewer_destroy_moves(&viewer)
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
	if options.trace_fish != "" {
		// The ground the fishermen see: water cells, cells off buildable ground
		// that are not water (the border, cliffs), and the water bodies.
		grid := &economy.grid
		water, unbuildable, bodies := 0, 0, 0
		for flags in grid.flags {
			if flags & WALK_WATER != 0 { water += 1 } else if flags & WALK_UNBUILDABLE != 0 { unbuildable += 1 }
		}
		for kind in economy.regions.kind { if kind == REGION_WATER { bodies += 1 } }
		fmt.printfln("AUTOPLAY fish ground: %d water cells in %d bodies, %d cells off buildable ground that are not water", water, bodies, unbuildable)
	}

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
	if options.truce_soldiers > 0 && combat_rules != nil {
		combat_rules.peace_soldiers = options.truce_soldiers
		fmt.printfln("AUTOPLAY truce lasts until a player has %d soldiers", options.truce_soldiers)
	}
	truce_reported := false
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
	if options.has_watch { autoplay_watch(&viewer, options, 0, true) }
	// The road layer at the start, against which the run's new roads are found.
	start_roads: []u8
	if options.capture_roads != "" { start_roads = slice.clone(economy.roads) }
	defer delete(start_roads)
	home_traced: [MAX_JOB_PLAYERS]int
	fish_trace: Fish_Trace
	defer { delete(fish_trace.last); delete(fish_trace.pictured) }
	gather: Gather_Trace
	defer gather_trace_destroy(&gather)
	walkers: Road_Walkers
	defer road_walkers_destroy(&walkers)

	think_steps := int(COMPUTER_THINK_SECONDS * 60)
	total_steps := options.minutes * AUTOPLAY_STEPS_PER_MINUTE
	run_start := time.tick_now()
	viewer.sim_running = true
	battle_best := 0
	stacks: Soldier_Stacks
	defer {
		delete(stacks.last_cell)
		delete(stacks.last_shared)
	}
	if options.api_port > 0 { game_api_start(&viewer.api, options.api_port) }
	defer game_api_stop(&viewer.api)
	for step in 1 ..= total_steps {
		free_all(context.temp_allocator)
		viewer_sim_step(&viewer)
		// Once a game second, between steps (read-only).
		if step % 60 == 0 {
			game_api_poll(&viewer.api, &viewer, players[:])
			autoplay_sample_stacks(&viewer, &stacks, f64(step) / 60)
			if step % (10 * AUTOPLAY_STEPS_PER_MINUTE) == 0 { autoplay_print_stacks(&stacks, fmt.tprintf("minute %d", step / AUTOPLAY_STEPS_PER_MINUTE)) }
		}
		if combat_state != nil && combat_state.peace_over && !truce_reported {
			truce_reported = true
			at := int(combat_state.peace_ended_at)
			fmt.printfln("AUTOPLAY truce over at %d:%02d: player %d has %d soldiers", at / 60, at % 60, combat_state.peace_leader, combat_state.peace_most)
		}
		if options.trace_fish != "" {
			minute := step / AUTOPLAY_STEPS_PER_MINUTE
			autoplay_trace_fish(&viewer, &fish_trace, options.trace_fish, minute, step % (10 * AUTOPLAY_STEPS_PER_MINUTE) == 0)
		}
		if step % think_steps == 0 {
			for p in 0 ..< MAX_JOB_PLAYERS {
				if !present[p] { continue }
				player_view_build(&view, p, session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
				if options.capture_roads != "" { autoplay_road_walkers_sample(&walkers, &view, p) }
				computer_player_turn(&players[p], &view, autoplay_apply, &viewer)
				if options.trace_sites {
					autoplay_trace_recruit_orders(&players[p], &view, session, economy)
					autoplay_trace_home_sites(&view, &players[p], &home_traced[p], step / AUTOPLAY_STEPS_PER_MINUTE)
				}
				if options.capture_roads != "" {
					autoplay_gather_refresh(&gather, &view)
					autoplay_road_walkers_trace(&walkers, &view, economy, &players[p], p, step / AUTOPLAY_STEPS_PER_MINUTE)
				}
			}
		}
		if options.capture_roads != "" && step % AUTOPLAY_GATHER_SAMPLE_STEPS == 0 { autoplay_gather_sample(&gather, economy, session) }
		if options.capture_battles != "" && step % (AUTOPLAY_STEPS_PER_MINUTE / 4) == 0 {
			autoplay_capture_battle(&viewer, &battle_best, options.capture_battles, f64(step) / 60)
		}
		if step % AUTOPLAY_STEPS_PER_MINUTE == 0 {
			minute := step / AUTOPLAY_STEPS_PER_MINUTE
			write_rows(&csv, &hashed, minute, session, economy, present, players[:], &summary)
			if options.capture_roads != "" && minute % 10 == 0 {
				autoplay_trace_roads(economy, session, present, players[:], minute)
			}
			if options.has_watch && (minute % 10 == 0 || step == total_steps) {
				autoplay_watch(&viewer, options, minute, step == total_steps || minute % 60 == 0)
			}
			if options.trace_sites {
				autoplay_trace_needs(session, economy, minute)
				autoplay_trace_sites(session, economy, minute)
				autoplay_trace_chain(session, economy, minute)
				autoplay_trace_animals(economy, minute)
				autoplay_trace_sheep(economy, minute)
				autoplay_trace_shepherds(session, economy, minute)
				for p in 0 ..< MAX_JOB_PLAYERS {
					if !present[p] { continue }
					player_view_build(&view, p, session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
					autoplay_trace_menu(&view, &players[p], minute)
					autoplay_trace_bread(&view, minute)
					autoplay_trace_bread_sites(&view, &players[p], minute)
					autoplay_trace_ground(&view, &players[p], session, economy, minute)
					autoplay_trace_barracks(&view, minute)
				}
			}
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
	autoplay_print_stacks(&stacks, "end")
	if options.capture_farms != "" { autoplay_capture_farms(&viewer, present, options.capture_farms) }
	if options.capture_roads != "" {
		autoplay_capture_roads(&viewer, start_roads, options.capture_roads)
		autoplay_gather_report(&viewer, &gather, players[:], options.capture_roads)
		autoplay_wood_report(&viewer, &gather, options.capture_roads)
	}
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
		for name in ([]string{"Tribe", "SetDiplomacy", "ForbidJob", "ForbidHouse", "AllowHouse", "SetPlayerKind", "AI_UnitLimit", "SetCreatureHome", "SetCreaturePartner", "AI_MainTask_Attack", "AI_MainTask_Defend", "AI_SoldiersDefaultPosition", "AI_MainTask_CreateCreatures"}) {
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
// workers/places, carriers, food in stock) and, for the script player, what it
// ordered and how its economy stands.
autoplay_print_houses :: proc(view: ^Player_View, ai: ^Computer_Player) {
	b := strings.builder_make(context.temp_allocator)
	for &h in view.houses {
		fmt.sbprintf(&b, " %s:%d/%d", h.name, h.workers, h.places)
		if h.carriers > 0 { fmt.sbprintf(&b, "+c%d", h.carriers) }
		if food := stock_units(&h.stock, GOOD_FOOD); food > 0 { fmt.sbprintf(&b, "(food %d)", food) }
	}
	fmt.printfln("AUTOPLAY end houses %d:%s", view.player, strings.to_string(b))
	// His goods over all his houses, by the script's names: what piled up.
	goods := strings.builder_make(context.temp_allocator)
	for good in 0 ..< GOOD_TYPES {
		if view.goods[good] > 0 { fmt.sbprintf(&goods, " %s=%d", SCRIPT_GOOD_NAMES[good], view.goods[good]) }
	}
	fmt.printfln("AUTOPLAY end goods %d:%s", view.player, strings.to_string(goods))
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
		for &s in view.sites { fmt.sbprintf(&sites, " %s(%d,%d builders=%d steps=%d/%d needed=%v delivered=%v used=%v)", s.name, s.x, s.y, s.builders, s.steps, s.build_time, s.needed, s.delivered, s.used) }
		fmt.printfln("AUTOPLAY end sites %d:%s", view.player, strings.to_string(sites))
		// Each building material: all he holds (the view's count) and what a
		// builder can fetch (in stores or offered by a workshop, not promised).
		materials := strings.builder_make(context.temp_allocator)
		for slot in 0 ..< CONSTRUCTION_SLOTS {
			good := CONSTRUCTION_SLOT_GOODS[slot]
			fetchable := player_view_fetchable(view, good)
			fmt.sbprintf(&materials," %d:%d/%d", good, view.goods[good], fetchable)
		}
		fmt.printfln("AUTOPLAY end materials %d (good:held/fetchable):%s refused=%v path_refused=%v", view.player, strings.to_string(materials), sa.refused, sa.path_refused)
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
		if economy := view.place_world.economy; economy != nil && view.player >= 0 && view.player < MAX_JOB_PLAYERS {
			picks := economy.clearing_picks[view.player]
			fmt.printfln("AUTOPLAY end clearing %d: on_spot=%d toward=%d saplings_cut(all)=%d", view.player, picks[0], picks[1], economy.saplings_cut)
		}
		// Food each house made over the game, in whole units.
		made := strings.builder_make(context.temp_allocator)
		if economy := view.place_world.economy; economy != nil {
			total := 0
			for &h in view.houses {
				if h.workplace >= len(economy.stocks) { continue }
				if n := economy.stocks[h.workplace].made[GOOD_FOOD] / 10; n > 0 {
					fmt.sbprintf(&made, " %s@%d,%d=%d", h.name, h.x, h.y, n)
					total += n
				}
			}
			fmt.sbprintf(&made, " total=%d", total)
		}
		fmt.printfln("AUTOPLAY end food made %d:%s", view.player, strings.to_string(made))
		// Each workshop with inputs: workers, what it holds of each input, and
		// what it made of its product.
		chain := strings.builder_make(context.temp_allocator)
		if economy := view.place_world.economy; economy != nil {
			for &h in view.houses {
				if h.workplace >= len(economy.stocks) { continue }
				stock := &economy.stocks[h.workplace]
				if stock.incoming == {} { continue }
				fmt.sbprintf(&chain, " %s(w%d", h.name, h.workers)
				for good in stock.incoming { fmt.sbprintf(&chain, " in%d=%d", good, stock_units(stock, good)) }
				for good in stock.outgoing { fmt.sbprintf(&chain, " out%d=%d made=%d", good, stock_units(stock, good), stock.made[good] / 10) }
				fmt.sbprint(&chain, ")")
			}
		}
		fmt.printfln("AUTOPLAY end chain %d:%s", view.player, strings.to_string(chain))
		// The warriors: those alive by job, the recruits armed by kit, and the
		// kits drawn and set aside (pursue-kit).
		alive_jobs: map[int]int
		alive_jobs.allocator = context.temp_allocator
		for &s in view.settlers { if s.class == .Soldier { alive_jobs[s.job] += 1 } }
		soldiers := strings.builder_make(context.temp_allocator)
		for job in 0 ..< 256 { if n, ok := alive_jobs[job]; ok { fmt.sbprintf(&soldiers, " %d:%d", job, n) } }
		armed := strings.builder_make(context.temp_allocator)
		for option in SCRIPT_KITS { fmt.sbprintf(&armed, " %v=%d", option, sa.kitted_as[option]) }
		fmt.printfln("AUTOPLAY end warriors %d: alive_by_job:%s armed:%s picks=%d stalls=%d", view.player, strings.to_string(soldiers), strings.to_string(armed), sa.kit.picks, sa.kit.stalls)
		fmt.printfln("AUTOPLAY end pelts %d: spare=%d hold=%v hunting_live=%v tents_placed=%d held_back=%d released=%d salvaged=%d last_salvage=%v@%.0f lying=%d", view.player, ai_pelts_spare(view), ai_pelt_hold(sa, view), ai_hunting_live(sa, view), sa.pelt_sites, sa.refused[.Pelt_Reserve], sa.pelt_released, sa.pelt_salvaged, sa.pelt_salvage_spot, sa.pelt_salvage_at, player_view_goods_lying(view, GOOD_PELT, sa.pelt_salvage_spot[0], sa.pelt_salvage_spot[1], SCRIPT_SALVAGE_REACH))
		// What became of the men sent to a barracks: soldiers now, still on the
		// barracks errand, working (with the jobs), free, or gone (dead).
		{
			soldier, errand, working, free, gone := 0, 0, 0, 0, 0
			jobs := strings.builder_make(context.temp_allocator)
			for id in sa.recruited {
				s := ai_settler(view, id)
				switch {
				case s == nil: gone += 1
				case s.class == .Soldier: soldier += 1
				case s.errand == .Barracks: errand += 1
				case s.workplace >= 0 && s.slot != .Visitor:
					working += 1
					fmt.sbprintf(&jobs, " %d", s.job)
				case: free += 1
				}
			}
			fmt.printfln("AUTOPLAY end recruits %d: sent=%d unique=%d soldier=%d barracks=%d working=%d[%s] free=%d gone=%d", view.player, sa.recruits, len(sa.recruited), soldier, errand, working, strings.to_string(jobs), free, gone)
		}
		// What the build window offers, the masters he has, and the locked
		// houses with the master who unlocks each (* made).
		offered := strings.builder_make(context.temp_allocator)
		for &row in view.menu { fmt.sbprintf(&offered, " %s", row.name) }
		masters := strings.builder_make(context.temp_allocator)
		for job in 0 ..= MAX_JOB_NUMBER { if job_set_has(view.mastered, job) { fmt.sbprintf(&masters, " %d", job) } }
		locks := strings.builder_make(context.temp_allocator)
		for &u in view.unlocks { fmt.sbprintf(&locks, " %s<-%d%s(trade=%s)", u.house, u.job, job_set_has(view.mastered, u.job) ? "*" : "", ai_kit_trade_house(view, u.job)) }
		fmt.printfln("AUTOPLAY end offer %d: menu:%s | mastered:%s | locked:%s", view.player, strings.to_string(offered), strings.to_string(masters), strings.to_string(locks))
		fmt.printfln("AUTOPLAY end script %d: fired=%d staffed=%d births=%d searches=%d homes=%d courted=%d rehoused=%d recruits=%d drafted=%d kitted=%d promoted=%d stationed=%d armies=%d wars=%d attacks=%d retreats=%d disbanded=%d called_off=%d food_short=%d none_kept=%d repaired=%d pavers_to_repairs=%d pavers_to_sites=%d prep_seconds=%.0f stormed=%d marches=%d/%d food_workers=%d acted:%s", view.player, sa.fired, sa.staffed, sa.births, sa.searches, sa.homes, sa.courted, sa.rehoused, sa.recruits, sa.drafted, sa.kitted, sa.promoted, sa.stationed, sa.armies, sa.wars, sa.attacks, sa.retreats, sa.disbanded, sa.called_off, sa.food_short, sa.none_kept, sa.repaired, sa.paver_repairs, sa.paver_sites, sa.prep_seconds, sa.stormed, sa.marches, sa.marches_refused, ai_food_workers(sa, view), strings.to_string(acted))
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
