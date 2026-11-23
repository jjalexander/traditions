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
