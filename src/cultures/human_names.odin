package cultures

// Settler names (research: docs/research/interface/settler_names.md).
//
// Every human gets a name when its record is created, scripted settlers and
// births alike (0x416851): one random number picks an entry of the list for
// the owner's tribe and the creature's sex, drawn right after the six
// characteristic points. The lists come from humannames.cif: repeated
// `[NameGroup]` sections, each with `Mode <tribe> <sex>` (sex 1 = male) and
// `Name "<text>"` lines. Repeats count as separate entries and nothing avoids
// a name already in use. A name is at most 35 characters. SetCreatureName
// overwrites it later; a child keeps it when he grows up.

HUMAN_NAMES_PATH :: "data_v/vg_logic/humans/humannames.cif"
HUMAN_NAME_TRIBES :: 5
HUMAN_NAME_MAX :: 35
// The original has six player slots (0x42a3d9).
HUMAN_NAME_PLAYERS :: 6
// The strings of the original for an owner or sex without a list.
HUMAN_NAME_NONE :: "#<NO NAME>"
HUMAN_NAME_NO_SEX :: "(?)"

// lists[tribe][sex]: sex 0 female, 1 male. The strings slice the cif's text.
Human_Names :: struct {
	cif:   Cif,
	lists: [HUMAN_NAME_TRIBES][2][dynamic]string,
}

parse_human_names :: proc(data: []u8, allocator := context.allocator) -> (Human_Names, Cif_Error) {
	cif, error := parse_cif(data, allocator)
	if error != .None { return Human_Names{}, error }
	names := human_names_from_lines(cif.lines[:], allocator)
	names.cif = cif
	return names, .None
}

// human_names_from_lines reads the groups; the strings borrow from the lines.
human_names_from_lines :: proc(lines: []Cif_Line, allocator := context.allocator) -> Human_Names {
	names: Human_Names
	in_group := false
	tribe, sex := -1, 0
	for line in lines {
		if line.kind == 1 {
			in_group = entry_name_equal(line.text, "NameGroup")
			tribe = -1
			continue
		}
		if !in_group || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count == 0 { continue }
		switch {
		case entry_name_equal(tokens[0], "Mode"):
			mode_tribe, tribe_ok := mission_int(count > 1 ? tokens[1] : "")
			mode_sex, sex_ok := mission_int(count > 2 ? tokens[2] : "")
			if !tribe_ok || !sex_ok || mode_tribe < 0 || mode_tribe >= HUMAN_NAME_TRIBES { tribe = -1; continue }
			tribe, sex = mode_tribe, mode_sex != 0 ? 1 : 0
		case entry_name_equal(tokens[0], "Name"):
			if tribe < 0 || count < 2 { continue }
			list := &names.lists[tribe][sex]
			if list^ == nil { list^ = make([dynamic]string, allocator) }
			append(list, tokens[1])
		}
	}
	return names
}

destroy_human_names :: proc(names: ^Human_Names) {
	for &tribe in names.lists {
		for &list in tribe { delete(list) }
	}
	destroy_cif(&names.cif)
	names^ = Human_Names{}
}

// human_names_pick is 0x40872b: the entry at `rand % count` of the tribe's
// list for the sex, which costs one draw from `seed`. It returns "" with no
// draw when there is no such list.
human_names_pick :: proc(names: ^Human_Names, tribe: int, male: bool, seed: ^u32) -> string {
	if names == nil || tribe < 0 || tribe >= HUMAN_NAME_TRIBES { return "" }
	list := names.lists[tribe][male ? 1 : 0]
	if len(list) == 0 { return "" }
	return list[int(needs_random(seed) % u32(len(list)))]
}

// human_name_roll is 0x416851: the name of a new human owned by `player`, whose
// tribe is `tribe`, of the MasterType `flags`. A type with neither sex bit is
// "(?)"; an owner outside players 0..5 or a missing list is "#<NO NAME>".
human_name_roll :: proc(names: ^Human_Names, player, tribe, flags: int, seed: ^u32) -> string {
	male := flags & MASTER_TYPE_MALE != 0
	if !male && flags & MASTER_TYPE_FEMALE == 0 { return HUMAN_NAME_NO_SEX }
	if player < 0 || player >= HUMAN_NAME_PLAYERS { return HUMAN_NAME_NONE }
	name := human_names_pick(names, tribe, male, seed)
	return name == "" ? HUMAN_NAME_NONE : name
}

// human_name_text cuts a name to what the person record holds (the strncpy
// of 35 characters).
human_name_text :: proc(text: string) -> string {
	return len(text) > HUMAN_NAME_MAX ? text[:HUMAN_NAME_MAX] : text
}
