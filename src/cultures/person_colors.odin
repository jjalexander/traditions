package cultures

import "core:fmt"

// Every person in the original carries a 256-colour table of their own, built
// once when they are created. Person sprites index that table directly; the
// job's creature type never colours a human (job types carry no RemapName).
//
// The table is built from the person's sex/age base type, not the job type:
//
//  1. The base type is picked by `MasterType` flags: baby (32), child (16),
//     otherwise adult; male (4) or not. A boy or baby boy must carry exactly
//     the human, male and age bits.
//  2. Start from the base type's RemapName table, as RGB: the CDF palette
//     words (B, G, R, 0), not the 8-bit remap into the system palette.
//  3. Run the base type's `RemapRandom` lines in file order, one random draw
//     per line: row `slot & 15` becomes a weighted pick of a Remap16 row or a
//     copy of another row of the table as it stands.
//  4. Run the player's colour group from `x_random_remaps.cif`
//     (`Player_<n>_Color_Man` or `_Woman`), then the tribe's
//     `ColorReplacement` group (`<name>_Male` or `_Female`), skipped for babies.
//  5. Each animation may set rows 14 and 15 to the goods it carries
//     (`CarryGoodRemapTables`); that happens when the sprite is drawn.
//
// The draws use the Park-Miller generator, x = 16807 x mod (2^31 - 1).

// The MasterType flags live in job_rules.odin. These are the age and sex
// bits: male 4, female 8, child 16, baby 32; jobs add others (64, 128).
MASTER_TYPE_PERSON_MASK :: 0x3c

PERSON_PLAYER_COLOURS :: 10
PERSON_CARRY_ROWS :: [2]int{14, 15}

X_RANDOM_REMAPS_PATH :: "data_v/ve_graphics/creatures/x_random_remaps.cif"

Remap_Random_Option :: struct {
	remap:    string, // A Remap16 name, or empty when the option copies a row.
	copy_row: int,
	weight:   int,
}

Remap_Random_Line :: struct {
	slot:         int,
	first_option: int,
	option_count: int,
}

// A run of lines in a store, in file order.
Remap_Random_List :: struct {
	first_line: int,
	line_count: int,
}

Remap_Random_Store :: struct {
	lines:   [dynamic]Remap_Random_Line,
	options: [dynamic]Remap_Random_Option,
}

destroy_remap_random_store :: proc(store: ^Remap_Random_Store) {
	delete(store.lines)
	delete(store.options)
	store^ = Remap_Random_Store{}
}

// parse_remap_random_line reads `RemapRandom <slot> <count> (<option> <weight>)*`.
// An option is a quoted Remap16 name or a row number to copy. Lines may list
// fewer pairs than their count, and the last pair may lack its weight: a
// missing option or weight weighs nothing, as in the original's reader. Pairs
// past the count are never read (one Indian line lists five behind a count of 1).
parse_remap_random_line :: proc(store: ^Remap_Random_Store, args: []string) -> (Remap_Random_Line, bool) {
	if len(args) < 2 { return {}, false }
	slot, slot_ok := definition_integer(args[0])
	count, count_ok := definition_integer(args[1])
	if !slot_ok || !count_ok || slot < 0 || count < 1 { return {}, false }
	// Options the line does not list weigh nothing and can never be picked,
	// so only the listed ones are kept: a corrupt count cannot grow the store.
	listed := min(count, (len(args) - 1) / 2)
	first := len(store.options)
	for i in 0 ..< listed {
		at := 2 + 2 * i
		option: Remap_Random_Option
		if row, is_row := definition_integer(args[at]); is_row {
			if row < 0 { resize(&store.options, first); return {}, false }
			option.copy_row = row
		} else {
			if args[at] == "" { resize(&store.options, first); return {}, false }
			option.remap = args[at]
		}
		if at + 1 < len(args) {
			weight, weight_ok := definition_integer(args[at + 1])
			if !weight_ok || weight < 0 { resize(&store.options, first); return {}, false }
			option.weight = weight
		}
		append(&store.options, option)
	}
	return Remap_Random_Line{slot = slot, first_option = first, option_count = listed}, true
}

Remap_Random_Group :: struct {
	name:  string,
	lines: Remap_Random_List,
}

// x_random_remaps.cif: named groups of RemapRandom lines (player colours,
// tribe colours, clothing and shoes).
Remap_Random_Groups :: struct {
	definition: Definition,
	store:      Remap_Random_Store,
	groups:     [dynamic]Remap_Random_Group,
}

destroy_remap_random_groups :: proc(groups: ^Remap_Random_Groups) {
	if groups == nil { return }
	delete(groups.groups)
	destroy_remap_random_store(&groups.store)
	destroy_definition(&groups.definition)
	groups^ = Remap_Random_Groups{}
}

parse_remap_random_groups :: proc(data: []u8, allocator := context.allocator) -> (Remap_Random_Groups, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Remap_Random_Groups{}, definition_error }
	result := Remap_Random_Groups{definition = definition}
	result.store.lines = make([dynamic]Remap_Random_Line, allocator)
	result.store.options = make([dynamic]Remap_Random_Option, allocator)
	result.groups = make([dynamic]Remap_Random_Group, allocator)
	success := false
	defer if !success { destroy_remap_random_groups(&result) }
	for &section in result.definition.sections {
		if !entry_name_equal(section.kind, "RemapRandom") { continue }
		group := Remap_Random_Group{lines = {first_line = len(result.store.lines)}}
		for field in section.fields {
			switch {
			case entry_name_equal(field.key, "Name"):
				if len(field.args) != 1 || field.args[0] == "" || group.name != "" { return Remap_Random_Groups{}, .Invalid_Field }
				group.name = field.args[0]
			case entry_name_equal(field.key, "RemapRandom"):
				line, ok := parse_remap_random_line(&result.store, field.args[:])
				if !ok { return Remap_Random_Groups{}, .Invalid_Field }
				append(&result.store.lines, line)
				group.lines.line_count += 1
			case:
				return Remap_Random_Groups{}, .Invalid_Field
			}
		}
		if group.name == "" { return Remap_Random_Groups{}, .Invalid_Field }
		append(&result.groups, group)
	}
	success = true
	return result, .None
}

find_remap_random_group :: proc(groups: ^Remap_Random_Groups, name: string) -> (Remap_Random_List, bool) {
	if groups == nil { return {}, false }
	for group in groups.groups {
		if entry_name_equal(group.name, name) { return group.lines, true }
	}
	return {}, false
}

// Park-Miller "minimal standard" generator. The state stays in 1 .. 2^31 - 2.
Person_Rng :: struct {
	state: u32,
}

PERSON_RNG_MODULUS :: 2147483647

person_rng_seed :: proc(seed: u64) -> Person_Rng {
	state := u32(seed % (PERSON_RNG_MODULUS - 1)) + 1
	return Person_Rng{state}
}

person_rng_next :: proc(rng: ^Person_Rng) -> u32 {
	rng.state = u32(u64(rng.state) * 16807 % PERSON_RNG_MODULUS)
	return rng.state
}

// person_base_type_name names the sex/age type whose colours a person wears.
person_base_type_name :: proc(flags: int) -> string {
	person := flags & MASTER_TYPE_PERSON_MASK
	switch {
	case flags & MASTER_TYPE_BABY != 0:
		return person == MASTER_TYPE_MALE | MASTER_TYPE_BABY ? "baby_male" : "baby_female"
	case flags & MASTER_TYPE_CHILD != 0:
		return person == MASTER_TYPE_MALE | MASTER_TYPE_CHILD ? "boy_00" : "girl_00"
	case flags & MASTER_TYPE_MALE != 0:
		return "civilian"
	}
	return "woman_01"
}

remap_word_rgb :: proc(word: u32) -> Rgb {
	return Rgb{u8(word >> 16), u8(word >> 8), u8(word)}
}

// remap_table_rgb is a named RemapTable's 256 palette words as RGB: what the
// original's 16-bit drawer colours a pixel with, instead of the table's 8-bit
// remap into the system palette.
remap_table_rgb :: proc(remaps: ^Cdf_Remaps, name: string) -> (colors: [256]Rgb, ok: bool) {
	index, found := find_base_remap(remaps, name)
	if !found { return colors, false }
	for word, i in remaps.tables[index].palette { colors[i] = remap_word_rgb(word) }
	return colors, true
}

// remap16_row is one 16-colour row of the Remap16's own base table, as RGB.
remap16_row :: proc(remaps: ^Cdf_Remaps, name: string) -> (row: [16]Rgb, ok: bool) {
	for derived in remaps.derived {
		if !entry_name_equal(derived.name, name) { continue }
		if int(derived.base_index) >= len(remaps.tables) { return row, false }
		base := &remaps.tables[derived.base_index]
		first := int(derived.selector & 15) * 16
		for i in 0 ..< 16 { row[i] = remap_word_rgb(base.palette[first + i]) }
		return row, true
	}
	return row, false
}

// apply_remap_random runs lines in order against a person's table. Each line
// draws once, even when it has a single option. It reports the Remap16 names
// it could not find in `missing`.
apply_remap_random :: proc(colors: ^[256]Rgb, remaps: ^Cdf_Remaps, store: ^Remap_Random_Store, list: Remap_Random_List, rng: ^Person_Rng) -> (missing: int) {
	for line in store.lines[list.first_line:][:list.line_count] {
		options := store.options[line.first_option:][:line.option_count]
		total := 0
		for option in options { total += option.weight }
		draw := int(person_rng_next(rng))
		if total <= 0 { continue }
		pick := draw % total
		chosen := &options[0]
		running := 0
		for &option in options {
			running += option.weight
			if running > pick { chosen = &option; break }
		}
		target := (line.slot & 15) * 16
		if chosen.remap == "" {
			source := (chosen.copy_row & 15) * 16
			copy(colors[target:target + 16], colors[source:source + 16])
			continue
		}
		row, found := remap16_row(remaps, chosen.remap)
		if !found { missing += 1; continue }
		copy(colors[target:target + 16], row[:])
	}
	return
}

// apply_person_carry_rows paints rows 14 and 15 with the goods an animation
// carries. An animation that names fewer tables leaves the other rows alone.
apply_person_carry_rows :: proc(colors: ^[256]Rgb, remaps: ^Cdf_Remaps, tables: []string) {
	rows := PERSON_CARRY_ROWS
	for name, i in tables {
		if i >= len(rows) { break }
		row, found := remap16_row(remaps, name)
		if !found { continue }
		copy(colors[rows[i] * 16:][:16], row[:])
	}
}

Person_Colors_Error :: enum {
	None,
	No_Base_Type,
	No_Base_Table,
	No_Player_Group,
	No_Tribe_Group,
	Missing_Remap16,
}

// build_person_colors builds a person's table. `colour` is the owner's player
// colour (mission_player_colors), `tribe_colors` the tribe's
// ColorReplacement name, empty for a tribe without one. The same seed always
// gives the same person: steps run in a fixed order, so adding the tribe
// group later leaves every earlier row as it was.
build_person_colors :: proc(
	colors: ^[256]Rgb,
	remaps: ^Cdf_Remaps,
	creatures: ^Creature_Set,
	groups: ^Remap_Random_Groups,
	flags, colour: int,
	tribe_colors: string,
	seed: u64,
) -> Person_Colors_Error {
	base: ^Creature_Type
	base_name := person_base_type_name(flags)
	for &creature in creatures.types {
		if entry_name_equal(creature.name, base_name) { base = &creature; break }
	}
	if base == nil { return .No_Base_Type }
	table_index, table_found := find_base_remap(remaps, base.remap_name)
	if !base.has_remap || !table_found { return .No_Base_Table }
	table := &remaps.tables[table_index]
	for word, i in table.palette { colors[i] = remap_word_rgb(word) }

	rng := person_rng_seed(seed)
	missing := apply_remap_random(colors, remaps, &creatures.remap_random, base.remap_random, &rng)

	// The group follows the owner's colour, not his player index (0x42b76f
	// formats Player_%d_Color_%s and reads colours from 10 on as 0).
	male := flags & MASTER_TYPE_MALE != 0
	player_name := fmt.tprintf("Player_%d_Color_%s", person_colour_index(colour), male ? "Man" : "Woman")
	player_lines, player_found := find_remap_random_group(groups, player_name)
	if !player_found { return .No_Player_Group }
	missing += apply_remap_random(colors, remaps, &groups.store, player_lines, &rng)

	if tribe_colors != "" && flags & MASTER_TYPE_BABY == 0 {
		tribe_name := fmt.tprintf("%s_%s", tribe_colors, male ? "Male" : "Female")
		tribe_lines, tribe_found := find_remap_random_group(groups, tribe_name)
		if !tribe_found { return .No_Tribe_Group }
		missing += apply_remap_random(colors, remaps, &groups.store, tribe_lines, &rng)
	}
	return missing > 0 ? .Missing_Remap16 : .None
}

// mission_tribe_colors names each player's tribe ColorReplacement from the
// script's StartUp `Tribe <player> <id>` commands. As in the job session, a
// command naming an unknown tribe is ignored, and players without one are
// Vikings (tribe 0).
mission_tribe_colors :: proc(mission: ^Mission_Definition, tribes: ^Tribe_Set) -> (colors: [MAX_JOB_PLAYERS]string) {
	known :: proc(tribes: ^Tribe_Set, id: int) -> (string, bool) {
		for tribe in tribes.tribes {
			if tribe.id == id { return tribe.color_replacement, true }
		}
		return "", false
	}
	viking, _ := known(tribes, 0)
	for &color in colors { color = viking }
	in_startup := false
	for line in mission.cif.lines {
		if line.kind == 1 {
			in_startup = entry_name_equal(line.text, "StartUp")
			continue
		}
		if !in_startup || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count != 3 || !entry_name_equal(tokens[0], "Tribe") { continue }
		player, player_ok := mission_int(tokens[1])
		id, id_ok := mission_int(tokens[2])
		if !player_ok || !id_ok || player < 0 || player >= MAX_JOB_PLAYERS { continue }
		if color, found := known(tribes, id); found { colors[player] = color }
	}
	return
}

// The original keeps six player slots; PlayerColor names a slot below that.
PLAYER_COLOR_SLOTS :: 6

// person_colour_index clamps a player colour as the original's readers do:
// anything outside 0-9 reads as colour 0 (blue).
person_colour_index :: proc(colour: int) -> int {
	return colour >= 0 && colour < PERSON_PLAYER_COLOURS ? colour : 0
}

// player_colour looks up a player's colour; players outside the table, such
// as the neutral owner, read as colour 0.
player_colour :: proc(colors: [MAX_JOB_PLAYERS]int, player: int) -> int {
	return player >= 0 && player < MAX_JOB_PLAYERS ? person_colour_index(colors[player]) : 0
}

// Critters belong to no player (SetCreature 255). The original reads their
// colour from its player table at 255 * 0x33 (0x413abb, 0x42a3a5), past the
// table's slots; the engine does not copy that read. Instead a critter's
// heart takes a sign colour none of the six player slots plays in, so it
// never matches a faction: white, then black, then the first free colour
// (six slots leave at least four of the ten free).
CRITTER_COLOUR_PREFERENCE :: [2]int{6, 9} // sign07 white, sign10 black

critter_colour :: proc(colors: [MAX_JOB_PLAYERS]int) -> int {
	taken: [PERSON_PLAYER_COLOURS]bool
	for player in 0 ..< PLAYER_COLOR_SLOTS { taken[player_colour(colors, player)] = true }
	for colour in CRITTER_COLOUR_PREFERENCE { if !taken[colour] { return colour } }
	for colour in 0 ..< PERSON_PLAYER_COLOURS { if !taken[colour] { return colour } }
	return CRITTER_COLOUR_PREFERENCE[0]
}

// heart_colour is the sign colour of a creature's selection heart: its
// owner's colour, or the critter colour for a creature with no player.
heart_colour :: proc(colors: [MAX_JOB_PLAYERS]int, player: int) -> int {
	return player >= 0 && player < PLAYER_COLOR_SLOTS ? player_colour(colors, player) : critter_colour(colors)
}

// mission_player_colors reads each player's colour from the script's StartUp
// `PlayerColor <player> <colour>` commands. A player without one keeps his own
// index as colour. As in the original (0x428243), the colour must be 0-9 and
// the player one of the six slots, any further token is never read, and a
// later command overwrites an earlier one; the original reads these before
// the rest of StartUp, so their place in the section does not matter. Lobby
// games ignore PlayerColor in the original (byte 0x4bcdb1); the engine has
// none.
mission_player_colors :: proc(mission: ^Mission_Definition) -> (colors: [MAX_JOB_PLAYERS]int) {
	for &color, player in colors { color = player }
	in_startup := false
	for line in mission.cif.lines {
		if line.kind == 1 {
			in_startup = entry_name_equal(line.text, "StartUp")
			continue
		}
		if !in_startup || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count < 3 || !entry_name_equal(tokens[0], "PlayerColor") { continue }
		player, player_ok := mission_int(tokens[1])
		colour, colour_ok := mission_int(tokens[2])
		if !player_ok || !colour_ok || player < 0 || player >= PLAYER_COLOR_SLOTS { continue }
		if colour < 0 || colour >= PERSON_PLAYER_COLOURS { continue }
		colors[player] = colour
	}
	return
}

// person_colors_seed gives each placed person a stable seed of their own.
person_colors_seed :: proc(source: int) -> u64 {
	return u64(source) * 2654435761 + 0x9e3779b9
}
