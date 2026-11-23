// shadow_ranges reports landscape elements whose declared shadow frame range
// exceeds the sprites in their masked library, with reachable placement counts.
package main

import "core:fmt"
import "core:os"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("shadow_ranges.odin", "")
	maps, ok := p.open_archive(args.game, "data_m.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&maps)
	visuals, visuals_ok := p.open_archive(args.game, "data_v.lib")
	if !visuals_ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)
	landscape_bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif")
	if !found { os.exit(1) }
	landscape, landscape_error := traditions.parse_landscape(landscape_bytes)
	if landscape_error != .None { os.exit(1) }
	defer traditions.destroy_landscape_set(&landscape)
	cache := p.Library_Cache{archive = &visuals}
	cache.entries = make([dynamic]traditions.Named_Bmd)
	defer p.destroy(&cache)

	// Per element: declared range validity and reachable placement counts.
	reachable := make([]int, len(landscape.elements))
	defer delete(reachable)
	for entry in maps.entries {
		if !traditions.extension_is(entry.name, ".map") { continue }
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
			if element_index, found := traditions.find_landscape(&landscape, placements.names[id]); found {
				reachable[element_index] += 1
			}
		}
		delete(seen)
		traditions.destroy_landscape(&placements)
		traditions.destroy_map(&parsed)
	}

	overflowing, placements_affected := 0, 0
	for element, index in landscape.elements {
		if !element.has_graphics || element.masked_library == "" { continue }
		library, found := p.find(&cache, element.masked_library)
		if !found { continue }
		if !traditions.landscape_shadow_available(element.masked_library, len(library.sprites)) { continue }
		if traditions.landscape_frame_range_valid(element.first_shadow_bob, element.elements, len(library.sprites)) { continue }
		overflowing += 1
		placements_affected += reachable[index]
		fmt.printfln("%-28s packed %-24s masked %-24s shadowFirst=%d count=%d sprites=%d reachable=%d",
			element.name, element.packed_library, element.masked_library,
			element.first_shadow_bob, element.elements, len(library.sprites), reachable[index])
	}
	fmt.printfln("elements with shadow overflow=%d reachable placements=%d", overflowing, placements_affected)
}
