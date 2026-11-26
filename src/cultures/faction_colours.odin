package cultures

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

// faction_sign_colours is the sign table of a faction colour as RGB: the
// original sign_player00's palette words with the three player rows replaced.
// NO_FACTION_COLOUR gives the original white table unchanged.
faction_sign_colours :: proc(remaps: ^Cdf_Remaps, colour: int) -> (colors: [256]Rgb, ok: bool) {
	if colour == NO_FACTION_COLOUR { return remap_table_rgb(remaps, NO_FACTION_SIGN_TABLE) }
	colors, ok = remap_table_rgb(remaps, FACTION_SIGN_BASE_TABLE)
	if !ok { return }
	ramp, soft := faction_ramp(colour), faction_ramp_soft(colour)
	copy(colors[16:32], ramp[:])
	copy(colors[224:240], ramp[:])
	copy(colors[240:256], soft[:])
	return
}
