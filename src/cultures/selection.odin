package cultures

import "core:fmt"
import rl "vendor:raylib"

// The original marks a selected creature with one sprite above its head, the
// heart of the settler window, and draws its body in a pulsing light; it has no
// ground marker (Cultures.exe creature draw 0x413582).
SELECTION_HEART_SPRITE :: 256 // vg_gui_icons.bmd 256..266, full..empty (0x413b05)
SELECTION_HEART_RISE :: 46    // world px above the creature's draw point (0x413ae7)
// ShadingFactor (type +0x1be, keyword 'sfac', default 0x80 at 0x4024ca): every
// creature in z_creature_descriptions.cif that names one gives 128.
SELECTION_SHADING_FACTOR :: 128
// A selected house takes the pulse as its level, with no ShadingFactor blend
// (0x418bc4-0x418bd8): factor 256 leaves the pulse unchanged.
SELECTION_HOUSE_SHADING :: 256

GOURAUD_PATH :: "data_v/ve_graphics/gouraud/gouraud.dat"

// Gouraud_Header is the head of gouraud.dat (loaded at 0x4035a0): the neutral
// light level N, 2N+1 levels in all, and the two floats of the level brightness
// curve. The 8-bit shade tables that follow are not needed here.
Gouraud_Header :: struct {
	neutral: int,
	lo, hi:  f64,
}

// The installation's values, used when gouraud.dat is absent or malformed.
GOURAUD_DEFAULT :: Gouraud_Header{neutral = 64, lo = 0.05, hi = 0.6}

// Selection_Heart is the selected creature's heart, prepared once per frame so
// every world draw (the main view and the settler's live view) draws it inside
// that creature's own draw, depth-sorted with the world. It also names the
// selected house, which gets no marker, only the pulse (0x418bc4).
Selection_Heart :: struct {
	active:   bool,
	creature: int,            // index into mission_creature_draws
	entry:    Ingame_Texture, // copy of the cached entry; Ingame_Gui owns the texture
	// Clock of the selected body's light pulse, in ms.
	time_ms:  int,
	// The selected house, an index into mission_houses, valid while house_active.
	house_active: bool,
	house:        int,
}

// selection_after_click is what a plain left-click leaves selected: the
// selection holds a creature or a house, never both, and a click replaces it
// with the object under the pointer or clears it on empty ground (0x4330a8,
// 0x4333c1). A creature under the pointer wins over a house there: it is drawn
// on top and is the smaller target. -1 means none.
selection_after_click :: proc(creature_hit, house_hit: int) -> (creature, house: int) {
	if creature_hit >= 0 { return creature_hit, -1 }
	return -1, max(house_hit, -1)
}

// parse_gouraud_header reads gouraud.dat's u16 N and its two f32 (0x4035a0) and
// checks the file holds exactly the (2N+1) x 256 bytes of shade tables after them.
parse_gouraud_header :: proc(data: []u8) -> (header: Gouraud_Header, ok: bool) {
	if len(data) < 10 { return GOURAUD_DEFAULT, false }
	neutral := int(read_u16(data, 0))
	if neutral <= 0 || len(data) != 10 + (2 * neutral + 1) * 256 { return GOURAUD_DEFAULT, false }
	lo := transmute(f32)read_u32(data, 2)
	hi := transmute(f32)read_u32(data, 6)
	return Gouraud_Header{neutral = neutral, lo = f64(lo), hi = f64(hi)}, true
}

load_gouraud_header :: proc(assets: ^Render_Assets) -> (Gouraud_Header, bool) {
	bytes, found := render_asset_bytes(assets, GOURAUD_PATH)
	if !found { return GOURAUD_DEFAULT, false }
	return parse_gouraud_header(bytes)
}

// selection_heart_sprite is the heart frame for a life of 0..200: full at 200,
// one frame emptier per 20 lost (0x413aeb-0x413b05, integer division).
selection_heart_sprite :: proc(hp: int) -> int {
	return SELECTION_HEART_SPRITE + (100 - clamp(hp, 0, 200) * 100 / 200) / 10
}

// selection_pulse_triangle is the pulse's triangle wave 0..255..0 over 819.2
// time units (0x4013d2); the unit is taken to be ms.
selection_pulse_triangle :: proc(t_ms: int) -> int {
	v := (t_ms * 10) >> 4
	return v & 0x100 != 0 ? 255 - (v & 255) : v & 255
}

// selection_body_level is the selected body's light level: the global pulse
// (0x401424-0x40143b) replaces the creature's level, then ShadingFactor pulls it
// toward the neutral level (0x41379c-0x4137b0). The shift is arithmetic.
selection_body_level :: proc(t_ms: int, neutral := 64, shading_factor := SELECTION_SHADING_FACTOR) -> int {
	levels := 2 * neutral + 1
	pulse := ((levels * 6 >> 3) * selection_pulse_triangle(t_ms) >> 8) + (levels >> 3)
	return neutral + ((pulse - neutral) * shading_factor >> 8)
}

// gouraud_level_scale is the colour multiplier x128 of light level k in the
// high-colour person path: the curve of 0x4037e9, truncated (0x403854).
gouraud_level_scale :: proc(k, neutral: int, lo, hi: f64) -> int {
	x := 2 * f64(k) / f64(2 * neutral + 1) - 1
	y := x < -0.5 ? 0.5 * x - 0.5 : (x <= 0.5 ? 1.5 * x : 0.5 * (x + 1))
	b := max(0, y * hi + lo + 1)
	return int(b * 128)
}

// selection_brightness is a selected object's colour at pulse time t_ms,
// relative to an unselected one at the neutral level. A view that never read
// gouraud.dat uses the installation's values.
selection_brightness :: proc(t_ms: int, gouraud: Gouraud_Header, shading_factor: int) -> f32 {
	g := gouraud
	if g.neutral <= 0 { g = GOURAUD_DEFAULT }
	level := selection_body_level(t_ms, g.neutral, shading_factor)
	neutral := gouraud_level_scale(g.neutral, g.neutral, g.lo, g.hi)
	if neutral <= 0 { return 1 }
	return f32(gouraud_level_scale(level, g.neutral, g.lo, g.hi)) / f32(neutral)
}

// selection_body_brightness is the selected body's colour relative to an
// unselected one at the neutral level: about 0.68 to 1.31 over 819 ms.
selection_body_brightness :: proc(view: ^Map_View) -> f32 {
	return selection_brightness(view.selection_heart.time_ms, view.gouraud, SELECTION_SHADING_FACTOR)
}

// selection_house_brightness is the selected house's colour: the raw pulse,
// levels 16..111, about 0.50 to 1.50 of the neutral level over 819 ms.
selection_house_brightness :: proc(view: ^Map_View) -> f32 {
	return selection_brightness(view.selection_heart.time_ms, view.gouraud, SELECTION_HOUSE_SHADING)
}

// prepare_selection_heart fills the selected creature's heart, the selected
// house and the pulse clock for this frame. It runs before the world is drawn;
// with no creature selected, or without the in-game GUI art, no heart is drawn.
prepare_selection_heart :: proc(viewer: ^Viewer, time: f64) {
	view := &viewer.map_view
	heart := &view.selection_heart
	heart.active = false
	heart.time_ms = int(time * 1000)
	// A house needs no art: only its light pulses.
	heart.house_active = viewer.selected_house >= 0 && viewer.selected_house < len(view.mission_houses)
	heart.house = heart.house_active ? viewer.selected_house : -1
	index := viewer.selected_creature
	if index < 0 || index >= len(view.mission_creature_draws) { return }
	source := view.mission_creature_draws[index].source
	if source < 0 || source >= len(view.mission.creatures) { return }
	if !ensure_ingame_gui(&viewer.jobs.gui, &viewer.assets) { return }
	// The remap is the owner's colour slot, not his number (0x42a3a5, 0x42b74f);
	// a critter's heart takes a colour no faction plays in.
	colour := heart_colour(view.player_colors, view.mission.creatures[source].player)
	// His life (viewer_combat.odin), as in the settler window. Deliberately
	// unlike the original, which draws the heart through the 8-bit remap
	// (0x413ac4): the heart takes the faction colour, like his house sign
	// (faction_colours.odin, docs/research/rendering/sign_colours.md).
	entry, ok := ingame_faction_sprite(&viewer.jobs.gui, &viewer.assets, selection_heart_sprite(viewer_creature_heart_life(viewer, index)), colour)
	if !ok { return }
	heart.active = true
	heart.creature = index
	heart.entry = entry^
}

// draw_lit_sprite draws a sprite at a brightness relative to neutral: one of a
// creature's layers (body, head or cap; the original passes all three the same
// level, 0x41394b, 0x413976, 0x4139ab) or a house's body. raylib tints stop at
// 1, so a brighter sprite is drawn again additively with the excess:
// src * 1 + src * (m - 1) = src * m.
draw_lit_sprite :: proc(view: ^Map_View, entry: ^Map_Texture, position: rl.Vector2, zoom: f32, brightness: f32, palette := Sprite_Palette{}) {
	if brightness == 1 {
		draw_sprite_entry(view, entry, position, zoom, rl.WHITE, palette)
		return
	}
	base := min(brightness, 1)
	draw_sprite_entry(view, entry, position, zoom, rl.ColorFromNormalized(rl.Vector4{base, base, base, 1}), palette)
	if brightness > 1 {
		extra := min(brightness - 1, 1)
		rl.BeginBlendMode(.ADDITIVE)
		draw_sprite_entry(view, entry, position, zoom, rl.ColorFromNormalized(rl.Vector4{extra, extra, extra, 1}), palette)
		rl.EndBlendMode()
	}
}

// draw_selection_heart draws the heart 46 world px above the creature's draw
// point, scaled like the world; it takes no light, tint or walk bob (0x413aa5).
draw_selection_heart :: proc(view: ^Map_View, position: rl.Vector2, zoom: f32) {
	h := &view.selection_heart.entry
	if h.texture.id == 0 { return }
	view.sprite_draws += 1
	if view.last_sprite_texture != h.texture.id {
		view.sprite_texture_switches += 1
		view.last_sprite_texture = h.texture.id
	}
	p := rl.Vector2{position.x + f32(h.hotspot_x) * zoom, position.y + f32(h.hotspot_y - SELECTION_HEART_RISE) * zoom}
	rl.DrawTextureEx(h.texture, p, 0, zoom, rl.WHITE)
}
