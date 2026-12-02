package cultures

import "core:fmt"

// The job book holds what the original game's data says about trades. Every
// source is read from the installed game:
//
// - `z_creature_descriptions.cif`: each CreatureType is one job. `MasterJob` is
//   its number, `JobLevel` its row in the job descriptions, `EducatesJobType`
//   the job it grows into, `AllowsJobType` the trainee jobs its holder may take
//   next, `ForbidsJobType` jobs he may not take, `NameText` its row in
//   `ongame_creatures_<lang>.sal` and `MasterType` a set of flag values.
// - `jobdescription.cif`: per job level (`Job`), the two `Motivate` weights,
//   `Energy`, `Condition` and `JobEducationValue`.
// - `tribes.cif`: per tribe, the houses it may ever build (`AllowedHouses`),
//   those open from the start (`StartHouses`), the job numbers it may use
//   (`AllowedJobs` ranges), the houses the first master of a job opens
//   (`JobsAllowsHouse`) and the houses a house needs (`HouseNeedsHouses`).
// - `houses.cif`: the jobs that work in a house (`Inhabitant`), how many
//   (`NumberOfWorkers`), its name row (`NameText`) and whether it has an
//   incoming store (`Stock 0 ...`).
//
// Creature and house job fields are read from the definitions the artwork
// readers already keep, so the book borrows their strings and must not outlive
// the Creature_Set and House_Set it was built from. This file reads shapes
// only; what the fields mean for play is decided in `job_rules.odin`.

JOB_DESCRIPTIONS_PATH :: "data_v/vg_logic/jobs/jobdescription.cif"
TRIBES_PATH :: "data_v/vg_logic/tribes/tribes.cif"
CREATURE_NAMES_PATH :: "data_v/gg_text/ongame_creatures_eng.sal"
HOUSE_NAMES_PATH :: "data_v/gg_text/ongame_houses_eng.sal"

// The civilian's MasterJob. Its AllowsJobType lists the trades any man may take.
CIVILIAN_JOB :: 0

Job_Type :: struct {
	name:          string,
	job:           int,
	level:         int,
	educates:      int,
	has_educates:  bool,
	allows:        [dynamic]int,
	forbids:       [dynamic]int,
	flags:         int,
	name_text:     int,
	has_name_text: bool,
}

Job_Level :: struct {
	level:           int,
	motivate:        [2]int,
	energy:          int,
	condition:       int,
	education_value: int,
}

Job_Level_Set :: struct {
	definition:        Definition,
	levels:            [dynamic]Job_Level,
	unmodelled_fields: int,
}

Job_Range :: struct {
	first, last: int,
}

Job_House_Unlock :: struct {
	job:   int,
	house: string,
}

House_Prerequisite :: struct {
	house: string,
	needs: []string,
}

Tribe :: struct {
	id:                  int,
	allowed_houses:      [dynamic]string,
	start_houses:        [dynamic]string,
	allowed_jobs:        [dynamic]Job_Range,
	house_unlocks:       [dynamic]Job_House_Unlock,
	house_prerequisites: [dynamic]House_Prerequisite,
	// The prerequisites' need lists were allocated for this tribe (a tree mapped
	// from the Vikings', tribe_houses.odin) rather than borrowed from tribes.cif.
	owns_needs:          bool,
	// The x_random_remaps.cif group stem its people's colours end with; empty
	// for the Vikings, who keep the base colours.
	color_replacement:   string,
	// `OverlayRange <category> <min> <max>`: the head and cap overlays a person
	// may wear (person_overlays.odin). Unset categories are {255, 255}, none
	// (0x407e9f); the original keeps them at tribe +0x2b0.
	overlay_ranges:      [OVERLAY_CATEGORIES]Overlay_Range,
}

Tribe_Set :: struct {
	definition:        Definition,
	tribes:            [dynamic]Tribe,
	unmodelled_fields: int,
}

House_Jobs :: struct {
	inhabitants:   [dynamic]int,
	workers:       int,
	has_workers:   bool,
	name_text:     int,
	has_name_text: bool,
	// A name the engine gives a tribe variant the game's texts do not name
	// (TRIBE_VARIANT_NAMES); "" for none. It wins over name_text.
	engine_name:   string,
	// has_inputs: a `Stock 0 <good> ...` row, an incoming store. Reading the first
	// number as 0 = in, 1 = out matches every workshop's inputs and outputs in the
	// building help.
	has_inputs:    bool,
	// `State <flag>...` ORed (type+0x48: 1 dwelling, 64 barracks; mission.odin's
	// House_Definition) and `Level` (type+0x4a: a dwelling's family capacity,
	// family.odin), so the orders can check a house without the House_Set.
	state:         int,
	level:         int,
}

Job_Book :: struct {
	types:                   [dynamic]Job_Type,
	houses:                  [dynamic]House_Jobs,
	type_by_job:             map[int]int,
	levels:                  Job_Level_Set,
	tribes:                  Tribe_Set,
	redeclared_house_fields: int,
}

destroy_job_type :: proc(job_type: ^Job_Type) {
	delete(job_type.allows)
	delete(job_type.forbids)
	job_type^ = Job_Type{}
}

destroy_job_level_set :: proc(set: ^Job_Level_Set) {
	if set == nil { return }
	delete(set.levels)
	destroy_definition(&set.definition)
	set^ = Job_Level_Set{}
}

free_tribe_needs :: proc(tribe: ^Tribe) {
	if !tribe.owns_needs { return }
	for prerequisite in tribe.house_prerequisites { delete(prerequisite.needs) }
}

destroy_tribe :: proc(tribe: ^Tribe) {
	free_tribe_needs(tribe)
	delete(tribe.allowed_houses)
	delete(tribe.start_houses)
	delete(tribe.allowed_jobs)
	delete(tribe.house_unlocks)
	delete(tribe.house_prerequisites)
	tribe^ = Tribe{}
}

destroy_tribe_set :: proc(set: ^Tribe_Set) {
	if set == nil { return }
	for &tribe in set.tribes { destroy_tribe(&tribe) }
	delete(set.tribes)
	destroy_definition(&set.definition)
	set^ = Tribe_Set{}
}

destroy_job_book :: proc(book: ^Job_Book) {
	if book == nil { return }
	for &job_type in book.types { destroy_job_type(&job_type) }
	delete(book.types)
	for &house in book.houses { delete(house.inhabitants) }
	delete(book.houses)
	delete(book.type_by_job)
	destroy_job_level_set(&book.levels)
	destroy_tribe_set(&book.tribes)
	book^ = Job_Book{}
}

@(private = "file")
append_job_numbers :: proc(list: ^[dynamic]int, args: []string) -> bool {
	if len(args) == 0 { return false }
	for text in args {
		value, ok := definition_integer(text)
		if !ok || value < 0 { return false }
		append(list, value)
	}
	return true
}

@(private = "file")
append_names :: proc(list: ^[dynamic]string, args: []string) -> bool {
	if len(args) == 0 { return false }
	for text in args {
		if text == "" { return false }
		append(list, text)
	}
	return true
}

@(private = "file")
single_job_number :: proc(args: []string) -> (int, bool) {
	if len(args) != 1 { return 0, false }
	value, ok := definition_integer(args[0])
	return value, ok && value >= 0
}

// read_job_types reads the job fields of every CreatureType section, in the same
// order as Creature_Set.types. MasterJob and JobLevel are required once; the
// lists may repeat and each line may carry several numbers.
read_job_types :: proc(creatures: ^Creature_Set, types: ^[dynamic]Job_Type, allocator := context.allocator) -> Definition_Error {
	for &section in creatures.definition.sections {
		if section.kind != "CreatureType" { continue }
		job_type := Job_Type{allows = make([dynamic]int, allocator), forbids = make([dynamic]int, allocator)}
		appended := false
		defer if !appended { destroy_job_type(&job_type) }
		name, name_ok := section_name(&section)
		if !name_ok { return .Invalid_Field }
		job_type.name = name
		has_job, has_level, has_flags := false, false, false
		for field in section.fields {
			ok := true
			switch field.key {
			case "MasterJob":
				ok = !has_job
				job_type.job, has_job = single_job_number(field.args[:])
				ok = ok && has_job
			case "JobLevel":
				ok = !has_level
				job_type.level, has_level = single_job_number(field.args[:])
				ok = ok && has_level
			case "EducatesJobType":
				ok = !job_type.has_educates
				job_type.educates, job_type.has_educates = single_job_number(field.args[:])
				ok = ok && job_type.has_educates
			case "AllowsJobType":
				ok = append_job_numbers(&job_type.allows, field.args[:])
			case "ForbidsJobType":
				ok = append_job_numbers(&job_type.forbids, field.args[:])
			case "MasterType":
				ok = !has_flags && len(field.args) > 0
				has_flags = true
				for text in field.args {
					value, value_ok := definition_integer(text)
					if !value_ok || value < 0 { ok = false; break }
					job_type.flags |= value
				}
			case "NameText":
				ok = !job_type.has_name_text
				job_type.name_text, job_type.has_name_text = single_job_number(field.args[:])
				ok = ok && job_type.has_name_text
			}
			if !ok { return .Invalid_Field }
		}
		if !has_job || !has_level { return .Invalid_Field }
		append(types, job_type)
		appended = true
	}
	return .None
}

// read_house_jobs reads the job fields of every House section, in the same order
// as House_Set.houses. The installed table declares `NumberOfWorkers 3` twice in
// `stonecollector_tent` and two different `NameText` rows in four Maya houses,
// the second naming the Maya building; a later declaration replaces an earlier
// one and is counted in `redeclared`.
read_house_jobs :: proc(houses: ^House_Set, list: ^[dynamic]House_Jobs, redeclared: ^int, allocator := context.allocator) -> Definition_Error {
	for &section in houses.definition.sections {
		if section.kind != "House" { continue }
		house := House_Jobs{inhabitants = make([dynamic]int, allocator)}
		appended := false
		defer if !appended { delete(house.inhabitants) }
		for field in section.fields {
			ok := true
			switch field.key {
			case "Inhabitant":
				ok = append_job_numbers(&house.inhabitants, field.args[:])
			case "NumberOfWorkers":
				if house.has_workers { redeclared^ += 1 }
				house.workers, house.has_workers = single_job_number(field.args[:])
				ok = house.has_workers
			case "NameText":
				if house.has_name_text { redeclared^ += 1 }
				house.name_text, house.has_name_text = single_job_number(field.args[:])
				ok = house.has_name_text
			case "Stock":
				// Stock <0 in | 1 out> <good type> <capacity> <flag> 0 0
				ok = len(field.args) == 6
				for text in field.args {
					if _, number := definition_integer(text); !number { ok = false }
				}
				if ok && (field.args[0] != "0" && field.args[0] != "1") { ok = false }
				if ok && field.args[0] == "0" { house.has_inputs = true }
			case "State":
				// Read as the house type's flags; a malformed word is skipped, as
				// mission.odin's loader does.
				for text in field.args {
					if value, number := definition_integer(text); number { house.state |= value }
				}
			case "Level":
				if len(field.args) > 0 {
					if value, number := definition_integer(field.args[0]); number { house.level = value }
				}
			}
			if !ok { return .Invalid_Field }
		}
		append(list, house)
		appended = true
	}
	return .None
}

parse_job_levels :: proc(data: []u8, allocator := context.allocator) -> (Job_Level_Set, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Job_Level_Set{}, definition_error }
	set := Job_Level_Set{definition = definition}
	set.levels = make([dynamic]Job_Level, allocator)
	success := false
	defer if !success {
		delete(set.levels)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "JobDescription" { continue }
		level: Job_Level
		ok: bool
		level.level, ok = definition_required_int(&section, "Job")
		if !ok || level.level < 0 { return Job_Level_Set{}, .Invalid_Field }
		for other in set.levels {
			if other.level == level.level { return Job_Level_Set{}, .Invalid_Field }
		}
		motivate, motivate_ok := definition_required_arguments(&section, "Motivate", 2)
		if !motivate_ok { return Job_Level_Set{}, .Invalid_Field }
		for text, i in motivate {
			level.motivate[i], ok = definition_integer(text)
			if !ok { return Job_Level_Set{}, .Invalid_Field }
		}
		level.energy, ok = definition_required_int(&section, "Energy")
		if !ok { return Job_Level_Set{}, .Invalid_Field }
		level.condition, ok = definition_required_int(&section, "Condition")
		if !ok { return Job_Level_Set{}, .Invalid_Field }
		level.education_value, ok = definition_required_int(&section, "JobEducationValue")
		if !ok || level.education_value <= 0 { return Job_Level_Set{}, .Invalid_Field }
		for field in section.fields {
			switch field.key {
			case "Job", "Motivate", "Energy", "Condition", "JobEducationValue":
			case:
				set.unmodelled_fields += 1
			}
		}
		append(&set.levels, level)
	}
	success = true
	return set, .None
}

parse_tribes :: proc(data: []u8, allocator := context.allocator) -> (Tribe_Set, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Tribe_Set{}, definition_error }
	set := Tribe_Set{definition = definition}
	set.tribes = make([dynamic]Tribe, allocator)
	success := false
	defer if !success {
		for &tribe in set.tribes { destroy_tribe(&tribe) }
		delete(set.tribes)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "TribeDescription" { continue }
		tribe := Tribe{
			allowed_houses      = make([dynamic]string, allocator),
			start_houses        = make([dynamic]string, allocator),
			allowed_jobs        = make([dynamic]Job_Range, allocator),
			house_unlocks       = make([dynamic]Job_House_Unlock, allocator),
			house_prerequisites = make([dynamic]House_Prerequisite, allocator),
		}
		for &range_ in tribe.overlay_ranges { range_ = OVERLAY_RANGE_NONE }
		appended := false
		defer if !appended { destroy_tribe(&tribe) }
		id, id_ok := definition_required_int(&section, "TribeId")
		if !id_ok || id < 0 { return Tribe_Set{}, .Invalid_Field }
		for other in set.tribes {
			if other.id == id { return Tribe_Set{}, .Invalid_Field }
		}
		tribe.id = id
		for field in section.fields {
			ok := true
			switch field.key {
			case "TribeId":
			case "AllowedHouses":
				ok = append_names(&tribe.allowed_houses, field.args[:])
			case "StartHouses":
				ok = append_names(&tribe.start_houses, field.args[:])
			case "AllowedJobs":
				ok = len(field.args) == 2
				if ok {
					first, first_ok := definition_integer(field.args[0])
					last, last_ok := definition_integer(field.args[1])
					ok = first_ok && last_ok && first >= 0 && first <= last
					if ok { append(&tribe.allowed_jobs, Job_Range{first, last}) }
				}
			case "JobsAllowsHouse":
				ok = len(field.args) == 2 && field.args[1] != ""
				if ok {
					job, job_ok := single_job_number(field.args[:1])
					ok = job_ok
					if ok { append(&tribe.house_unlocks, Job_House_Unlock{job, field.args[1]}) }
				}
			case "HouseNeedsHouses":
				ok = len(field.args) >= 2
				for text in field.args { if text == "" { ok = false } }
				if ok { append(&tribe.house_prerequisites, House_Prerequisite{field.args[0], field.args[1:]}) }
			case "ColorReplacement":
				ok = len(field.args) == 1 && field.args[0] != "" && tribe.color_replacement == ""
				if ok { tribe.color_replacement = field.args[0] }
			case "OverlayRange":
				// A later line for the same category replaces the earlier one (0x408129).
				ok = len(field.args) == 3
				values: [3]int
				for i in 0 ..< 3 {
					if !ok { break }
					values[i], ok = definition_integer(field.args[i])
				}
				ok = ok && values[0] >= 0 && values[0] < OVERLAY_CATEGORIES &&
				     values[1] >= 0 && values[1] <= 255 && values[2] >= 0 && values[2] <= 255
				if ok { tribe.overlay_ranges[values[0]] = Overlay_Range{u8(values[1]), u8(values[2])} }
			case:
				set.unmodelled_fields += 1
			}
			if !ok { return Tribe_Set{}, .Invalid_Field }
		}
		append(&set.tribes, tribe)
		appended = true
	}
	success = true
	return set, .None
}

// build_job_book reads the job fields kept by the creature and house sets and
// parses the job descriptions and tribes. A job number declared by two types is
// rejected, because missions and the job lists name a type by its number.
build_job_book :: proc(creatures: ^Creature_Set, houses: ^House_Set, levels_data, tribes_data: []u8, allocator := context.allocator) -> (Job_Book, Definition_Error) {
	if creatures == nil || houses == nil { return Job_Book{}, .No_Sections }
	book := Job_Book{
		types       = make([dynamic]Job_Type, allocator),
		houses      = make([dynamic]House_Jobs, allocator),
		type_by_job = make(map[int]int, allocator = allocator),
	}
	success := false
	defer if !success { destroy_job_book(&book) }
	if error := read_job_types(creatures, &book.types, allocator); error != .None { return Job_Book{}, error }
	if len(book.types) != len(creatures.types) { return Job_Book{}, .Invalid_Field }
	for job_type, i in book.types {
		if job_type.job in book.type_by_job { return Job_Book{}, .Invalid_Field }
		book.type_by_job[job_type.job] = i
	}
	if error := read_house_jobs(houses, &book.houses, &book.redeclared_house_fields, allocator); error != .None { return Job_Book{}, error }
	// A houses.cif house the engine names itself (TRIBE_VARIANT_NAMES).
	for &row, i in book.houses { row.engine_name = tribe_variant_name(houses.houses[i].name) }
	// A tribe house variant takes the job fields of the house whose logic it runs.
	for source in houses.variant_sources {
		if source < 0 || source >= len(book.houses) { return Job_Book{}, .Invalid_Field }
		row := book.houses[source]
		row.inhabitants = make([dynamic]int, allocator)
		append(&row.inhabitants, ..book.houses[source].inhabitants[:])
		variant_name := houses.houses[len(book.houses)].name
		row.engine_name = tribe_variant_name(variant_name)
		if donor_name := tribe_variant_donor_name(variant_name); donor_name != "" {
			if donor, found := find_house(houses, donor_name); found && donor < len(book.houses) {
				row.name_text, row.has_name_text = book.houses[donor].name_text, book.houses[donor].has_name_text
			}
		}
		append(&book.houses, row)
	}
	if len(book.houses) != len(houses.houses) { return Job_Book{}, .Invalid_Field }
	levels_error: Definition_Error
	book.levels, levels_error = parse_job_levels(levels_data, allocator)
	if levels_error != .None { return Job_Book{}, levels_error }
	tribes_error: Definition_Error
	book.tribes, tribes_error = parse_tribes(tribes_data, allocator)
	if tribes_error != .None { return Job_Book{}, tribes_error }
	map_tribe_trees(&book.tribes, houses, allocator)
	success = true
	return book, .None
}

// job_type_index returns the index (into Job_Book.types and Creature_Set.types)
// of the type whose MasterJob is `job`.
job_type_index :: proc(book: ^Job_Book, job: int) -> (int, bool) {
	if book == nil { return 0, false }
	index, ok := book.type_by_job[job]
	return index, ok
}

find_job_level :: proc(book: ^Job_Book, level: int) -> (^Job_Level, bool) {
	if book == nil { return nil, false }
	for &entry in book.levels.levels {
		if entry.level == level { return &entry, true }
	}
	return nil, false
}

find_tribe :: proc(book: ^Job_Book, id: int) -> (^Tribe, bool) {
	if book == nil { return nil, false }
	for &tribe in book.tribes.tribes {
		if tribe.id == id { return &tribe, true }
	}
	return nil, false
}

// Job_Book_Report counts references in the job data that name nothing: job
// numbers no type declares, houses houses.cif does not define, and job levels
// with no job description.
Job_Book_Report :: struct {
	job_references:    int,
	unresolved_jobs:   int,
	house_references:  int,
	unresolved_houses: int,
	unresolved_levels: int,
	workplaces:        int,
}

@(private = "file")
report_job_reference :: proc(report: ^Job_Book_Report, book: ^Job_Book, job: int, source: string, owner: string, print: bool) {
	report.job_references += 1
	if _, ok := job_type_index(book, job); ok { return }
	report.unresolved_jobs += 1
	if print { fmt.printfln("UNRESOLVED JOB %s of %s: %d", source, owner, job) }
}

@(private = "file")
report_house_reference :: proc(report: ^Job_Book_Report, houses: ^House_Set, name: string, source: string, tribe: int, print: bool) {
	report.house_references += 1
	if _, ok := find_house(houses, name); ok { return }
	report.unresolved_houses += 1
	if print { fmt.printfln("UNRESOLVED JOB HOUSE %s of tribe %d: %s", source, tribe, name) }
}

// check_job_book cross-references the job data. With `print`, each unresolved
// reference is reported on its own line, as the corpus check does.
check_job_book :: proc(book: ^Job_Book, houses: ^House_Set, print := false) -> Job_Book_Report {
	report: Job_Book_Report
	for &job_type in book.types {
		if job_type.has_educates { report_job_reference(&report, book, job_type.educates, "EducatesJobType", job_type.name, print) }
		for job in job_type.allows { report_job_reference(&report, book, job, "AllowsJobType", job_type.name, print) }
		for job in job_type.forbids { report_job_reference(&report, book, job, "ForbidsJobType", job_type.name, print) }
		if _, ok := find_job_level(book, job_type.level); !ok {
			report.unresolved_levels += 1
			if print { fmt.printfln("UNRESOLVED JOB LEVEL of %s: %d", job_type.name, job_type.level) }
		}
	}
	for &house, i in book.houses {
		if len(house.inhabitants) > 0 { report.workplaces += 1 }
		for job in house.inhabitants { report_job_reference(&report, book, job, "Inhabitant", houses.houses[i].name, print) }
	}
	for &tribe in book.tribes.tribes {
		for name in tribe.allowed_houses { report_house_reference(&report, houses, name, "AllowedHouses", tribe.id, print) }
		for name in tribe.start_houses { report_house_reference(&report, houses, name, "StartHouses", tribe.id, print) }
		for unlock in tribe.house_unlocks {
			report_job_reference(&report, book, unlock.job, "JobsAllowsHouse", unlock.house, print)
			report_house_reference(&report, houses, unlock.house, "JobsAllowsHouse", tribe.id, print)
		}
		for prerequisite in tribe.house_prerequisites {
			report_house_reference(&report, houses, prerequisite.house, "HouseNeedsHouses", tribe.id, print)
			for name in prerequisite.needs { report_house_reference(&report, houses, name, "HouseNeedsHouses", tribe.id, print) }
		}
	}
	return report
}

// house_workers is the number of people a workplace takes: its NumberOfWorkers,
// or one when the field is absent. The manual's appendix gives one worker for
// every workshop that declares no count (16.3).
house_workers :: proc(house: ^House_Jobs) -> int {
	if house.has_workers { return house.workers }
	return 1
}

// job_display_name returns the type's name row from the creature name table,
// verbatim in the game's encoding (a leading "[ " marks a master).
job_display_name :: proc(book: ^Job_Book, names: ^Language_Table, type_index: int) -> (string, bool) {
	if book == nil || names == nil || type_index < 0 || type_index >= len(book.types) { return "", false }
	job_type := &book.types[type_index]
	if !job_type.has_name_text { return "", false }
	return language_table_entry(names, job_type.name_text)
}
