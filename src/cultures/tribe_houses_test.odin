package cultures

import "core:fmt"
import "core:testing"

@(test)
placed_tribal_buildings_switch_when_their_trades_fit :: proc(t: ^testing.T) {
	lines := make([dynamic]Cif_Line)
	defer delete(lines)
	house :: proc(lines: ^[dynamic]Cif_Line, name, look: string, state: int, jobs: string) {
		append(lines, Cif_Line{kind = 1, text = "House"})
		append(lines, Cif_Line{kind = 2, text = fmt.tprintf("Name \"%s\"", name)})
		append(lines, Cif_Line{kind = 2, text = fmt.tprintf("TempLandscape \"%s\"", look)})
		append(lines, Cif_Line{kind = 2, text = fmt.tprintf("State %d", state)})
		if jobs != "" { append(lines, Cif_Line{kind = 2, text = fmt.tprintf("Inhabitant %s", jobs)}) }
	}
	roles := VIKING_HOUSE_ROLES
	for role in roles {
		jobs := ""
		switch role.house {
		case "hunter_tent": jobs = "56 12"
		case "stock_tent": jobs = "60 17 79"
		case "temple": jobs = "90 36"
		}
		state := 2
		if role.role == .Small_Home || role.role == .Home || role.role == .Big_Home { state = 1 }
		house(&lines, role.house, role.house, state, jobs)
	}
	donors := TRIBE_HOUSE_DONORS
	// The Maya and the Inuit donors.
	for tribe in 0 ..< 2 {
		for role in Tribe_House_Role {
			name := donors[tribe].donors[role]
			duplicate := false
			for other in Tribe_House_Role { if other < role && entry_name_equal(donors[tribe].donors[other], name) { duplicate = true } }
			if duplicate { continue }
			jobs, state := "", 1542
			switch name {
			case "maya_hunter", "eskimoes_hunter": jobs = "56 12"
			case "maya_stock", "eskimoes_stock": jobs = "60 17"
			case "maya_littleHomeB", "eskimoes_home": state = 1541
			case "maya_barrack": jobs = "79 80 81"
			}
			house(&lines, name, name, state, jobs)
		}
	}
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	set, error := parse_houses(data[:])
	defer destroy_house_set(&set)
	testing.expect_value(t, error, Definition_Error.None)
	add_tribe_house_variants(&set)
	find_house_index :: proc(set: ^House_Set, name: string) -> int {
		index, _ := find_house(set, name)
		return index
	}
	expect_switch :: proc(t: ^testing.T, set: ^House_Set, placed, runs: string) {
		index, _ := find_house(set, placed)
		testing.expect_value(t, set.houses[placed_house_type(set, index)].name, runs)
	}
	expect_switch(t, &set, "maya_hunter", "tribe2:hunter_tent")
	// The Maya store's carriers are among the Viking store's inhabitants.
	expect_switch(t, &set, "maya_stock", "tribe2:stock_tent")
	expect_switch(t, &set, "maya_littleHomeB", "tribe2:residence_tent")
	// The warrior's house is the Mayans' barracks by its role, though it lists
	// archers.
	expect_switch(t, &set, "maya_barrack", "tribe2:barracks_house")
	// The Inuit ice fortress stays their tower; their barracks is a variant of
	// its own, the "Ice barracks".
	expect_switch(t, &set, "eskimoes_barracks", "eskimoes_barracks")
	testing.expect_value(t, house_logic_name(&set, find_house_index(&set, "eskimoes_barracks")), "tower_house")
	testing.expect_value(t, tribe_variant_name("tribe3:barracks_house"), "Ice barracks")
	testing.expect_value(t, tribe_variant_name("tribe2:barracks_house"), "")
	// The Native Americans' second woodcutter's building is told from the tent.
	testing.expect_value(t, tribe_variant_name("indians_worker"), "Woodcutter's lodge")
	// The Mayans' barracks keeps the warrior's house's name.
	testing.expect_value(t, tribe_variant_donor_name("tribe2:barracks_house"), "maya_barrack")
	testing.expect_value(t, tribe_variant_donor_name("tribe3:barracks_house"), "")
	// A building with no trades that is no dwelling keeps its own logic: the
	// temple is not turned into the school it draws.
	expect_switch(t, &set, "maya_temple", "maya_temple")
	expect_switch(t, &set, "hunter_tent", "hunter_tent")
}

// tribe_house_test_set: every Viking house and the Maya donors, each with
// fields that tell its logic from its look; no Inuit or Native American houses.
@(private = "file")
tribe_house_test_set :: proc() -> House_Set {
	set := House_Set{houses = make([dynamic]House_Definition)}
	roles := VIKING_HOUSE_ROLES
	for role, i in roles {
		house := House_Definition{name = role.house, temp_landscape = "viking_look", has_temp_landscape = true, state = 2, level = i, construction_set = 7}
		house.stocks[0] = House_Stock_Row{incoming = true, good = 3, capacity = 10, flag = 1}
		house.stock_count = 1
		append(&set.houses, house)
	}
	donors := TRIBE_HOUSE_DONORS
	for role in Tribe_House_Role {
		name := donors[0].donors[role]
		if _, found := find_house(&set, name); found { continue }
		append(&set.houses, House_Definition{name = name, temp_landscape = name, has_temp_landscape = true, entry_x = 5, has_entry = true, sign_x = 9, has_sign = true, state = 1542, ruin = "maya_ruin"})
	}
	return set
}

@(test)
tribe_variants_take_logic_from_the_viking_house_and_look_from_the_donor :: proc(t: ^testing.T) {
	source := House_Definition{name = "hunter_tent", temp_landscape = "hunter_look", state = 6, level = 2, construction_set = 4, production = {80, 20}, has_production = true, entry_x = 1, sign_x = 2}
	source.stocks[0] = House_Stock_Row{incoming = false, good = 12, capacity = 5, flag = 1}
	source.stock_count = 1
	donor := House_Definition{name = "maya_hunter", temp_landscape = "maya_hunter_look", has_temp_landscape = true, state = 1542, entry_x = 7, entry_y = 3, has_entry = true, sign_x = 11, sign_y = -4, has_sign = true, ruin = "maya_ruin", overlay_count = 1}
	donor.overlays[0] = House_Overlay{element = "fire", x = 3, landscape = -1}
	variant := make_tribe_house_variant(source, donor, "tribe2:hunter_tent")
	testing.expect_value(t, variant.name, "tribe2:hunter_tent")
	testing.expect_value(t, variant.temp_landscape, "maya_hunter_look")
	testing.expect_value(t, variant.entry_x, 7)
	testing.expect_value(t, variant.entry_y, 3)
	testing.expect_value(t, variant.sign_x, 11)
	testing.expect_value(t, variant.sign_y, -4)
	testing.expect_value(t, variant.ruin, "maya_ruin")
	testing.expect_value(t, variant.overlay_count, 1)
	testing.expect_value(t, variant.overlays[0].element, "fire")
	testing.expect_value(t, variant.state, 6)
	testing.expect_value(t, variant.level, 2)
	testing.expect_value(t, variant.construction_set, 4)
	testing.expect_value(t, variant.production, [2]int{80, 20})
	testing.expect(t, variant.has_production)
	testing.expect_value(t, variant.stock_count, 1)
	testing.expect_value(t, variant.stocks[0].good, 12)
	testing.expect_value(t, variant.stocks[0].capacity, 5)
	testing.expect_value(t, variant.stocks[0].flag, 0)
}

@(test)
tribe_variants_append_after_the_original_houses :: proc(t: ^testing.T) {
	set := tribe_house_test_set()
	defer destroy_house_set(&set)
	original := len(set.houses)
	hunter, _ := find_house(&set, "hunter_tent")
	add_tribe_house_variants(&set)
	roles := VIKING_HOUSE_ROLES
	// Only the Maya donors are present, and the Maya have no own role.
	testing.expect_value(t, len(set.variant_sources), len(roles))
	testing.expect_value(t, len(set.houses), original + len(roles))
	testing.expect_value(t, len(set.tribe_houses), len(roles))
	after, _ := find_house(&set, "hunter_tent")
	testing.expect_value(t, after, hunter)
	variant, found := find_house(&set, "tribe2:hunter_tent")
	testing.expect(t, found)
	testing.expect(t, variant >= original)
	testing.expect_value(t, house_variant_source(&set, variant), hunter)
	testing.expect_value(t, house_logic_name(&set, variant), "hunter_tent")
	testing.expect_value(t, house_logic_name(&set, hunter), "hunter_tent")
	testing.expect_value(t, set.houses[variant].temp_landscape, "maya_hunter")
	testing.expect_value(t, set.houses[variant].level, set.houses[hunter].level)
	school, _ := find_house(&set, "tribe2:school_house")
	testing.expect_value(t, house_logic_name(&set, school), SCHOOL_HOUSE)
	testing.expect_value(t, set.houses[school].temp_landscape, "maya_temple")
	// A second call adds nothing.
	add_tribe_house_variants(&set)
	testing.expect_value(t, len(set.houses), original + len(roles))
}

// A tribe's temple prays like the Viking temple, though its own building's
// element carries no MotivateReligion (the user's rule); other houses keep
// their element's value [O: the user's Mayan spearmaker, no prayer site].
@(test)
a_tribe_temple_is_a_prayer_site :: proc(t: ^testing.T) {
	set := tribe_house_test_set()
	defer destroy_house_set(&set)
	add_tribe_house_variants(&set)
	temple, found := find_house(&set, "tribe2:temple")
	testing.expect(t, found)
	testing.expect_value(t, house_prayer_value(&set, temple, 0), TRIBE_TEMPLE_RELIGION)
	school, _ := find_house(&set, "tribe2:school_house")
	testing.expect_value(t, house_prayer_value(&set, school, 0), 0)
	// An element's own value stands (a graveyard's 100).
	testing.expect_value(t, house_prayer_value(&set, temple, 100), 100)
	hunter, _ := find_house(&set, "hunter_tent")
	testing.expect_value(t, house_prayer_value(&set, hunter, 0), 0)
	testing.expect_value(t, house_prayer_value(nil, temple, 0), 0)
}

@(test)
tribe_trees_map_the_viking_lines_onto_variants :: proc(t: ^testing.T) {
	set := tribe_house_test_set()
	defer destroy_house_set(&set)
	add_tribe_house_variants(&set)
	tribes := Tribe_Set{tribes = make([dynamic]Tribe)}
	defer destroy_tribe_set(&tribes)
	viking := Tribe{id = 0, allowed_houses = make([dynamic]string), start_houses = make([dynamic]string), house_unlocks = make([dynamic]Job_House_Unlock), house_prerequisites = make([dynamic]House_Prerequisite)}
	append(&viking.allowed_houses, "residence_tent", "hunter_tent", "home_house", "potter_house", "shoemaker_house")
	append(&viking.start_houses, "residence_tent", "hunter_tent")
	append(&viking.house_unlocks, Job_House_Unlock{12, "shoemaker_house"})
	needs := []string{"residence_tent", "potter_house"}
	append(&viking.house_prerequisites, House_Prerequisite{"home_house", needs})
	maya := Tribe{id = 2, allowed_houses = make([dynamic]string), start_houses = make([dynamic]string), house_unlocks = make([dynamic]Job_House_Unlock), house_prerequisites = make([dynamic]House_Prerequisite)}
	append(&maya.allowed_houses, "maya_hunter")
	append(&maya.start_houses, "maya_hunter")
	inuit := Tribe{id = 3, allowed_houses = make([dynamic]string), start_houses = make([dynamic]string), house_unlocks = make([dynamic]Job_House_Unlock), house_prerequisites = make([dynamic]House_Prerequisite)}
	append(&inuit.allowed_houses, "eskimoes_home")
	append(&tribes.tribes, viking, maya, inuit)
	map_tribe_trees(&tribes, &set)
	got := &tribes.tribes[1]
	testing.expect_value(t, len(got.allowed_houses), 5)
	testing.expect_value(t, got.allowed_houses[1], "tribe2:hunter_tent")
	testing.expect_value(t, len(got.start_houses), 2)
	testing.expect_value(t, got.start_houses[0], "tribe2:residence_tent")
	testing.expect_value(t, len(got.house_unlocks), 1)
	testing.expect_value(t, got.house_unlocks[0].job, 12)
	testing.expect_value(t, got.house_unlocks[0].house, "tribe2:shoemaker_house")
	testing.expect_value(t, len(got.house_prerequisites), 1)
	testing.expect_value(t, got.house_prerequisites[0].house, "tribe2:home_house")
	testing.expect_value(t, got.house_prerequisites[0].needs[1], "tribe2:potter_house")
	testing.expect(t, got.owns_needs)
	// The Viking lines stay; a tribe with no variants keeps its own.
	testing.expect_value(t, tribes.tribes[0].allowed_houses[1], "hunter_tent")
	testing.expect_value(t, len(tribes.tribes[2].allowed_houses), 1)
	testing.expect_value(t, tribes.tribes[2].allowed_houses[0], "eskimoes_home")
	testing.expect(t, !tribes.tribes[2].owns_needs)
}

@(test)
job_book_gives_variants_their_source_job_rows :: proc(t: ^testing.T) {
	creature_lines := job_creature_lines()
	house_lines := job_house_lines()
	level_lines := job_level_lines()
	tribe_lines := job_tribe_lines()
	creature_data := make_cif_text_fixture(creature_lines[:])
	defer delete(creature_data)
	house_data := make_cif_text_fixture(house_lines[:])
	defer delete(house_data)
	level_data := make_cif_text_fixture(level_lines[:])
	defer delete(level_data)
	tribe_data := make_cif_text_fixture(tribe_lines[:])
	defer delete(tribe_data)
	creatures, creature_error := parse_creatures(creature_data[:])
	defer destroy_creature_set(&creatures)
	testing.expect_value(t, creature_error, Definition_Error.None)
	houses, house_error := parse_houses(house_data[:])
	defer destroy_house_set(&houses)
	testing.expect_value(t, house_error, Definition_Error.None)
	woodworker, _ := find_house(&houses, "woodworker_tent")
	append(&houses.houses, make_tribe_house_variant(houses.houses[woodworker], houses.houses[0], "tribe2:woodworker_tent"))
	append(&houses.variant_sources, woodworker)
	book, error := build_job_book(&creatures, &houses, level_data[:], tribe_data[:])
	defer destroy_job_book(&book)
	testing.expect_value(t, error, Definition_Error.None)
	testing.expect_value(t, len(book.houses), len(houses.houses))
	row := book.houses[len(book.houses) - 1]
	testing.expect_value(t, row.workers, book.houses[woodworker].workers)
	testing.expect_value(t, len(row.inhabitants), 2)
	testing.expect_value(t, row.inhabitants[1], 7)
	// The rows own separate lists.
	testing.expect(t, raw_data(row.inhabitants) != raw_data(book.houses[woodworker].inhabitants))
}
