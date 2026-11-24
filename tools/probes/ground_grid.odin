// ground_grid measures which global ground grid the installed maps and missions were authored
// on. A placement cell (x, y) and a footprint offset (ox, oy) from it (landscapedefs.cif
// BaseArea / ExtendedArea, houses.cif EntryPoint) are projected under several candidate
// conventions, all in half-cell steps along a row (16 px at the in-game projection 14/32):
//
//   shape conventions:  h = 2(x + ox) + s*(y&1) + q*(oy&1)    row = y + oy
//     s = how far odd placement rows stand right of even ones (in half-steps: 2 = a whole cell,
//         the old map_cell_world; 1 = half a cell, the current map_cell_world and the original;
//         0; -1; -2)
//     q = +1 keeps the data's relative shape (odd offset rows half a step right), -1 mirrors it
//   D:                  h = 2(x + ox)                         row = y + oy  (offsets ignore parity)
//
// Two tiles on one row overlap fully when their h agree and by half when they differ by one;
// counts are in half-tile units (full = 2, half = 1). Only pairs of placements on rows of
// different parity tell the conventions apart; same-parity pairs are the noise floor.
//
// Tests: house BaseArea vs house BaseArea, house ring (ExtendedArea minus BaseArea) vs another
// house's BaseArea, door vs another house's BaseArea, mission creatures and landscape placements
// (anchor and declared BaseArea) vs house BaseArea, landscape BaseArea vs landscape BaseArea, and
// the left-right symmetry of same-element placements on adjacent rows. It also reports which
// relative shape each element's own areas are symmetric under, the row/column parity of every
// placement, and how much house anchors' terrain elevation differs (draw_house_ground used to
// lift all of a house's tiles by its anchor's elevation; it now lifts each corner by the terrain
// under it).
//
//   odin build tools/probes/ground_grid.odin -file -collection:traditions=src -out:test-tmp/ground_grid.exe
//   test-tmp/ground_grid.exe --game "D:/GOG Games/Cultures"
package main

import "core:fmt"
import "core:os"
import "core:strings"
import p "../probe"
import traditions "traditions:cultures"

Convention :: struct {
	name:  string,
	s, q:  int,
	index: bool,
}

CONVENTIONS := [?]Convention{
	{name = "A  odd rows +1/2, shape kept", s = 1, q = 1},
	{name = "C  odd rows -1/2, shape kept", s = -1, q = 1},
	{name = "old odd rows +1, shape kept ", s = 2, q = 1},
	{name = "Z  odd rows  0, shape kept  ", s = 0, q = 1},
	{name = "M  odd rows -1, shape kept  ", s = -2, q = 1},
	{name = "D  offsets ignore parity    ", index = true},
	{name = "A' odd rows +1/2, mirrored  ", s = 1, q = -1},
	{name = "C' odd rows -1/2, mirrored  ", s = -1, q = -1},
}
N_CONV :: len(CONVENTIONS)

Tile :: [2]int // row, h

tile_at :: proc(c: Convention, x, y, ox, oy: int) -> Tile {
	if c.index { return {y + oy, 2 * (x + ox)} }
	return {y + oy, 2 * (x + ox) + c.s * (y & 1) + c.q * (oy & 1)}
}

anchor_at :: proc(c: Convention, x, y: int) -> Tile { return tile_at(c, x, y, 0, 0) }

// Class of a pair by the row parities of its two placements: 0 even-even, 1 odd-odd, 2 mixed.
pair_class :: proc(y1, y2: int) -> int {
	a, b := y1 & 1, y2 & 1
	if a != b { return 2 }
	return a
}

Counts :: struct {
	weight: [3]int, // half-tile units per class
	pairs:  [3]int, // distinct (a, b) pairs touching, per class
}

Tests :: enum {
	Base_Base,
	Ring_Base,
	Door_Base,
	Creature_In_Base,
	Landscape_Anchor_In_Base,
	Landscape_Base_In_House_Base,
	Landscape_Base_Landscape_Base,
	Creature_In_Landscape_Odd_Row,
}
TEST_NAMES := [Tests]string{
	.Base_Base                     = "house Base x house Base",
	.Ring_Base                     = "house ring x other house Base",
	.Door_Base                     = "door in other house Base",
	.Creature_In_Base              = "mission creature in house Base",
	.Landscape_Anchor_In_Base      = "landscape anchor in house Base",
	.Landscape_Base_In_House_Base  = "landscape Base x house Base",
	.Landscape_Base_Landscape_Base = "landscape Base x landscape Base",
	.Creature_In_Landscape_Odd_Row = "mission creature on landscape Base tile of an odd offset row",
}

House :: struct {
	x, y:     int,
	base:     []traditions.Area_Run,
	extended: []traditions.Area_Run,
	has_door: bool,
	door_x, door_y: int,
}

Landscape_Item :: struct {
	x, y: int,
	base: []traditions.Area_Run,
	name_id: int,
}

totals: [N_CONV][Tests]Counts

// Pairs already counted for one test and convention, so `pairs` counts each pair once.
seen_pairs: map[[2]int]bool

Tile_Index :: map[Tile][dynamic]int

index_add :: proc(index: ^Tile_Index, tile: Tile, owner: int) {
	list, found := &index[tile]
	if !found {
		index[tile] = make([dynamic]int, context.temp_allocator)
		list = &index[tile]
	}
	append(list, owner)
}

// touch looks a tile up at h-1, h, h+1 and records every owner other than `self`.
touch :: proc(counts: ^Counts, index: ^Tile_Index, tile: Tile, self: int, self_y: int, owner_y: []int, symmetric: bool) {
	for d in -1 ..= 1 {
		list, found := index[{tile[0], tile[1] + d}]
		if !found { continue }
		for owner in list {
			if owner == self { continue }
			if symmetric && owner < self { continue }
			class := pair_class(self_y, owner_y[owner])
			counts.weight[class] += d == 0 ? 2 : 1
			key := [2]int{self, owner}
			if !seen_pairs[key] {
				seen_pairs[key] = true
				counts.pairs[class] += 1
			}
		}
	}
}

each_tile :: proc(runs: []traditions.Area_Run, out: ^[dynamic][2]int) {
	clear(out)
	for run in runs {
		for ox in run.x ..< run.x + run.count { append(out, [2]int{ox, run.row}) }
	}
}

lower :: proc(s: string) -> string { return strings.to_lower(s, context.temp_allocator) }

is_chain_name :: proc(name: string) -> bool {
	l := lower(name)
	return strings.contains(l, "fence") || strings.contains(l, "wall") || strings.contains(l, "palisade") || strings.contains(l, "stake")
}

main :: proc() {
	args := p.parse_args("ground_grid.odin", "")
	maps, ok := p.open_archive(args.game, "data_m.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&maps)
	visuals, visuals_ok := p.open_archive(args.game, "data_v.lib")
	if !visuals_ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)

	houses_set := traditions.House_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/houses/houses.cif"); found {
		if parsed, error := traditions.parse_houses(bytes); error == .None { houses_set = parsed }
	}
	defer traditions.destroy_house_set(&houses_set)
	landscape := traditions.Landscape_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif"); found {
		if parsed, error := traditions.parse_landscape(bytes); error == .None { landscape = parsed }
	}
	defer traditions.destroy_landscape_set(&landscape)
	if len(houses_set.houses) == 0 || len(landscape.elements) == 0 { fmt.eprintln("houses.cif or landscapedefs.cif missing"); os.exit(1) }

	// Which landscape elements declare ground at all, and are they house elements?
	house_elements := make(map[int]bool)
	for house in houses_set.houses {
		if !house.has_temp_landscape { continue }
		if index, found := traditions.find_landscape(&landscape, house.temp_landscape); found { house_elements[index] = true }
	}
	with_base, with_base_nonhouse, single_cell := 0, 0, 0
	for element, i in landscape.elements {
		if element.base_area.count == 0 { continue }
		with_base += 1
		if !house_elements[i] { with_base_nonhouse += 1 }
		runs := traditions.landscape_area(&landscape, element.base_area)
		cells := 0
		for run in runs { cells += run.count }
		if cells == 1 { single_cell += 1 }
	}
	fmt.printfln("ELEMENTS total=%d with_BaseArea=%d of_which_not_house=%d single_cell_base=%d house_elements=%d",
		len(landscape.elements), with_base, with_base_nonhouse, single_cell, len(house_elements))

	// Relative shape: for each element's area, the centre of every row in half-steps is
	// 2*first + count - 1 + q*(row&1). A left-right symmetric outline has one centre for all rows
	// under the right q. Count which q gives the smallest spread of row centres.
	shape_votes :: proc(set: ^traditions.Landscape_Set, house_elements: map[int]bool, houses: bool, extended: bool) -> (plus, minus, zero, tie, used: int) {
		for element, i in set.elements {
			if house_elements[i] != houses { continue }
			runs := traditions.landscape_area(set, extended ? element.extended_area : element.base_area)
			has_odd, has_even := false, false
			for run in runs { if run.row & 1 == 1 { has_odd = true } else { has_even = true } }
			if !has_odd || !has_even { continue }
			used += 1
			spread: [3]int // q = +1, -1, 0
			for q, qi in ([3]int{1, -1, 0}) {
				lo, hi := max(int), min(int)
				for run in runs {
					centre := 2 * run.x + run.count - 1 + q * (run.row & 1)
					lo = min(lo, centre); hi = max(hi, centre)
				}
				spread[qi] = hi - lo
			}
			switch {
			case spread[0] < spread[1] && spread[0] < spread[2]: plus += 1
			case spread[1] < spread[0] && spread[1] < spread[2]: minus += 1
			case spread[2] < spread[0] && spread[2] < spread[1]: zero += 1
			case: tie += 1
			}
		}
		return
	}
	for houses in ([2]bool{true, false}) {
		for extended in ([2]bool{false, true}) {
			plus, minus, zero, tie, used := shape_votes(&landscape, house_elements, houses, extended)
			fmt.printfln("SHAPE %s %s elements_with_odd_and_even_rows=%d best_q+1(odd rows +1/2 rel)=%d best_q-1(-1/2 rel)=%d best_q0(whole-step rows)=%d tie=%d",
				houses ? "house    " : "non-house", extended ? "ExtendedArea" : "BaseArea    ", used, plus, minus, zero, tie)
		}
	}

	parity_houses, parity_creatures, parity_landscape: [2][2]int
	// Adjacent-row neighbour histograms: [start row parity][dx + 4].
	sym_same, sym_chain: [2][9]int
	// [anchor row parity][offset row parity][k + 2]
	profile, profile_far: [2][2][5]int
	profile_items: [2]int
	scripts_parsed, scripts_missing, scripts_failed, maps_seen, maps_failed := 0, 0, 0, 0, 0
	houses_total, houses_unresolved, creatures_total, landscape_total, landscape_house_named := 0, 0, 0, 0, 0
	mixed_near_pairs := 0
	near_pairs, near_pairs_elev_differ, near_pairs_elev_off_row, near_elev_max, near_elev_sum := 0, 0, 0, 0, 0
	tiles_total, tiles_elev_differ, tiles_elev_max := 0, 0, 0

	for entry in maps.entries {
		if !traditions.extension_is(entry.name, ".map") { continue }
		free_all(context.temp_allocator)
		maps_seen += 1
		stem := entry.name[:len(entry.name) - 4]

		// Landscape layer of the map itself.
		items := make([dynamic]Landscape_Item, context.temp_allocator)
		cell_name := make(map[[2]int]int, allocator = context.temp_allocator)
		map_names: []string
		heights: []u8
		map_columns := 0
		if map_bytes, found := traditions.archive_read(&maps, entry.name); found {
			parsed, map_error := traditions.parse_map(map_bytes, context.temp_allocator)
			if map_error == .None {
				map_columns = int(parsed.width) / 2
				for chunk in parsed.chunks {
					if chunk.tag != "iehm" || !traditions.is_compressed_map_layer(chunk.payload) { continue }
					if layer, layer_error := traditions.decode_map_layer(chunk.payload, context.temp_allocator); layer_error == .None { heights = layer }
				}
				data, nall_error := traditions.map_landscape_data(&parsed, context.temp_allocator)
				if nall_error == .None {
					element_of := make([]int, len(data.names), context.temp_allocator)
					names := make([]string, len(data.names), context.temp_allocator)
					for name, i in data.names {
						names[i] = name
						element_of[i] = -1
						if index, found_element := traditions.find_landscape(&landscape, name); found_element { element_of[i] = index }
					}
					map_names = names
					for placement in data.placements {
						x, y := int(placement.x), int(placement.y)
						landscape_total += 1
						parity_landscape[x & 1][y & 1] += 1
						item := Landscape_Item{x = x, y = y, name_id = int(placement.name_id)}
						if e := element_of[placement.name_id]; e >= 0 {
							if house_elements[e] { landscape_house_named += 1 }
							item.base = traditions.landscape_area(&landscape, landscape.elements[e].base_area)
						}
						append(&items, item)
						cell_name[{x, y}] = int(placement.name_id)
					}
				} else { maps_failed += 1 }
			} else { maps_failed += 1 }
		}
		// Exclusion profile: other placements' anchors on this element's BaseArea run shifted by k.
		// The true index rule puts the dip at k = 0 relative to it.
		for item in items {
			has_odd, has_even := false, false
			for run in item.base { if run.row & 1 == 1 { has_odd = true } else { has_even = true } }
			if !has_odd || !has_even { continue }
			profile_items[item.y & 1] += 1
			for run in item.base {
				for k in -2 ..= 2 {
					for ox in run.x ..< run.x + run.count {
						if ox + k == 0 && run.row == 0 { continue }
						if _, found := cell_name[{item.x + ox + k, item.y + run.row}]; found {
							profile[item.y & 1][run.row & 1][k + 2] += 1
							if abs(run.row) >= 2 { profile_far[item.y & 1][run.row & 1][k + 2] += 1 }
						}
					}
				}
			}
		}
		// Symmetry of same-element neighbours on the next row.
		for item in items {
			for dx in -4 ..= 4 {
				other, found := cell_name[{item.x + dx, item.y + 1}]
				if !found { continue }
				if other == item.name_id { sym_same[item.y & 1][dx + 4] += 1 }
				if map_names != nil && is_chain_name(map_names[item.name_id]) && is_chain_name(map_names[other]) {
					sym_chain[item.y & 1][dx + 4] += 1
				}
			}
		}

		// Mission script: <map>_a.cif, else <map>.cif (tutorials).
		script_bytes, script_found := traditions.archive_read(&maps, fmt.tprintf("%s_a.cif", stem))
		if !script_found { script_bytes, script_found = traditions.archive_read(&maps, fmt.tprintf("%s.cif", stem)) }
		houses := make([dynamic]House, context.temp_allocator)
		creatures := make([dynamic][2]int, context.temp_allocator)
		if !script_found {
			scripts_missing += 1
		} else {
			mission, mission_error := traditions.parse_mission(script_bytes)
			if mission_error != .None {
				scripts_failed += 1
			} else {
				scripts_parsed += 1
				for placed in mission.houses {
					houses_total += 1
					index, found_house := traditions.find_house(&houses_set, placed.house_type)
					if !found_house || !houses_set.houses[index].has_temp_landscape { houses_unresolved += 1; continue }
					definition := houses_set.houses[index]
					element, found_element := traditions.find_landscape(&landscape, definition.temp_landscape)
					if !found_element { houses_unresolved += 1; continue }
					parity_houses[placed.x & 1][placed.y & 1] += 1
					append(&houses, House{
						x = placed.x, y = placed.y,
						base = traditions.landscape_area(&landscape, landscape.elements[element].base_area),
						extended = traditions.landscape_area(&landscape, landscape.elements[element].extended_area),
						has_door = definition.has_entry, door_x = definition.entry_x, door_y = definition.entry_y,
					})
				}
				for creature in mission.creatures {
					creatures_total += 1
					parity_creatures[creature.x & 1][creature.y & 1] += 1
					append(&creatures, [2]int{creature.x, creature.y})
				}
			}
			traditions.destroy_mission(&mission)
		}
		house_y := make([]int, len(houses), context.temp_allocator)
		for house, i in houses { house_y[i] = house.y }
		// Elevation: the old draw_house_ground lifted every tile by the house cell's elevation
		// offset; this measures how far apart neighbouring anchors' offsets are, in placement rows.
		elevation :: proc(heights: []u8, columns, x, y: int) -> int {
			vertex := (y / 2) * columns + x / 2
			if vertex < 0 || vertex >= len(heights) { return 0 }
			return traditions.terrain_elevation_offset(int(heights[vertex]))
		}
		for i in 0 ..< len(houses) {
			for j in i + 1 ..< len(houses) {
				if abs(houses[i].x - houses[j].x) > 16 || abs(houses[i].y - houses[j].y) > 16 { continue }
				if pair_class(houses[i].y, houses[j].y) == 2 { mixed_near_pairs += 1 }
				near_pairs += 1
				d := abs(elevation(heights, map_columns, houses[i].x, houses[i].y) - elevation(heights, map_columns, houses[j].x, houses[j].y))
				if d != 0 { near_pairs_elev_differ += 1 }
				if d % traditions.TERRAIN_HALF_HEIGHT != 0 { near_pairs_elev_off_row += 1 }
				near_elev_max = max(near_elev_max, d)
				near_elev_sum += d
			}
		}
		// Within one house: how far the tiles' own terrain elevation strays from the anchor's.
		for house in houses {
			anchor := elevation(heights, map_columns, house.x, house.y)
			for run in house.extended {
				for ox in run.x ..< run.x + run.count {
					tiles_total += 1
					d := abs(elevation(heights, map_columns, house.x + ox, house.y + run.row) - anchor)
					if d != 0 { tiles_elev_differ += 1 }
					tiles_elev_max = max(tiles_elev_max, d)
				}
			}
		}
		item_y := make([]int, len(items), context.temp_allocator)
		for item, i in items { item_y[i] = item.y }

		offsets := make([dynamic][2]int, context.temp_allocator)
		for c, ci in CONVENTIONS {
			base_index := make(Tile_Index, allocator = context.temp_allocator)
			for house, i in houses {
				each_tile(house.base, &offsets)
				for o in offsets { index_add(&base_index, tile_at(c, house.x, house.y, o[0], o[1]), i) }
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for house, i in houses {
				each_tile(house.base, &offsets)
				for o in offsets { touch(&totals[ci][.Base_Base], &base_index, tile_at(c, house.x, house.y, o[0], o[1]), i, house.y, house_y, true) }
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for house, i in houses {
				each_tile(house.extended, &offsets)
				for o in offsets {
					if traditions.area_contains(house.base, o[0], o[1]) { continue }
					touch(&totals[ci][.Ring_Base], &base_index, tile_at(c, house.x, house.y, o[0], o[1]), i, house.y, house_y, false)
				}
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for house, i in houses {
				if !house.has_door { continue }
				touch(&totals[ci][.Door_Base], &base_index, tile_at(c, house.x, house.y, house.door_x, house.door_y), i, house.y, house_y, false)
			}
			// Creatures and landscape items: owner ids are offset so they never equal a house id.
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for creature, k in creatures {
				for d in -1 ..= 1 {
					tile := anchor_at(c, creature[0], creature[1])
					list, found := base_index[{tile[0], tile[1] + d}]
					if !found { continue }
					for owner in list {
						class := pair_class(creature[1], house_y[owner])
						totals[ci][.Creature_In_Base].weight[class] += d == 0 ? 2 : 1
						key := [2]int{-1 - k, owner}
						if !seen_pairs[key] { seen_pairs[key] = true; totals[ci][.Creature_In_Base].pairs[class] += 1 }
					}
				}
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for item, k in items {
				tile := anchor_at(c, item.x, item.y)
				for d in -1 ..= 1 {
					list, found := base_index[{tile[0], tile[1] + d}]
					if !found { continue }
					for owner in list {
						class := pair_class(item.y, house_y[owner])
						totals[ci][.Landscape_Anchor_In_Base].weight[class] += d == 0 ? 2 : 1
						key := [2]int{-1 - k, owner}
						if !seen_pairs[key] { seen_pairs[key] = true; totals[ci][.Landscape_Anchor_In_Base].pairs[class] += 1 }
					}
				}
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for item, k in items {
				each_tile(item.base, &offsets)
				for o in offsets {
					tile := tile_at(c, item.x, item.y, o[0], o[1])
					for d in -1 ..= 1 {
						list, found := base_index[{tile[0], tile[1] + d}]
						if !found { continue }
						for owner in list {
							class := pair_class(item.y, house_y[owner])
							totals[ci][.Landscape_Base_In_House_Base].weight[class] += d == 0 ? 2 : 1
							key := [2]int{-1 - k, owner}
							if !seen_pairs[key] { seen_pairs[key] = true; totals[ci][.Landscape_Base_In_House_Base].pairs[class] += 1 }
						}
					}
				}
			}
			// Landscape vs landscape.
			land_index := make(Tile_Index, allocator = context.temp_allocator)
			for item, k in items {
				each_tile(item.base, &offsets)
				for o in offsets { index_add(&land_index, tile_at(c, item.x, item.y, o[0], o[1]), k) }
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for item, k in items {
				each_tile(item.base, &offsets)
				for o in offsets { touch(&totals[ci][.Landscape_Base_Landscape_Base], &land_index, tile_at(c, item.x, item.y, o[0], o[1]), k, item.y, item_y, true) }
			}
			// Creatures standing on a landscape element's BaseArea tile in an odd offset row (the
			// only tiles whose place the conventions move relative to their own anchor).
			odd_index := make(Tile_Index, allocator = context.temp_allocator)
			for item, k in items {
				each_tile(item.base, &offsets)
				for o in offsets { if o[1] & 1 == 1 { index_add(&odd_index, tile_at(c, item.x, item.y, o[0], o[1]), k) } }
			}
			seen_pairs = make(map[[2]int]bool, allocator = context.temp_allocator)
			for creature, k in creatures {
				tile := anchor_at(c, creature[0], creature[1])
				for d in -1 ..= 1 {
					list, found := odd_index[{tile[0], tile[1] + d}]
					if !found { continue }
					for owner in list {
						class := pair_class(creature[1], item_y[owner])
						totals[ci][.Creature_In_Landscape_Odd_Row].weight[class] += d == 0 ? 2 : 1
						key := [2]int{-1 - k, owner}
						if !seen_pairs[key] { seen_pairs[key] = true; totals[ci][.Creature_In_Landscape_Odd_Row].pairs[class] += 1 }
					}
				}
			}
		}
	}

	fmt.printfln("CORPUS maps=%d map_nall_failures=%d scripts_parsed=%d scripts_missing=%d scripts_failed=%d houses=%d houses_unresolved=%d creatures=%d landscape_placements=%d landscape_placements_named_as_house_element=%d mixed_parity_house_pairs_within_16=%d",
		maps_seen, maps_failed, scripts_parsed, scripts_missing, scripts_failed, houses_total, houses_unresolved, creatures_total, landscape_total, landscape_house_named, mixed_near_pairs)
	fmt.printfln("ELEVATION house pairs within 16 cells=%d anchor_elevation_differs=%d differs_by_non_multiple_of_%dpx_row=%d max_diff_px=%d mean_diff_px=%.2f",
		near_pairs, near_pairs_elev_differ, traditions.TERRAIN_HALF_HEIGHT, near_pairs_elev_off_row, near_elev_max, near_pairs > 0 ? f64(near_elev_sum) / f64(near_pairs) : 0)
	fmt.printfln("ELEVATION house ExtendedArea tiles=%d own_elevation_differs_from_anchor=%d max_diff_px=%d", tiles_total, tiles_elev_differ, tiles_elev_max)
	fmt.printfln("PARITY (x&1,y&1) houses ee=%d oe=%d eo=%d oo=%d", parity_houses[0][0], parity_houses[1][0], parity_houses[0][1], parity_houses[1][1])
	fmt.printfln("PARITY (x&1,y&1) creatures ee=%d oe=%d eo=%d oo=%d", parity_creatures[0][0], parity_creatures[1][0], parity_creatures[0][1], parity_creatures[1][1])
	fmt.printfln("PARITY (x&1,y&1) landscape ee=%d oe=%d eo=%d oo=%d", parity_landscape[0][0], parity_landscape[1][0], parity_landscape[0][1], parity_landscape[1][1])

	fmt.println()
	fmt.println("Overlap weights in half-tiles (full tile = 2, half-offset tile = 1) and touching pairs, split by row parity of the two placements: even-even | odd-odd | MIXED")
	for test in Tests {
		fmt.printfln("--- %s", TEST_NAMES[test])
		for c, ci in CONVENTIONS {
			t := totals[ci][test]
			fmt.printfln("  %s  weight ee=%7d oo=%7d MIXED=%7d   pairs ee=%6d oo=%6d MIXED=%6d", c.name, t.weight[0], t.weight[1], t.weight[2], t.pairs[0], t.pairs[1], t.pairs[2])
		}
	}

	fmt.println()
	fmt.println("Same-element placements on the next row, by dx = x(next) - x(this), dx = -4..4")
	fmt.println("World offset in half-steps from an even row to the odd row below is 2dx + s, from odd to even 2dx - s;")
	fmt.println("authored left-right symmetry centres even->odd at dx = -s/2 and odd->even at dx = +s/2.")
	print_hist :: proc(label: string, hist: [2][9]int) {
		for parity in 0 ..= 1 {
			total, moment := 0, 0
			for v, i in hist[parity] { total += v; moment += v * (i - 4) }
			mean := total > 0 ? f64(moment) / f64(total) : 0
			fmt.printfln("  %s %s  %v  n=%d mean_dx=%.3f", label, parity == 0 ? "even->odd" : "odd->even", hist[parity], total, mean)
		}
	}
	print_hist("same element", sym_same)
	print_hist("fence/wall  ", sym_chain)

	fmt.println()
	fmt.println("Exclusion profile: other anchors on a multi-row BaseArea run shifted by k = -2..2 (index units).")
	fmt.println("The minimum marks the index rule. Odd anchor, odd offset row: k=+1 means A, k=0 means D, k=-1 means the C' index rule.")
	fmt.printfln("  placements with BaseArea on both row parities: on even rows=%d on odd rows=%d", profile_items[0], profile_items[1])
	for anchor in 0 ..= 1 {
		for offset in 0 ..= 1 {
			fmt.printfln("  anchor row %s, offset row %s  k=-2..2 %v   rows |oy|>=2 only %v", anchor == 0 ? "even" : "odd ", offset == 0 ? "even" : "odd ", profile[anchor][offset], profile_far[anchor][offset])
		}
	}
}
