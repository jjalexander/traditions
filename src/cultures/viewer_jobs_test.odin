package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
trade_list_rows_scroll_and_take_the_pointer :: proc(t: ^testing.T) {
	origin := rl.Vector2{100, 50}
	// A short list shows every row at full width and does not scroll.
	testing.expect_value(t, trade_list_row_width(9), TRADE_LIST_W)
	testing.expect_value(t, trade_list_clamp_first(5, 9), 0)
	// A long list narrows for its arrows and scrolls no further than its last page.
	testing.expect_value(t, TRADE_VISIBLE_ROWS, 18)
	testing.expect_value(t, TRADE_SCROLL_ROWS, 6)
	testing.expect_value(t, trade_list_row_width(30), TRADE_LIST_W - 20)
	testing.expect_value(t, trade_list_clamp_first(-3, 30), 0)
	testing.expect_value(t, trade_list_clamp_first(20, 30), 12)

	for scale in i32(1) ..= 2 {
		for row in 4 ..< 4 + TRADE_VISIBLE_ROWS {
			found, ok := trade_list_row_at(origin, scale, 4, 30, trade_list_row_centre(origin, scale, 4, 30, row))
			testing.expect(t, ok)
			testing.expect_value(t, found, row)
		}
		s := f32(scale)
		// Not above the box, not on the arrows' strip, not below the last row.
		_, above := trade_list_row_at(origin, scale, 0, 30, origin + rl.Vector2{40, TRADE_LIST_Y - 1} * s)
		testing.expect(t, !above)
		_, on_arrows := trade_list_row_at(origin, scale, 0, 30, origin + rl.Vector2{TRADE_LIST_X + TRADE_LIST_W - 5, 60} * s)
		testing.expect(t, !on_arrows)
		_, below := trade_list_row_at(origin, scale, 0, 3, origin + rl.Vector2{40, TRADE_LIST_Y + 3 * INGAME_ROW + 1} * s)
		testing.expect(t, !below)
	}
}

@(test)
trade_window_opens_below_the_mouse_and_stays_on_screen :: proc(t: ^testing.T) {
	testing.expect_value(t, trade_window_place(rl.Vector2{300, 200}, 1920, 1080, 1), rl.Vector2{290, 220})
	testing.expect_value(t, trade_window_place(rl.Vector2{300, 200}, 3840, 2160, 2), rl.Vector2{280, 240})
	// Near the bottom-right corner it is pushed back inside.
	testing.expect_value(t, trade_window_place(rl.Vector2{1900, 1000}, 1920, 1080, 1), rl.Vector2{1920 - TRADE_WINDOW_WIDTH, 1080 - TRADE_WINDOW_HEIGHT})
	testing.expect_value(t, trade_window_place(rl.Vector2{2, 2}, 1920, 1080, 1), rl.Vector2{0, 22})
}

@(test)
trade_rows_indent_with_the_arrow :: proc(t: ^testing.T) {
	testing.expect_value(t, trade_row_text(0, "Woodcutter"), "Woodcutter")
	testing.expect_value(t, trade_row_text(1, "Joiner"), "  \xa7  Joiner")
	testing.expect_value(t, trade_row_text(3, "[ Bowmaker"), "            \xa7  [ Bowmaker")
	testing.expect_value(t, ingame_glyph_slot(0xa7), 0x87)
	testing.expect_value(t, ingame_glyph_slot('['), 0x3b)
	testing.expect_value(t, ingame_glyph_slot(' '), INGAME_SPACE_SLOT)
}

@(test)
trade_rows_follow_the_original_order :: proc(t: ^testing.T) {
	// The data tree lists the woodcutter first; the original's table puts the
	// constructor and carrier before him and his joiner one level in. A job the
	// table lacks keeps its place and depth at the end.
	options := []Trade_Option{
		{job = 0}, {job = 50}, {job = 16}, {job = 55, current = true}, {job = 56}, {job = 54}, {job = 58}, {job = 57}, {job = 60}, {job = 73}, {job = 199, depth = 4},
	}
	order_trade_rows(options)
	jobs := [?]int{0, 55, 60, 50, 16, 57, 58, 56, 54, 73, 199}
	depths := [?]int{0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 4}
	for option, i in options {
		testing.expect_value(t, option.job, jobs[i])
		testing.expect_value(t, option.depth, depths[i])
	}
	testing.expect(t, options[1].current)
}

@(test)
ring_coins_go_clockwise_from_the_top :: proc(t: ^testing.T) {
	centre := rl.Vector2{1029, 863}
	// The first coin is straight above, 50 pixels out; the next 40 degrees on.
	testing.expect_value(t, ring_coin_rect(0, centre, 1), rl.Rectangle{1013, 797, 32, 32})
	// sin 40 * 50 = 32.1, cos 40 * 50 = 38.3, both truncated.
	testing.expect_value(t, ring_coin_rect(1, centre, 1), rl.Rectangle{1029 + 32 - 16, 863 - 16 - 38, 32, 32})
	// Nine coins fill the first circle; the tenth starts the next, 85 out.
	testing.expect_value(t, ring_coin_rect(9, centre, 1), rl.Rectangle{1013, 863 - 16 - 85, 32, 32})
	// At scale 2 every offset doubles around the same mouse point.
	testing.expect_value(t, ring_coin_rect(0, centre, 2), rl.Rectangle{1029 - 32, 863 - 132, 64, 64})
	for i in 0 ..< 4 {
		found, ok := ring_coin_at(4, centre, 1, rect_middle(ring_coin_rect(i, centre, 1)))
		testing.expect(t, ok)
		testing.expect_value(t, found, i)
	}
	_, at_mouse := ring_coin_at(4, centre, 1, centre)
	testing.expect(t, !at_mouse)
}

@(private = "file")
rect_middle :: proc(rect: rl.Rectangle) -> rl.Vector2 {
	return rl.Vector2{rect.x + rect.width / 2, rect.y + rect.height / 2}
}

@(test)
settler_window_sits_in_the_corner_with_its_buttons :: proc(t: ^testing.T) {
	testing.expect_value(t, ingame_gui_scale(1080), i32(1))
	testing.expect_value(t, ingame_gui_scale(2160), i32(2))
	testing.expect_value(t, settler_window_origin(.Man, 1920, 1080, 1), rl.Vector2{1920 - 212, 1080 - 380})
	testing.expect_value(t, settler_window_origin(.Woman, 1920, 1080, 1), rl.Vector2{1920 - 212, 1080 - 240})
	testing.expect_value(t, settler_window_origin(.Soldier, 3840, 2160, 2), rl.Vector2{3840 - 424, 2160 - 760})

	// A man with a workplace: close box, four "+" buttons, then the bar.
	man := settler_window_buttons(.Man, true)
	testing.expect_value(t, man.count, 8)
	testing.expect_value(t, man.buttons[0].id, Settler_Button.Close)
	testing.expect_value(t, man.buttons[1].y, 250)
	bar := man.buttons[5:8]
	testing.expect_value(t, bar[0].id, Settler_Button.Jump_To_Settler)
	testing.expect_value(t, bar[1].id, Settler_Button.Jump_To_Workplace)
	testing.expect_value(t, bar[2].id, Settler_Button.Follow)
	// Rename's slot (31) stays empty, as the original's 125, 143, 118, 232.
	xs := [3]int{11, 51, 71}
	for button, i in bar {
		testing.expect_value(t, button.x, xs[i])
		testing.expect_value(t, button.y, 350)
	}
	// A woman: no "+" buttons and no workplace jump; her bar sits at 210.
	woman := settler_window_buttons(.Woman, false)
	testing.expect_value(t, woman.count, 3)
	testing.expect_value(t, woman.buttons[1].id, Settler_Button.Jump_To_Settler)
	testing.expect_value(t, woman.buttons[2].id, Settler_Button.Follow)
	testing.expect_value(t, woman.buttons[2].x, 51)
	testing.expect_value(t, woman.buttons[2].y, 210)
}

@(test)
ramp_colours_take_the_weighted_nearest_palette_entry :: proc(t: ^testing.T) {
	palette: [256]Rgb
	palette[1] = Rgb{200, 0, 0}
	palette[2] = Rgb{0, 120, 0}
	palette[3] = Rgb{0, 120, 0}
	// Green differences weigh 65, red 29: (90,50,0) stays nearer black (entry 0)
	// than the red or the green entry.
	testing.expect_value(t, ingame_nearest_index(&palette, Rgb{90, 50, 0}), 0)
	testing.expect_value(t, ingame_nearest_index(&palette, Rgb{60, 110, 0}), 2)
	testing.expect_value(t, ingame_nearest_index(&palette, Rgb{190, 10, 0}), 1)
	// An exact match wins at once; of two equal entries the first wins.
	testing.expect_value(t, ingame_nearest_index(&palette, Rgb{0, 120, 0}), 2)
	testing.expect_value(t, ingame_nearest_index(&palette, Rgb{0, 0, 0}), 0)
}
