package cultures

import "core:math"
import "core:testing"

@(test)
selection_heart_sprite_empties_one_frame_per_twenty_life :: proc(t: ^testing.T) {
	testing.expect_value(t, selection_heart_sprite(200), 256)
	testing.expect_value(t, selection_heart_sprite(199), 256)
	testing.expect_value(t, selection_heart_sprite(180), 257)
	testing.expect_value(t, selection_heart_sprite(100), 261)
	testing.expect_value(t, selection_heart_sprite(0), 266)
	testing.expect_value(t, selection_heart_sprite(-5), 266)
	testing.expect_value(t, selection_heart_sprite(300), 256)
}

@(test)
selection_pulse_is_a_triangle_over_819_ms :: proc(t: ^testing.T) {
	testing.expect_value(t, selection_pulse_triangle(0), 0)
	testing.expect_value(t, selection_pulse_triangle(204), 127)
	testing.expect_value(t, selection_pulse_triangle(409), 255)
	testing.expect_value(t, selection_pulse_triangle(410), 255)
	testing.expect_value(t, selection_pulse_triangle(819), 0)
}

@(test)
selection_body_level_swings_between_40_and_87 :: proc(t: ^testing.T) {
	testing.expect_value(t, selection_body_level(0), 40)
	testing.expect_value(t, selection_body_level(409), 87)
	testing.expect_value(t, selection_body_level(819), 40)
	// ShadingFactor 0 leaves the neutral level (0x4137b5).
	testing.expect_value(t, selection_body_level(409, 64, 0), 64)
}

@(test)
gouraud_level_scale_matches_the_person_brightness_table :: proc(t: ^testing.T) {
	cases := [?][2]int{{16, 67}, {40, 90}, {64, 133}, {87, 174}, {111, 200}, {128, 210}, {0, 57}}
	for c in cases {
		testing.expectf(t, gouraud_level_scale(c[0], 64, 0.05, 0.6) == c[1], "level %d: got %d, want %d", c[0], gouraud_level_scale(c[0], 64, 0.05, 0.6), c[1])
	}
}

@(test)
gouraud_header_reads_n_and_the_curve_and_checks_the_table_size :: proc(t: ^testing.T) {
	// A synthetic file: N = 64, 0.05, 0.6, then (2N + 1) x 256 zero bytes.
	data := make([]u8, 10 + 129 * 256)
	defer delete(data)
	data[0], data[1] = 64, 0
	lo_bits := transmute(u32)f32(0.05)
	hi_bits := transmute(u32)f32(0.6)
	for i in 0 ..< 4 {
		data[2 + i] = u8(lo_bits >> (8 * u32(i)))
		data[6 + i] = u8(hi_bits >> (8 * u32(i)))
	}
	header, ok := parse_gouraud_header(data)
	testing.expect(t, ok)
	testing.expect_value(t, header.neutral, 64)
	testing.expect(t, math.abs(header.lo - 0.05) < 1e-6)
	testing.expect(t, math.abs(header.hi - 0.6) < 1e-6)
	testing.expect_value(t, len(data), 33034)

	// A truncated table or a short file is refused and falls back to the defaults.
	short, short_ok := parse_gouraud_header(data[:len(data) - 1])
	testing.expect(t, !short_ok)
	testing.expect_value(t, short, GOURAUD_DEFAULT)
	_, tiny_ok := parse_gouraud_header(data[:4])
	testing.expect(t, !tiny_ok)
}

@(test)
selection_body_brightness_starts_dark_and_peaks_bright :: proc(t: ^testing.T) {
	view: Map_View
	view.gouraud = GOURAUD_DEFAULT
	view.selection_heart.time_ms = 0
	testing.expect(t, math.abs(selection_body_brightness(&view) - 90.0 / 133.0) < 1e-5)
	view.selection_heart.time_ms = 409
	testing.expect(t, math.abs(selection_body_brightness(&view) - 174.0 / 133.0) < 1e-5)
	// A view that never read gouraud.dat uses the installation's values.
	view.gouraud = {}
	testing.expect(t, math.abs(selection_body_brightness(&view) - 174.0 / 133.0) < 1e-5)
}

@(test)
selection_house_takes_the_raw_pulse :: proc(t: ^testing.T) {
	// No ShadingFactor blend (0x418bc4): the level is the pulse, 16..111.
	testing.expect_value(t, selection_body_level(0, 64, SELECTION_HOUSE_SHADING), 16)
	testing.expect_value(t, selection_body_level(409, 64, SELECTION_HOUSE_SHADING), 111)
	testing.expect_value(t, selection_body_level(819, 64, SELECTION_HOUSE_SHADING), 16)
	// So the house swings from 67/133 to 200/133 of its neutral colour.
	testing.expect(t, math.abs(selection_brightness(0, GOURAUD_DEFAULT, SELECTION_HOUSE_SHADING) - 67.0 / 133.0) < 1e-5)
	testing.expect(t, math.abs(selection_brightness(409, GOURAUD_DEFAULT, SELECTION_HOUSE_SHADING) - 200.0 / 133.0) < 1e-5)
	testing.expect(t, math.abs(selection_brightness(819, GOURAUD_DEFAULT, SELECTION_HOUSE_SHADING) - 67.0 / 133.0) < 1e-5)

	view: Map_View
	view.selection_heart.time_ms = 409
	testing.expect(t, math.abs(selection_house_brightness(&view) - 200.0 / 133.0) < 1e-5)
	testing.expect(t, math.abs(selection_body_brightness(&view) - 174.0 / 133.0) < 1e-5)
}

@(test)
selection_holds_a_creature_or_a_house :: proc(t: ^testing.T) {
	creature, house := selection_after_click(3, -1)
	testing.expect_value(t, creature, 3)
	testing.expect_value(t, house, -1)
	creature, house = selection_after_click(-1, 5)
	testing.expect_value(t, creature, -1)
	testing.expect_value(t, house, 5)
	// A creature in front of a house wins the click.
	creature, house = selection_after_click(3, 5)
	testing.expect_value(t, creature, 3)
	testing.expect_value(t, house, -1)
	// Empty ground clears both.
	creature, house = selection_after_click(-1, -1)
	testing.expect_value(t, creature, -1)
	testing.expect_value(t, house, -1)

	viewer := Viewer{selected_creature = 2, selected_house = -1}
	viewer_select_house(&viewer, 4)
	testing.expect_value(t, viewer.selected_creature, -1)
	testing.expect_value(t, viewer.selected_house, 4)
	viewer_select_creature(&viewer, 1)
	testing.expect_value(t, viewer.selected_creature, 1)
	testing.expect_value(t, viewer.selected_house, -1)
	// Clearing one leaves the other as it was.
	viewer_select_house(&viewer, -1)
	testing.expect_value(t, viewer.selected_creature, 1)
}
