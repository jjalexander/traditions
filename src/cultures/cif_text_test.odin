package cultures

import "core:testing"

make_cif_text_fixture :: proc(lines: []Cif_Line, allocator := context.allocator) -> [dynamic]u8 {
	plain_text := make([dynamic]u8, context.temp_allocator)
	plain_index := make([dynamic]u8, context.temp_allocator)
	for line in lines {
		append_u32(&plain_index, u32(len(plain_text)))
		append(&plain_text, line.kind)
		append(&plain_text, ..transmute([]u8)line.text)
		append(&plain_text, 0)
	}
	encrypted_text := encrypt_cif_test_block(plain_text[:], context.temp_allocator)
	encrypted_index := encrypt_cif_test_block(plain_index[:], context.temp_allocator)
	buffer := make([dynamic]u8, allocator)
	append_u16(&buffer, 65)
	append_u16(&buffer, 1)
	append_u32(&buffer, u32(len(lines)))
	append_u32(&buffer, u32(len(lines)))
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(plain_index)))
	append(&buffer, ..encrypted_index)
	append_u16(&buffer, 1)
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(plain_text)))
	append(&buffer, ..encrypted_text)
	delete(plain_text)
	delete(plain_index)
	delete(encrypted_text, context.temp_allocator)
	delete(encrypted_index, context.temp_allocator)
	return buffer
}

delete_test_arguments :: proc(args: ^[dynamic]string) {
	for arg in args {
		delete(arg)
	}
	delete(args^)
}

@(test)
definition_reads_sections_and_quoted_arguments_in_order :: proc(t: ^testing.T) {
	lines := []Cif_Line{
		{kind = 1, text = "REMAPTABLESET"},
		{kind = 2, text = "NAME \"Player One\""},
		{kind = 2, text = "REMAPTABLE \"GUI\\Graphics\\one.pcx\""},
		{kind = 1, text = "EMPTY"},
	}
	data := make_cif_text_fixture(lines)
	defer delete(data)
	definition, error := parse_definition(data[:])
	defer destroy_definition(&definition)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(definition.sections), 2)
	if len(definition.sections) == 2 && len(definition.sections[0].fields) == 2 {
		name, ok := section_name(&definition.sections[0])
		testing.expect(t, ok)
		testing.expect_value(t, name, "Player One")
		testing.expect_value(t, definition.sections[0].fields[1].args[0], "GUI\\Graphics\\one.pcx")
	}
}

@(test)
argument_parser_handles_empty_quoted_concatenated_and_escaped_values :: proc(t: ^testing.T) {
	args, error := parse_field_arguments("one \"\" \"two words\" pre\"mid dle\"post \\\"quoted\\\"")
	defer delete_test_arguments(&args)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(args), 5)
	if len(args) == 5 {
		testing.expect_value(t, args[0], "one")
		testing.expect_value(t, args[1], "")
		testing.expect_value(t, args[2], "two words")
		testing.expect_value(t, args[3], "premid dlepost")
		testing.expect_value(t, args[4], "\"quoted\"")
	}
}

@(test)
argument_parser_rejects_unclosed_quotes_and_trailing_escapes :: proc(t: ^testing.T) {
	_, error := parse_field_arguments("\"unterminated")
	testing.expect_value(t, error, Definition_Error.Invalid_Quote)
	_, error = parse_field_arguments("value\\")
	testing.expect_value(t, error, Definition_Error.Invalid_Quote)
}

@(test)
definition_rejects_fields_before_sections_and_empty_documents :: proc(t: ^testing.T) {
	data := make_cif_text_fixture([]Cif_Line{{kind = 2, text = "NAME value"}})
	_, error := parse_definition(data[:])
	testing.expect_value(t, error, Definition_Error.Field_Outside_Section)
	delete(data)

	data = make_cif_text_fixture(nil)
	_, error = parse_definition(data[:])
	defer delete(data)
	testing.expect_value(t, error, Definition_Error.No_Sections)
}

VALID_ANIMATION_LINES := [18]Cif_Line{
		{kind = 1, text = "AnimationType"},
		{kind = 2, text = "Name \"Walk Test\""},
		{kind = 2, text = "BobLibrary \"base_packed.bmd\""},
		{kind = 2, text = "BobOffset 2"},
		{kind = 2, text = "Frames 3"},
		{kind = 2, text = "Bobs 0 1"},
		{kind = 2, text = "Bobs 2"},
		{kind = 2, text = "Speed 12"},
		{kind = 2, text = "ShadowBobLibrary \"base_masked.bmd\""},
		{kind = 2, text = "ShadowBobOffset 4"},
		{kind = 2, text = "CarryGoodRemapTables \"Player A\" PlayerB"},
		{kind = 2, text = "Event 1 7"},
		{kind = 2, text = "EventSound \"bell sound\""},
		{kind = 2, text = "Replays 3"},
		{kind = 2, text = "StartDirection 2"},
		{kind = 2, text = "EndDirection 5"},
		{kind = 2, text = "Mode 1"},
	{kind = 1, text = "view_only"},
}

valid_animation_lines :: proc() -> []Cif_Line {
	return VALID_ANIMATION_LINES[:]
}

make_empty_bmd :: proc(sprite_count: int, allocator := context.allocator) -> (Bmd_File, [dynamic]u8) {
	records := make([]Bitmap_Record, sprite_count, context.temp_allocator)
	defer delete(records, context.temp_allocator)
	data := make_bmd_fixture(records, nil, nil, allocator)
	library, error := parse_bmd(data[:], allocator)
	assert(error == .None)
	return library, data
}

@(test)
animation_reads_fragmented_frames_events_and_directions :: proc(t: ^testing.T) {
	data := make_cif_text_fixture(valid_animation_lines())
	defer delete(data)
	set, error := parse_animations(data[:])
	defer destroy_animations(&set)
	testing.expect_value(t, error, Animation_Error.None)
	testing.expect_value(t, len(set.animations), 1)
	if len(set.animations) == 1 {
		animation := &set.animations[0]
		testing.expect_value(t, animation.name, "Walk Test")
		testing.expect_value(t, len(animation.bobs), 3)
		testing.expect_value(t, animation.bobs[2], 2)
		testing.expect_value(t, len(animation.carry_good_remap_tables), 2)
		testing.expect_value(t, animation.carry_good_remap_tables[0], "Player A")
		testing.expect_value(t, animation.events[0].frame, 1)
		testing.expect_value(t, animation.event_sounds[0], "bell sound")
		testing.expect_value(t, animation.start_direction, 2)
		testing.expect_value(t, animation.end_direction, 5)
		packed_frames := selected_animation_frames(animation.bobs[:], animation.bob_offset)
		defer delete(packed_frames)
		// The shadow frame is BobOffset + Bob + ShadowBobOffset (0x414ce1).
		shadow_frames := selected_animation_frames(animation.bobs[:], animation.bob_offset + animation.shadow_bob_offset)
		defer delete(shadow_frames)
		expected_packed := [3]int{2, 3, 4}
		for expected, i in expected_packed { testing.expect_value(t, packed_frames[i], expected) }
		expected_shadow := [3]int{6, 7, 8}
		for expected, i in expected_shadow { testing.expect_value(t, shadow_frames[i], expected) }

		packed, packed_data := make_empty_bmd(5)
		shadow, shadow_data := make_empty_bmd(9)
		defer destroy_bmd(&packed)
		defer destroy_bmd(&shadow)
		defer delete(packed_data)
		defer delete(shadow_data)
		reference := validate_animation(animation, &packed, &shadow)
		testing.expect_value(t, reference.error, Animation_Reference_Error.None)
		animation.shadow_bob_offset = 6
		reference = validate_animation(animation, &packed, &shadow)
		testing.expect_value(t, reference.error, Animation_Reference_Error.Shadow_Out_Of_Bounds)
		testing.expect_value(t, reference.frame, 1)
		animation.shadow_bob_library = ""
		animation.shadow_bob_offset = 4
		reference = validate_animation(animation, &packed, nil)
		testing.expect_value(t, reference.error, Animation_Reference_Error.None)
	}
}

@(test)
animation_retains_duplicate_declaration_names :: proc(t: ^testing.T) {
	first := valid_animation_lines()
	second := valid_animation_lines()[:len(valid_animation_lines()) - 1]
	lines := make([dynamic]Cif_Line, context.temp_allocator)
	defer delete(lines)
	append(&lines, ..first)
	append(&lines, ..second)
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	set, error := parse_animations(data[:])
	defer destroy_animations(&set)
	testing.expect_value(t, error, Animation_Error.None)
	testing.expect_value(t, len(set.animations), 2)
	if len(set.animations) == 2 {
		testing.expect_value(t, set.animations[0].name, set.animations[1].name)
	}
}

@(test)
animation_rejects_bad_counts_unknown_fields_and_unterminated_strings :: proc(t: ^testing.T) {
	bad_count := make([dynamic]Cif_Line, context.temp_allocator)
	append(&bad_count, ..valid_animation_lines())
	bad_count[5].text = "Bobs 0"
	data := make_cif_text_fixture(bad_count[:])
	_, error := parse_animations(data[:])
	testing.expect_value(t, error, Animation_Error.Invalid_Value)
	delete(data)

	bad_count[5].text = "Bobs 0 1"
	bad_count[2].text = "Unknown 1"
	data = make_cif_text_fixture(bad_count[:])
	_, error = parse_animations(data[:])
	testing.expect_value(t, error, Animation_Error.Unknown_Field)
	delete(data)

	bad_count[2].text = "Name \"unterminated"
	data = make_cif_text_fixture(bad_count[:])
	defer delete(data)
	defer delete(bad_count)
	_, error = parse_animations(data[:])
	testing.expect_value(t, error, Animation_Error.Invalid_Definition)
}
