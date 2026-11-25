package cultures

import "core:math"

// Combat: a soldier ordered to attack walks next to his target, turns to face
// him and swings his attack set until the target dies; an idle soldier runs the
// original's idle cycle (Waiting with its wait animation, then one
// Soldier_Guard pass) and strikes or charges the enemies it finds. The rules
// follow the original as read in r_combat/SPEC.md and its corrections
// (r_combat2/findings.md); every number comes from Combat_Config
// (combat_config.odin, config/combat.yaml).
//
// - Life is 0..max_life (200), starting full (CreatureData+0x12a, 0x45a0f3).
//   damage = attack x (100 - defence) / 100, integer division, no randomness;
//   attack 0 reads as 10 (SPEC 2.1, 0x45b2e2, 0x412133).
// - A swing captures the cell the target stands on (0x452ccc). At the impact
//   frame the blow lands on that cell: a target that left it, or is out of
//   reach, is missed (SPEC 2.3). The 6-neighbour scan for bystanders is not
//   modelled.
// - Only adult humans of a hostile player are hit: no friendly fire, children,
//   babies or animals (0x415b8c). Hostile is the attacker's attitude toward the
//   victim's player <= 30 (0x41c0fa); every hit lowers the victim's attitude
//   toward the attacker by 100 (0x45bd38), which makes him answer.
// - Soldier_Attack_Creature (task 43, SPEC 3.4), the player's order: in reach,
//   face (0x423d6c), swing; out of reach, follow; target gone, a failure pop,
//   so he starts Waiting.
// - The idle cycle (findings 1): Waiting spreads him to a free standing cell,
//   then waits 72 ticks with a wait animation whose Event 140 frames look for an
//   enemy within AttackRange; when the wait ends the selector runs and gives a
//   soldier without a workplace Soldier_Guard (task 13): relocate 1 in 4 from a
//   shared cell, else strike an enemy in reach, else charge the nearest enemy
//   within the guard radius (12), else fail back to Waiting. After a strike or
//   a relocation Guard runs again, with no wait between strikes.
// - Turning (0x423c7b): the old pose is held for turn_hold_ticks, then one
//   60-degree step every turn_ticks_per_step ticks, each showing walk frame 0
//   of the new direction.
// - At life 0 the creature dies at once (0x45a2ad, 0x411203); the viewer
//   releases his walker and workplace.
//
// The brain runs one task state per original tick (state_ticks): a success pop
// runs the selector the next tick and the task it pushes the tick after; a
// failure pop pushes Waiting in the same tick (findings 0). Durations count in
// seconds every 60 Hz step, keeping remainders (docs/ODIN_FOUNDATION.md).
// Within a step, creatures act in settler order, the original's table order
// (SPEC 8.2), so one killed earlier in the step lands no blow.

COMBAT_PLAYERS :: 6
COMBAT_EPSILON :: 1e-9
// MasterType bits (job_rules.odin names the others): an animal (0x41203b).
MASTER_TYPE_ANIMAL :: 1
// The wait animations' "enemy within AttackRange?" Event (action 21, 0x45b614).
COMBAT_EVENT_WAIT_CHECK :: 140
COMBAT_MAX_WAIT_CHECKS :: 8
// A turn steps when its accumulator, growing by the walk type's TurnSpeed every
// tick, reaches this (0x423c7b): TurnSpeed 64 steps every 4 ticks.
COMBAT_TURN_PROGRESS :: 256
// Units whose AttackRange is above this (archers) also take an enemy on their
// own cell in the guard searches (the bucket search, 0x4555ab).
COMBAT_MELEE_REACH :: 2

// One wait animation of a walk type (`WaitAnimation`), resolved against the
// animation data (combat_resolve_waits).
Combat_Wait :: struct {
	// Index into the Animation_Set for drawing, -1 for none.
	animation:       int,
	frames:          int,
	// Ticks each frame shows: max(1, 12 / Speed) (0x413d74).
	ticks_per_frame: int,
	// Mode 0 loops; any other Mode (1 when absent) plays once and holds the last
	// frame (0x414b97).
	loops:           bool,
	// StartDirection / EndDirection as 0..5 (E SE SW W NW NE), -1 for none.
	start_direction: int,
	end_direction:   int,
	// Frames carrying Event 140.
	checks:          [COMBAT_MAX_WAIT_CHECKS]int,
	check_count:     int,
}

Combat_Waits :: struct {
	sets:  [WALK_MAX_WAIT_ANIMATIONS]Combat_Wait,
	count: int,
}

// What the world says about one settler this step (viewer_combat.odin fills it).
Combat_Body :: struct {
	player:      int,
	x, y:        int,
	flags:       int,
	unit:        int,
	attack:      int,
	defence:     int,
	reach:       int,
	guard:       int,
	// Walking, or moved by a player's walk order (ordered).
	moving:      bool,
	ordered:     bool,
	hidden:      bool,
	// His walk direction while moving (E SE SW W NW NE), -1 for none.
	heading:     int,
	// His life, 0..max: one field owned by the world (Job_Settler.life in the
	// session), which combat and the needs read and write; nil for none.
	life:        ^int,
	// His walk type's wait animations, nil for none.
	waits:       ^Combat_Waits,
	// He has a workplace: the selector gives him no Soldier_Guard.
	workplace:   bool,
	// On a needs errand (the needs own him); asleep: that errand is Sleep
	// (task 24 on his stack: the walk home or the nap).
	errand:      bool,
	asleep:      bool,
	// His latest walk found no way (walker.path_failed).
	walk_failed: bool,
}

// combat_life reads a body's life; a body without one counts as dead.
combat_life :: proc(body: ^Combat_Body) -> int {
	return body.life != nil ? body.life^ : 0
}

Combat_Task :: enum u8 {
	None,
	Attack,
}

Combat_Phase :: enum u8 {
	Approach,
	Turn,
	// Soldier_Guard's state 2 runs the tick after its face.
	Ready,
	Swing,
	Pause,
}

// Where an idle soldier is in the idle cycle.
Combat_Idle :: enum u8 {
	// Not started: an empty task stack, so the selector runs next tick (a new
	// creature).
	None,
	// The task state `brain` runs when brain_timer runs out.
	Brain,
	// Waiting state 2: the timed wait with its wait animation.
	Wait,
	// Walks to a free standing cell: Waiting's spread (state 1), the selector's
	// Search_Free_Position (task 34), Soldier_Guard's relocation (state 0).
	Spread,
	Free_Position,
	Relocate,
	// Soldier_Guard's walk toward an enemy within the guard radius.
	Pursue,
	// An attack task runs (Combat_Task.Attack).
	Task,
	// The needs own him (Sleep); he comes back through the selector.
	Errand,
	// Inside a house or not drawn.
	Hidden,
}

// The task states the brain runs, one per tick.
Combat_Brain :: enum u8 {
	// The empty-stack selector (0x45a637).
	Selector,
	// Soldier_Guard state 0 (0x4590f2).
	Guard,
	// Soldier_Guard state 1: the AttackRange test after his walk, or after Stop.
	Guard_Check,
	// Waiting state 1, the spread (state 0 ran the tick before).
	Waiting,
	// Waiting state 2: the wait starts.
	Wait_Start,
}

Combat_Fighter :: struct {
	dead:            bool,
	removed:         bool,
	death_timer:     f64,
	task:            Combat_Task,
	phase:           Combat_Phase,
	target:          int,
	// Seconds into the phase.
	elapsed:         f64,
	impacts_done:    int,
	// The captured cell of the running swing.
	cell_x:          int,
	cell_y:          int,
	facing:          int,
	aim:             int,
	// The running turn: steps taken and its length in ticks.
	turn_done:       int,
	turn_ticks:      int,
	swings:          int,
	// Soldier_Guard's single strike (task 13); otherwise
	// Soldier_Attack_Creature (task 43), the player's order: swing on, follow.
	guard:           bool,
	chase_timer:     f64,
	repath_timer:    f64,
	regen_timer:     f64,
	walking:         bool,
	goal_x:          int,
	goal_y:          int,
	// The idle cycle.
	idle:            Combat_Idle,
	brain:           Combat_Brain,
	brain_timer:     f64,
	was_ordered:     bool,
	// Soldier_Guard's walk was stopped because an enemy came within reach.
	stop_sent:       bool,
	// The running wait: its set (-1 none), seconds since it began, the turn to
	// StartDirection in ticks, the animation clock and the frames entered.
	wait_set:        int,
	wait_elapsed:    f64,
	wait_turn_ticks: int,
	wait_anim:       f64,
	wait_anim_base:  f64,
	wait_entered:    int,
	wait_done:       bool,
}

Combat_Arrow :: struct {
	attacker: int,
	target:   int,
	x, y:     int,
	attack:   int,
	timer:    f64,
}

Combat_Order_Kind :: enum u8 {
	// Walk toward x, y: stopping within `within` cells of it, or onto the cell
	// itself for within 0.
	Walk,
	Stop,
	// He died: release his walker and workplace.
	Kill,
	// Stop drawing him.
	Remove,
	// End his needs errand (a struck sleeper who has rested enough).
	Wake,
}

Combat_Order :: struct {
	kind:    Combat_Order_Kind,
	settler: int,
	x, y:    int,
	within:  int,
}

Combat_Event_Kind :: enum u8 {
	Engage,
	Swing,
	Hit,
	Miss,
	Arrow,
	Death,
	// A wait began (Waiting state 2).
	Wait,
	// A Soldier_Guard pass ran (state 0).
	Guard,
	// Guard relocated him off a shared cell, or he spread before a wait.
	Relocate,
	// Guard sent him toward an enemy within the guard radius.
	Pursue,
}

Combat_Event :: struct {
	kind:     Combat_Event_Kind,
	attacker: int,
	victim:   int,
	damage:   int,
	life:     int,
	seconds:  f64,
}

// The selector's needs (findings 1, 0x45a4e4), which the world supplies; nil
// procs are skipped.
Combat_Hooks :: struct {
	user:  rawptr,
	// Food below 2500: he drinks his beer, else the hungry message (soldiers
	// never fetch food).
	feed:  proc(user: rawptr, settler: int),
	// Rest below 2500: the needs start Sleep (task 24); true when they did.
	sleep: proc(user: rawptr, settler: int) -> bool,
}

Combat_State :: struct {
	fighters: [dynamic]Combat_Fighter,
	// attitude[a][b]: player a's attitude toward player b (SPEC 1.3).
	attitude: [COMBAT_PLAYERS][COMBAT_PLAYERS]int,
	arrows:   [dynamic]Combat_Arrow,
	// This step's orders for the walkers and the draws, and what happened.
	orders:   [dynamic]Combat_Order,
	events:   [dynamic]Combat_Event,
	seconds:  f64,
	// The sim RNG the idle cycle draws from (wait choice, relocation roll).
	rolls:    u32,
	// Blocked cells for the free-standing-cell test; nil: none blocked.
	grid:     ^Walk_Grid,
	hooks:    Combat_Hooks,
}

destroy_combat_state :: proc(state: ^Combat_State) {
	delete(state.fighters)
	delete(state.arrows)
	delete(state.orders)
	delete(state.events)
	state^ = Combat_State{}
}

// begin_combat_state gives every settler full life and the starting attitudes
// (0x41be60): self, between computer players, and between the local player and
// the others. SetDiplomacy then overrides them (combat_set_attitude).
begin_combat_state :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, local_player: int, allocator := context.allocator) {
	destroy_combat_state(state)
	state.fighters = make([dynamic]Combat_Fighter, len(bodies), allocator)
	state.arrows = make([dynamic]Combat_Arrow, allocator)
	state.orders = make([dynamic]Combat_Order, allocator)
	state.events = make([dynamic]Combat_Event, allocator)
	state.rolls = 0x2545f491
	for &fighter, i in state.fighters {
		fighter = Combat_Fighter{target = -1, facing = -1, wait_set = -1, wait_entered = -1}
		if bodies[i].life != nil { bodies[i].life^ = combat_max_life(config, bodies[i].unit) }
	}
	rules := &config.rules
	for a in 0 ..< COMBAT_PLAYERS {
		for b in 0 ..< COMBAT_PLAYERS {
			value := rules.attitude_default
			if a == b { value = rules.attitude_self } else if a == local_player || b == local_player { value = rules.attitude_local_vs_computer }
			state.attitude[a][b] = value
		}
	}
}

// combat_set_attitude is SetDiplomacy a b v: a's attitude toward b, one
// direction, unclamped (0x42884c -> 0x41c14e).
combat_set_attitude :: proc(state: ^Combat_State, a, b, value: int) -> bool {
	if a < 0 || b < 0 || a >= COMBAT_PLAYERS || b >= COMBAT_PLAYERS { return false }
	state.attitude[a][b] = value
	return true
}

combat_max_life :: proc(config: ^Combat_Config, unit: int) -> int {
	if unit >= 0 && unit < len(config.units) { return config.units[unit].max_life }
	return config.rules.max_life
}

// combat_damage is one blow's damage (SPEC 2.1).
combat_damage :: proc(rules: ^Combat_Rules, attack, defence: int) -> int {
	effective := attack == 0 ? rules.missing_attack : attack
	return max(effective * (rules.damage_divisor - defence) / rules.damage_divisor, 0)
}

// combat_hostile: player a counts b as an enemy (0x41c270). Players outside
// 0..5 (critters, 255) are never hostile nor hostile-to.
combat_hostile :: proc(state: ^Combat_State, rules: ^Combat_Rules, a, b: int) -> bool {
	if a == b || a < 0 || b < 0 || a >= COMBAT_PLAYERS || b >= COMBAT_PLAYERS { return false }
	return state.attitude[a][b] <= rules.enemy_at_most
}

// combat_side_ok: the victim's side is one the attacker may fight.
@(private = "file")
combat_side_ok :: proc(state: ^Combat_State, rules: ^Combat_Rules, attacker, victim: ^Combat_Body) -> bool {
	if attacker.player == victim.player { return rules.target_own_side }
	return rules.target_non_hostile || combat_hostile(state, rules, attacker.player, victim.player)
}

// combat_can_target: the attacker may attack or hit the victim (0x415b8c).
combat_can_target :: proc(state: ^Combat_State, rules: ^Combat_Rules, attacker, victim: ^Combat_Body) -> bool {
	if victim.hidden { return false }
	if victim.flags & MASTER_TYPE_ANIMAL != 0 || victim.flags & MASTER_TYPE_HUMAN == 0 {
		if !rules.target_animals { return false }
	}
	if victim.flags & MASTER_TYPE_CHILD != 0 && !rules.target_children { return false }
	if victim.flags & MASTER_TYPE_BABY != 0 && !rules.target_babies { return false }
	return combat_side_ok(state, rules, attacker, victim)
}

// combat_order_accepts is the right-click filter (0x434eb2): a hostile human
// who is not a child. A baby passes it, and the attack then ends at task 43's
// adult test (SPEC 3.4).
combat_order_accepts :: proc(state: ^Combat_State, rules: ^Combat_Rules, attacker, victim: ^Combat_Body) -> bool {
	if victim.hidden { return false }
	if victim.flags & MASTER_TYPE_ANIMAL != 0 || victim.flags & MASTER_TYPE_HUMAN == 0 {
		if !rules.target_animals { return false }
	}
	if victim.flags & MASTER_TYPE_CHILD != 0 && !rules.target_children { return false }
	return combat_side_ok(state, rules, attacker, victim)
}

// combat_in_reach: the target is on rings 1..reach; the same cell is not in
// reach (0x455799).
combat_in_reach :: proc(attacker, target: ^Combat_Body, reach: int) -> bool {
	d := cell_steps(attacker.x, attacker.y, target.x, target.y)
	return d >= 1 && d <= reach
}

// combat_facing is the direction from one cell toward another (0x423d6c,
// sector 60): 0..5 = E SE SW W NW NE on the odd-row-shifted grid.
combat_facing :: proc(x1, y1, x2, y2: int) -> int {
	dx := (2 * x2 + (y2 & 1)) - (2 * x1 + (y1 & 1))
	dy := 2 * y2 - 2 * y1
	degrees: int
	if dy == 0 {
		degrees = dx >= 0 ? 90 : 270
	} else {
		degrees = 90 + int(math.atan2(f64(dy), f64(dx)) * 180 / math.PI)
		degrees = ((degrees % 360) + 360) % 360
	}
	return ((degrees - 60 + 360) % 360) / 60
}

// combat_animation_direction maps an animation's StartDirection/EndDirection to
// 0..5: 10 (N) shows NE and 11 (S) SW (0x402e12); anything else (100) is none.
combat_animation_direction :: proc(value: int) -> int {
	switch value {
	case 0 ..= 5: return value
	case 10: return 5
	case 11: return 2
	}
	return -1
}

// combat_turn_steps is the number of 60-degree steps from one facing to
// another, the short way round.
combat_turn_steps :: proc(from, to: int) -> int {
	diff := (to - from + 6) % 6
	return diff <= 3 ? diff : 6 - diff
}

// combat_turn_ticks is a turn's length: the old pose for hold ticks, then one
// step every per-step ticks (0x423c7b: TurnSpeed 64 gives steps at ticks 4, 8,
// 12).
combat_turn_ticks :: proc(unit: ^Combat_Unit, steps: int) -> int {
	if steps <= 0 { return 0 }
	return unit.turn_hold_ticks + 1 + (steps - 1) * unit.turn_ticks_per_step
}

// combat_turn_update takes the turn's steps that are due `elapsed` seconds
// after it began, one 60-degree step toward fighter.aim each.
@(private = "file")
combat_turn_update :: proc(fighter: ^Combat_Fighter, unit: ^Combat_Unit, elapsed: f64) {
	for _ in 0 ..< 6 {
		if fighter.facing < 0 || fighter.facing == fighter.aim { return }
		due := original_ticks_to_seconds(f64(unit.turn_hold_ticks + 1 + fighter.turn_done * unit.turn_ticks_per_step))
		if elapsed + COMBAT_EPSILON < due { return }
		diff := (fighter.aim - fighter.facing + 6) % 6
		fighter.facing = (fighter.facing + (diff <= 3 ? 1 : 5)) % 6
		fighter.turn_done += 1
	}
}

// combat_arrow_seconds is an arrow's flight over d cells (SPEC 4.1).
combat_arrow_seconds :: proc(rules: ^Combat_Rules, d: int) -> f64 {
	ticks := max(rules.flight_min_ticks, d * rules.flight_numerator / rules.flight_denominator + rules.flight_add_ticks)
	return f64(ticks) * rules.tick_seconds
}

// combat_order_attack is the player's attack order (0x434eb2 -> 0x455208):
// refused for a non-unit, a dead attacker, a sleeper (Sleep on his stack), or
// a target the click filter refuses.
combat_order_attack :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, attacker, target: int) -> bool {
	if attacker < 0 || target < 0 || attacker >= len(state.fighters) || target >= len(state.fighters) || attacker == target { return false }
	if state.fighters[attacker].dead || state.fighters[target].dead || bodies[attacker].unit < 0 || bodies[attacker].asleep { return false }
	if !combat_order_accepts(state, &config.rules, &bodies[attacker], &bodies[target]) { return false }
	combat_start(state, attacker, target, false)
	return true
}

Combat_Click :: enum u8 {
	// Nothing happens; the click never becomes a walk (findings 3).
	Nothing,
	// One of his own units: select it.
	Select,
	// The selected soldier attacks.
	Attack,
}

// combat_right_click is what the local player's right-click on settler
// `target` does with settler `selected` (-1 for none) selected (0x4324b5 ->
// 0x4328b9): his own unit is selected; another creature is attacked when a
// soldier of his is selected and the click filter takes it, else nothing.
combat_right_click :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, local_player, selected, target: int) -> Combat_Click {
	if target < 0 || target >= len(bodies) { return .Nothing }
	if bodies[target].player == local_player { return .Select }
	if selected < 0 || selected >= len(bodies) || bodies[selected].player != local_player || bodies[selected].unit < 0 { return .Nothing }
	if selected >= len(state.fighters) || target >= len(state.fighters) || state.fighters[selected].dead || state.fighters[target].dead || bodies[selected].asleep { return .Nothing }
	return combat_order_accepts(state, &config.rules, &bodies[selected], &bodies[target]) ? .Attack : .Nothing
}

// combat_stop is the player's Stop! (0x455428): refused for a non-soldier and
// while asleep. He ends his walk or attack where he is; next tick Soldier_Guard
// runs its state 1, the AttackRange test only, so the guard-radius chase is
// skipped once.
combat_stop :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, settler: int) -> bool {
	if settler < 0 || settler >= len(state.fighters) || settler >= len(bodies) { return false }
	fighter := &state.fighters[settler]
	body := &bodies[settler]
	if fighter.dead || body.unit < 0 || body.flags & MASTER_TYPE_SOLDIER == 0 || body.asleep { return false }
	if fighter.walking || body.moving { append(&state.orders, Combat_Order{kind = .Stop, settler = settler}) }
	combat_cancel(state, settler)
	combat_schedule(fighter, .Guard_Check, config.rules.state_ticks, 0)
	return true
}

// combat_cancel drops his attack: a new walk order replaces it. The idle cycle
// starts again from the selector.
combat_cancel :: proc(state: ^Combat_State, settler: int) {
	if settler < 0 || settler >= len(state.fighters) { return }
	fighter := &state.fighters[settler]
	fighter.task = .None
	fighter.target = -1
	fighter.walking = false
	fighter.stop_sent = false
	fighter.idle = .None
}

combat_attacking :: proc(state: ^Combat_State, settler: int) -> bool {
	return settler >= 0 && settler < len(state.fighters) && state.fighters[settler].task == .Attack
}

@(private = "file")
combat_random :: proc(state: ^Combat_State) -> u32 {
	return needs_random(&state.rolls)
}

// combat_schedule runs a task state `ticks` ticks from a moment `since`
// seconds ago (within this step), keeping the remainder.
@(private = "file")
combat_schedule :: proc(fighter: ^Combat_Fighter, brain: Combat_Brain, ticks: int, since: f64) {
	fighter.idle = .Brain
	fighter.brain = brain
	fighter.brain_timer = original_ticks_to_seconds(f64(ticks)) - since
}

@(private = "file")
combat_start :: proc(state: ^Combat_State, attacker, target: int, guard: bool) {
	fighter := &state.fighters[attacker]
	fighter.task = .Attack
	fighter.idle = .Task
	fighter.guard = guard
	fighter.target = target
	fighter.phase = .Approach
	fighter.elapsed = 0
	fighter.swings = 0
	fighter.chase_timer = 0
	fighter.repath_timer = 0
	fighter.walking = false
	append(&state.events, Combat_Event{kind = .Engage, attacker = attacker, victim = target, seconds = state.seconds})
}

// combat_finish ends his attack task: a success pop (Soldier_Guard's strike)
// runs the selector next tick; a failure pop (no target) pushes Waiting at
// once.
@(private = "file")
combat_finish :: proc(state: ^Combat_State, rules: ^Combat_Rules, settler: int, success: bool, since: f64 = 0) {
	fighter := &state.fighters[settler]
	if fighter.walking { append(&state.orders, Combat_Order{kind = .Stop, settler = settler}) }
	combat_cancel(state, settler)
	if success {
		combat_schedule(fighter, .Selector, rules.state_ticks, since)
	} else {
		combat_push_waiting(fighter, rules, since)
	}
}

// combat_push_waiting: Waiting state 0 runs next tick and its state 1 the tick
// after.
@(private = "file")
combat_push_waiting :: proc(fighter: ^Combat_Fighter, rules: ^Combat_Rules, since: f64) {
	combat_schedule(fighter, .Waiting, 2 * rules.state_ticks, since)
}

// combat_step runs one sim step. attacks[u] is unit u's attack resolved
// against the animations; bodies[i] is settler i.
combat_step :: proc(state: ^Combat_State, config: ^Combat_Config, attacks: []Combat_Attack, bodies: []Combat_Body, seconds: f64) {
	clear(&state.orders)
	clear(&state.events)
	state.seconds += seconds
	rules := &config.rules
	for i in 0 ..< min(len(state.fighters), len(bodies)) {
		fighter := &state.fighters[i]
		body := &bodies[i]
		if fighter.dead {
			if !fighter.removed {
				fighter.death_timer += seconds
				if fighter.death_timer + COMBAT_EPSILON >= rules.corpse_seconds {
					fighter.removed = true
					append(&state.orders, Combat_Order{kind = .Remove, settler = i})
				}
			}
			continue
		}
		unit := body.unit >= 0 && body.unit < len(config.units) ? &config.units[body.unit] : nil
		if body.life != nil {
			// Life another rule took to 0 (starvation) is a death as well.
			if body.life^ <= 0 { combat_die(state, rules, i, -1); continue }
			body.life^ = min(body.life^, combat_max_life(config, body.unit))
			if unit != nil && unit.regen_life > 0 {
				fighter.regen_timer += seconds
				for fighter.regen_timer >= unit.regen_seconds {
					fighter.regen_timer -= unit.regen_seconds
					body.life^ = min(body.life^ + unit.regen_life, unit.max_life)
				}
			}
		}
		if body.moving && body.heading >= 0 { fighter.facing = body.heading }
		if unit == nil || body.unit >= len(attacks) || !attacks[body.unit].ok {
			if fighter.task == .Attack { combat_cancel(state, i) }
			continue
		}
		if body.hidden {
			if fighter.task == .Attack { combat_cancel(state, i) }
			fighter.idle = .Hidden
			continue
		}
		if body.ordered { fighter.was_ordered = true; continue }
		if fighter.was_ordered {
			// Goto_Position's arrival is a success pop: the selector runs next
			// tick; nothing was answered on the way.
			fighter.was_ordered = false
			if fighter.task == .None { combat_schedule(fighter, .Selector, rules.state_ticks, 0) }
		}
		if fighter.task == .Attack {
			combat_fight(state, config, &attacks[body.unit], unit, bodies, i, seconds)
			continue
		}
		combat_idle(state, config, unit, bodies, i, seconds)
	}
	for index := 0; index < len(state.arrows); {
		arrow := &state.arrows[index]
		arrow.timer -= seconds
		if arrow.timer > 0 { index += 1; continue }
		landed := arrow^
		ordered_remove(&state.arrows, index)
		if landed.target < 0 || landed.target >= len(bodies) { continue }
		victim := &bodies[landed.target]
		shooter := &bodies[landed.attacker]
		if !state.fighters[landed.target].dead && victim.x == landed.x && victim.y == landed.y && combat_can_target(state, rules, shooter, victim) {
			combat_hit(state, config, bodies, landed.attacker, landed.target, landed.attack)
		} else {
			append(&state.events, Combat_Event{kind = .Miss, attacker = landed.attacker, victim = landed.target, seconds = state.seconds})
		}
	}
}

// combat_find_enemy is the bucket search 0x4555ab: within `radius` cells, the
// nearest hostile soldier, else the nearest hostile adult; the own cell only
// with `own_cell` (archers). -1 for none. Ties keep the first in settler
// order (the original's ring order is not modelled).
combat_find_enemy :: proc(state: ^Combat_State, rules: ^Combat_Rules, bodies: []Combat_Body, self, radius: int, own_cell: bool) -> int {
	body := &bodies[self]
	best, best_distance, best_soldier := -1, max(int), false
	for &other, j in bodies {
		if j == self || j >= len(state.fighters) || state.fighters[j].dead { continue }
		d := cell_steps(body.x, body.y, other.x, other.y)
		if d < (own_cell ? 0 : 1) || d > radius || !combat_can_target(state, rules, body, &other) { continue }
		soldier := other.flags & MASTER_TYPE_SOLDIER != 0
		if best >= 0 && (best_soldier && !soldier || best_soldier == soldier && d >= best_distance) { continue }
		best, best_distance, best_soldier = j, d, soldier
	}
	return best
}

// combat_cell_free is the free standing cell test (0x4563d3): walkable, and no
// other living, drawn settler stands on it.
combat_cell_free :: proc(state: ^Combat_State, bodies: []Combat_Body, self, x, y: int) -> bool {
	if state.grid != nil && walk_grid_blocked(state.grid, x, y) { return false }
	for &other, j in bodies {
		if j == self || other.hidden || j < len(state.fighters) && state.fighters[j].dead { continue }
		if other.x == x && other.y == y { return false }
	}
	return true
}

// combat_free_cell_near is the nearest free standing cell to (cx, cy), from
// ring `from_ring` outward to the search limit (0x455067).
combat_free_cell_near :: proc(state: ^Combat_State, rules: ^Combat_Rules, bodies: []Combat_Body, self, cx, cy, from_ring: int) -> (x, y: int, found: bool) {
	for r in from_ring ..= rules.free_cell_rings {
		for cy2 in cy - r ..= cy + r {
			for cx2 in cx - r - 1 ..= cx + r + 1 {
				if cell_steps(cx, cy, cx2, cy2) != r { continue }
				if combat_cell_free(state, bodies, self, cx2, cy2) { return cx2, cy2, true }
			}
		}
	}
	return 0, 0, false
}

// combat_walk_free sends him to the nearest free standing cell; false when
// there is none.
@(private = "file")
combat_walk_free :: proc(state: ^Combat_State, rules: ^Combat_Rules, bodies: []Combat_Body, i: int, kind: Combat_Idle) -> bool {
	body := &bodies[i]
	x, y, found := combat_free_cell_near(state, rules, bodies, i, body.x, body.y, 1)
	if !found { return false }
	combat_walk(state, i, x, y, kind)
	append(&state.events, Combat_Event{kind = .Relocate, attacker = i, victim = -1, seconds = state.seconds})
	return true
}

@(private = "file")
combat_walk :: proc(state: ^Combat_State, i, x, y: int, kind: Combat_Idle) {
	fighter := &state.fighters[i]
	append(&state.orders, Combat_Order{kind = .Walk, settler = i, x = x, y = y})
	fighter.idle = kind
	fighter.walking = true
	fighter.stop_sent = false
	fighter.goal_x, fighter.goal_y = x, y
}

// combat_idle runs the idle cycle of a soldier without a workplace.
@(private = "file")
combat_idle :: proc(state: ^Combat_State, config: ^Combat_Config, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, seconds: f64) {
	rules := &config.rules
	fighter := &state.fighters[i]
	body := &bodies[i]
	if !rules.idle_engage || body.workplace || body.flags & MASTER_TYPE_SOLDIER == 0 { return }
	switch fighter.idle {
	case .None, .Hidden, .Task:
		// An empty stack: the selector runs next tick.
		combat_schedule(fighter, .Selector, rules.state_ticks, 0)
		return
	case .Errand:
		// The needs' task popped: the selector runs next tick.
		if !body.errand { combat_schedule(fighter, .Selector, rules.state_ticks, 0) }
		return
	case .Brain:
		fighter.brain_timer -= seconds
	case .Wait:
		combat_wait(state, rules, unit, bodies, i, seconds)
	case .Spread, .Free_Position, .Relocate, .Pursue:
		combat_idle_walk(state, rules, bodies, i)
	}
	for _ in 0 ..< 8 {
		if fighter.idle != .Brain || fighter.brain_timer > COMBAT_EPSILON { return }
		since := -fighter.brain_timer
		switch fighter.brain {
		case .Selector: combat_selector(state, rules, bodies, i, since)
		case .Guard: combat_guard(state, config, unit, bodies, i, since)
		case .Guard_Check: combat_guard_check(state, config, unit, bodies, i, since)
		case .Waiting: combat_waiting(state, rules, bodies, i, since)
		case .Wait_Start: combat_wait_start(state, rules, unit, bodies, i, since)
		}
	}
}

// combat_selector is the empty-stack selector for a soldier (0x45a4e4, findings
// 1): his food (beer or the hungry message), a blocked cell
// (Search_Free_Position), rest below 2500 (Sleep), else Soldier_Guard.
@(private = "file")
combat_selector :: proc(state: ^Combat_State, rules: ^Combat_Rules, bodies: []Combat_Body, i: int, since: f64) {
	fighter := &state.fighters[i]
	body := &bodies[i]
	hooks := &state.hooks
	if hooks.feed != nil { hooks.feed(hooks.user, i) }
	if state.grid != nil && walk_grid_blocked(state.grid, body.x, body.y) && combat_walk_free(state, rules, bodies, i, .Free_Position) { return }
	if hooks.sleep != nil && hooks.sleep(hooks.user, i) {
		fighter.idle = .Errand
		return
	}
	// A struck sleeper who has rested enough gets up.
	if body.errand { append(&state.orders, Combat_Order{kind = .Wake, settler = i}) }
	combat_schedule(fighter, .Guard, rules.state_ticks, since)
}

// combat_guard is Soldier_Guard state 0 (0x4590f2).
@(private = "file")
combat_guard :: proc(state: ^Combat_State, config: ^Combat_Config, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, since: f64) {
	rules := &config.rules
	fighter := &state.fighters[i]
	body := &bodies[i]
	append(&state.events, Combat_Event{kind = .Guard, attacker = i, victim = -1, seconds = state.seconds})
	own_cell := body.reach > COMBAT_MELEE_REACH
	// 1. Off a shared or blocked cell 1 time in 4, before the enemy test.
	roll := combat_random(state)
	if unit.relocate_one_in > 0 && roll % u32(unit.relocate_one_in) == 0 && !combat_cell_free(state, bodies, i, body.x, body.y) {
		if combat_walk_free(state, rules, bodies, i, .Relocate) { return }
	}
	// 2. An enemy within AttackRange: face him and strike.
	if target := combat_find_enemy(state, rules, bodies, i, body.reach, own_cell); target >= 0 {
		combat_guard_strike(state, unit, bodies, i, target, since)
		return
	}
	// 3. Stance 1: toward the nearest enemy soldier, else adult, within the
	// guard radius, stopping as soon as any enemy is within AttackRange.
	if unit.stance == 1 {
		if target := combat_find_enemy(state, rules, bodies, i, body.guard, own_cell); target >= 0 {
			if x, y, found := combat_free_cell_near(state, rules, bodies, i, bodies[target].x, bodies[target].y, 1); found {
				combat_walk(state, i, x, y, .Pursue)
				fighter.target = target
				append(&state.events, Combat_Event{kind = .Pursue, attacker = i, victim = target, seconds = state.seconds})
				return
			}
		}
	}
	// 4. Failure: Waiting.
	combat_push_waiting(fighter, rules, since)
}

// combat_guard_check is Soldier_Guard state 1: an enemy within AttackRange is
// struck, else a failure.
@(private = "file")
combat_guard_check :: proc(state: ^Combat_State, config: ^Combat_Config, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, since: f64) {
	body := &bodies[i]
	if target := combat_find_enemy(state, &config.rules, bodies, i, body.reach, body.reach > COMBAT_MELEE_REACH); target >= 0 {
		combat_guard_strike(state, unit, bodies, i, target, since)
		return
	}
	combat_push_waiting(&state.fighters[i], &config.rules, since)
}

// combat_guard_strike stores the target's cell and faces him; state 2, the
// strike, follows the tick after the face.
@(private = "file")
combat_guard_strike :: proc(state: ^Combat_State, unit: ^Combat_Unit, bodies: []Combat_Body, i, target: int, since: f64) {
	combat_start(state, i, target, true)
	fighter := &state.fighters[i]
	victim := &bodies[target]
	fighter.cell_x, fighter.cell_y = victim.x, victim.y
	fighter.aim = combat_facing(bodies[i].x, bodies[i].y, victim.x, victim.y)
	fighter.turn_done = 0
	fighter.elapsed = since
	steps := fighter.facing >= 0 ? combat_turn_steps(fighter.facing, fighter.aim) : 0
	fighter.turn_ticks = combat_turn_ticks(unit, steps)
	if steps == 0 {
		fighter.facing = fighter.aim
		fighter.phase = .Ready
	} else {
		fighter.phase = .Turn
	}
}

// combat_waiting is Waiting state 1 (0x45a52e path): off a shared or blocked
// cell he spreads to a free standing one, else the wait starts next tick.
@(private = "file")
combat_waiting :: proc(state: ^Combat_State, rules: ^Combat_Rules, bodies: []Combat_Body, i: int, since: f64) {
	body := &bodies[i]
	if !combat_cell_free(state, bodies, i, body.x, body.y) && combat_walk_free(state, rules, bodies, i, .Spread) { return }
	combat_schedule(&state.fighters[i], .Wait_Start, rules.state_ticks, since)
}

// combat_wait_start is Waiting state 2 (0x413f89): wait_ticks with a wait
// animation picked by sim rand % count, after a turn to its StartDirection.
@(private = "file")
combat_wait_start :: proc(state: ^Combat_State, rules: ^Combat_Rules, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, since: f64) {
	fighter := &state.fighters[i]
	body := &bodies[i]
	fighter.idle = .Wait
	fighter.wait_elapsed = since
	fighter.wait_turn_ticks = 0
	fighter.wait_done = false
	fighter.turn_done = 0
	set := -1
	if body.waits != nil && body.waits.count > 0 { set = int(combat_random(state) % u32(body.waits.count)) }
	// A looping set chosen again carries on; a finished one restarts.
	continuing := set >= 0 && set == fighter.wait_set && body.waits.sets[set].loops
	fighter.wait_set = set
	if set >= 0 {
		wait := &body.waits.sets[set]
		if wait.start_direction >= 0 {
			if fighter.facing < 0 || !rules.turn {
				// His facing is not known yet [A]: he takes the start direction.
				fighter.facing = wait.start_direction
			} else if fighter.facing != wait.start_direction {
				fighter.aim = wait.start_direction
				fighter.wait_turn_ticks = combat_turn_ticks(unit, combat_turn_steps(fighter.facing, wait.start_direction))
				// After a StartDirection turn the animation always restarts.
				continuing = false
			}
		}
	}
	if !continuing {
		fighter.wait_entered = -1
		fighter.wait_anim_base = 0
	} else {
		fighter.wait_anim_base = fighter.wait_anim
	}
	fighter.wait_anim = fighter.wait_anim_base
	append(&state.events, Combat_Event{kind = .Wait, attacker = i, victim = set, seconds = state.seconds})
	combat_wait(state, rules, unit, bodies, i, 0)
}

// combat_wait runs the wait: the turn, the frames (one per tick, Event 140 on
// entering its frames), EndDirection when a play-once set ends, and the end of
// the 72-tick counter, which runs through the turn and the animation.
@(private = "file")
combat_wait :: proc(state: ^Combat_State, rules: ^Combat_Rules, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, seconds: f64) {
	fighter := &state.fighters[i]
	body := &bodies[i]
	if fighter.idle != .Wait { return }
	fighter.wait_elapsed += seconds
	tick := original_ticks_to_seconds(1)
	turn_end := f64(fighter.wait_turn_ticks) * tick
	if fighter.wait_turn_ticks > 0 { combat_turn_update(fighter, unit, fighter.wait_elapsed) }
	set: ^Combat_Wait
	if fighter.wait_set >= 0 && body.waits != nil && fighter.wait_set < body.waits.count { set = &body.waits.sets[fighter.wait_set] }
	if set != nil && set.frames > 0 && fighter.wait_elapsed + COMBAT_EPSILON >= turn_end {
		// Without a turn frame f shows from tick f; after one the animation
		// restarts and steps on the turn's last tick (frame f at turn end + f - 1).
		anim := fighter.wait_anim_base + fighter.wait_elapsed - (fighter.wait_turn_ticks > 0 ? turn_end - tick : 0)
		frame_seconds := f64(max(set.ticks_per_frame, 1)) * tick
		reached := int(math.floor(anim / frame_seconds + COMBAT_EPSILON))
		fighter.wait_anim = anim
		for g := fighter.wait_entered + 1; g <= reached; g += 1 {
			if !set.loops && g >= set.frames {
				if !fighter.wait_done {
					fighter.wait_done = true
					if set.end_direction >= 0 { fighter.facing = set.end_direction }
				}
				break
			}
			fighter.wait_entered = g
			frame := g % set.frames
			checks := false
			for c in set.checks[:set.check_count] { if c == frame { checks = true } }
			if !checks { continue }
			// Event 140: an enemy within AttackRange stops the wait; Soldier_Guard
			// runs next tick.
			if combat_find_enemy(state, rules, bodies, i, body.reach, body.reach > COMBAT_MELEE_REACH) >= 0 {
				combat_schedule(fighter, .Guard, rules.state_ticks, anim - f64(g) * frame_seconds)
				return
			}
		}
	}
	wait_seconds := original_ticks_to_seconds(f64(unit.wait_ticks))
	if fighter.wait_elapsed + COMBAT_EPSILON >= wait_seconds {
		// The wait ends: a success pop, so the selector runs next tick.
		combat_schedule(fighter, .Selector, rules.state_ticks, fighter.wait_elapsed - wait_seconds)
	}
}

// combat_idle_walk follows a walk of the idle cycle: Soldier_Guard's walk
// toward an enemy stops once any enemy is within AttackRange (intent 4, checked
// at each cell); at its end the cycle goes on.
@(private = "file")
combat_idle_walk :: proc(state: ^Combat_State, rules: ^Combat_Rules, bodies: []Combat_Body, i: int) {
	fighter := &state.fighters[i]
	body := &bodies[i]
	if fighter.idle == .Pursue && body.moving && !fighter.stop_sent {
		if combat_find_enemy(state, rules, bodies, i, body.reach, body.reach > COMBAT_MELEE_REACH) >= 0 {
			append(&state.orders, Combat_Order{kind = .Stop, settler = i})
			fighter.stop_sent = true
		}
	}
	if body.moving { return }
	fighter.walking = false
	failed := body.walk_failed && !fighter.stop_sent
	#partial switch fighter.idle {
	case .Spread:
		// Arrived: the wait starts next tick; a failed walk starts Waiting over.
		if failed { combat_push_waiting(fighter, rules, 0) } else { combat_schedule(fighter, .Wait_Start, rules.state_ticks, 0) }
	case .Free_Position:
		if failed { combat_push_waiting(fighter, rules, 0) } else { combat_schedule(fighter, .Selector, rules.state_ticks, 0) }
	case .Relocate:
		// Arrived: a success pop; a failed walk retries state 0 (0xff -> 0).
		combat_schedule(fighter, failed ? .Guard : .Selector, rules.state_ticks, 0)
	case .Pursue:
		combat_schedule(fighter, failed ? .Guard : .Guard_Check, rules.state_ticks, 0)
	}
}

@(private = "file")
combat_fight :: proc(state: ^Combat_State, config: ^Combat_Config, attack: ^Combat_Attack, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, seconds: f64) {
	rules := &config.rules
	fighter := &state.fighters[i]
	body := &bodies[i]
	target := fighter.target
	if target < 0 || target >= len(bodies) { combat_finish(state, rules, i, false); return }
	// While the attack animation runs the brain is frozen (SPEC 3): the target
	// is checked before a swing and when it ends, not during it. Task 43's
	// state 0 refuses a baby here (the adult test).
	valid := !state.fighters[target].dead && combat_can_target(state, rules, body, &bodies[target])
	if !valid && fighter.phase != .Swing { combat_finish(state, rules, i, false); return }
	victim := &bodies[target]
	remaining := seconds
	for _ in 0 ..< 8 {
		switch fighter.phase {
		case .Approach:
			fighter.chase_timer += remaining
			if rules.give_up_seconds > 0 && fighter.chase_timer > rules.give_up_seconds { combat_finish(state, rules, i, false); return }
			fighter.repath_timer -= remaining
			d := cell_steps(body.x, body.y, victim.x, victim.y)
			if d >= 1 && d <= body.reach {
				if body.moving {
					// The walker stops at the next cell inside reach of his goal
					// (walkers.odin); a target that moved since becomes the goal.
					if fighter.repath_timer <= 0 && (fighter.goal_x != victim.x || fighter.goal_y != victim.y) {
						append(&state.orders, Combat_Order{kind = .Walk, settler = i, x = victim.x, y = victim.y, within = body.reach})
						fighter.walking = true
						fighter.goal_x, fighter.goal_y = victim.x, victim.y
						fighter.repath_timer = rules.repath_seconds
					}
					return
				}
				fighter.walking = false
				fighter.chase_timer = 0
				combat_aim(state, rules, unit, attack, bodies, i, 0)
				return
			}
			if !rules.follow && fighter.swings > 0 { combat_finish(state, rules, i, false); return }
			if fighter.repath_timer > 0 { return }
			// On the target's own cell he is not in reach (0x455799) and task 43
			// skips the centre cell: he stands and tests again (findings 3).
			if d == 0 { return }
			if !body.moving || !fighter.walking || fighter.goal_x != victim.x || fighter.goal_y != victim.y {
				append(&state.orders, Combat_Order{kind = .Walk, settler = i, x = victim.x, y = victim.y, within = body.reach})
				fighter.walking = true
				fighter.goal_x, fighter.goal_y = victim.x, victim.y
			}
			fighter.repath_timer = rules.repath_seconds
			return
		case .Turn:
			// Task 43 re-tests the reach; Soldier_Guard's brain is frozen in its face.
			if !fighter.guard && !combat_in_reach(body, victim, body.reach) { fighter.phase = .Approach; fighter.elapsed = 0; return }
			fighter.elapsed += remaining
			remaining = 0
			combat_turn_update(fighter, unit, fighter.elapsed)
			if fighter.facing != fighter.aim { return }
			left := max(fighter.elapsed - original_ticks_to_seconds(f64(fighter.turn_ticks)), 0)
			if fighter.guard {
				fighter.phase = .Ready
				fighter.elapsed = left
				continue
			}
			combat_begin_swing(state, bodies, i, left, true)
			return
		case .Ready:
			// Soldier_Guard's state 2 runs the tick after the face.
			fighter.elapsed += remaining
			remaining = 0
			ready := original_ticks_to_seconds(f64(rules.state_ticks))
			if fighter.elapsed + COMBAT_EPSILON < ready { return }
			combat_begin_swing(state, bodies, i, max(fighter.elapsed - ready, 0), false)
			continue
		case .Swing:
			fighter.elapsed += remaining
			remaining = 0
			for fighter.impacts_done < attack.impact_count && fighter.elapsed + COMBAT_EPSILON >= combat_impact_seconds(attack, fighter.impacts_done) {
				fighter.impacts_done += 1
				combat_blow(state, config, unit, bodies, i)
			}
			if fighter.elapsed + COMBAT_EPSILON < attack.swing_seconds { return }
			fighter.elapsed -= attack.swing_seconds
			fighter.phase = .Pause
			fighter.swings += 1
			// Soldier_Guard strikes once: its state 3 is a success pop, and the
			// selector gives Guard again, with no wait between strikes.
			if fighter.guard { combat_finish(state, rules, i, true, max(fighter.elapsed, 0)); return }
			// An attack whose target died ends at the animation's end (task 43
			// state 3), a failure pop: Waiting.
			if state.fighters[target].dead || !combat_can_target(state, rules, body, victim) {
				combat_finish(state, rules, i, false)
				return
			}
		case .Pause:
			fighter.elapsed += remaining
			remaining = 0
			if fighter.elapsed + COMBAT_EPSILON < attack.pause_seconds { return }
			left := max(fighter.elapsed - attack.pause_seconds, 0)
			if !unit.loops { combat_finish(state, rules, i, false); return }
			if state.fighters[target].dead || !combat_in_reach(body, victim, body.reach) {
				fighter.phase = .Approach
				fighter.elapsed = 0
				return
			}
			combat_aim(state, rules, unit, attack, bodies, i, left)
			return
		}
	}
}

// combat_aim faces the target, turning first when he is in another direction
// (0x423c7b), then swings.
@(private = "file")
combat_aim :: proc(state: ^Combat_State, rules: ^Combat_Rules, unit: ^Combat_Unit, attack: ^Combat_Attack, bodies: []Combat_Body, i: int, carry: f64) {
	fighter := &state.fighters[i]
	victim := &bodies[fighter.target]
	fighter.aim = combat_facing(bodies[i].x, bodies[i].y, victim.x, victim.y)
	if rules.turn && fighter.facing >= 0 && fighter.facing != fighter.aim {
		fighter.phase = .Turn
		fighter.elapsed = carry
		fighter.turn_done = 0
		fighter.turn_ticks = combat_turn_ticks(unit, combat_turn_steps(fighter.facing, fighter.aim))
		return
	}
	fighter.facing = fighter.aim
	combat_begin_swing(state, bodies, i, carry, true)
}

// combat_begin_swing starts a swing; `capture` takes the target's cell now
// (task 43), otherwise the cell Soldier_Guard stored before its face is kept.
@(private = "file")
combat_begin_swing :: proc(state: ^Combat_State, bodies: []Combat_Body, i: int, carry: f64, capture: bool) {
	fighter := &state.fighters[i]
	victim := &bodies[fighter.target]
	fighter.phase = .Swing
	fighter.elapsed = carry
	fighter.impacts_done = 0
	if capture { fighter.cell_x, fighter.cell_y = victim.x, victim.y }
	append(&state.events, Combat_Event{kind = .Swing, attacker = i, victim = fighter.target, seconds = state.seconds})
}

// combat_blow resolves one impact frame: a melee blow on the captured cell, or
// an arrow loosed at it.
@(private = "file")
combat_blow :: proc(state: ^Combat_State, config: ^Combat_Config, unit: ^Combat_Unit, bodies: []Combat_Body, i: int) {
	rules := &config.rules
	fighter := &state.fighters[i]
	body := &bodies[i]
	target := fighter.target
	victim := &bodies[target]
	if unit.ranged {
		d := cell_steps(body.x, body.y, fighter.cell_x, fighter.cell_y)
		append(&state.arrows, Combat_Arrow{attacker = i, target = target, x = fighter.cell_x, y = fighter.cell_y, attack = body.attack, timer = combat_arrow_seconds(rules, d)})
		append(&state.events, Combat_Event{kind = .Arrow, attacker = i, victim = target, seconds = state.seconds})
		return
	}
	hit := !state.fighters[target].dead && combat_can_target(state, rules, body, victim)
	if rules.blow_lands_on == .Captured_Cell { hit = hit && victim.x == fighter.cell_x && victim.y == fighter.cell_y }
	if rules.miss_out_of_reach { hit = hit && combat_in_reach(body, victim, body.reach) }
	if !hit {
		append(&state.events, Combat_Event{kind = .Miss, attacker = i, victim = target, seconds = state.seconds})
		return
	}
	combat_hit(state, config, bodies, i, target, body.attack)
}

// combat_die: life 0 removes the creature at once (0x411203); attacker -1 for a
// death by another cause.
@(private = "file")
combat_die :: proc(state: ^Combat_State, rules: ^Combat_Rules, victim, attacker: int) {
	fighter := &state.fighters[victim]
	fighter.dead = true
	fighter.task = .None
	fighter.target = -1
	append(&state.events, Combat_Event{kind = .Death, attacker = attacker, victim = victim, seconds = state.seconds})
	append(&state.orders, Combat_Order{kind = .Kill, settler = victim})
	if rules.corpse_seconds <= 0 {
		fighter.removed = true
		append(&state.orders, Combat_Order{kind = .Remove, settler = victim})
	}
}

// combat_hit applies a blow (0x45bd1c): the victim's side turns hostile, life
// falls, death at 0.
@(private = "file")
combat_hit :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, attacker, victim, attack: int) {
	rules := &config.rules
	damage := combat_damage(rules, attack, bodies[victim].defence)
	a, v := bodies[attacker].player, bodies[victim].player
	if a >= 0 && v >= 0 && a < COMBAT_PLAYERS && v < COMBAT_PLAYERS && a != v {
		state.attitude[v][a] = clamp(state.attitude[v][a] - rules.attitude_drop_per_hit, rules.attitude_min, rules.attitude_max)
	}
	body := &bodies[victim]
	// 0x45a2ad: clamp(life - damage, 0, max); 0 is death.
	life := max(combat_life(body) - damage, 0)
	if body.life != nil { body.life^ = life }
	append(&state.events, Combat_Event{kind = .Hit, attacker = attacker, victim = victim, damage = damage, life = life, seconds = state.seconds})
	if life == 0 { combat_die(state, rules, victim, attacker); return }
	// A struck soldier does not answer here: the hit has made his attacker an
	// enemy, and his idle cycle finds him. A struck sleeper's stack is cleared,
	// so the selector runs next tick: back to sleep below 2500 rest, else
	// Soldier_Guard (findings 1).
	sleeper := &state.fighters[victim]
	if body.asleep && sleeper.idle == .Errand { combat_schedule(sleeper, .Selector, rules.state_ticks, 0) }
}
