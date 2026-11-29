package cultures

// Settlers' needs, life and consumption: the pure rules (docs/NEEDS.md). The
// spec is r_needs/spec_needs.md; addresses are Cultures.exe VAs (GOG Build
// 227). Every number lives in Needs_Config (config/needs.yaml); the defaults
// below are the original's values, tagged [A] where they are a guess.
//
// - Food and sleep run 0..10000, conversation and religion 0..250 (0x45a241,
//   0x45a277, 0x45a1fb). Life is the one value Job_Settler.life that combat
//   also uses (person+0x12a, 0..200, setter 0x45a2ad).
// - The passive needs tick (0x45a3a7) fires every 180 original ticks =
//   14.94 s, the gear wear every 360 (0x45bc44) and the house wear every 720
//   (0x4198fe). The engine runs these as timers in seconds (Needs_Clocks),
//   keeping remainders, not as the original's tick counter.
// - Only hunger kills: life drains only while food <= 50 and otherwise
//   regenerates (0x45a3f4).
// - Costs fall on actions: every cell step (0x4122e6) and every work cycle
//   (0x45b872); characteristics lower only the work cost.

Social_Need :: enum u8 {
	// The person block's order (P+0x130, P+0x131).
	Conversation,
	Religion,
}

// Personal equipment, P+0x138 bits 1 2 4 8 (table 0x4b57e8).
Gear :: enum u8 {
	Wooden_Tool,
	Iron_Tool,
	Shoes,
	Beer,
}

// Characteristics (Characteristic, job_rules.odin), H+0x25..+0x28, 0..10 each
// (0x416ec5).
CHARACTERISTIC_MAX :: 10

// What a dwelling holds besides its pantry (house+0x6a..+0x6c, goods 18, 17,
// 25).
Home_Item :: enum u8 {
	Crockery,
	Furniture,
	Oil,
}
GOOD_FURNITURE :: 17
GOOD_CROCKERY :: 18
GOOD_OIL :: 25
// The food good, the pantry row of a dwelling (`Stock 0 2 N`).
GOOD_FOOD :: 2

// The job numbers growth moves a person through (0x45a662, 0x45a702).
JOB_CIVILIAN :: 0
JOB_WOMAN :: 1
JOB_BOY :: 2
JOB_GIRL :: 3
// MasterJob of the merchant (JOB_MERCHANT 72, 0x41264d) and the scout
// (JOB_SCOUT 73 or 30, 0x435c1d); the first two live in viewer_settler_gui.odin.
JOB_SCOUT_OTHER :: 30
// Creature animation slots of the need tasks [D creatures.cif]: eat
// (BaseCharacter_Work_DoEat), sleep outdoors (Work_Sleep), pray
// (Motivate_Religion), talk (social_speak).
SLOT_EAT :: 1000
SLOT_NAP :: 1001
SLOT_PRAY :: 1005
SLOT_SPEAK :: 1007
// creatures.cif WalkOn value 256: a directly controlled type, which drinks
// beer instead of eating by itself and sleeps outdoors (0x455147).
WALK_ON_CONTROLLED :: 256

Needs_Config :: struct {
	// Ranges (0x45a241, 0x45a1fb).
	need_max:                  int,
	social_max:                int,
	// Periods of the three clocks, seconds.
	needs_period_seconds:      f64,
	gear_period_seconds:       f64,
	house_period_seconds:      f64,
	// Passive tick R1.
	food_drain:                int,
	// Percent of every food loss (needs tick, walking, work) actually taken;
	// 100 is the original's (needs_lose_food); config/needs.yaml ships 50,
	// the user's halving.
	food_loss_percent:         int,
	sleep_drain:               int,
	social_drain:              int,
	life_regen:                int,
	starve_food_at_most:       int,
	starve_life_loss:          int,
	// Starting values (0x45a058).
	baby_food:                 int,
	baby_sleep:                int,
	food_start:                int,
	food_random:               int,
	sleep_start:               int,
	sleep_random:              int,
	social_start:              int,
	// Thresholds.
	eat_below:                 int,
	hungry_below:              int,
	sleep_below:               int,
	social_below:              int,
	home_meal_below:           int,
	// Gains.
	home_meal_food:            int,
	away_meal_food:            int,
	beer_food:                 int,
	beer_units:                int,
	home_sleep:                int,
	furniture_sleep:           int,
	outdoor_sleep:             int,
	outdoor_sleep_soldier:     int,
	outdoor_sleep_scout:       int,
	talk_gain:                 int,
	home_conversation:         int,
	home_religion:             int,
	prayer_events:             int,
	// Courtship (0x416c12, 0x416bca): affection per talk event, the value that
	// makes "wants to marry", the decay per needs tick.
	affection_per_event:       int,
	affection_marry_at:        int,
	affection_decay:           int,
	// A failed housekeeping outdoors talks with chance 1 in this (0x45a601).
	random_talk_one_in:        int,
	// The favourite acquaintance is sought within the talk reach / this
	// (table 0x4b5730, code 20).
	favourite_reach_divisor:   int,
	// Durations, seconds. nap_seconds and talk_seconds are used only for a
	// creature whose animation data lacks the slot (Needs_Animation has them).
	eat_seconds:               f64,
	nap_seconds:               f64,
	home_stay_seconds:         f64,
	talk_seconds:              f64,
	pray_seconds:              f64,
	// Waiting (task 1) after a failed errand: 72 ticks.
	wait_seconds:              f64,
	// How far a nap looks for a free spot (0x45312b), in rings of cells.
	nap_spot_rings:            int,
	// Step speed onto a road cell: WalkSpeed x num / den (0x4172f1).
	road_speed_num:            int,
	road_speed_den:            int,
	// Work cost per cycle: -1 reads the job level's jobdescription.cif value
	// (Energy, Condition, Motivate), a number overrides it for every level.
	work_food:                 int,
	work_sleep:                int,
	work_conversation:         int,
	work_religion:             int,
	// The urgent social threshold: -1 the level's Motivate, else a number.
	social_urgent:             int,
	// Walking cost per cell step.
	walk_cost_road:            int,
	walk_cost_off_road:        int,
	walk_cost_divisor:         int,
	// Wear.
	house_item_life:           int,
	house_wear:                int,
	gear_full:                 int,
	wooden_tool_wear:          int,
	iron_tool_wear:            int,
	shoes_wear:                int,
	wooden_tool_removed_at:    int,
	iron_tool_removed_at:      int,
	shoes_removed_at:          int,
	// Pantry.
	pantry_units_per_food:     int,
	crockery_multiplier:       int,
	birth_pantry:              int,
	// Growth, in needs ticks of age (age > value).
	child_after_ticks:         int,
	adult_after_ticks:         int,
	// Housekeeping (needs_housekeeping.odin), seconds.
	housework_take_seconds:    f64,
	housework_put_seconds:     f64,
	housework_install_seconds: f64,
	housework_retry_seconds:   f64,
	// Families and the player's orders (family.odin, economy_orders.odin).
	// Look for spouse (task 26): the search radius in cell steps (0x4558d3
	// passes 0x32; the unit is [A]) and the target's Wait_for_time(50)
	// (0x459a86), seconds.
	spouse_search_range:       int,
	spouse_freeze_seconds:     f64,
	// Have_Sex_At_Home (task 46) state 2: both wait 50 (0x452dbb(0x32)) [A unit],
	// seconds.
	birth_wait_seconds:        f64,
	// Eat! that finds no food from the picked cell waits 10 before it fails
	// (task 31), seconds.
	eat_order_fail_seconds:    f64,
	// The barracks offers "Support with beer" (option 9) to a soldier without
	// the beer bit or with fewer units than this (0x4159c3) [V].
	beer_offer_below:          int,
}

// needs_default_config is the original's values (spec_needs.md section 2).
needs_default_config :: proc() -> Needs_Config {
	return Needs_Config{
		need_max = 10000,
		social_max = 250,
		needs_period_seconds = 180 * ORIGINAL_TICK_SECONDS,
		gear_period_seconds = 360 * ORIGINAL_TICK_SECONDS,
		house_period_seconds = 720 * ORIGINAL_TICK_SECONDS,
		food_drain = 10,
		food_loss_percent = 100,
		sleep_drain = 10,
		social_drain = 1,
		life_regen = 2,
		starve_food_at_most = 50,
		starve_life_loss = 5,
		baby_food = 1500,
		baby_sleep = 4000,
		food_start = 3000,
		food_random = 8000,
		sleep_start = 8000,
		sleep_random = 2000,
		social_start = 250,
		eat_below = 2500,
		hungry_below = 1000,
		sleep_below = 2500,
		social_below = 60,
		home_meal_below = 7000,
		home_meal_food = 5000,
		away_meal_food = 2000,
		beer_food = 400,
		// [A] the beer slot after kit-out: the tool setter's 200 (spec R5; probe P10).
		beer_units = 200,
		home_sleep = 5000,
		furniture_sleep = 5000,
		outdoor_sleep = 1000,
		outdoor_sleep_soldier = 10000,
		outdoor_sleep_scout = 5000,
		talk_gain = 20,
		home_conversation = 250,
		home_religion = 250,
		prayer_events = 3,
		affection_per_event = 300,
		affection_marry_at = 9000,
		affection_decay = 1,
		random_talk_one_in = 4,
		favourite_reach_divisor = 3,
		eat_seconds = 53 * ORIGINAL_TICK_SECONDS,
		nap_seconds = 325 * ORIGINAL_TICK_SECONDS,
		// [A] wait(10) inside the home read as 10 world ticks (0x452dbb; probe P3).
		home_stay_seconds = 10 * ORIGINAL_TICK_SECONDS,
		// social_speak: 247 frames at Speed 6 = 2 ticks a frame = 494 ticks [D, O].
		talk_seconds = 494 * ORIGINAL_TICK_SECONDS,
		pray_seconds = 309 * ORIGINAL_TICK_SECONDS,
		wait_seconds = 72 * ORIGINAL_TICK_SECONDS,
		// [A] the reach of the free-spot search (0x45312b's limit is not read);
		// combat's free-cell search uses the same 60 rings [A].
		nap_spot_rings = 60,
		road_speed_num = 6,
		road_speed_den = 4,
		work_food = -1,
		work_sleep = -1,
		work_conversation = -1,
		work_religion = -1,
		social_urgent = -1,
		// Half the original's 10 and 20 (0x41d3bf), by the user's design.
		walk_cost_road = 5,
		walk_cost_off_road = 10,
		walk_cost_divisor = 2,
		house_item_life = 40,
		house_wear = 1,
		gear_full = 200,
		wooden_tool_wear = 2,
		iron_tool_wear = 1,
		shoes_wear = 2,
		wooden_tool_removed_at = 1,
		iron_tool_removed_at = 0,
		shoes_removed_at = 1,
		pantry_units_per_food = 2,
		crockery_multiplier = 2,
		birth_pantry = 4,
		child_after_ticks = 18,
		adult_after_ticks = 42,
		housework_take_seconds = HOUSE_PICK_UP_TICKS * ORIGINAL_TICK_SECONDS,
		housework_put_seconds = HOUSE_PUT_DOWN_TICKS * ORIGINAL_TICK_SECONDS,
		// [A] installing an item at home taken as the measured put-down (probe P15).
		housework_install_seconds = HOUSE_PUT_DOWN_TICKS * ORIGINAL_TICK_SECONDS,
		// [A] the pause before she tries again when task 36 found nothing to do
		// (the original retries at the next decision; probe P6).
		housework_retry_seconds = 2.0,
		// [A] the radius 0x32 read as cell steps (left_out_mechanics.md Q11).
		spouse_search_range = 50,
		// Task 50 Wait_for_time(50) read as 50 world ticks, as task 1's wait [I].
		spouse_freeze_seconds = 50 * ORIGINAL_TICK_SECONDS,
		// [A] task 46's wait(50) read as 50 world ticks, as task 35's wait(10).
		birth_wait_seconds = 50 * ORIGINAL_TICK_SECONDS,
		// Task 31 with nothing found: wait 10 ticks, then the task fails (Q4).
		eat_order_fail_seconds = 10 * ORIGINAL_TICK_SECONDS,
		beer_offer_below = 100,
	}
}

// Settler_Needs is the needs part of the person block (P+0x126..+0x154).
// `tracked` is false for a settler built without needs (a zero value), whom
// the needs leave alone.
Settler_Needs :: struct {
	tracked:         bool,
	food:            int,
	// Hundredths of a food unit lost but not yet taken (needs_lose_food).
	food_loss_rest:  int,
	sleep:           int,
	social:          [Social_Need]int,
	// Needs ticks since creation, never reset (P+0x154).
	age:             int,
	gear:            bit_set[Gear; u8],
	// Durability of a tool or shoes, units of beer (P+0x13b..+0x13e).
	gear_slots:      [Gear]int,
	// The characteristics are the job system's (Settler_Jobs.characteristics,
	// raised with bonus points); the procs that use them take them as a value.
	// The full life regeneration stops at (combat's max_life for his unit);
	// 0 reads as SETTLER_FULL_LIFE.
	life_max:        int,
	// Food fell below the hungry line and the notice went out (message 0).
	hungry_noted:    bool,
	// A stationed archer left his house hungry and message 0x12 went out;
	// cleared when food is back at the eat line.
	guard_noted:     bool,
	// The equipment shopping cycle (P+0x13a): rand % 6 at creation, +1 each
	// time a man reaches the equipment step (0x45acd1).
	shopping:        int,
	// Courtship (human record H+0x20 and its 4 acquaintance slots, 0x416c12):
	// slot 0 holds the chosen one once wants_to_marry is set.
	acquaintances:   [ACQUAINTANCE_SLOTS]Acquaintance,
	wants_to_marry:  bool,
	// The "wants to marry" notice went out (the engine shows it once [A]).
	marry_noted:     bool,
}

ACQUAINTANCE_SLOTS :: 4

Acquaintance :: struct {
	used:      bool,
	settler:   int,
	affection: int,
}

// Needs_Profile is what the creature type and job level say about a person.
Needs_Profile :: struct {
	// MasterType bits (CT+0x18e).
	flags:      int,
	level:      Job_Level,
	has_level:  bool,
	// WalkOn 256 (CT+0x164 bit 0x100): soldiers, scouts, foreign warriors.
	controlled: bool,
	merchant:   bool,
	scout:      bool,
	// The type's Equipment mask (CT+0x18c): 1 wooden tool, 2 iron tool, 4 shoes.
	equipment:  int,
}

// needs_gear_allowed: the Equipment mask lets him fetch the item; shoes are
// always allowed (0x45acd1).
needs_gear_allowed :: proc(p: Needs_Profile, gear: Gear) -> bool {
	switch gear {
	case .Wooden_Tool: return p.equipment & 1 != 0
	case .Iron_Tool: return p.equipment & 2 != 0
	case .Shoes: return true
	case .Beer:
	}
	return false
}

// needs_gear_good is the good an item is: wooden tool 12, iron tool 13, shoes
// 16 (0x45acd1); beer 26.
needs_gear_good :: proc(gear: Gear) -> int {
	switch gear {
	case .Wooden_Tool: return 12
	case .Iron_Tool: return 13
	case .Shoes: return 16
	case .Beer: return 26
	}
	return -1
}

profile_human :: proc(p: Needs_Profile) -> bool { return p.flags & MASTER_TYPE_HUMAN != 0 }
profile_male :: proc(p: Needs_Profile) -> bool { return p.flags & MASTER_TYPE_MALE != 0 }
profile_female :: proc(p: Needs_Profile) -> bool { return p.flags & MASTER_TYPE_FEMALE != 0 }
profile_child :: proc(p: Needs_Profile) -> bool { return p.flags & MASTER_TYPE_CHILD != 0 }
profile_baby :: proc(p: Needs_Profile) -> bool { return p.flags & MASTER_TYPE_BABY != 0 }
profile_soldier :: proc(p: Needs_Profile) -> bool { return p.flags & MASTER_TYPE_SOLDIER != 0 }

// social_motivate is the job level's Motivate weight for a need. The pairing
// is crosswise: conversation reads Motivate[1] (JD+5), religion Motivate[0]
// (JD+4) (0x45b845, 0x45a475).
social_motivate :: proc(p: Needs_Profile, need: Social_Need) -> int {
	if !p.has_level { return 0 }
	return need == .Conversation ? p.level.motivate[1] : p.level.motivate[0]
}

// social_threshold is the urgent line for a need: the Motivate weight, or the
// config's number when it overrides it.
social_threshold :: proc(config: ^Needs_Config, p: Needs_Profile, need: Social_Need) -> int {
	m := social_motivate(p, need)
	if config.social_urgent >= 0 && m > 0 { return config.social_urgent }
	return m
}

// needs_random is a small deterministic generator for the starting rolls.
needs_random :: proc(state: ^u32) -> u32 {
	x := state^
	if x == 0 { x = 0x9e3779b9 }
	x ~= x << 13
	x ~= x >> 17
	x ~= x << 5
	state^ = x
	return x
}

// needs_init gives a new person his starting needs (0x45a058): a baby 1500
// food and 4000 sleep, anyone else 3000 + rand%8000 and 8000 + rand%2000;
// conversation and religion full; the shopping cycle at rand % 6 (P+0x13a).
// The characteristics belong to the job system (needs_roll_characteristics).
needs_init :: proc(config: ^Needs_Config, p: Needs_Profile, seed: ^u32) -> Settler_Needs {
	n := Settler_Needs{tracked = true}
	if profile_baby(p) {
		n.food, n.sleep = config.baby_food, config.baby_sleep
	} else {
		n.food = config.food_start + (config.food_random > 0 ? int(needs_random(seed) % u32(config.food_random)) : 0)
		n.sleep = config.sleep_start + (config.sleep_random > 0 ? int(needs_random(seed) % u32(config.sleep_random)) : 0)
	}
	n.food = clamp(n.food, 0, config.need_max)
	n.sleep = clamp(n.sleep, 0, config.need_max)
	for &value in n.social { value = config.social_start }
	if seed != nil { n.shopping = int(needs_random(seed) % NEEDS_SHOPPING_CYCLE) }
	return n
}

// The equipment step's cycle (P+0x13a mod 6): even steps look at wooden tool,
// iron tool, shoes (0x45acd1).
NEEDS_SHOPPING_CYCLE :: 6
NEEDS_SHOPPING_ITEMS :: [3]Gear{.Wooden_Tool, .Iron_Tool, .Shoes}
// The six random characteristic points every new human record gets (0x416450:
// six times rand & 3, each +1 up to the cap 10, 0x416eaa) [V; O: every
// scripted player-0 settler of Bone Valley summed to 6].
NEEDS_CHARACTERISTIC_POINTS :: 6

// needs_roll_characteristics is 0x416450's roll for a new human, scripted or
// born.
needs_roll_characteristics :: proc(seed: ^u32) -> [Characteristic]int {
	c: [Characteristic]int
	for _ in 0 ..< NEEDS_CHARACTERISTIC_POINTS {
		which := Characteristic(needs_random(seed) & 3)
		if c[which] < CHARACTERISTIC_MAX { c[which] += 1 }
	}
	return c
}

needs_add_food :: proc(config: ^Needs_Config, n: ^Settler_Needs, amount: int) {
	n.food = clamp(n.food + amount, 0, config.need_max)
}

// needs_lose_food takes `amount` food scaled by food_loss_percent, carrying the
// fraction to the next loss so small costs (a road step's 5) scale exactly.
// Returns what was taken.
needs_lose_food :: proc(config: ^Needs_Config, n: ^Settler_Needs, amount: int) -> int {
	if amount <= 0 { return 0 }
	total := amount * max(config.food_loss_percent, 0) + n.food_loss_rest
	taken := total / 100
	n.food_loss_rest = total % 100
	needs_add_food(config, n, -taken)
	return taken
}

needs_add_sleep :: proc(config: ^Needs_Config, n: ^Settler_Needs, amount: int) {
	n.sleep = clamp(n.sleep + amount, 0, config.need_max)
}

needs_add_social :: proc(config: ^Needs_Config, n: ^Settler_Needs, need: Social_Need, amount: int) {
	n.social[need] = clamp(n.social[need] + amount, 0, config.social_max)
}

needs_life_max :: proc(n: ^Settler_Needs) -> int {
	return n.life_max > 0 ? n.life_max : SETTLER_FULL_LIFE
}

// needs_tick is one passive needs tick (0x45a3a7) on a person and his life.
// It returns true when the tick starved him to death.
needs_tick :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, life: ^int) -> (died: bool) {
	if !profile_baby(p) {
		needs_lose_food(config, n, config.food_drain)
		needs_add_sleep(config, n, -config.sleep_drain)
	}
	if profile_human(p) {
		if n.food > config.starve_food_at_most {
			// Regeneration never lowers a life above the full value (a hero's).
			if life^ < needs_life_max(n) { life^ = min(life^ + config.life_regen, needs_life_max(n)) }
		} else {
			// 5 x (life - 1), stopping at death (0x45c114).
			life^ = max(life^ - config.starve_life_loss, 0)
			if life^ == 0 { return true }
		}
		n.age += 1
	}
	if profile_child(p) || profile_baby(p) { return false }
	for need in Social_Need {
		// A man's need his level does not use is frozen (0x45a465).
		if profile_male(p) && social_motivate(p, need) == 0 { continue }
		needs_add_social(config, n, need, -config.social_drain)
	}
	return false
}

Growth :: enum u8 {
	None,
	To_Child,
	To_Adult,
}

// needs_growth: a baby older than 18 needs ticks becomes a child, a child
// older than 42 an adult (0x45a662, 0x45a702).
needs_growth :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile) -> Growth {
	if profile_baby(p) && n.age > config.child_after_ticks { return .To_Child }
	if profile_child(p) && n.age > config.adult_after_ticks { return .To_Adult }
	return .None
}

// growth_job is the job a person grows into: a boy or girl (2, 3), then a
// civilian or woman (0, 1); the sex comes from the type (0x45ae7e).
growth_job :: proc(growth: Growth, p: Needs_Profile) -> int {
	female := profile_female(p)
	switch growth {
	case .To_Child: return female ? JOB_GIRL : JOB_BOY
	case .To_Adult: return female ? JOB_WOMAN : JOB_CIVILIAN
	case .None:
	}
	return -1
}

// needs_walk_halved: a soldier, a merchant or a man with shoes pays half a
// step (0x45baab).
needs_walk_halved :: proc(n: ^Settler_Needs, p: Needs_Profile) -> bool {
	return profile_human(p) && (profile_soldier(p) || p.merchant || .Shoes in n.gear)
}

// needs_walk_cost charges one completed cell step (0x4122e6): 5 on a road,
// 10 off it (the user's halving of the original's 10 and 20, 0x41d3bf),
// halved for needs_walk_halved; food and sleep alike, food scaled by
// food_loss_percent.
needs_walk_cost :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, road: bool) -> int {
	cost := road ? config.walk_cost_road : config.walk_cost_off_road
	if needs_walk_halved(n, p) && config.walk_cost_divisor > 0 { cost /= config.walk_cost_divisor }
	needs_lose_food(config, n, cost)
	needs_add_sleep(config, n, -cost)
	return cost
}

// Needs_Work_Cost is what one work cycle took.
Needs_Work_Cost :: struct {
	food, sleep:  int,
	social:       [Social_Need]int,
}

// needs_work_cost charges one work cycle (0x45b872, task 3 state 2): each cost
// less its characteristic, at least 0. Conversation costs only at levels with
// Motivate[1], religion only with Motivate[0].
needs_work_cost :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, c: [Characteristic]int) -> Needs_Work_Cost {
	cost: Needs_Work_Cost
	if !p.has_level { return cost }
	pick :: proc(override, from_cif: int) -> int { return override >= 0 ? override : from_cif }
	cost.food = max(0, pick(config.work_food, p.level.energy) - c[.Strength])
	cost.sleep = max(0, pick(config.work_sleep, p.level.condition) - c[.Stamina])
	if p.level.motivate[1] > 0 { cost.social[.Conversation] = max(0, pick(config.work_conversation, p.level.motivate[1]) - c[.Rhetoric]) }
	if p.level.motivate[0] > 0 { cost.social[.Religion] = max(0, pick(config.work_religion, p.level.motivate[0]) - c[.Piety]) }
	needs_lose_food(config, n, cost.food)
	needs_add_sleep(config, n, -cost.sleep)
	for need in Social_Need { needs_add_social(config, n, need, -cost.social[need]) }
	return cost
}

// needs_eat is one unit eaten: +5000 from the home pantry (task 23, 0x45796e),
// +2000 at a store, producer or berry bush (0x457b6a, 0x45319e).
needs_eat :: proc(config: ^Needs_Config, n: ^Settler_Needs, at_home: bool) {
	needs_add_food(config, n, at_home ? config.home_meal_food : config.away_meal_food)
}

// needs_beer drinks provisions (0x45a950): n = min((10000 - food) / 400,
// units), food += 400 n. It returns the units drunk.
needs_beer :: proc(config: ^Needs_Config, n: ^Settler_Needs) -> int {
	if .Beer not_in n.gear || config.beer_food <= 0 { return 0 }
	units := min((config.need_max - n.food) / config.beer_food, n.gear_slots[.Beer])
	units = max(units, 0)
	needs_add_food(config, n, units * config.beer_food)
	n.gear_slots[.Beer] -= units
	return units
}

// needs_sleep_outdoors is one nap on the ground (task 24 state 4, 0x457a8f):
// +1000, a soldier +10000, a scout +5000.
needs_sleep_outdoors :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile) {
	amount := config.outdoor_sleep
	if profile_soldier(p) { amount = config.outdoor_sleep_soldier } else if p.scout { amount = config.outdoor_sleep_scout }
	needs_add_sleep(config, n, amount)
}

// Home_Visit is what a stay inside the home finds (task 35).
Home_Visit :: struct {
	furniture: bool,
	fire_lit:  bool,
	// He is married (0x4124b5: H+0xc != -1), wherever the spouse is.
	married:   bool,
}

// needs_home_visit is task 35 in the home (0x457e48): a meal if food < 7000
// and the pantry has a unit (0x457ea7), sleep +5000 and +5000 more with
// furniture, conversation full when he is married (0x4124b5), religion full
// when the home fire burns (0x457f42). It returns whether he ate; the caller
// takes the unit from the pantry. A home meal (task 23) is one unit and then
// this whole visit (0x457915).
needs_home_visit :: proc(config: ^Needs_Config, n: ^Settler_Needs, visit: Home_Visit, pantry_units: int) -> (ate: bool) {
	if n.food < config.home_meal_below && pantry_units > 0 {
		needs_eat(config, n, true)
		ate = true
	}
	needs_add_sleep(config, n, config.home_sleep)
	if visit.furniture { needs_add_sleep(config, n, config.furniture_sleep) }
	if visit.married { needs_add_social(config, n, .Conversation, config.home_conversation) }
	if visit.fire_lit { needs_add_social(config, n, .Religion, config.home_religion) }
	return
}

// needs_arrive_home: walking home (task 32) gives a married man full
// conversation on arrival (0x416732).
needs_arrive_home :: proc(config: ^Needs_Config, n: ^Settler_Needs, married: bool) {
	if married { needs_add_social(config, n, .Conversation, config.home_conversation) }
}

// needs_talk is one event 130 of the talk animation: +20 (0x45b441). A full
// talk fires every event-130 frame of the speaker's social_speak (7 for a
// woman, 10 for a man, 12 facing E [D]); the partner gets the same at each
// event unless he is a child or a baby (0x45b6b3).
needs_talk :: proc(config: ^Needs_Config, n: ^Settler_Needs) {
	needs_add_social(config, n, .Conversation, config.talk_gain)
}

// needs_talk_partner_gains: the partner of a talk event gains too unless he is
// a child or a baby (0x45b6b3).
needs_talk_partner_gains :: proc(p: Needs_Profile) -> bool {
	return profile_human(p) && !profile_child(p) && !profile_baby(p)
}

// needs_court is 0x416c12 at a talk event whose partner is of the other sex and
// unmarried: an unmarried talker who does not yet want to marry gains +300
// affection for a known acquaintance, or takes a free slot at 300 for a new
// one (all 4 full: nothing). At 9000 he wants to marry, the partner moves to
// slot 0 and message 5 goes out: it returns true then.
needs_court :: proc(config: ^Needs_Config, n: ^Settler_Needs, married: bool, partner: int) -> (wants_now: bool) {
	if married || n.wants_to_marry { return false }
	slot, free := -1, -1
	for a, i in n.acquaintances {
		if a.used && a.settler == partner { slot = i }
		if !a.used && free < 0 { free = i }
	}
	if slot >= 0 {
		n.acquaintances[slot].affection += config.affection_per_event
	} else if free >= 0 {
		n.acquaintances[free] = Acquaintance{used = true, settler = partner, affection = config.affection_per_event}
		slot = free
	} else {
		return false
	}
	if n.acquaintances[slot].affection < config.affection_marry_at { return false }
	n.wants_to_marry = true
	n.acquaintances[0], n.acquaintances[slot] = n.acquaintances[slot], n.acquaintances[0]
	return true
}

// needs_affection_tick is 0x416bca for an unmarried human at the needs tick:
// every acquaintance below 9000 loses 1, and is forgotten at 0.
needs_affection_tick :: proc(config: ^Needs_Config, n: ^Settler_Needs) {
	for &a in n.acquaintances {
		if !a.used || a.affection >= config.affection_marry_at { continue }
		a.affection -= config.affection_decay
		if a.affection <= 0 { a = {} }
	}
}

// needs_favourite is 0x416cca: the chosen one when he wants to marry, else the
// acquaintance with the highest affection; false for none.
needs_favourite :: proc(n: ^Settler_Needs) -> (settler: int, ok: bool) {
	if n.wants_to_marry && n.acquaintances[0].used { return n.acquaintances[0].settler, true }
	best := -1
	for a, i in n.acquaintances {
		if a.used && (best < 0 || a.affection > n.acquaintances[best].affection) { best = i }
	}
	if best < 0 { return -1, false }
	return n.acquaintances[best].settler, true
}

// needs_forget drops a settler from the acquaintances (he died, 0x411203); a
// "wants to marry" for him ends with him.
needs_forget :: proc(n: ^Settler_Needs, settler: int) {
	for &a, i in n.acquaintances {
		if !a.used || a.settler != settler { continue }
		if i == 0 && n.wants_to_marry { n.wants_to_marry = false; n.marry_noted = false }
		a = {}
	}
}

// needs_pray is one prayer: three events, each adding the site's
// MotivateReligion (temple and headquarters 50, graveyard 100; 0x45b578).
needs_pray :: proc(config: ^Needs_Config, n: ^Settler_Needs, site_value: int) {
	needs_add_social(config, n, .Religion, config.prayer_events * site_value)
}

// needs_social_met is 0x45b845: conversation and religion each at least their
// level's Motivate.
needs_social_met :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile) -> bool {
	for need in Social_Need {
		if n.social[need] < social_threshold(config, p, need) { return false }
	}
	return true
}

// needs_social_choice is 0x45b941: the first need below its Motivate, else the
// lowest-valued need with a Motivate, else conversation; he goes (task 29)
// when its value is below 60. `exclude` skips the need that just failed.
needs_social_choice :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, exclude: Maybe(Social_Need) = nil) -> (need: Social_Need, go: bool) {
	best := Social_Need.Conversation
	chosen, found := Social_Need.Conversation, false
	skip, has_skip := exclude.?
	for i in Social_Need {
		if has_skip && i == skip { continue }
		m, v := social_threshold(config, p, i), n.social[i]
		if m > v { chosen, found = i, true; break }
		if m > 0 && v < n.social[best] { best = i }
	}
	if !found { chosen = best }
	return chosen, n.social[chosen] < config.social_below
}

// Work_Gate is what conversation and religion allow a working man at a task
// boundary (spec section 0, R6).
Work_Gate :: enum u8 {
	// He works: a man between his Motivate and 60 works too; the below-60
	// check runs only after a failed errand (needs_failed_errand).
	Work,
	// Below his level's Motivate (20): he does not start work but goes to talk
	// or pray (0x45ac43).
	Blocked,
}

needs_work_gate :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile) -> (gate: Work_Gate, need: Social_Need) {
	need, _ = needs_social_choice(config, n, p)
	if !needs_social_met(config, n, p) { return .Blocked, need }
	return .Work, need
}

Need_Errand :: enum u8 {
	None,
	Eat,
	Sleep,
	Talk,
	Pray,
	// Task 36 (a woman's housework).
	Housekeep,
	// Task 20: fetch a tool or shoes.
	Equip,
	Work,
	// Task 1, Waiting.
	Idle,
	// Task 34, Search_Free_Position: out of a house onto a free cell.
	Step_Out,
	// The player's orders (economy_orders.odin): task 26 Search_Partner ("Look
	// for spouse"), task 46 Have_Sex_At_Home (the birth), task 51
	// Stay_in_barracks (a recruit), and task 50 Wait_for_time on the spouse a
	// searcher walks to.
	Search_Partner,
	Birth,
	Barracks,
	Frozen,
}

Need_Decision :: struct {
	errand:      Need_Errand,
	// Message 0, "hungry": an adult below 1000 (0x45aa2a, 0x412099), or a
	// controlled type still below 2500 after his beer.
	hungry:      bool,
	beer_drunk:  int,
	// The item an Equip errand fetches.
	gear:        Gear,
	// Message 5, "wants to marry", which a man re-sends at each decision.
	wants_marry: bool,
}

@(private = "file")
social_errand :: proc(need: Social_Need, go: bool) -> Need_Errand {
	if !go { return .Idle }
	return need == .Religion ? .Pray : .Talk
}

// needs_decide is the idle decision's needs part (0x45a4e4, spec section 3)
// for a person with an empty task stack, run after every successful errand,
// in the original's order. A controlled type drinks his beer here and falls
// through; he never gets a social check. A woman always keeps house (task 36,
// 0x45ab01: her Motivate is 0 0). A man below a Motivate goes to talk or pray
// and does not work; otherwise the equipment step (`offer`: the items his
// tribe has in stock and his Equipment mask allows, shoes always), then work,
// else the social check. Message 5 goes out for a man who wants to marry.
needs_decide :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, has_workplace: bool, offer: bit_set[Gear; u8] = {}) -> Need_Decision {
	d: Need_Decision
	adult := !profile_child(p) && !profile_baby(p)
	if n.food < config.eat_below {
		if p.controlled {
			d.beer_drunk = needs_beer(config, n)
			d.hungry = n.food < config.eat_below
		} else if !profile_baby(p) {
			d.errand = .Eat
			d.hungry = adult && n.food < config.hungry_below
			return d
		}
	}
	if profile_baby(p) { return d }
	if n.sleep < config.sleep_below { d.errand = .Sleep; return d }
	if profile_child(p) { return d }
	if p.controlled {
		d.errand = has_workplace ? .Work : .Idle
		return d
	}
	if profile_female(p) { d.errand = .Housekeep; return d }
	d.wants_marry = n.wants_to_marry
	if !needs_social_met(config, n, p) {
		d.errand = social_errand(needs_social_choice(config, n, p))
		return d
	}
	k := n.shopping % NEEDS_SHOPPING_CYCLE
	n.shopping = (n.shopping + 1) % 256
	if k % 2 == 0 {
		items := NEEDS_SHOPPING_ITEMS
		gear := items[k / 2]
		if gear not_in n.gear && gear in offer { d.errand, d.gear = .Equip, gear; return d }
	}
	if has_workplace { d.errand = .Work; return d }
	d.errand = social_errand(needs_social_choice(config, n, p))
	return d
}

// Failed_Action is what the failed-root-task handler does (0x45a52e).
Failed_Action :: struct {
	// Talk, Pray, Step_Out or Idle (Waiting).
	errand: Need_Errand,
	// Message 0 after a failed meal (not for a baby).
	hungry: bool,
}

// needs_failed_errand is the switch on the failed command P+0x100, which runs
// only when a root errand failed, in the same tick (0x45a50e..0x45a632):
// - work failed: inside a building step out (task 34), else the default;
// - sleep failed: Waiting;
// - eat failed: message 0 below 1000 (not a baby), then Waiting;
// - talk or pray failed: the social check without that need (whose default
//   index 0 still lets a level 2/3 man talk again), else Waiting;
// - housekeeping failed: inside step out; else the social check; else 1 in 4
//   (rand & 3 == 0) a talk whatever the conversation; else Waiting;
// - anything else: the social check (not for a soldier), else Waiting.
// `roll` stands for the original's rand().
needs_failed_errand :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, failed: Need_Errand, inside: bool, roll: u32) -> Failed_Action {
	a := Failed_Action{errand = .Idle}
	social :: proc(config: ^Needs_Config, n: ^Settler_Needs, p: Needs_Profile, exclude: Maybe(Social_Need) = nil) -> Need_Errand {
		return social_errand(needs_social_choice(config, n, p, exclude))
	}
	#partial switch failed {
	case .Sleep:
	case .Eat:
		a.hungry = !profile_baby(p) && n.food < config.hungry_below
	case .Talk:
		a.errand = social(config, n, p, Social_Need.Conversation)
	case .Pray:
		a.errand = social(config, n, p, Social_Need.Religion)
	case .Housekeep:
		if inside { a.errand = .Step_Out; break }
		a.errand = social(config, n, p)
		if a.errand == .Idle && config.random_talk_one_in > 0 && roll % u32(config.random_talk_one_in) == 0 { a.errand = .Talk }
	case .Work:
		if inside { a.errand = .Step_Out; break }
		fallthrough
	case:
		if !profile_soldier(p) { a.errand = social(config, n, p) }
	}
	return a
}

// needs_gear_pickup equips a tool, shoes or beer: a tool or shoes start at 200
// (0x45ba91), beer at config.beer_units.
needs_gear_pickup :: proc(config: ^Needs_Config, n: ^Settler_Needs, gear: Gear) {
	n.gear += {gear}
	n.gear_slots[gear] = gear == .Beer ? config.beer_units : config.gear_full
}

// needs_gear_tick is one personal wear tick (0x45bc44): wooden tools and shoes
// -2, removed at <= 1; iron tools -1, removed at 0; beer does not wear.
needs_gear_tick :: proc(config: ^Needs_Config, n: ^Settler_Needs) {
	wear :: proc(n: ^Settler_Needs, gear: Gear, amount, removed_at: int) {
		if gear not_in n.gear { return }
		n.gear_slots[gear] = max(n.gear_slots[gear] - amount, 0)
		if n.gear_slots[gear] <= removed_at {
			n.gear -= {gear}
			n.gear_slots[gear] = 0
		}
	}
	wear(n, .Wooden_Tool, config.wooden_tool_wear, config.wooden_tool_removed_at)
	wear(n, .Iron_Tool, config.iron_tool_wear, config.iron_tool_removed_at)
	wear(n, .Shoes, config.shoes_wear, config.shoes_removed_at)
}

// House_Comfort is a dwelling's crockery, furniture and oil wear bytes and its
// Sacred Fire (house+0x6a..+0x6c, +0x64 bit 2).
House_Comfort :: struct {
	items:    [Home_Item]int,
	fire_lit: bool,
}

// home_install puts an item in (0x41a551): its wear set to 40; oil also lights
// the fire.
home_install :: proc(config: ^Needs_Config, comfort: ^House_Comfort, item: Home_Item) {
	comfort.items[item] = config.house_item_life
	if item == .Oil { comfort.fire_lit = true }
}

// home_wear_tick is one house wear tick (0x4198fe): each item -1 down to 0;
// oil at 0 puts the fire out (0x41993a).
home_wear_tick :: proc(config: ^Needs_Config, comfort: ^House_Comfort) {
	for &value in comfort.items { value = max(value - config.house_wear, 0) }
	if comfort.items[.Oil] == 0 { comfort.fire_lit = false }
}

// home_item_for_good is the item a good installs, if any.
home_item_for_good :: proc(good: int) -> (Home_Item, bool) {
	switch good {
	case GOOD_CROCKERY: return .Crockery, true
	case GOOD_FURNITURE: return .Furniture, true
	case GOOD_OIL: return .Oil, true
	}
	return .Crockery, false
}

// pantry_units_for is what a woman's carried food becomes in the pantry
// (0x457d48): 2 units a food, 4 with crockery.
pantry_units_for :: proc(config: ^Needs_Config, comfort: ^House_Comfort, food: int) -> int {
	units := food * config.pantry_units_per_food
	if comfort.items[.Crockery] > 0 { units *= config.crockery_multiplier }
	return units
}

// needs_row_bonus is the window's bonus byte for a need row (0x45beec, R17).
// The conversation row reads stamina, as the original does (0x45bfd5); it is
// 100 for a married man with a home (0x4124b5: married, wherever the spouse).
needs_row_bonus :: proc(n: ^Settler_Needs, p: Needs_Profile, c: [Characteristic]int, row: int, has_home: bool, comfort: House_Comfort, married: bool) -> int {
	v := 0
	shoes := .Shoes in n.gear
	jd, ch := 0, 0
	switch row {
	case 0:
		v = (shoes ? 40 : 0) + (has_home ? 30 : 0) + (has_home && comfort.items[.Crockery] > 0 ? 30 : 0)
		jd, ch = p.level.energy, c[.Strength]
	case 1:
		v = (shoes ? 40 : 0) + (has_home ? 30 : 0) + (has_home && comfort.items[.Furniture] > 0 ? 30 : 0)
		jd, ch = p.level.condition, c[.Stamina]
	case 2:
		v = married && has_home ? 100 : 0
		jd, ch = social_motivate(p, .Conversation), c[.Stamina]
	case 3:
		v = has_home && comfort.fire_lit ? 100 : 0
		jd, ch = social_motivate(p, .Religion), c[.Piety]
	}
	if !p.has_level || jd <= 0 { return row >= 2 ? 100 : v }
	part := min(10 * ch, 100) if ch < jd else 100
	return (v + part) / 2
}

// Needs_Clocks are the three periodic gates as timers in seconds. They start
// empty, so each first fires one full period into the mission [A: whether the
// original's t % 180 also fires at tick 0 is not measured; probe P1].
Needs_Clocks :: struct {
	needs, gear, house: f64,
}

Needs_Ticks :: struct {
	needs, gear, house: int,
}

// needs_clocks_advance adds `seconds` and returns how many periods of each
// gate elapsed, keeping the remainders. A period <= 0 never fires.
needs_clocks_advance :: proc(clocks: ^Needs_Clocks, config: ^Needs_Config, seconds: f64) -> Needs_Ticks {
	ticks: Needs_Ticks
	advance :: proc(timer: ^f64, period, seconds: f64) -> int {
		if period <= 0 { return 0 }
		timer^ += seconds
		count := 0
		for timer^ >= period {
			timer^ -= period
			count += 1
		}
		return count
	}
	ticks.needs = advance(&clocks.needs, config.needs_period_seconds, seconds)
	ticks.gear = advance(&clocks.gear, config.gear_period_seconds, seconds)
	ticks.house = advance(&clocks.house, config.house_period_seconds, seconds)
	return ticks
}
