package cultures

import "core:math"

// Faction colours: an engine design, not the original's. The original has ten
// player colour tables (sign_player00-09, people's player00a-09b), several of
// them hard to tell apart (yellow and olive) and one white. The engine instead
// gives factions sixteen distinct colours, none of them white: white belongs to
// creatures of no faction, which keep the original's white sign table.
//
// A mission's `PlayerColor <player> <colour>` picks the colour (0-15); a player
// without one plays in his own number (mission_player_colors).
//
// Each colour is one base RGB, expanded into the three 16-entry rows of a
// colour table that carry the player colour (see
// docs/research/rendering/sign_colours.md): the shield ramp (sign entries
// 16-31, also the selection heart) and the people's two clothing ramps
// (player<n>a and player<n>b, sign entries 224-239 and 240-255).

FACTION_COLOUR_COUNT :: 16
// The colour of a creature of no faction: the original's white table.
NO_FACTION_COLOUR :: -1
NO_FACTION_SIGN_TABLE :: "sign_player06"
// The table whose other entries (post, plank, rings) every faction shares.
FACTION_SIGN_BASE_TABLE :: "sign_player00"

FACTION_COLOURS := [FACTION_COLOUR_COUNT]Rgb{
	{40, 90, 225},   //  0 blue
	{210, 30, 30},   //  1 red
	{240, 205, 40},  //  2 yellow
	{40, 195, 210},  //  3 cyan
	{40, 160, 50},   //  4 green
	{135, 50, 200},  //  5 violet
	{240, 105, 185}, //  6 pink
	{240, 125, 25},  //  7 orange
	{135, 80, 40},   //  8 brown
	{35, 45, 120},   //  9 navy
	{160, 230, 40},  // 10 lime
	{15, 120, 110},  // 11 teal
	{200, 30, 140},  // 12 magenta
	{115, 20, 40},   // 13 maroon
	{125, 185, 245}, // 14 sky
	{100, 225, 160}, // 15 mint
}

FACTION_COLOUR_NAMES := [FACTION_COLOUR_COUNT]string{
	"blue", "red", "yellow", "cyan", "green", "violet", "pink", "orange",
	"brown", "navy", "lime", "teal", "magenta", "maroon", "sky", "mint",
}

// faction_colour_index clamps a colour to the sixteen; anything else is 0.
faction_colour_index :: proc(colour: int) -> int {
	return colour >= 0 && colour < FACTION_COLOUR_COUNT ? colour : 0
}

// faction_ramp runs from near black to the base colour at entry 11, then
// towards white, like the original's player00a ramp.
faction_ramp :: proc(colour: int) -> (ramp: [16]Rgb) {
	base := FACTION_COLOURS[faction_colour_index(colour)]
	for i in 0 ..< 16 {
		ramp[i] = faction_ramp_at(base, f32(i))
	}
	return
}

// faction_ramp_soft is the second clothing ramp: the same colour over a
// narrower, darker range, like the original's player00b (entries 2-10 of the
// first ramp spread over 16).
faction_ramp_soft :: proc(colour: int) -> (ramp: [16]Rgb) {
	base := FACTION_COLOURS[faction_colour_index(colour)]
	for i in 0 ..< 16 {
		ramp[i] = faction_ramp_at(base, 2 + f32(i) * 8 / 15)
	}
	return
}

@(private = "file")
faction_ramp_at :: proc(base: Rgb, position: f32) -> Rgb {
	channel :: proc(value: u8, position: f32) -> u8 {
		v := f32(value)
		result: f32
		if position <= 11 {
			result = v * (0.08 + 0.92 * position / 11)
		} else {
			result = v + (255 - v) * 0.6 * (position - 11) / 4
		}
		return u8(clamp(result + 0.5, 0, 255))
	}
	return Rgb{channel(base.r, position), channel(base.g, position), channel(base.b, position)}
}

// faction_rows are the two clothing ramps a faction's people wear.
faction_rows :: proc(colour: int) -> [2][16]Rgb {
	return {faction_ramp(colour), faction_ramp_soft(colour)}
}

// Ring colours. The rings on the family banners (and the knob atop each sign
// post) are sign entries 64-79, a gold ramp in every original table but
// sign_player07, whose orange shield ramp gets green rings instead [D]. The
// engine generalises that: each faction takes whichever of four ring ramps
// stands out most from its cloth (engine design).
FACTION_RING_ENTRY :: 64
// The table the original's green rings come from.
FACTION_GREEN_RING_TABLE :: "sign_player07"

Ring_Colour :: enum {
	Gold,   // sign_player00 entries 64-79
	Green,  // sign_player07 entries 64-79
	Silver, // engine ramp
	Blue,   // engine ramp
}

RING_SILVER_BASE :: Rgb{215, 220, 235}
RING_BLUE_BASE :: Rgb{50, 110, 255}

// faction_ring_ramp is one of the ring ramps, entries 64-79 of a sign table.
faction_ring_ramp :: proc(remaps: ^Cdf_Remaps, ring: Ring_Colour) -> (ramp: [16]Rgb, ok: bool) {
	// Every ring ramp is lifted: entry i takes the source ramp at 4 + 11i/15,
	// so the dark entries the rings mostly use stay readable on the equally
	// dark cloth.
	switch ring {
	case .Gold, .Green:
		words := remap_table_rgb(remaps, ring == .Gold ? FACTION_SIGN_BASE_TABLE : FACTION_GREEN_RING_TABLE) or_return
		for i in 0 ..< 16 {
			position := 4 + f32(i) * 11 / 15
			low := int(position)
			high := min(low + 1, 15)
			ramp[i] = rgb_lerp(words[FACTION_RING_ENTRY + low], words[FACTION_RING_ENTRY + high], position - f32(low))
		}
	case .Silver, .Blue:
		base := ring == .Silver ? RING_SILVER_BASE : RING_BLUE_BASE
		for i in 0 ..< 16 { ramp[i] = faction_ramp_at(base, 4 + f32(i) * 11 / 15) }
	}
	return ramp, true
}

@(private = "file")
rgb_lerp :: proc(a, b: Rgb, t: f32) -> Rgb {
	mix :: proc(x, y: u8, t: f32) -> u8 { return u8(clamp(f32(x) + (f32(y) - f32(x)) * t + 0.5, 0, 255)) }
	return Rgb{mix(a.r, b.r, t), mix(a.g, b.g, t), mix(a.b, b.b, t)}
}

// colour_distance is the "redmean" weighted RGB distance, a cheap stand-in
// for perceived difference.
colour_distance :: proc(a, b: Rgb) -> f32 {
	r := (f32(a.r) + f32(b.r)) / 2
	dr, dg, db := f32(a.r) - f32(b.r), f32(a.g) - f32(b.g), f32(a.b) - f32(b.b)
	return math.sqrt((2 + r / 256) * dr * dr + 4 * dg * dg + (2 + (255 - r) / 256) * db * db)
}

// ring_contrast is how well a ring ramp stands out from a shield ramp: the
// smallest distance between the two at the entries banner rings and cloth use
// most (1-6 of each row, measured over the banner art, sign_colours.md).
ring_contrast :: proc(ring, cloth: [16]Rgb) -> f32 {
	worst := f32(1e9)
	for k in 1 ..= 6 { worst = min(worst, colour_distance(ring[k], cloth[k])) }
	return worst
}

// faction_ring_colour picks the ring ramp with the most contrast to the
// faction's cloth; ties keep the earlier, so gold, the original's, wins when
// it does as well as any.
faction_ring_colour :: proc(remaps: ^Cdf_Remaps, colour: int) -> Ring_Colour {
	cloth := faction_ramp(colour)
	if colour == NO_FACTION_COLOUR {
		words, ok := remap_table_rgb(remaps, NO_FACTION_SIGN_TABLE)
		if ok { copy(cloth[:], words[16:32]) }
	}
	best, best_score := Ring_Colour.Gold, f32(-1)
	for ring in Ring_Colour {
		ramp, ok := faction_ring_ramp(remaps, ring)
		if !ok { continue }
		score := ring_contrast(ramp, cloth)
		if score > best_score + 0.001 { best, best_score = ring, score }
	}
	return best
}

// faction_sign_colours is the sign table of a faction colour as RGB: the
// original sign_player00's palette words with the three player rows replaced
// and the rings in the faction's ring colour. NO_FACTION_COLOUR gives the
// original white table with only its rings chosen the same way.
faction_sign_colours :: proc(remaps: ^Cdf_Remaps, colour: int) -> (colors: [256]Rgb, ok: bool) {
	if colour == NO_FACTION_COLOUR {
		colors = remap_table_rgb(remaps, NO_FACTION_SIGN_TABLE) or_return
	} else {
		colors = remap_table_rgb(remaps, FACTION_SIGN_BASE_TABLE) or_return
		ramp, soft := faction_ramp(colour), faction_ramp_soft(colour)
		copy(colors[16:32], ramp[:])
		copy(colors[224:240], ramp[:])
		copy(colors[240:256], soft[:])
	}
	rings := faction_ring_ramp(remaps, faction_ring_colour(remaps, colour)) or_return
	copy(colors[FACTION_RING_ENTRY:FACTION_RING_ENTRY + 16], rings[:])
	return colors, true
}
