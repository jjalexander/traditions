package cultures

import "core:math/bits"

Terrain_Error :: enum {
	None,
	Invalid_Definition,
	Unknown_Section,
	Unknown_Field,
	Missing_Field,
	Invalid_Field,
	Invalid_Value,
	Duplicate_Id,
	Unknown_Group,
	Unknown_Transition,
	Incomplete_Triangle_Set,
}

// The original's in-game projection. A map opens at the default display
// definition (19, 34, 1.2 when game.ini has none) and the game at once
// animates its view to the hard-coded in-game definition 1 (0x43faac:
// push 1; call 0x40fbca), 14 px per placement row, 32 px per placement cell
// and height x 1.2, where play stays. See CULTURES_HOUSE_FORMAT.md, "The
// original's grid". A terrain vertex row is 2*14 px and vertices 2*32 px
// apart. Elevation uses the 1.2 factor, converted by the original truncation
// helper to 307 fixed-point units per serialized iehm byte.
TERRAIN_HALF_WIDTH :: 32
TERRAIN_HALF_HEIGHT :: 14
TERRAIN_FIXED_ONE :: 256
TERRAIN_ELEVATION_FIXED :: 307

Terrain_Point :: struct {
	x, y: int,
}

// Original signed fixed-point elevation rounding. The integer base coordinate
// is applied separately, exactly as in the vertex routine's (+127) >> 8.
terrain_elevation_offset :: proc(height: int) -> int {
	return (-height * TERRAIN_ELEVATION_FIXED + 127) >> 8
}

terrain_vertex_position :: proc(column, row, height: int) -> Terrain_Point {
	return Terrain_Point{
		x = (column * 2 + row % 2) * TERRAIN_HALF_WIDTH,
		y = row * (2 * TERRAIN_HALF_HEIGHT) + terrain_elevation_offset(height),
	}
}

Terrain_Triangle :: struct {
	points: [3]Terrain_Point,
}

Pattern_Definition :: struct {
	id, set_id: int,
	name, group, main_group: string,
	ground_flags: [dynamic]int,
	a, b: Terrain_Triangle,
	resistance, map_color: int,
	has_resistance: bool,
	max_water, max_nutritional: int,
	has_max_water, has_max_nutritional: bool,
	gouraud: int,
	has_gouraud: bool,
}

Terrain_Transition :: struct {
	source_group, destination_group: string,
	type: int,
	name: string,
}


Transition_Definition :: struct {
	name: string,
	set_id: int,
	has_texture_triangle: bool,
	texture_triangle: Terrain_Triangle,
	has_triangles: bool,
	a, b: [3]Terrain_Triangle,
	gouraud: int,
}

Terrain_Triangle_Side :: enum { A, B }

// Return the executable's three separately emitted fan triangles. `outer`
// uses the authored PatternDef vertex association: A0/A1/A2 or B0/B1/B2.
// The returned UVs are permuted alongside the world vertices, preserving the
// original sample at each lattice/interior point. The +/-1 interior offsets
// are original raster adjustments, not changes to the lattice geometry.
terrain_transition_fan :: proc(definition: ^Transition_Definition, side: Terrain_Triangle_Side, partition: int, outer: [3]Terrain_Point) -> (uv: Terrain_Triangle, positions: [3]Terrain_Point, sources: [3]int, ok: bool) {
	if definition == nil || !definition.has_triangles || partition < 0 || partition >= 3 {
		return Terrain_Triangle{}, [3]Terrain_Point{}, [3]int{}, false
	}
	triangles := definition.a[:] if side == .A else definition.b[:]
	uv = triangles[partition]
	center := outer[0]
	center.y = (outer[0].y + outer[1].y + outer[2].y) / 3
	if side == .B { center.x = outer[2].x }
	switch partition {
	case 0:
		if side == .A { center.x += 1 }
		positions = [3]Terrain_Point{outer[0], outer[1], center}
		sources = [3]int{0, 1, -1}
	case 1:
		if side == .B { center.x += 1 }
		positions = [3]Terrain_Point{outer[2], center, outer[1]}
		sources = [3]int{2, -1, 1}
		uv.points = [3]Terrain_Point{uv.points[1], uv.points[2], uv.points[0]}
	case 2:
		center.x -= 1
		if side == .A {
			positions = [3]Terrain_Point{outer[2], outer[0], center}
			sources = [3]int{2, 0, -1}
		} else {
			positions = [3]Terrain_Point{outer[0], center, outer[2]}
			sources = [3]int{0, -1, 2}
			uv.points = [3]Terrain_Point{uv.points[1], uv.points[2], uv.points[0]}
		}
	}
	return uv, positions, sources, true
}

Terrain_Definitions :: struct {
	definition: Definition,
	patterns: [dynamic]Pattern_Definition,
	transitions: [dynamic]Terrain_Transition,
	transition_definitions: [dynamic]Transition_Definition,
}

destroy_terrain :: proc(terrain: ^Terrain_Definitions) {
	for &pattern in terrain.patterns {
		delete(pattern.ground_flags)
	}
	delete(terrain.patterns)
	delete(terrain.transitions)
	delete(terrain.transition_definitions)
	destroy_definition(&terrain.definition)
	terrain^ = Terrain_Definitions{}
}

definition_arguments :: proc(section: ^Definition_Section, key: string) -> ([]string, bool) {
	occurrences := 0
	args: []string
	for field in section.fields {
		if entry_name_equal(field.key, key) {
			occurrences += 1
			args = field.args[:]
		}
	}
	return args, occurrences == 1
}

definition_required_arguments :: proc(section: ^Definition_Section, key: string, count: int) -> ([]string, bool) {
	args, ok := definition_arguments(section, key)
	return args, ok && len(args) == count
}

definition_required_int :: proc(section: ^Definition_Section, key: string) -> (int, bool) {
	args, ok := definition_required_arguments(section, key, 1)
	if !ok {
		return 0, false
	}
	return definition_integer(args[0])
}

definition_required_string :: proc(section: ^Definition_Section, key: string) -> (string, bool) {
	args, ok := definition_required_arguments(section, key, 1)
	if !ok || args[0] == "" {
		return "", false
	}
	return args[0], true
}

definition_optional_int :: proc(section: ^Definition_Section, key: string) -> (value: int, present: bool, valid: bool) {
	args, ok := definition_arguments(section, key)
	if ok {
		if len(args) != 1 {
			return 0, true, false
		}
		value, valid = definition_integer(args[0])
		return value, true, valid
	}
	for field in section.fields {
		if entry_name_equal(field.key, key) {
			return 0, true, false
		}
	}
	return 0, false, true
}

parse_triangle_arguments :: proc(args: []string) -> (Terrain_Triangle, bool) {
	triangle: Terrain_Triangle
	if len(args) != 6 {
		return triangle, false
	}
	for i in 0 ..< 3 {
		x, x_ok := definition_integer(args[i * 2])
		y, y_ok := definition_integer(args[i * 2 + 1])
		if !x_ok || !y_ok {
			return triangle, false
		}
		triangle.points[i] = Terrain_Point{x = x, y = y}
	}
	return triangle, true
}

parse_pattern :: proc(section: ^Definition_Section, allocator := context.allocator) -> (Pattern_Definition, Terrain_Error) {
	pattern: Pattern_Definition
	pattern.ground_flags = make([dynamic]int, allocator)
	success := false
	defer if !success {
		delete(pattern.ground_flags)
	}
	valid := true
	pattern.id, valid = definition_required_int(section, "Id")
	if !valid { return Pattern_Definition{}, .Invalid_Field }
	pattern.set_id, valid = definition_required_int(section, "SetId")
	if !valid { return Pattern_Definition{}, .Invalid_Field }
	pattern.name, valid = definition_required_string(section, "Name")
	if !valid { return Pattern_Definition{}, .Invalid_Field }
	pattern.group, valid = definition_required_string(section, "Group")
	if !valid { return Pattern_Definition{}, .Invalid_Field }
	pattern.main_group, valid = definition_required_string(section, "MainGroup")
	if !valid { return Pattern_Definition{}, .Invalid_Field }
	if pattern.id < 0 || pattern.id > 255 || pattern.set_id < 0 {
		return Pattern_Definition{}, .Invalid_Value
	}
	for field in section.fields {
		switch field.key {
		case "Id", "SetId", "Name", "Group", "MainGroup", "Resistance", "MapColor",
		     "MaxWater", "MaxNutritional", "GouraudEnable":
		case "GroundFlagSet":
			if len(field.args) == 0 {
				return Pattern_Definition{}, .Invalid_Field
			}
			for text in field.args {
				value, ok := definition_integer(text)
				if !ok { return Pattern_Definition{}, .Invalid_Value }
				append(&pattern.ground_flags, value)
			}
		case "APixelCoords", "BPixelCoords":
			triangle, ok := parse_triangle_arguments(field.args[:])
			if !ok { return Pattern_Definition{}, .Invalid_Field }
			if field.key == "APixelCoords" { pattern.a = triangle } else { pattern.b = triangle }
		case:
			return Pattern_Definition{}, .Unknown_Field
		}
	}
	// Singular coordinate fields must both occur exactly once. Checking their
	// occurrence separately prevents a repeated field from silently winning.
	a_args, a_ok := definition_required_arguments(section, "APixelCoords", 6)
	b_args, b_ok := definition_required_arguments(section, "BPixelCoords", 6)
	if !a_ok || !b_ok { return Pattern_Definition{}, .Incomplete_Triangle_Set }
	pattern.a, _ = parse_triangle_arguments(a_args)
	pattern.b, _ = parse_triangle_arguments(b_args)
	pattern.resistance, pattern.has_resistance, valid = definition_optional_int(section, "Resistance")
	if !valid { return Pattern_Definition{}, .Invalid_Value }
	pattern.map_color, valid = definition_required_int(section, "MapColor")
	if !valid { return Pattern_Definition{}, .Invalid_Value }
	pattern.max_water, pattern.has_max_water, valid = definition_optional_int(section, "MaxWater")
	if !valid { return Pattern_Definition{}, .Invalid_Value }
	pattern.max_nutritional, pattern.has_max_nutritional, valid = definition_optional_int(section, "MaxNutritional")
	if !valid { return Pattern_Definition{}, .Invalid_Value }
	pattern.gouraud, pattern.has_gouraud, valid = definition_optional_int(section, "GouraudEnable")
	if !valid || (pattern.has_gouraud && pattern.gouraud != 0 && pattern.gouraud != 1) {
		return Pattern_Definition{}, .Invalid_Value
	}
	success = true
	return pattern, .None
}

parse_transition :: proc(section: ^Definition_Section) -> (Terrain_Transition, Terrain_Error) {
	transition: Terrain_Transition
	valid: bool
	transition.source_group, valid = definition_required_string(section, "SrcGroup")
	if !valid { return Terrain_Transition{}, .Invalid_Field }
	transition.destination_group, valid = definition_required_string(section, "DestGroup")
	if !valid { return Terrain_Transition{}, .Invalid_Field }
	transition.type, valid = definition_required_int(section, "Type")
	if !valid { return Terrain_Transition{}, .Invalid_Field }
	transition.name, valid = definition_required_string(section, "Name")
	if !valid { return Terrain_Transition{}, .Invalid_Field }
	for field in section.fields {
		if field.key != "SrcGroup" && field.key != "DestGroup" && field.key != "Type" && field.key != "Name" {
			return Terrain_Transition{}, .Unknown_Field
		}
	}
	return transition, .None
}

parse_transition_definition :: proc(section: ^Definition_Section) -> (Transition_Definition, Terrain_Error) {
	definition: Transition_Definition
	valid: bool
	definition.name, valid = definition_required_string(section, "Name")
	if !valid { return Transition_Definition{}, .Invalid_Field }
	definition.set_id, valid = definition_required_int(section, "SetId")
	if !valid || definition.set_id < 0 { return Transition_Definition{}, .Invalid_Field }
	definition.gouraud, valid = definition_required_int(section, "GouraudEnable")
	if !valid || (definition.gouraud != 0 && definition.gouraud != 1) {
		return Transition_Definition{}, .Invalid_Field
	}
	triangle_keys := [6]string{"TAAPixelCoords", "TABPixelCoords", "TACPixelCoords", "TBAPixelCoords", "TBBPixelCoords", "TBCPixelCoords"}
	count := 0
	for field in section.fields {
		switch field.key {
		case "Name", "SetId", "GouraudEnable":
		case "TPixelCoords":
			if definition.has_texture_triangle { return Transition_Definition{}, .Invalid_Field }
			triangle, ok := parse_triangle_arguments(field.args[:])
			if !ok { return Transition_Definition{}, .Invalid_Field }
			definition.texture_triangle = triangle
			definition.has_texture_triangle = true
		case "TAAPixelCoords", "TABPixelCoords", "TACPixelCoords", "TBAPixelCoords", "TBBPixelCoords", "TBCPixelCoords":
			triangle, ok := parse_triangle_arguments(field.args[:])
			if !ok { return Transition_Definition{}, .Invalid_Field }
			for key, i in triangle_keys {
				if field.key == key {
					target := &definition.a[i] if i < 3 else &definition.b[i - 3]
					target^ = triangle
					count += 1
				}
			}
		case:
			return Transition_Definition{}, .Unknown_Field
		}
	}
	for key in triangle_keys {
		args, ok := definition_required_arguments(section, key, 6)
		if ok { continue }
		// A missing key is valid only for the single-texture-triangle form.
		found := false
		for field in section.fields {
			if field.key == key { found = true }
		}
		if found { return Transition_Definition{}, .Invalid_Field }
	}
	if count != 0 && count != 6 { return Transition_Definition{}, .Incomplete_Triangle_Set }
	definition.has_triangles = count == 6
	if definition.has_triangles == definition.has_texture_triangle {
		return Transition_Definition{}, .Incomplete_Triangle_Set
	}
	return definition, .None
}

parse_terrain :: proc(data: []u8, allocator := context.allocator) -> (Terrain_Definitions, Terrain_Error) {
	result: Terrain_Definitions
	success := false
	defer if !success { destroy_terrain(&result) }
	definition, error := parse_definition(data, allocator)
	if error != .None { return Terrain_Definitions{}, .Invalid_Definition }
	result.definition = definition
	result.patterns = make([dynamic]Pattern_Definition, allocator)
	result.transitions = make([dynamic]Terrain_Transition, allocator)
	result.transition_definitions = make([dynamic]Transition_Definition, allocator)
	for &section in result.definition.sections {
		switch section.kind {
		case "view_only":
			if len(section.fields) != 0 { return Terrain_Definitions{}, .Unknown_Field }
		case "PatternDef":
			pattern, pattern_error := parse_pattern(&section, allocator)
			if pattern_error != .None { return Terrain_Definitions{}, pattern_error }
			for existing in result.patterns {
				if existing.set_id == pattern.set_id && existing.id == pattern.id {
					delete(pattern.ground_flags)
					return Terrain_Definitions{}, .Duplicate_Id
				}
			}
			append(&result.patterns, pattern)
		case "Transition":
			transition, transition_error := parse_transition(&section)
			if transition_error != .None { return Terrain_Definitions{}, transition_error }
			append(&result.transitions, transition)
		case "TransitionDef":
			definition, definition_error := parse_transition_definition(&section)
			if definition_error != .None { return Terrain_Definitions{}, definition_error }
			append(&result.transition_definitions, definition)
		case:
			return Terrain_Definitions{}, .Unknown_Section
		}
	}
	if validation_error := validate_terrain_references(&result); validation_error != .None {
		return Terrain_Definitions{}, validation_error
	}
	success = true
	return result, .None
}

Terrain_Transition_Status :: enum {
	Unmatched,
	Matched,
	Ambiguous,
	Unsupported,
}

match_terrain_transition :: proc(terrain: ^Terrain_Definitions, source, destination: ^Pattern_Definition) -> (definition_index: int, status: Terrain_Transition_Status) {
	if terrain == nil || source == nil || destination == nil ||
	   (source.set_id == destination.set_id && source.id == destination.id) {
		return -1, .Unmatched
	}
	matches := 0
	definition_index = -1
	unsupported := false
	for &transition in terrain.transitions {
		source_match := entry_name_equal(source.group, transition.source_group) || entry_name_equal(source.main_group, transition.source_group)
		destination_match := entry_name_equal(destination.group, transition.destination_group) || entry_name_equal(destination.main_group, transition.destination_group)
		if !source_match || !destination_match { continue }
		matches += 1
		if transition.type != 0 { unsupported = true }
		for definition, i in terrain.transition_definitions {
			if entry_name_equal(definition.name, transition.name) {
				definition_index = i
				break
			}
		}
	}
	if matches == 0 { return -1, .Unmatched }
	if matches != 1 { return -1, .Ambiguous }
	if unsupported { return -1, .Unsupported }
	return definition_index, .Matched
}

// Terrain_Transition_Lookup answers match_terrain_transition for two pattern indices
// without scanning the Transition list. Each pattern carries one bit per Transition whose
// SrcGroup (and one per Transition whose DestGroup) names its Group or MainGroup, so the
// transitions that match a pair are the bits both masks share. The terrain pass asks six
// times per visible cell; the scan of 96 transitions with four name compares each was
// most of a frame's cost when zoomed out.
Terrain_Transition_Lookup :: struct {
	words: int,
	source_masks: []u64,      // pattern index * words
	destination_masks: []u64, // pattern index * words
	definition: []int,        // per Transition: TransitionDef index, -1 when none has its name
	unsupported: []bool,      // per Transition: Type != 0
}

build_terrain_transition_lookup :: proc(terrain: ^Terrain_Definitions, allocator := context.allocator) -> Terrain_Transition_Lookup {
	lookup: Terrain_Transition_Lookup
	transitions := len(terrain.transitions)
	lookup.words = max(1, (transitions + 63) / 64)
	lookup.source_masks = make([]u64, len(terrain.patterns) * lookup.words, allocator)
	lookup.destination_masks = make([]u64, len(terrain.patterns) * lookup.words, allocator)
	lookup.definition = make([]int, transitions, allocator)
	lookup.unsupported = make([]bool, transitions, allocator)
	for &transition, t in terrain.transitions {
		lookup.unsupported[t] = transition.type != 0
		// The first TransitionDef with the name, as in match_terrain_transition.
		lookup.definition[t] = -1
		for definition, i in terrain.transition_definitions {
			if entry_name_equal(definition.name, transition.name) { lookup.definition[t] = i; break }
		}
		bit := u64(1) << uint(t % 64)
		for &pattern, p in terrain.patterns {
			word := p * lookup.words + t / 64
			if entry_name_equal(pattern.group, transition.source_group) || entry_name_equal(pattern.main_group, transition.source_group) {
				lookup.source_masks[word] |= bit
			}
			if entry_name_equal(pattern.group, transition.destination_group) || entry_name_equal(pattern.main_group, transition.destination_group) {
				lookup.destination_masks[word] |= bit
			}
		}
	}
	return lookup
}

destroy_terrain_transition_lookup :: proc(lookup: ^Terrain_Transition_Lookup) {
	delete(lookup.source_masks)
	delete(lookup.destination_masks)
	delete(lookup.definition)
	delete(lookup.unsupported)
	lookup^ = {}
}

// lookup_terrain_transition is match_terrain_transition by pattern index. A lookup that
// was never built (words == 0) answers Unmatched for every pair.
lookup_terrain_transition :: proc(terrain: ^Terrain_Definitions, lookup: ^Terrain_Transition_Lookup, source, destination: int) -> (definition_index: int, status: Terrain_Transition_Status) {
	if source < 0 || destination < 0 || source >= len(terrain.patterns) || destination >= len(terrain.patterns) ||
	   (source + 1) * lookup.words > len(lookup.source_masks) || (destination + 1) * lookup.words > len(lookup.destination_masks) {
		return -1, .Unmatched
	}
	a, b := &terrain.patterns[source], &terrain.patterns[destination]
	if a.set_id == b.set_id && a.id == b.id { return -1, .Unmatched }
	matches := 0
	found := -1
	for w in 0 ..< lookup.words {
		shared := lookup.source_masks[source * lookup.words + w] & lookup.destination_masks[destination * lookup.words + w]
		if shared == 0 { continue }
		matches += int(bits.count_ones(shared))
		if found < 0 { found = w * 64 + int(bits.count_trailing_zeros(shared)) }
	}
	if matches == 0 { return -1, .Unmatched }
	if matches != 1 { return -1, .Ambiguous }
	if lookup.unsupported[found] { return -1, .Unsupported }
	return lookup.definition[found], .Matched
}

Terrain_Transition_Resolution :: struct {
	definition_index: int,
	source_known, destination_known: bool,
}

resolve_terrain_transition :: proc(terrain: ^Terrain_Definitions, transition: ^Terrain_Transition) -> Terrain_Transition_Resolution {
	resolution := Terrain_Transition_Resolution{definition_index = -1}
	for pattern in terrain.patterns {
		source_match := entry_name_equal(pattern.group, transition.source_group) || entry_name_equal(pattern.main_group, transition.source_group)
		destination_match := entry_name_equal(pattern.group, transition.destination_group) || entry_name_equal(pattern.main_group, transition.destination_group)
		resolution.source_known ||= source_match
		resolution.destination_known ||= destination_match
	}
	for definition, i in terrain.transition_definitions {
		if entry_name_equal(definition.name, transition.name) {
			resolution.definition_index = i
			break
		}
	}
	return resolution
}

validate_terrain_references :: proc(terrain: ^Terrain_Definitions) -> Terrain_Error {
	for &transition in terrain.transitions {
		if resolve_terrain_transition(terrain, &transition).definition_index < 0 {
			return .Unknown_Transition
		}
	}
	return .None
}
