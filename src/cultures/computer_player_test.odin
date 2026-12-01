package cultures

import "core:mem"
import "core:strings"
import "core:testing"

// Computer players (docs/AI.md): the peace treaty, the fair start, per-settler
// walk orders, the no-cheat structure, refused orders changing nothing and the
// autoplay CSV check. The fixture is the job session's
// (job_session_mission_lines): player 0 has a civilian (0), a woodworker
// trainee (1) working in the woodworker tent, a woodworker master (2), a woman
// (3) and two constructors (5, 6); player 1 a constructor (4). Workplaces:
// player 0's woodworker tent (0), joiner tent (1) and school (2), player 1's
// woodworker tent (3).

@(private = "file")
Computer_Fixture :: struct {
	jobs:    Job_Fixture,
	mission: Mission_Definition,
	data:    [dynamic]u8,
	session: Job_Session,
	world:   Player_World,
}

@(private = "file")
computer_fixture :: proc(t: ^testing.T, f: ^Computer_Fixture) {
	error: Definition_Error
	f.jobs, error = build_rules_fixture()
	testing.expect_value(t, error, Definition_Error.None)
	lines := job_session_mission_lines()
	f.data = make_cif_text_fixture(lines[:])
	f.mission, _ = parse_mission(f.data[:])
	testing.expect_value(t, begin_job_session(&f.session, &f.mission, &f.jobs.creatures, &f.jobs.houses, f.jobs.level_data[:], f.jobs.tribe_data[:]), Definition_Error.None)
	f.world = Player_World{session = &f.session}
}

@(private = "file")
computer_fixture_destroy :: proc(f: ^Computer_Fixture) {
	destroy_job_session(&f.session)
	destroy_mission(&f.mission)
	delete(f.data)
	destroy_job_fixture(&f.jobs)
}

@(private = "file")
fixture_apply :: proc(user: rawptr, player: int, command: Player_Command) -> (bool, Command_Refusal) {
	return player_command_apply((^Player_World)(user), player, command)
}

// One turn of `ai` for its player on the fixture: build the view, think, give
// the orders through player_command_apply.
@(private = "file")
fixture_turn :: proc(f: ^Computer_Fixture, ai: ^Computer_Player, view: ^Player_View, seconds: f64) {
	player_view_build(view, ai.player, &f.session, nil, nil, nil, nil)
	view.seconds = seconds
	computer_player_turn(ai, view, fixture_apply, &f.world)
}

// The peace treaty (combat.yaml peace_minutes, 30 by default): nobody is
// hostile until 30 minutes of combat time have passed, whatever the
// attitudes say; then the attitudes rule again.
@(test)
peace_treaty_holds_hostility_off_for_30_minutes :: proc(t: ^testing.T) {
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config("", &reader)
	defer destroy_combat_config(&config)
	rules := &config.rules
	testing.expect_value(t, rules.peace_minutes, 30)
	state: Combat_State
	defer destroy_combat_state(&state)
	begin_combat_state(&state, &config, nil, 0)
	combat_set_attitude(&state, 1, 2, 0)
	testing.expect(t, combat_peace(&state, rules))
	testing.expect(t, !combat_hostile(&state, rules, 0, 1))
	testing.expect(t, !combat_hostile(&state, rules, 1, 2))
	state.seconds = 30 * 60
	testing.expect(t, !combat_peace(&state, rules))
	testing.expect(t, combat_hostile(&state, rules, 0, 1))
	testing.expect(t, combat_hostile(&state, rules, 1, 2))
	testing.expect(t, !combat_hostile(&state, rules, 2, 1))
}

@(test)
fair_start_gives_no_player_the_local_attitudes :: proc(t: ^testing.T) {
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config("", &reader)
	defer destroy_combat_config(&config)
	rules := &config.rules
	testing.expect(t, rules.attitude_local_vs_computer != rules.attitude_default)
	state: Combat_State
	defer destroy_combat_state(&state)
	// With a human, his row and column start apart from the computer players'.
	begin_combat_state(&state, &config, nil, LOCAL_PLAYER)
	testing.expect_value(t, state.attitude[0][1], rules.attitude_local_vs_computer)
	testing.expect_value(t, state.attitude[2][0], rules.attitude_local_vs_computer)
	testing.expect_value(t, state.attitude[1][2], rules.attitude_default)
	// In an all-computer game every pair starts alike.
	begin_combat_state(&state, &config, nil, NO_LOCAL_PLAYER)
	for a in 0 ..< COMBAT_PLAYERS {
		for b in 0 ..< COMBAT_PLAYERS {
			testing.expect_value(t, state.attitude[a][b], a == b ? rules.attitude_self : rules.attitude_default)
		}
	}
	// The harness's viewer has no local player; the game's has player 0.
	autoplay := Viewer{no_local_player = true}
	game := Viewer{}
	testing.expect_value(t, viewer_local_player(&autoplay), NO_LOCAL_PLAYER)
	testing.expect_value(t, viewer_local_player(&game), LOCAL_PLAYER)
}

@(test)
walk_orders_belong_to_each_creature :: proc(t: ^testing.T) {
	viewer := Viewer{}
	defer delete(viewer.moves)
	viewer.map_view.parsed.width, viewer.map_view.parsed.depth = 64, 64
	viewer.map_view.walks.types = make([dynamic]Walk_Type)
	defer delete(viewer.map_view.walks.types)
	append(&viewer.map_view.walks.types, Walk_Type{name = "w", walk_speed = 24, has_walk_speed = true})
	viewer.map_view.mission_creature_draws = make([dynamic]Mission_Creature_Draw)
	defer delete(viewer.map_view.mission_creature_draws)
	for i in 0 ..< 3 { append(&viewer.map_view.mission_creature_draws, Mission_Creature_Draw{x = 10 + 2 * i, y = 10, walk_type = "w"}) }
	draws := viewer.map_view.mission_creature_draws[:]
	// Two creatures walk at once.
	testing.expect(t, viewer_order_move_draw(&viewer, 0, 20, 20))
	testing.expect(t, viewer_order_move_draw(&viewer, 1, 30, 12))
	testing.expect(t, viewer_walking(&viewer, 0) && viewer_walking(&viewer, 1) && !viewer_walking(&viewer, 2))
	viewer_update_moves(&viewer, 0.5)
	// A new order replaces only his own.
	testing.expect(t, viewer_order_move_draw(&viewer, 0, 5, 6))
	testing.expect_value(t, len(viewer.moves), 2)
	testing.expect(t, viewer_walking(&viewer, 1))
	testing.expect_value(t, viewer_move_of(&viewer, 1).to_cell_x, 30)
	testing.expect_value(t, viewer_move_of(&viewer, 0).to_cell_x, 5)
	for _ in 0 ..< 60 * 600 {
		if !viewer_walking(&viewer, 0) && !viewer_walking(&viewer, 1) { break }
		viewer_update_moves(&viewer, 1.0 / 60)
	}
	testing.expect(t, viewer_move_of(&viewer, 0).arrived && viewer_move_of(&viewer, 1).arrived)
	testing.expect(t, draws[0].x == 5 && draws[0].y == 6)
	testing.expect(t, draws[1].x == 30 && draws[1].y == 12)
	testing.expect(t, draws[2].x == 14 && draws[2].y == 10)
	// Halting one leaves the other walking.
	testing.expect(t, viewer_order_move_draw(&viewer, 0, 40, 40))
	testing.expect(t, viewer_order_move_draw(&viewer, 2, 40, 10))
	viewer_halt_move(&viewer, 0)
	testing.expect(t, !viewer_walking(&viewer, 0) && viewer_walking(&viewer, 2))
}

@(test)
refused_orders_change_nothing :: proc(t: ^testing.T) {
	f: Computer_Fixture
	computer_fixture(t, &f)
	defer computer_fixture_destroy(&f)
	economy: Economy
	defer delete(economy.stocks)
	defer delete(economy.merchants)
	for _ in f.session.workplaces { append(&economy.stocks, House_Stock{}) }
	store_make(&economy.stocks[3])
	f.world.economy = &economy
	walks := 0
	f.world.walk_user = &walks
	f.world.walk = proc(user: rawptr, settler, x, y: int) -> bool {
		(^int)(user)^ += 1
		return true
	}
	settlers := make([]Job_Settler, len(f.session.settlers))
	defer delete(settlers)
	copy(settlers, f.session.settlers[:])
	workplaces := make([]Job_Workplace, len(f.session.workplaces))
	defer delete(workplaces)
	copy(workplaces, f.session.workplaces[:])
	mastered := f.session.tribes[0].mastered
	stock := economy.stocks[3]
	view: Player_View
	defer destroy_player_view(&view)
	for player in 0 ..< 2 {
		ai := computer_player_refuse(player, 1)
		defer destroy_computer_player(&ai)
		for turn in 0 ..< 5 { fixture_turn(&f, &ai, &view, f64(turn)) }
		testing.expect(t, ai.commands_refused > 0)
		testing.expect_value(t, ai.commands_ok, 0)
	}
	testing.expect_value(t, walks, 0)
	testing.expect_value(t, mem.compare(mem.slice_to_bytes(settlers), mem.slice_to_bytes(f.session.settlers[:])), 0)
	testing.expect_value(t, mem.compare(mem.slice_to_bytes(workplaces), mem.slice_to_bytes(f.session.workplaces[:])), 0)
	testing.expect(t, f.session.tribes[0].mastered == mastered)
	testing.expect(t, economy.stocks[3] == stock)
}

// The no-cheat structure: the script player's source names none of the
// mission's state and none of the procs that change it. It reads its
// Player_View and returns orders.
@(test)
script_player_source_reads_only_the_view :: proc(t: ^testing.T) {
	sources := [?][2]string{
		{"computer_script.odin", #load("computer_script.odin", string)},
		{"computer_script_ai.odin", #load("computer_script_ai.odin", string)},
	}
	for source in sources {
		for forbidden in ([]string{"Job_Session", "Economy", "Viewer", "Combat_State", "Player_World", "player_command_apply", "viewer_", "session.", "economy.", "job_session_", "House_Set", "Needs_World", "Needs_Config", "family_set", "family_marry", "settler_is_", "order_", "place_world", "Player_Place_World", "construction_"}) {
			testing.expectf(t, !strings.contains(source[1], forbidden), "%s names %q", source[0], forbidden)
		}
	}
	// The harness's think signature: memory and view in, orders out.
	think: Computer_Think = script_think
	testing.expect(t, think != nil)
}

@(test)
autoplay_csv_compare_ignores_order_counts_and_takes_a_prefix :: proc(t: ^testing.T) {
	want := "minute,player,alive,commands_ok,commands_refused,score\n0,0,5,0,0,50\n1,0,5,0,0,50\n2,0,4,0,0,40\n"
	same, _, _, _ := autoplay_csv_matches("minute,player,alive,commands_ok,commands_refused,score\n0,0,5,3,9,50\n1,0,5,7,12,50\n", want)
	testing.expect(t, same)
	same2, line, _, _ := autoplay_csv_matches("minute,player,alive,commands_ok,commands_refused,score\n0,0,5,0,0,50\n1,0,6,0,0,60\n", want)
	testing.expect(t, !same2)
	testing.expect_value(t, line, 3)
	testing.expect(t, autoplay_csv_hash("a") != autoplay_csv_hash("b"))
}
