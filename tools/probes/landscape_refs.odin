// landscape_refs validates every unique landscape placement name in the
// installed maps, and reports frame ranges that point past their library.
package main

import "core:fmt"
import "core:os"
import "core:strings"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("landscape_refs.odin", "[map-file-filter]")
	maps, ok := p.open_archive(args.game, "data_m.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&maps)
	visuals, visuals_ok := p.open_archive(args.game, "data_v.lib")
	if !visuals_ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)
	landscape_bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif")
	if !found { fmt.eprintln("missing landscapedefs.cif"); os.exit(1) }
	landscape, landscape_error := traditions.parse_landscape(landscape_bytes)
	if landscape_error != .None { fmt.eprintln("landscape:", landscape_error); os.exit(1) }
	defer traditions.destroy_landscape_set(&landscape)
	cache := p.Library_Cache{archive = &visuals}
	cache.entries = make([dynamic]traditions.Named_Bmd)
	defer p.destroy(&cache)

	filter := ""
	if len(args.rest) > 0 { filter = strings.to_lower(args.rest[0], context.temp_allocator) }
	total_names, unresolved, missing, overflows := 0, 0, 0, 0
	for entry in maps.entries {
		if !traditions.extension_is(entry.name, ".map") { continue }
		if filter != "" && !strings.contains(strings.to_lower(entry.name, context.temp_allocator), filter) { continue }
		bytes, found := traditions.archive_read(&maps, entry.name)
		if !found { continue }
		parsed, map_error := traditions.parse_map(bytes)
		if map_error != .None { traditions.destroy_map(&parsed); continue }
		placements, nall_error := traditions.map_landscape_data(&parsed)
		if nall_error != .None { traditions.destroy_map(&parsed); continue }
		seen := make([]bool, len(placements.names))
		for placement in placements.placements {
			id := int(placement.name_id)
			if id >= len(seen) || seen[id] { continue }
			seen[id] = true
			total_names += 1
			element_index, element_found := traditions.find_landscape(&landscape, placements.names[id])
			if !element_found {
				unresolved += 1
				fmt.println("UNRESOLVED", entry.name, placements.names[id])
				continue
			}
			element := landscape.elements[element_index]
			if !element.has_graphics { continue }
			if library, ok := p.find(&cache, element.packed_library); ok {
				if !traditions.landscape_frame_range_valid(element.first_bob, element.elements, len(library.sprites)) {
					overflows += 1
					fmt.println("PACKED RANGE", entry.name, element.name, element.first_bob, element.elements, len(library.sprites))
				}
			} else {
				missing += 1
				fmt.println("MISSING LIBRARY", entry.name, element.name, element.packed_library)
			}
			if element.masked_library == "" { continue }
			if library, ok := p.find(&cache, element.masked_library); ok {
				if traditions.landscape_shadow_available(element.masked_library, len(library.sprites)) &&
				   !traditions.landscape_frame_range_valid(element.first_shadow_bob, element.elements, len(library.sprites)) {
					overflows += 1
					fmt.println("SHADOW RANGE", entry.name, element.name, element.first_shadow_bob, element.elements, len(library.sprites))
				}
			} else {
				missing += 1
				fmt.println("MISSING SHADOW", entry.name, element.name, element.masked_library)
			}
		}
		delete(seen)
		traditions.destroy_landscape(&placements)
		traditions.destroy_map(&parsed)
	}
	fmt.printfln("landscape names=%d unresolved=%d missing=%d overflows=%d", total_names, unresolved, missing, overflows)
}
