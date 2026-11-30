package cultures

import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

// Every combat value, with the built-in defaults the code falls back to, and
// config/combat.yaml that overrides them (docs/COMBAT.md). The file mirrors the
// original's data: a unit is keyed by its creatures.cif `Name`, attack and
// defence are its `AttackDefense`, reach and guard radius its `AttackRange`,
// and the attack animation is its `AnimationX ... 2000` set, whose
// z_animation_descriptions entries give the frame list (`Bobs`), the direction
// blocks (`BobOffset`) and the impact frame (`Event <frame> 134/135/136`).
//
// `--export-combat-config <out.yaml>` writes this file from an installation
// (combat_export_config); the shipped file is that export plus the
// coordinator's timing choices below. A missing file or key keeps the built-in
// value, a bad value warns and keeps it, and the file is re-read when it
// changes on disk (viewer_combat.odin).

// The coordinator's timing choices for this slice: one attack frame per
// original tick (83 ms, 0x41b7b4) as everywhere else in the engine, and a hold
// after the last frame before the next swing. Swordsman: 11 frames = 0.913 s,
// the blow on frame 9 (event 134) at 0.747 s, cycle 0.913 + 0.33 = 1.243 s.
// [A: coordinator's choice; original swing period unknown] for all three.
ATTACK_FRAME_SECONDS :: 0.083
// Used only for a set without a blow Event; the sets' own Event lines are [D].
ATTACK_IMPACT_FRAME :: 9
ATTACK_RECOVER_SECONDS :: 0.33

COMBAT_CONFIG_PATH :: "config/combat.yaml"
COMBAT_MAX_FRAMES :: 64
COMBAT_MAX_IMPACTS :: 8
// Animation directions in the original's order (0x423eda): E SE SW W NW NE.
COMBAT_DIRECTION_SUFFIXES :: [6]string{"_E", "_SE", "_SW", "_W", "_NW", "_NE"}
// The Event codes that land a blow: 134 melee, 136 pike (same handler), 135
// launches an arrow (switch 0x4141c1).
COMBAT_EVENT_MELEE :: 134
COMBAT_EVENT_ARROW :: 135
COMBAT_EVENT_PIKE :: 136

Combat_Blow_Target :: enum u8 {
	// The cell the target stood on when the swing started (0x452ccc).
	Captured_Cell,
	// The target wherever he is, as long as he is within reach.
	Target,
}
COMBAT_BLOW_TARGET_NAMES :: []string{"captured_cell", "target"}

// The idle cycle's values read from the code (r_combat2/findings.md): a
// 72-tick wait (wait(6) -> 0x413f89(72)), relocation when rand & 3 == 0
// (0x4590f2), stance 1 (no interface changes it), and turns of TurnSpeed 64
// (one step per 256 / 64 = 4 ticks, the old pose held 3 ticks, 0x423c7b).
COMBAT_WAIT_TICKS :: 72
COMBAT_RELOCATE_ONE_IN :: 4
COMBAT_STANCE :: 1
COMBAT_TURN_SPEED :: 64
// The search limit of the free-cell walk (0x455067 is passed 0x3c), read as
// rings [A: whether 0x3c counts rings or cells is not settled].
COMBAT_FREE_CELL_RINGS :: 0x3c

// turn_ticks_for is one turn step's ticks for a TurnSpeed: the accumulator
// gains TurnSpeed a tick and steps at 256; the old pose holds one tick less.
turn_ticks_for :: proc(turn_speed: int) -> (per_step, hold: int) {
	speed := turn_speed > 0 ? turn_speed : COMBAT_TURN_SPEED
	per_step = max((COMBAT_TURN_PROGRESS + speed - 1) / speed, 1)
	return per_step, per_step - 1
}

// One attacking unit: a creature type of creatures.cif, or a hero that names
// one by `creature` and picks a mission's individual by `named`.
Combat_Unit :: struct {
	name:                         string,
	creature:                     string,
	// SetCreatureName <x> <y> <row>: the mission text row that names the
	// individual, -1 for every creature of the type; `mission` scopes it to one
	// map (its file stem, as c1_10), "" for any.
	named:                        int,
	mission:                      string,
	inherits:                     string,
	swing_seconds:                f64,
	pause_seconds:                f64,
	loops:                        bool,
	animation:                    string,
	frames:                       [COMBAT_MAX_FRAMES]int,
	frame_count:                  int,
	frames_from_animation:        bool,
	impact_frames:                [COMBAT_MAX_IMPACTS]int,
	impact_count:                 int,
	impact_from_event:            bool,
	direction_blocks:             [6]int,
	blocks_from_animation:        bool,
	block_sprites:                int,
	block_sprites_from_animation: bool,
	attack:                       int,
	defence:                      int,
	reach:                        int,
	guard_radius:                 int,
	attack_from_cif:              bool,
	defence_from_cif:             bool,
	reach_from_cif:               bool,
	guard_from_cif:               bool,
	max_life:                     int,
	regen_life:                   int,
	regen_seconds:                f64,
	ranged:                       bool,
	// The idle cycle: the wait's length in ticks, the relocation odds (1 in n,
	// 0 never), the stance (1 charges within the guard radius, 0 does not), and
	// the turn: ticks the old pose holds and ticks per 60-degree step.
	wait_ticks:                   int,
	relocate_one_in:              int,
	stance:                       int,
	turn_hold_ticks:              int,
	turn_ticks_per_step:          int,
}

Combat_Rules :: struct {
	// Life of creatures with no unit (civilians), 0..max (CreatureData+0x12a).
	max_life:                   int,
	damage_divisor:             int,
	missing_attack:             int,
	enemy_at_most:              int,
	attitude_self:              int,
	attitude_default:           int,
	attitude_local_vs_computer: int,
	attitude_drop_per_hit:      int,
	attitude_min:               int,
	attitude_max:               int,
	// The user's peace treaty: nobody is hostile to anybody for this many game
	// minutes from the mission's start (not in the original).
	peace_minutes:              int,
	// Instead, when above 0: the treaty lasts until some player has this many
	// living soldiers (the user's rule).
	peace_soldiers:             int,
	// A player is a friend from this attitude up (ChangeDiplomacy's 70); between
	// enemy_at_most and this he is neutral.
	friend_at_least:            int,
	target_children:          bool,
	target_babies:              bool,
	target_animals:             bool,
	target_own_side:            bool,
	target_non_hostile:         bool,
	// The user's rule: a soldier's own search finds only soldiers, and a blow
	// or arrow hits a civilian or a house only when that is what he was
	// ordered to attack (the original falls back to any hostile adult and hits
	// the first hostile house on the cells).
	spare_harmless:             bool,
	// The user's rule: neutral players' soldiers fight each other (their
	// civilians and houses are left alone, tower archers shoot only enemies),
	// and their hits keep the players neutral.
	neutral_soldiers:           bool,
	blow_lands_on:            Combat_Blow_Target,
	miss_out_of_reach:          bool,
	// The idle cycle runs (Waiting and Soldier_Guard); off, idle soldiers stand.
	idle_engage:                bool,
	// Ticks one task state takes: a success pop's selector runs this much
	// later, and the task it pushes as much again.
	state_ticks:                int,
	// How far the free-standing-cell search looks, in rings.
	free_cell_rings:            int,
	// The hungry message repeats at most this often (s).
	hungry_message_seconds:     f64,
	// Guard_House (task 47): ticks a stationed archer waits after a scan that
	// found nobody, 0x452dbb(4) = 12 x 4 + 4 (SPEC 3.7, 3.8; [P] Q4).
	garrison_wait_ticks:        int,
	follow:                     bool,
	give_up_seconds:            f64,
	repath_seconds:             f64,
	turn:                       bool,
	corpse_seconds:             f64,
	tick_seconds:               f64,
	flight_min_ticks:           int,
	flight_numerator:           int,
	flight_denominator:         int,
	flight_add_ticks:           int,
	// Buildings (SPEC 2.2, 4.4, 4.6; docs/research/combat/buildings.md): a
	// house's full condition is condition_per_good x the goods count of its
	// ConstructionSet; a hit does attack / house_damage_divisor; the fire stage
	// is min(fire_stages, (max - condition) x fire_scale / max).
	house_condition_per_good:   int,
	house_construction_goods:   [COMBAT_CONSTRUCTION_SETS]int,
	house_damage_divisor:       int,
	house_fire_stages:          int,
	house_fire_scale:           int,
	// The user's forced exit, not the original's: below this fraction of its
	// full condition everyone inside a house is put out alive and nobody may
	// enter it; 0 keeps the original (only destruction ejects).
	forced_exit_below:          f64,
}

// ConstructionSet 0..5 (the table at 0x4aa628, 12 bytes a set, a word count of
// goods first): 4, 5, 6, 7, 10 and 4 goods (0x40427b; SPEC 4.4).
COMBAT_CONSTRUCTION_SETS :: 6
COMBAT_CONSTRUCTION_GOODS :: [COMBAT_CONSTRUCTION_SETS]int{4, 5, 6, 7, 10, 4}

Combat_Config :: struct {
	rules:    Combat_Rules,
	units:    [dynamic]Combat_Unit,
	// The file's text and tree, which the units' strings slice.
	source:   string,
	document: Yaml_Node,
}

destroy_combat_config :: proc(config: ^Combat_Config) {
	delete(config.units)
	destroy_yaml(&config.document)
	delete(config.source)
	config^ = Combat_Config{}
}

// combat_default_rules holds every rule's built-in value; the comments in
// config/combat.yaml give the original's source of each. Guessed values, [A]
// in docs/TO_MEASURE.md: attitude_local_vs_computer (SPEC 1.3 [P]),
// repath_seconds, state_ticks (findings 1 infers the idle cycle's tick offsets
// from its transitions) and free_cell_rings (the unit of 0x3c).
combat_default_rules :: proc() -> Combat_Rules {
	return Combat_Rules{
		max_life = 200,
		damage_divisor = 100,
		missing_attack = 10,
		enemy_at_most = 30,
		attitude_self = 100,
		attitude_default = 50,
		attitude_local_vs_computer = 30,
		attitude_drop_per_hit = 100,
		attitude_min = 0,
		attitude_max = 100,
		peace_minutes = 30,
		friend_at_least = 70,
		spare_harmless = true,
		neutral_soldiers = true,
		blow_lands_on = .Captured_Cell,
		// The original's blow is purely positional (SPEC 2.3): no reach test.
		miss_out_of_reach = false,
		idle_engage = true,
		state_ticks = 1,
		free_cell_rings = COMBAT_FREE_CELL_RINGS,
		hungry_message_seconds = 3.0,
		garrison_wait_ticks = 52,
		follow = true,
		give_up_seconds = 0,
		repath_seconds = 3 * ATTACK_FRAME_SECONDS,
		turn = true,
		corpse_seconds = 0,
		tick_seconds = ATTACK_FRAME_SECONDS,
		flight_min_ticks = 3,
		flight_numerator = 2,
		flight_denominator = 3,
		flight_add_ticks = 1,
		house_condition_per_good = 100,
		house_construction_goods = COMBAT_CONSTRUCTION_GOODS,
		house_damage_divisor = 10,
		house_fire_stages = 5,
		house_fire_scale = 6,
		forced_exit_below = 0.10,
	}
}

@(private = "file")
default_unit :: proc(name, animation: string, frames: []int, impact, attack, defence, reach: int, blocks: [6]int, sprites: int, ranged := false, turn_speed := COMBAT_TURN_SPEED) -> Combat_Unit {
	per_step, hold := turn_ticks_for(turn_speed)
	unit := Combat_Unit{
		wait_ticks = COMBAT_WAIT_TICKS,
		relocate_one_in = COMBAT_RELOCATE_ONE_IN,
		stance = COMBAT_STANCE,
		turn_hold_ticks = hold,
		turn_ticks_per_step = per_step,
		name = name, creature = name, named = -1, animation = animation,
		swing_seconds = f64(len(frames)) * ATTACK_FRAME_SECONDS,
		pause_seconds = ATTACK_RECOVER_SECONDS,
		loops = true,
		direction_blocks = blocks,
		block_sprites = sprites,
		attack = attack, defence = defence, reach = reach, guard_radius = 12,
		max_life = 200,
		// [A] 0 until food is modelled; the original: +2 per 180 ticks when fed.
		regen_life = 0,
		regen_seconds = 180 * ATTACK_FRAME_SECONDS,
		ranged = ranged,
	}
	copy(unit.frames[:], frames)
	unit.frame_count = len(frames)
	unit.impact_frames[0] = impact
	unit.impact_count = 1
	return unit
}

// combat_default_config is the built-in config: every soldier type of
// creatures.cif (AttackDefense, AttackRange, AnimationX 2000) with its attack
// set's Bobs, BobOffsets and blow event, its walk type's TurnSpeed (64; the
// Eskimo archer walks as a civilian, BaseCharacter_Walk, 128), and the
// coordinator's timings.
combat_default_config :: proc(allocator := context.allocator) -> Combat_Config {
	config := Combat_Config{rules = combat_default_rules(), units = make([dynamic]Combat_Unit, allocator)}
	infantry := []int{8, 9, 10, 11, 12, 13, 14, 0, 2, 4, 6}
	pikeman := []int{9, 10, 11, 12, 13, 15, 0, 2, 4}
	archer := []int{12, 14, 16, 18, 19, 19, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 0, 0, 0, 1, 3, 5, 7, 9, 11}
	infantry_blocks := [6]int{5555, 5571, 5491, 5507, 5523, 5539}
	pikeman_blocks := [6]int{5750, 5767, 5682, 5699, 5716, 5733}
	archer_blocks := [6]int{6288, 6318, 6168, 6198, 6228, 6258}
	append(&config.units,
		default_unit("soldier_a", "BaseCharacter_attack_infantry", infantry, ATTACK_IMPACT_FRAME, 50, 50, 1, infantry_blocks, 16),
		default_unit("soldier_b", "BaseCharacter_attack_infantry", infantry, ATTACK_IMPACT_FRAME, 60, 55, 1, infantry_blocks, 16),
		default_unit("soldier_c", "BaseCharacter_attack_infantry", infantry, ATTACK_IMPACT_FRAME, 70, 60, 1, infantry_blocks, 16),
		default_unit("spearman_a", "BaseCharacter_attack_pikeman", pikeman, 2, 20, 30, 2, pikeman_blocks, 17),
		default_unit("spearman_b", "BaseCharacter_attack_pikeman", pikeman, 2, 25, 30, 2, pikeman_blocks, 17),
		default_unit("spearman_c", "BaseCharacter_attack_pikeman", pikeman, 2, 30, 30, 2, pikeman_blocks, 17),
		default_unit("archer_a", "BaseCharacter_Attack_Archer", archer, 8, 15, 20, 8, archer_blocks, 30, true),
		default_unit("archer_b", "BaseCharacter_Attack_Archer", archer, 8, 25, 20, 12, archer_blocks, 30, true),
		default_unit("archer_c", "BaseCharacter_Attack_Archer", archer, 8, 35, 20, 18, archer_blocks, 30, true),
	)
	indian_archer := make([dynamic]int, context.temp_allocator)
	for b in 12 ..= 19 { append(&indian_archer, b) }
	for _ in 0 ..< 6 { append(&indian_archer, 19) }
	for b in 20 ..= 29 { append(&indian_archer, b) }
	for _ in 0 ..< 6 { append(&indian_archer, 0) }
	for b in 1 ..= 11 { append(&indian_archer, b) }
	wrap_pike := make([dynamic]int, context.temp_allocator)
	for b in 9 ..= 16 { append(&wrap_pike, b) }
	for b in 0 ..= 8 { append(&wrap_pike, b) }
	wrap_infantry := make([dynamic]int, context.temp_allocator)
	for b in 9 ..= 15 { append(&wrap_infantry, b) }
	for b in 0 ..= 8 { append(&wrap_infantry, b) }
	snowball := make([dynamic]int, context.temp_allocator)
	for b in 0 ..= 38 { append(&snowball, b) }
	append(&config.units,
		default_unit("indian archer", "BaseCharacter_Attack_archer_indianer", indian_archer[:], 14, 20, 15, 12, {7661, 7691, 7541, 7571, 7601, 7631}, 30, true),
		default_unit("indian spearman", "BaseCharacter_attack_pikeman_indianer", wrap_pike[:], 2, 20, 20, 2, {7038, 7055, 6970, 6987, 7004, 7021}, 17),
		default_unit("indian soldier", "BaseCharacter_attack_infantry_indianer", wrap_infantry[:], 11, 60, 30, 1, {7307, 7323, 7243, 7259, 7275, 7291}, 16),
		default_unit("escimo spearman", "BaseCharacter_attack_pikeman_eskimo", wrap_pike[:], 2, 25, 30, 2, {6936, 6953, 6873, 6890, 6907, 6970}, 17),
		default_unit("escimo archer", "BaseCharacter_Attack_SnowBall_Eskimo", snowball[:], 23, 1, 20, 8, {8100, 8138, 7948, 7986, 8024, 8062}, 39, true, 128),
	)
	return config
}

combat_find_unit :: proc(config: ^Combat_Config, name: string) -> int {
	for &unit, i in config.units {
		if entry_name_equal(unit.name, name) { return i }
	}
	return -1
}

// combat_unit_for picks the unit of one creature: a unit naming this
// individual (SetCreatureName row, in this mission) first, then the unit keyed
// by his creature type's Name, then any other unit for that type. -1: he does
// not fight.
combat_unit_for :: proc(config: ^Combat_Config, creature: string, name_text: int, has_name: bool, mission: string) -> int {
	if has_name {
		for &unit, i in config.units {
			if unit.named < 0 || unit.named != name_text { continue }
			if unit.mission != "" && !entry_name_equal(unit.mission, mission) { continue }
			return i
		}
	}
	fallback := -1
	for &unit, i in config.units {
		if unit.named >= 0 || !entry_name_equal(unit.creature, creature) { continue }
		if entry_name_equal(unit.name, creature) { return i }
		if fallback < 0 { fallback = i }
	}
	return fallback
}

// Combat timing derived from a unit: the frames spread evenly over the swing.
combat_frame_seconds :: proc(unit: ^Combat_Unit, frame_count: int) -> f64 {
	return unit.swing_seconds / f64(max(frame_count, 1))
}

combat_cycle_seconds :: proc(unit: ^Combat_Unit) -> f64 {
	return unit.swing_seconds + unit.pause_seconds
}

// combat_unit_summary is the reload log's line for a unit.
combat_unit_summary :: proc(unit: ^Combat_Unit) -> string {
	impact := unit.impact_count > 0 ? f64(unit.impact_frames[0]) * combat_frame_seconds(unit, unit.frame_count) : 0
	return fmt.tprintf("%s: swing %.3f s, impact at %.3f s, pause %.2f s, cycle %.3f s", unit.name, unit.swing_seconds, impact, unit.pause_seconds, combat_cycle_seconds(unit))
}

COMBAT_UNIT_KEYS :: []string{
	"creature", "named", "mission", "inherits", "swing_seconds", "pause_seconds", "loops", "animation", "frames",
	"impact_frame", "direction_blocks", "block_sprites", "attack", "defence", "reach", "guard_radius", "max_life",
	"regen_life", "regen_seconds", "ranged", "wait_ticks", "relocate_one_in", "stance", "turn_hold_ticks",
	"turn_ticks_per_step",
}

// load_combat_config reads a combat file's text over the built-in defaults.
// It always returns a usable config; what it could not take is in the reader's
// warnings.
load_combat_config :: proc(text: string, reader: ^Config_Reader, allocator := context.allocator) -> Combat_Config {
	config := combat_default_config(allocator)
	config.source = strings.clone(text, allocator)
	root, error, line := parse_yaml(config.source, allocator)
	if error != .None {
		config_warn(reader, line, "%s; using the built-in combat values", yaml_error_text(error))
		return config
	}
	config.document = root
	doc := &config.document
	config_keys(reader, doc, {"damage", "life", "hostility", "targets", "blow", "engage", "chase", "facing", "death", "arrows", "buildings", "defaults", "units"})
	rules := &config.rules
	if node, found := yaml_get(doc, "damage"); found {
		config_keys(reader, node, {"divisor", "missing_attack"})
		config_int(reader, node, "divisor", &rules.damage_divisor, 1, 100000)
		config_int(reader, node, "missing_attack", &rules.missing_attack, 0, 255)
	}
	if node, found := yaml_get(doc, "life"); found {
		config_keys(reader, node, {"max"})
		config_int(reader, node, "max", &rules.max_life, 1, 100000)
	}
	if node, found := yaml_get(doc, "hostility"); found {
		config_keys(reader, node, {"enemy_at_most", "self", "default", "local_vs_computer", "drop_per_hit", "min", "max", "peace_minutes", "peace_soldiers", "friend_at_least"})
		config_int(reader, node, "friend_at_least", &rules.friend_at_least, -1000, 1000)
		config_int(reader, node, "peace_minutes", &rules.peace_minutes, 0, 100000)
		config_int(reader, node, "peace_soldiers", &rules.peace_soldiers, 0, 100000)
		config_int(reader, node, "enemy_at_most", &rules.enemy_at_most, -1000, 1000)
		config_int(reader, node, "self", &rules.attitude_self, -1000, 1000)
		config_int(reader, node, "default", &rules.attitude_default, -1000, 1000)
		config_int(reader, node, "local_vs_computer", &rules.attitude_local_vs_computer, -1000, 1000)
		config_int(reader, node, "drop_per_hit", &rules.attitude_drop_per_hit, -1000, 1000)
		config_int(reader, node, "min", &rules.attitude_min, -1000, 1000)
		config_int(reader, node, "max", &rules.attitude_max, -1000, 1000)
	}
	if node, found := yaml_get(doc, "targets"); found {
		config_keys(reader, node, {"children", "babies", "animals", "own_side", "non_hostile", "spare_harmless", "neutral_soldiers"})
		config_bool(reader, node, "spare_harmless", &rules.spare_harmless)
		config_bool(reader, node, "neutral_soldiers", &rules.neutral_soldiers)
		config_bool(reader, node, "children", &rules.target_children)
		config_bool(reader, node, "babies", &rules.target_babies)
		config_bool(reader, node, "animals", &rules.target_animals)
		config_bool(reader, node, "own_side", &rules.target_own_side)
		config_bool(reader, node, "non_hostile", &rules.target_non_hostile)
	}
	if node, found := yaml_get(doc, "blow"); found {
		config_keys(reader, node, {"lands_on", "miss_out_of_reach"})
		choice := int(rules.blow_lands_on)
		if config_choice(reader, node, "lands_on", &choice, COMBAT_BLOW_TARGET_NAMES) { rules.blow_lands_on = Combat_Blow_Target(choice) }
		config_bool(reader, node, "miss_out_of_reach", &rules.miss_out_of_reach)
	}
	if node, found := yaml_get(doc, "engage"); found {
		config_keys(reader, node, {"idle_engage", "state_ticks", "free_cell_rings", "hungry_message_seconds", "garrison_wait_ticks"})
		config_bool(reader, node, "idle_engage", &rules.idle_engage)
		config_int(reader, node, "state_ticks", &rules.state_ticks, 1, 1000)
		config_int(reader, node, "free_cell_rings", &rules.free_cell_rings, 1, 255)
		config_float(reader, node, "hungry_message_seconds", &rules.hungry_message_seconds, 0, 86400)
		config_int(reader, node, "garrison_wait_ticks", &rules.garrison_wait_ticks, 1, 100000)
	}
	if node, found := yaml_get(doc, "chase"); found {
		config_keys(reader, node, {"follow", "give_up_seconds", "repath_seconds"})
		config_bool(reader, node, "follow", &rules.follow)
		config_float(reader, node, "give_up_seconds", &rules.give_up_seconds, 0, 86400)
		config_float(reader, node, "repath_seconds", &rules.repath_seconds, 0, 3600)
	}
	if node, found := yaml_get(doc, "facing"); found {
		config_keys(reader, node, {"turn"})
		config_bool(reader, node, "turn", &rules.turn)
	}
	if node, found := yaml_get(doc, "death"); found {
		config_keys(reader, node, {"corpse_seconds"})
		config_float(reader, node, "corpse_seconds", &rules.corpse_seconds, 0, 86400)
	}
	if node, found := yaml_get(doc, "arrows"); found {
		config_keys(reader, node, {"tick_seconds", "flight_min_ticks", "flight_numerator", "flight_denominator", "flight_add_ticks"})
		config_float(reader, node, "tick_seconds", &rules.tick_seconds, 0.001, 10)
		config_int(reader, node, "flight_min_ticks", &rules.flight_min_ticks, 0, 10000)
		config_int(reader, node, "flight_numerator", &rules.flight_numerator, 0, 10000)
		config_int(reader, node, "flight_denominator", &rules.flight_denominator, 1, 10000)
		config_int(reader, node, "flight_add_ticks", &rules.flight_add_ticks, 0, 10000)
	}
	if node, found := yaml_get(doc, "buildings"); found {
		config_keys(reader, node, {"condition_per_good", "construction_goods", "damage_divisor", "fire_stages", "fire_scale", "forced_exit_below"})
		config_int(reader, node, "condition_per_good", &rules.house_condition_per_good, 1, 100000)
		count := 0
		config_int_list(reader, node, "construction_goods", rules.house_construction_goods[:], &count, 0, 10000, COMBAT_CONSTRUCTION_SETS)
		config_int(reader, node, "damage_divisor", &rules.house_damage_divisor, 1, 100000)
		config_int(reader, node, "fire_stages", &rules.house_fire_stages, 0, 5)
		config_int(reader, node, "fire_scale", &rules.house_fire_scale, 0, 1000)
		config_float(reader, node, "forced_exit_below", &rules.forced_exit_below, 0, 1)
	}
	defaults, has_defaults := yaml_get(doc, "defaults")
	if has_defaults { config_keys(reader, defaults, COMBAT_UNIT_KEYS) }
	units, has_units := yaml_get(doc, "units")
	if !has_units { return config }
	if units.kind != .Map { config_warn(reader, units.line, "`units` must be a map of unit blocks"); return config }
	// 0 not started, 1 resolving, 2 done; one entry per file unit.
	state := make([]u8, len(units.keys), context.temp_allocator)
	for _, i in units.keys { resolve_file_unit(&config, reader, units, defaults if has_defaults else nil, state, i) }
	return config
}

// resolve_file_unit builds one file unit: its parent (inherits), or the
// built-in unit of the same name, or a plain built-in unit; then the file's
// `defaults` block (not for an inheriting unit, whose parent took it); then its
// own keys. Cycles and unknown parents warn and fall back to the plain base.
@(private = "file")
resolve_file_unit :: proc(config: ^Combat_Config, reader: ^Config_Reader, units: ^Yaml_Node, defaults: ^Yaml_Node, state: []u8, index: int) -> int {
	name := units.keys[index]
	node := &units.children[index]
	if state[index] == 2 { return combat_find_unit(config, name) }
	if state[index] == 1 {
		config_warn(reader, node.line, "unit `%s` inherits from itself through a cycle; using the built-in values", name)
		return -1
	}
	state[index] = 1
	defer state[index] = 2
	if node.kind != .Map {
		config_warn(reader, node.line, "unit `%s` must be a block of keys", name)
		return combat_find_unit(config, name)
	}
	config_keys(reader, node, COMBAT_UNIT_KEYS)
	base: Combat_Unit
	builtin := combat_find_unit(config, name)
	inherited := false
	if parent_node, has_parent := config_scalar(reader, node, "inherits"); has_parent {
		parent := -1
		for key, j in units.keys {
			if key == parent_node.text { parent = resolve_file_unit(config, reader, units, defaults, state, j); break }
		}
		if parent < 0 { parent = combat_find_unit(config, parent_node.text) }
		if parent >= 0 {
			base = config.units[parent]
			inherited = true
		} else {
			config_warn(reader, parent_node.line, "unit `%s` inherits from unknown or cyclic unit `%s`", name, parent_node.text)
		}
	}
	if !inherited {
		if builtin >= 0 { base = config.units[builtin] } else { base = default_unit(name, "", {}, 0, 0, 0, 1, {}, 0) }
		if defaults != nil { apply_unit_keys(reader, &base, defaults) }
	}
	base.name = name
	base.creature = name if !inherited || builtin >= 0 else base.creature
	base.named = -1
	base.mission = ""
	base.inherits = ""
	apply_unit_keys(reader, &base, node)
	validate_unit(reader, &base, node.line)
	if builtin >= 0 {
		config.units[builtin] = base
		return builtin
	}
	append(&config.units, base)
	return len(config.units) - 1
}

// apply_unit_keys overwrites a unit's fields with the keys a block holds.
@(private = "file")
apply_unit_keys :: proc(reader: ^Config_Reader, unit: ^Combat_Unit, node: ^Yaml_Node) {
	config_string(reader, node, "creature", &unit.creature)
	config_int(reader, node, "named", &unit.named, -1, 1 << 30)
	config_string(reader, node, "mission", &unit.mission)
	config_string(reader, node, "inherits", &unit.inherits)
	config_float(reader, node, "swing_seconds", &unit.swing_seconds, 0.001, 3600)
	config_float(reader, node, "pause_seconds", &unit.pause_seconds, 0, 3600)
	config_bool(reader, node, "loops", &unit.loops)
	config_string(reader, node, "animation", &unit.animation)
	if config_is_word(node, "frames", "from_animation") {
		unit.frames_from_animation = true
	} else if config_int_list(reader, node, "frames", unit.frames[:], &unit.frame_count, 0, 1 << 20, 1) {
		unit.frames_from_animation = false
	}
	if config_is_word(node, "impact_frame", "from_event") {
		unit.impact_from_event = true
	} else if value, found := yaml_get(node, "impact_frame"); found && value.kind == .Scalar {
		if config_int(reader, node, "impact_frame", &unit.impact_frames[0], 0, COMBAT_MAX_FRAMES - 1) {
			unit.impact_count = 1
			unit.impact_from_event = false
		}
	} else if config_int_list(reader, node, "impact_frame", unit.impact_frames[:], &unit.impact_count, 0, COMBAT_MAX_FRAMES - 1, 1) {
		unit.impact_from_event = false
	}
	if config_is_word(node, "direction_blocks", "from_animation") {
		unit.blocks_from_animation = true
	} else {
		count := 0
		if config_int_list(reader, node, "direction_blocks", unit.direction_blocks[:], &count, 0, 1 << 20, 6) { unit.blocks_from_animation = false }
	}
	if config_is_word(node, "block_sprites", "from_animation") {
		unit.block_sprites_from_animation = true
	} else if config_int(reader, node, "block_sprites", &unit.block_sprites, 1, 1 << 20) {
		unit.block_sprites_from_animation = false
	}
	read_from_cif :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^int, from_cif: ^bool, low, high: int) {
		if config_is_word(node, key, "from_cif") { from_cif^ = true; return }
		if config_int(reader, node, key, field, low, high) { from_cif^ = false }
	}
	read_from_cif(reader, node, "attack", &unit.attack, &unit.attack_from_cif, 0, 255)
	read_from_cif(reader, node, "defence", &unit.defence, &unit.defence_from_cif, 0, 100)
	read_from_cif(reader, node, "reach", &unit.reach, &unit.reach_from_cif, 1, 255)
	read_from_cif(reader, node, "guard_radius", &unit.guard_radius, &unit.guard_from_cif, 0, 255)
	config_int(reader, node, "max_life", &unit.max_life, 1, 100000)
	config_int(reader, node, "regen_life", &unit.regen_life, 0, 100000)
	config_float(reader, node, "regen_seconds", &unit.regen_seconds, 0.001, 86400)
	config_bool(reader, node, "ranged", &unit.ranged)
	config_int(reader, node, "wait_ticks", &unit.wait_ticks, 1, 100000)
	config_int(reader, node, "relocate_one_in", &unit.relocate_one_in, 0, 1 << 20)
	config_int(reader, node, "stance", &unit.stance, 0, 1)
	config_int(reader, node, "turn_hold_ticks", &unit.turn_hold_ticks, 0, 1000)
	config_int(reader, node, "turn_ticks_per_step", &unit.turn_ticks_per_step, 1, 1000)
}

// validate_unit checks what one block's values say about each other: frames
// inside a direction block, impacts inside the frame list. A bad list warns and
// falls back to the animation's own (Bobs, Event).
@(private = "file")
validate_unit :: proc(reader: ^Config_Reader, unit: ^Combat_Unit, line: int) {
	if !unit.frames_from_animation {
		if unit.frame_count == 0 {
			config_warn(reader, line, "unit `%s` has no frames; using the animation's own Bobs", unit.name)
			unit.frames_from_animation = true
		} else if !unit.block_sprites_from_animation {
			for frame in unit.frames[:unit.frame_count] {
				if frame >= unit.block_sprites {
					config_warn(reader, line, "unit `%s` frame %d is outside its %d-sprite direction block; using the animation's own Bobs", unit.name, frame, unit.block_sprites)
					unit.frames_from_animation = true
					break
				}
			}
		}
	}
	if !unit.impact_from_event && !unit.frames_from_animation {
		for impact in unit.impact_frames[:unit.impact_count] {
			if impact >= unit.frame_count {
				config_warn(reader, line, "unit `%s` impact_frame %d is outside its %d frames; using the animation's Event", unit.name, impact, unit.frame_count)
				unit.impact_from_event = true
				break
			}
		}
	}
}

// Combat_Attack is a unit's attack resolved against the animation data: what a
// swing draws in each direction and when its blows land.
Combat_Attack :: struct {
	ok:             bool,
	animations:     [6]int,
	blocks:         [6]int,
	frames:         [COMBAT_MAX_FRAMES]int,
	frame_count:    int,
	impacts:        [COMBAT_MAX_IMPACTS]int,
	impact_count:   int,
	swing_seconds:  f64,
	pause_seconds:  f64,
	frame_seconds:  f64,
}

// combat_animation_index finds a named animation, case-insensitively as the
// original does (creatures.cif writes `attack_infantry`, the animation file
// `Attack_Infantry`).
combat_animation_index :: proc(animations: ^Animation_Set, name: string) -> int {
	for &animation, i in animations.animations {
		if len(animation.bobs) > 0 && entry_name_equal(animation.name, name) { return i }
	}
	return -1
}

// combat_blow_event is the first Event that lands a blow (134, 135, 136).
combat_blow_event :: proc(animation: ^Animation) -> (frame: int, ok: bool) {
	for event in animation.events {
		if event.value == COMBAT_EVENT_MELEE || event.value == COMBAT_EVENT_PIKE || event.value == COMBAT_EVENT_ARROW { return event.frame, true }
	}
	return 0, false
}

// combat_resolve_waits reads a walk type's WaitAnimation sets from the
// animation data: their frames, Speed, Mode, StartDirection, EndDirection and
// Event 140 frames. A set the animation data lacks is skipped.
combat_resolve_waits :: proc(walk: ^Walk_Type, animations: ^Animation_Set) -> Combat_Waits {
	waits: Combat_Waits
	if walk == nil || animations == nil { return waits }
	for name in walk.wait_animations[:walk.wait_animation_count] {
		index := combat_animation_index(animations, name)
		if index < 0 { continue }
		animation := &animations.animations[index]
		wait := Combat_Wait{
			animation = index,
			frames = len(animation.bobs),
			ticks_per_frame = max(1, 12 / max(animation.speed, 1)),
			loops = animation.mode == ANIMATION_MODE_LOOP,
			start_direction = animation.has_start_direction ? combat_animation_direction(animation.start_direction) : -1,
			end_direction = animation.has_end_direction ? combat_animation_direction(animation.end_direction) : -1,
		}
		for event in animation.events {
			if event.value == COMBAT_EVENT_WAIT_CHECK && wait.check_count < COMBAT_MAX_WAIT_CHECKS {
				wait.checks[wait.check_count] = event.frame
				wait.check_count += 1
			}
		}
		waits.sets[waits.count] = wait
		waits.count += 1
	}
	return waits
}

// combat_block_sprites is a set's direction block size: the smallest gap
// between its six BobOffsets, widened to its highest Bob (the snowball's blocks
// overlap by one).
combat_block_sprites :: proc(animations: ^Animation_Set, indexes: [6]int) -> int {
	offsets: [6]int
	highest := 0
	for index, d in indexes {
		entry := &animations.animations[index]
		offsets[d] = entry.bob_offset
		for bob in entry.bobs { highest = max(highest, bob + 1) }
	}
	gap := max(int)
	for a in offsets {
		for b in offsets {
			if b > a { gap = min(gap, b - a) }
		}
	}
	if gap == max(int) { gap = highest }
	return max(gap, highest)
}

// resolve_combat_attack binds a unit to its six animations. The unit's frame
// list, impact frames and blocks are used when valid against the data;
// otherwise the animation's own Bobs, Event and BobOffsets, with a warning.
resolve_combat_attack :: proc(unit: ^Combat_Unit, animations: ^Animation_Set, reader: ^Config_Reader) -> Combat_Attack {
	attack: Combat_Attack
	suffixes := COMBAT_DIRECTION_SUFFIXES
	for suffix, d in suffixes {
		attack.animations[d] = combat_animation_index(animations, fmt.tprintf("%s%s", unit.animation, suffix))
		if attack.animations[d] < 0 {
			config_warn(reader, 0, "unit `%s`: no animation %s%s", unit.name, unit.animation, suffix)
			return attack
		}
	}
	east := &animations.animations[attack.animations[0]]
	sprites := unit.block_sprites
	if unit.block_sprites_from_animation { sprites = combat_block_sprites(animations, attack.animations) }
	for d in 0 ..< 6 {
		attack.blocks[d] = unit.blocks_from_animation ? animations.animations[attack.animations[d]].bob_offset : unit.direction_blocks[d]
	}
	use_own := !unit.frames_from_animation
	if use_own {
		for frame in unit.frames[:unit.frame_count] {
			if frame >= sprites {
				config_warn(reader, 0, "unit `%s` frame %d is outside the %d-sprite direction block; using %s's Bobs", unit.name, frame, sprites, east.name)
				use_own = false
				break
			}
		}
	}
	if use_own {
		attack.frames = unit.frames
		attack.frame_count = unit.frame_count
	} else {
		attack.frame_count = min(len(east.bobs), COMBAT_MAX_FRAMES)
		copy(attack.frames[:], east.bobs[:attack.frame_count])
	}
	use_impacts := !unit.impact_from_event && unit.impact_count > 0
	if use_impacts {
		for impact in unit.impact_frames[:unit.impact_count] {
			if impact >= attack.frame_count {
				config_warn(reader, 0, "unit `%s` impact_frame %d is outside its %d frames; using %s's Event", unit.name, impact, attack.frame_count, east.name)
				use_impacts = false
				break
			}
		}
	}
	if use_impacts {
		attack.impacts = unit.impact_frames
		attack.impact_count = unit.impact_count
	} else if frame, found := combat_blow_event(east); found && frame < attack.frame_count {
		attack.impacts[0] = frame
		attack.impact_count = 1
	} else {
		attack.impacts[0] = min(ATTACK_IMPACT_FRAME, attack.frame_count - 1)
		attack.impact_count = 1
	}
	// Blows in frame order, so a swing lands them in turn.
	for i in 1 ..< attack.impact_count {
		for j := i; j > 0 && attack.impacts[j] < attack.impacts[j - 1]; j -= 1 {
			attack.impacts[j], attack.impacts[j - 1] = attack.impacts[j - 1], attack.impacts[j]
		}
	}
	attack.swing_seconds = unit.swing_seconds
	attack.pause_seconds = unit.pause_seconds
	attack.frame_seconds = combat_frame_seconds(unit, attack.frame_count)
	attack.ok = true
	return attack
}

// combat_attack_frame is the frame a swing shows after `elapsed` seconds: frame
// f from f x frame_seconds, the last frame held after the swing ends.
combat_attack_frame :: proc(attack: ^Combat_Attack, elapsed: f64) -> int {
	if attack.frame_count <= 0 || attack.frame_seconds <= 0 { return 0 }
	return clamp(int(math.floor(elapsed / attack.frame_seconds + 1e-9)), 0, attack.frame_count - 1)
}

// combat_attack_bob is the absolute bob drawn: the direction block's start
// plus the frame list's sprite index (BobOffset + Bobs[f], 0x401ad4).
combat_attack_bob :: proc(attack: ^Combat_Attack, direction: int, elapsed: f64) -> (animation, bob: int) {
	d := clamp(direction, 0, 5)
	return attack.animations[d], attack.blocks[d] + attack.frames[combat_attack_frame(attack, elapsed)]
}

combat_impact_seconds :: proc(attack: ^Combat_Attack, impact: int) -> f64 {
	return f64(attack.impacts[impact]) * attack.frame_seconds
}

// Exporter -------------------------------------------------------------------

// combat_export_config builds the config an installation implies: one unit per
// creature type with AttackDefense or AttackRange and an AnimationX 2000 set,
// its values read from creatures.cif, z_animation_descriptions.cif and (for
// the turn) z_walkdata_descriptions.cif, and the coordinator's timings (swing = frames x ticks per frame x 0.083 s, ticks
// per frame = max(1, 12 / Speed), 0x413d74).
combat_export_config :: proc(creatures: ^Creature_Set, animations: ^Animation_Set, walks: ^Walk_Set = nil, allocator := context.allocator) -> (Combat_Config, int) {
	config := Combat_Config{rules = combat_default_rules(), units = make([dynamic]Combat_Unit, allocator)}
	skipped := 0
	for &creature in creatures.types {
		if !creature.has_attack_defense && !creature.has_attack_range { continue }
		slot, has_slot := creature_slot(creatures, &creature, 2000, false)
		if !has_slot || slot.count != 6 || !strings.has_suffix(slot.names[0], "_E") { skipped += 1; continue }
		base := slot.names[0][:len(slot.names[0]) - 2]
		indexes: [6]int
		suffixes := COMBAT_DIRECTION_SUFFIXES
		found := true
		for suffix, d in suffixes {
			indexes[d] = combat_animation_index(animations, fmt.tprintf("%s%s", base, suffix))
			if indexes[d] < 0 { found = false }
		}
		if !found { skipped += 1; continue }
		east := &animations.animations[indexes[0]]
		frames := min(len(east.bobs), COMBAT_MAX_FRAMES)
		impact, has_impact := combat_blow_event(east)
		blocks: [6]int
		for index, d in indexes { blocks[d] = animations.animations[index].bob_offset }
		unit := default_unit(creature.name, base, east.bobs[:frames], has_impact ? impact : ATTACK_IMPACT_FRAME, creature.attack, creature.defence, max(creature.attack_range, 1), blocks, combat_block_sprites(animations, indexes))
		unit.guard_radius = creature.guard_range
		unit.ranged = has_impact && impact >= 0 && combat_event_is_arrow(east)
		// Turns follow the creature's walk type's TurnSpeed.
		if walk, found := find_walk_type(walks, creature.walk_type); found && walk.turn_speed > 0 {
			unit.turn_ticks_per_step, unit.turn_hold_ticks = turn_ticks_for(walk.turn_speed)
		}
		ticks_per_frame := max(1, 12 / max(east.speed, 1))
		unit.swing_seconds = f64(frames * ticks_per_frame) * ATTACK_FRAME_SECONDS
		append(&config.units, unit)
	}
	return config, skipped
}

@(private = "file")
combat_event_is_arrow :: proc(animation: ^Animation) -> bool {
	for event in animation.events {
		if event.value == COMBAT_EVENT_ARROW { return true }
	}
	return false
}

// export_combat_config reads the installation's creature and animation tables
// and writes the combat file they imply to `path`, and only there.
export_combat_config :: proc(installation: ^Installation, path: string) -> bool {
	visuals, visuals_error := installation_archive(installation, "data_v.lib")
	if visuals_error != .None { fmt.eprintfln("EXPORT: data_v.lib unreadable (%v)", visuals_error); return false }
	defer destroy_archive(&visuals)
	creature_bytes, creature_found := archive_read(&visuals, MAP_CREATURES_PATH)
	animation_bytes, animation_found := archive_read(&visuals, MAP_ANIMATIONS_PATH)
	if !creature_found || !animation_found { fmt.eprintln("EXPORT: creature or animation table missing"); return false }
	creatures, creature_error := parse_creatures(creature_bytes)
	defer destroy_creature_set(&creatures)
	animations, animation_error := parse_animations(animation_bytes)
	defer destroy_animations(&animations)
	if creature_error != .None || animation_error != .None { fmt.eprintfln("EXPORT: tables rejected (%v, %v)", creature_error, animation_error); return false }
	walks: Walk_Set
	defer destroy_walk_set(&walks)
	if walk_bytes, walk_found := archive_read(&visuals, MAP_WALK_DATA_PATH); walk_found {
		parsed, walk_error := parse_walk_data(walk_bytes)
		if walk_error == .None { walks = parsed } else { fmt.eprintfln("EXPORT: walk table rejected (%v); turns keep TurnSpeed %d", walk_error, COMBAT_TURN_SPEED) }
	}
	config, skipped := combat_export_config(&creatures, &animations, &walks)
	defer destroy_combat_config(&config)
	text := combat_config_yaml(&config)
	defer delete(text)
	if error := os.write_entire_file(path, transmute([]u8)text); error != nil { fmt.eprintfln("EXPORT: cannot write %s (%v)", path, error); return false }
	fmt.printfln("EXPORT: %d combat units written to %s (%d skipped without a six-direction attack set)", len(config.units), path, skipped)
	return true
}

// combat_config_yaml writes a config as config/combat.yaml, every key
// commented with its meaning, unit and source.
combat_config_yaml :: proc(config: ^Combat_Config, allocator := context.allocator) -> string {
	b := strings.builder_make(allocator)
	r := &config.rules
	w :: proc(b: ^strings.Builder, format: string, args: ..any) { fmt.sbprintf(b, format, ..args); strings.write_byte(b, '\n') }
	w(&b, "# Combat values for traditions (docs/COMBAT.md). Our own data, not game data.")
	w(&b, "#")
	w(&b, "# Written by `traditions --game <Cultures> --export-combat-config <out.yaml>` from the")
	w(&b, "# installation's creatures.cif and z_animation_descriptions.cif, with the coordinator's")
	w(&b, "# timing choices (swing = frames x 0.083 s, pause 0.33 s). [A] marks a guessed value")
	w(&b, "# (docs/TO_MEASURE.md lists them); the rest is read from data or code. Edit freely: the game re-reads")
	w(&b, "# this file about once a second while it runs. A missing key keeps the built-in value; a")
	w(&b, "# bad value logs a warning and keeps it. Times are seconds at game speed x1; one original")
	w(&b, "# tick is 0.083 s (0x41b7b4). Spec references: r_combat/SPEC.md sections.")
	w(&b, "")
	w(&b, "damage:")
	w(&b, "  # damage = attack x (divisor - defence) / divisor, integer division, no randomness (SPEC 2.1, 0x45b2e2).")
	w(&b, "  divisor: %d", r.damage_divisor)
	w(&b, "  # Attack of a creature whose AttackDefense attack byte is 0 (0x412133 reads 0 as 10).")
	w(&b, "  missing_attack: %d", r.missing_attack)
	w(&b, "")
	w(&b, "life:")
	w(&b, "  # Life of creatures without a unit block (civilians): starts full, 0 = death (CreatureData+0x12a, 0x45a0f3).")
	w(&b, "  max: %d", r.max_life)
	w(&b, "")
	w(&b, "hostility:")
	w(&b, "  # A player is an enemy when the attacker's attitude toward him is at most this (0x41c0fa).")
	w(&b, "  enemy_at_most: %d", r.enemy_at_most)
	w(&b, "  # Starting attitudes before SetDiplomacy (0x41be60): toward oneself, between computer")
	w(&b, "  # players, and between the local player 0 and the others (kind 1 vs kind 2 players;")
	w(&b, "  # [A] which kind single-player computer players get is unresolved, SPEC 1.3).")
	w(&b, "  self: %d", r.attitude_self)
	w(&b, "  default: %d", r.attitude_default)
	w(&b, "  local_vs_computer: %d", r.attitude_local_vs_computer)
	w(&b, "  # Every hit lowers the victim's attitude toward the attacker by this, even at 0 damage (0x45bd38).")
	w(&b, "  drop_per_hit: %d", r.attitude_drop_per_hit)
	w(&b, "  # Attitudes are clamped to this range when a hit lowers them (0x41c1f9).")
	w(&b, "  min: %d", r.attitude_min)
	w(&b, "  max: %d", r.attitude_max)
	w(&b, "  # The peace treaty (the user's rule, not the original): for this many game minutes from the")
	w(&b, "  # mission's start nobody is hostile to anybody, so no soldier or tower attacks; 0 = none.")
	w(&b, "  peace_minutes: %d", r.peace_minutes)
	w(&b, "  # Instead, when above 0: the treaty lasts until some player first has this many living soldiers.")
	w(&b, "  peace_soldiers: %d", r.peace_soldiers)
	w(&b, "  # A player is a friend from this attitude up (ChangeDiplomacy's 70); between enemy_at_most and")
	w(&b, "  # this he is neutral.")
	w(&b, "  friend_at_least: %d", r.friend_at_least)
	w(&b, "")
	w(&b, "targets:")
	w(&b, "  # Who a blow or an attack order may hit. The original hits only adult humans of hostile")
	w(&b, "  # players (0x415b8c): all false. Critters (player 255) are never targets.")
	w(&b, "  children: %v", r.target_children)
	w(&b, "  babies: %v", r.target_babies)
	w(&b, "  animals: %v", r.target_animals)
	w(&b, "  own_side: %v", r.target_own_side)
	w(&b, "  non_hostile: %v", r.target_non_hostile)
	w(&b, "  # The user's rule, not the original: a soldier's own search finds only soldiers, and a blow or")
	w(&b, "  # arrow hits a civilian or a house only when he was ordered to attack it.")
	w(&b, "  spare_harmless: %v", r.spare_harmless)
	w(&b, "  # The user's rule: neutral players' soldiers fight each other; their civilians and houses are")
	w(&b, "  # left alone, tower archers shoot only enemies, and their hits keep the players neutral.")
	w(&b, "  neutral_soldiers: %v", r.neutral_soldiers)
	w(&b, "")
	w(&b, "blow:")
	w(&b, "  # captured_cell: the blow lands on the cell the target stood on when the swing started")
	w(&b, "  # (0x452ccc) and its six neighbours in the order centre, E SE SW W NW NE (0x45b101): on")
	w(&b, "  # each, a hostile house first, then the first hostile adult; the first hit ends the blow.")
	w(&b, "  # An arrow tests the house only on the centre cell (0x43192e). target: the blow follows")
	w(&b, "  # the target and hits only him (not the original).")
	blow_names := COMBAT_BLOW_TARGET_NAMES
	w(&b, "  lands_on: %s", blow_names[int(r.blow_lands_on)])
	w(&b, "  # Also skip a creature no longer within the attacker's reach at the impact. The original")
	w(&b, "  # has no such test: a miss is purely positional (SPEC 2.3).")
	w(&b, "  miss_out_of_reach: %v", r.miss_out_of_reach)
	w(&b, "")
	w(&b, "engage:")
	w(&b, "  # The idle cycle of a soldier without a workplace (r_combat2 findings 1): Waiting spreads")
	w(&b, "  # him off a shared cell and waits wait_ticks with a wait animation whose Event 140 frames")
	w(&b, "  # look for an enemy within reach (0x45b614); then one Soldier_Guard pass (0x4590f2):")
	w(&b, "  # relocate (1 in relocate_one_in), strike an enemy in reach, or charge the nearest enemy")
	w(&b, "  # within guard_radius (stance 1), else Waiting again. After a strike Guard runs again with")
	w(&b, "  # no wait. A struck soldier answers through this cycle: the hit made his attacker an enemy.")
	w(&b, "  idle_engage: %v", r.idle_engage)
	w(&b, "  # Ticks one task state takes: a wait's end runs the selector 1 state later and Guard 1")
	w(&b, "  # more; a failed Guard starts the next wait 3 states later; a strike starts 1 state after")
	w(&b, "  # its face. [A] findings 1 infers these offsets (S+72 pop, S+73 selector, S+74 Guard).")
	w(&b, "  state_ticks: %d", r.state_ticks)
	w(&b, "  # How far the search for a free standing cell looks, in rings (0x455067 is passed 0x3c).")
	w(&b, "  # [A] whether 0x3c counts rings or cells is not settled.")
	w(&b, "  free_cell_rings: %d", r.free_cell_rings)
	w(&b, "  # The selector's hungry message (food below 2500, no beer) repeats at most this often (s).")
	w(&b, "  hungry_message_seconds: %.3f", r.hungry_message_seconds)
	w(&b, "  # An archer stationed in a defended house (Guard_House, SPEC 3.8) scans the house's")
	w(&b, "  # ExplorationRadius; finding nobody he waits this many ticks: 0x452dbb(4), 12 x 4 + 4.")
	w(&b, "  # [P] the off-by-one is not settled (SPEC 7 Q4).")
	w(&b, "  garrison_wait_ticks: %d", r.garrison_wait_ticks)
	w(&b, "")
	w(&b, "chase:")
	w(&b, "  # Follow a target that moves out of reach (Soldier_Attack_Creature follow mode, SPEC 3.4).")
	w(&b, "  follow: %v", r.follow)
	w(&b, "  # Give up a chase after this long (s); 0 = never, as the original.")
	w(&b, "  give_up_seconds: %.3f", r.give_up_seconds)
	w(&b, "  # Least time between two new paths toward a moving target (s). [A] engine detail.")
	w(&b, "  repath_seconds: %.3f", r.repath_seconds)
	w(&b, "")
	w(&b, "facing:")
	w(&b, "  # Turn toward the target before a swing, and to a wait animation's StartDirection; the")
	w(&b, "  # ticks are the units' turn_hold_ticks and turn_ticks_per_step (0x423c7b).")
	w(&b, "  turn: %v", r.turn)
	w(&b, "")
	w(&b, "death:")
	w(&b, "  # Seconds the dead creature stays drawn before it is removed. The original removes it in")
	w(&b, "  # the same tick (0x411203) and places a skeleton, which is not drawn yet: 0.")
	w(&b, "  corpse_seconds: %.3f", r.corpse_seconds)
	w(&b, "")
	w(&b, "arrows:")
	w(&b, "  # Flight ticks = max(flight_min_ticks, floor(d x numerator / denominator) + flight_add_ticks),")
	w(&b, "  # d = hex distance at release (SPEC 4.1); one tick = tick_seconds. No arrow is drawn yet.")
	w(&b, "  tick_seconds: %.3f", r.tick_seconds)
	w(&b, "  flight_min_ticks: %d", r.flight_min_ticks)
	w(&b, "  flight_numerator: %d", r.flight_numerator)
	w(&b, "  flight_denominator: %d", r.flight_denominator)
	w(&b, "  flight_add_ticks: %d", r.flight_add_ticks)
	w(&b, "")
	w(&b, "buildings:")
	w(&b, "  # A house's full condition = condition_per_good x the goods count of its houses.cif")
	w(&b, "  # ConstructionSet 0..5 (0x40427b, the table at 0x4aa628; SPEC 4.4): tents 400, the tower")
	w(&b, "  # and warehouse 500, homes and workshops 600, barracks, temple and headquarters 1000.")
	w(&b, "  condition_per_good: %d", r.house_condition_per_good)
	w(&b, "  construction_goods: %s", combat_int_list(r.house_construction_goods[:]))
	w(&b, "  # A hit on a hostile house does attack / damage_divisor, attack 0 read as missing_attack")
	w(&b, "  # (0x45b134, 0x43198c; SPEC 2.2): swordsman 5/6/7, spearman 2/2/3, archer 1/2/3.")
	w(&b, "  damage_divisor: %d", r.house_damage_divisor)
	w(&b, "  # Fire overlays: stage = min(fire_stages, (max - condition) x fire_scale / max); stage n")
	w(&b, "  # draws the Overlay rows of flags 16 .. 16 << (n - 1) (0x41a5d6; SPEC 4.6). Cosmetic only.")
	w(&b, "  fire_stages: %d", r.house_fire_stages)
	w(&b, "  fire_scale: %d", r.house_fire_scale)
	w(&b, "  # NOT the original, a departure the user asked for: below this fraction of its full")
	w(&b, "  # condition everyone inside a house is put out alive, as on destruction, and nobody may")
	w(&b, "  # enter it while it stays below. 0 = the original (only destruction ejects).")
	w(&b, "  forced_exit_below: %.3f", r.forced_exit_below)
	w(&b, "")
	w(&b, "# Keys every unit block takes; a unit block's own keys win. A unit not in this file keeps")
	w(&b, "# its built-in values.")
	w(&b, "#   swing_seconds    the whole swing, first frame to last; frames spread evenly over it.")
	w(&b, "#                    [A: coordinator's choice, one frame per tick; original swing period unknown]")
	w(&b, "#   pause_seconds    hold on the last frame before the next swing.")
	w(&b, "#                    [A: coordinator's choice; original swing period unknown]")
	w(&b, "#   loops            keep swinging while the target stays (Soldier_Attack_Creature state 3).")
	w(&b, "#   animation        AnimationX 2000 set (creatures.cif), + _E _SE _SW _W _NW _NE.")
	w(&b, "#   frames           sprite indices within each direction block, in play order (the set's")
	w(&b, "#                    Bobs); or from_animation.")
	w(&b, "#   impact_frame     index into frames where the blow lands (Event 134/136, arrow 135); a")
	w(&b, "#                    list lands several blows per swing; or from_event.")
	w(&b, "#   direction_blocks first sprite of each direction E SE SW W NW NE (BobOffset); or from_animation.")
	w(&b, "#   block_sprites    sprites per direction block, the bound for frames; or from_animation.")
	w(&b, "#   attack, defence  AttackDefense (type+0x1c2, +0x1c3); or from_cif.")
	w(&b, "#   reach            AttackRange first value (type+0x1c4): attack radius in hex cells; or from_cif.")
	w(&b, "#   guard_radius     AttackRange second value (type+0x1c5): observation radius; or from_cif.")
	w(&b, "#   max_life         full life (the original: 200 for everyone).")
	w(&b, "#   regen_life       extra life gained every regen_seconds; keep 0: the needs own the")
	w(&b, "#                    original's +2 per 180 ticks when fed (SPEC 2.4, needs.odin).")
	w(&b, "#   ranged           shoots an arrow at the impact frame instead of striking.")
	w(&b, "#   wait_ticks       length of one idle wait in ticks (wait(6) -> 0x413f89(72)).")
	w(&b, "#   relocate_one_in  Soldier_Guard leaves a shared cell when rand %% n == 0 (rand & 3, 0x4590f2); 0 never.")
	w(&b, "#   stance           1: Soldier_Guard charges the nearest enemy within guard_radius; 0: it does")
	w(&b, "#                    not (no interface sets it; the original's soldiers are all 1).")
	w(&b, "#   turn_hold_ticks, turn_ticks_per_step  a turn holds the old pose this many ticks, then steps")
	w(&b, "#                    60 degrees every per-step ticks, each showing the new direction's walk frame 0:")
	w(&b, "#                    256 / TurnSpeed per step, one less held (TurnSpeed 64: 3 and 4, 0x423c7b).")
	w(&b, "#   inherits         take another unit's values, then override (heroes).")
	w(&b, "#   creature         the creatures.cif Name a unit applies to (default: its key).")
	w(&b, "#   named, mission   apply only to the individual SetCreatureName <x> <y> <row> names, in")
	w(&b, "#                    that map (file stem, e.g. c1_10).")
	w(&b, "defaults:")
	w(&b, "  loops: true")
	w(&b, "  regen_life: 0")
	w(&b, "  regen_seconds: %.3f", 180 * ATTACK_FRAME_SECONDS)
	w(&b, "  wait_ticks: %d", COMBAT_WAIT_TICKS)
	w(&b, "  relocate_one_in: %d", COMBAT_RELOCATE_ONE_IN)
	w(&b, "  stance: %d", COMBAT_STANCE)
	w(&b, "")
	w(&b, "units:")
	w(&b, "  # A hero: a named individual based on soldier_c, with more life, a faster swing and two")
	w(&b, "  # blows per swing. Uncomment and set `named` to his SetCreatureName row.")
	w(&b, "  # hero_example:")
	w(&b, "  #   inherits: soldier_c")
	w(&b, "  #   named: 20")
	w(&b, "  #   mission: c1_10")
	w(&b, "  #   swing_seconds: 0.700")
	w(&b, "  #   max_life: 400")
	w(&b, "  #   impact_frame: [5, 9]")
	for &unit in config.units {
		w(&b, "")
		key := unit.name
		if strings.index_byte(key, ' ') >= 0 { key = fmt.tprintf("\"%s\"", key) }
		w(&b, "  %s:", key)
		frames := unit.frame_count
		w(&b, "    swing_seconds: %.3f    # how long one swing takes: %d frames x %.3f s [A]", unit.swing_seconds, frames, unit.swing_seconds / f64(max(frames, 1)))
		w(&b, "    pause_seconds: %.3f    # rest after a swing before the next [A]", unit.pause_seconds)
		w(&b, "    animation: %s", unit.animation)
		w(&b, "    frames: %s    # Bobs", combat_int_list(unit.frames[:frames]))
		if unit.impact_count == 1 {
			w(&b, "    impact_frame: %d    # %s, at %.3f s", unit.impact_frames[0], unit.ranged ? "Event 135, the arrow leaves" : "Event 134/136, the blow lands", f64(unit.impact_frames[0]) * unit.swing_seconds / f64(max(frames, 1)))
		} else {
			w(&b, "    impact_frame: %s", combat_int_list(unit.impact_frames[:unit.impact_count]))
		}
		w(&b, "    direction_blocks: %s    # BobOffset E SE SW W NW NE", combat_int_list(unit.direction_blocks[:]))
		w(&b, "    block_sprites: %d", unit.block_sprites)
		w(&b, "    attack: %d    # AttackDefense", unit.attack)
		w(&b, "    defence: %d", unit.defence)
		w(&b, "    reach: %d    # AttackRange", unit.reach)
		w(&b, "    guard_radius: %d", unit.guard_radius)
		w(&b, "    max_life: %d", unit.max_life)
		w(&b, "    ranged: %v", unit.ranged)
		w(&b, "    turn_hold_ticks: %d    # TurnSpeed %d", unit.turn_hold_ticks, COMBAT_TURN_PROGRESS / max(unit.turn_ticks_per_step, 1))
		w(&b, "    turn_ticks_per_step: %d", unit.turn_ticks_per_step)
	}
	return strings.to_string(b)
}

@(private = "file")
combat_int_list :: proc(values: []int) -> string {
	b := strings.builder_make(context.temp_allocator)
	strings.write_byte(&b, '[')
	for value, i in values {
		if i > 0 { strings.write_string(&b, ", ") }
		strings.write_int(&b, value)
	}
	strings.write_byte(&b, ']')
	return strings.to_string(b)
}
