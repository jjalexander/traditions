package cultures

// Construction: the build menu, placing a building site, the site's progress,
// builders, completion, demolition and destruction refunds, and repair
// (research/production/construction.md; docs/PRODUCTION.md, Construction).
//
// - **Menu** (§2): the Viking list (tribe 0's AllowedHouses without
//   merchant_house and tailor_house; the original's fixed list at 0x4b3ec0 is
//   exactly those houses, its tree order is not kept [A]) filtered by the
//   player's tribe AllowedHouses, not ForbidHouse, unlocked (StartHouses,
//   AllowHouse, JobsAllowsHouse for every job a settler of his has held, the
//   HouseNeedsHouses closure) and State bit 4.
// - **Placement** (§3): the anchor on the terrain-point lattice; every
//   ExtendedArea cell buildable ground and in no BaseArea; every BaseArea cell
//   in no BaseArea or ExtendedArea and within BuildGroundDeltaHeight of the
//   anchor's height; a well needs water >= 10 on rings 1..3, or ground where
//   its site digs water holes to it (the user's rule in place of the
//   original's water orders, economy_digging.odin); an own creature
//   within 40 cells. The fog rule is left out: the engine has no fog. Human
//   and computer players get the same test (construction_check_place).
// - **Site** (§4, §5): a house with flag 4. Goods are used strictly in
//   ConstructionSet order; each one used adds BuildTime / n steps to the
//   budget (BuildTime rounded up to a multiple of n). Once every 12 ticks a
//   site with budget takes one step (HP += maxHP / BT), builders there or not.
//   The first step flattens the ExtendedArea and clears the BaseArea's
//   landscape. At steps == BT it completes (§7).
// - **Builders** (§6): jobs 55 and 11. An idle one without a workplace takes
//   the nearest site order (distance + steps done); a site holds up to 12. He
//   fetches one good per trip (the next good in set order unless the site's
//   other builders already carry or fetch it), deposits it and plays BuildHouse
//   (210 ticks), using the next good at the start. With nothing left to fetch
//   he leaves. Carriers never deliver to sites.
// - **Surplus** (§6.3, the research's recommendation): a delivery the site no
//   longer needs is dropped as a ground pile at the builder's cell. The
//   original destroys it. A deliberate deviation.
// - **Refunds** (§8): a site returns everything delivered and built in; a
//   finished house half of each good of its set, rounded up, plus its stock,
//   all as ground piles near the anchor. Demolition and destruction share it.
// - **Repair** (§10): a player's order sends a builder to a damaged finished
//   house: he loses his workplace, plays BuildHouse and adds 20 HP a cycle,
//   no goods, until the house is full.

CONSTRUCTION_SETS :: 6
// The table at 0x4aa628 has 12 bytes per set: a word count and 10 goods.
CONSTRUCTION_SET_GOODS :: 10
// The five material slots, in the order the site keeps them (0x419568):
// wood, stone, clay, pelt, grain.
CONSTRUCTION_SLOTS :: 5
CONSTRUCTION_SLOT_GOODS := [CONSTRUCTION_SLOTS]int{1, 0, 3, 4, 6}
JOB_BUILDER_TRAINEE :: 55
JOB_BUILDER_MASTER :: 11
// The Viking build list leaves these two out (0x4b3ec0).
CONSTRUCTION_MENU_LEFT_OUT := [2]string{"merchant_house", "tailor_house"}
// A buildable house type carries State bit 4 (type +0x48 & 4).
HOUSE_STATE_BUILDABLE :: 4
MAX_HOUSE_UNLOCK_DEPTH :: 8

Construction_Config :: struct {
	// The ConstructionSet goods in order (0x4aa628, combat/data.md §3.2).
	set_goods:  [CONSTRUCTION_SETS][CONSTRUCTION_SET_GOODS]int,
	set_count:  [CONSTRUCTION_SETS]int,
	// The house update runs every step_ticks (0x41b1cf: tick % 12).
	step_ticks:         int,
	// Full condition = condition_per_good x n (0x40427b), as combat's.
	condition_per_good: int,
	// BuildHouse (slot 2001): 21 frames x Replays 10 at 1 frame a tick [D].
	build_house_ticks:  int,
	// BuildRiver (slot 2003): digging one water hole, the time a well's site
	// gains per hole it needs (economy_digging.odin). Read from the builder's
	// animation when the data has it (construction_read_dig_ticks: 115 [D]);
	// else this guess, BuildStreet's 120 ticks [A].
	dig_ticks:          int,
	// Repair: HP per BuildHouse cycle (0x41a569(+20)).
	repair_hp:          int,
	// Occupant places of a house (+0x1c..+0x4b).
	builder_places:     int,
	// The UI's vicinity rule: an own creature within this hex distance (0x436abd).
	vicinity_cells:     int,
	// Site orders per player (0x42fc1f); the site is placed even past the cap.
	max_sites:          int,
	// How far the refund looks for free cells for its piles (0x42511b(.., 10)).
	refund_reach:       int,
	// The most goods one refund pile holds (a store drops piles of up to 5).
	refund_pile_max:    int,
	// Completion adds HP this many more times (0x4192bd).
	completion_extra_steps: int,
	// BuildGroundDeltaHeight for a house type without the line [D: every house
	// has 20].
	ground_delta_default: int,
	// The deliberate deviation: a refused delivery is dropped as a pile
	// (true) instead of vanishing as in the original (false).
	surplus_to_ground:  bool,
	// The user's rule: a builder whose good no house holds picks it up where
	// it lies (a fallen log) within this many cells of the site [A].
	pickup_cells:       int,
}

construction_default_config :: proc() -> Construction_Config {
	config := Construction_Config{
		step_ticks = 12,
		condition_per_good = 100,
		build_house_ticks = 210,
		dig_ticks = 120,
		repair_hp = 20,
		builder_places = JOB_WORKPLACE_PLACES,
		vicinity_cells = 40,
		max_sites = 50,
		refund_reach = 10,
		refund_pile_max = 5,
		completion_extra_steps = 2,
		ground_delta_default = 20,
		surplus_to_ground = true,
		pickup_cells = 50,
	}
	sets := [CONSTRUCTION_SETS][]int{
		{1, 1, 1, 4},
		{1, 1, 1, 6, 3},
		{1, 1, 1, 0, 0, 6},
		{1, 1, 1, 0, 0, 0, 0},
		{1, 1, 1, 0, 0, 0, 0, 0, 0, 0},
		{0, 0, 0, 0},
	}
	for goods, s in sets {
		config.set_count[s] = len(goods)
		for good, i in goods { config.set_goods[s][i] = good }
	}
	return config
}

// load_construction_config reads the `construction:` section over the defaults.
load_construction_config :: proc(reader: ^Config_Reader, doc: ^Yaml_Node, config: ^Construction_Config) {
	node, found := yaml_get(doc, "construction")
	if !found { return }
	if node.kind != .Map { config_warn(reader, node.line, "`construction` must be a block of keys"); return }
	config_keys(reader, node, {"sets", "step_ticks", "condition_per_good", "build_house_ticks", "dig_ticks", "repair_hp", "builder_places", "vicinity_cells", "max_sites", "refund_reach", "refund_pile_max", "completion_extra_steps", "ground_delta_default", "surplus_to_ground", "pickup_cells"})
	BIG :: 1 << 20
	config_int(reader, node, "step_ticks", &config.step_ticks, 1, BIG)
	config_int(reader, node, "condition_per_good", &config.condition_per_good, 1, BIG)
	config_int(reader, node, "build_house_ticks", &config.build_house_ticks, 1, BIG)
	config_int(reader, node, "dig_ticks", &config.dig_ticks, 1, BIG)
	config_int(reader, node, "repair_hp", &config.repair_hp, 1, BIG)
	config_int(reader, node, "builder_places", &config.builder_places, 1, JOB_WORKPLACE_PLACES)
	config_int(reader, node, "vicinity_cells", &config.vicinity_cells, 0, BIG)
	config_int(reader, node, "max_sites", &config.max_sites, 0, BIG)
	config_int(reader, node, "refund_reach", &config.refund_reach, 0, 64)
	config_int(reader, node, "refund_pile_max", &config.refund_pile_max, 1, 100)
	config_int(reader, node, "completion_extra_steps", &config.completion_extra_steps, 0, 100)
	config_int(reader, node, "ground_delta_default", &config.ground_delta_default, 0, 255)
	config_int(reader, node, "pickup_cells", &config.pickup_cells, 0, 255)
	surplus := config.surplus_to_ground ? 1 : 0
	if config_int(reader, node, "surplus_to_ground", &surplus, 0, 1) { config.surplus_to_ground = surplus == 1 }
	sets, sets_found := yaml_get(node, "sets")
	if !sets_found { return }
	if sets.kind != .Map { config_warn(reader, sets.line, "`sets` must be a block of `set_N: [goods]` keys"); return }
	names := [CONSTRUCTION_SETS]string{"set_0", "set_1", "set_2", "set_3", "set_4", "set_5"}
	config_keys(reader, sets, names[:])
	for name, s in names {
		goods: [CONSTRUCTION_SET_GOODS]int
		count := 0
		if config_int_list(reader, sets, name, goods[:], &count, 0, GOOD_TYPES - 1, 0) {
			config.set_goods[s] = goods
			config.set_count[s] = count
		}
	}
}

// House_Build is a house's construction record (house +0x52..+0x68), one per
// workplace: the site's materials and steps while `building` (flag 4), and the
// condition every house has. Combat holds the condition the game shows; the
// viewer copies it both ways (viewer_construction.odin), and `hp_changed`
// marks a change made here (a step, a repair) for the viewer to pass on.
House_Build :: struct {
	building:   bool,
	set:        int,
	n:          int,
	build_time: int,
	needed:     [CONSTRUCTION_SLOTS]int,
	delivered:  [CONSTRUCTION_SLOTS]int,
	used:       [CONSTRUCTION_SLOTS]int,
	// +0x58: goods used so far; the next is the set's goods[goods_used].
	goods_used: int,
	// +0x54 steps done, +0x56 step budget.
	steps:      int,
	budget:     int,
	hp, max_hp: int,
	hp_changed: bool,
	// It holds a type-4 order on the player's list (idle builders find it).
	ordered:    bool,
	// A well's site: the water holes its BuildTime includes (economy_digging.odin).
	dig_holes:  int,
}

// construction_slot is the material slot of a good, -1 for none.
construction_slot :: proc(good: int) -> int {
	for slot_good, slot in CONSTRUCTION_SLOT_GOODS { if slot_good == good { return slot } }
	return -1
}

job_is_builder :: proc(job: int) -> bool { return job == JOB_BUILDER_TRAINEE || job == JOB_BUILDER_MASTER }

// construction_set_of is a house type's ConstructionSet, clamped to the table.
construction_set_of :: proc(houses: ^House_Set, house: int) -> int {
	if houses == nil || house < 0 || house >= len(houses.houses) { return 0 }
	set := houses.houses[house].construction_set
	return set >= 0 && set < CONSTRUCTION_SETS ? set : 0
}

// construction_new_build fills a house type's record: finished and full, or
// (site) at 0 HP with the set's needs (0x41927d, 0x41964e) and BuildTime
// rounded up to a multiple of n (0x404040).
construction_new_build :: proc(config: ^Construction_Config, houses: ^House_Set, house: int, site: bool) -> House_Build {
	build: House_Build
	build.set = construction_set_of(houses, house)
	build.n = config.set_count[build.set]
	bt := 0
	if houses != nil && house >= 0 && house < len(houses.houses) { bt = houses.houses[house].build_time }
	if build.n > 0 && bt % build.n != 0 { bt += build.n - bt % build.n }
	build.build_time = bt
	build.max_hp = max(config.condition_per_good * build.n, 1)
	for i in 0 ..< build.n {
		if slot := construction_slot(config.set_goods[build.set][i]); slot >= 0 { build.needed[slot] += 1 }
	}
	if site && bt > 0 {
		build.building = true
		build.hp = 0
	} else {
		build.hp = build.max_hp
	}
	return build
}

// construction_next_good is the next good the site uses (0x4194e7), -1 when
// nothing is left.
construction_next_good :: proc(config: ^Construction_Config, build: ^House_Build) -> int {
	if build.goods_used >= build.n { return -1 }
	return config.set_goods[build.set][build.goods_used]
}

// construction_can_work: nothing is left, or the next good lies at the site
// (0x4195ec).
construction_can_work :: proc(config: ^Construction_Config, build: ^House_Build) -> bool {
	good := construction_next_good(config, build)
	if good < 0 { return true }
	slot := construction_slot(good)
	return slot >= 0 && build.delivered[slot] > 0
}

// construction_deliver takes one good into a site while delivered + used <
// needed (0x41959a); one unit per deposit.
construction_deliver :: proc(build: ^House_Build, good: int) -> bool {
	slot := construction_slot(good)
	if !build.building || slot < 0 || build.delivered[slot] + build.used[slot] >= build.needed[slot] { return false }
	build.delivered[slot] += 1
	return true
}

// construction_use builds the next good in (0x41960f): delivered - 1, used + 1,
// and BT / n more steps in the budget.
construction_use :: proc(config: ^Construction_Config, build: ^House_Build) -> bool {
	good := construction_next_good(config, build)
	slot := construction_slot(good)
	if slot < 0 || build.delivered[slot] <= 0 { return false }
	build.delivered[slot] -= 1
	build.used[slot] += 1
	build.goods_used += 1
	build.budget += build.build_time / max(build.n, 1)
	return true
}

// ---------------------------------------------------------------- the menu

// construction_note_jobs remembers every job a living settler of each player
// holds: JobsAllowsHouse unlocks a house for good once a creature has the job
// (0x42a4e3 from the creature constructor and Change Trade).
construction_note_jobs :: proc(economy: ^Economy, session: ^Job_Session) {
	for &entry in session.settlers {
		if entry.dead || entry.player < 0 || entry.player >= MAX_JOB_PLAYERS { continue }
		job_set_insert(&economy.jobs_seen[entry.player], entry.jobs.job)
	}
}

// construction_house_unlocked: the player's unlocked byte (P+4+house) would be
// set: StartHouses, AllowHouse, a JobsAllowsHouse row whose job a settler of
// his holds or held (or his tribe has mastered), or every HouseNeedsHouses
// house unlocked.
construction_house_unlocked :: proc(economy: ^Economy, session: ^Job_Session, player: int, name: string, depth := 0) -> bool {
	if depth > MAX_HOUSE_UNLOCK_DEPTH || player < 0 || player >= MAX_JOB_PLAYERS { return false }
	tribe := &session.tribes[player]
	if contains_name(tribe.allowed_houses[:], name) { return true }
	description, ok := find_tribe(&session.book, tribe.tribe)
	if !ok { return false }
	if contains_name(description.start_houses[:], name) { return true }
	for unlock in description.house_unlocks {
		if !entry_name_equal(unlock.house, name) { continue }
		if job_set_has(tribe.mastered, unlock.job) { return true }
		if economy != nil && job_set_has(economy.jobs_seen[player], unlock.job) { return true }
		for &entry in session.settlers {
			if !entry.dead && entry.player == player && entry.jobs.job == unlock.job { return true }
		}
	}
	for prerequisite in description.house_prerequisites {
		if !entry_name_equal(prerequisite.house, name) { continue }
		met := true
		for needed in prerequisite.needs {
			// The row is `HouseNeedsHouses H n h1..hn`: skip the count.
			if _, is_count := definition_integer(needed); is_count { continue }
			if !construction_house_unlocked(economy, session, player, needed, depth + 1) { met = false; break }
		}
		if met { return true }
	}
	return false
}

// construction_house_in_menu: the build window shows the house type to the
// player (0x444b79: 0x42a48f, 0x42a4bc, State bit 4) and it is on the list.
construction_house_in_menu :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, player, house: int) -> bool {
	if session == nil || houses == nil || house < 0 || house >= len(houses.houses) || player < 0 || player >= MAX_JOB_PLAYERS { return false }
	name := houses.houses[house].name
	// A tribe's house in the Viking tree is listed by the Viking house it
	// stands for (tribe_houses.odin); the mission's forbids name either.
	viking_name := house_logic_name(houses, house)
	if houses.houses[house].state & HOUSE_STATE_BUILDABLE == 0 { return false }
	for left_out in CONSTRUCTION_MENU_LEFT_OUT { if entry_name_equal(left_out, viking_name) { return false } }
	viking, viking_ok := find_tribe(&session.book, 0)
	if !viking_ok || !contains_name(viking.allowed_houses[:], viking_name) { return false }
	tribe := &session.tribes[player]
	description, ok := find_tribe(&session.book, tribe.tribe)
	if !ok || !contains_name(description.allowed_houses[:], name) { return false }
	if contains_name(tribe.forbidden_houses[:], name) || contains_name(tribe.forbidden_houses[:], viking_name) { return false }
	return construction_house_unlocked(economy, session, player, name)
}

// construction_menu lists the house types the player's build window shows, in
// the Viking list's order.
construction_menu :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, player: int, out: ^[dynamic]int) {
	clear(out)
	if session == nil || houses == nil { return }
	viking, ok := find_tribe(&session.book, 0)
	if !ok { return }
	for viking_name in viking.allowed_houses {
		house, found := find_house(houses, tribe_house_name(houses, session.tribes[player].tribe, viking_name))
		if found && construction_house_in_menu(economy, session, houses, player, house) { append(out, house) }
	}
}

// ---------------------------------------------------------------- placement

// construction_footprint is the landscape element that holds a house type's
// BaseArea and ExtendedArea (TempLandscape).
construction_footprint :: proc(economy: ^Economy, houses: ^House_Set, house: int) -> (int, bool) {
	if economy.landscape == nil || houses == nil || house < 0 || house >= len(houses.houses) { return -1, false }
	definition := &houses.houses[house]
	if !definition.has_temp_landscape { return -1, false }
	return find_landscape(economy.landscape, definition.temp_landscape)
}

// construction_point_height is a terrain point's height, 0 outside the map
// or without heights.
construction_point_height :: proc(economy: ^Economy, hx, hy: int) -> int {
	pw, ph := economy.grid.width / 2, economy.grid.height / 2
	if hx < 0 || hy < 0 || hx >= pw || hy >= ph || len(economy.heights) < pw * ph { return 0 }
	return int(economy.heights[hy * pw + hx])
}

// construction_cell_height is a cell's height (0x41ce00): its terrain point's,
// or the mean with the next point for a cell between two [I: as the ground
// layer reads water, ground_cell_value].
construction_cell_height :: proc(economy: ^Economy, x, y: int) -> int {
	hx, hy, sx, sy := ground_cell_point(x, y)
	own := construction_point_height(economy, hx, hy)
	if sx == 0 && sy == 0 { return own }
	nx, ny := hx + 1, hy
	if sy == 1 { nx, ny = hx + (hy & 1), hy + 1 }
	return (own + construction_point_height(economy, nx, ny)) >> 1
}

// construction_on_lattice: a terrain point's own cell, one cell in four: in
// the original only these hold an anchor (0x42291c, 0x42289b); here any cell
// does, and this marks the cells whose height point the terrain work levels.
construction_on_lattice :: proc(x, y: int) -> bool {
	_, _, sx, sy := ground_cell_point(x, y)
	return x >= 0 && y >= 0 && sx == 0 && sy == 0
}

// construction_area_cells calls visit for every cell of an area placed at x, y;
// it stops at the first false.
@(private = "file")
construction_area_ok :: proc(economy: ^Economy, area: Area_Range, x, y: int, test: proc(economy: ^Economy, cx, cy: int, data: rawptr) -> bool, data: rawptr) -> bool {
	for run in landscape_area(economy.landscape, area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			if !test(economy, cx, cy, data) { return false }
		}
	}
	return true
}

// construction_extended_free: every ExtendedArea cell is buildable ground
// (cell bit 0x02: all six triangles GroundFlagSet 8; the map's `sfgm` bit 1
// stores it [I], and the walk grid marks the rest WALK_UNBUILDABLE) and in no
// object's BaseArea (bit 0x01) (0x41fc91).
construction_extended_free :: proc(economy: ^Economy, element, x, y: int, clear := Clear_Mode.None) -> bool {
	mode := clear
	return construction_area_ok(economy, economy.landscape.elements[element].extended_area, x, y, proc(economy: ^Economy, cx, cy: int, data: rawptr) -> bool {
		grid := &economy.grid
		if !walk_grid_inside(grid, cx, cy) { return false }
		i := cy * grid.width + cx
		return grid.flags[i] & WALK_UNBUILDABLE == 0 && construction_covers(economy, i, (^Clear_Mode)(data)^) == 0
	}, &mode)
}

// construction_covers: the objects covering cell i, leaving out what the mode
// counts as gone (Clear_Mode).
construction_covers :: proc(economy: ^Economy, i: int, clear: Clear_Mode) -> int {
	n := int(economy.grid.covers[i])
	switch clear {
	case .None:
	case .Trees:      if i < len(economy.tree_covers) { n -= int(economy.tree_covers[i]) }
	case .Gatherable: if i < len(economy.gather_covers) { n -= int(economy.gather_covers[i]) }
	}
	return max(n, 0)
}

// construction_extends: the ExtendedAreas over cell i, leaving out those of
// what the mode counts as gone.
construction_extends :: proc(economy: ^Economy, i: int, clear: Clear_Mode) -> int {
	n := int(economy.grid.extended[i])
	switch clear {
	case .None:
	case .Trees:      if i < len(economy.tree_extended) { n -= int(economy.tree_extended[i]) }
	case .Gatherable: if i < len(economy.gather_extended) { n -= int(economy.gather_extended[i]) }
	}
	return max(n, 0)
}

Construction_Base_Test :: struct {
	low, high: int,
	steep:     bool,
	clear:     Clear_Mode,
}

// construction_base_free: every BaseArea cell is in no BaseArea (0x01) or
// ExtendedArea (0x04), and its height lies within ±delta of the anchor's,
// clamped to 0..255 (0x41fb9a). Too_Steep when only the height fails.
construction_base_free :: proc(economy: ^Economy, houses: ^House_Set, house, element, x, y: int, clear := Clear_Mode.None) -> Command_Refusal {
	delta := economy.config.construction.ground_delta_default
	if definition := &houses.houses[house]; definition.has_ground_delta { delta = definition.ground_delta }
	h0 := construction_cell_height(economy, x, y)
	test := Construction_Base_Test{low = max(h0 - delta, 0), high = min(h0 + delta, 255), clear = clear}
	ok := construction_area_ok(economy, economy.landscape.elements[element].base_area, x, y, proc(economy: ^Economy, cx, cy: int, data: rawptr) -> bool {
		test := (^Construction_Base_Test)(data)
		grid := &economy.grid
		if !walk_grid_inside(grid, cx, cy) { return false }
		i := cy * grid.width + cx
		if construction_covers(economy, i, test.clear) > 0 || construction_extends(economy, i, test.clear) > 0 { return false }
		h := construction_cell_height(economy, cx, cy)
		if h < test.low || h > test.high { test.steep = true; return false }
		return true
	}, &test)
	if ok { return .None }
	return test.steep ? .Too_Steep : .Area_Blocked
}

// construction_slope_fits: the house anchored at x, y passes the height part
// of construction_base_free: every BaseArea cell within ±BuildGroundDeltaHeight
// of the anchor's height.
construction_slope_fits :: proc(economy: ^Economy, houses: ^House_Set, house, x, y: int) -> bool {
	element, found := construction_footprint(economy, houses, house)
	if !found { return false }
	delta := economy.config.construction.ground_delta_default
	if definition := &houses.houses[house]; definition.has_ground_delta { delta = definition.ground_delta }
	h0 := construction_cell_height(economy, x, y)
	low, high := max(h0 - delta, 0), min(h0 + delta, 255)
	for run in landscape_area(economy.landscape, economy.landscape.elements[element].base_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			if !walk_grid_inside(&economy.grid, cx, cy) { return false }
			h := construction_cell_height(economy, cx, cy)
			if h < low || h > high { return false }
		}
	}
	return true
}

// construction_cell_steep: no house of `menu` anchored at x, y passes the
// height test (construction_slope_fits): too steep for anything the player
// can build there, whatever else stands on it. False for an empty menu.
construction_cell_steep :: proc(economy: ^Economy, houses: ^House_Set, menu: []int, x, y: int) -> bool {
	if len(menu) == 0 { return false }
	for house in menu {
		if construction_slope_fits(economy, houses, house, x, y) { return false }
	}
	return true
}

// construction_own_creature_near: one of the player's living settlers stands
// within vicinity_cells (0x436abd(player, cell, 40); the manual's "an order is
// heard only when one of your Vikings is nearby"). Walkers inside houses count
// too [A].
construction_own_creature_near :: proc(economy: ^Economy, session: ^Job_Session, player, x, y: int) -> bool {
	reach := economy.config.construction.vicinity_cells
	for &walker in economy.pool.walkers {
		if walker.dead || walker.settler < 0 || walker.settler >= len(session.settlers) { continue }
		entry := &session.settlers[walker.settler]
		if entry.dead || entry.player != player { continue }
		if cell_steps(walker.x, walker.y, x, y) <= reach { return true }
	}
	return false
}

// construction_check_place is the one placement test the build window's
// preview, the build click and the computer players use: the union of the
// engine's and the UI's checks (§3.1), for human and computer alike. `clear`
// counts some objects as gone (Clear_Mode): the trees and logs for a computer
// player's reservation (Command_Plan_Site), everything gatherable now for a
// site that waits for its ground to be cleared (Command_Place_Site).
construction_check_place :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, player, house, x, y: int, clear := Clear_Mode.None) -> Command_Refusal {
	if economy == nil || !economy.has_world || session == nil || houses == nil || economy.landscape == nil { return .No_Economy }
	if player < 0 || player >= MAX_JOB_PLAYERS { return .Not_Yours }
	if house < 0 || house >= len(houses.houses) { return .No_House }
	if !construction_house_in_menu(economy, session, houses, player, house) { return .Not_In_Menu }
	if !walk_grid_inside(&economy.grid, x, y) { return .Off_Map }
	// Any cell may hold an anchor: the original's lattice (one cell in four,
	// construction_on_lattice) is left out [O: the user].
	element, found := construction_footprint(economy, houses, house)
	if !found { return .No_Footprint }
	// A well needs water, or ground where its site can dig holes to it.
	if house_is_well(houses, house) {
		if _, ok := well_dig_plan(economy, element, x, y, clear); !ok { return .No_Water }
	}
	if !construction_extended_free(economy, element, x, y, clear) { return .Ground_Blocked }
	if refusal := construction_base_free(economy, houses, house, element, x, y, clear); refusal != .None { return refusal }
	// A spot reserved for another house (Command_Plan_Site).
	if clearing_overlaps(economy, houses, player, house, x, y) { return .Area_Blocked }
	if !construction_own_creature_near(economy, session, player, x, y) { return .Too_Far }
	return .None
}

// ---------------------------------------------------------------- the site

// economy_add_house appends a house to the session and every per-workplace
// array of the economy (stock, door, idle counter, comfort, prayer value,
// construction record) and stamps its footprint (0x41828f → 0x4183db,
// 0x41e41d). `site` places it under construction. Returns the workplace.
// The viewer adds its draw and combat house (viewer_construction.odin).
economy_add_house :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, player, house, x, y: int, site: bool) -> int {
	config := &economy.config.construction
	build := construction_new_build(config, houses, house, site)
	// A well's site digs its water holes too (before the footprint is stamped).
	construction_add_dig_time(economy, houses, house, x, y, &build)
	definition := &houses.houses[house]
	append(&session.workplaces, Job_Workplace{source = -1, player = player, house = house, name = house_logic_name(houses, house), x = x, y = y, building = build.building})
	w := len(session.workplaces) - 1
	stock := build.building ? House_Stock{} : house_stock_for(houses, house, &economy.config)
	for len(economy.stocks) < w { append(&economy.stocks, House_Stock{}) }
	append(&economy.stocks, stock)
	door := [2]int{x, y}
	if definition.has_entry { door[0], door[1] = footprint_cell(x, y, definition.entry_x, definition.entry_y) }
	for len(economy.doors) < w { append(&economy.doors, [2]int{0, 0}) }
	append(&economy.doors, door)
	for len(economy.owners) < w { append(&economy.owners, -1) }
	append(&economy.owners, player)
	if len(economy.idle_gates) == w { append(&economy.idle_gates, 0) }
	for len(economy.builds) < w { append(&economy.builds, House_Build{}) }
	append(&economy.builds, build)
	for len(economy.anchors) < w { append(&economy.anchors, Economy_Anchor{house = -1, player = -1}) }
	append(&economy.anchors, Economy_Anchor{x = x, y = y, house = house, player = player})
	needs := &economy.needs
	if len(needs.comfort) == w { append(&needs.comfort, House_Comfort{}) }
	if len(needs.site_value) == w { append(&needs.site_value, 0) }
	if economy.has_world {
		grid := &economy.grid
		// The landscape object on the anchor goes (0x41e41d).
		if live, _ := resource_at(&economy.resources, x, y); live >= 0 { resource_set_element(&economy.resources, live, RESOURCE_REMOVED) }
		if element, found := construction_footprint(economy, houses, house); found {
			stamp_element(grid, economy.landscape, element, x, y, true)
		}
		for cell in ([2][2]int{{x, y}, door}) {
			if walk_grid_inside(grid, cell[0], cell[1]) { grid.flags[cell[1] * grid.width + cell[0]] |= WALK_HOUSE }
		}
		construction_clear_footprint(economy)
	}
	if build.building {
		// The type-4 order at the entry cell (0x42f793), up to max_sites.
		if player >= 0 && player < MAX_JOB_PLAYERS && economy.site_orders[player] < config.max_sites {
			economy.builds[w].ordered = true
			economy.site_orders[player] += 1
		}
	} else {
		// BuildTime 0 (the headquarters): finished at once (0x4192bd).
		construction_terrain_work(economy, houses, w)
		construction_finish_setup(economy, houses, w)
	}
	return w
}

// construction_clear_footprint steps everyone outside a house who now stands
// on a blocked cell (a footprint just stamped over him) to the nearest open
// cell, and sends him on to his goal again; otherwise his path searches start
// inside the house and he never moves (the user's observation; how the
// original treats it is not traced [U]).
construction_clear_footprint :: proc(economy: ^Economy) {
	grid := &economy.grid
	pool := &economy.pool
	for &walker, i in pool.walkers {
		if walker.dead || walker.hidden || walker.inside >= 0 { continue }
		x, y := walker_nearest_cell(&walker)
		if !walk_grid_inside(grid, x, y) || !walk_grid_blocked(grid, x, y) { continue }
		nx, ny, found := construction_open_cell(grid, x, y, CONSTRUCTION_CLEAR_REACH)
		if !found { continue }
		was_going := walker.motion == .Walking || walker.motion == .Waiting_Path || (len(walker.path) > 0 && !walker.arrived)
		goal := walker.goal
		walker_place(pool, i, nx, ny)
		if was_going { walker_send(pool, i, goal) }
	}
}

// How far construction_clear_footprint looks for an open cell: wider than any
// footprint.
CONSTRUCTION_CLEAR_REACH :: 8

// construction_open_cell is the nearest walkable cell to x, y within reach.
@(private = "file")
construction_open_cell :: proc(grid: ^Walk_Grid, x, y, reach: int) -> (int, int, bool) {
	for r in 1 ..= reach {
		for i in 0 ..< 6 * r {
			cx, cy := hex_ring_cell(x, y, r, i)
			if walk_grid_inside(grid, cx, cy) && !walk_grid_blocked(grid, cx, cy) { return cx, cy, true }
		}
	}
	return 0, 0, false
}

// construction_place_site carries out a checked Command_Place_Site.
construction_place_site :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, player, house, x, y: int) -> int {
	return economy_add_house(economy, session, houses, player, house, x, y, true)
}

// construction_terrain_work is the first step's ground work (0x41e56d): every
// height point inside the ExtendedArea takes the anchor's height, and every
// landscape object on the BaseArea is removed.
construction_terrain_work :: proc(economy: ^Economy, houses: ^House_Set, workplace: int) {
	if !economy.has_world { return }
	place_x, place_y := economy_house_anchor(economy, workplace)
	element, found := construction_footprint(economy, houses, economy_house_type(economy, workplace))
	if !found { return }
	entry := &economy.landscape.elements[element]
	h0 := construction_cell_height(economy, place_x, place_y)
	pw, ph := economy.grid.width / 2, economy.grid.height / 2
	for run in landscape_area(economy.landscape, entry.extended_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(place_x, place_y, offset_x, run.row)
			if !construction_on_lattice(cx, cy) { continue }
			hx, hy, _, _ := ground_cell_point(cx, cy)
			if hx < 0 || hy < 0 || hx >= pw || hy >= ph || len(economy.heights) < pw * ph { continue }
			economy.heights[hy * pw + hx] = u8(clamp(h0, 0, 255))
		}
	}
	for run in landscape_area(economy.landscape, entry.base_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(place_x, place_y, offset_x, run.row)
			if cx < 0 || cy < 0 || cx >= economy.resources.width || cy >= economy.resources.height || len(economy.resources.cell_head) == 0 { continue }
			for p := economy.resources.cell_head[cy * economy.resources.width + cx]; p >= 0; p = economy.resources.cell_next[p] {
				if economy.resources.element[p] >= 0 { resource_set_element(&economy.resources, int(p), RESOURCE_REMOVED) }
			}
		}
	}
}

// economy_house_anchor / economy_house_type read the workplace the economy's
// arrays belong to; the session is the economy's through the walkers' tasks,
// so the anchor is kept beside the door.
economy_house_anchor :: proc(economy: ^Economy, workplace: int) -> (int, int) {
	if workplace >= 0 && workplace < len(economy.anchors) { return economy.anchors[workplace].x, economy.anchors[workplace].y }
	return 0, 0
}

economy_house_type :: proc(economy: ^Economy, workplace: int) -> int {
	if workplace >= 0 && workplace < len(economy.anchors) { return economy.anchors[workplace].house }
	return -1
}

// construction_finish_setup is what completion does to the house itself
// (0x4192bd): flag 4 off, its stores (a store's record), its prayer value, the
// order gone, and full HP.
@(private = "file")
construction_finish_setup :: proc(economy: ^Economy, houses: ^House_Set, workplace: int) {
	build := &economy.builds[workplace]
	house := economy_house_type(economy, workplace)
	build.building = false
	build.steps, build.budget, build.goods_used = 0, 0, 0
	build.delivered, build.used = {}, {}
	if build.hp != build.max_hp { build.hp, build.hp_changed = build.max_hp, true }
	economy.stocks[workplace] = house_stock_for(houses, house, &economy.config)
	if workplace < len(economy.needs.site_value) && economy.has_world {
		if element, found := construction_footprint(economy, houses, house); found {
			economy.needs.site_value[workplace] = economy.landscape.elements[element].motivate_religion
		}
	}
	construction_drop_order(economy, workplace)
}

// construction_drop_order removes a site's type-4 order (0x42f976).
construction_drop_order :: proc(economy: ^Economy, workplace: int) {
	if workplace < 0 || workplace >= len(economy.builds) { return }
	build := &economy.builds[workplace]
	if !build.ordered { return }
	build.ordered = false
	player := economy.anchors[workplace].player
	if player >= 0 && player < MAX_JOB_PLAYERS { economy.site_orders[player] = max(economy.site_orders[player] - 1, 0) }
}

// construction_complete finishes a site (0x4192bd): the house, then its
// builders released (0x412328(house, 0x10)) and the owner told (message 0x15).
construction_complete :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, workplace: int) {
	construction_finish_setup(economy, houses, workplace)
	// A well's holes are dug by now (economy_digging.odin).
	if house_is_well(houses, economy_house_type(economy, workplace)) { well_dig_holes(economy, houses, workplace) }
	economy.builds[workplace].dig_holes = 0
	place := &session.workplaces[workplace]
	place.building = false
	for &entry, i in session.settlers {
		if entry.workplace == workplace && entry.slot == .Builder { job_session_release(session, i, entry.player) }
	}
	append(&economy.events, Economy_Event{kind = .House_Finished, workplace = workplace, player = place.player})
	economy.counts.houses_built += 1
}

// construction_step is one build step (0x4193ee).
construction_step :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, workplace: int) {
	build := &economy.builds[workplace]
	if build.steps == 0 { construction_terrain_work(economy, houses, workplace) }
	build.steps += 1
	build.hp = min(build.hp + build.max_hp / max(build.build_time, 1), build.max_hp)
	build.hp_changed = true
	if build.steps >= build.build_time {
		// Completion adds the step's HP twice more (every house ends full).
		for _ in 0 ..< economy.config.construction.completion_extra_steps {
			build.hp = min(build.hp + build.max_hp / max(build.build_time, 1), build.max_hp)
		}
		construction_complete(economy, session, houses, workplace)
	}
}

// construction_update runs the house update's site branch once every
// step_ticks (0x41b1cf → 0x419755): a site with budget (or an empty set)
// takes a step, whether builders are there or not; nothing decays.
construction_update :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, seconds: f64) {
	construction_note_jobs(economy, session)
	period := f64(economy.config.construction.step_ticks) * ORIGINAL_TICK_SECONDS
	economy.construction_clock += seconds
	for economy.construction_clock >= period - 1e-9 {
		economy.construction_clock -= period
		for &place, w in session.workplaces {
			if place.destroyed || !place.building || w >= len(economy.builds) { continue }
			build := &economy.builds[w]
			if !build.building { continue }
			if build.n == 0 {
				construction_step(economy, session, houses, w)
			} else if build.budget > 0 {
				build.budget -= 1
				construction_step(economy, session, houses, w)
			}
		}
	}
}

// ---------------------------------------------------------------- refunds

// construction_pile_takes is how many goods a pile element gives before it is
// gone (its take chain), 0 when it does not lie as the good.
@(private = "file")
construction_pile_takes :: proc(field: ^Resource_Field, element, good: int) -> int {
	count := 0
	for e := element; e >= 0 && e < len(field.lies_as) && int(field.lies_as[e]) == good && count < 64; e = int(field.next_take[e]) {
		count += 1
	}
	return count
}

// construction_free_cell is the nearest cell within reach rings of x, y on
// which a pile can lie: on the map, walkable, no house cell and nothing lying
// there (0x42511b's search [I]).
@(private = "file")
construction_free_cell :: proc(economy: ^Economy, x, y, reach: int) -> (int, int, bool) {
	grid := &economy.grid
	for r in 0 ..= reach {
		count := r == 0 ? 1 : 6 * r
		for i in 0 ..< count {
			cx, cy := hex_ring_cell(x, y, r, i)
			if !walk_grid_inside(grid, cx, cy) || walk_grid_blocked(grid, cx, cy) { continue }
			if grid.flags[cy * grid.width + cx] & (WALK_HOUSE | WALK_UNBUILDABLE) != 0 { continue }
			if live, _ := resource_at(&economy.resources, cx, cy); live >= 0 { continue }
			return cx, cy, true
		}
	}
	return 0, 0, false
}

// construction_drop_goods lays `count` goods as ground piles near x, y, each
// pile at most refund_pile_max goods (the largest pile element whose take
// chain fits). Returns how many were laid; the rest finds no cell and is lost.
construction_drop_goods :: proc(economy: ^Economy, x, y, good, count: int) -> int {
	if !economy.has_world || good < 0 || good >= GOOD_TYPES || count <= 0 { return 0 }
	config := &economy.config.construction
	field := &economy.resources
	laid := 0
	for laid < count {
		want := min(count - laid, config.refund_pile_max)
		best, best_takes := -1, 0
		for k in 0 ..< economy.pile_counts[good] {
			element := int(economy.pile_elements[good][k])
			takes := construction_pile_takes(field, element, good)
			if takes > best_takes && takes <= want { best, best_takes = element, takes }
		}
		if best < 0 { break }
		cx, cy, ok := construction_free_cell(economy, x, y, config.refund_reach)
		if !ok { break }
		economy_place_element(economy, cx, cy, best)
		laid += best_takes
	}
	economy.counts.refunded[good] += laid
	return laid
}

// construction_refund drops a house's refund as piles near its anchor
// (0x417c89): a site everything delivered and built in; a finished house
// ceil(c / 2) of each good of its set, plus its whole stock.
construction_refund :: proc(economy: ^Economy, houses: ^House_Set, workplace: int) {
	if !economy.has_world || workplace < 0 || workplace >= len(economy.builds) { return }
	build := &economy.builds[workplace]
	x, y := economy_house_anchor(economy, workplace)
	for slot in 0 ..< CONSTRUCTION_SLOTS {
		good := CONSTRUCTION_SLOT_GOODS[slot]
		n := build.building ? build.delivered[slot] + build.used[slot] : (build.needed[slot] + 1) / 2
		if n > 0 { construction_drop_goods(economy, x, y, good, n) }
	}
	if build.building || workplace >= len(economy.stocks) { return }
	stock := &economy.stocks[workplace]
	for good in 0 ..< GOOD_TYPES {
		if units := stock_units(stock, good); units > 0 { construction_drop_goods(economy, x, y, good, units) }
	}
}

// ---------------------------------------------------------------- builders

// construction_join_site makes a site a builder's workplace (0x4186fe role
// 0x10, 0x4167be); sites are never reserved, any builder may join while one
// of its places is free.
construction_join_site :: proc(economy: ^Economy, session: ^Job_Session, settler, workplace: int) -> bool {
	if workplace < 0 || workplace >= len(session.workplaces) || !session.workplaces[workplace].building { return false }
	if construction_site_full(economy, session, workplace) { return false }
	if settler < len(economy.repairs) { economy.repairs[settler] = -1 }
	return job_session_occupy_builder(session, settler, workplace)
}

// construction_site_full: every occupant place up to builder_places is taken.
construction_site_full :: proc(economy: ^Economy, session: ^Job_Session, workplace: int) -> bool {
	limit := min(economy.config.construction.builder_places, JOB_WORKPLACE_PLACES)
	taken := 0
	for t in session.workplaces[workplace].taken { if t { taken += 1 } }
	return taken >= limit
}

// construction_idle_builder: an idle builder without a workplace takes his
// player's best order (0x45ad62 → 0x42f870): the lowest hex distance plus the
// site's steps done, no radius limit. Only with an order on the list, so a
// game where nobody builds runs exactly as before.
construction_idle_builder :: proc(economy: ^Economy, session: ^Job_Session, index: int) -> bool {
	walker := &economy.pool.walkers[index]
	settler := walker.settler
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.player < 0 || entry.player >= MAX_JOB_PLAYERS || economy.site_orders[entry.player] == 0 { return false }
	if entry.dead || entry.workplace >= 0 || !job_is_builder(entry.jobs.job) { return false }
	if walker.combat_idle || walker.hidden || walker.task.phase != .Idle { return false }
	best, best_score := -1, max(int)
	for &place, w in session.workplaces {
		if place.destroyed || !place.building || place.player != entry.player || w >= len(economy.builds) || !economy.builds[w].ordered { continue }
		if construction_site_full(economy, session, w) { continue }
		door := economy.doors[w]
		score := cell_steps(walker.x, walker.y, door[0], door[1]) + economy.builds[w].steps
		if score < best_score { best, best_score = w, score }
	}
	if best < 0 { return false }
	return construction_join_site(economy, session, settler, best)
}

// construction_choose_good picks what a builder fetches next (0x415788):
// remaining = needed - delivered - used per slot, less one for every other
// builder on the site carrying or fetching that good; the next good in set
// order if any of it remains, else the first slot with any left. -1: nothing.
construction_choose_good :: proc(economy: ^Economy, session: ^Job_Session, index, workplace: int) -> int {
	config := &economy.config.construction
	build := &economy.builds[workplace]
	remaining: [CONSTRUCTION_SLOTS]int
	for slot in 0 ..< CONSTRUCTION_SLOTS { remaining[slot] = build.needed[slot] - build.delivered[slot] - build.used[slot] }
	for &other, i in economy.pool.walkers {
		if i == index || other.dead || other.settler < 0 || other.settler >= len(session.settlers) { continue }
		entry := &session.settlers[other.settler]
		if entry.workplace != workplace || entry.slot != .Builder { continue }
		if slot := construction_slot(other.task.carry); slot >= 0 { remaining[slot] -= 1 }
		if other.task.phase == .Build_Fetch {
			if slot := construction_slot(other.task.good); slot >= 0 { remaining[slot] -= 1 }
		}
	}
	if next := construction_next_good(config, build); next >= 0 {
		if slot := construction_slot(next); slot >= 0 && remaining[slot] > 0 { return next }
	}
	for slot in 0 ..< CONSTRUCTION_SLOTS { if remaining[slot] > 0 { return CONSTRUCTION_SLOT_GOODS[slot] } }
	return -1
}

// construction_build_seconds is one BuildHouse play.
construction_build_seconds :: proc(economy: ^Economy) -> f64 {
	return f64(economy.config.construction.build_house_ticks) * ORIGINAL_TICK_SECONDS
}

// task_builder_update runs a builder on his site (task 3 Work, builder branch,
// §6.3): fetch one good, carry it to the site, deposit it, then BuildHouse
// with the next good used at its start.
task_builder_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	config := &economy.config.construction
	workplace := task.workplace
	settler := walker.settler
	player := session.settlers[settler].player
	#partial switch task.phase {
	case .Build_Fetch:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_release(economy, index)
			task.phase, task.timer = .Idle, TASK_RETRY_SECONDS
			return
		}
		if !task_at_door(task, seconds, TASK_TAKE_OUT_SECONDS) { return }
		source := &economy.stocks[task.source]
		source.promised_out[task.good] = max(source.promised_out[task.good] - 1, 0)
		if stock_take(source, task.good, 1) == 1 { task.carry = task.good }
		task.good, task.source = -1, -1
		task.action = 0
		if task.carry < 0 { task.phase, task.timer = .Idle, 0; return }
		construction_send_to_site(economy, index, workplace)
		return
	case .Build_Pick:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task_remember_unreachable(task, task.resource)
			task_release(economy, index)
			task.phase, task.timer = .Idle, TASK_RETRY_SECONDS
			return
		}
		if !task_at_door(task, seconds, TASK_TAKE_OUT_SECONDS) { return }
		if taken, ok := resource_take(&economy.resources, task.resource); ok {
			task.carry = taken
			economy.counts.gathered[taken] += 1
		}
		task_release(economy, index)
		task.action = 0
		if task.carry < 0 { task.phase, task.timer = .Idle, 0; return }
		construction_send_to_site(economy, index, workplace)
		return
	case .Build_Carry:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			task.phase, task.timer = .Idle, TASK_RETRY_SECONDS
			return
		}
		// He works outside, facing the anchor (0x45477f); the deposit passes
		// no door, timed as putting a good down (TASK_UNLOAD_SECONDS) [A].
		if task.carry >= 0 && !task_at_door(task, seconds, TASK_UNLOAD_SECONDS) { return }
		build := &economy.builds[workplace]
		if task.carry >= 0 {
			if construction_deliver(build, task.carry) {
				economy.counts.site_deliveries[task.carry] += 1
			} else if config.surplus_to_ground {
				// Not needed any more: dropped as a pile where he stands (the
				// deviation; the original clears it, 0x457359).
				construction_drop_goods(economy, walker.x, walker.y, task.carry, 1)
				economy.counts.surplus += 1
			} else {
				economy.counts.surplus += 1
			}
			task.carry = -1
		}
		task.action = 0
		if build.building && construction_can_work(config, build) && construction_use(config, build) {
			task.phase = .Build_Act
			task.timer = 0
			task_play(task, SLOT_WORKSHOP, construction_build_seconds(economy))
			return
		}
		task.phase, task.timer = .Idle, 0
		return
	case .Build_Act:
		task.timer -= seconds
		if task.timer > 0 { return }
		task.action = 0
		// Experience and the work cycle's needs (0x45b6f8).
		task_credit_work(economy, session, index)
		task.phase = .Idle
		return
	}
	// Idle: state 0, the boundary.
	task.timer -= seconds
	if task.timer > 0 { return }
	if task_need_check(economy, session, index) { return }
	walker_go_outside(walker)
	build := &economy.builds[workplace]
	if !build.building || session.workplaces[workplace].destroyed {
		// Finished: he drops the workplace (0x4546a8 → 0x41240b).
		job_session_release(session, settler, player)
		return
	}
	if task.carry >= 0 || construction_can_work(config, build) {
		construction_send_to_site(economy, index, workplace)
		return
	}
	good := construction_choose_good(economy, session, index, workplace)
	if good < 0 {
		// Nothing left to fetch: he leaves the site (0x4537a0).
		job_session_release(session, settler, player)
		return
	}
	source := nearest_supply(economy, session, player, good, -1, walker.x, walker.y)
	if source < 0 {
		// No house holds it: a fallen log (or any good of it lying) near the
		// site will do (the user's rule; the original fetches only from houses
		// [I]).
		site := economy.doors[workplace]
		if placement := nearest_lying(economy, session, task, good, site[0], site[1], config.pickup_cells, player); placement >= 0 {
			task_begin_pickup(economy, index, placement, .Build_Pick)
			return
		}
		// No source: the fetch fails and Work with it; he tries again.
		task.timer = TASK_RETRY_SECONDS
		return
	}
	task.good = good
	task.source = source
	economy.stocks[source].promised_out[good] += 1
	task.phase = .Build_Fetch
	task.action = 0
	task.timer = 0
	door := economy.doors[source]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1]})
}

@(private = "file")
construction_send_to_site :: proc(economy: ^Economy, index, workplace: int) {
	walker := &economy.pool.walkers[index]
	walker.task.phase = .Build_Carry
	walker.task.action = 0
	walker.task.timer = 0
	door := economy.doors[workplace]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1], accept_adjacent = true})
}

// ---------------------------------------------------------------- repair

// construction_damaged: a finished, standing house below full condition
// (0x41a648).
construction_damaged :: proc(economy: ^Economy, session: ^Job_Session, workplace: int) -> bool {
	if workplace < 0 || workplace >= len(session.workplaces) || workplace >= len(economy.builds) { return false }
	if session.workplaces[workplace].destroyed || session.workplaces[workplace].building { return false }
	build := &economy.builds[workplace]
	return build.hp < build.max_hp
}

// construction_order_repair sends a builder to repair (0x455253): his
// workplace goes (0x41240b) and task 8 starts.
construction_order_repair :: proc(economy: ^Economy, session: ^Job_Session, settler, workplace: int) {
	job_session_release(session, settler, session.settlers[settler].player)
	for len(economy.repairs) <= settler { append(&economy.repairs, -1) }
	economy.repairs[settler] = workplace
}

// economy_repair_target is the house a builder repairs, -1 for none.
economy_repair_target :: proc(economy: ^Economy, settler: int) -> int {
	if settler < 0 || settler >= len(economy.repairs) { return -1 }
	return economy.repairs[settler]
}

// task_repair_update runs task 8 Repair_house: walk to the entry, face the
// house, BuildHouse, +repair_hp; again while below full. A fallen house ends
// it.
task_repair_update :: proc(economy: ^Economy, session: ^Job_Session, index: int, seconds: f64) {
	walker := &economy.pool.walkers[index]
	task := &walker.task
	house := task.workplace
	settler := walker.settler
	stop :: proc(economy: ^Economy, settler: int) { if settler < len(economy.repairs) { economy.repairs[settler] = -1 } }
	if house < 0 || house >= len(session.workplaces) || session.workplaces[house].destroyed || session.workplaces[house].building {
		stop(economy, settler)
		return
	}
	build := &economy.builds[house]
	#partial switch task.phase {
	case .Repair_Walk:
		if walker.motion != .Standing { return }
		if !walker.arrived {
			economy.counts.path_failures += 1
			stop(economy, settler)
			return
		}
		task.phase = .Repair_Act
		task.timer = 0
		task_play(task, SLOT_WORKSHOP, construction_build_seconds(economy))
		return
	case .Repair_Act:
		task.timer -= seconds
		if task.timer > 0 { return }
		build.hp = min(build.hp + economy.config.construction.repair_hp, build.max_hp)
		build.hp_changed = true
		economy.counts.repairs += 1
		if build.hp < build.max_hp {
			task_play(task, SLOT_WORKSHOP, construction_build_seconds(economy))
			return
		}
		task.action = 0
		stop(economy, settler)
		return
	}
	if build.hp >= build.max_hp { stop(economy, settler); return }
	walker_go_outside(walker)
	task.phase = .Repair_Walk
	task.action = 0
	task.timer = 0
	door := economy.doors[house]
	walker_send(&economy.pool, index, Path_Goal{x = door[0], y = door[1], accept_adjacent = true})
}

// ---------------------------------------------------------------- demolition

// construction_demolish is command 46 (0x41833a(house, 1)): the refund as
// piles, then the house leaves the world the way a fallen one does
// (economy_destroy_house, which refunds a fallen house the same way).
construction_demolish :: proc(economy: ^Economy, session: ^Job_Session, houses: ^House_Set, workplace: int) {
	economy_destroy_house(economy, session, houses, economy.landscape, workplace)
}
