package cultures

Landscape_Error :: enum {
	None,
	Invalid_Definition,
	Unknown_Section,
	Unknown_Field,
	Missing_Field,
	Invalid_Field,
	Invalid_Value,
	Duplicate_Name,
}

Landscape_Element :: struct {
	name: string,
	mode: int,
	packed_library: string,
	masked_library: string,
	first_bob: int,
	elements: int,
	first_shadow_bob: int,
	has_first_shadow_bob: bool,
	remap_name: string,
	remap_disable: int,
	shading_factor: int,
	has_graphics: bool,
	// The ground the element covers (`BaseArea`) and that ground plus the ring kept clear
	// round it (`ExtendedArea`), as ranges of the set's area_runs.
	base_area:     Area_Range,
	extended_area: Area_Range,
	// `AddNextLandscape <kind> "<element>" <value>`: what the element turns into.
	// Read from the chains (resources.odin): kind 4 when it is worked or its
	// animation ends (a tree falls, a stone cracks, a falling tree lands), kind 2
	// when a good is taken from it (a log loses a piece, the last becomes
	// "remove"), kind 1 when it grows on its own after `value` [D landscapedefs].
	next:          [MAX_LANDSCAPE_NEXT]Landscape_Next,
	next_count:    int,
	// `Energy`: 1000 on berry bushes, 700 on meadows, 200 and 10 on fruit; kept
	// unread.
	energy:        int,
	// `MotivateReligion`: what one prayer event at a house drawn by this element
	// adds (type +0x42; temple and headquarters 50, graveyard 100 [D]; needs.odin).
	motivate_religion: int,
	// `GroupName`: the group whose `Seedling` elements reproduction and sowing
	// place (group record 0x405385, research/production/wells_growth_planting.md 4).
	group:             string,
	// `FlagSet` values ORed (+0x29): 2 marks an element a corpse or a sown seed
	// may replace (grass, berries, cadavers; 0x455ff4, damage.md death).
	flag_set:          int,
	// `Seedling`: one of its group's seedlings. `Reproduce` (+0x48 bit 1) and
	// `ReproduceData a b c` (+0x49..+0x4b): it seeds one of its group's seedlings
	// on the hex ring at a + (x + r3) % (b - a), with chance 1/c a sweep visit.
	seedling:          bool,
	reproduce:         bool,
	reproduce_data:    [3]int,
	// `WaterNecessity`/`WaterLimit` (+0x44/+0x45) and `NutritionalNecessity`/
	// `NutritionalLimit` (+0x46/+0x47): the ground's water and nutrition a
	// seedling of this element accepts; a missing key is 0 (records are zeroed,
	// 0x404307).
	water_necessity:       int,
	water_limit:           int,
	nutritional_necessity: int,
	nutritional_limit:     int,
}

// Landscape Mode of a lying cadaver piece (good_cadaver_*; animal_trades.md 3.1).
LANDSCAPE_MODE_CADAVER :: 31
// Landscape Mode of a standing tree (the scout's burning, wells_growth_planting.md 6.5).
LANDSCAPE_MODE_TREE :: 10
// Landscape Mode of ripe grain (the farmer's harvest, 0x455fd3).
LANDSCAPE_MODE_RIPE_GRAIN :: 22
// FlagSet 2: a corpse or a sown seed may replace the element.
LANDSCAPE_FLAG_REPLACEABLE :: 2

MAX_LANDSCAPE_NEXT :: 4

Landscape_Next :: struct {
	kind:  int,
	name:  string,
	value: int,
}

// Area_Run is one `BaseArea` or `ExtendedArea` line: `count` vertices from x along row,
// as offsets from the placement cell [A] (CULTURES_HOUSE_FORMAT.md).
Area_Run :: struct {
	x, row, count: int,
}

Area_Range :: struct {
	first, count: int,
}

Landscape_Set :: struct {
	definition: Definition,
	elements: [dynamic]Landscape_Element,
	area_runs: [dynamic]Area_Run,
}

// landscape_area returns an element's runs for one area.
landscape_area :: proc(set: ^Landscape_Set, area: Area_Range) -> []Area_Run {
	if area.first < 0 || area.count <= 0 || area.first + area.count > len(set.area_runs) { return nil }
	return set.area_runs[area.first:area.first + area.count]
}

// area_contains reports whether runs cover the vertex (x, row).
area_contains :: proc(runs: []Area_Run, x, row: int) -> bool {
	for run in runs {
		if run.row == row && x >= run.x && x < run.x + run.count { return true }
	}
	return false
}

@(private = "file")
collect_area_runs :: proc(set: ^Landscape_Set, section: ^Definition_Section, key: string) -> (Area_Range, bool) {
	area := Area_Range{first = len(set.area_runs)}
	for &field in section.fields {
		if field.key != key { continue }
		if len(field.args) != 3 { return {}, false }
		x, x_ok := definition_integer(field.args[0])
		row, row_ok := definition_integer(field.args[1])
		count, count_ok := definition_integer(field.args[2])
		if !x_ok || !row_ok || !count_ok || count < 0 { return {}, false }
		append(&set.area_runs, Area_Run{x = x, row = row, count = count})
		area.count += 1
	}
	return area, true
}

landscape_field_known :: proc(key: string) -> bool {
	switch key {
	case "Name", "GroupName", "Mode", "FlagSet", "FirstBob", "Elements", "BobLibs",
	     "RemapDisable", "RemapName", "ShadingFactor", "BaseArea", "ExtendedArea",
	     "SpecialArea", "SoundName", "FirstShadowBob", "MotivateReligion",
	     "AddNextLandscape", "WaterNecessity", "NutritionalNecessity", "WaterLimit",
	     "NutritionalLimit", "Reproduce", "ReproduceData", "Energy", "Seedling",
	     "ShadowRemapName", "HighColorShadingMode", "MotivateCulture":
		return true
	}
	return false
}

landscape_int_field :: proc(section: ^Definition_Section, key: string, required: bool, default_value: int) -> (int, bool) {
	args, present := definition_arguments(section, key)
	if !present {
		return default_value, !required
	}
	if len(args) != 1 {
		return 0, false
	}
	return definition_integer(args[0])
}

build_landscape_element :: proc(section: ^Definition_Section) -> (Landscape_Element, Landscape_Error) {
	element: Landscape_Element
	valid: bool
	element.name, valid = definition_required_string(section, "Name")
	if !valid { return Landscape_Element{}, .Missing_Field }
	element.mode, valid = landscape_int_field(section, "Mode", true, 0)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	element.first_bob, valid = landscape_int_field(section, "FirstBob", false, 0)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	element.elements, valid = landscape_int_field(section, "Elements", false, 0)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	_, element.has_graphics = definition_arguments(section, "FirstBob")
	if element.has_graphics {
		args, ok := definition_required_arguments(section, "BobLibs", 2)
		if !ok || element.elements <= 0 || element.first_bob < 0 {
			return Landscape_Element{}, .Invalid_Value
		}
		element.packed_library = args[0]
		element.masked_library = args[1]
		// Empty library names declare no artwork. The installed `ambient wind`
		// and `ambient water` entries carry FirstBob/BobLibs but name empty
		// libraries, so they are sound-only ambient emitters rather than
		// graphical elements with missing sprites.
		if element.packed_library == "" { element.has_graphics = false }
		element.remap_disable, valid = landscape_int_field(section, "RemapDisable", true, 0)
		if !valid { return Landscape_Element{}, .Invalid_Field }
	}
	element.first_shadow_bob, valid = landscape_int_field(section, "FirstShadowBob", false, element.first_bob)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	_, element.has_first_shadow_bob = definition_arguments(section, "FirstShadowBob")
	element.remap_name, _ = definition_optional_string(section, "RemapName")
	element.shading_factor, valid = landscape_int_field(section, "ShadingFactor", false, 255)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	if element.first_shadow_bob < 0 || element.shading_factor < 0 || element.shading_factor > 255 {
		return Landscape_Element{}, .Invalid_Value
	}
	element.energy, valid = landscape_int_field(section, "Energy", false, 0)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	element.motivate_religion, valid = landscape_int_field(section, "MotivateReligion", false, 0)
	if !valid { return Landscape_Element{}, .Invalid_Field }
	element.group, _ = definition_optional_string(section, "GroupName")
	water_fields := [4]string{"WaterNecessity", "WaterLimit", "NutritionalNecessity", "NutritionalLimit"}
	water_values: [4]int
	for key, i in water_fields {
		water_values[i], valid = landscape_int_field(section, key, false, 0)
		if !valid { return Landscape_Element{}, .Invalid_Field }
	}
	element.water_necessity, element.water_limit = water_values[0], water_values[1]
	element.nutritional_necessity, element.nutritional_limit = water_values[2], water_values[3]
	for field in section.fields {
		switch field.key {
		case "FlagSet":
			for arg in field.args {
				if value, ok := definition_integer(arg); ok && value > 0 { element.flag_set |= value }
			}
		case "Seedling":
			element.seedling = true
		case "Reproduce":
			element.reproduce = true
		case "ReproduceData":
			// Three bytes (+0x49..+0x4b); a malformed line leaves them 0, so the
			// element does not reproduce (c = 0, 0x423a9a).
			if len(field.args) != 3 { continue }
			data: [3]int
			ok := true
			for arg, i in field.args {
				value, value_ok := definition_integer(arg)
				if !value_ok || value < 0 || value > 255 { ok = false; break }
				data[i] = value
			}
			if ok { element.reproduce_data = data }
		}
	}
	for field in section.fields {
		if field.key != "AddNextLandscape" { continue }
		if len(field.args) != 3 || element.next_count >= MAX_LANDSCAPE_NEXT { return Landscape_Element{}, .Invalid_Field }
		kind, kind_ok := definition_integer(field.args[0])
		value, value_ok := definition_integer(field.args[2])
		if !kind_ok || !value_ok || field.args[1] == "" { return Landscape_Element{}, .Invalid_Field }
		element.next[element.next_count] = Landscape_Next{kind = kind, name = field.args[1], value = value}
		element.next_count += 1
	}
	return element, .None
}

definition_optional_string :: proc(section: ^Definition_Section, key: string) -> (string, bool) {
	args, ok := definition_arguments(section, key)
	if !ok || len(args) != 1 { return "", false }
	return args[0], true
}

parse_landscape :: proc(data: []u8, allocator := context.allocator) -> (Landscape_Set, Landscape_Error) {
	result: Landscape_Set
	success := false
	defer if !success { destroy_landscape_set(&result) }
	definition, error := parse_definition(data, allocator)
	if error != .None { return Landscape_Set{}, .Invalid_Definition }
	result.definition = definition
	result.elements = make([dynamic]Landscape_Element, allocator)
	result.area_runs = make([dynamic]Area_Run, allocator)
	for &section in result.definition.sections {
		if section.kind == "view_only" {
			if len(section.fields) != 0 { return Landscape_Set{}, .Unknown_Field }
			continue
		}
		if section.kind != "LandscapeElement" { return Landscape_Set{}, .Unknown_Section }
		for field in section.fields {
			if !landscape_field_known(field.key) { return Landscape_Set{}, .Unknown_Field }
		}
		element, element_error := build_landscape_element(&section)
		if element_error != .None { return Landscape_Set{}, element_error }
		duplicate := false
		for existing in result.elements {
			if !entry_name_equal(existing.name, element.name) { continue }
			// The original contains five semantically identical good_water
			// redeclarations (only RemapName letter case differs). Preserve the
			// source sections, but do not create an ambiguous second lookup entry.
			if existing.mode != element.mode || existing.packed_library != element.packed_library ||
			   existing.masked_library != element.masked_library || existing.first_bob != element.first_bob ||
			   existing.elements != element.elements || existing.first_shadow_bob != element.first_shadow_bob ||
			   existing.has_first_shadow_bob != element.has_first_shadow_bob ||
			   !entry_name_equal(existing.remap_name, element.remap_name) ||
			   existing.remap_disable != element.remap_disable || existing.shading_factor != element.shading_factor ||
			   existing.has_graphics != element.has_graphics {
				return Landscape_Set{}, .Duplicate_Name
			}
			duplicate = true
			break
		}
		if !duplicate {
			base_ok, extended_ok: bool
			element.base_area, base_ok = collect_area_runs(&result, &section, "BaseArea")
			element.extended_area, extended_ok = collect_area_runs(&result, &section, "ExtendedArea")
			if !base_ok || !extended_ok { return Landscape_Set{}, .Invalid_Field }
			append(&result.elements, element)
		}
	}
	success = true
	return result, .None
}

destroy_landscape_set :: proc(set: ^Landscape_Set) {
	delete(set.elements)
	delete(set.area_runs)
	destroy_definition(&set.definition)
	set^ = Landscape_Set{}
}

// A masked library with no sprites provides no shadow artwork; such an element
// renders without a shadow instead of reporting an out-of-range frame. A masked
// library that does have sprites keeps its declared frame range, so genuine
// overflows stay visible.
landscape_shadow_available :: proc(masked_library: string, masked_sprites: int) -> bool {
	return masked_library != "" && masked_sprites > 0
}

landscape_frame_range_valid :: proc(first, count, sprites: int) -> bool {
	return sprites > 0 && first >= 0 && count > 0 && first + count <= sprites
}

find_landscape :: proc(set: ^Landscape_Set, name: string) -> (int, bool) {
	for element, i in set.elements {
		if entry_name_equal(element.name, name) { return i, true }
	}
	return 0, false
}

// Mode 30 is the fence post (fencepale1, fencepale2). The element draw routine
// (0x405b14, and 0x4053fe in its twin 0x405399) draws rails as lines from a post to
// each neighbouring cell whose object is also Mode 30 (0x41ea96): east (0x42405c),
// south-east and south-west (0x423eda with 1 and 2). Each link is drawn once, by its
// upper or left post, before the post's own sprite.
LANDSCAPE_MODE_FENCE :: 30

Fence_Link :: enum u8 {
	East,
	South_East,
	South_West,
}

Fence_Links :: bit_set[Fence_Link; u8]

// fence_neighbour is the cell a link reaches. Odd rows stand half a cell right, so
// the south-east cell of an odd row is one column further (0x423eda).
fence_neighbour :: proc(x, y: int, link: Fence_Link) -> (int, int) {
	odd := y & 1
	switch link {
	case .East:       return x + 1, y
	case .South_East: return x + odd, y + 1
	case .South_West: return x - 1 + odd, y + 1
	}
	return x, y
}

// build_fence_links gives every placement the links its rails draw; is_fence is
// indexed by name_id. Built once at map load: placements do not move.
build_fence_links :: proc(placements: []Landscape_Placement, is_fence: []bool, allocator := context.allocator) -> []Fence_Links {
	links := make([]Fence_Links, len(placements), allocator)
	fence_cell :: proc(placement: Landscape_Placement, is_fence: []bool) -> bool {
		return int(placement.name_id) < len(is_fence) && is_fence[placement.name_id]
	}
	cells := make(map[[2]int]struct{}, 16, context.temp_allocator)
	defer delete(cells)
	for placement in placements {
		if fence_cell(placement, is_fence) { cells[{int(placement.x), int(placement.y)}] = {} }
	}
	if len(cells) == 0 { return links }
	for placement, i in placements {
		if !fence_cell(placement, is_fence) { continue }
		for link in Fence_Link {
			nx, ny := fence_neighbour(int(placement.x), int(placement.y), link)
			neighbour := [2]int{nx, ny}
			if neighbour in cells { links[i] += {link} }
		}
	}
	return links
}

// palette_nearest is 0x483a30: the palette entry nearest a colour, with the
// channel differences weighted 29, 65 and 15 for table bytes 2, 1 and 0. Read as an
// RGBQUAD table (B, G, R) that is red 29, green 65, blue 15, the luma weights; the
// first best wins.
palette_nearest :: proc(palette: ^[256]Rgb, r, g, b: u8) -> int {
	best, best_distance := 0, max(int)
	for entry, i in palette {
		dr := abs(int(entry.r) - int(r)) * 29
		dg := abs(int(entry.g) - int(g)) * 65
		db := abs(int(entry.b) - int(b)) * 15
		distance := dr * dr + dg * dg + db * db
		if distance == 0 { return i }
		if distance < best_distance { best, best_distance = i, distance }
	}
	return best
}
