// mission_report lists the mission script data the viewer renders: map file,
// start position, placed houses with their landscape artwork, and creature
// counts per declared type.
package main

import "core:fmt"
import "core:os"
import "core:strings"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("mission_report.odin", "[map-file]")
	maps, ok := p.open_archive(args.game, "data_m.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&maps)
	visuals, visuals_ok := p.open_archive(args.game, "data_v.lib")
	if !visuals_ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)

	houses := traditions.House_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/houses/houses.cif"); found {
		if parsed, error := traditions.parse_houses(bytes); error == .None { houses = parsed }
	}
	defer traditions.destroy_house_set(&houses)
	landscape := traditions.Landscape_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif"); found {
		if parsed, error := traditions.parse_landscape(bytes); error == .None { landscape = parsed }
	}
	defer traditions.destroy_landscape_set(&landscape)
	creatures := traditions.Creature_Set{}
	if bytes, found := traditions.archive_read(&visuals, "data_v/ve_graphics/creatures/z_creature_descriptions.cif"); found {
		if parsed, error := traditions.parse_creatures(bytes); error == .None { creatures = parsed }
	}
	defer traditions.destroy_creature_set(&creatures)

	filter := ""
	if len(args.rest) > 0 { filter = strings.to_lower(args.rest[0], context.temp_allocator) }

	for entry in maps.entries {
		if !traditions.extension_is(entry.name, ".map") { continue }
		// Campaign missions are <map>_a.cif; free-play scenarios are <map>.cif.
		mission_name := fmt.tprintf("%s_a.cif", entry.name[:len(entry.name) - 4])
		bytes, found := traditions.archive_read(&maps, mission_name)
		if !found {
			mission_name = fmt.tprintf("%s.cif", entry.name[:len(entry.name) - 4])
			bytes, found = traditions.archive_read(&maps, mission_name)
		}
		if !found { continue }
		if filter != "" && !strings.contains(strings.to_lower(entry.name, context.temp_allocator), filter) { continue }
		mission, error := traditions.parse_mission(bytes)
		if error != .None {
			fmt.println(mission_name, "ERROR", error)
			traditions.destroy_mission(&mission)
			continue
		}
		fmt.println("===", entry.name, "->", mission.map_file, "scripts", mission.commands, "unmodelled", mission.unmodelled_commands)
		if mission.has_start_position {
			fmt.println("  StartPos", mission.start_x, mission.start_y)
		}
		type_counts := make(map[int]int)
		defer delete(type_counts)
		for creature in mission.creatures { type_counts[creature.creature_type] += 1 }
		for creature_type, count in type_counts {
			name := "<id beyond declared table>"
			if declared, ok := traditions.find_creature_type(&creatures, creature_type); ok { name = declared.name }
			fmt.println("  creature", creature_type, name, count)
		}
		for house in mission.houses {
			landscape_name := "<none>"
			if index, found := traditions.find_house(&houses, house.house_type); found {
				if houses.houses[index].has_temp_landscape { landscape_name = houses.houses[index].temp_landscape }
			}
			resolved := "-"
			if _, found := traditions.find_landscape(&landscape, landscape_name); found { resolved = "ok" } else { resolved = "MISSING" }
			fmt.println("  house", house.player, house.house_type, "at", house.x, house.y, "landscape", landscape_name, resolved)
		}
		traditions.destroy_mission(&mission)
	}
}
