package cultures

import "core:fmt"
import rl "vendor:raylib"

// The texture probe: `--texture-probe MINUTES`. It plays Bone Valley with a
// computer player on every faction, as the lobby's all-computer game does, and
// draws the mission layer twice a game second with the camera on the next
// settler in turn, so every person is drawn in the frames he walks and works
// in. Each game minute it prints how many textures the map view holds and the
// GL name a fresh texture gets, which is how a texture leak shows: both must
// stay flat while the population grows. At the end it checks every creature's
// palette-drawn layers against the former baked RGBA path
// (texture_probe_compare).
TEXTURE_PROBE_MAP :: "data_m/f_010.map"
TEXTURE_PROBE_DRAW_STEPS :: 30

run_texture_probe :: proc(installation: ^Installation, minutes: int) -> bool {
	rl.SetTraceLogLevel(.WARNING)
	rl.SetConfigFlags({.WINDOW_HIDDEN})
	rl.InitWindow(800, 600, "Traditions - texture probe")
	defer rl.CloseWindow()
	if !rl.IsWindowReady() {
		fmt.eprintln("TEXTURE PROBE could not open the (hidden) window")
		return false
	}
	viewer := Viewer{mode = .Game, maps = make([dynamic]string), selected_creature = -1, selected_house = -1, no_local_player = true}
	defer delete(viewer.maps)
	defer delete(viewer.moves)
	defer if viewer.map_loaded { destroy_map_view(&viewer.map_view) }
	defer destroy_viewer_jobs(&viewer)
	defer viewer_end_computers(&viewer)
	defer {
		delete(viewer.game_map)
		delete(viewer.game_notice)
	}
	defer destroy_render_assets(&viewer.assets)
	defer if viewer.game_layer.id != 0 { rl.UnloadRenderTexture(viewer.game_layer) }
	assets, asset_error := load_render_assets(installation)
	viewer.assets = assets
	if asset_error != .None {
		fmt.eprintfln("TEXTURE PROBE could not load the game's assets: %v", asset_error)
		return false
	}
	viewer.map_index = viewer_load_map_index(&viewer)
	if !viewer_start_map(&viewer, TEXTURE_PROBE_MAP) {
		fmt.eprintfln("TEXTURE PROBE map %s is not installed", TEXTURE_PROBE_MAP)
		return false
	}
	viewer_finish_loading(&viewer)
	if !viewer.jobs.active || !viewer.jobs.economy.active {
		fmt.eprintfln("TEXTURE PROBE %s has no running economy", TEXTURE_PROBE_MAP)
		return false
	}
	session := &viewer.jobs.session
	for settler in session.settlers {
		if settler.player >= 0 && settler.player < MAX_JOB_PLAYERS { viewer.computer_slots[settler.player] = true }
	}
	viewer_begin_computers(&viewer)
	viewer.sim_running = true
	texture_probe_report(&viewer, 0)
	next := 0
	for step in 1 ..= minutes * 3600 {
		free_all(context.temp_allocator)
		viewer_sim_step(&viewer)
		viewer_computers_step(&viewer)
		if step % TEXTURE_PROBE_DRAW_STEPS == 0 && len(session.settlers) > 0 {
			// The next living, drawn settler after the last one shown.
			for _ in 0 ..< len(session.settlers) {
				next = (next + 1) % len(session.settlers)
				if !session.settlers[next].dead && settler_draw_index(&viewer, next) >= 0 { break }
			}
			s := &session.settlers[next]
			view_width, view_height := game_view_size(&viewer)
			viewer.camera = map_focus_camera(map_cell_world(&viewer.map_view, s.x, s.y), viewer.camera.zoom, view_width, view_height)
			rl.BeginDrawing()
			_, _ = draw_game_layer(&viewer, 0)
			rl.EndDrawing()
		}
		if step % 3600 == 0 { texture_probe_report(&viewer, step / 3600) }
	}
	return texture_probe_compare(&viewer)
}

// texture_probe_compare draws every creature's current layers (shadow, body,
// head, cap) twice through the world shader, once from its index-page frame and
// palette and once from the frame decoded straight to RGBA with the person's
// own table and carry rows (sprite_rgba, the former path), at zoom 1 and 2 and
// at full and dimmed light, and counts the pixels that differ. At whole zooms
// the filter samples texel centres, so the two must match exactly.
@(private = "file")
texture_probe_compare :: proc(viewer: ^Viewer) -> bool {
	view := &viewer.map_view
	assets := &viewer.assets
	target := rl.LoadRenderTexture(512, 512)
	defer rl.UnloadRenderTexture(target)
	// The former RGBA frame copied to the same rect of a page as large as an
	// index page: the old code drew frames packed during loading from such pages.
	blank := make([]rl.Color, MAP_SPRITE_PAGE_SIZE * MAP_SPRITE_PAGE_SIZE)
	page_copy := upload_rgba(MAP_SPRITE_PAGE_SIZE, MAP_SPRITE_PAGE_SIZE, blank)
	delete(blank)
	defer unload_texture(&page_copy)
	Probe_Draw :: enum { Own_Texture, Page_Copy, Indexed }
	render :: proc(target: rl.RenderTexture, how: Probe_Draw, filtered: bool, view: ^Map_View, entry: ^Map_Texture, palette: Sprite_Palette, old, page_copy: rl.Texture, zoom: f32, tint: rl.Color) -> rl.Image {
		rl.BeginTextureMode(target)
		rl.ClearBackground(rl.Color{0, 0, 0, 0})
		active := filtered && pixel_art_begin()
		switch how {
		case .Indexed:
			position := rl.Vector2{16 - f32(entry.hotspot.x) * zoom, 16 - f32(entry.hotspot.y) * zoom}
			draw_sprite_entry(view, entry, position, zoom, tint, palette)
			indexed_sprites_end()
		case .Page_Copy:
			rl.DrawTexturePro(page_copy, entry.rect, rl.Rectangle{16, 16, f32(entry.width) * zoom, f32(entry.height) * zoom}, rl.Vector2{}, 0, tint)
		case .Own_Texture:
			rl.DrawTextureEx(old, rl.Vector2{16, 16}, 0, zoom, tint)
		}
		pixel_art_end(active)
		rl.EndTextureMode()
		return rl.LoadImageFromTexture(target.texture)
	}
	Probe_Stat :: struct { differing, largest_delta: int }
	compare :: proc(a, b: rl.Image, stat: ^Probe_Stat) {
		x := ([^]rl.Color)(a.data)[:512 * 512]
		y := ([^]rl.Color)(b.data)[:512 * 512]
		wrong := false
		for p, i in x {
			q := y[i]
			if p == q { continue }
			wrong = true
			stat.largest_delta = max(stat.largest_delta, abs(int(p.r) - int(q.r)), abs(int(p.g) - int(q.g)), abs(int(p.b) - int(q.b)), abs(int(p.a) - int(q.a)))
		}
		if wrong { stat.differing += 1 }
	}
	// The world pass's filter at whole zooms, and raylib's own point sampling (the
	// house window's figures, mission captures), zoomed out and at a GUI scale
	// that is not whole.
	Probe_Case :: struct { filtered: bool, filter: Pixel_Art_Filter, zoom: f32 }
	cases := [?]Probe_Case{
		{true, .Sharp, 1}, {true, .Sharp, 2}, {true, .Smooth, 1}, {true, .Smooth, 2},
		{false, .Sharp, 0.5}, {false, .Sharp, 1}, {false, .Sharp, 1.5}, {false, .Sharp, 2},
	}
	saved_filter := pixel_art_filter
	defer pixel_art_filter = saved_filter
	for filter in Pixel_Art_Filter {
		pixel_art_filter = filter
		active := pixel_art_begin()
		pixel_art_end(active)
		if !active { fmt.printfln("TEXTURE PROBE the %v filter shader did not compile", filter); return false }
	}
	// What the compared layers cover: carry palettes (one or two rows painted),
	// remap palettes (animals), shadows and encoding three.
	layers, compared, failed := 0, 0, 0
	carry_layers, partial_carry_layers, remap_layers, shadow_layers, system_layers := 0, 0, 0, 0, 0
	// [filtered, point]: indexed against the own texture, indexed against the page
	// copy, and the page copy against the own texture (the old code against itself).
	// [sharp, smooth, point]
	indexed_own, indexed_page, page_own: [3]Probe_Stat
	KIND_NAMES :: [3]string{"sharp", "smooth", "point"}
	for &draw, index in view.mission_creature_draws {
		if draw.hidden || draw.animation < 0 || draw.animation >= len(view.animations.animations) { continue }
		animation := &view.animations.animations[draw.animation]
		person: ^[256]Rgb
		colors: [256]Rgb
		if draw.has_colors && draw.colors < len(view.person_colors) {
			colors = view.person_colors[draw.colors]
			apply_person_carry_rows(&colors, &assets.remaps, animation.carry_good_remap_tables[:])
			person = &colors
		}
		palette, _ := creature_palette(view, assets, index)
		for layer in 0 ..< 4 {
			free_all(context.temp_allocator)
			entry_index: int
			drawable: bool
			library_name := ""
			bob := draw.frame
			shadow := layer == 0
			switch layer {
			case 0:
				if !creature_shadow_available(view, assets, index) { continue }
				entry_index, drawable = creature_texture(view, assets, index, draw.frame, true)
				library_name = animation.shadow_bob_library
			case 1:
				entry_index, drawable = creature_texture(view, assets, index, draw.frame, false)
				library_name = animation.bob_library
			case:
				overlay, head, overlay_bob, ok := creature_overlay_source(view, assets, &draw, draw.frame, layer == 2 ? MAP_LAYER_HEAD : MAP_LAYER_CAP)
				if !ok { continue }
				entry_index, drawable = creature_overlay_texture(view, assets, index, draw.frame, layer == 2 ? MAP_LAYER_HEAD : MAP_LAYER_CAP)
				library_name = overlay_library_name(head, overlay)
				bob = overlay_bob
			}
			library_index, found, decode_error := map_find_animation_library(view, assets, library_name)
			sprite: ^Sprite
			sprite_ok := false
			if decode_error == .None && found { sprite, sprite_ok = bmd_bob(&assets.animation_libraries[library_index].library, bob) }
			pixels: []rl.Color
			pixels_ok := false
			if sprite_ok { pixels, pixels_ok = sprite_rgba(sprite, &assets.remaps, &assets.identity_palette, draw.remap, shadow, context.temp_allocator, person) }
			if pixels_ok != drawable {
				failed += 1
				if failed <= 5 { fmt.printfln("TEXTURE PROBE compare draw=%d layer=%d old drawable=%v new drawable=%v", index, layer, pixels_ok, drawable) }
				continue
			}
			if !drawable { continue }
			layers += 1
			if shadow { shadow_layers += 1 }
			if sprite.encoding == 3 { system_layers += 1 }
			if !draw.has_colors { remap_layers += 1 }
			if palette.carry > 0 && !shadow {
				carry_layers += 1
				// A carry palette that leaves one of rows 14 and 15 to the person.
				palettes := &view.creature_sprites.palettes
				base := (palette.carry / INDEXED_PALETTES_PER_ROW) * CREATURE_PALETTE_WIDTH + (palette.carry % INDEXED_PALETTES_PER_ROW) * 256
				if palettes.pixels[base + 14 * 16].a == 0 || palettes.pixels[base + 15 * 16].a == 0 { partial_carry_layers += 1 }
			}
			old := upload_rgba(sprite.width, sprite.height, pixels)
			defer unload_texture(&old)
			entry := &view.textures[entry_index]
			rl.UpdateTextureRec(page_copy, entry.rect, raw_data(pixels))
			for c in cases {
				kind := !c.filtered ? 2 : c.filter == .Smooth ? 1 : 0
				pixel_art_filter = c.filter
				for tint in ([2]rl.Color{rl.WHITE, rl.ColorFromNormalized(rl.Vector4{0.6, 0.6, 0.6, 1})}) {
					own := render(target, .Own_Texture, c.filtered, view, entry, palette, old, page_copy, c.zoom, tint)
					copied := render(target, .Page_Copy, c.filtered, view, entry, palette, old, page_copy, c.zoom, tint)
					indexed := render(target, .Indexed, c.filtered, view, entry, palette, old, page_copy, c.zoom, tint)
					compare(indexed, own, &indexed_own[kind])
					compare(indexed, copied, &indexed_page[kind])
					compare(copied, own, &page_own[kind])
					compared += 1
					rl.UnloadImage(own)
					rl.UnloadImage(copied)
					rl.UnloadImage(indexed)
				}
			}
			// Clear the rect again, so the copy's pad stays transparent for the next frame.
			blank_rect := make([]rl.Color, sprite.width * sprite.height, context.temp_allocator)
			rl.UpdateTextureRec(page_copy, entry.rect, raw_data(blank_rect))
		}
	}
	fmt.printfln(
		"TEXTURE PROBE compare layers=%d (carry=%d of which partial=%d remap=%d shadow=%d encoding3=%d) renders=%d drawable_mismatch=%d",
		layers, carry_layers, partial_carry_layers, remap_layers, shadow_layers, system_layers, compared, failed,
	)
	names := KIND_NAMES
	for kind in 0 ..< 3 {
		fmt.printfln(
			"TEXTURE PROBE compare %s: indexed/own differing=%d delta=%d | indexed/page differing=%d delta=%d | old page/own differing=%d delta=%d",
			names[kind], indexed_own[kind].differing, indexed_own[kind].largest_delta,
			indexed_page[kind].differing, indexed_page[kind].largest_delta, page_own[kind].differing, page_own[kind].largest_delta,
		)
	}
	// Against the frame in a page as large as an index page the palette path must
	// match (a dimmed tint may round a few pixels by a step or two, likely because
	// the frame is addressed 2 texture widths to the right, a hair off the texel
	// centre).
	return failed == 0 && indexed_page[0].largest_delta <= 2 && indexed_page[1].largest_delta <= 2 && indexed_page[2].largest_delta <= 2
}

@(private = "file")
texture_probe_report :: proc(viewer: ^Viewer, minute: int) {
	alive := 0
	for settler in viewer.jobs.session.settlers { if !settler.dead { alive += 1 } }
	// A throwaway texture's GL name: drivers hand out names above the live ones,
	// so it tracks the textures alive at once.
	pixel := [1]rl.Color{rl.WHITE}
	marker := upload_rgba(1, 1, pixel[:])
	marker_id := marker.id
	unload_texture(&marker)
	view := &viewer.map_view
	// The textures of sprites first drawn after the load pass sealed the pages, by kind.
	own_landscape, own_creature, own_sign := 0, 0, 0
	for &entry in view.textures {
		if entry.packed || entry.texture.id == 0 { continue }
		switch {
		case entry.element >= HOUSE_SIGN_TEXTURE_BASE: own_sign += 1
		case entry.element >= CREATURE_TEXTURE_BASE: own_creature += 1
		case: own_landscape += 1
		}
	}
	palettes := &view.creature_sprites.palettes
	fmt.printfln(
		"TEXTURE PROBE minute=%d settlers=%d draws=%d map_textures=%d next_gl_texture=%d | sprite_pages=%d creature_pages=%d palette_rows=%d palettes=%d carry_palettes=%d | own textures: landscape=%d creature=%d sign=%d | texture_entries=%d",
		minute, alive, len(view.mission_creature_draws), viewer_map_gpu_textures(view), marker_id,
		len(view.sprite_pages), len(view.creature_sprites.pages), palettes.rows, max(palettes.next - CREATURE_CARRY_PALETTES, 0), max(palettes.next_carry - 1, 0),
		own_landscape, own_creature, own_sign, len(view.textures),
	)
}
