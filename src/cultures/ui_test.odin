package cultures

import "core:fmt"
import "core:testing"

valid_gui_text_lines :: proc(allocator := context.allocator) -> [dynamic]Cif_Line {
	lines := make([dynamic]Cif_Line, allocator)
	append(&lines,
		Cif_Line{kind = 1, text = "REMAPTABLESET"},
		Cif_Line{kind = 2, text = "NAME Default"},
		Cif_Line{kind = 2, text = "REMAPTABLE \"GUI\\Graphics\\default.pcx\""},
		Cif_Line{kind = 1, text = "PALETTESET"},
		Cif_Line{kind = 2, text = "NAME \"Default Plus\""},
		Cif_Line{kind = 2, text = "PALETTE \"GUI\\Graphics\\plus.pcx\""},
		Cif_Line{kind = 1, text = "TEXTMANAGER"},
		Cif_Line{kind = 2, text = "TEXTMANAGER \"text.cif\" 0"},
		Cif_Line{kind = 1, text = "BOBMANAGER"},
		Cif_Line{kind = 2, text = "BOBMANAGER \"bob.cif\""},
		Cif_Line{kind = 1, text = "SOUNDSET"},
		Cif_Line{kind = 2, text = "NAME Sounds"},
		Cif_Line{kind = 2, text = "SOUND \"click.wav\""},
		Cif_Line{kind = 1, text = "GUI_SCREEN"},
		Cif_Line{kind = 2, text = "NAME Main"},
		Cif_Line{kind = 2, text = "BACKGROUND \"screen.pcx\""},
		Cif_Line{kind = 2, text = "RESOLUTION 800 600"},
		Cif_Line{kind = 2, text = "GUI_FIELD 1 TestLayout 10 20 30 40 Default \"Default Plus\""},
		Cif_Line{kind = 2, text = "GUI_SLIDER 2 10 20 30 40 Default Default"},
	)
	return lines
}

valid_layout_text_lines :: proc(allocator := context.allocator) -> [dynamic]Cif_Line {
	lines := make([dynamic]Cif_Line, allocator)
	append(&lines,
		Cif_Line{kind = 1, text = "GUI_LAYOUT"},
		Cif_Line{kind = 2, text = "NAME TestLayout"},
		Cif_Line{kind = 2, text = "FONT \"GUI\\Graphics\\Fonts\\Font16.fnt\""},
		Cif_Line{kind = 2, text = "BOB_UP_LEFT \"GUI\\Graphics\\gui.bmd\" 0 4 6 -2"},
		Cif_Line{kind = 2, text = "BOB_UP_CENTER"},
		Cif_Line{kind = 2, text = "BOB_UP_RIGHT"},
		Cif_Line{kind = 2, text = "BOB_MIDDLE_LEFT 8"},
		Cif_Line{kind = 2, text = "BOB_MIDDLE_CENTER"},
		Cif_Line{kind = 2, text = "BOB_MIDDLE_RIGHT"},
		Cif_Line{kind = 2, text = "BOB_DOWN_LEFT"},
		Cif_Line{kind = 2, text = "BOB_DOWN_CENTER"},
		Cif_Line{kind = 2, text = "BOB_DOWN_RIGHT"},
	)
	return lines
}

parse_test_gui :: proc(gui_lines, layout_lines: []Cif_Line) -> (Gui, Gui_Error, [dynamic]u8, [dynamic]u8) {
	gui_data := make_cif_text_fixture(gui_lines)
	layout_data := make_cif_text_fixture(layout_lines)
	gui, error := parse_gui(gui_data[:], layout_data[:])
	return gui, error, gui_data, layout_data
}

@(test)
gui_reads_screens_styles_controls_and_all_layout_part_forms :: proc(t: ^testing.T) {
	gui_lines := valid_gui_text_lines()
	layout_lines := valid_layout_text_lines()
	defer delete(gui_lines)
	defer delete(layout_lines)
	gui, error, gui_data, layout_data := parse_test_gui(gui_lines[:], layout_lines[:])
	defer destroy_gui(&gui)
	defer delete(gui_data)
	defer delete(layout_data)
	testing.expect_value(t, error, Gui_Error.None)
	testing.expect_value(t, len(gui.layouts), 1)
	if len(gui.layouts) == 1 {
		layout := &gui.layouts[0]
		testing.expect_value(t, layout.name, "TestLayout")
		testing.expect_value(t, layout.font, "GUI\\Graphics\\Fonts\\Font16.fnt")
		testing.expect_value(t, layout.parts[0].has_sprite, true)
		testing.expect_value(t, layout.parts[0].width, 4)
		testing.expect_value(t, layout.parts[0].height, 6)
		testing.expect_value(t, layout.parts[0].extra, -2)
		testing.expect_value(t, len(layout.parts[1].args), 0)
		testing.expect_value(t, len(layout.parts[3].args), 1)
	}
}

@(test)
gui_static_text_ids_and_default_language_are_explicit :: proc(t: ^testing.T) {
	initial_args := []string{"Button", "Layout", "0", "0", "10", "10", "Default", "Default", "0", "101", "3"}
	button_args := make([dynamic]string, len(initial_args))
	copy(button_args[:], initial_args)
	defer delete(button_args)
	button := Definition_Field{key = "GUI_BUTTON", args = button_args}
	id, present := gui_display_text_id(&button)
	testing.expect(t, present)
	testing.expect_value(t, id, 3)
	button.args[10] = "65535"
	_, present = gui_display_text_id(&button)
	testing.expect(t, !present)
	button.args[10] = "invalid"
	_, present = gui_display_text_id(&button)
	testing.expect(t, !present)
	button.key = "GUI_BITMAPBUTTON"
	button.args[10] = "3"
	_, present = gui_display_text_id(&button)
	testing.expect(t, !present)
	button.key = "GUI_FIELD"
	button.args[9] = "7"
	button.args[10] = "3"
	id, present = gui_display_text_id(&button)
	testing.expect(t, present)
	testing.expect_value(t, id, 7)

	gui_lines := valid_gui_text_lines(context.temp_allocator)
	layout_lines := valid_layout_text_lines(context.temp_allocator)
	gui, error, gui_data, layout_data := parse_test_gui(gui_lines[:], layout_lines[:])
	defer destroy_gui(&gui)
	defer delete(gui_lines)
	defer delete(layout_lines)
	defer delete(gui_data)
	defer delete(layout_data)
	testing.expect_value(t, error, Gui_Error.None)
	path, found := gui_default_language_path(&gui)
	testing.expect(t, found)
	testing.expect_value(t, path, "text.cif")
}

@(test)
gui_validates_layout_sprite_dimensions_and_fonts :: proc(t: ^testing.T) {
	gui_lines := valid_gui_text_lines()
	layout_lines := valid_layout_text_lines()
	gui, _, gui_data, layout_data := parse_test_gui(gui_lines[:], layout_lines[:])
	defer destroy_gui(&gui)
	defer delete(gui_lines)
	defer delete(layout_lines)
	defer delete(gui_data)
	defer delete(layout_data)

	record := []Bitmap_Record{{encoding = 1, width = 4, height = 2}}
	bmd_data := make_bmd_fixture(record, []u8{1, 'x', 0}, []u32{0, 0xffffffff})
	library, _ := parse_bmd(bmd_data[:])
	font_record := []Bitmap_Record{{encoding = 1, width = 1, height = 1}}
	fnt_data := make_fnt_fixture(font_record, []u8{0}, []u32{0})
	font, _ := parse_fnt(fnt_data[:])
	defer destroy_bmd(&library)
	defer destroy_fnt(&font)
	defer delete(bmd_data)
	defer delete(fnt_data)
	libraries := []Named_Bmd{{name = "gui/graphics/gui.bmd", library = library}}
	fonts := []Named_Fnt{{name = "gui/graphics/fonts/font16.fnt", font = font}}
	checked, error := validate_layout_assets(gui.layouts[:], libraries, fonts)
	testing.expect_value(t, error, Gui_Error.None)
	testing.expect_value(t, checked, 1)

	gui.layouts[0].parts[0].height = 1
	checked, error = validate_layout_assets(gui.layouts[:], libraries, fonts)
	testing.expect_value(t, error, Gui_Error.Dimension_Mismatch)
	testing.expect_value(t, checked, 0)
	gui.layouts[0].parts[0].height = 6
	gui.layouts[0].parts[0].width = 5
	_, error = validate_layout_assets(gui.layouts[:], libraries, fonts)
	testing.expect_value(t, error, Gui_Error.Dimension_Mismatch)
}

@(test)
gui_rejects_unknown_styles_layouts_fields_and_singletons :: proc(t: ^testing.T) {
	gui_lines := valid_gui_text_lines()
	layout_lines := valid_layout_text_lines()
	gui_lines[17].text = "GUI_FIELD 1 TestLayout 10 20 30 40 Default Missing"
	_, error, gui_data, layout_data := parse_test_gui(gui_lines[:], layout_lines[:])
	testing.expect_value(t, error, Gui_Error.Unknown_Style)
	delete(gui_data)
	delete(layout_data)

	gui_lines[17].text = "GUI_FIELD 1 TestLayout 10 20 30 40 Default \"Default Plus\" 0 7 0 1 MissingOutline"
	_, error, gui_data, layout_data = parse_test_gui(gui_lines[:], layout_lines[:])
	testing.expect_value(t, error, Gui_Error.Unknown_Style)
	delete(gui_data)
	delete(layout_data)

	gui_lines[17].text = "GUI_FIELD 1 MissingLayout 10 20 30 40 Default Default"
	_, error, gui_data, layout_data = parse_test_gui(gui_lines[:], layout_lines[:])
	testing.expect_value(t, error, Gui_Error.Unknown_Layout)
	delete(gui_data)
	delete(layout_data)

	gui_lines[17].text = "UNKNOWN 1"
	_, error, gui_data, layout_data = parse_test_gui(gui_lines[:], layout_lines[:])
	testing.expect_value(t, error, Gui_Error.Unknown_Field)
	delete(gui_data)
	delete(layout_data)
	gui_lines[17].text = "GUI_FIELD 1 TestLayout 10 20 30 40 Default \"Default Plus\""

	ordered_remove(&gui_lines, 7)
	ordered_remove(&gui_lines, 6)
	_, error, gui_data, layout_data = parse_test_gui(gui_lines[:], layout_lines[:])
	defer delete(gui_lines)
	defer delete(layout_lines)
	defer delete(gui_data)
	defer delete(layout_data)
	testing.expect_value(t, error, Gui_Error.Invalid_Singleton)
}

@(test)
gui_rejects_duplicate_names_bad_geometry_and_missing_layout_parts :: proc(t: ^testing.T) {
	gui_lines := valid_gui_text_lines()
	layout_lines := valid_layout_text_lines()
	append(&gui_lines,
		Cif_Line{kind = 1, text = "REMAPTABLESET"},
		Cif_Line{kind = 2, text = "NAME Default"},
	)
	_, error, gui_data, layout_data := parse_test_gui(gui_lines[:], layout_lines[:])
	testing.expect_value(t, error, Gui_Error.Duplicate_Name)
	delete(gui_data)
	delete(layout_data)
	ordered_remove(&gui_lines, len(gui_lines) - 1)
	ordered_remove(&gui_lines, len(gui_lines) - 1)

	gui_lines[16].text = "RESOLUTION zero 600"
	_, error, gui_data, layout_data = parse_test_gui(gui_lines[:], layout_lines[:])
	testing.expect_value(t, error, Gui_Error.Invalid_Resolution)
	delete(gui_data)
	delete(layout_data)
	gui_lines[16].text = "RESOLUTION 800 600"

	_, error, gui_data, layout_data = parse_test_gui(gui_lines[:], layout_lines[:len(layout_lines) - 1])
	defer delete(gui_lines)
	defer delete(layout_lines)
	defer delete(gui_data)
	defer delete(layout_data)
	testing.expect_value(t, error, Gui_Error.Missing_Layout_Part)
}

@(test)
gui_background_tiling_slots_and_palette_indices_are_explicit :: proc(t: ^testing.T) {
	layout_lines := valid_layout_text_lines()
	defer delete(layout_lines)
	lines := make_cif_text_fixture(layout_lines[:])
	defer delete(lines)
	definition, error := parse_definition(lines[:])
	defer destroy_definition(&definition)
	layout, layout_error := build_gui_layout(&definition.sections[0])
	testing.expect_value(t, layout_error, Gui_Error.None)
	testing.expect(t, gui_layout_has_background(&layout))
	for i in 1 ..< len(layout.parts) { layout.parts[i].has_sprite = false }
	layout.parts[0].has_sprite = false
	testing.expect(t, !gui_layout_has_background(&layout))
	layout.parts[0].args = []string{"8"}
	testing.expect_value(t, gui_layout_text_inset(&layout), 8)
	layout.parts[0].args = []string{"invalid"}
	testing.expect_value(t, gui_layout_text_inset(&layout), 0)
	layout.parts[0].args = []string{"8", "extra"}
	testing.expect_value(t, gui_layout_text_inset(&layout), 0)
	layout.parts[0].args = []string{"8"}
	layout.parts[0].has_sprite = true
	testing.expect_value(t, gui_layout_text_inset(&layout), 0)
	layout.parts[0].has_sprite = false
	layout.parts[4].has_sprite = true
	testing.expect(t, gui_layout_has_background(&layout))
	horizontal, vertical := gui_layout_tile_axes(0)
	testing.expect(t, !horizontal && !vertical)
	horizontal, vertical = gui_layout_tile_axes(1)
	testing.expect(t, horizontal && !vertical)
	horizontal, vertical = gui_layout_tile_axes(3)
	testing.expect(t, !horizontal && vertical)
	horizontal, vertical = gui_layout_tile_axes(4)
	testing.expect(t, horizontal && vertical)
	testing.expect_value(t, gui_char_slot(31), -1)
	testing.expect_value(t, gui_char_slot(32), 0)
	testing.expect_value(t, gui_char_slot(65), 33)
	testing.expect_value(t, gui_char_slot(252), 220)
	palette: [256]Rgb
	palette[7] = Rgb{12, 34, 56}
	color, opaque := gui_palette_pixel(&palette, 7)
	testing.expect(t, opaque)
	testing.expect_value(t, color, Rgb{12, 34, 56})
	_, opaque = gui_palette_pixel(&palette, 0)
	testing.expect(t, !opaque)
}

@(test)
gui_palette_remap_uses_original_weighted_nearest_colours :: proc(t: ^testing.T) {
	source, destination: [256]Rgb
	for i in 0 ..< len(destination) { destination[i] = Rgb{255, 255, 255} }
	source[1] = Rgb{100, 80, 60}
	destination[4] = Rgb{100, 80, 60}
	source[2] = Rgb{0, 0, 0}
	destination[5] = Rgb{0, 0, 1} // Blue weight 29.
	destination[6] = Rgb{1, 0, 0} // Red weight 15 wins despite coming second.
	remap := gui_palette_remap(&source, &destination)
	testing.expect_value(t, remap[1], 4)
	testing.expect_value(t, remap[2], 6)
	color, opaque := gui_remapped_palette_pixel(&remap, &destination, 1)
	testing.expect(t, opaque)
	testing.expect_value(t, color, source[1])
	_, opaque = gui_remapped_palette_pixel(&remap, &destination, 0)
	testing.expect(t, !opaque)

	// Equal scores preserve the first destination entry, as in 0x483a30.
	source = {}
	destination = {}
	for i in 0 ..< len(destination) { destination[i] = Rgb{255, 255, 255} }
	destination[7] = Rgb{1, 0, 0}
	destination[8] = Rgb{1, 0, 0}
	remap = gui_palette_remap(&source, &destination)
	testing.expect_value(t, remap[0], 7)
}

@(test)
gui_text_metrics_and_outline_composition_match_original_controls :: proc(t: ^testing.T) {
	widths := make([]int, 74)
	defer delete(widths)
	widths[33] = 7 // A
	widths[0x49] = 3 // Original whitespace advance source.
	testing.expect_value(t, gui_text_glyph_slot(' '), 0x49)
	testing.expect_value(t, gui_text_glyph_slot('\t'), 0x49)
	testing.expect_value(t, gui_text_glyph_slot('A'), 33)
	testing.expect_value(t, gui_font_advance(widths[:], 'A'), 8)
	testing.expect_value(t, gui_font_advance(widths[:], ' '), 4)
	testing.expect_value(t, gui_font_text_width(widths[:], "A A"), 21)
	testing.expect_value(t, gui_font_text_width(widths[:], " "), 5)
	testing.expect_value(t, gui_font_text_width(widths[:], ""), 1)
	// The measurement includes one final pixel, not one extra pixel per word.
	testing.expect_value(t, gui_font_text_width(widths[:], "AA"), 17)

	expected_x := []int{-1, 0, 1, 0}
	expected_y := []int{0, -1, 0, 1}
	for pass in 0 ..< 4 {
		x, y, present := gui_text_outline_offset(pass)
		testing.expect(t, present)
		testing.expect_value(t, x, expected_x[pass])
		testing.expect_value(t, y, expected_y[pass])
	}
	_, _, present := gui_text_outline_offset(4)
	testing.expect(t, !present)

	initial_args := []string{"Button", "Layout", "0", "0", "10", "10", "Default", "Default", "0", "101", "3", "2151", "1", "Font Outline"}
	args := make([dynamic]string, len(initial_args))
	copy(args[:], initial_args)
	defer delete(args)
	field := Definition_Field{key = "GUI_BUTTON", args = args}
	style, enabled := gui_text_outline_style(&field)
	testing.expect(t, enabled)
	testing.expect_value(t, style, "Font Outline")
	field.args[12] = "0"
	_, enabled = gui_text_outline_style(&field)
	testing.expect(t, !enabled)
	field.key = "GUI_FIELD"
	field.args[11] = "1"
	field.args[12] = "Font Outline"
	style, enabled = gui_text_outline_style(&field)
	testing.expect(t, enabled)
	testing.expect_value(t, style, "Font Outline")
	field.key = "GUI_BITMAPBUTTON"
	_, enabled = gui_text_outline_style(&field)
	testing.expect(t, !enabled)
}

@(test)
gui_viking_sequences_use_compiled_animation_types_and_declared_resources :: proc(t: ^testing.T) {
	testing.expect_value(t, gui_viking_bottom_origin(600, 385), 215)
	sequence, present := gui_viking_sequence(18)
	testing.expect(t, present)
	testing.expect_value(t, sequence.first, 460)
	testing.expect_value(t, sequence.last, 460)
	testing.expect_value(t, sequence.static_library_sprite, 460)
	testing.expect_value(t, sequence.palette, "Animation Viking_Pause1")
	testing.expect_value(t, sequence.library, "GUI\\Graphics\\gui_rahmen_packed.bmd")

	sequence, present = gui_viking_sequence(16)
	testing.expect(t, present)
	testing.expect_value(t, sequence.first, 1)
	testing.expect_value(t, sequence.last, 60)
	testing.expect_value(t, sequence.library, "GUI\\Graphics\\GUI_Viking_Pause1_packed.bmd")

	sequence, present = gui_viking_sequence(17)
	testing.expect(t, present)
	testing.expect_value(t, sequence.last, 27)
	// Hola shares the eye/look library in the original compiled table.
	testing.expect_value(t, sequence.library, "GUI\\Graphics\\GUI_Viking_Eye_Look_packed.bmd")
	testing.expect_value(t, gui_next_viking_sequence(18), 16)
	testing.expect_value(t, gui_next_viking_sequence(17), 18)
	testing.expect_value(t, gui_next_viking_sequence(99), 18)
	_, present = gui_viking_sequence(10)
	testing.expect(t, !present)
}

@(test)
gui_bitmap_buttons_select_declared_per_state_artwork :: proc(t: ^testing.T) {
	// Argument layout of an installed GUI_BITMAPBUTTON_O control: two style
	// names, a blank field, tooltip/text IDs, then five sprite indices.
	initial := []string{
		"MainMenu Multi", "Papyrus8_NoBackground", "46", "405", "59", "68",
		"MainDisplay", "MainDisplay", "0", "102", "7", "8", "9", "8", "7",
		"2157", "MenuSet", "1",
	}
	args := make([dynamic]string, len(initial))
	copy(args[:], initial)
	defer delete(args)
	field := Definition_Field{key = "GUI_BITMAPBUTTON_O", args = args}

	expected := [5]int{7, 8, 9, 8, 7}
	for state in 0 ..< GUI_BITMAP_STATE_COUNT {
		sprite, present := gui_bitmap_button_sprite(&field, state)
		testing.expect(t, present)
		testing.expect_value(t, sprite, expected[state])
	}
	_, present := gui_bitmap_button_sprite(&field, GUI_BITMAP_STATE_COUNT)
	testing.expect(t, !present)
	_, present = gui_bitmap_button_sprite(&field, -1)
	testing.expect(t, !present)

	// Other control kinds carry no per-state sprite list.
	field.key = "GUI_BUTTON"
	_, present = gui_bitmap_button_sprite(&field, 0)
	testing.expect(t, !present)

	testing.expect_value(t, gui_bitmap_state_name(0), "normal")
	testing.expect_value(t, gui_bitmap_state_name(1), "hover")
	testing.expect_value(t, gui_bitmap_state_name(2), "pressed")
}

@(test)
gui_button_state_follows_pointer_and_forced_inspection :: proc(t: ^testing.T) {
	// Inside 100,200 60x40: hover; outside or on the far edge: normal.
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, 130, 220, 0), 1)
	// A held pointer button selects the pressed artwork, and leaving the control
	// drops back to the ordinary frame even while the button is held.
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, 130, 220, 0, true), 2)
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, 90, 220, 0, true), 0)
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, 99, 220, 0), 0)
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, 160, 220, 0), 0)
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, 130, 240, 0), 0)
	// A disabled pointer leaves deterministic captures on the normal state.
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, -1, -1, 0), 0)
	// A forced inspection state wins, and degenerate rectangles never hover.
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 60, 40, -1, -1, 2), 2)
	testing.expect_value(t, gui_control_state_for_pointer(100, 200, 0, 40, 100, 220, 0), 0)
}

@(test)
gui_cursor_hotspot_controls_do_not_paint_menu_artwork :: proc(t: ^testing.T) {
	hotspot_args := []string{
		"MoorH", "Papyrus16_NoBackground", "650", "0", "92", "81",
		"Default", "Default", "0", "", "GUI\\Graphics\\gui_rahmen_packed.bmd", "97",
	}
	hotspot_dynamic := make([dynamic]string, len(hotspot_args))
	copy(hotspot_dynamic[:], hotspot_args)
	defer delete(hotspot_dynamic)
	field := Definition_Field{key = "GUI_FIELD_CUSTOM", args = hotspot_dynamic}
	testing.expect(t, gui_control_is_cursor_hotspot(&field))
	field.key = "GUI_FIELD_CUSTOM_O"
	testing.expect(t, gui_control_is_cursor_hotspot(&field))

	title_args := []string{
		"Screen Title", "Papyrus16_NoBackground", "250", "0", "374", "76",
		"Shield_Top", "Shield_Top", "0", "", "GUI\\Graphics\\gui_rahmen_packed.bmd", "16",
	}
	title_dynamic := make([dynamic]string, len(title_args))
	copy(title_dynamic[:], title_args)
	defer delete(title_dynamic)
	title := Definition_Field{key = "GUI_FIELD_CUSTOM", args = title_dynamic}
	testing.expect(t, !gui_control_is_cursor_hotspot(&title))

	// Only custom fields can be hotspots; a plain bitmap button keeps its art.
	button_args := make([dynamic]string, len(hotspot_args))
	copy(button_args[:], hotspot_args)
	defer delete(button_args)
	button := Definition_Field{key = "GUI_BITMAPBUTTON", args = button_args}
	testing.expect(t, !gui_control_is_cursor_hotspot(&button))
}

@(test)
gui_style_palettes_select_the_record_for_the_control_state :: proc(t: ^testing.T) {
	// Installed styles list one record per state: Campaign declares Campaign,
	// Campaign_MouseOver, Campaign_Pressed, Campaign, Campaign. Styles whose
	// records repeat one file have no per-state colour variation.
	lines := make([dynamic]Cif_Line, context.allocator)
	defer delete(lines)
	append(&lines,
		Cif_Line{kind = 1, text = "REMAPTABLESET"},
		Cif_Line{kind = 2, text = "NAME Campaign"},
		Cif_Line{kind = 2, text = "REMAPTABLE \"palettes/ordinary.pcx\""},
		Cif_Line{kind = 2, text = "REMAPTABLE \"palettes/mouseover.pcx\""},
		Cif_Line{kind = 2, text = "REMAPTABLE \"palettes/pressed.pcx\""},
	)
	base := valid_gui_text_lines()
	defer delete(base)
	for line in base { append(&lines, line) }
	layout_lines := valid_layout_text_lines()
	defer delete(layout_lines)
	gui, error, gui_data, layout_data := parse_test_gui(lines[:], layout_lines[:])
	defer destroy_gui(&gui)
	defer delete(gui_data)
	defer delete(layout_data)
	testing.expect_value(t, error, Gui_Error.None)

	path, remapped, found := gui_style_path_at(&gui, "Campaign", 0)
	testing.expect(t, found)
	testing.expect(t, remapped)
	testing.expect_value(t, path, "palettes/ordinary.pcx")
	path, _, _ = gui_style_path_at(&gui, "Campaign", 1)
	testing.expect_value(t, path, "palettes/mouseover.pcx")
	path, _, _ = gui_style_path_at(&gui, "Campaign", 2)
	testing.expect_value(t, path, "palettes/pressed.pcx")
	// States without their own record fall back to the first record.
	path, _, _ = gui_style_path_at(&gui, "Campaign", 3)
	testing.expect_value(t, path, "palettes/ordinary.pcx")
	// Unknown styles are reported, never silently mapped to a table.
	_, _, found = gui_style_path_at(&gui, "Missing", 0)
	testing.expect(t, !found)
}

@(test)
gui_screen_filter_matches_names_case_insensitively :: proc(t: ^testing.T) {
	testing.expect(t, gui_name_matches("MP Network Screen", "network"))
	testing.expect(t, gui_name_matches("MP Network Screen", "MP NETWORK"))
	testing.expect(t, gui_name_matches("Credits Screen", "credits"))
	testing.expect(t, !gui_name_matches("Main Screen", "MP Network"))
	testing.expect(t, !gui_name_matches("Credits Screen", "MP Network"))
	testing.expect(t, !gui_name_matches("Main Screen", "Main Screen Extra"))
	testing.expect(t, !gui_name_matches("Main Screen", ""))
}

@(test)
scenario_rows_read_installed_map_text_files :: proc(t: ^testing.T) {
	lines := make([dynamic]Cif_Line, context.allocator)
	defer delete(lines)
	append(&lines,
		Cif_Line{kind = 1, text = "text"},
		Cif_Line{kind = 2, text = "sn 0 \"Bone Valley\""},
		Cif_Line{kind = 2, text = "s \"A valley full of bones.\""},
		Cif_Line{kind = 2, text = "sn 10 \"Viking\""},
		Cif_Line{kind = 2, text = "s \"Ralf\""},
	)
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	definition, error := parse_definition(data[:])
	defer destroy_definition(&definition)
	testing.expect_value(t, error, Definition_Error.None)
	name, description, ok := scenario_row_from_definition(&definition)
	testing.expect(t, ok)
	testing.expect_value(t, name, "Bone Valley")
	testing.expect_value(t, description, "A valley full of bones.")
}

@(test)
palette_buttons_declare_their_board_artwork :: proc(t: ^testing.T) {
	field := Definition_Field{key = "GUI_PALETTEBUTTON"}
	field.args = make([dynamic]string, 17)
	defer delete(field.args)
	values := [17]string{
		"Campaign Segment", "Papyrus16_NoBackground", "165", "0", "545", "479",
		"Campaign", "Campaign", "0", "", "GUI/Graphics/Gui_Campaign1_packed.bmd",
		"65535", "3", "2501", "Campaign", "MenuSet", "1",
	}
	for value, index in values { field.args[index] = value }
	library, sprite, ok := gui_palette_button(&field)
	testing.expect(t, ok)
	testing.expect_value(t, library, "GUI/Graphics/Gui_Campaign1_packed.bmd")
	testing.expect_value(t, sprite, 3)

	// Missing arguments stay unresolved instead of guessing artwork.
	short := Definition_Field{key = "GUI_PALETTEBUTTON"}
	short.args = make([dynamic]string, 5)
	defer delete(short.args)
	_, _, ok = gui_palette_button(&short)
	testing.expect(t, !ok)
}

@(test)
menu_text_sizes_come_from_declared_font_names_on_multiples_of_ten :: proc(t: ^testing.T) {
	testing.expect_value(t, gui_font_size("Papyrus20_NoBackground"), 20)
	testing.expect_value(t, gui_font_size("Papyrus16_NoBackground"), 20)
	testing.expect_value(t, gui_font_size("Papyrus8_NoBackground"), 10)
	testing.expect_value(t, gui_font_size("Papyrus24_NoBackground"), 20)
	// Names without a declared size fall back to the default text size.
	testing.expect_value(t, gui_font_size("Headline"), GUI_DEFAULT_TEXT_SIZE)
	testing.expect_value(t, gui_text_size_step(13), 10)
	testing.expect_value(t, gui_text_size_step(15), 20)
	testing.expect_value(t, gui_text_size_step(3), 10)
}

@(test)
beginner_scenario_rows_carry_the_beginner_marker :: proc(t: ^testing.T) {
	// Rows now carry their family from the content folder that produced them, so the
	// marker is the row's family rather than a suffix in the installed text.
	row := Gui_Scenario_Row{name = "Bone Valley", family = .Beginner}
	testing.expect(t, scenario_row_is_beginner(row))
	row = Gui_Scenario_Row{name = "Bone Valley"}
	testing.expect(t, !scenario_row_is_beginner(row))
	// Only the declared Beginner Scenarios screen filters the installed texts.
	testing.expect(t, gui_screen_lists_beginner_scenarios("Select Easy Map Screen"))
	testing.expect(t, !gui_screen_lists_beginner_scenarios("Select Campaign Screen"))
}

@(test)
scenario_text_skips_leading_control_bytes_and_titles_use_the_headline_size :: proc(t: ^testing.T) {
	testing.expect_value(t, gui_scenario_text("\x02\x01Prospecting for gold"), "Prospecting for gold")
	testing.expect_value(t, gui_scenario_text("Bone Valley"), "Bone Valley")
	testing.expect_value(t, gui_scenario_text("\x00\x00"), "")
	testing.expect(t, gui_font_is_headline("Headline"))
	testing.expect(t, !gui_font_is_headline("Papyrus16_NoBackground"))
	testing.expect_value(t, gui_font_size("Headline", GUI_TITLE_TEXT_SIZE), 30)
}

@(test)
listbox_scroll_keeps_the_selected_row_visible :: proc(t: ^testing.T) {
	// Five rows fit: the first four selections stay at the top.
	testing.expect_value(t, gui_listbox_first_row(0, 5), 0)
	testing.expect_value(t, gui_listbox_first_row(4, 5), 0)
	// The fifth selection scrolls by one row, and later selections follow it.
	testing.expect_value(t, gui_listbox_first_row(5, 5), 1)
	testing.expect_value(t, gui_listbox_first_row(12, 5), 8)
	// Degenerate geometry does not divide or scroll.
	testing.expect_value(t, gui_listbox_first_row(3, 0), 0)
}

@(test)
listbox_scroll_bar_and_keyboard_move_the_first_row :: proc(t: ^testing.T) {
	// A selection already in view leaves a scrolled list where it is.
	testing.expect_value(t, gui_listbox_keep_visible(6, 8, 5), 6)
	// Above or below the view, the list moves the least that shows it.
	testing.expect_value(t, gui_listbox_keep_visible(6, 2, 5), 2)
	testing.expect_value(t, gui_listbox_keep_visible(6, 13, 5), 9)
	// A 100-pixel track with a 20-pixel thumb, 25 rows of which 5 fit: the thumb
	// at the top shows row 0, at the bottom row 20, half way row 10.
	testing.expect_value(t, gui_listbox_first_at(0, 100, 20, 25, 5), 0)
	testing.expect_value(t, gui_listbox_first_at(100, 100, 20, 25, 5), 20)
	testing.expect_value(t, gui_listbox_first_at(50, 100, 20, 25, 5), 10)
	// Nothing to scroll.
	testing.expect_value(t, gui_listbox_first_at(50, 100, 20, 4, 5), 0)
}

@(test)
listbox_rows_come_from_the_screen_s_map_family :: proc(t: ^testing.T) {
	testing.expect_value(t, gui_screen_row_filter("Select Easy Map Screen"), Gui_Row_Filter.Beginner)
	testing.expect_value(t, gui_screen_row_filter("Single Tutorial Screen"), Gui_Row_Filter.Tutorial)
	testing.expect_value(t, gui_screen_row_filter("Select Campaign Screen"), Gui_Row_Filter.All)
	tutorial := Gui_Scenario_Row{name = "Tutorial 1", family = .Tutorial}
	testing.expect(t, scenario_row_is_tutorial(tutorial))
	freeplay := Gui_Scenario_Row{name = "The clan lords", family = .Installed}
	testing.expect(t, !scenario_row_is_tutorial(freeplay))
}

make_named_screen :: proc(name: string) -> Definition_Section {
	section := Definition_Section{kind = "GUI_SCREEN"}
	section.fields = make([dynamic]Definition_Field, 1)
	field := Definition_Field{key = "NAME"}
	field.args = make([dynamic]string, 1)
	field.args[0] = name
	section.fields[0] = field
	return section
}

destroy_named_screens :: proc(screens: []Definition_Section) {
	for &section in screens {
		for &field in section.fields { delete(field.args) }
		delete(section.fields)
	}
}

@(test)
focused_menu_set_comes_from_the_declared_screen_names :: proc(t: ^testing.T) {
	screens := make([]Definition_Section, 7)
	defer delete(screens)
	screens[0] = make_named_screen("Options Screen")
	screens[1] = make_named_screen("Main Screen")
	screens[2] = make_named_screen("Singleplayer Screen")
	screens[3] = make_named_screen("Single Tutorial Screen")
	screens[4] = make_named_screen("Select Easy Map Screen")
	screens[5] = make_named_screen("Select Map Screen")
	screens[6] = make_named_screen("MP Lobby")
	defer destroy_named_screens(screens)

	rows, missing := gui_focused_screen_indices(screens, context.temp_allocator)
	testing.expect_value(t, missing, 0)
	testing.expect_value(t, len(rows), len(GUI_FOCUSED_SCREEN_NAMES))
	testing.expect_value(t, rows[0], 1)
	testing.expect_value(t, rows[1], 2)
	testing.expect_value(t, rows[2], 3)
	testing.expect_value(t, rows[3], 4)
	testing.expect_value(t, rows[4], 5)
	testing.expect_value(t, rows[5], 6)

	// A missing menu is reported, and the resolvable ones keep their order.
	partial := make([]Definition_Section, 2)
	defer delete(partial)
	partial[0] = make_named_screen("main screen")
	partial[1] = make_named_screen("Singleplayer Screen")
	defer destroy_named_screens(partial)
	// Four of the six focused screens are absent from this fixture: the lowercase
	// "main screen" name does not match the declared "Main Screen", and the other
	// select screens were never added.
	rows, missing = gui_focused_screen_indices(partial, context.temp_allocator)
	testing.expect_value(t, missing, len(GUI_FOCUSED_SCREEN_NAMES) - 2)
	testing.expect_value(t, len(rows), 2)
	testing.expect_value(t, rows[0], 0)
	testing.expect_value(t, rows[1], 1)
}

@(test)
display_text_collapses_whitespace_and_preview_stems_follow_the_map_family :: proc(t: ^testing.T) {
	testing.expect_value(t, gui_display_text("Bone Valley  (for beginners)"), "Bone Valley (for beginners)")
	testing.expect_value(t, gui_display_text("  Heirs of Vinland \t (for beginners) "), "Heirs of Vinland (for beginners)")
	testing.expect_value(t, gui_display_text("Tutorial 1"), "Tutorial 1")

	for pair in ([4][2]string{
		{"data_m\\i_001_txt.cif", "i_001"},
		{"data_m\\f_010_etxt.cif", "f_010"},
		{"data_m\\f_003_etxt.cif", "f_003"},
		{"data_m\\c1_01_a_txt.cif", "c1_01_a"},
	}) {
		source := pair[0]
		expected := pair[1]
		stem, ok := gui_preview_stem(source)
		testing.expect(t, ok)
		testing.expect_value(t, stem, expected)
	}
	_, ok := gui_preview_stem("data_m\\not_a_text.bmd")
	testing.expect(t, !ok)
}

@(test)
gui_screen_filters_ignore_case_and_separators :: proc(t: ^testing.T) {
	testing.expect(t, gui_name_matches("Singleplayer Screen", "Single Player"))
	testing.expect(t, gui_name_matches("Singleplayer Screen", "singleplayer"))
	testing.expect(t, gui_name_matches("Single Tutorial Screen", "tutorial"))
	testing.expect(t, gui_name_matches("Main Screen", "main"))
	testing.expect(t, !gui_name_matches("Main Screen", "multiplayer"))
	testing.expect(t, !gui_name_matches("Main Screen", ""))
}

@(test)
the_app_opens_on_the_focused_menus_by_default :: proc(t: ^testing.T) {
	testing.expect_value(t, initial_viewer_mode(.None, Map_Focus{}), Viewer_Mode.GUI)
	testing.expect_value(t, initial_viewer_mode(.GUI, Map_Focus{}), Viewer_Mode.GUI)
	testing.expect_value(t, initial_viewer_mode(.Map, Map_Focus{}), Viewer_Mode.Map)
	testing.expect_value(t, initial_viewer_mode(.Sprites, Map_Focus{}), Viewer_Mode.Sprites)
	// A requested map view keeps the map inspector.
	focused := Map_Focus{has = true}
	testing.expect_value(t, initial_viewer_mode(.None, focused), Viewer_Mode.Map)
}

@(test)
list_rows_use_a_white_fill_with_grey_or_red_outlines_and_an_orange_selection :: proc(t: ^testing.T) {
	normal_fill, normal_outline := gui_text_colors(GUI_LISTBOX_FONT_STYLE)
	testing.expect(t, normal_fill.r > 200 && normal_fill.g > 200 && normal_fill.b > 200)
	testing.expect(t, normal_outline.r > normal_outline.b && normal_outline.r < 200)
	// Hover keeps the white fill and only the outline turns red.
	hover_fill, _ := gui_text_colors(GUI_LISTBOX_HOVER_FONT_STYLE)
	testing.expect(t, hover_fill.r > 200 && hover_fill.g > 200 && hover_fill.b > 200)
	testing.expect(t, GUI_HOVER_OUTLINE.r > GUI_HOVER_OUTLINE.g + 80)
	testing.expect(t, GUI_HOVER_OUTLINE.r > GUI_HOVER_OUTLINE.b + 80)
	// The selected row is orange, not white.
	selected_fill, _ := gui_text_colors(GUI_LISTBOX_SELECTED_FONT_STYLE)
	testing.expect(t, selected_fill.r > selected_fill.b + 120 && selected_fill.g > selected_fill.b + 60)
}

@(test)
row_text_files_resolve_to_their_mission_scripts_and_picture_paths :: proc(t: ^testing.T) {
	bs := u8(92)
	for pair in ([4][2]string{
		{fmt.aprintf("data_m%ci_001_txt.cif", bs), fmt.aprintf("data_m%ci_001.cif", bs)},
		{fmt.aprintf("data_m%cf_010_etxt.cif", bs), fmt.aprintf("data_m%cf_010_e.cif", bs)},
		{fmt.aprintf("data_m%cm_001_atxt.cif", bs), fmt.aprintf("data_m%cm_001_a.cif", bs)},
		{fmt.aprintf("data_m%cc1_01_a_txt.cif", bs), fmt.aprintf("data_m%cc1_01_a.cif", bs)},
	}) {
		script, ok := gui_script_path(pair[0])
		testing.expect(t, ok)
		testing.expect_value(t, script, pair[1])
	}
	_, ok := gui_script_path("data_m/i_001.map")
	testing.expect(t, !ok)
	testing.expect_value(t, preview_archive_path(fmt.aprintf("data_m%cF_010.pcx", bs)), "data_m/F_010.pcx")
}
