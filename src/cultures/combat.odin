package cultures

import "core:math"

// Combat, first slice: a soldier ordered to attack walks next to his target,
// turns to face him and swings his attack set until the target dies, and an
// idle soldier answers an enemy within his reach, so two swordsmen duel. The
// rules follow the original as read in r_combat/SPEC.md; every number comes
// from Combat_Config (combat_config.odin, config/combat.yaml).
//
// - Life is 0..max_life (200), starting full (CreatureData+0x12a, 0x45a0f3).
//   damage = attack x (100 - defence) / 100, integer division, no randomness;
//   attack 0 reads as 10 (SPEC 2.1, 0x45b2e2, 0x412133).
// - A swing captures the cell the target stands on when it starts (0x452ccc).
//   At the impact frame the blow lands on that cell: a target that left it, or
//   is out of reach, is missed (SPEC 2.3). The 6-neighbour scan for bystanders
//   is not modelled.
// - Only adult humans of a hostile player are hit: no friendly fire, children,
//   babies or animals (0x415b8c). Hostile is the attacker's attitude toward the
//   victim's player <= 30 (0x41c0fa); every hit lowers the victim's attitude
//   toward the attacker by 100 (0x45bd38), which makes him answer.
// - Soldier_Attack_Creature (SPEC 3.4): in reach, face (0x423d6c), swing; out
//   of reach, follow; target dead, stop and stand. Idle soldiers attack an
//   enemy within reach (wait event 140, 0x45b614).
// - At life 0 the creature dies at once (0x45a2ad, 0x411203); the viewer
//   releases his walker and workplace.
//
// Durations count in seconds every 60 Hz step, keeping remainders
// (docs/ODIN_FOUNDATION.md). Within a step, creatures act in settler order, the
// original's table order (SPEC 8.2), so one killed earlier in the step lands
// no blow.

COMBAT_PLAYERS :: 6
COMBAT_EPSILON :: 1e-9
// MasterType bits (job_rules.odin names the others): an animal (0x41203b).
MASTER_TYPE_ANIMAL :: 1

// What the world says about one settler this step (viewer_combat.odin fills it).
Combat_Body :: struct {
	player:  int,
	x, y:    int,
	flags:   int,
	unit:    int,
	attack:  int,
	defence: int,
	reach:   int,
	guard:   int,
	// Walking, or moved by a player's walk order (ordered).
	moving:  bool,
	ordered: bool,
	hidden:  bool,
	// His walk direction while moving (E SE SW W NW NE), -1 for none.
	heading: int,
	// His life, 0..max: one field owned by the world (Job_Settler.life in the
	// session), which combat and the needs read and write; nil for none.
	life:    ^int,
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
	Swing,
	Pause,
}

Combat_Fighter :: struct {
	dead:         bool,
	removed:      bool,
	death_timer:  f64,
	task:         Combat_Task,
	phase:        Combat_Phase,
	target:       int,
	// Seconds into the phase.
	elapsed:      f64,
	impacts_done: int,
	// The captured cell of the running swing.
	cell_x:       int,
	cell_y:       int,
	facing:       int,
	aim:          int,
	swings:       int,
	// Soldier_Guard (SPEC 3.3), started by his idle check: exactly one swing,
	// no chase, then idle again. Otherwise Soldier_Attack_Creature (SPEC 3.4),
	// the player's order: swing on, follow.
	guard:        bool,
	idle_timer:   f64,
	chase_timer:  f64,
	repath_timer: f64,
	regen_timer:  f64,
	walking:      bool,
	goal_x:       int,
	goal_y:       int,
}

Combat_Arrow :: struct {
	attacker: int,
	target:   int,
	x, y:     int,
	attack:   int,
	timer:    f64,
}

Combat_Order_Kind :: enum u8 {
	// Walk toward x, y, stopping within `within` cells of it.
	Walk,
	Stop,
	// He died: release his walker and workplace.
	Kill,
	// Stop drawing him.
	Remove,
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
}

Combat_Event :: struct {
	kind:     Combat_Event_Kind,
	attacker: int,
	victim:   int,
	damage:   int,
	life:     int,
	seconds:  f64,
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
	for &fighter, i in state.fighters {
		fighter = Combat_Fighter{target = -1, facing = -1}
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

// combat_can_target: the attacker may attack or hit the victim (0x415b8c).
combat_can_target :: proc(state: ^Combat_State, rules: ^Combat_Rules, attacker, victim: ^Combat_Body) -> bool {
	if victim.hidden { return false }
	if victim.flags & MASTER_TYPE_ANIMAL != 0 || victim.flags & MASTER_TYPE_HUMAN == 0 {
		if !rules.target_animals { return false }
	}
	if victim.flags & MASTER_TYPE_CHILD != 0 && !rules.target_children { return false }
	if victim.flags & MASTER_TYPE_BABY != 0 && !rules.target_babies { return false }
	if attacker.player == victim.player { return rules.target_own_side }
	return rules.target_non_hostile || combat_hostile(state, rules, attacker.player, victim.player)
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

// combat_arrow_seconds is an arrow's flight over d cells (SPEC 4.1).
combat_arrow_seconds :: proc(rules: ^Combat_Rules, d: int) -> f64 {
	ticks := max(rules.flight_min_ticks, d * rules.flight_numerator / rules.flight_denominator + rules.flight_add_ticks)
	return f64(ticks) * rules.tick_seconds
}

// combat_order_attack is the player's attack order (0x434eb2 -> 0x455208):
// refused for a non-unit, a dead attacker, or a target he may not attack.
combat_order_attack :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, attacker, target: int) -> bool {
	if attacker < 0 || target < 0 || attacker >= len(state.fighters) || target >= len(state.fighters) || attacker == target { return false }
	if state.fighters[attacker].dead || state.fighters[target].dead || bodies[attacker].unit < 0 { return false }
	if !combat_can_target(state, &config.rules, &bodies[attacker], &bodies[target]) { return false }
	combat_start(state, attacker, target, false)
	return true
}

// combat_cancel drops his attack: a new walk order replaces it.
combat_cancel :: proc(state: ^Combat_State, settler: int) {
	if settler < 0 || settler >= len(state.fighters) { return }
	fighter := &state.fighters[settler]
	fighter.task = .None
	fighter.target = -1
	fighter.walking = false
}

combat_attacking :: proc(state: ^Combat_State, settler: int) -> bool {
	return settler >= 0 && settler < len(state.fighters) && state.fighters[settler].task == .Attack
}

@(private = "file")
combat_start :: proc(state: ^Combat_State, attacker, target: int, guard: bool) {
	fighter := &state.fighters[attacker]
	fighter.task = .Attack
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

@(private = "file")
combat_finish :: proc(state: ^Combat_State, settler: int) {
	fighter := &state.fighters[settler]
	if fighter.walking { append(&state.orders, Combat_Order{kind = .Stop, settler = settler}) }
	combat_cancel(state, settler)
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
		if unit == nil || body.unit >= len(attacks) || !attacks[body.unit].ok || body.hidden || body.ordered {
			if fighter.task == .Attack && (unit == nil || body.hidden) { combat_finish(state, i) }
			continue
		}
		if fighter.task == .None {
			combat_idle(state, config, bodies, i, seconds)
			if fighter.task == .None { continue }
		}
		combat_fight(state, config, &attacks[body.unit], unit, bodies, i, seconds)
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

// combat_idle: an idle soldier looks for an enemy within his idle radius every
// idle_check_seconds, soldiers first, then the nearest (0x4555ab).
@(private = "file")
combat_idle :: proc(state: ^Combat_State, config: ^Combat_Config, bodies: []Combat_Body, i: int, seconds: f64) {
	rules := &config.rules
	fighter := &state.fighters[i]
	body := &bodies[i]
	if !rules.idle_engage || body.moving { return }
	fighter.idle_timer -= seconds
	if fighter.idle_timer > COMBAT_EPSILON { return }
	fighter.idle_timer = max(fighter.idle_timer + rules.idle_check_seconds, 0)
	radius := rules.idle_radius == .Guard_Radius ? body.guard : body.reach
	best, best_distance, best_soldier := -1, max(int), false
	for &other, j in bodies {
		if j == i || state.fighters[j].dead { continue }
		d := cell_steps(body.x, body.y, other.x, other.y)
		if d < 1 || d > radius || !combat_can_target(state, rules, body, &other) { continue }
		soldier := other.flags & MASTER_TYPE_SOLDIER != 0
		if best >= 0 && (best_soldier && !soldier || best_soldier == soldier && d >= best_distance) { continue }
		best, best_distance, best_soldier = j, d, soldier
	}
	if best >= 0 { combat_start(state, i, best, true) }
}

@(private = "file")
combat_fight :: proc(state: ^Combat_State, config: ^Combat_Config, attack: ^Combat_Attack, unit: ^Combat_Unit, bodies: []Combat_Body, i: int, seconds: f64) {
	rules := &config.rules
	fighter := &state.fighters[i]
	body := &bodies[i]
	target := fighter.target
	if target < 0 || target >= len(bodies) { combat_finish(state, i); return }
	// While the attack animation runs the brain is frozen (SPEC 3): the target
	// is checked before a swing and when it ends, not during it.
	valid := !state.fighters[target].dead && combat_can_target(state, rules, body, &bodies[target])
	if !valid && fighter.phase != .Swing { combat_finish(state, i); return }
	victim := &bodies[target]
	remaining := seconds
	for _ in 0 ..< 8 {
		switch fighter.phase {
		case .Approach:
			fighter.chase_timer += remaining
			if rules.give_up_seconds > 0 && fighter.chase_timer > rules.give_up_seconds { combat_finish(state, i); return }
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
				combat_aim(state, rules, attack, bodies, i, 0)
				return
			}
			// Soldier_Guard never chases: out of reach, it pops (SPEC 3.3 state 1).
			if fighter.guard || !rules.follow && fighter.swings > 0 { combat_finish(state, i); return }
			if fighter.repath_timer > 0 { return }
			// On the target's own cell he is not in reach (0x455799); what the
			// original's follow does then is not researched, so he waits.
			if d == 0 { return }
			if !body.moving || !fighter.walking || fighter.goal_x != victim.x || fighter.goal_y != victim.y {
				append(&state.orders, Combat_Order{kind = .Walk, settler = i, x = victim.x, y = victim.y, within = body.reach})
				fighter.walking = true
				fighter.goal_x, fighter.goal_y = victim.x, victim.y
			}
			fighter.repath_timer = rules.repath_seconds
			return
		case .Turn:
			if !combat_in_reach(body, victim, body.reach) { fighter.phase = .Approach; fighter.elapsed = 0; return }
			fighter.elapsed += remaining
			remaining = 0
			for fighter.facing != fighter.aim && fighter.elapsed + COMBAT_EPSILON >= rules.turn_step_seconds {
				fighter.elapsed -= rules.turn_step_seconds
				diff := (fighter.aim - fighter.facing + 6) % 6
				fighter.facing = (fighter.facing + (diff <= 3 ? 1 : 5)) % 6
			}
			if fighter.facing != fighter.aim { return }
			combat_begin_swing(state, bodies, i, max(fighter.elapsed, 0))
			return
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
			// Soldier_Guard strikes exactly once and pops at the animation's end;
			// Waiting's event 140 decides whether he strikes again (SPEC 3.3).
			// An attack whose target died pops at the end too (task 43 state 3).
			if fighter.guard || state.fighters[target].dead || !combat_can_target(state, rules, body, victim) {
				combat_finish(state, i)
				fighter.idle_timer = rules.idle_check_seconds
				return
			}
		case .Pause:
			fighter.elapsed += remaining
			remaining = 0
			if fighter.elapsed + COMBAT_EPSILON < attack.pause_seconds { return }
			left := max(fighter.elapsed - attack.pause_seconds, 0)
			if !unit.loops { combat_finish(state, i); return }
			if state.fighters[target].dead || !combat_in_reach(body, victim, body.reach) {
				fighter.phase = .Approach
				fighter.elapsed = 0
				return
			}
			combat_aim(state, rules, attack, bodies, i, left)
			return
		}
	}
}

// combat_aim faces the target, turning first when he is in another direction
// (4 ticks per 60-degree step, 0x417370), then swings.
@(private = "file")
combat_aim :: proc(state: ^Combat_State, rules: ^Combat_Rules, attack: ^Combat_Attack, bodies: []Combat_Body, i: int, carry: f64) {
	fighter := &state.fighters[i]
	victim := &bodies[fighter.target]
	fighter.aim = combat_facing(bodies[i].x, bodies[i].y, victim.x, victim.y)
	if rules.turn && fighter.facing >= 0 && fighter.facing != fighter.aim && rules.turn_step_seconds > 0 {
		fighter.phase = .Turn
		fighter.elapsed = carry
		return
	}
	fighter.facing = fighter.aim
	combat_begin_swing(state, bodies, i, carry)
}

@(private = "file")
combat_begin_swing :: proc(state: ^Combat_State, bodies: []Combat_Body, i: int, carry: f64) {
	fighter := &state.fighters[i]
	victim := &bodies[fighter.target]
	fighter.phase = .Swing
	fighter.elapsed = carry
	fighter.impacts_done = 0
	fighter.cell_x, fighter.cell_y = victim.x, victim.y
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
	// A struck soldier does not answer here: the original only wakes him
	// (0x45bd1c step 10), and his idle check (event 140) then finds the
	// attacker, whom the hit has just made an enemy.
	if life == 0 { combat_die(state, rules, victim, attacker) }
}
