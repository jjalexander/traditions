package cultures

import "core:testing"

make_terrain_fixture :: proc(allocator := context.allocator) -> [dynamic]Cif_Line {
	lines := make([dynamic]Cif_Line, allocator)
	append(&lines,
		Cif_Line{kind = 1, text = "view_only"},
		Cif_Line{kind = 1, text = "PatternDef"},
		Cif_Line{kind = 2, text = "Id 0"},
		Cif_Line{kind = 2, text = "SetId 1"},
		Cif_Line{kind = 2, text = "Name Meadow"},
		Cif_Line{kind = 2, text = "Group grass"},
		Cif_Line{kind = 2, text = "MainGroup ground"},
		Cif_Line{kind = 2, text = "GroundFlagSet 4 8 16"},
		Cif_Line{kind = 2, text = "APixelCoords 0 0 47 0 0 47"},
		Cif_Line{kind = 2, text = "BPixelCoords 0 47 47 0 47 47"},
		Cif_Line{kind = 2, text = "Resistance 2"},
		Cif_Line{kind = 2, text = "MapColor 0"},
		Cif_Line{kind = 2, text = "MaxWater 6"},
		Cif_Line{kind = 2, text = "MaxNutritional 4"},
		Cif_Line{kind = 2, text = "GouraudEnable 1"},
		Cif_Line{kind = 1, text = "PatternDef"},
		Cif_Line{kind = 2, text = "Id 1"},
		Cif_Line{kind = 2, text = "SetId 1"},
		Cif_Line{kind = 2, text = "Name Water"},
		Cif_Line{kind = 2, text = "Group water"},
		Cif_Line{kind = 2, text = "MainGroup water"},
		Cif_Line{kind = 2, text = "APixelCoords 48 0 95 0 48 47"},
		Cif_Line{kind = 2, text = "BPixelCoords 48 47 95 0 95 47"},
		Cif_Line{kind = 2, text = "MapColor 0"},
		Cif_Line{kind = 1, text = "TransitionDef"},
		Cif_Line{kind = 2, text = "Name Blend"},
		Cif_Line{kind = 2, text = "SetId 1"},
		Cif_Line{kind = 2, text = "TAAPixelCoords 0 0 47 47 12 35"},
		Cif_Line{kind = 2, text = "TABPixelCoords 47 47 0 47 12 35"},
		Cif_Line{kind = 2, text = "TACPixelCoords 0 47 0 0 12 35"},
		Cif_Line{kind = 2, text = "TBAPixelCoords 0 0 47 0 35 12"},
		Cif_Line{kind = 2, text = "TBBPixelCoords 47 0 47 47 35 12"},
		Cif_Line{kind = 2, text = "TBCPixelCoords 47 47 0 0 35 12"},
		Cif_Line{kind = 2, text = "GouraudEnable 1"},
		Cif_Line{kind = 1, text = "TransitionDef"},
		Cif_Line{kind = 2, text = "Name Empty"},
		Cif_Line{kind = 2, text = "SetId 0"},
		Cif_Line{kind = 2, text = "TPixelCoords 240 0 250 0 245 5"},
		Cif_Line{kind = 2, text = "GouraudEnable 1"},
		Cif_Line{kind = 1, text = "Transition"},
		Cif_Line{kind = 2, text = "SrcGroup grass"},
		Cif_Line{kind = 2, text = "DestGroup water"},
		Cif_Line{kind = 2, text = "Type 0"},
		Cif_Line{kind = 2, text = "Name Blend"},
	)
	return lines
}

parse_terrain_test_lines :: proc(lines: []Cif_Line) -> (Terrain_Definitions, Terrain_Error) {
	text := make_cif_text_fixture(lines)
	defer delete(text)
	return parse_terrain(text[:])
}

@(test)
terrain_decodes_patterns_coordinate_triangles_and_transitions :: proc(t: ^testing.T) {
	lines := make_terrain_fixture()
	defer delete(lines)
	terrain, error := parse_terrain_test_lines(lines[:])
	defer destroy_terrain(&terrain)
	testing.expect_value(t, error, Terrain_Error.None)
	testing.expect_value(t, len(terrain.patterns), 2)
	testing.expect_value(t, len(terrain.transitions), 1)
	testing.expect_value(t, len(terrain.transition_definitions), 2)
	if len(terrain.patterns) > 0 {
		pattern := terrain.patterns[0]
		testing.expect_value(t, pattern.name, "Meadow")
		testing.expect_value(t, len(pattern.ground_flags), 3)
		testing.expect_value(t, pattern.a.points[1].x, 47)
		testing.expect_value(t, pattern.b.points[2].y, 47)
		testing.expect_value(t, pattern.max_water, 6)
		testing.expect_value(t, pattern.gouraud, 1)
	}
	if len(terrain.transition_definitions) == 2 {
		testing.expect(t, terrain.transition_definitions[0].has_triangles)
		testing.expect(t, !terrain.transition_definitions[0].has_texture_triangle)
		testing.expect_value(t, terrain.transition_definitions[0].b[2].points[1].x, 0)
		testing.expect(t, terrain.transition_definitions[1].has_texture_triangle)
	}
	testing.expect_value(t, terrain.transitions[0].name, "Blend")
}

@(test)
terrain_projection_and_fans_match_original_vertex_emission :: proc(t: ^testing.T) {
	// In-game projection 14/32/1.2: vertices 64 px apart, vertex rows 28 px, odd rows +32.
	testing.expect_value(t, terrain_vertex_position(3, 4, 0), Terrain_Point{192, 112})
	testing.expect_value(t, terrain_vertex_position(3, 4, 1), Terrain_Point{192, 111})
	testing.expect_value(t, terrain_vertex_position(3, 4, 2), Terrain_Point{192, 110})
	// Five raw units distinguish exact signed fixed-point rounding from a
	// floating-point scale followed by an independent positive-value round.
	testing.expect_value(t, terrain_vertex_position(3, 4, 5), Terrain_Point{192, 106})
	testing.expect_value(t, terrain_vertex_position(3, 5, 0), Terrain_Point{224, 140})
	dummy := Transition_Definition{has_triangles = true}
	sides := [2]Terrain_Triangle_Side{.A, .B}
	for side in sides {
		for partition in 0 ..< 3 {
			for i in 0 ..< 3 {
				value := 100 + partition * 10 + i
				if side == .A {
					dummy.a[partition].points[i] = Terrain_Point{value, -value}
				} else {
					dummy.b[partition].points[i] = Terrain_Point{value, -value}
				}
			}
		}
	}
	a := [3]Terrain_Point{{34, 0}, {68, 38}, {0, 38}}
	uv, fan, sources, ok := terrain_transition_fan(&dummy, .A, 0, a)
	testing.expect(t, ok)
	testing.expect_value(t, fan, [3]Terrain_Point{{34, 0}, {68, 38}, {35, 25}})
	testing.expect_value(t, uv.points, dummy.a[0].points)
	uv, fan, sources, ok = terrain_transition_fan(&dummy, .A, 1, a)
	testing.expect(t, ok)
	testing.expect_value(t, fan, [3]Terrain_Point{{0, 38}, {34, 25}, {68, 38}})
	testing.expect_value(t, uv.points, [3]Terrain_Point{dummy.a[1].points[1], dummy.a[1].points[2], dummy.a[1].points[0]})
	uv, fan, sources, ok = terrain_transition_fan(&dummy, .A, 2, a)
	testing.expect(t, ok)
	testing.expect_value(t, fan, [3]Terrain_Point{{0, 38}, {34, 0}, {33, 25}})
	b := [3]Terrain_Point{{34, 0}, {102, 0}, {68, 38}}
	uv, fan, sources, ok = terrain_transition_fan(&dummy, .B, 0, b)
	testing.expect(t, ok)
	testing.expect_value(t, fan, [3]Terrain_Point{{34, 0}, {102, 0}, {68, 12}})
	uv, fan, sources, ok = terrain_transition_fan(&dummy, .B, 1, b)
	testing.expect(t, ok)
	testing.expect_value(t, fan, [3]Terrain_Point{{68, 38}, {69, 12}, {102, 0}})
	testing.expect_value(t, uv.points, [3]Terrain_Point{dummy.b[1].points[1], dummy.b[1].points[2], dummy.b[1].points[0]})
	uv, fan, sources, ok = terrain_transition_fan(&dummy, .B, 2, b)
	testing.expect(t, ok)
	testing.expect_value(t, fan, [3]Terrain_Point{{34, 0}, {67, 12}, {68, 38}})
	testing.expect_value(t, uv.points, [3]Terrain_Point{dummy.b[2].points[1], dummy.b[2].points[2], dummy.b[2].points[0]})
	_, _, _, ok = terrain_transition_fan(&dummy, .A, 3, a)
	testing.expect(t, !ok)
}

@(test)
terrain_directed_matching_rejects_identity_and_duplicate_declarations :: proc(t: ^testing.T) {
	lines := make_terrain_fixture()
	defer delete(lines)
	terrain, error := parse_terrain_test_lines(lines[:])
	defer destroy_terrain(&terrain)
	testing.expect_value(t, error, Terrain_Error.None)
	index, status := match_terrain_transition(&terrain, &terrain.patterns[0], &terrain.patterns[1])
	testing.expect_value(t, status, Terrain_Transition_Status.Matched)
	testing.expect_value(t, index, 0)
	_, status = match_terrain_transition(&terrain, &terrain.patterns[1], &terrain.patterns[0])
	testing.expect_value(t, status, Terrain_Transition_Status.Unmatched)
	_, status = match_terrain_transition(&terrain, &terrain.patterns[0], &terrain.patterns[0])
	testing.expect_value(t, status, Terrain_Transition_Status.Unmatched)
	append(&terrain.transitions, terrain.transitions[0])
	_, status = match_terrain_transition(&terrain, &terrain.patterns[0], &terrain.patterns[1])
	testing.expect_value(t, status, Terrain_Transition_Status.Ambiguous)
}

// The lookup table must give match_terrain_transition's answer for every ordered pair,
// including the identity, ambiguous, unsupported and main-group cases.
expect_lookup_matches_scan :: proc(t: ^testing.T, terrain: ^Terrain_Definitions) {
	lookup := build_terrain_transition_lookup(terrain)
	defer destroy_terrain_transition_lookup(&lookup)
	for &a, i in terrain.patterns {
		for &b, j in terrain.patterns {
			scan_index, scan_status := match_terrain_transition(terrain, &a, &b)
			fast_index, fast_status := lookup_terrain_transition(terrain, &lookup, i, j)
			testing.expect_value(t, fast_status, scan_status)
			if scan_status == .Matched { testing.expect_value(t, fast_index, scan_index) }
		}
	}
}

@(test)
terrain_transition_lookup_agrees_with_the_scan :: proc(t: ^testing.T) {
	lines := make_terrain_fixture()
	defer delete(lines)
	append(&lines,
		// A pattern reached only through its MainGroup, and a second grass->water rule
		// that makes Meadow->Water ambiguous once it is added below.
		Cif_Line{kind = 1, text = "PatternDef"},
		Cif_Line{kind = 2, text = "Id 2"},
		Cif_Line{kind = 2, text = "SetId 1"},
		Cif_Line{kind = 2, text = "Name Swamp"},
		Cif_Line{kind = 2, text = "Group swamp"},
		Cif_Line{kind = 2, text = "MainGroup water"},
		Cif_Line{kind = 2, text = "APixelCoords 96 0 143 0 96 47"},
		Cif_Line{kind = 2, text = "BPixelCoords 96 47 143 0 143 47"},
		Cif_Line{kind = 2, text = "MapColor 0"},
		Cif_Line{kind = 1, text = "Transition"},
		Cif_Line{kind = 2, text = "SrcGroup water"},
		Cif_Line{kind = 2, text = "DestGroup grass"},
		Cif_Line{kind = 2, text = "Type 1"},
		Cif_Line{kind = 2, text = "Name Empty"},
	)
	terrain, error := parse_terrain_test_lines(lines[:])
	defer destroy_terrain(&terrain)
	testing.expect_value(t, error, Terrain_Error.None)
	expect_lookup_matches_scan(t, &terrain)
	append(&terrain.transitions, terrain.transitions[0])
	expect_lookup_matches_scan(t, &terrain)
	// More than 64 transitions spill the masks into a second word.
	filler := Terrain_Transition{source_group = "none", destination_group = "none", name = "Blend"}
	for _ in 0 ..< 70 { inject_at(&terrain.transitions, 0, filler) }
	expect_lookup_matches_scan(t, &terrain)
}

@(test)
terrain_empty_fans_are_matched_noops_and_unsupported_types_stay_visible :: proc(t: ^testing.T) {
	lines := make_terrain_fixture()
	defer delete(lines)
	append(&lines,
		Cif_Line{kind = 1, text = "Transition"},
		Cif_Line{kind = 2, text = "SrcGroup water"},
		Cif_Line{kind = 2, text = "DestGroup grass"},
		Cif_Line{kind = 2, text = "Type 0"},
		Cif_Line{kind = 2, text = "Name Empty"},
	)
	terrain, error := parse_terrain_test_lines(lines[:])
	defer destroy_terrain(&terrain)
	testing.expect_value(t, error, Terrain_Error.None)
	index, status := match_terrain_transition(&terrain, &terrain.patterns[1], &terrain.patterns[0])
	testing.expect_value(t, status, Terrain_Transition_Status.Matched)
	testing.expect_value(t, index, 1)
	_, _, _, ok := terrain_transition_fan(&terrain.transition_definitions[index], .A, 0, [3]Terrain_Point{})
	testing.expect(t, !ok)
	terrain.transitions[1].type = 1
	_, status = match_terrain_transition(&terrain, &terrain.patterns[1], &terrain.patterns[0])
	testing.expect_value(t, status, Terrain_Transition_Status.Unsupported)
}

@(test)
terrain_rejects_unknown_fields_partial_triangles_and_duplicate_ids :: proc(t: ^testing.T) {
	lines := make_terrain_fixture()
	defer delete(lines)
	lines[8].text = "Unknown 1"
	_, error := parse_terrain_test_lines(lines[:])
	testing.expect_value(t, error, Terrain_Error.Unknown_Field)
	lines[8].text = "APixelCoords 0 0 47 0 0 47"
	ordered_remove(&lines, 28)
	_, error = parse_terrain_test_lines(lines[:])
	testing.expect_value(t, error, Terrain_Error.Incomplete_Triangle_Set)
	delete(lines)
	lines = make_terrain_fixture()
	ordered_remove(&lines, 31)
	_, error = parse_terrain_test_lines(lines[:])
	testing.expect_value(t, error, Terrain_Error.Incomplete_Triangle_Set)
	delete(lines)
	lines = make_terrain_fixture()
	lines[16].text = "Id 0"
	_, error = parse_terrain_test_lines(lines[:])
	testing.expect_value(t, error, Terrain_Error.Duplicate_Id)
}

@(test)
terrain_preserves_special_groups_and_rejects_unknown_transition_definitions :: proc(t: ^testing.T) {
	lines := make_terrain_fixture()
	defer delete(lines)
	lines[len(lines) - 3].text = "DestGroup missing"
	terrain, error := parse_terrain_test_lines(lines[:])
	defer destroy_terrain(&terrain)
	testing.expect_value(t, error, Terrain_Error.None)
	resolution := resolve_terrain_transition(&terrain, &terrain.transitions[0])
	testing.expect(t, resolution.source_known)
	testing.expect(t, !resolution.destination_known)
	destroy_terrain(&terrain)
	lines[len(lines) - 3].text = "DestGroup water"
	lines[len(lines) - 1].text = "Name Missing"
	_, error = parse_terrain_test_lines(lines[:])
	testing.expect_value(t, error, Terrain_Error.Unknown_Transition)
}
