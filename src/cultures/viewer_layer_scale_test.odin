package cultures

import "core:testing"

@(test)
zoom_notches_land_on_screen_levels :: proc(t: ^testing.T) {
	// In a window twice the view's size, camera zoom 0.5 is one screen pixel per
	// art pixel; the notches go to 1.5, 2 and 3 screen pixels, then the camera's
	// limit (3 x 2 = 6) caps it.
	expect_near :: proc(t: ^testing.T, got, want: f32) { testing.expect(t, abs(got - want) < 0.0001) }
	expect_near(t, map_zoom_next_level(0.5, true, 2), 0.75)
	expect_near(t, map_zoom_next_level(0.75, true, 2), 1)
	expect_near(t, map_zoom_next_level(1, true, 2), 1.5)
	expect_near(t, map_zoom_next_level(3, true, 2), 3)
	// From between two levels a notch goes to the next level, not a fixed step.
	expect_near(t, map_zoom_next_level(0.6, true, 2), 0.75)
	expect_near(t, map_zoom_next_level(0.6, false, 2), 0.5)
	// Zooming out stops at the camera's lower limit.
	expect_near(t, map_zoom_next_level(0.25, false, 1), 0.25)
}

@(test)
scaled_camera_draws_every_point_scale_times_further_out :: proc(t: ^testing.T) {
	camera := Map_Camera{x = -1234.5, y = -987.25, zoom = 1.7}
	scale := f32(2.25)
	scaled := scaled_map_camera(camera, scale)
	for point in ([]Terrain_Point{{0, 0}, {3000, 1500}, {123, 4567}}) {
		a := map_screen_point(point, &camera)
		b := map_screen_point(point, &scaled)
		testing.expect(t, abs(b.x - a.x * scale) < 0.01 && abs(b.y - a.y * scale) < 0.01)
	}
	testing.expect_value(t, game_layer_scale({0, 0, 1600, 1200}, 800), f32(2))
	testing.expect_value(t, game_layer_scale({}, 800), f32(1))
}
