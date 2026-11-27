package cultures

import "core:fmt"
import rl "vendor:raylib"

// The texture probe: `--texture-probe MINUTES`. It plays Bone Valley with a
// computer player on every faction, as the lobby's all-computer game does, and
// draws the mission layer twice a game second with the camera on the next
// settler in turn, so every person is drawn in the frames he walks and works
// in. Each game minute it prints how many textures the map view holds and the
// GL name a fresh texture gets, which is how a texture leak shows: both must
// stay flat while the population grows.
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
	return true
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
