// terrain_report summarises a map's terrain composition and can print the
// pattern of a single cell.
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("terrain_report.odin", "[map-file] [--cell X,Y]")
	maps, ok := p.open_archive(args.game, "data_m.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&maps)
	visuals, visuals_ok := p.open_archive(args.game, "data_v.lib")
	if !visuals_ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)
	terrain_bytes, _ := traditions.archive_read(&visuals, "data_v/ve_graphics/pattern1/patterndefs_normal.cif")
	terrain, terrain_error := traditions.parse_terrain(terrain_bytes)
	if terrain_error != .None { fmt.eprintln("terrain:", terrain_error); os.exit(1) }
	defer traditions.destroy_terrain(&terrain)
	indices := make([]int, 65536)
	defer delete(indices)
	for &index in indices { index = -1 }
	for pattern, i in terrain.patterns { indices[(pattern.set_id << 8) | pattern.id] = i }

	filter := ""
	cell_x, cell_y := -1, -1
	index := 0
	for index < len(args.rest) {
		switch args.rest[index] {
		case "--cell":
			index += 1
			comma := strings.index_byte(args.rest[index], ',')
			if comma <= 0 { os.exit(2) }
			if x, x_ok := strconv.parse_int(args.rest[index][:comma]); x_ok { cell_x = x }
			if y, y_ok := strconv.parse_int(args.rest[index][comma + 1:]); y_ok { cell_y = y }
		case:
			filter = strings.to_lower(args.rest[index], context.temp_allocator)
		}
		index += 1
	}

	width, depth := 0, 0
	for entry in maps.entries {
		if !traditions.extension_is(entry.name, ".map") { continue }
		if filter != "" && !strings.contains(strings.to_lower(entry.name, context.temp_allocator), filter) { continue }
		bytes, found := traditions.archive_read(&maps, entry.name)
		if !found { continue }
		parsed, map_error := traditions.parse_map(bytes)
		if map_error != .None { traditions.destroy_map(&parsed); continue }
		width, depth = int(parsed.width), int(parsed.depth)
		for chunk in parsed.chunks {
			if chunk.tag != "apem" { continue }
			layer, layer_error := traditions.decode_map_layer(chunk.payload)
			if layer_error != .None { break }
			groups := make(map[string]int)
			total := 0
			for at := 0; at + 1 < len(layer); at += 2 {
				key := int(traditions.read_u16(layer, at))
				if key == 0xffff { continue }
				total += 1
				pattern_index := key < len(indices) ? indices[key] : -1
				if pattern_index < 0 { groups["<unresolved>"] += 1; continue }
				groups[terrain.patterns[pattern_index].group] += 1
			}
			fmt.printfln("%s %dx%d cells=%d", entry.name, width, depth, total)
			for pass in 0 ..< 8 {
				best_name, best_count := "", 0
				for name, count in groups { if count > best_count { best_name, best_count = name, count } }
				if best_count == 0 { break }
				delete_key(&groups, best_name)
				fmt.printfln("   %-22s %7d  %5.1f%%", best_name, best_count, 100 * f32(best_count) / f32(max(total, 1)))
			}
			if cell_x >= 0 && cell_y >= 0 {
				cell := (cell_y / 2) * (width / 2) + cell_x / 2
				key := int(traditions.read_u16(layer, cell * 2))
				pattern_index := key < len(indices) ? indices[key] : -1
				if pattern_index >= 0 {
					pattern := terrain.patterns[pattern_index]
					fmt.printfln("   cell %d,%d set=%d id=%d %s group=%s", cell_x, cell_y, pattern.set_id, pattern.id, pattern.name, pattern.group)
				} else {
					fmt.printfln("   cell %d,%d unresolved key=%d", cell_x, cell_y, key)
				}
			}
			delete(layer)
			delete(groups)
			break
		}
		traditions.destroy_map(&parsed)
	}
}
