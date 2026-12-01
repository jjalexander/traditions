package cultures

import "core:fmt"
import "core:math"
import "core:strings"
import "core:testing"

COMBAT_TEST_SHIPPED :: #load("../../config/combat.yaml", string)

// combat_test_animations builds a synthetic attack set: six directions named
// base_E .. base_NE at the given BobOffsets, with one blow Event.
@(private = "file")
combat_test_animations :: proc(set: ^Animation_Set, base: string, offsets: [6]int, bobs: []int, event_frame, event_value: int) {
	if set.animations == nil { set.animations = make([dynamic]Animation) }
	suffixes := COMBAT_DIRECTION_SUFFIXES
	for suffix, d in suffixes {
		animation := Animation{name = strings.concatenate({base, suffix}), bob_offset = offsets[d], frames = len(bobs), speed = 12}
		animation.bobs = make([dynamic]int)
		append(&animation.bobs, ..bobs)
		animation.events = make([dynamic]Animation_Event)
		append(&animation.events, Animation_Event{frame = event_frame, value = event_value})
		append(&set.animations, animation)
	}
}

@(private = "file")
combat_test_destroy_animations :: proc(set: ^Animation_Set) {
	for &animation in set.animations {
		delete(animation.name)
		destroy_animation(&animation)
	}
	delete(set.animations)
}

@(private = "file")
Combat_Test_World :: struct {
	config:     Combat_Config,
	animations: Animation_Set,
	attacks:    [dynamic]Combat_Attack,
	state:      Combat_State,
	bodies:     [dynamic]Combat_Body,
	reader:     Config_Reader,
	// The settlers' life fields (Job_Settler.life in the game).
	lives:      [32]int,
	// Walk orders being carried out (combat_test_step_walking).
	walks:      [32]Combat_Test_Walk,
}

@(private = "file")
Combat_Test_Walk :: struct {
	active:       bool,
	x, y, within: int,
	timer:        int,
}

// Steps one test walker takes per cell.
COMBAT_TEST_STEPS_PER_CELL :: 6

INFANTRY_TEST_BOBS :: []int{8, 9, 10, 11, 12, 13, 14, 0, 2, 4, 6}
PIKEMAN_TEST_BOBS :: []int{9, 10, 11, 12, 13, 15, 0, 2, 4}
ARCHER_TEST_BOBS :: []int{12, 14, 16, 18, 19, 19, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 0, 0, 0, 1, 3, 5, 7, 9, 11}

@(private = "file")
combat_test_world :: proc(world: ^Combat_Test_World, config_text := "") {
	world.reader = Config_Reader{file = "test"}
	world.config = load_combat_config(config_text, &world.reader)
	// The fights here start at once: no peace treaty (its own test below).
	world.config.rules.peace_minutes = 0
	// The original's targeting: any hostile adult, the first hostile house on
	// the cells (spare_harmless has its own test below).
	world.config.rules.spare_harmless = false
	combat_test_animations(&world.animations, "BaseCharacter_Attack_Infantry", {5555, 5571, 5491, 5507, 5523, 5539}, INFANTRY_TEST_BOBS, 9, COMBAT_EVENT_MELEE)
	combat_test_animations(&world.animations, "BaseCharacter_Attack_Pikeman", {5750, 5767, 5682, 5699, 5716, 5733}, PIKEMAN_TEST_BOBS, 2, COMBAT_EVENT_PIKE)
	combat_test_animations(&world.animations, "BaseCharacter_Attack_Archer", {6288, 6318, 6168, 6198, 6228, 6258}, ARCHER_TEST_BOBS, 8, COMBAT_EVENT_ARROW)
	world.attacks = make([dynamic]Combat_Attack)
	for &unit in world.config.units {
		attack := Combat_Attack{}
		// Only the Viking sets exist in the synthetic data.
		if combat_animation_index(&world.animations, strings.concatenate({unit.animation, "_E"}, context.temp_allocator)) >= 0 {
			attack = resolve_combat_attack(&unit, &world.animations, &world.reader)
		}
		append(&world.attacks, attack)
	}
	world.bodies = make([dynamic]Combat_Body)
}

@(private = "file")
combat_test_destroy :: proc(world: ^Combat_Test_World) {
	destroy_combat_state(&world.state)
	delete(world.bodies)
	delete(world.attacks)
	combat_test_destroy_animations(&world.animations)
	destroy_combat_config(&world.config)
	destroy_config_reader(&world.reader)
}

// combat_test_add places a settler: a unit by creatures.cif Name, or a civilian
// ("" with flags).
@(private = "file")
combat_test_add :: proc(world: ^Combat_Test_World, unit_name: string, player, x, y: int, flags := MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER) -> int {
	body := Combat_Body{player = player, x = x, y = y, flags = flags, unit = -1, heading = -1, life = &world.lives[len(world.bodies)]}
	if unit_name != "" {
		body.unit = combat_find_unit(&world.config, unit_name)
		unit := &world.config.units[body.unit]
		body.attack, body.defence, body.reach, body.guard = unit.attack, unit.defence, unit.reach, unit.guard_radius
	}
	append(&world.bodies, body)
	return len(world.bodies) - 1
}

@(private = "file")
combat_test_begin :: proc(world: ^Combat_Test_World) {
	begin_combat_state(&world.state, &world.config, world.bodies[:], 0)
}

@(private = "file")
combat_test_step :: proc(world: ^Combat_Test_World) {
	combat_step(&world.state, &world.config, world.attacks[:], world.bodies[:], SIM_STEP)
}

// combat_test_step_walking runs a step, then carries out its walk orders as the
// walker pool would: one cell per COMBAT_TEST_STEPS_PER_CELL steps toward the
// goal on an empty grid, stopping at once on a Stop.
@(private = "file")
combat_test_step_walking :: proc(world: ^Combat_Test_World) {
	combat_test_step(world)
	for order in world.state.orders {
		walk := &world.walks[order.settler]
		body := &world.bodies[order.settler]
		#partial switch order.kind {
		case .Walk:
			walk^ = Combat_Test_Walk{active = true, x = order.x, y = order.y, within = order.within}
			body.moving = true
			body.walk_failed = false
		case .Stop:
			walk.active = false
			body.moving = false
		}
	}
	for &walk, i in world.walks[:len(world.bodies)] {
		if !walk.active { continue }
		body := &world.bodies[i]
		d := cell_steps(body.x, body.y, walk.x, walk.y)
		if walk.within > 0 && d >= 1 && d <= walk.within || walk.within == 0 && d == 0 {
			walk.active = false
			body.moving = false
			continue
		}
		walk.timer += 1
		if walk.timer < COMBAT_TEST_STEPS_PER_CELL { continue }
		walk.timer = 0
		best := cell_neighbours(body.x, body.y)[0]
		for n in cell_neighbours(body.x, body.y) {
			if cell_steps(n[0], n[1], walk.x, walk.y) < cell_steps(best[0], best[1], walk.x, walk.y) { best = n }
		}
		body.heading = combat_facing(body.x, body.y, best[0], best[1])
		body.x, body.y = best[0], best[1]
	}
}

// combat_test_waits is a walk type with one play-once wait set like
// wait_Infantry_1: 28 frames, Event 140 on frames 6, 14 and 23, turning to SE
// first and ending SE.
@(private = "file")
combat_test_waits :: proc() -> Combat_Waits {
	waits: Combat_Waits
	waits.sets[0] = Combat_Wait{animation = -1, frames = 28, ticks_per_frame = 1, loops = false, start_direction = 1, end_direction = 1, checks = {6, 14, 23, 0, 0, 0, 0, 0}, check_count = 3}
	waits.count = 1
	return waits
}

@(private = "file")
combat_test_near :: proc(seconds, want: f64) -> bool {
	return math.abs(seconds - want) <= SIM_STEP + 1e-9
}

COMBAT_TEST_TICK :: ORIGINAL_TICK_SECONDS

@(test)
combat_damage_follows_the_original_table :: proc(t: ^testing.T) {
	rules := combat_default_rules()
	cases := [?][3]int{
		{50, 50, 25}, {10, 0, 10}, {10, 50, 5}, {15, 20, 12}, {25, 30, 17}, {35, 60, 14}, {20, 50, 10},
		{60, 50, 30}, {70, 60, 28}, {70, 0, 70}, {1, 0, 1}, {1, 20, 0}, {0, 0, 10}, {0, 50, 5},
	}
	for c in cases {
		testing.expectf(t, combat_damage(&rules, c[0], c[1]) == c[2], "attack %d vs defence %d: got %d, want %d", c[0], c[1], combat_damage(&rules, c[0], c[1]), c[2])
	}
	// Swordsman I against swordsman I: 25 a blow, dead after 8 blows.
	life, hits := 200, 0
	for life > 0 { life = max(life - combat_damage(&rules, 50, 50), 0); hits += 1 }
	testing.expect_value(t, hits, 8)
}

// spare_harmless (the user's rule): a soldier's own search passes over a
// hostile civilian next to him and finds the soldier further off; without it
// the original's search finds the civilian when no soldier is in range.
@(test)
combat_spare_harmless_seeks_soldiers_only :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	attacker := combat_test_add(&world, "", 1, 10, 10)
	civilian := combat_test_add(&world, "", 2, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	enemy := combat_test_add(&world, "", 2, 14, 10)
	combat_test_begin(&world)
	combat_set_attitude(&world.state, 1, 2, 0)
	rules := &world.config.rules
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], attacker, 2, false), civilian)
	rules.spare_harmless = true
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], attacker, 2, false), -1)
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], attacker, 6, false), enemy)
}

// The user's rule (targets.neutral_soldiers): neutral players' soldiers seek
// each other out and fight, their civilians are left alone, a tower's archer
// shoots only enemies, and the hits keep both sides neutral.
@(test)
combat_neutral_soldiers_fight_but_stay_neutral :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	rules := &world.config.rules
	rules.spare_harmless, rules.neutral_soldiers = true, true
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	b := combat_test_add(&world, "soldier_a", 1, 11, 10)
	civilian := combat_test_add(&world, "", 1, 10, 12, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	combat_set_attitude(&world.state, 0, 1, 50)
	combat_set_attitude(&world.state, 1, 0, 50)
	testing.expect(t, combat_neutral(&world.state, rules, 0, 1))
	testing.expect(t, !combat_hostile(&world.state, rules, 0, 1))
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], a, 6, false), b)
	testing.expect(t, !combat_can_target(&world.state, rules, &world.bodies[a], &world.bodies[civilian]))
	// A friend's soldier is not fought.
	combat_set_attitude(&world.state, 0, 1, 70)
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], a, 6, false), -1)
	combat_set_attitude(&world.state, 0, 1, 50)
	// An archer in a tower shoots only enemies.
	world.bodies[a].garrison = true
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], a, 6, false), -1)
	world.bodies[a].garrison = false
	// They fight; every hit leaves the struck side neutral.
	hits := 0
	for _ in 0 ..< 60 * 30 {
		combat_test_step_walking(&world)
		for event in world.state.events { if event.kind == .Hit { hits += 1 } }
		if hits >= 2 { break }
	}
	testing.expect(t, hits >= 2)
	testing.expect_value(t, world.state.attitude[0][1], rules.enemy_at_most + 1)
	testing.expect_value(t, world.state.attitude[1][0], rules.enemy_at_most + 1)
	testing.expect(t, combat_neutral(&world.state, rules, 0, 1) && combat_neutral(&world.state, rules, 1, 0))
	testing.expect_value(t, world.lives[civilian], 200)
	// A tower's archer struck at its door stays neutral too.
	combat_set_attitude(&world.state, 1, 0, 50)
	world.bodies[b].garrison = true
	struck := false
	for _ in 0 ..< 60 * 30 {
		combat_test_step_walking(&world)
		for event in world.state.events { if event.kind == .Hit && event.victim == b { struck = true } }
		if struck { break }
	}
	testing.expect(t, struck)
	testing.expect_value(t, world.state.attitude[1][0], rules.enemy_at_most + 1)
	world.bodies[b].garrison = false
	// Off: neutral soldiers leave each other alone.
	rules.neutral_soldiers = false
	testing.expect_value(t, combat_find_enemy(&world.state, rules, world.bodies[:], a, 6, false), -1)
}

// The soldier-count treaty (combat.yaml peace_soldiers, the user's rule): it
// holds until one player has that many living soldiers, whatever the clock
// says, and stays over once it ends.
@(test)
combat_truce_lasts_until_a_player_has_enough_soldiers :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	world.config.rules.peace_minutes = 30
	world.config.rules.peace_soldiers = 3
	civilian :: MASTER_TYPE_HUMAN | MASTER_TYPE_MALE
	combat_test_add(&world, "", 1, 10, 10)
	combat_test_add(&world, "", 1, 11, 10)
	recruit := combat_test_add(&world, "", 1, 12, 10, civilian)
	fallen := combat_test_add(&world, "", 1, 13, 10)
	combat_test_add(&world, "", 2, 40, 40)
	combat_test_begin(&world)
	combat_set_attitude(&world.state, 1, 2, 0)
	world.state.fighters[fallen].dead = true
	world.state.seconds = 60 * 60
	combat_test_step(&world)
	rules := &world.config.rules
	// Two living soldiers (the civilian and the dead one do not count): an hour
	// in, the treaty still holds.
	testing.expect_value(t, world.state.peace_most, 2)
	testing.expect_value(t, world.state.peace_leader, 1)
	testing.expect(t, combat_peace(&world.state, rules))
	testing.expect(t, !combat_hostile(&world.state, rules, 1, 2))
	world.bodies[recruit].flags |= MASTER_TYPE_SOLDIER
	combat_test_step(&world)
	testing.expect(t, world.state.peace_over)
	testing.expect_value(t, world.state.peace_most, 3)
	testing.expect(t, !combat_peace(&world.state, rules))
	testing.expect(t, combat_hostile(&world.state, rules, 1, 2))
	world.bodies[recruit].flags = civilian
	combat_test_step(&world)
	testing.expect(t, !combat_peace(&world.state, rules))
}

@(test)
combat_facing_uses_the_60_degree_sectors :: proc(t: ^testing.T) {
	testing.expect_value(t, combat_facing(10, 10, 11, 10), 0)
	testing.expect_value(t, combat_facing(10, 10, 9, 10), 3)
	// Odd row 11 is shifted right: (10,11) lies SE of (10,10), (9,11) SW.
	testing.expect_value(t, combat_facing(10, 10, 10, 11), 1)
	testing.expect_value(t, combat_facing(10, 10, 9, 11), 2)
	testing.expect_value(t, combat_facing(10, 10, 9, 9), 4)
	testing.expect_value(t, combat_facing(10, 10, 10, 9), 5)
	// Far away, dX 10 dY 2 doubled: E in the original (SPEC 6.2 example).
	testing.expect_value(t, combat_facing(10, 10, 15, 11), 0)
}

@(test)
combat_swordsman_timing_is_the_coordinators_choice :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	unit := combat_find_unit(&world.config, "soldier_a")
	attack := &world.attacks[unit]
	testing.expect(t, attack.ok)
	testing.expect_value(t, attack.frame_count, 11)
	testing.expect_value(t, attack.impacts[0], 9)
	testing.expect(t, math.abs(combat_impact_seconds(attack, 0) - 9 * ATTACK_FRAME_SECONDS) < 1e-9)
	testing.expect(t, math.abs(attack.swing_seconds + attack.pause_seconds - (11 * ATTACK_FRAME_SECONDS + ATTACK_RECOVER_SECONDS)) < 1e-9)
	// Frame 0 draws E block + 8; frame 9 (the blow) bob 4; the last frame holds.
	animation, bob := combat_attack_bob(attack, 0, 0)
	testing.expect_value(t, bob, 5555 + 8)
	testing.expect_value(t, world.animations.animations[animation].name, "BaseCharacter_Attack_Infantry_E")
	_, bob = combat_attack_bob(attack, 2, 9 * ATTACK_FRAME_SECONDS)
	testing.expect_value(t, bob, 5491 + 4)
	_, bob = combat_attack_bob(attack, 0, 5)
	testing.expect_value(t, bob, 5555 + 6)
}

@(test)
combat_duel_lands_blows_at_the_impact_times_until_one_dies :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	b := combat_test_add(&world, "soldier_a", 1, 11, 10)
	combat_test_begin(&world)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	attack := &world.attacks[world.bodies[a].unit]
	cycle := attack.swing_seconds + attack.pause_seconds
	start := -1.0
	lives := make([dynamic]int, context.temp_allocator)
	died := -1
	for step in 0 ..< 60 * 30 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Swing && event.attacker == a && start < 0 { start = event.seconds }
			if event.kind == .Hit && event.attacker == a {
				// The k-th blow lands impact + k x cycle after the first swing began.
				expected := start + combat_impact_seconds(attack, 0) + f64(len(lives)) * cycle
				testing.expectf(t, math.abs(event.seconds - expected) <= SIM_STEP + 1e-9, "blow %d at %.3f, want %.3f", len(lives), event.seconds, expected)
				append(&lives, event.life)
			}
			if event.kind == .Death { died = event.victim }
		}
		if died >= 0 { break }
		_ = step
	}
	if len(lives) >= 2 {
		testing.expect_value(t, lives[0], 175)
		testing.expect_value(t, lives[1], 150)
	}
	// Player 1 rates player 0 at 30 from the start, so the defender's first
	// Guard pass (2 ticks in) strikes, and Guard strikes again every swing + 3
	// ticks (1.162 s) against the attacker's 1.243 s: he lands his eighth blow
	// first.
	testing.expect_value(t, died, a)
	testing.expect_value(t, len(lives), 7)
	testing.expect_value(t, world.lives[b], 25)
	testing.expect(t, world.state.fighters[a].dead)
	// The defender finishes his swing, then his next Guard pass finds nobody:
	// Waiting.
	for _ in 0 ..< 30 { combat_test_step(&world) }
	testing.expect_value(t, world.state.fighters[b].task, Combat_Task.None)
}

// A lone soldier's idle cycle: Waiting, a 72-tick wait, the selector, one
// Soldier_Guard pass that fails, Waiting again (findings 1: period 77 ticks).
@(test)
combat_idle_cycle_waits_72_ticks_then_runs_a_guard_pass :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	combat_test_begin(&world)
	guards := make([dynamic]f64, context.temp_allocator)
	waits := make([dynamic]f64, context.temp_allocator)
	for _ in 0 ..< 60 * 14 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.attacker != g { continue }
			if event.kind == .Guard { append(&guards, event.seconds) }
			if event.kind == .Wait { append(&waits, event.seconds) }
		}
	}
	testing.expect(t, len(guards) >= 3 && len(waits) >= 3)
	if len(guards) < 3 || len(waits) < 3 { return }
	start := SIM_STEP
	// A new creature: the selector next tick, Guard the tick after.
	testing.expectf(t, combat_test_near(guards[0], start + 2 * COMBAT_TEST_TICK), "first guard pass at %.3f", guards[0])
	for k in 0 ..< 2 {
		// Guard fails: Waiting state 0 next tick, the spread test, the wait.
		testing.expectf(t, combat_test_near(waits[k], guards[k] + 3 * COMBAT_TEST_TICK), "wait %d at %.3f after guard %.3f", k, waits[k], guards[k])
		// 72 ticks, the pop, the selector, Guard.
		testing.expectf(t, combat_test_near(guards[k + 1], waits[k] + 74 * COMBAT_TEST_TICK), "guard %d at %.3f after wait %.3f", k + 1, guards[k + 1], waits[k])
		testing.expectf(t, combat_test_near(guards[k + 1] - guards[k], 77 * COMBAT_TEST_TICK), "period %.3f", guards[k + 1] - guards[k])
	}
}

// Event 140 on a wait frame finds an enemy within reach: the wait ends and
// Soldier_Guard runs the next tick. The play-once set turns to SE first and
// faces EndDirection at its end.
@(test)
combat_wait_event_140_starts_guard_the_next_tick :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	waits := combat_test_waits()
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	enemy := combat_test_add(&world, "", 1, 20, 20, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	world.bodies[g].waits = &waits
	combat_test_begin(&world)
	// He faces W, so the wait turns him two steps to SE first: 8 ticks.
	world.state.fighters[g].facing = 3
	wait_start, guard := -1.0, -1.0
	for _ in 0 ..< 60 * 4 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.attacker != g { continue }
			if event.kind == .Wait && wait_start < 0 { wait_start = event.seconds }
			if event.kind == .Guard && wait_start >= 0 && guard < 0 { guard = event.seconds }
		}
		// The enemy steps next to him after frame 6 has passed (turn 8 ticks,
		// frame 6 at 8 + 5 ticks), before frame 14.
		if wait_start >= 0 && world.state.seconds > wait_start + 16 * COMBAT_TEST_TICK { world.bodies[enemy].x, world.bodies[enemy].y = 11, 10 }
		if guard >= 0 { break }
	}
	testing.expect(t, wait_start >= 0 && guard >= 0)
	// Frame 14 enters at turn end + 13 ticks = 21 ticks; Guard one tick later.
	testing.expectf(t, combat_test_near(guard, wait_start + 22 * COMBAT_TEST_TICK), "guard at %.3f, wait at %.3f", guard, wait_start)
	// It struck him without a wait in between.
	struck := false
	for _ in 0 ..< 60 * 2 {
		combat_test_step(&world)
		for event in world.state.events { if event.kind == .Hit && event.attacker == g { struck = true } }
	}
	testing.expect(t, struck)
	// A wait with no enemy: the set ends after its 28 frames facing SE.
	lone: Combat_Test_World
	combat_test_world(&lone)
	defer combat_test_destroy(&lone)
	h := combat_test_add(&lone, "soldier_a", 0, 10, 10)
	lone.bodies[h].waits = &waits
	combat_test_begin(&lone)
	lone.state.fighters[h].facing = 0
	for _ in 0 ..< 60 * 4 { combat_test_step(&lone) }
	testing.expect_value(t, lone.state.fighters[h].idle, Combat_Idle.Wait)
	testing.expect(t, lone.state.fighters[h].wait_done)
	testing.expect_value(t, lone.state.fighters[h].facing, 1)
}

// Soldier_Guard rolls its relocation before the enemy test: on a shared cell,
// with the roll made certain, he walks off first and strikes on the next pass.
@(test)
combat_guard_relocation_roll_comes_before_the_strike :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "units:\n  soldier_a:\n    relocate_one_in: 1\n")
	defer combat_test_destroy(&world)
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	_ = combat_test_add(&world, "", 0, 10, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	enemy := combat_test_add(&world, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	order: [dynamic]Combat_Event_Kind
	order.allocator = context.temp_allocator
	for _ in 0 ..< 60 * 4 {
		combat_test_step_walking(&world)
		for event in world.state.events {
			if event.attacker == g && (event.kind == .Relocate || event.kind == .Swing) { append(&order, event.kind) }
		}
	}
	testing.expect(t, len(order) >= 2)
	if len(order) >= 2 {
		testing.expect_value(t, order[0], Combat_Event_Kind.Relocate)
		testing.expect_value(t, order[1], Combat_Event_Kind.Swing)
	}
	testing.expect(t, world.bodies[g].x != 10 || world.bodies[g].y != 10)
	testing.expect(t, world.lives[enemy] < 200)
}

// Soldier_Guard charges the nearest enemy soldier within 12 cells and stops as
// soon as any enemy is within AttackRange, then strikes that one.
@(test)
combat_guard_pursuit_stops_at_attack_range :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	// An enemy soldier (no unit, so he stands) 10 cells east is preferred over
	// the adult on the way.
	soldier := combat_test_add(&world, "", 1, 20, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER)
	adult := combat_test_add(&world, "", 1, 15, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	pursued, stopped, struck := -1, false, -1
	goal_x := -1
	for _ in 0 ..< 60 * 10 {
		combat_test_step_walking(&world)
		for event in world.state.events {
			if event.attacker != g { continue }
			if event.kind == .Pursue && pursued < 0 { pursued = event.victim; goal_x = world.state.fighters[g].goal_x }
			if event.kind == .Swing && struck < 0 { struck = event.victim }
		}
		for order in world.state.orders { if order.kind == .Stop && order.settler == g { stopped = true } }
		if struck >= 0 { break }
	}
	testing.expect_value(t, pursued, soldier)
	testing.expect(t, stopped)
	testing.expect_value(t, struck, adult)
	testing.expect(t, combat_in_reach(&world.bodies[g], &world.bodies[adult], 1))
	testing.expect(t, world.bodies[g].x < goal_x)
}

// After a Soldier_Guard strike the selector gives Guard again: the next swing
// starts swing + 3 ticks later, with no wait animation between.
@(test)
combat_guard_strikes_again_without_a_wait :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	enemy := combat_test_add(&world, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	// Full defence: his blows do no damage, so the target stays.
	world.bodies[enemy].defence = 100
	swings := make([dynamic]f64, context.temp_allocator)
	waits_between := 0
	for _ in 0 ..< 60 * 6 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.attacker != g { continue }
			if event.kind == .Swing { append(&swings, event.seconds) }
			if event.kind == .Wait && len(swings) > 0 { waits_between += 1 }
		}
	}
	attack := &world.attacks[world.bodies[g].unit]
	testing.expect(t, len(swings) >= 4)
	for k in 1 ..< len(swings) {
		testing.expectf(t, combat_test_near(swings[k] - swings[k - 1], attack.swing_seconds + 3 * COMBAT_TEST_TICK), "swing %d after %.3f s", k, swings[k] - swings[k - 1])
	}
	testing.expect_value(t, waits_between, 0)
}

// Stop! skips the guard-radius chase once: the next tick only the AttackRange
// test runs, and the chase comes with the Guard pass after the next wait.
@(test)
combat_stop_skips_the_guard_radius_scan_once :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	_ = combat_test_add(&world, "", 1, 15, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	civilian := combat_test_add(&world, "", 0, 4, 4, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	testing.expect(t, !combat_stop(&world.state, &world.config, world.bodies[:], civilian))
	testing.expect(t, combat_stop(&world.state, &world.config, world.bodies[:], g))
	first_pursuit, first_wait := -1.0, -1.0
	for _ in 0 ..< 60 * 10 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.attacker != g { continue }
			if event.kind == .Pursue && first_pursuit < 0 { first_pursuit = event.seconds }
			if event.kind == .Wait && first_wait < 0 { first_wait = event.seconds }
		}
		if first_pursuit >= 0 { break }
	}
	// Stop -> state 1 next tick (fails: nobody in reach) -> Waiting -> the wait
	// 3 ticks later; the chase only at the Guard pass 74 ticks after that.
	testing.expectf(t, combat_test_near(first_wait, SIM_STEP + 4 * COMBAT_TEST_TICK), "wait at %.3f", first_wait)
	testing.expectf(t, first_pursuit >= 0 && combat_test_near(first_pursuit, first_wait + 74 * COMBAT_TEST_TICK), "pursuit at %.3f", first_pursuit)
}

// A Go to answers nothing on the way; its arrival runs the selector, and the
// Guard pass after it charges an enemy within 12 cells.
@(test)
combat_go_to_arrival_runs_a_guard_pass :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	g := combat_test_add(&world, "soldier_a", 0, 10, 10)
	enemy := combat_test_add(&world, "", 1, 30, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	// He walks by the player's order past the enemy, who is within reach on the way.
	world.bodies[g].ordered = true
	world.bodies[g].moving = true
	world.bodies[enemy].x = 11
	early := false
	for _ in 0 ..< 60 {
		combat_test_step(&world)
		for event in world.state.events { if event.attacker == g && (event.kind == .Guard || event.kind == .Engage) { early = true } }
	}
	testing.expect(t, !early)
	// He arrives 5 cells from the enemy.
	world.bodies[g].ordered = false
	world.bodies[g].moving = false
	world.bodies[enemy].x = 15
	arrived := world.state.seconds
	guard, pursued := -1.0, false
	for _ in 0 ..< 30 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.attacker != g { continue }
			if event.kind == .Guard && guard < 0 { guard = event.seconds }
			if event.kind == .Pursue && event.victim == enemy { pursued = true }
		}
	}
	testing.expectf(t, combat_test_near(guard, arrived + SIM_STEP + 2 * COMBAT_TEST_TICK), "guard at %.3f after arrival %.3f", guard, arrived)
	testing.expect(t, pursued)
}

@(private = "file")
Combat_Test_Sleep :: struct {
	calls:    int,
	low_rest: bool,
}

// A struck sleeper's stack is cleared: the selector puts him back to sleep
// below 2500 rest, else he gets up (the errand ends) into Soldier_Guard.
@(test)
combat_struck_sleeper_sleeps_on_or_gets_up :: proc(t: ^testing.T) {
	for low_rest in ([]bool{true, false}) {
		world: Combat_Test_World
		combat_test_world(&world)
		defer combat_test_destroy(&world)
		g := combat_test_add(&world, "soldier_a", 0, 10, 10)
		attacker := combat_test_add(&world, "soldier_a", 1, 11, 10)
		combat_test_begin(&world)
		sleep := Combat_Test_Sleep{low_rest = true}
		world.state.hooks = Combat_Hooks{user = &sleep, sleep = proc(user: rawptr, settler: int) -> bool {
			s := (^Combat_Test_Sleep)(user)
			s.calls += 1
			return s.low_rest
		}}
		world.bodies[g].errand, world.bodies[g].asleep = true, true
		// His first selector sends him to sleep.
		for _ in 0 ..< 10 { combat_test_step(&world) }
		testing.expect_value(t, world.state.fighters[g].idle, Combat_Idle.Errand)
		calls := sleep.calls
		sleep.low_rest = low_rest
		testing.expect(t, !combat_order_attack(&world.state, &world.config, world.bodies[:], g, attacker))
		combat_cancel(&world.state, attacker)
		testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], attacker, g))
		woke, struck_back := false, false
		for _ in 0 ..< 60 * 3 {
			combat_test_step(&world)
			for order in world.state.orders {
				if order.kind == .Wake && order.settler == g {
					woke = true
					world.bodies[g].errand, world.bodies[g].asleep = false, false
				}
			}
			for event in world.state.events { if event.kind == .Swing && event.attacker == g { struck_back = true } }
		}
		testing.expect(t, sleep.calls > calls)
		testing.expectf(t, woke == !low_rest && struck_back == !low_rest, "low rest %v: woke %v struck back %v", low_rest, woke, struck_back)
		if low_rest { testing.expect_value(t, world.state.fighters[g].idle, Combat_Idle.Errand) }
	}
}

// Turning holds the old pose 3 ticks, then steps 60 degrees every 4 ticks;
// facing the target already, the swing starts at once.
@(test)
combat_turn_holds_three_ticks_then_steps_every_four :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	unit := &world.config.units[combat_find_unit(&world.config, "soldier_a")]
	testing.expect_value(t, combat_turn_ticks(unit, 0), 0)
	testing.expect_value(t, combat_turn_ticks(unit, 1), 4)
	testing.expect_value(t, combat_turn_ticks(unit, 3), 12)
	eskimo := &world.config.units[combat_find_unit(&world.config, "escimo archer")]
	testing.expect_value(t, combat_turn_ticks(eskimo, 3), 6)
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	b := combat_test_add(&world, "soldier_a", 1, 9, 10)
	combat_test_begin(&world)
	world.state.fighters[a].facing = 0
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	steps_at: [3]f64 = {-1, -1, -1}
	swing := -1.0
	held := true
	for _ in 0 ..< 120 {
		combat_test_step(&world)
		fighter := &world.state.fighters[a]
		if world.state.seconds < 3 * COMBAT_TEST_TICK + SIM_STEP / 2 && (fighter.turn_done != 0 || fighter.facing != 0) { held = false }
		if fighter.turn_done >= 1 && fighter.turn_done <= 3 && steps_at[fighter.turn_done - 1] < 0 { steps_at[fighter.turn_done - 1] = world.state.seconds }
		for event in world.state.events { if event.kind == .Swing && event.attacker == a && swing < 0 { swing = event.seconds } }
		if swing >= 0 { break }
	}
	testing.expect(t, held)
	order := SIM_STEP
	for k in 0 ..< 3 {
		testing.expectf(t, combat_test_near(steps_at[k], order + f64(4 * (k + 1)) * COMBAT_TEST_TICK), "step %d at %.3f", k + 1, steps_at[k])
	}
	testing.expectf(t, combat_test_near(swing, order + 12 * COMBAT_TEST_TICK), "swing at %.3f", swing)
	testing.expect_value(t, world.state.fighters[a].facing, 3)
	// Already facing him: the next order swings in its first step.
	combat_cancel(&world.state, a)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	before := world.state.seconds
	combat_test_step(&world)
	swung := false
	for event in world.state.events { if event.kind == .Swing && event.attacker == a { swung = true } }
	testing.expect(t, swung && world.state.seconds - before < SIM_STEP + 1e-9)
}

// A right-click on a creature the selected soldier may not attack does
// nothing (never a walk); his own unit is selected; an enemy baby is accepted
// and the attack ends at the adult test.
@(test)
combat_right_click_on_a_neutral_never_walks :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	soldier := combat_test_add(&world, "soldier_a", 0, 10, 10)
	own := combat_test_add(&world, "soldier_a", 0, 30, 30)
	neutral := combat_test_add(&world, "", 2, 12, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	child := combat_test_add(&world, "", 1, 14, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_CHILD)
	animal := combat_test_add(&world, "", 1, 16, 10, MASTER_TYPE_ANIMAL)
	baby := combat_test_add(&world, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_BABY)
	enemy := combat_test_add(&world, "", 1, 40, 40, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	combat_set_attitude(&world.state, 0, 2, 50)
	click :: proc(world: ^Combat_Test_World, selected, target: int) -> Combat_Click {
		return combat_right_click(&world.state, &world.config, world.bodies[:], 0, selected, target)
	}
	testing.expect_value(t, click(&world, soldier, neutral), Combat_Click.Nothing)
	testing.expect_value(t, click(&world, soldier, child), Combat_Click.Nothing)
	testing.expect_value(t, click(&world, soldier, animal), Combat_Click.Nothing)
	testing.expect_value(t, click(&world, soldier, own), Combat_Click.Select)
	testing.expect_value(t, click(&world, -1, enemy), Combat_Click.Nothing)
	testing.expect_value(t, click(&world, soldier, enemy), Combat_Click.Attack)
	testing.expect_value(t, click(&world, soldier, baby), Combat_Click.Attack)
	// The baby order is taken and ends at once, without a blow or a walk.
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], soldier, baby))
	walked := false
	combat_test_step(&world)
	for order in world.state.orders { if order.kind == .Walk && order.settler == soldier { walked = true } }
	testing.expect_value(t, world.state.fighters[soldier].task, Combat_Task.None)
	testing.expect(t, !walked)
	testing.expect_value(t, world.lives[baby], 200)
}

// An ordered attacker on his target's own cell stands and tests again (no
// swing, no step aside); an idle soldier on a shared cell steps aside.
@(test)
combat_attacker_on_the_targets_cell_waits :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	b := combat_test_add(&world, "", 1, 10, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	moved := false
	for _ in 0 ..< 60 {
		combat_test_step(&world)
		for order in world.state.orders { if order.settler == a && order.kind == .Walk { moved = true } }
		for event in world.state.events { testing.expect(t, event.kind != .Swing) }
	}
	testing.expect(t, !moved)
	testing.expect_value(t, world.state.fighters[a].task, Combat_Task.Attack)
	// Idle, on a cell he shares with a friend, he walks to a free one.
	idle: Combat_Test_World
	combat_test_world(&idle)
	defer combat_test_destroy(&idle)
	g := combat_test_add(&idle, "soldier_a", 0, 10, 10)
	_ = combat_test_add(&idle, "", 0, 10, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&idle)
	stepped := false
	for _ in 0 ..< 30 {
		combat_test_step_walking(&idle)
		for order in idle.state.orders { if order.settler == g && order.kind == .Walk && (order.x != 10 || order.y != 10) { stepped = true } }
	}
	testing.expect(t, stepped)
	testing.expect(t, idle.bodies[g].x != 10 || idle.bodies[g].y != 10)
}

@(test)
combat_archer_arrow_lands_after_its_flight :: proc(t: ^testing.T) {
	rules := combat_default_rules()
	// max(3, floor(2d/3) + 1) ticks of 0.083 s (SPEC 4.1).
	for c in ([][2]int{{1, 3}, {6, 5}, {12, 9}}) {
		testing.expectf(t, math.abs(combat_arrow_seconds(&rules, c[0]) - f64(c[1]) * ATTACK_FRAME_SECONDS) < 1e-9, "d=%d: %v s", c[0], combat_arrow_seconds(&rules, c[0]))
	}
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	archer := combat_test_add(&world, "archer_a", 0, 10, 10)
	target := combat_test_add(&world, "", 1, 16, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	runner := combat_test_add(&world, "", 1, 16, 12, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], archer, target))
	released, landed := -1.0, -1.0
	for _ in 0 ..< 60 * 3 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Arrow && released < 0 { released = event.seconds }
			if event.kind == .Hit && landed < 0 { landed = event.seconds }
		}
		if landed >= 0 { break }
	}
	attack := &world.attacks[world.bodies[archer].unit]
	testing.expect(t, released > 0 && math.abs(released - (SIM_STEP + combat_impact_seconds(attack, 0))) <= SIM_STEP + 1e-9)
	testing.expect(t, math.abs(landed - released - combat_arrow_seconds(&world.config.rules, 6)) <= SIM_STEP + 1e-9)
	// 15 x (100 - 0) / 100.
	testing.expect_value(t, world.lives[target], 185)
	// An arrow at a target who leaves the aimed cell and its ring misses (he
	// steps two rows down, off the six neighbours the impact tests).
	combat_cancel(&world.state, archer)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], archer, runner))
	missed := false
	for _ in 0 ..< 60 * 3 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Arrow { world.bodies[runner].y = 14 }
			if event.kind == .Miss { missed = true }
		}
		if missed { break }
	}
	testing.expect(t, missed)
	testing.expect_value(t, world.lives[runner], 200)
}

// combat_test_x_at is the x on row y that lies d cell steps east of (x0, y).
@(private = "file")
combat_test_x_at :: proc(x0, y, d: int) -> int {
	for x in x0 ..< x0 + 4 * d + 4 {
		if cell_steps(x0, y, x, y) == d { return x }
	}
	return -1
}

@(test)
combat_garrison_archer_shoots_within_the_house_radius :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	// An Archer I (AttackRange 8) stationed in a tower (ExplorationRadius 20):
	// the house's radius, not his own, decides (SPEC 3.8).
	archer := combat_test_add(&world, "archer_a", 0, 10, 10)
	near := combat_test_add(&world, "", 1, combat_test_x_at(10, 10, 19), 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	far := combat_test_add(&world, "", 1, combat_test_x_at(10, 20, 21), 20, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	_ = far
	testing.expect(t, world.bodies[archer].reach < 19)
	combat_test_begin(&world)
	combat_set_attitude(&world.state, 0, 1, 0)
	body := &world.bodies[archer]
	body.hidden = true
	body.workplace = true
	body.garrison = true
	body.garrison_house = 3
	body.garrison_radius = 20
	// The far one alone: never shot at.
	world.bodies[near].hidden = true
	for _ in 0 ..< 60 * 10 {
		combat_test_step(&world)
		for event in world.state.events { testing.expect(t, event.kind != .Arrow, "no arrow at 21 cells") }
	}
	// The near one comes out: shot at the next scan (at most 52 ticks), the
	// arrow lands on him with the archer's own attack (15 against defence 0).
	world.bodies[near].hidden = false
	arrows, hits := 0, 0
	first := -1.0
	for _ in 0 ..< 60 * 10 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Arrow { arrows += 1; if first < 0 { first = event.seconds } }
			if event.kind == .Hit && event.victim == near { hits += 1 }
		}
	}
	testing.expect(t, arrows >= 2, "several arrows in 10 s")
	testing.expect_value(t, hits, arrows - (world.state.arrows != nil ? len(world.state.arrows) : 0))
	testing.expect_value(t, world.lives[near], 200 - 15 * hits)
	attack := &world.attacks[body.unit]
	testing.expect(t, first > 10 && first - 10 <= original_ticks_to_seconds(52) + combat_impact_seconds(attack, 0) + SIM_STEP + 1e-9)
	// Arrows follow each other one animation and two states apart.
	testing.expect(t, arrows <= int(10 / (attack.swing_seconds + 2 * COMBAT_TEST_TICK)) + 1)
}

@(test)
combat_garrison_scan_waits_52_ticks_when_nobody_is_near :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	archer := combat_test_add(&world, "archer_a", 0, 10, 10)
	enemy := combat_test_add(&world, "", 1, 14, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	combat_set_attitude(&world.state, 0, 1, 0)
	body := &world.bodies[archer]
	body.hidden, body.workplace, body.garrison, body.garrison_radius = true, true, true, 20
	world.bodies[enemy].hidden = true
	// In at 0; state 1 one tick later finds nobody; the next scan is 52 ticks
	// on. The enemy appears just after the first scan.
	steps := 0
	for steps < 10 {
		combat_test_step(&world)
		steps += 1
	}
	world.bodies[enemy].hidden = false
	swung := -1.0
	for _ in 0 ..< 60 * 6 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Swing && swung < 0 { swung = event.seconds }
		}
		if swung >= 0 { break }
	}
	// Entered at step 1 (SIM_STEP); first scan 1 tick later; second 52 ticks
	// after it.
	want := SIM_STEP + original_ticks_to_seconds(1) + original_ticks_to_seconds(52)
	testing.expectf(t, combat_test_near(swung, want), "second scan at %v s, want %v s", swung, want)
	// He leaves the house: the garrison state ends and a shot in hand is dropped.
	body.garrison = false
	combat_test_step(&world)
	testing.expect(t, world.state.fighters[archer].idle != .Garrison)
	testing.expect_value(t, world.state.fighters[archer].task, Combat_Task.None)
}

@(test)
combat_blow_lands_on_the_captured_cell_and_its_ring :: proc(t: ^testing.T) {
	// The cells in the original's order: centre, then E SE SW W NW NE on the
	// odd-row-shifted grid (table 0x4b582c; SPEC 2.3).
	even := [7][2]int{{11, 10}, {12, 10}, {11, 11}, {10, 11}, {10, 10}, {10, 9}, {11, 9}}
	odd := [7][2]int{{11, 11}, {12, 11}, {12, 12}, {11, 12}, {10, 11}, {11, 10}, {12, 10}}
	for i in 0 ..< COMBAT_BLOW_CELLS {
		x, y := combat_blow_cell(11, 10, i)
		testing.expectf(t, x == even[i][0] && y == even[i][1], "even row cell %d: %d,%d", i, x, y)
		x, y = combat_blow_cell(11, 11, i)
		testing.expectf(t, x == odd[i][0] && y == odd[i][1], "odd row cell %d: %d,%d", i, x, y)
	}
	run :: proc(t: ^testing.T, to: [2]int) -> (hit, missed: bool, life: int) {
		world: Combat_Test_World
		combat_test_world(&world, "engage:\n  idle_engage: false\n")
		defer combat_test_destroy(&world)
		a := combat_test_add(&world, "soldier_a", 0, 10, 10)
		b := combat_test_add(&world, "soldier_a", 1, 11, 10)
		combat_test_begin(&world)
		testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
		combat_test_step(&world)
		testing.expect_value(t, world.state.fighters[a].phase, Combat_Phase.Swing)
		// He steps away before frame 9.
		world.bodies[b].x, world.bodies[b].y = to[0], to[1]
		for _ in 0 ..< 50 {
			combat_test_step(&world)
			for event in world.state.events {
				if event.kind == .Miss { missed = true }
				if event.kind == .Hit { hit = true }
			}
		}
		return hit, missed, world.lives[b]
	}
	// To a neighbour of the captured cell (11, 10): the blow still finds him
	// there, 2 cells from the attacker or not.
	hit, missed, life := run(t, {10, 9})
	testing.expect(t, hit && !missed)
	testing.expect_value(t, life, 175)
	hit, missed, life = run(t, {11, 9})
	testing.expect(t, hit && !missed)
	testing.expect_value(t, cell_steps(10, 10, 11, 9), 2)
	// Off the captured cell and its ring (two cells from it, still next to the
	// attacker): missed.
	hit, missed, life = run(t, {9, 10})
	testing.expect(t, missed && !hit)
	testing.expect_value(t, life, 200)
}

@(test)
combat_never_targets_own_side_animals_or_children :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	own := combat_test_add(&world, "soldier_a", 0, 11, 10)
	child := combat_test_add(&world, "", 1, 9, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_CHILD)
	baby := combat_test_add(&world, "", 1, 10, 9, MASTER_TYPE_HUMAN | MASTER_TYPE_BABY)
	animal := combat_test_add(&world, "", 1, 10, 11, MASTER_TYPE_ANIMAL)
	critter := combat_test_add(&world, "", 255, 11, 11, MASTER_TYPE_HUMAN)
	enemy := combat_test_add(&world, "", 1, 12, 12, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	for target in ([]int{own, child, animal, critter}) {
		testing.expectf(t, !combat_order_attack(&world.state, &world.config, world.bodies[:], a, target), "target %d accepted", target)
	}
	// A baby passes the click filter (0x434eb2); task 43 drops it at its adult
	// test, and no blow ever hits it.
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, baby))
	combat_cancel(&world.state, a)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, enemy))
	combat_cancel(&world.state, a)
	// Idle, he engages none of his neighbours, and nobody loses life.
	for _ in 0 ..< 120 { combat_test_step(&world) }
	for _, i in world.state.fighters {
		testing.expectf(t, world.lives[i] == 200, "settler %d lost life", i)
	}
	testing.expect_value(t, world.state.fighters[a].task, Combat_Task.None)
}

@(test)
combat_death_releases_the_creature :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_c", 0, 10, 10)
	b := combat_test_add(&world, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	world.lives[b] = 30
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	killed, removed := false, false
	for _ in 0 ..< 120 {
		combat_test_step(&world)
		for order in world.state.orders {
			if order.settler == b && order.kind == .Kill { killed = true }
			if order.settler == b && order.kind == .Remove { removed = true }
		}
	}
	testing.expect(t, killed && removed)
	testing.expect(t, world.state.fighters[b].dead)
	testing.expect_value(t, world.lives[b], 0)
	testing.expect_value(t, world.state.fighters[a].task, Combat_Task.None)

	// The session frees his workplace place and keeps his index.
	session: Job_Session
	session.settlers = make([dynamic]Job_Settler)
	session.workplaces = make([dynamic]Job_Workplace)
	defer delete(session.settlers)
	defer delete(session.workplaces)
	place := Job_Workplace{workers = 1}
	place.taken[0] = true
	append(&session.workplaces, place)
	append(&session.settlers, Job_Settler{workplace = 0, slot = .Worker, place = 0})
	job_session_kill(&session, 0)
	testing.expect(t, session.settlers[0].dead)
	testing.expect_value(t, session.settlers[0].workplace, -1)
	testing.expect_value(t, session.workplaces[0].workers, 0)
	testing.expect(t, !session.workplaces[0].taken[0])
}

@(test)
combat_spearman_strikes_from_two_cells :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "spearman_a", 0, 10, 10)
	b := combat_test_add(&world, "soldier_a", 1, 12, 10)
	combat_test_begin(&world)
	testing.expect_value(t, world.bodies[a].reach, 2)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	hit_life := -1
	walked := false
	for _ in 0 ..< 60 {
		combat_test_step(&world)
		for order in world.state.orders { if order.kind == .Walk { walked = true } }
		for event in world.state.events { if event.kind == .Hit { hit_life = event.life } }
		if hit_life >= 0 { break }
	}
	testing.expect(t, !walked)
	// 20 x (100 - 50) / 100 = 10, on Attack_Pikeman's frame 2.
	testing.expect_value(t, hit_life, 190)
}

// combat_test_house adds a house of `player` with its position and entry
// cells; ConstructionSet 2 (homes and workshops) is 600.
@(private = "file")
combat_test_house :: proc(world: ^Combat_Test_World, player, x, y, door_x, door_y: int, set := 2) -> int {
	return combat_add_house(&world.state, &world.config.rules, player, x, y, door_x, door_y, set)
}

@(private = "file")
combat_test_house_hits :: proc(world: ^Combat_Test_World) -> (hits: int, damage: int) {
	for event in world.state.events {
		if event.kind == .House_Hit { hits += 1; damage += event.damage }
	}
	return
}

@(test)
combat_house_condition_damage_and_fire_stages_follow_the_original :: proc(t: ^testing.T) {
	rules := combat_default_rules()
	// 100 x the goods of ConstructionSet 0..5 (0x40427b; SPEC 4.4).
	for want, set in ([6]int{400, 500, 600, 700, 1000, 400}) {
		testing.expectf(t, combat_house_max_condition(&rules, set) == want, "set %d: %d", set, combat_house_max_condition(&rules, set))
	}
	// attack / 10, attack 0 read as 10 (SPEC 2.2): swordsmen 5/6/7, spearmen
	// 2/2/3, archers 1/2/3, a civilian 1, the Eskimo archer 0.
	for c in ([][2]int{{50, 5}, {60, 6}, {70, 7}, {20, 2}, {25, 2}, {30, 3}, {15, 1}, {35, 3}, {0, 1}, {1, 0}}) {
		testing.expectf(t, combat_house_damage(&rules, c[0]) == c[1], "attack %d: %d", c[0], combat_house_damage(&rules, c[0]))
	}
	// stage = min(5, (max - condition) x 6 / max) (0x41a5d6; SPEC 4.6).
	house := Combat_House{max_condition = 600}
	for c in ([][2]int{{600, 0}, {501, 0}, {500, 1}, {400, 2}, {300, 3}, {200, 4}, {100, 5}, {1, 5}}) {
		house.condition = c[0]
		testing.expectf(t, combat_house_fire_stage(&rules, &house) == c[1], "condition %d: stage %d", c[0], combat_house_fire_stage(&rules, &house))
	}
	testing.expect_value(t, combat_house_fire_bits(0), 0)
	testing.expect_value(t, combat_house_fire_bits(1), 16)
	testing.expect_value(t, combat_house_fire_bits(3), 16 | 32 | 64)
	testing.expect_value(t, combat_house_fire_bits(5), 16 | 32 | 64 | 128 | 256)
	// A defence tower (set 1, 500) takes 72 hits of a swordsman III and 167
	// arrows of an archer III (SPEC 2.2); the last one brings it down and counts
	// for the attacker's player.
	for c in ([][2]int{{70, 72}, {35, 167}}) {
		world: Combat_Test_World
		combat_test_world(&world)
		combat_test_begin(&world)
		tower := combat_test_house(&world, 1, 20, 20, 20, 22, 1)
		hits := 0
		for !world.state.houses[tower].destroyed && hits < 1000 {
			combat_hit_house(&world.state, &world.config, 0, -1, tower, c[0])
			hits += 1
		}
		testing.expectf(t, hits == c[1], "attack %d: %d hits", c[0], hits)
		testing.expect_value(t, world.state.houses[tower].condition, 0)
		testing.expect_value(t, world.state.houses_destroyed[1][0], 1)
		// The owner rates the attacker an enemy after the first hit (0x41a737).
		testing.expect_value(t, world.state.attitude[1][0], 0)
		combat_test_destroy(&world)
	}
}

@(test)
combat_melee_on_a_house_cell_hits_the_house_not_the_occupant :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	// A hostile adult standing on the house's entry cell, and an occupant
	// inside (not drawn) on the same cell.
	b := combat_test_add(&world, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	occupant := combat_test_add(&world, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	world.bodies[occupant].hidden = true
	combat_test_begin(&world)
	h := combat_test_house(&world, 1, 13, 8, 11, 10)
	testing.expect_value(t, combat_house_at(&world.state, 11, 10), h)
	testing.expect_value(t, combat_house_at(&world.state, 13, 8), h)
	testing.expect_value(t, combat_house_at(&world.state, 12, 9), -1)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	house_hits, hits := 0, 0
	for _ in 0 ..< 60 {
		combat_test_step(&world)
		n, _ := combat_test_house_hits(&world)
		house_hits += n
		for event in world.state.events { if event.kind == .Hit { hits += 1 } }
	}
	// The captured cell is a house cell: the hostile house is tested first and
	// takes the blow (0x45b101), 50 / 10 = 5.
	testing.expect_value(t, house_hits, 1)
	testing.expect_value(t, hits, 0)
	testing.expect_value(t, world.state.houses[h].condition, 595)
	testing.expect_value(t, world.lives[b], 200)
	testing.expect_value(t, world.lives[occupant], 200)

	// A house of his own side there is not hostile: the blow falls through to
	// the creature on the same cell.
	world2: Combat_Test_World
	combat_test_world(&world2, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world2)
	a2 := combat_test_add(&world2, "soldier_a", 0, 10, 10)
	b2 := combat_test_add(&world2, "", 1, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world2)
	own := combat_test_house(&world2, 0, 13, 8, 11, 10)
	testing.expect(t, combat_order_attack(&world2.state, &world2.config, world2.bodies[:], a2, b2))
	for _ in 0 ..< 60 { combat_test_step(&world2) }
	testing.expect_value(t, world2.lives[b2], 150)
	testing.expect_value(t, world2.state.houses[own].condition, 600)
}

@(test)
combat_arrow_tests_the_house_on_the_aimed_cell_only :: proc(t: ^testing.T) {
	run :: proc(t: ^testing.T, bystander: bool) -> (house_condition, bystander_life: int, missed: bool) {
		world: Combat_Test_World
		combat_test_world(&world, "engage:\n  idle_engage: false\n")
		defer combat_test_destroy(&world)
		archer := combat_test_add(&world, "archer_a", 0, 10, 12)
		target := combat_test_add(&world, "", 1, 16, 12, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
		// The bystander stands NE of the aimed cell; the hostile house's entry
		// cell is E of it, earlier in the order.
		other := combat_test_add(&world, "", 1, 16, 11, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
		if !bystander { world.bodies[other].x, world.bodies[other].y = 30, 30 }
		combat_test_begin(&world)
		h := combat_test_house(&world, 1, 19, 10, 17, 12)
		testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], archer, target))
		for _ in 0 ..< 60 * 4 {
			combat_test_step(&world)
			for event in world.state.events {
				// The target runs off once the arrow is away.
				if event.kind == .Arrow { world.bodies[target].x, world.bodies[target].y = 16, 20 }
				if event.kind == .Miss { missed = true }
			}
			if world.lives[other] < 200 || missed { break }
		}
		return world.state.houses[h].condition, world.lives[other], missed
	}
	// On a neighbour cell an arrow tests creatures only (0x43192e): the house's
	// entry cell E of the aimed cell is passed over, the bystander NE is hit.
	condition, life, missed := run(t, true)
	testing.expect_value(t, condition, 600)
	testing.expect_value(t, life, 185)
	testing.expect(t, !missed)
	// Without him the arrow hits nothing; a melee blow would have hit the house.
	condition, life, missed = run(t, false)
	testing.expect_value(t, condition, 600)
	testing.expect(t, missed)

	// Aimed at the house itself (task 44), the arrow lands on its position
	// cell, where the house is tested: 15 / 10 = 1.
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	archer := combat_test_add(&world, "archer_a", 0, 10, 12)
	combat_test_begin(&world)
	h := combat_test_house(&world, 1, 14, 12, 14, 13)
	testing.expect(t, combat_order_attack_house(&world.state, &world.config, world.bodies[:], archer, h))
	walked := false
	for _ in 0 ..< 60 * 4 {
		combat_test_step(&world)
		for order in world.state.orders { if order.kind == .Walk { walked = true } }
		if world.state.houses[h].condition < 600 { break }
	}
	// Within reach (4 < 8) he shoots from where he stands.
	testing.expect(t, !walked)
	testing.expect_value(t, world.state.houses[h].condition, 599)
}

// The user's rule (the original walks him to the entry cell): a melee soldier
// beside the house's footprint strikes it from there, with no walk to the door,
// and his blows land on its position cell [O: the user: melee attackers should
// not need to go to the building's door to attack it].
@(test)
combat_melee_soldier_beside_a_house_strikes_it_from_there :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	// East of the footprint, the door on its west side.
	a := combat_test_add(&world, "soldier_c", 0, 18, 10)
	combat_test_begin(&world)
	base := [][2]int{{16, 10}, {17, 10}, {16, 11}, {17, 11}}
	h := combat_add_house(&world.state, &world.config.rules, 1, 16, 10, 15, 10, 0, base)
	testing.expect(t, combat_beside_house(&world.state.houses[h], 18, 10))
	testing.expect(t, !combat_beside_house(&world.state.houses[h], 20, 10))
	// Three blows of 7 from 21.
	world.state.houses[h].condition = 21
	testing.expect(t, combat_order_attack_house(&world.state, &world.config, world.bodies[:], a, h))
	walked := false
	for _ in 0 ..< 60 * 20 {
		combat_test_step_walking(&world)
		for order in world.state.orders { if order.kind == .Walk { walked = true } }
		if world.state.houses[h].destroyed && world.state.fighters[a].task == .None { break }
	}
	testing.expect(t, !walked)
	testing.expect(t, world.bodies[a].x == 18 && world.bodies[a].y == 10)
	testing.expect(t, world.state.houses[h].destroyed)
}

@(test)
combat_soldier_ordered_onto_a_house_swings_until_it_falls :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_c", 0, 10, 10)
	civilian := combat_test_add(&world, "", 0, 9, 9, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	h := combat_test_house(&world, 1, 16, 10, 14, 10, 0)
	own := combat_test_house(&world, 0, 16, 20, 14, 20)
	neutral := combat_test_house(&world, 2, 16, 30, 14, 30)
	combat_set_attitude(&world.state, 0, 2, 50)
	// The right-click (0x43300b): a hostile house with a soldier selected is
	// attacked; his own house, a neutral one, no soldier selected: nothing.
	testing.expect_value(t, combat_right_click_house(&world.state, &world.config, world.bodies[:], 0, a, h), Combat_Click.Attack)
	testing.expect_value(t, combat_right_click_house(&world.state, &world.config, world.bodies[:], 0, a, own), Combat_Click.Nothing)
	testing.expect_value(t, combat_right_click_house(&world.state, &world.config, world.bodies[:], 0, a, neutral), Combat_Click.Nothing)
	testing.expect_value(t, combat_right_click_house(&world.state, &world.config, world.bodies[:], 0, -1, h), Combat_Click.Nothing)
	testing.expect_value(t, combat_right_click_house(&world.state, &world.config, world.bodies[:], 0, civilian, h), Combat_Click.Nothing)
	testing.expect(t, !combat_order_attack_house(&world.state, &world.config, world.bodies[:], a, own))
	testing.expect(t, !combat_order_attack_house(&world.state, &world.config, world.bodies[:], a, neutral))
	// Three blows of 7 from 21.
	world.state.houses[h].condition = 21
	testing.expect(t, combat_order_attack_house(&world.state, &world.config, world.bodies[:], a, h))
	testing.expect_value(t, world.state.fighters[a].task, Combat_Task.Attack_House)
	first_swing, destroyed_at := -1.0, -1.0
	blows := make([dynamic]f64, context.temp_allocator)
	for _ in 0 ..< 60 * 20 {
		combat_test_step_walking(&world)
		for event in world.state.events {
			if event.kind == .Swing && first_swing < 0 { first_swing = event.seconds }
			if event.kind == .House_Hit { append(&blows, event.seconds) }
			if event.kind == .House_Destroyed { destroyed_at = event.seconds }
		}
		if destroyed_at >= 0 && world.state.fighters[a].task == .None { break }
	}
	// A melee soldier walks to the door and swings from there at the house's
	// position cell (SPEC 3.9).
	testing.expect(t, world.bodies[a].x == 14 && world.bodies[a].y == 10)
	testing.expect_value(t, len(blows), 3)
	attack := &world.attacks[world.bodies[a].unit]
	cycle := attack.swing_seconds + attack.pause_seconds
	for blow, k in blows {
		testing.expectf(t, combat_test_near(blow, first_swing + combat_impact_seconds(attack, 0) + f64(k) * cycle), "blow %d at %v", k, blow - first_swing)
	}
	testing.expect(t, world.state.houses[h].destroyed)
	testing.expect_value(t, world.state.houses_destroyed[1][0], 1)
	testing.expect_value(t, combat_house_at(&world.state, 14, 10), -1)
	// The next state 2 finds the house gone: a failure pop, so he waits
	// (buildings.md 2).
	fighter := &world.state.fighters[a]
	testing.expect_value(t, fighter.task, Combat_Task.None)
	testing.expect(t, fighter.idle == .Brain && fighter.brain == .Waiting)
	testing.expect(t, !combat_order_attack_house(&world.state, &world.config, world.bodies[:], a, h))
}

@(test)
combat_house_destruction_ejects_everyone_alive_and_clears_links :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], [][2]int{{24, 18}, {16, 24}, {26, 22}}))
	economy := &fixture.base.economy
	session := &fixture.base.session
	houses := &fixture.base.jobs.houses
	joiner_tent :: 1
	// The woman lives in the joiner's tent.
	session.settlers[4].home, session.settlers[4].has_home = joiner_tent, true
	inside := 0
	for _ in 0 ..< 120 {
		run_economy(&fixture, 1)
		inside = 0
		for &walker in economy.pool.walkers { if walker.hidden && walker.inside == joiner_tent { inside += 1 } }
		if inside > 0 { break }
	}
	testing.expect(t, inside > 0)
	testing.expect(t, economy_house_references(economy, session, joiner_tent) > 0)
	ejected := economy_destroy_house(economy, session, houses, &fixture.landscape, joiner_tent)
	testing.expect_value(t, ejected, inside)
	// Everyone comes out alive at the door, and nothing names the house.
	for &walker, i in economy.pool.walkers {
		testing.expectf(t, !walker.dead && !session.settlers[i].dead, "walker %d died", i)
		testing.expectf(t, walker.inside != joiner_tent, "walker %d still inside", i)
	}
	testing.expect_value(t, economy_house_references(economy, session, joiner_tent), 0)
	testing.expect(t, session.workplaces[joiner_tent].destroyed)
	testing.expect_value(t, session.settlers[2].workplace, -1)
	testing.expect_value(t, session.settlers[3].workplace, -1)
	testing.expect(t, !session.settlers[4].has_home)
	testing.expect(t, economy_house_closed(economy, joiner_tent))
	testing.expect(t, !economy.stocks[joiner_tent].storage && economy.stocks[joiner_tent].capacity == {})
	testing.expect_value(t, job_session_assign(session, 2, joiner_tent), Assign_Result.Not_Yours)
	// Later on nobody goes in or names it, and the other houses work on.
	cycles := economy.counts.trips
	run_economy(&fixture, 60)
	for &walker in economy.pool.walkers { testing.expect(t, !walker.dead && walker.inside != joiner_tent) }
	testing.expect_value(t, economy_house_references(economy, session, joiner_tent), 0)
	testing.expect(t, economy.counts.trips > cycles)
	_ = houses
}

@(test)
combat_forced_exit_below_ten_percent_puts_everyone_out_and_bars_entry :: proc(t: ^testing.T) {
	// The user's rule, not the original's: below 10% of its full condition a
	// house is closed; a fallen house always is.
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	combat_test_begin(&world)
	rules := &world.config.rules
	testing.expect_value(t, rules.forced_exit_below, 0.10)
	h := combat_test_house(&world, 1, 20, 20, 20, 22)
	house := &world.state.houses[h]
	house.condition = 64
	testing.expect(t, !combat_house_closed(rules, house))
	// A swordsman I's hit (5): 59 < 60 closes it.
	combat_hit_house(&world.state, &world.config, 0, -1, h, 50)
	testing.expect_value(t, house.condition, 59)
	testing.expect(t, combat_house_closed(rules, house))
	house.condition = 60
	testing.expect(t, !combat_house_closed(rules, house))

	// In the economy: everyone inside comes out alive, and while it stays closed
	// nobody goes in; the workplace links are kept. Open again, they go back.
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	lines := economy_world_mission_lines()
	testing.expect(t, build_economy_world(&fixture, lines[:], [][2]int{{24, 18}, {16, 24}, {26, 22}}))
	economy := &fixture.base.economy
	session := &fixture.base.session
	joiner_tent :: 1
	count_inside :: proc(economy: ^Economy, house: int) -> int {
		n := 0
		for &walker in economy.pool.walkers { if walker.hidden && walker.inside == house { n += 1 } }
		return n
	}
	for _ in 0 ..< 120 {
		run_economy(&fixture, 1)
		if count_inside(economy, joiner_tent) > 0 { break }
	}
	inside := count_inside(economy, joiner_tent)
	testing.expect(t, inside > 0)
	economy_set_house_closed(economy, joiner_tent, true)
	testing.expect_value(t, economy_eject_house(economy, joiner_tent), inside)
	testing.expect_value(t, count_inside(economy, joiner_tent), 0)
	for _ in 0 ..< 60 {
		run_economy(&fixture, 1)
		testing.expect_value(t, count_inside(economy, joiner_tent), 0)
	}
	for &walker, i in economy.pool.walkers { testing.expectf(t, !walker.dead && !session.settlers[i].dead, "walker %d died", i) }
	testing.expect_value(t, session.settlers[2].workplace, joiner_tent)
	testing.expect_value(t, session.settlers[3].workplace, joiner_tent)
	economy_set_house_closed(economy, joiner_tent, false)
	back := false
	for _ in 0 ..< 60 {
		run_economy(&fixture, 1)
		if count_inside(economy, joiner_tent) > 0 { back = true; break }
	}
	testing.expect(t, back)
}

@(test)
combat_forced_exit_threshold_zero_keeps_the_original :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "buildings:\n  forced_exit_below: 0\n")
	defer combat_test_destroy(&world)
	testing.expect_value(t, len(world.reader.warnings), 0)
	combat_test_begin(&world)
	rules := &world.config.rules
	testing.expect_value(t, rules.forced_exit_below, 0.0)
	h := combat_test_house(&world, 1, 20, 20, 20, 22)
	house := &world.state.houses[h]
	// Only destruction closes a house (ejects its occupants): at 1 it is open.
	house.condition = 5
	combat_hit_house(&world.state, &world.config, 0, -1, h, 40)
	testing.expect_value(t, house.condition, 1)
	testing.expect(t, !combat_house_closed(rules, house))
	combat_hit_house(&world.state, &world.config, 0, -1, h, 40)
	testing.expect(t, house.destroyed && combat_house_closed(rules, house))
}

@(test)
combat_building_config_keys_load_and_warn :: proc(t: ^testing.T) {
	text := `buildings:
  condition_per_good: 50
  construction_goods: [1, 2, 3, 4, 5, 6]
  damage_divisor: 5
  fire_stages: 3
  fire_scale: 4
  forced_exit_below: 0.25
`
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config(text, &reader)
	defer destroy_combat_config(&config)
	testing.expect_value(t, len(reader.warnings), 0)
	rules := &config.rules
	testing.expect_value(t, combat_house_max_condition(rules, 4), 250)
	testing.expect_value(t, combat_house_damage(rules, 50), 10)
	house := Combat_House{condition = 1, max_condition = 100}
	testing.expect_value(t, combat_house_fire_stage(rules, &house), 3)
	house.condition = 24
	testing.expect(t, combat_house_closed(rules, &house))
	house.condition = 25
	testing.expect(t, !combat_house_closed(rules, &house))

	bad := `buildings:
  construction_goods: [4, 5]
  forced_exit_below: 2
  fire_stages: 9
  typo: 1
`
	reader2 := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader2)
	config2 := load_combat_config(bad, &reader2)
	defer destroy_combat_config(&config2)
	// typo, construction_goods, forced_exit_below, fire_stages: each keeps the default.
	testing.expect_value(t, len(reader2.warnings), 4)
	defaults := combat_default_rules()
	testing.expect(t, config2.rules.house_construction_goods == defaults.house_construction_goods)
	testing.expect_value(t, config2.rules.forced_exit_below, 0.10)
	testing.expect_value(t, config2.rules.house_fire_stages, 5)
}

@(test)
combat_shipped_config_equals_the_built_in_defaults :: proc(t: ^testing.T) {
	reader := Config_Reader{file = COMBAT_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	loaded := load_combat_config(COMBAT_TEST_SHIPPED, &reader)
	defer destroy_combat_config(&loaded)
	builtin := combat_default_config()
	defer destroy_combat_config(&builtin)
	for warning in reader.warnings { testing.expectf(t, false, "warning: %s", warning) }
	testing.expect_value(t, loaded.rules.blow_lands_on, builtin.rules.blow_lands_on)
	combat_test_expect_rules(t, &loaded.rules, &builtin.rules)
	testing.expect_value(t, len(loaded.units), len(builtin.units))
	for &unit, i in builtin.units {
		if i >= len(loaded.units) { break }
		combat_test_expect_unit(t, &loaded.units[i], &unit)
	}
}

@(private = "file")
combat_test_expect_rules :: proc(t: ^testing.T, got, want: ^Combat_Rules) {
	a, b := got^, want^
	// Seconds are written to the file with three decimals.
	for pair in ([][2]^f64{{&a.hungry_message_seconds, &b.hungry_message_seconds}, {&a.give_up_seconds, &b.give_up_seconds}, {&a.repath_seconds, &b.repath_seconds}, {&a.corpse_seconds, &b.corpse_seconds}, {&a.tick_seconds, &b.tick_seconds}, {&a.forced_exit_below, &b.forced_exit_below}}) {
		testing.expectf(t, math.abs(pair[0]^ - pair[1]^) < 5e-4, "rule seconds %v, want %v", pair[0]^, pair[1]^)
		pair[0]^ = pair[1]^
	}
	testing.expectf(t, a == b, "rules differ:\n%v\n%v", a, b)
}

@(private = "file")
combat_test_expect_unit :: proc(t: ^testing.T, got, want: ^Combat_Unit) {
	a, b := got^, want^
	testing.expectf(t, math.abs(a.swing_seconds - b.swing_seconds) < 5e-4, "%s swing %v, want %v", b.name, a.swing_seconds, b.swing_seconds)
	testing.expectf(t, math.abs(a.pause_seconds - b.pause_seconds) < 5e-4, "%s pause %v, want %v", b.name, a.pause_seconds, b.pause_seconds)
	testing.expectf(t, math.abs(a.regen_seconds - b.regen_seconds) < 5e-4, "%s regen %v, want %v", b.name, a.regen_seconds, b.regen_seconds)
	a.swing_seconds, a.pause_seconds, a.regen_seconds = b.swing_seconds, b.pause_seconds, b.regen_seconds
	testing.expectf(t, entry_name_equal(a.name, b.name) && entry_name_equal(a.creature, b.creature) && entry_name_equal(a.animation, b.animation), "%s names: %s %s %s", b.name, a.name, a.creature, a.animation)
	a.name, a.creature, a.animation = b.name, b.creature, b.animation
	testing.expectf(t, a == b, "unit %s differs:\n%v\n%v", b.name, a, b)
}

@(test)
combat_config_overrides_take_effect_per_unit :: proc(t: ^testing.T) {
	text := `damage:
  divisor: 200
hostility:
  enemy_at_most: 50
units:
  soldier_b:
    swing_seconds: 0.5
    pause_seconds: 0.1
    attack: 99
    wait_ticks: 50
    stance: 0
    relocate_one_in: 0
  spearman_a:
    reach: 3
engage:
  state_ticks: 2
  free_cell_rings: 10
`
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config(text, &reader)
	defer destroy_combat_config(&config)
	testing.expect_value(t, len(reader.warnings), 0)
	testing.expect_value(t, config.rules.damage_divisor, 200)
	testing.expect_value(t, config.rules.enemy_at_most, 50)
	b := &config.units[combat_find_unit(&config, "soldier_b")]
	testing.expect_value(t, b.swing_seconds, 0.5)
	testing.expect_value(t, b.pause_seconds, 0.1)
	testing.expect_value(t, b.attack, 99)
	testing.expect_value(t, b.defence, 55)
	// The idle cycle's keys per unit and globally; the others keep the original's.
	testing.expect_value(t, b.wait_ticks, 50)
	testing.expect_value(t, b.stance, 0)
	testing.expect_value(t, b.relocate_one_in, 0)
	testing.expect_value(t, config.rules.state_ticks, 2)
	testing.expect_value(t, config.rules.free_cell_rings, 10)
	a := &config.units[combat_find_unit(&config, "soldier_a")]
	testing.expect(t, a.wait_ticks == 72 && a.stance == 1 && a.relocate_one_in == 4 && a.turn_hold_ticks == 3 && a.turn_ticks_per_step == 4)
	eskimo := &config.units[combat_find_unit(&config, "escimo archer")]
	testing.expect(t, eskimo.turn_hold_ticks == 1 && eskimo.turn_ticks_per_step == 2)
	// Each kind and rank keeps its own creatures.cif values.
	expect := [?]struct {
		name:                         string,
		attack, defence, reach, guard: int,
		impact:                       int,
	}{
		{"soldier_a", 50, 50, 1, 12, 9}, {"soldier_c", 70, 60, 1, 12, 9},
		{"spearman_a", 20, 30, 3, 12, 2}, {"spearman_b", 25, 30, 2, 12, 2}, {"spearman_c", 30, 30, 2, 12, 2},
		{"archer_a", 15, 20, 8, 12, 8}, {"archer_b", 25, 20, 12, 12, 8}, {"archer_c", 35, 20, 18, 12, 8},
	}
	for e in expect {
		unit := &config.units[combat_find_unit(&config, e.name)]
		testing.expectf(t, unit.attack == e.attack && unit.defence == e.defence && unit.reach == e.reach && unit.guard_radius == e.guard && unit.impact_frames[0] == e.impact,
			"%s: %d/%d reach %d guard %d impact %d", e.name, unit.attack, unit.defence, unit.reach, unit.guard_radius, unit.impact_frames[0])
	}
	testing.expect(t, config.units[combat_find_unit(&config, "archer_a")].ranged)
	testing.expect_value(t, config.units[combat_find_unit(&config, "spearman_a")].frame_count, 9)
}

@(test)
combat_config_bad_values_warn_and_fall_back :: proc(t: ^testing.T) {
	text := `damage:
  divisor: zero
  typo_key: 3
units:
  soldier_a:
    swing_seconds: -1
    frames: [8, 9, 99]
    stance: 2
  soldier_b:
    impact_frame: 40
blow:
  lands_on: everywhere
`
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config(text, &reader)
	defer destroy_combat_config(&config)
	testing.expect_value(t, config.rules.damage_divisor, 100)
	testing.expect_value(t, config.rules.blow_lands_on, Combat_Blow_Target.Captured_Cell)
	a := &config.units[combat_find_unit(&config, "soldier_a")]
	testing.expect(t, math.abs(a.swing_seconds - 11 * ATTACK_FRAME_SECONDS) < 1e-9)
	// Frame 99 is outside the 16-sprite block: the animation's own Bobs.
	testing.expect(t, a.frames_from_animation)
	b := &config.units[combat_find_unit(&config, "soldier_b")]
	testing.expect_value(t, b.impact_count, 1)
	testing.expect(t, b.impact_frames[0] == 40 && b.impact_from_event || b.impact_frames[0] == 9)
	// divisor, typo_key, swing_seconds, frames, stance, impact_frame, lands_on.
	testing.expect_value(t, len(reader.warnings), 7)
	testing.expect_value(t, a.stance, 1)
	// A broken file keeps every built-in value.
	broken := Config_Reader{file = "broken"}
	defer destroy_config_reader(&broken)
	fallback := load_combat_config("units:\n\tsoldier_a: 1\n", &broken)
	defer destroy_combat_config(&fallback)
	testing.expect_value(t, len(broken.warnings), 1)
	testing.expect_value(t, len(fallback.units), 14)
}

@(test)
combat_edited_frame_list_changes_frames_and_swing_length :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "units:\n  soldier_a:\n    frames: [0, 2, 4, 6, 8]\n    impact_frame: 3\n")
	defer combat_test_destroy(&world)
	unit := &world.config.units[combat_find_unit(&world.config, "soldier_a")]
	attack := &world.attacks[combat_find_unit(&world.config, "soldier_a")]
	testing.expect_value(t, attack.frame_count, 5)
	testing.expect(t, math.abs(attack.frame_seconds - unit.swing_seconds / 5) < 1e-12)
	_, bob := combat_attack_bob(attack, 0, 0)
	testing.expect_value(t, bob, 5555 + 0)
	_, bob = combat_attack_bob(attack, 0, 3 * attack.frame_seconds)
	testing.expect_value(t, bob, 5555 + 6)
	testing.expect(t, math.abs(combat_impact_seconds(attack, 0) - 3 * unit.swing_seconds / 5) < 1e-12)
	// A shorter swing with the same list: frames shorten with it.
	faster: Combat_Test_World
	combat_test_world(&faster, "units:\n  soldier_a:\n    swing_seconds: 0.5\n")
	defer combat_test_destroy(&faster)
	quick := &faster.attacks[combat_find_unit(&faster.config, "soldier_a")]
	testing.expect(t, math.abs(quick.frame_seconds - 0.5 / 11) < 1e-12)
	testing.expect(t, math.abs(combat_impact_seconds(quick, 0) - 9 * 0.5 / 11) < 1e-12)
	// Two blows per swing.
	double: Combat_Test_World
	combat_test_world(&double, "units:\n  soldier_a:\n    impact_frame: [9, 3]\n")
	defer combat_test_destroy(&double)
	two := &double.attacks[combat_find_unit(&double.config, "soldier_a")]
	testing.expect_value(t, two.impact_count, 2)
	testing.expect_value(t, two.impacts[0], 3)
}

@(test)
combat_config_inherits_heroes_and_reports_cycles :: proc(t: ^testing.T) {
	text := `units:
  hero:
    inherits: soldier_c
    named: 20
    mission: c1_10
    max_life: 400
    swing_seconds: 0.7
  soldier_c:
    wait_ticks: 60
    turn_ticks_per_step: 5
  loop_a:
    inherits: loop_b
  loop_b:
    inherits: loop_a
  orphan:
    inherits: nobody
    creature: nobody_type
`
	reader := Config_Reader{file = "test"}
	defer destroy_config_reader(&reader)
	config := load_combat_config(text, &reader)
	defer destroy_combat_config(&config)
	hero := &config.units[combat_find_unit(&config, "hero")]
	testing.expect_value(t, hero.attack, 70)
	testing.expect_value(t, hero.defence, 60)
	testing.expect_value(t, hero.max_life, 400)
	testing.expect_value(t, hero.swing_seconds, 0.7)
	testing.expect_value(t, hero.frame_count, 11)
	// The idle cycle's keys come through inherits from the file's soldier_c.
	testing.expect_value(t, hero.wait_ticks, 60)
	testing.expect_value(t, hero.turn_ticks_per_step, 5)
	testing.expect_value(t, hero.turn_hold_ticks, 3)
	testing.expect_value(t, hero.stance, 1)
	// The hero answers only for his named individual in c1_10.
	testing.expect_value(t, combat_unit_for(&config, "soldier_c", 20, true, "c1_10"), combat_find_unit(&config, "hero"))
	testing.expect_value(t, combat_unit_for(&config, "soldier_c", 20, true, "c1_11"), combat_find_unit(&config, "soldier_c"))
	testing.expect_value(t, combat_unit_for(&config, "soldier_c", 0, false, "c1_10"), combat_find_unit(&config, "soldier_c"))
	testing.expect_value(t, combat_unit_for(&config, "carrier", 0, false, ""), -1)
	cycle, unknown := 0, 0
	for warning in reader.warnings {
		if strings.contains(warning, "cycle") || strings.contains(warning, "cyclic") { cycle += 1 }
		if strings.contains(warning, "nobody") { unknown += 1 }
	}
	testing.expect(t, cycle >= 1)
	testing.expect_value(t, unknown, 1)
}

@(test)
combat_export_round_trips_through_the_loader :: proc(t: ^testing.T) {
	animations: Animation_Set
	defer combat_test_destroy_animations(&animations)
	combat_test_animations(&animations, "BaseCharacter_Attack_Infantry", {5555, 5571, 5491, 5507, 5523, 5539}, INFANTRY_TEST_BOBS, 9, COMBAT_EVENT_MELEE)
	combat_test_animations(&animations, "BaseCharacter_Attack_Pikeman", {5750, 5767, 5682, 5699, 5716, 5733}, PIKEMAN_TEST_BOBS, 2, COMBAT_EVENT_PIKE)
	creatures: Creature_Set
	creatures.types = make([dynamic]Creature_Type)
	creatures.slots = make([dynamic]Creature_Slot)
	defer delete(creatures.types)
	defer delete(creatures.slots)
	add := proc(set: ^Creature_Set, name, base: string, attack, defence, reach: int) {
		slot := Creature_Slot{slot = 2000, count = 6}
		suffixes := COMBAT_DIRECTION_SUFFIXES
		for suffix, d in suffixes { slot.names[d] = fmt.aprintf("%s%s", base, suffix) }
		append(&set.slots, slot)
		append(&set.types, Creature_Type{name = name, attack = attack, defence = defence, has_attack_defense = true, attack_range = reach, guard_range = 12, has_attack_range = true, first_slot = len(set.slots) - 1, slot_count = 1})
	}
	add(&creatures, "soldier_a", "BaseCharacter_attack_infantry", 50, 50, 1)
	add(&creatures, "indian spearman", "BaseCharacter_attack_pikeman", 20, 20, 2)
	append(&creatures.types, Creature_Type{name = "carrier"})
	defer for &slot in creatures.slots { for name in slot.names[:slot.count] { delete(name) } }
	exported, skipped := combat_export_config(&creatures, &animations)
	defer destroy_combat_config(&exported)
	testing.expect_value(t, skipped, 0)
	testing.expect_value(t, len(exported.units), 2)
	text := combat_config_yaml(&exported)
	defer delete(text)
	reader := Config_Reader{file = "export"}
	defer destroy_config_reader(&reader)
	loaded := load_combat_config(text, &reader)
	defer destroy_combat_config(&loaded)
	for warning in reader.warnings { testing.expectf(t, false, "warning: %s", warning) }
	for &unit in exported.units {
		index := combat_find_unit(&loaded, unit.name)
		testing.expectf(t, index >= 0, "%s not loaded", unit.name)
		if index >= 0 { combat_test_expect_unit(t, &loaded.units[index], &unit) }
	}
	spear := &loaded.units[combat_find_unit(&loaded, "indian spearman")]
	testing.expect_value(t, spear.reach, 2)
	testing.expect_value(t, spear.block_sprites, 17)
	testing.expect_value(t, spear.impact_frames[0], 2)
}
