package cultures

import "core:fmt"
import "core:os"

// config/needs.yaml over the built-in Needs_Config (needs.odin), read with the
// shared YAML reader (yaml.odin). A missing file or key keeps the built-in
// value; a bad value warns and keeps it. Every key's unit and source is in the
// file's comments and docs/NEEDS.md.

NEEDS_CONFIG_PATH :: "config/needs.yaml"

@(private = "file")
Needs_Int_Key :: struct {
	key:       string,
	field:     ^int,
	low, high: int,
}

@(private = "file")
needs_read_ints :: proc(reader: ^Config_Reader, doc: ^Yaml_Node, block: string, keys: []Needs_Int_Key) {
	node, found := yaml_get(doc, block)
	if !found { return }
	if node.kind != .Map { config_warn(reader, node.line, "`%s` must be a block of keys", block); return }
	names := make([]string, len(keys), context.temp_allocator)
	for entry, i in keys { names[i] = entry.key }
	config_keys(reader, node, names)
	for entry in keys { config_int(reader, node, entry.key, entry.field, entry.low, entry.high) }
}

// needs_read_from_cif reads a key that is either the word from_cif (-1) or a
// whole number.
@(private = "file")
needs_read_from_cif :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^int, high: int) {
	if config_is_word(node, key, "from_cif") { field^ = -1; return }
	config_int(reader, node, key, field, 0, high)
}

// load_needs_config reads a needs file's text over the defaults. It always
// returns a usable config; what it could not take is in the reader's warnings.
load_needs_config :: proc(text: string, reader: ^Config_Reader) -> Needs_Config {
	config := needs_default_config()
	root, error, line := parse_yaml(text, context.temp_allocator)
	if error != .None {
		config_warn(reader, line, "%s; using the built-in needs values", yaml_error_text(error))
		return config
	}
	doc := &root
	defer destroy_yaml(doc)
	config_keys(reader, doc, {"range", "clock", "passive", "start", "thresholds", "eating", "sleeping", "social", "durations", "work", "walking", "wear", "pantry", "growth", "housekeeping", "family"})
	c := &config
	BIG :: 1 << 30
	needs_read_ints(reader, doc, "range", {{"need_max", &c.need_max, 1, BIG}, {"social_max", &c.social_max, 1, BIG}})
	if node, found := yaml_get(doc, "clock"); found {
		config_keys(reader, node, {"needs_period_seconds", "gear_period_seconds", "house_period_seconds"})
		// A period above 0, so a clock can never spin.
		config_float(reader, node, "needs_period_seconds", &c.needs_period_seconds, 0.001, 86400)
		config_float(reader, node, "gear_period_seconds", &c.gear_period_seconds, 0.001, 86400)
		config_float(reader, node, "house_period_seconds", &c.house_period_seconds, 0.001, 86400)
	}
	needs_read_ints(reader, doc, "passive", {
		{"food_drain", &c.food_drain, 0, BIG}, {"food_loss_percent", &c.food_loss_percent, 0, 1000}, {"sleep_drain", &c.sleep_drain, 0, BIG}, {"social_drain", &c.social_drain, 0, BIG},
		{"life_regen", &c.life_regen, 0, BIG}, {"starve_food_at_most", &c.starve_food_at_most, -1, BIG}, {"starve_life_loss", &c.starve_life_loss, 0, BIG},
	})
	needs_read_ints(reader, doc, "start", {
		{"baby_food", &c.baby_food, 0, BIG}, {"baby_sleep", &c.baby_sleep, 0, BIG}, {"food_start", &c.food_start, 0, BIG},
		{"food_random", &c.food_random, 0, BIG}, {"sleep_start", &c.sleep_start, 0, BIG}, {"sleep_random", &c.sleep_random, 0, BIG},
		{"social_start", &c.social_start, 0, BIG},
	})
	needs_read_ints(reader, doc, "thresholds", {
		{"eat_below", &c.eat_below, 0, BIG}, {"hungry_below", &c.hungry_below, 0, BIG}, {"sleep_below", &c.sleep_below, 0, BIG},
		{"social_below", &c.social_below, 0, BIG}, {"home_meal_below", &c.home_meal_below, 0, BIG},
	})
	needs_read_ints(reader, doc, "eating", {
		{"home_meal_food", &c.home_meal_food, 0, BIG}, {"away_meal_food", &c.away_meal_food, 0, BIG},
		{"beer_food", &c.beer_food, 1, BIG}, {"beer_units", &c.beer_units, 0, BIG},
	})
	needs_read_ints(reader, doc, "sleeping", {
		{"home_sleep", &c.home_sleep, 0, BIG}, {"furniture_sleep", &c.furniture_sleep, 0, BIG}, {"outdoor_sleep", &c.outdoor_sleep, 0, BIG},
		{"outdoor_sleep_soldier", &c.outdoor_sleep_soldier, 0, BIG}, {"outdoor_sleep_scout", &c.outdoor_sleep_scout, 0, BIG},
		{"nap_spot_rings", &c.nap_spot_rings, 0, 1000},
	})
	needs_read_ints(reader, doc, "social", {
		{"talk_gain", &c.talk_gain, 0, BIG}, {"home_conversation", &c.home_conversation, 0, BIG},
		{"home_religion", &c.home_religion, 0, BIG}, {"prayer_events", &c.prayer_events, 0, BIG},
		{"affection_per_event", &c.affection_per_event, 0, BIG}, {"affection_marry_at", &c.affection_marry_at, 1, BIG},
		{"affection_decay", &c.affection_decay, 0, BIG}, {"random_talk_one_in", &c.random_talk_one_in, 0, BIG},
		{"favourite_reach_divisor", &c.favourite_reach_divisor, 1, BIG},
	})
	if node, found := yaml_get(doc, "durations"); found {
		config_keys(reader, node, {"eat_seconds", "nap_seconds", "home_stay_seconds", "talk_seconds", "pray_seconds", "wait_seconds"})
		config_float(reader, node, "eat_seconds", &c.eat_seconds, 0, 86400)
		config_float(reader, node, "nap_seconds", &c.nap_seconds, 0, 86400)
		config_float(reader, node, "home_stay_seconds", &c.home_stay_seconds, 0, 86400)
		config_float(reader, node, "talk_seconds", &c.talk_seconds, 0, 86400)
		config_float(reader, node, "pray_seconds", &c.pray_seconds, 0, 86400)
		// Above 0, so a failed errand never retries within the step.
		config_float(reader, node, "wait_seconds", &c.wait_seconds, 0.001, 86400)
	}
	if node, found := yaml_get(doc, "work"); found {
		config_keys(reader, node, {"food", "sleep", "conversation", "religion", "social_urgent"})
		needs_read_from_cif(reader, node, "food", &c.work_food, BIG)
		needs_read_from_cif(reader, node, "sleep", &c.work_sleep, BIG)
		needs_read_from_cif(reader, node, "conversation", &c.work_conversation, BIG)
		needs_read_from_cif(reader, node, "religion", &c.work_religion, BIG)
		needs_read_from_cif(reader, node, "social_urgent", &c.social_urgent, BIG)
	}
	needs_read_ints(reader, doc, "walking", {
		{"cost_road", &c.walk_cost_road, 0, BIG}, {"cost_off_road", &c.walk_cost_off_road, 0, BIG}, {"cost_divisor", &c.walk_cost_divisor, 1, BIG},
		{"road_speed_num", &c.road_speed_num, 1, 100}, {"road_speed_den", &c.road_speed_den, 1, 100},
	})
	needs_read_ints(reader, doc, "wear", {
		{"house_item_life", &c.house_item_life, 0, 255}, {"house_wear", &c.house_wear, 0, 255}, {"gear_full", &c.gear_full, 0, 255},
		{"wooden_tool_wear", &c.wooden_tool_wear, 0, 255}, {"wooden_tool_removed_at", &c.wooden_tool_removed_at, 0, 255},
		{"iron_tool_wear", &c.iron_tool_wear, 0, 255}, {"iron_tool_removed_at", &c.iron_tool_removed_at, 0, 255},
		{"shoes_wear", &c.shoes_wear, 0, 255}, {"shoes_removed_at", &c.shoes_removed_at, 0, 255},
	})
	needs_read_ints(reader, doc, "pantry", {
		{"units_per_food", &c.pantry_units_per_food, 0, BIG}, {"crockery_multiplier", &c.crockery_multiplier, 1, BIG}, {"birth_pantry", &c.birth_pantry, 0, BIG},
	})
	needs_read_ints(reader, doc, "growth", {
		{"child_after_ticks", &c.child_after_ticks, 0, BIG}, {"adult_after_ticks", &c.adult_after_ticks, 0, BIG},
	})
	if node, found := yaml_get(doc, "housekeeping"); found {
		config_keys(reader, node, {"take_seconds", "put_seconds", "install_seconds", "retry_seconds"})
		config_float(reader, node, "take_seconds", &c.housework_take_seconds, 0, 3600)
		config_float(reader, node, "put_seconds", &c.housework_put_seconds, 0, 3600)
		config_float(reader, node, "install_seconds", &c.housework_install_seconds, 0, 3600)
		// Above 0, so a woman with nothing to do never retries every step.
		config_float(reader, node, "retry_seconds", &c.housework_retry_seconds, 0.001, 3600)
	}
	if node, found := yaml_get(doc, "family"); found {
		config_keys(reader, node, {"spouse_search_range", "spouse_freeze_seconds", "birth_wait_seconds", "eat_order_fail_seconds", "beer_offer_below"})
		config_float(reader, node, "spouse_freeze_seconds", &c.spouse_freeze_seconds, 0, 3600)
		config_float(reader, node, "birth_wait_seconds", &c.birth_wait_seconds, 0, 3600)
		config_float(reader, node, "eat_order_fail_seconds", &c.eat_order_fail_seconds, 0, 3600)
		config_int(reader, node, "spouse_search_range", &c.spouse_search_range, 0, 10000)
		config_int(reader, node, "beer_offer_below", &c.beer_offer_below, 0, BIG)
	}
	return config
}

// read_needs_config_file reads config/needs.yaml from disk, or keeps the
// built-in values when it is missing, and prints its warnings and one summary
// line.
read_needs_config_file :: proc(path := NEEDS_CONFIG_PATH) -> Needs_Config {
	reader := Config_Reader{file = path}
	defer destroy_config_reader(&reader)
	text, read_error := os.read_entire_file(path, context.allocator)
	defer delete(text)
	config := needs_default_config()
	source := "built-in values (no file)"
	if read_error == nil {
		config = load_needs_config(string(text), &reader)
		source = path
	}
	for warning in reader.warnings { fmt.eprintfln("NEEDS warning: %s", warning) }
	fmt.printfln("NEEDS config from %s: %d warnings; needs tick %.2f s, house wear %.2f s", source, len(reader.warnings), config.needs_period_seconds, config.house_period_seconds)
	return config
}
