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
}

INFANTRY_TEST_BOBS :: []int{8, 9, 10, 11, 12, 13, 14, 0, 2, 4, 6}
PIKEMAN_TEST_BOBS :: []int{9, 10, 11, 12, 13, 15, 0, 2, 4}
ARCHER_TEST_BOBS :: []int{12, 14, 16, 18, 19, 19, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 0, 0, 0, 1, 3, 5, 7, 9, 11}

@(private = "file")
combat_test_world :: proc(world: ^Combat_Test_World, config_text := "") {
	world.reader = Config_Reader{file = "test"}
	world.config = load_combat_config(config_text, &world.reader)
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
	testing.expect_value(t, len(lives), 8)
	if len(lives) >= 2 {
		testing.expect_value(t, lives[0], 175)
		testing.expect_value(t, lives[1], 150)
	}
	// The defender answers through his idle check, one Soldier_Guard swing per
	// look (0.913 + 0.498 s), so he lands 7 blows before the attacker's eighth.
	testing.expect_value(t, died, b)
	testing.expect_value(t, world.lives[a], 25)
	testing.expect(t, world.state.fighters[b].dead)
	// He finishes the swing (frames 9 and 10), then stops.
	combat_test_step(&world)
	testing.expect_value(t, world.state.fighters[a].task, Combat_Task.Attack)
	for _ in 0 ..< 15 { combat_test_step(&world) }
	testing.expect_value(t, world.state.fighters[a].task, Combat_Task.None)
}

@(test)
combat_guard_strikes_once_and_never_chases :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world)
	defer combat_test_destroy(&world)
	guard := combat_test_add(&world, "soldier_a", 1, 10, 10)
	enemy := combat_test_add(&world, "", 0, 11, 10, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE)
	combat_test_begin(&world)
	engaged, swings, walks := 0, 0, 0
	for step in 0 ..< 90 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Engage && event.attacker == guard { engaged += 1 }
			if event.kind == .Swing && event.attacker == guard { swings += 1 }
		}
		for order in world.state.orders { if order.kind == .Walk { walks += 1 } }
		// After his first swing the enemy walks off, out of reach.
		if swings == 1 && world.state.fighters[guard].task == .None { world.bodies[enemy].x = 14 }
		_ = step
	}
	testing.expect_value(t, swings, 1)
	testing.expect_value(t, engaged, 1)
	testing.expect_value(t, walks, 0)
	testing.expect(t, world.state.fighters[guard].guard)
	testing.expect_value(t, world.lives[enemy], 200 - 50)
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
	// An arrow at a target who leaves the aimed cell misses.
	combat_cancel(&world.state, archer)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], archer, runner))
	missed := false
	for _ in 0 ..< 60 * 3 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Arrow { world.bodies[runner].y = 13 }
			if event.kind == .Miss { missed = true }
		}
		if missed { break }
	}
	testing.expect(t, missed)
	testing.expect_value(t, world.lives[runner], 200)
}

@(test)
combat_blow_misses_a_target_that_left_the_captured_cell :: proc(t: ^testing.T) {
	world: Combat_Test_World
	combat_test_world(&world, "engage:\n  idle_engage: false\n")
	defer combat_test_destroy(&world)
	a := combat_test_add(&world, "soldier_a", 0, 10, 10)
	b := combat_test_add(&world, "soldier_a", 1, 11, 10)
	combat_test_begin(&world)
	testing.expect(t, combat_order_attack(&world.state, &world.config, world.bodies[:], a, b))
	combat_test_step(&world)
	testing.expect_value(t, world.state.fighters[a].phase, Combat_Phase.Swing)
	// He steps to another cell next to the attacker before frame 9.
	world.bodies[b].x, world.bodies[b].y = 10, 9
	missed, hit := false, false
	for _ in 0 ..< 60 {
		combat_test_step(&world)
		for event in world.state.events {
			if event.kind == .Miss { missed = true }
			if event.kind == .Hit { hit = true }
		}
	}
	testing.expect(t, missed && !hit)
	testing.expect_value(t, world.lives[b], 200)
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
	for target in ([]int{own, child, baby, animal, critter}) {
		testing.expectf(t, !combat_order_attack(&world.state, &world.config, world.bodies[:], a, target), "target %d accepted", target)
	}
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
	for pair in ([][2]^f64{{&a.idle_check_seconds, &b.idle_check_seconds}, {&a.give_up_seconds, &b.give_up_seconds}, {&a.repath_seconds, &b.repath_seconds}, {&a.turn_step_seconds, &b.turn_step_seconds}, {&a.corpse_seconds, &b.corpse_seconds}, {&a.tick_seconds, &b.tick_seconds}}) {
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
  spearman_a:
    reach: 3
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
	// divisor, typo_key, swing_seconds, frames, impact_frame, lands_on.
	testing.expect_value(t, len(reader.warnings), 6)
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
