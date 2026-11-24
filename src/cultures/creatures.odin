package cultures

import "core:strings"

// Creature descriptions (`z_creature_descriptions.cif`) declare one creature type
// per job: `MasterJob` is the job's number, unique across the table. Mission
// scripts name a creature by that number in `SetCreature`, so a static map
// preview needs the type's job number, walk animation and default remap. The
// other job fields are read by the job book (`jobs.odin`); everything else here
// is counted as unmodelled rather than interpreted.

Creature_Type :: struct {
	name:           string,
	master_job:     int,
	has_master_job: bool,
	walk_type:      string,
	has_walk_type:  bool,
	remap_name:     string,
	has_remap:      bool,
}

Creature_Set :: struct {
	definition:        Definition,
	types:             [dynamic]Creature_Type,
	unmodelled_fields: int,
}

destroy_creature_set :: proc(set: ^Creature_Set) {
	if set == nil { return }
	delete(set.types)
	destroy_definition(&set.definition)
	set^ = Creature_Set{}
}

find_creature_type :: proc(set: ^Creature_Set, type_index: int) -> (^Creature_Type, bool) {
	if type_index < 0 || type_index >= len(set.types) { return nil, false }
	return &set.types[type_index], true
}

parse_creatures :: proc(data: []u8, allocator := context.allocator) -> (Creature_Set, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Creature_Set{}, definition_error }
	set := Creature_Set{definition = definition}
	set.types = make([dynamic]Creature_Type, allocator)
	success := false
	defer if !success {
		delete(set.types)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "CreatureType" { continue }
		creature: Creature_Type
		name_args, name_ok := definition_arguments(&section, "Name")
		if !name_ok || len(name_args) != 1 || name_args[0] == "" { return Creature_Set{}, .Invalid_Field }
		creature.name = name_args[0]
		// Creature sections list several WalkType entries (base walk, carrying
		// food, greeting, ...) and may list several RemapName entries. The first
		// entry of each is the one a static preview needs; every occurrence is
		// still arity-checked so malformed declarations stay visible.
		for field in section.fields {
			switch field.key {
			case "WalkType":
				if len(field.args) != 2 { return Creature_Set{}, .Invalid_Field }
				if !creature.has_walk_type {
					creature.walk_type = field.args[0]
					creature.has_walk_type = creature.walk_type != ""
				}
			case "RemapName":
				if len(field.args) != 1 { return Creature_Set{}, .Invalid_Field }
				if !creature.has_remap {
					creature.remap_name = field.args[0]
					creature.has_remap = creature.remap_name != ""
				}
			case "MasterJob":
				// One job number per type; a second declaration or a number shared
				// with another type would make SetCreature ambiguous.
				if len(field.args) != 1 || creature.has_master_job { return Creature_Set{}, .Invalid_Field }
				job, job_ok := definition_integer(field.args[0])
				if !job_ok || job < 0 { return Creature_Set{}, .Invalid_Field }
				for other in set.types {
					if other.has_master_job && other.master_job == job { return Creature_Set{}, .Invalid_Field }
				}
				creature.master_job = job
				creature.has_master_job = true
			case "Name":
			case:
				set.unmodelled_fields += 1
			}
		}
		append(&set.types, creature)
	}
	success = true
	return set, .None
}

// mission_creature_type_index resolves a `SetCreature` id to the creature type
// whose `MasterJob` it is. Every one of the 19,806 installed placements names a
// MasterJob, and Tutorial 1's id-55 men are the contractors its texts call them
// (`constructionworker_trainee`), so the id is a job number, not a section index.
mission_creature_type_index :: proc(set: ^Creature_Set, id: int) -> (index: int, ok: bool) {
	if set == nil || id < 0 { return 0, false }
	for creature, i in set.types {
		if creature.has_master_job && creature.master_job == id { return i, true }
	}
	return 0, false
}

// Walk data declares, per walk style, which animation plays in which direction:
// six horizontal entries ordered E, SE, SW, W, NW, NE and two vertical entries
// ordered N, S. A static preview therefore asks the walk style for an animation
// instead of guessing a name suffix.
Walk_Type :: struct {
	name:       string,
	horizontal: [6]string,
	vertical:   [2]string,
}

Walk_Set :: struct {
	definition: Definition,
	types:      [dynamic]Walk_Type,
}

destroy_walk_set :: proc(set: ^Walk_Set) {
	if set == nil { return }
	delete(set.types)
	destroy_definition(&set.definition)
	set^ = Walk_Set{}
}

find_walk_type :: proc(set: ^Walk_Set, name: string) -> (^Walk_Type, bool) {
	if set == nil || name == "" { return nil, false }
	for &walk, i in set.types {
		if entry_name_equal(walk.name, name) { return &set.types[i], true }
	}
	return nil, false
}

parse_walk_data :: proc(data: []u8, allocator := context.allocator) -> (Walk_Set, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Walk_Set{}, definition_error }
	set := Walk_Set{definition = definition}
	set.types = make([dynamic]Walk_Type, allocator)
	success := false
	defer if !success {
		delete(set.types)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "WalkDataType" { continue }
		walk: Walk_Type
		name_args, name_ok := definition_arguments(&section, "Name")
		if !name_ok || len(name_args) != 1 || name_args[0] == "" { return Walk_Set{}, .Invalid_Field }
		walk.name = name_args[0]
		for field in section.fields {
			switch field.key {
			case "Name":
			case "WalkAnimation":
				if len(field.args) != 6 { return Walk_Set{}, .Invalid_Field }
				for text, i in field.args { walk.horizontal[i] = text }
			case "WalkVerticalAnimation":
				if len(field.args) != 2 { return Walk_Set{}, .Invalid_Field }
				for text, i in field.args { walk.vertical[i] = text }
			case "WalkAnimation6", "WalkAnimation8":
				return Walk_Set{}, .Invalid_Field
			}
		}
		append(&set.types, walk)
	}
	success = true
	return set, .None
}

// walk_preview_animation prefers the vertical south animation (facing the
// default camera), then the south-west and south-east horizontals, then any
// declared entry. Missing directions stay visible through the caller's
// unresolved counter rather than being invented.
walk_preview_animation :: proc(walk: ^Walk_Type) -> (string, bool) {
	if walk.vertical[1] != "" { return walk.vertical[1], true }
	if walk.horizontal[2] != "" { return walk.horizontal[2], true }
	if walk.horizontal[1] != "" { return walk.horizontal[1], true }
	for name in walk.horizontal { if name != "" { return name, true } }
	for name in walk.vertical { if name != "" { return name, true } }
	return "", false
}

// creature_stand_animation resolves a creature's declared walk style through
// the walk table to a concrete animation with at least one frame.
creature_stand_animation :: proc(animations: ^Animation_Set, walks: ^Walk_Set, walk_type: string) -> (int, bool) {
	if animations == nil || walks == nil { return 0, false }
	walk, walk_found := find_walk_type(walks, walk_type)
	if !walk_found { return 0, false }
	name, name_ok := walk_preview_animation(walk)
	if !name_ok { return 0, false }
	for &animation, i in animations.animations {
		if len(animation.bobs) == 0 { continue }
		if entry_name_equal(animation.name, name) { return i, true }
	}
	return 0, false
}
