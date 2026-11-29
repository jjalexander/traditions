package cultures

import "core:math"
import "core:strings"
import rl "vendor:raylib"

// Arrows in flight (SPEC 4.1; docs/research/combat/animation.md 7.1): a
// projectile is drawn each frame between the shooter's cell and the aimed cell,
// lifted along the original's parabola, as one of the 32 facings of the
// particles library: bobs 56..87 for an arrow, picked by
// int(angle x 0.159155 x 32 + 47.5) mod 32. An Eskimo shooter's projectile is
// a radius-2 circle (a snowball) instead.

// The particles library is the one the particle_stars animation names
// (z_animation_descriptions.cif: particles_packed).
ARROW_PARTICLE_ANIMATION :: "particle_stars"
ARROW_FIRST_BOB :: 56
ARROW_FACINGS :: 32
// The launch height above the ground, in map pixels: z0 = (-H - 24) / scale.
ARROW_LAUNCH_LIFT :: 24
// [A] Map pixels per unit of the arc height (0.15 d + 0.3 for an arrow): the
// unit the original's z takes on screen is not traced (docs/TO_MEASURE.md).
ARROW_ARC_PIXELS :: 8.0
ARROW_SNOWBALL_RADIUS :: 2
// The arrow textures' cache keys (Map_Texture_Key.element).
ARROW_TEXTURE_BASE :: 3 << 20
// The Eskimo tribe (TribeId 3): its projectiles are snowballs.
ARROW_SNOWBALL_TRIBE :: 3

// arrow_bob is the facing bob for a screen direction (0x431533..0x43156e).
arrow_bob :: proc(dx, dy: f32) -> int {
	angle := math.atan2(dy, dx)
	return ARROW_FIRST_BOB + int(f64(angle) * 0.159155 * ARROW_FACINGS + 47.5) % ARROW_FACINGS
}

// arrow_arc is the parabola's lift at t in 0..1 for a flight of d cells, in
// arc units: ((2t - 1)^2 - 1) x (0.15 d + 0.3), negative upward.
arrow_arc :: proc(t: f32, d: int) -> f32 {
	u := 2 * t - 1
	return (u * u - 1) * (0.15 * f32(d) + 0.3)
}

@(private = "file")
arrow_library :: proc(view: ^Map_View, assets: ^Render_Assets) -> (int, bool) {
	for &animation in view.animations.animations {
		if !strings.equal_fold(animation.name, ARROW_PARTICLE_ANIMATION) { continue }
		library, found, decode_error := map_find_animation_library(view, assets, animation.bob_library)
		return library, found && decode_error == .None
	}
	return -1, false
}

// arrow_texture is one particles bob as a cached map texture.
@(private = "file")
arrow_texture :: proc(view: ^Map_View, assets: ^Render_Assets, bob: int) -> (int, bool) {
	key := Map_Texture_Key{element = ARROW_TEXTURE_BASE, frame = bob}
	if cached, found := view.texture_index[key]; found {
		return cached, view.textures[cached].texture.id != 0
	}
	absent :: proc(view: ^Map_View, key: Map_Texture_Key) -> (int, bool) {
		append(&view.textures, Map_Texture{element = key.element, frame = key.frame})
		view.texture_index[key] = len(view.textures) - 1
		return len(view.textures) - 1, false
	}
	library, found := arrow_library(view, assets)
	if !found { return absent(view, key) }
	sprite, sprite_ok := bmd_bob(&assets.animation_libraries[library].library, bob)
	if !sprite_ok || sprite.width <= 0 || sprite.height <= 0 { return absent(view, key) }
	pixels, pixels_ok := sprite_rgba(sprite, &assets.remaps, &assets.identity_palette, "", false, context.temp_allocator)
	if !pixels_ok { return absent(view, key) }
	defer delete(pixels, context.temp_allocator)
	entry := Map_Texture{
		element = key.element, frame = key.frame,
		hotspot = Terrain_Point{int(sprite.hotspot_x), int(sprite.hotspot_y)},
		width = sprite.width, height = sprite.height,
	}
	if view.sprite_pages_sealed {
		entry.texture = upload_rgba(sprite.width, sprite.height, pixels)
	} else {
		page, rect, packed := map_sprite_pack(view, sprite.width, sprite.height, pixels)
		entry.texture = view.sprite_pages[page].texture
		entry.packed, entry.page, entry.rect = packed, page, rect
	}
	append(&view.textures, entry)
	view.texture_index[key] = len(view.textures) - 1
	return len(view.textures) - 1, entry.texture.id != 0
}

// arrow_art_available: the particles library holds the 32 arrow bobs.
arrow_art_available :: proc(view: ^Map_View, assets: ^Render_Assets) -> bool {
	for bob in ARROW_FIRST_BOB ..< ARROW_FIRST_BOB + ARROW_FACINGS {
		if _, ok := arrow_texture(view, assets, bob); !ok { return false }
	}
	return true
}

// arrow_point is the projectile's screen point at t of its flight.
arrow_point :: proc(view: ^Map_View, camera: ^Map_Camera, arrow: ^Combat_Arrow, t: f32) -> rl.Vector2 {
	from := map_screen_point(map_cell_world(view, arrow.from_x, arrow.from_y), camera)
	to := map_screen_point(map_cell_world(view, arrow.x, arrow.y), camera)
	d := cell_steps(arrow.from_x, arrow.from_y, arrow.x, arrow.y)
	p := from + (to - from) * t
	lift := -f32(ARROW_LAUNCH_LIFT) * (1 - t) + arrow_arc(t, d) * ARROW_ARC_PIXELS
	p.y += lift * camera.zoom
	return p
}

// draw_arrows draws every projectile of the session's combat in flight.
draw_arrows :: proc(viewer: ^Viewer, camera: ^Map_Camera) {
	combat := &viewer.jobs.combat
	if !combat.active { return }
	view := &viewer.map_view
	session := &viewer.jobs.session
	for &arrow in combat.state.arrows {
		if arrow.flight <= 0 { continue }
		t := clamp(1 - f32(arrow.timer / arrow.flight), 0, 1)
		p := arrow_point(view, camera, &arrow, t)
		snowball := false
		if arrow.attacker >= 0 && arrow.attacker < len(session.settlers) {
			player := session.settlers[arrow.attacker].player
			snowball = player >= 0 && player < len(session.tribes) && session.tribes[player].tribe == ARROW_SNOWBALL_TRIBE
		}
		if snowball {
			rl.DrawCircleLinesV(p, ARROW_SNOWBALL_RADIUS * camera.zoom, rl.WHITE)
			continue
		}
		ahead := arrow_point(view, camera, &arrow, min(t + 0.02, 1))
		behind := arrow_point(view, camera, &arrow, max(t - 0.02, 0))
		index, ok := arrow_texture(view, &viewer.assets, arrow_bob(ahead.x - behind.x, ahead.y - behind.y))
		if !ok { continue }
		draw_sprite_entry(view, &view.textures[index], p, camera.zoom, rl.WHITE)
	}
}
