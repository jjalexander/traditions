package cultures

// The gameplay values of the animal trades, wells, growth and the idle notice
// (config/economy.yaml; docs/PRODUCTION.md). Every default is the original's
// value from research/production/animal_trades.md and wells_growth_planting.md
// ([V] at the address given), unless tagged [A].

Trades_Config :: struct {
	// houses: the 30 s house gate (0x419826, tick % 360): stores' demand decay,
	// the idle counter and the wells; the idle notice 0x16 fires when the
	// counter reaches idle_notice_gates (40, 20 min).
	house_gate_ticks:  int,
	idle_notice_gates: int,
	// wells: a well gives water while the most water over hex rings
	// 1..well_rings round it is at least well_water_needed (0x41c4df(cell, 4)
	// >= 10); whoever comes for it works well_draw_seconds there for a bucket
	// (the user's rule; the original fills the well by itself).
	well_water_needed:  int,
	well_rings:         int,
	well_draw_seconds:  f64,
	// growth: a sweep run every growth_every_ticks over width x height /
	// growth_cell_divisor cells (0x42397b, 0x4239a5).
	growth_every_ticks:  int,
	growth_cell_divisor: int,
	// animals: stand on one decision in animal_stand_one_in, (r & mask) + 1 units
	// of animal_stand_unit_ticks; wander up to animal_wander_steps steps within
	// animal_anchor_range of the anchor; a shorn sheep regrows on r %
	// sheep_regrow_one_in == 0 of a stand (0x411a08, 0x412f35, 0x411a1b).
	animal_stand_one_in:     int,
	animal_stand_units_mask: int,
	animal_stand_unit_ticks: int,
	animal_wander_steps:     int,
	animal_anchor_range:     int,
	sheep_regrow_one_in:     int,
	// Wild animal breeding (the user's rule, the original has none; all [A];
	// economy_animal_breeding.odin): a pass every animal_breed_ticks (0: off);
	// an animal of a land game species breeds with a same-species mate within
	// animal_breed_mate_range steps while fewer than animal_breed_density_cap of
	// its species stand within animal_breed_density_range steps and its species
	// has fewer than animal_breed_map_percent % of the mission's count alive.
	// A species with animal_breed_keep or fewer alive is no hunter's target.
	animal_breed_ticks:         int,
	animal_breed_keep:          int,
	animal_breed_mate_range:    int,
	animal_breed_density_range: int,
	animal_breed_density_cap:   int,
	animal_breed_map_percent:   int,
	// hunting: search radius JobWalkRange / hunt_search_divisor; the target is
	// stopped hunt_freeze_ticks; he strikes or throws below hex distance
	// hunt_throw_below, else walks again; hunt_retries per hunt; the spear flies
	// max(min, per_cell x d + add) ticks (0x43180b).
	hunt_search_divisor:         int,
	hunt_freeze_ticks:           int,
	hunt_throw_below:            int,
	hunt_retries:                int,
	spear_flight_min_ticks:      int,
	spear_flight_ticks_per_cell: int,
	spear_flight_add_ticks:      int,
	// rabbits: a pass every rabbit_respawn_ticks at up to rabbit_respawn_tents
	// hunter tents per player; the rabbit lands rabbit_respawn_near ..
	// rabbit_respawn_far steps north-west of the tent (0x41802a).
	rabbit_respawn_ticks: int,
	rabbit_respawn_tents: int,
	rabbit_respawn_near:  int,
	rabbit_respawn_far:   int,
	// fishing: radius JobWalkRange / fish_search_divisor, one of the first
	// fish_candidates shore cells (table 0x4b5730 kind 9).
	fish_search_divisor: int,
	fish_candidates:     int,
	// shepherd: radius JobWalkRange / shear_search_divisor, one of the first
	// shear_candidates sheep, stopped shear_freeze_ticks (kind 11, 0x4130ce).
	shear_search_divisor: int,
	shear_candidates:     int,
	shear_freeze_ticks:   int,
	// farming: the sow search's radius JobWalkRange / sow_search_divisor (kind 7).
	sow_search_divisor: int,
	// A farm's field for the woodcutters: the cells within farm_field_radius of
	// its door. A woodcutter fells a tree there, within his reach, before any
	// other (the user's rule; the original has none [A]).
	farm_field_radius: int,
	// A woodcutter fells a fruit tree (at any stage, resource_fruit_tree) only
	// within this many cell steps of the ground of one of his player's
	// buildings, sites included; the fruit trees farther out stand for the
	// fruit collectors, and so do those within it of a fruit farm that are not
	// within settlement_steps of another building (fruit_tree_spared). -1
	// turns it off (the user's rules; the original's woodcutter fells any tree
	// in his reach [I]).
	fruit_tree_steps: int,
	// The cells within this many cell steps of the ground of one of a
	// player's buildings (sites included, woodcutters' houses not), in parts
	// where they meet, are work
	// area of each of his woodcutters whose own walked area touches the part
	// (house_work_area). 0 turns it off (the user's rule; the original has none).
	settlement_steps: int,
	// Settlers (workers, carriers, builders, soldiers) walk this many times as
	// fast: a testing aid, 1 is the original's speed. Animals keep theirs.
	walk_speed_factor: f64,
	// Goods lying on the ground go first, slightly (the user's rule [A]): a
	// gatherer takes his good lying ready over one still to be worked (a log
	// before a standing tree), and a store carrier a ground good over a
	// house's goods, when it lies at most this many steps farther.
	ground_bonus_steps: int,
	// A store carrier collects first from a house whose output row has at
	// most this many goods of room left once the goods promised to carriers
	// are taken out, the fullest first, before nearer houses and goods on the
	// ground: a full row stops its house's work (the user's rule; the
	// original's carriers go nearest first [M 11.10.5.3.2]).
	near_full_room: int,
	// A master in a workshop making a good of ENOUGH_STOCK_GOODS (tools,
	// shoes, military goods) starts no work while his player's buildings hold
	// this many of it; 0 turns it off (the user's rule [A]; the original has
	// none: its stores destroy what passes their clamp).
	enough_stock: int,
}

trades_default_config :: proc() -> Trades_Config {
	return Trades_Config{
		house_gate_ticks = 360,
		idle_notice_gates = 40,
		well_water_needed = 10,
		well_rings = 3,
		well_draw_seconds = 10,
		growth_every_ticks = GROWTH_SWEEP_EVERY_TICKS,
		growth_cell_divisor = GROWTH_SWEEP_CELL_DIVISOR,
		animal_stand_one_in = 3,
		animal_stand_units_mask = 15,
		animal_stand_unit_ticks = 12,
		animal_wander_steps = 8,
		animal_anchor_range = 10,
		sheep_regrow_one_in = 12,
		animal_breed_ticks = 7200,
		animal_breed_keep = 2,
		animal_breed_mate_range = 12,
		animal_breed_density_range = 8,
		animal_breed_density_cap = 6,
		animal_breed_map_percent = 100,
		hunt_search_divisor = 1,
		hunt_freeze_ticks = 240,
		hunt_throw_below = 16,
		hunt_retries = 4,
		spear_flight_min_ticks = 3,
		spear_flight_ticks_per_cell = 2,
		spear_flight_add_ticks = 3,
		rabbit_respawn_ticks = 3600,
		// The original gives 3 tents a rabbit [V]; off here, as the user wants no
		// rabbits out of nowhere (docs/PRODUCTION.md).
		rabbit_respawn_tents = 0,
		rabbit_respawn_near = 5,
		rabbit_respawn_far = 8,
		fish_search_divisor = 3,
		fish_candidates = 2,
		shear_search_divisor = 1,
		shear_candidates = 2,
		shear_freeze_ticks = 240,
		sow_search_divisor = 1,
		farm_field_radius = 6,
		fruit_tree_steps = 10,
		settlement_steps = 5,
		walk_speed_factor = 1,
		ground_bonus_steps = 3,
		near_full_room = 1,
		enough_stock = 10,
	}
}

// house_gate_seconds is the house gate's period in seconds.
house_gate_seconds :: proc(config: ^Trades_Config) -> f64 {
	return original_ticks_to_seconds(f64(max(config.house_gate_ticks, 1)))
}

// load_trades_config reads the trade sections of config/economy.yaml.
load_trades_config :: proc(reader: ^Config_Reader, doc: ^Yaml_Node, config: ^Trades_Config) {
	BIG :: 1 << 20
	if node, found := yaml_get(doc, "houses"); found && node.kind == .Map {
		config_keys(reader, node, {"gate_ticks", "idle_notice_gates"})
		config_int(reader, node, "gate_ticks", &config.house_gate_ticks, 1, BIG)
		config_int(reader, node, "idle_notice_gates", &config.idle_notice_gates, 1, BIG)
	}
	if node, found := yaml_get(doc, "wells"); found && node.kind == .Map {
		config_keys(reader, node, {"water_needed", "rings", "draw_seconds"})
		config_int(reader, node, "water_needed", &config.well_water_needed, 0, 16)
		config_int(reader, node, "rings", &config.well_rings, 1, 16)
		config_float(reader, node, "draw_seconds", &config.well_draw_seconds, 0, 600)
	}
	if node, found := yaml_get(doc, "growth"); found && node.kind == .Map {
		config_keys(reader, node, {"every_ticks", "cell_divisor"})
		config_int(reader, node, "every_ticks", &config.growth_every_ticks, 1, BIG)
		config_int(reader, node, "cell_divisor", &config.growth_cell_divisor, 1, BIG)
	}
	if node, found := yaml_get(doc, "animals"); found && node.kind == .Map {
		config_keys(reader, node, {"stand_one_in", "stand_units_mask", "stand_unit_ticks", "wander_steps", "anchor_range", "sheep_regrow_one_in", "breed_ticks", "breed_keep", "breed_mate_range", "breed_density_range", "breed_density_cap", "breed_map_percent"})
		config_int(reader, node, "stand_one_in", &config.animal_stand_one_in, 1, BIG)
		config_int(reader, node, "stand_units_mask", &config.animal_stand_units_mask, 0, 0xffff)
		config_int(reader, node, "stand_unit_ticks", &config.animal_stand_unit_ticks, 1, BIG)
		config_int(reader, node, "wander_steps", &config.animal_wander_steps, 0, 64)
		config_int(reader, node, "anchor_range", &config.animal_anchor_range, 0, 255)
		config_int(reader, node, "sheep_regrow_one_in", &config.sheep_regrow_one_in, 1, BIG)
		config_int(reader, node, "breed_ticks", &config.animal_breed_ticks, 0, BIG)
		config_int(reader, node, "breed_keep", &config.animal_breed_keep, 0, 255)
		config_int(reader, node, "breed_mate_range", &config.animal_breed_mate_range, 1, 64)
		config_int(reader, node, "breed_density_range", &config.animal_breed_density_range, 0, 64)
		config_int(reader, node, "breed_density_cap", &config.animal_breed_density_cap, 1, 255)
		config_int(reader, node, "breed_map_percent", &config.animal_breed_map_percent, 0, 10000)
	}
	if node, found := yaml_get(doc, "hunting"); found && node.kind == .Map {
		config_keys(reader, node, {"search_divisor", "freeze_ticks", "throw_below", "retries", "spear_flight_min_ticks", "spear_flight_ticks_per_cell", "spear_flight_add_ticks", "rabbit_respawn_ticks", "rabbit_respawn_tents", "rabbit_respawn_near", "rabbit_respawn_far"})
		config_int(reader, node, "search_divisor", &config.hunt_search_divisor, 1, 255)
		config_int(reader, node, "freeze_ticks", &config.hunt_freeze_ticks, 0, BIG)
		config_int(reader, node, "throw_below", &config.hunt_throw_below, 0, 255)
		config_int(reader, node, "retries", &config.hunt_retries, 0, 255)
		config_int(reader, node, "spear_flight_min_ticks", &config.spear_flight_min_ticks, 0, BIG)
		config_int(reader, node, "spear_flight_ticks_per_cell", &config.spear_flight_ticks_per_cell, 0, BIG)
		config_int(reader, node, "spear_flight_add_ticks", &config.spear_flight_add_ticks, 0, BIG)
		config_int(reader, node, "rabbit_respawn_ticks", &config.rabbit_respawn_ticks, 0, BIG)
		config_int(reader, node, "rabbit_respawn_tents", &config.rabbit_respawn_tents, 0, 255)
		config_int(reader, node, "rabbit_respawn_near", &config.rabbit_respawn_near, 1, 64)
		config_int(reader, node, "rabbit_respawn_far", &config.rabbit_respawn_far, 1, 64)
		if config.rabbit_respawn_far < config.rabbit_respawn_near {
			config_warn(reader, node.line, "`rabbit_respawn_far` is below `rabbit_respawn_near`; using %d for both", config.rabbit_respawn_near)
			config.rabbit_respawn_far = config.rabbit_respawn_near
		}
	}
	if node, found := yaml_get(doc, "fishing"); found && node.kind == .Map {
		config_keys(reader, node, {"search_divisor", "candidates"})
		config_int(reader, node, "search_divisor", &config.fish_search_divisor, 1, 255)
		config_int(reader, node, "candidates", &config.fish_candidates, 1, 8)
	}
	if node, found := yaml_get(doc, "shepherd"); found && node.kind == .Map {
		config_keys(reader, node, {"search_divisor", "candidates", "freeze_ticks"})
		config_int(reader, node, "search_divisor", &config.shear_search_divisor, 1, 255)
		config_int(reader, node, "candidates", &config.shear_candidates, 1, 8)
		config_int(reader, node, "freeze_ticks", &config.shear_freeze_ticks, 0, BIG)
	}
	if node, found := yaml_get(doc, "farming"); found && node.kind == .Map {
		config_keys(reader, node, {"sow_search_divisor", "field_radius"})
		config_int(reader, node, "sow_search_divisor", &config.sow_search_divisor, 1, 255)
		config_int(reader, node, "field_radius", &config.farm_field_radius, 0, 64)
	}
	if node, found := yaml_get(doc, "woodcutters"); found && node.kind == .Map {
		config_keys(reader, node, {"fruit_tree_steps", "settlement_steps"})
		config_int(reader, node, "fruit_tree_steps", &config.fruit_tree_steps, -1, 255)
		config_int(reader, node, "settlement_steps", &config.settlement_steps, 0, 64)
	}
	if node, found := yaml_get(doc, "walking"); found && node.kind == .Map {
		config_keys(reader, node, {"speed_factor"})
		config_float(reader, node, "speed_factor", &config.walk_speed_factor, 0.25, 16)
	}
	if node, found := yaml_get(doc, "ground_goods"); found && node.kind == .Map {
		config_keys(reader, node, {"bonus_steps"})
		config_int(reader, node, "bonus_steps", &config.ground_bonus_steps, 0, 255)
	}
	if node, found := yaml_get(doc, "store_carriers"); found && node.kind == .Map {
		config_keys(reader, node, {"near_full_room"})
		config_int(reader, node, "near_full_room", &config.near_full_room, -1, 255)
	}
	if node, found := yaml_get(doc, "workshops"); found && node.kind == .Map {
		config_keys(reader, node, {"enough_stock"})
		config_int(reader, node, "enough_stock", &config.enough_stock, 0, BIG)
	}
}
