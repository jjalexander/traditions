package cultures

import "core:math"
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
needs_walking_costs_20_off_road_halved_for_shoes_soldiers_and_merchants :: proc(t: ^testing.T) {
	config := needs_default_config()
	n := full_needs(&config)
	testing.expect_value(t, needs_walk_cost(&config, &n, man_profile(0, 0), false), 20)
	testing.expect_value(t, needs_walk_cost(&config, &n, man_profile(0, 0), true), 10)
	testing.expect_value(t, n.food, 9970)
	testing.expect_value(t, n.sleep, 9970)
	n.gear += {.Shoes}
	testing.expect_value(t, needs_walk_cost(&config, &n, man_profile(0, 0), false), 10)
	n.gear = {}
	soldier := Needs_Profile{flags = MASTER_TYPE_HUMAN | MASTER_TYPE_MALE | MASTER_TYPE_SOLDIER}
	testing.expect_value(t, needs_walk_cost(&config, &n, soldier, false), 10)
	merchant := man_profile(0, 0)
	merchant.merchant = true
	testing.expect_value(t, needs_walk_cost(&config, &n, merchant, true), 5)
	// Full food to a quarter, continuously off road: 375 steps.
	m := full_needs(&config)
	steps := 0
	for m.food > 2500 { needs_walk_cost(&config, &m, man_profile(0, 0), false); steps += 1 }
	testing.expect_value(t, steps, 375)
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
	testing.expect(t, needs_home_visit(&config, &h, Home_Visit{furniture = true, fire_lit = true, spouse_home = true}, 1))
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
	// A woman keeps house, but goes to talk first when conversation is low;
	// she never goes to pray (her Motivate is 0 0).
	testing.expect_value(t, needs_decide(&config, &n, woman_profile(), false).errand, Need_Errand.Housekeep)
	n.social = {.Conversation = 59, .Religion = 0}
	testing.expect_value(t, needs_after_task(&config, &n, woman_profile()), Need_Errand.Talk)
	n.social = {.Conversation = 200, .Religion = 0}
	testing.expect_value(t, needs_after_task(&config, &n, woman_profile()), Need_Errand.None)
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
	n.social[.Religion] = 20
	gate, need = needs_work_gate(&config, &n, smith)
	testing.expect_value(t, gate, Work_Gate.Social_First)
	testing.expect_value(t, need, Social_Need.Religion)
	testing.expect_value(t, needs_decide(&config, &n, smith, true).errand, Need_Errand.Work)
	testing.expect_value(t, needs_after_task(&config, &n, smith), Need_Errand.Pray)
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
	testing.expect_value(t, needs_after_task(&config, &n, smith, Social_Need.Religion), Need_Errand.None)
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
	testing.expect(t, math.abs(loaded.housework_put_seconds - defaults.housework_put_seconds) < 1e-6)
	loaded.housework_take_seconds = defaults.housework_take_seconds
	loaded.housework_put_seconds = defaults.housework_put_seconds
	loaded.housework_install_seconds = defaults.housework_install_seconds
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
	testing.expect_value(t, man.needs.food, 980)
	hungry := false
	for event in world.events { if event.kind == .Hungry && event.index == 0 { hungry = true } }
	testing.expect(t, hungry)
	testing.expect_value(t, needs_decide_for(&world, &session, 0).errand, Need_Errand.Eat)
	// The empty pantry gives nothing; a woman's delivery of 1 food puts in 2 units.
	testing.expect(t, !needs_settler_eat(&world, &session, stocks, 0, true))
	testing.expect_value(t, needs_restock_home(&world, stocks, 0, GOOD_FOOD, 1), 2)
	testing.expect(t, needs_settler_eat(&world, &session, stocks, 0, true))
	testing.expect_value(t, man.needs.food, 5980)
	testing.expect_value(t, stock_units(&stocks[0], GOOD_FOOD), 1)
	// Oil lights the fire; the home visit then fills religion and, with the
	// spouse home, conversation.
	needs_restock_home(&world, stocks, 0, GOOD_OIL, 1)
	man.needs.social = {.Conversation = 5, .Religion = 5}
	needs_settler_home_visit(&world, &session, stocks, 0, true)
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
	store.storage = true
	for good in 0 ..< STORAGE_GOOD_TYPES { store.capacity[good] = 100 }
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
	work, ok := housework_begin(&economy, &session, 0, 6, 13, 10)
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
	_, ok = housework_begin(&economy, &session, 0, 0, 13, 10)
	testing.expect(t, !ok)
	// Food: one food becomes 2 pantry units; with crockery 4.
	work, ok = housework_begin(&economy, &session, 0, 2, 13, 10)
	testing.expect(t, ok && housework_take(&economy, &work))
	testing.expect_value(t, housework_deliver(&economy, &work), 2)
	home_install(&economy.needs.config, comfort, .Crockery)
	work, ok = housework_begin(&economy, &session, 0, 2, 13, 10)
	testing.expect(t, ok && housework_take(&economy, &work))
	testing.expect_value(t, housework_deliver(&economy, &work), 4)
	testing.expect_value(t, stock_units(&economy.stocks[0], GOOD_FOOD), 6)
	// A cancelled errand releases the promise.
	work, ok = housework_begin(&economy, &session, 0, 2, 13, 10)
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
