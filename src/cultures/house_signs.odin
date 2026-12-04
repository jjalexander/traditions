package cultures

import "core:slice"
import rl "vendor:raylib"

// House signs: a small post with a shield in front of a house for each of its
// occupants, and the family banners of a dwelling with no workers, in the
// faction colour (faction_colours.odin). The house draw (0x418aa3) draws them
// after the house body (0x418d1d-0x419276), for every player's houses.
//
// - Art: the landscape elements sign01-05 (FirstBob 1-5) and signresident01-03
//   (8 frames each from FirstBob 14, 6 and 22) of house_signs_packed. Their own
//   remap (sign_Player01) is replaced by the faction's sign table, drawn as the
//   original's 16-bit drawer draws Mode 29: from the table's palette words.
// - Shield (0x414787): round for a carrier (MasterJob 17 or 60), octagonal for
//   a soldier (MasterType 128, tested last), a heart on a plank for the rest of
//   the workers.
// - Students and visitors: the original gives them no sign and never shows
//   sign04 or sign05 (looked up at 0x4011c5, read only for 0..2 at 0x4147b9).
//   The engine, by design, gives a student sign04 (the long shield) and a
//   visitor sign05 (the striped banner).
// - Where: the house type's SignOffset, as a pixel offset from the house's draw
//   origin (0x4352d1), with several shields stacked 25 px apart (0x418dc6).
// - Family banners (0x419166-0x419276): a dwelling (State 1) that shows no
//   sign shows one banner per family living there, stacked 30 px apart, in the
//   house owner's colour. Plain for a single person, two linked rings for a
//   couple, the rings doubled for a couple with a child (manual p.26). The
//   rings take a colour chosen to stand out from the cloth
//   (faction_ring_colour).

// Sign element names, by sign frame - 1.
HOUSE_SIGN_ELEMENT_NAMES :: [5]string{"sign01", "sign02", "sign03", "sign04", "sign05"}
// The sign frames the engine gives a student and a visitor (engine design).
HOUSE_SIGN_STUDENT :: 4
HOUSE_SIGN_VISITOR :: 5
// Banner element names, by House_Banner_Draw.banner.
HOUSE_BANNER_ELEMENT_NAMES :: [3]string{"signresident01", "signresident02", "signresident03"}
// The fixed steps between stacked shields (0x418dc6, 0x418e0c) and banners
// (0x4191ec-0x419270).
HOUSE_SIGN_STEP :: 25
HOUSE_BANNER_STEP :: 30
// A dwelling with more families than this shows no banners (0x419166 tests
// the family count at house+0x4c for 1..8).
MAX_HOUSE_FAMILIES :: 8
// Banners animate over 8 frames (Elements 8).
HOUSE_BANNER_FRAMES :: 8
// Sign textures are cached under their own key range: element is this base plus
// the faction colour + 1, frame is the bob.
HOUSE_SIGN_TEXTURE_BASE :: 2 << 20

// Family member kinds: the slot flags 1, 2 and 4 the original ORs per family
// (0x4191ec; man, woman, child is inferred, spec_signs_verify.md 8).
FAMILY_MAN :: 1
FAMILY_WOMAN :: 2
FAMILY_CHILD :: 4

House_Sign_Draw :: struct {
	// Index in view.mission_houses.
	house:  int,
	// The sign element, 1-5 (house_sign_frame, HOUSE_SIGN_STUDENT, _VISITOR).
	frame:  int,
	// The occupant's faction colour.
	colour: int,
	// The occupant's place in the house; signs stack in place order.
	place:  int,
}

House_Banner_Draw :: struct {
	house:  int,
	// 0 plain (signresident01), 1 two rings (02), 2 the rings doubled (03).
	banner: int,
	// The house owner's faction colour.
	colour: int,
}

// A resident of a dwelling, for grouping into families.
Family_Member :: struct {
	settler: int,
	kind:    int, // FAMILY_MAN, _WOMAN or _CHILD
	partner: int, // settler index, -1 for none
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

// house_banner_for picks a family's banner from the OR of its members' kinds:
// a couple shows two rings, a couple with a child the rings doubled, anything
// else plain;
// an empty family none (-1).
house_banner_for :: proc(flags: int) -> int {
	switch flags {
	case 0: return -1
	case FAMILY_MAN | FAMILY_WOMAN: return 1
	case FAMILY_MAN | FAMILY_WOMAN | FAMILY_CHILD: return 2
	}
	return 0
}

// house_family_flags groups a dwelling's residents into families and ORs each
// family's member kinds. An adult whose spouse already has a family joins it;
// any other adult starts one. A child joins the first couple's family, else the
// first family, else starts one. The engine has no parent links, so this
// grouping is its own (the original keys families by a slot's family byte).
house_family_flags :: proc(members: []Family_Member) -> (flags: [MAX_HOUSE_FAMILIES + 1]int, count: int) {
	family_of: [32]int
	for &f in family_of { f = -1 }
	members := members[:min(len(members), len(family_of))]
	add :: proc(flags: ^[MAX_HOUSE_FAMILIES + 1]int, count: ^int, kind: int) -> int {
		if count^ >= len(flags) { return -1 }
		flags[count^] = kind
		count^ += 1
		return count^ - 1
	}
	for member, i in members {
		if member.kind == FAMILY_CHILD { continue }
		family := -1
		for other, j in members[:i] {
			if member.partner >= 0 && other.settler == member.partner { family = family_of[j]; break }
		}
		if family >= 0 {
			flags[family] |= member.kind
		} else {
			family = add(&flags, &count, member.kind)
		}
		family_of[i] = family
	}
	for member in members {
		if member.kind != FAMILY_CHILD { continue }
		family := -1
		for f in 0 ..< count { if flags[f] & (FAMILY_MAN | FAMILY_WOMAN) == FAMILY_MAN | FAMILY_WOMAN { family = f; break } }
		if family < 0 && count > 0 { family = 0 }
		if family >= 0 { flags[family] |= FAMILY_CHILD } else { add(&flags, &count, FAMILY_CHILD) }
	}
	return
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

// house_banner_stack_y is the same for banners, 30 px apart (0x4191ec).
house_banner_stack_y :: proc(i, n: int) -> int {
	return HOUSE_BANNER_STEP * (i + 1 - n)
}

// house_banner_frame is a banner's animation frame within its 8
// (0x405ea0): the clock plus a phase from the house's cell. The clock is the
// landscape animation clock, standing in for tick[0x4bcfb8] [A].
house_banner_frame :: proc(clock, x, y: int) -> int {
	return (clock + y / 3 + 2 * x) %% HOUSE_BANNER_FRAMES
}

// find_house_sign_elements resolves sign01-05, -1 for one that is missing.
find_house_sign_elements :: proc(set: ^Landscape_Set) -> (elements: [5]int) {
	for name, i in HOUSE_SIGN_ELEMENT_NAMES {
		index, found := find_landscape(set, name)
		elements[i] = found ? index : -1
	}
	return
}

// find_house_banner_elements resolves signresident01-03, -1 when missing.
find_house_banner_elements :: proc(set: ^Landscape_Set) -> (elements: [3]int) {
	for name, i in HOUSE_BANNER_ELEMENT_NAMES {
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

// rebuild_house_signs lists one sign per occupant, ordered by house and then by
// the place each holds there, as the original walks a house's places in turn
// (0x418dc6). A place is the first free one at assignment (0x41873e).
// Workplaces and mission houses both come from the script's placements, so they
// are matched by cell. It also lists the family banners of every dwelling.
rebuild_house_signs :: proc(view: ^Map_View, session: ^Job_Session) {
	clear(&view.house_signs)
	clear(&view.house_banners)
	for &settler in session.settlers {
		if settler.dead { continue }
		frame := 0
		master_type := 0
		if job_type, known := job_type_for(&session.book, settler.jobs.job); known { master_type = job_type.flags }
		switch settler.slot {
		case .Worker, .Carrier: frame = house_sign_frame(settler.jobs.job, master_type)
		case .Student: frame = HOUSE_SIGN_STUDENT
		case .Visitor: frame = HOUSE_SIGN_VISITOR
		// A builder works at a site, not in the house's places: no sign.
		case .None, .Builder: continue
		}
		if settler.workplace < 0 || settler.workplace >= len(session.workplaces) { continue }
		place := &session.workplaces[settler.workplace]
		house := mission_house_at(view, place.x, place.y)
		if house < 0 { continue }
		append(&view.house_signs, House_Sign_Draw{
			house = house,
			frame = frame,
			colour = player_colour(view.player_colors, settler.player),
			place = settler.place,
		})
	}
	slice.stable_sort_by(view.house_signs[:], proc(a, b: House_Sign_Draw) -> bool {
		return a.house < b.house || (a.house == b.house && a.place < b.place)
	})
	rebuild_house_banners(view, session)
}

@(private = "file")
rebuild_house_banners :: proc(view: ^Map_View, session: ^Job_Session) {
	if !view.has_house_set { return }
	for house, index in view.mission_houses {
		if house.destroyed || house.house < 0 || house.house >= len(view.house_set.houses) { continue }
		if view.house_set.houses[house.house].state & HOUSE_STATE_DWELLING == 0 { continue }
		members: [32]Family_Member
		count := 0
		for &settler, s in session.settlers {
			if settler.dead || !settler.has_home || settler.home < 0 || settler.home >= len(session.workplaces) { continue }
			home := &session.workplaces[settler.home]
			if home.x != house.x || home.y != house.y { continue }
			if count >= len(members) { break }
			flags := 0
			if job_type, known := job_type_for(&session.book, settler.jobs.job); known { flags = job_type.flags }
			kind := FAMILY_WOMAN
			switch {
			case flags & (MASTER_TYPE_CHILD | MASTER_TYPE_BABY) != 0: kind = FAMILY_CHILD
			case flags & MASTER_TYPE_MALE != 0: kind = FAMILY_MAN
			}
			members[count] = Family_Member{settler = s, kind = kind, partner = settler.has_partner ? settler.partner : -1}
			count += 1
		}
		families, family_count := house_family_flags(members[:count])
		if family_count < 1 || family_count > MAX_HOUSE_FAMILIES { continue }
		for f in 0 ..< family_count {
			banner := house_banner_for(families[f])
			if banner < 0 { continue }
			append(&view.house_banners, House_Banner_Draw{house = index, banner = banner, colour = player_colour(view.player_colors, house.player)})
		}
	}
}

// house_sign_texture is one bob of a sign or banner element in a faction colour.
// The cache keys by colour and bob under `key_base`, so art from another
// library (the road markers) takes a base of its own.
house_sign_texture :: proc(view: ^Map_View, assets: ^Render_Assets, element_index, bob, colour: int, key_base := HOUSE_SIGN_TEXTURE_BASE) -> (int, bool) {
	if element_index < 0 || element_index >= len(view.landscape.elements) { return 0, false }
	element := &view.landscape.elements[element_index]
	// colour + 1, so the white of no faction (-1) has a key of its own.
	cache_key := Map_Texture_Key{element = key_base + colour + 1, frame = bob}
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
	sprite, sprite_ok := bmd_bob(&assets.animation_libraries[library_index].library, bob)
	if !sprite_ok { return absent(view, cache_key) }
	// In a 16-bit display the original draws a Mode 29 element through its
	// remap table's palette words, not its 8-bit remap (0x4060ac -> 0x487e70
	// with [entry+4]). Screenshot 74's colour-0 posts and planks match the
	// words, not the remap. The player rows take the faction colour
	// (faction_colours.odin), not the original's ten.
	colours, colours_ok := faction_sign_colours(&assets.remaps, colour)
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
	page, rect, packed := map_sprite_pack(view, sprite.width, sprite.height, pixels)
	entry.texture = view.sprite_pages[page].texture
	entry.packed, entry.page, entry.rect = packed, page, rect
	append(&view.textures, entry)
	view.texture_index[cache_key] = len(view.textures) - 1
	return len(view.textures) - 1, entry.texture.id != 0
}

// draw_house_signs draws a house's signs, or its family banners when it shows
// no sign, from its draw origin, inside the house's own draw rather than as
// separately sorted items. The sign elements have no shadow bobs.
draw_house_signs :: proc(view: ^Map_View, assets: ^Render_Assets, camera: ^Map_Camera, index: int, position: rl.Vector2, clock := 0) {
	if !view.has_house_set { return }
	house := view.mission_houses[index]
	if house.house < 0 || house.house >= len(view.house_set.houses) { return }
	definition := &view.house_set.houses[house.house]
	if !definition.has_sign { return }
	base := position + house_sign_offset(definition.sign_x, definition.sign_y) * camera.zoom
	count := 0
	for sign in view.house_signs { if sign.house == index { count += 1 } }
	if count > 0 {
		i := 0
		for sign in view.house_signs {
			if sign.house != index { continue }
			p := base + rl.Vector2{0, f32(house_sign_stack_y(i, count)) * camera.zoom}
			i += 1
			if sign.frame < 1 || sign.frame > len(view.sign_elements) { continue }
			element := view.sign_elements[sign.frame - 1]
			if element < 0 { continue }
			if entry, ok := house_sign_texture(view, assets, element, view.landscape.elements[element].first_bob, sign.colour); ok {
				draw_sprite_entry(view, &view.textures[entry], p, camera.zoom, rl.WHITE)
			}
		}
		return
	}
	banners := 0
	for banner in view.house_banners { if banner.house == index { banners += 1 } }
	i := 0
	for banner in view.house_banners {
		if banner.house != index { continue }
		p := base + rl.Vector2{0, f32(house_banner_stack_y(i, banners)) * camera.zoom}
		i += 1
		element := view.banner_elements[banner.banner]
		if element < 0 { continue }
		bob := view.landscape.elements[element].first_bob + house_banner_frame(clock, house.x, house.y)
		if entry, ok := house_sign_texture(view, assets, element, bob, banner.colour); ok {
			draw_sprite_entry(view, &view.textures[entry], p, camera.zoom, rl.WHITE)
		}
	}
}
