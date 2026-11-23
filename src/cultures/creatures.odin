package cultures

import "core:strings"

// Creature descriptions (`z_creature_descriptions.cif`) index creature types by
// section order. Mission scripts reference those indices in `SetCreature`, so a
// static map preview needs the type's walk animation and default remap. All
// other fields describe jobs, inventory and social behaviour and are counted as
// unmodelled rather than interpreted.

Creature_Type :: struct {
	name:          string,
	walk_type:     string,
	has_walk_type: bool,
	remap_name:    string,
	has_remap:     bool,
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

// Mission scripts name an animal by 100 + its CreatureType index: every
// installed out-of-table id (179..196) lands inside the declared table at
// id - 100, where the animal block (baby, butterflies, rabbit, fish, sheep,
// boar, bears) begins. Ids inside the table are used directly. The check
// reports how many placements used the offset so the inference stays visible.
MISSION_CREATURE_ID_OFFSET :: 100

mission_creature_type_index :: proc(id: int, declared_types: int) -> (index: int, ok: bool, used_offset: bool) {
	if id < 0 { return 0, false, false }
	if id < declared_types { return id, true, false }
	if id >= MISSION_CREATURE_ID_OFFSET && id - MISSION_CREATURE_ID_OFFSET < declared_types {
		return id - MISSION_CREATURE_ID_OFFSET, true, true
	}
	return 0, false, false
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
