package cultures

import "core:strings"
import "core:unicode"
import "core:unicode/utf8"

// Goods (`data_v/ve_graphics/goods/goods.cif`). Each `Good` section names one
// good and gives it a `Type`, the number every other table uses for it: a house's
// `Stock <in|out> <type> ...` rows, the stock arrays and the carried-goods art.
// The sections are not in Type order (Cadaver, Type 27, is the sixth section),
// so goods are indexed by Type, never by section [D].
//
// `Gfx "<landscape element>" <amount>` rows name the pile drawn for a stock of up
// to that many goods (1, 2, 3, 4, then 10000 for any larger pile) [D: every good
// has the same five thresholds]. `NameText` is the good's row in
// `gg_text/ongame_goods_<language>.sal`.

GOODS_PATH :: "data_v/ve_graphics/goods/goods.cif"
GOOD_NAMES_PATH :: "data_v/gg_text/ongame_goods_eng.sal"

// The installed goods use Types 0 to 27, each once [D].
GOOD_TYPES :: 28
MAX_GOOD_PILES :: 8

// The goods lists (the HUD's goods panel, the storage window) show the goods
// in groups by what they are used for, each group in production-chain order
// (the user's design, not taken from the original):
// - Building: what construction sites take.
// - Food: what settlers eat, and what the bakery makes it from (grain, flour,
//   water; water is not drunk, only baked and brewed with).
// - Raw materials: what workshops turn into finished goods.
// - Settler goods: the household and work items a settler owns (tools, boots,
//   furniture, crockery, oil) and the temple's mushrooms that become oil.
// - Archer kit, Spearman kit, Swordsman kit: each rank-I kit a group of its
//   own (BARRACKS_ROWS): bow and tunic, spear and leather armour, sword and
//   iron armour (the user's choice).
// - Military: gold for promotions, beer for the barracks.
// Cadaver (27) is no faction's good and in no list.
Good_Group :: enum {
	Building,
	Food,
	Materials,
	Settler,
	Archer_Kit,
	Spearman_Kit,
	Swordsman_Kit,
	Military,
}

GOOD_GROUP_NAMES :: [Good_Group]string {
	.Building      = "Building",
	.Food          = "Food",
	.Materials     = "Raw materials",
	.Settler       = "Settler goods",
	.Archer_Kit    = "Archer kit",
	.Spearman_Kit  = "Spearman kit",
	.Swordsman_Kit = "Swordsman kit",
	.Military      = "Military",
}

// The listed goods by Type, in list order. Types: 0 stone, 1 wood, 2 food,
// 3 clay, 4 pelt, 5 gold ore, 6 grain, 7 flour, 8 water, 9 wool, 10 iron ore,
// 11 gold, 12 wooden tool, 13 iron tool, 14 leather armour, 15 tunic,
// 16 boots, 17 furniture, 18 crockery, 19 iron, 20 spear, 21 bow, 22 sword,
// 23 iron armour, 24 mushrooms, 25 oil, 26 beer [I: from the carry walks,
// GOOD_CARRY_WALKS, and the house stock rows].
GOOD_LIST_ORDER :: [27]int {
	1, 3, 0,                   // wood, clay, stone
	6, 7, 2, 8,                // grain, flour, food, water
	4, 9, 10, 19, 5,           // pelt, wool, iron ore, iron, gold ore
	12, 13, 16, 17, 18, 24, 25, // tools, boots, furniture, crockery, mushrooms, oil
	21, 15,                    // bow, tunic
	20, 14,                    // spear, leather armour
	22, 23,                    // sword, iron armour
	11, 26,                    // gold, beer
}

// good_group is the list group of a good Type (Building for Cadaver or a Type
// outside 0..27, which no list shows).
good_group :: proc(good: int) -> Good_Group {
	switch good {
	case 0, 1, 3:                      return .Building
	case 2, 6, 7, 8:                   return .Food
	case 4, 5, 9, 10, 19:              return .Materials
	case 12, 13, 16, 17, 18, 24, 25:   return .Settler
	case 15, 21:                       return .Archer_Kit
	case 14, 20:                       return .Spearman_Kit
	case 22, 23:                       return .Swordsman_Kit
	case 11, 26:                       return .Military
	}
	return .Building
}

Good_Pile :: struct {
	element: string,
	// The largest stock this pile is drawn for.
	up_to:   int,
}

Good_Definition :: struct {
	name:          string,
	type:          int,
	name_text:     int,
	has_name_text: bool,
	piles:         [MAX_GOOD_PILES]Good_Pile,
	pile_count:    int,
}

Good_Set :: struct {
	definition: Definition,
	goods:      [dynamic]Good_Definition,
	// Index in goods by Type, -1 for a Type no section declares.
	by_type:    [GOOD_TYPES]int,
	// The shown names (GOOD_NAMES_PATH), by NameText row; owned by the set.
	names:      Language_Table,
	has_names:  bool,
}

// good_set_take_names gives the set its shown-names table, which it then owns
// (a table it had before is freed).
good_set_take_names :: proc(set: ^Good_Set, names: Language_Table) {
	if set.has_names { destroy_language_table(&set.names) }
	set.names, set.has_names = names, true
}

destroy_good_set :: proc(set: ^Good_Set) {
	if set == nil { return }
	if set.has_names { destroy_language_table(&set.names) }
	delete(set.goods)
	destroy_definition(&set.definition)
	set^ = Good_Set{}
}

parse_goods :: proc(data: []u8, allocator := context.allocator) -> (Good_Set, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Good_Set{}, definition_error }
	set := Good_Set{definition = definition}
	set.goods = make([dynamic]Good_Definition, allocator)
	for &index in set.by_type { index = -1 }
	success := false
	defer if !success {
		delete(set.goods)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "Good" { continue }
		good: Good_Definition
		name_ok: bool
		good.name, name_ok = section_name(&section)
		if !name_ok { return Good_Set{}, .Invalid_Field }
		type_ok: bool
		good.type, type_ok = definition_required_int(&section, "Type")
		if !type_ok || good.type < 0 || good.type >= GOOD_TYPES || set.by_type[good.type] >= 0 { return Good_Set{}, .Invalid_Field }
		if args, has := definition_arguments(&section, "NameText"); has {
			if len(args) != 1 { return Good_Set{}, .Invalid_Field }
			good.name_text, good.has_name_text = definition_integer(args[0])
			if !good.has_name_text { return Good_Set{}, .Invalid_Field }
		}
		for field in section.fields {
			if !entry_name_equal(field.key, "Gfx") { continue }
			if len(field.args) != 2 || good.pile_count >= MAX_GOOD_PILES { return Good_Set{}, .Invalid_Field }
			up_to, up_to_ok := definition_integer(field.args[1])
			if !up_to_ok || up_to <= 0 { return Good_Set{}, .Invalid_Field }
			good.piles[good.pile_count] = Good_Pile{element = field.args[0], up_to = up_to}
			good.pile_count += 1
		}
		set.by_type[good.type] = len(set.goods)
		append(&set.goods, good)
	}
	success = true
	return set, .None
}

// find_good_type names the Type of the good called `name`, ignoring case as the
// scripts do ("sword", "Gold ore").
find_good_type :: proc(set: ^Good_Set, name: string) -> (int, bool) {
	for good in set.goods {
		if entry_name_equal(good.name, name) { return good.type, true }
	}
	return 0, false
}

// good_name is the name a good is shown by: its NameText row of the names
// table ("wooden tool" for the section "Tools A" [D: job-data.md, goods
// table]); the goods.cif section name without a table or row. The first
// letter is shown upper case ("Wooden tool"; the user's choice, the table
// has them lower case); a changed name is in the temp allocator. Scripts
// still name goods by section (find_good_type).
good_name :: proc(set: ^Good_Set, type: int) -> string {
	if type < 0 || type >= GOOD_TYPES || set.by_type[type] < 0 { return "?" }
	good := &set.goods[set.by_type[type]]
	if set.has_names && good.has_name_text {
		if name, found := language_table_entry(&set.names, good.name_text); found && name != "" { return good_name_capitalized(name) }
	}
	return good_name_capitalized(good.name)
}

// good_name_capitalized: the name with its first letter upper case.
good_name_capitalized :: proc(name: string) -> string {
	first, size := utf8.decode_rune_in_string(name)
	upper := unicode.to_upper(first)
	if size == 0 || upper == first { return name }
	return strings.concatenate({utf8.runes_to_string({upper}, context.temp_allocator), name[size:]}, context.temp_allocator)
}

// good_pile is the pile element drawn for `amount` goods of a Type: the first
// whose threshold holds it.
good_pile :: proc(set: ^Good_Set, type, amount: int) -> (string, bool) {
	if amount <= 0 || type < 0 || type >= GOOD_TYPES || set.by_type[type] < 0 { return "", false }
	good := &set.goods[set.by_type[type]]
	for pile in good.piles[:good.pile_count] {
		if amount <= pile.up_to { return pile.element, true }
	}
	return "", false
}
