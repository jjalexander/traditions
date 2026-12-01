package cultures

// Computer players (docs/AI.md). A computer player sees only his Player_View
// and acts only by returning Player_Commands, which the mission checks and
// carries out exactly as it does the human's (player_command_apply). He gets
// no other access to the world: no cheats.
//
// The rule is structural: a computer player is a Computer_Think proc. It is
// given its own memory and the view, nothing else, and returns the orders; the
// harness gives them through the mission's command path (computer_player_turn).
// The script player's files name none of the mission's state
// (computer_player_test.odin checks the source).

COMPUTER_THINK_SECONDS :: 1.0

// Computer_Think reads the view and returns the orders to give this turn. The
// slice may live in context.temp_allocator or in the player's memory; it is
// read before the next turn. `memory` is the player's own, made with it.
Computer_Think :: #type proc(memory: rawptr, view: ^Player_View) -> []Player_Command

Computer_Player :: struct {
	name:    string,
	player:  int,
	// The player's own memory and its procs; destroy frees the memory.
	memory:  rawptr,
	think:   Computer_Think,
	destroy: proc(memory: rawptr),
	// The previous turn's orders and their results, shown to the player in the
	// next view (Player_View.last_orders, last_results).
	last_orders:      [dynamic]Player_Command,
	last_results:     [dynamic]Command_Refusal,
	commands_ok:      int,
	commands_refused: int,
}

// computer_player_seed mixes the harness's --seed with the player, for the
// player's own choices.
computer_player_seed :: proc(seed: u32, player: int) -> u32 {
	return seed ~ (u32(player) + 1) * 0x9e3779b9
}

// computer_player_noop gives no orders: the baseline every version is
// measured against.
computer_player_noop :: proc(player: int, seed: u32) -> Computer_Player {
	return Computer_Player{name = "noop", player = player, think = computer_noop_think}
}

@(private = "file")
computer_noop_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command { return nil }

// computer_player_refuse gives only orders the windows would refuse, one of
// every kind each turn: its run must equal the no-op run (a refused order
// changes nothing).
computer_player_refuse :: proc(player: int, seed: u32) -> Computer_Player {
	return Computer_Player{name = "refuse", player = player, think = computer_refuse_think}
}

@(private = "file")
computer_refuse_think :: proc(memory: rawptr, view: ^Player_View) -> []Player_Command {
	orders := make([dynamic]Player_Command, context.temp_allocator)
	// Someone else's settler and house where there are any, else indices that
	// name nothing.
	foreign_settler, foreign_house := -1, -1
	if len(view.others) > 0 { foreign_settler = view.others[0].settler }
	if len(view.foreign_houses) > 0 { foreign_house = view.foreign_houses[0].workplace }
	own_house := len(view.houses) > 0 ? view.houses[0].workplace : -1
	nobody := 1 << 30
	append(&orders,
		Command_Change_Trade{settler = foreign_settler, job = CIVILIAN_JOB},
		Command_Assign_Workplace{settler = foreign_settler, workplace = own_house},
		Command_Detach_Workplace{settler = foreign_settler},
		Command_Enroll{settler = foreign_settler, school = own_house, trainee = 0},
		Command_Spend_Bonus{settler = foreign_settler, characteristic = .Strength},
		Command_Go_To{settler = foreign_settler, x = 1, y = 1},
		Command_Assign_Post{settler = foreign_settler, slot = 0, workplace = own_house},
		Command_Clear_Post{settler = foreign_settler, slot = 0},
		Command_Attack{settler = foreign_settler, target = nobody},
		Command_Attack_House{settler = foreign_settler, workplace = foreign_house},
		// War on himself.
		Command_Declare_War{target = view.player},
		Command_Store_Policy{workplace = foreign_house, good = GOOD_FOOD, command = .Minimum_Up, step = 1},
		Command_Change_Trade{settler = nobody, job = CIVILIAN_JOB},
		Command_Eat{settler = foreign_settler, x = 1, y = 1},
		Command_Sleep{settler = foreign_settler},
		Command_Assign_Home{settler = foreign_settler, home = own_house},
		Command_Detach_Home{settler = foreign_settler},
		Command_Search_Spouse{settler = foreign_settler},
		Command_Give_Birth{settler = foreign_settler, boy = true},
		Command_Barracks{settler = foreign_settler, workplace = own_house, option = int(Barracks_Option.Leave)},
		Command_Sleep{settler = nobody},
		// Construction: another player's house, a type that names nothing, a
		// cell off the anchor lattice, a repair by someone else's settler.
		Command_Demolish{workplace = foreign_house},
		Command_Place_Site{house = -1, x = 2, y = 4},
		Command_Repair{settler = foreign_settler, workplace = own_house},
	)
	if len(view.build_menu) > 0 {
		append(&orders, Command_Place_Site{house = view.build_menu[0], x = 1, y = 4}, Command_Place_Site{house = view.build_menu[0], x = 1 << 20, y = 0})
	}
	// A repair of a house at full condition, by his own men.
	for &s in view.settlers {
		for &h in view.houses {
			if h.condition >= h.max_condition { append(&orders, Command_Repair{settler = s.settler, workplace = h.workplace}); break }
		}
		break
	}
	// A house that is surely no dwelling (no family places) and one that is
	// surely no barracks (a workshop or dwelling panel).
	not_dwelling, not_barracks := -1, -1
	for &h in view.houses {
		if not_dwelling < 0 && h.kind != .Dwelling && h.family_capacity == 0 { not_dwelling = h.workplace }
		if not_barracks < 0 && (h.kind == .Workshop || h.kind == .Dwelling) { not_barracks = h.workplace }
	}
	// The family and soldier orders refused by the later checks: Eat! for an
	// uncontrolled woman, a birth for a woman who is not fertile, Detach a home
	// without one, Look for spouse for a soldier, a home in no dwelling, a
	// barracks row in no barracks.
	for &s in view.settlers {
		if s.female && !s.controlled { append(&orders, Command_Eat{settler = s.settler, x = s.x, y = s.y}) }
		if !s.fertile { append(&orders, Command_Give_Birth{settler = s.settler, boy = false}) }
		if !s.has_home { append(&orders, Command_Detach_Home{settler = s.settler}) }
		if s.class == .Soldier { append(&orders, Command_Search_Spouse{settler = s.settler}) }
		if not_dwelling >= 0 { append(&orders, Command_Assign_Home{settler = s.settler, home = not_dwelling}) }
		if not_barracks >= 0 { append(&orders, Command_Barracks{settler = s.settler, workplace = not_barracks, option = int(Barracks_Option.Leave)}) }
	}
	// His own people, refused by the later checks: a woman sent to work, a
	// soldier given a trade, a point he does not have, a detach without a
	// workplace, a trade not on the list, a merchant's post for a non-merchant,
	// an attack by a man who is no soldier, a store button with a bad step.
	for &s in view.settlers {
		switch {
		case s.class == .Woman && own_house >= 0:
			append(&orders, Command_Assign_Workplace{settler = s.settler, workplace = own_house})
		case s.class == .Soldier:
			append(&orders, Command_Change_Trade{settler = s.settler, job = CIVILIAN_JOB})
		case s.takes_workplace:
			if s.bonus_points == 0 { append(&orders, Command_Spend_Bonus{settler = s.settler, characteristic = .Piety}) }
			if s.workplace < 0 { append(&orders, Command_Detach_Workplace{settler = s.settler}) }
			append(&orders, Command_Change_Trade{settler = s.settler, job = MAX_JOB_NUMBER})
			append(&orders, Command_Assign_Post{settler = s.settler, slot = 0, workplace = own_house})
			if foreign_settler >= 0 { append(&orders, Command_Attack{settler = s.settler, target = foreign_settler}) }
		}
	}
	for &h in view.houses {
		if h.kind == .Storage { append(&orders, Command_Store_Policy{workplace = h.workplace, good = GOOD_FOOD, command = .Minimum_Up, step = 3}) }
	}
	return orders[:]
}

destroy_computer_player :: proc(ai: ^Computer_Player) {
	if ai.destroy != nil { ai.destroy(ai.memory) }
	delete(ai.last_orders)
	delete(ai.last_results)
	ai^ = Computer_Player{}
}

// computer_player_turn shows the player his view, with the previous turn's
// orders and results, asks him for orders and gives each one through `apply`
// (the mission's player_command_apply path).
computer_player_turn :: proc(ai: ^Computer_Player, view: ^Player_View, apply: proc(user: rawptr, player: int, command: Player_Command) -> (bool, Command_Refusal), user: rawptr) {
	if ai.think == nil { return }
	view.last_orders, view.last_results = ai.last_orders[:], ai.last_results[:]
	orders := ai.think(ai.memory, view)
	view.last_orders, view.last_results = nil, nil
	clear(&ai.last_orders)
	clear(&ai.last_results)
	for order in orders {
		ok, reason := apply(user, ai.player, order)
		append(&ai.last_orders, order)
		append(&ai.last_results, reason)
		if ok { ai.commands_ok += 1 } else { ai.commands_refused += 1 }
	}
}
