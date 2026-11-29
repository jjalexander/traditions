package cultures

import "core:testing"

// The fixture mission (job_session_mission_lines): player 0 has a civilian
// (0), a woodworker trainee (1), a woodworker master (2), a woman (3) and two
// constructors (5, 6); player 1 a constructor (4). Workplaces: player 0's
// woodworker tent (0), joiner tent (1) and school (2), player 1's woodworker
// tent (3).
@(private = "file")
Command_Fixture :: struct {
	jobs:    Job_Fixture,
	mission: Mission_Definition,
	data:    [dynamic]u8,
	session: Job_Session,
	world:   Player_World,
}

@(private = "file")
command_fixture :: proc(t: ^testing.T, f: ^Command_Fixture) {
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
command_fixture_destroy :: proc(f: ^Command_Fixture) {
	destroy_job_session(&f.session)
	destroy_mission(&f.mission)
	delete(f.data)
	destroy_job_fixture(&f.jobs)
}

@(private = "file")
expect_refusal :: proc(t: ^testing.T, world: ^Player_World, player: int, command: Player_Command, want: Command_Refusal, loc := #caller_location) {
	ok, reason := player_command_apply(world, player, command)
	testing.expect_value(t, reason, want, loc = loc)
	testing.expect_value(t, ok, want == .None, loc = loc)
}

@(test)
player_command_change_trade_mirrors_the_trade_list :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	w := &f.world
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 99, job = 50}, .No_Settler)
	// Another player's settler takes no orders from player 0, but his own.
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 4, job = 50}, .Not_Yours)
	expect_refusal(t, w, 1, Command_Change_Trade{settler = 4, job = 50}, .None)
	testing.expect_value(t, f.session.settlers[4].jobs.job, 50)
	// A woman takes no trade; a forbidden trade is not on the list.
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 3, job = 50}, .Takes_No_Trade)
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 0, job = 55}, .Not_Offered)
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 0, job = 50}, .None)
	testing.expect_value(t, f.session.settlers[0].jobs.job, 50)
	// Choosing the current trade changes nothing and keeps the workplace.
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 0}, .None)
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 0, job = 50}, .None)
	testing.expect_value(t, f.session.settlers[0].workplace, 0)
	// The dead take no orders.
	f.session.settlers[5].dead = true
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 5, job = 50}, .Dead)
	expect_refusal(t, w, 0, Player_Command{}, .No_Command)
	expect_refusal(t, &Player_World{}, 0, Command_Change_Trade{settler = 0, job = 50}, .No_Session)
}

@(test)
player_command_workplace_and_school_mirror_the_picking :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	w := &f.world
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 0, job = 50}, .None)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 1}, .Wrong_Trade)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 3}, .Not_Yours)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 9}, .No_House)
	// A school opens the course list instead.
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 2}, .Is_A_School)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 3, workplace = 0}, .Takes_No_Workplace)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 0}, .None)
	testing.expect_value(t, f.session.settlers[0].workplace, 0)
	// Detach is offered while he has a workplace.
	expect_refusal(t, w, 0, Command_Detach_Workplace{settler = 0}, .None)
	expect_refusal(t, w, 0, Command_Detach_Workplace{settler = 0}, .No_Workplace)
	expect_refusal(t, w, 1, Command_Detach_Workplace{settler = 0}, .Not_Yours)
	// The tent takes three: the scripted trainee, then two more.
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 0}, .None)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 2, workplace = 0}, .None)
	expect_refusal(t, w, 0, Command_Change_Trade{settler = 5, job = 50}, .None)
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 5, workplace = 0}, .Full)
	expect_refusal(t, w, 0, Command_Detach_Workplace{settler = 0}, .None)
	// A fallen house takes nobody.
	f.session.workplaces[0].destroyed = true
	expect_refusal(t, w, 0, Command_Assign_Workplace{settler = 0, workplace = 0}, .No_House)
	// School: only one of his schools, a course his tribe has a master of.
	expect_refusal(t, w, 0, Command_Enroll{settler = 6, school = 1, trainee = 59}, .Not_A_School)
	expect_refusal(t, w, 0, Command_Enroll{settler = 6, school = 2, trainee = 59}, .Cannot_Study)
	expect_refusal(t, w, 1, Command_Enroll{settler = 4, school = 2, trainee = 59}, .Not_Yours)
	job_set_insert(&f.session.tribes[0].mastered, 16)
	expect_refusal(t, w, 0, Command_Enroll{settler = 6, school = 2, trainee = 59}, .None)
	testing.expect(t, f.session.settlers[6].jobs.studying)
	testing.expect_value(t, f.session.settlers[6].workplace, 2)
}

@(test)
player_command_bonus_and_go_to :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	w := &f.world
	expect_refusal(t, w, 0, Command_Spend_Bonus{settler = 1, characteristic = .Strength}, .No_Bonus_Point)
	f.session.settlers[1].jobs.bonus_points = 1
	before := f.session.settlers[1].jobs.characteristics[.Strength]
	expect_refusal(t, w, 1, Command_Spend_Bonus{settler = 1, characteristic = .Strength}, .Not_Yours)
	expect_refusal(t, w, 0, Command_Spend_Bonus{settler = 1, characteristic = .Strength}, .None)
	testing.expect_value(t, f.session.settlers[1].jobs.characteristics[.Strength], before + 1)
	testing.expect_value(t, f.session.settlers[1].jobs.bonus_points, 0)
	// Go to needs the mission's walk; the walk gets the settler and the cell.
	expect_refusal(t, w, 0, Command_Go_To{settler = 1, x = 5, y = 6}, .Cannot_Walk)
	Walk_Log :: struct { settler, x, y: int }
	log := Walk_Log{-1, -1, -1}
	w.walk_user = &log
	w.walk = proc(user: rawptr, settler, x, y: int) -> bool {
		(^Walk_Log)(user)^ = {settler, x, y}
		return true
	}
	expect_refusal(t, w, 1, Command_Go_To{settler = 1, x = 5, y = 6}, .Not_Yours)
	expect_refusal(t, w, 0, Command_Go_To{settler = 1, x = 5, y = 6}, .None)
	testing.expect(t, log == Walk_Log{1, 5, 6})
	// A child takes no Go to (the ring offers none).
	woman, _ := job_type_for(&f.session.book, 1)
	woman.flags |= MASTER_TYPE_CHILD
	expect_refusal(t, w, 0, Command_Go_To{settler = 3, x = 5, y = 6}, .Child)
}

@(test)
player_command_store_and_merchant_posts :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	w := &f.world
	expect_refusal(t, w, 0, Command_Store_Policy{workplace = 1, good = 2, command = .Minimum_Up, step = 1}, .No_Economy)
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 0, workplace = 1}, .No_Economy)
	economy: Economy
	defer delete(economy.stocks)
	defer delete(economy.merchants)
	for _ in f.session.workplaces { append(&economy.stocks, House_Stock{}) }
	store_make(&economy.stocks[1])
	store_make(&economy.stocks[3])
	w.economy = &economy
	// The storage window: his own store, a button's step of 1 or 10.
	expect_refusal(t, w, 0, Command_Store_Policy{workplace = 1, good = 2, command = .Minimum_Up, step = 1}, .None)
	testing.expect_value(t, economy.stocks[1].minimum[2], 1)
	expect_refusal(t, w, 0, Command_Store_Policy{workplace = 1, good = 2, command = .Minimum_Down, step = 3}, .Bad_Step)
	expect_refusal(t, w, 0, Command_Store_Policy{workplace = 0, good = 2, command = .Minimum_Up, step = 1}, .Not_A_Store)
	expect_refusal(t, w, 0, Command_Store_Policy{workplace = 3, good = 2, command = .Minimum_Up, step = 1}, .Not_Yours)
	expect_refusal(t, w, 1, Command_Store_Policy{workplace = 3, good = 2, command = .Required_Up, step = 10}, .None)
	testing.expect_value(t, economy.stocks[3].required[2], 10)
	expect_refusal(t, w, 0, Command_Store_Policy{workplace = 1, good = 3, command = .Minimum_Down, step = 1}, .No_Change)
	// The merchant's posts: Assign for an empty post, Clear for a set one.
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 0, workplace = 1}, .Not_A_Merchant)
	f.session.settlers[1].jobs.job = JOB_MERCHANT
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 2, workplace = 1}, .Bad_Slot)
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 0, workplace = 3}, .Not_Yours)
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 0, workplace = 0}, .Not_A_Store)
	expect_refusal(t, w, 0, Command_Clear_Post{settler = 1, slot = 0}, .No_Post)
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 0, workplace = 1}, .None)
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 0, workplace = 1}, .Post_Set)
	expect_refusal(t, w, 0, Command_Assign_Post{settler = 1, slot = 1, workplace = 1}, .Already_A_Post)
	expect_refusal(t, w, 1, Command_Clear_Post{settler = 1, slot = 0}, .Not_Yours)
	expect_refusal(t, w, 0, Command_Clear_Post{settler = 1, slot = 0}, .None)
	testing.expect_value(t, economy_merchant_posts(&economy, 1)[0], MERCHANT_NO_POST)
}

@(test)
player_command_attacks_follow_the_right_click :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	w := &f.world
	expect_refusal(t, w, 0, Command_Attack{settler = 2, target = 4}, .No_Combat)
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config("", &reader)
	defer destroy_combat_config(&config)
	lives: [8]int
	bodies := make([]Combat_Body, len(f.session.settlers))
	defer delete(bodies)
	for &body, i in bodies {
		settler := &f.session.settlers[i]
		body = Combat_Body{player = settler.player, x = 10 + i, y = 10, flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, unit = -1, heading = -1, life = &lives[i]}
	}
	// Settler 2 is player 0's soldier.
	soldier := combat_find_unit(&config, "soldier_a")
	bodies[2].unit, bodies[2].flags = soldier, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER
	state: Combat_State
	defer destroy_combat_state(&state)
	begin_combat_state(&state, &config, bodies, LOCAL_PLAYER)
	combat_add_house(&state, &config.rules, 0, 20, 20, 20, 21, 0)
	combat_add_house(&state, &config.rules, 0, 22, 20, 22, 21, 0)
	combat_add_house(&state, &config.rules, 0, 24, 20, 24, 21, 0)
	combat_add_house(&state, &config.rules, 1, 40, 42, 40, 43, 0)
	w.combat_state, w.combat_config, w.bodies = &state, &config, bodies
	// During the peace treaty every attack and war is refused.
	expect_refusal(t, w, 0, Command_Attack{settler = 2, target = 4}, .Peace_Treaty)
	expect_refusal(t, w, 0, Command_Attack_House{settler = 2, workplace = 3}, .Peace_Treaty)
	expect_refusal(t, w, 1, Command_Declare_War{target = 2}, .Peace_Treaty)
	state.seconds = f64(config.rules.peace_minutes) * 60
	// A non-soldier, an own target, another player's soldier: refused.
	expect_refusal(t, w, 0, Command_Attack{settler = 0, target = 4}, .Attack_Refused)
	expect_refusal(t, w, 0, Command_Attack{settler = 2, target = 1}, .Attack_Refused)
	expect_refusal(t, w, 1, Command_Attack{settler = 2, target = 4}, .Not_Yours)
	expect_refusal(t, w, 0, Command_Attack{settler = 2, target = 99}, .No_Settler)
	expect_refusal(t, w, 0, Command_Attack_House{settler = 2, workplace = 1}, .Attack_Refused)
	expect_refusal(t, w, 0, Command_Attack_House{settler = 2, workplace = 9}, .No_House)
	expect_refusal(t, w, 0, Command_Attack{settler = 2, target = 4}, .None)
	testing.expect_value(t, state.fighters[2].task, Combat_Task.Attack)
	expect_refusal(t, w, 0, Command_Attack_House{settler = 2, workplace = 3}, .None)
	testing.expect_value(t, state.fighters[2].task, Combat_Task.Attack_House)
	// Declare war: not on himself or a player that is no player; the local
	// player is already hostile to the computers; computers 1 and 2 start at
	// 50, and only 1's own attitude toward 2 falls.
	expect_refusal(t, w, 1, Command_Declare_War{target = 1}, .Attack_Refused)
	expect_refusal(t, w, 1, Command_Declare_War{target = COMBAT_PLAYERS}, .Attack_Refused)
	expect_refusal(t, w, 0, Command_Declare_War{target = 1}, .No_Change)
	testing.expect(t, !combat_hostile(&state, &config.rules, 1, 2))
	expect_refusal(t, w, 1, Command_Declare_War{target = 2}, .None)
	testing.expect(t, combat_hostile(&state, &config.rules, 1, 2))
	testing.expect(t, !combat_hostile(&state, &config.rules, 2, 1))
	expect_refusal(t, w, 1, Command_Declare_War{target = 2}, .No_Change)
}

@(test)
player_metrics_count_population_needs_and_houses :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	session := &f.session
	for &s in session.settlers { s.needs.tracked = true; s.needs.food = 5000; s.needs.sleep = 8000 }
	session.settlers[0].needs.food = 500
	session.settlers[0].needs.gear = {.Iron_Tool, .Shoes}
	session.settlers[5].dead = true
	session.workplaces[1].destroyed = true
	economy: Economy
	defer delete(economy.stocks)
	for _ in session.workplaces { append(&economy.stocks, House_Stock{}) }
	economy.stocks[0].tenths[GOOD_FOOD] = 35
	economy.stocks[0].tenths[GOOD_WOOL] = 20
	economy.needs.starved[0] = 1
	m := player_metrics(session, &economy, 0)
	// Six placed, one dead: four men (0, 1, 2, 6) and the woman.
	testing.expect_value(t, m.alive, 5)
	testing.expect_value(t, m.dead, 1)
	testing.expect_value(t, m.starved, 1)
	testing.expect_value(t, m.killed, 0)
	testing.expect_value(t, m.men, 4)
	testing.expect_value(t, m.women, 1)
	testing.expect_value(t, m.adults, 5)
	testing.expect_value(t, m.starving, 1)
	testing.expect_value(t, m.food_avg, (500 + 4 * 5000) / 5)
	testing.expect_value(t, m.sleep_avg, 8000)
	testing.expect_value(t, m.with_tool, 1)
	testing.expect_value(t, m.with_shoes, 1)
	// The woodworker master (job level 1) is the only master.
	testing.expect_value(t, m.masters, 1)
	testing.expect_value(t, m.by_level[1], 1)
	testing.expect_value(t, m.food_stored, 3)
	testing.expect_value(t, m.goods_stored, 5)
	testing.expect_value(t, m.houses_lost, 1)
	testing.expect_value(t, m.houses, 2)
	// Men who take a workplace and have none: the civilian, the master and the
	// constructor 6; the trainee was scripted to the woodworker's tent.
	testing.expect_value(t, m.idle, 3)
	// Soldiers count by trade; soldier_b educates to nothing further.
	session.settlers[2].jobs.job = 82
	session.settlers[6].jobs.job = 83
	m = player_metrics(session, &economy, 0)
	testing.expect_value(t, m.soldiers, 2)
	testing.expect_value(t, m.men, 2)
	testing.expect_value(t, m.soldiers_top_rank, 1)
	testing.expect_value(t, m.soldier_trade_count, 2)
	testing.expect(t, m.soldier_trades[0] == [2]int{82, 1})
	other := player_metrics(session, &economy, 1)
	testing.expect_value(t, other.alive, 1)
	testing.expect_value(t, other.houses, 1)
	// One man alive, idle: 10 - 2.
	testing.expect_value(t, other.idle, 1)
	testing.expect_value(t, player_metrics_score(other), 8)
}

@(test)
player_view_shows_own_settlers_and_only_the_figures_of_others :: proc(t: ^testing.T) {
	f: Command_Fixture
	command_fixture(t, &f)
	defer command_fixture_destroy(&f)
	session := &f.session
	session.settlers[0].needs = Settler_Needs{tracked = true, food = 2500, sleep = 10000}
	view: Player_View
	defer destroy_player_view(&view)
	player_view_build(&view, 0, session, nil, nil, nil, nil)
	testing.expect_value(t, len(view.settlers), 6)
	testing.expect_value(t, len(view.houses), 3)
	testing.expect_value(t, len(view.others), 1)
	testing.expect_value(t, len(view.foreign_houses), 1)
	testing.expect_value(t, view.settlers[0].needs[.Food], 25)
	testing.expect_value(t, view.settlers[0].needs[.Sleep], 100)
	testing.expect_value(t, view.others[0].player, 1)
	testing.expect(t, view.others[0].hostile)
	// The view is a copy: changing it changes nothing in the mission.
	view.settlers[0].job = 7
	testing.expect_value(t, session.settlers[0].jobs.job, 0)
}
