package cultures

import "core:fmt"
import "core:math"
import "core:strings"
import "core:testing"

NEEDS_TEST_SHIPPED :: #load("../../config/needs.yaml", string)

@(private = "file")
woman_profile :: proc() -> Needs_Profile {
	return Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_FEMALE, level = Job_Level{level = 0, energy = 20, condition = 20}, has_level = true}
}

// man_profile: a man at a job level with Motivate (religion, conversation).
@(private = "file")
man_profile :: proc(religion, conversation: int) -> Needs_Profile {
	return Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, level = Job_Level{energy = 20, condition = 20, motivate = {religion, conversation}}, has_level = true}
}

@(private = "file")
full_needs :: proc(config: ^Needs_Config) -> Settler_Needs {
	return Settler_Needs{tracked = true, food = config.need_max, sleep = config.need_max, social = {.Conversation = config.social_max, .Religion = config.social_max}}
}

// steps_until runs 1/60 s steps until `done` and returns the game seconds.
@(private = "file")
SIXTY :: 1.0 / 60.0

@(test)
needs_idle_food_and_sleep_fall_to_a_quarter_in_750_ticks :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	life := SETTLER_FULL_LIFE
	for _ in 0 ..< 749 { needs_tick(&config, &n, woman_profile(), &life) }
	testing.expect_value(t, n.food, 2510)
	needs_tick(&config, &n, woman_profile(), &life)
	testing.expect_value(t, n.food, 2500)
	testing.expect_value(t, n.sleep, 2500)
	// 750 periods of 14.94 s = 11,205 s = 3.1 h.
	testing.expect(t, math.abs(750 * config.needs_period_seconds - 11205) < 0.01)
}

@(test)
needs_clock_fires_once_per_period_over_real_seconds :: proc(t: ^testing.T) {
	config := needs_default_config()
	clocks: Needs_Clocks
	total: Needs_Ticks
	// 2,390.4 s of 1/60 s steps: 160 needs ticks, 80 gear ticks, 40 house ticks,
	// within one step of tolerance.
	steps := int(2390.4 * 60) + 1
	for _ in 0 ..< steps {
		ticks := needs_clocks_advance(&clocks, &config, SIXTY)
		total.needs += ticks.needs
		total.gear += ticks.gear
		total.house += ticks.house
	}
	testing.expect_value(t, total.needs, 160)
	testing.expect_value(t, total.gear, 80)
	testing.expect_value(t, total.house, 40)
	// A zero period never fires (and never spins).
	broken := config
	broken.needs_period_seconds = 0
	spare: Needs_Clocks
	testing.expect_value(t, needs_clocks_advance(&spare, &broken, 100).needs, 0)
}

@(test)
needs_life_regenerates_from_zero_to_full_in_about_25_minutes :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	life := 0
	clocks: Needs_Clocks
	seconds := 0.0
	for life < SETTLER_FULL_LIFE && seconds < 3000 {
		seconds += SIXTY
		ticks := needs_clocks_advance(&clocks, &config, SIXTY)
		for _ in 0 ..< ticks.needs {
			n.food = config.need_max
			needs_tick(&config, &n, woman_profile(), &life)
		}
	}
	testing.expect_value(t, life, SETTLER_FULL_LIFE)
	// 100 periods = 1,494 s = 24.9 min, to one step.
	testing.expect(t, math.abs(seconds - 1494) <= SIXTY + 1e-6)
	// Regeneration stops at full, and never lowers a hero's higher life.
	needs_tick(&config, &n, woman_profile(), &life)
	testing.expect_value(t, life, SETTLER_FULL_LIFE)
	hero := 400
	n.life_max = 400
	needs_tick(&config, &n, woman_profile(), &hero)
	testing.expect_value(t, hero, 400)
}

@(test)
needs_only_hunger_starves_after_40_ticks :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	n.food = 0
	n.sleep = 0
	n.social = {}
	life := SETTLER_FULL_LIFE
	died := false
	ticks := 0
	for !died && ticks < 100 {
		died = needs_tick(&config, &n, woman_profile(), &life)
		ticks += 1
	}
	testing.expect(t, died)
	testing.expect_value(t, ticks, 40)
	testing.expect_value(t, life, 0)
	// Food just above 50 regenerates even with sleep and the social needs at 0.
	m := Settler_Needs{tracked = true, food = 61}
	life = 100
	testing.expect(t, !needs_tick(&config, &m, man_profile(20, 20), &life))
	testing.expect_value(t, life, 102)
	// 55 -> 45 after the drain: starvation reads food after it (0x45a3f4).
	m.food = 55
	needs_tick(&config, &m, man_profile(20, 20), &life)
	testing.expect_value(t, life, 97)
}

@(test)
needs_social_is_frozen_for_men_whose_level_does_not_use_it :: proc(t: ^testing.T) {
	config := needs_default_config()
	life := SETTLER_FULL_LIFE
	civilian := full_needs(&config)
	baker := full_needs(&config)
	smith := full_needs(&config)
	woman := full_needs(&config)
	for _ in 0 ..< 10 {
		needs_tick(&config, &civilian, man_profile(0, 0), &life)
		needs_tick(&config, &baker, man_profile(0, 20), &life)
		needs_tick(&config, &smith, man_profile(20, 20), &life)
		needs_tick(&config, &woman, woman_profile(), &life)
	}
	testing.expect_value(t, civilian.social, [Social_Need]int{.Conversation = 250, .Religion = 250})
	// Level 2/3 (Motivate 0 20): conversation decays, religion is frozen.
	testing.expect_value(t, baker.social, [Social_Need]int{.Conversation = 240, .Religion = 250})
	testing.expect_value(t, smith.social, [Social_Need]int{.Conversation = 240, .Religion = 240})
	// A woman is not male, so both decay (0x45a465).
	testing.expect_value(t, woman.social, [Social_Need]int{.Conversation = 240, .Religion = 240})
	// Children skip the social decay; babies keep their food and sleep too.
	child := full_needs(&config)
	baby := full_needs(&config)
	needs_tick(&config, &child, Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_CHILD}, &life)
	needs_tick(&config, &baby, Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_BABY}, &life)
	testing.expect_value(t, child.food, 9990)
	testing.expect_value(t, child.social[.Conversation], 250)
	testing.expect_value(t, baby.food, 10000)
}

@(test)
needs_work_cost_is_20_less_each_characteristic :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	c := [Characteristic]int{.Strength = 3, .Stamina = 10, .Rhetoric = 5, .Piety = 25}
	cost := needs_work_cost(&config, &n, man_profile(20, 20), c)
	testing.expect_value(t, cost.food, 17)
	testing.expect_value(t, cost.sleep, 10)
	testing.expect_value(t, cost.social[.Conversation], 15)
	testing.expect_value(t, cost.social[.Religion], 0)
	testing.expect_value(t, n.food, 9983)
	testing.expect_value(t, n.social[.Conversation], 235)
	// Level 2/3: conversation costs, religion does not (the crosswise pairing).
	m := full_needs(&config)
	cost = needs_work_cost(&config, &m, man_profile(0, 20), {})
	testing.expect_value(t, cost.social[.Conversation], 20)
	testing.expect_value(t, cost.social[.Religion], 0)
	// A number in the config overrides the level's value.
	config.work_food = 30
	cost = needs_work_cost(&config, &m, man_profile(0, 0), {})
	testing.expect_value(t, cost.food, 30)
}

@(test)
needs_walking_costs_10_off_road_halved_for_shoes_soldiers_and_merchants :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	// Half the original's 20 and 10 (the user's design).
	testing.expect_value(t, needs_walk_cost(&config, &n, man_profile(0, 0), false), 10)
	testing.expect_value(t, needs_walk_cost(&config, &n, man_profile(0, 0), true), 5)
	testing.expect_value(t, n.food, 9985)
	testing.expect_value(t, n.sleep, 9985)
	n.gear += {.Shoes}
	testing.expect_value(t, needs_walk_cost(&config, &n, man_profile(0, 0), false), 5)
	n.gear = {}
	soldier := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER}
	testing.expect_value(t, needs_walk_cost(&config, &n, soldier, false), 5)
	merchant := man_profile(0, 0)
	merchant.merchant = true
	// 5 halved, rounded down.
	testing.expect_value(t, needs_walk_cost(&config, &n, merchant, true), 2)
	// Full food to a quarter, continuously off road: 750 steps.
	m := full_needs(&config)
	steps := 0
	for m.food > 2500 { needs_walk_cost(&config, &m, man_profile(0, 0), false); steps += 1 }
	testing.expect_value(t, steps, 750)
}

@(test)
needs_eating_sleeping_and_home_visit_amounts :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := Settler_Needs{tracked = true, food = 2000, sleep = 2000}
	needs_eat(&config, &n, false)
	testing.expect_value(t, n.food, 4000)
	needs_eat(&config, &n, true)
	testing.expect_value(t, n.food, 9000)
	needs_eat(&config, &n, true)
	testing.expect_value(t, n.food, 10000)
	// Home visit: meal only below 7000 and with a unit, sleep +5000 (+5000
	// furniture), conversation and religion full from spouse and fire.
	h := Settler_Needs{tracked = true, food = 6999, sleep = 0, social = {.Conversation = 10, .Religion = 10}}
	testing.expect(t, needs_home_visit(&config, &h, Home_Visit{furniture = true, fire_lit = true, married = true}, 1))
	testing.expect_value(t, h.food, 10000)
	testing.expect_value(t, h.sleep, 10000)
	testing.expect_value(t, h.social, [Social_Need]int{.Conversation = 250, .Religion = 250})
	g := Settler_Needs{tracked = true, food = 7000, sleep = 1000, social = {.Conversation = 10, .Religion = 10}}
	testing.expect(t, !needs_home_visit(&config, &g, Home_Visit{}, 5))
	testing.expect_value(t, g.food, 7000)
	testing.expect_value(t, g.sleep, 6000)
	testing.expect_value(t, g.social[.Religion], 10)
	// Outdoors: +1000, a soldier +10000, a scout +5000.
	o := Settler_Needs{tracked = true}
	needs_sleep_outdoors(&config, &o, woman_profile())
	testing.expect_value(t, o.sleep, 1000)
	scout := man_profile(0, 0)
	scout.scout = true
	needs_sleep_outdoors(&config, &o, scout)
	testing.expect_value(t, o.sleep, 6000)
	// Talk +20, a prayer at a temple 3 x 50.
	needs_talk(&config, &o)
	testing.expect_value(t, o.social[.Conversation], 20)
	needs_pray(&config, &o, 50)
	testing.expect_value(t, o.social[.Religion], 150)
}

@(test)
needs_beer_refills_controlled_types :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := Settler_Needs{tracked = true, food = 2000, sleep = 9000}
	needs_gear_pickup(&config, &n, .Beer)
	testing.expect_value(t, n.gear_slots[.Beer], 200)
	soldier := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER, controlled = true}
	d := needs_decide(&config, &n, soldier, false)
	testing.expect_value(t, d.beer_drunk, 20)
	testing.expect(t, !d.hungry)
	testing.expect_value(t, n.food, 10000)
	testing.expect_value(t, n.gear_slots[.Beer], 180)
	// Without beer he reports hunger and does not look for food himself.
	dry := Settler_Needs{tracked = true, food = 2000, sleep = 9000, social = {.Conversation = 250, .Religion = 250}}
	d = needs_decide(&config, &dry, soldier, false)
	testing.expect(t, d.hungry)
	testing.expect(t, d.errand != .Eat)
}

@(test)
needs_decide_follows_the_original_order :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	n.food = 900
	n.sleep = 100
	d := needs_decide(&config, &n, man_profile(0, 0), true)
	testing.expect_value(t, d.errand, Need_Errand.Eat)
	testing.expect(t, d.hungry)
	n.food = 2400
	d = needs_decide(&config, &n, man_profile(0, 0), true)
	testing.expect_value(t, d.errand, Need_Errand.Eat)
	testing.expect(t, !d.hungry)
	n.food = 5000
	testing.expect_value(t, needs_decide(&config, &n, man_profile(0, 0), true).errand, Need_Errand.Sleep)
	n.sleep = 5000
	testing.expect_value(t, needs_decide(&config, &n, man_profile(0, 0), true).errand, Need_Errand.Work)
	testing.expect_value(t, needs_decide(&config, &n, man_profile(0, 0), false).errand, Need_Errand.Idle)
	// A woman always keeps house, whatever her conversation (0x45ab01).
	testing.expect_value(t, needs_decide(&config, &n, woman_profile(), false).errand, Need_Errand.Housekeep)
	n.social = {.Conversation = 0, .Religion = 0}
	testing.expect_value(t, needs_decide(&config, &n, woman_profile(), false).errand, Need_Errand.Housekeep)
	// Babies never eat.
	baby := Settler_Needs{tracked = true, food = 0, sleep = 0}
	testing.expect_value(t, needs_decide(&config, &baby, Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_BABY}, false).errand, Need_Errand.None)
}

@(test)
needs_religion_gates_work_at_levels_4_and_5 :: proc(t: ^testing.T) {
	config := needs_default_config()
	smith := man_profile(20, 20)
	n := full_needs(&config)
	n.social[.Religion] = 19
	gate, need := needs_work_gate(&config, &n, smith)
	testing.expect_value(t, gate, Work_Gate.Blocked)
	testing.expect_value(t, need, Social_Need.Religion)
	testing.expect_value(t, needs_decide(&config, &n, smith, true).errand, Need_Errand.Pray)
	// Between his Motivate and 60 he works: no prayer detour (verify R3).
	n.social[.Religion] = 20
	gate, need = needs_work_gate(&config, &n, smith)
	testing.expect_value(t, gate, Work_Gate.Work)
	testing.expect_value(t, need, Social_Need.Religion)
	testing.expect_value(t, needs_decide(&config, &n, smith, true).errand, Need_Errand.Work)
	n.social[.Religion] = 60
	gate, _ = needs_work_gate(&config, &n, smith)
	testing.expect_value(t, gate, Work_Gate.Work)
	// A level 2/3 man (Motivate 0 20) is gated by conversation, never religion.
	baker := man_profile(0, 20)
	b := full_needs(&config)
	b.social[.Religion] = 0
	gate, _ = needs_work_gate(&config, &b, baker)
	testing.expect_value(t, gate, Work_Gate.Work)
	b.social[.Conversation] = 19
	gate, need = needs_work_gate(&config, &b, baker)
	testing.expect_value(t, gate, Work_Gate.Blocked)
	testing.expect_value(t, need, Social_Need.Conversation)
	// A failed prayer excludes religion from the next choice.
	n.social[.Religion] = 20
	n.social[.Conversation] = 250
	testing.expect_value(t, needs_failed_errand(&config, &n, smith, .Pray, false, 1).errand, Need_Errand.Idle)
}

@(test)
needs_oil_burns_out_after_40_house_ticks :: proc(t: ^testing.T) {
	config := needs_default_config()
	comfort: House_Comfort
	home_install(&config, &comfort, .Oil)
	home_install(&config, &comfort, .Furniture)
	testing.expect(t, comfort.fire_lit)
	clocks: Needs_Clocks
	seconds := 0.0
	for comfort.fire_lit && seconds < 4000 {
		seconds += SIXTY
		ticks := needs_clocks_advance(&clocks, &config, SIXTY)
		for _ in 0 ..< ticks.house { home_wear_tick(&config, &comfort) }
	}
	// 40 x 720 ticks = 2,390.4 s = 39.8 min, to one step.
	testing.expect(t, math.abs(seconds - 2390.4) <= SIXTY + 1e-6)
	testing.expect_value(t, comfort.items[.Furniture], 0)
	// Pantry: 2 units a food, 4 with crockery.
	testing.expect_value(t, pantry_units_for(&config, &comfort, 3), 6)
	home_install(&config, &comfort, .Crockery)
	testing.expect_value(t, pantry_units_for(&config, &comfort, 3), 12)
	item, ok := home_item_for_good(GOOD_OIL)
	testing.expect(t, ok && item == .Oil)
}

@(test)
needs_gear_wears_out :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := Settler_Needs{tracked = true}
	needs_gear_pickup(&config, &n, .Shoes)
	needs_gear_pickup(&config, &n, .Iron_Tool)
	needs_gear_pickup(&config, &n, .Beer)
	for _ in 0 ..< 99 { needs_gear_tick(&config, &n) }
	testing.expect(t, .Shoes in n.gear)
	needs_gear_tick(&config, &n)
	testing.expect(t, .Shoes not_in n.gear)
	testing.expect(t, .Iron_Tool in n.gear)
	for _ in 0 ..< 100 { needs_gear_tick(&config, &n) }
	testing.expect(t, .Iron_Tool not_in n.gear)
	testing.expect_value(t, n.gear_slots[.Beer], 200)
}

@(test)
needs_babies_and_children_grow_up :: proc(t: ^testing.T) {
	config := needs_default_config()
	girl := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_FEMALE | MASTER_TYPE_BABY}
	n := needs_init(&config, girl, nil)
	testing.expect_value(t, n.food, 1500)
	testing.expect_value(t, n.sleep, 4000)
	life := SETTLER_FULL_LIFE
	for _ in 0 ..< 18 { needs_tick(&config, &n, girl, &life) }
	testing.expect_value(t, needs_growth(&config, &n, girl), Growth.None)
	needs_tick(&config, &n, girl, &life)
	growth := needs_growth(&config, &n, girl)
	testing.expect_value(t, growth, Growth.To_Child)
	testing.expect_value(t, growth_job(growth, girl), JOB_GIRL)
	boy := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_CHILD}
	for _ in 0 ..< 23 { needs_tick(&config, &n, boy, &life) }
	testing.expect_value(t, n.age, 42)
	testing.expect_value(t, needs_growth(&config, &n, boy), Growth.None)
	needs_tick(&config, &n, boy, &life)
	testing.expect_value(t, growth_job(needs_growth(&config, &n, boy), boy), JOB_CIVILIAN)
	// 43 needs ticks = 642.4 s after creation.
	testing.expect(t, math.abs(43 * config.needs_period_seconds - 642.42) < 0.01)
}

@(test)
needs_start_values_follow_the_original_ranges :: proc(t: ^testing.T) {
	config := needs_default_config()
	seed := u32(7)
	for _ in 0 ..< 50 {
		n := needs_init(&config, woman_profile(), &seed)
		testing.expect(t, n.food >= 3000 && n.food < 11000 || n.food == 10000)
		testing.expect(t, n.sleep >= 8000 && n.sleep <= 10000)
		testing.expect_value(t, n.social[.Religion], 250)
		testing.expect(t, n.tracked)
	}
}

@(test)
needs_shipped_config_equals_the_defaults :: proc(t: ^testing.T) {
	reader := Config_Reader{file = NEEDS_CONFIG_PATH}
	defer destroy_config_reader(&reader)
	loaded := load_needs_config(NEEDS_TEST_SHIPPED, &reader)
	testing.expect_value(t, len(reader.warnings), 0)
	for warning in reader.warnings { testing.expect_value(t, warning, "") }
	defaults := needs_default_config()
	// The shipped file halves every food loss (the user's rule); the default
	// keeps the original's 100 the needs tests measure.
	testing.expect_value(t, loaded.food_loss_percent, 50)
	loaded.food_loss_percent = defaults.food_loss_percent
	// The periods are written to 3 decimals.
	testing.expect(t, math.abs(loaded.needs_period_seconds - defaults.needs_period_seconds) < 1e-6)
	testing.expect(t, math.abs(loaded.talk_seconds - defaults.talk_seconds) < 1e-6)
	loaded.needs_period_seconds = defaults.needs_period_seconds
	loaded.gear_period_seconds = defaults.gear_period_seconds
	loaded.house_period_seconds = defaults.house_period_seconds
	loaded.eat_seconds = defaults.eat_seconds
	loaded.nap_seconds = defaults.nap_seconds
	loaded.home_stay_seconds = defaults.home_stay_seconds
	loaded.talk_seconds = defaults.talk_seconds
	loaded.pray_seconds = defaults.pray_seconds
	testing.expect(t, math.abs(loaded.wait_seconds - defaults.wait_seconds) < 1e-6)
	loaded.wait_seconds = defaults.wait_seconds
	testing.expect(t, math.abs(loaded.housework_put_seconds - defaults.housework_put_seconds) < 1e-6)
	loaded.housework_take_seconds = defaults.housework_take_seconds
	loaded.housework_put_seconds = defaults.housework_put_seconds
	loaded.housework_install_seconds = defaults.housework_install_seconds
	testing.expect(t, math.abs(loaded.spouse_freeze_seconds - defaults.spouse_freeze_seconds) < 1e-6)
	testing.expect(t, math.abs(loaded.birth_wait_seconds - defaults.birth_wait_seconds) < 1e-6)
	testing.expect(t, math.abs(loaded.eat_order_fail_seconds - defaults.eat_order_fail_seconds) < 1e-6)
	loaded.spouse_freeze_seconds = defaults.spouse_freeze_seconds
	loaded.birth_wait_seconds = defaults.birth_wait_seconds
	loaded.eat_order_fail_seconds = defaults.eat_order_fail_seconds
	testing.expect_value(t, loaded, defaults)
}

@(test)
needs_config_bad_values_warn_and_keep_the_default :: proc(t: ^testing.T) {
	reader := Config_Reader{file = "test.yaml"}
	defer destroy_config_reader(&reader)
	text := "clock:\n  needs_period_seconds: 0\npassive:\n  food_drain: lots\n  life_regen: 3\n  typo: 1\nwork:\n  food: 25\n  sleep: from_cif\n"
	config := load_needs_config(text, &reader)
	defaults := needs_default_config()
	testing.expect_value(t, config.needs_period_seconds, defaults.needs_period_seconds)
	testing.expect_value(t, config.food_drain, 10)
	testing.expect_value(t, config.life_regen, 3)
	testing.expect_value(t, config.work_food, 25)
	testing.expect_value(t, config.work_sleep, -1)
	testing.expect_value(t, len(reader.warnings), 3)
	broken := Config_Reader{file = "broken.yaml"}
	defer destroy_config_reader(&broken)
	fallback := load_needs_config("clock:\n\tneeds_period_seconds: 1\n", &broken)
	testing.expect_value(t, fallback.needs_period_seconds, defaults.needs_period_seconds)
	testing.expect_value(t, len(broken.warnings), 1)
}

@(test)
needs_config_reads_the_talk_wait_nap_and_road_keys :: proc(t: ^testing.T) {
	reader := Config_Reader{file = "test.yaml"}
	defer destroy_config_reader(&reader)
	text := "sleeping:\n  nap_spot_rings: 12\nsocial:\n  affection_per_event: 150\n  affection_marry_at: 4000\n  affection_decay: 3\n  random_talk_one_in: 2\n  favourite_reach_divisor: 5\ndurations:\n  wait_seconds: 2.5\nwalking:\n  road_speed_num: 3\n  road_speed_den: 2\n"
	config := load_needs_config(text, &reader)
	testing.expect_value(t, len(reader.warnings), 0)
	testing.expect_value(t, config.nap_spot_rings, 12)
	testing.expect_value(t, config.affection_per_event, 150)
	testing.expect_value(t, config.affection_marry_at, 4000)
	testing.expect_value(t, config.affection_decay, 3)
	testing.expect_value(t, config.random_talk_one_in, 2)
	testing.expect_value(t, config.favourite_reach_divisor, 5)
	testing.expect_value(t, config.wait_seconds, 2.5)
	testing.expect_value(t, config.road_speed_num, 3)
	testing.expect_value(t, config.road_speed_den, 2)
	// Values that would divide by zero, never marry, retry within a step or
	// look nowhere warn and keep the defaults.
	bad := Config_Reader{file = "bad.yaml"}
	defer destroy_config_reader(&bad)
	bad_text := "sleeping:\n  nap_spot_rings: -1\nsocial:\n  affection_marry_at: 0\n  favourite_reach_divisor: 0\ndurations:\n  wait_seconds: 0\nwalking:\n  road_speed_num: 0\n  road_speed_den: 0\n"
	kept := load_needs_config(bad_text, &bad)
	defaults := needs_default_config()
	testing.expect_value(t, len(bad.warnings), 6)
	testing.expect_value(t, kept.nap_spot_rings, defaults.nap_spot_rings)
	testing.expect_value(t, kept.affection_marry_at, defaults.affection_marry_at)
	testing.expect_value(t, kept.favourite_reach_divisor, defaults.favourite_reach_divisor)
	testing.expect_value(t, kept.wait_seconds, defaults.wait_seconds)
	testing.expect_value(t, kept.road_speed_num, defaults.road_speed_num)
	testing.expect_value(t, kept.road_speed_den, defaults.road_speed_den)
}

@(test)
needs_world_runs_a_hungry_settler_eating_at_home :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := [?]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 0 10 10 1"},
		{kind = 2, text = "SetCreature 0 1 13 10 1"},
		{kind = 2, text = "SetCreature 0 55 14 10 1"},
		{kind = 2, text = "SetCreature 0 55 14 10 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetCreatureHome 10 10 20 20"},
		{kind = 2, text = "SetCreatureHome 13 10 20 20"},
		{kind = 2, text = "SetCreaturePartner 10 10 13 10"},
		{kind = 2, text = "SetCreatureHome 99 99 20 20"},
		{kind = 2, text = "SetCreaturePartner 14 10 10 10"},
		{kind = 2, text = "SetCreatureHome 10 10"},
	}
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, mission_error := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)
	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, session.report.homes, 2)
	testing.expect_value(t, session.report.partners, 1)
	testing.expect_value(t, session.report.family_unmatched, 1)
	testing.expect_value(t, session.report.family_ambiguous, 1)
	testing.expect(t, session.settlers[0].has_home && session.settlers[0].home == 0)
	testing.expect(t, session.settlers[0].has_partner && session.settlers[0].partner == 1)
	testing.expect(t, session.settlers[1].has_partner && session.settlers[1].partner == 0)
	testing.expect(t, !session.settlers[2].has_home)

	world: Needs_World
	begin_needs_world(&world, &session)
	defer destroy_needs_world(&world)
	testing.expect(t, session.settlers[0].needs.tracked)
	// The walking and work charges apply only once the needs run.
	start_food := session.settlers[0].needs.food
	needs_charge_walk(&world, &session, 0, 5)
	testing.expect_value(t, session.settlers[0].needs.food, start_food)
	world.active = true
	world.charged_steps[0] = 0
	stocks := make([]House_Stock, 1)
	defer delete(stocks)
	stocks[0].capacity[GOOD_FOOD] = 5
	man := &session.settlers[0]
	man.needs.food = 1010
	needs_step(&world, &session, stocks, world.config.needs_period_seconds + SIXTY)
	testing.expect_value(t, man.needs.food, 1000)
	needs_charge_walk(&world, &session, 0, 1)
	testing.expect_value(t, man.needs.food, 990)
	// Message 0 comes from a decision (an adult below 1000), not from the tick.
	hungry := false
	for event in world.events { if event.kind == .Hungry && event.index == 0 { hungry = true } }
	testing.expect(t, !hungry)
	d := needs_decide_for(&world, &session, 0)
	testing.expect_value(t, d.errand, Need_Errand.Eat)
	testing.expect(t, d.hungry)
	needs_note_hungry(&world, 0, &man.needs)
	needs_note_hungry(&world, 0, &man.needs)
	count := 0
	for event in world.events { if event.kind == .Hungry && event.index == 0 { count += 1 } }
	testing.expect_value(t, count, 1)
	// The empty pantry gives nothing; a woman's delivery of 1 food puts in 2 units.
	testing.expect(t, !needs_settler_eat(&world, &session, stocks, 0, true))
	testing.expect_value(t, needs_restock_home(&world, stocks, 0, GOOD_FOOD, 1), 2)
	testing.expect(t, needs_settler_eat(&world, &session, stocks, 0, true))
	testing.expect_value(t, man.needs.food, 5990)
	testing.expect_value(t, stock_units(&stocks[0], GOOD_FOOD), 1)
	// Oil lights the fire; the home visit then fills religion and, being
	// married, conversation.
	needs_restock_home(&world, stocks, 0, GOOD_OIL, 1)
	man.needs.social = {.Conversation = 5, .Religion = 5}
	needs_settler_home_visit(&world, &session, stocks, 0)
	testing.expect_value(t, man.needs.social, [Social_Need]int{.Conversation = 250, .Religion = 250})
	testing.expect_value(t, man.needs.food, 10000)
	testing.expect_value(t, world.meals, 2)
	// Starvation: food 0 and life 5 die at the next tick.
	man.needs.food = 0
	man.life = 5
	needs_step(&world, &session, stocks, world.config.needs_period_seconds)
	testing.expect_value(t, man.life, 0)
	starved := false
	for event in world.events { if event.kind == .Starved && event.index == 0 { starved = true } }
	testing.expect(t, starved)
}

@(test)
needs_housekeeper_equips_the_home_and_brings_food :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := [?]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 1 13 10 1"},
		{kind = 2, text = "SetCreature 0 0 10 10 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetHouse 0 \"joiner_tent\" 22 20 1"},
		{kind = 2, text = "SetCreatureHome 13 10 20 20"},
		{kind = 2, text = "SetCreatureHome 10 10 20 20"},
	}
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, mission_error := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)
	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)
	// The woman keeps house; the man, who also lives there, does not.
	testing.expect(t, housework_keeper(&session, 0))
	testing.expect(t, !housework_keeper(&session, 1))

	economy: Economy
	economy.stocks = make([dynamic]House_Stock, 2)
	economy.doors = make([dynamic][2]int, 2)
	defer delete(economy.stocks)
	defer delete(economy.doors)
	begin_needs_world(&economy.needs, &session)
	defer destroy_needs_world(&economy.needs)
	economy.stocks[0].capacity[GOOD_FOOD] = 5
	store := &economy.stocks[1]
	store_make(store)
	stock_add(store, GOOD_OIL, 1)
	stock_add(store, GOOD_FOOD, 3)
	economy.doors[1] = {22, 20}

	// Rolls 0 and 1 equip, 2 brings food; the item index starts at roll / 3.
	kind, good := housework_choose(&economy.needs, &session, 0, 2)
	testing.expect_value(t, kind, Housework_Kind.Bring_Food)
	kind, good = housework_choose(&economy.needs, &session, 0, 6)
	testing.expect_value(t, kind, Housework_Kind.Equip)
	testing.expect_value(t, good, GOOD_OIL)
	kind, good = housework_choose(&economy.needs, &session, 0, 0)
	testing.expect_value(t, good, GOOD_FURNITURE)

	// Oil: fetched from the store, installed at home, the fire lit.
	work, ok := housework_begin(&economy, &session, 0, 6, 13, 10, true)
	testing.expect(t, ok)
	testing.expect_value(t, work.source, 1)
	testing.expect_value(t, store.promised_out[GOOD_OIL], 1)
	testing.expect(t, housework_take(&economy, &work))
	testing.expect_value(t, stock_units(store, GOOD_OIL), 0)
	testing.expect_value(t, housework_deliver(&economy, &work), 1)
	comfort := &economy.needs.comfort[0]
	testing.expect(t, comfort.fire_lit)
	testing.expect_value(t, comfort.items[.Oil], 40)
	testing.expect_value(t, work.kind, Housework_Kind.None)
	// No furniture or crockery in stock: equipping those finds no source.
	_, ok = housework_begin(&economy, &session, 0, 0, 13, 10, true)
	testing.expect(t, !ok)
	// Task 37 away from home walks home first; the source is found there.
	work, ok = housework_begin(&economy, &session, 0, 2, 13, 10, false)
	testing.expect(t, ok)
	testing.expect_value(t, work.phase, Housework_Phase.Home_First)
	testing.expect_value(t, store.promised_out[GOOD_FOOD], 0)
	testing.expect(t, housework_find_source(&economy, &session, 0, &work, 20, 20))
	testing.expect_value(t, work.phase, Housework_Phase.To_Source)
	// Food: one food becomes 2 pantry units; with crockery 4.
	testing.expect(t, housework_take(&economy, &work))
	testing.expect_value(t, housework_deliver(&economy, &work), 2)
	home_install(&economy.needs.config, comfort, .Crockery)
	work, ok = housework_begin(&economy, &session, 0, 2, 13, 10, true)
	testing.expect(t, ok && housework_take(&economy, &work))
	testing.expect_value(t, housework_deliver(&economy, &work), 4)
	// Unclamped: 6 units in a row of 5 (Q2).
	testing.expect_value(t, stock_units(&economy.stocks[0], GOOD_FOOD), 6)
	// A full pantry fails task 37 at home: no food run.
	_, ok = housework_begin(&economy, &session, 0, 2, 13, 10, true)
	testing.expect(t, !ok)
	testing.expect_value(t, store.promised_out[GOOD_FOOD], 0)
	// A cancelled errand releases the promise.
	stock_take(&economy.stocks[0], GOOD_FOOD, 6)
	work, ok = housework_begin(&economy, &session, 0, 2, 13, 10, true)
	testing.expect(t, ok)
	housework_cancel(&economy, &work)
	testing.expect_value(t, store.promised_out[GOOD_FOOD], 0)
	// Everything installed: task 38 fails at once.
	home_install(&economy.needs.config, comfort, .Furniture)
	kind, _ = housework_choose(&economy.needs, &session, 0, 0)
	testing.expect_value(t, kind, Housework_Kind.None)
}

@(test)
needs_hungry_worker_eats_at_the_store_and_returns_to_work :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	base := economy_world_mission_lines()
	lines := make([dynamic]Cif_Line)
	defer delete(lines)
	append(&lines, ..base[:])
	append(&lines, Cif_Line{kind = 2, text = "AddHouseStock 40 40 2 5"})
	trees := [][2]int{{24, 18}, {16, 24}, {26, 22}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	session := &fixture.base.session
	economy.needs.active = true
	run_economy(&fixture, 1)
	woodcutter := &session.settlers[0]
	woodcutter.needs.food = 2400
	food_before := stock_units(&economy.stocks[2], GOOD_FOOD)
	testing.expect_value(t, food_before, 5)
	run_economy(&fixture, 120)
	// He ate at the headquarters (+2000 a food) and went back to gathering;
	// walking costs 20 a step, so the walkers eat again as they work. Every
	// meal took one food there.
	testing.expect(t, economy.needs.meals >= 1)
	testing.expect_value(t, stock_units(&economy.stocks[2], GOOD_FOOD), food_before - economy.needs.meals)
	testing.expect(t, economy.counts.gathered[1] > 0)
	testing.expect_value(t, economy.stocks[2].promised_out[GOOD_FOOD], 0)
}

@(test)
needs_failed_errand_handler_follows_the_failed_command :: proc(t: ^testing.T) {
	config := needs_default_config()
	baker := man_profile(0, 20)
	smith := man_profile(20, 20)
	n := full_needs(&config)
	n.social[.Conversation] = 50
	// Work failed: inside a house he steps out; outdoors the social check.
	testing.expect_value(t, needs_failed_errand(&config, &n, baker, .Work, true, 1).errand, Need_Errand.Step_Out)
	testing.expect_value(t, needs_failed_errand(&config, &n, baker, .Work, false, 1).errand, Need_Errand.Talk)
	// Sleep failed: Waiting, no social check.
	testing.expect_value(t, needs_failed_errand(&config, &n, baker, .Sleep, false, 1).errand, Need_Errand.Idle)
	// Eat failed: message 0 below 1000 (not for a baby), then Waiting.
	n.food = 900
	a := needs_failed_errand(&config, &n, baker, .Eat, false, 1)
	testing.expect_value(t, a.errand, Need_Errand.Idle)
	testing.expect(t, a.hungry)
	testing.expect(t, !needs_failed_errand(&config, &n, Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_BABY}, .Eat, false, 1).hungry)
	// Talk failed: the default index 0 lets a level 2/3 man talk again (verify 7).
	testing.expect_value(t, needs_failed_errand(&config, &n, baker, .Talk, false, 1).errand, Need_Errand.Talk)
	// A smith whose talk failed tries the other need, below 60.
	s := full_needs(&config)
	s.social = {.Conversation = 50, .Religion = 40}
	testing.expect_value(t, needs_failed_errand(&config, &s, smith, .Talk, false, 1).errand, Need_Errand.Pray)
	s.social[.Religion] = 70
	testing.expect_value(t, needs_failed_errand(&config, &s, smith, .Pray, false, 1).errand, Need_Errand.Talk)
	// Housework failed: inside she steps out; outdoors talk below 60; else 1 in 4
	// (rand & 3 == 0) a talk whatever the conversation; else Waiting.
	w := full_needs(&config)
	testing.expect_value(t, needs_failed_errand(&config, &w, woman_profile(), .Housekeep, true, 0).errand, Need_Errand.Step_Out)
	testing.expect_value(t, needs_failed_errand(&config, &w, woman_profile(), .Housekeep, false, 4).errand, Need_Errand.Talk)
	testing.expect_value(t, needs_failed_errand(&config, &w, woman_profile(), .Housekeep, false, 5).errand, Need_Errand.Idle)
	w.social[.Conversation] = 30
	testing.expect_value(t, needs_failed_errand(&config, &w, woman_profile(), .Housekeep, false, 5).errand, Need_Errand.Talk)
	// A woman never prays, even with religion at 0.
	w.social = {.Conversation = 250, .Religion = 0}
	testing.expect_value(t, needs_failed_errand(&config, &w, woman_profile(), .Equip, false, 1).errand, Need_Errand.Idle)
	// Any other failure: the social check, not for a soldier.
	soldier := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER}
	low := full_needs(&config)
	low.social[.Conversation] = 10
	testing.expect_value(t, needs_failed_errand(&config, &low, soldier, .Equip, false, 0).errand, Need_Errand.Idle)
	testing.expect_value(t, needs_failed_errand(&config, &low, woman_profile(), .Step_Out, false, 1).errand, Need_Errand.Talk)
}

@(test)
needs_decision_women_controlled_types_hungry_message_and_equipment :: proc(t: ^testing.T) {
	config := needs_default_config()
	// Message 0 in the idle decision only for an adult.
	child := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_CHILD}
	c := full_needs(&config)
	c.food = 500
	d := needs_decide(&config, &c, child, false)
	testing.expect_value(t, d.errand, Need_Errand.Eat)
	testing.expect(t, !d.hungry)
	c.food = 500
	testing.expect(t, needs_decide(&config, &c, man_profile(0, 0), false).hungry)
	// A controlled type never gets a social check.
	scout := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, controlled = true, scout = true, has_level = true, level = Job_Level{motivate = {0, 20}}}
	s := full_needs(&config)
	s.social[.Conversation] = 0
	testing.expect_value(t, needs_decide(&config, &s, scout, false).errand, Need_Errand.Idle)
	// The equipment step: P+0x13a % 6, +1 at each pass; even steps look at
	// wooden tool, iron tool, shoes. Only offered items (stock and mask) count.
	m := full_needs(&config)
	m.shopping = 0
	offer := bit_set[Gear; u8]{.Wooden_Tool, .Shoes}
	d = needs_decide(&config, &m, man_profile(0, 0), true, offer)
	testing.expect_value(t, d.errand, Need_Errand.Equip)
	testing.expect_value(t, d.gear, Gear.Wooden_Tool)
	testing.expect_value(t, m.shopping, 1)
	testing.expect_value(t, needs_decide(&config, &m, man_profile(0, 0), true, offer).errand, Need_Errand.Work)
	// k = 2: the iron tool is not offered, so he works.
	testing.expect_value(t, needs_decide(&config, &m, man_profile(0, 0), true, offer).errand, Need_Errand.Work)
	testing.expect_value(t, needs_decide(&config, &m, man_profile(0, 0), true, offer).errand, Need_Errand.Work)
	d = needs_decide(&config, &m, man_profile(0, 0), true, offer)
	testing.expect_value(t, d.gear, Gear.Shoes)
	// One he already wears is not fetched again.
	m.gear += {.Wooden_Tool}
	m.shopping = 0
	testing.expect_value(t, needs_decide(&config, &m, man_profile(0, 0), true, offer).errand, Need_Errand.Work)
	// Below a Motivate he goes to pray before the equipment step, which does not advance.
	smith := full_needs(&config)
	smith.social[.Religion] = 10
	smith.shopping = 0
	testing.expect_value(t, needs_decide(&config, &smith, man_profile(20, 20), true, offer).errand, Need_Errand.Pray)
	testing.expect_value(t, smith.shopping, 0)
	// The Equipment mask: workers 1 2, shoes always.
	worker := man_profile(0, 0)
	worker.equipment = 3
	testing.expect(t, needs_gear_allowed(worker, .Iron_Tool) && needs_gear_allowed(worker, .Shoes))
	carrier := man_profile(0, 0)
	testing.expect(t, !needs_gear_allowed(carrier, .Wooden_Tool) && needs_gear_allowed(carrier, .Shoes))
	testing.expect_value(t, needs_gear_good(.Shoes), 16)
	// A man who wants to marry re-sends message 5 at each decision.
	m.wants_to_marry = true
	testing.expect(t, needs_decide(&config, &m, man_profile(0, 0), true).wants_marry)
}

@(test)
needs_courtship_affection_slots_and_decay :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	// Married or already wanting: nothing.
	testing.expect(t, !needs_court(&config, &n, true, 7))
	testing.expect(t, !n.acquaintances[0].used)
	// A new acquaintance takes a free slot at 300; a known one +300.
	needs_court(&config, &n, false, 7)
	testing.expect_value(t, n.acquaintances[0].affection, 300)
	for p in 1 ..= 3 { needs_court(&config, &n, false, 10 + p) }
	// All 4 slots full: a fifth is ignored.
	needs_court(&config, &n, false, 99)
	for a in n.acquaintances { testing.expect(t, a.settler != 99) }
	// 30 events with the same person: 9000, wants to marry, slot 0.
	wants := false
	for _ in 0 ..< 29 { wants = needs_court(&config, &n, false, 12) || wants }
	testing.expect(t, wants)
	testing.expect(t, n.wants_to_marry)
	testing.expect_value(t, n.acquaintances[0].settler, 12)
	testing.expect_value(t, n.acquaintances[0].affection, 9000)
	fav, ok := needs_favourite(&n)
	testing.expect(t, ok && fav == 12)
	// Decay: -1 per needs tick below 9000, freed at 0; the chosen one stays.
	before := n.acquaintances[1].affection
	needs_affection_tick(&config, &n)
	testing.expect_value(t, n.acquaintances[1].affection, before - 1)
	testing.expect_value(t, n.acquaintances[0].affection, 9000)
	for _ in 0 ..< 300 { needs_affection_tick(&config, &n) }
	testing.expect(t, !n.acquaintances[1].used)
	// Without wanting to marry the favourite is the highest affection.
	m := full_needs(&config)
	needs_court(&config, &m, false, 3)
	needs_court(&config, &m, false, 4)
	needs_court(&config, &m, false, 4)
	fav, ok = needs_favourite(&m)
	testing.expect(t, ok && fav == 4)
	// A death drops him, and a "wants to marry" for him.
	needs_forget(&n, 12)
	testing.expect(t, !n.wants_to_marry)
	testing.expect(t, !n.acquaintances[0].used)
}

@(test)
needs_talk_events_home_meal_babies_and_characteristics :: proc(t: ^testing.T) {
	config := needs_default_config()
	// A full man's talk: +20 at each of the 10 events (verify R21).
	n := Settler_Needs{tracked = true}
	for _ in NEEDS_FALLBACK_TALK_EVENTS { needs_talk(&config, &n) }
	testing.expect_value(t, n.social[.Conversation], 200)
	testing.expect(t, !needs_talk_partner_gains(Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_CHILD}))
	testing.expect(t, needs_talk_partner_gains(woman_profile()))
	// The fallback talk is 494 ticks with its events at frame x 2 ticks.
	a := needs_fallback_animation(&config)
	testing.expect(t, math.abs(a.talk_seconds - 494 * ORIGINAL_TICK_SECONDS) < 1e-9)
	testing.expect_value(t, a.talk_event_count[0], 10)
	testing.expect(t, math.abs(a.talk_events[0][1] - 150 * ORIGINAL_TICK_SECONDS) < 1e-9)
	// Home meal: one unit +5000, then the visit eats a second while below 7000,
	// sleeps and, married, fills conversation (verify R12).
	h := Settler_Needs{tracked = true, food = 1000, sleep = 2000, social = {.Conversation = 10, .Religion = 10}}
	needs_eat(&config, &h, true)
	testing.expect_value(t, h.food, 6000)
	testing.expect(t, needs_home_visit(&config, &h, Home_Visit{married = true}, 1))
	testing.expect_value(t, h.food, 10000)
	testing.expect_value(t, h.sleep, 7000)
	testing.expect_value(t, h.social[.Conversation], 250)
	testing.expect_value(t, h.social[.Religion], 10)
	// The row bonus reads "married with a home", not "spouse at home".
	man := man_profile(0, 20)
	testing.expect_value(t, needs_row_bonus(&h, man, {}, 2, true, {}, true), 50)
	testing.expect_value(t, needs_row_bonus(&h, man, {}, 2, false, {}, true), 0)
	// Babies pay the walking cost (verify R27) and never eat.
	baby := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_BABY}
	b := Settler_Needs{tracked = true, food = 1500, sleep = 4000}
	needs_walk_cost(&config, &b, baby, false)
	testing.expect_value(t, b.food, 1490)
	b.food = 0
	testing.expect_value(t, needs_decide(&config, &b, baby, false).errand, Need_Errand.None)
	// Six random characteristic points for every human, capped at 10.
	for seed_value in 1 ..= 20 {
		seed := u32(seed_value)
		c := needs_roll_characteristics(&seed)
		total := 0
		for v in c { total += v; testing.expect(t, v >= 0 && v <= CHARACTERISTIC_MAX) }
		testing.expect_value(t, total, 6)
	}
	// The shopping cycle starts at rand % 6.
	seed := u32(3)
	s := needs_init(&config, man_profile(0, 0), &seed)
	testing.expect(t, s.shopping >= 0 && s.shopping < 6)
}

@(test)
needs_animations_come_from_the_creature_data :: proc(t: ^testing.T) {
	config := needs_default_config()
	creature_lines := []Cif_Line{
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"woman\""}, {kind = 2, text = "MasterJob 1"}, {kind = 2, text = "MasterType 2 8"},
		{kind = 2, text = "Animation \"w_sleep\" 1001 0"}, {kind = 2, text = "Animation \"w_speak\" 1007 0"},
		{kind = 2, text = "JobWalkRange 200"}, {kind = 2, text = "WalkRange 150"}, {kind = 2, text = "Equipment 4"},
		{kind = 1, text = "CreatureType"}, {kind = 2, text = "Name \"man\""}, {kind = 2, text = "MasterJob 0"}, {kind = 2, text = "MasterType 2 4"},
		{kind = 2, text = "AnimationX \"s_E\" \"s_SE\" \"s_SW\" \"s_W\" \"s_NW\" \"s_NE\" 1007 0"},
		{kind = 2, text = "Equipment 1 2"},
	}
	animation_lines := make([dynamic]Cif_Line)
	defer delete(animation_lines)
	add :: proc(lines: ^[dynamic]Cif_Line, name: string, frames: int, speed: string, events: []string) {
		append(lines, Cif_Line{kind = 1, text = "AnimationType"}, Cif_Line{kind = 2, text = name})
		append(lines, Cif_Line{kind = 2, text = "BobLibrary \"a.bmd\""}, Cif_Line{kind = 2, text = "ShadowBobLibrary \"b.bmd\""})
		append(lines, Cif_Line{kind = 2, text = "BobOffset 0"}, Cif_Line{kind = 2, text = "ShadowBobOffset 0"}, Cif_Line{kind = 2, text = speed})
		append(lines, Cif_Line{kind = 2, text = fmt.tprintf("Frames %d", frames)}, Cif_Line{kind = 2, text = strings.concatenate({"Bobs", strings.repeat(" 0", frames, context.temp_allocator)}, context.temp_allocator)})
		for e in events { append(lines, Cif_Line{kind = 2, text = e}) }
	}
	add(&animation_lines, "Name \"w_sleep\"", 440, "Speed 12", {})
	add(&animation_lines, "Name \"w_speak\"", 247, "Speed 6", {"Event 2 130", "Event 40 130", "Event 80 130", "Event 90 140"})
	add(&animation_lines, "Name \"s_E\"", 247, "Speed 6", {"Event 2 130", "Event 75 130", "Event 85 130"})
	for name in ([]string{"Name \"s_SE\"", "Name \"s_SW\"", "Name \"s_W\"", "Name \"s_NW\"", "Name \"s_NE\""}) {
		add(&animation_lines, name, 247, "Speed 6", {"Event 2 130"})
	}
	append(&animation_lines, Cif_Line{kind = 1, text = "view_only"})
	creature_data := make_cif_text_fixture(creature_lines)
	defer delete(creature_data)
	creatures, creature_error := parse_creatures(creature_data[:])
	defer destroy_creature_set(&creatures)
	testing.expect_value(t, creature_error, Definition_Error.None)
	testing.expect_value(t, creatures.types[0].equipment, 4)
	testing.expect_value(t, creatures.types[1].equipment, 3)
	animation_data := make_cif_text_fixture(animation_lines[:])
	defer delete(animation_data)
	animations, animation_error := parse_animations(animation_data[:])
	defer destroy_animations(&animations)
	testing.expect_value(t, animation_error, Animation_Error.None)
	table := build_needs_animations(&creatures, &animations, &config)
	defer delete(table)
	// The woman's nap is her own 440 frames at one frame a tick.
	testing.expect(t, math.abs(table[1].nap_seconds - 440 * ORIGINAL_TICK_SECONDS) < 1e-9)
	// Her talk: 247 frames at Speed 6 = 494 ticks; only the event-130 frames.
	testing.expect(t, math.abs(table[1].talk_seconds - 494 * ORIGINAL_TICK_SECONDS) < 1e-9)
	testing.expect_value(t, table[1].talk_event_count[3], 3)
	testing.expect(t, math.abs(table[1].talk_events[0][2] - 160 * ORIGINAL_TICK_SECONDS) < 1e-9)
	testing.expect_value(t, table[1].job_range_steps, int(f32(200) * JOB_WALK_RANGE_STEPS))
	testing.expect_value(t, table[1].walk_range_steps, int(f32(150) * JOB_WALK_RANGE_STEPS))
	// The man's AnimationX: facing E has its own events; no slot 1001 keeps the
	// config's 325-tick nap.
	testing.expect_value(t, table[0].talk_event_count[0], 3)
	testing.expect_value(t, table[0].talk_event_count[1], 1)
	testing.expect(t, math.abs(table[0].nap_seconds - config.nap_seconds) < 1e-9)
}

@(test)
needs_death_frees_home_spouse_acquaintances_and_counts_starvation :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := [?]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 0 10 10 1"},
		{kind = 2, text = "SetCreature 0 1 13 10 1"},
		{kind = 2, text = "SetCreature 1 0 30 30 1"},
		{kind = 2, text = "SetHouse 0 \"woodworker_tent\" 20 20 1"},
		{kind = 2, text = "SetCreatureHome 10 10 20 20"},
		{kind = 2, text = "SetCreatureHome 13 10 20 20"},
		{kind = 2, text = "SetCreaturePartner 10 10 13 10"},
	}
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, mission_error := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, mission_error, Mission_Error.None)
	session: Job_Session
	error := begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	testing.expect_value(t, error, Definition_Error.None)
	// Scripted settlers got their six points.
	for settler in session.settlers {
		total := 0
		for v in settler.jobs.characteristics { total += v }
		testing.expect_value(t, total, 6)
	}
	world: Needs_World
	begin_needs_world(&world, &session)
	defer destroy_needs_world(&world)
	world.active = true
	stocks := make([]House_Stock, 1)
	defer delete(stocks)
	session.settlers[2].needs.acquaintances[0] = Acquaintance{used = true, settler = 0, affection = 600}
	man := &session.settlers[0]
	man.needs.gear += {.Shoes}
	man.needs.food = 0
	man.life = 5
	needs_step(&world, &session, stocks, world.config.needs_period_seconds + SIXTY)
	testing.expect(t, man.dead)
	testing.expect_value(t, world.starved[0], 1)
	testing.expect(t, !man.has_home && !man.has_partner)
	testing.expect(t, man.needs.gear == {})
	// The widow is single and keeps the home.
	wife := &session.settlers[1]
	testing.expect(t, !wife.has_partner && wife.has_home && wife.home == 0)
	testing.expect(t, !session.settlers[2].needs.acquaintances[0].used)
	// Elimination: from the second house tick, a player with nobody left.
	session.settlers[2].life = 0
	job_session_kill(&session, 2)
	needs_step(&world, &session, stocks, world.config.house_period_seconds)
	testing.expect(t, !world.eliminated[1])
	needs_step(&world, &session, stocks, world.config.house_period_seconds)
	testing.expect(t, world.eliminated[1])
	testing.expect(t, !world.eliminated[0])
	// Players who never had anyone are not in the game.
	testing.expect(t, !world.eliminated[3])
	found := false
	for event in world.events { if event.kind == .Eliminated && event.index == 1 { found = true } }
	testing.expect(t, found)
}

@(test)
needs_roads_cost_less_and_walk_faster :: proc(t: ^testing.T) {
	testing.expect(t, map_road_cell(0x1))
	testing.expect(t, map_road_cell(0x101))
	testing.expect(t, !map_road_cell(0x11))
	testing.expect(t, !map_road_cell(0x21))
	testing.expect(t, !map_road_cell(0x0))
	grid := make_walk_grid(10, 10)
	defer destroy_walk_grid(&grid)
	for x in 0 ..< 10 { grid.flags[5 * 10 + x] |= WALK_ROAD }
	pool := make_walker_pool(10, 10)
	defer destroy_walker_pool(&pool)
	w := add_walker(&pool, 0, 0, 5, 0.9)
	pool.walkers[w].road_speed = 0.6
	walker_send(&pool, w, Path_Goal{x = 4, y = 5})
	seconds := 0.0
	for pool.walkers[w].motion != .Standing || seconds == 0 {
		update_walkers(&pool, &grid, f32(SIXTY))
		seconds += SIXTY
		if seconds > 10 { break }
	}
	testing.expect_value(t, pool.walkers[w].steps_done, 4)
	testing.expect_value(t, pool.walkers[w].road_steps_done, 4)
	// Four road steps at 0.6 s, not 0.9 s.
	testing.expect(t, seconds < 4 * 0.9 - 0.2)
	// The needs charge 5 a road step, 10 off it (the user's halving).
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := [?]Cif_Line{{kind = 1, text = "Control"}, {kind = 2, text = "MapFile \"x.map\""}, {kind = 1, text = "StartUp"}, {kind = 2, text = "SetCreature 0 0 10 10 1"}}
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, _ := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	session: Job_Session
	begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	world: Needs_World
	begin_needs_world(&world, &session)
	defer destroy_needs_world(&world)
	world.active = true
	session.settlers[0].needs.food = 5000
	needs_charge_walk(&world, &session, 0, 5, 3)
	testing.expect_value(t, session.settlers[0].needs.food, 5000 - 3 * 5 - 2 * 10)
}

@(test)
needs_homeless_woman_talks_and_a_partner_who_leaves_ends_the_talk :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	base := economy_world_mission_lines()
	lines := make([dynamic]Cif_Line)
	defer delete(lines)
	append(&lines, ..base[:])
	// A civilian next to the woman (50, 50), who stands Waiting.
	append(&lines, Cif_Line{kind = 2, text = "SetCreature 0 0 52 50 1"})
	trees := [][2]int{{24, 18}}
	testing.expect(t, build_economy_world(&fixture, lines[:], trees))
	economy := &fixture.base.economy
	session := &fixture.base.session
	economy.needs.active = true
	woman, civilian := 4, 5
	session.settlers[woman].needs.social[.Conversation] = 30
	session.settlers[civilian].needs.social[.Conversation] = 100
	// Her task 36 fails at once (no home); 30 < 60: she talks.
	steps := 0
	for session.settlers[woman].needs.social[.Conversation] < 70 && steps < 60 * 40 {
		economy_step(economy, session, &fixture.base.jobs.houses, &fixture.landscape)
		steps += 1
	}
	testing.expect_value(t, session.settlers[woman].needs.social[.Conversation], 70)
	walker := &economy.pool.walkers[economy.walker_of_settler[woman]]
	testing.expect_value(t, walker.task.need, Need_Errand.Talk)
	testing.expect_value(t, walker.task.need_partner, economy.walker_of_settler[civilian])
	// The partner gained +20 at each of the two events.
	testing.expect_value(t, session.settlers[civilian].needs.social[.Conversation], 140)
	// The second event is 150 ticks in (frame 75 at 2 ticks a frame).
	testing.expect(t, walker.task.action_seconds - walker.task.timer >= 150 * ORIGINAL_TICK_SECONDS - 1e-6)
	// He leaves his cell: the next event ends the talk; 70 >= 60, so Waiting.
	walker_place(&economy.pool, economy.walker_of_settler[civilian], 60, 60)
	for walker.task.need == .Talk && steps < 60 * 60 {
		economy_step(economy, session, &fixture.base.jobs.houses, &fixture.landscape)
		steps += 1
	}
	testing.expect_value(t, walker.task.need, Need_Errand.Idle)
	testing.expect_value(t, session.settlers[woman].needs.social[.Conversation], 70)
}

@(test)
needs_controlled_types_nap_on_the_spot_and_men_fetch_shoes :: proc(t: ^testing.T) {
	fixture: Economy_World_Fixture
	defer destroy_economy_world_fixture(&fixture)
	base := economy_world_mission_lines()
	lines := make([dynamic]Cif_Line)
	defer delete(lines)
	append(&lines, ..base[:])
	append(&lines, Cif_Line{kind = 2, text = "SetCreature 0 0 52 50 1"})
	append(&lines, Cif_Line{kind = 2, text = "SetCreatureHome 52 50 30 40"})
	append(&lines, Cif_Line{kind = 2, text = "AddHouseStock 40 40 16 1"})
	testing.expect(t, build_economy_world(&fixture, lines[:], [][2]int{{24, 18}}))
	economy := &fixture.base.economy
	session := &fixture.base.session
	houses := &fixture.base.jobs.houses
	economy.needs.active = true
	testing.expect_value(t, stock_units(&economy.stocks[2], 16), 1)
	civilian := 5
	index := economy.walker_of_settler[civilian]
	walker := &economy.pool.walkers[index]
	// A controlled type (WalkOn 256) sleeps on his own free cell, not at home
	// (Q4), for the nap's length.
	type_index, _ := job_type_index(&session.book, session.settlers[civilian].jobs.job)
	session.type_walk_on[type_index] = WALK_ON_CONTROLLED
	session.settlers[civilian].needs.sleep = 2000
	session.settlers[civilian].needs.food = 9000
	task_need_start(economy, session, index, .Sleep)
	testing.expect_value(t, walker.task.need_stage, Need_Stage.Napping)
	testing.expect_value(t, walker.task.action, SLOT_NAP)
	testing.expect(t, walker.x == 52 && walker.y == 50)
	for _ in 0 ..< int(economy.needs.config.nap_seconds * 60) + 2 { economy_step(economy, session, houses, &fixture.landscape) }
	testing.expect(t, session.settlers[civilian].needs.sleep >= 2900)
	testing.expect(t, walker.x == 52 && walker.y == 50)
	// Anyone else walks home to sleep.
	session.type_walk_on[type_index] = 0
	session.settlers[civilian].needs.sleep = 2000
	task_need_start(economy, session, index, .Sleep)
	testing.expect(t, walker.task.need_home)
	testing.expect_value(t, walker.task.phase, Task_Phase.Need_Walk)
	// The shoes in the headquarters: some man's equipment step fetches them (Q9).
	run_economy(&fixture, 240)
	worn := 0
	for settler in session.settlers { if .Shoes in settler.needs.gear { worn += 1 } }
	testing.expect_value(t, worn, 1)
	testing.expect_value(t, stock_units(&economy.stocks[2], 16), 0)
	testing.expect_value(t, economy.stocks[2].promised_out[16], 0)
}

@(test)
needs_a_hungry_settler_eats_at_a_ripe_bush :: proc(t: ^testing.T) {
	fixture, fixture_error := build_rules_fixture()
	defer destroy_job_fixture(&fixture)
	testing.expect_value(t, fixture_error, Definition_Error.None)
	lines := [?]Cif_Line{{kind = 1, text = "Control"}, {kind = 2, text = "MapFile \"x.map\""}, {kind = 1, text = "StartUp"}, {kind = 2, text = "SetCreature 0 0 10 10 1"}}
	mission_data := make_cif_text_fixture(lines[:])
	defer delete(mission_data)
	mission, _ := parse_mission(mission_data[:])
	defer destroy_mission(&mission)
	session: Job_Session
	begin_job_session(&session, &mission, &fixture.creatures, &fixture.houses, fixture.level_data[:], fixture.tribe_data[:])
	defer destroy_job_session(&session)
	economy: Economy
	defer destroy_economy(&economy)
	begin_needs_world(&economy.needs, &session)
	economy.needs.active = true
	economy.has_world = true
	economy.grid = make_walk_grid(100, 100)
	economy.pool = make_walker_pool(100, 100)
	economy.walker_of_settler = make([dynamic]int, 1)
	economy.doors = make([dynamic][2]int)
	economy.resource_list = make([dynamic]int)
	field := &economy.resources
	// Element 0 a ripe bush (lies as food, Mode 35), element 1 the picked bush.
	field.lies_as = make([]i8, 2)
	field.yields = make([]i8, 2)
	field.next_take = make([]i32, 2)
	field.next_work = make([]i32, 2)
	field.next_grow = make([]i32, 2)
	field.grow_value = make([]i32, 2)
	field.changes = make([dynamic]Resource_Change)
	field.timed = make([dynamic]int)
	field.lies_as[0], field.lies_as[1] = GOOD_FOOD, -1
	field.yields[0], field.yields[1] = -1, -1
	field.next_take[0], field.next_take[1] = 1, -1
	field.next_work[0], field.next_work[1] = -1, -1
	field.next_grow[0], field.next_grow[1] = -1, 0
	placements := []Landscape_Placement{{x = 14, y = 10, name_id = 0}}
	begin_resource_field(field, placements, []int{0, 1}, 100, 100)
	append(&economy.resource_list, 0)
	economy.walker_of_settler[0] = add_walker(&economy.pool, 0, 10, 10, 0.5)
	walker := &economy.pool.walkers[0]
	walker.task = Walker_Task{carry = -1, good = -1, source = -1, delivery = -1, resource = -1, workplace = -1, need_house = -1, need_partner = -1, need_resource = -1}
	entry := &session.settlers[0]
	entry.needs.food = 2000
	task_need_start(&economy, &session, 0, .Eat)
	testing.expect_value(t, walker.task.need_resource, 0)
	testing.expect_value(t, field.claimed[0], i32(0))
	picked := false
	for step := 0; step < 60 * 30 && walker.task.need != .None; step += 1 {
		update_walkers(&economy.pool, &economy.grid, f32(SIXTY))
		task_need_update(&economy, &session, 0, SIXTY)
		if walker.task.action == SLOT_PICK_UP { picked = true }
	}
	testing.expect(t, picked)
	testing.expect_value(t, entry.needs.food, 4000)
	// The bush stepped down a stage and is free again.
	testing.expect_value(t, field.element[0], i32(1))
	testing.expect_value(t, field.claimed[0], i32(-1))
	testing.expect_value(t, economy.needs.meals, 1)
	// Out of reach (WalkRange): nothing found, the meal fails into Waiting.
	field.element[0] = 0
	walker_place(&economy.pool, 0, 99, 99)
	economy.resources.x[0], economy.resources.y[0] = 0, 0
	entry.needs.food = 2000
	task_need_start(&economy, &session, 0, .Eat)
	testing.expect_value(t, walker.task.need, Need_Errand.Idle)
}
