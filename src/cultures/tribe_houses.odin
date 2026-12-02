package cultures

import "core:fmt"

// Tribe house variants: the Viking building tree for the Maya, Inuit and
// Native Americans. ENGINE DESIGN, not the original's behaviour.
//
// In the installed tribes.cif only the Vikings have a tree; the other tribes
// list every house they have as a start house and have no unlock lines
// (docs/research/survey/tribe_tech_trees.md). The later games give every
// civilization one shared tree, keyed by building and trade type, each drawn
// with its own art (docs/research/survey/later_games_tribes.md). This file
// does the same here: every Viking house gets, for each other tribe, a variant
// house type that runs the Viking house's logic (inhabitants, workers, state,
// stores, production, level, construction goods, name) and is drawn with one
// of that tribe's own buildings (landscape element, door, sign offset, fire
// overlays, ruin). The tribes have few buildings, so one building is the donor
// for several variants. The tribe's description then takes the Viking start,
// unlock and prerequisite lines with each house name replaced by its variant.
//
// The variants are appended after the houses.cif types, so every original
// index stays put. Only the play path adds them (viewer_map.odin); probes and
// the semantic checks read the data as installed.

// The kinds of Viking building, by the role whose look a donor should have.
Tribe_House_Role :: enum {
	Small_Home,
	Home,
	Big_Home,
	Wood,
	Hunt,
	Fish,
	Field,
	Mine,
	Craft,
	Metal,
	Store,
	Well,
	School,
	Barracks,
	Tower,
	Temple,
}

Viking_House_Role :: struct {
	house: string,
	role:  Tribe_House_Role,
}

// Every house in the Vikings' AllowedHouses, by role [D tribes.cif tribe 0].
VIKING_HOUSE_ROLES :: [?]Viking_House_Role{
	{"residence_tent", .Small_Home},
	{"home_house", .Home},
	{"home_big_house", .Big_Home},
	{"woodworker_tent", .Wood},
	{"joiner_tent", .Wood},
	{"cabinetmaker_house", .Wood},
	{"weaponsmithery_bows_house", .Wood},
	{"weaponsmithery_spears_house", .Wood},
	{"hunter_tent", .Hunt},
	{"shoemaker_house", .Hunt},
	{"coatcutter_house", .Hunt},
	{"fisher_tent", .Fish},
	{"farmer_tent", .Field},
	{"shepherd_house", .Field},
	{"berrycollector_house", .Field},
	{"herb_house", .Field},
	{"miller_house", .Field},
	{"stonecollector_tent", .Mine},
	{"miner_house", .Mine},
	{"gold_miner_house", .Mine},
	{"clayworker_tent", .Craft},
	{"potter_house", .Craft},
	{"baker_house", .Craft},
	{"brewery_house", .Craft},
	{"tailor_house", .Craft},
	{"webmill_house", .Craft},
	{"toolsmith_house", .Metal},
	{"iron_smelter_house", .Metal},
	{"goldsmithery_house", .Metal},
	{"weaponsmithery_swords_house", .Metal},
	{"weapon_smithery_armory", .Metal},
	{"stock_tent", .Store},
	{"stock_house", .Store},
	{"merchant_house", .Store},
	{"fountain_tent", .Well},
	{"school_house", .School},
	{"barracks_house", .Barracks},
	{"tower_house", .Tower},
	{"temple", .Temple},
}

// The tribe whose tree the others take.
VIKING_TRIBE :: 0

Tribe_House_Donors :: struct {
	tribe:  int,
	donors: [Tribe_House_Role]string,
	// Roles the tribe fills with the donor house itself, its own logic kept,
	// instead of a variant: the Viking tower holds archers (jobs 79-81), which
	// the Inuit and Native Americans' AllowedJobs leave out [D], so a variant
	// would stand empty; their own defended building takes its place.
	own:    bit_set[Tribe_House_Role],
}

// Donors chosen by role first and sprite size second (the smallest dwelling
// for the first home, the largest for the last).
TRIBE_HOUSE_DONORS :: [?]Tribe_House_Donors{
	{tribe = 2, donors = {
		.Small_Home = "maya_littleHomeB", .Home = "maya_littleHomeA", .Big_Home = "maya_home",
		.Wood = "maya_woodcutter", .Hunt = "maya_hunter", .Fish = "maya_fisher", .Field = "maya_farmer",
		.Mine = "maya_goldmine", .Craft = "maya_littleHomeC", .Metal = "maya_goldsmith", .Store = "maya_stock",
		.Well = "maya_littleHomeC", .School = "maya_temple", .Barracks = "maya_barrack", .Tower = "maya_tower",
		.Temple = "maya_temple",
	}},
	{tribe = 3, donors = {
		.Small_Home = "eskimoes_home", .Home = "eskimoes_home", .Big_Home = "eskimoes_home",
		.Wood = "eskimoes_hunter", .Hunt = "eskimoes_hunter", .Fish = "eskimoes_fisher", .Field = "eskimoes_fisher",
		.Mine = "eskimoes_stock", .Craft = "eskimoes_home", .Metal = "eskimoes_temple", .Store = "eskimoes_stock",
		.Well = "eskimoes_home", .School = "eskimoes_temple", .Barracks = "eskimoes_barracks", .Tower = "eskimoes_barracks",
		.Temple = "eskimoes_temple",
	}, own = {.Tower}},
	{tribe = 4, donors = {
		.Small_Home = "indians_home2", .Home = "indians_home", .Big_Home = "indians_home",
		.Wood = "indians_woodworker", .Hunt = "indians_hunter", .Fish = "indians_fisher", .Field = "indians_berrycollector",
		.Mine = "indians_worker", .Craft = "indians_worker", .Metal = "indians_worker", .Store = "indians_stock",
		.Well = "indians_home2", .School = "indians_temple", .Barracks = "indians_war_tent", .Tower = "indians_tower",
		.Temple = "indians_temple",
	}, own = {.Tower}},
}

// One Viking house as one tribe builds it: `house` is a variant or, for an
// own role, the tribe's building.
Tribe_House_Map :: struct {
	tribe:  int,
	viking: string,
	house:  int,
}

// tribe_house_variant_name names a variant "<tribe id>:<viking house>"; no
// houses.cif name holds a colon.
tribe_house_variant_name :: proc(tribe: int, viking: string, allocator := context.allocator) -> string {
	return fmt.aprintf("tribe%d:%s", tribe, viking, allocator = allocator)
}

// make_tribe_house_variant: the donor's look with the source's logic.
make_tribe_house_variant :: proc(source, donor: House_Definition, name: string) -> House_Definition {
	variant := donor
	variant.name = name
	variant.state = source.state
	variant.stocks = source.stocks
	variant.stock_count = source.stock_count
	// A row's pile flag places the pile on the Viking house's picture; the
	// donor's picture has no place for it.
	for &row in variant.stocks { row.flag = 0 }
	variant.production = source.production
	variant.has_production = source.has_production
	variant.level = source.level
	variant.construction_set = source.construction_set
	return variant
}

// add_tribe_house_variants appends the variant house types to the set and
// records, per tribe, which house stands for each Viking house. A tribe whose
// donors are missing from the set is skipped whole; calling it again does
// nothing.
add_tribe_house_variants :: proc(set: ^House_Set, allocator := context.allocator) {
	if set == nil || len(set.variant_sources) > 0 || len(set.tribe_houses) > 0 { return }
	roles := VIKING_HOUSE_ROLES
	tribes := TRIBE_HOUSE_DONORS
	for &entry in tribes {
		complete := true
		for role in roles {
			if _, found := find_house(set, entry.donors[role.role]); !found { complete = false }
			if _, found := find_house(set, role.house); !found { complete = false }
		}
		if !complete { continue }
		for role in roles {
			donor, _ := find_house(set, entry.donors[role.role])
			if role.role in entry.own {
				append(&set.tribe_houses, Tribe_House_Map{entry.tribe, role.house, donor})
				continue
			}
			source, _ := find_house(set, role.house)
			name := tribe_house_variant_name(entry.tribe, role.house, allocator)
			append(&set.variant_names, name)
			append(&set.variant_sources, source)
			append(&set.houses, make_tribe_house_variant(set.houses[source], set.houses[donor], name))
			append(&set.tribe_houses, Tribe_House_Map{entry.tribe, role.house, len(set.houses) - 1})
		}
	}
	record_tribe_house_switches(set, allocator)
}

// A placed tribal building that joins the tree: missions place it as `house`,
// and play runs it as `variant`.
Tribe_House_Switch :: struct {
	house:   int,
	variant: int,
}

// record_tribe_house_switches: a tribal building that a variant draws joins
// the tree as that variant when the Viking house's trades include all of its
// own, or when both are dwellings without trades (the first such variant in
// role order). A mission that starts a tribe with advanced buildings is then
// like one that starts the Vikings with them. Buildings with no such variant
// (the Maya temple, the Native Americans' second woodcutter's tent
// `indians_worker` and their war tent) keep their own
// logic.
//
// TRIBE_ROLE_SWITCHES name tribal buildings that stand for a Viking house by
// their role in the original, whatever their trades: the Maya warrior's house
// is the Mayans' barracks [O: the user], though its data lists archers (the
// Mayans have their defence tower besides). The Inuit ice fortress stays their
// tower: they have nothing else to serve as one.
TRIBE_ROLE_SWITCHES :: [?][2]string{{"maya_barrack", "barracks_house"}}

// TRIBE_VARIANT_NAMES name houses in place of the game's text: variants it
// has no name for (the Inuit barracks, drawn as an ice fortress, is the "Ice
// barracks" so it is not taken for their tower [O: the user]), and a tribal
// building whose name another house of the tribe shows: the data names both
// Native American woodcutter's buildings "Woodcutter's tent"
// (docs/tech_trees/README.md), and the woodcutter's tent variant is drawn as
// `indians_woodworker`, so `indians_worker` is the "Woodcutter's lodge" [O:
// the user saw two pictures named "Woodcutter's tent" on Bone Valley].
TRIBE_VARIANT_NAMES :: [?][2]string{{"tribe3:barracks_house", "Ice barracks"}, {"indians_worker", "Woodcutter's lodge"}}

// TRIBE_VARIANT_DONOR_NAMES: variants shown by the name of the tribal building
// they are drawn as, not the Viking house's: the Mayans' barracks keeps the
// warrior's house's name [O: the user].
TRIBE_VARIANT_DONOR_NAMES :: [?][2]string{{"tribe2:barracks_house", "maya_barrack"}}

// tribe_variant_donor_name: the tribal building whose name a variant shows,
// "" for the Viking house's.
tribe_variant_donor_name :: proc(name: string) -> string {
	for entry in TRIBE_VARIANT_DONOR_NAMES { if entry_name_equal(entry[0], name) { return entry[1] } }
	return ""
}

// tribe_variant_name: the engine's name for a house type, "" for none.
tribe_variant_name :: proc(name: string) -> string {
	for entry in TRIBE_VARIANT_NAMES { if entry_name_equal(entry[0], name) { return entry[1] } }
	return ""
}

@(private = "file")
record_tribe_house_switches :: proc(set: ^House_Set, allocator := context.allocator) {
	jobs := make([dynamic]House_Jobs, context.temp_allocator)
	defer for &row in jobs { delete(row.inhabitants) }
	redeclared := 0
	if read_house_jobs(set, &jobs, &redeclared, context.temp_allocator) != .None { return }
	first := len(set.houses) - len(set.variant_sources)
	if len(jobs) != first { return }
	for source, k in set.variant_sources {
		variant := first + k
		house := -1
		for i in 0 ..< first {
			if entry_name_equal(set.houses[i].temp_landscape, set.houses[variant].temp_landscape) && set.houses[i].has_temp_landscape { house = i; break }
		}
		if house < 0 || house == source { continue }
		taken := false
		for s in set.tribe_house_switches { if s.house == house { taken = true } }
		if taken { continue }
		own, viking := jobs[house].inhabitants[:], jobs[source].inhabitants[:]
		matches := false
		if len(own) == 0 {
			matches = len(viking) == 0 && set.houses[house].state & HOUSE_STATE_DWELLING != 0 && set.houses[source].state & HOUSE_STATE_DWELLING != 0
		} else {
			matches = true
			for job in own {
				found := false
				for other in viking { if other == job { found = true } }
				if !found { matches = false }
			}
		}
		for role in TRIBE_ROLE_SWITCHES {
			if entry_name_equal(set.houses[house].name, role[0]) && entry_name_equal(set.houses[source].name, role[1]) { matches = true }
		}
		if matches { append(&set.tribe_house_switches, Tribe_House_Switch{house, variant}) }
	}
}

// placed_house_type: the type play runs for a house a mission placed as `house`.
placed_house_type :: proc(set: ^House_Set, house: int) -> int {
	if set == nil { return house }
	for s in set.tribe_house_switches { if s.house == house { return s.variant } }
	return house
}

// house_variant_source: the houses.cif type whose logic a house runs; itself
// unless it is a variant.
house_variant_source :: proc(set: ^House_Set, house: int) -> int {
	first := len(set.houses) - len(set.variant_sources)
	if house >= first && house < len(set.houses) { return set.variant_sources[house - first] }
	return house
}

// house_logic_name: the name rules keyed on a house type compare against (the
// school, the rabbit tent, the build menu, the computer players' plans), which
// for a variant is its Viking source's and for a tribe's own house standing in
// the tree (the Inuit and Native American towers) the Viking house it stands for.
house_logic_name :: proc(set: ^House_Set, house: int) -> string {
	if set == nil || house < 0 || house >= len(set.houses) { return "" }
	source := house_variant_source(set, house)
	if source == house {
		for entry in set.tribe_houses { if entry.house == house { return entry.viking } }
	}
	return set.houses[source].name
}

// tribe_house_name: the house the tribe builds for a Viking house, or the
// Viking name itself when the set maps nothing for the tribe.
tribe_house_name :: proc(houses: ^House_Set, tribe: int, viking: string) -> string {
	if name, ok := tribe_house_for(houses, tribe, viking); ok { return name }
	return viking
}

@(private = "file")
tribe_house_for :: proc(houses: ^House_Set, tribe: int, viking: string) -> (string, bool) {
	if houses == nil { return "", false }
	for entry in houses.tribe_houses {
		if entry.tribe == tribe && entry_name_equal(entry.viking, viking) { return houses.houses[entry.house].name, true }
	}
	return "", false
}

// map_tribe_trees gives every tribe the set maps the Viking tribe's house
// lines, each name replaced by the tribe's house for it. The tribe keeps its
// jobs, colours and overlays. Names map to the house set's strings; the
// prerequisite lists are the tribe's own (owns_needs).
map_tribe_trees :: proc(tribes: ^Tribe_Set, houses: ^House_Set, allocator := context.allocator) {
	if tribes == nil || houses == nil || len(houses.tribe_houses) == 0 { return }
	viking: ^Tribe
	for &tribe in tribes.tribes {
		if tribe.id == VIKING_TRIBE { viking = &tribe }
	}
	if viking == nil { return }
	for &tribe in tribes.tribes {
		if tribe.id == VIKING_TRIBE { continue }
		if _, mapped := tribe_house_for(houses, tribe.id, "residence_tent"); !mapped { continue }
		clear(&tribe.allowed_houses)
		clear(&tribe.start_houses)
		clear(&tribe.house_unlocks)
		free_tribe_needs(&tribe)
		clear(&tribe.house_prerequisites)
		tribe.owns_needs = true
		for name in viking.allowed_houses {
			if house, ok := tribe_house_for(houses, tribe.id, name); ok { append(&tribe.allowed_houses, house) }
		}
		for name in viking.start_houses {
			if house, ok := tribe_house_for(houses, tribe.id, name); ok { append(&tribe.start_houses, house) }
		}
		for unlock in viking.house_unlocks {
			if house, ok := tribe_house_for(houses, tribe.id, unlock.house); ok { append(&tribe.house_unlocks, Job_House_Unlock{unlock.job, house}) }
		}
		for prerequisite in viking.house_prerequisites {
			house, ok := tribe_house_for(houses, tribe.id, prerequisite.house)
			if !ok { continue }
			needs := make([]string, len(prerequisite.needs), allocator)
			for needed, i in prerequisite.needs {
				needs[i], ok = tribe_house_for(houses, tribe.id, needed)
				if !ok { break }
			}
			if !ok { delete(needs, allocator); continue }
			append(&tribe.house_prerequisites, House_Prerequisite{house, needs})
		}
	}
}
