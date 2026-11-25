package cultures

import "core:slice"

// Resources are landscape placements a gatherer takes goods from. The data ties
// them to goods through the landscape `Mode`:
//
// - Every good's piles (goods.cif `Gfx` elements) share one Mode, which marks
//   any element lying there as that good: 13 stone, 11 wood, 35 food, 34 clay,
//   38 iron ore, 54 gold ore, 33 grain, and so on [D: each good's five pile
//   elements carry the same Mode, and no two goods share one; table 0x4aa9a8].
//   A felled tree's pieces ("pine 01a on ground", "ast01") are Mode 11, a
//   cracked stone Mode 13, a ripe berry bush ("berry 01a 03") Mode 35.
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
// - **Growth sweep** (0x42397b): every 2nd tick it visits width x height / 2000
//   cells from a moving cursor, so the whole map every 4000 ticks (332 s). The
//   field visits the same cells per second, spread over the sim steps. An
//   element with an event 1 entry advances on a visit when p <= 1, otherwise
//   with chance 1/p (`(x + random) % p == 0`, 0x423a54). Grain ripens in three
//   visits; a picked berry bush needs about 13.
// - Reproduction (`Reproduce`, `ReproduceData`: trees seeding round
//   themselves) is not modelled, so forests do not spread.
//
// The field keeps the current element of every placement the map has, so
// felling and picking change what is drawn (viewer_economy.odin applies the
// changes to the view) and what blocks the ground.

RESOURCE_NEXT_TAKE :: 2
RESOURCE_NEXT_WORK :: 4
RESOURCE_NEXT_GROW :: 1
RESOURCE_REMOVED :: -2
// The growth sweep runs every 2nd tick over width x height / 2000 cells.
GROWTH_SWEEP_EVERY_TICKS :: 2
GROWTH_SWEEP_CELL_DIVISOR :: 2000
// How many play-out elements a source's event 4 chain may pass before it lies.
MAX_RESOURCE_CHAIN :: 4

Resource_Change :: struct {
	placement: int,
	from, to:  int,
}

Resource_Field :: struct {
	// Per placement: the element it shows now (-1 unknown, RESOURCE_REMOVED gone),
	// the walker who has claimed it (-1 none) and the seconds until a falling
	// element lands.
	element:  []i32,
	claimed:  []i32,
	timer:    []f32,
	x, y:     []i32,
	// The Mode that marks a lying good, by good Type; -1 for none.
	pile_mode: [GOOD_TYPES]int,
	// Per element: the good it lies as (-1), the good working it yields (-1),
	// and its successors by event (-1 none, RESOURCE_REMOVED for "remove").
	lies_as:   []i8,
	yields:    []i8,
	next_take: []i32,
	next_work: []i32,
	next_grow: []i32,
	grow_value: []i32,
	// Placements whose element changed since the viewer last looked.
	changes:   [dynamic]Resource_Change,
	// Placements falling to their event 4 successor.
	timed:     [dynamic]int,
	// The growth sweep: placements by cell, the next cell and placement it
	// visits, the cells due but not yet visited, and its random state.
	width, height: int,
	order:        []i32,
	sweep_cursor: int,
	sweep_next:   int,
	sweep_due:    f64,
	random:       u32,
}

destroy_resource_field :: proc(field: ^Resource_Field) {
	delete(field.element)
	delete(field.claimed)
	delete(field.timer)
	delete(field.x)
	delete(field.y)
	delete(field.lies_as)
	delete(field.yields)
	delete(field.next_take)
	delete(field.next_work)
	delete(field.next_grow)
	delete(field.grow_value)
	delete(field.changes)
	delete(field.timed)
	delete(field.order)
	field^ = Resource_Field{}
}

@(private = "file")
resolve_next :: proc(set: ^Landscape_Set, element: ^Landscape_Element, kind: int) -> (next: i32, value: int) {
	for entry in element.next[:element.next_count] {
		if entry.kind != kind { continue }
		if entry_name_equal(entry.name, "remove") { return RESOURCE_REMOVED, entry.value }
		index, found := find_landscape(set, entry.name)
		return found ? i32(index) : -1, entry.value
	}
	return -1, 0
}

// build_resource_tables reads the Mode of every good's piles and each element's
// successors.
build_resource_tables :: proc(field: ^Resource_Field, set: ^Landscape_Set, goods: ^Good_Set, allocator := context.allocator) {
	n := len(set.elements)
	field.lies_as = make([]i8, n, allocator)
	field.yields = make([]i8, n, allocator)
	field.next_take = make([]i32, n, allocator)
	field.next_work = make([]i32, n, allocator)
	field.next_grow = make([]i32, n, allocator)
	field.grow_value = make([]i32, n, allocator)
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
}

// begin_resource_field takes the map's placements as they are.
begin_resource_field :: proc(field: ^Resource_Field, placements: []Landscape_Placement, element_for_name: []int, width, height: int, allocator := context.allocator) {
	n := len(placements)
	field.element = make([]i32, n, allocator)
	field.claimed = make([]i32, n, allocator)
	field.timer = make([]f32, n, allocator)
	field.x = make([]i32, n, allocator)
	field.y = make([]i32, n, allocator)
	field.order = make([]i32, n, allocator)
	field.width, field.height = width, height
	field.random = 0x2545f491
	keys := make([]u64, n, context.temp_allocator)
	for placement, i in placements {
		element := -1
		if int(placement.name_id) < len(element_for_name) { element = element_for_name[placement.name_id] }
		field.element[i] = i32(element)
		field.claimed[i] = -1
		field.x[i], field.y[i] = i32(placement.x), i32(placement.y)
		keys[i] = u64(max(resource_cell(field, i), 0)) << 32 | u64(i)
	}
	slice.sort(keys)
	for key, i in keys { field.order[i] = i32(key & 0xffffffff) }
}

// resource_cell is a placement's cell index, row by row.
resource_cell :: proc(field: ^Resource_Field, placement: int) -> int {
	return int(field.y[placement]) * field.width + int(field.x[placement])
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

// update_resource_field advances the field by `seconds`: falling elements count
// down and land on their event 4 successor, and the growth sweep moves on.
update_resource_field :: proc(field: ^Resource_Field, seconds: f64) {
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
	resource_growth_sweep(field, seconds)
}

// growth_sweep_cells_per_second is the original's sweep rate: width x height /
// 2000 cells (integer division, at least one) every 2nd tick.
growth_sweep_cells_per_second :: proc(width, height: int) -> f64 {
	visit := max(width * height / GROWTH_SWEEP_CELL_DIVISOR, 1)
	return f64(visit) / original_ticks_to_seconds(GROWTH_SWEEP_EVERY_TICKS)
}

// resource_growth_sweep visits the cells that came due in `seconds`.
resource_growth_sweep :: proc(field: ^Resource_Field, seconds: f64) {
	total := field.width * field.height
	if total <= 0 || len(field.order) == 0 { return }
	field.sweep_due += growth_sweep_cells_per_second(field.width, field.height) * seconds
	cells := int(field.sweep_due)
	if cells <= 0 { return }
	field.sweep_due -= f64(cells)
	end := field.sweep_cursor + min(cells, total)
	if end >= total {
		resource_sweep_to(field, total)
		field.sweep_next = 0
		end -= total
	}
	resource_sweep_to(field, end)
	field.sweep_cursor = end
}

@(private = "file")
resource_sweep_to :: proc(field: ^Resource_Field, end_cell: int) {
	for field.sweep_next < len(field.order) {
		placement := int(field.order[field.sweep_next])
		if resource_cell(field, placement) >= end_cell { break }
		field.sweep_next += 1
		element := field.element[placement]
		if element < 0 || field.next_grow[element] == -1 || field.claimed[placement] >= 0 || field.timer[placement] > 0 { continue }
		p := int(field.grow_value[element])
		if p > 1 {
			field.random ~= field.random << 13
			field.random ~= field.random >> 17
			field.random ~= field.random << 5
			if (int(field.x[placement]) + int(field.random % 0x8000)) % p != 0 { continue }
		}
		resource_set_element(field, placement, field.next_grow[element])
	}
}
