package cultures

import "core:testing"


@(test)
landscape_shadow_and_frame_ranges_keep_original_overflows_visible :: proc(t: ^testing.T) {
	// Empty masked libraries mean "no shadow artwork", not an overflow.
	testing.expect(t, !landscape_shadow_available("", 0))
	testing.expect(t, !landscape_shadow_available("Rock_masked", 0))
	testing.expect(t, landscape_shadow_available("Rock_masked", 11))

	testing.expect(t, landscape_frame_range_valid(0, 1, 11))
	testing.expect(t, landscape_frame_range_valid(10, 1, 11))
	// Declared ranges beyond the library stay invalid so the viewer keeps
	// reporting them instead of clamping.
	testing.expect(t, !landscape_frame_range_valid(11, 1, 11))
	testing.expect(t, !landscape_frame_range_valid(25, 1, 11))
	testing.expect(t, !landscape_frame_range_valid(-1, 1, 11))
	testing.expect(t, !landscape_frame_range_valid(0, 0, 11))
}

@(test)
fence_neighbours_follow_the_half_cell_row_shift :: proc(t: ^testing.T) {
	// 0x423eda: from an even row SE is straight down and SW one column left; from an
	// odd row, which stands half a cell right, SE is one column right and SW straight down.
	x, y := fence_neighbour(10, 116, .East)
	testing.expect_value(t, [2]int{x, y}, [2]int{11, 116})
	x, y = fence_neighbour(10, 116, .South_East)
	testing.expect_value(t, [2]int{x, y}, [2]int{10, 117})
	x, y = fence_neighbour(10, 116, .South_West)
	testing.expect_value(t, [2]int{x, y}, [2]int{9, 117})
	x, y = fence_neighbour(10, 117, .East)
	testing.expect_value(t, [2]int{x, y}, [2]int{11, 117})
	x, y = fence_neighbour(10, 117, .South_East)
	testing.expect_value(t, [2]int{x, y}, [2]int{11, 118})
	x, y = fence_neighbour(10, 117, .South_West)
	testing.expect_value(t, [2]int{x, y}, [2]int{10, 118})
}

@(test)
fence_links_join_any_mode_30_posts_once :: proc(t: ^testing.T) {
	// name 0 and 1 are fencepale1 and fencepale2, name 2 a tree.
	is_fence := []bool{true, true, false}
	placements := []Landscape_Placement{
		{x = 10, y = 116, name_id = 0},
		{x = 11, y = 116, name_id = 1}, // east of the first: pale1 and pale2 join
		{x = 11, y = 117, name_id = 0}, // south-east of the second
		{x = 12, y = 117, name_id = 2}, // a tree east of it: no link
		{x = 11, y = 118, name_id = 0}, // south-west of (11, 117)
		{x = 40, y = 40, name_id = 0},  // a lone post
		{x = 9, y = 115, name_id = 7},  // a name outside the table
	}
	links := build_fence_links(placements, is_fence)
	defer delete(links)
	testing.expect_value(t, len(links), len(placements))
	testing.expect_value(t, links[0], Fence_Links{.East})
	testing.expect_value(t, links[1], Fence_Links{.South_East})
	testing.expect_value(t, links[2], Fence_Links{.South_West})
	testing.expect_value(t, links[3], Fence_Links{})
	testing.expect_value(t, links[4], Fence_Links{})
	testing.expect_value(t, links[5], Fence_Links{})
	testing.expect_value(t, links[6], Fence_Links{})
	// A post links back to nothing above or left of it: (10, 116) is (11, 117)'s
	// north-west, and that link belongs to neither.
	none := build_fence_links(placements[:1], is_fence)
	defer delete(none)
	testing.expect_value(t, none[0], Fence_Links{})
}

@(test)
palette_nearest_weights_green_over_red_over_blue :: proc(t: ^testing.T) {
	palette: [256]Rgb
	for &entry in palette { entry = Rgb{255, 255, 255} }
	palette[3] = Rgb{70, 70, 70}
	testing.expect_value(t, palette_nearest(&palette, 70, 70, 70), 3)
	palette[3] = Rgb{70, 70, 90} // 20 off in blue: 300
	palette[4] = Rgb{70, 75, 70} // 5 off in green: 325
	palette[5] = Rgb{81, 70, 70} // 11 off in red: 319
	testing.expect_value(t, palette_nearest(&palette, 70, 70, 70), 3)
	palette[6] = Rgb{80, 70, 70} // 10 off in red: 290
	testing.expect_value(t, palette_nearest(&palette, 70, 70, 70), 6)
	// The first of equal entries wins.
	palette[7] = Rgb{80, 70, 70}
	testing.expect_value(t, palette_nearest(&palette, 70, 70, 70), 6)
}
