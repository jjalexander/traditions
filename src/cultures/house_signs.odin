package cultures

import "core:fmt"
import "core:slice"
import rl "vendor:raylib"

// House employee signs: a small post with a shield in front of a house for each
// of its workers, in the worker's player colour. The house draw (0x418aa3) draws
// them after the house body (0x418d1d-0x419276), for every player's houses.
//
// - Art: the landscape elements sign01-03, FirstBob 1-3 of house_signs_packed.
//   The exe looks up sign01-05 at startup (0x4011c5) but reads only the first
//   three (0x4147b9). The elements' own remap (sign_Player01) is replaced by
//   sign_playerNN for the worker's player colour NN (0x406011, 0x42a3a5),
//   drawn through that table's palette words as the 16-bit drawer does.
// - Shield (0x414787): round for a carrier (MasterJob 17 or 60), octagonal for
//   a soldier (MasterType 128, tested last), a heart on a plank for the rest.
// - Who: settlers in a worker or carrier place (slot flags 0x08 and 0x40,
//   0x418d86). Students, builders and visitors get none.
// - Where: the house type's SignOffset, as a pixel offset from the house's draw
//   origin (0x4352d1), with several shields stacked 25 px apart (0x418dc6).
//
// Resident banners (signresident01-03, the animated family banners a dwelling
// with no workers shows, 0x419221) are not modelled.

// Sign element names, by house_sign_frame - 1.
HOUSE_SIGN_ELEMENT_NAMES :: [3]string{"sign01", "sign02", "sign03"}
// The fixed step between stacked shields (0x418dc6, 0x418e0c).
HOUSE_SIGN_STEP :: 25
// Sign textures are cached under their own key range: element is this base plus
// the player colour, frame is the bob.
HOUSE_SIGN_TEXTURE_BASE :: 2 << 20

House_Sign_Draw :: struct {
	// Index in view.mission_houses.
	house:  int,
	// The sign element, 1-3 (house_sign_frame).
	frame:  int,
	// The worker's player colour 0-9.
	colour: int,
	// The worker's place in the house; signs stack in place order.
	place:  int,
}

// house_sign_frame picks a worker's sign, sign01-03, whose FirstBob is the same
// number: 1 for a carrier, 3 for a soldier, otherwise 2 (0x414787; the soldier
// test runs last, 0x4147a3).
house_sign_frame :: proc(master_job, master_type: int) -> int {
	frame := 2
	if master_job == 17 || master_job == 60 { frame = 1 }
	if master_type & MASTER_TYPE_SOLDIER != 0 { frame = 3 }
	return frame
}

// house_sign_offset turns a SignOffset into a world pixel offset from the house's
// draw origin, before zoom. The half-cell shift follows the offset's row alone
// (0x435303), and there is no height lookup at the sign's cell.
house_sign_offset :: proc(dx, dy: int) -> rl.Vector2 {
	shift: f32 = dy & 1 != 0 ? MAP_HALF_WIDTH / 2 : 0
	return rl.Vector2{f32(dx) * MAP_HALF_WIDTH + shift, f32(dy) * MAP_HALF_HEIGHT}
}

// house_sign_stack_y is the vertical offset of the i-th of n shields: they climb
// from the sign anchor, so the last one stands on it.
house_sign_stack_y :: proc(i, n: int) -> int {
	return HOUSE_SIGN_STEP * (i + 1 - n)
}

// find_house_sign_elements resolves sign01-03, -1 for one that is missing.
find_house_sign_elements :: proc(set: ^Landscape_Set) -> (elements: [3]int) {
	for name, i in HOUSE_SIGN_ELEMENT_NAMES {
		index, found := find_landscape(set, name)
		elements[i] = found ? index : -1
	}
	return
}

// mission_house_at names the mission house placed on a cell, -1 for none.
mission_house_at :: proc(view: ^Map_View, x, y: int) -> int {
	// A fallen or demolished house's draw stays in the list; a house built
	// later on the same anchor is the standing one.
	for house, i in view.mission_houses {
		if house.x == x && house.y == y && !house.destroyed { return i }
	}
	return -1
}

// rebuild_house_signs lists one sign per settler at work, ordered by house and
// then by the place each holds there, as the original walks a house's places in
// turn (0x418dc6). A place is the first free one at assignment (0x41873e).
// Workplaces and mission houses both come from the script's placements, so they
// are matched by cell.
rebuild_house_signs :: proc(view: ^Map_View, session: ^Job_Session) {
	clear(&view.house_signs)
	for &settler in session.settlers {
		if settler.slot != .Worker && settler.slot != .Carrier { continue }
		if settler.workplace < 0 || settler.workplace >= len(session.workplaces) { continue }
		place := &session.workplaces[settler.workplace]
		house := mission_house_at(view, place.x, place.y)
		if house < 0 { continue }
		master_type := 0
		if job_type, known := job_type_for(&session.book, settler.jobs.job); known { master_type = job_type.flags }
		append(&view.house_signs, House_Sign_Draw{
			house = house,
			frame = house_sign_frame(settler.jobs.job, master_type),
			colour = player_colour(view.player_colors, settler.player),
			place = settler.place,
		})
	}
	slice.stable_sort_by(view.house_signs[:], proc(a, b: House_Sign_Draw) -> bool {
		return a.house < b.house || (a.house == b.house && a.place < b.place)
	})
}

// house_sign_remap names a player colour's sign table (0x42b74f).
house_sign_remap :: proc(colour: int) -> string {
	return fmt.tprintf("sign_player%02d", colour)
}

// house_sign_texture is a sign's sprite in one player colour.
house_sign_texture :: proc(view: ^Map_View, assets: ^Render_Assets, frame, colour: int) -> (int, bool) {
	if frame < 1 || frame > len(view.sign_elements) { return 0, false }
	element_index := view.sign_elements[frame - 1]
	if element_index < 0 || element_index >= len(view.landscape.elements) { return 0, false }
	element := &view.landscape.elements[element_index]
	cache_key := Map_Texture_Key{element = HOUSE_SIGN_TEXTURE_BASE + colour, frame = element.first_bob}
	if cached, found := view.texture_index[cache_key]; found {
		return cached, view.textures[cached].texture.id != 0
	}
	absent :: proc(view: ^Map_View, cache_key: Map_Texture_Key) -> (int, bool) {
		append(&view.textures, Map_Texture{element = cache_key.element, frame = cache_key.frame})
		view.texture_index[cache_key] = len(view.textures) - 1
		view.unresolved_frames += 1
		return len(view.textures) - 1, false
	}
	library_index, found, decode_error := map_find_animation_library(view, assets, element.packed_library)
	if decode_error != .None || !found { return absent(view, cache_key) }
	sprite, sprite_ok := bmd_bob(&assets.animation_libraries[library_index].library, element.first_bob)
	if !sprite_ok { return absent(view, cache_key) }
	// In a 16-bit display the original draws a Mode 29 element through its
	// remap table's palette words, not its 8-bit remap (0x4060ac -> 0x487e70
	// with [entry+4]). The two differ for colour 5: the words are violet, the
	// remap's nearest system-palette entries brown. Screenshot 74's colour-0
	// posts and planks match the words, not the remap.
	colours, colours_ok := remap_table_rgb(&assets.remaps, house_sign_remap(colour))
	if !colours_ok { return absent(view, cache_key) }
	pixels, pixels_ok := sprite_rgba(sprite, &assets.remaps, &assets.identity_palette, "", false, context.temp_allocator, &colours)
	if !pixels_ok { return absent(view, cache_key) }
	defer delete(pixels, context.temp_allocator)
	entry := Map_Texture{
		element = cache_key.element,
		frame = cache_key.frame,
		hotspot = Terrain_Point{int(sprite.hotspot_x), int(sprite.hotspot_y)},
		width = sprite.width,
		height = sprite.height,
	}
	if view.sprite_pages_sealed {
		entry.texture = upload_rgba(sprite.width, sprite.height, pixels)
	} else {
		page, rect, packed := map_sprite_pack(view, sprite.width, sprite.height, pixels)
		entry.texture = view.sprite_pages[page].texture
		entry.packed, entry.page, entry.rect = packed, page, rect
	}
	append(&view.textures, entry)
	view.texture_index[cache_key] = len(view.textures) - 1
	return len(view.textures) - 1, entry.texture.id != 0
}

// draw_house_signs draws a house's signs from its draw origin, inside the house's
// own draw rather than as separately sorted items. The sign elements have no
// shadow bobs.
draw_house_signs :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, index: int, position: rl.Vector2) {
	if len(view.house_signs) == 0 || !view.has_house_set { return }
	house := view.mission_houses[index]
	if house.house < 0 || house.house >= len(view.house_set.houses) { return }
	definition := &view.house_set.houses[house.house]
	if !definition.has_sign { return }
	count := 0
	for sign in view.house_signs { if sign.house == index { count += 1 } }
	if count == 0 { return }
	base := position + house_sign_offset(definition.sign_x, definition.sign_y) * camera.zoom
	i := 0
	for sign in view.house_signs {
		if sign.house != index { continue }
		p := base + rl.Vector2{0, f32(house_sign_stack_y(i, count)) * camera.zoom}
		i += 1
		if entry, ok := house_sign_texture(view, assets, sign.frame, sign.colour); ok {
			draw_sprite_entry(view, &view.textures[entry], p, camera.zoom, rl.WHITE)
		}
	}
}
