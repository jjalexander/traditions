package cultures

import "core:testing"

make_layer_fixture :: proc(unit: int, encoded: []u8, decoded_size: u32, allocator := context.allocator) -> [dynamic]u8 {
	buffer := make([dynamic]u8, 0, 21 + len(encoded), allocator)
	append(&buffer, 1, 'k', 'c', 'p', 'X')
	if unit == 1 {
		append(&buffer, '8')
	} else {
		append(&buffer, '6')
	}
	append(&buffer, 'e', 'l', 'r', 0, 0, 0xee, 0xee)
	append_u32(&buffer, decoded_size)
	append_u32(&buffer, u32(20 + len(encoded)))
	append(&buffer, ..encoded)
	return buffer
}

make_chunk_fixture :: proc(tag: string, payload: []u8, buffer: ^[dynamic]u8) {
	append(buffer, ..transmute([]u8)tag)
	append_u32(buffer, u32(len(payload)))
	append(buffer, ..payload)
}

make_map_fixture :: proc(chunks: []Map_Chunk, footer: []u8 = nil, version: u16 = 12, width: u16 = 4, depth: u16 = 4, allocator := context.allocator) -> [dynamic]u8 {
	buffer := make([dynamic]u8, allocator)
	append_u16(&buffer, version)
	append_u16(&buffer, width)
	append_u16(&buffer, depth)
	for chunk in chunks {
		make_chunk_fixture(chunk.tag, chunk.payload, &buffer)
	}
	append(&buffer, ..footer)
	append(&buffer, 'd', 'n', 'e', 0)
	append_u32(&buffer, 0)
	return buffer
}

make_nall_fixture :: proc(names: []string, placements: []Landscape_Placement, allocator := context.allocator) -> [dynamic]u8 {
	buffer := make([dynamic]u8, allocator)
	append_u32(&buffer, u32(len(names)))
	for name in names {
		append(&buffer, u8(len(name)))
		append(&buffer, ..transmute([]u8)name)
		append(&buffer, 0)
	}
	append_u32(&buffer, u32(len(placements)))
	for placement in placements {
		append_u16(&buffer, placement.x)
		append_u16(&buffer, placement.y)
		append_u16(&buffer, placement.name_id)
	}
	return buffer
}

@(test)
map_layer_decodes_one_byte_runs_and_zero_length_literals :: proc(t: ^testing.T) {
	data := make_layer_fixture(1, []u8{0xe4, 1}, 100)
	defer delete(data)
	decoded, error := decode_map_layer(data[:])
	testing.expect_value(t, error, Map_Error.None)
	testing.expect_value(t, len(decoded), 100)
	for value in decoded {
		testing.expect_value(t, value, u8(1))
	}
	delete(decoded)

	zero := make_layer_fixture(1, []u8{0, 0x81, 0xff}, 1)
	defer delete(zero)
	decoded, error = decode_map_layer(zero[:])
	defer delete(decoded)
	testing.expect_value(t, error, Map_Error.None)
	expect_bytes(t, decoded, []u8{0xff})
}

@(test)
map_layer_decodes_two_byte_runs_and_literals :: proc(t: ^testing.T) {
	data := make_layer_fixture(2, []u8{0x83, 0x7e, 0, 2, 1, 0, 2, 0}, 10)
	defer delete(data)
	decoded, error := decode_map_layer(data[:])
	defer delete(decoded)
	testing.expect_value(t, error, Map_Error.None)
	expect_bytes(t, decoded, []u8{0x7e, 0, 0x7e, 0, 0x7e, 0, 1, 0, 2, 0})
}

@(test)
map_layer_rejects_truncated_overlong_and_unused_bytes :: proc(t: ^testing.T) {
	truncated := make_layer_fixture(2, []u8{0x81, 1}, 2)
	_, error := decode_map_layer(truncated[:])
	testing.expect_value(t, error, Map_Error.Truncated_Layer)
	delete(truncated)

	overlong := make_layer_fixture(1, []u8{0x82, 1}, 1)
	_, error = decode_map_layer(overlong[:])
	testing.expect_value(t, error, Map_Error.Layer_Overflow)
	delete(overlong)

	unused := make_layer_fixture(1, []u8{0x81, 1, 0}, 1)
	_, error = decode_map_layer(unused[:])
	testing.expect_value(t, error, Map_Error.Unused_Layer_Data)
	delete(unused)
}

@(test)
nall_decodes_names_and_placements :: proc(t: ^testing.T) {
	placements := []Landscape_Placement{{x = 6, y = 4, name_id = 0}, {x = 8, y = 6, name_id = 1}}
	data := make_nall_fixture([]string{"tree", "water"}, placements)
	defer delete(data)
	landscape, error := parse_nall(data[:])
	defer destroy_landscape(&landscape)
	testing.expect_value(t, error, Map_Error.None)
	testing.expect_value(t, len(landscape.names), 2)
	testing.expect_value(t, len(landscape.placements), 2)
	if len(landscape.placements) == 2 && len(landscape.names) == 2 {
		testing.expect_value(t, landscape.placements[0].x, u16(6))
		testing.expect_value(t, landscape.names[landscape.placements[1].name_id], "water")
	}
}

@(test)
nall_rejects_unknown_names_unterminated_strings_and_trailing_bytes :: proc(t: ^testing.T) {
	unknown := make_nall_fixture([]string{"tree"}, []Landscape_Placement{{name_id = 1}})
	_, error := parse_nall(unknown[:])
	testing.expect_value(t, error, Map_Error.Invalid_Name_Id)
	delete(unknown)

	unterminated := make_nall_fixture([]string{"tree"}, nil)
	unterminated[9] = 1
	_, error = parse_nall(unterminated[:])
	testing.expect_value(t, error, Map_Error.Invalid_Nall)
	delete(unterminated)

	trailing := make_nall_fixture([]string{"tree"}, []Landscape_Placement{{name_id = 0}})
	append(&trailing, 'x')
	_, error = parse_nall(trailing[:])
	testing.expect_value(t, error, Map_Error.Invalid_Nall)
	delete(trailing)
}

@(test)
map_parses_chunks_layers_footer_and_landscape :: proc(t: ^testing.T) {
	layer := make_layer_fixture(1, []u8{0x84, 7}, 4)
	nall := make_nall_fixture([]string{"tree"}, []Landscape_Placement{{x = 1, y = 2, name_id = 0}})
	chunks := []Map_Chunk{
		{tag = "iehm", payload = layer[:]},
		{tag = "nall", payload = nall[:]},
		{tag = "cesx", payload = transmute([]u8)string("roads")},
	}
	data := make_map_fixture(chunks, transmute([]u8)string("unknown footer"))
	parsed, error := parse_map(data[:])
	defer destroy_map(&parsed)
	testing.expect_value(t, error, Map_Error.None)
	testing.expect_value(t, parsed.version, u16(12))
	testing.expect_value(t, parsed.width, u16(4))
	testing.expect_value(t, parsed.depth, u16(4))
	testing.expect_value(t, len(parsed.chunks), 3)
	testing.expect_value(t, string(parsed.footer), "unknown footer")
	validation, validation_error := validate_map(&parsed)
	testing.expect_value(t, validation_error, Map_Error.None)
	testing.expect_value(t, validation.layers, 1)
	testing.expect_value(t, validation.placements, 1)
	delete(data)
	delete(nall)
	delete(layer)
}

@(test)
map_checks_known_layer_sizes_and_placement_bounds :: proc(t: ^testing.T) {
	layer := make_layer_fixture(1, []u8{0x83, 7}, 3)
	data := make_map_fixture([]Map_Chunk{{tag = "iehm", payload = layer[:]}})
	parsed, error := parse_map(data[:])
	testing.expect_value(t, error, Map_Error.None)
	_, validation_error := validate_map(&parsed)
	testing.expect_value(t, validation_error, Map_Error.Invalid_Layer_Size)
	destroy_map(&parsed)
	delete(data)
	delete(layer)

	nall := make_nall_fixture([]string{"tree"}, []Landscape_Placement{{x = 4, y = 0, name_id = 0}})
	data = make_map_fixture([]Map_Chunk{{tag = "nall", payload = nall[:]}})
	parsed, error = parse_map(data[:])
	defer destroy_map(&parsed)
	defer delete(data)
	defer delete(nall)
	_, validation_error = validate_map(&parsed)
	testing.expect_value(t, validation_error, Map_Error.Placement_Out_Of_Bounds)
}

@(test)
map_rejects_legacy_truncated_chunks_and_missing_terminators :: proc(t: ^testing.T) {
	legacy := make_map_fixture(nil, version = 6)
	_, error := parse_map(legacy[:])
	testing.expect_value(t, error, Map_Error.Unsupported_Version)
	delete(legacy)

	truncated := make_map_fixture([]Map_Chunk{{tag = "nall", payload = []u8{'a', 'b', 'c'}}})
	truncated[10] = 20
	_, error = parse_map(truncated[:])
	testing.expect_value(t, error, Map_Error.Invalid_Chunk)
	delete(truncated)

	missing := make_map_fixture(nil)
	missing[len(missing) - 8] = 'x'
	_, error = parse_map(missing[:])
	testing.expect_value(t, error, Map_Error.Missing_Terminator)
	delete(missing)
}

@(test)
map_without_cesx_has_no_footer :: proc(t: ^testing.T) {
	layer := make_layer_fixture(1, []u8{0x84, 7}, 4)
	data := make_map_fixture([]Map_Chunk{{tag = "iehm", payload = layer[:]}}, version = 11)
	parsed, error := parse_map(data[:])
	defer destroy_map(&parsed)
	defer delete(data)
	defer delete(layer)
	testing.expect_value(t, error, Map_Error.None)
	testing.expect_value(t, parsed.version, u16(11))
	testing.expect_value(t, len(parsed.footer), 0)
}
