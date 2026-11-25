package cultures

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
}

destroy_good_set :: proc(set: ^Good_Set) {
	if set == nil { return }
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

good_name :: proc(set: ^Good_Set, type: int) -> string {
	if type < 0 || type >= GOOD_TYPES || set.by_type[type] < 0 { return "?" }
	return set.goods[set.by_type[type]].name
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
