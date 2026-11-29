package cultures

// Resources are landscape placements a gatherer takes goods from. The data ties
// them to goods through the landscape `Mode`:
//
// - Every good's piles (goods.cif `Gfx` elements) share one Mode, which marks
//   any element lying there as that good: 13 stone, 11 wood, 35 food, 34 clay,
//   38 iron ore, 54 gold ore, 33 grain, 31 cadaver, and so on [D: each good's
//   pile elements carry the same Mode, and no two goods share one; table
//   0x4aa9a8]. A felled tree's pieces ("pine 01a on ground", "ast01") are Mode
//   11, a cracked stone Mode 13, a ripe berry bush ("berry 01a 03") Mode 35.
// - `AddNextLandscape <event> "<next>" <p>` (element+0x68): event 2 is taking
//   one good, event 4 working the element, event 1 growing by itself; applying
//   an event replaces the element with `next`, "remove" deletes it (0x41e34f).
//   A log loses a piece (on ground -> rest a -> ... -> remove), a cracked stone
//   becomes the next smaller whole stone, a picked bush starts to grow again
//   [D landscapedefs.cif]: a pine gives 4 wood, a birch 2, a rock 6 stones, a
//   mud stone 6 clay, ore 4.
// - A source is an element whose event 4 successor, followed through elements
//   that only play out (Mode 0, "falling"), lies as a good: a standing tree
//   (Mode 10) falls into wood, a stone (12) cracks into stone, a mud stone (23)
//   into clay, ore (24) into iron ore, gold (25) into gold ore, a ripe grain
//   field (22) into grain [D]. Working it turns it into that successor.
// - **Growth sweep** (0x42397b → 0x423993; research/production/
//   wells_growth_planting.md 4): every 2nd tick one run visits N = width x
//   height / 2000 cells (integer division; 0 on tiny maps, which never grow)
//   from a saved cursor, row by row, with three randoms r1, r2, r3 drawn once
//   for the run. On each cell with an element E:
//   - growth: E's first event 1 entry with p > 0 applies when p = 1 or
//     (x + r1) % p == 0; it replaces E unconditionally, and E does not
//     reproduce on that visit;
//   - reproduction, only when E has no such entry: E `Reproduce` with
//     `ReproduceData a b c`, c != 0 and (x + r1) % c == 0; the seedling S =
//     seeds[r2 % n] of E's group; one radius R = a + (x + r3) % (b - a) (a when
//     a = b); on the hex ring at R, the first cell that is not a road, not
//     blocked (any object's ExtendedArea, cell flag bit 2), no house's door or
//     own cell, and whose water and nutrition fit S's ranges takes S (placing
//     replaces what was there).
//   Mushrooms (c = 0) and groups without seedlings (`trees`) never spread.
//
// The field keeps the current element of every placement, the map's and those
// added while the game runs (corpses, seedlings, sown grain; resource_add), so
// felling and picking change what is drawn (viewer_economy.odin applies the
// changes to the view) and what blocks the ground.

RESOURCE_NEXT_TAKE :: 2
RESOURCE_NEXT_WORK :: 4
RESOURCE_NEXT_GROW :: 1
RESOURCE_REMOVED :: -2
// The growth sweep runs every 2nd tick over width x height / 2000 cells
// (defaults of config growth.every_ticks and growth.cell_divisor).
GROWTH_SWEEP_EVERY_TICKS :: 2
GROWTH_SWEEP_CELL_DIVISOR :: 2000
// How many play-out elements a source's event 4 chain may pass before it lies.
MAX_RESOURCE_CHAIN :: 4
// The landscape Mode of a standing tree [V 0x455e68; research/production/
// wells_growth_planting.md 6.3].
RESOURCE_MODE_TREE :: 10

Resource_Change :: struct {
	placement: int,
	from, to:  int,
	// The placement is new (resource_add): the viewer adds it to the map.
	added:     bool,
}

Resource_Field :: struct {
	// Per placement: the element it shows now (-1 unknown, RESOURCE_REMOVED gone),
	// the walker who has claimed it (-1 none), the seconds until a falling
	// element lands, its cell, the next placement on the same cell (-1), and
	// whether the economy lists it among the resources.
	element:  [dynamic]i32,
	claimed:  [dynamic]i32,
	timer:    [dynamic]f32,
	x, y:     [dynamic]i32,
	cell_next: [dynamic]i32,
	listed:   [dynamic]bool,
	// The Mode that marks a lying good, by good Type; -1 for none.
	pile_mode: [GOOD_TYPES]int,
	// Per element: the good it lies as (-1), the good working it yields (-1),
	// its successors by event (-1 none, RESOURCE_REMOVED for "remove"), its
	// growth chance p, and its group's seedlings (seeds[seed_first ..][:seed_count]).
	lies_as:   []i8,
	yields:    []i8,
	// Per element: the good picked from it where it stands, -1 for none (a
	// full fruit tree gives food; resource_picks).
	picks:     []i8,
	next_take: []i32,
	next_work: []i32,
	next_grow: []i32,
	grow_value: []i32,
	seed_first: []i32,
	seed_count: []i32,
	seeds:      [dynamic]i32,
	// Placements whose element changed since the viewer last looked.
	changes:   [dynamic]Resource_Change,
	// Placements falling to their event 4 successor.
	timed:     [dynamic]int,
	// The growth sweep: the first placement on each cell (-1), the next cell a
	// run visits, the seconds counted towards the next run, its random state
	// and the runs so far.
	width, height: int,
	cell_head:    []i32,
	sweep_cursor: int,
	sweep_clock:  f64,
	random:       u32,
	sweep_runs:   int,
	// Seedlings placed by reproduction, and growth steps applied.
	spread:       int,
	grown:        int,
}

destroy_resource_field :: proc(field: ^Resource_Field) {
	delete(field.element)
	delete(field.claimed)
	delete(field.timer)
	delete(field.x)
	delete(field.y)
	delete(field.cell_next)
	delete(field.listed)
	delete(field.lies_as)
	delete(field.yields)
	delete(field.picks)
	delete(field.next_take)
	delete(field.next_work)
	delete(field.next_grow)
	delete(field.grow_value)
	delete(field.seed_first)
	delete(field.seed_count)
	delete(field.seeds)
	delete(field.changes)
	delete(field.timed)
	delete(field.cell_head)
	field^ = Resource_Field{}
}

@(private = "file")
resolve_next :: proc(set: ^Landscape_Set, element: ^Landscape_Element, kind: int) -> (next: i32, value: int) {
	for entry in element.next[:element.next_count] {
		if entry.kind != kind { continue }
		// Growth takes the first event 1 entry with p > 0 (0x405345).
		if kind == RESOURCE_NEXT_GROW && entry.value <= 0 { continue }
		if entry_name_equal(entry.name, "remove") { return RESOURCE_REMOVED, entry.value }
		index, found := find_landscape(set, entry.name)
		return found ? i32(index) : -1, entry.value
	}
	return -1, 0
}

// build_resource_tables reads the Mode of every good's piles, each element's
// successors and its group's seedlings.
build_resource_tables :: proc(field: ^Resource_Field, set: ^Landscape_Set, goods: ^Good_Set, allocator := context.allocator) {
	n := len(set.elements)
	field.lies_as = make([]i8, n, allocator)
	field.yields = make([]i8, n, allocator)
	field.next_take = make([]i32, n, allocator)
	field.next_work = make([]i32, n, allocator)
	field.next_grow = make([]i32, n, allocator)
	field.grow_value = make([]i32, n, allocator)
	field.seed_first = make([]i32, n, allocator)
	field.seed_count = make([]i32, n, allocator)
	field.seeds = make([dynamic]i32, allocator)
	field.changes = make([dynamic]Resource_Change, allocator)
	field.timed = make([dynamic]int, allocator)
	for &mode in field.pile_mode { mode = -1 }
	for &good in goods.goods {
		for pile in good.piles[:good.pile_count] {
			if index, found := find_landscape(set, pile.element); found {
				field.pile_mode[good.type] = set.elements[index].mode
				break
			}
		}
	}
	for &element, i in set.elements {
		field.lies_as[i] = -1
		for mode, good in field.pile_mode {
			if mode > 0 && mode == element.mode { field.lies_as[i] = i8(good); break }
		}
		field.next_take[i], _ = resolve_next(set, &element, RESOURCE_NEXT_TAKE)
		field.next_work[i], _ = resolve_next(set, &element, RESOURCE_NEXT_WORK)
		value: int
		field.next_grow[i], value = resolve_next(set, &element, RESOURCE_NEXT_GROW)
		field.grow_value[i] = i32(value)
	}
	// A source yields what its event 4 chain lands as, through elements that
	// only play out on the way (Mode 0, like a falling tree).
	for &element, i in set.elements {
		field.yields[i] = -1
		if field.lies_as[i] >= 0 || element.mode == 0 { continue }
		next := field.next_work[i]
		for _ in 0 ..< MAX_RESOURCE_CHAIN {
			if next < 0 { break }
			if field.lies_as[next] >= 0 { field.yields[i] = field.lies_as[next]; break }
			if set.elements[next].mode != 0 { break }
			next = field.next_work[next]
		}
	}
	// Each group's seedlings, in file order (group record +0x24/+0x28).
	for &element, i in set.elements {
		field.seed_first[i] = i32(len(field.seeds))
		if element.group == "" { continue }
		// Elements of one group share the list: reuse an earlier member's.
		shared := false
		for j in 0 ..< i {
			if entry_name_equal(set.elements[j].group, element.group) {
				field.seed_first[i], field.seed_count[i] = field.seed_first[j], field.seed_count[j]
				shared = true
				break
			}
		}
		if shared { continue }
		for &other, j in set.elements {
			if other.seedling && entry_name_equal(other.group, element.group) {
				append(&field.seeds, i32(j))
				field.seed_count[i] += 1
			}
		}
	}
	// A standing tree with an event 2 entry (a full fruit tree) is picked for
	// food where it stands: the fruit collector's work search takes ripe
	// berries or a Mode 10 tree with an event-2 entry (0x455e68), plays slot
	// 2002 (apples), and PickupApples carries 1 Food and applies event 2, so
	// the tree turns `fruit tree empty` [V; research/production/
	// wells_growth_planting.md 5, 6.3].
	field.picks = make([]i8, n, allocator)
	for &element, i in set.elements {
		field.picks[i] = -1
		if element.mode == RESOURCE_MODE_TREE && field.lies_as[i] < 0 && field.next_take[i] >= 0 { field.picks[i] = GOOD_FOOD }
	}
}

// resource_picks is the good a gatherer picks from a placement where it stands
// (a full fruit tree's food), -1 for none or while it falls.
resource_picks :: proc(field: ^Resource_Field, placement: int) -> int {
	element := field.element[placement]
	if element < 0 || int(element) >= len(field.picks) || field.timer[placement] > 0 { return -1 }
	return int(field.picks[element])
}

// resource_gives: element e gives the good to a gatherer: lying, worked or
// picked where it stands (a full fruit tree's food).
resource_gives :: proc(field: ^Resource_Field, e, good: int) -> bool {
	if e < 0 || e >= len(field.lies_as) || good < 0 { return false }
	if int(field.lies_as[e]) == good || int(field.yields[e]) == good { return true }
	return e < len(field.picks) && int(field.picks[e]) == good
}

// resource_pick picks a placement (resource_picks): one good, and the element
// follows its event 2 entry (a full fruit tree turns empty).
resource_pick :: proc(field: ^Resource_Field, placement: int) -> (good: int, ok: bool) {
	good = resource_picks(field, placement)
	if good < 0 { return -1, false }
	resource_set_element(field, placement, field.next_take[field.element[placement]])
	return good, true
}

// resource_seeds is an element's group's seedlings.
resource_seeds :: proc(field: ^Resource_Field, element: int) -> []i32 {
	if element < 0 || element >= len(field.seed_first) { return nil }
	first, count := int(field.seed_first[element]), int(field.seed_count[element])
	if count <= 0 || first + count > len(field.seeds) { return nil }
	return field.seeds[first:first + count]
}

// begin_resource_field takes the map's placements as they are.
begin_resource_field :: proc(field: ^Resource_Field, placements: []Landscape_Placement, element_for_name: []int, width, height: int, allocator := context.allocator) {
	n := len(placements)
	field.element = make([dynamic]i32, 0, n, allocator)
	field.claimed = make([dynamic]i32, 0, n, allocator)
	field.timer = make([dynamic]f32, 0, n, allocator)
	field.x = make([dynamic]i32, 0, n, allocator)
	field.y = make([dynamic]i32, 0, n, allocator)
	field.cell_next = make([dynamic]i32, 0, n, allocator)
	field.listed = make([dynamic]bool, 0, n, allocator)
	field.width, field.height = width, height
	field.cell_head = make([]i32, max(width * height, 0), allocator)
	for &head in field.cell_head { head = -1 }
	field.random = 0x2545f491
	for placement in placements {
		element := -1
		if int(placement.name_id) < len(element_for_name) { element = element_for_name[placement.name_id] }
		resource_append(field, int(placement.x), int(placement.y), i32(element))
	}
	// Placements on the same cell keep the map's order in the cell list.
	for &head in field.cell_head { head = -1 }
	for i := len(field.element) - 1; i >= 0; i -= 1 {
		cell := resource_cell(field, i)
		field.cell_next[i] = -1
		if cell < 0 { continue }
		field.cell_next[i] = field.cell_head[cell]
		field.cell_head[cell] = i32(i)
	}
}

@(private = "file")
resource_append :: proc(field: ^Resource_Field, x, y: int, element: i32) -> int {
	append(&field.element, element)
	append(&field.claimed, -1)
	append(&field.timer, 0)
	append(&field.x, i32(x))
	append(&field.y, i32(y))
	append(&field.cell_next, -1)
	append(&field.listed, false)
	index := len(field.element) - 1
	if cell := resource_cell(field, index); cell >= 0 {
		field.cell_next[index] = field.cell_head[cell]
		field.cell_head[cell] = i32(index)
	}
	return index
}

// resource_cell is a placement's cell index, row by row; -1 off the map.
resource_cell :: proc(field: ^Resource_Field, placement: int) -> int {
	x, y := int(field.x[placement]), int(field.y[placement])
	if x < 0 || y < 0 || x >= field.width || y >= field.height { return -1 }
	return y * field.width + x
}

// resource_at is the first placement on a cell that shows an element (-1 for
// none), and the first placement there at all (a removed one may be reused).
resource_at :: proc(field: ^Resource_Field, x, y: int) -> (live, any: int) {
	live, any = -1, -1
	if x < 0 || y < 0 || x >= field.width || y >= field.height || len(field.cell_head) == 0 { return }
	for p := field.cell_head[y * field.width + x]; p >= 0; p = field.cell_next[p] {
		if any < 0 { any = int(p) }
		if field.element[p] >= 0 && live < 0 { live = int(p) }
	}
	return
}

// resource_add places an element on a cell as a new placement and records it.
resource_add :: proc(field: ^Resource_Field, x, y, element: int) -> int {
	index := resource_append(field, x, y, i32(element))
	append(&field.changes, Resource_Change{placement = index, from = -1, to = element, added = true})
	return index
}

// resource_place puts an element on a cell, replacing what is there (0x41e190:
// placing removes any element on the cell). A placement already on the cell is
// reused, others there are removed; otherwise a new one is added.
resource_place :: proc(field: ^Resource_Field, x, y, element: int) -> int {
	live, any := resource_at(field, x, y)
	target := live >= 0 ? live : any
	if target < 0 { return resource_add(field, x, y, element) }
	for p := field.cell_head[y * field.width + x]; p >= 0; p = field.cell_next[p] {
		if int(p) != target && field.element[p] >= 0 { resource_set_element(field, int(p), RESOURCE_REMOVED) }
	}
	field.timer[target] = 0
	resource_set_element(field, target, i32(element))
	return target
}

// resource_good is the good a gatherer gets at a placement now: lying there
// (take), or after working it (work); -1 for none.
resource_good :: proc(field: ^Resource_Field, placement: int) -> (good: int, needs_work: bool) {
	element := field.element[placement]
	if element < 0 || field.timer[placement] > 0 { return -1, false }
	if field.lies_as[element] >= 0 { return int(field.lies_as[element]), false }
	if field.yields[element] >= 0 { return int(field.yields[element]), true }
	return -1, false
}

// resource_set_element changes what a placement shows and records it.
resource_set_element :: proc(field: ^Resource_Field, placement: int, element: i32) {
	from := field.element[placement]
	if from == element { return }
	field.element[placement] = element
	append(&field.changes, Resource_Change{placement = placement, from = int(from), to = int(element)})
}

// resource_work works a source: it turns into its event 4 successor. An element
// that only plays out on the way (a falling tree) shows its frames on the
// landscape clock (ANIMATION_FRAME_SECONDS) before it lands.
resource_work :: proc(field: ^Resource_Field, set: ^Landscape_Set, placement: int) -> bool {
	element := field.element[placement]
	if element < 0 || field.yields[element] < 0 { return false }
	next := field.next_work[element]
	if next < 0 && next != RESOURCE_REMOVED { return false }
	resource_set_element(field, placement, next)
	if next >= 0 && field.lies_as[next] < 0 && set.elements[next].mode == 0 {
		elements := max(set.elements[next].elements, 1)
		field.timer[placement] = f32(elements) * f32(ANIMATION_FRAME_SECONDS)
		append(&field.timed, placement)
	}
	return true
}

// resource_take takes one good lying at a placement and follows its event 2
// chain; an element without one is removed.
resource_take :: proc(field: ^Resource_Field, placement: int) -> (good: int, ok: bool) {
	element := field.element[placement]
	if element < 0 || field.lies_as[element] < 0 || field.timer[placement] > 0 { return -1, false }
	good = int(field.lies_as[element])
	next := field.next_take[element]
	if next == -1 { next = RESOURCE_REMOVED }
	resource_set_element(field, placement, next)
	return good, true
}

// Growth_Ground is what reproduction tests a ring cell against: the ground's
// water and nutrition, and the walk grid's roads, ExtendedArea covers and
// houses' special cells. A nil layer or grid skips that test (a bare field in
// tests).
Growth_Ground :: struct {
	layer:     ^Ground_Layer,
	grid:      ^Walk_Grid,
	landscape: ^Landscape_Set,
	// Per cell, houses' BaseAreas and ExtendedAreas (Economy.house_ground); nil
	// skips the test.
	house_ground: []u8,
	every_ticks:  int,
	cell_divisor: int,
}

// update_resource_field advances the field by `seconds`: falling elements count
// down and land on their event 4 successor, and the growth sweep runs every
// growth.every_ticks ticks.
update_resource_field :: proc(field: ^Resource_Field, seconds: f64, ground: Growth_Ground = {}) {
	for i := len(field.timed) - 1; i >= 0; i -= 1 {
		placement := field.timed[i]
		field.timer[placement] -= f32(seconds)
		if field.timer[placement] > 0 { continue }
		field.timer[placement] = 0
		unordered_remove(&field.timed, i)
		if element := field.element[placement]; element >= 0 {
			resource_set_element(field, placement, field.next_work[element])
		}
	}
	every := ground.every_ticks > 0 ? ground.every_ticks : GROWTH_SWEEP_EVERY_TICKS
	period := original_ticks_to_seconds(f64(every))
	field.sweep_clock += seconds
	for field.sweep_clock >= period - 1e-9 {
		field.sweep_clock -= period
		resource_growth_run(field, ground)
	}
}

// growth_sweep_cells is how many cells one run visits: width x height / 2000,
// integer division (0x4239a5).
growth_sweep_cells :: proc(width, height, divisor: int) -> int {
	return width * height / max(divisor, 1)
}

// growth_sweep_cells_per_second is the sweep's rate: one run of
// growth_sweep_cells every 2nd tick.
growth_sweep_cells_per_second :: proc(width, height: int) -> f64 {
	return f64(growth_sweep_cells(width, height, GROWTH_SWEEP_CELL_DIVISOR)) / original_ticks_to_seconds(GROWTH_SWEEP_EVERY_TICKS)
}

// growth_random is the sweep's own generator (xorshift, seeded per field).
@(private = "file")
growth_random :: proc(field: ^Resource_Field) -> int {
	field.random ~= field.random << 13
	field.random ~= field.random >> 17
	field.random ~= field.random << 5
	return int(field.random & 0x7fffffff)
}

// resource_growth_run is one run of the sweep (0x423993).
resource_growth_run :: proc(field: ^Resource_Field, ground: Growth_Ground) {
	total := field.width * field.height
	n := growth_sweep_cells(field.width, field.height, ground.cell_divisor > 0 ? ground.cell_divisor : GROWTH_SWEEP_CELL_DIVISOR)
	if total <= 0 || n <= 0 || len(field.cell_head) < total { return }
	field.sweep_runs += 1
	r1, r2, r3 := growth_random(field), growth_random(field), growth_random(field)
	for _ in 0 ..< min(n, total) {
		cell := field.sweep_cursor
		field.sweep_cursor = (field.sweep_cursor + 1) % total
		x, y := cell % field.width, cell / field.width
		for p := field.cell_head[cell]; p >= 0; p = field.cell_next[p] {
			placement := int(p)
			element := int(field.element[placement])
			if element < 0 || field.timer[placement] > 0 { continue }
			if next := field.next_grow[element]; next != -1 {
				// Growth, unconditional; no reproduction on this visit.
				chance := int(field.grow_value[element])
				if chance == 1 || (chance > 1 && (x + r1) % chance == 0) {
					// Our departure: a step whose grown form would stand on a
					// house's ground waits (growth_base_clear).
					if !growth_base_clear(ground, int(next), x, y) { continue }
					resource_set_element(field, placement, next)
					field.grown += 1
				}
				continue
			}
			resource_reproduce(field, ground, element, x, y, r1, r2, r3)
		}
	}
}

// resource_reproduce seeds one of the element's group's seedlings round (x, y)
// (0x423a8d..0x423bb5).
@(private = "file")
resource_reproduce :: proc(field: ^Resource_Field, ground: Growth_Ground, element, x, y, r1, r2, r3: int) {
	set := ground.landscape
	if set == nil || element >= len(set.elements) { return }
	source := &set.elements[element]
	c := source.reproduce_data[2]
	if !source.reproduce || c == 0 || (x + r1) % c != 0 { return }
	seeds := resource_seeds(field, element)
	if len(seeds) == 0 { return }
	seed := int(seeds[r2 % len(seeds)])
	a, b := source.reproduce_data[0], source.reproduce_data[1]
	radius := a
	if b > a { radius = a + (x + r3) % (b - a) }
	if radius <= 0 { return }
	for i in 0 ..< 6 * radius {
		cx, cy := hex_ring_cell(x, y, radius, i)
		if cx < 0 || cy < 0 || cx >= field.width || cy >= field.height { continue }
		if !growth_cell_fits(ground, &set.elements[seed], cx, cy) { continue }
		// Our departure: neither the seedling nor what it grows into may stand
		// on a house's ground (growth_base_clear).
		forms_fit := true
		form := seed
		for _ in 0 ..= MAX_RESOURCE_CHAIN {
			if form < 0 { break }
			if !growth_base_clear(ground, form, cx, cy) { forms_fit = false; break }
			form = int(field.next_grow[form])
		}
		if !forms_fit { continue }
		resource_place(field, cx, cy, seed)
		field.spread += 1
		return
	}
}

// growth_base_clear: no BaseArea cell of the element placed at x, y lies on a
// house's BaseArea or ExtendedArea. The original tests only the seedling's
// anchor cell and lets growth widen a plant's BaseArea anywhere [V 0x41e34f,
// docs/research/production/wells_growth_planting.md], so a tree beside a house
// could grow over its walkable ExtendedArea and shut the way to its door. We
// keep plants off a house's ground altogether [departure; asked for by the user].
growth_base_clear :: proc(ground: Growth_Ground, element, x, y: int) -> bool {
	set, grid := ground.landscape, ground.grid
	if set == nil || grid == nil || element < 0 || element >= len(set.elements) { return true }
	if len(ground.house_ground) != grid.width * grid.height { return true }
	for run in landscape_area(set, set.elements[element].base_area) {
		for offset_x in run.x ..< run.x + run.count {
			cx, cy := footprint_cell(x, y, offset_x, run.row)
			if !walk_grid_inside(grid, cx, cy) { continue }
			if ground.house_ground[cy * grid.width + cx] > 0 { return false }
		}
	}
	return true
}

// growth_cell_fits: a seedling may take the cell: on the map, not a road, not
// blocked by any ExtendedArea, no house's door or own cell, and water and
// nutrition in its ranges (0x423b2d..).
growth_cell_fits :: proc(ground: Growth_Ground, seed: ^Landscape_Element, x, y: int) -> bool {
	if grid := ground.grid; grid != nil {
		if !walk_grid_inside(grid, x, y) { return false }
		i := y * grid.width + x
		if grid.flags[i] & (WALK_ROAD | WALK_HOUSE | WALK_PLANNED) != 0 { return false }
		if len(grid.extended) > i && grid.extended[i] > 0 { return false }
	}
	if ground.layer != nil && !ground_fits(ground.layer, seed, x, y) { return false }
	return true
}
