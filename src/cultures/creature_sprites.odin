package cultures

import "core:fmt"
import "core:strings"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

// People's and animals' sprites (engine presentation). Every person wears a
// colour table of his own (person_colors.odin), and each animation can paint
// rows 14 and 15 with the goods it carries. Baking those colours into the
// sprites gave every person a texture per frame and carry animation, made as
// he was first drawn in it and kept until the window closed: a long game
// reached about 170,000 textures.
//
// Instead each frame is stored once, as palette indices, in index pages shared
// by every draw (key: library and bob), and the colours live in one palette
// texture: palette 0 is the system palette, palettes 1-255 the carry rows of
// each distinct carry-table list, and from 256 on one palette per person's
// table and per remap name an animal or a person without a table is drawn
// with. The world shader looks every texel up (render_sharp.odin), so a
// growing population adds palettes of 1 KiB, never textures.

// One palette per row of 16 holds this many entries across.
CREATURE_PALETTE_WIDTH :: INDEXED_PALETTES_PER_ROW * 256
// Palettes below this number are carry palettes (0, the system palette, also
// stands for "no carry").
CREATURE_CARRY_PALETTES :: 256
// A palette number travels in two bytes of the vertex colour.
CREATURE_PALETTE_LIMIT :: 65536

// Sprite_Palette is what a draw's indexed frames are coloured with.
Sprite_Palette :: struct {
	palette: int,
	carry:   int,
}

Creature_Page :: struct {
	texture: rl.Texture,
	using shelf: Sprite_Shelf,
}

Creature_Palettes :: struct {
	texture: rl.Texture,
	// The texture's texels, so it can be replaced by a taller one.
	pixels:     [dynamic]rl.Color,
	rows:       int,
	next_carry: int,
	next:       int,
	// person_colors index -> palette; remap name -> palette, -1 for a remap
	// the tables do not resolve; carry tables, joined -> carry palette (0 when
	// they paint nothing).
	people:  map[int]int,
	remaps:  map[string]int,
	carries: map[string]int,
}

Creature_Sprites :: struct {
	pages:    [dynamic]Creature_Page,
	palettes: Creature_Palettes,
	// Per animation, and per head and cap number, the library index plus one:
	// 0 not looked up yet, -1 not installed.
	body_libraries:    [dynamic]int,
	shadow_libraries:  [dynamic]int,
	overlay_libraries: [2][32]int,
	// Per animation, its carry palette plus one (0 not built yet).
	animation_carry:   [dynamic]int,
	// Per animation, the plain walk it borrows head frames from
	// (creature_walk_donor) plus one: 0 not looked up yet, -1 none.
	walk_donors:       [dynamic]int,
	// The head and bob drawn where a head has no frame (head_source), by head,
	// animation and bob.
	head_sources:      map[Head_Source_Key][2]int,
}

Head_Source_Key :: struct {
	head, animation, bob: int,
}

destroy_creature_sprites :: proc(sprites: ^Creature_Sprites) {
	for &page in sprites.pages { unload_texture(&page.texture) }
	delete(sprites.pages)
	palettes := &sprites.palettes
	if palettes.texture.id != 0 {
		// The unit may later hold a new texture with the same GL name.
		indexed_palette_bind(0)
		unload_texture(&palettes.texture)
	}
	delete(palettes.pixels)
	delete(palettes.people)
	for name in palettes.remaps { delete(name) }
	delete(palettes.remaps)
	for key in palettes.carries { delete(key) }
	delete(palettes.carries)
	delete(sprites.body_libraries)
	delete(sprites.shadow_libraries)
	delete(sprites.animation_carry)
	delete(sprites.walk_donors)
	delete(sprites.head_sources)
	sprites^ = {}
}

// creature_sprite_texels decodes a frame into index-page texels: red the
// palette index, green its kind, alpha its coverage (as sprite_rgba decides
// them). uses_palette reports a texel that takes the draw's palette.
creature_sprite_texels :: proc(sprite: ^Sprite, shadow: bool, allocator := context.temp_allocator) -> (texels: []rl.Color, uses_palette: bool, ok: bool) {
	if sprite.width <= 0 || sprite.height <= 0 || len(sprite.pixels) != sprite.width * sprite.height { return nil, false, false }
	if sprite.encoding == 3 && len(sprite.coverage) != len(sprite.pixels) { return nil, false, false }
	texels = make([]rl.Color, len(sprite.pixels), allocator)
	for source, i in sprite.pixels {
		if sprite.encoding == 3 {
			// Encoding three writes system palette indices, index 0 included, where
			// its coverage says so.
			if sprite.coverage[i] != 0 { texels[i] = rl.Color{source, INDEXED_TEXEL_SYSTEM, 0, 255} }
			continue
		}
		if source == 0 { continue }
		if alpha, masked := bmd_masked_shadow_alpha(sprite, source); shadow && masked {
			texels[i] = rl.Color{0, INDEXED_TEXEL_SHADOW, 0, alpha}
			continue
		}
		texels[i] = rl.Color{source, INDEXED_TEXEL_PALETTE, 0, 255}
		uses_palette = true
	}
	return texels, uses_palette, true
}

// creature_page_pack writes texels into an index page, opening a page when none
// has room. Pages stay writable for the whole game: frames first drawn late
// are written into their own rect only.
@(private = "file")
creature_page_pack :: proc(sprites: ^Creature_Sprites, width, height: int, texels: []rl.Color) -> (page: int, rect: rl.Rectangle, ok: bool) {
	needed := sprite_shelf_page_size(width, height)
	page = -1
	x, y: int
	for &candidate, index in sprites.pages {
		if candidate.width != needed { continue }
		placed: bool
		x, y, placed = sprite_shelf_place(&candidate.shelf, width, height)
		if placed { page = index; break }
	}
	if page < 0 {
		blank := make([]rl.Color, needed * needed)
		defer delete(blank)
		texture := upload_rgba(needed, needed, blank)
		if texture.id == 0 { return 0, {}, false }
		rl.SetTextureFilter(texture, .POINT)
		append(&sprites.pages, Creature_Page{texture = texture, shelf = sprite_shelf_new(needed, needed)})
		page = len(sprites.pages) - 1
		x, y, _ = sprite_shelf_place(&sprites.pages[page].shelf, width, height)
	}
	rect = rl.Rectangle{f32(x), f32(y), f32(width), f32(height)}
	rl.UpdateTextureRec(sprites.pages[page].texture, rect, raw_data(texels))
	return page, rect, true
}

@(private = "file")
creature_frame_absent :: proc(view: ^Map_View, key: Map_Texture_Key) -> int {
	append(&view.textures, Map_Texture{element = key.element, frame = key.frame, shadow = key.shadow})
	view.texture_index[key] = len(view.textures) - 1
	return len(view.textures) - 1
}

// creature_frame_store caches one frame in an index page; false (cached as
// absent) when it does not decode.
@(private = "file")
creature_frame_store :: proc(view: ^Map_View, sprite: ^Sprite, key: Map_Texture_Key) -> (int, bool) {
	texels, uses_palette, ok := creature_sprite_texels(sprite, key.shadow)
	if !ok { return creature_frame_absent(view, key), false }
	defer delete(texels, context.temp_allocator)
	page, rect, packed := creature_page_pack(&view.creature_sprites, sprite.width, sprite.height, texels)
	if !packed { return creature_frame_absent(view, key), false }
	append(&view.textures, Map_Texture{
		element = key.element,
		frame = key.frame,
		shadow = key.shadow,
		texture = view.creature_sprites.pages[page].texture,
		hotspot = Terrain_Point{int(sprite.hotspot_x), int(sprite.hotspot_y)},
		width = sprite.width,
		height = sprite.height,
		packed = true,
		page = page,
		rect = rect,
		indexed = true,
		uses_palette = uses_palette,
	})
	view.texture_index[key] = len(view.textures) - 1
	return len(view.textures) - 1, true
}

// creature_drawable reports whether a cached frame can be drawn for a draw: it
// has a texture, and its palette resolves when the frame needs one.
@(private = "file")
creature_drawable :: proc(view: ^Map_View, assets: ^Render_Assets, draw_index, index: int) -> bool {
	entry := &view.textures[index]
	if entry.texture.id == 0 { return false }
	if !entry.uses_palette { return true }
	_, ok := creature_palette(view, assets, draw_index)
	return ok
}

// creature_animation_library is the library of an animation's bodies or
// shadows, looked up once per animation.
@(private = "file")
creature_animation_library :: proc(view: ^Map_View, assets: ^Render_Assets, animation: int, shadow: bool) -> (int, bool) {
	sprites := &view.creature_sprites
	libraries := shadow ? &sprites.shadow_libraries : &sprites.body_libraries
	if len(libraries) < len(view.animations.animations) { resize(libraries, len(view.animations.animations)) }
	if known := libraries[animation]; known != 0 { return known - 1, known > 0 }
	entry := &view.animations.animations[animation]
	name := shadow ? entry.shadow_bob_library : entry.bob_library
	library_index, found, decode_error := map_find_animation_library(view, assets, name)
	if decode_error != .None || !found {
		libraries[animation] = -1
		view.unresolved_frames += 1
		return 0, false
	}
	libraries[animation] = library_index + 1
	return library_index, true
}

creature_texture :: proc(view: ^Map_View, assets: ^Render_Assets, draw_index, frame: int, shadow: bool) -> (int, bool) {
	draw := &view.mission_creature_draws[draw_index]
	if draw.animation < 0 || draw.animation >= len(view.animations.animations) { return -1, false }
	library_index, found := creature_animation_library(view, assets, draw.animation, shadow)
	if !found { return -1, false }
	key := Map_Texture_Key{element = CREATURE_TEXTURE_BASE + library_index, frame = frame, shadow = shadow}
	index, cached := view.texture_index[key]
	if !cached {
		library := &assets.animation_libraries[library_index].library
		if !bmd_bob_in_range(library, frame) {
			// The declaration is valid but this installation does not ship the sprite: the
			// authored frame lies outside the library's own directory. That is absent art,
			// counted separately from a reference we failed to resolve.
			index = creature_frame_absent(view, key)
			view.unsupported_frames += 1
			if view.report_absent_art {
				animation := &view.animations.animations[draw.animation]
				fmt.eprintfln(
					"ABSENT ART animation=%s frame=%d library=%s first_bob=%d sprites=%d shadow=%v",
					animation.name, frame, shadow ? animation.shadow_bob_library : animation.bob_library, library.first_bob, len(library.sprites), shadow,
				)
			}
		} else if sprite, sprite_ok := bmd_bob(library, frame); !sprite_ok {
			// An encoding-0 placeholder: the original draws nothing there (0x484760).
			index = creature_frame_absent(view, key)
		} else {
			stored: bool
			index, stored = creature_frame_store(view, sprite, key)
			if !stored { view.unresolved_frames += 1 }
		}
	}
	return index, creature_drawable(view, assets, draw_index, index)
}

// creature_overlay_texture is a draw's head or cap sprite for one bob, coloured
// with the same palette as its body. The original skips an overlay silently when
// its library is absent, the bob lies outside it or its record is empty
// (0x484760): many are by authoring (bobs past 7947 have no head_00 record), so
// none of these is counted or reported.
creature_overlay_texture :: proc(view: ^Map_View, assets: ^Render_Assets, draw_index, frame: int, layer: u8) -> (int, bool) {
	draw := &view.mission_creature_draws[draw_index]
	overlay, head, bob, overlay_ok := creature_overlay_source(view, assets, draw, frame, layer)
	if !overlay_ok { return -1, false }
	library := creature_overlay_library(view, assets, head, overlay)
	if library < 0 { return -1, false }
	key := Map_Texture_Key{element = CREATURE_TEXTURE_BASE + library, frame = bob}
	index, cached := view.texture_index[key]
	if !cached {
		sprite, sprite_ok := bmd_bob(&assets.animation_libraries[library].library, bob)
		if sprite_ok {
			index, _ = creature_frame_store(view, sprite, key)
		} else {
			index = creature_frame_absent(view, key)
		}
	}
	return index, creature_drawable(view, assets, draw_index, index)
}

// creature_overlay_library is the render-asset library of a head or cap
// number, -1 when it is not installed.
creature_overlay_library :: proc(view: ^Map_View, assets: ^Render_Assets, head: bool, overlay: int) -> int {
	if overlay < 0 || overlay >= len(view.creature_sprites.overlay_libraries[0]) { return -1 }
	known := &view.creature_sprites.overlay_libraries[head ? 0 : 1][overlay]
	if known^ == 0 {
		library_index, found, decode_error := map_find_animation_library(view, assets, overlay_library_name(head, overlay))
		known^ = decode_error == .None && found ? library_index + 1 : -1
	}
	return known^ - 1
}

// creature_overlay_source is the overlay number and bob a draw's head or cap
// layer shows on a body bob: the cap as it is, the head through head_source,
// so a head without a frame there borrows one (person_overlays.odin).
creature_overlay_source :: proc(view: ^Map_View, assets: ^Render_Assets, draw: ^Mission_Creature_Draw, frame: int, layer: u8) -> (overlay: int, head: bool, bob: int, ok: bool) {
	overlay, head, ok = creature_overlay_index(draw, layer)
	if !ok { return }
	bob = frame
	if !head || head_substitutes(overlay) == nil { return }
	sprites := &view.creature_sprites
	key := Head_Source_Key{head = overlay, animation = draw.animation, bob = frame}
	if known, found := sprites.head_sources[key]; found { return known[0], true, known[1], true }
	Lookup :: struct { view: ^Map_View, assets: ^Render_Assets }
	lookup := Lookup{view, assets}
	sprite :: proc(data: rawptr, head, bob: int) -> (^Sprite, bool) {
		l := (^Lookup)(data)
		library := creature_overlay_library(l.view, l.assets, true, head)
		if library < 0 { return nil, false }
		return bmd_bob(&l.assets.animation_libraries[library].library, bob)
	}
	overlay, bob = head_source(overlay, frame, creature_donor_bob(view, assets, draw.animation, frame), sprite, &lookup)
	sprites.head_sources[key] = {overlay, bob}
	return
}

// creature_donor_bob is the frame of the plain walk matching a carry or tool
// walk's bob (creature_walk_donor), -1 for none.
@(private = "file")
creature_donor_bob :: proc(view: ^Map_View, assets: ^Render_Assets, animation, bob: int) -> int {
	donor := creature_walk_donor(view, assets, animation)
	if donor < 0 { return -1 }
	walk := &view.animations.animations[animation]
	plain := &view.animations.animations[donor]
	for b, k in walk.bobs {
		if walk.bob_offset + b == bob { return plain.bob_offset + plain.bobs[k] }
	}
	return -1
}

// creature_walk_donor is the plain walk a walk style's animation borrows head
// frames from: the walk of the base type (civilian, woman_01, boy_00, girl_00,
// person_base_type_name) in the same direction, drawn from the same body
// library with as many frames. -1 for an animation no walk style lists, or
// with no such plain walk.
creature_walk_donor :: proc(view: ^Map_View, assets: ^Render_Assets, animation: int) -> int {
	if animation < 0 || animation >= len(view.animations.animations) { return -1 }
	sprites := &view.creature_sprites
	if len(sprites.walk_donors) < len(view.animations.animations) { resize(&sprites.walk_donors, len(view.animations.animations)) }
	if known := sprites.walk_donors[animation]; known != 0 { return known - 1 }
	donor := -1
	walk := &view.animations.animations[animation]
	direction := -1
	search: for &style in view.walks.types {
		for name, i in style.horizontal {
			if entry_name_equal(name, walk.name) { direction = i; break search }
		}
	}
	if direction >= 0 {
		bases: for base_name in ([]string{"civilian", "woman_01", "boy_00", "girl_00"}) {
			for &creature in view.creature_set.types {
				if !entry_name_equal(creature.name, base_name) || !creature.has_walk_type { continue }
				style, found := find_walk_type(&view.walks, creature.walk_type)
				if !found { continue bases }
				index, ok := find_animation_index(&view.animations, style.horizontal[direction])
				if !ok || index == animation { continue bases }
				plain := &view.animations.animations[index]
				if len(plain.bobs) == len(walk.bobs) && animation_library_name_equal(plain.bob_library, walk.bob_library) {
					donor = index
					break bases
				}
				continue bases
			}
		}
	}
	sprites.walk_donors[animation] = donor + 1
	return donor
}

// creature_cached_layer is the frame a draw's layer showed when it was last
// drawn, without decoding anything: nil for a layer never drawn.
creature_cached_layer :: proc(view: ^Map_View, draw: ^Mission_Creature_Draw, layer: u8) -> (^Map_Texture, bool) {
	sprites := &view.creature_sprites
	library := 0
	bob := draw.frame
	if layer == MAP_LAYER_BODY {
		if draw.animation < 0 || draw.animation >= len(sprites.body_libraries) { return nil, false }
		library = sprites.body_libraries[draw.animation]
	} else {
		overlay, head, ok := creature_overlay_index(draw, layer)
		if !ok { return nil, false }
		// A head drawn from another head or bob (head_source) was resolved when
		// it was drawn; one never resolved was never drawn.
		if head && head_substitutes(overlay) != nil {
			known, found := sprites.head_sources[Head_Source_Key{head = overlay, animation = draw.animation, bob = draw.frame}]
			if found { overlay, bob = known[0], known[1] }
		}
		library = sprites.overlay_libraries[head ? 0 : 1][overlay]
	}
	if library <= 0 { return nil, false }
	index, cached := view.texture_index[Map_Texture_Key{element = CREATURE_TEXTURE_BASE + library - 1, frame = bob}]
	if !cached || index < 0 || index >= len(view.textures) { return nil, false }
	return &view.textures[index], true
}

// creature_palette is the palette a draw's frames are coloured with: the
// person's own table, with the carry rows of his animation, or the remap his
// type names. False when the remap does not resolve; such a draw is not drawn.
creature_palette :: proc(view: ^Map_View, assets: ^Render_Assets, draw_index: int) -> (Sprite_Palette, bool) {
	draw := &view.mission_creature_draws[draw_index]
	palettes := &view.creature_sprites.palettes
	creature_palettes_ready(palettes, assets)
	if draw.has_colors && draw.colors >= 0 && draw.colors < len(view.person_colors) {
		number, known := palettes.people[draw.colors]
		if !known {
			entries: [256]rl.Color
			for rgb, i in view.person_colors[draw.colors] { entries[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255} }
			number = creature_palette_add(palettes, false, &entries)
			palettes.people[draw.colors] = number
		}
		if number < 0 { return {}, false }
		return Sprite_Palette{palette = number, carry = creature_carry_palette(view, assets, draw.animation)}, true
	}
	number, known := palettes.remaps[draw.remap]
	if !known {
		entries: [256]rl.Color
		number = -1
		resolved := true
		for v in 0 ..< 256 {
			rgb, found := resolve_sprite_rgb(&assets.remaps, &assets.identity_palette, draw.remap, u8(v))
			if !found { resolved = false; break }
			entries[v] = rl.Color{rgb.r, rgb.g, rgb.b, 255}
		}
		if resolved {
			number = creature_palette_add(palettes, false, &entries)
		} else {
			view.unresolved_frames += 1
		}
		palettes.remaps[strings.clone(draw.remap)] = number
	}
	return Sprite_Palette{palette = number}, number >= 0
}

// creature_carry_palette is the carry palette of an animation: rows 14 and 15
// painted with the goods its CarryGoodRemapTables name, as
// apply_person_carry_rows paints them, and transparent elsewhere, so the
// person's own entries show through. 0 for an animation that paints nothing.
@(private = "file")
creature_carry_palette :: proc(view: ^Map_View, assets: ^Render_Assets, animation: int) -> int {
	if animation < 0 || animation >= len(view.animations.animations) { return 0 }
	sprites := &view.creature_sprites
	if len(sprites.animation_carry) < len(view.animations.animations) { resize(&sprites.animation_carry, len(view.animations.animations)) }
	if known := sprites.animation_carry[animation]; known > 0 { return known - 1 }
	tables := view.animations.animations[animation].carry_good_remap_tables[:]
	number := 0
	if len(tables) > 0 {
		key := strings.join(tables, "\x1f", context.temp_allocator)
		if stored, found := sprites.palettes.carries[key]; found {
			number = stored
		} else {
			entries: [256]rl.Color
			painted := false
			rows := PERSON_CARRY_ROWS
			for name, i in tables {
				if i >= len(rows) { break }
				row, found_row := remap16_row(&assets.remaps, name)
				if !found_row { continue }
				for rgb, j in row { entries[rows[i] * 16 + j] = rl.Color{rgb.r, rgb.g, rgb.b, 255} }
				painted = true
			}
			if painted { number = creature_palette_add(&sprites.palettes, true, &entries) }
			sprites.palettes.carries[strings.clone(key)] = number
		}
	}
	sprites.animation_carry[animation] = number + 1
	return number
}

// creature_palettes_ready makes the palette texture on first use, with the
// system palette as palette 0.
@(private = "file")
creature_palettes_ready :: proc(palettes: ^Creature_Palettes, assets: ^Render_Assets) {
	if palettes.texture.id != 0 { return }
	palettes.rows = CREATURE_CARRY_PALETTES / INDEXED_PALETTES_PER_ROW + 1
	resize(&palettes.pixels, palettes.rows * CREATURE_PALETTE_WIDTH)
	for rgb, i in assets.identity_palette { palettes.pixels[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255} }
	palettes.next_carry = 1
	palettes.next = CREATURE_CARRY_PALETTES
	creature_palettes_upload(palettes)
}

@(private = "file")
creature_palettes_upload :: proc(palettes: ^Creature_Palettes) {
	// Queued quads sample the palette when the batch is drawn: draw them before
	// the texture they read is replaced.
	if palettes.texture.id != 0 {
		rlgl.DrawRenderBatchActive()
		indexed_palette_bind(0)
		unload_texture(&palettes.texture)
	}
	palettes.texture = upload_rgba(CREATURE_PALETTE_WIDTH, palettes.rows, palettes.pixels[:])
	rl.SetTextureFilter(palettes.texture, .POINT)
	indexed_palette_bind(palettes.texture.id)
}

// creature_palette_add stores a palette and returns its number: -1 (0 for a
// carry palette, which then paints nothing) when the numbers run out.
@(private = "file")
creature_palette_add :: proc(palettes: ^Creature_Palettes, carry: bool, entries: ^[256]rl.Color) -> int {
	number: int
	if carry {
		if palettes.next_carry >= CREATURE_CARRY_PALETTES {
			fmt.eprintln("PEOPLE: more than 255 carry palettes; later carry animations show the person's own rows 14 and 15")
			return 0
		}
		number = palettes.next_carry
		palettes.next_carry += 1
	} else {
		if palettes.next >= CREATURE_PALETTE_LIMIT { return -1 }
		number = palettes.next
		palettes.next += 1
	}
	row := number / INDEXED_PALETTES_PER_ROW
	grown := row >= palettes.rows
	if grown {
		rows := palettes.rows
		for row >= rows { rows *= 2 }
		palettes.rows = min(rows, CREATURE_PALETTE_LIMIT / INDEXED_PALETTES_PER_ROW)
		resize(&palettes.pixels, palettes.rows * CREATURE_PALETTE_WIDTH)
	}
	column := (number % INDEXED_PALETTES_PER_ROW) * 256
	at := row * CREATURE_PALETTE_WIDTH + column
	copy(palettes.pixels[at:at + 256], entries[:])
	if grown {
		creature_palettes_upload(palettes)
	} else {
		rl.UpdateTextureRec(palettes.texture, rl.Rectangle{f32(column), f32(row), 256, 1}, &palettes.pixels[at])
	}
	return number
}
