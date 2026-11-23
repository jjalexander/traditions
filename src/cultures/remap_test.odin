package cultures

import "core:testing"

append_test_u16 :: proc(data: ^[dynamic]u8, value: u16) {
	append(data, u8(value), u8(value >> 8))
}

append_test_u32 :: proc(data: ^[dynamic]u8, value: u32) {
	append(data, u8(value), u8(value >> 8), u8(value >> 16), u8(value >> 24))
}

append_cdf_test_name :: proc(data: ^[dynamic]u8, name: string) {
	start := len(data)
	append(data, ..transmute([]u8)name)
	for len(data) - start < REMAP_CDF_NAME_BYTES {
		append(data, 0)
	}
}

make_cdf_remap_fixture :: proc(allocator := context.allocator) -> [dynamic]u8 {
	data := make([dynamic]u8, allocator)
	append_test_u32(&data, 2)
	for table_index in 0 ..< 2 {
		append_cdf_test_name(&data, "Base A" if table_index == 0 else "Base B")
		append_test_u32(&data, 55)
		for i in 0 ..< 256 {
			append(&data, u8(i + table_index))
		}
		append_test_u32(&data, 50)
		for i in 0 ..< 256 {
			append_test_u32(&data, u32(i) * 0x00010101 + 0x0000a000)
		}
	}
	append_test_u32(&data, 1)
	append_cdf_test_name(&data, "Derived")
	append_test_u16(&data, 0)
	append_test_u16(&data, 4)
	return data
}

make_valid_remap_definition :: proc(allocator := context.allocator) -> [dynamic]Cif_Line {
	lines := make([dynamic]Cif_Line, allocator)
	append(&lines,
		Cif_Line{kind = 1, text = "RemapTable"},
		Cif_Line{kind = 2, text = "Name \"Base A\""},
		Cif_Line{kind = 2, text = "FileName \"base-a.pcx\""},
		Cif_Line{kind = 1, text = "RemapTable"},
		Cif_Line{kind = 2, text = "Name \"Base B\""},
		Cif_Line{kind = 2, text = "FileName \"base-b.pcx\""},
		Cif_Line{kind = 1, text = "RemapTable16"},
		Cif_Line{kind = 2, text = "Name Derived"},
		Cif_Line{kind = 2, text = "RemapTable \"Base A\" 4"},
	)
	return lines
}

@(test)
cdf_remaps_decode_exact_records_palettes_and_derived_indices :: proc(t: ^testing.T) {
	data := make_cdf_remap_fixture()
	defer delete(data)
	remaps, error := parse_cdf_remaps(data[:])
	defer destroy_cdf_remaps(&remaps)
	testing.expect_value(t, error, Remap_Cdf_Error.None)
	testing.expect_value(t, len(remaps.tables), 2)
	testing.expect_value(t, len(remaps.derived), 1)
	if len(remaps.tables) == 2 {
		testing.expect_value(t, remaps.tables[0].name, "Base A")
		testing.expect_value(t, remaps.tables[0].declared_remap_entries, u32(55))
		testing.expect_value(t, remaps.tables[0].declared_palette_entries, u32(50))
		testing.expect_value(t, remaps.tables[0].remap[10], u8(10))
		testing.expect_value(t, remaps.tables[1].remap[10], u8(11))
		testing.expect_value(t, remaps.tables[0].palette[1], u32(0x0001a101))
	}
	if len(remaps.derived) == 1 {
		testing.expect_value(t, remaps.derived[0].name, "Derived")
		testing.expect_value(t, remaps.derived[0].base_index, u16(0))
		testing.expect_value(t, remaps.derived[0].selector, u16(4))
	}

	lines := make_valid_remap_definition()
	text := make_cif_text_fixture(lines[:])
	definitions, definition_error := parse_remap_definitions(text[:])
	defer delete(lines)
	defer delete(text)
	defer destroy_remap_definitions(&definitions)
	testing.expect_value(t, definition_error, Remap_Cdf_Error.None)
	testing.expect_value(t, validate_remaps(&remaps, &definitions), Remap_Cdf_Error.None)
}

@(test)
cdf_remaps_reject_truncation_trailing_data_bad_names_and_base_indices :: proc(t: ^testing.T) {
	data := make_cdf_remap_fixture()
	defer delete(data)
	_, error := parse_cdf_remaps(data[:len(data) - 1])
	testing.expect_value(t, error, Remap_Cdf_Error.Truncated)
	append(&data, 0)
	_, error = parse_cdf_remaps(data[:])
	testing.expect_value(t, error, Remap_Cdf_Error.Trailing_Data)
	shrink(&data, len(data) - 1)

	base_end := 4 + 2 * REMAP_CDF_RECORD_BYTES
	data[base_end + 4 + 30] = 2
	data[base_end + 4 + 31] = 0
	_, error = parse_cdf_remaps(data[:])
	testing.expect_value(t, error, Remap_Cdf_Error.Invalid_Base_Index)
	data[base_end + 4 + 30] = 0

	data[4] = 0
	_, error = parse_cdf_remaps(data[:])
	testing.expect_value(t, error, Remap_Cdf_Error.Invalid_Name)
}

@(test)
remap_definitions_reject_unknown_fields_and_mismatched_binary_records :: proc(t: ^testing.T) {
	lines := make_valid_remap_definition()
	defer delete(lines)
	lines[2].text = "Unknown value"
	text := make_cif_text_fixture(lines[:])
	_, error := parse_remap_definitions(text[:])
	testing.expect_value(t, error, Remap_Cdf_Error.Unknown_Field)
	delete(text)

	lines[2].text = "FileName \"base-a.pcx\""
	lines[8].text = "RemapTable \"Base B\" 4"
	text = make_cif_text_fixture(lines[:])
	definitions, definition_error := parse_remap_definitions(text[:])
	defer destroy_remap_definitions(&definitions)
	defer delete(text)
	testing.expect_value(t, definition_error, Remap_Cdf_Error.None)
	data := make_cdf_remap_fixture()
	remaps, _ := parse_cdf_remaps(data[:])
	defer destroy_cdf_remaps(&remaps)
	defer delete(data)
	testing.expect_value(t, validate_remaps(&remaps, &definitions), Remap_Cdf_Error.Definition_Mismatch)
}

@(test)
remap_color_lookup_preserves_indices_and_reports_unknown_names :: proc(t: ^testing.T) {
	data := make_cdf_remap_fixture()
	defer delete(data)
	remaps, error := parse_cdf_remaps(data[:])
	defer destroy_cdf_remaps(&remaps)
	testing.expect_value(t, error, Remap_Cdf_Error.None)

	table, index, found := remap_color_index(&remaps, "base a", 10)
	testing.expect(t, found && table == 0 && index == 10)
	table, index, found = remap_color_index(&remaps, "BASE B", 10)
	testing.expect(t, found && table == 1 && index == 11)
	table, index, found = remap_color_index(&remaps, "Derived", 0x8f)
	testing.expect(t, found && table == 0 && index == 0x4f)
	table, index, found = remap_color_index(&remaps, "", 0xa5)
	testing.expect(t, found && table == 0 && index == 0xa5)
	table, index, found = remap_color_index(&remaps, "not an original table", 0xa5)
	testing.expect(t, !found)

	empty: Cdf_Remaps
	table, index, found = remap_color_index(&empty, "", 0xa5)
	testing.expect(t, !found)
}

@(test)
sprite_rgb_uses_shared_palette_for_source_and_remapped_indices :: proc(t: ^testing.T) {
	data := make_cdf_remap_fixture()
	defer delete(data)
	remaps, error := parse_cdf_remaps(data[:])
	defer destroy_cdf_remaps(&remaps)
	testing.expect_value(t, error, Remap_Cdf_Error.None)
	identity: [256]Rgb
	identity[10] = Rgb{15, 0, 0}
	identity[70] = Rgb{7, 131, 143}
	identity[112] = Rgb{243, 255, 255}
	// The source-authoring palette is deliberately magenta at this entry. It
	// must not be interpreted as the destination palette or transparency.
	remaps.tables[0].palette[10] = 0x00ff00ff

	rgb, found := resolve_sprite_rgb(&remaps, &identity, "", 70)
	testing.expect(t, found && rgb == Rgb{7, 131, 143})
	rgb, found = resolve_sprite_rgb(&remaps, &identity, "", 112)
	testing.expect(t, found && rgb == Rgb{243, 255, 255})
	rgb, found = resolve_sprite_rgb(&remaps, &identity, "Base A", 10)
	testing.expect(t, found && rgb == Rgb{15, 0, 0})
	rgb, found = resolve_sprite_rgb(&remaps, &identity, "Derived", 0x8f)
	testing.expect(t, found && rgb == identity[0x4f])
	rgb, found = resolve_sprite_rgb(&remaps, &identity, "missing", 70)
	testing.expect(t, !found)
	rgb, found = resolve_sprite_rgb(&remaps, nil, "", 70)
	testing.expect(t, !found)
	rgb, found = resolve_sprite_rgb(&remaps, nil, "Base A", 10)
	testing.expect(t, !found)
	rgb, found = resolve_sprite_rgb(&remaps, &identity, "", 0)
	testing.expect(t, found && rgb == Rgb{})
}
