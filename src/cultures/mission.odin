package cultures

// Mission scripts (`data_m/<map>_a.cif`) place the starting settlement and its
// inhabitants. They are gameplay scripts, so this reader keeps only what the
// viewer needs to draw a map faithfully: the map file name, the start position,
// the placed houses, and the placed creatures. Every other command is counted
// so the corpus check can show how much of the script is unmodelled instead of
// pretending the file was fully understood.

Mission_Error :: enum {
	None,
	Invalid_Cif,
	Missing_Map_File,
	Invalid_Command,
	Too_Many_Placements,
}

MAX_MISSION_HOUSES :: 2048
MAX_MISSION_CREATURES :: 4096
MISSION_MAX_TOKENS :: 16

Mission_House :: struct {
	player:     int,
	house_type: string,
	x, y:       int,
	// Installed scripts use several arities for the same command: some omit the
	// state, some append extra integers. The required arguments are validated,
	// every trailing argument must still be an integer, and the optional values
	// are preserved without claiming semantics they do not have.
	state:              int,
	has_state:          bool,
	trailing_arguments: int,
}

Mission_Creature :: struct {
	player:             int,
	creature_type:      int,
	x, y:               int,
	state:              int,
	has_state:          bool,
	trailing_arguments: int,
}

Mission_Definition :: struct {
	// The CIF owns the text that map_file and every house_type slice into.
	cif:                Cif,
	map_file:           string,
	has_start_position: bool,
	start_x, start_y:   int,
	houses:             [dynamic]Mission_House,
	creatures:          [dynamic]Mission_Creature,
	commands:           int,
	unmodelled_commands: int,
}

destroy_mission :: proc(mission: ^Mission_Definition) {
	if mission == nil { return }
	delete(mission.houses)
	delete(mission.creatures)
	destroy_cif(&mission.cif)
	mission^ = Mission_Definition{}
}

// mission_tokens splits a script line on spaces while keeping double-quoted
// strings together. Returned slices point into the original line, so nothing is
// allocated and quoted names remain valid for as long as the CIF text lives.
mission_tokens :: proc(text: string) -> (tokens: [MISSION_MAX_TOKENS]string, count: int, ok: bool) {
	at := 0
	for at < len(text) {
		for at < len(text) && text[at] == ' ' { at += 1 }
		if at >= len(text) { break }
		if count >= MISSION_MAX_TOKENS { return tokens, count, false }
		if text[at] == '"' {
			start := at + 1
			end := start
			for end < len(text) && text[end] != '"' { end += 1 }
			if end >= len(text) { return tokens, count, false }
			tokens[count] = text[start:end]
			count += 1
			at = end + 1
			continue
		}
		start := at
		for at < len(text) && text[at] != ' ' { at += 1 }
		tokens[count] = text[start:at]
		count += 1
	}
	return tokens, count, true
}

mission_int :: proc(text: string) -> (int, bool) {
	if text == "" { return 0, false }
	sign := 1
	index := 0
	if text[0] == '-' || text[0] == '+' {
		sign = text[0] == '-' ? -1 : 1
		index = 1
		if index >= len(text) { return 0, false }
	}
	value := 0
	for index < len(text) {
		c := text[index]
		if c < '0' || c > '9' { return 0, false }
		if value > (max(int) - 9) / 10 { return 0, false }
		value = value * 10 + int(c - '0')
		index += 1
	}
	return value * sign, true
}

parse_mission :: proc(data: []u8, allocator := context.allocator) -> (Mission_Definition, Mission_Error) {
	mission := Mission_Definition{}
	cif, cif_error := parse_cif(data, allocator)
	if cif_error != .None { return Mission_Definition{}, .Invalid_Cif }
	mission.cif = cif
	mission.houses = make([dynamic]Mission_House, allocator)
	mission.creatures = make([dynamic]Mission_Creature, allocator)
	success := false
	defer if !success {
		delete(mission.houses)
		delete(mission.creatures)
		destroy_cif(&mission.cif)
	}
	for line in mission.cif.lines {
		// Kind 1 starts a section ("Control", "StartUp", "AI", ...). Only the
		// commands carry data the viewer consumes.
		if line.kind != 2 { continue }
		tokens, count, tokens_ok := mission_tokens(line.text)
		if !tokens_ok || count == 0 { return Mission_Definition{}, .Invalid_Command }
		mission.commands += 1
		switch tokens[0] {
		case "MapFile":
			if count != 2 || tokens[1] == "" { return Mission_Definition{}, .Invalid_Command }
			mission.map_file = tokens[1]
		case "StartPos":
			// StartPos <player> <x> <y> [trailing integers]
			if count < 4 { return Mission_Definition{}, .Invalid_Command }
			player, player_ok := mission_int(tokens[1])
			x, x_ok := mission_int(tokens[2])
			y, y_ok := mission_int(tokens[3])
			if !player_ok || !x_ok || !y_ok || player < 0 || x < 0 || y < 0 {
				return Mission_Definition{}, .Invalid_Command
			}
			for index in 4 ..< count {
				if _, trailing_ok := mission_int(tokens[index]); !trailing_ok {
					return Mission_Definition{}, .Invalid_Command
				}
			}
			mission.has_start_position = true
			mission.start_x, mission.start_y = x, y
		case "SetHouse":
			// SetHouse <player> "<house type>" <x> <y> [state] [trailing integers]
			if count < 5 { return Mission_Definition{}, .Invalid_Command }
			player, player_ok := mission_int(tokens[1])
			x, x_ok := mission_int(tokens[3])
			y, y_ok := mission_int(tokens[4])
			if !player_ok || !x_ok || !y_ok || player < 0 || tokens[2] == "" {
				return Mission_Definition{}, .Invalid_Command
			}
			state, has_state := 0, false
			for index in 5 ..< count {
				value, value_ok := mission_int(tokens[index])
				if !value_ok { return Mission_Definition{}, .Invalid_Command }
				if index == 5 { state, has_state = value, true }
			}
			if len(mission.houses) >= MAX_MISSION_HOUSES { return Mission_Definition{}, .Too_Many_Placements }
			append(&mission.houses, Mission_House{
				player = player,
				house_type = tokens[2],
				x = x,
				y = y,
				state = state,
				has_state = has_state,
				trailing_arguments = max(count - 6, 0),
			})
		case "SetCreature":
			// SetCreature <player> <type> <x> <y> [state] [trailing integers]
			if count < 5 { return Mission_Definition{}, .Invalid_Command }
			player, player_ok := mission_int(tokens[1])
			creature_type, type_ok := mission_int(tokens[2])
			x, x_ok := mission_int(tokens[3])
			y, y_ok := mission_int(tokens[4])
			if !player_ok || !type_ok || !x_ok || !y_ok || player < 0 || creature_type < 0 {
				return Mission_Definition{}, .Invalid_Command
			}
			state, has_state := 0, false
			for index in 5 ..< count {
				value, value_ok := mission_int(tokens[index])
				if !value_ok { return Mission_Definition{}, .Invalid_Command }
				if index == 5 { state, has_state = value, true }
			}
			if len(mission.creatures) >= MAX_MISSION_CREATURES { return Mission_Definition{}, .Too_Many_Placements }
			append(&mission.creatures, Mission_Creature{
				player = player,
				creature_type = creature_type,
				x = x,
				y = y,
				state = state,
				has_state = has_state,
				trailing_arguments = max(count - 6, 0),
			})
		case:
			mission.unmodelled_commands += 1
		}
	}
	if mission.map_file == "" { return Mission_Definition{}, .Missing_Map_File }
	success = true
	return mission, .None
}

// houses.cif maps a house type to the landscape element that draws it
// (`TempLandscape`). Everything else in a House section describes gameplay:
// build layers, overlays, stock, inhabitants, build time, sound and help links.
House_Definition :: struct {
	name:               string,
	temp_landscape:     string,
	has_temp_landscape: bool,
	// `EntryPoint <x> <row>`: the door, as an offset from the placement cell [A].
	entry_x, entry_y:   int,
	has_entry:          bool,
	// `SignOffset <x> <row>`: where the employee signs stand, as an offset from
	// the house's draw origin (parser 0x403d49, house_signs.odin).
	sign_x, sign_y:     int,
	has_sign:           bool,
	// `State <flag>...`: the house type's flags, every argument ORed together
	// (parser 0x403e99, type +0x48): 1 dwelling, 2 workplace, 8 storage, 16
	// fountain, 32 school, 64 barracks, 128 defended (viewer_house_gui.odin).
	state:              int,
	// `Stock <0 in | 1 out> <good type> <capacity> <flag> 0 0`: the house's
	// storerooms (goods.odin, economy.odin). The barracks has the most, eight.
	stocks:             [MAX_HOUSE_STOCK_ROWS]House_Stock_Row,
	stock_count:        int,
	// `StockGFX <good> "<landscape element>"` (type+0x194, parser 'stog'
	// 0x403f7d): the pile drawn on the house for a Stock row whose flag is set
	// (house_stock_display.md 2).
	stock_gfx:          [MAX_HOUSE_STOCK_GFX]House_Stock_Gfx,
	stock_gfx_count:    int,
	// `Production <base> <bonus>` (type+0x1b6/+0x1b8, 0x403de3); production_rate
	// reads them, with 100/25 when the line is absent (0x4039ae).
	production:         [2]int,
	has_production:     bool,
	// `Level` (type+0x4a, 0x403c3c): a store holds Level x 100 of each good.
	level:              int,
	// `ConstructionSet <set>` (type+0x1ba, parser 'cogo' 0x403ab2; the last
	// line wins): the goods the house is built from, whose count sets its full
	// condition (combat_house_max_condition, SPEC 4.4). 0 when absent [I].
	construction_set:   int,
	// `Ruin <landscape>` (type+0xfc, 0x403d6e): the ruin placed on destruction
	// (docs/research/combat/buildings.md 3); "" for none.
	ruin:               string,
	// `Overlay <flags> <mode> <landscape> <x> <y> <...>` rows (type+0x1c0,
	// 0x403e0c; buildings.md 4): the fire drawn at each damage stage among
	// them.
	overlays:           [MAX_HOUSE_OVERLAYS]House_Overlay,
	overlay_count:      int,
	// Construction (research/production/construction.md): `BuildTime` (type
	// +0xb8), the number of build steps before rounding up to a multiple of the
	// set's goods count (0x404040); 0 completes at placement (the
	// headquarters). `BuildGroundDeltaHeight` (+0x6c): how far a BaseArea cell's
	// height may differ from the anchor's (20 for every house [D]).
	// `ExplorationRadius`: the fog reveal on completion (the engine has no fog).
	build_time:         int,
	ground_delta:       int,
	has_ground_delta:   bool,
	exploration_radius: int,
}

MAX_HOUSE_STOCK_ROWS :: 8
// The house-type record has room for 8 StockGFX entries (+0x196 .. +0x1b6).
MAX_HOUSE_STOCK_GFX :: 8

// One StockGFX entry: the landscape element drawn as the pile of `good`;
// `landscape` is its index once the map view resolved it, -1 before, -2 when
// the name is unknown.
House_Stock_Gfx :: struct {
	good:      int,
	element:   string,
	landscape: int,
}
// The house-type record has room for 60 Overlay entries (+0x1c4 .. +0x674).
MAX_HOUSE_OVERLAYS :: 60

// One Overlay row: drawn while the house's overlay bits match `flags` (mode 1)
// or always (mode 0), as the landscape element `element` at (x, y) pixels from
// the house body's draw position (0x419070). `landscape` is its index in the
// landscape set once the map view resolved it, -1 before or when unknown.
House_Overlay :: struct {
	flags:     int,
	mode:      int,
	element:   string,
	x, y:      int,
	landscape: int,
}

House_Stock_Row :: struct {
	incoming: bool,
	good:     int,
	capacity: int,
	// The fourth number: whether the house draws this row's pile (its StockGFX);
	// the stock drawing skips a row whose flag is 0 (0x418e86).
	flag:     int,
}

House_Set :: struct {
	definition:        Definition,
	houses:            [dynamic]House_Definition,
	unmodelled_fields: int,
	// Tribe house variants appended after the houses.cif types (tribe_houses.odin):
	// variant_sources[k] is the type whose logic house len(houses) -
	// len(variant_sources) + k runs, variant_names owns their names, and
	// tribe_houses maps each tribe's Viking house names onto houses.
	variant_sources:   [dynamic]int,
	variant_names:     [dynamic]string,
	tribe_houses:      [dynamic]Tribe_House_Map,
	// Placed tribal buildings that play runs as one of the variants.
	tribe_house_switches: [dynamic]Tribe_House_Switch,
}

destroy_house_set :: proc(set: ^House_Set) {
	if set == nil { return }
	delete(set.houses)
	delete(set.variant_sources)
	for name in set.variant_names { delete(name) }
	delete(set.variant_names)
	delete(set.tribe_houses)
	delete(set.tribe_house_switches)
	destroy_definition(&set.definition)
	set^ = House_Set{}
}

find_house :: proc(set: ^House_Set, name: string) -> (int, bool) {
	for &house, i in set.houses {
		if entry_name_equal(house.name, name) { return i, true }
	}
	return 0, false
}

// house_state_flags ORs a State line's numbers into the type's flags (+0x48).
// 0x403e99 loops while the next token is a number and stops quietly at the
// first that is not; a negative number ends it as well.
house_state_flags :: proc(args: []string) -> (state: int) {
	for text in args {
		flag, ok := definition_integer(text)
		if !ok || flag < 0 { break }
		state |= flag
	}
	return
}

parse_houses :: proc(data: []u8, allocator := context.allocator) -> (House_Set, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return House_Set{}, definition_error }
	set := House_Set{definition = definition}
	set.houses = make([dynamic]House_Definition, allocator)
	success := false
	defer if !success {
		delete(set.houses)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "House" { continue }
		house: House_Definition
		name_args, name_ok := definition_arguments(&section, "Name")
		if !name_ok || len(name_args) != 1 || name_args[0] == "" { return House_Set{}, .Invalid_Field }
		house.name = name_args[0]
		if landscape_args, landscape_ok := definition_arguments(&section, "TempLandscape"); landscape_ok {
			if len(landscape_args) != 1 { return House_Set{}, .Invalid_Field }
			house.temp_landscape = landscape_args[0]
			house.has_temp_landscape = house.temp_landscape != ""
		}
		if entry_args, entry_ok := definition_arguments(&section, "EntryPoint"); entry_ok {
			if len(entry_args) != 2 { return House_Set{}, .Invalid_Field }
			x, x_ok := definition_integer(entry_args[0])
			y, y_ok := definition_integer(entry_args[1])
			if !x_ok || !y_ok { return House_Set{}, .Invalid_Field }
			house.entry_x, house.entry_y, house.has_entry = x, y, true
		}
		if sign_args, sign_ok := definition_arguments(&section, "SignOffset"); sign_ok {
			if len(sign_args) != 2 { return House_Set{}, .Invalid_Field }
			x, x_ok := definition_integer(sign_args[0])
			y, y_ok := definition_integer(sign_args[1])
			if !x_ok || !y_ok { return House_Set{}, .Invalid_Field }
			house.sign_x, house.sign_y, house.has_sign = x, y, true
		}
		for field in section.fields {
			if field.key == "State" { house.state |= house_state_flags(field.args[:]) }
		}
		for field in section.fields {
			switch field.key {
			case "Name", "TempLandscape", "EntryPoint", "SignOffset", "State":
			case "Stock":
				values: [6]int
				ok := len(field.args) == 6 && house.stock_count < MAX_HOUSE_STOCK_ROWS
				for i in 0 ..< 6 {
					if !ok { break }
					values[i], ok = definition_integer(field.args[i])
				}
				if !ok || values[0] < 0 || values[0] > 1 || values[1] < 0 || values[1] >= GOOD_TYPES || values[2] < 0 { return House_Set{}, .Invalid_Field }
				house.stocks[house.stock_count] = House_Stock_Row{incoming = values[0] == 0, good = values[1], capacity = values[2], flag = values[3]}
				house.stock_count += 1
			case "StockGFX":
				// Entries beyond the record's room are dropped.
				if len(field.args) != 2 || house.stock_gfx_count >= MAX_HOUSE_STOCK_GFX { set.unmodelled_fields += 1; continue }
				good, ok := definition_integer(field.args[0])
				if !ok || good < 0 || good >= GOOD_TYPES { return House_Set{}, .Invalid_Field }
				house.stock_gfx[house.stock_gfx_count] = House_Stock_Gfx{good = good, element = field.args[1], landscape = -1}
				house.stock_gfx_count += 1
			case "Production":
				ok := len(field.args) == 2 && !house.has_production
				for i in 0 ..< 2 {
					if !ok { break }
					house.production[i], ok = definition_integer(field.args[i])
				}
				if !ok { return House_Set{}, .Invalid_Field }
				house.has_production = true
			case "Level":
				level, ok := definition_integer(len(field.args) == 1 ? field.args[0] : "")
				if !ok || level < 0 { return House_Set{}, .Invalid_Field }
				house.level = level
			case "ConstructionSet":
				set_index, ok := definition_integer(len(field.args) == 1 ? field.args[0] : "")
				if !ok || set_index < 0 { return House_Set{}, .Invalid_Field }
				house.construction_set = set_index
			case "Ruin":
				if len(field.args) != 1 { return House_Set{}, .Invalid_Field }
				house.ruin = field.args[0]
			case "BuildTime", "BuildGroundDeltaHeight", "ExplorationRadius":
				// Other arities stay unmodelled rather than rejecting the file.
				value, ok := definition_integer(len(field.args) >= 1 ? field.args[0] : "")
				if !ok || value < 0 { set.unmodelled_fields += 1; continue }
				switch field.key {
				case "BuildTime": house.build_time = value
				case "BuildGroundDeltaHeight": house.ground_delta, house.has_ground_delta = value, true
				case "ExplorationRadius": house.exploration_radius = value
				}
			case "Overlay":
				// Rows beyond the record's room are dropped, as the record holds 60.
				if len(field.args) < 5 || house.overlay_count >= MAX_HOUSE_OVERLAYS { set.unmodelled_fields += 1; continue }
				values: [4]int
				ok := true
				for arg, i in ([]string{field.args[0], field.args[1], field.args[3], field.args[4]}) {
					if !ok { break }
					values[i], ok = definition_integer(arg)
				}
				if !ok { return House_Set{}, .Invalid_Field }
				house.overlays[house.overlay_count] = House_Overlay{flags = values[0], mode = values[1], element = field.args[2], x = values[2], y = values[3], landscape = -1}
				house.overlay_count += 1
			case:
				set.unmodelled_fields += 1
			}
		}
		append(&set.houses, house)
	}
	success = true
	return set, .None
}
