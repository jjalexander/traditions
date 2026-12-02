package cultures

import "core:strings"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

// The minimap (the user's request): the whole map in the bottom-left corner,
// its terrain with every house and person on it in their faction's colour
// (each person where he walks now, not inside a house),
// and a white outline round the part the view shows. A left click or drag on
// it centres the view there. F10 or its toggle in the HUD bar ("Map [F10]",
// viewer_hud.odin) hides and shows it.
//
// The original has an overview map too, toggled with F10, in the bottom-left
// corner, with a white outline of the view and six toggles (people, soldiers,
// animals, buildings, roads, signposts) [M: 14.2.11, p.37;
// docs/research/interface/manual_settler_interface.md]. This one is not taken
// from it: its size, colours and markers are ours [A] (docs/TO_MEASURE.md), and
// it has none of the toggles. The engine has no fog of war, so every faction's
// houses and people are shown.

// [A] The minimap's longer side, in window pixels.
MINIMAP_LONG_SIDE :: 220
// [A] The terrain picture's longer side, in texels: drawn once a map, larger
// than shown so the scaled picture stays smooth.
MINIMAP_TEXTURE_LONG_SIDE :: 512
// [A] Markers, in window pixels: a house is a square, a person a dot (with a
// dark rim one pixel round it).
MINIMAP_HOUSE_SIZE :: 4
MINIMAP_PERSON_SIZE :: 2
MINIMAP_FRAME :: 2
// A house or person of no faction in the game.
MINIMAP_NEUTRAL_COLOUR :: rl.Color{200, 200, 200, 255}

Minimap :: struct {
	// The map's terrain, drawn by minimap_prepare; flipped, as render
	// textures are.
	terrain:     rl.RenderTexture,
	// The map the terrain was drawn for (a copy of Map_View.path).
	terrain_map: string,
	// Where the minimap was last drawn, in window pixels; empty while hidden.
	rect:        rl.Rectangle,
}

// minimap_size is the minimap's size in window pixels: the map's own aspect,
// MINIMAP_LONG_SIDE along its longer side; 0, 0 without a map.
minimap_size :: proc(viewer: ^Viewer) -> (width, height: i32) {
	map_width, map_height := map_world_size(&viewer.map_view)
	if !viewer.map_loaded || map_width <= 0 || map_height <= 0 { return 0, 0 }
	scale := f32(MINIMAP_LONG_SIDE) / max(map_width, map_height)
	return max(i32(map_width * scale + 0.5), 1), max(i32(map_height * scale + 0.5), 1)
}

// minimap_prepare draws the map's terrain into the minimap's texture once a
// map, when the minimap is shown. It binds its own target, so it runs between
// the mission layer and the window's drawing, never inside another target.
minimap_prepare :: proc(viewer: ^Viewer) {
	m := &viewer.minimap
	view := &viewer.map_view
	if .Minimap in viewer.hud_hidden || !viewer.map_loaded { return }
	if m.terrain.id != 0 && m.terrain_map == view.path { return }
	minimap_release(m)
	m.terrain_map = strings.clone(view.path)
	map_width, map_height := map_world_size(view)
	if map_width <= 0 || map_height <= 0 { return }
	zoom := f32(MINIMAP_TEXTURE_LONG_SIDE) / max(map_width, map_height)
	width, height := max(i32(map_width * zoom + 0.5), 1), max(i32(map_height * zoom + 0.5), 1)
	m.terrain = rl.LoadRenderTexture(width, height)
	if m.terrain.id == 0 { return }
	rl.SetTextureFilter(m.terrain.texture, .BILINEAR)
	// World (0, 0) at the texture's top-left corner: map_screen_point adds
	// MAP_VIEW_OFFSET_Y after the zoom.
	camera := Map_Camera{x = 0, y = -f32(MAP_VIEW_OFFSET_Y), zoom = zoom}
	saved_cull := map_cull_rect
	map_cull_rect = rl.Rectangle{0, 0, f32(width), f32(height)}
	rl.BeginTextureMode(m.terrain)
	rl.ClearBackground(rl.BLACK)
	draw_map_terrain(view, &viewer.assets, &camera)
	rlgl.DrawRenderBatchActive()
	rl.EndTextureMode()
	map_cull_rect = saved_cull
}

// minimap_release frees the terrain texture and the map name it was drawn for.
minimap_release :: proc(m: ^Minimap) {
	if m.terrain.id != 0 { rl.UnloadRenderTexture(m.terrain) }
	m.terrain = {}
	delete(m.terrain_map)
	m.terrain_map = ""
}

// minimap_point is where a world point lies on the minimap drawn at rect,
// kept inside it (a raised cell may stand above the map's top edge).
minimap_point :: proc(rect: rl.Rectangle, map_width, map_height: f32, world_x, world_y: f32) -> rl.Vector2 {
	return rl.Vector2{
		rect.x + clamp(world_x / map_width, 0, 1) * rect.width,
		rect.y + clamp(world_y / map_height, 0, 1) * rect.height,
	}
}

// minimap_world is the world point under a point of the minimap drawn at rect.
minimap_world :: proc(rect: rl.Rectangle, map_width, map_height: f32, point: rl.Vector2) -> (world_x, world_y: f32) {
	if rect.width <= 0 || rect.height <= 0 { return 0, 0 }
	return clamp((point.x - rect.x) / rect.width, 0, 1) * map_width, clamp((point.y - rect.y) / rect.height, 0, 1) * map_height
}

// minimap_colour is a faction's colour on the minimap.
minimap_colour :: proc(viewer: ^Viewer, player: int) -> rl.Color {
	if player < 0 || player >= MAX_JOB_PLAYERS { return MINIMAP_NEUTRAL_COLOUR }
	return hud_player_colour(viewer, player)
}

// draw_minimap draws the minimap with its top-left corner at (x, y): the
// terrain, the houses (a site as an outline), the people, and the outline of
// the view.
draw_minimap :: proc(viewer: ^Viewer, x, y: i32) {
	m := &viewer.minimap
	width, height := minimap_size(viewer)
	if width == 0 { return }
	m.rect = rl.Rectangle{f32(x), f32(y), f32(width), f32(height)}
	frame := f32(MINIMAP_FRAME)
	rl.DrawRectangleRec(rl.Rectangle{m.rect.x - frame, m.rect.y - frame, m.rect.width + 2 * frame, m.rect.height + 2 * frame}, rl.Color{0, 0, 0, 200})
	if m.terrain.id != 0 {
		source := rl.Rectangle{0, 0, f32(m.terrain.texture.width), -f32(m.terrain.texture.height)}
		rl.DrawTexturePro(m.terrain.texture, source, m.rect, rl.Vector2{}, 0, rl.WHITE)
	}
	view := &viewer.map_view
	map_width, map_height := map_world_size(view)
	session := &viewer.jobs.session
	rl.BeginScissorMode(x, y, width, height)
	house := f32(MINIMAP_HOUSE_SIZE)
	for &place in session.workplaces {
		if place.destroyed { continue }
		world := map_cell_world(view, place.x, place.y)
		at := minimap_point(m.rect, map_width, map_height, f32(world.x), f32(world.y))
		square := rl.Rectangle{at.x - house / 2, at.y - house / 2, house, house}
		colour := minimap_colour(viewer, place.player)
		if place.building {
			rl.DrawRectangleLinesEx(square, 1, colour)
		} else {
			rl.DrawRectangleRec(square, colour)
			rl.DrawRectangleLinesEx(square, 1, rl.Color{0, 0, 0, 255})
		}
	}
	// The people where they are now: a running game's walkers (the session
	// keeps the cells they started on), not those inside a house; before the
	// game runs, the session's cells.
	person := f32(MINIMAP_PERSON_SIZE)
	economy := &viewer.jobs.economy
	if economy.active {
		for &walker in economy.economy.pool.walkers {
			if walker.dead || walker.hidden || walker.settler < 0 || walker.settler >= len(session.settlers) { continue }
			entry := &session.settlers[walker.settler]
			if entry.dead { continue }
			minimap_draw_person(viewer, m.rect, map_width, map_height, walker.x, walker.y, entry.player, person)
		}
	} else {
		for &entry in session.settlers {
			if entry.dead { continue }
			minimap_draw_person(viewer, m.rect, map_width, map_height, entry.x, entry.y, entry.player, person)
		}
	}
	// The view: the part of the mission layer the window shows, in world
	// coordinates (the inverse of map_screen_point).
	camera := viewer.camera
	if camera.zoom > 0 {
		visible := viewer_camera_view(viewer)
		left := (visible.x - camera.x) / camera.zoom
		top := (visible.y - f32(MAP_VIEW_OFFSET_Y) - camera.y) / camera.zoom
		corner := minimap_point(m.rect, map_width, map_height, left, top)
		far := minimap_point(m.rect, map_width, map_height, left + visible.width / camera.zoom, top + visible.height / camera.zoom)
		rl.DrawRectangleLinesEx(rl.Rectangle{corner.x, corner.y, far.x - corner.x, far.y - corner.y}, 1, rl.WHITE)
	}
	rl.EndScissorMode()
}

// minimap_draw_person draws a person's dot at his cell in his faction's
// colour, rimmed dark so it shows on any ground.
minimap_draw_person :: proc(viewer: ^Viewer, rect: rl.Rectangle, map_width, map_height: f32, x, y, player: int, size: f32) {
	world := map_cell_world(&viewer.map_view, x, y)
	at := minimap_point(rect, map_width, map_height, f32(world.x), f32(world.y))
	dot := rl.Rectangle{at.x - size / 2, at.y - size / 2, size, size}
	rl.DrawRectangleRec(rl.Rectangle{dot.x - 1, dot.y - 1, dot.width + 2, dot.height + 2}, rl.Color{0, 0, 0, 160})
	rl.DrawRectangleRec(dot, minimap_colour(viewer, player))
}

// minimap_pointer reports whether the pointer is over the minimap shown (so
// the click, wheel and right-drag do not reach the map) and, while the left
// button is down on it, centres the view on the point under it.
minimap_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer) -> bool {
	m := &viewer.minimap
	if .Minimap in viewer.hud_hidden || !rl.CheckCollisionPointRec(pointer.position, m.rect) { return false }
	if pointer.left_down {
		map_width, map_height := map_world_size(&viewer.map_view)
		world_x, world_y := minimap_world(m.rect, map_width, map_height, pointer.position)
		viewer_centre_on_world(viewer, world_x, world_y)
	}
	return true
}
