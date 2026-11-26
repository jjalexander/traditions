package cultures

import "core:testing"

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
