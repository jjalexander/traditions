// house_footprints reports each house's door (houses.cif EntryPoint) and the ground its
// landscape element declares (landscapedefs.cif BaseArea, ExtendedArea, SpecialArea), and
// checks how they relate: whether every area line has the <first x> <row> <count> form,
// whether the BaseArea lies inside the ExtendedArea, and where the door falls.
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import p "../probe"
import traditions "traditions:cultures"

Vertex :: [2]int

Area :: struct {
	vertices: map[Vertex]bool,
	lines:    int,
	malformed: int,
}

field_value :: proc(section: ^traditions.Definition_Section, key: string) -> (string, bool) {
	for &field in section.fields {
		if traditions.entry_name_equal(field.key, key) && len(field.args) > 0 { return field.args[0], true }
	}
	return "", false
}

// collect_area reads `<key> <first x> <row> <count>` lines into a vertex set.
collect_area :: proc(section: ^traditions.Definition_Section, key: string) -> Area {
	area := Area{vertices = make(map[Vertex]bool)}
	for &field in section.fields {
		if !traditions.entry_name_equal(field.key, key) { continue }
		area.lines += 1
		if len(field.args) != 3 { area.malformed += 1; continue }
		first, a := strconv.parse_int(field.args[0])
		row, b := strconv.parse_int(field.args[1])
		count, c := strconv.parse_int(field.args[2])
		if !a || !b || !c || count < 0 { area.malformed += 1; continue }
		for x in first ..< first + count { area.vertices[{x, row}] = true }
	}
	return area
}

main :: proc() {
	args := p.parse_args("house_footprints.odin", "[house-name-filter]")
	filter := len(args.rest) > 0 ? args.rest[0] : ""
	visuals, ok := p.open_archive(args.game, "data_v.lib")
	if !ok { os.exit(1) }
	houses_bytes, houses_found := traditions.archive_read(&visuals, "data_v/ve_graphics/houses/houses.cif")
	landscape_bytes, landscape_found := traditions.archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif")
	if !houses_found || !landscape_found { fmt.eprintln("houses.cif or landscapedefs.cif missing"); os.exit(1) }
	houses, houses_error := traditions.parse_definition(houses_bytes)
	landscape, landscape_error := traditions.parse_definition(landscape_bytes)
	if houses_error != .None || landscape_error != .None { fmt.eprintln("could not parse the definitions"); os.exit(1) }

	elements := make(map[string]int)
	for &section, i in landscape.sections {
		// Names match without case, as the game's references do ("Hunter_Tent").
		if name, named := field_value(&section, "Name"); named { elements[strings.to_lower(name)] = i }
	}

	total, with_door, door_args_bad, unresolved, malformed := 0, 0, 0, 0, 0
	base_inside, door_in_base, door_in_ring, door_outside, with_special, special_in_ring := 0, 0, 0, 0, 0, 0
	fmt.println("house | element | door | base | extended | ring | special | door in")
	for &section in houses.sections {
		name, named := field_value(&section, "Name")
		if !named { continue }
		if filter != "" && name != filter { continue }
		total += 1
		element_name, has_element := field_value(&section, "TempLandscape")
		index, resolved := elements[strings.to_lower(element_name, context.temp_allocator)]
		if !has_element || !resolved {
			unresolved += 1
			fmt.printfln("%s | %s | unresolved element", name, has_element ? element_name : "(no TempLandscape)")
			continue
		}
		element := &landscape.sections[index]
		base := collect_area(element, "BaseArea")
		extended := collect_area(element, "ExtendedArea")
		special := collect_area(element, "SpecialArea")
		malformed += base.malformed + extended.malformed + special.malformed
		inside := true
		for vertex in base.vertices { if !extended.vertices[vertex] { inside = false } }
		if inside { base_inside += 1 }
		ring := len(extended.vertices) - len(base.vertices)
		if len(special.vertices) > 0 {
			with_special += 1
			all_in_ring := true
			for vertex in special.vertices { if base.vertices[vertex] || !extended.vertices[vertex] { all_in_ring = false } }
			if all_in_ring { special_in_ring += 1 }
		}
		door_text := "-"
		place := "-"
		for &field in section.fields {
			if !traditions.entry_name_equal(field.key, "EntryPoint") { continue }
			with_door += 1
			if len(field.args) != 2 { door_args_bad += 1; break }
			x, xa := strconv.parse_int(field.args[0])
			y, ya := strconv.parse_int(field.args[1])
			if !xa || !ya { door_args_bad += 1; break }
			door_text = fmt.tprintf("%d,%d", x, y)
			switch {
			case base.vertices[{x, y}]: place = "base"; door_in_base += 1
			case extended.vertices[{x, y}]: place = "ring"; door_in_ring += 1
			case: place = "outside"; door_outside += 1
			}
			break
		}
		fmt.printfln("%s | %s | %s | %d | %d | %d | %d | %s", name, element_name, door_text, len(base.vertices), len(extended.vertices), ring, len(special.vertices), place)
		// With a filter, print the raw area lines too.
		if filter != "" {
			for &field in element.fields {
				for key in ([]string{"BaseArea", "ExtendedArea", "SpecialArea"}) {
					if traditions.entry_name_equal(field.key, key) { fmt.printfln("  %s %v", key, field.args[:]) }
				}
			}
		}
	}
	fmt.printfln("SUMMARY houses=%d unresolved_elements=%d with_door=%d door_bad_args=%d malformed_area_lines=%d base_inside_extended=%d door_in_base=%d door_in_ring=%d door_outside=%d with_special=%d special_all_in_ring=%d",
		total, unresolved, with_door, door_args_bad, malformed, base_inside, door_in_base, door_in_ring, door_outside, with_special, special_in_ring)
}
