package cultures

import "core:math"
import "core:testing"
import rl "vendor:raylib"

@(test)
map_border_cells_wrap_in_both_dimensions :: proc(t: ^testing.T) {
	testing.expect_value(t, map_wrapped_cell(4, 3, -1, 0), 3)
	testing.expect_value(t, map_wrapped_cell(4, 3, 4, 0), 0)
	testing.expect_value(t, map_wrapped_cell(4, 3, 0, -1), 8)
	testing.expect_value(t, map_wrapped_cell(4, 3, 0, 3), 0)
	testing.expect_value(t, map_wrapped_cell(4, 3, -1, -1), 11)
	testing.expect_value(t, map_wrapped_cell(4, 3, 4, 3), 0)
	testing.expect_value(t, map_wrapped_cell(0, 3, 0, 0), -1)
	testing.expect_value(t, map_wrapped_cell(4, 0, 0, 0), -1)
}

@(test)
map_lighting_and_projection_helpers_preserve_original_ranges :: proc(t: ^testing.T) {
	testing.expect_value(t, map_gouraud_light_value(0, true), f32(129.0 / 256.0))
	testing.expect_value(t, map_gouraud_light_value(127, true), f32(1))
	testing.expect_value(t, map_gouraud_light_value(255, true), f32(1.5))
	testing.expect_value(t, map_gouraud_light_value(0, false), f32(1))

	view := Map_View{heights = []u8{0, 5, 255}}
	testing.expect_value(t, map_vertex_world(&view, 1, 3, 4), Terrain_Point{192, 106})
	testing.expect_value(t, map_vertex_world(&view, -1, 3, 4), Terrain_Point{192, 112})
	testing.expect_value(t, map_vertex_world(&view, 2, 3, 4), Terrain_Point{192, -194})
}

@(test)
landscape_order_is_depth_then_x_and_stable_for_duplicates :: proc(t: ^testing.T) {
	view: Map_View
	view.placements.placements = make([dynamic]Landscape_Placement)
	view.order = make([dynamic]int, 5)
	defer delete(view.placements.placements)
	defer delete(view.order)
	append(&view.placements.placements,
		Landscape_Placement{x = 4, y = 2},
		Landscape_Placement{x = 2, y = 2},
		Landscape_Placement{x = 1, y = 1},
		Landscape_Placement{x = 2, y = 2},
		Landscape_Placement{x = 2, y = 1},
	)
	for _, i in view.order { view.order[i] = i }
	prepare_landscape_order(&view)
	expected := []int{2, 4, 1, 3, 0}
	for value, i in expected { testing.expect_value(t, view.order[i], value) }
}

@(test)
campaign_maps_sort_before_other_families_and_label_by_filename :: proc(t: ^testing.T) {
	maps := []string{
		"data_m/f_004.map",
		"data_m/c1_10.map",
		"data_m/m_001.map",
		"data_m/c1_02.map",
		"data_m/c1_01.map",
	}
	sort_campaign_maps(maps)
	expected := []string{
		"data_m/c1_01.map",
		"data_m/c1_02.map",
		"data_m/c1_10.map",
		"data_m/f_004.map",
		"data_m/m_001.map",
	}
	for path, i in expected {
		testing.expect_value(t, maps[i], path)
	}

	buffer: [64]u8
	testing.expect_value(t, campaign_map_label("data_m\\c1_01.map", buffer[:]), "Campaign 1 - Mission 01")
	testing.expect_value(t, campaign_map_label("data_m\\c1_13.map", buffer[:]), "Campaign 1 - Mission 13")
	testing.expect_value(t, campaign_map_label("data_m\\f_004.map", buffer[:]), "f_004.map")

	rank, chapter, mission := campaign_map_key("data_m\\c1_07.map")
	testing.expect_value(t, rank, 0)
	testing.expect_value(t, chapter, 1)
	testing.expect_value(t, mission, 7)
	rank, _, _ = campaign_map_key("data_m\\m_020.map")
	testing.expect_value(t, rank, 1)
}

@(test)
hud_text_sizes_stay_on_ten_pixel_boundaries :: proc(t: ^testing.T) {
	// raylib's built-in bitmap font is 10 pixels tall, so any other size
	// resamples it. The viewer chrome must stay on multiples of ten.
	testing.expect_value(t, HUD_TEXT_SIZE % 10, 0)
	testing.expect_value(t, HUD_TITLE_SIZE % 10, 0)
	testing.expect(t, HUD_TITLE_SIZE >= HUD_TEXT_SIZE)
}

@(test)
map_focus_camera_puts_the_requested_world_point_at_screen_centre :: proc(t: ^testing.T) {
	world := Terrain_Point{x = 4522, y = 1377}
	camera := map_focus_camera(world, 1.25, 1280, 900)
	screen := map_screen_point(world, &camera)
	testing.expect_value(t, int(screen.x), 640)
	testing.expect_value(t, int(screen.y), 450)
}

@(test)
world_draws_sort_by_depth_then_column_keeping_ties_stable :: proc(t: ^testing.T) {
	// Ties keep their appended order, so a landscape record drawn at the same
	// cell as a house or creature stays underneath it.
	draws := [6]World_Draw{
		{kind = .Landscape, index = 0, x = 10, y = 5},
		{kind = .House, index = 1, x = 10, y = 5},
		{kind = .Creature, index = 2, x = 10, y = 5},
		{kind = .Landscape, index = 3, x = 2, y = 5},
		{kind = .House, index = 4, x = 40, y = 1},
		{kind = .Creature, index = 5, x = 1, y = 9},
	}
	sort_world_draws(draws[:])
	expected := [6]int{4, 3, 0, 1, 2, 5}
	for draw, i in draws {
		testing.expect_value(t, draw.index, expected[i])
	}
	testing.expect_value(t, draws[0].kind, World_Draw_Kind.House)
	testing.expect_value(t, draws[2].kind, World_Draw_Kind.Landscape)
	testing.expect_value(t, draws[4].kind, World_Draw_Kind.Creature)
}

@(test)
landscape_frames_advance_on_the_animation_clock :: proc(t: ^testing.T) {
	testing.expect_value(t, ANIMATION_FRAME_SECONDS, 0.071)
	testing.expect_value(t, landscape_animation_frame(0), 0)
	testing.expect_value(t, landscape_animation_frame(-1), 0)
	testing.expect_value(t, landscape_animation_frame(0.070), 0)
	testing.expect_value(t, landscape_animation_frame(0.071), 1)
	testing.expect_value(t, landscape_animation_frame(0.142), 2)

	// Frames wrap inside the element's declared count and keep the base bob.
	testing.expect_value(t, landscape_frame(0, 12, 4), 12)
	testing.expect_value(t, landscape_frame(3, 12, 4), 15)
	testing.expect_value(t, landscape_frame(4, 12, 4), 12)
	testing.expect_value(t, landscape_frame(9, 12, 4), 13)
	// No declared frames leaves the first bob unchanged.
	testing.expect_value(t, landscape_frame(9, 12, 0), 12)
}

@(test)
sprite_animation_frames_follow_the_declared_speed :: proc(t: ^testing.T) {
	// Installed animations declare speed 6 or 12, read as hundredths of a
	// second per frame.
	testing.expect_value(t, sprite_animation_period_ms(6), 60)
	testing.expect_value(t, sprite_animation_period_ms(12), 120)
	testing.expect_value(t, sprite_animation_period_ms(0), 100)
	testing.expect_value(t, sprite_animation_frame(0, 6, 5), 0)
	testing.expect_value(t, sprite_animation_frame(-1, 6, 5), 0)
	testing.expect_value(t, sprite_animation_frame(0.059, 6, 5), 0)
	testing.expect_value(t, sprite_animation_frame(0.060, 6, 5), 1)
	testing.expect_value(t, sprite_animation_frame(0.300, 6, 5), 0)
	testing.expect_value(t, sprite_animation_frame(0.120, 12, 4), 1)
	testing.expect_value(t, sprite_animation_frame(1, 12, 0), 0)
}

@(test)
zoom_anchors_in_mission_layer_space :: proc(t: ^testing.T) {
	// The game layer is 800x600 and is aspect-fitted into the window, so the pointer must
	// be mapped back into layer space before it anchors a zoom. Anchoring with the raw
	// window position moved the camera target instead of holding the point under the
	// cursor.
	layer_centre := game_pointer_to_layer(rl.Vector2{960, 516}, 1920, 1032, 800, 600)
	testing.expect_value(t, math.round(layer_centre.x), f32(400))
	testing.expect_value(t, math.round(layer_centre.y), f32(300))

	// Same window at the game's own size needs no remapping at all.
	direct := game_pointer_to_layer(rl.Vector2{200, 150}, 800, 600, 800, 600)
	testing.expect_value(t, math.round(direct.x), f32(200))
	testing.expect_value(t, math.round(direct.y), f32(150))

	// Zooming keeps the world point at the centre of the view where it is, and does not
	// follow the pointer: the camera target is the screen centre throughout.
	camera := Map_Camera{x = -1000, y = -600, zoom = 1}
	centre := rl.Vector2{400, 300 - f32(MAP_VIEW_OFFSET_Y)}
	world_under :: proc(camera: Map_Camera, screen: rl.Vector2) -> rl.Vector2 {
		return rl.Vector2{
			(screen.x - camera.x) / camera.zoom,
			(screen.y - f32(MAP_VIEW_OFFSET_Y) - camera.y) / camera.zoom,
		}
	}
	before := world_under(camera, rl.Vector2{centre.x, centre.y + f32(MAP_VIEW_OFFSET_Y)})
	map_zoom_about(&camera, 1, centre)
	map_zoom_about(&camera, 1, centre)
	map_zoom_about(&camera, -1, centre)
	map_zoom_about(&camera, -1, centre)
	after := world_under(camera, rl.Vector2{centre.x, centre.y + f32(MAP_VIEW_OFFSET_Y)})
	testing.expect_value(t, math.round(after.x), math.round(before.x))
	testing.expect_value(t, math.round(after.y), math.round(before.y))
	// Two notches in and out must return to the starting zoom.
	testing.expect(t, math.abs(camera.zoom - 1) < 0.0001)
}

@(test)
landscape_instances_animate_out_of_step :: proc(t: ^testing.T) {
	// Every instance of an element used to take its frame from the world clock alone, so
	// copies animated in lockstep. Each placement now carries its own phase, derived from
	// its own record so it stays stable across frames.
	first := Landscape_Placement{x = 10, y = 20, name_id = 78}
	same := first
	testing.expect_value(t, landscape_instance_phase(&first, 6), landscape_instance_phase(&same, 6))

	for i in 0 ..< 8 {
		placement := Landscape_Placement{x = u16(10 + i), y = 20, name_id = 78}
		phase := landscape_instance_phase(&placement, 6)
		testing.expect(t, phase >= 0 && phase < 6)
	}

	// Neighbours in a real placement list must not all land on the same phase.
	seen_phases := make([dynamic]bool, context.temp_allocator)
	defer delete(seen_phases)
	for _ in 0 ..< 6 {
		append(&seen_phases, false)
	}
	for i in 0 ..< 24 {
		placement := Landscape_Placement{x = u16(i), y = u16(i * 3 + 1), name_id = 78}
		seen_phases[landscape_instance_phase(&placement, 6)] = true
	}
	used := 0
	for seen in seen_phases {
		if seen {
			used += 1
		}
	}
	testing.expect(t, used > 1)

	// A single-frame element has no phase to give.
	single := Landscape_Placement{x = 3, y = 4, name_id = 5}
	testing.expect_value(t, landscape_instance_phase(&single, 1), 0)
}

@(test)
camera_clamps_to_the_map_edges :: proc(t: ^testing.T) {
	// A 1000x800 map in an 800x600 view: the camera can only move within the map, so no
	// strip of empty background appears past an edge.
	camera := Map_Camera{zoom = 1}
	map_clamp_camera(&camera, 800, 600, 1000, 800)
	testing.expect_value(t, camera.x, f32(0))
	testing.expect_value(t, camera.y, f32(-f32(MAP_VIEW_OFFSET_Y)))

	camera.x, camera.y = -10_000, -10_000
	map_clamp_camera(&camera, 800, 600, 1000, 800)
	testing.expect_value(t, camera.x, f32(800) - 1000)
	testing.expect_value(t, camera.y, f32(600) - f32(MAP_VIEW_OFFSET_Y) - 800)

	// A map smaller than the view is centred rather than pushed to one side.
	small := Map_Camera{x = -5000, y = -5000, zoom = 1}
	map_clamp_camera(&small, 800, 600, 400, 300)
	testing.expect_value(t, small.x, f32(200))
	testing.expect_value(t, small.y, f32(150) - f32(MAP_VIEW_OFFSET_Y))
}

@(test)
camera_clamps_to_the_part_of_the_layer_the_window_shows :: proc(t: ^testing.T) {
	// A 1920x1080 window covered by the 800x600 mission layer shows only its
	// middle 800x450: 75 layer rows are cut off above and below.
	near :: proc(t: ^testing.T, got, want: f32, loc := #caller_location) {
		testing.expectf(t, math.abs(got - want) < 0.01, "expected %v, got %v", want, got, loc = loc)
	}
	near_rect :: proc(t: ^testing.T, got, want: rl.Rectangle, loc := #caller_location) {
		near(t, got.x, want.x, loc); near(t, got.y, want.y, loc)
		near(t, got.width, want.width, loc); near(t, got.height, want.height, loc)
	}
	visible := game_visible_layer(1920, 1080, 800, 600)
	near_rect(t, visible, rl.Rectangle{0, 75, 800, 450})
	// A 4:3 window shows all of it; a tall one cuts the sides instead.
	near_rect(t, game_visible_layer(1024, 768, 800, 600), rl.Rectangle{0, 0, 800, 600})
	near_rect(t, game_visible_layer(600, 900, 800, 600), rl.Rectangle{200, 0, 400, 600})
	visible = rl.Rectangle{0, 75, 800, 450}

	// Panning up stops when the map's top edge reaches the top of what is shown,
	// not the top of the layer, so the first rows can be brought into view.
	camera := Map_Camera{x = 0, y = 10_000, zoom = 1}
	map_clamp_camera_to(&camera, visible, 1000, 800)
	near(t, camera.y, 75 - f32(MAP_VIEW_OFFSET_Y))
	camera.y = -10_000
	map_clamp_camera_to(&camera, visible, 1000, 800)
	near(t, camera.y, 75 + 450 - f32(MAP_VIEW_OFFSET_Y) - 800)

	// Fully zoomed out, a map shorter than the layer but taller than what is shown
	// still pans: 520 rows high, 450 shown. The old clamp centred it in the layer
	// and hid 35 rows at each edge for good.
	out := Map_Camera{x = 0, y = 10_000, zoom = 0.5}
	map_clamp_camera_to(&out, visible, 2000, 1040)
	near(t, out.y, 75 - f32(MAP_VIEW_OFFSET_Y))
	// Shorter than what is shown, it is centred in the shown part.
	short := Map_Camera{x = 0, y = 0, zoom = 0.25}
	map_clamp_camera_to(&short, visible, 2000, 1040)
	near(t, short.y, 75 + (450 - 260) * 0.5 - f32(MAP_VIEW_OFFSET_Y))
}

@(test)
mission_presentation_covers_the_window :: proc(t: ^testing.T) {
	// The mission fills the window instead of being letterboxed: cover scales by the larger
	// ratio and crops the overflow, so no bars appear on either axis.
	cover := aspect_cover_rect(1920, 1032, 800, 600)
	testing.expect(t, cover.width >= 1920 && cover.height >= 1032)
	testing.expect(t, math.abs(cover.width - 1920) < 0.01)
	testing.expect(t, math.abs(cover.height - 1440) < 0.01)
	testing.expect(t, math.abs(cover.y - (f32(1032) - f32(1440)) / 2) < 0.01)

	// A 4:3 window reproduces the authored size exactly.
	exact := aspect_cover_rect(800, 600, 800, 600)
	testing.expect_value(t, exact.x, f32(0))
	testing.expect_value(t, exact.y, f32(0))
	testing.expect_value(t, exact.width, f32(800))
	testing.expect_value(t, exact.height, f32(600))

	// Pointer picking still lands in layer space under cover scaling.
	centre := game_pointer_to_layer(rl.Vector2{960, 516}, 1920, 1032, 800, 600)
	testing.expect_value(t, math.round(centre.x), f32(400))
	testing.expect_value(t, math.round(centre.y), f32(300))
}

@(test)
window_pointer_picks_the_cell_under_it :: proc(t: ^testing.T) {
	// Same cell, two window shapes: the pointer path must land on the same map cell whether
	// the mission fills a 4:3 window exactly or is cover-scaled into a 16:9 one.
	camera := Map_Camera{x = 0, y = -f32(MAP_VIEW_OFFSET_Y), zoom = 1}
	cell_x, cell_y := 10, 21
	world := map_cell_world(&Map_View{parsed = Cultures_Map{width = 200, depth = 200}}, cell_x, cell_y)
	layer := rl.Vector2{f32(world.x), f32(world.y)}

	direct := game_pointer_to_layer(layer, 800, 600, 800, 600)
	picked_x, picked_y := map_cell_at_layer(direct, &camera)
	testing.expect_value(t, picked_x, cell_x)
	testing.expect_value(t, picked_y, cell_y)

	cover := aspect_cover_rect(1920, 1032, 800, 600)
	scale := cover.width / 800
	window := rl.Vector2{layer.x * scale + cover.x, layer.y * scale + cover.y}
	mapped := game_pointer_to_layer(window, 1920, 1032, 800, 600)
	picked_x, picked_y = map_cell_at_layer(mapped, &camera)
	testing.expect_value(t, picked_x, cell_x)
	testing.expect_value(t, picked_y, cell_y)

	// Round trip through the camera transform itself is lossless too.
	restored := mission_layer_to_world(map_screen_point(world, &camera), &camera)
	testing.expect_value(t, math.round(restored.x), f32(world.x))
	testing.expect_value(t, math.round(restored.y), f32(world.y))
}

@(test)
creature_picking_finds_the_sprite_under_the_pointer :: proc(t: ^testing.T) {
	view := Map_View{parsed = Cultures_Map{width = 200, depth = 200}}
	view.mission_creature_draws = make([dynamic]Mission_Creature_Draw, context.temp_allocator)
	view.textures = make([dynamic]Map_Texture, context.temp_allocator)
	view.texture_index = make(map[Map_Texture_Key]int, allocator = context.temp_allocator)
	defer {
		delete(view.mission_creature_draws)
		delete(view.textures)
		delete(view.texture_index)
	}
	camera := Map_Camera{x = 0, y = -f32(MAP_VIEW_OFFSET_Y), zoom = 1}
	cell := map_cell_world(&view, 10, 20)
	centre := rl.Vector2{f32(cell.x), f32(cell.y)}

	// One creature with a 30x40 sprite drawn from its hotspot. Its animation (0) was
	// looked up as library 0, whose frame 0 is cached.
	view.creature_sprites.body_libraries = make([dynamic]int, 1, context.temp_allocator)
	view.creature_sprites.body_libraries[0] = 0 + 1
	append(&view.mission_creature_draws, Mission_Creature_Draw{frame = 0, x = 10, y = 20, head = OVERLAY_NONE, cap = OVERLAY_NONE, job_hat = OVERLAY_NONE})
	append(&view.textures, Map_Texture{width = 30, height = 40, hotspot = Terrain_Point{-15, -38}})
	view.texture_index[Map_Texture_Key{element = CREATURE_TEXTURE_BASE, frame = 0}] = 0

	index, ok := mission_creature_at(&view, centre, &camera)
	testing.expect(t, ok)
	testing.expect_value(t, index, 0)

	// A point outside the sprite picks nothing.
	_, miss := mission_creature_at(&view, rl.Vector2{centre.x + 400, centre.y + 400}, &camera)
	testing.expect(t, !miss)

	// A creature whose frame has no texture yet is skipped, not picked or mis-attributed.
	append(&view.mission_creature_draws, Mission_Creature_Draw{frame = 7, x = 10, y = 20, head = OVERLAY_NONE, cap = OVERLAY_NONE, job_hat = OVERLAY_NONE})
	index, ok = mission_creature_at(&view, centre, &camera)
	testing.expect(t, ok)
	testing.expect_value(t, index, 0)

	// So is one whose animation's library was never looked up.
	append(&view.mission_creature_draws, Mission_Creature_Draw{animation = 1, frame = 0, x = 10, y = 20, head = OVERLAY_NONE, cap = OVERLAY_NONE, job_hat = OVERLAY_NONE})
	index, ok = mission_creature_at(&view, centre, &camera)
	testing.expect(t, ok)
	testing.expect_value(t, index, 0)

	// Overlapping creatures: the one drawn last is on top and gets picked. Frames are
	// shared, so it shows the first creature's cached frame.
	append(&view.mission_creature_draws, Mission_Creature_Draw{frame = 0, x = 10, y = 20, head = OVERLAY_NONE, cap = OVERLAY_NONE, job_hat = OVERLAY_NONE})
	index, ok = mission_creature_at(&view, centre, &camera)
	testing.expect(t, ok)
	testing.expect_value(t, index, 3)
}

@(test)
sprite_covers_layer_point_tests_the_pixel_under_the_point :: proc(t: ^testing.T) {
	// A 4x3 sprite drawn from hotspot (-2,-3): its top-left pixel lands at position - (2,3).
	pixels := [12]u8{0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0}
	sprite := Sprite{encoding = 1, hotspot_x = -2, hotspot_y = -3, width = 4, height = 3, pixels = pixels[:]}
	position := rl.Vector2{100, 50}
	testing.expect(t, !sprite_covers_layer_point(&sprite, position, 1, rl.Vector2{98, 47}))     // index 0: transparent
	testing.expect(t, sprite_covers_layer_point(&sprite, position, 1, rl.Vector2{99.5, 47.5}))  // pixel (1,0)
	testing.expect(t, !sprite_covers_layer_point(&sprite, position, 1, rl.Vector2{101.2, 49.9})) // pixel (3,2)
	testing.expect(t, !sprite_covers_layer_point(&sprite, position, 1, rl.Vector2{102, 48}))    // right of the sprite
	testing.expect(t, !sprite_covers_layer_point(&sprite, position, 1, rl.Vector2{97.9, 48}))   // left of it
	// At zoom 2 each pixel covers 2x2 layer px.
	testing.expect(t, !sprite_covers_layer_point(&sprite, position, 2, rl.Vector2{97, 45}))
	testing.expect(t, sprite_covers_layer_point(&sprite, position, 2, rl.Vector2{98, 45}))
	// Encoding three keeps explicit index 0 visible through its coverage.
	coverage := [12]u8{1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1}
	encoded := sprite
	encoded.encoding = 3
	encoded.coverage = coverage[:]
	testing.expect(t, sprite_covers_layer_point(&encoded, position, 1, rl.Vector2{98, 47}))
	testing.expect(t, !sprite_covers_layer_point(&encoded, position, 1, rl.Vector2{99, 47}))
}

@(test)
house_picking_takes_the_front_house_with_a_visible_pixel :: proc(t: ^testing.T) {
	view := Map_View{parsed = Cultures_Map{width = 200, depth = 200}}
	view.textures = make([dynamic]Map_Texture, context.temp_allocator)
	view.texture_index = make(map[Map_Texture_Key]int, allocator = context.temp_allocator)
	view.mission_houses = make([dynamic]Mission_House_Draw, context.temp_allocator)
	view.landscape.elements = make([dynamic]Landscape_Element, context.temp_allocator)
	assets: Render_Assets
	assets.animation_libraries = make([dynamic]Named_Bmd, context.temp_allocator)
	camera := Map_Camera{x = 0, y = -f32(MAP_VIEW_OFFSET_Y), zoom = 1}

	// Two houses whose 40x60 bodies overlap: the one at row 22 is drawn in front
	// of the one at row 20. Element 0 draws frame 0, element 1 frame 1.
	sprites := make([dynamic]Sprite, context.temp_allocator)
	for _ in 0 ..< 2 {
		pixels := make([]u8, 40 * 60, context.temp_allocator)
		for &p in pixels { p = 5 }
		append(&sprites, Sprite{encoding = 1, hotspot_x = -20, hotspot_y = -50, width = 40, height = 60, pixels = pixels})
	}
	append(&assets.animation_libraries, Named_Bmd{name = "house.bmd", library = Bmd_File{sprites = sprites}})
	for frame in 0 ..< 2 {
		append(&view.landscape.elements, Landscape_Element{packed_library = "house.bmd", first_bob = frame, has_graphics = true})
		append(&view.textures, Map_Texture{element = frame, frame = frame, width = 40, height = 60, hotspot = Terrain_Point{-20, -50}})
		view.texture_index[Map_Texture_Key{element = frame, frame = frame}] = frame
	}
	append(&view.mission_houses, Mission_House_Draw{element = 0, x = 10, y = 20})
	append(&view.mission_houses, Mission_House_Draw{element = 1, x = 10, y = 22})
	prepare_world_order(&view)
	defer delete(view.world_draws)

	front := map_cell_world(&view, 10, 22)
	back := map_cell_world(&view, 10, 20)
	// 30 px above the front anchor lies inside both bodies.
	overlap := rl.Vector2{f32(front.x), f32(front.y) - 30}
	index, ok := mission_house_at_layer(&view, &assets, overlap, &camera)
	testing.expect(t, ok)
	testing.expect_value(t, index, 1)

	// A transparent pixel of the front body lets the click through to the house behind.
	sprites[1].pixels[20 * 40 + 20] = 0
	index, ok = mission_house_at_layer(&view, &assets, overlap, &camera)
	testing.expect(t, ok)
	testing.expect_value(t, index, 0)

	// The back body's transparent top-left corner, outside the front one, picks nothing.
	sprites[0].pixels[0] = 0
	_, ok = mission_house_at_layer(&view, &assets, rl.Vector2{f32(back.x) - 20, f32(back.y) - 50}, &camera)
	testing.expect(t, !ok)
	_, ok = mission_house_at_layer(&view, &assets, rl.Vector2{f32(back.x) - 19, f32(back.y) - 50}, &camera)
	testing.expect(t, ok)

	// Far from both, nothing; a body never drawn (no cached texture) takes no click.
	_, ok = mission_house_at_layer(&view, &assets, rl.Vector2{f32(front.x) + 400, f32(front.y)}, &camera)
	testing.expect(t, !ok)
	delete_key(&view.texture_index, Map_Texture_Key{element = 0, frame = 0})
	_, ok = mission_house_at_layer(&view, &assets, rl.Vector2{f32(back.x) - 19, f32(back.y) - 50}, &camera)
	testing.expect(t, !ok)
}

@(test)
walk_directions_follow_the_declared_animation_order :: proc(t: ^testing.T) {
	// WalkAnimation declares East, South-East, South-West, West, North-West, North-East, and
	// the vertical pair is north then south.
	walk := Walk_Type{
		horizontal = [6]string{"E", "SE", "SW", "W", "NW", "NE"},
		vertical   = [2]string{"N", "S"},
	}
	cases := [8][3]f32{
		{1, 0, 0},      // east
		{1, 1, 0},      // south-east (screen down is +y)
		{0, 1, 0},      // south
		{-1, 1, 0},     // south-west
		{-1, 0, 0},     // west
		{-1, -1, 0},    // north-west
		{0, -1, 0},     // north
		{1, -1, 0},     // north-east
	}
	expected := [8]string{"E", "SE", "S", "SW", "W", "NW", "N", "NE"}
	for entry, i in cases {
		name, ok := walk_direction_animation(&walk, entry[0], entry[1])
		testing.expect(t, ok)
		testing.expect_value(t, name, expected[i])
	}

	// A direction the walk table leaves empty is unresolved instead of substituted.
	partial := Walk_Type{horizontal = [6]string{"E", "", "", "", "", ""}, vertical = [2]string{"", "S"}}
	_, north_ok := walk_direction_animation(&partial, 0, -1)
	testing.expect(t, !north_ok)
}

@(test)
walk_speed_comes_from_the_declared_value :: proc(t: ^testing.T) {
	walk := Walk_Type{walk_speed = 24, has_walk_speed = true}
	// 24 eighth-pixel units per animation frame at the installation's 71 ms frame clock.
	expected := f32(24) / WALK_SPEED_UNITS_PER_PIXEL / f32(ANIMATION_FRAME_SECONDS)
	testing.expect(t, math.abs(walk_speed_pixels_per_second(&walk) - expected) < 0.001)
	// A walk table without the field, or with zero, does not move anything.
	testing.expect_value(t, walk_speed_pixels_per_second(&Walk_Type{}), f32(0))
	testing.expect_value(t, walk_speed_pixels_per_second(&Walk_Type{walk_speed = 0, has_walk_speed = true}), f32(0))
	testing.expect_value(t, walk_speed_pixels_per_second(nil), f32(0))
}

@(test)
move_order_interpolates_and_reports_ticks :: proc(t: ^testing.T) {
	move := Mission_Move{
		active = true,
		from_x = 100, from_y = 200,
		to_x = 300, to_y = 200,
		duration = 2,
	}
	x, y := mission_move_position(&move)
	testing.expect_value(t, x, f32(100))
	testing.expect_value(t, y, f32(200))
	move.elapsed = 1
	x, y = mission_move_position(&move)
	testing.expect_value(t, x, f32(200))
	testing.expect_value(t, y, f32(200))
	move.elapsed = 5
	x, y = mission_move_position(&move)
	testing.expect_value(t, x, f32(300))
	testing.expect_value(t, y, f32(200))

	// Ticks use the same frame clock the walk animation advances on.
	speed := f32(24) / WALK_SPEED_UNITS_PER_PIXEL / f32(ANIMATION_FRAME_SECONDS)
	testing.expect_value(t, mission_move_ticks(200, speed), int(math.ceil(200 / speed / f32(ANIMATION_FRAME_SECONDS))))
	testing.expect_value(t, mission_move_ticks(200, 0), 0)
}

@(test)
move_cell_runs_from_the_start_to_the_target_cell :: proc(t: ^testing.T) {
	move := Mission_Move{from_cell_x = 10, from_cell_y = 10, to_cell_x = 6, to_cell_y = 7, duration = 4}
	x, y := mission_move_cell(&move)
	testing.expect_value(t, x, 10)
	testing.expect_value(t, y, 10)
	move.elapsed = 2
	x, y = mission_move_cell(&move)
	testing.expect(t, y == 8 || y == 9, "half way lies between the rows")
	move.elapsed = 4
	x, y = mission_move_cell(&move)
	testing.expect_value(t, x, 6)
	testing.expect_value(t, y, 7)
}

@(test)
footprint_offsets_keep_their_shape_on_odd_rows :: proc(t: ^testing.T) {
	// Map cells: odd rows stand half a cell right of even rows.
	view := Map_View{parsed = Cultures_Map{width = 200, depth = 200}}
	testing.expect_value(t, map_cell_world(&view, 10, 20).x, 10 * TERRAIN_HALF_WIDTH)
	testing.expect_value(t, map_cell_world(&view, 10, 21).x, 10 * TERRAIN_HALF_WIDTH + TERRAIN_HALF_WIDTH / 2)
	// An offset from a house's row is the same step in the world from an even row and an odd
	// one: odd offset rows half a cell right, rows below and above alike.
	relative :: proc(house_x, house_y, offset_x, offset_y: int) -> (x, y: int) {
		cx, cy := footprint_cell(house_x, house_y, offset_x, offset_y)
		return map_cell_half_steps(cx, cy) - map_cell_half_steps(house_x, house_y), cy - house_y
	}
	for house_y in ([]int{40, 41}) {
		x, y := relative(30, house_y, 0, 0)
		testing.expect(t, x == 0 && y == 0)
		x, y = relative(30, house_y, 1, 0)
		testing.expect_value(t, x, 2)
		x, y = relative(30, house_y, -1, 1)
		testing.expect(t, x == -1 && y == 1)
		x, y = relative(30, house_y, -1, -3)
		testing.expect(t, x == -1 && y == -3)
		// The dwelling tent's ring (residence_tent) then has straight diagonal sides: each row
		// starts half a step further out than the one before it, down to its widest row.
		starts := [][2]int{{-1, -5}, {-1, -4}, {-2, -3}, {-2, -2}, {-3, -1}}
		for start, i in starts[1:] {
			previous, _ := relative(30, house_y, starts[i][0], starts[i][1])
			here, _ := relative(30, house_y, start[0], start[1])
			testing.expect_value(t, here, previous - 1)
		}
	}
	// Tiles lie on the terrain: at a terrain vertex the ground has that vertex's lift, and
	// neighbouring tiles share their corners exactly however the ground slopes.
	heights := make([]u8, 100 * 100)
	defer delete(heights)
	for &height, i in heights { height = u8((i * 37) % 90) }
	sloped := Map_View{parsed = Cultures_Map{width = 200, depth = 200}, heights = heights}
	vertex := terrain_vertex_position(12, 7, 0)
	testing.expect_value(t, map_ground_offset(&sloped, f32(vertex.x), f32(vertex.y)), f32(terrain_elevation_offset(int(heights[7 * 100 + 12]))))
	testing.expect_value(t, map_ground_offset(&view, 300, 300), 0)
	camera_flat := Map_Camera{zoom = 1}
	for row in 20 ..< 24 {
		_, here := map_ground_tile(&sloped, &camera_flat, 30, row)
		_, right := map_ground_tile(&sloped, &camera_flat, 31, row)
		testing.expect(t, here[5] == right[1] && here[4] == right[2], "a row's neighbours share a side")
		below_x := 30 + (row % 2) // the lower-right neighbour
		_, below := map_ground_tile(&sloped, &camera_flat, below_x, row + 1)
		testing.expect(t, here[3] == below[1] && here[4] == below[0], "rows share their zigzag edge")
	}
	// Picking inverts the projection on both row parities.
	camera := Map_Camera{x = 0, y = -f32(MAP_VIEW_OFFSET_Y), zoom = 1}
	for cell in ([][2]int{{7, 12}, {7, 13}, {0, 1}}) {
		world := map_cell_world(&view, cell[0], cell[1])
		x, y := map_cell_at_layer(rl.Vector2{f32(world.x), f32(world.y)}, &camera)
		testing.expect(t, x == cell[0] && y == cell[1])
	}
	// On raised ground the cell is drawn lifted: the flat inverse misses it, the
	// height-aware pick finds it.
	hill := make([]u8, 100 * 100)
	defer delete(hill)
	for &height in hill { height = 200 }
	high := Map_View{parsed = Cultures_Map{width = 200, depth = 200}, heights = hill}
	for cell in ([][2]int{{40, 60}, {41, 61}, {10, 30}}) {
		world := map_cell_world(&high, cell[0], cell[1])
		point := rl.Vector2{f32(world.x), f32(world.y)}
		_, flat_y := map_cell_at_layer(point, &camera)
		testing.expect(t, flat_y != cell[1], "a lifted cell is not under its flat inverse")
		x, y := map_view_cell_at_layer(&high, point, &camera)
		testing.expect(t, x == cell[0] && y == cell[1])
	}
	// Flat ground picks as before.
	for cell in ([][2]int{{7, 12}, {7, 13}}) {
		world := map_cell_world(&view, cell[0], cell[1])
		x, y := map_view_cell_at_layer(&view, rl.Vector2{f32(world.x), f32(world.y)}, &camera)
		testing.expect(t, x == cell[0] && y == cell[1])
	}
	// The tiles are regular hexagons squeezed to the rows: the tip is twice as far from the
	// centre as a side corner, and a tile's tip meets the side corners of the row above.
	testing.expect_value(t, FOOTPRINT_HEX_TIP, 2 * FOOTPRINT_HEX_SIDE)
	testing.expect_value(t, FOOTPRINT_HEX_TIP + FOOTPRINT_HEX_SIDE, MAP_HALF_HEIGHT)
	runs := []Area_Run{{x = -1, row = 0, count = 3}, {x = 0, row = 1, count = 1}}
	testing.expect(t, area_contains(runs, 1, 0))
	testing.expect(t, !area_contains(runs, 2, 0))
	testing.expect(t, area_contains(runs, 0, 1) && !area_contains(runs, -1, 1))
}

@(test)
walking_creature_is_resorted_into_the_world_order :: proc(t: ^testing.T) {
	view: Map_View
	view.world_draws = make([dynamic]World_Draw)
	defer delete(view.world_draws)
	append(&view.world_draws,
		World_Draw{kind = .Creature, index = 0, x = 4, y = 1},
		World_Draw{kind = .Landscape, index = 0, x = 2, y = 2},
		World_Draw{kind = .Landscape, index = 1, x = 5, y = 3},
		World_Draw{kind = .House, index = 0, x = 1, y = 4},
	)
	view.row_offsets = make([]int, 7)
	defer delete(view.row_offsets)
	rebuild_world_row_offsets(&view)
	view.visible_valid = true

	// Walking onto the tree's cell sorts him after the tree, so he stands in front of it.
	testing.expect(t, map_view_move_world_creature(&view, 0, 5, 3))
	testing.expect_value(t, view.world_draws[2].kind, World_Draw_Kind.Creature)
	testing.expect_value(t, view.world_draws[1].kind, World_Draw_Kind.Landscape)
	testing.expect_value(t, view.world_draws[1].index, 1)
	testing.expect(t, !view.visible_valid, "the visible list is rebuilt")
	x, y, ok := map_world_creature_cell(&view, 0)
	testing.expect(t, ok && x == 5 && y == 3)
	// Row 1 is empty now and row 3 holds the tree and him.
	testing.expect_value(t, view.row_offsets[1], view.row_offsets[2])
	testing.expect_value(t, view.row_offsets[3], 1)
	testing.expect_value(t, view.row_offsets[4], 3)
	// A row the map has but nothing started on still has a slot; off the map does not.
	testing.expect(t, map_view_move_world_creature(&view, 0, 0, 5))
	testing.expect_value(t, view.world_draws[3].kind, World_Draw_Kind.Creature)
	testing.expect(t, !map_view_move_world_creature(&view, 0, 0, 6))
	testing.expect(t, !map_view_move_world_creature(&view, 1, 0, 0))
	// The moves (back up the map, then sideways) keep the offsets a rebuild gives.
	testing.expect(t, map_view_move_world_creature(&view, 0, 3, 0))
	testing.expect(t, map_view_move_world_creature(&view, 0, 6, 2))
	testing.expect(t, map_view_move_world_creature(&view, 0, 0, 2))
	kept: [7]int
	copy(kept[:], view.row_offsets)
	rebuild_world_row_offsets(&view)
	for row in 0 ..< 7 { testing.expect_value(t, kept[row], view.row_offsets[row]) }
}

// The installation's 27 terrain atlases of 256x256 fit the 2048 page with their frames;
// a fiftieth framed slot does not, and an empty atlas takes no slot.
@(test)
terrain_page_layout_frames_atlases_inside_the_page :: proc(t: ^testing.T) {
	sizes: [51][2]int
	for &size in sizes { size = {256, 256} }
	sizes[3] = {0, 0}
	slots, all_fit := terrain_page_layout(sizes[:28], 2048, TERRAIN_PAGE_GUTTER)
	defer delete(slots)
	testing.expect(t, all_fit)
	testing.expect_value(t, slots[0], [2]int{2, 2})
	testing.expect_value(t, slots[1], [2]int{262, 2})
	testing.expect_value(t, slots[3], [2]int{-1, -1})
	// The eighth atlas opens the second shelf.
	testing.expect_value(t, slots[8], [2]int{2, 262})
	for slot, i in slots {
		if slot.x < 0 { continue }
		testing.expect(t, slot.x >= 2 && slot.y >= 2 && slot.x + 258 <= 2048 && slot.y + 258 <= 2048)
		for other in slots[i + 1:] {
			if other.x < 0 { continue }
			testing.expect(t, abs(slot.x - other.x) >= 260 || abs(slot.y - other.y) >= 260, "framed slots do not overlap")
		}
	}
	full, full_fit := terrain_page_layout(sizes[:], 2048, TERRAIN_PAGE_GUTTER)
	defer delete(full)
	testing.expect(t, !full_fit)
	testing.expect_value(t, full[49], [2]int{1562, 1562})
	testing.expect_value(t, full[50], [2]int{-1, -1})
	large, large_fit := terrain_page_layout(sizes[:], 4096, TERRAIN_PAGE_GUTTER)
	defer delete(large)
	testing.expect(t, large_fit)
}

@(test)
fence_rail_lines_are_two_rails_and_a_cross_brace :: proc(t: ^testing.T) {
	// 0x405bc0-0x405c42 from y - 6: (0, 0) (-1, -1) (-8, 0) (0, -8) (-8, -8) (-9, -9).
	lines := FENCE_RAIL_LINES
	testing.expect_value(t, lines, [6][2]f32{{6, 6}, {7, 7}, {14, 6}, {6, 14}, {14, 14}, {15, 15}})
	// An east link at zoom 1 runs between the pixel centres of the two posts' rows.
	a := rl.Vector2{100, 200}
	b := rl.Vector2{132, 197}
	from, to := fence_rail_line(a, b, 6, 6, 1)
	testing.expect_value(t, from, rl.Vector2{100.5, 194.5})
	testing.expect_value(t, to, rl.Vector2{132.5, 191.5})
	from, to = fence_rail_line(a, b, 14, 6, 1)
	testing.expect_value(t, from, rl.Vector2{100.5, 186.5})
	testing.expect_value(t, to, rl.Vector2{132.5, 191.5})
	// The lifts and the pixel centre scale with the zoom.
	from, to = fence_rail_line(a, b, 6, 14, 0.5)
	testing.expect_value(t, from, rl.Vector2{100.25, 197.25})
	testing.expect_value(t, to, rl.Vector2{132.25, 190.25})
}
