// placement_flags asks the map's per-cell layers (sfgm, 2ocm, rtsm) which absolute cells a
// landscape placement's BaseArea and ExtendedArea cover, to settle the index rule for footprint
// offsets on odd offset rows. A tile (ox, oy) of a placement at (x, y) is taken to be at
//   X = x + ox + delta   (delta only on odd offset rows),   Y = y + oy
// and each bit of each layer is counted at those cells for delta = -1, 0, +1, separately for
// placements on even and odd rows. Even offset rows need no delta and calibrate which bits the
// covered ground carries; on odd offset rows the right delta reproduces that rate.
//   Convention A:  delta = +1 for odd-row anchors, 0 for even-row anchors.
//   Convention D:  delta = 0 for both.
//
//   odin build tools/probes/placement_flags.odin -file -collection:traditions=src -out:test-tmp/placement_flags.exe
//   test-tmp/placement_flags.exe --game "D:/GOG Games/Cultures"
package main

import "core:fmt"
import "core:os"
import p "../probe"
import traditions "traditions:cultures"

N_BITS :: 32 // sfgm 0-7, 2ocm 8-15, rtsm 16-31

Rate :: struct {
	set:   [N_BITS]int,
	total: int,
}

add_cell :: proc(r: ^Rate, bits: u32) {
	r.total += 1
	for b in 0 ..< N_BITS { if bits & (1 << u32(b)) != 0 { r.set[b] += 1 } }
}

pct :: proc(r: ^Rate, b: int) -> f64 { return r.total > 0 ? 100 * f64(r.set[b]) / f64(r.total) : 0 }

baseline: Rate
// [area: 0 BaseArea, 1 ring = ExtendedArea minus BaseArea][anchor row parity]
even_rows: [2][2]Rate
odd_rows: [2][2][3]Rate // [area][anchor parity][delta + 1]
// The same, only for placements of house elements (an element some houses.cif entry names as
// its TempLandscape), and their count by anchor row parity.
house_even_rows: [2][2]Rate
house_odd_rows: [2][2][3]Rate
house_placements: [2]int

main :: proc() {
	args := p.parse_args("placement_flags.odin", "")
	maps, ok := p.open_archive(args.game, "data_m.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&maps)
	visuals, visuals_ok := p.open_archive(args.game, "data_v.lib")
	if !visuals_ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)
	landscape := traditions.Landscape_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif"); found {
		if parsed, error := traditions.parse_landscape(bytes); error == .None { landscape = parsed }
	}
	defer traditions.destroy_landscape_set(&landscape)
	if len(landscape.elements) == 0 { fmt.eprintln("landscapedefs.cif missing"); os.exit(1) }
	houses_set := traditions.House_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/houses/houses.cif"); found {
		if parsed, error := traditions.parse_houses(bytes); error == .None { houses_set = parsed }
	}
	defer traditions.destroy_house_set(&houses_set)
	house_elements := make(map[int]bool)
	defer delete(house_elements)
	for house in houses_set.houses {
		if !house.has_temp_landscape { continue }
		if index, found := traditions.find_landscape(&landscape, house.temp_landscape); found { house_elements[index] = true }
	}

	maps_used, placements_used := 0, 0
	for entry in maps.entries {
		if !traditions.extension_is(entry.name, ".map") { continue }
		free_all(context.temp_allocator)
		bytes, found := traditions.archive_read(&maps, entry.name)
		if !found { continue }
		parsed, error := traditions.parse_map(bytes, context.temp_allocator)
		if error != .None { continue }
		width, depth := int(parsed.width), int(parsed.depth)
		sfgm, ocm2, rtsm: []u8
		for chunk in parsed.chunks {
			if !traditions.is_compressed_map_layer(chunk.payload) { continue }
			decoded, e := traditions.decode_map_layer(chunk.payload, context.temp_allocator)
			if e != .None { continue }
			switch chunk.tag {
			case "sfgm": sfgm = decoded
			case "2ocm": ocm2 = decoded
			case "rtsm": rtsm = decoded
			}
		}
		if len(sfgm) != width * depth || len(ocm2) != width * depth || len(rtsm) != 2 * width * depth { continue }
		data, nall_error := traditions.map_landscape_data(&parsed, context.temp_allocator)
		if nall_error != .None { continue }
		maps_used += 1
		bits_at :: proc(sfgm, ocm2, rtsm: []u8, width, depth, x, y: int) -> (u32, bool) {
			if x < 0 || y < 0 || x >= width || y >= depth { return 0, false }
			i := y * width + x
			return u32(sfgm[i]) | u32(ocm2[i]) << 8 | u32(rtsm[2 * i]) << 16 | u32(rtsm[2 * i + 1]) << 24, true
		}
		for y in 0 ..< depth {
			for x in 0 ..< width {
				bits, _ := bits_at(sfgm, ocm2, rtsm, width, depth, x, y)
				add_cell(&baseline, bits)
			}
		}
		element_of := make([]int, len(data.names), context.temp_allocator)
		for name, i in data.names {
			element_of[i] = -1
			if index, found_element := traditions.find_landscape(&landscape, name); found_element { element_of[i] = index }
		}
		for placement in data.placements {
			e := element_of[placement.name_id]
			if e < 0 { continue }
			element := &landscape.elements[e]
			base := traditions.landscape_area(&landscape, element.base_area)
			extended := traditions.landscape_area(&landscape, element.extended_area)
			if len(base) == 0 && len(extended) == 0 { continue }
			placements_used += 1
			x, y := int(placement.x), int(placement.y)
			anchor := y & 1
			is_house := house_elements[e]
			if is_house { house_placements[anchor] += 1 }
			for area in 0 ..= 1 {
				runs := area == 0 ? base : extended
				for run in runs {
					for ox in run.x ..< run.x + run.count {
						if area == 1 && traditions.area_contains(base, ox, run.row) { continue }
						if run.row & 1 == 0 {
							if bits, inside := bits_at(sfgm, ocm2, rtsm, width, depth, x + ox, y + run.row); inside {
								add_cell(&even_rows[area][anchor], bits)
								if is_house { add_cell(&house_even_rows[area][anchor], bits) }
							}
							continue
						}
						for delta in -1 ..= 1 {
							if bits, inside := bits_at(sfgm, ocm2, rtsm, width, depth, x + ox + delta, y + run.row); inside {
								add_cell(&odd_rows[area][anchor][delta + 1], bits)
								if is_house { add_cell(&house_odd_rows[area][anchor][delta + 1], bits) }
							}
						}
					}
				}
			}
		}
	}

	fmt.printfln("maps used %d, placements with a BaseArea or ExtendedArea %d, cells %d", maps_used, placements_used, baseline.total)
	layer_name :: proc(b: int) -> (string, int) {
		switch {
		case b < 8: return "sfgm", b
		case b < 16: return "2ocm", b - 8
		}
		return "rtsm", b - 16
	}
	for area in 0 ..= 1 {
		fmt.printfln("=== %s   (percent of cells with the bit set; odd offset rows at delta -1 / 0 / +1)", area == 0 ? "BaseArea" : "ring (ExtendedArea minus BaseArea)")
		fmt.printfln("  tiles: even-row anchors even rows %d odd rows %d | odd-row anchors even rows %d odd rows %d",
			even_rows[area][0].total, odd_rows[area][0][1].total, even_rows[area][1].total, odd_rows[area][1][1].total)
		for b in 0 ..< N_BITS {
			base_rate := pct(&baseline, b)
			e0 := pct(&even_rows[area][0], b)
			e1 := pct(&even_rows[area][1], b)
			// Only bits whose rate on calibrated (even offset row) tiles departs from the map.
			if abs(e0 - base_rate) < 3 && abs(e1 - base_rate) < 3 { continue }
			name, bit := layer_name(b)
			fmt.printfln("  %s bit %d  map %5.1f | even anchor: even rows %5.1f odd rows %5.1f / %5.1f / %5.1f | odd anchor: even rows %5.1f odd rows %5.1f / %5.1f / %5.1f",
				name, bit, base_rate,
				e0, pct(&odd_rows[area][0][0], b), pct(&odd_rows[area][0][1], b), pct(&odd_rows[area][0][2], b),
				e1, pct(&odd_rows[area][1][0], b), pct(&odd_rows[area][1][1], b), pct(&odd_rows[area][1][2], b))
		}
	}
	fmt.printfln("=== house-element placements in map nall: on even rows %d, on odd rows %d (sfgm bits 0 and 2)", house_placements[0], house_placements[1])
	for area in 0 ..= 1 {
		for b in ([2]int{0, 2}) {
			fmt.printfln("  %s sfgm bit %d | even anchor: even rows %5.1f (n %d) odd rows %5.1f / %5.1f / %5.1f (n %d) | odd anchor: even rows %5.1f (n %d) odd rows %5.1f / %5.1f / %5.1f (n %d)",
				area == 0 ? "BaseArea" : "ring    ", b,
				pct(&house_even_rows[area][0], b), house_even_rows[area][0].total,
				pct(&house_odd_rows[area][0][0], b), pct(&house_odd_rows[area][0][1], b), pct(&house_odd_rows[area][0][2], b), house_odd_rows[area][0][1].total,
				pct(&house_even_rows[area][1], b), house_even_rows[area][1].total,
				pct(&house_odd_rows[area][1][0], b), pct(&house_odd_rows[area][1][1], b), pct(&house_odd_rows[area][1][2], b), house_odd_rows[area][1][1].total)
		}
	}
}
